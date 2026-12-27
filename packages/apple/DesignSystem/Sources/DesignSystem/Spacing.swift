#if canImport(AppKit)
import AppKit
#else
import UIKit
#endif

/// The product's spacing scale, shared by the AppKit and UIKit adapters so related views line up.
public enum Spacing {
    /// Between a label and the value it describes.
    public static let tight: CGFloat = 4
    /// Between related controls in a group.
    public static let standard: CGFloat = 8
    /// Between groups, and around a screen's content.
    public static let relaxed: CGFloat = 20

    /// Insets for a screen's content. Leading and trailing follow the layout direction.
    public static let content = NSDirectionalEdgeInsets(
        top: relaxed,
        leading: relaxed,
        bottom: relaxed,
        trailing: relaxed
    )
}
