## November 24 upload status

- Fresh current-source version 0.1.0 (build 1) archived in Xcode using enrolled team 23ZW3G3GF4. Local copy: .release-build/LocationRecap-testflight-0.1.0-1.xcarchive.
- All 17 packaging checks passed. Xcode App Store Connect validation and upload both completed after the owner signed out and back in to refresh the old Personal Team cache. The restricted CLI codesign trust check failed; Apple's Xcode validation is the distribution verification evidence.
- The only Apple warning concerns the requirement to build with iOS 27 SDK or later starting April 2027; the current upload was accepted.
- Post-upload processing, tester groups/invitations and external beta review remain unverified. Public support/privacy hosting has been deferred by the owner. No website or external beta has been published.

The historical preflight checks below describe the November 20 archive, which predates later app features.

# Local TestFlight readiness validation

Prepared November 20, 2026. This validates local packaging and selected app behavior, not Apple approval.

## Verified

- All 41 shared-core tests pass, including geography area continuity/repair and saved-place radius persistence.
- An optimized, unsigned iPhone archive was created using Xcode's LocationRecap-Preflight scheme. The command runner cannot reach CoreSimulator's asset-catalog services; the normal Xcode UI successfully compiles the same icon/resources. This is a command-runner environment limitation, not a missing SDK/runtime on the Mac.
- scripts/validate-release.py passes 17 checks against the actual packaged app: release bundle/display identity, version/build, device platform/minimum OS, permission strings, background mode, encryption declaration, compiled icon/assets, privacy manifest/reason, bundled offline policy, crash symbols and exclusion of DEBUG-only fixtures.
- The icon is original artwork, 1024 × 1024, RGB with no transparency. Both source artwork and the compiled Home Screen icon were visually inspected.
- On iPhone 17 Pro / iOS 26.5 simulator, Capture > About > Privacy policy opens while permission is Not requested and capture is Disabled. The policy renders from its bundled JSON without a network fetch. Dark/light layouts and scrolling to contact/reference links were checked; light-mode link contrast was adjusted and checked again.
- The static support/privacy pages are regenerated from the same bundled policy. Their HTML parses and internal links resolve to existing files; their Apple privacy links were checked against Apple's published pages. They have not been browser-rendered or hosted publicly in this preparation.
- Copy-ready beta description, What to Test and review notes are below 4,000 characters each. The metadata worksheet marks unknown contact/hosting fields as null rather than supplying invented values.
- Debug retains its existing bundle ID/team; Release and unsigned Preflight use a separate stable release ID. No personal history, credentials or device container is included in the archive or release materials.
- The public-ready policy describes local location history, Apple requests, capture/deletion controls and automatic TestFlight usage/crash sharing. The manifest's local-only developer collection answer follows Apple's distinction between on-device processing and data collected by Apple; the owner must confirm the final App Store Connect answers.

## Artifacts

- Archive: `.release-build/LocationRecap-preflight-1.xcarchive` (unsigned; do not upload).
- Machine-readable results: `.release-build/LocationRecap-preflight-1-validation.json`.
- Website files: `release/site/index.html` and `release/site/privacy.html` (ready to host).
- Handoff and copy-ready Apple information: the other files in `release/`.

## Remaining external or field validation

- Owner's Apple Developer enrollment, identity verification, agreements and payment.
- Feedback email and review contact name/phone/email; public HTTPS support/privacy URLs.
- App name and bundle-ID availability; registered app record in the enrolled account.
- Paid-team signing, distribution export, App Store Connect upload validation and processing.
- External TestFlight review and invitation link creation.
- Sustained overnight/commute/locked-phone departure, battery use and older-iOS device coverage. Software tests, beta packaging and an initial live monitored-area confirmation do not prove these outcomes.

No paid membership purchase, agreement acceptance, app record creation, external publication or Apple submission was performed.
