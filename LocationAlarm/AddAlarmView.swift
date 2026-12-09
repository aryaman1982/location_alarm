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
    @State private var pasteMessage: String?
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
                    PasteButton(payloadType: String.self) { items in
                        if let t = items.first { usePasted(t) }
                    }
                    Text(pasteMessage ?? "In Google Maps: pick a place, tap Share, Copy link, then come back and tap Paste.")
                        .font(.footnote).foregroundStyle(.secondary)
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

    // Reads a pin from a copied Google Maps link (short or long) or plain "lat,lng" text.
    private func usePasted(_ raw: String) {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if let c = Self.coordinate(in: text) { apply(c, from: text); return }
        guard let url = URL(string: text), url.host?.contains("google") == true || url.host?.contains("goo.gl") == true else {
            pasteMessage = "Paste a Google Maps link or coordinates like 28.5787, 77.3271."; return
        }
        pasteMessage = "Reading link..."
        Task { @MainActor in
            // short links redirect to the long URL, which holds the coordinates
            let final = (try? await URLSession.shared.data(from: url))?.1.url?.absoluteString ?? ""
            if let c = Self.coordinate(in: final) { apply(c, from: final) }
            else { await geocode(link: final) }
        }
    }

    // Short links often carry only an address (?q=...), so look that up instead.
    private func geocode(link: String) async {
        let q = (URLComponents(string: link)?.queryItems?.first { $0.name == "q" }?.value ?? "")
            .replacingOccurrences(of: "+", with: " ")
        // drop a leading Plus Code like "H8HG CV3 " which the geocoder can't read
        let noPlus = q.replacingOccurrences(of: #"^[A-Z0-9]{4,8} [A-Z0-9]{2,3} "#, with: "", options: .regularExpression)
        for t in [q, noPlus] where !t.isEmpty {
            if let c = try? await CLGeocoder().geocodeAddressString(t).first?.location?.coordinate {
                if name.isEmpty { name = noPlus.components(separatedBy: ",").first ?? "" }
                apply(c, from: link)
                return
            }
        }
        pasteMessage = "Couldn't find a location in that link."
    }

    private func apply(_ c: CLLocationCoordinate2D, from text: String) {
        coordinate = c
        pasteMessage = "Pin set from Google Maps."
        if name.isEmpty, let m = Self.match(#"/place/([^/@?]+)"#, in: text).first {
            name = m.replacingOccurrences(of: "+", with: " ").removingPercentEncoding ?? m
        }
        camera = .region(MKCoordinateRegion(center: c, latitudinalMeters: 2000, longitudinalMeters: 2000))
    }

    private static func match(_ pattern: String, in text: String) -> [String] {
        guard let re = try? NSRegularExpression(pattern: pattern),
              let m = re.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) else { return [] }
        return (1..<m.numberOfRanges).compactMap { Range(m.range(at: $0), in: text).map { String(text[$0]) } }
    }

    // Tries the place pin (!3d!4d) first, then viewport (@), then q/ll/query params, then bare "lat,lng".
    private static func coordinate(in text: String) -> CLLocationCoordinate2D? {
        let n = #"(-?\d+\.\d+)"#
        for p in [#"!3d\#(n)!4d\#(n)"#, #"@\#(n),\#(n)"#, #"[?&](?:q|ll|query|destination)=\#(n)(?:,|%2C)\#(n)"#, #"^[\s(\[]*\#(n)\s*[,;\s]\s*\#(n)[\s)\]]*$"#] {
            let g = match(p, in: text)
            if g.count == 2, let la = Double(g[0]), let lo = Double(g[1]), abs(la) <= 90, abs(lo) <= 180 {
                return CLLocationCoordinate2D(latitude: la, longitude: lo)
            }
        }
        return nil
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
