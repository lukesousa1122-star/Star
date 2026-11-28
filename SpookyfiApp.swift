import SwiftUI
import MapKit
import CoreLocation

struct WorldPreset: Identifiable {
    let id = UUID()
    let name: String
    let coordinate: CLLocationCoordinate2D
}

final class LocationPermissionManager: NSObject, ObservableObject, CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    @Published var authorizationStatus: CLAuthorizationStatus
    @Published var deviceCoordinate: CLLocationCoordinate2D?

    override init() {
        self.authorizationStatus = manager.authorizationStatus
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBest
    }

    func requestPermission() {
        manager.requestWhenInUseAuthorization()
        manager.startUpdatingLocation()
    }

    func refreshLocation() {
        if authorizationStatus == .notDetermined {
            manager.requestWhenInUseAuthorization()
        } else {
            manager.requestLocation()
            manager.startUpdatingLocation()
        }
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        authorizationStatus = manager.authorizationStatus
        if authorizationStatus == .authorizedWhenInUse || authorizationStatus == .authorizedAlways {
            manager.startUpdatingLocation()
        }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        if let loc = locations.last {
            deviceCoordinate = loc.coordinate
        }
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
    }
}

@main
struct SpookyfiApp: App {
    var body: some Scene {
        WindowGroup {
            SpookyfiMapView()
                .preferredColorScheme(.dark)
        }
    }
}

struct SpookyfiMapView: View {
    @StateObject private var locManager = LocationPermissionManager()

    @State private var currentCoord = CLLocationCoordinate2D(latitude: 25.2048, longitude: 55.2708)
    @State private var targetCoord = CLLocationCoordinate2D(latitude: 25.2048, longitude: 55.2708)
    @State private var cameraPosition: MapCameraPosition = .region(
        MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: 25.2048, longitude: 55.2708),
            span: MKCoordinateSpan(latitudeDelta: 80, longitudeDelta: 120)
        )
    )

    @State private var searchText = ""
    @State private var isLive = false
    @State private var showJoystick = false
    @State private var elapsedSeconds = 0
    @State private var routeTimer: Timer?
    @State private var clockTimer: Timer?

    private let presets: [WorldPreset] = [
        WorldPreset(name: "Dubai", coordinate: CLLocationCoordinate2D(latitude: 25.2048, longitude: 55.2708)),
        WorldPreset(name: "North Atlantic", coordinate: CLLocationCoordinate2D(latitude: 31.23526, longitude: -41.00243)),
        WorldPreset(name: "Tokyo", coordinate: CLLocationCoordinate2D(latitude: 35.6762, longitude: 139.6503)),
        WorldPreset(name: "London", coordinate: CLLocationCoordinate2D(latitude: 51.5072, longitude: -0.1276)),
        WorldPreset(name: "New York", coordinate: CLLocationCoordinate2D(latitude: 40.7128, longitude: -74.0060)),
        WorldPreset(name: "Dortmund", coordinate: CLLocationCoordinate2D(latitude: 51.5136, longitude: 7.4653))
    ]

    var body: some View {
        ZStack {
            Map(position: $cameraPosition) {
                Annotation("Spookyfi", coordinate: currentCoord) {
                    GhostAvatarView(size: 44)
                }
                if let gps = locManager.deviceCoordinate {
                    Annotation("My GPS", coordinate: gps) {
                        Circle()
                            .fill(Color.cyan)
                            .frame(width: 14, height: 14)
                            .overlay(Circle().stroke(Color.white, lineWidth: 2))
                    }
                }
            }
            .mapStyle(.imagery(elevation: .realistic))
            .ignoresSafeArea()
            .onAppear {
                locManager.requestPermission()
            }

            VStack(spacing: 12) {
                HStack(spacing: 10) {
                    GhostAvatarView(size: 38)
                    TextField("Search place or lat, lon", text: $searchText)
                        .textFieldStyle(.plain)
                        .foregroundColor(.white)
                        .onSubmit { jumpToQuery() }
                    Button("Go") { jumpToQuery() }
                        .buttonStyle(.borderedProminent)
                        .tint(.red)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(.black.opacity(0.85))
                .clipShape(RoundedRectangle(cornerRadius: 16))
                .overlay(RoundedRectangle(cornerRadius: 16).stroke(Color.red.opacity(0.6), lineWidth: 1))

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        Button("My GPS") {
                            locManager.refreshLocation()
                            if let gps = locManager.deviceCoordinate {
                                targetCoord = gps
                                moveHere(zoomSpan: 0.05)
                            }
                        }
                        .font(.caption.bold())
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(Color.red.opacity(0.25))
                        .foregroundColor(.white)
                        .clipShape(Capsule())
                        .overlay(Capsule().stroke(Color.red, lineWidth: 1))

                        ForEach(presets) { preset in
                            Button(preset.name) {
                                targetCoord = preset.coordinate
                                moveHere(zoomSpan: 1.5)
                            }
                            .font(.caption.bold())
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(.black.opacity(0.85))
                            .foregroundColor(.white)
                            .clipShape(Capsule())
                            .overlay(Capsule().stroke(Color.red.opacity(0.5), lineWidth: 1))
                        }
                    }
                }

                Spacer()

                if showJoystick {
                    VStack(spacing: 6) {
                        Button("▲") { nudge(dLat: 0.002, dLon: 0) }
                        HStack(spacing: 6) {
                            Button("◀") { nudge(dLat: 0, dLon: -0.002) }
                            Button("●") { moveHere(zoomSpan: 0.05) }
                            Button("▶") { nudge(dLat: 0, dLon: 0.002) }
                        }
                        Button("▼") { nudge(dLat: -0.002, dLon: 0) }
                    }
                    .font(.title3.bold())
                    .padding(12)
                    .background(.black.opacity(0.9))
                    .clipShape(RoundedRectangle(cornerRadius: 16))
                    .overlay(RoundedRectangle(cornerRadius: 16).stroke(Color.red, lineWidth: 1))
                }

                VStack(spacing: 10) {
                    HStack {
                        Text(isLive ? "● LIVE" : "● STANDBY")
                            .foregroundColor(isLive ? .green : .red)
                            .font(.caption.bold())
                        Text(formattedTimer())
                            .font(.caption.monospacedDigit())
                            .foregroundColor(.gray)
                        Spacer()
                        Text(String(format: "%.5f, %.5f", currentCoord.latitude, currentCoord.longitude))
                            .font(.caption.monospacedDigit())
                            .foregroundColor(.white)
                    }

                    HStack(spacing: 10) {
                        Button("Move here") { moveHere(zoomSpan: 0.05) }
                            .buttonStyle(.borderedProminent)
                            .tint(.red)
                            .frame(maxWidth: .infinity)
                        Button("Stop") { stopAll() }
                            .buttonStyle(.bordered)
                            .tint(.red)
                    }

                    HStack(spacing: 8) {
                        Button("Joystick") { showJoystick.toggle() }
                        Button("Route") { startRoute() }
                        Button("Schedule 3s") {
                            DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
                                moveHere(zoomSpan: 0.05)
                            }
                        }
                    }
                    .font(.caption.bold())
                    .buttonStyle(.bordered)
                    .tint(.white)
                }
                .padding(14)
                .background(.black.opacity(0.92))
                .clipShape(RoundedRectangle(cornerRadius: 22))
                .overlay(RoundedRectangle(cornerRadius: 22).stroke(Color.red.opacity(0.75), lineWidth: 1))
            }
            .padding()
        }
    }

    private func startSessionClock() {
        isLive = true
        clockTimer?.invalidate()
        clockTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { _ in
            elapsedSeconds += 1
        }
    }

    private func moveHere(zoomSpan: CLLocationDegrees) {
        currentCoord = targetCoord
        cameraPosition = .region(
            MKCoordinateRegion(
                center: currentCoord,
                span: MKCoordinateSpan(latitudeDelta: zoomSpan, longitudeDelta: zoomSpan)
            )
        )
        startSessionClock()
    }

    private func nudge(dLat: Double, dLon: Double) {
        currentCoord = CLLocationCoordinate2D(
            latitude: max(-85, min(85, currentCoord.latitude + dLat)),
            longitude: ((currentCoord.longitude + dLon + 180).truncatingRemainder(dividingBy: 360)) - 180
        )
        targetCoord = currentCoord
        cameraPosition = .region(
            MKCoordinateRegion(
                center: currentCoord,
                span: MKCoordinateSpan(latitudeDelta: 0.05, longitudeDelta: 0.05)
            )
        )
        startSessionClock()
    }

    private func startRoute() {
        routeTimer?.invalidate()
        startSessionClock()
        var step = 0.0
        routeTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { _ in
            step += 0.35
            nudge(dLat: cos(step) * 0.0012, dLon: sin(step) * 0.0012)
        }
    }

    private func stopAll() {
        isLive = false
        elapsedSeconds = 0
        routeTimer?.invalidate()
        clockTimer?.invalidate()
    }

    private func jumpToQuery() {
        let parts = searchText.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
        if parts.count == 2, let lat = Double(parts[0]), let lon = Double(parts[1]) {
            targetCoord = CLLocationCoordinate2D(latitude: lat, longitude: lon)
            moveHere(zoomSpan: 1.0)
            return
        }

        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = searchText
        MKLocalSearch(request: request).start { response, _ in
            if let item = response?.mapItems.first {
                targetCoord = item.placemark.coordinate
                moveHere(zoomSpan: 0.25)
            }
        }
    }

    private func formattedTimer() -> String {
        let h = elapsedSeconds / 3600
        let m = (elapsedSeconds % 3600) / 60
        let s = elapsedSeconds % 60
        return String(format: "%02d:%02d:%02d", h, m, s)
    }
}

struct GhostAvatarView: View {
    let size: CGFloat

    var body: some View {
        Group {
            if let url = Bundle.main.url(forResource: "SpookyfiGhost", withExtension: "jpg"),
               let data = try? Data(contentsOf: url),
               let uiImg = UIImage(data: data) {
                Image(uiImage: uiImg)
                    .resizable()
                    .scaledToFill()
            } else {
                ZStack {
                    Color.black
                    Image(systemName: "sparkles")
                        .foregroundColor(.red)
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .overlay(Circle().stroke(Color.red, lineWidth: 2))
        .shadow(color: .red.opacity(0.7), radius: 8)
    }
}
