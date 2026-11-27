# SnapStudy Privacy Policy

Last updated: [DATE]

SnapStudy is a study app made by [YOUR NAME] as a student project. This page explains, in plain language, what the app stores and where it goes. Questions: [CONTACT EMAIL]

## What the app collects

- **Your account.** If you create an account, we store your email address and a password (handled by Firebase Authentication, so we never see your password). If you use the app as a guest, you get an account with no email.
- **What you make.** Your decks, flashcards, review history (when you rated a card and how) and concept maps. These are stored in Google Firebase (Cloud Firestore) under your account, and only your account can read them.
- **Anonymous usage data.** We count simple events, such as that a deck was created, a review was finished, or the app was opened on a new day. These never include your card text, deck titles, email address or scanned text. You can turn this off in Settings under "Share anonymous usage data".
- **Daily usage counts.** To keep the AI features affordable, we count how many AI requests your account makes each day.

## Your scanned pages

- The text on a page is read **on your device** with Apple's text recognition. The photos of your pages are not uploaded or stored.
- **The exception:** if a page is mostly a diagram with very little text, the page image is sent to Google's Gemini model so it can describe the diagram. That image is used for that request only and is not saved by SnapStudy.

## What is sent to other services

- **Google Gemini (through Firebase AI Logic).** To write flashcards, the recognized text from your pages (and diagram images, as described above) is sent to Google's Gemini model. The Concept Map and Cold Call features also send your card text, and for Cold Call your typed or spoken-and-transcribed answers, to Gemini. Google's own terms and privacy policy apply to that processing.
- **Apple.** Speech is turned into text by Apple's speech recognition when you answer Cold Call out loud.
- **Google Firebase** stores your account and data and provides analytics.

We don't sell your data, we don't show ads, and we don't track you across other apps or websites.

## Flagging a bad card

If you flag a card as wrong or unhelpful, the text of that card and the reason you chose are sent to the developer to help improve card quality. These reports are kept for quality review and include only an anonymous account id, not your email.

## Deleting your data

You can delete everything at any time: open Settings and tap **Delete account**. This permanently removes your decks, cards, reviews, concept maps and usage counts, and then deletes your sign-in. Card flag reports (see above) are kept for quality review and are not tied to your email. Deleting the app alone does not delete a guest account's data from our servers.

## Children

SnapStudy is built for students and is not directed at children under 13.

## Changes

If this policy changes, the date at the top will change too.
