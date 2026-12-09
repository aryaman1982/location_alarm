# Location Alarm (iPhone)

Rings an alarm when you arrive at (or leave) a place you pick on a map.

## Run it
Option A (XcodeGen): `brew install xcodegen && xcodegen && open LocationAlarm.xcodeproj`
Option B (manual): Xcode > New > iOS App (SwiftUI, name LocationAlarm), delete the template
Swift files, drag in everything from the LocationAlarm folder, then in the target's Info tab add:
- NSLocationWhenInUseUsageDescription
- NSLocationAlwaysAndWhenInUseUsageDescription
- Background Modes: Audio

Set your Team under Signing & Capabilities, pick your iPhone, press Run.
Allow location, then choose "Always" when iOS asks (or in Settings > LocationAlarm > Location).
Test with Xcode: Debug > Simulate Location, or the simulator's Features > Location.
