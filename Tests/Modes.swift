import Foundation

@main struct ModeTests {
    @MainActor static func main() async {
        let engine = Engine(vault: LoginVault(service: "RouteSwitch.tests."+UUID().uuidString))
        precondition(!engine.active && !engine.all)
        engine.reportIssue("Connection failed")
        precondition(engine.hasIssue && engine.status == "Connection failed")
        engine.reset()
        precondition(!engine.hasIssue)
        engine.choose(allApps: true)
        precondition(engine.all && !engine.active && engine.page == 0)
        engine.active = true
        engine.validated = true
        engine.stop()
        precondition(engine.all && !engine.active && !engine.validated)
        engine.choose(allApps: false)
        engine.busy = true
        engine.choose(allApps: true)
        precondition(!engine.all)
        engine.busy = false
        engine.active = true
        engine.stop()
        precondition(!engine.all && !engine.active)
        engine.runAttempt {
            engine.busy=true
            defer { engine.busy=false }
            try? await Task.sleep(nanoseconds:5_000_000_000)
            engine.validated=true
        }
        while !engine.busy { await Task.yield() }
        engine.cancelAttempt()
        await engine.attempt?.value
        precondition(!engine.validated && !engine.busy && engine.attempt == nil)
        print("Two-mode disconnect and cancellation checks passed")
    }
}
