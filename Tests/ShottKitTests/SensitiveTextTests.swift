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

    @Test func leavesAWordThatOnlyStartsLikeAKeyNameAlone() {
        #expect(found("Secretary: Katherine").isEmpty)
        #expect(found("Tokenizer: wordpiece").isEmpty)
        #expect(found("Token-based: authentication").isEmpty)
    }

    @Test(arguments: ["Screenshot-2026-12-03-at-14-32-08.png", "Version 2.10.3.1", "testAutoHideOnOpenAndSettings"])
    func leavesFileNamesVersionsAndIdentifiersAlone(line: String) {
        #expect(found(line).isEmpty, "\(line) should not be hidden")
    }
}
