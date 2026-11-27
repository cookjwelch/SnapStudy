import FirebaseAILogic

/// The one place the app creates its Gemini connection, so every feature (cards,
/// concept map, cold call and the natural voice) uses the same settings.
nonisolated enum AIClient {
    /// Limited-use App Check tokens are single-use, so a copied request can't be replayed.
    static var shared: FirebaseAI {
        FirebaseAI.firebaseAI(backend: .googleAI(), useLimitedUseAppCheckTokens: true)
    }
}
