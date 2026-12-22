# Değişiklik günlüğü

Biçim [Keep a Changelog](https://keepachangelog.com/tr/1.1.0/), sürüm numaraları
[Semantic Versioning](https://semver.org/spec/v2.0.0.html) kuralına göre.

`VERSION` dosyasıyla eşleşen `## <sürüm>` bölümü o kararlı sürümün notlarıdır. Yeni kayıtlar
`## Unreleased` altına yazılır; `VERSION` yükseltilince o bölüm yeni sürümün bölümü olur. Beta
derlemeler bunun yerine commit'lerini listeler.

## Unreleased

### Değişenler
- AndroMac artık GNU Genel Kamu Lisansı v3.0 veya sonraki sürümüyle lisanslanıyor. 2.0.0'dan önce yayınlanan her şey MIT Lisansı ile kullanılabilir kalıyor. İki uygulama da telif bilgisini gösteriyor ve lisans metnini içeriyor.
- **Android:** GitHub güncelleme denetimlerini bir süre sınırladığında Güncellemeler bunu söyler ve birkaç dakika sonra yeniden denemeni ister; bağlantı yok demez.
- **Mac:** Panelde iki liste de açıkken pano dört satır kadar yer tutar, bildirimler kalanını alır.

- Mac’te Yazılım Güncelleme, yüklü sürümle yeni sürümü birlikte gösteriyor. Sürüm notlarını kaydırarak okuyabilirsiniz.
- Mac, tek satırlık pano önizlemelerinde daha az bellek kullanıyor. Eşitleme durduğunda pano denetimi de hemen duruyor.
- Android, uzun paylaşım metinlerini önizlerken ve büyük bildirim görsellerini hazırlarken daha az bellek kullanıyor. Yalnızca son kullanılan medya düğmelerinin simgelerini bellekte tutuyor.
- Güncellemeler: yerel test için imzalanan Mac kopyası yayınlanan sürümlere güncellenebiliyor; kendiliğinden kurulmayan güncelleme Mac'te ve telefonda bir kez bildirimle haber veriliyor; Mac kontrolü sistem zamanlayıcısıyla yapıyor, güncel olan telefon her yeniden bağlanmada GitHub'a tekrar sormuyor.
- Bildirim kartları macOS Bildirim Merkezi gibi davranıyor: imleç üzerindeyken × açık kartta da çıkıyor, saat yerine › geliyor, ilk eylem köşede bekliyor ve Bildirimler başlığı paneldekiler için Tümünü Sil sunuyor. Temizle yerine macOS gibi "Sil" yazıyor.
- Pano ve Bildirimler birlikte genişletilince menü çubuğu paneli de uzuyor.
- İşe yaramayan metinler kaldırıldı (depolama ve anahtar ayrıntıları, Bonjour satırı, Android'deki "Depolamaya hiç kaydedilmez"); kopan bağlantı artık yeniden kurulduğunu söylüyor.
- Açılan bildirim kartı telefonun eylemlerini macOS 26 Bildirim Merkezi'ndeki gibi sağda kapsül düğmelerle gösteriyor; Kodu kopyala, Metni kopyala ve Bağlantıyı aç kartın ⋯ menüsüne taşındı. Kartın köşesindeki ×, imleç üzerine gelince kaybolmuyor; Temizle tıklanabiliyor.
- Menü çubuğu panelinde Pano ve Bildirimler birlikte genişletilince panelin yüksekliğini paylaşıyorlar: her biri en az yarısını alıyor, öbürünün bıraktığını kullanıyor ve ikisi de kendi içinde kaydırılıyor.
- Açılan bildirim kartı ve pano kaydı eylemlerini Bildirim Merkezi'ndeki gibi ince çizgiyle ayrılmış tam genişlik satırlarda gösteriyor, hiçbiri kesilmiyor; açılırken Bildirim Merkezi'nin yaylı hareketini kullanıyor.
- Menü çubuğu paneli son bir günün bildirimlerini gösteriyor ve yalnızca aynı uygulamadan art arda gelenleri grupluyor; daha eskiler penceredeki geçmişte kalıyor. Panel ekranın altına kadar uzamıyor, içinde kaydırılıyor.
- Menü çubuğu panelinde Daha Fazla'nın yanında Ayarlar düğmesi var. Açılan bölüm artık gri bir şeridin üstünde durmuyor, açılan bildirim kartı normal renginde kalıyor ve basılan düğmeler küçülmek yerine macOS'taki gibi koyulaşıyor.
- Bildirimi ya da pano kaydını kaydırıp temizlemek menü çubuğu panelinde ve pencerede aynı görünüyor ve aynı hareket ediyor; penceredeki pano geçmişi de artık kaydırılarak temizlenebiliyor.
- Menü çubuğu panelinde bir bildirim, bildirim yığını ya da pano kaydı açılınca bölümü de açılıyor; başlıktaki ok, başlığa tıklanmış gibi aşağı dönüyor.
- Ayarlar yeniden düzenlendi: Genel'de açılış, dil ve görünüm; Yazılım güncelleme'de sürüm ve bütün güncelleme ayarları; Gizlilik ve güvenlik'te şifreleme ve izinler; Gelişmiş'te ağ, ölçümler, kurulum ve sıfırlama. Her satırda sade bir simge var; Gelişmiş'teki başlık ve düğmeler artık ortaya kaymıyor.
- Mac bildirimleri Bildirim Merkezi'nde hepsi AndroMac altında değil, telefondaki uygulamaya göre gruplanıyor; başlıkla aynıysa uygulama adı iki kez yazılmıyor.
- Penceredeki Bildirimler'de telefonda kapanmış bildirimin eylem düğmeleri de görünüyor; panelde olduğu gibi soluk, üzerine gelince nedeni yazıyor.
- Ayarlar → Aramalar ve ekran bölümünden doğrulanmış scrcpy güncellemelerini yansıtma kapalıyken yükleyebilirsiniz. Uygulamayla gelen sürüm yedek olarak kalır.
- Kenar çubuğu, geçmiş filtreleri, konuşma satırları ve ayarlarda paneldeki aralıklar ve yazı stilleri kullanılıyor.
- Menü çubuğu panelinde telefon kısayolları tek sırada. Oynatıcı küçüldü, ses çubuğu doğrudan panelde. Ayarlar, Daha Fazla menüsünde.
- Telefondan gelen bildirime tıklayınca bildirim geçmişi açılır ve ilgili satır vurgulanır.
- Paneldeki Ses modülü Kontrol Merkezi'ndeki gibi açılıyor: telefonun zil sesi, bildirim ve alarm ses düzeyi, yuvarlak Çal, Titreşim ve Sessiz düğmeleri, Ses Ayarları.
- Panelin yüksekliği tam noktaya yuvarlanıyor; kesirli bir yükseklik artık uygulamayı çökertmiyor.
- Telefon çalarken Çaldır kutucuğu Durdur'a dönüşüyor; dokununca çalma Mac'ten duruyor.
- Paneldeki bildirim kartları Bildirim Merkezi'ndeki gibi düz: cam yerine sistem dolgusu, 18 pt köşe, kenar çizgisi ve gölge yok; açılan yığının Daha az göster ve × düğmeleri aynı boyda sistem cam düğmeleri.
- Satırlar, bölüm başlıkları ve kartlar fareyle üstlerine gelince Pil menüsündeki gibi açılıyor; önceden vurgu zor seçiliyordu.
- Telefon kutusu ve Ses, Kontrol Merkezi'nin geniş modülleri gibi kutucuklardan daha az yuvarlak; telefon seçicide seçili bölüm vurgu rengi yerine gri ve açık temada da okunuyor.
- Penceredeki Bildirimler'de kartın ×'i, paneldeki gibi kartın kendi yuvarlak köşesinde; iki kartın arasında boşlukta durmuyor.
- Kaydırılan bildirim listesi başlığın altında bulanık bant olmadan soluyor.
- Paneldeki modüller Kontrol Merkezi'nin köşe ve yüksekliğini paylaşıyor: telefon kutusu, kutucuklar, şarkı kartı, bildirim kartları ve başlıklı yeni Ses modülü.
- Liquid Glass, Apple'ın önerdiği gibi yalnız içeriğin üstünde yüzen kontrollerde: penceredeki kartlar, kenar çubuğundaki telefon kartı, karşılama, eşleştirme ve güncelleme panelleri sistem dolgusunu kullanıyor; Mesajlar yazı alanı kapsül.
- Bildirim kartları üstteki telefon kutusu ve kutucuklarla aynı hizada; yığında alttaki kartlar Bildirim Merkezi'ndeki gibi daha dar.
- Ekran ve Dosyalar'a sağ tıklayınca ayarlarına gidiliyor.
- Çaldır, Ekran, Mesajlar ve Dosyalar, Kontrol Merkezi'nin geniş cam kutucukları oldu, ikişer ikişer ve her biri durumuyla.
- Bildirimin köşesindeki ×, fareyle üstüne gelince Temizle'ye, yığında Tümünü Temizle'ye açılıyor.
- Genel'de Görünüm (Açık, Koyu, Otomatik) ve vurgu rengi seçimi var, Sistem Ayarları'ndaki gibi çizilmiş.
- Mesajlar, Apple Mesajlar'a benziyor: gri baş harf ya da numarada kişi simgesi, listenin kendi seçimi, tam adlar.
- Telefon seçici, Liquid Glass mercekli sistem segment kontrolü oldu.
- Penceredeki telefon kartına tıklamak pencereyi büyütmüyor; telefon simgesi her yerde aynı.
- Bildirim simgeleri Bildirim Merkezi boyunda; düğmeler kapsül; kaydırırken Temizle tek satırda kalıyor; pano satırındaki kopyala düğmesi cam.
- Kenar çubuğu simgeleri varsayılan olarak renkli kutucuk.

- Şarkı kartının bulanık kapağı artık üstündeki düğmeleri kapatmıyor: Çaldır, Ekran, çark ve ⋯ yeniden tıklanıyor.
- Telefon ses çubuğu bırakıldığı yerde kalıyor, bir an eski değere geri atlamıyor.
- Mac ile telefonda farklı AndroMac sürümleri varsa iki taraf da hangisinin eski olduğunu söylüyor ve Güncelle düğmesi gösteriyor.
- Penceredeki uzun bildirim dört satır ve Devamını göster ile görünüyor; resmi tam boy açılıyor.
- Panelde telefon değiştirince panel o telefonun boyuna iniyor, boş alan kalmıyor.
- **Bildirimler Bildirim Merkezi'ndeki gibi.** Her biri kendi yuvarlak kartında, açık ve koyu
  modda panelden açık tonda; aynı uygulamanın bildirimleri üst üste yığılır, alttaki kartların
  kenarı görünür, tıklayınca yığın uygulamanın adı ve "Daha az göster" ile açılır.
- Şarkı kartında kontroller şarkının altında ortada; iki yanda çalarının kendi düğmeleri var
  (Spotify'da karıştır ve beğen, Apple Music'te favori).
- Çaldır, Ekran, Mesajlar, Dosyalar düğmeleri ve telefonun başlık kutusu Denetim Merkezi'ndeki
  gibi Liquid Glass.
- Bildirim kaydırılırken, bırakınca silineceği noktada ve satır açılıp yerine oturduğunda
  trackpad tık diye titrer.
- Kapalı yığın kaydırılınca alttaki kenarları da kayar, Temizle yığının hepsini siler.
- Kapalı yığının herhangi bir yerine tıklamak yığını açar, uygulamanın adına tıklamak kapatır;
  Pano ve Bildirimler başlık satırının tamamı listeyi büyütür, yalnız ok değil.
- Mac yeniden başlayınca telefon kopmuş bağlantıda kalmaz: Mac'in haberi üzerine yoklar, yanıt
  gelmezse birkaç saniyede yeniden bağlanır.
- Bildirim kartları Bildirim Merkezi'ne uyar: kalın başlık, saat en sağda, metin iki satıra
  kadar; açılan yığının başında uygulamanın adı, Daha az göster ve yığının hepsini silen yuvarlak
  düğme var, kartlar birbirinin altından kayarak açılır.
- Mac'in adresi değişince uzaktaki telefonlara haber verir; telefonlar eski adresi aramak yerine
  Mac'i yeniden bulur.
- Bildirimler, Bildirim Merkezi'ndeki gibi bütün listede uygulamaya göre yığılır; kartların
  çerçevesi kalktı. Şarkı kartında kapak büyüdü, düğmeler yanına geçti, arkadaki bulanık kapak
  daha canlı; kapaktaki harf rozeti kalktı.
- Son görülme: Mac'in kenar çubuğundaki kart ve telefonun ana ekranı karşı tarafın en son ne
  zaman bağlı olduğunu yazar. Paneldeki ikinci Ayarlar satırı kalktı, başlıktaki çark duruyor.
- Açılan bildirim simgesini ve başlık satırını korur, metnin tamamını resminin yanında gösterir,
  düğmelerini Bildirim Merkezi'ndeki gibi tek sırada eşit genişlikte dizer.
- **Panel yumuşakça büyüyüp küçülür:** bir liste ya da satır açılınca yeni boyuna atlamaz.
  Bölüm başlığının altına kayan satırlar kesilmez, silikleşip bulanıklaşır.
- **Mac'te albüm kapağı.** Çalan şarkı kapağıyla görünür; kapağın köşesinde çalan uygulamanın
  simgesi, arkada aynı kapak bulanık zemin olarak durur. Telefon kapağı her şarkıda bir kez gönderir.
- Yuvarlak Çaldır, Ekran, Mesajlar ve Dosyalar düğmeleri fareyle üstüne gelince daha az parlar.
- Ayarlar → Gelişmiş artık yalnız okuyla değil başlığından da açılır; AndroMac'i Sıfırla ne
  yaptığını söyleyen satırında durur.
- **Telefonda Material 3 listeleri ve köşeleri.** Gruplu ayar satırları Material'in parçalı
  listesini kullanır, kartlar temanın köşe ölçüsünü alır.
- Telefon uygulaması Mac uygulamasıyla aynı hızda hareket eder: animasyonlar daha kısa ve daha az sekmeli.
- Telefon yerel ağ iznini uygulama açılır açılmaz değil, Eşle ya da Bağlan'a basınca ister; Android 17 bu izni seçilecek cihazların listesi olarak gösterir.
- Telefondaki Ayarlar'da hata raporu paylaşan bir Geliştirici bölümü var: sürümler, bağlantı durumu ve uygulamanın son kayıtları.
- Telefonda eşitleme kutucuklarının ve Ayarlar'daki her satırın bir simgesi var.
- **Daha sade menü çubuğu paneli.** Sistem menülerindeki gibi panelin kendi zemininde satırlar;
  cam yalnızca düğmelerde. Telefonun adı, durumu ve pili tek satırda. Çaldır, Ekran, Mesajlar ve
  Dosyalar adları altında yazan dört yuvarlak düğme. Çalan şarkı Şimdi Çalıyor'daki gibi, altında
  ses düzeyi ve zil modu. Her pano satırı hangi cihazdan ve ne zaman geldiğini gösterir. Telefon
  değiştirmek için ada tıklayın ya da camı sürükleyin.
- **Otomatik bağlanma hep açık.** Telefon ve Mac aynı ağdayken kendiliğinden bağlanır; iki tarafta
  da anahtar ve Bağlantıyı kes kalktı. Kapalı kalmış bir telefon geri gelir.
- **Ayarlar daha az konuşuyor.** Sayfa başlıklarının altındaki cümle ve ayarın adını tekrarlayan
  notlar kalktı. Telefonlar sayfasında telefonlar en üstte; adresler ve anahtar parmak izi yalnız
  fareyle üzerine gelince görünür.
- **Daha düzenli telefon uygulaması.** Bağlıyken ana ekran tek ekrana sığar: daha küçük Mac'e
  gönder düğmeleri, tek satırlık eşitleme satırları, ham adres yok. Ayar ekranlarında geliştirici
  terimleri kalktı.
- **Panelden daha fazlası.** Pano satırları ve bildirimler yerinde açılır; metnin tamamı
  seçilebilir, altında Kopyala ya da Bağlantıyı aç vardır. "2 tane daha göster" listeyi panelin
  içinde büyütür; bölüm başlığı tam geçmişi pencerede açar.
- **Sayfanın ayarları hiçbir şeyi kaydırmadan yanında açılır.** Pencere ayarların genişliği kadar
  büyür, liste yerinde kalır.
- **Bildirimler Bildirim Merkezi'ndeki gibi görünür ve temizlenir.** Pencerede her biri kendi cam
  kartında durur; uygulama ve saat başlığın üstündedir. Pencerede ya da panelde bir bildirimi sola
  kaydırınca yanında Temizle çıkar; satırın sonuna kadar kaydırınca hemen temizlenir. Üzerine
  gelince köşede çıkan × ve sağ tık menüsündeki Temizle de aynı işi yapar. Paneldeki kopyalar da
  kaydırılarak silinir; çift tıklama kopyayı ya da bildirimdeki kodu kopyalar.
- Ayarlar bir tık uzakta: paneldeki telefon adının yanında çark var. Oradaki ad ve pencerenin kenar
  çubuğunun üstündeki telefon kartı telefonun kendi sayfasını açar.
- Telefon şarj olurken menü çubuğunda yüzdenin yanında şimşek, panelde içinde şimşek olan pil
  görünür; macOS kendi pilini böyle gösterir.
- Birlikte gönderilen dosyalar Mac'te de telefonda da hepsinin adını taşıyan tek bildirimle gelir;
  Mac'te bildirime tıklayınca hepsi Finder'da seçili açılır.
- Bildirim kartlarında saat hep aynı köşede durur; düğmeler yalnız bildirim telefonda hâlâ
  duruyorsa görünür. Kopyalanan metindeki uzun tire dizileri listelerde kısalır.
- Penceredeki telefon sayfası aramaları da içerir, ayar sayfalarıyla aynı düzende; pencerenin
  arkasında masaüstü bulanık görünür. Panelde telefon başlığı kendi kutusunda durur, bildirimin ×
  düğmesi satırın sağ köşesindedir, kaydırınca tam boy Temizle çıkar.
- Panelde aynı uygulamanın bildirimleri Bildirim Merkezi'ndeki gibi üst üste toplanır, en yeninin
  altında "… uygulamasından 2 tane daha" yazar. Sağ tıkta 1 Saat Sessize Al, Bugün İçin Sessize Al,
  Sessiz Teslim Et, Kapat ve Bildirim Ayarları var; afişte 1 Saat Sessize Al ve Kapat. Sessizdeki
  uygulamanın bildirimleri listeye yine düşer, afiş ve ses olmadan.
- Paneldeki bölümler Wi-Fi menüsündeki Diğer Ağlar gibi açılır: dönen bir ok, açık başlık hafif
  bir şeritte. Uygulamalar sayfasında her uygulama için bu Mac'te Afiş, Sessizce ya da Kapalı
  seçilir; sessize alınan uygulamada ay simgesi görünür. Panel, sistem menüleri gibi AndroMac Ayarları… satırıyla biter; bildirimin × düğmesi yeniden sol üst köşede ve daha kolay tıklanır, liste açılırken satırlar yumuşakça belirir. Pencerede hiçbir satır ayrı bir kartta durmaz; panelde ve pencerede fareyle üstüne gelinen satır bir menü öğesi kadar belirgin vurgulanır. Panelin pano satırlarında da uzun çizgiler (-----) kısalır.

### Düzeltilenler

- Telefonda kopyalananlar paneli açmadan yine Mac'e gelir. Ağın sessizce kopardığı bağlantı bir
  sonraki kopyalamadan sonra dört saniye içinde yeniden kurulur; otomatik bağlanması kapalı kalan
  telefon artık uzak durmaz.
- Telefon, Mac'in ağından uzaktayken birkaç dakikada bir yeniden denemeyi bırakır, ağ değişimini
  bekler.
- Gelen dosyanın bildirimine tıklayınca dosya Finder'da gösterilir, AndroMac penceresi ayrıca açılmaz.
- Ayarlar ve öbür pencereler, ilk açılışta biraz geç gelseler de, o an kullandığın uygulamanın
  önünde açılır.
- Güncelleme, eşleştirme, dosya ve paylaşım pencereleri normal uygulama pencereleri gibi öne
  gelir: odağı alır, Dock'ta, ⌘-Tab'de ve App Exposé'de görünür.
- Menü çubuğu paneli bir pencere açınca kapanır; zaten açık olan pencere nerede olduğunu
  gösterir.
- Telefonda kopyalanan metin, paneli açmadan daha sık Mac'e gelir: "Bağlantı adresini kopyala",
  "Copy link address" gibi düğmeler de kopya sayılır; telefon yeniden bağlanırken yapılan kopya
  bağlantı gelince gider.
- Galaxy telefonda birkaç saniye arayla yapılan kopyaların hepsi Mac'e gelir ve kopya, telefon
  "Kopyalandı" gösterdiği anda gider. Önceden 8 saniye içindeki ikinci kopya kayboluyordu.
- AndroMac telefonun Etkin uygulamalar listesinden durdurulunca kopya senkronu, Erişilebilirlik
  kapatılıp açılana kadar kapalı kalmaz. İzin bir kez adb ile verilirse (`adb shell pm grant
  dev.andromac android.permission.WRITE_SECURE_SETTINGS`) uygulama onu kendisi yeniden açar.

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
