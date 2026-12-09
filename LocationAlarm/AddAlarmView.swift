import SwiftUI
import MapKit

struct AddAlarmView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var store: AlarmStore

    @State private var name = ""
    @State private var query = ""
    @State private var coordinate: CLLocationCoordinate2D?
    @State private var radius: Double = 300
    @State private var arrival = true
    @State private var camera: MapCameraPosition = .userLocation(fallback: .automatic)

    var body: some View {
        NavigationStack {
            Form {
                Section("Name") { TextField("e.g. Wake me at the station", text: $name) }

                Section("Place") {
                    HStack {
                        TextField("Search a place or address", text: $query)
                            .submitLabel(.search).onSubmit(search)
                        Button("Search", action: search)
                    }
                    MapReader { proxy in
                        Map(position: $camera) {
                            UserAnnotation()
                            if let c = coordinate {
                                Marker(name.isEmpty ? "Alarm" : name, coordinate: c)
                                MapCircle(center: c, radius: radius)
                                    .foregroundStyle(.blue.opacity(0.2))
                                    .stroke(.blue, lineWidth: 2)
                            }
                        }
                        .mapControls { MapUserLocationButton() }
                        .frame(height: 300)
                        .onTapGesture { point in
                            if let c = proxy.convert(point, from: .local) { coordinate = c }
                        }
                    }
                    .listRowInsets(EdgeInsets())
                    Button {
                        openGoogleMaps()
                    } label: { Label("Open in Google Maps", systemImage: "map") }
                    Text(coordinate == nil ? "Tap the map to drop a pin." : "Pin set. Tap again to move it.")
                        .font(.footnote).foregroundStyle(.secondary)
                }

                Section("Ring when I…") {
                    Picker("", selection: $arrival) {
                        Text("Arrive").tag(true)
                        Text("Leave").tag(false)
                    }.pickerStyle(.segmented)
                }

                Section("Distance: \(Int(radius)) m") {
                    Slider(value: $radius, in: 100...2000, step: 50)
                    Text("Bigger = rings earlier. iOS needs at least ~100 m to be reliable.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            .navigationTitle("New Alarm")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        guard let c = coordinate else { return }
                        store.alarms.append(LocationAlarm(
                            name: name.isEmpty ? "Location alarm" : name,
                            latitude: c.latitude, longitude: c.longitude,
                            radius: radius, triggerOnArrival: arrival))
                        dismiss()
                    }.disabled(coordinate == nil)
                }
            }
        }
    }

    // Opens the pin (or the search text if no pin yet) in the Google Maps app, else google.com/maps.
    private func openGoogleMaps() {
        let q = coordinate.map { "\($0.latitude),\($0.longitude)" }
            ?? query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
        let web = URL(string: "https://www.google.com/maps/search/?api=1&query=\(q)")!
        UIApplication.shared.open(URL(string: "comgooglemaps://?q=\(q)")!) { ok in
            if !ok { UIApplication.shared.open(web) }
        }
    }

    private func search() {
        let req = MKLocalSearch.Request()
        req.naturalLanguageQuery = query
        MKLocalSearch(request: req).start { resp, _ in
            guard let item = resp?.mapItems.first else { return }
            coordinate = item.placemark.coordinate
            if name.isEmpty { name = item.name ?? "" }
            camera = .region(MKCoordinateRegion(center: item.placemark.coordinate,
                                                latitudinalMeters: 2000, longitudinalMeters: 2000))
        }
    }
}
