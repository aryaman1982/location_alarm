import Foundation
import CoreLocation

struct LocationAlarm: Identifiable, Codable, Equatable {
    var id = UUID()
    var name: String
    var latitude: Double
    var longitude: Double
    var radius: Double            // metres
    var triggerOnArrival: Bool    // true = ring on arrival, false = ring on leaving
    var isEnabled: Bool = true
    var repeats: Bool?            // optional so alarms saved by older versions still load
    var repeatsEveryTime: Bool { repeats ?? false }

    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }
}

@MainActor
final class AlarmStore: ObservableObject {
    static let shared = AlarmStore()
    private static let key = "alarms.v1"

    @Published var alarms: [LocationAlarm] = [] {
        didSet { save(); LocationService.shared.sync(alarms) }
    }

    private init() { alarms = Self.load() }

    nonisolated static func load() -> [LocationAlarm] {
        guard let data = UserDefaults.standard.data(forKey: key),
              let list = try? JSONDecoder().decode([LocationAlarm].self, from: data) else { return [] }
        return list
    }

    private func save() {
        if let data = try? JSONEncoder().encode(alarms) {
            UserDefaults.standard.set(data, forKey: Self.key)
        }
    }

    func disable(id: UUID) {
        if let i = alarms.firstIndex(where: { $0.id == id }) { alarms[i].isEnabled = false }
    }
}

func formatDistance(_ metres: Double) -> String {
    metres >= 1000 ? String(format: "%.1f km", metres / 1000) : "\(Int(metres)) m"
}
