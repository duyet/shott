import Foundation

/// Finds private details in one line of recognized text: email addresses, phone numbers, card numbers, IBANs, IP
/// addresses, one-time codes, passwords and API keys. Pure string work, so it is tested without Vision.
enum SensitiveText {
    /// The ranges to hide, in order, with overlaps merged.
    static func ranges(in line: String) -> [Range<String.Index>] {
        // Match on the folded text and map the ranges back onto `line`: the text Vision read, not the text drawn.
        let text = folded(line)
        let ns = text as NSString
        let whole = NSRange(location: 0, length: ns.length)
        var found: [NSRange] = []

        for (pattern, group) in patterns {
            for match in pattern.matches(in: text, range: whole) {
                let range = match.range(at: group)
                guard range.location != NSNotFound else { continue }
                if pattern === hexKey, followsDigestLabel(in: ns, before: range.location) { continue }
                if accepts(ns.substring(with: range), pattern: pattern) {
                    found.append(range)
                } else if pattern === card || pattern === iban,
                    let shorter = longestValidStart(of: range, in: ns, pattern: pattern)
                {
                    // A card followed by its expiry, or an IBAN followed by the BIC, runs on past its end.
                    found.append(shorter)
                }
            }
        }
        for match in phoneDetector?.matches(in: text, range: whole) ?? [] {
            let digits = ns.substring(with: match.range).filter(\.isNumber).count
            // Nine digits or more, and no more than a phone number can have, so card and order numbers are judged by
            // their own patterns.
            if (9...15).contains(digits) { found.append(match.range) }
        }

        var merged: [NSRange] = []
        for range in found.sorted(by: { $0.location < $1.location }) {
            if let last = merged.last, range.location <= NSMaxRange(last) {
                merged[merged.count - 1] = NSUnionRange(last, range)
            } else {
                merged.append(range)
            }
        }
        return merged.compactMap { Range($0, in: line) }
    }

    // MARK: Look-alike letters

    /// Letters of the Cyrillic and Greek alphabets that look like a Latin one. Vision reads a monospace font as
    /// these, so "API_KEY" comes back with a Cyrillic A, P and I, "api_key" with a Cyrillic p and i, and no name
    /// pattern matches. Each maps one UTF-16 unit to one, so a range found in the folded text is the same range in
    /// the original.
    static let confusables: [Unicode.Scalar: Unicode.Scalar] = [
        // Cyrillic capitals
        "\u{0410}": "A", "\u{0412}": "B", "\u{0415}": "E", "\u{041A}": "K", "\u{041C}": "M", "\u{041D}": "H",
        "\u{041E}": "O", "\u{0420}": "P", "\u{0421}": "C", "\u{0422}": "T", "\u{0423}": "Y", "\u{0425}": "X",
        "\u{0405}": "S", "\u{0406}": "I", "\u{0408}": "J",
        // Greek capitals
        "\u{0391}": "A", "\u{0392}": "B", "\u{0395}": "E", "\u{0396}": "Z", "\u{0397}": "H", "\u{0399}": "I",
        "\u{039A}": "K", "\u{039C}": "M", "\u{039D}": "N", "\u{039F}": "O", "\u{03A1}": "P", "\u{03A4}": "T",
        "\u{03A5}": "Y", "\u{03A7}": "X",
        // Lower case: Cyrillic, then the Greek omicron
        "\u{0430}": "a", "\u{0435}": "e", "\u{043E}": "o", "\u{0440}": "p", "\u{0441}": "c", "\u{0443}": "y",
        "\u{0445}": "x", "\u{0455}": "s", "\u{0456}": "i", "\u{0458}": "j", "\u{03BF}": "o",
    ]

    /// The line with each look-alike letter replaced by its Latin one, so the patterns below see "API_KEY". Same length
    /// as `line` in UTF-16 units, so ranges found in it index `line` too.
    static func folded(_ line: String) -> String {
        String(String.UnicodeScalarView(line.unicodeScalars.map { confusables[$0] ?? $0 }))
    }

    // MARK: Patterns

    nonisolated(unsafe) private static let email = regex(
        #"[\p{L}\p{N}._%+'-]+@[\p{L}\p{N}-]+(?:\.[\p{L}\p{N}-]+)*\.\p{L}{2,}"#)
    nonisolated(unsafe) private static let card = regex(#"(?<![\d-])\d(?:[ -]?\d){12,18}(?![\d-])"#)
    nonisolated(unsafe) private static let iban = regex(
        #"\b[A-Z]{2}\d{2}(?: ?[A-Z0-9]){11,30}\b"#, caseInsensitive: false)
    nonisolated(unsafe) private static let ipv4 = regex(
        #"(?<!ersion )(?<![\w.])(?:(?:25[0-5]|2[0-4]\d|1?\d?\d)\.){3}(?:25[0-5]|2[0-4]\d|1?\d?\d)(?!\w|\.\w)"#)
    /// A code named as one: "code 482913", "OTP: 4821", "PIN is 0042". Only the digits are hidden.
    nonisolated(unsafe) private static let code = regex(
        #"\b(?:code|otp|pin|passcode|password|verification)\b\D{0,16}?(\d{4,8})\b"#)
    /// A code given before its name: "482913 is your verification code".
    nonisolated(unsafe) private static let codeFirst = regex(
        #"\b(\d{4,8})\b(?=\s+is\s+your\b[^.\n]{0,24}\b(?:code|otp|pin|passcode))"#)
    /// A password, passcode or PIN given a value, however short: "Password: hunter2", "PIN=7x9q". Only the value is
    /// hidden. A name with no value after it ("Forgot password?", "Pin to top") is left alone.
    nonisolated(unsafe) private static let named = regex(
        #"(?<![A-Z0-9])(?:password|passwd|passcode|pin)["']?\s*[:=]\s*["']?([^\s"']{4,})"#)
    /// A bearer token in an authorization header: "Authorization: Bearer abc.def...". Only the token is hidden.
    nonisolated(unsafe) private static let bearer = regex(#"\bbearer\s+([A-Za-z0-9._~+/=-]{16,})"#)
    /// A value assigned to a key, token, secret or password: "api_key=...", "Token: ...". The name may be part of a
    /// longer one joined with `_` or `-`, as in "client_secret=..." and "AWS_SECRET_ACCESS_KEY=...".
    nonisolated(unsafe) private static let assigned = regex(
        #"(?<![A-Z0-9])(?:api[_-]?key|token|secret|password|passwd)"#
            + #"(?:[_-](?:access|key|id|token|secret|value|hash)){0,3}["']?\s*[:=]\s*["']?([^\s"']{8,})"#)
    /// A token in UUID form (version 1-8, as generators write it): "3f2b8c1e-9d4a-4b7e-8a61-5c0d2e7f9a14".
    nonisolated(unsafe) private static let uuid = regex(
        #"(?<![0-9A-Z_-])[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}(?![0-9A-Z_-])"#)
    /// A lowercase hex key of 32 characters or more: "9f86d081884c7d659a2feaa0c55ad015". Git hashes and labelled
    /// digests are left alone (see `isHexKey` and `followsDigestLabel`).
    nonisolated(unsafe) private static let hexKey = regex(
        #"(?<![0-9A-Za-z_-])[0-9a-f]{32,}(?![0-9A-Za-z_-])"#, caseInsensitive: false)
    /// A base32 one-time-password seed, as one run or in groups of four: "JBSWY3DPEHPK3PXP", "JBSW Y3DP EHPK 3PXP".
    nonisolated(unsafe) private static let base32 = regex(
        #"(?<![A-Za-z0-9_-])(?:[A-Z2-7]{16,32}|(?:[A-Z2-7]{4}[ -]){3,7}[A-Z2-7]{4})(?![A-Za-z0-9_-])"#,
        caseInsensitive: false)
    /// A 7 or 8 digit local phone number that a phone word names: "Call me at 555-0132", "Tel: 5550132". Longer
    /// numbers are found by the phone detector. With no word before it, a short run of digits is too often an id.
    nonisolated(unsafe) private static let phoneNamed = regex(
        #"\b(?:phone|tel|mobile|cell|fax|whatsapp|call)\b(?:\s+(?:me|us|number|no|at|on|is))*[\s:#.-]{0,3}"#
            + #"(\d(?:[ .-]?\d){6,7})(?![ .-]?\d)"#)
    /// A card number that a card word names, even when it fails the Luhn check because Vision misread a digit:
    /// "Card number 4242 4242 4242 4241". With no card word, such a number is left to the Luhn check.
    nonisolated(unsafe) private static let cardNamed = regex(
        #"\b(?:card|visa|mastercard|amex|debit|credit)\b[^\d\n]{0,24}?"#
            + #"(\d{4}(?:[ -]?\d{4}){3}|\d{4}[ -]?\d{6}[ -]?\d{5})(?![\d-])"#)
    /// Keys with a known prefix, JSON web tokens, and long runs that mix letters and digits.
    nonisolated(unsafe) private static let secret = regex(
        [
            #"\b(?:sk|pk|rk)[-_][A-Za-z0-9_-]{16,}"#,
            #"\bgh[pousr]_[A-Za-z0-9]{20,}"#,
            #"\bxox[abposr]-[A-Za-z0-9-]{10,}"#,
            #"\bAKIA[0-9A-Z]{16}\b"#,
            #"\bAIza[0-9A-Za-z_-]{30,}"#,
            #"\beyJ[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{4,}"#,
            #"\b[A-Za-z0-9_]{24,}\b"#,
        ].joined(separator: "|"), caseInsensitive: false)

    nonisolated(unsafe) private static let patterns: [(NSRegularExpression, Int)] = [
        (email, 0), (card, 0), (iban, 0), (ipv4, 0), (code, 1), (codeFirst, 1), (named, 1), (bearer, 1),
        (assigned, 1), (secret, 0), (uuid, 0), (hexKey, 0), (base32, 0), (phoneNamed, 1), (cardNamed, 1),
    ]

    nonisolated(unsafe) private static let phoneDetector = try? NSDataDetector(
        types: NSTextCheckingResult.CheckingType.phoneNumber.rawValue)

    private static func regex(_ pattern: String, caseInsensitive: Bool = true) -> NSRegularExpression {
        // The patterns are fixed in code, so a failure here is a programming error caught by the tests.
        try! NSRegularExpression(pattern: pattern, options: caseInsensitive ? [.caseInsensitive] : [])
    }

    private static func accepts(_ text: String, pattern: NSRegularExpression) -> Bool {
        if pattern === card { return passesLuhn(text.filter(\.isNumber)) }
        if pattern === iban { return isIBAN(text.filter { !$0.isWhitespace }) }
        if pattern === secret { return looksLikeKey(text) }
        if pattern === bearer { return isBearerToken(text) }
        if pattern === hexKey { return isHexKey(text) }
        if pattern === base32 { return isBase32Seed(text) }
        return true
    }

    /// A bearer token has a digit, or mixes upper and lower case. A hyphenated word such as "bearer
    /// authentication-based" has neither.
    private static func isBearerToken(_ text: String) -> Bool {
        text.contains(where: \.isNumber)
            || (text.contains(where: \.isUppercase) && text.contains(where: \.isLowercase))
    }

    /// A hex key mixes digits and letters. Exactly 40 characters is a git commit hash, shown in every log.
    private static func isHexKey(_ text: String) -> Bool {
        text.count != 40 && text.contains(where: \.isNumber) && text.contains(where: \.isLetter)
    }

    /// A word named for its hash, as in "commit 3b18...", "sha256 9f86...", "md5: ...", is a public checksum.
    private static func followsDigestLabel(in ns: NSString, before location: Int) -> Bool {
        let start = max(0, location - 14)
        let context = ns.substring(with: NSRange(location: start, length: location - start)).lowercased()
        let label = #"\b(?:sha[-\d]*|md5|commit|checksum|digest|hash)\b"#
        return context.range(of: label, options: .regularExpression) != nil
    }

    /// A seed has digits (2-7) and mostly letters. A long upper-case word has no digit, and a spaced number has no
    /// letter.
    private static func isBase32Seed(_ text: String) -> Bool {
        text.contains(where: \.isNumber) && text.filter(\.isLetter).count >= 6
    }

    /// The longest start of `range` that the pattern's check accepts, ending on a character, not a separator.
    private static func longestValidStart(
        of range: NSRange, in ns: NSString, pattern: NSRegularExpression
    ) -> NSRange? {
        var length = range.length - 1
        while length > 0 {
            let candidate = NSRange(location: range.location, length: length)
            let text = ns.substring(with: candidate)
            // Cut only where a group ends, so a long number that fails its check is not shortened into one that passes.
            let next = ns.substring(with: NSRange(location: NSMaxRange(candidate), length: 1))
            if let last = text.last, !last.isWhitespace, last != "-", next == " " || next == "-",
                accepts(text, pattern: pattern)
            {
                return candidate
            }
            length -= 1
        }
        return nil
    }

    /// A card number passes the Luhn check. Most other long digit runs, such as order numbers, do not.
    static func passesLuhn(_ digits: String) -> Bool {
        guard (13...19).contains(digits.count) else { return false }
        var sum = 0
        for (index, character) in digits.reversed().enumerated() {
            guard var digit = character.wholeNumberValue else { return false }
            if index % 2 == 1 {
                digit *= 2
                if digit > 9 { digit -= 9 }
            }
            sum += digit
        }
        return sum % 10 == 0
    }

    /// The ISO 13616 check: move the first four characters to the end, letters to numbers, mod 97 is 1.
    static func isIBAN(_ text: String) -> Bool {
        guard (15...34).contains(text.count) else { return false }
        let rearranged = text.dropFirst(4) + text.prefix(4)
        var remainder = 0
        for character in rearranged.uppercased() {
            let value: Int
            if let digit = character.wholeNumberValue {
                value = digit
            } else if let ascii = character.asciiValue, (65...90).contains(ascii) {
                value = Int(ascii) - 55
            } else {
                return false
            }
            remainder = (value < 10 ? remainder * 10 + value : remainder * 100 + value) % 97
        }
        return remainder == 1
    }

    /// A key has a known prefix, or mixes upper case, lower case and at least three digits. Plain long words,
    /// identifiers and numbers do not.
    private static func looksLikeKey(_ text: String) -> Bool {
        let known = [
            "sk-", "sk_", "pk-", "pk_", "rk-", "rk_", "ghp_", "gho_", "ghu_", "ghs_", "ghr_",
            "xox", "AKIA", "AIza", "eyJ",
        ]
        if known.contains(where: text.hasPrefix), text.count >= 20 { return true }
        let hasDigit = text.filter(\.isNumber).count >= 3
        let hasUpper = text.contains(where: \.isUppercase)
        let hasLower = text.contains(where: \.isLowercase)
        return hasDigit && hasUpper && hasLower
    }
}
