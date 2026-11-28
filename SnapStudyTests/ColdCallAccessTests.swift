import Testing
@testable import SnapStudy

struct ColdCallAccessTests {
    @Test func labsSwitchStillGatesSightedUsers() {
        #expect(!ColdCallAccess.isAvailable(labsFlag: false, voiceOverOn: false))
        #expect(ColdCallAccess.isAvailable(labsFlag: true, voiceOverOn: false))
    }

    @Test func voiceOverUsersAlwaysGetColdCall() {
        #expect(ColdCallAccess.isAvailable(labsFlag: false, voiceOverOn: true))
    }

    @Test func siriNeedsBothSwitchesUnlessVoiceOverIsOn() {
        #expect(!ColdCallAccess.siriCanColdCall(siriFlag: true, coldCallFlag: false, voiceOverOn: false))
        #expect(!ColdCallAccess.siriCanColdCall(siriFlag: false, coldCallFlag: true, voiceOverOn: false))
        #expect(ColdCallAccess.siriCanColdCall(siriFlag: true, coldCallFlag: true, voiceOverOn: false))
        #expect(ColdCallAccess.siriCanColdCall(siriFlag: false, coldCallFlag: false, voiceOverOn: true))
    }
}
