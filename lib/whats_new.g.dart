// OTOMATİK ÜRETİLDİ: tool/gen_whats_new.py, RELEASE_NOTES.md'den. Elle düzenleme;
// sürüm notlarını RELEASE_NOTES.md'de yaz, derleme bu dosyayı yeniden üretir.

/// [simge anahtarı, başlık, açıklama]
const kWhatsNew = <List<String>>[
  ['bell', 'Bildirim merkezi', 'Ana sayfanın sağ üstünde zil. Sunucuna yeni film ya da bölüm eklenince turuncu sayıyla haber verir. Bildirimler "Bugün, Dün, Bu hafta" diye gruplanır; aynı gün eklenen bölümler tek satırda ("Reacher: 3 yeni bölüm"). Dokununca sayfası açılır, sola kaydırınca silinir. Okundu bilgisi Jellyfin\'de saklanır: iPhone\'da okuduğun iPad\'de de okunmuş olur.'],
  ['grid', 'Yeni kütüphane düzeni', 'Filmler, Diziler ve Listem artık büyük başlıklı, dikey afişli bir ızgara. Başlığa dokununca kütüphaneler arasında geçersin. Afişlerde 4K/HD/SD rozeti, izlediklerinde yeşil tik, yarım kalanlarda ilerleme çubuğu var.'],
  ['filter', 'Filtreler ve sıralama', '"Filtreler" düğmesiyle içerik (film/dizi), kalite (4K/HD), izlemediklerim, yıl ve tür seçebilirsin; sıralama kapsülüyle ad, eklenme, yıl ya da puana göre sıralarsın.'],
];
