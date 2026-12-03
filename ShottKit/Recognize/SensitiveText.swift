import Foundation

/// Finds private details in one line of recognized text: email addresses, phone numbers, card numbers, IBANs, IP
/// addresses, one-time codes and API keys. Pure string work, so it is tested without Vision.
enum SensitiveText {
    /// The ranges to hide, in order, with overlaps merged.
    static func ranges(in line: String) -> [Range<String.Index>] {
        let ns = line as NSString
        let whole = NSRange(location: 0, length: ns.length)
        var found: [NSRange] = []

        for (pattern, group) in patterns {
            for match in pattern.matches(in: line, range: whole) {
                let range = match.range(at: group)
                guard range.location != NSNotFound else { continue }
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
        for match in phoneDetector?.matches(in: line, range: whole) ?? [] {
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

    // MARK: Patterns

    nonisolated(unsafe) private static let email = regex(
        #"[A-Z0-9._%+-]+@[A-Z0-9-]+(?:\.[A-Z0-9-]+)*\.[A-Z]{2,}"#)
    nonisolated(unsafe) private static let card = regex(#"(?<![\d-])\d(?:[ -]?\d){12,18}(?![\d-])"#)
    nonisolated(unsafe) private static let iban = regex(
        #"\b[A-Z]{2}\d{2}(?: ?[A-Z0-9]){11,30}\b"#, caseInsensitive: false)
    nonisolated(unsafe) private static let ipv4 = regex(
        #"(?<!ersion )(?<![\w.])(?:(?:25[0-5]|2[0-4]\d|1?\d?\d)\.){3}(?:25[0-5]|2[0-4]\d|1?\d?\d)(?![\w.])"#)
    /// A code named as one: "code 482913", "OTP: 4821", "PIN is 0042". Only the digits are hidden.
    nonisolated(unsafe) private static let code = regex(
        #"\b(?:code|otp|pin|passcode|password|verification)\b\D{0,16}?(\d{4,8})\b"#)
    /// A code given before its name: "482913 is your verification code".
    nonisolated(unsafe) private static let codeFirst = regex(
        #"\b(\d{4,8})\b(?=\s+is\s+your\b[^.\n]{0,24}\b(?:code|otp|pin|passcode))"#)
    /// A value assigned to a key, token, secret or password: "api_key=...", "Token: ...". The name may be part of a
    /// longer one joined with `_` or `-`, as in "client_secret=..." and "AWS_SECRET_ACCESS_KEY=...".
    nonisolated(unsafe) private static let assigned = regex(
        #"(?<![A-Z0-9])(?:api[_-]?key|token|secret|password|passwd)"#
            + #"(?:[_-](?:access|key|id|token|secret|value|hash)){0,3}\s*[:=]\s*["']?([^\s"']{8,})"#)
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
        (email, 0), (card, 0), (iban, 0), (ipv4, 0), (code, 1), (codeFirst, 1), (assigned, 1), (secret, 0),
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
        return true
    }

    /// The longest start of `range` that the pattern's check accepts, ending on a character, not a separator.
    private static func longestValidStart(
        of range: NSRange, in ns: NSString, pattern: NSRegularExpression
    ) -> NSRange? {
        var length = range.length - 1
        while length > 0 {
            let candidate = NSRange(location: range.location, length: length)
            let text = ns.substring(with: candidate)
            if let last = text.last, !last.isWhitespace, last != "-", accepts(text, pattern: pattern) {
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
