# Değişiklik günlüğü

Biçim [Keep a Changelog](https://keepachangelog.com/tr-TR/1.1.0/), sürüm numaraları
[Semantic Versioning](https://semver.org/spec/v2.0.0.html) kuralına göre.

`VERSION` dosyasıyla eşleşen `## <sürüm>` bölümü o kararlı sürümün notlarıdır. Yeni kayıtlar
`## Unreleased` altına yazılır; `VERSION` yükseltilince o bölüm yeni sürümün bölümü olur. Beta
sürümler bunun yerine commit'lerini listeler.

## 2.1.0

Mac'ten Wi-Fi üzerinden telefon görüşmesi yap (macOS 26 ve sonrasında da), mikrofonunu ve hoparlörünü seç. Ad yazınca kişiler çıkar, bağlantılar sağ tıkla açılır ya da kopyalanır. Telefon ekranını Mac'te göstermek daha az adım ister. Mac uygulaması çok daha az bellek kullanır ve Bluetooth bağlıyken SMS gelince artık kapanmaz.

- macOS 26 ve sonrasında da artık Mac'ten konuşabilirsin, ses Wi-Fi üzerinden gelir: telefonda Kablosuz hata ayıklama açıkken arama kartında **Bu Mac'te**'ye bas. Telefonun ekranı Mac'te bir kez açıldıysa Mac'ten yanıtladığın ya da başlattığın arama kendiliğinden geçer. Bu sırada telefonun kendi sesi kısılır, mikrofonu kapanır. Yeni bir özellik, her telefonda çalışmayabilir.
- Arama Mac'teyken telefonun arama ekranı Mac'i Bluetooth aygıtı olarak gösterir; orada telefonu ya da hoparlörü seçince arama telefona döner. Bunun için Aramalar → Hoparlör ve sessiz'i bir kez aç.
- Aramanın mikrofonunu ve hoparlörünü kartında seç: arama Mac'teyken **Bu Mac'te**'ye bas. Değişiklik bir saniye kadar sürer, arama kopmaz. Aynı menüden Mac'in Mikrofon Modu açılır (Ses İzolasyonu için), **Telefon sesini kullan** da aramayı telefona geri verir.
- Telefon aramalar için Mac'e bağlıyken gelen bir SMS, bazı telefonlarda AndroMac'i kapatıyordu. Artık kapatmıyor.
- Gelen arama, düğmeleri gizli bir bildirim yerine menü çubuğunun altında Yanıtla ve Reddet düğmeli bir kart olarak kendiliğinden açılıyor.
- Birden fazla telefon varken aramanın kendisi, süresi, zili ve sessize alması doğru telefona ait; telefonların adı aynı olsa da. Kartlar hangi telefondan geldiklerini yazıyor.
- Bildirimleri Kapalı olan bir telefonun canlı etkinlikleri de artık Mac'te görünmüyor.
- Şarkı çalarken, sayaç işlerken ve arama sürerken Mac daha az çalışıyor.
- Arama sırasında sesi telefon, telefonun hoparlörü ve kulaklığın arasında Mac'ten değiştir, mikrofonunu oradan kapat. Bir kez Aramalar → Hoparlör ve sessiz'den açılır. Android 12 veya üstü.
- Paylaş menüsünden Mac'e gönderirken her dosya küçük resmi ve boyutuyla görünüyor. Samsung telefonlarda bu pencere ve uygulamanın diğer soruları artık ekranın kenarlarına yapışmıyor.
- Telefon uygulamasının alt çubuğundaki cam her dokunuşta yükselip esniyor.
- Biri art arda birkaç mesaj yazınca Mac'teki bildirim yalnız sonuncuyu değil, okunmamışların hepsini birlikte gösteriyor.
- Bluetooth aramaları, telefonun arama hizmetini macOS 26 ve sonrasının yanıtladığı yoldan soruyor ve telefon ilk bağlantıyı geri çevirirse denemeyi sürdürüyor. Bağlanamazsa çıkan uyarı, telefonda hangi ayara bakılacağını söylüyor.
- Telefonun ekranını Mac'te göstermek için gereken kurulum kısaldı: telefon adımları kendiliğinden gösteriyor ve Kablosuz hata ayıklama sayfasını doğrudan açıyor. Android 11-16'da telefon yeniden başlayınca kapanan bu ayarı, izin verirsen AndroMac yeniden açıyor.
- Telefon pencereleri Durdur deyince görüntü sabitken de hemen kapanıyor.
- Pano kapalıyken telefonda kopyalanan hiçbir şey artık Mac'e geçmiyor. Telefonun sesi Mac'te çalarken ya da uygulamaları ekran kapalıyken açıkken geçebiliyordu.
- Telefondan başlattığın aramada Mac'teki kart telefonun adını değil, aradığın numarayı gösteriyor.
- Yeni mesajda ya da tuş takımında ad yazınca kişilerin çıkıyor, ada ya da numaraya göre. Mac'ten başlattığın aramada kişinin adı hemen görünüyor, Mesajlar'da da arama var.
- Aramalar, Bildirimler, Pano ve Dosyalar sayfalarının yanındaki ayarlar artık pencerenin kenarından taşmıyor.
- Bir bildirime, mesaja ya da kopyalanan metne sağ tıklayınca **Bağlantıyı Aç**, **Bağlantıyı Kopyala** ve **Metni Kopyala** çıkıyor.
- Bir bildirim hangi düğmeye dokunacağını söylüyorsa Mac'te o düğme çıkıyor, arama kaydını özetleyen düğme gibi.
- Mac uygulaması paneli ve penceresi kapalıyken artık belleği doldurmuyor. Denememizde 50 bildirim eskiden yaklaşık 220 MB eklerken şimdi 1 MB ekliyor.
- Telefonda değişen duvar kâğıdı Mac'te hemen görünüyor. Samsung telefonlarda eskisi günlerce kalabiliyordu.
- **Güncellemeleri otomatik kur** açıkken scrcpy ve onunla gelen adb de artık kendiliğinden güncelleniyor. Mac, elindeki en yeni adb'yi kullanıyor.
- Telefonda şifresiz bir hata ayıklama bağlantısı (`adb tcpip`) açıkken telefonun ekranı ve arama sesi artık Wi-Fi üzerinden gelmiyor, çünkü aynı ağdaki biri oradan telefona girebilir. AndroMac bu bağlantıyı yapabiliyorsa önce kendisi kapatıyor, yapamıyorsa ne yapman gerektiğini söylüyor. Android 10'lu telefonun ekranı için kablo gerekiyor.
- Telefon, yerel ağa izin veren bir VPN kullanırken de eşleştirme çalışıyor.
- Sorun bildir artık çok daha fazlasını içeriyor: yeniden açınca silinmeyen bir günlük, son çökmeler, ayarlar ve Bluetooth bağlantısının adımları. Mac'te kaydedilen rapor bağlı telefonun bölümünü de içeriyor. İsim, numara ve adres yine girmiyor.
- Mac uygulamasının GitHub ve Mac App Store sürümleri artık eşleştirdiğin telefonları ve ayarlarını ortak kullanıyor. Birinden öbürüne geçince yeniden eşleştirmen gerekmez.
- Telefonda iki müzik uygulaması açıkken Mac çalanı gösteriyor; şarkı başlamadan önce açılmış bir uygulama da artık kaçmıyor.

## 2.0.0 - 2026-12-27

Telefonundaki uygulamaları Mac'inde kullan, aramaları oradan yanıtla, zamanlayıcıyı ve siparişini menü çubuğundan izle. İki uygulamanın da tasarımı yeni, bağlantı daha hızlı.

### Öne çıkanlar

- **Telefon uygulamaları Mac'te.** Uygulamalar sayfasından birini seç ya da bildirimde Pencerede aç'a tıkla, fare ve klavyenle kullan. Birkaçını yan yana koyabilirsin.

![Mac'te telefon uygulamaları](https://raw.githubusercontent.com/anilmetin0/AndroMac/main/docs/images/apps-tr.webp)

- **Canlı Etkinlikler.** Telefondaki zamanlayıcı, ses kaydı, yol tarifi, teslimat ve müzik menü çubuğunda kendiliğinden belirir. Tıklayınca düğmeleri açılır.

![Menü çubuğunda Canlı Etkinlikler](https://raw.githubusercontent.com/anilmetin0/AndroMac/main/docs/images/live-tr.webp)

- **Aramalar Mac'te.** Kimin aradığını gör, Wi-Fi üzerinden yanıtla ya da reddet. Bluetooth ile eşleştirince yeni Aramalar sayfasından numara çevirir, macOS 14 ve 15'te Mac üzerinden konuşabilirsin.

![Mac'te gelen arama](https://raw.githubusercontent.com/anilmetin0/AndroMac/main/docs/images/calls-tr.webp)

- **Mac'teki gibi çalışan bildirimler.** Uygulamaya göre yığılır, yerinde açılır, kaydırınca silinir. Yanıtla, kodu kopyala ya da imlecin olduğu yere yazdır; istersen her uygulama kendi adı ve simgesiyle görünsün.

![Mac penceresinde bildirimler](https://raw.githubusercontent.com/anilmetin0/AndroMac/main/docs/images/notifications-tr.webp)

- **Her yerden.** Bu Mac'e her yerden ulaş'ı açınca telefon, Mac'ini mobil veride ya da başka bir Wi-Fi'da da bulur. Bağlantı uçtan uca şifreli, başta kapalı.

### Yeni

- **Yeni menü çubuğu paneli.** Çaldır, Ekran, Mesajlar ve Dosya gönder tek sırada, son kullandığın uygulamalar altında, listeler yerinde açılıyor. İki sütun olabiliyor, kullanmadığın bölümleri gizleyebiliyorsun.
- **Yeni pencere.** Telefonun kendi sayfası var, her listenin ayarları yanında. Açık ya da koyu görünümü ve vurgu rengini seçebilirsin. ⌘F arar, iki parmakla yana kaydırmak geri götürür.
- **Telefonun müziği Mac'in kendi oynatıcısında**: medya tuşları, Denetim Merkezi ve macOS 27.3'ten itibaren menü çubuğundaki yeri.
- **Her uygulamanın bildirimleri için ayrı sayfa**: telefonun ne göndereceği, burada nasıl görüneceği ve sesi. Sağ tıkla bir uygulamayı bir saatliğine ya da bugünlüğüne sustur.
- **Yığılmış bildirimlere özet**: Apple Intelligence bunu Mac'inde yazar. Ayarlar → Bildirimler'den aç.
- **Dosyalar sayfası** gönderdiklerini ve aldıklarını gösterir. Dosyayı oradan dışarı sürükle, göndermek için sayfaya ya da menü çubuğu simgesine bırak.
- **Daha net ekran yansıtma.** Telefonun kendi çözünürlüğü, kare hızı ve sesiyle; ş ve ğ gibi harfleri yazan klavye ayarı ve içindeki scrcpy 5.2 için doğrulanmış güncellemeler var.
- **Siri, Kestirmeler ve Spotlight** telefonu çaldırır, pilini söyler, sessize alır, müziğini yönetir, metin ya da dosya gönderir, bir uygulamasını açar. Aynıları **Telefon** menüsünde de var.
- **Pil araç takımı** üç boyda, macOS 26'dan itibaren de sistemin kendi Liquid Glass camı.
- **Apple onaylı imza** sayesinde macOS uygulamayı ek adım istemeden açar.
- **Yeni telefon uygulaması.** Alttaki cam çubuk Ana sayfa, Mac, Pano ve Ayarlar arasında geçirir. Kopyaların, dosyaların ve bildirimlerin telefonla Mac arasındaki yolculuğu Ana sayfada görünür. Tema açık ya da koyu kalabilir; büyük yazı, dar ve geniş ekranlar destekleniyor.
- **Mac'in müziği telefonun medya denetimlerinde.** Müzik ya da Spotify çalarken düğmeleri, karıştırma ve yinelemesi, süresi ve kapağıyla görünür. Ses tuşları o sırada Mac'in sesini değiştirir.
- **Mac'in kumandası.** Mac'te izin verince klavyeli, büyük bir trackpad, ayrıca Mac'in sesi, ekranı ve kilidi. Müzik ya da Spotify'da çalan parça ana ekranda.
- **İki ana ekran widget'ı**, uygulama simgesinde kısayollar ve paylaşım menüsünden Mac'te açılan bağlantılar.
- **Kendi Mac'in ekranda.** Ana sayfada, Mac listesinde ve eşleştirirken MacBook Air'den Mac Pro'ya kadar hangi Mac'i kullanıyorsan o görünür.
- **Pano geçmişi** her kopyayı ayrı kartta gösterir, uzun metni yerinde, bağlantıyı tarayıcıda açar.
- **Birkaç adımda kurulum.** Mac'teki kod telefon uygulamasını indirir, bir başka kod da hiçbir şey yazmadan telefonun ekranını Mac'e açar, izinler sırayla istenir, eşleştirmeden önce tercihlerini seçersin.
- **Birlikte değişen ayarlar.** Bildirimler, pano, dosyalar, medya, Canlı Etkinlikler, pil ve her yerden erişim: birini bir cihazda değiştirince öteki de değişir, o an bağlı değilse bağlanınca. Birden fazla telefon ya da Mac eşleşmişse her cihaz kendi ayarını korur.
- **İkisinde de Rahatsız Etmeyin** ve Mac'te görüşürken susan telefon. İkisi de sen açana kadar kapalı.
- **Birden fazla Mac.** Telefon, bulunduğu ağdaki Mac'e yeniden kod istemeden bağlanır.
- **Pilin ne kadar süresi kaldığı** iki tarafta da görünür, telefon dolunca haber verir. Öteki cihaz uzaktayken son seviye ekranda kalır.
- **Güncellemeler her gün, her hafta, her ay** ya da hiç. Güncellemeden sonra iki uygulama da yenilikleri gösterir.
- **Sorun bildir**, kişisel bilgi içermeyen bir rapor kaydedip GitHub'daki formu açar.
- **Daha yeni şifreleme**, macOS 26'dan itibaren kuantum bilgisayarlara da dayanacak biçimde tasarlandı.
- **Yeni simge**, altı renkte: lacivert, gece yeşili, orman yeşili, gün batımı, grafit ve açık.

### Daha hızlı

- Mac'te kopyaladığın, 0,65 saniyeyi bulmak yerine yaklaşık 0,15 saniyede telefona çıkar. Bağlantı yokken kopyaladığın da bağlanınca gider.
- Telefonda duraklatılan zamanlayıcı ya da şarkı Mac'te yaklaşık 0,3 saniyede görünür.
- İki uygulama da görseller ve simgeler için daha az bellek kullanır, telefon Mac'in ağından uzaktayken dinlenir.

### Değişenler

- **Nightly sürümlerin adı artık Beta sürümler.** Yine her değişiklikte çıkıyorlar, ayarın olduğu gibi kalıyor. Homebrew kullanıyorsan `brew update`, `andromac@nightly`'yi `andromac@beta`'ya taşıyor.
- Bağlantıyı kes, sen Bağlan'ı seçene ya da AndroMac'i, telefonu veya Mac'i yeniden başlatana kadar sürer. Otomatik bağlan ayrı bir anahtar.
- Bildirim resimleri ve albüm kapakları daha net gelir, şarkı çubuğunu sürükleyince yeni yeri hemen görünür.
- AndroMac artık GNU Genel Kamu Lisansı v3.0 veya sonraki sürümüyle lisanslanıyor. 2.0.0'dan önce yayınlanan her şey MIT Lisansı ile kullanılabilir kalıyor.

### Güvenlik

- Aynı Wi-Fi'daki biri, Mac uykuya geçerken ya da bağlantı kesilirken telefona kendi mesajını kabul ettirebiliyordu. Telefon artık biten bir bağlantıdan hiçbir şey almıyor.
- Yeni bir telefon eşleştirmek Touch ID ya da Mac'in parolasını ister. Mac'ini açık bulan biri kendi telefonunu ekleyemez. Tanımadığın üç telefonu reddedince yenileri on dakika soru soramaz.
- Telefonun ekranı Wi-Fi üzerinden açılmadan önce AndroMac bunun senin telefonun olduğundan emin olur. Ekran açıkken telefonda bir bildirim durur, oradaki **Durdur** onu kapatır.
- Kilitli telefonun bağlantısı, kilidi açılmadan hızlı ayarlardan ya da bildirimden kesilemez.
- Başka yerde yazarken bastığın tuş, o an açılan soruyu yanıtlamaz. Android 12'den itibaren hiçbir uygulama eşleştirme kodunun üstüne çizim yapamaz.
- Parola yöneticisinden kopyalanan metin panelde ve telefonun geçmişinde görünmez.

### Düzeltilenler

- Telefonda kopyaladıkların, saniyeler arayla kopyalasan da panel açılmadan Mac'e ulaşır. Windows Bağlantısı olan Samsung telefonlarda artık dört saniye beklemez. Android bunu kapatırsa, örneğin AndroMac'i zorla durdurduğunda, telefon haber verir.
- Karşıya ulaşmayan kopya yeniden gönderilir, gönderilemeyen yanıt metniyle birlikte geri gelir.
- Bağlantı kısa süre koptuğunda gelen bildirim de saniyeler içinde Mac'te görünür ve düğmelerini korur.
- Bültenler, fiyatlar, sipariş numaraları ve AVX-512 gibi ürün adları artık doğrulama kodu sayılmaz.
- Android 15 ve sonrası giriş kodlarını başka uygulamalardan gizler. **İzinler → Bildirimlerdeki kodlar** ile Mac'ini bağlayınca kodlar tam metniyle gelir.
- Bir uygulamanın ilk bildirimi de o uygulamanın simgesiyle gelir.
- Mac'te temizlenen bildirimler geri gelmez, Tümünü Temizle bütün geçmişi silecekse önce sorar.
- Mac yeniden başlayınca, adresi ya da Wi-Fi ağı değişince telefon saniyeler içinde yeniden bağlanır. Mac'in ekranı kapanınca da böyle olabilir.
- Telefonun ekranı Wi-Fi'da ağın taşıyabildiği kalitede, akıcı çalışır ve yaklaşık iki saniye daha erken açılır. Telefon kilitliyse Mac bekler ve kilidi açınca pencereyi açar.
- Büyük dosya yavaş ağda bağlantıyı koparmaz, bekleyen dosyalar yeniden başlatmadan sonra da gider, bozulan ya da gönderilemeyen dosya bildirilir.
- APFS olmayan harici disklere dosya alınabilir; Fotoğraflar'dan, Mail'den ya da tarayıcıdan sürüklenen dosyalar gönderilebilir.
- Birden çok telefonda, ağa katılan telefon paneli ve Mesajlar'ı kullandığın telefondan almaz.
- Bir telefonu unutmak bildirimlerini ve bekleyen dosyalarını siler. Yeni bir Mac'in kodunu reddedince telefon eski Mac'iyle eşleşmiş kalır.
- Mac, ekran kilitliyken de geçmişi ve o sırada gelen görselleri kaydeder.
- Bluetooth aramaları Android 13'ten itibaren eşleşir, ilk denemede bağlanır ve telefonda Bluetooth'u seçince Mac'te kalır.
- Kulaklık takmak ya da Mac'in oynat tuşuna basmak, telefonda çoktan duraklattığın müziği başlatmaz.
- Android'in arka planda kapattığı telefon uygulaması artık "sürekli duruyor" uyarısı vermez. Bağlantının bu durumda da sürmesi için sınırsız pil kullanımına izin ver.

### Güncellemeden sonra

- 1.x'i DMG ile kurduysan AndroMac 2.0.0'ı bir kez indirip eskisinin yerine koy. Sonrasında kendini günceller. Homebrew kullanıyorsan `brew update && brew upgrade --cask andromac` yaz.
- macOS, Anahtar Zinciri için Mac'inin parolasını sorabilir. **Her Zaman İzin Ver**'i seç, yoksa telefon bağlanamaz.

## 1.12.0 - 2026-11-24

### Değişenler

- **Telefonda kopyalanan Mac'e kendiliğinden geçer.** Telefonun Erişilebilirlik ayarlarında
  AndroMac'ı açınca telefonda kopyaladığın şey yarım saniye içinde Mac'in panosunda olur.
  Önce menü çubuğu panelini açman gerekmez. Telefon yalnızca Kopyala dokunuşunu ya da
  "Kopyalandı" mesajını fark eder, sonra panoyu bir kez okur. Ekrandaki hiçbir şeyi okumaz.
  Telefonda Ayarlar → Pano ve İzinler altında bulunur. Android onu durdurursa telefon bunu
  söyler ve ayar durdu diye görünür: kapatıp yeniden açman yeter. Açıkken Mac telefonun panosunu
  "Diğer uygulamaların üzerinde göster" izni olmadan da isteyebilir.
- **Tek dokunuşla bağlan.** Telefon bağlı değilken ana ekrandaki Mac'e dokunmak bağlar. Bunun
  için artık Şimdi bağlan satırına gitmen gerekmez.
- **Güncellemeler kendiliğinden.** Telefon Mac'e bağlandığında da güncellemeyi denetler;
  otomatik kurulum uygulamayı açmadan çalışır. Mac günlük denetimin zamanı gelip gelmediğine
  saatte bir bakar, panelin açılmasını beklemez.
- **Önceki kopyalar panelde.** Menü çubuğu paneli en sonuncudan önceki iki kopyayı da gösterir;
  birine tıklayınca Mac'in panosuna geri konur.
- **Düşük pil uyarısı %20'de.** Başka bir seviye seçmediysen uyarı artık %20'de gelir.
- Mac: Mac'te kopyalanan telefona biraz daha hızlı geçer.

### Düzeltilenler

- Mac'te bir bildirimi kapatmak artık onu telefondan silmiyor.
- Mac: menü çubuğundan açılan Ayarlar, Mesajlar ve diğer pencereler öne gelir.
- Telefon: güncellemeden sonra telefon bazen AndroMac açılana kadar bağlanmıyordu.
- Telefon: Mac'in panosu değiştikten sonra aynı metni yeniden kopyalamak onu yeniden gönderir.
- Mac: paneli on saniye içinde ikinci kez açmak telefonun panosunu yeniden sorar.

## 1.11.0 - 2026-11-22

### Değişenler

- **Dosyalar bağlantıyı bekler.** Mac bağlı değilken telefonda paylaşılan ya da telefon bağlı
  değilken Mac'ten gönderilen dosya reddedilmez, sıraya girer. Telefon Mac'i beklediğini, Mac
  paneli telefonu beklediğini gösterir; ikisi bağlanınca dosyalar gider. Telefonda dosya
  paylaşmak Mac'e bağlanmayı da dener.
- **Menü çubuğu simgesine bırakırken telefonu seç.** Dosyaları AndroMac simgesine sürükleyince
  telefonların altında açılır; dosyaları birinin üstüne bırakınca ona gider.

### Düzeltilenler

- Mac: "Dosya alındı" gibi bir bildirime tıklamak artık AndroMac penceresini açmıyor. "Dosya
  alındı" yalnızca dosyayı Finder'da gösterir.

## 1.10.2 - 2026-11-20

### Düzeltilenler

- Mac: menü çubuğu panelinden Ayarlar, Mesajlar, bildirim geçmişi ya da bir güncelleme açılınca
  panel artık kapanıyor. Önceden başka bir yere tıklayana kadar pencerenin üstünde kalıyordu.
- Mac: eşleştirme QR kodu ve sürüm notları kutusu uygulamanın geri kalanıyla aynı yuvarlak
  köşelere sahip; kaydırılan sürüm notları kutunun dışına taşmıyor.

## 1.10.1 - 2026-11-20

### Düzeltilenler

- Otomatik bağlanması kapalı bir telefon, Mac'te Bağlan'a tıklansa bile telefonda Bağlan'a
  dokunulana kadar bağlanmıyordu. Artık Mac'te Bağlan'a tıklamak aynı Wi-Fi'daki telefona ekranı
  kapalıyken de ulaşıyor ve telefon birkaç saniyede bağlanıyor. Telefon yine de gelmezse panel
  telefonda Bağlan'a dokunmanı söylüyor.
- Android: "Kurulmaya hazır" bildiriminden açılan kurulum penceresi kapatılınca Güncellemeler
  ekranı "Kurulmaya hazır"da takılı kalmıyor; güncelleme kurulunca bildirim kalkıyor.
- Mac: "AndroMac güncellendi" bildirimine tıklayınca Ayarlar › Güncellemeler açılıyor.

## 1.10.0 - 2026-11-19

### Değişenler

- **Doğrulama kodları Mac'e geliyor.** **Hassas içeriği gönderme** artık telefonda varsayılan
  olarak kapalı; doğrulayıcı uygulamada ya da parola yöneticisinde kopyalanan kod Mac'e geliyor.
  Gizli içerik olarak yapıştırılıyor ve iki tarafta da geçmişe yazılmıyor. Bu panolar telefonda
  kalsın istersen ayarı Pano ayarlarından aç; gönderilmeyen pano artık "Mac bağlı değil" yerine
  bunu söylüyor.
- Paneldeki bildirim satırları imlecin altında vurgulanıyor, daha akıcı açılıp kapanıyor, yeni
  bildirimler kayarak geliyor. **Tümünü göster** sayısıyla birlikte bir satır.

### Düzeltilenler

- Mac uygulaması telefondan sonra açılınca telefonun bağlanması birkaç dakikayı bulabiliyordu.
  Mac artık açıldığını eşleşmiş telefonlara bildiriyor, telefonlar saniyeler içinde bağlanıyor;
  Mac uykudan uyanınca da.

## 1.9.0 - 2026-11-12

### Değişenler

- **Dosyalar sorulmadan kabul ediliyor.** **Dosyaları otomatik kabul et** artık telefonda ve
  Mac'te varsayılan olarak açık; ikinci dosya ilkinin kabul edilmesini beklemiyor. Önce sorulsun
  istersen dosya ayarlarından kapat.
- Paneldeki eylemler (Zil, Test, Mesajlar, Ekran, Diğer) çerçevesiz, eşit sütunlarda ve daha
  sade simgelerle.
- Bildirim eylemleri geçmiş penceresinde yan yana duruyor; simgeler ve pil yüzdesi sıçramak
  yerine kısa bir geçişle değişiyor (oynat ve duraklat, kopyalandı, gönderildi).
- **Hızlı gönderme yalnızca menü çubuğu simgesinde.** Dosyaları AndroMac'in menü çubuğu simgesine
  bırakmak onları seçili telefona gönderiyor. Her dosya sürüklemesinde ekranın üstünde açılan
  Android'e gönder alanı kaldırıldı.
- **Nightly sürümler iki tarafta birden.** Telefonda ya da Mac'te **Nightly sürümler**'i açıp
  kapatmak, bağlıyken diğerindeki anahtarı da değiştiriyor.

### Düzeltilenler

- AndroMac, Sistem Ayarları'ndan açılana kadar Finder'ın Paylaş menüsünde görünmüyordu. Mac
  uygulaması artık açılırken Paylaş uzantısını kaydedip etkinleştiriyor.

## 1.8.0 - 2026-11-10

### Değişenler

- **Uygulama başına bildirim ve geçmiş.** Uygulamalar sayfasında her uygulama için, telefonun ne
  gönderdiğinin yanında, Mac'in bildirim gösterip göstermeyeceği ve bildirimi geçmişte tutup
  tutmayacağı ayrı ayrı seçiliyor. Bildirimdeki Bu uygulamayı sustur artık o uygulamanın
  bildirimlerini kapatıyor; bildirimler geçmişe yine düşüyor.
- Menü çubuğu panelindeki eylemlerin adı yazıyor (Zil, Test, Mesajlar, Ekran, Diğer), bildirim
  satırları ve resimleri küçüldü, telefon seçicideki vurgu seçilen telefona kayıyor.

### Düzeltilenler

- Bildirimler ya da Pano'nun yanındaki ayarları açmak artık kenar çubuğunu pencereden itip geri
  getirmiyor; pencere önce yer açıyor, ayarlar sonra kayarak geliyor.

## 1.7.1 - 2026-11-04

### Düzeltilenler

- Bildirimler ya da Pano'nun yanındaki ayarlar, Uygulamalar'a veya Mesajlar'a geçip dönünce açık
  kalıyor.

## 1.7.0 - 2026-11-04

### Değişenler

- **Mac'te tek pencere.** Mesajlar artık ana pencerenin bir sayfası; kenar çubuğunda Bildirimler,
  Pano ve Uygulamalar'ın üstünde duruyor, ⌘⇧M yine açıyor. Bildirimler ve Pano ayarları aynı
  adlı ayrı sayfalar yerine araç çubuğundan (⌥⌘I) listelerinin yanında açılıyor.

### Düzeltilenler

- Mac uykudan uyandıktan ya da ağ değiştirdikten sonra telefon dakikalarca bağlanmadan
  bekleyebiliyordu; otomatik bağlanmayı kapatıp açmak gerekiyordu. Mac artık aynı portu
  kullanıyor, telefon da eski adres bağlantıyı reddettiği anda Mac'i yeniden arıyor.

## 1.6.0 - 2026-10-31

### Eklenenler

- **Mesajlar.** SMS konuşmaları Mac'te bir Mesajlar penceresinde (⌘⇧M): oku, yanıtla ya da yeni
  mesaj yaz; mesaj telefonun SIM'i üzerinden gider. Telefonda Ayarlar → Mesajlar'dan açılana kadar
  kapalı; Kişiler izni yalnızca isim ekler. Mac'te hiçbir şey saklanmaz.
- Finder'ın Paylaş menüsünden AndroMac ile dosya gönderme. Dosya ekranın üst kenarına
  sürüklenince bırakma alanı açılır ve üzerinde adı yazan telefona gönderir.
- Aramalar ayarlarında ve menü çubuğu panelinde Bluetooth arama denetimleri, gelen arama bildirimi.
  HFP ile Mac'e ses aktarımı denenir; sistem desteklemiyorsa ses telefonda kalır.
- **Mac'te otomatik bağlanma.** Her telefonun panelde Diğer menüsünde ve Ayarlar → Cihazlar'da bir
  Otomatik bağlan anahtarı var. Telefondaki anahtarla aynı: hangi tarafta değiştirirsen, iki taraf
  bağlanır bağlanmaz öbürü de aynı değere geçiyor. Mac'te kapatılan telefon artık bütün gece yeniden
  denemiyor.
- **Karşılama penceresi ve kurulum.** Mac uygulaması, eşleşmiş telefon yokken ilk açıldığında bir
  karşılama penceresi açar: Bildirimler, Yerel Ağ, Bluetooth ve Mikrofon
  izinlerini tek tek ister, sonra telefonu bağlar ve aramaları kurar. Sonradan Ayarlar → Genel →
  Karşılama ekranını yeniden göster ile açılır. Telefonda da benzer bir kurulum var: Gerekli
  izinler, Önerilen, İsteğe bağlı, sonra Bağlan. Ayarlar → Yardım → Kurulum rehberi onu yeniden
  açar.
- **Aramalar için Bluetooth eşleştirme.** Ayarlar → Aramalar'daki ya da karşılama penceresindeki
  Eşleştir, Bluetooth eşleştirmesini telefondan başlatır. İki ekranda aynı kod çıkar; onaylanınca
  Mac aramaları bağlar. Telefon önce bildirimine dokunmanı ister. macOS Bluetooth ayarlarından
  eşleştirmek hâlâ çalışıyor.
- Mac'te Ayarlar → İzinler artık Bildirimler, Yerel Ağ, Bluetooth, Mikrofon ve
  Anahtar Zinciri'ni listeliyor. Telefonda İzinler, Zorunlu, Önerilir ve İsteğe bağlı diye
  gruplanıyor ve Mac'te aramalar'ı içeriyor.

### Değişenler

- ⌘Q, AndroMac pencerelerini ⌘W gibi kapatır; uygulama menü çubuğunda çalışmaya devam eder. Çıkış
  menü çubuğu simgesinin sağ tık menüsünde ve paneldeki güç düğmesinde.
- Mac'te ayarlar yeniden düzenlendi: Genel, Cihazlar, Bildirimler, Pano, Dosyalar, Aramalar, Ekran
  yansıtma, İzinler, Güncellemeler ve Gelişmiş. Eşitleme sayfası kalktı. Her eşitleme anahtarı kendi
  sayfasının en üstünde, Pil ve medya ise Cihazlar'da. Ağ, Ölçümler ve gizlilik notu Gelişmiş'e,
  telefon uygulaması için QR kod Cihazlar'a taşındı.
- Telefonda ayarlar Bağlantı, Özellikler, Uygulama ve Yardım diye gruplanıyor. Özellikler'de
  Bildirimler, Pano, Dosya aktarımı ve Mac'te aramalar'ın yanında Medya ve Pil durumu anahtarları
  var.
- Ağ kaybolunca eski soket kapanır; Mac ping yanıtlarını denetler. Uyku sonrasında Mac'in
  portu değişse de otomatik bağlantıyı kapatıp açmadan yeniden keşfedilebilir.
- Bağlantıyı kes, Mac'te de telefonda da, otomatik bağlanmayı iki tarafta kapatıyor. Panel böyle
  bir telefonu "Otomatik bağlanma kapalı" diye gösteriyor ve yanında Bağlan düğmesi var.

### Düzeltilenler

- Başka bir uygulamadan AndroMac'e paylaşılan metin, Mac'in panosunu değiştirmeden önce artık onay
  istiyor ve neyin kopyalanacağını gösteriyor (parolalar gizli kalıyor). Önceden telefondaki
  herhangi bir uygulama Mac'in panosunu kullanıcı görmeden değiştirebiliyordu.
- Çok uzun adlı bir dosyayı almak artık başarısız olmuyor: geçici indirme adı tek bir yol
  bileşenine sığıyor.

## 1.5.1 - 2026-10-05

### Değişenler

- Ekran yansıtma scrcpy 5.0 ve adb 37.0.1 kullanıyor. Görüntü Mac'te donanımla çözülüyor; işlemciyi ve
  pili çok daha az yoruyor.

## 1.5.0 - 2026-10-05

### Eklenenler

- **Bildirim geçmişinde telefon eylemleri.** Bir bildirimin düğmeleri (Yanıtla, Okundu olarak
  işaretle gibi) geçmiş penceresinde ve paneldeki açılan satırda görünüyor; yanlışlıkla kapatılan
  bir bildirime yine yanıt verilebiliyor. Telefon bağlıyken ve bildirim telefonda duruyorken
  çalışıyorlar.

### Değişenler

- Telefon eylemleri olan bir bildirim Mac'te kapatılınca telefonda kalıyor; eylemleri geçmişte
  kullanılabilir kalıyor. Eylemi olmayan bildirimler eskisi gibi iki tarafta da kapanıyor.
- Şimdi kontrol et önce soruyor. Mac'te ve telefonda, Şimdi kontrol et ile bulunan sürüm, sürüm
  numarası ve notlarıyla gösteriliyor; ancak onaylarsan kuruluyor. Otomatik kurulum açıksa günlük
  otomatik kontrol eskisi gibi kendisi kuruyor.
- Paneldeki telefon menüsünde Bağlantıyı kes yalnızca telefon bağlıyken çıkıyor; Unut da
  eşleşmeyi silmeden önce soruyor.
- Bildirimde Bağlantıyı kes yeniden Panoyu Mac'e gönder'in sağında.

## 1.4.0 - 2026-10-01

### Eklenenler

- **Mac'i sen seç.** Telefonda Eşleştir, ağda bulduğu her Mac'i adı ve IP adresiyle listeliyor;
  tek bir Mac olsa bile yalnızca dokunduğun Mac'e bağlanıyor.
- **Bir telefonda birden fazla Mac.** Telefon eşleştiği her Mac'i hatırlıyor. Ayarlar → Bağlantı
  bunları IP adresleri ve en son ne zaman görüldükleriyle listeliyor; birine dokunup ona
  geçebilir, Başka bir Mac eşleştir ile yenisini ekleyebilirsin.
- **Mac'te IP adresi ve son görülme.** Ayarlar → Cihazlar her telefonun yerel IP adresini ve
  çevrimdışıysa en son ne zaman görüldüğünü gösteriyor. Paneldeki çevrimdışı kart da telefonun
  en son ne zaman görüldüğünü yazıyor; eşleştirme penceresi eşleşmek isteyen telefonun IP
  adresini gösteriyor.

## 1.3.0 - 2026-10-01

### Eklenenler

- **Telefondan bağlantıyı kes.** Bağlıyken AndroMac bildiriminde Panoyu Mac'e gönder'in solunda
  Bağlantıyı kes düğmesi var; Ayarlar → Bağlantı'da da Şimdi bağlan'ın yerine Bağlantıyı kes
  çıkıyor. Bağlantı kesilince bildirimde Bağlan geliyor. Telefon, yeniden bağlanana kadar Mac'e
  bağlanmıyor.
- **Bağlantı kutucuğu.** Hızlı Ayarlar'a AndroMac bağlantısı'nı ekleyip bağlantıyı tek dokunuşla
  kapatıp açabilirsiniz.

### Düzeltilenler

- Ekran yansıtma, uyuyan telefonu başlamadan önce uyandırıyor.
- Paneldeki Diğer ve zil menüleri ile alt bölüm panelin cam denetimlerini kullanıyor; çevrimdışı
  telefonun Diğer düğmesi tam boyutunu koruyor.
- Bildirimde yarım kalmış bir bağlantı için artık Aç düğmesi çıkmıyor.

## 1.2.0 - 2026-09-25

### Eklenenler

- **Kodu kopyala, göründüğü her yerde.** Tek kullanımlık kodlar Android'in kendi kurallarıyla
  bulunuyor (AOSP'nin bildirim OTP algılayıcısı, Türkçe bağlam sözcükleri eklenmiş hâliyle); bir
  kodun yanında kod, OTP, şifre ya da code gibi bir sözcük olmalı, tarihler ve telefon numaraları
  hiç sayılmıyor. Mac bildiriminde de panel satırında da Kodu kopyala düğmesi var.
- **Paneldeki bildirimi aç.** Birine tıklayınca metnin tamamı açılıyor, seçilebiliyor; altında
  Metni kopyala, Kodu kopyala ve Bağlantıyı aç duruyor.

### Değişenler

- **Beta yerine nightly sürümler.** Her değişiklik, tarihi ve commit'iyle adlandırılan bir nightly
  sürüm olarak çıkıyor (örneğin AndroMac nightly 2026-09-25 (0964ea0)). Ayarlar → Güncellemeler →
  **Nightly sürümler** onları izliyor; kararlı sürümler doğrudan Latest olarak yayınlanıyor.
- **macOS 27'ye hazır.** Ayarlar penceresinin kenar çubuğunda ilk grubun adı artık Geçmiş; pano
  ve bildirim geçmişleri aynı adlı ayar sayfalarıyla karışmıyor. Paneldeki telefon seçici
  etkileşimli Liquid Glass kullanıyor.
- **Panelin pano satırında tek düğme var: Kopyala.** Mac panosu kendiliğinden (ya da pano
  geçmişinden) gönderiliyor, dosyalar panele bırakılıyor.
- **Her kopyada telefonda bildirim yok.** Mac'ten gelen metin için telefondaki Bildirim göster
  ayarı artık varsayılan olarak kapalı; metin panoya yazılamadığında bildirim yine geliyor.

### Düzeltilenler

- Boş satırlarla dolu bildirimler (örneğin bir e-postanınki) geçmişte artık uzun, boş bir satır
  bırakmıyor.

## 1.1.0 - 2026-09-24

### Eklenenler

- **Telefonunun ekranı Mac'te.** Telefonun kartındaki yansıtma düğmesine bas, ekranı bir
  pencerede açılsın; fare, klavye ve ses de çalışır. Kablosuz hata ayıklama ya da USB kablo
  üzerinden, artık Mac uygulamasının içinde gelen [scrcpy](https://github.com/Genymobile/scrcpy)
  4.1 ile çalışır. Panel tek seferlik kurulumu adım adım gösterir, gereken ayarı telefonda senin
  için açabilir. Mac'te zaten adb kuruluysa AndroMac onu kullanır. Ayarlar → Ekran yansıtma'da ses,
  ekranı kapatma, uyanık tutma ve çözünürlük sınırı var.
- **Okunabilen ve kendi kendine kurulan güncellemeler.** Bir güncelleme kurulmadan önce neyin
  değiştiğini gösteren bir pencere açılıyor; notlar sen açana kadar birkaç satıra katlı duruyor.
  **Güncellemeleri otomatik kur** açıkken (varsayılan)
  Mac hiçbir şey açık ya da çalışır değilken, telefon ise uygulamadan çıktığında ve yalnızca
  Wi-Fi'dayken kuruyor. Telefon kendiliğinden kurmayı Android 12 ve sonrasında yapıyor; daha eski
  telefonlar önce soruyor. Homebrew ile kurulan Mac `brew upgrade` ile güncelleniyor. **Beta
  güncellemeleri**, sürümler arasında yayınlanan test derlemelerini izliyor.
- **Bildirimlerde görseller.** Sohbet mesajındaki fotoğraf, bildirimin büyük resmi ya da gönderenin
  profil fotoğrafı bildirimle birlikte geliyor ve Mac'te uygulamanın ikonunun yanında küçük resim
  olarak görünüyor. Yalnızca Tam ayarlı uygulamalar için, yalnızca görsel değiştiğinde ve en fazla
  96 KB.
- **Bağlantılar bildirimden açılıyor.** Bildirimde bir web adresi varsa Mac bildiriminde Bağlantıyı
  aç düğmesi çıkıyor, geçmişte ve panelde de yanında bir düğme duruyor.
- **Proje bir dokunuş uzakta.** Telefonda Ayarlar'da ve Mac'te Ayarlar → Genel'de sürümün
  yanındaki GitHub simgesi depoyu açıyor; Mac'in Yardım menüsünde Sorun bildir de var.
- **AndroMac'i sıfırla.** İki uygulamada da Ayarlar, uygulamanın tuttuğu her şeyi silip baştan başlatabiliyor.
- **Mac'ini seç.** Aynı ağda AndroMac çalıştıran birden fazla Mac varsa Eşleştir hangisi olduğunu
  soruyor.
- **Android 17'ye hazır.** Android 17, bir uygulama ağındaki cihazlarla konuşmadan önce izin
  istiyor. AndroMac bu izni artık istiyor ve İzinler kartında zorunlu olarak gösteriyor.

### Değişenler

- **Daha sade bir Mac paneli.** Her telefonun pili üç kez yerine bir kez görünüyor, boşluklar
  daha sıkı, denetimler de geri kalanı bir menüde toplayan tek sıra düğmede. macOS 26 ve sonrasında
  panel, düğmeler ve pencere Liquid Glass kullanıyor. Pencerede geçmişler ve bütün ayar sayfaları
  için tek bir kenar çubuğu var, ⌘, Ayarlar'ı açıyor.
- **Material 3 bir telefon uygulaması.** Yeni renkler, kartlar, anahtarlar, düğmeler ve
  diyaloglar; Android 12 ve sonrasında duvar kağıdının renklerini izliyor.
- **Daha sade bir telefon uygulaması.** Ayarlar'ın üst çubuktaki düğmenin arkasında kendi ekranı
  var. Bağlantı rehberi eşleşince kayboluyor ve bilgi düğmesinin altında bir dokunuş uzakta kalıyor.
  Durum, bağlı olunan ya da bağlanılan Mac'in adını söylüyor; eşleştirme de telefonun gördüğü
  Mac'leri gösteriyor. Yeni pano geçmişi gönderilen ya da gelen son 20 metni listeliyor ve yalnızca
  bellekte tutuyor.
- **Mac uygulaması için tek imza sertifikası.** Yayın derlemeleri artık ad-hoc yerine
  AndroMac'in kendinden imzalı sertifikasıyla imzalanıyor. Hâlâ noter onaylı değiller, bu yüzden
  ilk açılış adımı duruyor; Anahtar Zinciri de bir güncellemeden sonra bir kez sorabilir, **Always
  Allow** de.
- **Aynı anda tek AndroMac.** İkinci bir kopyayı açmak, zaten çalışanı öne getiriyor.
- **Sürümler.** Her sürümün tek bir kararlı yayını var, aradaki derlemeler beta olarak
  yayınlanıyor. Sıradan push'lar kararlı yayını yeniden derlemez. Onu yalnızca elle başlatılan
  kararlı bir çalıştırma ya da mesajında `[stable]` geçen bir commit yeniden yayınlar; bu da
  etiketini taşır.
- **Pile daha hafif.** Telefon Mac'i yalnızca Wi-Fi ya da Ethernet'te ve yalnızca onu son bulduğu
  ağda arıyor. Mac uyurken sessiz kalıyor, ekran kapalıyken pil güncellemelerini bekletiyor, tekrar
  eden bildirimleri atlıyor ve ekran kapalıyken gelen pano isteklerini yok sayıyor. Mac de
  kilitliyken ya da uykudayken panoyu izlemeyi bırakıyor ve daha seyrek uyanıyor.
- **Şifreli geçmiş.** Mac'teki bildirim ve pano geçmişi artık Anahtar Zinciri'ndeki Mac kimliğine
  bağlı bir anahtarla şifreleniyor. 1.0'dan kalan geçmiş, 1.1 onu ilk açtığında dönüştürülüyor.
- **Eşleştirme soruları Mac'te varsayılan olarak Reddet'te**, çünkü ağda biri kapıyı çaldığında
  kendiliğinden açılabiliyorlar.

### Düzeltilenler

- Bir uygulamanın iki adımda yayınladığı bildirim (önce yazı, sonra gönderenin fotoğrafı) önce
  yarım görünmek yerine tek seferde, tam haliyle geliyor. Yeniden bağlanınca gelen tekrar,
  bildirimi yerinde güncelliyor ve saatini koruyor; metni uzayan bir geçmiş satırı da artık
  kaydırılana kadar yarım görünmüyor.
- Mac'te bildirim ya da pano geçmişini temizlemek artık uygulamayı çökertmiyor.
- Mac bildirimlerinde boş bir simge yerine AndroMac'in simgesi görünüyor. Simge artık bir varlık
  kataloğu olarak da geliyor ve güncelleme uygulamayı tek adımda değiştiriyor; sistem simgesiz,
  yarım kopyalanmış bir uygulama görmüyor.
- Mac panelinde bildirimin resmi arkasında gri bir zemin olmadan görünüyor; çevrimdışı telefonun
  Diğer düğmesi ayrı bir satır yerine ipucu satırında duruyor.
- Birden fazla telefon bağlıyken dosyalar, bildirim yanıtları, kapatmalar ve medya denetimleri
  doğru telefon yerine hepsine gidiyordu. İkinci bir telefon ilkinin adını da değiştirebiliyordu,
  tanımadığın bir telefonun eşleştirme sorusu da eşleşmiş bir telefonun adını gösterebiliyordu.
- Mac'inle eşleşmiş bir telefon, aynı Wi-Fi'daki başka birinin Mac'ini kendi Mac'i sanıp
  anahtarın değiştiği uyarısını verebiliyordu. Artık başka Mac'leri sessizce atlıyor.
- Mac, telefonun adı yerine "SM S926B" gibi model kodunu gösteriyordu.
- Mac penceresinde bir sayfaya tıklamak kenar çubuğunu başlık çubuğunun altına kaydırabiliyordu,
  telefon kartındaki ⋯ menüsü açılmıyordu ve Çık iki saniye sürüyordu.
- Dosya aktarımının ortasında yeniden bağlanan bir telefon aktarımı takılı bırakıyordu.
- Mac'te tek bir telefonu unutmak hepsinin bağlantısını kesiyordu.
- Mac bağlandıktan hemen sonra kapattığında telefon durmadan yeniden arayabiliyordu.
- Android'deki herhangi bir sistem ayarının her değişikliği Mac'e gidiyordu. Artık yalnızca zil,
  ses düzeyi ve Kablosuz hata ayıklama gidiyor.
- Aynı anda gönderilen iki mesaj sırasız ulaşıp bağlantıyı düşürebiliyordu.
- Tekrar dene ya da eşleştirme kaldırma sonrası Mac iki kez dinlemeye başlayabiliyordu; oturum
  açılışında kilitli kalan Anahtar Zinciri de telefonlarda "anahtar değişti" uyarısına yol
  açıyordu.

### Güvenlik

- Telefonlar kısa, 32 bitlik bir parmak iziyle ayırt ediliyordu; eşleşmiş bir cihaz bunu kaba
  kuvvetle bulup başka bir telefonun yerine geçebilirdi. Artık anahtarın tam özeti kullanılıyor.
- El sıkışmanın ortasında unutulan bir telefon gizli bir oturum tutabiliyordu. Güven artık el
  sıkışma bitince yeniden denetleniyor.
- Telefon, Yalnızca başlık ya da Kapalı ayarlı uygulamalarda bile Mac'in istediği bildirim
  eylemlerini çalıştırıyordu.
- Bir dosya adı, gerçek uzantısını Unicode yön işaretlerinin arkasına saklayabiliyordu. İki taraf
  da artık bunları siliyor; Android'de alınan bir APK ya da türü bilinmeyen bir dosya, dosyanın
  kendisi yerine İndirilenler'i açıyor.
- Android 10-12L'de "Hassas içeriği asla gönderme" kuralı parola yöneticilerinin koyduğu işareti
  görmüyordu.
- Güncelleyiciler sağlama dosyasında yanlış satırı eşleyebiliyordu. Artık dosya adının birebir
  tutması gerekiyor; Android'de yükleyici de yalnızca bu uygulamayı kabul ediyor.
- Uygulama ikonları artık yalnızca bildirimi gönderen telefondan isteniyor ve kabul ediliyor.

## 1.0.0 - 2026-09-07

İlk genel sürüm. Android telefonun ve Mac'in doğrudan kendi ağın üzerinden konuşur: sunucu yok,
hesap yok, iki tarafta da üçüncü parti kütüphane yok.

### Eklenenler

- **Pil.** Telefonun şarj seviyesi, şarj durumu ve sıcaklığı; menü çubuğunda isteğe bağlı yüzde
  ve pil azaldığında bir uyarı.
- **İki yönde pano.** Mac'te kopyaladığın, otomatik olarak ya da düğmeye bastığında telefona
  gider. Mac panelini açmak telefondan panosunu ister; Hızlı Ayarlar karosu, bildirimdeki düğme ve
  paylaşım menüsü de gönderir. Parola yöneticisinin hassas diye işaretlediği hiçbir şey yerinden
  çıkmaz. Mac son 50 kaydı aranabilir şekilde tutar.
- **Bildirimler.** Telefon bildirimleri, uygulamanın ikonuyla Bildirim Merkezi'ne gelir. Mac'ten
  yanıtla, eylemleri çalıştır ve kapat; bir tarafta kapatmak diğerinde de temizler. Her uygulama
  için Tam, Yalnızca başlık ya da Kapalı seç. Eleme telefonda yapılır, yani Kapalı gerçekten hiçbir
  şey gönderilmemesi demektir. Mac son 200 bildirimi aranabilir şekilde tutar, tek kullanımlık
  kodları da bir kopyalama düğmesine koyar.
- **Medya ve telefon denetimleri.** Çalan parçayı gör, Mac'ten geç, duraklat ya da oynat. Zili ve
  medya sesini ayarla, bir test bildirimi gönder ya da kaybolan telefonu 30 saniyeye kadar çaldır.
- **Dosyalar.** Telefonun paylaşım menüsünden gönder ya da dosyaları Mac paneline bırak. Otomatik
  kabulü açmadıysan alıcı önce onay verir, her dosya SHA-256 ile doğrulanır ve hiçbir şey senin
  yerine açılmaz.
- **Birden fazla telefon.** Aynı Mac'e birden fazla Android eşleştir. Her birinin kendi sekmesi
  ve kendi pano anahtarı olur, bağlantısı ayrı ayrı kesilebilir.
- **Güncellemeler.** İki uygulama da GitHub'ı günde en fazla bir kez denetler, indirdiğini
  yayınlanan sağlama toplamıyla doğrular ve kendisi kurar. Tek bir anahtar bunu kapatır. Mac
  uygulaması Homebrew'da, APK Obtainium'da da var.
- **Pile hafif.** Telefonda hiç zamanlayıcı çalışmaz: bağlantıyı Mac 240 saniyede bir denetler,
  telefon yalnızca yanıt verir. Bunun gerçekte ne kadar trafik olduğunu Mac'te Ayarlar → Ölçümler
  gösterir.
- İki uygulamada da **İngilizce ve Türkçe**. Yeni bir dil, platform başına tek dosya.

### Güvenlik

- Eşleştirme, P-256 üzerinde Noise-KK benzeri bir el sıkışma ve AES-256-GCM kullanır. İki ekranda
  6 haneli bir kodu onaylarsın; kod, ağdaki kimsenin çevrimdışı eşleşme üretemeyeceği şekilde
  kurulur. Bu, KDE Connect'in 2025'te düzelttiği zayıflık.
- Eşleştirmeden sonra iki taraf birbirinin anahtarını sabitler. Değişen bir anahtar reddedilir ve
  bildirilir, asla sessizce kabul edilmez.
- Her oturum yeni anahtarlar kullanır, bu yüzden kaydedilen trafik sonradan çözülemez; tekrar
  oynatılan bir mesaj bağlantıyı kapatır.
- Mac doğrulanmamış bağlantıları ve eşleştirme sorularını sınırlar; Wi-Fi'ındaki bir yabancı
  eşleşmiş telefonu bağlantıdan düşüremez ya da seni sorulara boğamaz.
- Anahtarlar macOS Anahtar Zinciri'nde ve Android Keystore'da durur. Geçmiş yalnızca Mac'te
  tutulur ve eşleştirmeyi kaldırınca silinir. Günlüklerde hiçbir zaman mesaj içeriği bulunmaz.
- Kripto iki kez yazıldı, CryptoKit'te ve JCE'de; iki betik her push'ta iki yarının uyuştuğunu
  denetler.
