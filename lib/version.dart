/// Uygulama sürümü. Yeni sürüm uyarısı, "Yenilikler" penceresi ve GitHub sürüm etiketi bunu kullanır.
const kVersion = '4.0.0-beta.5.2';

/// App Store / TestFlight derlemesi mi (`--dart-define=STORE=true`).
/// Bu derlemede GitHub'a bakan güncelleme uyarısı ve SideStore yönlendirmeleri kapalıdır:
/// güncellemeleri App Store ve TestFlight kendisi yapar (Apple kuralı).
const kStore = bool.fromEnvironment('STORE');
