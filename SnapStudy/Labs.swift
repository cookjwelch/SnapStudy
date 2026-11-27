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
}
