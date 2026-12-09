import SwiftUI
import UIKit
import os

@objc(ShottActionViewController)
final class ActionViewController: UIViewController {
    private static let log = Logger(subsystem: "oneni.shott.app.action", category: "memory")

    private var host: UIHostingController<AnyView>?
    private var loadTask: Task<Void, Never>?
    /// Done can be tapped twice, and a second `completeRequest` is an error, so the request ends only once.
    private var didEnd = false

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor(Theme.page)
        embed(AnyView(ActionLoadingView(onCancel: { [weak self] in self?.cancel() })))
        loadTask = Task { await start() }
    }

    private func start() async {
        let providers = (extensionContext?.inputItems as? [NSExtensionItem] ?? []).flatMap { $0.attachments ?? [] }
        let root: AnyView
        do {
            let image = try await ImageLoader.load(from: providers, pixelBudget: ImageLoader.extensionPixelCount)
            Self.log.info(
                "loaded \(image.width)x\(image.height), available memory \(os_proc_available_memory() / 1_048_576) MB")
            Analytics.shared.track(.editorOpened(.share))
            // The same editor as the app: Copy and Done keep the edit in Recent, which lives in the shared App Group.
            root = AnyView(
                EditorView(
                    model: EditorModel(sources: [SourceImage(image)]), hidesPrivateDetailsOnOpen: true,
                    onClose: { [weak self] in self?.finish() }))
        } catch {
            root = AnyView(ActionFailedView(onDone: { [weak self] in self?.finish() }))
        }
        guard !Task.isCancelled, !didEnd else { return }
        embed(root)
    }

    private func embed(_ root: AnyView) {
        if let previous = host {
            previous.willMove(toParent: nil)
            previous.view.removeFromSuperview()
            previous.removeFromParent()
        }
        let host = UIHostingController(rootView: root)
        self.host = host
        addChild(host)
        host.view.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(host.view)
        NSLayoutConstraint.activate([
            host.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            host.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            host.view.topAnchor.constraint(equalTo: view.topAnchor),
            host.view.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
        host.didMove(toParent: self)
    }

    /// The sheet closes at once. The extension may be suspended once it completes, so its events go to a file in the
    /// App Group and the app sends them when it next comes to the front.
    private func finish() {
        guard !didEnd else { return }
        didEnd = true
        Analytics.shared.handOff()
        extensionContext?.completeRequest(returningItems: nil)
    }

    private func cancel() {
        guard !didEnd else { return }
        didEnd = true
        loadTask?.cancel()
        extensionContext?.cancelRequest(withError: CocoaError(.userCancelled))
    }
}
