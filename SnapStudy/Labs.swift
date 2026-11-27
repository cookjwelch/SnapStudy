import Foundation

/// @AppStorage keys for the experimental Labs features.
/// Every flag defaults to off, and off means the feature is completely hidden.
enum LabsKey {
    static let conceptMap = "labs.conceptMap"
    static let coldCall = "labs.coldCall"
    static let coldCallNaturalVoice = "labs.coldCall.naturalVoice"
    static let coldCallUpdatesSchedule = "labs.coldCall.updatesSchedule"
    static let coldCallHoldToTalk = "labs.coldCall.holdToTalk"
    static let coldCallTone = "labs.coldCall.tone"
    static let coldCallLength = "labs.coldCall.length"
    static let siriAndWidgets = "labs.siriAndWidgets"
}

/// The App Group storage shared by the app, its widget and its App Intents.
/// The widget can't read the app's normal UserDefaults, so anything it needs is copied here.
enum SharedDefaults {
    static let appGroup = "group.com.cook.SnapStudy"

    /// The Labs flags the widget and intents check. Copied over by `mirrorLabsFlags`.
    static let mirroredFlags = [LabsKey.siriAndWidgets, LabsKey.coldCall, LabsKey.conceptMap]

    /// The shared storage, or nil if the App Group isn't set up for this target.
    static var shared: UserDefaults? {
        guard let defaults = UserDefaults(suiteName: appGroup) else {
            print("😡 ERROR: Could not open the App Group storage \(appGroup)")
            return nil
        }
        return defaults
    }

    /// Copies each Labs flag from the app's settings into the shared storage.
    static func mirrorLabsFlags(from source: UserDefaults = .standard, to destination: UserDefaults? = shared) {
        guard let destination else { return }
        for key in mirroredFlags {
            destination.set(source.bool(forKey: key), forKey: key)
        }
    }
}
