#!/usr/bin/env python3
"""Android (TV) projesini kurar. iOS'taki gibi android/ klasörü depoda durmaz; her derlemede Flutter'ın o günkü
şablonundan üretilir, burada TV'ye göre düzenlenir. Kullanım (CI):
  python3 tool/android/kur.py        projeyi kurar
  python3 tool/android/kur.py yama   (flutter pub get'ten sonra) görüntü yüzeyi ekran çözünürlüğünü aşmasın"""
import json
import os
import pathlib
import re
import shutil
import subprocess
import sys
import time
import urllib.parse
import urllib.request

from PIL import Image

PAKET = "com.poyrazsenn.poyrazplayer.deneme"  # mağaza sürümünden ayrı kurulur
AD = "Poyraz Player"
kok = pathlib.Path(__file__).resolve().parent.parent.parent
bura = kok / "tool/android"


def calistir(*a):
    subprocess.run(a, cwd=kok, check=True)


def degistir(yol, eski, yeni):
    s = yol.read_text()
    assert eski in s, f"{yol}: {eski!r} yok"
    yol.write_text(s.replace(eski, yeni))


def yama():
    """media_kit, 4K filmi 4K'lık bir yüzeye çizer; televizyonda arayüz (ve o yüzey) 1080p gösterildiği için kutunun
    ekran kartı dört kat boşuna çalışır. Yüzey, ekranın kendi çözünürlüğüyle sınırlanır."""
    paketler = json.loads((kok / ".dart_tool/package_config.json").read_text())["packages"]

    def paket(ad):
        yer = next(p["rootUri"] for p in paketler if p["name"] == ad)
        return pathlib.Path(urllib.parse.unquote(urllib.parse.urlparse(yer).path))

    # Bütün oynatıcılar tek kilidi paylaşıyor: çipin çözücüsü takılıp bir oynatıcı cevapsız kalırsa sonrakiler de açılmıyor
    motor = paket("media_kit") / "lib/src/player/native/player/real.dart"
    s = motor.read_text()
    if "static final Lock lock = Lock();" in s:
        motor.write_text(s.replace("static final Lock lock = Lock();", "final Lock lock = Lock();"))
        print("kilit oynatıcıya özel:", motor)
    assert "\n  final Lock lock = Lock();" in motor.read_text(), "media_kit değişmiş: kilit bulunamadı"

    yol = paket("media_kit_video") / "lib/src/video_controller/android_video_controller/real.dart"
    s = yol.read_text()
    if "tvYuzey" in s:
        return print("yama zaten var:", yol)
    eski = """        final int width;
        final int height;
        if (event.rotate == 0 || event.rotate == 180) {
          width = event.dw ?? 0;
          height = event.dh ?? 0;
        } else {
          // width & height are swapped for 90 or 270 degrees rotation.
          width = event.dh ?? 0;
          height = event.dw ?? 0;
        }
"""
    yeni = """        // tvYuzey: ekrandan büyük çizme (tool/android/kur.py yama)
        final turned = !(event.rotate == 0 || event.rotate == 180);
        int width = (turned ? event.dh : event.dw) ?? 0;
        int height = (turned ? event.dw : event.dh) ?? 0;
        final tvEkran = tvui.PlatformDispatcher.instance.views.first.physicalSize;
        if (width > 0 && height > 0 && !tvEkran.isEmpty) {
          double k = 1;
          if (width * k > tvEkran.width) k = tvEkran.width / width;
          if (height * k > tvEkran.height) k = tvEkran.height / height;
          if (k < 1) {
            width = (width * k).round();
            height = (height * k).round();
          }
        }
"""
    assert s.count(eski) == 1, f"{yol}: beklenen kod yok, paket değişmiş"
    ilk = s.index("import '")
    yol.write_text(s[:ilk] + "import 'dart:ui' as tvui;\n" + s[ilk:].replace(eski, yeni))
    print("yamalandı:", yol)


if sys.argv[1:] == ["yama"]:
    yama()
    sys.exit()

shutil.rmtree(kok / "android", ignore_errors=True)
calistir("flutter", "create", "--platforms=android", "--org", "com.poyrazsenn", "--project-name", "jellyplus", ".")
(kok / "test/widget_test.dart").unlink(missing_ok=True)

# ---------- yazı tipi: iOS'taki San Francisco'ya en yakın açık yazı tipi; menü başlıkları da bunu kullansın ----------
f = kok / "assets/inter.ttf"
for deneme in range(6):
    if f.exists():
        break
    kaynak = ("https://raw.githubusercontent.com/google/fonts/main/", "https://cdn.jsdelivr.net/gh/google/fonts@main/")[deneme % 2]
    try:
        with urllib.request.urlopen(kaynak + "ofl/inter/Inter%5Bopsz,wght%5D.ttf", timeout=60) as r:
            veri = r.read()
        assert len(veri) > 500_000, "yazı tipi eksik indi"
        f.write_bytes(veri)
    except Exception as e:
        print("yazı tipi inmedi, yeniden:", e)
        time.sleep(5 * (deneme + 1))
assert f.exists(), "yazı tipi indirilemedi"
p = kok / "pubspec.yaml"
s = p.read_text()
if "family: Inter" not in s:
    aile = "".join(f"    - family: {a}\n      fonts:\n        - asset: assets/inter.ttf\n" for a in ("Inter", "CupertinoSystemText", "CupertinoSystemDisplay"))
    s = s.replace("\nflutter_launcher_icons:", f"\n  fonts:\n{aile}\nflutter_launcher_icons:", 1)
    p.write_text(s)

app = kok / "android/app"
gradle = next(x for x in (app / "build.gradle.kts", app / "build.gradle") if x.exists())
s = gradle.read_text()
s, n = re.subn(r'applicationId\s*=?\s*"[^"]+"', f'applicationId = "{PAKET}"', s)
assert n == 1, "applicationId bulunamadı"
if os.environ.get("TV_ABI") == "arm":
    # televizyonlar ARM; bazı paketlerin tek tük x86 dosyası, Intel kutuda uygulamanın yanlış kurulmasına yol açar
    s += '\nandroid { packaging { jniLibs { excludes += listOf("lib/x86/**", "lib/x86_64/**") } } }\n'
gradle.write_text(s)

# ---------- eski derleme düzeyinde kalmış paketler (screen_brightness): hepsi güncel Android arayüzüyle derlensin ----------
kok_gradle = next(x for x in (kok / "android/build.gradle.kts", kok / "android/build.gradle") if x.exists())
s = kok_gradle.read_text()
ek = """
subprojects {
    if (name != "app") {
        afterEvaluate {
            val android = extensions.findByName("android") ?: return@afterEvaluate
            val m = android.javaClass.methods
            // alanın adı Android derleme eklentisinin sürümüne göre değişiyor
            val yeni = m.firstOrNull { it.name == "setCompileSdk" && it.parameterCount == 1 }
            val eski = m.firstOrNull { it.name == "compileSdkVersion" && it.parameterCount == 1 && it.parameterTypes[0] == Int::class.javaPrimitiveType }
            val simdi = m.firstOrNull { it.name == "getCompileSdk" && it.parameterCount == 0 }?.invoke(android) as? Int ?: 0
            if (simdi < 36) (yeni ?: eski)?.invoke(android, 36)
        }
    }
}
"""
isaret = "subprojects {"
assert isaret in s, "kök derleme dosyası beklenen gibi değil"
kok_gradle.write_text(s.replace(isaret, ek.strip() + "\n\n" + isaret, 1))

# ---------- bildirim dosyası ----------
(app / "src/main/AndroidManifest.xml").write_text(f"""<manifest xmlns:android="http://schemas.android.com/apk/res/android">
    <uses-permission android:name="android.permission.INTERNET"/>
    <uses-permission android:name="android.permission.ACCESS_NETWORK_STATE"/>
    <uses-permission android:name="android.permission.WAKE_LOCK"/>
    <!-- TV'de dokunmatik yok; telefona da kurulabilsin diye leanback zorunlu değil -->
    <uses-feature android:name="android.software.leanback" android:required="false"/>
    <uses-feature android:name="android.hardware.touchscreen" android:required="false"/>
    <uses-feature android:name="android.hardware.faketouch" android:required="false"/>
    <application
        android:label="{AD}"
        android:name="${{applicationName}}"
        android:icon="@mipmap/ic_launcher"
        android:banner="@drawable/tv_banner"
        android:appCategory="video"
        android:usesCleartextTraffic="true">
        <activity
            android:name="com.poyrazsenn.jellyplus.MainActivity"
            android:exported="true"
            android:launchMode="singleTop"
            android:taskAffinity=""
            android:theme="@style/LaunchTheme"
            android:screenOrientation="landscape"
            android:configChanges="orientation|keyboardHidden|keyboard|screenSize|smallestScreenSize|locale|layoutDirection|fontScale|screenLayout|density|uiMode|navigation"
            android:hardwareAccelerated="true"
            android:windowSoftInputMode="adjustResize">
            <meta-data android:name="io.flutter.embedding.android.NormalTheme" android:resource="@style/NormalTheme"/>
            <intent-filter>
                <action android:name="android.intent.action.MAIN"/>
                <category android:name="android.intent.category.LAUNCHER"/>
                <category android:name="android.intent.category.LEANBACK_LAUNCHER"/>
            </intent-filter>
        </activity>
        <meta-data android:name="flutterEmbedding" android:value="2"/>
        <!-- eski TV kutularının ekran kartlarında daha dayanıklı olan çizim motoru -->
        <meta-data android:name="io.flutter.embedding.android.EnableImpeller" android:value="false"/>
    </application>
    <queries>
        <intent>
            <action android:name="android.intent.action.VIEW"/>
            <data android:scheme="https"/>
        </intent>
        <package android:name="com.google.android.youtube.tv"/>
    </queries>
</manifest>
""")

# ---------- ana ekrandan dönünce kumanda ----------
# Android TV 16'da uygulama arkaya gidip dönünce yön tuşları ve orta tuş uygulamaya ulaşmıyordu (geri tuşu ulaşıyordu):
# tuşlar önce ekran klavyesine sorulur, klavye kapalıyken bile onları tutuyor. Klavye açık değilken bu tuşlar klavyeye
# sorulmadan Flutter'a verilir. Günlük yalnızca denemede yazılır: adb shell setprop log.tag.PoyrazTV VERBOSE
et = app / "src/main/kotlin/com/poyrazsenn/jellyplus/MainActivity.kt"
assert "FlutterActivity" in et.read_text(), "MainActivity beklenen yerde değil"
et.write_text("""package com.poyrazsenn.jellyplus

import android.content.Context
import android.graphics.Color
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.util.Log
import android.view.Gravity
import android.view.KeyEvent
import android.view.Surface
import android.view.SurfaceHolder
import android.view.SurfaceView
import android.view.View
import android.view.WindowInsets
import android.view.inputmethod.InputMethodManager
import android.widget.FrameLayout
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.android.RenderMode
import io.flutter.embedding.android.TransparencyMode
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import kotlin.math.min
import kotlin.math.roundToInt

private fun yaz(ne: () -> String) {
    if (Log.isLoggable("PoyrazTV", Log.VERBOSE)) Log.v("PoyrazTV", ne())
}

class MainActivity : FlutterActivity() {
    private val film = Film(this)

    // Film arayüzün arkasındaki kendi katmanında oynar; arayüz katmanı saydam olmazsa görünmez
    override fun getRenderMode(): RenderMode = RenderMode.surface
    override fun getTransparencyMode(): TransparencyMode = TransparencyMode.transparent

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        film.bagla(flutterEngine.dartExecutor.binaryMessenger)
    }

    override fun setContentView(view: View?) {
        val kutu = TusKutusu(this).apply { addView(view) }
        film.kutu = kutu
        super.setContentView(kutu)
    }

    // Flutter arkaya geçerken görünümünü gizler; dönüşte Android'in odağı boşta kalmasın
    private fun odakla() {
        val v = findViewById<View>(FLUTTER_VIEW_ID) ?: return
        if (!v.hasFocus()) v.requestFocus()
    }

    override fun dispatchKeyEvent(event: KeyEvent): Boolean {
        yaz { "etkinlik ${event.keyCode}/${event.action}" }
        odakla()
        return super.dispatchKeyEvent(event)
    }

    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        yaz { "pencere $hasFocus" }
        if (hasFocus) odakla()
    }
}

class TusKutusu(c: Context) : FrameLayout(c) {
    private val klavye = c.getSystemService(InputMethodManager::class.java)

    // Geri tuşuyla kapatılan klavye, metin kutusu hâlâ yazıya açıkken de kapalıdır; bunu ancak Android 11 ve sonrası söyler
    private fun klavyeAcik() = klavye.isAcceptingText &&
        (Build.VERSION.SDK_INT < 30 || rootWindowInsets?.isVisible(WindowInsets.Type.ime()) != false)

    override fun dispatchKeyEventPreIme(event: KeyEvent): Boolean {
        val acik = klavyeAcik()
        yaz { "klavyeden önce ${event.keyCode}/${event.action} yazı=${klavye.isAcceptingText} klavye=$acik" }
        if (!acik && event.keyCode in KeyEvent.KEYCODE_DPAD_UP..KeyEvent.KEYCODE_DPAD_CENTER) {
            dispatchKeyEvent(event)
            return true
        }
        return super.dispatchKeyEventPreIme(event)
    }
}

/**
 * Filmin katmanı (lib/tv_video.dart → TvSurface). Çipin çözücüsü kareleri bu görünümün yüzeyine kendisi çizer, sistem de
 * ayrı bir ekran katmanı olarak gösterir: kare ne işlemciden ne ekran kartından geçer. Yalnızca film açıkken vardır.
 */
class Film(private val baglam: Context) : SurfaceHolder.Callback, MethodChannel.MethodCallHandler {
    var kutu: FrameLayout? = null
    private var kanal: MethodChannel? = null
    private val sira = Handler(Looper.getMainLooper())
    private var kat: SurfaceView? = null
    private var adres = 0L
    private var oran = 16.0 / 9
    private var hiz = 0f

    fun bagla(m: BinaryMessenger) {
        kanal = MethodChannel(m, "poyraz_film").also { it.setMethodCallHandler(this) }
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "ac" -> {
                oran = call.argument<Double>("oran") ?: oran
                hiz = (call.argument<Double>("hiz") ?: 0.0).toFloat()
                kutu?.let { k ->
                    if (kat == null) {
                        k.setBackgroundColor(Color.BLACK) // geniş ekran filmin üstündeki ve altındaki bant
                        val v = SurfaceView(baglam)
                        kat = v
                        v.holder.addCallback(this)
                        k.addView(v, 0, FrameLayout.LayoutParams(1, 1, Gravity.CENTER))
                    }
                }
                yerlestir()
                kareHizi()
                result.success(adres)
            }
            "oran" -> {
                oran = call.arguments as Double
                yerlestir()
                result.success(null)
            }
            "kapat" -> {
                kat?.let { kutu?.removeView(it) }
                kat = null
                kutu?.background = null
                birak()
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    /** Görüntüyü oranını bozmadan ekrana sığdırır */
    private fun yerlestir() {
        val k = kutu ?: return
        val v = kat ?: return
        if (k.width == 0 || oran <= 0) return
        var en = min(k.width.toDouble(), k.height * oran)
        var boy = en / oran
        // 1918×802 gibi bir filmde kenarda bir iki noktalık şerit kalmasın
        if (k.width - en < 4) en = k.width.toDouble()
        if (k.height - boy < 4) boy = k.height.toDouble()
        val p = v.layoutParams
        if (p.width == en.roundToInt() && p.height == boy.roundToInt()) return
        p.width = en.roundToInt()
        p.height = boy.roundToInt()
        v.layoutParams = p
        yaz { "film katmanı ${p.width}x${p.height}" }
    }

    /** Televizyon filmin kare hızına geçebilsin; geçip geçmeyeceğine sistemin "kare hızını eşleştir" ayarı karar verir */
    private fun kareHizi() {
        val y = kat?.holder?.surface ?: return
        if (hiz <= 0 || !y.isValid) return
        try {
            if (Build.VERSION.SDK_INT >= 31) {
                y.setFrameRate(hiz, Surface.FRAME_RATE_COMPATIBILITY_FIXED_SOURCE, Surface.CHANGE_FRAME_RATE_ALWAYS)
            } else if (Build.VERSION.SDK_INT >= 30) {
                y.setFrameRate(hiz, Surface.FRAME_RATE_COMPATIBILITY_FIXED_SOURCE)
            }
        } catch (e: Exception) {
            yaz { "kare hızı: $e" }
        }
    }

    override fun surfaceCreated(holder: SurfaceHolder) {
        adres = Adres.al(holder.surface)
        yaz { "film katmanı hazır $adres" }
        kareHizi()
        kanal?.invokeMethod("yuzey", adres)
    }

    override fun surfaceChanged(holder: SurfaceHolder, format: Int, width: Int, height: Int) {
        yaz { "film katmanı değişti ${width}x$height" }
    }

    override fun surfaceDestroyed(holder: SurfaceHolder) {
        yaz { "film katmanı gitti $adres" }
        birak()
        kanal?.invokeMethod("yuzey", 0L)
    }

    private fun birak() {
        val eski = adres
        adres = 0
        // motor eski katmanı bir süre daha kullanıyor olabilir (media_kit da 5 saniye bekler)
        if (eski != 0L) sira.postDelayed({ Adres.ver(eski) }, 5000)
    }
}

/** Yüzeyin oynatma motoruna verilen adresi; media_kit'in kendi yardımcısıyla alınır (kütüphanesinin parçası) */
private object Adres {
    private val sinif = Class.forName("com.alexmercerind.mediakitandroidhelper.MediaKitAndroidHelper")
    private val yeni = sinif.getDeclaredMethod("newGlobalObjectRef", Any::class.java).apply { isAccessible = true }
    private val sil = sinif.getDeclaredMethod("deleteGlobalObjectRef", java.lang.Long.TYPE).apply { isAccessible = true }

    fun al(y: Surface): Long = try {
        yeni.invoke(null, y) as Long
    } catch (e: Throwable) {
        Log.e("PoyrazTV", "yüzey adresi", e)
        0L
    }

    fun ver(a: Long) {
        try {
            sil.invoke(null, a)
        } catch (e: Throwable) {
            Log.e("PoyrazTV", "yüzey adresi", e)
        }
    }
}
""")

# ---------- açılış zemini koyu: beyaz parlama olmasın ----------
res = app / "src/main/res"
# Android 12+ uygulama açılırken kendi ekranını gösterir: beyaz daire yerine koyu zeminde P
acilis31 = """
        <item name="android:windowSplashScreenBackground">@color/zemin</item>
        <item name="android:windowSplashScreenIconBackgroundColor">@color/zemin</item>
        <item name="android:windowSplashScreenAnimatedIcon">@drawable/acilis</item>"""
# defaultFocusHighlightEnabled: kumanda kullanılınca Android ekranın çevresine kendi çerçevesini çiziyor
for d in ("values", "values-night", "values-v31", "values-night-v31"):
    ek = acilis31 if d.endswith("v31") else ""
    (res / d).mkdir(exist_ok=True)
    (res / d / "styles.xml").write_text(f"""<?xml version="1.0" encoding="utf-8"?>
<resources xmlns:tools="http://schemas.android.com/tools">
    <style name="LaunchTheme" parent="@android:style/Theme.Black.NoTitleBar">
        <item name="android:windowBackground">@color/zemin</item>
        <item name="android:defaultFocusHighlightEnabled" tools:targetApi="26">false</item>{ek}
    </style>
    <style name="NormalTheme" parent="@android:style/Theme.Black.NoTitleBar">
        <item name="android:windowBackground">@color/zemin</item>
        <item name="android:defaultFocusHighlightEnabled" tools:targetApi="26">false</item>
    </style>
</resources>
""")
(res / "values/colors.xml").write_text('<?xml version="1.0" encoding="utf-8"?>\n<resources><color name="zemin">#0B0B0D</color></resources>\n')

# ---------- simge ve TV ana ekranındaki afiş ----------
shutil.copytree(bura / "res", res, dirs_exist_ok=True)
simge = Image.open(kok / "assets/icon.png").convert("RGB")
for ad, px in (("mdpi", 48), ("hdpi", 72), ("xhdpi", 96), ("xxhdpi", 144), ("xxxhdpi", 192)):
    d = res / f"mipmap-{ad}"
    d.mkdir(exist_ok=True)
    simge.resize((px, px), Image.LANCZOS).save(d / "ic_launcher.png")
# Android 8+: simgenin biçimini sistem keser; zemin ve işaret ayrı verilir (yoksa beyaz daire içine konuyor)
d = res / "mipmap-anydpi-v26"
d.mkdir(exist_ok=True)
(d / "ic_launcher.xml").write_text("""<?xml version="1.0" encoding="utf-8"?>
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
    <background android:drawable="@color/zemin"/>
    <foreground android:drawable="@drawable/acilis"/>
</adaptive-icon>
""")

# ---------- imza: deneme anahtarı (şablon sürüm derlemesini "debug" anahtarıyla imzalar) ----------
ev = pathlib.Path.home() / ".android"
ev.mkdir(exist_ok=True)
shutil.copy(bura / "deneme.keystore", ev / "debug.keystore")
print("Android projesi hazır:", PAKET)
