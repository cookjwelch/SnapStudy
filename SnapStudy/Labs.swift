import Foundation

/// @AppStorage keys for the experimental Labs features.
/// Every flag defaults to off, and off means the feature is completely hidden.
nonisolated enum LabsKey {
    static let conceptMap = "labs.conceptMap"
    static let coldCall = "labs.coldCall"
    static let coldCallNaturalVoice = "labs.coldCall.naturalVoice"
    static let coldCallUpdatesSchedule = "labs.coldCall.updatesSchedule"
    static let coldCallHoldToTalk = "labs.coldCall.holdToTalk"
    static let coldCallTone = "labs.coldCall.tone"
    static let coldCallLength = "labs.coldCall.length"
    static let siriAndWidgets = AppGroup.siriAndWidgetsFlag
}

/// The App Group storage shared by the app, its widget and its App Intents.
/// The widget can't read the app's normal UserDefaults, so anything it needs is copied here.
enum SharedDefaults {
    static let appGroup = AppGroup.identifier

    /// The Labs flags the widget and intents check. Copied over by `mirrorLabsFlags`.
    static let mirroredFlags = [LabsKey.siriAndWidgets, LabsKey.coldCall, LabsKey.conceptMap]

    /// The shared storage, or nil if the App Group isn't set up for this target.
    static var shared: UserDefaults? { AppGroup.defaults }

    /// Copies each Labs flag from the app's settings into the shared storage.
    static func mirrorLabsFlags(from source: UserDefaults = .standard, to destination: UserDefaults? = shared) {
        guard let destination else { return }
        for key in mirroredFlags {
            destination.set(source.bool(forKey: key), forKey: key)
        }
    }

    /// Copies the Appearance choice into the shared storage so the widget can follow it.
    static func mirrorTheme(from source: UserDefaults = .standard, to destination: UserDefaults? = shared) {
        guard let destination else { return }
        let choice = ThemeChoice(stored: source.string(forKey: ThemeChoice.storageKey))
        destination.set(choice.rawValue, forKey: ThemeChoice.storageKey)
    }
}

/// Who can use Cold Call. It is a Labs feature, but voice-first study helps VoiceOver
/// users most, so for them it is always on, with no hidden switch to find first.
nonisolated enum ColdCallAccess {
    static func isAvailable(labsFlag: Bool, voiceOverOn: Bool) -> Bool {
        labsFlag || voiceOverOn
    }

    /// Siri normally needs both the Siri and Widgets switch and the Cold Call switch.
    /// With VoiceOver on, "Cold call me" just works.
    static func siriCanColdCall(siriFlag: Bool, coldCallFlag: Bool, voiceOverOn: Bool) -> Bool {
        voiceOverOn || (siriFlag && coldCallFlag)
    }
}
