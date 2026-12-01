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
        let decoded = try ImageLoader.decode(image.data)
        IncomingImageInbox.shared.deliver(decoded)
        return .result()
    }
}
