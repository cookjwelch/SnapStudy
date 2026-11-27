import FirebaseCore
import FirebaseAppCheck
import DeviceCheck

/// Release builds prove they are the real app with Apple's App Attest, and fall back to
/// DeviceCheck on devices that don't support it. Debug builds use the debug provider.
final class SnapStudyAppCheckFactory: NSObject, AppCheckProviderFactory {
    func createProvider(with app: FirebaseApp) -> (any AppCheckProvider)? {
        if DCAppAttestService.shared.isSupported {
            return AppAttestProvider(app: app)
        }
        return DeviceCheckProvider(app: app)
    }
}

enum AppCheckSetup {
    /// Has to run before FirebaseApp.configure().
    static func install() {
        #if DEBUG
        // The SDK prints "App Check debug token: ..." in the Xcode console on the first
        // request. Register that token under App Check > Apps > Manage debug tokens.
        AppCheck.setAppCheckProviderFactory(AppCheckDebugProviderFactory())
        #else
        AppCheck.setAppCheckProviderFactory(SnapStudyAppCheckFactory())
        #endif
    }
}
