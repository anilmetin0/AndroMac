# AndroMac rehberi

[Kurulum](#kurulum) · [Eşleştirme](#eşleştirme) · [Evden uzaktayken](#evden-uzaktayken) · [Özellikler](#özellikler) · [Ayarlar](#ayarlar) · [Sorun giderme](#sorun-giderme)

English: [GUIDE.md](GUIDE.md)

## Kurulum

İki uygulama da [yayın sayfasında](https://github.com/anilmetin0/AndroMac/releases/latest). Mac
uygulaması Apple çipi ister, Intel Mac'lerde çalışmaz. Aynı APK, Android 10 ve üstü her telefonda
çalışır.

### Mac, macOS 14 Sonoma ve üstü

[Homebrew](https://brew.sh) ile. Tap bu deponun içinde olduğu için URL ile eklenir ve Homebrew
ona güvenmeni ister:

```bash
brew tap anilmetin0/andromac https://github.com/anilmetin0/AndroMac
brew trust anilmetin0/andromac
brew install --cask andromac    # yeni sürümleri erken denemek için andromac@beta
```

Homebrew olmadan: `AndroMac-<sürüm>-macOS-arm64.dmg` dosyasını indir, aç, `AndroMac.app`'i
**Uygulamalar**'a sürükle.

İlk açılışta:

1. Bu Mac'te AndroMac 1.x kullandıysan Anahtar Zinciri sorusunda Mac'inin parolasını yazıp **Her Zaman İzin
   Ver** de. Reddedersen AndroMac'i yeniden başlatıp izin verene kadar telefonlar bağlanamaz.
2. Yerel Ağ sorusuna **İzin ver** de. Verilmezse telefon Mac'i bulamaz. [Karşılama
   penceresi](#karşılama-ve-kurulum) de bunu ister.
3. AndroMac Dock'ta değil, menü çubuğunda durur. Paneli açmak için simgesine tıkla: bir Mac ve önünde telefon.
   Simgedeki telefon, seninki bağlıyken dolu, uzaktayken boştur, şarj olurken üzerinde şimşek görünür.
4. İsteğe bağlı: Ayarlar → Genel → **Girişte başlat**.

### Android 10 ve üstü

Telefonda [yayın sayfasını](https://github.com/anilmetin0/AndroMac/releases/latest) aç,
`AndroMac-<sürüm>-android.apk` dosyasına dokun ve Android sorduğunda tarayıcından kuruluma izin
ver. Google Play Protect dosya için uyarabilir ya da onu engelleyebilir, çünkü Google Play dışından gelip bildirimleri
ve mesajları okuyabilen uygulama azdır. Yalnızca dosyayı bu depodan ya da sitesinden aldıysan devam et. Devam etme
seçeneği yoksa aşağıdaki gibi Mac'ten kur.
Samsung telefon dosyayı kabul etmezse **Ayarlar → Güvenlik ve gizlilik** içinden **Otomatik Engelleyici**'yi
kapat, kur, sonra yeniden aç.

Google Play sürümünde mesajlar, arama geçmişi, kendiliğinden kopyalama, **Diğer uygulamaların üzerinde göster**
ve uygulama içinden güncelleme yoktur. Bunlar için sitedeki sürümü üzerine kur; eşleşme kalır.

Mac'ten, telefon adb ile bağlıyken ve [GitHub CLI](https://cli.github.com) kuruluyken:

```bash
gh release download --repo anilmetin0/AndroMac --pattern '*-android.apk'
adb install AndroMac-*-android.apk
```

Sonra AndroMac'i aç. [Kurulum](#karşılama-ve-kurulum) izinleri adım adım ister:

1. Zorunlu bir izin eksikken ana ekranın üstünde onu gösteren bir kart çıkar. Bir satıra dokununca
   ilgili sistem ekranı açılır. Çarpı, başka bir izin eksilene kadar kartı gizler. Tam liste
   Ayarlar → İzinler'de; Zorunlu, Önerilir ve İsteğe bağlı diye gruplanır:
   - **Yerel ağ erişimi**, Android 17 ve üstünde zorunlu. Verilmezse telefon Mac'i bulamaz, ona
     bağlanamaz. Android bunu Yakındaki cihazlar altında gösterir.
   - **AndroMac bildirimleri**, Android 13 ve üstünde zorunlu; uygulamanın kendi bildirimleri için.
   - **Bildirim erişimi**, zorunlu; bildirim aktarımı ve çalan müzik bilgisi için.
   - **Sınırsız pil kullanımı**, önerilir; ekran kapalıyken Android bağlantıyı kesmesin diye.
   - **Mac'te aramalar**, isteğe bağlı; telefonun [aramalar](#bluetooth-aramaları) için Mac ile
     Bluetooth üzerinden eşleşmesini sağlayan Yakındaki cihazlar izni. Android 12 ve üstü.
   - **Rahatsız Etmeyin erişimi**, isteğe bağlı; Mac'in telefonu sessize alabilmesi için.
   - **Diğer uygulamaların üzerinde göster**, isteğe bağlı; Mac telefonun panosunu istediğinde
     bildirime dokunman gerekmesin diye.
2. Android 13 ve üstünde, dosyadan kurulan uygulamalarda bildirim erişimi anahtarı gri görünür.
   Bir kez açmayı dene, sonra **Ayarlar → Uygulamalar → AndroMac → ⋮ → Kısıtlı ayarlara izin ver**
   yolunu izleyip tekrar dene. ⋮ yoksa bu sayfayı telefonun Ayarlar'ından kendin aç.

[Obtainium](https://github.com/ImranR98/Obtainium) APK'yı yayın sayfasından kurup güncelleyebilir.
Uygulama olarak `https://github.com/anilmetin0/AndroMac` adresini ekle ya da telefonda
[obtainium://add/github.com/anilmetin0/AndroMac](obtainium://add/https://github.com/anilmetin0/AndroMac)
bağlantısını aç. Obtainium kararlı sürümleri izler. Beta sürümler için bunun yerine
uygulamanın güncelleme ayarlarında **Beta sürümler**'i aç.

### Karşılama ve kurulum

Telefondan mı başladın? Telefon bir Mac görene kadar son adımda ve ana ekranda **Mac'ine
AndroMac'i kur** satırı, Mac'te açacağın adresi gösterir. Dokunursan bağlantıyı kendine
gönderebilirsin.

Her uygulama, henüz eşleşmesi yokken bir kez kısa bir kurulum açar. **Atla** kurulumu her
adımda bırakır; atladığın izinler Ayarlar'da durur.

Mac'te ekranın ortasında bir karşılama penceresi açılır. Uygulamayı telefona indiren bir QR koduyla
başlar, sonra sırasıyla **Erişime izin ver**
(Bildirimler, Yerel Ağ, aramalar için Bluetooth ve Mikrofon),
**Tercihlerin** (her yerden erişim, oturum açınca başlama, otomatik güncelleme), **Telefonunu bağla**,
**Aramalar Mac'te** ve bir özet gelir. macOS bu sayfadan önce bir şey sormaz: alttaki
**İzin ver** soruları sırayla getirir, satırdaki yalnızca o izni ister ya da ilgili Sistem Ayarları
bölmesini açar. Yeniden açmak için Ayarlar → Genel →
**Kurulum rehberi**.

Telefonda kurulum bir karşılamayla başlar, sonra **Gerekli izinler**, **Bağlantı açık kalsın** ve **İsteğe
bağlı** (aramalar, SMS, son aramalar ve kişiler, Rahatsız Etmeyin erişimi, Diğer uygulamaların üzerinde
göster, Erişilebilirlik) ve **Tercihlerin** gelir, en sonda **Mac'ine bağlan** var. **İzin ver** sayfadaki izinleri sırayla ister,
bitince sonraki sayfaya geçer; bir ayar ekranından açmadan dönersen orada durur. Tüm izinleri verilmiş bir adım atlanır. Yeniden açmak için
Ayarlar → Yardım ve hakkında → **Kurulum rehberi**.

### Güncellemeler

İki uygulama da günde bir kez güncelleme denetler ve bulduğunu kendisi kurabilir. İki tarafta da
**Ayarlar → Güncellemeler**'de **Güncellemeleri denetle** (her gün, her hafta, her ay ya da hiçbir zaman), **Güncellemeleri otomatik kur** ve **Beta
sürümler** var. **Beta sürümler**'i bir tarafta değiştirmek, bağlıyken diğer taraftakini de
değiştirir. Mac'te ayrıca **Şimdi denetle** düğmesi var. Telefonda tek bir düğme, bekleyen işe
göre denetler, indirir ya da kurar. Yeni sürüm **Şimdi kur**, **Sonra** ve **Bu sürümü atla**
seçenekleriyle önerilir.

Uygulama kurmadan önce indirdiği dosyayı yayınlanan dosyayla karşılaştırır,
farklıysa durur. Mac kendini değiştirip yeniden başlar. Telefonda Android'in kurucusu onay ister.
Homebrew ile kurulan Mac `brew upgrade` ile güncellenir.

Güncelleme denetimi ve indirme GitHub'a gider. Geri kalan her şey telefonunla Mac'in arasında
kalır. Elle güncellemeyi tercih edersen denetimi Ayarlar → Güncellemeler'den kapatabilirsin.

## Eşleştirme

1. Mac'te AndroMac'i aç. Telefonla Mac'in aynı Wi-Fi ağında olduğundan emin ol.
2. Telefonda **Eşleştir**'e dokun. Telefon ağda bulduğu Mac'leri adı ve IP adresiyle listeler.
   Kendi Mac'ini seç. Listede yoksa **Yeniden ara**'ya dokun.
3. Mac'in eşleştirme penceresi telefonun IP adresini gösterir. İki ekranda da aynı
   6 hane çıkar. Aynıysa ikisinde de onayla, değilse reddet.

Sonrasında ağ geri geldiğinde telefon kendi başına yeniden bağlanır.

Eşleştirilmemişken iki uygulama da kısa bir kontrol listesi gösterir; hangi adımın takıldığını
oradan görürsün:

| Adım | Telefonda | Mac'te |
|---|---|---|
| Mac'te uygulama açık mı | `Mac ağda görüldü` ya da `bulunamadı` | `Bu Mac ağda görünüyor` |
| Aynı ağ | `Telefon: 192.168.1.42` | `Bu Mac: 192.168.1.5` |
| Eşleştirme | `Hazır` ya da `Önceki adımları tamamla` | Telefon bekleniyor |

Yine de bağlanmıyorsa listenin altındaki **Bağlanamıyorum** canlı tanı ekranını açar: telefonun
adresi, Mac'in görülüp görülmediği, bağlantı durumu, uygulama sürümü ve sık sorunlara çözümler.
Mac'te Ayarlar → Gelişmiş, Mac'in adını ve adresini gösterir.

Mac'teki eşleştirme penceresi her zaman **Reddet** seçili açılır; bir telefon ancak sen
**Eşleştir**'e tıklayınca eşleşir.

### Evden uzaktayken

Önce aynı Wi-Fi ağında eşleştir. Sonra Mac’e başka bir ağdan ulaşmanın iki yolu var. Çoğu kişiye hazır bağlantı
yeter. Tailscale’i zaten kullanıyorsan ya da Mac’inde 14.5’ten eski bir macOS varsa Tailscale daha uygun. İkisi
birden açık olabilir: telefon o zaman önce VPN’i dener.

#### Hazır bağlantı

Her yerden erişimi aç ve telefon evde bir kez bağlansın: Mac’te
**Ayarlar → Telefonlar → Evden uzaktayken** altında ya da telefonda. Öteki cihaz da aynı ayara geçer. Bundan sonra telefon mobil veride ya da başka bir Wi-Fi’da Mac’i
bulur. Bunun için macOS 14.5 ya da üstü ve 64 bit işlemcili bir telefon gerekir;
telefonların neredeyse hepsi öyledir.

Uyuyan Mac’e ulaşılamaz. Aynı sayfadaki **Güç bağlıyken Mac’i uyanık tut**, Mac fişe takılıyken kendi
kendine uyumasını önler. Kapağı kapatınca yine uyur.

İki cihazı [iroh](https://www.iroh.computer) bağlar; ağlar izin veriyorsa doğrudan, vermiyorsa kendi
sunucularından biri üzerinden. Bu sunucular iki tarafın internet adresini ve ne kadar veri gittiğini görür.
İçeriği okuyamaz: AndroMac’in eşleştirme anahtarlarıyla yaptığı şifreleme bunun içinde sürer. Ayar kapalıyken,
ki varsayılan budur, AndroMac bu sunuculara hiç bağlanmaz. Mobil veride dosyalar ve resimler kotandan gider.
Ekran yansıtma için telefon ve Mac aynı ağda olmalı.

#### Tailscale ya da başka bir VPN

Adımlar iki uygulamada da aynı sayfada:

1. Tailscale’i telefona ve Mac’e kur, ikisinde de aynı hesapla giriş yap. Kendi kurduğun başka bir VPN de olur.
2. İki tarafta da VPN açıkken bir kez bağlan. Telefon Mac’in VPN adresini kendisi öğrenir.
3. Evden çık. VPN açık ve Mac uyanıkken telefon Mac’i bulur.

İnternete hiçbir şey açılmaz, AndroMac’in kendi şifrelemesi VPN’in içinde de sürer.

Yeni bir Tailscale hesabında başka ayar gerekmez. Telefon yine de bağlanmıyorsa şunlara bak:

- Mac’te Tailscale ayarlarındaki **Allow incoming connections** açık olmalı. Varsayılan olarak açıktır.
- Telefonda Tailscale → **App-based split tunneling** listesinde AndroMac seçili olmamalı.
- İki cihazın oturumu da açık olmalı. Tailscale bir süre sonra cihazların oturumunu kapatır; uzun bir
  yolculuktan önce [Machines sayfasında](https://console.tailscale.com/admin/machines) ikisi için de
  **Disable Key Expiry**’yi seç.
- Tailscale’in erişim kurallarını değiştirdiysen telefonun Mac’e ulaşmasına izin verdiklerinden emin ol.

Adresi telefona kendin de verebilirsin. Mac’te **Ayarlar → Telefonlar → Evden uzaktayken → VPN bağlanmıyorsa**
altında VPN adresini bağlantı noktasıyla birlikte kopyala.
Telefonda **Ayarlar → Gelişmiş → Mac’in adresi** alanına yapıştır ve **Kaydet**’e dokun. MagicDNS
adını da girebilirsin. IPv6 adresine bağlantı noktası eklemek için `[adres]:port` biçimini kullan.
Otomatik adres bulmaya dönmek için alanı boş bırak.

### Birden fazla Mac

Bir telefon birden fazla Mac ile eşleşebilir, aynı anda bunlardan birine bağlıdır. Her birini
telefonda Ayarlar → Bağlantı'daki **Başka bir Mac eşleştir** ile ekle. Kayıtlı Mac'ler de orada
listelenir; birine dokununca ona geçersin, yeniden kod gerekmez.

Ev ve iş arasında kendiliğinden geçer: başka bir kayıtlı Mac'in ağına girince telefon ona bağlanır.
Kullandığın Mac'in ağındayken, o Mac uyusa bile onu bekler. Bir Mac yokken paylaştığın dosya o Mac'i
bekler, başkasına gitmez.

### Bağlı kalma

Telefon, ikisi aynı ağda ya da VPN'deyken Mac'e kendiliğinden bağlanır. Bağlantı
koparsa hemen yeniden dener, sonra pili korumak için giderek daha seyrek dener. **Bağlantıyı kes** telefonu, iki
taraftan birinde **Bağlan**'ı seçene ya da AndroMac'i, telefonu veya Mac'i yeniden başlatana kadar uzak tutar.
Telefonda ana ekranda, bildirimde ve Hızlı Ayarlar'da, Mac'te telefonun **…** menüsünde bulunur. Yalnızca sen
isteyince bağlansın istiyorsan **Otomatik bağlan**'ı kapat: telefonda Ayarlar → Bağlantı, Mac'te Ayarlar →
Telefonlar. Bir telefonu bu Mac'le
artık kullanmayacaksan Ayarlar → Telefonlar'dan unut.

## Özellikler

| Özellik | Yön | Ne yapar |
|---|---|---|
| Pil | Telefondan Mac'e | Seviye, şarj durumu, kalan süre ve sıcaklık. Telefon uzaktayken son seviye ve sürenin geri kalanı görünmeye devam eder. Menü çubuğunda isteğe bağlı yüzde; seviye Ayarlar → Telefonlar'da seçtiğin eşiğin altına düşünce bir uyarı. |
| Pano | Mac'ten telefona | Kopyaladıkça gider (Pano sayfasındaki ayarlar düğmesi) ya da pano geçmişindeki Telefona gönder ile elle. Telefon arka planda panoya yazamıyorsa Panoya kopyala düğmeli bir bildirim gösterir. Parola yöneticisinin gizli işaretlediği metin hiç gönderilmez. |
| Pano | Telefondan Mac'e | Paneli açtığında Mac ister. Telefonda AndroMac'i açtığında da gider. Kendin göndermek için Hızlı Ayarlar karesi, bildirimdeki düğme ve paylaşım menüsü var. Paylaşım menüsünden gönderdiğin bağlantı Mac'in tarayıcısında da açılır; bunu Pano sayfasının ayarlarından kapatabilirsin. Bkz. [neden böyle çalışıyor](#telefonun-panosu-neden-isteniyor). |
| Pano geçmişi | Mac | İki taraftan son 50 kayıt. Arama, tıklayınca kopyalama, sağ tıkla telefona geri gönderme. × ya da sola kaydırma bir kaydı temizler. |
| Bildirimler | Telefondan Mac'e | Uygulamanın kendi simgesiyle Bildirim Merkezi'ne düşer. Yanıt dahil eylemlerini Mac'ten kullanabilirsin. Telefonda temizlediğin Mac'te de temizlenir; Mac'te temizlediğin telefonda kalır. |
| Ana anahtarlar | İki yön | Bildirimler, pano, medya, Canlı Etkinlikler, telefonun pili, dosyalar ve her yerden erişim hangi cihazda açılıp kapatılırsa ötekinde de değişir; öteki o an bağlı değilse bağlanınca. İkinci bir telefon ya da Mac eşleşince her cihaz kendi ayarını korur. |
| Uygulama başına ayar | İki yön | Tamamı, Yalnız uygulama adı ya da Hiçbir şey; iki cihazdan da ayarlanır. Yalnız uygulama adı, bildirim geldiğini gösterir; başlık ve metin telefonda kalır. Uygulamanın çaldığı parça Mac'te yalnızca Tamamı seçiliyken görünür. |
| Canlı Etkinlikler | Telefondan Mac'e | Telefonda süren zamanlayıcı, yol tarifi ve teslimatlar, sürdükleri sürece menü çubuğunda. Bkz. [Canlı Etkinlikler](#canlı-etkinlikler). |
| Eleme | Telefon | Grup özetleri, diğer kalıcı bildirimler ve sessiz bildirimler atlanır. İstersen bildirimler yalnızca telefon kilitliyken gönderilir. |
| Bildirim geçmişi | Mac | Aranabilir son 200 kayıt, yalnızca Mac'te. |
| Medya | İki yön | Telefonda çalanın başlığı, sanatçısı ve uygulaması; Mac'ten önceki, oynat/duraklat ve sonraki. Mac'in kendi Şu An Çalınan bölümünde de görünür; çalarken ve duraklattıktan sonra bir dakika boyunca Denetim Merkezi ve medya tuşları onu kontrol eder. Mac'te Müzik ya da Spotify'da çalan şarkı da telefonun kendi medya denetimlerinde aynı düğmelerle, karıştırma ve yinelemeyle, süresiyle ve Müzik'teyse kapağıyla görünür. Çalarken telefonun ses tuşları Mac'in sesini değiştirir. Telefonda **Ayarlar → Medya**'da her biri için bir anahtar var. |
| Telefonu bul | Mac'ten telefona | Telefon en fazla 30 saniye alarm sesiyle çalar ve titrer. "Buldum", ikinci bir basış ya da süre dolması durdurur. |
| Aramalar | İki yönlü | Mac penceresinin Aramalar sayfasında (⌘⇧K) son aramalar, kişiler ve tuş takımı. Son 200 arama, en çok 5.000 kişi. Telefonda Ayarlar → Aramalar'dan açılana kadar kapalı. Mac'te hiçbir şey saklanmaz. Bkz. [Bluetooth aramaları](#bluetooth-aramaları). |
| Telefon denetimleri | Mac'ten telefona | Panelden zil modu (zil, titreşim, sessiz) ve medya ses düzeyi, bir de test bildirimi. Sessize almak telefonda Rahatsız Etmeyin erişimi ister. |
| Dosyalar | İki yön | Telefonda paylaşım menüsünden, dosya adlarını onaylayarak; Mac'te dosyaları panele bırakarak. Karşı taraf bağlı değilken gönderilen dosyalar bekler, bağlanınca gider. Dosyalar sorulmadan kabul edilir; önce sorulsun istersen otomatik kabulü kapat. Dosyalar, Dosyalar sayfasının ayarlarında seçtiğin klasöre (varsayılan İndirilenler) iner, gelince denetlenir ve kendiliğinden açılmaz. |
| Mesajlar | İki yönlü | SMS konuşmaları Mac penceresinin Mesajlar sayfasında (⌘⇧M ya da telefon kartındaki mesaj düğmesi): en son 50 konuşma, her birinin son 200 mesajı, telefon üzerinden yanıt ve yeni mesaj. Yalnızca SMS; MMS, RCS ve sohbet uygulamaları yok. Telefonda Ayarlar → Mesajlar'dan açılana kadar kapalı. Mac'te hiçbir şey saklanmaz. |
| Birden fazla telefon | Mac | Aynı anda birden fazla telefon bağlanabilir. Panel onları sekme olarak gösterir. Her birinin bağlantısı ayrı kesilebilir, her birinin kendi pano anahtarı var. Ayarlar → Telefonlar her telefonu IP adresi ve en son ne zaman görüldüğüyle listeler; unutma da oradan yapılır. |
| Birden fazla Mac | Telefon | Telefon birden fazla Mac'i hatırlar. Ağ değişince kendiliğinden, istersen Ayarlar → Bağlantı'dan geçiş yapar. |
| Doğrulama kodları | Mac | Bildirimde tek kullanımlık kod varsa Mac bildiriminde **Kodu doldur** düğmesi çıkar, panel de kod için bir kopyalama düğmesi gösterir. **Bildirimdeki düğme** Seçenekler menüsüne ayarlıysa bildirimde **Kodu kopyala** da olur. Kodu doldur, kodu imlecin bulunduğu alana yazar. [Trackpad ve klavyeyle](#maci-telefondan-kontrol-etme) aynı macOS iznini ister; izin verene kadar kod kopyalanır ve AndroMac izne giden yolu gösterir. Düğmeye basmadan önce kodun yazılacağı alana tıkla. Kodun yanında kod, şifre, OTP ya da code gibi bir sözcük olmalı. Kopyalanan kodlar pano geçmişine girmez. Android 15 ve sonrasında, Mac'ini bağlayana kadar kod yerine içeriğin gizlendiği yazar: Mac'ini Bluetooth ile eşleştir, sonra telefonda İzinler'de **Bildirimlerdeki kodlar** iznini ver. |
| Pil araç takımı | Mac | Masaüstüne sağ tıkla, **Araç Takımlarını Düzenle**'yi seç ve AndroMac'i ara. En çok dört eşleşmiş telefonun pilini, şarj olurken ne zaman dolacağını, bağlı değilse en son ne zaman görüldüğünü gösterir. Büyük boyda her zaman, orta boyda en çok iki telefon varken sayfalara kısayollar da olur; zildeki nokta yeni bildirim demektir. Saydam cam görünüm için Sistem Ayarları → Görünüş'te simge ve araç takımı stilini **Saydam** yap (macOS 26 ve sonrası). |
| Mac widget'ı | Telefon | Ana ekrana basılı tut, **Widget'lar**'ı seç ve AndroMac'i ara. **Mac** adını, pilini (Mac uzaktayken son bilineni) ve çalan parçayı gösterir; pano, dosya ve kumanda düğmeleri vardır. **Mac pili** pili halka olarak gösterir. Boyutunu değiştirmek için widget'a basılı tut: en küçüğü yalnız halkadır, yaklaşık iki satır yükseklikten sonra **Mac** şarkıyı ve düğmelerini de gösterir. |
| Ölçümler | Mac | Saatlik mesaj, trafik, yeniden bağlanma ve en sık mesaj tipleri. |
| Telefon uygulamaları | Telefondan Mac'e | Telefondaki bir uygulama, kendi penceresinde. Bkz. [Telefon uygulamasını kendi penceresinde açma](#telefon-uygulamasını-kendi-penceresinde-açma). |
| Ekran yansıtma | Telefondan Mac'e | Telefonun ekranı bir pencerede; fare, klavye ve sesle. Kablosuz hata ayıklama ya da USB üzerinden. Bkz. [Ekran yansıtma](#ekran-yansıtma). |
| Güncellemeler | İki taraf | İki uygulama da günde bir kez ya da senin seçtiğin sıklıkta denetler ve güncellemeyi kendisi kurar. Bkz. [Güncellemeler](#güncellemeler). |

### Mac'ten dosya gönderme

Finder'da en fazla 50 dosya seç, sağ tıkla ve **Paylaş → AndroMac**'i seç. AndroMac'te telefonu
seçip **Gönder**'e bas. Paylaşım hedefi görünmüyorsa **Sistem Ayarları → Genel → Giriş Öğeleri ve
Uzantılar → Paylaşma** bölümünden AndroMac'i etkinleştir (konum macOS sürümüne göre değişebilir).

Hızlı göndermek için dosyaları AndroMac'in menü çubuğu simgesine sürükle. Telefonların simgenin
altında açılır; dosyaları birinin üstüne bırakınca ona gider. Simgenin kendisine bırakılan dosyalar
panelde seçili telefona gider. Bağlı olmayan telefon dosyaları bağlanınca alır; o zamana kadar
panel bağlantı beklendiğini gösterir. Dosyaları panele de bırakabilir ya da oradan
seçebilirsin. Klasörler ve 4 GB'tan büyük dosyalar gönderilemez. Telefon yalnızca **Dosyaları otomatik
kabul et** kapalıysa almadan önce sorar.

Penceredeki **Dosyalar** sayfası gönderilen ve alınan son 100 dosyayı listeler. Hızlı bakmak
için bir dosyaya tıkla, onu başka bir uygulamaya ya da klasöre sürükle, **Finder’da Göster** ve
diğerleri için sağ tıkla. Göndermek için dosyaları sayfaya ya da kenar çubuğundaki
**Dosyalar**'a bırak. Listeyi temizlemek dosyaları yerinden oynatmaz.

### Bluetooth aramaları

Telefon bağlıysa ve bildirim erişimi varsa kimin aradığını Mac'te hemen görürsün. Aramayı
Wi-Fi üzerinden oradan yanıtlar, reddeder ya da bitirirsin; konuşma telefonda olur.

Mac'ten arama başlatmak için telefonun Mac'le Bluetooth üzerinden bir kez eşleşmesi gerekir. AndroMac bunu senin yerine yapabilir:

1. Telefonda Ayarlar → Aramalar ya da Ayarlar → İzinler'den **Mac'te aramalar**'a (Yakındaki
   cihazlar) izin ver.
2. Mac'te **Aramalar** sayfasını aç, sağ üstteki ayar düğmesine bas ve **Aramalar bu Mac’te**'yi aç. Karşılama
   penceresinde de aynı anahtar var. Telefon macOS Bluetooth ayarlarında zaten eşliyse hemen bağlanır ve
   başka bir şey gerekmez.
3. Eşli değilse telefonda Mac'inin adını taşıyan bir bildirim çıkar. Dokun: telefon, gerekirse önce
   Yakındaki cihazlar iznini isteyip Bluetooth eşleştirmesini başlatır. İki ekranda aynı kod çıkar;
   ikisinde de onayla. Mac sonra aramaları kendisi bağlar, telefon her geri geldiğinde yeniden bağlanır.

Bu bildirime dokunmadan hiçbir şey eşleşmez; böylece bir Mac telefonu başka bir cihazla
eşleştiremez. Eşleştirme iki dakika sonra vazgeçer, **Bağlan** yeniden başlatır. Telefonu macOS Bluetooth
ayarlarında elle de eşleştirebilirsin; AndroMac onu orada bulur.

Telefonun Bluetooth'u açık olmalı. Gelen arama o zaman menü çubuğunun altında **Yanıtla** ve **Reddet** düğmeli bir kart olarak kendiliğinden
açılır; bu bir [canlı etkinliktir](#canlı-etkinlikler), panelde ve Bildirim Merkezi'nde de durur. Canlı Etkinlikler kapalıysa ya da bir Odak açıksa yalnız bildirimi gelir. En çok yarım dakika çalar; başka bir bildirim sesi seçtiysen o ses duyulur. macOS 14 ve 15'te Mac'ten yanıtlarsan Mac'in mikrofonu ve
hoparlörüyle ya da Mac'in Ses ayarlarında seçili kulaklıkla konuşursun. Kartta arayan ve süre, yanında da
**Sessiz**, sesi Mac ile telefon arasında taşıyan **Bu Mac’te**, **Tuş takımı** ve **Aramayı bitir** var.
Kişinin adı telefonun kendi arama bildiriminden gelir; bildirim erişimi yoksa numarayı görürsün.

Birini aramak için pencerede **Aramalar**'ı aç (⌘⇧K ya da menü çubuğu simgesinin sağ tık menüsü). Solda
**Son aramalar** ve **Kişiler**, sağda tuş takımı var. Satıra tıklayınca numara tuşların üstüne yazılır, yeşil
düğme arar. Tuşların üstüne ad yazıp kişiyi de seçebilirsin. İki liste, telefonda Ayarlar → Aramalar'dan **Son aramalar ve kişiler**'i açınca gelir.
Mac onları sayfa açılınca ister ve kaydetmez. Telefon uygulamasının Google Play sürümü arama kaydını okumaz, iki liste orada yoktur. * ya da #
içeren kodlar aranmaz, çünkü bazıları arama yönlendirme gibi hat ayarlarını değiştirir.

Web sayfalarındaki telefon numaraları için Aramalar sayfasının ayarlarında **Numara bağlantıları**'nın yanındaki **Burada aç**'a bas. Tıkladığın
numara tuş takımına yazılır, yeşil düğmeye basmadan kimse aranmaz.

Mac'ten yanıtladığın ya da başlattığın aramada Mac'ten konuşursun. Telefonda yanıtladığın arama telefonda kalır: Mac'e taşımak için
telefonun arama ekranında **Bluetooth**'u ya da burada **Bu Mac’te**'yi seç.

Aramayı Mac'ten duymak mikrofon izni ister. macOS 26 ve sonrasında sistem Bluetooth'tan gelen arama sesini
uygulamalara vermiyor, bu yüzden **Bu Mac’te** sesi Wi-Fi üzerinden getirir: telefonda Android 13 veya üstü, aynı ağ ve
[telefon ekranının](#ekran-yansıtma) kullandığı hata ayıklama bağlantısı gerekir. O ekran bu Mac'te bir kez açıldıysa Mac'ten
yanıtladığın aramalar bir iki saniye içinde kendiliğinden Mac'e geçer. Arama Mac'teyken telefonun kendi sesi
ve mikrofonu kapanır, telefon bunu sessizde gösterir: karşı taraf Mac'in mikrofonunu duyar. Arama bitince ya da **Telefon sesini kullan**'ı seçince ikisi de geri gelir.
Samsung'da **USB hata ayıklama** da açık kalsın, yoksa ahizeden ses gelmeye devam eder.

[**Hoparlör ve sessiz**](#hoparlör-kulaklık-ve-sessiz) açıksa arama buradayken telefonun arama ekranı Mac'i Bluetooth aygıtı olarak gösterir. Aramayı geri
almak için orada telefonu ya da hoparlörü seç.

Aramanın mikrofonunu ve hoparlörünü seçmek için arama sürerken **Bu Mac’te**'ye bas. Seçim yalnız aramalar içindir ve hatırlanır; seçmezsen
Mac'in Ses ayarlarındaki aygıtlar kullanılır. Seçtiğin aygıtı çıkarırsan arama onlarla sürer. Aynı menüdeki **Mikrofon Modu…** Mac'in kendi
panelini açar; oradaki Ses İzolasyonu çevrendeki gürültüyü keser. macOS 14 ve 15'te Bluetooth'tan gelen arama hep Ses ayarlarındaki aygıtları kullanır.

AndroMac hiçbir şey
kaydetmez. Her telefon bu sesi vermez; o zaman arama telefonda sürer. Shizuku'nun **TCP modu** şifresiz bir hata ayıklama
bağlantısını açık tutarken de telefonda kalır, telefonun ekranı da açılmaz; **Shizuku'yu durdur ve devam et** onu Shizuku yeniden başlayana kadar kapatır. İkisini birlikte kullanmak için Shizuku'nun ayarlarından TCP modunu kapatıp telefonu yeniden başlat.

#### Hoparlör, kulaklık ve sessiz

Arama sırasında Mac'teki karttan sesi telefon, telefonun hoparlörü ve kulaklığın arasında değiştirebilir,
mikrofonunu kapatabilirsin. Android bu izin için pencere açmaz, bu yüzden Mac'ten açılır: **Aramalar**'ı aç, sağ üstteki ayar
düğmesine bas ve **Hoparlör ve sessiz**'i aç. Android 12 veya üstünü ve yalnızca anahtarı değiştirirken
[telefon ekranının](#ekran-yansıtma) kullandığı hata ayıklama bağlantısını ister. AndroMac aramanın nereden duyulduğunu görür, kimin aradığını görmez.

### Rahatsız Etmeyin

Mac'te **Bildirimler** sayfasını aç, sağ üstteki ayar düğmesine bas ve **Rahatsız Etmeyin’i paylaş**'ı aç, sonra altındaki iki adımı tamamla:

- **Telefondan Mac'e.** macOS Odak'ı yalnızca bir kestirmenin değiştirmesine izin veriyor, AndroMac o kestirmeyi yanında getiriyor. **Kestirme Ekle…**'ye bas ve Kestirmeler uygulamasında onayla. Eklemezsen de telefonda Rahatsız Etmeyin açıkken onun bildirimleri Mac'e afiş göstermeden gelir.
- **Mac'ten telefona.** AndroMac'in bir Odak'ın açık olup olmadığını görmesine izin ver; hangisi olduğunu öğrenmez. Telefonda **Rahatsız Etmeyin erişimi** gerekir.

Her taraf yalnızca kendi başlattığını bitirir. Elle ya da bir zamanlamayla açtığın Rahatsız Etmeyin açık kalır.

### Ekran yansıtma

Mac, telefonun ekranını bir pencerede gösterip fareyi, klavyeyi ve sesi telefona aktarabilir. Bunu
Mac uygulamasıyla birlikte, adb ile beraber gelen [scrcpy](https://github.com/Genymobile/scrcpy)
yapar. Android'in hata ayıklama bağlantısını kullandığı için telefonda bir ayarı kendin açman
gerekir:

1. Mac panelinde telefonun kartındaki **Ekran** düğmesine bas. Telefona gelen bildirim sonraki
   adımları gösterir, her birine dokununca doğru sayfa açılır.
2. Geliştirici seçeneklerini aç: **Telefon hakkında** içindeki **Yapım numarası**na yedi kez dokun.
   Samsung'da **Yazılım bilgileri** altındadır; Xiaomi, Redmi ve POCO'da **OS sürümü**ne dokun.
3. **Kablosuz hata ayıklama**yı aç ve **Bu ağda her zaman izin ver**'i işaretle. Mac bunu kendiliğinden
   fark eder ve bir QR kodu gösterir.
4. Kablosuz hata ayıklama içinde **Cihazı QR kodu ile eşle**'ye dokun ve telefonu Mac'e tut. **Bunun yerine
   kod yaz** dersen **Eşleme kodu ile cihaz eşle** ekranındaki altı haneyi yazarsın.

Ardından telefonun ekranı bir pencerede açılır. Durdurmak için pencereyi kapat. USB hata ayıklama açıkken USB
kablo da olur; Kablosuz hata ayıklaması olmayan Android 10'lu telefonda da kablo kullanılır.

Bundan sonra düğme ekranı hemen açar. Android 17'de Kablosuz hata ayıklama, işaretlediğin ağda kendiliğinden
yeniden açılır. Daha eski sürümlerde telefon yeniden başlayınca kapalı kalır; Mac bir kez, telefonun ekranını açtığında
AndroMac'in onu yeniden açıp açmayacağını sorar. Bunu sonra **Ayarlar → Ekran ve kontrol → Kablosuz hata ayıklamayı
kendiliğinden aç**'tan değiştirebilirsin. Google Play sürümü bunu yapamaz. Telefon, bir hafta bağlanmayan
bilgisayarı unutur ve Mac kodu yeniden gösterir. Samsung'da anahtar gri mi? Kurarken **Güvenlik ve gizlilik**
altındaki **Otomatik Engelleyici**'yi kapat.

**Ayarlar → Ekran ve kontrol → Ekran yansıtma** bölümü **Tam** ile başlar: telefonun kendi çözünürlüğü, ekranının çizdiği her kare (saniyede 120'ye kadar), 32 Mb/sn ve telefon destekliyorsa H.265. AndroMac önce Wi-Fi'ı ölçer, ağ bunu taşıyamıyorsa daha azını gönderir. Görüntü yine takılırsa 5 GHz ağa ya da USB kabloya geç, **Otomatik**'i ya da daha hafif bir profili seç ya da **Özel değerler** altına uzun kenarı ve bit hızını yaz. Yansıtma başlayınca telefonun desteklediği kare hızları ve kodekler görünür. Ses kaynağını, telefon ekranının kapanmasını, şarjda uyanık kalmasını ve pencerenin üstte durmasını da seçebilirsin.

Panelde yansıtma düğmesine sağ tıklayarak da ayarları değiştirebilirsin. Son değişiklikten sonra açık yansıtma oturumları kısa süreliğine yeniden başlar. Sol ⌥ ile G gerçek boyutu gösterir, W siyah kenarları kaldırır, R telefonu döndürür, F tam ekranı açar.

Yazarken ş, ğ ya da ı gibi harfler telefona gitmiyorsa aynı ayarlardan **Telefonun klavye düzeniyle yaz**'ı aç. Telefon klavyeni kendisine takılmış gibi görür; bu yüzden telefonun ayarlarında **Fiziksel klavye** altından Mac'tekiyle aynı düzeni seç.

Telefonu ekranı olmadan Mac'ten dinlemek için **Telefon** menüsünden ya da paneldeki **⋯** menüsünden
**Telefonun sesini burada çal**'ı seç. Bu sırada telefondan ses çıkmaz. Android 11 ya da üstü gerekir.

#### Telefon uygulamasını kendi penceresinde açma

AndroMac penceresinde **Uygulamalar**'ı aç ve bir uygulamaya tıkla. Uygulama kendi penceresinde,
telefonun yalnızca onun için açtığı bir ekranda çalışır. Telefonun kendi ekranı olduğu gibi kalır:
açıksa açık, kapalıysa kapalı. Pencere, telefonun oranlarıyla ve neredeyse ekranın boyunda açılır;
boyutlandırınca uygulama büyür ya da küçülür. İstediğin kadar uygulama açabilirsin, pencereleri yan yana dizilir.
Bir bildirimin seçeneklerinden ya da sağ tık menüsünden **Pencerede Aç**'ı da seçebilirsin. Zaten açık olan uygulama öne gelir;
simgesinin altındaki nokta açık olduğunu gösterir.

Telefonun ekranı kapalıysa, telefona dokununca ya da güç tuşuna basınca ekran yeniden açılır; pencereler
açık kalır. Son pencereyi kapatınca telefon yeniden uykuya geçer.

Ekran yansıtmayla aynı bağlantıyı ve kalite ayarlarını kullanır, yani Kablosuz hata ayıklama açık
olmalı. Telefonun sesi ilk pencereden gelir, sonrakiler sessizdir. Banka ve video uygulamaları gibi
bazıları buna izin vermez; siyah bir pencere gösterir ya da telefonda açılır.

Telefon kilitliyken ne ekranı ne de bir uygulaması açılır. Telefonun ekranı yanar, Mac bekler; telefonun
kilidini açınca pencere kendiliğinden gelir.

Uzun bir aradan sonra AndroMac, telefonun ekranını ya da bir uygulamasını açmadan önce bir kez Touch ID ya da
Mac'inin parolasını ister: bu Mac'in, telefonun ya da ikisinin kilidini dört saattir açmadıysan. Kilidini son
bir dakika içinde açtığın telefon için Touch ID istenmez.
**Ayarlar → Ekran ve kontrol → Touch ID ya da parola iste** ayarıyla bunu her seferinde sorulacak ya da hiç
sorulmayacak şekilde değiştirebilirsin; daha seyrek sorulması için de Touch ID gerekir. Telefonun
mikrofonunu burada dinlemek de aynı onayı ister. Mac'ini paylaştığın kişileri telefonunun ekranından uzak tutar,
Kablosuz hata ayıklamayı kapatmaz.

#### Telefonu Mac yanındayken açık tutma

Masandayken telefonun kilidini daha az açmak için Android'in kendi **Extend Unlock** özelliğini kullan: telefonun
ayarlarında bu adı ara, **Güvenilen cihazlar**'dan Mac'ini seç. Mac'in telefona Bluetooth'tan eşleşmiş ve bağlı olmalı.
Telefonun kilidini bir kez açtıktan sonra Mac'in yanında dört saate kadar açık kalır. Android, kilitli bir telefonu
hiçbir uygulamaya açtırmaz.

#### İşin bitince

Kablosuz hata ayıklama açıkken telefonun daha önce güvendiği her bilgisayar onu kontrol edebilir;
işin bitince kapat. Uygulamayla gelen kopya olmadan kaynaktan derlenen sürüm `brew install scrcpy`
ile kurulanı kullanır. Uygulamayla neyin hangi lisansla geldiği
[THIRD-PARTY-NOTICES.md](../licenses/THIRD-PARTY-NOTICES.md) dosyasında.

### Canlı Etkinlikler

Telefonda bir zamanlayıcı, yol tarifi ya da teslimat başlayınca Mac'in menü çubuğunda
kendiliğinden belirir. Uygulamanın simgesini ve kalan süreyi, varış saatini ya da yüzdeyi gösterir,
bitince kaybolur. Tıklayınca kartın tamamı ve telefondaki Duraklat gibi düğmeler açılır. Karttaki
ada tıklayınca uygulama [kendi penceresinde](#telefon-uygulamasını-kendi-penceresinde-açma) açılır.
Aynı kartlar panelde ve penceredeki Bildirimler sayfasının başında da var.

Menü çubuğundaki ögeyi yenisi başlayana kadar kaldırmak için sağ tıklayıp **Gizle**'yi seç. Özelliği
kapatmak için Mac'te **Ayarlar → Canlı Etkinlikler** sayfasını, telefonda **Ayarlar → Canlı Etkinlikler**
anahtarını kullan. Mac'teki sayfadan menü çubuğunda görünmelerini ya da tek tek uygulamaları da kapatabilirsin. Uygulama bildirimleri ayarı burada da geçerli: Yalnız
uygulama adı seçiliyken Mac'e metin gitmez, yalnızca süre ya da yüzde gider. Hiçbir şey seçiliyken bir şey gitmez.

Android 16 ve üstünde, Android'in Canlı Güncellemeler özelliğini kullanan bütün uygulamaları kapsar.
Daha eski sürümlerde zamanlayıcıları ve navigasyonu, Galaxy telefonlarda One UI'ın Now Bar'da
gösterdiklerini kapsar. Uygulama yüklemeleri ve indirmeler gelmez.
Aramaların ve müziğin panelde kendi yeri var.

### Mac'i telefondan kontrol etme

Telefonda alttaki **Mac** sekmesini aç. Sayfanın çoğu trackpad'dir. Altında
Mac'in ses düzeyi ve sessiz düğmesi ile ekranını kapatan ve onu kilitleyen düğmeler var.

- İmleci hareket ettirmek için sürükle, tıklamak için dokun. İki parmakla sürüklersen kaydırır, iki parmakla
  dokunursan sağ tıklar. Bir şeyi taşımak için önce dokun, sonra yeniden dokunup sürükle.
- Klavye düğmesi, Mac'te etkin olan yere yazar.
- Yanındaki düğme trackpad'i telefonun bütün ekranına yayar, telefonu yan da tutabilirsin.

Müzik ve Spotify'da çalan parça ana sayfada görünür; oynatabilir, parça geçebilir ve çubuktan sarabilirsin.
İlk basışta macOS, AndroMac'in o uygulamayı kontrol edip edemeyeceğini Mac'te sorar: **İzin Ver**'e tıkla. Uygulama
açıkken **Ayarlar → Ekran ve kontrol**'den de izin verebilirsin. Daha önce reddettiysen oradaki düğme Sistem
Ayarları'nda doğru listeyi açar.

Ses ve ekran hemen çalışır. Trackpad ve klavye, Mac'te **Ayarlar → Ekran ve kontrol → Trackpad ve
klavye**'yi açıp AndroMac'e macOS iznini verene kadar kapalıdır. Bu izni alan telefon, Mac başında
senin yapabildiklerini yapabilir. Yalnızca kendi kullandığın telefonlar için aç.

**İzin ver…** düğmesi izni macOS'tan ister, Sistem Ayarları'nda doğru listeyi açar ve bu adımları yanında gösterir.
Düğme o sayfada, karşılama penceresinde ve **Ayarlar → Gizlilik ve izinler**'de var. macOS 27.3 ve sonrasında:

1. Listenin altındaki **+** düğmesine tıkla, **Son İsteyenler**'den AndroMac'i seç.
2. **Sistem Korumalarını Geçersiz Kıl**'ı seç ve her satırı onayla.
3. **Sistem ve Uygulama Korumasını Geçersiz Kılma'ya İzin Ver**'e tıkla ve parolanı gir.

macOS bir uygulamayı Son İsteyenler'de yalnızca birkaç dakika gösterir. AndroMac orada yoksa **Uygulama Seç…**'e
tıkla ve rehberdeki simgeyi açılan pencereye sürükle. Daha eski macOS'ta açılan listede AndroMac'i aç. macOS 27.3'ten önce verdiğin izin geçerli kalır.

### Siri ve Kestirmeler

Mac'te Siri'ye söyle ya da Spotlight'a yaz:

- "AndroMac ile telefonumu çaldır"
- "AndroMac telefonumun şarjı ne kadar"
- "AndroMac ile telefonuma metin gönder"
- "AndroMac ile telefonumun ekranını göster"
- "AndroMac ile WhatsApp aç" ya da telefondaki başka bir uygulama
- "AndroMac ile telefonumu Sessiz yap" ya da Titreşim, Zil
- "AndroMac telefonumun müziği Duraklat" ya da Oynat, Sonraki, Önceki
- "AndroMac ile telefonuma dosya gönder"

macOS 15 ve sonrasında telefonun uygulamaları Spotlight'ta da çıkar: adını yaz, kendi penceresinde açılsın.

Hepsi Kestirmeler uygulamasında da var; bir klavye kısayoluna ya da kendi otomasyonuna
bağlayabilirsin. Metin ya da dosya göndermek, ekranı göstermek ve uygulama açmak için Mac'in kilidi açık olmalı.
Telefon bağlı olmalı, ekranı ve uygulamaları için aynı ağda da olmalı.

Telefonda AndroMac simgesine basılı tutarak panoyu ya da dosya gönderebilir, Mac'i kontrol edebilirsin.

### Telefonun panosu neden isteniyor

Android 10'dan beri bir uygulama panoyu yalnızca ekrandayken okuyabiliyor. Bu yüzden telefon
panosunu kendiliğinden göndermez; paneli açtığında Mac ister. Telefon da bir anlığına görünmez bir
ekran açıp panoyu okur. Telefonda AndroMac'i açtığında da pano gider.

Bu görünmez ekran telefonda **Diğer uygulamaların üzerinde göster** iznini ister. İzin yoksa
telefon, üç kez yanıtsız bırakana kadar onun yerine "Panoyu gönder" düğmeli bir bildirim gösterir; kare ve paylaşım menüsü de
çalışmaya devam eder.

**Kopyaları otomatik gönder** açıkken kopyaladığın şey saniyenin onda biri kadar sürede kendiliğinden
Mac'e gider; o zaman ne görünmez ekran ne de bu izin gerekir. AndroMac'i zorla durdurursan Android bunu
kapatır; telefon haber verir, Erişilebilirlik'ten yeniden açarsın.

## Ayarlar

### Telefonda

Alttaki çubukta dört yer var: **Ana sayfa**, **Mac** (trackpad, klavye, ses düzeyi), **Pano** (geçmiş) ve
**Ayarlar**. Yatay ya da geniş ekranda çubuk yanda durur.

Ana sayfa telefonun hangi Mac'e bağlı olduğunu, Mac'te çalanı, **Panoyu gönder** ve **Dosya gönder**
düğmelerini, **Bildirimler** ile **Pano** anahtarlarını gösterir. Eşleştirme listesi telefon eşleşene
kadar görünür; sonra üstteki **?** düğmesi onu canlı tanıyla birlikte açar.

Sürüm `2.0.0 (12 · abc1234)` biçiminde yazılır: sürüm, derleme numarası ve commit. Ayarlar →
Yardım ve hakkında'da durur. Hata bildirirken bu satırın tamamını kopyala.

| Ekran | İçinde ne var |
|---|---|
| Ayarlar | **Mac'ler**: Bağlantı, Evden uzaktayken, **Telefonun pilini göster** ve **Mac'in pil durumunu göster**. **Eşitleme ve paylaşım**: Aramalar, Mesajlar, Bildirimler, Pano, Dosyalar, Medya ve **Canlı Etkinlikler** anahtarı. **Genel**: Dil (Android 13 ve üstü), Tema (Android 12 ve üstü), Uygulama simgesi ve Güncellemeler. **Gizlilik ve izinler**: İzinler ve gizlilik politikası. **Yardım ve hakkında**: Bağlantı yardımı, Kurulum rehberi, Sorun bildir, Fikir öner, Lisanslar ve sürüm. **Gelişmiş**: Mac'in adresi ve **AndroMac'i sıfırla**; sıfırlama önce sorar, sonra eşleştirmeleri, bütün ayarları ve pano geçmişini siler. |
| Pano geçmişi | **Pano** sekmesi. Mac'e giden ya da Mac'ten gelen son 20 metin. Dokununca kopyalanır. Altındaki düğmeler uzun metni yerinde açar, içindeki web adresine gider, metni kopyalar ya da Mac'e yeniden gönderir. Kaydırınca temizlenir. Yalnızca bellekte tutulur; hassas metinler kaydedilmez. |
| İzinler | Bu Android sürümündeki her izin; Zorunlu, Önerilir ve İsteğe bağlı diye gruplanmış, her biri verilmiş ya da **İzin ver** düğmesiyle. Birine dokununca ilgili sistem ekranı açılır. |
| Bağlantı | Bağlantı durumu, **Bağlantıyı kes** ya da telefon bağlı değilken **Şimdi bağlan**, kayıtlı Mac'ler ve en son ne zaman görüldükleri, ve her biri için **Unut**. **Otomatik bağlan** kapatılabilir. Adresler Bağlantı yardımı'nda. |
| Bildirimler | Hepsinin anahtarı, **Uygulama bildirimleri**, **Sessiz bildirimler** ve **Sadece telefon kilitliyken**; bir de her zaman atlananların listesi. |
| Uygulama bildirimleri | Bildirim göndermiş her uygulama için Tamamı, Yalnız uygulama adı ya da Hiçbir şey; son bildirim gönderenler üstte. |
| Pano | Mac'ten telefona: **Panoya otomatik yaz**, **Bildirim göster**. Telefondan Mac'e: **Kopyaları otomatik gönder**, **Hassas içerik hiç gönderilmesin**. |
| Bağlantı yardımı | Canlı tanı ve sık sorunlar. **?** düğmesinden ya da **Bağlanamıyorum**'dan açılır. |
| Güncellemeler | Bkz. [Güncellemeler](#güncellemeler). |
| Dosyalar | **Dosya aktarımı** ve **Dosyaları otomatik kabul et** (varsayılan açık). Dosyalar İndirilenler'e iner. Göndermek için herhangi bir uygulamanın paylaşım menüsünü kullan. |
| Medya | **Çalanı paylaş** ve Mac'ten gelenler: **Mac’te çalanı burada göster**, **Ses tuşları Mac’in sesini değiştirsin**. |
| Mesajlar | Mac'te mesajları açar ya da kapatır (varsayılan kapalı) ve SMS iznini ister. Kişiler izni isteğe bağlıdır, yalnızca numaraların yerine isim gösterir. |
| Aramalar | Mac'teki Aramalar sayfası için **Son aramalar ve kişiler** (varsayılan kapalı) ve iki izin: listeler için arama kaydı ve kişiler, Mac'ten arama başlatmak için Yakındaki cihazlar. Bkz. [Bluetooth aramaları](#bluetooth-aramaları). |
| Evden uzaktayken | Mac'e her yerden ulaşılıp ulaşılamadığı ve Tailscale ya da başka bir VPN için üç adım; biten adım işaretlenir. Bkz. [Evden uzaktayken](#evden-uzaktayken). |
| Kurulum rehberi | İlk açılış kurulumunu yeniden açar. Bkz. [Karşılama ve kurulum](#karşılama-ve-kurulum). |
| Tema | Sistemle aynı, açık ya da koyu; yalnız AndroMac için. Android 12 ve üstü. |
| Uygulama simgesi | Lacivert, gece yeşili, orman yeşili, gün batımı, grafit ya da açık. AndroMac'ten çıkınca değişir. Bazı ana ekranlar kısayolu kaldırır; yeniden ekle. |
| Dil | Android'in uygulama başına dil seçicisi; İngilizce ve Türkçe. |

### Mac'te

Menü çubuğu paneli hızlıca göz atmak içindir. **Ayarlar → Genel → Menü çubuğu paneli** onu tek ya da iki sütun yapar, kullanmadığın bölümleri gizler. Birden fazla telefon eşliyse üstteki sekmeler
aralarında geçiş yapar. Önce telefonun adı, durumu ve pili gelir; yanındaki **⋯** menüsünde
**Panomu buraya gönder**, **Ayarlar…**, **Bağlantıyı kes** ve **Unut…** var. Altında dört yuvarlak düğme:
**Çaldır**, **Ekran** (yansıtma), **Mesajlar** ve **Dosya gönder**. Sonra telefonda çalan ve
kontrolleri, ses düzeyi ve zil modu. İki parmak ya da fare tekerleği, üzerinde durduğun sürgüyü
kaydırır; şarkıda yana kaydır. Ardından hangi cihazdan ve ne zaman geldiği işaretli son pano
kayıtları ve son bildirimler gelir. Dosya göndermek için panele
bırak. ⌘, Ayarlar'ı açar. Menü çubuğu simgesine sağ tıklayınca telefonun işlemleri,
pencere, Ayarlar, susturma ve Çık çıkar. ⌘Q pencereleri ⌘W gibi kapatır, AndroMac menü çubuğunda çalışmaya devam
eder; çıkmak için oradaki Çık'ı ya da paneldeki güç düğmesini kullan.

Pencerenin kenar çubuğunda üstte **Aramalar**, **Mesajlar**, **Bildirimler**, **Pano**, **Dosyalar** ve **Uygulamalar** (⌘1-⌘6),
altında üç grup hâlinde ayar sayfaları var. Bildirimler'in yanındaki sayı, listeye burada ya da panelde son
bakışından beri kaç bildirim geldiğini gösterir. **Telefon** menüsünde bağlı telefon için paneldeki eylemler bulunur. Bildirimler ve Pano'da araç çubuğundaki ayarlar düğmesi (⌥⌘I) o
sayfanın ayarlarını listenin yanında açar. Bir sayfanın ayarlarından ya da bağlantıyla geldiğin sayfadan geri
dönmek, sonra yeniden ileri gitmek için iki parmakla yana kaydır ya da ⌘[ ve ⌘] tuşlarına bas. ⌘F listede arar.

| Sayfa | İçinde ne var |
|---|---|
| Aramalar | Solda son aramalar ve kişiler, sağda tuş takımı; görüşme sürerken onun yerini arama kartı alır. ⌘⇧K sayfayı her yerden açar. Ayarları: **Aramalar bu Mac’te**, telefon ve bağlantısı. Bkz. [Bluetooth aramaları](#bluetooth-aramaları). |
| Mesajlar | Solda telefonun SMS konuşmaları, sağda açık olan. ⌘N yeni mesaj başlatır; numara yazabilir ya da **Son aramalar ve kişiler** açıksa kişiyi adıyla bulabilirsin (bkz. [Bluetooth aramaları](#bluetooth-aramaları)). ⌘F konuşmalarda arar, ⌘⇧M sayfayı her yerden açar. |
| Bildirimler | Bildirim geçmişi, arama, temizleme, **Telefon bildirimlerini göster** ve **Bildirim sesi çal**. **Bildirim sesi** hangi sesin çalacağını seçer; kendi seslerini `~/Library/Sounds` klasörüne koy. **Her uygulamayı kendi adıyla göster** açıkken Gmail'den gelenler Gmail adıyla ve simgesiyle, ayrı bir grupta görünür, Sistem Ayarları → Bildirimler'de de kendi satırı olur. macOS her uygulama için bir kez izin ister, izin verene kadar o uygulamanın bildirimleri AndroMac adıyla gelir. **Yığılmış bildirimleri özetle** (macOS 26 ve üstü, Apple Intelligence açıkken) bu pencerede üç ya da daha çok bildirimlik bir yığının yerine tek cümle koyar. Özet bu Mac'te yazılır ve yanılabilir; tıklayınca bildirimler açılır, giriş kodu olan yığın özetlenmez. Başlangıçta kapalıdır. Bildirim başlıkları için macOS'un kendi ayarı var: Sistem Ayarları → Bildirimler → Bildirimleri özetle. **Bildirimdeki düğme**, Yanıtla gibi en çok işine yarayacak işlemi tek tıkla yapar; ötekiler bildirime tıklayınca açılır. Silme hiçbir zaman bu düğme olmaz. Bütün işlemler bildirimin üstünde dursun istersen Seçenekler menüsünü seç. **Telefonu kullanırken bildirimleri sessize al** başlangıçta kapalıdır. Bu seçenek etkinse telefonun ekranı ve kilidi açıkken bildirimler panelde kalır, Mac’te ses çalmaz ve afiş görünmez. Aramalarda ve Kodu kopyala eylemi olan bildirimlerde ses çalar ve afiş görünür. Telefonda **Sadece telefon kilitliyken** açıksa kilit açıkken bildirimler Mac’e hiç gönderilmez. **Mac uygulaması açıkken afiş gösterme** başlangıçta kapalıdır. Açarsan WhatsApp, Telegram, Signal, Discord, Slack, Teams ve Outlook Mac'te açıkken telefondan gelen bildirimleri yalnızca geçmişe eklenir; aramalar ve kodlar yine afişle gelir. |
| Pano | Pano geçmişi. Tıklayınca kopyalar, sağ tıkla geri gönderir ya da temizler. Ayarları: **Panoyu eşitle**, Mac'in panosunun otomatik mi elle mi gönderileceği, **Hassas içerik hiç gönderilmesin** ve panel açılınca telefonun panosunun istenip istenmeyeceği. |
| Uygulamalar | Telefondaki bütün uygulamalar. Birine tıklayınca pencerede açılır. Bkz. [Telefon uygulamasını kendi penceresinde açma](#telefon-uygulamasını-kendi-penceresinde-açma). |
| Genel | **Girişte başlat**, görünüm, vurgu rengi, **Uygulama simgesi** (lacivert, gece yeşili, orman yeşili, gün batımı, grafit ya da açık; çalışırken Dock'ta ve AndroMac'in kendi pencerelerinde, Finder'da lacivert kalır) ve **Dil** (Sistem, İngilizce, Türkçe; yeniden başlatma ister). **Yardım ve hakkında** kurulum rehberini, geri bildirim formlarını, yenilikleri ve lisansları açar, sürümü gösterir. |
| Telefonlar | Eşleşmiş her telefonun durumu ve en son ne zaman görüldüğü, **Unut** ile. **Pil** telefonun pilini panelde ve menü çubuğunda gösteren anahtarları, tam şarj ve düşük pil uyarılarını ve uyarı düzeyini (%10, %15, %20 ya da %30) taşır. Bir QR kod uygulamayı telefona indirir; telefon eşleşene kadar sayfanın en üstündedir. |
| Telefonlar, evden uzaktayken | Bu Mac’e her yerden ulaşma, uyanık tutma, Tailscale ya da başka bir VPN için adımlar, Tailscale’de bakılacaklar ve bu Mac’in kopyalanabilir adresleri. Bkz. [Evden uzaktayken](#evden-uzaktayken). |
| Uygulama bildirimleri | Bildirim göndermiş bütün uygulamalar, son gönderenler üstte. Birine tıklayınca kendi sayfası açılır ve oradaki resim bir sonraki bildirimin ne yapacağını gösterir: telefondan ne gönderileceği (Tamamı, Yalnız uygulama adı, Hiçbir şey), bu Mac'te nasıl görüneceği (Afiş, Sessizce, Uyarı yok), sesi, bir süre susturma ve geçmişte tutulup tutulmayacağı. Satıra sağ tıklayınca da aynı seçenekler çıkar. Liste **Bildirimler** sayfasının ayarlarından, bir uygulamanın sayfası bildirimine sağ tıklayınca açılır. |
| Dosyalar | Gönderdiklerin ve aldıkların. Göndermek için dosyaları sayfaya bırak. Ayarları: **Dosya al**, **Dosyaları otomatik kabul et** (varsayılan açık) ve klasör. |
| Bildirimler, Rahatsız Etmeyin | **Rahatsız Etmeyin’i paylaş** (varsayılan kapalı), bkz. [Rahatsız Etmeyin](#rahatsız-etmeyin). **Bu Mac’te görüşürken telefonu sessize al** (varsayılan kapalı), burada bir uygulama mikrofonu kullanırken telefonu sessize alır, sonra zili eski hâline getirir. Telefonda Rahatsız Etmeyin erişimi yoksa titreşime alır. |
| Canlı Etkinlikler | Görünüp görünmeyecekleri, menü çubuğunda gösterilip gösterilmeyecekleri ve canlı etkinlik göndermiş her uygulama için bir anahtar. **Medya**’da telefonda çalanı panelde ve menü çubuğunda gösteren anahtarlar var. Bkz. [Canlı Etkinlikler](#canlı-etkinlikler). |
| Ekran ve kontrol, yansıtma | Kalite, çözünürlük, kare hızı ve kodek; ardından ses, telefonun ekranı ve pencere, Touch ID’nin ne zaman sorulacağı, klavye düzeni ve scrcpy sürümü. |
| Ekran ve kontrol, telefondan kontrol | **Ses ve ekran** (açık) ve **Trackpad ve klavye** (kapalı). Bkz. [Mac'i telefondan kontrol etme](#maci-telefondan-kontrol-etme). |
| Gizlilik ve izinler | Bağlantının nasıl korunduğu; Bildirimler, Yerel Ağ, Bluetooth, Mikrofon ve Anahtar Zinciri erişimi, her biri ilgili Sistem Ayarları bölmesini açan bir düğmeyle; gizlilik politikası. |
| Güncellemeler | Bkz. [Güncellemeler](#güncellemeler). |
| Gelişmiş | **Ağ**'da Mac'in adı, adresi ve Yerel Ağ iznine bir kısayol var. **Ölçümler**'de saatlik mesaj, trafik ve yeniden bağlanma. **AndroMac'i sıfırla…** eşleşmiş telefonları, iki geçmişi, bütün ayarları ve bu Mac'in anahtarını silip yeniden başlatır. Her telefonun yeniden eşleşmesi gerekir. |

**Eski kayıtları sil** bildirimler ve pano için ayrı ayrı Hiçbir zaman, 1, 7 ya da 30 gün olabilir. **Afişlerde yalnızca uygulama adını göster** bütün uygulamalarda afişteki içeriği gizler; panelde ve geçmişte içerik yine görünür. Tek bir uygulama için seçilen Yalnız uygulama adı ise içeriği telefonda tutar.

Paneldeki **…** menüsünden veya bildirim ayarlarından tüm uyarıları bir saatliğine, bu akşam 18.00’e, yarın 08.00’e kadar ya da tekrar açana kadar susturabilirsin. Bu seçenek aramaları ve kodları da kapsar. Birden fazla telefon eşliyse her biri için ortak ayarları, sessiz afişleri, yalnızca geçmişi veya kapalı seçeneğini kullanabilirsin. Kapalı olan telefonun canlı etkinlikleri de menü çubuğunda ve panelde görünmez.

**Telefonlar → Pil** bölümünde tam şarj uyarısını açabilirsin. Zaten dolu olan telefonu bağladığında uyarı gelmez. Kayıt klasörünü **Dosyalar** sayfasının ayarlarından seçebilirsin. Klasöre erişilemezse Mac bir kez haber verir ve İndirilenler’e döner.

## Sorun giderme

| Sorun | Neye bakmalı |
|---|---|
| Telefon Mac'i bulamıyor | Mac'te AndroMac açık mı? İki cihaz da aynı Wi-Fi'da mı, misafir ağı ya da cihaz izolasyonu olan bir ağ değil mi? Mac'te Yerel Ağ izni verildi mi (Ayarlar → Gizlilik ve izinler)? Android 17 ve üstünde telefonda Yerel ağ erişimi verildi mi? |
| VPN üzerinden yeniden bağlanamıyor | İki cihazın aynı VPN’de olduğunu ve VPN’in telefondan Mac’e erişime izin verdiğini kontrol et. Mac’te **Ayarlar → Telefonlar → Evden uzaktayken** bölümündeki VPN adresini ve bağlantı noktasını dene. |
| Bağlanıyor, sonra kopuyor | Telefonda **Sınırsız pil kullanımı** izni; Xiaomi, Redmi ya da POCO'da AndroMac için **Otomatik başlatma**; modemdeki AP izolasyonu. |
| Bildirimler gelmiyor | Telefonda bildirim erişimi, Android 13+ kısıtlı ayarlar adımı dahil. Uygulama Hiçbir şey olarak ayarlı olabilir. Sessiz bildirimler varsayılan olarak gönderilmez. Xiaomi, Redmi ya da POCO'da AndroMac için **Otomatik başlatma**ya izin ver. Erişim açık olduğu hâlde bir şey gelmiyorsa kapatıp yeniden aç. macOS bildirimleri AndroMac için kapalıysa panel bunu söyler. |
| Telefon, Mac'in tanınmadığını söylüyor | Mac uygulamasını yeniden kurduysan normal: telefonda Mac'i unut ve yeniden eşleştir. Hiçbir şeyi yeniden kurmadıysan reddet. Yeniden kurulan bir telefon Mac'te yeni cihaz olarak görünür; eski kaydı Ayarlar → Telefonlar'dan unut. |
| Anahtar Zinciri 1.x'ten güncelleyince soruyor | AndroMac anahtarını uygulamaya ait bir yere taşır ve eskisini bir kez okuması gerekir. **Her Zaman İzin Ver** de; bir sonraki güncellemede bir kez daha sorabilir. |
| Telefonun panosu Mac'e kendiliğinden gelmiyor | [Yukarıda anlatılan](#telefonun-panosu-neden-isteniyor) Android sınırı. Mac panelini aç ya da telefonda AndroMac'i aç. **Diğer uygulamaların üzerinde göster** iznini verirsen dokunmadan çalışır. |
| Mac'ten telefon sessize alınmıyor | Telefonda **Rahatsız Etmeyin erişimi** ver. |
| Ekran yansıtma Kablosuz hata ayıklama istiyor | Telefon aynı Wi-Fi'dayken Geliştirici seçeneklerinde **Kablosuz hata ayıklama**'yı aç, ya da USB hata ayıklama açıkken kabloyla bağla. İlk seferde ve bir hafta kullanmadığında paneldeki QR kodunu okut. |
| Telefonun ekranı görünüyor ama tıklamalar işlemiyor (Xiaomi, Redmi, POCO) | Geliştirici seçeneklerinde **USB hata ayıklama (Güvenlik ayarları)**'nı aç ve telefonu yeniden başlat. |
| Müzik çalarken Mac'te parça görünmüyor | Telefonda bildirim erişimini ver ve Medya anahtarının açık olduğuna bak. |
| Her izin açık, telefon Mac'i yine bulamıyor | Mac'te Sistem Ayarları → Gizlilik ve Güvenlik → **Yerel Ağ** altında AndroMac'i kapatıp yeniden aç; macOS izni açık gösterdiği hâlde engelleyebiliyor. Ağ → Güvenlik Duvarı → Seçenekler'de **Gelen tüm bağlantıları engelle** kapalı olmalı. İki cihazdan birinde VPN uygulaması varsa eşleştirirken kapat, sonra ayarlarından yerel ağ bağlantılarına izin ver. |
| Play Protect uygulamayı engelliyor | Google; tarayıcıdan, mesajlaşma uygulamasından ya da dosya yöneticisinden açılan ve bildirimleri ya da SMS'leri okuyabilen uygulamaları engelliyor. Devam etme seçeneği yoksa uygulamayı [Android 10 ve üstü](#android-10-ve-üstü) bölümündeki gibi adb ile Mac'ten kur. |
| Samsung uygulamayı ya da güncellemesini kabul etmiyor | Telefonda Ayarlar → Güvenlik ve gizlilik içinden **Otomatik Engelleyici**'yi kapat, kur, sonra yeniden aç. |
| Bildirim erişimi anahtarı gri | Bir kez dokun, sonra telefonda Ayarlar → Uygulamalar → AndroMac → ⋮ → **Kısıtlı ayarlara izin ver**'i seç ve yeniden dene. |
| Telefonda hep "Mac bekleniyor" yazıyor | Mac'i uyandır, sonra telefonun ekranını aç. **Bağlantıyı kes** dediysen iki taraftan birinde yeniden bağlan. |
| Kod yerine "Hassas bildirim içerikleri gizlendi" yazıyor | Mac'i Bluetooth ile eşleştir ([aramalar](#bluetooth-aramaları)), sonra telefonda Ayarlar → İzinler'den **Bildirimlerdeki kodlar**'a izin ver. |
| Telefondaki kopyalar artık kendiliğinden gitmiyor | Telefonun Erişilebilirlik ayarlarında AndroMac'i kapatıp yeniden aç. AndroMac zorla durdurulunca Android onu kapatır. |
| Kablosuz hata ayıklama yine kapanmış | Android 16'ya kadar telefon yeniden başlayınca ya da Wi-Fi'dan ayrılınca kapatır. Yeniden aç ya da Mac'te **Ayarlar → Ekran ve kontrol → Kablosuz hata ayıklamayı kendiliğinden aç**'ı aç. Android 17'de **Bu ağda her zaman izin ver**'i işaretle. |
| Samsung'da Kablosuz hata ayıklama anahtarı yine gri | **Otomatik Engelleyici** 30 dakika sonra kendiliğinden açılabiliyor. Güvenlik ve gizlilik içinden yeniden kapat. |
| İki tarafta da Bluetooth bağlı ama aramalar bağlanmıyor | Telefonun Bluetooth ayarlarında bu Mac'e dokun, telefon aramalarına izin ver. Sonra Aramalar sayfasında **Bağlan**'a bas. |
| **Bu Mac'te** deyince arama telefonda kalıyor | Telefonda Android 13 ya da üstü, aynı Wi-Fi ve Kablosuz hata ayıklama gerekir. Shizuku'da **TCP modu**nu kapatıp telefonu yeniden başlat. Bazı telefonlar sesi vermez. |
| Uygulamanın penceresi siyah | O uygulama ekranının başka yerde gösterilmesine izin vermiyor; banka ve video uygulamalarında sık görülür. Telefonda kullan. |
| Mac, şifresiz bir hata ayıklama bağlantısının açık olduğunu söylüyor | **Kablosuz hata ayıklama**'yı aç ve yeniden dene, AndroMac öbürünü kapatır. Shizuku kullanıyorsan **Shizuku'yu durdur ve devam et**'e bas; ikisini birlikte kullanmak için ayarlarından **TCP modu**'nu kapatıp telefonu yeniden başlat. USB kablo her durumda çalışır. |
| Banka uygulaması artık açılmıyor | Kablosuz hata ayıklamayı, sonra Geliştirici seçeneklerini kapat. Yetmezse Erişilebilirlik'i kullanan **Kopyaları otomatik gönder**'i de kapat. |
| Mesajlar sayfasında bazı sohbetler yok | Orada yalnızca SMS var. RCS, WhatsApp ve diğer sohbetler bildirim olarak gelir. |
| İş profilindeki bildirimler gelmiyor | AndroMac'i kişisel profile kur. Şirket, iş profili dışındaki uygulamaların bunları okumasını yine de kapatmış olabilir. |
| Evden uzaktayken Mac'e ulaşılamıyor | Mac uyanık olmalı, macOS 14.5 ya da üstü olmalı. **Bu Mac'e her yerden ulaş** açık olmalı ve telefon ondan sonra evde bir kez bağlanmış olmalı. |

Telefondaki **Bağlanamıyorum**, telefon eşleşmemişken bunların çoğunu senin için denetler.

## AndroMac'i kaldırma

Mac'te önce **Ayarlar → Gelişmiş → AndroMac'i sıfırla**'yı seç: geçmişleri, ayarları ve anahtarı siler. Sonra
AndroMac'ten çık ve uygulamayı Çöp Sepeti'ne taşı ya da `brew uninstall --zap --cask andromac` komutunu çalıştır.
Telefondaki uygulamayı diğerleri gibi kaldır.

## Eşleştirme ve güvenlik nasıl çalışır

Eşleştirirken telefonla Mac anahtar değiş tokuş eder ve iki ekranda bu değiş tokuştan üretilen
6 haneli bir kod çıkar. Kodlar aynıysa araya kimse girmemiştir. Sonra iki taraf da diğerinin
anahtarını hatırlar. Sonraki bağlantılar bu anahtarlarla şifrelenir, anahtarı uymayan cihaz
reddedilir. Kayıtlı bir anahtar değişirse AndroMac onu kabul etmez, seni uyarır.

Her bağlantının anahtarları kendine özeldir. macOS 26 ve sonrasında bu anahtarlar, kuantum bilgisayarlara
dayanacak şekilde tasarlanmış ML-KEM-1024'ten de gelir; trafiğini kaydeden biri onu ileride de açamaz. İkinci
bağlantıdan itibaren iki cihaz yalnızca kendilerinin bildiği bir sırrı da kanıtlar.

Ne nereye gider:

- Eşitlenen veriler Wi-Fi veya kendi VPN’in üzerinden doğrudan telefonla Mac arasında gider. Yalnız
  **Bu Mac’e her yerden ulaş** açıkken, okunamayacak biçimde şifreli olarak iroh’un sunucularından geçebilir. GitHub’a
  güncelleme denetimi ve güncelleme indirmeleri gider.
- Telefondan ne çıkacağını her uygulamanın bildirim ayarı belirler: her şey, yalnızca
  uygulamanın adı ya da hiçbir şey. Parola yöneticisi gibi uygulamaların
  hassas diye işaretlediği pano metni Mac'e işaretli gider ve iki tarafta da geçmişe yazılmaz;
  telefonda kalsın istersen **Hassas içerik hiç gönderilmesin**'i aç.
- Bildirim ve pano geçmişi şifreli olarak, yalnızca Mac'te saklanır. Silmek için bütün cihazları
  unut ya da AndroMac'i sıfırla.
- Otomatik kabul açıkken dosya sorulmadan kaydedilir; kapalıyken ancak alıcı kabul ettikten sonra. Gelince
  denetlenir, kendiliğinden açılmaz.

Teknik ayrıntılar [PROTOCOL.md](PROTOCOL.md)'de (İngilizce). Güvenlik sorunlarını herkese açık bir
issue ile değil, [SECURITY.md](SECURITY.md)'de anlatıldığı gibi gizli olarak bildir.

## Pil kullanımı

Bağlantıyı canlı tutma işini Mac yapar, telefon çoğu zaman bekler. Boştayken Mac'te Ayarlar →
Gelişmiş → Ölçümler her telefon için saatte yaklaşık 30 mesaj göstermeli. Çok daha fazlasını görürsen bir
sorun var demektir; bir issue aç. Ayrıntılar [ENERGY.md](ENERGY.md)'de (İngilizce).

## Ekran görüntüleri

<table>
<tr>
<td align="center"><img src="images/android-setup-tr.webp" alt="Android’de kurulum: gerekli izinler" width="200"><br>Android’de kurulum: gerekli izinler</td>
<td align="center"><img src="images/android-home-tr.webp" alt="Android’de ana ekran" width="200"><br>Android’de ana ekran</td>
<td align="center"><img src="images/android-settings-tr.webp" alt="Android’de Ayarlar" width="200"><br>Android’de Ayarlar</td>
<td align="center"><img src="images/android-permissions-tr.webp" alt="Android’de İzinler" width="200"><br>Android’de İzinler</td>
</tr>
</table>

<table>
<tr>
<td align="center"><img src="images/android-pairing-tr.webp" alt="Eşleştirirken Android’deki kod" width="200"><br>Eşleştirirken Android’deki kod</td>
<td align="center"><img src="images/macos-pairing-tr.webp" alt="Mac’teki aynı kod" width="320"><br>Mac’teki aynı kod</td>
<td align="center"><img src="images/macos-welcome-tr.webp" alt="Mac’te karşılama penceresi" width="320"><br>Mac’te karşılama penceresi</td>
</tr>
</table>

<table>
<tr>
<td align="center"><img src="images/macos-window-tr.webp" alt="Telefonun sayfası" width="420"><br>Telefonun sayfası</td>
<td align="center"><img src="images/macos-calls-tr.webp" alt="Aramalar: kişiler ve tuş takımı" width="420"><br>Aramalar: kişiler ve tuş takımı</td>
</tr>
<tr>
<td align="center"><img src="images/macos-files-tr.webp" alt="Dosyalar: gönderilen ve alınan" width="420"><br>Dosyalar: gönderilen ve alınan</td>
<td align="center"><img src="images/macos-apps-tr.webp" alt="Telefondaki uygulamalar" width="420"><br>Telefondaki uygulamalar</td>
</tr>
<tr>
<td align="center"><img src="images/macos-settings-tr.webp" alt="Ayarlar: Genel" width="420"><br>Ayarlar: Genel</td>
<td align="center"><img src="images/macos-settings-control-tr.webp" alt="Ayarlar: Ekran ve kontrol" width="420"><br>Ayarlar: Ekran ve kontrol</td>
</tr>
</table>

## Derleme ve katkı

Araç zinciri, derleme, testler, depo yapısı ve yeni bir dilin nasıl ekleneceği
[CONTRIBUTING.md](CONTRIBUTING.md)'de (İngilizce). Yayın hattı [RELEASING.md](RELEASING.md)'de,
ağ protokolü [PROTOCOL.md](PROTOCOL.md)'de, pil kuralları [ENERGY.md](ENERGY.md)'de.

[GNU Genel Kamu Lisansı v3.0](../LICENSE) veya sonraki sürümüyle lisanslanmıştır.
