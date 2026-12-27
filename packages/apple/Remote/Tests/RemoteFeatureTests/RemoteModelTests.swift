import Foundation
import RemoteDomain
import RemoteFeature
import RemoteTestSupport
import Testing

@MainActor
@Suite("Remote model", .timeLimit(.minutes(1)))
final class RemoteModelTests {
    let keys = FakeKeyStore(Fixtures.key)
    let browser = FakeBrowser()
    let connector = FakeConnector()
    let sleeper = ManualSleeper()
    let clock = ManualNow()
    let suiteName = "RemoteModelTests-\(UUID().uuidString)"
    let defaults: UserDefaults
    var model: RemoteModel

    init() throws {
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        self.defaults = defaults
        model = Self.makeModel(
            keys: keys,
            browser: browser,
            connector: connector,
            sleeper: sleeper,
            clock: clock,
            defaults: defaults
        )
    }

    deinit {
        UserDefaults().removePersistentDomain(forName: suiteName)
    }

    /// A model on this suite's fakes; a second one shares the first's remembered choice.
    func makeModel() -> RemoteModel {
        Self.makeModel(
            keys: keys,
            browser: browser,
            connector: connector,
            sleeper: sleeper,
            clock: clock,
            defaults: defaults
        )
    }

    static func makeModel(
        keys: FakeKeyStore,
        browser: FakeBrowser,
        connector: FakeConnector,
        sleeper: ManualSleeper,
        clock: ManualNow,
        defaults: UserDefaults
    ) -> RemoteModel {
        RemoteModel(
            keyStore: keys,
            browser: browser,
            connector: connector,
            defaults: defaults,
            sleep: { [sleeper] in try await sleeper.sleep(for: $0) },
            now: { [clock] in clock.now }
        )
    }

    /// Starts the model and reports `ads` once its browse is attached.
    func start(finding ads: Set<AdvertisedMac>) async {
        model.start()
        await wait { browser.activeBrowses == 1 }
        browser.emit(.found(ads))
    }

    /// Answers the model's attempt to `ad` as `identity`, once the attempt is waiting.
    func accept(_ ad: AdvertisedMac, as identity: MacIdentity) async -> FakeConnection {
        await wait { connector.pendingAttempts(to: ad) == 1 }
        return connector.accept(ad, as: identity)
    }

    /// Connects to the studio Mac alone, which reports `playback`.
    func connectStudio(reporting playback: RemotePlayback = Fixtures.playing()) async
        -> FakeConnection
    {
        await start(finding: [Fixtures.studioAd])
        let connection = await accept(Fixtures.studioAd, as: Fixtures.studio)
        connection.report(playback)
        await wait { model.situation == .connected(Fixtures.studio, playback) }
        return connection
    }

    func elapse(_ duration: Duration) async {
        await wait { sleeper.pending.contains(duration) }
        sleeper.elapse(duration)
    }

    @Test("connects with the remote key to the one Mac that accepts it and shows its playback")
    func connectsToTheOneMac() async {
        #expect(model.situation == .searching)
        _ = await connectStudio()
        #expect(model.situation == .connected(Fixtures.studio, Fixtures.playing()))
        #expect(connector.keys == [Fixtures.key])
        #expect(model.macs == [Fixtures.studio])
        #expect(model.chosenMac == Fixtures.studio)
    }

    @Test("before a Mac reports its playback, the remote is connecting to it")
    func connecting() async {
        await start(finding: [Fixtures.studioAd])
        _ = await accept(Fixtures.studioAd, as: Fixtures.studio)
        await wait { model.situation == .connecting(Fixtures.studio, afterDrop: false) }
        #expect(model.situation == .connecting(Fixtures.studio, afterDrop: false))
    }

    @Test("without the remote key it says so, then connects once the key arrives")
    func noKey() async {
        keys.current = nil
        await start(finding: [Fixtures.studioAd])
        await wait { model.situation == .noKey }
        #expect(model.situation == .noKey)
        #expect(connector.attempts.isEmpty)

        keys.current = Fixtures.key
        await elapse(RemoteModel.retryInterval)
        let connection = await accept(Fixtures.studioAd, as: Fixtures.studio)
        connection.report(.nothingOpen)
        await wait { model.situation == .connected(Fixtures.studio, .nothingOpen) }
        #expect(model.situation == .connected(Fixtures.studio, .nothingOpen))
    }

    @Test("denied local network access is reported until the browser finds Macs again")
    func localNetworkDenied() async {
        model.start()
        await wait { browser.activeBrowses == 1 }
        browser.emit(.localNetworkDenied)
        await wait { model.situation == .localNetworkDenied }
        #expect(model.situation == .localNetworkDenied)

        browser.emit(.found([Fixtures.studioAd]))
        _ = await accept(Fixtures.studioAd, as: Fixtures.studio)
        await wait { model.situation == .connecting(Fixtures.studio, afterDrop: false) }
        #expect(model.situation == .connecting(Fixtures.studio, afterDrop: false))
    }

    @Test("with nothing advertised it keeps searching, then says no Airlift is on the network")
    func noAirlift() async {
        await start(finding: [])
        await settle()
        #expect(model.situation == .searching)

        await elapse(RemoteModel.searchPatience)
        await wait { model.situation == .noAirlift }
        #expect(model.situation == .noAirlift)
    }

    @Test("an Airlift that refuses the key is not the person's, and the remote says so")
    func unverified() async {
        await start(finding: [Fixtures.strangerAd])
        await wait { connector.pendingAttempts(to: Fixtures.strangerAd) == 1 }
        connector.fail(Fixtures.strangerAd, with: .unverified)
        await wait { model.situation == .unverifiedOnly }
        #expect(model.situation == .unverifiedOnly)
        #expect(model.macs.isEmpty)
        #expect(model.chosenMac == nil)
    }

    @Test("a Mac that refused an old key is tried again with the key iCloud Keychain delivers")
    func newKeyRetriesRefusedMac() async throws {
        await start(finding: [Fixtures.studioAd])
        await wait { connector.pendingAttempts(to: Fixtures.studioAd) == 1 }
        connector.fail(Fixtures.studioAd, with: .unverified)
        await wait { model.situation == .unverifiedOnly }

        let newKey = RemoteKey.random()
        keys.current = newKey
        await elapse(RemoteModel.retryInterval)
        let connection = await accept(Fixtures.studioAd, as: Fixtures.studio)
        connection.report(Fixtures.paused())
        await wait { model.situation == .connected(Fixtures.studio, Fixtures.paused()) }
        #expect(model.situation == .connected(Fixtures.studio, Fixtures.paused()))
        #expect(connector.keys.last == newKey)
    }

    @Test("a Mac speaking an incompatible version says which app to update")
    func incompatible() async {
        await start(finding: [Fixtures.studioAd])
        await wait { connector.pendingAttempts(to: Fixtures.studioAd) == 1 }
        connector.fail(Fixtures.studioAd, with: .incompatible(.updatePeerApp))
        await wait { model.situation == .incompatible(.updatePeerApp) }
        #expect(model.situation == .incompatible(.updatePeerApp))
    }

    @Test("with several Macs the person chooses, and that Mac is preferred next time")
    func chooses() async {
        await start(finding: [Fixtures.studioAd, Fixtures.laptopAd])
        let studio = await accept(Fixtures.studioAd, as: Fixtures.studio)
        let laptop = await accept(Fixtures.laptopAd, as: Fixtures.laptop)
        studio.report(Fixtures.playing())
        laptop.report(.nothingOpen)
        await wait { model.situation == .choosing([Fixtures.laptop, Fixtures.studio]) }
        #expect(model.situation == .choosing([Fixtures.laptop, Fixtures.studio]))
        #expect(model.macs == [Fixtures.laptop, Fixtures.studio])

        model.choose(Fixtures.studio)
        #expect(model.situation == .connected(Fixtures.studio, Fixtures.playing()))

        model.stop()
        model = makeModel()
        await start(finding: [Fixtures.studioAd, Fixtures.laptopAd])
        let studioAgain = await accept(Fixtures.studioAd, as: Fixtures.studio)
        let laptopAgain = await accept(Fixtures.laptopAd, as: Fixtures.laptop)
        laptopAgain.report(.nothingOpen)
        studioAgain.report(Fixtures.paused())
        await wait { model.situation == .connected(Fixtures.studio, Fixtures.paused()) }
        #expect(model.situation == .connected(Fixtures.studio, Fixtures.paused()))
    }

    @Test(
        "a Mac chosen on its own while others are still turning up gives way to the person's choice"
    )
    func lateDiscoveryWhileSearching() async {
        defaults.set(Fixtures.studio.installID.uuidString, forKey: "RemoteModel.preferredMac")
        await start(finding: [Fixtures.laptopAd])
        let laptop = await accept(Fixtures.laptopAd, as: Fixtures.laptop)
        laptop.report(.nothingOpen)
        await wait { model.chosenMac == Fixtures.laptop }

        browser.emit(.found([Fixtures.laptopAd, Fixtures.studioAd]))
        let studio = await accept(Fixtures.studioAd, as: Fixtures.studio)
        studio.report(Fixtures.playing())
        await wait { model.situation == .connected(Fixtures.studio, Fixtures.playing()) }
        #expect(model.situation == .connected(Fixtures.studio, Fixtures.playing()))
    }

    @Test(
        "without a remembered choice, a second Mac turning up while searching lets the person choose"
    )
    func secondMacWhileSearching() async {
        await start(finding: [Fixtures.laptopAd])
        let laptop = await accept(Fixtures.laptopAd, as: Fixtures.laptop)
        laptop.report(.nothingOpen)
        await wait { model.chosenMac == Fixtures.laptop }

        browser.emit(.found([Fixtures.laptopAd, Fixtures.studioAd]))
        _ = await accept(Fixtures.studioAd, as: Fixtures.studio)
        await wait { model.situation == .choosing([Fixtures.laptop, Fixtures.studio]) }
        #expect(model.situation == .choosing([Fixtures.laptop, Fixtures.studio]))
    }

    @Test("once searching has settled, a Mac turning up later doesn't take over the remote")
    func lateMacAfterSearching() async {
        defaults.set(Fixtures.studio.installID.uuidString, forKey: "RemoteModel.preferredMac")
        await start(finding: [Fixtures.laptopAd])
        let laptop = await accept(Fixtures.laptopAd, as: Fixtures.laptop)
        laptop.report(.nothingOpen)
        await wait { model.chosenMac == Fixtures.laptop }
        await elapse(RemoteModel.searchPatience)
        await settle()

        browser.emit(.found([Fixtures.laptopAd, Fixtures.studioAd]))
        _ = await accept(Fixtures.studioAd, as: Fixtures.studio)
        await wait { model.macs.count == 2 }
        #expect(model.situation == .connected(Fixtures.laptop, .nothingOpen))
    }

    @Test("a connection refused for local network access sends the person to Settings")
    func connectionDeniedLocalNetwork() async {
        await start(finding: [Fixtures.studioAd])
        await wait { connector.pendingAttempts(to: Fixtures.studioAd) == 1 }
        connector.fail(Fixtures.studioAd, with: .localNetworkDenied)
        await wait { model.situation == .localNetworkDenied }
        await elapse(RemoteModel.searchPatience)
        await settle()
        #expect(model.situation == .localNetworkDenied)
    }

    @Test("the person can switch to another of their Macs")
    func switches() async {
        await start(finding: [Fixtures.studioAd, Fixtures.laptopAd])
        let studio = await accept(Fixtures.studioAd, as: Fixtures.studio)
        let laptop = await accept(Fixtures.laptopAd, as: Fixtures.laptop)
        studio.report(Fixtures.playing())
        laptop.report(.nothingOpen)
        await wait { model.macs.count == 2 }
        model.choose(Fixtures.studio)
        model.choose(Fixtures.laptop)
        #expect(model.situation == .connected(Fixtures.laptop, .nothingOpen))
        #expect(model.chosenMac == Fixtures.laptop)
    }

    @Test("commands go to the chosen Mac, and only while a video is ready")
    func commands() async {
        let connection = await connectStudio(reporting: .nothingOpen)
        model.play()
        model.skip(by: 10)
        #expect(connection.sent.isEmpty)

        connection.report(.preparing(title: "Dig - S01E02"))
        await wait {
            model.situation == .connected(Fixtures.studio, .preparing(title: "Dig - S01E02"))
        }
        model.play()
        #expect(connection.sent.isEmpty)

        connection.report(Fixtures.playing())
        await wait { model.situation == .connected(Fixtures.studio, Fixtures.playing()) }
        model.pause()
        model.seek(to: 30)
        model.skip(by: -10)
        model.play()
        #expect(connection.sent == [.pause, .seek(to: 30), .skip(by: -10), .play])
    }

    @Test("the time shown advances from the Mac's last report while it plays")
    func position() async {
        #expect(model.position(at: clock.now) == nil)
        let connection = await connectStudio(reporting: Fixtures.playing(at: 724))
        let reported = clock.now
        #expect(model.position(at: reported) == 724)
        #expect(model.position(at: reported + .seconds(3)) == 727)

        connection.report(Fixtures.paused(at: 727))
        await wait { model.situation == .connected(Fixtures.studio, Fixtures.paused(at: 727)) }
        #expect(model.position(at: clock.now + .seconds(30)) == 727)

        connection.report(.nothingOpen)
        await wait { model.situation == .connected(Fixtures.studio, .nothingOpen) }
        #expect(model.position(at: clock.now) == nil)
    }

    @Test("a dropped connection reconnects by itself while the Mac still advertises")
    func reconnects() async {
        let connection = await connectStudio()
        connection.drop()
        await wait { model.situation == .connecting(Fixtures.studio, afterDrop: true) }
        #expect(model.situation == .connecting(Fixtures.studio, afterDrop: true))

        await elapse(RemoteModel.retryInterval)
        let again = await accept(Fixtures.studioAd, as: Fixtures.studio)
        again.report(Fixtures.paused())
        await wait { model.situation == .connected(Fixtures.studio, Fixtures.paused()) }
        #expect(model.situation == .connected(Fixtures.studio, Fixtures.paused()))
    }

    @Test("a Mac relaunched under a new advertisement is controlled again")
    func relaunchedMac() async {
        let connection = await connectStudio()
        let relaunched = AdvertisedMac(serviceName: "Airlift 9Z8Y")
        browser.emit(.found([relaunched]))
        await wait { connection.isClosed }
        let again = await accept(relaunched, as: Fixtures.studio)
        again.report(Fixtures.playing())
        await wait { model.situation == .connected(Fixtures.studio, Fixtures.playing()) }
        #expect(model.situation == .connected(Fixtures.studio, Fixtures.playing()))
    }

    @Test("when the chosen Mac stops advertising, the remote lets it go")
    func macQuits() async {
        let connection = await connectStudio()
        browser.emit(.found([]))
        await wait { connection.isClosed }
        #expect(connection.isClosed)
        #expect(model.chosenMac == nil)
        #expect(model.macs.isEmpty)

        await elapse(RemoteModel.searchPatience)
        await wait { model.situation == .noAirlift }
        #expect(model.situation == .noAirlift)
    }

    @Test("stopping closes every connection, stops browsing and stops retrying")
    func stops() async {
        let connection = await connectStudio()
        model.stop()
        #expect(connection.isClosed)
        await wait { browser.activeBrowses == 0 && sleeper.pending.isEmpty }
        #expect(browser.activeBrowses == 0)
        #expect(sleeper.pending.isEmpty)
        model.play()
        #expect(connection.sent.isEmpty)
    }
}
