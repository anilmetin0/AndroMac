// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import Foundation
import Testing
@testable import AndroMacKit

/// Most cases come from AOSP's `NotificationOtpDetectionHelperTest`, the suite of the detector
/// this is a port of; they are prefixed with a context word here, since this port always needs one.
struct VerificationCodeTests {

    private func code(_ text: String) -> String? { VerificationCode.find(in: text) }

    // MARK: what should be offered

    @Test func findsACodeAnnouncedByAContextWord() {
        #expect(code("Your verification code is 481920") == "481920")
        #expect(code("G-728301 is your Google code") == "728301")
        #expect(code("OTP 1234 expires in 5 minutes") == "1234")
        #expect(code("Use 90210 to sign in") == "90210")
        #expect(code("Your code 8821, valid until 1830") == "8821")
    }

    @Test func turkishContextWordsWithTheirSuffixes() {
        #expect(code("Doğrulama kodunuz: 4821") == "4821")
        #expect(code("Tek kullanımlık şifreniz 90210") == "90210")
        #expect(code("DOGRULAMA KODU 553311") == "553311")
        #expect(code("Güvenlik kodu 8842") == "8842")
        #expect(code("ŞİFRENİZ: 774411") == "774411")
        #expect(code("Giriş için 5521 kodunu kullanın") == "5521")
    }

    @Test func theCodeAndNotTheNumbersAroundIt() {
        for text in [
            "1234 nolu kartinizin internet alisveris sifresi 482910 dir.",
            "1234 no'lu kartınız için 3D Secure şifreniz: 482910",
            "1234 ile biten kartınızla ödeme şifreniz 482910",
            "Your code for card ending in 1234 is 482910",
            "Order 7731920 confirmation code 482910",
            "Giriş kodunuz 482910. 5000 TL işlem",
            "25000 TL ödeme için şifreniz 482910",
            "482910: Kredi kartı onay şifreniz",
            "Bu kodla devam et: 482910",
            "E-posta kodunuz: 482910",
            "Şifreniz 482910 saat 15:30'a kadar geçerlidir",
        ] { #expect(code(text) == "482910", "\(text)") }
    }

    @Test func theSendersNumberIsNoCode() {
        #expect(VerificationCode.find(title: "2235", text: "Doğrulama kodunuz 481920") == "481920")
        #expect(VerificationCode.find(title: "Şifre", text: "4821") == "4821")
    }

    @Test func pricesProgrammesAndOffersAreNoCodes() {
        for text in [
            "Şifrenle giriş yap, 25000 TL krediyi kap",
            "Mobil şifreni kullan, 50000 TL kredi hemen hesabında",
            "Sign in and get 10000 points",
            "TÜBİTAK 1501 kodlu çağrı açıldı",
            "Yarışma kodu 2204",
            "Vergi kodu 9041",
            "PNR kodunuz ABC123",
            "SAVE20 kodunu kullan, 20 TL kazan",
            "Use code WINTER25 for 25% off",
            "2027: kod festivali başlıyor",
            "Güvenlik için 3340 numarasını arayın",
        ] { #expect(code(text) == nil, "\(text)") }
    }

    @Test func lengthsAndShapes() {
        #expect(code("code 1235") == "1235")
        #expect(code("code 123G5") == "123G5")
        #expect(code("code 123456F8") == "123456F8")
        #expect(code("code 123 456") == "123456")
        #expect(code("code G-FD-745") == "G-FD-745")
        #expect(code("code g4zy75") == "g4zy75")
        #expect(code("code 123") == nil)
        #expect(code("code 123G") == nil)
        #expect(code("code 123T56789") == nil)
        #expect(code("code 12 345") == nil)
        #expect(code("code TEFHXES") == nil)
        #expect(code("code 6--7893") == nil)
        #expect(code("code 123码456") == nil)
    }

    @Test func boundariesAroundTheCode() {
        #expect(code("your code is:G-345821") == "345821")
        #expect(code("your code is \nG-345821") == "345821")
        #expect(code("your code is 'G-345821'") == "345821")
        #expect(code("your code is [G-345821]") == "345821")
        #expect(code("you code is G-345821.") == "345821")
        #expect(code("your code isG-345821") == nil)
        #expect(code("your code is G-345821for real") == nil)
        #expect(code("your code is 4 G-345821") == nil)
        #expect(code("your code is G-345821$") == nil)
        #expect(code("you code is 'G-345821_'") == nil)
        #expect(code("your code is4:G-345821") == nil)
    }

    /// Mail that has a number and, somewhere near it, a word that also goes with codes.
    @Test func newslettersHaveNoCode() {
        for text in [
            "BiGGNITE-2027/1 Başvuruları Başladı | TÜBİTAK 1812 BiGG Yatırım Programı. Girişimcilik fikrinle başvur",
            "TÜBİTAK 1812 programı girişimcilere destek veriyor",
            "Access to the 2027 programme opens on Monday",
            "Kodlama kampı 2027 kayıtları açıldı",
            "Kod festivali bu yıl İstanbul'da, 2027 programı yayında",
            "Güvenlik zirvesi 2027 kayıtları başladı",
            "Sign in to see 4500 new jobs",
            "İndirim kodu 48213 ile alışveriş yap",
            "Use promo code SAVE20 at checkout",
            "Şifreni değiştir, 1500 TL kazan",
            "Posta kodu 06420 olan adresin güncellendi",
            "Error code 50012 while syncing",
        ] { #expect(code(text) == nil, "\(text)") }
    }

    @Test func aYearCanStillBeACode() {
        #expect(code("Your code is 2027") == "2027")
        #expect(code("Use 1234 to sign in") == "1234")
        #expect(code("Doğrulama kodunuz: 1987") == "1987")
        #expect(code("2045 giriş kodunuz") == "2045")
        #expect(code("Kodlarınız hazır: 553311") == "553311")
    }

    @Test func aYearThatIsSaidToBeTheCode() {
        for text in [
            "2045 is your verification code", "2045 is your Instagram code", "2045 Acme giriş kodunuz",
            "Your verification code for Acme is 2045", "Your login code for Google: 2045", "Doğrulama numaranız: 2045",
        ] { #expect(code(text) == "2045", "\(text)") }
        for text in [
            "The code festival of 2027", "Your code for the 2027 summit", "Kod yarışması için 2027 başvuruları",
            "2027 is your year to learn to code. Join us",
        ] { #expect(code(text) == nil, "\(text)") }
    }

    @Test func aCodeCanBeCalledANumber() {
        for text in [
            "Doğrulama numaranız: 4821", "Güvenlik numaranız 4821", "Giriş yapmak için 4821 numarasını kullan",
            "Use verification number 4821", "Your verification number is 4821",
        ] { #expect(code(text) == "4821", "\(text)") }
        for text in ["Sign in to see order number 4821", "Güvenlik için sipariş numaranız 4821"] { #expect(code(text) == nil, "\(text)") }
    }

    @Test func anAmountIsNotACode() {
        for text in ["Şifreni değiştir, 1500 ₺ kazan", "Use the code, get 1500$ back", "Şifre yenile, 1500 TRY kazan", "code, 1500 € off"] {
            #expect(code(text) == nil, "\(text)")
        }
        #expect(code("Enter code 4821 try again if it fails") == "4821")
    }

    @Test func datesAndPhoneNumbersAreNotCodes() {
        #expect(code("code 01-01-2001") == nil)
        #expect(code("code 1-1-01") == nil)
        #expect(code("code (888) 888-8888") == nil)
        #expect(code("code 888-888-8888") == nil)
        #expect(code("1-1-01 is the date of your code T3425") == "T3425")
        #expect(code("code 34-58-30") == "34-58-30")
        #expect(code("code 888-777-6666 then code 1543 code") == "1543")
    }

    @Test func threeLowercaseLettersAreNotACode() {
        #expect(code("code 34agb") == nil)
    }

    // MARK: context

    @Test func contextWordsAreWholeWords() {
        #expect(code("login This is a false positive 45430") == "45430")
        #expect(code("LoGiN This is a false positive 45430") == "45430")
        #expect(code("two-factor This is a false positive 45430") == "45430")
        #expect(code("pins This is a false positive 4543") == nil)
        #expect(code("gaping This is a false positive 4543") == nil)
        #expect(code("backspin This is a false positive 4543") == nil)
        #expect(code("This is a false positive 4543") == nil)
    }

    @Test func laterContextCanQualifyAnEarlierOrLaterCandidate() {
        let distant = "login " + String(repeating: "x", count: 51)
        #expect(code(distant + " 481920 is your code") == "481920")
        #expect(code(distant + " 1234. Nothing! OTP 685239") == "685239")
        #expect(code(distant + " 1234. Nothing! OTP") == nil)
    }

    @Test func contextMustBeCloseAndInTheRightSentence() {
        #expect(code("context word: code. This sentence has the actual value of 434343") == "434343")
        #expect(code("your code is \n 34343") == "34343")
        #expect(code("context word: code. One sentence. actual value 34343") == nil)
        #expect(code("34343 is a number. This number is a code") == nil)
        #expect(code("context word: code. \(String(repeating: "f", count: 60)) value of 434343") == nil)
        #expect(code("34343 \(String(repeating: "f", count: 60)) code") == nil)
    }

    // MARK: what must stay silent

    /// A processor's instruction set in a forum mail was offered as a code.
    @Test func productsStandardsAndSizesAreNotCodes() {
        for text in [
            "Intel Community · [Intel Community] Re: AVX-512 code path is slower", "Compile your code with AVX-512",
            "Intrinsics code AVX-512 example", "AVX-512 kodu yavaş çalışıyor",
            "Security: CVE-20261 needs access", "The code uses SHA256 now", "Access the 1080p stream", "Your login page: HTML5 video",
            "Kod derlemesi i7-12700K üzerinde", "x86-64 code only", "Code review for ISO-27001", "Password manager 512GB offer",
            "Sign in to see RTX5090 prices", "Şifreleme AES-256 ile", "Issue 48213: code cleanup", "Build 27123 code signing failed",
            "Sign in like 50000 users", "Şifre yöneticisini 50000 kullanıcı seçti",
        ] { #expect(code(text) == nil, "\(text)") }
    }

    @Test func aCodeWithLettersStillCounts() {
        for text in [
            "Your code is AB1234", "Your verification code: AB1234", "Your Acme code for the website is AB1234", "Use code AB1234 to sign in",
            "AB1234 is your Acme code", "Doğrulama kodunuz: AB1234", "Kodunuz AB1234", "AB1234 giriş kodunuz", "AB1234 kodunu kullan",
            "Doğrulama kodunu gir: AB1234",
        ] { #expect(code(text) == "AB1234", "\(text)") }
    }

    @Test func skipsRejectedCandidatesAndStopsAtTheFirstValidCode() {
        #expect(code("code 34agb then OTP 126634 then OTP 784401") == "126634")
        #expect(code("code 01-01-2001 then OTP 126634 then OTP 784401") == "126634")
    }

    @Test func ordinaryMessagesOfferNothing() {
        #expect(code("DEDİKONDU (6 mesaj): Sülo · çıkmaz") == nil)
        #expect(code("AI · AIS Field, Milvus Robotics ve diğer şirketler") == nil)
        #expect(code("See you in 2026") == nil)
        #expect(code("Flight 1234 departs 5678") == nil)
        #expect(code("Siparişiniz 482913 onaylandı") == nil)
        #expect(code("483927") == nil)
        #expect(code("") == nil)
    }

    @Test func onlyACodeIsEverTyped() {
        for code in ["481920", "G-FD-745", "AB12cd", "123456789012"] { #expect(VerificationCode.canType(code)) }
        for text in ["", "481 920", "4819\n", "1234567890123", "rm -rf", "٤٨١٩", "şifre1", "12;34"] {
            #expect(!VerificationCode.canType(text))
        }
    }
}
