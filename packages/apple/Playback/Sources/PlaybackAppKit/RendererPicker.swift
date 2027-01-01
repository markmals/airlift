import AppKit
import CocoaObservation
import Configurable
import Layout
import PlaybackDomain
import PlaybackFeature

/// The button at the trailing end of the player window's title bar that lists the TVs on the
/// network that play videos over DLNA, and moves the open video to one of them or back to this
/// Mac. AirPlay receivers stay in the player's own AirPlay menu.
///
/// The shell adds it to the window that shows the same model's ``PlaybackViewController``.
public final class RendererAccessoryViewController: NSTitlebarAccessoryViewController {
    private let model: PlaybackModel

    public init(model: PlaybackModel) {
        self.model = model
        super.init(nibName: nil, bundle: nil)
        layoutAttribute = .trailing
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override public func loadView() {
        view = RendererPicker(model: model)
    }
}

/// A pull-down button whose menu searches the network each time it opens and lists what the
/// model knows meanwhile, checking where the video plays now.
final class RendererPicker: ObservingView, NSMenuDelegate {
    let button = NSPopUpButton(frame: .zero, pullsDown: true).configure {
        $0.setAccessibilityIdentifier("playback.renderers")
        $0.setAccessibilityLabel("Play on a TV")
        $0.toolTip = "Play on a TV"
        $0.bezelStyle = .toolbar
        $0.menu?.autoenablesItems = false
    }
    private let model: PlaybackModel
    /// The pull-down's first item, which only draws the button's face.
    private let face = NSMenuItem().configure {
        $0.image = NSImage(systemSymbolName: "tv", accessibilityDescription: "Play on a TV")
    }

    init(model: PlaybackModel) {
        self.model = model
        super.init(frame: .zero)
        button.menu?.delegate = self
        addSubview(button)
        button.layout {
            $0.leadingAnchor == leadingAnchor
            $0.trailingAnchor == trailingAnchor - 8
            $0.centerYAnchor == centerYAnchor
        }
        frame.size = NSSize(width: button.fittingSize.width + 8, height: button.fittingSize.height)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override func updateProperties() {
        super.updateProperties()
        guard let menu = button.menu else { return }
        menu.removeAllItems()
        menu.addItem(face)
        menu.addItem(.sectionHeader(title: "Play On"))
        menu.addItem(item("This Mac", for: .mac))
        menu.addItem(.separator())
        menu.addItem(.sectionHeader(title: "TVs"))
        for renderer in model.renderers {
            menu.addItem(item(renderer.name, for: .renderer(renderer)))
        }
        if let note = searchNote {
            menu.addItem(
                NSMenuItem(title: note, action: nil, keyEquivalent: "").configure {
                    $0.isEnabled = false
                }
            )
        }
    }

    /// Looks for TVs again each time the person opens the menu; what it finds appears in the
    /// open menu.
    func menuWillOpen(_ menu: NSMenu) {
        model.findRenderers()
    }

    /// Where the search stands, unless it found TVs and is done.
    private var searchNote: String? {
        if model.isSearchingForRenderers { return "Searching for TVs…" }
        if let failure = model.rendererSearchFailure { return failure }
        return model.renderers.isEmpty ? "No TVs Found" : nil
    }

    private func item(_ title: String, for destination: PlaybackDestination) -> NSMenuItem {
        let model = model
        return ActionMenuItem(title: title) { model.play(on: destination) }.configure {
            $0.state = model.destination == destination ? .on : .off
            // A TV can only take a video that is ready to play.
            $0.isEnabled = destination == .mac || model.status == .ready
            $0.identifier = NSUserInterfaceItemIdentifier(Self.identifier(for: destination))
        }
    }

    static func identifier(for destination: PlaybackDestination) -> String {
        switch destination {
        case .mac: "playback.renderers.mac"
        case .renderer(let renderer): "playback.renderers.\(renderer.id)"
        }
    }
}
