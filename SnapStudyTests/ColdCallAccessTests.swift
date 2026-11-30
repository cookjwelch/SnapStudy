import Testing
@testable import SnapStudy

struct ColdCallAccessTests {
    @Test func siriNeedsItsSwitchUnlessVoiceOverIsOn() {
        #expect(!ColdCallAccess.siriCanColdCall(siriFlag: false, voiceOverOn: false))
        #expect(ColdCallAccess.siriCanColdCall(siriFlag: true, voiceOverOn: false))
        #expect(ColdCallAccess.siriCanColdCall(siriFlag: false, voiceOverOn: true))
    }

    @Test func naturalVoiceIsOnUnlessTurnedOff() {
        #expect(ColdCallAccess.naturalVoice(stored: nil))
        #expect(ColdCallAccess.naturalVoice(stored: true))
        #expect(!ColdCallAccess.naturalVoice(stored: false))
    }
}
