import SwiftUI

extension EnvironmentValues {
    /// Set by hosts that cannot be dismissed with `dismiss`, such as the share sheet extension.
    @Entry var editorExit: (@MainActor () -> Void)?
}
