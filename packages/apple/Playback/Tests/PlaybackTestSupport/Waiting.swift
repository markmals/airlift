/// Spins the main actor until `condition` holds or `timeout` passes, so observation turns, tasks
/// and AppKit's deferred releases can land even on a loaded machine. Callers assert afterward; a
/// timeout fails there.
@MainActor
public func wait(timeout: Duration = .seconds(5), until condition: () -> Bool) async {
    let deadline = ContinuousClock.now + timeout
    while !condition(), ContinuousClock.now < deadline {
        await Task.yield()
        try? await Task.sleep(for: .milliseconds(2))
    }
}

/// Gives a pending observation turn or task the chance to (wrongly) land before asserting none
/// did.
@MainActor
public func settle() async {
    for _ in 0..<25 {
        await Task.yield()
        try? await Task.sleep(for: .milliseconds(2))
    }
}
