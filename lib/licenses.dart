import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Oynatıcının kütüphanesiyle (libmpv) gelen bileşenlerin lisansları. Paketlerinkini Flutter kendisi toplar,
/// bunlar elle eklenir; hepsi Ayarlar → Açık kaynak lisansları'nda görünür.
/// Kaynak kodu ve derleme betikleri: https://github.com/getmydia/libmpv-darwin-build (etiket v0.7.3-mydia.5)
const _parts = [
  (['mpv', 'libplacebo', 'FriBidi', 'uchardet'], 'lgpl-2.1'),
  (['FFmpeg'], 'lgpl-3.0'),
  (['MoltenVK', 'shaderc', 'SPIRV-Tools', 'SPIRV-Cross', 'Mbed TLS'], 'apache-2.0'),
  (['libass'], 'libass'),
  (['dav1d'], 'dav1d'),
  (['FreeType'], 'freetype'),
  (['HarfBuzz'], 'harfbuzz'),
  (['libpng'], 'libpng'),
  (['libxml2'], 'libxml2'),
];

const kLibSource = 'https://github.com/getmydia/libmpv-darwin-build';

void registerLicenses() => LicenseRegistry.addLicense(() async* {
      for (final (names, file) in _parts) {
        yield LicenseEntryWithLineBreaks(names, '$kLibSource\n\n${await rootBundle.loadString('assets/lisans/$file.txt')}');
      }
    });
