# AndroMac Android bilgi mimarisi

26 Kasım 2026

Ana ekranın ilk işi Mac bağlantısını göstermek. Bağlantı için bir adım gerekiyorsa ilgili işlem durumun hemen altında. Günlük kullanımda aynı ekrandan pano geçmişi açılıyor ve eşitleme denetleniyor. Ayrıntılı seçenekler Ayarlar’da duruyor.

| Alan | Önce | Sonra |
| --- | --- | --- |
| Ana ekran | Büyük özel başlık ve bağlantı kartı. Güncelleme duyurusu pano ve eşitlemenin önüne çıkabiliyordu. | Standart Material üst çubuğu. Önce bağlantı durumu ve gerekiyorsa izin ya da kurulum adımları. Ardından pano geçmişi ve dört eşitleme anahtarı. Güncelleme kartı listenin sonunda. |
| Cihazlar | Bağlantı tek başına, Bluetooth aramaları Özellikler’in sonunda. | Bağlantı ve Mac’te aramalar aynı grupta. Mac seçme, yeniden bağlanma, otomatik bağlanma ve eşleştirmeyi kaldırma Bağlantı ekranında. |
| Eşitleme ve paylaşım | Bildirimler, pano, medya, pil, dosyalar, mesajlar ve aramalar tek Özellikler grubunda. | Bildirimler, pano, medya, pil, dosyalar ve mesajlar aynı grupta. Satırlar mevcut durumu veya işlevi kısaca açıklıyor. |
| Uygulama | İzinler, dil ve güncelleme Uygulama’da. Yardım ayrı grupta. | İzinler, dil, güncellemeler ve bağlantı yardımı aynı grupta. Yardıma ana ekrandan da erişiliyor. |
| Gelişmiş | Kurulum ve sürüm bilgisi Yardım’da. Sıfırlama ayrı, başlıksız kartta. Beta ilk güncelleme grubunda. | Kurulum rehberi, sürüm bilgisi, kaynak bağlantısı ve sıfırlama Ayarlar → Gelişmiş’te. Beta, Güncellemeler → Gelişmiş’te. Sıfırlama onayı aynı akışta. |
| Bağlantı yardımı | Canlı tanıdan sonra tek uzun sorun giderme metni. | Canlı tanıdan sonra Mac’in bulunamaması, bağlantı kopması, eksik bildirimler ve kısıtlı bildirim izni ayrı başlıklarda. |
| Listeler ve paylaşım | Uygulama filtresi kaydırılabiliyor. Pano geçmişi tek kart içinde çiziliyor. Metin paylaşımı platform diyaloğu açıyor. | İki liste de Material satırlarını ve öğe animasyonlarını kullanıyor. Boş durumda kısa bir açıklama var. Metin paylaşımı Material onayını açıyor. İptal ve ekran üstü katmandan gelen dokunuşları engelleme korunuyor. |
| Kurulum, eşleştirme ve izinler | Büyük çizim, kod kutusu ve eylem boyutları. | Daha küçük simgeler ve sistem yazı ölçeğine göre büyüyebilen metin. Yalnız alt ana eylem 56 dp. İzin satırları açıkça izin verildiğini veya hangi işlemin gerektiğini gösteriyor. |

Android Ayarlar’daki taranabilir gruplar ve ikincil satır açıklamaları Ayarlar için örnek alındı. Files by Google’daki yakın geçmiş, kategori ve ayrıntı düzeni pano geçmişini ana ekrandan doğrudan ulaşılabilir tutma kararını destekliyor. Yoğunluk için 16 dp ekran kenarı, standart Material 3 üst çubuğu, varsayılan liste satırları ve 48 dp dokunma hedefleri kullanıldı. [Android Ayarlar](https://source.android.com/docs/core/settings), [Files by Google](https://support.google.com/files/answer/9765314), [Material üst çubuk](https://developer.android.com/develop/ui/compose/components/app-bars), [Material liste satırı](https://developer.android.com/reference/kotlin/androidx/compose/material3/ListItem.composable)

Ayar anahtarları ve ayarların yazdığı tercih anahtarları korunuyor. Alt ekranlarda üst çubuktaki geri oku ve sistem geri hareketi aynı yola çıkıyor. Kurulum ekranı kendi adım göstergesini ve geri davranışını kullanıyor.
