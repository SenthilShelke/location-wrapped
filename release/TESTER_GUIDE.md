# Location Recap beta tester guide

Install TestFlight from Apple’s App Store, open the developer’s invitation and install Location Recap. Enable automatic updates in TestFlight if you want new beta builds installed automatically.

## First use

Open Capture, tap Enable capture / request Always, and allow While Using. Use the control again to request Always. If iOS defers that prompt, use Open app Settings and select Location > Always. Enable Precise Location. Capture requested should read Enabled. You can instead explore Sample day and Travel replay in Recap without location access.

Return to your Home Screen and use the phone normally. The app does not need a connected Mac. Avoid force-quitting it during the trial. An empty visit list initially is expected; Apple detects stops and can deliver them later, sometimes after departure. A short errand may not appear.

## Understanding the screens

- Recap shows a selected day/week/month/year. Visits and geography are separate time views, not numbers to add together.
- Visits lists arrivals/departures. Latest detected stop can include an ongoing estimate until Apple supplies departure. New unnamed visits can be named or assigned to an existing saved place.
- Matching radius helps assign detected visits to a saved place; it does not create an arrival/departure when you cross the circle. Assigned visits use Save changes; unassigned visits use Save and assign.
- Map shares Recap’s period and travel setting. Tap a group for its places, choose a member, or use the crosshair to restore the overview.
- Include travel time changes the visit-time denominator and shows inferred travel between stops. It is not a route recording or verified transport mode.
- Geography includes sampled readings and monitored-area estimates so stationary time can continue. Delays, poor accuracy and capture interruptions can leave genuine gaps.

## Help and privacy

Capture > About > Privacy policy explains local storage, Apple lookups and deletion. Disable capture or revoke location permission to stop future recording. Delete App removes its local data; Offload App keeps it. iOS backups are managed separately.

Report issues through TestFlight feedback with the iOS version, approximate event times, permission state and reproduction steps. Review screenshots for private location information before sending. Compare battery use over a normal day and an overnight period. Each TestFlight build expires after 90 days, so keep the beta updated.
