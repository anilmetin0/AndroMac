# Değişiklik günlüğü

Biçim [Keep a Changelog](https://keepachangelog.com/tr/1.1.0/), sürüm numaraları
[Semantic Versioning](https://semver.org/spec/v2.0.0.html) kuralına göre.

`VERSION` dosyasıyla eşleşen `## <sürüm>` bölümü o kararlı sürümün notlarıdır. Yeni kayıtlar
`## Unreleased` altına yazılır; `VERSION` yükseltilince o bölüm yeni sürümün bölümü olur. Nightly
derlemeler bunun yerine commit'lerini listeler.

## Unreleased

AndroMac 2.0 telefonundaki uygulamaları Mac'te pencerelerde açıyor, telefonda süren işleri menü çubuğunda gösteriyor. İki tarafın da tasarımı yeni, altındaki bağlantı daha hızlı ve daha kararlı.

### Güncellemeden önce
- Mac'i ve telefonu birlikte güncelle. Sürümler farklıysa iki uygulama da hangisinin geride olduğunu söyler.
- Otomatik bağlanma anahtarı kalktı. Bağlantısını kestiğin telefon yeniden bağlanır, Bağlantıyı kes artık bir saat sürer; istemediğin telefon için Unut'u kullan.
- AndroMac artık GNU Genel Kamu Lisansı v3.0 veya sonraki sürümüyle lisanslanıyor. 2.0.0'dan önce yayınlanan her şey MIT Lisansı ile kullanılabilir kalıyor.

### Yeni
- **Telefon uygulamaları kendi pencerelerinde.** Yeni Uygulamalar sayfasında bir uygulamaya tıkla ya da bir bildirimde Pencerede aç'ı seç; uygulama telefondaki oranlarıyla büyük bir pencerede açılır. Birden fazla uygulama yan yana durur. Telefonun ekranı açıksa açık, kapalıysa kapalı kalır.
- **Canlı Etkinlikler.** Telefonda bir zamanlayıcı, ses kaydı, yol tarifi ya da teslimat başlayınca ya da şarkı çalınca Mac'in menü çubuğunda kendiliğinden beliriyor, kalan süreyi ya da ilerlemeyi gösteriyor. Tıklayınca telefondaki düğmeleri açılıyor, bitince kayboluyor. Kendi ayar sayfasından tek tek uygulamaları kapatabilir ya da yalnızca panelde gösterebilirsin.
- **Telefonun müziği Mac'in kendi oynatıcısında.** Telefonda çalan parça Denetim Merkezi'nde görünüyor, medya tuşlarıyla kontrol ediliyor. macOS 27.3 ve sonrasında menü çubuğunda sistemin kendi yerinde duruyor. Oynat ve duraklat anında görünüyor.
- **Telefonun Mac'in kumandası.** Sesi ayarla, sessize al, ekranı kapat, Mac'i kilitle ya da telefonu trackpad ve klavye olarak kullan. Mac'te Müzik ya da Spotify'da çalan parça da görünüyor. Trackpad ve klavye, Mac'te izin verene kadar kapalı kalır.
- **Yeni menü çubuğu paneli.** Çaldır, Ekran, Mesajlar ve Dosya gönder, telefonun adı ve pilinin altında tek sırada. Son kullandığın uygulamalar tek tık uzakta. Pano öğeleri ve bildirimler yerinde açılıyor, birden fazla bildirim aynı anda açık kalabiliyor. Panel açtığın şeyle birlikte uzuyor, iki sütunda iki liste birlikte açılıp kapanıyor.
- **Mac'teki gibi çalışan bildirimler.** Kartlar uygulamaya göre yığılıyor, kaydırınca siliniyor ve telefondaki düğmeleri gösteriyor. Tıklayınca metnin tamamı ve büyük görsel açılıyor. Sağ tıkla bir uygulamayı bir saatliğine ya da bugünlüğüne susturabilir, sessizce teslim ettirebilirsin. Doğrulama kodu tek tıkla kopyalanıyor, **Kodu doldur** ise kodu imlecin bulunduğu alana yazıyor. İstersen her uygulama kendi adı, simgesi ve grubuyla bildirim gönderir, AndroMac yerine Gmail yazar. Bildirimin üstünde Yanıtla ya da Kodu doldur gibi en çok işine yarayacak işlem tek tık uzakta, Sil ise hiçbir zaman orada değil.
- **Yeni simge**, Mac'in önünde bir Android telefon. macOS 26 ve sonrasının açık, koyu, saydam ve renkli simge stiline, Android 13 ve sonrasının temalı simgelerine uyuyor. Mac'te de telefonda da Ayarlar'dan lacivert, grafit ya da açık rengi seç. Menü çubuğundaki telefon, seninkinin pili kadar dolu, şarj olurken üzerinde şimşek var.
- **QR kodla telefon uygulaması.** Mac'teki ilk açılış ve telefon eşleşene kadar panel, uygulamayı telefona indiren bir kod gösteriyor. Telefondan başladıysan kurulumu, Mac uygulamasını nereden alacağını gösteriyor ve bağlantıyı sana gönderebiliyor.
- **İmzalı ve taranmış.** Mac uygulaması Apple Developer ID ile imzalı ve Apple'ın otomatik zararlı yazılım taramasından geçiyor. macOS ek adım istemeden açar, Anahtar Zinciri de güncellemelerden sonra sormaz.
- **Yeni pencere.** Telefonun kendi sayfası var. Aramalar, bildirimler, pano ve dosyalar ayarlarını listenin yanında açıyor. Her ayarın tek bir yeri var, sırası telefondakiyle aynı, menü çubuğuna Telefon menüsü geldi; açık ya da koyu görünümü ve vurgu rengini seçebilirsin. Yeni bildirimlerin sayısı kenar çubuğunda görünür.
- **Pil widget'ı.** Masaüstünde ve Bildirim Merkezi'nde eşleşmiş her telefonun pilini ve bağlantısını gösteriyor. Orta boyu Mesajlar, Bildirimler, Pano ve Uygulamalar sayfalarını da açıyor.
- **Telefonda iki ana ekran widget'ı.** Birinde Mac'in pili, çalan parça; pano, dosya ve kumanda düğmeleri var. Küçük olanı pili halka olarak gösteriyor.
- **Mac'ler bulundukça listeleniyor.** Telefondaki liste sen bakarken doluyor, tanıdığı Mac işaretli görünüyor.
- **Bu telefon hakkında.** Telefonun sayfası, Kablosuz hata ayıklama açıkken kendi ana ekran resmini, değilken duvar kâğıdının renklerini gösteriyor; modeli, Android sürümü, güvenlik güncellemesi ve adresi de orada.
- **Kuantum bilgisayarlara hazır şifreleme.** macOS 26 ve sonrasında her bağlantının anahtarları ML-KEM-1024'ten de geliyor. Bugün kaydedilen trafiği ileride bir kuantum bilgisayar da açamaz. İki cihaz ayrıca yalnızca kendilerinin bildiği bir sır paylaşıyor; anahtarını çözen biri bile onlardan birinin yerine geçemez.
- **Mac'te daha iyi korunuyor.** Geçmişin, Anahtar Zinciri'nde duran yeni ve rastgele bir anahtarla şifreleniyor. Dosyaları da macOS 15 ve sonrasının başka uygulamalara kapattığı bir klasöre taşındı.
- **Lisanslar uygulamalarda.** İki uygulama da içerdiği yazılımların lisans metinlerini ayarlarından açıyor.
- **Pilin ne kadar süresi kaldı.** Yüzdenin yanında: telefon ya da Mac şarjdayken dolmasına, değilken bitmesine kalan süre. Telefonun sayfasında sıcaklık ve şarj döngüsü de var.
- **Güncellemeler istediğin sıklıkta.** İki uygulama da her gün, her hafta ya da her ay bakabiliyor, istersen hiç bakmıyor.
- **Tek tıkla geri bildirim.** Mac'teki ve telefondaki Ayarlar, sorun ya da fikir formunu açıyor. AndroMac hâlâ kullanım verisi toplamıyor.
- **Takip edebildiğin güncellemeler.** Bekleyen güncelleme panelin en üstünde duruyor, penceresi neyin değiştiğini ve indirmenin ne kadar ilerlediğini gösteriyor, yeniden başlayınca aynı notlar Türkçe ya da İngilizce yine açılıyor.
- **Dosya aktarımı Canlı Güncelleme olarak.** Android 16 ve sonrasında aktarılan dosyanın yüzdesi telefonun durum çubuğunda görünüyor.
- **Çalan parça.** Kapağının renkleri üzerinde parça, sürükleyebildiğin bir ilerleme çubuğu, karıştır ve beğen gibi oynatıcının kendi düğmeleri ve zil, bildirim, alarm seslerini gösteren bir Ses bölümü. İki parmak ya da fare tekerleği, üzerinde durduğun sürgüyü kaydırıyor.
- **Yeni telefon uygulaması**, Material 3 Expressive ile. Alttaki cam çubuk Ana sayfa, Mac, Pano ve Ayarlar arasında geçiriyor; ana sayfada Mac'te çalan ve gönderme düğmeleri duruyor, ayarlar kısaldı, büyük yazı ve geniş ekranlar destekleniyor.
- **Evden uzaktayken.** **Bu Mac'e her yerden ulaş**'ı açınca eşleşmiş telefon Mac'i mobil veride ya da başka bir Wi-Fi'da VPN ve hesap olmadan buluyor. Varsayılan olarak kapalı. Tailscale gibi kendi VPN'in de çalışıyor, adımları iki tarafta da görünüyor. Mac, fişe takılıyken uyanık kalabiliyor.
- **Aramalar Mac'te.** Gelen arama Mac'te Yanıtla ve Reddet ile görünüyor; bunun için Wi-Fi yetiyor. Mac üzerinden konuşmak için tek anahtar, Bluetooth ile eşleştirdiğin telefonu buluyor ya da eşleştiriyor. Arama menü çubuğunda ve panelde kişinin adı, süre, sessize alma, tuş takımı ve sesi Mac ile telefon arasında taşıyan düğmeyle görünüyor. Mac'ten numara da arayabilirsin.
- **Aramalar sayfası.** Mac penceresinde son aramalar, kişiler ve tuş takımı. Telefonda Son aramalar ve kişiler'i aç; Mac onları sayfayı açtığında ister ve kaydetmez.
- **İzinler sırayla.** İlk açılışta İzin ver, sayfadaki izinleri tek tek ister ve bitince sonraki sayfaya geçer. macOS, açıklayan sayfadan önce bir şey sormaz.
- **macOS ayarlarında adım adım rehber.** Bu Mac'i kontrol et'in yanındaki İzin ver… doğru listeyi açar, yanındaki küçük pencere de macOS 27.3'teki yeni yolun her adımını gösterir. Telefonda Erişilebilirlik ve Rahatsız Etmeyin, AndroMac'in satırında açılır.
- **Güncellemeden sonra yenilikler.** İki uygulama da öne çıkan yenilikleri ilk açılışta bir kez gösterir. Telefonda Ayarlar → Değişiklikler her sürümde neler değiştiğini internetsiz de listeler.
- **Telefonun kilidini Mac'ten aç.** PIN'i Touch ID arkasında saklarsan başka odadaki kilitli telefon, ekranını Mac'te açtığında açılıyor, pencereyi kapattığında yeniden kilitleniyor. Başta kapalı.
- İki uygulamadaki **Sorun bildir**, kişisel bilgi içermeyen bir rapor kaydedip GitHub'daki formu sürümler dolu olarak açıyor.
- **Birden fazla Mac.** Telefon evde de işte de bulunduğu ağdaki kayıtlı Mac'e bağlanıyor. Tanıdığı bir Mac için yeniden kod istemiyor, ikinci bir telefon da ilkinin hemen ardından eşleştirilebiliyor.
- **Uzun aradan sonra Touch ID.** İki cihazın da kilidini bir süredir açmadıysan telefonun ekranı ve uygulamaları Mac'te ancak Touch ID ya da parolayla açılıyor. İstersen her seferinde sorsun ya da hiç sormasın.
- **İstediğinde bağlantıyı kes.** Telefonda, bildiriminde ya da Mac'te telefonun sayfasında tek dokunuş telefonu bir saat uzak tutuyor. Bağlan hemen geri getiriyor.
- **Mac'te bildirimler üzerinde daha çok denetim.** Her telefon için ayrı ayar, istediğin bildirim sesi, bütün uyarıları duraklatma, yalnızca uygulama adını gösteren afişler ve telefonu kullanırken sessizlik. Geçmişler eski kayıtlarını silebiliyor.
- **Her uygulamanın bildirimleri için ayrı sayfa.** Telefondan ne gönderileceğini, bu Mac'te nasıl görüneceğini ve hangi sesin çalacağını seç; bir sonraki bildirimin ne yapacağını resimde gör. Son bildirim gönderen uygulamalar telefonda da üstte. Eski adı Sadece başlık olan seçenek artık Yalnız uygulama adı, çünkü gönderdiği tam olarak bu.
- **Birlikte değişen ayarlar.** Bildirimleri, panoyu, medyayı, Canlı Etkinlikleri ya da telefonun pilini bir cihazda açıp kapatınca öteki de değişiyor; o an bağlı değilse bağlanınca. Birden fazla telefon ya da Mac eşleşmişse her cihaz kendi ayarını koruyor.
- **Siri, Kestirmeler ve Spotlight.** Siri'den telefonu çaldırmasını, pilini söylemesini, telefona metin göndermesini, ekranını göstermesini ya da bir uygulamasını açmasını iste; ya da bunları kendi kestirmelerine ekle. Türkçe ve İngilizce.
- **Telefondaki simgede kısayollar.** AndroMac simgesine basılı tutunca panoyu ya da dosya gönderebilir, Mac'i kontrol edebilirsin.
- **Bağlantılar Mac'te açılıyor.** Telefondaki paylaşım menüsünden gönderdiğin sayfa Mac'in tarayıcısında açılıyor.
- **İkisinde de Rahatsız Etmeyin.** Rahatsız Etmeyin'i paylaş'ı açarsan telefonda ya da Mac'te açtığın öbüründe de açılıyor, kapatınca orada da bitiyor.
- **Görüşmede sessiz telefon.** Bu Mac'te görüşürken telefonu sessize al'ı açarsan Mac'te bir uygulama mikrofonu kullanırken telefon susuyor, sonra zili eski hâline dönüyor.
- **Telefonun sesi Mac'te**, ekranı olmadan.
- Menü çubuğu simgesine sağ tıklayıp paneli açmadan telefonu çaldır, dosya gönder, ekranını yansıt ya da bildirimleri sustur.
- Mac'te kopyaladığın en geç 0,65 saniye yerine yaklaşık 0,15 saniyede telefona çıkıyor, bağlantı bir an koptuğunda kopyaladığın da dönünce gidiyor. Telefonda kopya, ikinci bir bildirimin sırasını beklemeden ilk işarette okunuyor.
- Telefonda duraklatılan zamanlayıcı ya da şarkı Mac'te yaklaşık 0,3 saniyede görünüyor; zamanlayıcıda bu iki saniyeyi bulabiliyordu. Geri sayım iki ekranda aynı saniyeyi gösteriyor.
- Canlı etkinlikte bastığın düğme, telefon yanıt verene kadar soluklaşıyor.
- Menü çubuğundaki canlı etkinlik dar kalıyor: uzun yazılar kısalıyor, çalan aramada arayanın adı görünüyor.
- Yeni bildirim telefondan 0,2 saniye daha erken çıkıyor, ekranı kapalıyken de.
- Uzun bildirim panelde bütün açılıyor: başlık, metin ve düğmeler hep görünüyor, yalnız metin kayıyor ve kenarında silikleşiyor. Hızlı eylem düğmesi artık metnin üstüne binmiyor.
- İki uygulamanın ve simgenin köşeleri macOS'taki yumuşak eğriyle çiziliyor.
- macOS 26 ve sonrasında AndroMac sistemin kendi Liquid Glass camını kullanıyor ve ayarlarına uyuyor: Görünüm'deki cam kaydırıcısı, Saydamlığı azalt ve Kontrastı artır. İki ya da üç telefon varsa macOS 27'de paneldeki sekmeler Etkinlik Monitörü'ndeki gibi parmağının altında kayıyor.
- İmlecin altında çıkan × bir bildirimi, bir pano kaydını, bir yığını ya da bütün listeyi temizliyor, Bildirim Merkezi'ndeki gibi. Telefonda kaydırmak tek bir kopyayı temizliyor.
- Telefonun pano geçmişi uzun metni yerinde, bağlantıyı tarayıcıda açıyor.
- Bir sayfanın ayarlarından ya da bağlantıyla geldiğin sayfadan iki parmakla yana kaydırarak, ⌘[ ve ⌘] ile ya da araç çubuğundaki düğmelerle geri dön. ⌘F listede arıyor. Sayfalar araç çubuğunun altında yumuşakça kayboluyor.
- Uygulama simgeleri ve bildirim görselleri sonradan belirmek yerine panel açıldığında hazır oluyor.
- Ekran yansıtma telefonun ekranını her pikseli ve her karesiyle gösteriyor, telefon destekliyorsa H.265 ile. Daha hafif hazır ayarlar bir tık uzakta. Uygulama scrcpy 5.2 ile geliyor ve doğrulanmış güncellemeler sunuyor.
- **Dosyalar sayfası** gönderdiklerini ve aldıklarını listeliyor. Bir dosyayı oradan başka bir uygulamaya sürükleyebilir, tıklayıp hızlıca bakabilir, göndermek için dosyaları sayfaya bırakabilirsin. Bildirimdeki görsel de dışarı sürüklenebiliyor.
- Panel iki sütun olabiliyor, bildirimler telefonun yanında duruyor. Ayarlar → Genel'den seçebilirsin.
- Alınan dosyaların klasörünü seçebilirsin. Birlikte gönderilen dosyalar tek bildirimle geliyor.
- Telefon tam dolunca uyarı ve telefonda Mac'in pili.
- Ekran yansıtma ve uygulama pencereleri için ş, ğ, ı gibi harfleri de yazan bir klavye ayarı.
- AndroMac başka dillere hazır. README her dilin ne kadarının bittiğini, [TRANSLATING.md](https://github.com/anilmetin0/AndroMac/blob/main/docs/TRANSLATING.md) nasıl yardım edebileceğini gösteriyor.

Canlı Etkinlikler, kod doldurma, bağlantı açma, görüşmede sessiz telefon ve ekransız ses fikirleri için [nsozturk](https://github.com/nsozturk)'a teşekkürler.

### Düzeltilenler
- Telefonda kopyaladıkların, saniyeler arayla kopyalasan ya da bağlantı sessizce kopmuş olsa bile panel açılmadan Mac'e ulaşıyor.
- Windows Bağlantısı olan Samsung telefonlarda kopyalanan metin, başka bir uygulamanın iletisi kapansın diye yaklaşık dört saniye beklemiyor.
- Bültenler, fiyatlar, kart numaraları ve sipariş numaraları artık doğrulama kodu sayılmıyor.
- Bağlantı kısa süre koptuğunda ya da sessizce öldüğünde gelen bildirim de saniyeler içinde Mac'te görünüyor.
- Bildirimin düğmesi tek başına "Vazgeç" ya da "Reddet" olmuyor: bir soru sorulduğunda iki yanıt da görünüyor.
- Mac yeniden başlayınca ya da adresi değişince telefon saniyeler içinde yeniden bağlanıyor.
- Büyük bir dosya yavaş ağda bağlantıyı artık koparmıyor. Gönderilemeyen dosya sessizce kaybolmuyor, bildiriliyor.
- Birden çok telefonda, ağa katılan telefon paneli, Mesajlar'ı ve bırakılan dosyaları kullandığın telefondan artık almıyor.
- Mac'te temizlenen bildirimler telefon yeniden bağlanınca geri gelmiyor.
- Bildirimler, Android onları sonradan sessize almış olsa da yeniden bağlanınca Mac'teki düğmelerini koruyor.
- Yazıp göndermediğin mesaj kısa bir kopmada silinmiyor.
- Bir telefonu unutmak bildirimlerini ve bekleyen dosyalarını siliyor; son telefonu unutmak iki geçmişi de temizliyor.
- Paneldeki Tümünü Temizle, bütün geçmişi silecekse önce soruyor.
- Pencereleri ⌘Q ile kapatmak, yanıt bekleyen eşleştirme ya da dosya sorusunu artık kapatmıyor.
- Güncelleme, süren aramanın bitmesini bekliyor.
- Parola yöneticisinden kopyalanan metin artık panelde görünmüyor.
- APFS olmayan harici disklere dosya alınabiliyor; çıkarılan disk seçtiğin klasörü sıfırlamıyor.
- Yeni bir Mac'in kodunu reddedince telefon, eşleşmiş olduğu Mac'le kalıyor.
- Telefon, aldığı dosya bozuksa bunu söylüyor, birlikte gönderilen dosyalar için tek sonuç gösteriyor ve güncellemeyi kurmadan önce aktarımın bitmesini bekliyor.
- Bildirimlerdeki uzun düğme adları kesilmek yerine alt satıra geçiyor.
- Telefondaki AndroMac bildirimine dokunmak her seferinde yeni bir ekran açmak yerine açık olan ekrana dönüyor.
- Android'in arka planda kapattığı telefon uygulaması artık "sürekli duruyor" uyarısı vermiyor. Bağlantının bu durumda da sürmesi için sınırsız pil kullanımına izin ver.
- Mac, ekran kilitliyken de bildirim ve pano geçmişini kaydediyor. O sırada gelen görseller kayboluyordu.
- Mac'i yokken paylaşılan dosya o Mac'i bekliyor, başka bir Mac'e hiç gönderilmiyor.
- Telefondaki eski bir kopya, sonradan gönderdiğin ya da kopyaladığın metnin yerine geçmiyor.
- Telefonun arama ekranında Bluetooth'u seçince görüşme telefona geri dönmüyor, Mac'te kalıyor.
- Telefonun ekranı öbür pencerelerin önünde açılıyor.
- Dosyaları menü çubuğu simgesine sürükleyince telefonların simgenin altından açılıyor, imleci izliyor ve dosyanın ulaştığını gösteriyor.
- Fotoğraflar'dan, Mail'den ya da tarayıcıdan sürüklediğin görsel ve dosyalar da AndroMac'e bırakılabiliyor.
- Telefonu bekleyen dosyalar, AndroMac kapanıp açılsa da gönderiliyor.
- Telefon eşleştirmeye baştan başlayınca Mac'teki kod da onunkine uyuyor. Mac'in unuttuğu telefon tekrar tekrar eşleşme istemek yerine bunu söylüyor.
- Başka yerde yazarken bastığın tuş, o an açılan eşleştirme ya da dosya sorusunu artık yanıtlamıyor.
- Mac'te parola yöneticisinden kopyalanan metin telefonda hassas olarak işaretleniyor ve pano geçmişine girmiyor.
- Bluetooth ile arama eşleştirmesi Android 13 ve üstünde artık başarısız görünmüyor; kapsama alanından çıkıp kopan aramalar yeniden bağlanıyor.
- Mac'teki görüşme için sessize alınan telefon, Mac uyumadan ya da uygulama kapanmadan önce eski zil düzenine dönüyor.
- Kulaklık takmak ya da Mac'in oynat tuşuna basmak, telefonda çoktan duraklattığın müziği artık başlatmıyor.
- Bluetooth aramaları, Mac ya da Bluetooth'u kapalıyken açıldıktan sonra ilk denemede bağlanıyor.
- Mac'te unutulan telefon hemen yeni bir eşleştirme isteği göstermiyor.
- Mac'teki karşılama penceresi telefonun henüz eşleşmediğini söylüyor; telefondaki kurulum da pil izninin neden önemli olduğunu anlatıyor.
- Android 12 ve üstünde başka hiçbir uygulama telefondaki eşleştirme kodunun ya da “Mac’e gönder” sorusunun üstüne çizim yapamaz.

### Performans
- İki uygulama da pano önizlemeleri, bildirim görselleri ve simgeler için daha az bellek kullanıyor. Eşitleme durunca Mac panoyu denetlemeyi hemen bırakıyor.
- Telefon, Mac'in ağından uzaktayken yeniden denemek yerine ağın değişmesini bekliyor.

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
