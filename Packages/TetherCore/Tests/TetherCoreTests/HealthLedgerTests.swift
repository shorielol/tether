import Foundation
import Testing
@testable import TetherCore

@Suite("Apple Health ledger: what's been written")
struct HealthLedgerTests {
    private func ledger() -> HealthLedger {
        let name = "test.ledger.\(UUID().uuidString)"
        return HealthLedger(defaults: UserDefaults(suiteName: name)!)
    }

    @Test func somethingNewNeedsWriting() {
        #expect(ledger().needsWrite("night.2026-11-29", fingerprint: "a"))
    }

    @Test func anUnchangedFingerprintIsSkipped() {
        let ledger = ledger()
        ledger.wrote("night.2026-11-29", fingerprint: "a")
        #expect(!ledger.needsWrite("night.2026-11-29", fingerprint: "a"))
        #expect(ledger.needsWrite("night.2026-11-29", fingerprint: "b"))
    }

    @Test func itSurvivesARelaunch() {
        let defaults = UserDefaults(suiteName: "test.ledger.\(UUID().uuidString)")!
        HealthLedger(defaults: defaults).wrote("hr.100", fingerprint: "3600")
        #expect(!HealthLedger(defaults: defaults).needsWrite("hr.100", fingerprint: "3600"))
    }

    @Test func keysWithAPrefixAreListedForCleanUp() {
        let ledger = ledger()
        ledger.wrote("workout.100", fingerprint: "x")
        ledger.wrote("workout.200", fingerprint: "y")
        ledger.wrote("night.d", fingerprint: "z")
        #expect(ledger.keys(prefix: "workout.") == ["workout.100", "workout.200"])
        ledger.forget("workout.100")
        #expect(ledger.keys(prefix: "workout.") == ["workout.200"])
    }

    @Test func resetForgetsEverything() {
        let ledger = ledger()
        ledger.wrote("night.d", fingerprint: "z")
        ledger.reset()
        #expect(ledger.needsWrite("night.d", fingerprint: "z"))
    }
}
