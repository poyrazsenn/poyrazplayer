import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:background_downloader/background_downloader.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import 'api.dart';
import 'discover.dart' show Discover;
import 'util.dart';

enum DlState { queued, running, paused, done, failed }

/// İndirilmiş (ya da indirilmekte olan) tek bir film/bölüm.
class Dl {
  final String id;
  J item; // Jellyfin öğesi; indirme başlayınca MediaSources dahil tam hâli
  String quality; // 'orig' | 'small'
  DlState state;
  int got, total; // bayt (total 0 = bilinmiyor)
  String file; // indirme klasörüne göre göreli yol
  Map<String, String> subs; // altyazı akış index → göreli dosya
  String? poster, wide; // göreli resim yolları
  String err;
  int added;
  int? audio; // küçük kopyada seçilen ses akışı
  bool bg; // iOS arka plan indirmesiyle iniyor
  bool noBg; // arka plan indirmesi başarısız oldu → uygulama içi motor

  Dl(this.id, this.item, this.quality,
      {this.state = DlState.queued,
      this.got = 0,
      this.total = 0,
      this.file = '',
      Map<String, String>? subs,
      this.poster,
      this.wide,
      this.err = '',
      int? added,
      this.audio,
      this.bg = false,
      this.noBg = false})
      : subs = subs ?? {},
        added = added ?? DateTime.now().millisecondsSinceEpoch;

  bool get isEpisode => item['Type'] == 'Episode';
  String get name => '${item['Name'] ?? ''}';
  String get series => '${item['SeriesName'] ?? ''}';
  num get season => (item['ParentIndexNumber'] as num?) ?? 0;
  num get index => (item['IndexNumber'] as num?) ?? 0;
  double get frac => total > 0 ? (got / total).clamp(0, 1).toDouble() : 0;
  num get posTicks => (item['UserData'] as Map?)?['PlaybackPositionTicks'] as num? ?? 0;
  bool get watched => (item['UserData'] as Map?)?['Played'] == true;

  J toJson() => {
        'id': id,
        'item': item,
        'q': quality,
        's': state.index,
        'got': got,
        'total': total,
        'file': file,
        'subs': subs,
        'poster': poster,
        'wide': wide,
        'err': err,
        'added': added,
        'audio': audio,
        'bg': bg,
        'nobg': noBg,
      };

  static Dl fromJson(J j) => Dl(
        '${j['id']}',
        J.from(j['item'] as Map),
        '${j['q'] ?? 'orig'}',
        state: DlState.values[(j['s'] as num?)?.toInt() ?? 0],
        got: (j['got'] as num?)?.toInt() ?? 0,
        total: (j['total'] as num?)?.toInt() ?? 0,
        file: '${j['file'] ?? ''}',
        subs: ((j['subs'] as Map?) ?? const {}).map((k, v) => MapEntry('$k', '$v')),
        poster: j['poster'] as String?,
        wide: j['wide'] as String?,
        err: '${j['err'] ?? ''}',
        added: (j['added'] as num?)?.toInt(),
        audio: (j['audio'] as num?)?.toInt(),
        bg: j['bg'] == true,
        noBg: j['nobg'] == true,
      );
}

class _Cancelled implements Exception {}

/// İndirme kuyruğu. Video dosyası iOS'un arka plan indirmesiyle iner (telefon kilitliyken,
/// uygulama kapalıyken de sürer). Arka plan indirmesi başlatılamaz ya da hata verirse o dosya
/// sessizce uygulama içi motorla (2.0'daki, uygulama açıkken inen) indirilir.
class Downloads extends ChangeNotifier {
  Downloads._();
  static final Downloads I = Downloads._();

  /// Küçük kopya: 720p H.264 ~2.5 Mbps + AAC stereo
  static const smallVideoBps = 2500000, smallAudioBps = 160000;

  late Directory root;
  final List<Dl> list = [];
  bool _running = false, _ready = false;
  http.Client? _client;
  Dl? _cur;
  final Set<String> _justWatched = {}; // bu oturumda bitirilenler ("izleyince sil" sadece bunları siler)
  final Map<String, Completer<TaskStatus>> _bgWait = {};
  Timer? _retryT;
  int _retryWait = 45; // sn; her başarısızlıkta uzar
  DateTime _lastBgNotify = DateTime(0);

  static String _tid(String id) => 'jp_$id';

  /// Ayarlardan kapatılabilir; kapalıyken her şey 2.0'daki gibi uygulama içinde iner.
  bool get bgOn => api.prefs.getBool('dlbg') ?? true;
  set bgOn(bool v) {
    api.prefs.setBool('dlbg', v);
    notifyListeners();
  }

  Api get api => Api.I;

  Future<void> init() async {
    // Application Support: kullanıcıya görünmez, iOS kendiliğinden silmez.
    final base = await getApplicationSupportDirectory();
    root = Directory('${base.path}/downloads');
    await root.create(recursive: true);
    list
      ..clear()
      ..addAll(parseList(api.prefs.getString('dl') ?? '[]'));
    await _bgInit();
    for (final d in list) {
      if (d.state == DlState.running && !d.bg) d.state = DlState.queued;
      if (d.state == DlState.done && !File(path(d)).existsSync()) {
        d.state = DlState.failed;
        d.err = 'Dosya bulunamadı';
      }
    }
    _ready = true;
    await _save();
  }

  /// Kayıtlı liste. Okunamayan tek bir satır ötekileri götürmesin (önceden kalanı listeden düşüyordu).
  static List<Dl> parseList(String raw) {
    final out = <Dl>[];
    try {
      for (final e in jsonDecode(raw) as List) {
        try {
          final d = Dl.fromJson(J.from(e as Map));
          d.item = slim(d.item);
          out.add(d);
        } catch (_) {}
      }
    } catch (_) {}
    return out;
  }

  /// İnternetsiz oynatmada kullanılmayan ağır alanlar: oyuncular, bölüm işaretleri, sahne önizlemesi…
  /// Liste, izlerken 10 saniyede bir kaydediliyor; yüzlerce indirmede megabaytlarca yazılıyordu.
  static const _heavy = {
    'People', 'Chapters', 'ImageBlurHashes', 'MediaStreams', 'ExternalUrls', 'RemoteTrailers', 'Trickplay', 'Studios', 'GenreItems', //
    'LockedFields', 'ProductionLocations', 'Taglines', 'MediaAttachments', 'Formats', 'RequiredHttpHeaders',
  };
  static J slim(J item) => {
        for (final e in item.entries)
          if (!_heavy.contains(e.key))
            e.key: e.key == 'MediaSources' && e.value is List
                ? [
                    for (final m in (e.value as List).whereType<Map>())
                      <String, dynamic>{
                        for (final f in m.entries)
                          if (f.key == 'MediaStreams' || !_heavy.contains(f.key)) '${f.key}': f.value,
                      }
                  ]
                : e.value,
      };

  // ---------- iOS arka plan indirmesi ----------
  Future<void> _bgInit() async {
    try {
      FileDownloader().updates.listen(_onBg);
      await FileDownloader().trackTasks();
      // uygulama kapalıyken arka planda süren / biten indirmeler
      for (final d in list.where((d) => d.bg && d.state == DlState.running).toList()) {
        final r = await FileDownloader().database.recordForId(_tid(d.id));
        if (r == null) {
          d.state = DlState.queued;
          d.bg = false;
        } else if (r.status == TaskStatus.complete) {
          await _bgDone(d);
        } else if (r.status.isFinalState) {
          _bgFallback(d);
        }
        // hâlâ sürüyorsa: bitince _onBg haber verir
      }
      await FileDownloader().resumeFromBackground();
    } catch (_) {
      // eklenti çalışmazsa her şey uygulama içi motorla iner
      for (final d in list.where((d) => d.bg && d.state == DlState.running)) {
        d.state = DlState.queued;
        d.bg = false;
      }
    }
  }

  void _onBg(TaskUpdate u) {
    final tid = u.task.taskId;
    if (!tid.startsWith('jp_')) return;
    final d = of(tid.substring(3));
    if (u is TaskProgressUpdate) {
      if (d == null || u.progress < 0) return;
      if (u.expectedFileSize > 0) d.total = u.expectedFileSize;
      if (d.total > 0) d.got = (u.progress * d.total).round();
      final now = DateTime.now();
      if (now.difference(_lastBgNotify).inMilliseconds > 700) {
        _lastBgNotify = now;
        notifyListeners();
      }
    } else if (u is TaskStatusUpdate) {
      final st = u.status;
      if (!st.isFinalState && st != TaskStatus.paused) return;
      final w = _bgWait[tid];
      if (w != null && !w.isCompleted) {
        w.complete(st);
      } else if (d != null) {
        _bgOrphan(d, st); // uygulama yeniden açıldıktan sonra biten indirme
      }
    }
  }

  Future<void> _bgDone(Dl d) async {
    final f = File(path(d));
    d.got = await f.exists() ? await f.length() : d.got;
    d.total = d.got;
    d.state = DlState.done;
    _retryWait = 45;
    if (!d.isEpisode) syncBoxes(); // koleksiyonu internetsiz gruplamak için
    await _save();
    notifyListeners();
  }

  void _bgFallback(Dl d) {
    d.bg = false;
    d.noBg = true;
    d.state = DlState.queued;
    _save();
    notifyListeners();
    kick();
  }

  Future<void> _bgOrphan(Dl d, TaskStatus st) async {
    if (!list.contains(d)) return;
    switch (st) {
      case TaskStatus.complete:
        await _bgDone(d);
        break;
      case TaskStatus.paused:
      case TaskStatus.canceled:
        if (d.state == DlState.running) d.state = DlState.paused;
        await _save();
        notifyListeners();
        break;
      default:
        _bgFallback(d);
    }
  }

  bool _wanted(Dl d) => list.contains(d) && d.state == DlState.running;

  /// null: arka plan kullanılamadı → uygulama içi motor denensin.
  Future<bool?> _runBg(Dl d, String url, bool small, J ms) async {
    final f = File(path(d));
    if (await f.exists()) await f.delete(); // arka plan indirmesi baştan yazar
    final task = DownloadTask(
      taskId: _tid(d.id),
      url: url,
      filename: d.file.split('/').last,
      directory: 'downloads/${d.id}',
      baseDirectory: BaseDirectory.applicationSupport,
      updates: Updates.statusAndProgress,
      allowPause: !small,
      retries: 3,
    );
    d.got = 0;
    d.total = small ? _estimate(d.item) : ((ms['Size'] as num?)?.toInt() ?? 0);
    final w = Completer<TaskStatus>();
    _bgWait[task.taskId] = w;
    bool ok;
    try {
      ok = await FileDownloader().enqueue(task);
    } catch (_) {
      ok = false;
    }
    if (!ok) {
      _bgWait.remove(task.taskId);
      return null;
    }
    if (!_wanted(d)) {
      // sıraya alınırken silindi ya da duraklatıldı
      _bgWait.remove(task.taskId);
      try {
        await FileDownloader().cancelTaskWithId(task.taskId);
      } catch (_) {}
      return true;
    }
    d.bg = true;
    await _save();
    notifyListeners();
    final st = await w.future;
    _bgWait.remove(task.taskId);
    if (!list.contains(d)) return true; // silindi
    switch (st) {
      case TaskStatus.complete:
        await _bgDone(d);
        return true;
      case TaskStatus.paused:
      case TaskStatus.canceled:
        if (d.state == DlState.running) d.state = DlState.paused;
        await _save();
        notifyListeners();
        return true;
      default:
        // hata: bu dosya için arka planı bırak, uygulama içi motorla dene
        d.bg = false;
        d.noBg = true;
        return null;
    }
  }

  Future<void>? _saving;
  bool _dirty = false;

  /// Art arda gelen kayıt istekleri birleşir; dönen iş bittiğinde son hâl yazılmıştır.
  Future<void> _save() {
    _dirty = true;
    return _saving ??= () async {
      while (_dirty) {
        _dirty = false;
        await api.prefs.setString('dl', jsonEncode(list.map((d) => d.toJson()).toList()));
      }
    }()
        .whenComplete(() {
      _saving = null;
      if (_dirty) _save();
    });
  }

  // ---------- sorgular ----------
  String path(Dl d) => '${root.path}/${d.file}';
  String? abs(String? rel) => rel == null ? null : '${root.path}/$rel';

  /// Altyazının telefondaki dosyası; inmediyse null
  String? subPath(Dl d, int idx) => abs(d.subs['$idx']);

  /// İndirmeden sonra telefona eklenen altyazıların sıra numarası buradan başlar (sunucudakilerle karışmasın)
  static const localSub = 1000;

  /// Oynatıcıda bulunan yeni altyazıyı indirilmiş dosyanın yanına koyar; akış numarasını döner (inmezse null).
  Future<int?> addSub(Dl d, String msId, J stream) async {
    final srcs = (d.item['MediaSources'] as List?) ?? const [];
    if (srcs.isEmpty || !list.contains(d)) return null;
    final idx = localSub + d.subs.keys.where((k) => (int.tryParse(k) ?? 0) >= localSub).length;
    final ext = subExt(stream), rel = '${d.id}/sub_$idx.$ext';
    try {
      await _fetch('${api.url}/Videos/${d.id}/$msId/Subtitles/${stream['Index']}/0/Stream.$ext?ApiKey=${api.token}', File('${root.path}/$rel'));
    } catch (_) {
      return null;
    }
    d.subs['$idx'] = rel;
    final ms = J.from(srcs.first as Map);
    ms['MediaStreams'] = [...((ms['MediaStreams'] as List?) ?? const []), {...stream, 'Index': idx, 'IsExternal': true}];
    d.item['MediaSources'] = [ms, ...srcs.skip(1)];
    await _save();
    return idx;
  }

  Dl? of(String id) {
    for (final d in list) {
      if (d.id == id) return d;
    }
    return null;
  }

  Dl? doneFor(String id) {
    final d = of(id);
    return d != null && d.state == DlState.done ? d : null;
  }

  bool get hasDone => list.any((d) => d.state == DlState.done);
  int get usedBytes => list.fold(0, (a, d) => a + d.got);

  bool get autoDelete => api.prefs.getBool('dlauto') ?? false;
  set autoDelete(bool v) {
    api.prefs.setBool('dlauto', v);
    notifyListeners();
  }

  String get defaultQuality => api.prefs.getString('dlq') ?? 'orig';

  /// Çevrimdışı oynatıcı için: aynı dizide sıradaki indirilmiş bölüm.
  J? nextDownloaded(J it) {
    if (it['Type'] != 'Episode') return null;
    final eps = list
        .where((d) => d.state == DlState.done && d.isEpisode && d.item['SeriesId'] == it['SeriesId'])
        .toList()
      ..sort((a, b) {
        final s = a.season.compareTo(b.season);
        return s != 0 ? s : a.index.compareTo(b.index);
      });
    final k = eps.indexWhere((d) => d.id == it['Id']);
    return k >= 0 && k + 1 < eps.length ? eps[k + 1].item : null;
  }

  /// İndirilmiş dosyayı oynatmak için öğenin kopyası: akış listesi dosyanın gerçek içeriğine göre.
  J localItem(Dl d) {
    final it = J.from(jsonDecode(jsonEncode(d.item)) as Map);
    final srcs = (it['MediaSources'] as List?) ?? const [];
    if (srcs.isEmpty) return it;
    final ms = J.from(srcs.first as Map);
    var st = ((ms['MediaStreams'] as List?) ?? const []).map((e) => J.from(e as Map)).toList();
    bool have(J s) => d.subs.containsKey('${s['Index']}');
    if (d.quality == 'small') {
      st = st
          .where((s) =>
              s['Type'] == 'Video' ||
              (s['Type'] == 'Audio' && (d.audio == null || s['Index'] == d.audio)) ||
              (s['Type'] == 'Subtitle' && have(s)))
          .toList();
      // küçük kopyada altyazılar dosyanın içinde değil, yanında
      for (final s in st) {
        if (s['Type'] == 'Subtitle') s['IsExternal'] = true;
      }
      if (d.audio != null) ms['DefaultAudioStreamIndex'] = d.audio;
    } else {
      // dış altyazılar sadece indirildiyse. Dosyanın içindeki resim altyazılar internetsiz gösterilemez ama
      // listeden çıkarılmaz: oynatıcı parçaları sırayla eşliyor, çıkarılınca sonraki altyazılar kayıyor ve
      // seçilen yerine başkası (çoğu zaman boş görünen resim altyazı) açılıyordu.
      st = [
        for (final s in st)
          if (s['Type'] != 'Subtitle' || s['IsExternal'] != true || have(s))
            if (s['Type'] == 'Subtitle' && s['IsExternal'] != true && s['IsTextSubtitleStream'] != true) {...s, '_hide': true} else s,
      ];
    }
    ms['MediaStreams'] = st;
    it['MediaSources'] = [ms];
    return it;
  }

  // ---------- kuyruk ----------
  /// [items] film ya da bölümler (MediaSources olmasa da olur; indirme başlarken tam hâli alınır).
  /// [remember]: seçilen kalite bir dahaki sefere hazır gelsin (başka cihazdan gönderilende değil)
  void add(List<J> items, String quality, {bool remember = true}) {
    if (remember) api.prefs.setString('dlq', quality);
    for (final it in items) {
      final id = '${it['Id']}';
      final old = of(id);
      if (old != null) {
        if (old.state == DlState.failed || old.state == DlState.paused) {
          old.state = DlState.queued;
          old.err = '';
        }
        continue;
      }
      list.add(Dl(id, it, quality));
    }
    _save();
    notifyListeners();
    kick();
  }

  void kick() {
    if (!_ready || _running) return;
    _loop();
  }

  Future<void> _loop() async {
    _running = true;
    try {
      while (true) {
        Dl? next;
        for (final d in list) {
          if (d.state == DlState.queued) {
            next = d;
            break;
          }
        }
        if (next == null) break;
        final ok = await _run(next);
        if (!ok) break; // ağ yok: sonra tekrar denenir
      }
    } finally {
      _running = false;
    }
  }

  Future<void> pause(Dl d) async {
    if (d.state == DlState.queued || d.state == DlState.running) {
      final wasBg = d.bg && d.state == DlState.running;
      d.state = DlState.paused;
      if (_cur == d) _client?.close();
      _save();
      notifyListeners();
      if (wasBg) {
        try {
          final t = await FileDownloader().taskForId(_tid(d.id));
          final ok = t is DownloadTask && await FileDownloader().pause(t);
          if (!ok) {
            await FileDownloader().cancelTaskWithId(_tid(d.id));
            d.bg = false;
            _save();
          }
        } catch (_) {}
      }
    }
  }

  Future<void> resume(Dl d) async {
    if (d.state == DlState.paused && d.bg) {
      // arka planda duraklatılmış: kaldığı yerden sürdür
      try {
        final t = await FileDownloader().taskForId(_tid(d.id));
        if (t is DownloadTask && await FileDownloader().resume(t)) {
          d.state = DlState.running;
          _save();
          notifyListeners();
          return;
        }
      } catch (_) {}
      d.bg = false;
    }
    if (d.state == DlState.paused || d.state == DlState.failed) {
      d.state = DlState.queued;
      d.err = '';
      _save();
      notifyListeners();
      kick();
    }
  }

  /// Ağ geldi / uygulama öne geldi: duraklatılmamış yarım indirmeleri sürdür.
  void retryFailed() {
    for (final d in list) {
      if (d.state == DlState.failed && d.err.startsWith('Bağlantı')) {
        d.state = DlState.queued;
        d.err = '';
      }
    }
    notifyListeners();
    kick();
  }

  /// Başarısız indirmeleri (istenirse sadece bir dizinin / sezonun) baştan kuyruğa al.
  /// Kaç indirmenin yeniden denendiğini döner.
  int retryAll({String? seriesId, num? season}) {
    var n = 0;
    for (final d in list) {
      if (d.state != DlState.failed) continue;
      if (seriesId != null && '${d.item['SeriesId']}' != seriesId) continue;
      if (season != null && d.season != season) continue;
      d.state = DlState.queued;
      d.err = '';
      d.bg = false;
      n++;
    }
    if (n > 0) {
      _save();
      notifyListeners();
      kick();
    }
    return n;
  }

  /// İndirilen filmlerin koleksiyon bilgisini (internet varken) öğrenip sakla; İndirilenler internetsiz de gruplayabilsin.
  Future<void> syncBoxes() async {
    final movies = list.where((d) => !d.isEpisode).toList();
    if (movies.isEmpty) return;
    try {
      final m = await Discover.I.boxesFor(movies.map((d) => d.id));
      if (m == null) return; // koleksiyonlar okunamadı (internet yok): eldeki bilgi kalsın
      var changed = false;
      for (final d in movies) {
        final b = m[d.id];
        final cur = d.item['_box'] as Map?;
        if (b == null) {
          if (cur != null) {
            d.item.remove('_box');
            changed = true;
          }
        } else if (cur == null || cur['Id'] != b.id || cur['Name'] != b.name) {
          d.item['_box'] = {'Id': b.id, 'Name': b.name};
          changed = true;
        }
      }
      if (changed) {
        _save();
        notifyListeners();
      }
    } catch (_) {}
  }

  int failedCount({String? seriesId, num? season}) => list
      .where((d) =>
          d.state == DlState.failed &&
          (seriesId == null || '${d.item['SeriesId']}' == seriesId) &&
          (season == null || d.season == season))
      .length;

  Future<void> remove(Dl d) async {
    list.remove(d);
    if (_cur == d) _client?.close();
    if (d.bg) {
      try {
        await FileDownloader().cancelTaskWithId(_tid(d.id));
      } catch (_) {}
      final w = _bgWait.remove(_tid(d.id));
      if (w != null && !w.isCompleted) w.complete(TaskStatus.canceled);
    }
    await _save();
    notifyListeners();
    try {
      await Directory('${root.path}/${d.id}').delete(recursive: true);
    } catch (_) {}
  }

  int _estimate(J it) {
    final secs = ((it['RunTimeTicks'] as num?) ?? 0) / 1e7;
    return (secs * (smallVideoBps + smallAudioBps) / 8).round();
  }

  /// İndirmeden önce kullanıcıya gösterilecek tahmini boyut.
  int sizeOf(List<J> items, String q) {
    var s = 0;
    for (final it in items) {
      if (q == 'small') {
        s += _estimate(it);
      } else {
        final srcs = (it['MediaSources'] as List?) ?? const [];
        final sz = srcs.isNotEmpty ? (srcs.first['Size'] as num?) : null;
        s += sz?.toInt() ?? 0;
      }
    }
    return s;
  }

  Future<void> _fetch(String url, File f) async {
    final r = await http.get(Uri.parse(url)).timeout(const Duration(seconds: 30));
    if (r.statusCode >= 400) throw ApiError(r.statusCode);
    await f.writeAsBytes(r.bodyBytes, flush: true);
  }

  /// true: devam edilebilir; false: ağ yok, kuyruk dursun.
  Future<bool> _run(Dl d) async {
    _cur = d;
    d.state = DlState.running;
    d.err = '';
    notifyListeners();
    final dir = Directory('${root.path}/${d.id}');
    try {
      await dir.create(recursive: true);
      // tam öğe (MediaSources, Trickplay vb.)
      if (((d.item['MediaSources'] as List?) ?? const []).isEmpty || d.item['_full'] != true) {
        final full = await api.item(d.id);
        full['_full'] = true;
        if (d.item['_box'] != null) full['_box'] = d.item['_box'];
        d.item = slim(full);
      }
      final srcs = (d.item['MediaSources'] as List?) ?? const [];
      if (srcs.isEmpty) throw Exception('Bu içerik indirilemiyor (medya kaynağı yok)');
      final ms = J.from(srcs.first as Map);
      final msId = '${ms['Id']}';
      final streams = ((ms['MediaStreams'] as List?) ?? const []).map((e) => J.from(e as Map)).toList();
      final small = d.quality == 'small';
      d.audio ??= (ms['DefaultAudioStreamIndex'] as num?)?.toInt();

      // resimler
      final w = wideImg(d.item).url;
      if (d.wide == null && w.isNotEmpty) {
        try {
          await _fetch('$w&ApiKey=${api.token}', File('${dir.path}/wide.jpg'));
          d.wide = '${d.id}/wide.jpg';
        } catch (_) {}
      }
      if (d.poster == null) {
        final t = (d.item['ImageTags'] as Map?)?['Primary'];
        final sid = d.item['SeriesId'], st = d.item['SeriesPrimaryImageTag'];
        final p = d.isEpisode && sid != null && st != null
            ? api.image('$sid', 'Primary', tag: '$st', w: 400)
            : (t != null ? api.image(d.id, 'Primary', tag: '$t', w: 400) : null);
        if (p != null) {
          try {
            await _fetch('$p&ApiKey=${api.token}', File('${dir.path}/poster.jpg'));
            d.poster = '${d.id}/poster.jpg';
          } catch (_) {}
        }
      }
      // altyazılar: orijinalde dosyanın içindekiler zaten var, dıştakiler ayrıca iner;
      // küçük kopyada tüm yazı altyazılar ayrı .srt olarak iner.
      for (final s in streams) {
        if (s['Type'] != 'Subtitle' || s['IsTextSubtitleStream'] != true) continue;
        if (!small && s['IsExternal'] != true) continue;
        final idx = (s['Index'] as num).toInt();
        if (d.subs.containsKey('$idx') || !_wanted(d)) continue;
        // önce kendi biçiminde: sunucu her ASS/VTT'yi SRT'ye çeviremiyor
        for (final ext in {subExt(s), 'srt'}) {
          try {
            await _fetch('${api.url}/Videos/${d.id}/$msId/Subtitles/$idx/0/Stream.$ext?ApiKey=${api.token}',
                File('${dir.path}/sub_$idx.$ext'));
            d.subs['$idx'] = '${d.id}/sub_$idx.$ext';
            break;
          } catch (_) {}
        }
      }
      // hazırlık sürerken silindi ya da duraklatıldı: video hiç başlamasın
      if (!_wanted(d)) throw _Cancelled();
      await _save();

      // video
      final ext = small ? 'mkv' : _ext(ms);
      d.file = '${d.id}/video.$ext';
      final f = File(path(d));
      final url = small
          ? '${api.url}/Videos/${d.id}/stream.mkv?MediaSourceId=$msId&ApiKey=${api.token}'
              '&DeviceId=${api.deviceId}&PlaySessionId=dl${d.id}'
              '&VideoCodec=h264&AudioCodec=aac&VideoBitrate=$smallVideoBps&AudioBitrate=$smallAudioBps'
              '&MaxWidth=1280&MaxHeight=720&MaxAudioChannels=2&TranscodingMaxAudioChannels=2'
              '${d.audio != null ? '&AudioStreamIndex=${d.audio}' : ''}'
          : '${api.url}/Videos/${d.id}/stream?static=true&MediaSourceId=$msId&ApiKey=${api.token}';
      if (bgOn && !d.noBg) {
        final r = await _runBg(d, url, small, ms);
        if (r != null) return r;
        if (!_wanted(d)) return true;
      }
      var start = 0;
      if (await f.exists()) {
        if (small) {
          await f.delete(); // dönüştürülen akış kaldığı yerden sürdürülemez
        } else {
          start = await f.length();
        }
      }
      final req = http.Request('GET', Uri.parse(url));
      if (start > 0) req.headers['Range'] = 'bytes=$start-';
      final c = http.Client();
      _client = c;
      final r = await c.send(req);
      if (r.statusCode == 416 && start > 0) {
        // dosyanın sonundan ötesi istendi: ya zaten tamam (bittiği kaydedilemeden uygulama kapanmış) ya da bozuk
        c.close();
        _client = null;
        if (start == (ms['Size'] as num?)?.toInt()) {
          await _bgDone(d);
          return true;
        }
        await f.delete();
        d.state = DlState.queued;
        return true;
      }
      if (r.statusCode >= 400) throw ApiError(r.statusCode);
      if (start > 0 && r.statusCode != 206) start = 0;
      final len = r.contentLength ?? 0;
      d.got = start;
      d.total = len > 0 ? start + len : (small ? _estimate(d.item) : ((ms['Size'] as num?)?.toInt() ?? 0));
      final sink = f.openWrite(mode: start > 0 ? FileMode.append : FileMode.write);
      var last = DateTime.now();
      try {
        await for (final chunk in r.stream) {
          if (d.state != DlState.running || !list.contains(d)) throw _Cancelled();
          sink.add(chunk);
          d.got += chunk.length;
          final now = DateTime.now();
          if (now.difference(last).inMilliseconds > 700) {
            last = now;
            notifyListeners();
          }
        }
      } finally {
        await sink.flush();
        await sink.close();
        c.close();
        _client = null;
      }
      if (d.state != DlState.running || !list.contains(d)) throw _Cancelled();
      if (len > 0 && d.got < start + len) throw const SocketException('eksik');
      d.total = d.got;
      d.state = DlState.done;
      _retryWait = 45;
      if (!d.isEpisode) syncBoxes(); // koleksiyonu internetsiz gruplamak için
      await _save();
      notifyListeners();
      return true;
    } on _Cancelled {
      if (!list.contains(d)) {
        // silme sırasında yazılmış birkaç küçük dosya kalmasın
        try {
          await dir.delete(recursive: true);
        } catch (_) {}
      }
      await _save();
      notifyListeners();
      return true;
    } catch (e) {
      if (!list.contains(d) || d.state == DlState.paused) {
        notifyListeners();
        return true;
      }
      final net = e is SocketException || e is TimeoutException || e is http.ClientException;
      d.state = DlState.failed;
      final full = e is FileSystemException && e.osError?.errorCode == 28;
      d.err = net
          ? 'Bağlantı kesildi; uygulama açıkken kendiliğinden devam eder'
          : full
              ? 'Telefonda yeterli yer yok; yer açıp yeniden dene'
              : '$e';
      if (net) {
        // Wi-Fi hiç kopmadan sunucu yeniden başladıysa ağ olayı gelmez: ara ara kendin dene
        _retryT?.cancel();
        _retryT = Timer(Duration(seconds: _retryWait), retryFailed);
        if (_retryWait < 300) _retryWait *= 2;
      }
      await _save();
      notifyListeners();
      return !net;
    } finally {
      _cur = null;
    }
  }

  String _ext(J ms) {
    final p = '${ms['Path'] ?? ''}';
    final dot = p.lastIndexOf('.');
    if (dot > 0 && p.length - dot <= 5) return p.substring(dot + 1).toLowerCase();
    final c = '${ms['Container'] ?? 'mkv'}'.split(',').first.trim();
    return c.isEmpty ? 'mkv' : c;
  }

  // ---------- çevrimdışı ilerleme ----------
  Map<String, dynamic> get _pending {
    try {
      return J.from(jsonDecode(api.prefs.getString('dlpend') ?? '{}') as Map);
    } catch (_) {
      return {};
    }
  }

  /// İndirilmiş dosya izlenirken kaldığın yer: hem yerelde saklanır hem eşitleme kuyruğuna girer.
  void progress(String id, int posTicks) {
    final d = of(id);
    final run = ((d?.item['RunTimeTicks'] as num?) ?? 0).toInt();
    final played = run > 0 && posTicks >= run * .9;
    if (d != null) {
      final ud = J.from((d.item['UserData'] as Map?) ?? const {});
      ud['PlaybackPositionTicks'] = played ? 0 : posTicks;
      if (played) {
        ud['Played'] = true;
        _justWatched.add(id);
      }
      d.item['UserData'] = ud;
    }
    final p = _pending;
    // hesabıyla birlikte: internet gelmeden başka profile geçilirse onun geçmişine yazılmasın
    p['${api.uid}|$id'] = {'t': played ? 0 : posTicks, 'p': played, 'at': DateTime.now().toUtc().toIso8601String()};
    api.prefs.setString('dlpend', jsonEncode(p));
    _save();
  }

  /// Oynatıcı kapanınca: "izleyince sil" açıksa izlenmiş dosyaları kaldır.
  Future<void> cleanupWatched() async {
    if (!autoDelete) return;
    for (final d in list.where((d) => d.state == DlState.done && _justWatched.contains(d.id)).toList()) {
      await remove(d);
    }
    _justWatched.clear();
  }

  bool _syncing = false;

  /// Bekleyen çevrimdışı ilerlemeleri Jellyfin'e yaz. Sunucuda daha yeni bir izleme varsa ona dokunmaz.
  Future<void> sync() async {
    if (_syncing || !api.loggedIn) return;
    _syncing = true;
    var sent = 0;
    try {
      final p = _pending, me = api.uid;
      for (final key in p.keys.toList()) {
        // "hesap|öğe"; eski sürümün hesapsız kayıtları şu anki hesabın sayılır
        final cut = key.indexOf('|'), id = key.substring(cut + 1);
        if (cut >= 0 && key.substring(0, cut) != me) continue;
        if (api.uid != me) break; // bu arada profil değişti
        final e = J.from(p[key] as Map);
        try {
          final cur = await api.item(id);
          final last = DateTime.tryParse('${(cur['UserData'] as Map?)?['LastPlayedDate'] ?? ''}');
          final mine = DateTime.tryParse('${e['at']}');
          final newer = last != null && mine != null && last.isAfter(mine);
          if (!newer) {
            final body = {
              'PlaybackPositionTicks': e['t'],
              'Played': e['p'] == true || (cur['UserData'] as Map?)?['Played'] == true,
              'LastPlayedDate': e['at'],
            };
            try {
              await api.post('/UserItems/$id/UserData?userId=${api.uid}', body);
            } on ApiError catch (x) {
              if (x.code != 404 && x.code != 405) rethrow;
              await api.post('/Sessions/Playing/Stopped', {'ItemId': id, 'PositionTicks': e['t']});
              if (e['p'] == true) await api.post('/Users/${api.uid}/PlayedItems/$id');
            }
          }
          sent++;
          await _forget(key, e);
        } on ApiError catch (x) {
          if (x.code == 404) {
            await _forget(key, e); // öğe sunucudan silinmiş
          } else {
            break;
          }
        } catch (_) {
          break; // çevrimdışı
        }
      }
      // yalnızca bir şey yazıldıysa: önceden her geri dönüşte bütün ekranlar boş yere yenileniyordu
      if (sent > 0) refreshBus.value++;
    } finally {
      _syncing = false;
    }
  }

  /// Gönderilen kaydı sil; gönderilirken izlemeye devam edilip yenisi yazıldıysa ona dokunma
  Future<void> _forget(String key, J sent) async {
    final p = _pending;
    if ((p[key] as Map?)?['at'] != sent['at']) return;
    p.remove(key);
    await api.prefs.setString('dlpend', jsonEncode(p));
  }
}

String fmtBytes(num b) {
  if (b >= 1e9) return '${(b / 1e9).toStringAsFixed(b >= 1e10 ? 0 : 1)} GB';
  if (b >= 1e6) return '${(b / 1e6).round()} MB';
  if (b >= 1e3) return '${(b / 1e3).round()} KB';
  return '$b B';
}
