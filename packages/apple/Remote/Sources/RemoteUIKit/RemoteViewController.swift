#if os(iOS)
import Configurable
import DesignSystem
import Layout
import RemoteDomain
import RemoteFeature
import UIKit

/// The Remote feature's UIKit entry point, laid out like a TV remote: the Mac it controls at the
/// top, a panel with the chosen Mac's video, the list of the person's Macs, or what stands in the
/// way, and the transport buttons below.
///
/// The shell makes it the window's root, gives it the window's model, starts and stops the model
/// with the scene, and resolves its outputs.
public final class RemoteViewController: UIViewController, UITableViewDelegate {
    /// How often the time shown advances while the view is on screen.
    private static let tick: TimeInterval = 0.25

    private let model: RemoteModel
    private let output: @MainActor (RemoteOutput) -> Void
    private let macPicker = MacPicker()
    private let panel = UIView().configure {
        $0.backgroundColor = .secondarySystemBackground
        $0.layer.cornerRadius = 40
        $0.layer.cornerCurve = .continuous
        $0.clipsToBounds = true
    }
    private let nowPlaying = NowPlayingView()
    private let message = UIContentUnavailableView(
        configuration: UIContentUnavailableConfiguration.empty()
    ).configure {
        $0.accessibilityIdentifier = "remote.message"
    }
    private let macList = UITableView(frame: .zero, style: .insetGrouped).configure {
        $0.accessibilityIdentifier = "remote.macs"
        $0.backgroundColor = .clear
        $0.insetsLayoutMarginsFromSafeArea = false
        $0.directionalLayoutMargins = Spacing.content
    }
    private lazy var macs = UITableViewDiffableDataSource<Int, MacIdentity>(tableView: macList) {
        table,
        indexPath,
        mac in
        let cell = table.dequeueReusableCell(withIdentifier: "mac", for: indexPath)
        var content = UIListContentConfiguration.cell()
        content.text = mac.name
        content.image = UIImage(systemName: "laptopcomputer")
        content.imageProperties.tintColor = .label
        cell.contentConfiguration = content
        cell.backgroundConfiguration = .listCell().configured {
            $0.backgroundColor = .tertiarySystemBackground
        }
        return cell
    }
    private let transport = TransportButtons()
    private var ticker: Timer?

    public init(model: RemoteModel, output: @escaping @MainActor (RemoteOutput) -> Void) {
        self.model = model
        self.output = output
        super.init(nibName: nil, bundle: nil)
        overrideUserInterfaceStyle = .dark
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override public var preferredStatusBarStyle: UIStatusBarStyle { .lightContent }

    override public func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        macList.register(UITableViewCell.self, forCellReuseIdentifier: "mac")
        macList.delegate = self
        for content in [nowPlaying, message, macList] as [UIView] {
            panel.addSubview(content)
            content.pin(to: panel)
        }
        view.addSubview(macPicker)
        view.addSubview(panel)
        view.addSubview(transport)
        layOut()
        wireControls()
    }

    override public func viewIsAppearing(_ animated: Bool) {
        super.viewIsAppearing(animated)
        ticker = Timer.scheduledTimer(withTimeInterval: Self.tick, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.showPosition() }
        }
    }

    override public func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        ticker?.invalidate()
        ticker = nil
    }

    override public func updateProperties() {
        super.updateProperties()
        let situation = model.situation
        macPicker.show(model.macs, chosen: model.chosenMac)
        let output = output
        let explanation = SituationMessage.configuration(for: situation) {
            output(.openSettings)
        }
        message.isHidden = explanation == nil
        if let explanation { message.configuration = explanation }
        nowPlaying.isHidden = true
        macList.isHidden = true
        transport.showReady(false)
        switch situation {
        case .connected(_, .ready(let title, let state)):
            nowPlaying.isHidden = false
            nowPlaying.titleLabel.text = title
            nowPlaying.showDuration(state.duration)
            transport.showReady(true)
            transport.showPlaying(state.isPlaying)
            showPosition()
        case .choosing(let choices):
            macList.isHidden = false
            var snapshot = NSDiffableDataSourceSnapshot<Int, MacIdentity>()
            snapshot.appendSections([0])
            snapshot.appendItems(choices)
            macs.apply(snapshot, animatingDifferences: false)
        default:
            break
        }
    }

    public func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        if let mac = macs.itemIdentifier(for: indexPath) { model.choose(mac) }
    }

    /// The Mac at the top, the panel filling the middle, and the transport buttons at the bottom,
    /// within the readable width.
    private func layOut() {
        let content = view.readableContentGuide
        let safeArea = view.safeAreaLayoutGuide
        macPicker.layout {
            $0.topAnchor == safeArea.topAnchor + Spacing.relaxed
            $0.centerXAnchor == content.centerXAnchor
            $0.widthAnchor.constraint(greaterThanOrEqualTo: content.widthAnchor, multiplier: 0.6)
            $0.widthAnchor <= content.widthAnchor
            $0.heightAnchor >= 52
        }
        panel.layout {
            $0.topAnchor == macPicker.bottomAnchor + Spacing.relaxed * 1.5
            $0.leadingAnchor == content.leadingAnchor
            $0.trailingAnchor == content.trailingAnchor
        }
        transport.layout {
            $0.topAnchor == panel.bottomAnchor + Spacing.relaxed * 2
            $0.leadingAnchor == content.leadingAnchor + Spacing.standard
            $0.trailingAnchor == content.trailingAnchor - Spacing.standard
            $0.bottomAnchor == safeArea.bottomAnchor - Spacing.relaxed
        }
    }

    private func wireControls() {
        let model = model
        macPicker.onChoose = { model.choose($0) }
        transport.playPause.addAction(
            UIAction { _ in
                if model.situation.transport?.isPlaying == true {
                    model.pause()
                } else {
                    model.play()
                }
            },
            for: .primaryActionTriggered
        )
        transport.skipBack.addAction(
            UIAction { _ in model.skip(by: -10) },
            for: .primaryActionTriggered
        )
        transport.skipForward.addAction(
            UIAction { _ in model.skip(by: 10) },
            for: .primaryActionTriggered
        )
        nowPlaying.scrubber.onSeek = { model.seek(to: $0) }
        nowPlaying.scrubber.onScrub = { [weak self] _ in self?.showPosition() }
    }

    /// The time in the video now, advanced from the Mac's last report.
    private func showPosition() {
        guard let position = model.position(at: .now) else { return }
        nowPlaying.showPosition(position, duration: model.situation.transport?.duration)
    }
}

extension RemoteSituation {
    /// The chosen Mac's transport while it has a video ready.
    fileprivate var transport: RemoteTransport? {
        if case .connected(_, let playback) = self { playback.transport } else { nil }
    }
}
#endif
