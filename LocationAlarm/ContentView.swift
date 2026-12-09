import SwiftUI
import CoreLocation
import UserNotifications

struct ContentView: View {
    @EnvironmentObject var store: AlarmStore
    @EnvironmentObject var location: LocationService
    @State private var showAdd = false
    @State private var editing: LocationAlarm?
    @State private var notificationsOff = false

    private var activeCount: Int { store.alarms.filter(\.isEnabled).count }

    var body: some View {
        NavigationStack {
            List {
                if location.authStatus != .authorizedAlways || notificationsOff { permissionSection }

                Section {
                    ForEach($store.alarms) { $alarm in
                        row($alarm)
                            .swipeActions {
                                Button(role: .destructive) { store.alarms.removeAll { $0.id == alarm.id } } label: {
                                    Label("Delete", systemImage: "trash")
                                }
                            }
                            .contextMenu {
                                Button { editing = alarm } label: { Label("Edit", systemImage: "pencil") }
                                Button(role: .destructive) { store.alarms.removeAll { $0.id == alarm.id } } label: {
                                    Label("Delete", systemImage: "trash")
                                }
                            }
                    }
                    .onDelete { store.alarms.remove(atOffsets: $0) }
                } footer: {
                    if !store.alarms.isEmpty {
                        Text(activeCount > 20
                             ? "iOS only watches 20 places at once, so only the first 20 switched-on alarms will ring. Switch some off."
                             : "Tap an alarm to edit it. Alarms switch off after ringing unless set to repeat.")
                    }
                }

                if !store.alarms.isEmpty {
                    Section {
                        Button {
                            location.ringingAlarm = LocationAlarm(name: "Test alarm", latitude: 0, longitude: 0,
                                                                  radius: 100, triggerOnArrival: true)
                            AlarmRinger.shared.start()
                        } label: { Label("Test the alarm sound", systemImage: "speaker.wave.3") }
                    } footer: {
                        Text("Plays the alarm now so you know it's loud enough. Works even with the silent switch on.")
                    }
                }
            }
            .overlay {
                if store.alarms.isEmpty {
                    ContentUnavailableView {
                        Label("No alarms yet", systemImage: "mappin.and.ellipse")
                    } description: {
                        Text("Pick a place and we'll wake you when you get there, even if the app is closed.")
                    } actions: {
                        Button("Add your first alarm") { showAdd = true }.buttonStyle(.borderedProminent)
                    }
                }
            }
            .navigationTitle("Location Alarms")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    if !store.alarms.isEmpty { EditButton() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showAdd = true } label: { Image(systemName: "plus") }
                        .accessibilityLabel("Add alarm")
                }
            }
            .sheet(isPresented: $showAdd) { AlarmFormView() }
            .sheet(item: $editing) { AlarmFormView(editing: $0) }
            .onAppear { location.requestPermissions(); location.requestCurrentLocation(); refreshNotificationState() }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.willEnterForegroundNotification)) { _ in
                refreshNotificationState()
            }
            .onChange(of: location.authStatus) { _, _ in location.requestCurrentLocation() }
        }
    }

    // MARK: Pieces
    private var permissionSection: some View {
        Section {
            let denied = location.authStatus == .denied || location.authStatus == .restricted
            if notificationsOff {
                Label("Notifications are off, so alarms can't ring when the app is closed. Turn them on in Settings.",
                      systemImage: "bell.slash.fill").foregroundStyle(.orange)
            }
            if location.authStatus != .authorizedAlways { Label(denied ? "Location is off, so alarms can't ring. Turn it on in Settings."
                         : "Set location to “Always” so alarms ring when the app is closed.",
                  systemImage: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange) }
            if location.authStatus == .notDetermined || location.authStatus == .authorizedWhenInUse {
                Button("Allow location") { location.requestPermissions() }
            }
            Button("Open Settings") {
                UIApplication.shared.open(URL(string: UIApplication.openSettingsURLString)!)
            }
        }
    }

    private func refreshNotificationState() {
        UNUserNotificationCenter.current().getNotificationSettings { st in
            DispatchQueue.main.async { notificationsOff = st.authorizationStatus == .denied }
        }
    }

    private func row(_ alarm: Binding<LocationAlarm>) -> some View {
        let a = alarm.wrappedValue
        return HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(a.name).font(.headline)
                Text(subtitle(a)).font(.subheadline).foregroundStyle(.secondary)
                if let away = awayText(a) {
                    Text(away).font(.caption).foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .onTapGesture { editing = a }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isButton)
            .accessibilityHint("Edits this alarm")
            Toggle("\(a.name) alarm", isOn: alarm.isEnabled).labelsHidden()
        }
        .padding(.vertical, 4)
        .opacity(a.isEnabled ? 1 : 0.55)
    }

    private func subtitle(_ a: LocationAlarm) -> String {
        var s = "\(a.triggerOnArrival ? "When I arrive" : "When I leave") · within \(formatDistance(a.radius))"
        if a.repeatsEveryTime { s += " · Repeats" }
        if !a.isEnabled { s += " · Off" }
        return s
    }

    private func awayText(_ a: LocationAlarm) -> String? {
        guard let here = location.lastLocation else { return nil }
        let d = here.distance(from: CLLocation(latitude: a.latitude, longitude: a.longitude))
        return "\(formatDistance(d)) from you"
    }
}
