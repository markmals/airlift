#if os(iOS)
import Configurable
import DesignSystem
import Layout
import RemoteDomain
import RemoteFeature
import UIKit

/// The Remote feature's UIKit entry point: the chosen Mac's video and its controls, the list of
/// the person's Macs to choose from, or what stands in the way.
///
/// The shell embeds it in a navigation controller, gives it the window's model, starts and stops
/// the model with the scene, and resolves its outputs.
public final class RemoteViewController: UIViewController, UITableViewDelegate {
    /// How often the time shown advances while the view is on screen.
    private static let tick: TimeInterval = 0.25

    private let model: RemoteModel
    private let output: @MainActor (RemoteOutput) -> Void
    private let controls = PlaybackControlsView()
    private let macList = UITableView(frame: .zero, style: .insetGrouped).configure {
        $0.accessibilityIdentifier = "remote.macs"
    }
    private lazy var macs = UITableViewDiffableDataSource<Int, MacIdentity>(tableView: macList) {
        table,
        indexPath,
        mac in
        let cell = table.dequeueReusableCell(withIdentifier: "mac", for: indexPath)
        var content = UIListContentConfiguration.cell()
        content.text = mac.name
        content.image = UIImage(systemName: "laptopcomputer")
        cell.contentConfiguration = content
        return cell
    }
    private let switcher = UIBarButtonItem(image: UIImage(systemName: "laptopcomputer")).configure {
        $0.accessibilityIdentifier = "remote.switchMac"
        $0.accessibilityLabel = "Choose Mac"
    }
    private var ticker: Timer?

    public init(model: RemoteModel, output: @escaping @MainActor (RemoteOutput) -> Void) {
        self.model = model
        self.output = output
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override public func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        view.addSubview(controls)
        controls.layout {
            $0.centerYAnchor == view.safeAreaLayoutGuide.centerYAnchor
            $0.leadingAnchor == view.readableContentGuide.leadingAnchor + Spacing.relaxed
            $0.trailingAnchor == view.readableContentGuide.trailingAnchor - Spacing.relaxed
        }
        macList.register(UITableViewCell.self, forCellReuseIdentifier: "mac")
        macList.delegate = self
        view.addSubview(macList)
        macList.pin(to: view)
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
        navigationItem.title = model.chosenMac?.name ?? "Airlift"
        showSwitcher(for: model.macs, chosen: model.chosenMac)
        let output = output
        contentUnavailableConfiguration = SituationMessage.configuration(for: situation) {
            output(.openSettings)
        }
        controls.isHidden = true
        macList.isHidden = true
        switch situation {
        case .connected(_, .ready(let title, let transport)):
            controls.isHidden = false
            controls.titleLabel.text = title
            controls.showPlaying(transport.isPlaying)
            controls.showDuration(transport.duration)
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

    private func wireControls() {
        let model = model
        controls.playPause.addAction(
            UIAction { _ in
                if model.situation.transport?.isPlaying == true {
                    model.pause()
                } else {
                    model.play()
                }
            },
            for: .primaryActionTriggered
        )
        controls.skipBack.addAction(
            UIAction { _ in model.skip(by: -10) },
            for: .primaryActionTriggered
        )
        controls.skipForward.addAction(
            UIAction { _ in model.skip(by: 10) },
            for: .primaryActionTriggered
        )
        controls.scrubber.onSeek = { model.seek(to: $0) }
        controls.scrubber.onScrub = { [weak self] _ in self?.showPosition() }
    }

    /// The time in the video now, advanced from the Mac's last report.
    private func showPosition() {
        guard let position = model.position(at: .now) else { return }
        controls.showPosition(position, duration: model.situation.transport?.duration)
    }

    /// A menu of the person's Macs, offered only when there is more than one to switch between.
    private func showSwitcher(for macs: [MacIdentity], chosen: MacIdentity?) {
        guard macs.count > 1, chosen != nil else {
            navigationItem.rightBarButtonItem = nil
            return
        }
        let model = model
        switcher.menu = UIMenu(
            title: "Control",
            children: macs.map { mac in
                UIAction(title: mac.name, state: mac == chosen ? .on : .off) { _ in
                    model.choose(mac)
                }
            }
        )
        navigationItem.rightBarButtonItem = switcher
    }
}

extension RemoteSituation {
    /// The chosen Mac's transport while it has a video ready.
    fileprivate var transport: RemoteTransport? {
        if case .connected(_, let playback) = self { playback.transport } else { nil }
    }
}
#endif
