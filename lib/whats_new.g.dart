// OTOMATİK ÜRETİLDİ: tool/gen_whats_new.py, RELEASE_NOTES.md'den. Elle düzenleme;
// sürüm notlarını RELEASE_NOTES.md'de yaz, derleme bu dosyayı yeniden üretir.

/// Bu sürümün yenilikleri: [simge anahtarı, başlık, açıklama]
const kWhatsNew = <List<String>>[
  ['sun', 'HDR görüntü', 'HDR filmler iPhone ve iPad\'de artık SDR\'a çevrilmeden, ekranın HDR parlaklığıyla oynar. iOS 16 ve üstü gerekir. Görüntüde sorun olursa Ayarlar → Oynatma\'dan kapatabilirsin.'],
];

/// Son büyük sürüm ve adı
const kBigVersion = '4.0';
const kBigName = 'Birlikte';

/// İlk açılıştaki sayfa: öne çıkanlar
const kHighlights = <List<String>>[
  ['phone', 'Tamamen iOS tasarımı', 'Sayfalar, menüler, simgeler ve yeni zaman çubuğu iPhone\'un kendi tarzında.'],
  ['bell', 'Kilit ekranı bildirimleri', 'Yeni filmler, takip ettiğin dizinin yeni bölümü ve yarın çıkacak bölümler. Sunucuda Poyraz Tema eklentisi gerekir.'],
  ['grid', 'Ana ekran widget\'ı', 'Kaldığın yerden tek dokunuşla devam et.'],
  ['people', 'Birlikte izle', 'Uzaktaki biriyle aynı anda, aynı sahnede izle.'],
  ['intro', 'Yeni açılış', 'P harfi Poyraz Player yazısına dönüşür. Profil seçerken de arkada filmlerinin afişleri döner.'],
  ['language', 'Türkçe, İngilizce, Almanca', 'Uygulama ve bildirimler seçtiğin dilde.'],
];

/// "Tüm yenilikler": (grup, maddeler, dipnot)
const kAllNews = <(String, List<List<String>>, String)>[
  ('Tasarım', [
    ['phone', 'Tamamen iOS tasarımı', 'Sayfalar, menüler, simgeler ve kaydırıcılar iPhone\'un kendi tarzında.'],
    ['intro', 'Yeni açılış animasyonu', 'P harfi Poyraz Player yazısına dönüşür. Ayarlar\'dan değiştirebilir, sesini kapatabilirsin.'],
    ['snow', 'Yılbaşı animasyonu', '24 Aralık ile 3 Ocak arasında uygulama kar ve havai fişekle açılır.'],
    ['person', 'Kim izliyor ekranı', 'Profil seçerken arkada filmlerinin afişleri döner, bugün eklenen film en başta durur.'],
  ], ''),
  ('Bildirimler', [
    ['bell', 'Kilit ekranı bildirimleri', 'Yeni bir film ya da takip ettiğin dizinin yeni bölümü eklenince haber verir.'],
    ['calendar', 'Yaklaşan bölümler', 'Takip ettiğin dizinin yeni bölümü 24 saat içinde çıkacaksa hatırlatır.'],
    ['inbox', 'Bildirim merkezi', 'Sunucuna eklenenler ana sayfadaki zilde, gün gün. Bir cihazda okuduğun ötekilerde de okunmuş olur.'],
    ['sliders', 'Bildirim ayarları', 'Filmleri ve dizi bölümlerini ayrı ayrı aç ya da kapat.'],
  ], 'Kilit ekranı bildirimleri için sunucuda Poyraz Tema eklentisi gerekir.'),
  ('Duyurular', [
    ['calendar', 'Yakında sunucunda', 'Sunucu yöneticisinin duyurduğu film ve diziler, gelecekleri günle birlikte ana sayfanda.'],
    ['star', 'Bugün yayında', 'Günü gelen yapım ana sayfada öne çıkar, bildirimi afişiyle gelir.'],
    ['trailer', 'Duyurularda fragman', 'Duyurulan filmin fragmanını sunucuya gelmeden izle.'],
    ['clock', 'Ertelendi etiketi', 'Tarihi ileri alınan yapımın afişinde "Ertelendi" yazar, yeni günü bildirimle gelir.'],
    ['next', 'Yeni sezon duyuruları', 'Yeni sezon duyurulunca eski bölümleri izlemeye devam edersin.'],
  ], 'Sunucuda Poyraz Tema eklentisi gerekir.'),
  ('Ana ekran ve kütüphane', [
    ['grid', 'Ana ekran widget\'ı', 'İzlemeye devam et widget\'ı; küçük, orta ve büyük boy.'],
    ['top', 'Bugün Top 10', 'Dünyada en çok konuşulan 10 film ve 10 dizi, sende olmayanlarla birlikte. Seerr bağlı olmalı.'],
    ['order', 'Top 10 sırası', 'Arşivindeki yapım o gün listedeyse sayfasında "Filmlerde 5 numara" yazar.'],
    ['library', 'Yeni kütüphane düzeni', 'Büyük afişli ızgara; kalite rozeti, izlendi işareti ve ilerleme çubuğuyla.'],
    ['filter', 'Filtreler ve sıralama', 'Kalite, tür, yıl ve izlemediklerine göre süz; ad, tarih ya da puana göre sırala.'],
    ['sync', 'Kaldığın yer hep güncel', 'Başka cihazda izlediğin, uygulamaya dönünce hemen görünür.'],
    ['plus', 'Yeni eklenenler', '"Yeni" sıralarında yalnızca son 15 günde eklenenler var.'],
  ], ''),
  ('Oynatıcı', [
    ['sliders', 'Yeni zaman çubuğu', 'Düğmesiz, sade; sürüklerken kalınlaşır.'],
    ['trailer', 'Fragmanlar uygulamanın içinde', 'Fragman uygulamadan çıkmadan, tam ekran oynar.'],
    ['audio', 'Ses kanalları', 'Orijinal, 5.1\'e kadar ya da stereo. Kulaklıkta diyaloglar kısıksa stereo\'yu seç.'],
    ['subtitles', 'Altyazı siyah bantta', 'Geniş ekran filmlerde altyazı görüntünün üstüne binmez.'],
    ['sun', 'HDR görüntü', 'HDR filmler ekranının HDR parlaklığıyla oynar. iOS 16 ve üstü gerekir.'],
    ['night', 'Gece modu', 'Artık gerçekten çalışıyor: konuşma öne çıkar, patlamalar ve kalın sesler kısılır.'],
    ['info', 'Dosya bilgisi', 'Kodek, çözünürlük, HDR ve oynatma yöntemi.'],
  ], ''),
  ('İndirmeler', [
    ['download', 'Başka cihaza indir', 'Bir filmi iPad\'ine ya da diğer iPhone\'una da gönder, orada sıraya girsin.'],
    ['similar', 'İndirilenlerde koleksiyonlar', 'Aynı seriden filmler bir arada durur, internetsiz de sırasıyla açılır.'],
    ['retry', 'Toplu yeniden deneme', 'Başarısız indirmeleri tek dokunuşla yeniden başlat.'],
  ], ''),
  ('Birlikte', [
    ['people', 'Birlikte izle', 'Bir oda aç, arkadaşın kendi cihazından katılsın. Oynatma, duraklatma ve sarma ikinizde aynı anda olur.'],
    ['guest', 'Misafir hesabı', 'Sunucu seninse arkadaşına geçici, yalnızca izleyebilen bir hesap aç. Poyraz Tema eklentisi gerekir.'],
    ['tv', 'Uzaktan kumanda', 'Televizyonda ya da bilgisayarda açık Jellyfin\'i telefonundan yönet.'],
  ], ''),
  ('Hesap ve dil', [
    ['language', 'Türkçe, İngilizce, Almanca', 'Uygulama ve bildirimler seçtiğin dilde.'],
    ['photo', 'Profil fotoğrafı', 'Fotoğrafını uygulamadan seç ya da çek; Jellyfin\'de de görünür.'],
    ['heart', 'Destekçi paketi', 'İsteyene yeni uygulama simgeleri, renkler, ana ekranlar ve açılışlar. Hiçbir özellik ücretli değil.'],
  ], ''),
];
