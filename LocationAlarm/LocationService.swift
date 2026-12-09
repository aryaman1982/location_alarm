import Foundation
import CoreLocation
import UserNotifications

/// Watches your saved places in the background and fires the alarm.
@MainActor
final class LocationService: NSObject, ObservableObject, CLLocationManagerDelegate {
    static let shared = LocationService()

    @Published var authStatus: CLAuthorizationStatus = .notDetermined
    @Published var ringingAlarm: LocationAlarm?
    @Published var lastLocation: CLLocation?

    private let manager = CLLocationManager()

    override private init() {
        super.init()
        manager.delegate = self
        authStatus = manager.authorizationStatus
    }

    // MARK: Permissions
    func requestPermissions() {
        if manager.authorizationStatus == .notDetermined {
            manager.requestWhenInUseAuthorization()
        } else if manager.authorizationStatus == .authorizedWhenInUse {
            manager.requestAlwaysAuthorization()
        }
        UNUserNotificationCenter.current().requestAuthorization(
            options: [.alert, .sound, .badge, .timeSensitive]) { _, _ in }
    }

    func requestCurrentLocation() { manager.requestLocation() }

    // MARK: Geofences (iOS allows max 20 per app)
    func sync(_ alarms: [LocationAlarm]) {
        for r in manager.monitoredRegions { manager.stopMonitoring(for: r) }
        for alarm in alarms.filter(\.isEnabled).prefix(20) {
            let region = CLCircularRegion(center: alarm.coordinate,
                                          radius: min(max(alarm.radius, 100), manager.maximumRegionMonitoringDistance),
                                          identifier: alarm.id.uuidString)
            region.notifyOnEntry = alarm.triggerOnArrival
            region.notifyOnExit = !alarm.triggerOnArrival
            manager.startMonitoring(for: region)
        }
    }

    // MARK: Delegate
    nonisolated func locationManagerDidChangeAuthorization(_ m: CLLocationManager) {
        let status = m.authorizationStatus
        Task { @MainActor in
            self.authStatus = status
            if status == .authorizedWhenInUse { m.requestAlwaysAuthorization() }
        }
    }

    nonisolated func locationManager(_ m: CLLocationManager, didUpdateLocations locs: [CLLocation]) {
        Task { @MainActor in self.lastLocation = locs.last }
    }
    nonisolated func locationManager(_ m: CLLocationManager, didFailWithError error: Error) {}

    nonisolated func locationManager(_ m: CLLocationManager, didEnterRegion region: CLRegion) {
        let id = region.identifier
        Task { @MainActor in self.fire(regionID: id, arriving: true) }
    }
    nonisolated func locationManager(_ m: CLLocationManager, didExitRegion region: CLRegion) {
        let id = region.identifier
        Task { @MainActor in self.fire(regionID: id, arriving: false) }
    }

    // MARK: Ringing
    private func fire(regionID: String, arriving: Bool) {
        guard let alarm = AlarmStore.load().first(where: { $0.id.uuidString == regionID && $0.isEnabled }),
              alarm.triggerOnArrival == arriving else { return }
        ringingAlarm = alarm
        AlarmRinger.shared.start()
        scheduleRepeatingNotifications(for: alarm)
        if !alarm.repeatsEveryTime { AlarmStore.shared.disable(id: alarm.id) }   // one-shot unless set to repeat
    }

    /// Notification sounds are short, so queue a burst of them to feel like an alarm
    /// when the app is in the background.
    private func scheduleRepeatingNotifications(for alarm: LocationAlarm) {
        let center = UNUserNotificationCenter.current()
        for i in 0..<20 {
            let c = UNMutableNotificationContent()
            c.title = "⏰ \(alarm.name)"
            c.body = alarm.triggerOnArrival ? "You've arrived. Tap to stop the alarm."
                                            : "You've left. Tap to stop the alarm."
            c.sound = .default
            c.interruptionLevel = .timeSensitive
            c.threadIdentifier = "alarm-\(alarm.id)"
            let t = UNTimeIntervalNotificationTrigger(timeInterval: Double(i) * 6 + 1, repeats: false)
            center.add(UNNotificationRequest(identifier: "ring-\(alarm.id)-\(i)", content: c, trigger: t))
        }
    }

    func stopRinging() {
        AlarmRinger.shared.stop()
        let center = UNUserNotificationCenter.current()
        center.removeAllPendingNotificationRequests()
        center.removeAllDeliveredNotifications()
        ringingAlarm = nil
    }
}
