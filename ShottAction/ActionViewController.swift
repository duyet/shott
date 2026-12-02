import SwiftUI
import UIKit
import os

@objc(ShottActionViewController)
final class ActionViewController: UIViewController {
    private static let maxSourcePixel = 4096
    private static let log = Logger(subsystem: "oneni.shott.app.action", category: "memory")

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor(Theme.page)
        Task { await start() }
    }

    private func start() async {
        let providers = (extensionContext?.inputItems as? [NSExtensionItem] ?? []).flatMap { $0.attachments ?? [] }
        let root: AnyView
        do {
            let image = try await ImageLoader.load(from: providers, maxPixel: Self.maxSourcePixel)
            Self.log.info(
                "loaded \(image.width)x\(image.height), available memory \(os_proc_available_memory() / 1_048_576) MB")
            Analytics.shared.track(.editorOpened(.share))
            root = AnyView(ActionRootView(source: SourceImage(image), onDone: { [weak self] in self?.finish() }))
        } catch {
            root = AnyView(ActionFailedView(onDone: { [weak self] in self?.finish() }))
        }
        embed(root)
    }

    private func embed(_ root: AnyView) {
        let host = UIHostingController(rootView: root)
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

    /// The extension has no flush timer and may be suspended once it completes, so the batch goes out first, for at most
    /// a couple of seconds.
    private func finish() {
        Task { @MainActor in
            await withTaskGroup(of: Void.self) { group in
                group.addTask { await Analytics.shared.flush() }
                group.addTask { try? await Task.sleep(for: .seconds(2)) }
                await group.next()
                group.cancelAll()
            }
            extensionContext?.completeRequest(returningItems: nil)
        }
    }
}
