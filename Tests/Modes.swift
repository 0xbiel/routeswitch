import Foundation

@main struct ModeTests {
    @MainActor static func main() {
        let engine = Engine(vault: LoginVault(service: "RouteSwitch.tests."+UUID().uuidString))
        precondition(!engine.active && !engine.all)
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
        print("Two-mode disconnect checks passed")
    }
}
