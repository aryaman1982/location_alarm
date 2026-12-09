import SwiftUI
import UserNotifications

final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ app: UIApplication,
                     didFinishLaunchingWithOptions opts: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        // Touching the service at launch lets iOS deliver geofence events after a background wake-up.
        Task { @MainActor in
            LocationService.shared.sync(AlarmStore.shared.alarms)
        }
        return true
    }
    func userNotificationCenter(_ c: UNUserNotificationCenter, willPresent n: UNNotification) async
        -> UNNotificationPresentationOptions { [] }   // in-app ringing screen handles foreground
    // Tapping the alarm notification stops the ringing (and the queued repeats).
    func userNotificationCenter(_ c: UNUserNotificationCenter, didReceive r: UNNotificationResponse) async {
        await MainActor.run { LocationService.shared.stopRinging() }
    }
}

@main
struct LocationAlarmApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) var delegate
    @StateObject private var store = AlarmStore.shared
    @StateObject private var location = LocationService.shared

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(store)
                .environmentObject(location)
                .fullScreenCover(item: $location.ringingAlarm) { alarm in
                    RingingView(alarm: alarm)
                }
        }
    }
}
