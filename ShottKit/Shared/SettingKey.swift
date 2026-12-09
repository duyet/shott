import Foundation

/// The keys of the settings in `SharedContainer.defaults`. The values are stored on devices, so they never change.
/// Read every setting from `SharedContainer.defaults`, never `.standard`.
enum SettingKey {
    /// The last backdrop picked in any editor. New screenshots open with it.
    static let lastBackdrop = "lastBackdrop"
    /// Set when the user removes the backdrop. New screenshots then open without one until a backdrop is picked.
    static let noBackdrop = "noBackdrop"
    static let redactStyle = "redactStyle"
    static let redactScope = "redactScope"
    static let redactTint = "redactTint"
    static let redactStrength = "redactStrength"
    static let arrowStyle = "arrowStyle"
    static let arrowTint = "arrowTint"
    static let arrowWidth = "arrowWidth"
    /// The edge color of new arrows. Absent means the automatic edge.
    static let arrowEdge = "arrowEdge"
    /// What a drag does in the Draw tool: pen, marker or eraser. A saved "arrow" from before Arrow became its own
    /// tool opens as the pen.
    static let drawMode = "drawMode"
    static let textStyle = "textStyle"
    static let textFont = "textFont"
    static let textAlign = "textAlign"
    static let textTint = "textTint"
    static let textSize = "textSize"
    static let autoHide = "autoHidePrivateDetails"
    static let copySaves = "copySavesToPhotos"
    static let copyStays = "copyKeepsEditing"
    static let drawHint = "didShowDrawHint"
    /// Set once the editor has said that lines, arrows and notes can go on the backdrop too.
    static let backdropMarksHint = "didShowBackdropMarksHint"
    /// The color and the 0...1 width of new lines of a kind, such as "penTint" and "markerWidth".
    static func strokeTint(_ kind: StrokeKind) -> String { "\(kind.rawValue)Tint" }
    static func strokeWidth(_ kind: StrokeKind) -> String { "\(kind.rawValue)Width" }
    /// The pasteboard change count right after Shott copied its own picture. Home does not offer to paste that picture.
    static let ownCopyChangeCount = "ownCopyChangeCount"
    /// The wording of the usage question the stored answer (`Analytics.optOutKey`) was given under. A yes with no
    /// version, or an older one, was given for other recipients and counts as unanswered.
    static let analyticsConsentVersion = "analyticsConsentVersion"
}
