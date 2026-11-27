# SnapStudy Phase E: Beta readiness

Read CLAUDE.md and the ground rules in Part 0 of MOONSHOTS.md first. They apply here, with one change described in Part 0 below.

## Goal

Get SnapStudy ready for 15 to 20 classmates to install through TestFlight before finals. The app already works. This phase makes it safe and measurable to hand to strangers:

1. **Guest mode.** People can scan a page and get cards before making an account.
2. **Account deletion and a privacy policy.** Apple requires in-app deletion for any app that lets people create an account.
3. **AI quota protection.** App Check plus a per-user daily cap, so one user or a stolen request can't burn the Gemini budget.
4. **Analytics.** Three questions answered: do people create a deck, do they finish a review, and do they come back on a later day.
5. **Bad card flags.** A way to mark a wrong or unhelpful AI card, so I can measure card quality and users can fix bad cards on the spot.

Nothing here adds a feature anyone will demo. Every milestone is about trust, safety and learning from real users.

---

## Part 0. Rules specific to this phase

- Work on the branch `beta/readiness`, created from the latest `main`. If we're on `main` or another branch, stop and tell me.
- This phase hardens the app instead of adding a Labs feature, so there's no Labs toggle. Two exceptions are covered below: guest mode can be turned off with a constant, and analytics gets a user-facing opt-out.
- My class demo account must keep working exactly as it does now. Signing in with email from the login screen has to stay one tap away.
- Data stays backward compatible, as before. New fields are optional, and new collections are additive.
- Never log card text, deck titles, email addresses or OCR text to analytics.
- Stop and tell me whenever a step needs the Firebase console, the Google Cloud console, App Store Connect or Xcode's Signing and Capabilities. Part 6 lists them.
- No em dashes in comments, docs or UI text.

---

## Part 1. Guest mode (anonymous sign-in, upgrade later)

### Behavior

- On first launch, the app goes straight to a welcome screen with two buttons. "Try it now" signs in anonymously and opens the home screen. "I have an account" opens the existing login screen.
- A guest can do everything a signed-in user can: scan, generate, review and use the widget.
- After a guest saves their first deck, show a dismissible banner on the home screen: "Save your decks. Create a free account so you don't lose them." Show it again after their third completed review session if they dismissed it. Never block the app with it.
- In Settings, a guest sees "Create account" in place of "Sign out", plus a short note that guest decks live only on this account and disappear if the app is deleted.

### Implementation

- Enable the Anonymous provider in Firebase Authentication (human step).
- Add `AuthService.signInAsGuest()`, which calls `Auth.auth().signInAnonymously()`, and an `isAnonymous` property read from `currentUser?.isAnonymous`.
- **Upgrading must keep the same uid.** Use `currentUser.link(with: EmailAuthProvider.credential(withEmail:password:))`. Linking keeps the uid, so every deck and card under `users/{uid}` stays put with no data migration.
- If linking fails with `credentialAlreadyInUse` or `emailAlreadyInUse`, the person already has an account. Explain that signing in to it will leave their guest decks behind, and offer two buttons: "Sign in anyway" and "Cancel". Don't build a merge for the beta.
- Signing out as a guest deletes the guest's access to their data, so confirm first with "Guest decks will be lost. Create an account first?"
- The existing Firestore rules already work for anonymous users, because they check `request.auth.uid == uid`.
- Add `static let guestModeEnabled = true` in a `BetaConfig.swift` file. When it's false, the welcome screen goes straight to the login screen, like today.

---

## Part 2. Account deletion and privacy policy

### Delete account

- Settings gets a "Delete account" row at the bottom, in red, for both guests and signed-in users.
- Tapping it shows a confirmation screen explaining that every deck, card, review and concept map is permanently deleted and can't be recovered. The person must type DELETE to enable the final button.
- **Order matters.** Delete Firestore data first, then the Auth user. If the Auth user went first, the security rules would block the data deletion.
- Delete every document under `users/{uid}`: `decks`, `cards`, the review log, `conceptMaps`, `usage` (Part 3) and anything else the app writes there. Firestore doesn't delete subcollections automatically, so query each collection and delete in batches of at most 500 writes. Delete the `users/{uid}` document last if it exists.
- Then call `Auth.auth().currentUser?.delete()`. If it fails with `requiresRecentLogin`, ask for the password, call `reauthenticate(with:)`, and retry. Guests never need this.
- Clear the App Group snapshot and pending ratings queue, reload widget timelines, remove indexed Spotlight entities, and return to the welcome screen.
- Card flags in `cardFeedback` (Part 5) aren't deleted by the client, because users can't read that collection. The privacy policy says they're kept for quality review and contain no account details beyond an anonymous id. If I'd rather delete them, tell me and we'll add a Cloud Function later.
- Put the deletion logic in `AccountDeletionService` and keep it out of views.

### Privacy policy

- Draft a plain-language privacy policy as `PRIVACY.md` in the project root. I'll review it and publish it on my website. It isn't legal advice, so keep it factual and simple.
- It must say what is collected (email if they make an account, the cards and decks they create, review history, anonymous usage analytics), what happens to scanned images (text is read on the device, and images aren't uploaded), what's sent to an outside service (the recognized text is sent to Google's Gemini model through Firebase to write the cards), the bad card flags (the flagged card's text is shared with the developer), how to delete everything (the in-app button), and a contact email I'll fill in.
- Add a "Privacy policy" link in Settings and on the welcome screen that opens the URL I give you in Safari. Use a constant in `BetaConfig.swift` with a placeholder until I give you the URL.

---

## Part 3. Protect the AI quota

### App Check

- Add the FirebaseAppCheck product.
- Before `FirebaseApp.configure()`, set the provider factory. Use `AppCheckDebugProviderFactory` under `#if DEBUG` and an App Attest provider (`AppAttestProvider`) for release builds. Fall back to DeviceCheck if App Attest isn't supported on the device.
- When creating the AI instance in `CardGenerator`, `ConceptMapBuilder` and `ColdCallGrader`, turn on limited-use App Check tokens if the installed SDK supports it (in recent versions, a `useLimitedUseAppCheckTokens: true` argument to `FirebaseAI.firebaseAI(...)`). Check the SDK source for the exact spelling. Create the AI instance in one shared place so all three use the same settings.
- Print the debug token in debug builds so I can register it in the console.

### Daily cap per user

- Each AI call counts against a daily limit stored at `users/{uid}/usage/{yyyy-MM-dd}` with fields like `deckGenerations`, `conceptMapBuilds` and `coldCallGrades`.
- Limits live in `BetaConfig.swift`. Start with 15 deck generations, 3 concept map builds and 150 cold call grades per day.
- Check and increment the counter in a Firestore transaction before each AI call. If the limit is reached, skip the call and show "You've hit today's limit of 15 new decks. It resets at midnight." Reviewing existing cards never counts.
- Add a Firestore rule for `usage` documents that only allows each counter to go up by 0 or 1 per write and never above the limit. This client-side cap plus App Check is enough for a small beta. It isn't airtight, and a public launch would move the check to a Cloud Function.
- Put the logic in a `UsageLimiter` type with the date-key and limit logic pure and unit tested.

---

## Part 4. Analytics

### Setup

- Add the FirebaseAnalytics product. Don't add AdSupport or anything that uses the advertising identifier, so the app never needs the App Tracking Transparency prompt.
- Turn off ad personalization signals by setting `GOOGLE_ANALYTICS_DEFAULT_ALLOW_AD_PERSONALIZATION_SIGNALS` to NO in Info.plist.
- Settings gets a "Share anonymous usage data" toggle that defaults on and calls `Analytics.setAnalyticsCollectionEnabled(_:)`.
- Route every event through a small `AnalyticsService` with typed functions, so event names and parameters live in one file.

### Events

Firebase logs `first_open` and `session_start` automatically. Add these:

| Event | When | Parameters |
|---|---|---|
| `deck_created` | A deck is saved | `page_count`, `card_count`, `cards_edited` (how many drafts the user changed), `cards_removed`, `is_guest` |
| `generation_failed` | Card generation throws | `reason` (not_enough_text, bad_response, network, limit_reached) |
| `review_completed` | A review session ends with at least 1 card rated | `cards_reviewed`, `again_count`, `source` (app, widget, cold_call, siri) |
| `active_day` | First time the app comes to the foreground on a calendar day | `days_since_install` |
| `account_upgraded` | A guest creates an account | `decks_at_upgrade` |
| `card_flagged` | A card is flagged | `reason` |

- `active_day` is the retention signal. Track the last logged date in `UserDefaults` and log it once per day. Firebase's retention reports give day-1 and day-7 numbers too, but this event makes "came back" explicit.
- Store the install date in `UserDefaults` on first launch to compute `days_since_install`.
- Never put card text, deck titles, emails or recognized text in any parameter.

---

## Part 5. Bad card flags

### Behavior

- On the review screen's answer side, add a small flag button in the card's top corner with the accessibility label "Flag this card". In Deck detail, add "Flag card" to each card row's swipe actions.
- Tapping it opens a short sheet with four reasons: "Wrong answer", "Unclear question", "Duplicate" and "Not useful". Below the reasons, show "This sends the card's text to the developer to help improve card quality." with a Send button.
- After sending, offer three fixes in the same sheet: "Edit card", "Delete card" and "Keep it". In a review session, a deleted card leaves the queue, and an edited card stays in place with its schedule unchanged.

### Data

- Add optional fields to `Card`: `flaggedAt: Date?` and `flagReason: String?`. Older app versions ignore them.
- Also write one document to a top-level `cardFeedback` collection with `uid`, `deckId`, `cardId`, `reason`, `front`, `back`, `createdAt` and `appVersion`. This is how I see flags across all testers in the Firebase console.
- Rules for `cardFeedback` allow `create` only, when `request.auth != null` and `request.resource.data.uid == request.auth.uid`. Reads, updates and deletes are always false, so testers can't see each other's flags.
- Log `card_flagged` with the reason only.
- Deck detail shows a small flag icon on flagged cards, and the home screen's deck row shows nothing new.

---

## Part 6. Human steps (tell me when we reach each one)

1. Enroll in the Apple Developer Program if I haven't already ($99 a year). TestFlight needs it.
2. In the Firebase console, enable the Anonymous sign-in provider.
3. In Xcode Signing and Capabilities, add the App Attest capability to the app target.
4. In the Firebase console under App Check, register the app with App Attest, register my debug token, and watch the metrics for a day or two. Once nearly all requests show as verified, enforce App Check for Firebase AI Logic. Don't enforce it for Firestore yet.
5. In the Google Cloud console, restrict the Firebase API key to my bundle ID, and set a billing budget with email alerts at 50% and 90%.
6. Update the Firestore rules with the `usage` and `cardFeedback` rules from Parts 3 and 5.
7. Review PRIVACY.md, publish it on my website, and give you the URL.
8. In App Store Connect, fill in the App Privacy section to match the privacy policy, and add the privacy policy URL.
9. Upload a build, create an external testing group, and submit for Beta App Review a few days before I want to invite testers.

---

## Part 7. Milestones

- **E1.** Guest mode, the welcome screen, upgrade by linking, the "already in use" path and the save-your-decks banner.
- **E2.** Account deletion for guests and signed-in users, re-authentication, widget and Spotlight cleanup, PRIVACY.md and the Settings links.
- **E3.** App Check with debug and App Attest providers, limited-use tokens, the shared AI instance, `UsageLimiter` with tests and the limit message.
- **E4.** `AnalyticsService`, all six events, the opt-out toggle and the Info.plist setting.
- **E5.** Card flags on the review screen and in deck detail, the feedback write, the fix options and the new Firestore rules.

Commit after each milestone with a short message like `E2: account deletion`.

**Phase E is done when** a brand-new install can scan and review without an account, a guest can upgrade without losing decks, deleting an account removes every document under that user and returns to the welcome screen, AI calls fail cleanly once the daily limit is reached, all six events appear in Firebase DebugView with no card text in them, a flagged card shows up in `cardFeedback`, and my demo account still signs in and works exactly as before.

### Testing checklist before the first TestFlight build

- Fresh install, guest flow, upgrade to an account, sign out, sign back in. All decks are still there.
- Fresh install, guest flow, delete account. Firestore has nothing left under that uid.
- Email account with an old login, delete account. The password prompt appears and deletion finishes.
- Set the deck limit to 1 in a debug build and confirm the second generation shows the limit message.
- Turn on Firebase DebugView (the `-FIRDebugEnabled` launch argument) and walk through every event.
- Sign in to the demo account and run the full class demo once.
