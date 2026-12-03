import AppIntents

struct EditInShottIntent: AppIntent {
    static let title: LocalizedStringResource = "Edit in Shott"
    static let description = IntentDescription("Opens a screenshot or image in the Shott editor.")
    static let openAppWhenRun: Bool = true

    @Parameter(title: "Image", supportedContentTypes: [.image])
    var image: IntentFile

    static var parameterSummary: some ParameterSummary {
        Summary("Edit \(\.$image) in Shott")
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        // Up to 36 MP: decoded off the main thread, so a large image does not freeze the app as it opens.
        let data = image.data
        let decoded = try await Task.detached(priority: .userInitiated) { try ImageLoader.decode(data) }.value
        IncomingImageInbox.shared.deliver(decoded)
        return .result()
    }
}
