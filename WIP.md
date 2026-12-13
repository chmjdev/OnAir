# Work in progress: Binteca OnAir 5.0.0 on the App Store

Status as of 2026-12-13. Statements below were read in App Store Connect or on
disk on the dates given. Anything not checked is marked unverified.

## Identity

- Product: Binteca OnAir 5.0.0, bundle ID `io.binteca.onair`, Apple team `7H64C3G53A`
- App Store Connect app: 6843288574
- Builds under review: iOS 5.0.0 (4), macOS 5.0.0 (5)

## Where each platform stands

| Platform | TestFlight | App Store review (read 2026-12-13) | Waiting on |
| --- | --- | --- | --- |
| iOS 5.0.0 (4) | Approved | Submission "Unresolved Issues", version "Rejected" | Apple's answer to the 2026-12-09 reply |
| macOS 5.0.0 (5) | Approved | Submission "Unresolved Issues", version "Rejected" (guideline 2.4.5) | Apple's answer to the 2026-12-13 reply |

### iOS

- 2026-12-07: App Review asked for a screen recording, the app's purpose and
  audience, setup steps, external services, regional differences, regulated
  content and In-App Purchase details.
- 2026-12-09: reply sent with a screen recording made in the iOS Simulator
  (iPhone 18 Pro, iOS 27.2). The App Review Notes field carries the same text.
- 2026-12-13: no newer message from Apple.

### macOS

- 2026-12-09: rejected under 2.4.5 (Hardware Compatibility) for the
  `com.apple.security.network.server` entitlement.
- Reply explains every listening feature, all off by default, under
  Server > "Data feeds..." > "Share my radio":
  - rtl_tcp server (TCP 1234)
  - remote control API (HTTP and WebSocket)
  - rigctl / Hamlib (TCP 4532)
  - "Send to programs" TCP servers such as KISS
- App Review Notes and App Sandbox Information were updated with the same
  justification.
- 2026-12-13 07:35: reply sent to App Review.
- "Update Review" on the macOS version page has not been pressed.

## Open items

- [ ] Wait for Apple's answer on both submissions, then act on it.
- [ ] Decide whether to press "Update Review" on the macOS version.
- [ ] Unverified: whether the uploaded macOS build 5 is byte-identical to the
      local release build.
- [ ] Unchecked: the Mac usage-description strings mention transmitting. The
      iOS app is receive-only, so check that the Mac wording matches what
      reviewers see.
- [ ] Unchecked: the Downloads-folder entitlement justification.
- [ ] Possible: Apple may ask for a recording from a physical device instead of
      the Simulator.
- [ ] Noted earlier and not rechecked: the EU Digital Services Act trader
      declaration in App Store Connect.

## Local state (not in git)

- The review replies are kept locally in `estate/apple/` as
  `review-reply-ios-5.0.0.txt` and `review-reply-macos-5.0.0.txt` (untracked).
- 2026-12-13: macOS 5.0.0 (5) from the release archive was installed to
  `/Applications/OnAir.app` on a Mac17,14 and launched. The process ran with no
  crash report. Its window has not been checked visually.
