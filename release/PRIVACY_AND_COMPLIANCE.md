# Privacy and compliance answers

These notes describe this implementation; confirm them when entering Apple’s forms and whenever features change.

## App privacy

The app has no developer-operated backend, advertising identifier, tracking SDK or third-party analytics SDK. Raw visits, names and geography history stay on-device. Apple defines data processed only on the device as not collected for its App Privacy label and states developers are not responsible for disclosing data collected by Apple. For the current code, the proposed developer collection answer is **No, we do not collect data from this app**. This is not a claim that Apple receives no requests: MapKit/geocoding/search receive coordinates to service features, and TestFlight handles beta feedback, crashes and metrics separately. Recheck the applicable Apple service terms and final form wording before submitting; adding a backend or analytics would change this answer.

The bundled PrivacyInfo.xcprivacy declares no advertising tracking and app-owned UserDefaults access with required reason CA92.1. It is copied into the app. The public-ready policy is release/site/privacy.html and the same content is available offline in Capture > About > Privacy policy.

## Encryption

The app implements no proprietary encryption or non-exempt cryptographic functionality. It uses Apple’s system services, standard network security and iOS file data protection. ITSAppUsesNonExemptEncryption is NO. The proposed export-compliance answer is that the app does not use non-exempt encryption; answer Apple’s actual questions consistently with this implementation. No export documentation has been submitted.

## Background location

Always permission and the location background mode support the app’s main feature while locked/backgrounded. On-device history is useful without uploading it. Capture is opt-in and can be stopped. Visit detection, the independent geography timeline and area monitoring use public Apple APIs. Describe actual limits; do not promise exact boundary times or uninterrupted GPS tracking. See REVIEW_NOTES.txt for the prepared reviewer explanation.

## Owner-provided and external items

- Feedback email and reviewer contact name, phone and email must be supplied by the owner.
- Publish release/site on an HTTPS host and enter its privacy/support URLs; local file paths are not public URLs. The pages currently use TestFlight feedback as the contact route unless a support email is provided.
- Confirm Apple enrollment, agreements, name/bundle-ID availability, paid-team signing and the App Store Connect age/category questionnaires.
- No legal agreements, privacy answers or submissions have been accepted or sent by this preparation.

References: [App Privacy Details](https://developer.apple.com/app-store/app-privacy-details/), [Required reason APIs](https://developer.apple.com/documentation/technotes/tn3183-adding-required-reason-api-entries-to-your-privacy-manifest), [Beta test information](https://developer.apple.com/help/app-store-connect/test-a-beta-version/provide-test-information/), [Export compliance](https://developer.apple.com/help/app-store-connect/manage-app-information/overview-of-export-compliance/).
