#if os(iOS)
import Configurable
import DesignSystem
import RemoteDomain
import UIKit

/// The capsule at the top: the Mac the remote controls, or an invitation to choose one. It opens
/// a menu of the person's Macs.
final class MacPicker: UIButton {
    /// Called with the Mac the person picks from the menu.
    var onChoose: (@MainActor (MacIdentity) -> Void)?
    private var shown: (macs: [MacIdentity], chosen: MacIdentity?)?

    override init(frame: CGRect) {
        super.init(frame: frame)
        configuration = .glass().configured {
            $0.cornerStyle = .capsule
            $0.image = UIImage(systemName: "chevron.right")
            $0.imagePlacement = .trailing
            $0.imagePadding = Spacing.standard
            $0.preferredSymbolConfigurationForImage = .init(textStyle: .subheadline)
                .applying(UIImage.SymbolConfiguration(weight: .semibold))
            $0.imageColorTransformer = UIConfigurationColorTransformer { _ in .secondaryLabel }
            $0.baseForegroundColor = .label
            $0.titleLineBreakMode = .byTruncatingTail
            $0.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer {
                var attributes = $0
                attributes.font = .preferredFont(forTextStyle: .title3).withWeight(.semibold)
                return attributes
            }
        }
        showsMenuAsPrimaryAction = true
        setContentHuggingPriority(.init(999), for: .vertical)
        accessibilityIdentifier = "remote.switchMac"
        show([], chosen: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    /// Shows the chosen Mac, and offers the person's Macs to choose from; with none found yet,
    /// there is nothing to open.
    func show(_ macs: [MacIdentity], chosen: MacIdentity?) {
        if let shown, shown.macs == macs, shown.chosen == chosen { return }
        shown = (macs, chosen)
        configuration?.title = chosen?.name ?? "Choose a Mac"
        accessibilityLabel = chosen.map { "Mac, \($0.name)" } ?? "Choose a Mac"
        isEnabled = !macs.isEmpty
        menu = UIMenu(
            title: "Control",
            children: macs.map { mac in
                UIAction(title: mac.name, state: mac == chosen ? .on : .off) { [weak self] _ in
                    self?.onChoose?(mac)
                }
            }
        )
    }
}

extension UIFont {
    /// This font at `weight`, keeping its size.
    func withWeight(_ weight: UIFont.Weight) -> UIFont {
        let descriptor = fontDescriptor.addingAttributes([
            .traits: [UIFontDescriptor.TraitKey.weight: weight]
        ])
        return UIFont(descriptor: descriptor, size: 0)
    }
}
#endif
