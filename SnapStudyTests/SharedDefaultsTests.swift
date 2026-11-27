import Testing
import Foundation
@testable import SnapStudy

struct SharedDefaultsTests {
    /// A fresh, empty UserDefaults that only lives for this test.
    func emptyDefaults() -> UserDefaults? {
        let name = "SharedDefaultsTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)
        defaults?.removePersistentDomain(forName: name)
        return defaults
    }

    @Test func labsFlagsAreCopiedToTheSharedStorage() {
        guard let app = emptyDefaults(), let shared = emptyDefaults() else {
            Issue.record("Could not create test UserDefaults")
            return
        }
        app.set(true, forKey: LabsKey.siriAndWidgets)
        app.set(true, forKey: LabsKey.coldCall)
        SharedDefaults.mirrorLabsFlags(from: app, to: shared)
        #expect(shared.bool(forKey: LabsKey.siriAndWidgets))
        #expect(shared.bool(forKey: LabsKey.coldCall))
        #expect(!shared.bool(forKey: LabsKey.conceptMap))

        // Turning a flag off is copied over too.
        app.set(false, forKey: LabsKey.coldCall)
        SharedDefaults.mirrorLabsFlags(from: app, to: shared)
        #expect(!shared.bool(forKey: LabsKey.coldCall))
    }
}
