# TestFlight handoff

## Current status · November 24, 2026

Paid membership, app record and TestFlight information are complete according to the owner. After refreshing the Xcode account sign-in, version 0.1.0 (build 1), com.senthilshelke.LocationRecap, passed Apple validation and was uploaded successfully through the normal App Store Connect distribution flow. The only warning concerns the iOS 27 SDK requirement beginning April 2027. Post-upload processing and tester-group availability have not yet been checked. No external beta-review submission or tester invitation has been made.

## Prepared locally

- Display name: Location Recap. Version: 0.1.0. First upload build: 1.
- Release bundle ID: com.senthilshelke.LocationRecap; register this exact ID after enrollment, subject to availability.
- Debug remains com.example.LocationRecap with its existing development team. The TestFlight app is separate and starts with fresh history; it does not import or delete the existing development app’s data.
- Original, opaque 1024px app icon with compiled asset-catalog wiring; source at Design/AppIcon.svg and scripts/render-app-icon.swift.
- Privacy manifest, offline in-app policy, and static support/privacy pages.
- Copy-ready BETA_DESCRIPTION.txt, WHAT_TO_TEST.txt and REVIEW_NOTES.txt.
- APP_STORE_CONNECT.json contains proposed metadata and explicitly null owner/hosting fields. Do not invent contact details or use a local path as a public policy URL.

## Local archive checks

Run these from the repository on the Mac:

```sh
python3 scripts/render-release-pages.py
scripts/archive-testflight.sh --unsigned 1
```

The LocationRecap-Preflight scheme / Preflight configuration is deliberately unsigned and has no development-team requirement. If the command runner cannot reach installed simulator services for asset compilation, open Xcode, choose LocationRecap-Preflight and Any iOS Device (arm64), then Product > Archive. This is an environment workaround, not an app requirement. Copy the resulting archive into .release-build and run:

```sh
python3 scripts/validate-release.py /absolute/path/to/LocationRecap.xcarchive --unsigned
```

The existing November 20 preflight archive predates miscellaneous visits and saved-place tags. Create a fresh archive from current source for distribution.

Do not upload the unsigned preflight archive. Its purpose is checking the release identity, actual compiled icon, bundled privacy files, permission strings, version and crash symbols before payment. It cannot validate paid signing, Apple account access, identifier availability or Apple review.

## External steps, in order

1. Enroll as an individual in Apple Developer Program, complete identity/2FA/payment and accept Apple’s agreements yourself. Individual enrollment does not require a company account.
2. Provide feedback email and reviewer contact details. A dedicated support website or GitHub repository is not required to upload a TestFlight build. The prepared release/site pages are an optional hosting route; Apple’s privacy-policy metadata/review requirement is separate and can use any suitable public host. No site has been published. The owner has chosen to defer website hosting while proceeding with the build upload.
3. Register the release bundle ID, create an iOS app record and choose the app name/primary language/SKU. Use APP_STORE_CONNECT.json as the worksheet; availability is not verified before account access.
4. In Xcode, select the normal LocationRecap scheme and Release configuration for distribution. The Release target now uses the enrolled team 23ZW3G3GF4; keep automatic signing. The Preflight configuration intentionally cannot sign.
5. Archive and validate with the paid account. Alternatively, from Terminal:

   ```sh
   APPLE_TEAM_ID=YOUR_PAID_TEAM_ID scripts/archive-testflight.sh --signed 1
   ```

   The identifier here is an owner-supplied team ID, not a secret API key. Never put signing credentials or private keys in the repository.
6. Organizer > Distribute App > App Store Connect > Upload. Use a normal distribution upload eligible for external testing, not an internal-only build. Resolve any Apple validation findings. Signed upload has not been attempted before enrollment.
7. Paste the prepared beta description/review notes, enter feedback/contact information and answer export-compliance questions. Consult PRIVACY_AND_COMPLIANCE.md. Create the required internal group, then an external group such as Friends beta; add the build and submit for beta review.
8. After approval, invite testers by email or TestFlight link. No developer account, cable or Developer Mode is needed on their phones. TESTER_GUIDE.md contains their setup/trial instructions.

## Updating testers

Increment the build number on every upload (2, 3, ...), archive using the normal scheme and paid team, upload, and add/distribute the approved build to the tester group. Apple may review subsequent builds. Testers can enable automatic updates in TestFlight; GitHub pushes alone do not publish builds. Builds expire after 90 days.

An internal paid-team smoke test and a locked-phone overnight/commute/battery trial should precede inviting a larger group. The POC’s sampled/estimated location behavior is described in the test notes; beta packaging does not establish capture reliability.
