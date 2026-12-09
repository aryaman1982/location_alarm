import SwiftUI
import CoreLocation

struct ContentView: View {
    @EnvironmentObject var store: AlarmStore
    @EnvironmentObject var location: LocationService
    @State private var showAdd = false

    var body: some View {
        NavigationStack {
            List {
                if location.authStatus != .authorizedAlways {
                    Section {
                        Label("Set location access to “Always” so alarms work when the app is closed.",
                              systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.orange)
                        Button("Grant access") { location.requestPermissions() }
                        Button("Open Settings") {
                            UIApplication.shared.open(URL(string: UIApplication.openSettingsURLString)!)
                        }
                    }
                }
                Section {
                    ForEach($store.alarms) { $alarm in
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(alarm.name).font(.headline)
                                Text("\(alarm.triggerOnArrival ? "On arrival" : "On leaving") · \(Int(alarm.radius)) m")
                                    .font(.subheadline).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Toggle("", isOn: $alarm.isEnabled).labelsHidden()
                        }
                        .swipeActions {
                            Button(role: .destructive) { store.alarms.removeAll { $0.id == alarm.id } } label: {
                                Label("Delete", systemImage: "trash")
                            }
                        }
                        .contextMenu {
                            Button(role: .destructive) { store.alarms.removeAll { $0.id == alarm.id } } label: {
                                Label("Delete", systemImage: "trash")
                            }
                        }
                    }
                    .onDelete { store.alarms.remove(atOffsets: $0) }
                } footer: {
                    Text("iOS allows up to 20 active location alarms. An alarm switches itself off after it rings.")
                }
            }
            .overlay {
                if store.alarms.isEmpty {
                    ContentUnavailableView("No alarms yet", systemImage: "alarm",
                                           description: Text("Tap + to ring an alarm at a place."))
                }
            }
            .navigationTitle("Location Alarms")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { EditButton() }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showAdd = true } label: { Image(systemName: "plus") }
                }
            }
            .sheet(isPresented: $showAdd) { AddAlarmView() }
            .onAppear { location.requestPermissions() }
        }
    }
}
