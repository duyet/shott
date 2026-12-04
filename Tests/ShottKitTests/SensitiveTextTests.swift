import Testing
@testable import Shott

/// Auto-hide must catch what leaks a person's identity or access, and leave a chat's ordinary words, times and
/// prices alone, or every screenshot would open covered in boxes.
struct SensitiveTextTests {
    private func found(_ line: String) -> [String] {
        SensitiveText.ranges(in: line).map { String(line[$0]) }
    }

    @Test func findsAnEmailAddress() {
        #expect(found("Send to jane.doe@example.com today") == ["jane.doe@example.com"])
    }

    @Test func findsACardNumberThatPassesLuhn() {
        #expect(found("Card 4242 4242 4242 4242 exp 09/29") == ["4242 4242 4242 4242"])
    }

    @Test func skipsALongNumberThatFailsLuhn() {
        #expect(found("Order 1234 5678 9012 3456 shipped").isEmpty)
    }

    @Test func findsAPhoneNumber() {
        let matches = found("Call me at +1 415 555 0132 later")
        #expect(matches.count == 1)
        #expect(matches.first?.contains("555") == true)
    }

    @Test func findsAValidIBAN() {
        #expect(found("IBAN DE89 3704 0044 0532 0130 00") == ["DE89 3704 0044 0532 0130 00"])
    }

    @Test func findsAnIPAddress() {
        #expect(found("Server 192.168.1.20 is up") == ["192.168.1.20"])
    }

    @Test func hidesOnlyTheDigitsOfANamedCode() {
        #expect(found("Your verification code is 482913.") == ["482913"])
    }

    @Test func findsAPIKeys() {
        #expect(found("key sk-proj-AbCdEf1234567890XyZ").first?.hasPrefix("sk-proj") == true)
        #expect(found("token ghp_A1b2C3d4E5f6G7h8I9j0K1l2M3n4").count == 1)
        #expect(found("aws AKIAIOSFODNN7EXAMPLE").count == 1)
    }

    @Test(arguments: [
        "9:41", "Messages", "Did the build go out?", "Meeting at 10:30 tomorrow", "Account balance 4,512.30",
        "Here it is, with a backdrop and rounded corners.", "Order shipped Monday", "Thanks for your purchase",
        "internationalization-and-localization",
    ])
    func leavesOrdinaryTextAlone(line: String) {
        #expect(found(line).isEmpty, "\(line) should not be hidden")
    }

    @Test func mergesOverlappingMatches() {
        let line = "mail a1@b.co and 192.168.0.1"
        #expect(found(line) == ["a1@b.co", "192.168.0.1"])
    }

    @Test func luhnAndIBANChecks() {
        #expect(SensitiveText.passesLuhn("4242424242424242"))
        #expect(!SensitiveText.passesLuhn("4242424242424241"))
        #expect(SensitiveText.isIBAN("GB82WEST12345698765432"))
        #expect(!SensitiveText.isIBAN("GB82WEST12345698765433"))
    }

    @Test func findsACardFollowedByItsExpiryOrCVV() {
        #expect(found("Card 4242 4242 4242 4242 12/29") == ["4242 4242 4242 4242"])
        #expect(found("4242 4242 4242 4242 123") == ["4242 4242 4242 4242"])
    }

    @Test func findsAnIBANFollowedByItsBIC() {
        #expect(found("DE89 3704 0044 0532 0130 00 BIC COBADEFFXXX").first == "DE89 3704 0044 0532 0130 00")
    }

    @Test func findsACodeGivenBeforeItsName() {
        #expect(found("482913 is your verification code") == ["482913"])
    }

    @Test func findsAValueAssignedToAKey() {
        #expect(found("api_key=3f9a2b7c1d8e4f60a5b2") == ["3f9a2b7c1d8e4f60a5b2"])
    }

    /// Real names join words with an underscore, where a word boundary does not match. These were all missed.
    @Test(arguments: ["client_secret=", "access_token: ", "AWS_SECRET_ACCESS_KEY=", "DB-PASSWORD = "])
    func findsAValueAssignedToAJoinedName(name: String) {
        #expect(found("\(name)hunter2-horse") == ["hunter2-horse"])
    }

    /// A short password is still a password. The 8 character minimum of an assigned key missed these.
    @Test(arguments: [
        ("Password: hunter2", "hunter2"), ("password=ab12", "ab12"), ("PIN: 7x9q", "7x9q"), ("Passcode: 2580", "2580"),
    ])
    func findsAShortSecretAfterItsName(line: String, value: String) {
        #expect(found(line) == [value])
    }

    @Test func findsABearerToken() {
        #expect(found("Authorization: Bearer abc.def-ghi_jkl012345") == ["abc.def-ghi_jkl012345"])
    }

    /// A password word with no value, and ordinary words that start like a header, must not open boxes.
    @Test(arguments: [
        "Forgot password?", "Password reset", "Pin to top", "Bearer of good news", "Bearer authentication-based-scheme",
    ])
    func leavesAPasswordWordWithNoValueAlone(line: String) {
        #expect(found(line).isEmpty, "\(line) should not be hidden")
    }

    @Test func findsATokenInUUIDForm() {
        #expect(found("token 3f2b8c1e-9d4a-4b7e-8a61-5c0d2e7f9a14") == ["3f2b8c1e-9d4a-4b7e-8a61-5c0d2e7f9a14"])
        #expect(found("Session 3F2B8C1E-9D4A-4B7E-8A61-5C0D2E7F9A14").count == 1)
    }

    /// Dates, versions and file names have dashes too, and must not look like a UUID.
    @Test(arguments: ["Build 2026-12-03-beta", "Release 1.4.0-beta-2026", "Id 3f2b8c1e-9d4a-9b7e-8a61-5c0d2e7f9a14"])
    func leavesDashedNumbersAloneNextToAUUIDRule(line: String) {
        #expect(found(line).isEmpty, "\(line) should not be hidden")
    }

    /// Accented and apostrophe names are ordinary in addresses; hiding only the ASCII part would leave a name showing.
    @Test(arguments: [
        ("Mail jürgen.müller@firma.de today", "jürgen.müller@firma.de"), ("josé@example.com", "josé@example.com"),
        ("info@münchen.de", "info@münchen.de"), ("o'brien@example.com", "o'brien@example.com"),
    ])
    func findsAnEmailWithLettersBeyondASCII(line: String, address: String) {
        #expect(found(line) == [address])
    }

    /// JSON and config files quote the name, so the closing quote comes before the colon.
    @Test(arguments: [
        (#""password": "Hunter2Xyz""#, "Hunter2Xyz"), (#"{"pin":"7x9q"}"#, "7x9q"),
        (#""api_key": "abcd1234efgh5678""#, "abcd1234efgh5678"),
    ])
    func findsAValueAfterAQuotedName(line: String, value: String) {
        #expect(found(line) == [value])
    }

    @Test func findsAnIPAddressThatEndsASentence() {
        #expect(found("Connect to 192.168.1.20.") == ["192.168.1.20"])
    }

    @Test(arguments: ["Version 1.2.3.4.5", "build 10.0.0.1.foo"])
    func leavesLongerDottedNumbersAlone(line: String) {
        #expect(found(line).isEmpty, "\(line) should not be hidden")
    }

    /// "Shared" holds "sha" but is not a digest label, so the key after it stays hidden.
    @Test func findsAHexKeyAfterAWordThatOnlyContainsSha() {
        #expect(found("Shared key a3f9c1e7b2d84f60a5b2c9d1e8f7a3b4") == ["a3f9c1e7b2d84f60a5b2c9d1e8f7a3b4"])
    }

    @Test(arguments: ["sha256 9f86d081884c7d659a2feaa0c55ad015", "commit: 9f86d081884c7d659a2feaa0c55ad015"])
    func leavesAShortNamedDigestAlone(line: String) {
        #expect(found(line).isEmpty, "\(line) should not be hidden")
    }

    @Test func findsALowercaseHexKey() {
        #expect(found("key a3f9c1e7b2d84f60a5b2c9d1e8f7a3b4") == ["a3f9c1e7b2d84f60a5b2c9d1e8f7a3b4"])
    }

    /// A git commit hash (40 characters) and a digest named as one are public, and shown in every log.
    @Test(arguments: [
        "commit 3b18e512dba79e4c8300dd08aeb37f8e728b8dad", "3b18e512dba79e4c8300dd08aeb37f8e728b8dad",
        "sha256 9f86d081884c7d659a2feaa0c55ad0159f86d081884c7d659a2feaa0c55ad015",
        "md5: a3f9c1e7b2d84f60a5b2c9d1e8f7a3b4", "deadbeefdeadbeefdeadbeefdeadbeef",
    ])
    func leavesHashesAlone(line: String) {
        #expect(found(line).isEmpty, "\(line) should not be hidden")
    }

    @Test(arguments: ["Setup key JBSWY3DPEHPK3PXP", "Setup key JBSW Y3DP EHPK 3PXP"])
    func findsABase32OneTimePasswordSeed(line: String) {
        #expect(found(line).count == 1)
        #expect(found(line).first?.hasPrefix("JBSW") == true)
    }

    /// A long upper-case word, or a heading of four-letter words, has no digit: it is text, not a seed.
    @Test(arguments: ["INTERNATIONALIZATIONS", "ORDER NOTE ITEM LIST", "SEE THE FULL NOTE HERE"])
    func leavesUpperCaseWordsAloneNextToASeedRule(line: String) {
        #expect(found(line).isEmpty, "\(line) should not be hidden")
    }

    @Test(arguments: [
        ("Call me at 555-0132", "555-0132"), ("Tel: 5550132", "5550132"), ("Mobile 1234 5678", "1234 5678"),
    ])
    func findsAShortPhoneNumberAfterAPhoneWord(line: String, number: String) {
        #expect(found(line) == [number])
    }

    /// Without a phone word, a run of seven or eight digits is an order, an id or a year pair.
    @Test(arguments: [
        "Call 911", "Phone 4 pro 2026 1203", "Order 1234 5678 shipped", "Hotel 5550132", "Invoice 5550132",
    ])
    func leavesShortNumbersWithoutAPhoneWordAlone(line: String) {
        #expect(found(line).isEmpty, "\(line) should not be hidden")
    }

    /// Vision can misread one digit, so the Luhn check fails. A card word before the number keeps it hidden.
    @Test func findsACardNumberAfterACardWordEvenWhenLuhnFails() {
        #expect(found("Card number 4242 4242 4242 4241") == ["4242 4242 4242 4241"])
        #expect(found("Amex 3782 822463 10006") == ["3782 822463 10006"])
    }

    @Test func stillSkipsALongNumberWithNoCardWordWhenLuhnFails() {
        #expect(found("Order 4242 4242 4242 4241 shipped").isEmpty)
        #expect(found("Card ending 4242 exp 09/29").isEmpty)
    }

    @Test func leavesAWordThatOnlyStartsLikeAKeyNameAlone() {
        #expect(found("Secretary: Katherine").isEmpty)
        #expect(found("Tokenizer: wordpiece").isEmpty)
        #expect(found("Token-based: authentication").isEmpty)
    }

    @Test(arguments: ["Screenshot-2026-12-03-at-14-32-08.png", "Version 2.10.3.1", "testAutoHideOnOpenAndSettings"])
    func leavesFileNamesVersionsAndIdentifiersAlone(line: String) {
        #expect(found(line).isEmpty, "\(line) should not be hidden")
    }

    /// Vision reads a monospace font as look-alike Cyrillic and Greek letters ("API_KEY" arrives with a Cyrillic A, P
    /// and I, "api_key" with a Cyrillic p and i), so no name pattern matched and the key stayed showing. The letters
    /// are code points here because they cannot be told apart by eye. The range must cover the value in the line as
    /// Vision read it.
    @Test(arguments: [
        // "API_KEY" with a Cyrillic A, P, I (Ukrainian) and E.
        ("\u{0410}\u{0420}\u{0406}_K\u{0415}Y=3f9a2b7c1d8e4f60a5b2", "3f9a2b7c1d8e4f60a5b2"),
        // "SECRET_TOKEN" with a Cyrillic E, O and E.
        ("S\u{0415}CR\u{0415}T_T\u{041E}K\u{0415}N=3f9a2b7c1d8e4f60a5b2", "3f9a2b7c1d8e4f60a5b2"),
        // "DB_PASSWORD" with a Cyrillic P, A and O.
        ("DB_\u{0420}\u{0410}SSW\u{041E}RD=hunter2-horse", "hunter2-horse"),
        // "AWS_SECRET_ACCESS_KEY" with a Cyrillic A, E, E, A, C, C, E and K.
        (
            "\u{0410}WS_S\u{0415}CR\u{0415}T_\u{0410}\u{0421}\u{0421}\u{0415}SS_\u{041A}EY=wJalrXUt-nFEMI8K7MDENG",
            "wJalrXUt-nFEMI8K7MDENG"
        ),
        // "API_KEY" in Greek capitals.
        ("\u{0391}\u{03A1}\u{0399}_\u{039A}\u{0395}\u{03A5}=3f9a2b7c1d8e4f60a5b2", "3f9a2b7c1d8e4f60a5b2"),
        // "TOKEN: " with a Cyrillic T, O, K, E and a Greek N.
        ("\u{0422}\u{041E}\u{041A}\u{0415}\u{039D}: s3cr3t-v4lu3-x9", "s3cr3t-v4lu3-x9"),
        // "api_key" with a Cyrillic p and i, exactly as Vision returned it for a terminal line.
        ("a\u{0440}\u{0456}_key=3f9a2b7c1d8e4f60a5b2", "3f9a2b7c1d8e4f60a5b2"),
        // "secret_token" with a Cyrillic e, e, o and e.
        ("s\u{0435}cr\u{0435}t_t\u{043E}k\u{0435}n=3f9a2b7c1d8e4f60a5b2", "3f9a2b7c1d8e4f60a5b2"),
        // "password" with a Cyrillic p, a and o.
        ("\u{0440}\u{0430}ssw\u{043E}rd=hunter2-horse", "hunter2-horse"),
    ])
    func findsAValueAfterANameReadWithLookAlikeLetters(line: String, value: String) {
        #expect(found(line) == [value], "\(line) should hide its value")
    }

    /// A look-alike inside the hidden value moves nothing: the range is cut from the original line, look-alike
    /// letters included.
    @Test(arguments: [
        ("aws AKI\u{0410}IOSFODNN7EX\u{0410}MPLE", "AKI\u{0410}IOSFODNN7EX\u{0410}MPLE"),
        ("IBAN D\u{0415}89 3704 0044 0532 0130 00", "D\u{0415}89 3704 0044 0532 0130 00"),
    ])
    func rangesCoverLookAlikeLettersInsideTheValue(line: String, value: String) {
        #expect(found(line) == [value])
    }

    /// Folding must keep every UTF-16 offset, or a range found in the folded text would cut the original at the wrong
    /// place. Each look-alike is one unit and maps to one ASCII letter.
    @Test func foldingKeepsEveryOffset() {
        for (lookAlike, latin) in SensitiveText.confusables {
            #expect(String(lookAlike).utf16.count == 1, "\(lookAlike) is one UTF-16 unit")
            #expect(latin.isASCII && latin.properties.isAlphabetic, "\(lookAlike) folds to an ASCII letter")
        }
        let line = "\u{0410}\u{0420}\u{0406}_K\u{0415}Y=\u{00FC}\u{4E2D}\u{1F511}3f9a"
        #expect(SensitiveText.folded(line).utf16.count == line.utf16.count)
        #expect(SensitiveText.folded(line).hasPrefix("API_KEY="))
    }

    /// Folding must not turn a Russian or Greek sentence into a match. These are headings in capitals and words made
    /// only of look-alike letters.
    @Test(arguments: [
        "Привет, как дела?", "СЕКРЕТНЫЙ ОТЧЁТ ЗА МАРТ 2026", "ТЕХНИЧЕСКОЕ ОПИСАНИЕ ПРОЕКТА", "ΚΑΛΗΜΕΡΑ ΚΟΣΜΕ",
        "Εδώ είναι η ΑΝΑΦΟΡΑ μας", "хор оса соус сухо",
    ])
    func leavesNonLatinTextAloneNextToTheFold(line: String) {
        #expect(found(line).isEmpty, "\(line) should not be hidden")
    }
}
