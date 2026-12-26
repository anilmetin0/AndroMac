// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import Foundation

/// Finds the one-time code inside a notification, so the panel and the banner can offer to copy
/// just that.
///
/// The job this solves: a bank or a login sends "Your verification code is 481920", and the user
/// reads six digits off the Mac screen and types them somewhere else. The code is already on the
/// Mac — it should be one click, not a transcription.
///
/// The rules are Android's own: a port of AOSP `NotificationOtpDetectionHelper` (ExtServices,
/// Apache 2.0), the detector Android 15 uses to hide codes from untrusted listeners. Its shape
/// regex, its date and phone-number false positives and its context rule are kept as they are;
/// its English context words gain Turkish ones, and four digits need more than a word that only hints at one. Where AOSP falls back to "any code-shaped run"
/// when it cannot tell the language, this always takes the language path: a candidate counts only
/// with a context word near it. A copy button on the wrong notification is worse than none.
public enum VerificationCode {

    // MARK: shape (AOSP, with [0-9] for \d: ICU's \d also takes Arabic-Indic and other digits)

    /// Line start, or after an opening bracket, quote, `=`, `>`, an ideograph, a colon not after a
    /// digit, or a space not after a digit. Not consumed.
    private static let start = #"(^|(?<=((^|[^0-9])\s)|[>("'=\[\p{Ideographic}]|[^0-9]:))"#
    /// A digit or a letter that is not an ideograph.
    private static let otpChar = #"([[0-9\p{Alphabetic}]&&[^\p{Ideographic}]])"#
    private static let otpCharWithDash = "(\(otpChar)-?)"
    /// At least one digit within the run.
    private static let findDigit = "(?=\(otpCharWithDash){0,7}[0-9])"
    /// 5 to 8 characters, dashes allowed between them, not after the last.
    private static let otpChars = "(\(otpCharWithDash){4,7}\(otpChar))"
    /// Line end, a space not before a digit, an ideograph, or closing punctuation. Not consumed.
    private static let end = #"(?=\s[^0-9]|$|:\s|\p{Ideographic}|[.?!,)'\]"])"#
    private static let fourDigits = "([0-9]{4})"
    private static let sixDigitsWithSpace = #"([0-9]{3}\s[0-9]{3})"#

    private static let allOTP =
        "\(start)((\(findDigit)\(otpChars))|\(fourDigits)|\(sixDigitsWithSpace))\(end)"

    /// Dates with dashes and ten-digit phone numbers look like codes and are not.
    private static let dateWithDashes = "([0-3]?[0-9]-[0-3]?[0-9]-([12][0-9])?[0-9][0-9])"
    private static let phoneWithSpace = #"(\(?[0-9]{3}\)?(-|\s)?[0-9]{3}(-|\s)?[0-9]{4})"#
    /// No known code has three lowercase letters in a row ("34agb").
    private static let threeLowercase = #"\p{Ll}{3}"#

    // MARK: context

    /// Words that make a nearby run a code. English is AOSP's list plus "sign in"; the Turkish ones
    /// take any suffix ("kodunuz", "şifreniz"), and spell out İ/ı, which case folding does not
    /// pair with i. Not "girişim" (a start-up) nor "kodlama" (programming) or "1501 kodlu": a newsletter about
    /// any of them had a program's number offered as a code.
    ///
    /// The first list names a code outright. The words of the second ("sign in", "güvenlik") also turn
    /// up in ordinary mail, where a bare four-digit number is a year, a price or a programme.
    private static let namingWords = [
        #"pin"#, #"pass[-\s]?(?:code|word)"#, #"TAN"#, #"otp"#, #"code"#,
        #"kod(?!la(?!r|\b)|lu|ak|ein)\w*"#, #"[şs][iİı]fre\w*"#, #"parola\w*"#,
    ]
    private static let hintWords = [
        #"2fa"#, #"(?:two|2)[-\s]?factor"#, #"log[-\s]?in"#, #"sign[-\s]?in"#, #"auth(?:enticat(?:e|ion))?"#, #"secret"#,
        #"verif(?:y|ication)"#, #"one(?:\s|-)?time"#, #"access"#, #"validat(?:e|ion)"#, #"do[ğg]rulama\w*"#,
        #"tek\s?kullan[iİı]ml[iİı]k"#, #"g[iİı]r[iİı][şs](?![iİı]m)\w*"#, #"g[üu]venl[iİı]k\w*"#,
    ]
    /// Codes that sign nobody in: "indirim kodu", "zip code".
    private static let otherCodes: String = {
        let turkish = "indirim|kupon|promosyon|yar[ıI][şs]ma|vergi|[şs]ube|u[çc]u[şs]|rezervasyon|sipari[şs]|proje|program|kampanya|hediye|davet|referans|(?<!e-)posta|hata|[üu]r[üu]n|ders|takip|[üu]lke|alan|kare|kaynak"
            .replacingOccurrences(of: "i", with: "[iİı]")
        let english = "discount|coupon|promo(tion)?|gift|voucher|invite|referral|zip|postal|area|country|error|status|tracking|source|product|course|dress|qr|bar|booking|reservation|flight|order|tax|branch"
        return "\\b((\(turkish)|qr|bar|pnr)\\s?kod\\w*|(\(english))[-\\s]?codes?)\\b"
    }()
    /// What follows an amount. The lira's code only in capitals: "4821 try again" is no amount.
    private static let unit = #"^\s?([₺€$£%]|((?-i:TRY)|tl|usd|eur|gbp|lira|dolar|euro|dollars?|pounds?|puan|points?|adet|ki[şs]i|people|users?|kullan[iİı]c[iİı]|takip[çc]i|followers?|views?|izlenme|g[üu]n|days?|saat(?!\s[0-9])|hours?|km|kg|gb|mb)\b)"#
    /// Digits that name something else: "card ending in 1234", "Order 7731920", "sonu 1234 olan kart".
    private static let nameBefore = #"(?i)\b(ending(\s(in|with))?|order|invoice|ticket|issue|case|bug|build|version|port|talep|s[üu]r[üu]m|sipari[şs]|fatura|son[uU]|son\s(4|d[öo]rt)\shanesi)(\s(no|number|numaras\w*))?\W{1,3}$"#
    /// "1234 nolu kartınız", "1234 ile biten kartınız", "3340 numarasını ara".
    private static let nameAfter = #"(?i)^\s?(no['’]?lu|numaral[ıiI]|ile\s(biten|sonlanan)|numaras[iİı]n(a|[iİı]\s+ara\w*))\b"#
    /// Where a word with a digit in it ("SAVE20") is money off.
    private static let offer = #"(?i)\b(indirim|kupon|sepet|kazan|off|discount|checkout)|%\s?[0-9]|[0-9]\s?%"#
    /// "verification number 4821", "Doğrulama numaranız: 4821": the number is the code.
    private static let calledNumber = #"(?i)^\s+(numara\w*|number(\s+is)?)\W{1,3}$"#
    /// "4821 numarasını kullan".
    private static let usedAsNumber = #"(?i)^\s+numaras[iİı]n[iİı]\b"#
    /// "2045 is your Instagram code", "Your code for Acme is 2031": said to be the code, so it is no year.
    private static let saidToBe = #"(?i)^\s+(is\s+your\s(\S+\s){0,3}|for\s.+(\s+is\s+|:\s*))$"#
    /// "2045 Acme giriş kodunuz".
    private static let yours = #"(?i)n[uüiİı]z$"#

    /// The shape of a product, a standard or a size: "AVX-512", "SHA256", "ISO-27001", "i7-12700K", "x86-64",
    /// "1080p", "512GB". Mail about computers is full of them, and of the word "code".
    private static let namedThing = #"^([A-Za-z]{2,}-?[0-9]+[A-Za-z]{0,2}|[A-Za-z][0-9]{1,2}-[0-9]+[A-Za-z]{0,2}|[0-9]{2,4}-?[A-Za-z]{1,3})$"#
    /// "Your code is AB1234", "code: AB1234", "kodunuzu girin: AB1234": what stands between the two.
    private static let announces = #"(?i)^(\s+(is|gir\w*|yaz\w*|kullan\w*))?(\s*[:=]\s*|\s+)["'“‘(\[]?$"#
    /// "your code AB1234", "use code AB1234": what stands before the word.
    private static let asksFor = #"(?i)\b(your|use|enter)\s+(\S+\s+){0,2}$"#
    /// "AB1234 giriş kodunuz", not "AVX-512 ile kodunuz".
    private static let few = #"(?i)^\s+((?!ile\b|i[çc]in\b|with\b|for\b)\S+\s+){0,3}$"#
    /// "AB1234 kodunu kullan".
    private static let asked = #"(?i)^\s+\S+\s+(gir|yaz|kullan)"#

    /// AOSP reads at most this much of a notification.
    private static let maxLength = 600
    /// How far a context word may sit from the code, in characters.
    private static let reach = 50

    private static let options: NSRegularExpression.Options =
        [.caseInsensitive, .dotMatchesLineSeparators, .anchorsMatchLines]
    // Patterns are constants, so a failure is a programming error the tests catch at once.
    // swiftlint:disable force_try
    private static let otpRegex = try! NSRegularExpression(pattern: allOTP, options: options)
    private static let falsePositiveRegex = try! NSRegularExpression(
        pattern: "\(start)(\(dateWithDashes)|\(phoneWithSpace))\(end)", options: options)
    private static let lowercaseRegex = try! NSRegularExpression(pattern: threeLowercase)
    private static let contextRegex = try! NSRegularExpression(
        pattern: #"\b(?:("# + namingWords.joined(separator: "|") + ")|" + hintWords.joined(separator: "|") + #")\b"#, options: options)
    private static let otherCodesRegex = try! NSRegularExpression(pattern: otherCodes, options: options)
    // swiftlint:enable force_try

    /// The code in this text, or `nil` when there is nothing worth offering.
    public static func find(title: String, text: String) -> String? {
        // A title without a letter is the sender's number.
        find(in: [title, text].filter { $0.contains(where: \.isLetter) || $0 == text && !$0.isEmpty }.joined(separator: " · ").replacingOccurrences(of: "\n", with: " "))
    }

    public static func find(in text: String) -> String? {
        let text = String(text.prefix(maxLength))
        guard text.utf8.contains(where: { (UInt8(ascii: "0")...UInt8(ascii: "9")).contains($0) }) else { return nil }
        let whole = NSRange(text.startIndex..., in: text)
        let ns = text as NSString

        guard contextRegex.firstMatch(in: text, range: whole) != nil else { return nil }
        // Only a text with something code-shaped in it gets this far.
        lazy var words: [(range: NSRange, names: Bool)] = {
            let others = otherCodesRegex.matches(in: text, range: whole).map(\.range)
            return contextRegex.matches(in: text, range: whole)
                .filter { word in !others.contains { NSIntersectionRange($0, word.range).length > 0 } }
                .map { ($0.range, $0.range(at: 1).location != NSNotFound) }
        }()
        let falsePositives = falsePositiveRegex.matches(in: text, range: whole).map(\.range)

        var result: String?
        otpRegex.enumerateMatches(in: text, range: whole) { match, _, stop in
            guard let range = match?.range else { return }
            // Inside a date or a phone number: that is what it is.
            if falsePositives.contains(where: { NSIntersectionRange($0, range).length == range.length }) { return }
            let candidate = ns.substring(with: range)
            if lowercaseRegex.firstMatch(in: candidate, range: NSRange(candidate.startIndex..., in: candidate)) != nil { return }
            let fourDigits = candidate.count == 4 && candidate.allSatisfy(\.isNumber)
            let year = fourDigits && (candidate.hasPrefix("19") || candidate.hasPrefix("20"))
            let rest = ns.substring(from: NSMaxRange(range))
            func has(_ text: String, _ pattern: String) -> Bool { text.range(of: pattern, options: .regularExpression) != nil }
            if candidate.allSatisfy(\.isNumber) {
                if has(rest, "(?i)" + unit) || has(rest, nameAfter) || has(ns.substring(to: range.location), nameBefore) { return }
                if fourDigits, rest.hasPrefix(":") { return }       // "2027: ..." is a heading
            } else if candidate.filter(\.isLetter).count > 2, has(text, offer) { return }
            let thing = has(candidate, namedThing)
            let found = words.contains { word, names in
                guard let between = between(word, range, in: ns) else { return false }
                if thing {
                    // A word near it says nothing here: the text has to call it the code.
                    guard names else { return false }
                    let owned = has(ns.substring(with: word), yours)
                    if word.location > range.location { return has(between, saidToBe) || (owned && has(between, few)) || has(rest, asked) && between.utf16.count == 1 }
                    if has(between, saidToBe) { return true }
                    return has(between, announces) && (owned || between.utf16.count > 1 || has(ns.substring(to: word.location), asksFor))
                }
                guard fourDigits else { return true }
                let gap = between.utf16.count, number = has(between, calledNumber)
                guard number || names || (gap <= 20 && has(rest, usedAsNumber)) else { return gap <= 6 && !year }
                // Next to a year the word has to be right there: "code 2027", not "the code festival of 2027".
                return !year || (gap <= 12 && !between.hasPrefix(" for ")) || number || has(between, saidToBe)
                    || (word.location > range.location && has(ns.substring(with: word), yours))
            }
            guard found else { return }
            result = normalized(candidate)
            stop.pointee = true
        }
        return result
    }

    /// Only what a code is made of may be typed for the user: a crafted notification cannot make the
    /// Mac press Return or type a sentence.
    public static func canType(_ code: String) -> Bool {
        code.wholeMatch(of: /[A-Za-z0-9-]{1,12}/) != nil
    }

    /// What stands between the two, if they are near by AOSP's rule: the word before the code, at most
    /// `reach` characters away, in the same or the previous sentence; or after it, in the same sentence.
    private static func between(_ word: NSRange, _ code: NSRange, in text: NSString) -> String? {
        let first = NSMaxRange(word) <= code.location
        let start = NSMaxRange(first ? word : code), gap = (first ? code : word).location - start
        guard gap >= 1, gap <= reach else { return nil }
        let between = text.substring(with: NSRange(location: start, length: gap))
        let sentenceEnds = between.unicodeScalars.count { ".?!".unicodeScalars.contains($0) }
        return sentenceEnds <= (first ? 1 : 0) ? between : nil
    }

    /// What gets typed: "123 456" is 123456, and Google's "G-728301" is 728301. A code that mixes
    /// letters and dashes otherwise ("G-FD-745") is copied as shown.
    private static func normalized(_ code: String) -> String {
        let compact = code.filter { !$0.isWhitespace }
        if let dash = compact.lastIndex(of: "-") {
            let prefix = compact[..<dash], digits = compact[compact.index(after: dash)...]
            if !prefix.isEmpty, prefix.allSatisfy({ $0.isLetter && $0.isASCII }),
               digits.count >= 4, digits.allSatisfy({ $0.isASCII && $0.isNumber }) {
                return String(digits)
            }
        }
        return compact
    }
}
