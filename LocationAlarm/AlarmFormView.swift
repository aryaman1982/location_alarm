import SwiftUI
import MapKit

/// Used for both "New Alarm" (editing == nil) and "Edit Alarm".
struct AlarmFormView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var store: AlarmStore

    let editing: LocationAlarm?

    @State private var name: String
    @State private var query = ""
    @State private var coordinate: CLLocationCoordinate2D?
    @State private var radius: Double
    @State private var arrival: Bool
    @State private var repeats: Bool
    @State private var camera: MapCameraPosition
    @State private var visibleRegion: MKCoordinateRegion?
    @State private var results: [MKMapItem] = []
    @State private var message: String?
    @State private var confirmDelete = false

    init(editing: LocationAlarm? = nil) {
        self.editing = editing
        _name = State(initialValue: editing?.name ?? "")
        _coordinate = State(initialValue: editing?.coordinate)
        _radius = State(initialValue: editing?.radius ?? 300)
        _arrival = State(initialValue: editing?.triggerOnArrival ?? true)
        _repeats = State(initialValue: editing?.repeatsEveryTime ?? false)
        if let e = editing {
            _camera = State(initialValue: .region(MKCoordinateRegion(
                center: e.coordinate, latitudinalMeters: 2000, longitudinalMeters: 2000)))
        } else {
            _camera = State(initialValue: .userLocation(fallback: .automatic))
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Name") {
                    TextField("e.g. Wake me at the station", text: $name)
                        .textInputAutocapitalization(.words)
                }

                Section("Place") {
                    HStack {
                        TextField("Search a place or address", text: $query)
                            .submitLabel(.search).onSubmit(search)
                        Button("Search", action: search).buttonStyle(.borderless)
                    }
                    if let message {
                        Text(message).font(.footnote).foregroundStyle(.secondary)
                    }
                    ForEach(results, id: \.self) { item in
                        Button { pick(item) } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.name ?? "Place")
                                Text(item.placemark.title ?? "")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                        }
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
                        .mapControls { MapUserLocationButton(); MapCompass() }
                        .onMapCameraChange(frequency: .onEnd) { visibleRegion = $0.region }
                        .frame(height: 320)
                        .onTapGesture { point in
                            if let c = proxy.convert(point, from: .local) { coordinate = c; results = [] }
                        }
                    }
                    .listRowInsets(EdgeInsets())
                    Text(coordinate == nil ? "Search above, or tap the map to drop a pin."
                                           : "Pin set. Tap the map to move it.")
                        .font(.footnote).foregroundStyle(.secondary)
                }

                Section {
                    Button { openGoogleMaps() } label: { Label("Open in Google Maps", systemImage: "map") }
                    PasteButton(payloadType: String.self) { items in
                        if let t = items.first { usePasted(t) }
                    }
                } header: {
                    Text("Use Google Maps")
                } footer: {
                    Text("Find the place in Google Maps, then copy its link (Share → Copy link) or its coordinates (long-press the map to drop a pin, tap the numbers) and tap Paste.")
                }

                Section("Ring when I…") {
                    Picker("", selection: $arrival) {
                        Text("Arrive").tag(true)
                        Text("Leave").tag(false)
                    }.pickerStyle(.segmented)
                }

                Section {
                    Slider(value: $radius, in: 100...2000, step: 50)
                } header: {
                    Text("Distance: \(formatDistance(radius))")
                } footer: {
                    Text("Bigger = rings earlier. iOS needs at least ~100 m to be reliable.")
                }

                Section {
                    Toggle("Repeat every time", isOn: $repeats)
                } footer: {
                    Text(repeats ? "Rings every time you \(arrival ? "arrive" : "leave"), until you switch it off or delete it."
                                 : "Rings once, then switches itself off.")
                }

                if let editing {
                    Section {
                        Button("Delete alarm", role: .destructive) { confirmDelete = true }
                            .confirmationDialog("Delete “\(editing.name)”?", isPresented: $confirmDelete,
                                                titleVisibility: .visible) {
                                Button("Delete alarm", role: .destructive) {
                                    store.alarms.removeAll { $0.id == editing.id }
                                    dismiss()
                                }
                                Button("Keep alarm", role: .cancel) {}
                            } message: { Text("This can't be undone.") }
                    }
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle(editing == nil ? "New Alarm" : "Edit Alarm")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save).disabled(coordinate == nil)
                }
            }
        }
    }

    // MARK: Save
    private func save() {
        guard let c = coordinate else { return }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let finalName = trimmed.isEmpty ? "Location alarm" : trimmed
        if var a = editing, let i = store.alarms.firstIndex(where: { $0.id == a.id }) {
            a.name = finalName
            a.latitude = c.latitude; a.longitude = c.longitude
            a.radius = radius; a.triggerOnArrival = arrival
            a.repeats = repeats
            a.isEnabled = true            // saving an edit re-arms the alarm
            store.alarms[i] = a
        } else {
            store.alarms.append(LocationAlarm(
                name: finalName, latitude: c.latitude, longitude: c.longitude,
                radius: radius, triggerOnArrival: arrival, repeats: repeats))
        }
        dismiss()
    }

    // MARK: Search (Apple Maps data, biased to the area you're looking at)
    private func search() {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return }
        let req = MKLocalSearch.Request()
        req.naturalLanguageQuery = q
        if let r = visibleRegion { req.region = r }
        message = "Searching…"
        MKLocalSearch(request: req).start { resp, _ in
            let items = Array((resp?.mapItems ?? []).prefix(5))
            results = items
            guard let first = items.first else { message = "No places found. Try another search."; return }
            message = items.count > 1 ? "Showing the first match. Other matches:" : nil
            pick(first)
            if items.count == 1 { results = [] }
        }
    }

    private func pick(_ item: MKMapItem) {
        let c = item.placemark.coordinate
        coordinate = c
        if name.isEmpty { name = item.name ?? "" }
        camera = .region(MKCoordinateRegion(center: c, latitudinalMeters: 2000, longitudinalMeters: 2000))
    }

    // MARK: Google Maps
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
            message = "Paste a Google Maps link or coordinates like 28.5787, 77.3271."; return
        }
        message = "Reading link…"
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
        message = "Couldn't find a location in that link."
    }

    private func apply(_ c: CLLocationCoordinate2D, from text: String) {
        coordinate = c
        results = []
        message = "Pin set from Google Maps. Check it looks right on the map."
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
}
