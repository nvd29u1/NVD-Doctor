import SwiftUI
import CoreMotion
import CoreLocation

final class MotionModel: ObservableObject {
    @Published var accel = "—"
    @Published var gyro = "—"
    @Published var available = true
    private let manager = CMMotionManager()
    func start() {
        available = manager.isAccelerometerAvailable && manager.isGyroAvailable
        manager.accelerometerUpdateInterval = 0.2
        manager.gyroUpdateInterval = 0.2
        manager.startAccelerometerUpdates(to: .main) { [weak self] data, _ in
            guard let a = data?.acceleration else { return }
            self?.accel = String(format: "x %.2f · y %.2f · z %.2f (g)", a.x, a.y, a.z)
        }
        manager.startGyroUpdates(to: .main) { [weak self] data, _ in
            guard let r = data?.rotationRate else { return }
            self?.gyro = String(format: "x %.2f · y %.2f · z %.2f (rad/s)", r.x, r.y, r.z)
        }
    }
    func stop() { manager.stopAccelerometerUpdates(); manager.stopGyroUpdates() }
}

struct MotionView: View {
    @StateObject private var model = MotionModel()
    var body: some View {
        List {
            Section("Gia tốc + con quay") {
                if !model.available { Text("Máy không báo có cảm biến này.").foregroundStyle(.red) }
                InfoRow(label: "Gia tốc", value: model.accel)
                InfoRow(label: "Con quay", value: model.gyro)
                Text("Nghiêng và xoay máy, số liệu thay đổi theo là đạt. Để yên trên bàn, gia tốc trục z khoảng 1,00 g.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            Section { ResultButtons(id: "sensors-motion") }
        }
        .navigationTitle("Gia tốc + con quay")
        .onAppear { model.start() }
        .onDisappear { model.stop() }
    }
}

final class LocationModel: NSObject, ObservableObject, CLLocationManagerDelegate {
    @Published var headingText = "—"
    @Published var locationText = "—"
    @Published var accuracyText = "—"
    @Published var statusText = "Chưa cấp quyền vị trí"
    private let manager = CLLocationManager()
    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBest
    }
    func start() {
        manager.requestWhenInUseAuthorization()
        manager.startUpdatingLocation()
        if CLLocationManager.headingAvailable() { manager.startUpdatingHeading() }
    }
    func stop() { manager.stopUpdatingLocation(); manager.stopUpdatingHeading() }
    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        switch manager.authorizationStatus {
        case .authorizedWhenInUse, .authorizedAlways: statusText = "Đã cấp quyền vị trí"
        case .denied, .restricted:
            statusText = RuntimeEnvironment.isLiveContainer
                ? "Quyền vị trí bị từ chối. Cấp quyền vị trí cho LiveContainer, hoặc cài thẳng để test mục này"
                : "Quyền vị trí bị từ chối"
        default: statusText = "Chưa cấp quyền vị trí"
        }
    }
    func locationManager(_ manager: CLLocationManager, didUpdateHeading newHeading: CLHeading) {
        headingText = String(format: "%.0f° (sai số ±%.0f°)", newHeading.magneticHeading, newHeading.headingAccuracy)
    }
    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let loc = locations.last else { return }
        locationText = String(format: "%.6f, %.6f", loc.coordinate.latitude, loc.coordinate.longitude)
        accuracyText = String(format: "±%.0f m", loc.horizontalAccuracy)
    }
    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        statusText = "Lỗi vị trí: \(error.localizedDescription)"
    }
}

struct CompassView: View {
    @StateObject private var model = LocationModel()
    var body: some View {
        List {
            Section("La bàn") {
                InfoRow(label: "Hướng", value: model.headingText)
                InfoRow(label: "Quyền", value: model.statusText)
                Text("Xoay máy quanh trục đứng, số độ thay đổi mượt và chỉ đúng hướng là đạt. Tránh gần nam châm, loa, kim loại lớn.")
                    .font(.footnote).foregroundStyle(.secondary)
                LiveContainerNote(text: "Quyền vị trí trong LiveContainer theo app chủ LiveContainer. La bàn không cập nhật thì cấp quyền vị trí cho LiveContainer, hoặc cài thẳng để test mục này.")
            }
            Section { ResultButtons(id: "sensors-compass") }
        }
        .navigationTitle("La bàn")
        .onAppear { model.start() }
        .onDisappear { model.stop() }
    }
}

struct GPSView: View {
    @StateObject private var model = LocationModel()
    var body: some View {
        List {
            Section("GPS") {
                InfoRow(label: "Tọa độ", value: model.locationText)
                InfoRow(label: "Độ chính xác", value: model.accuracyText)
                InfoRow(label: "Quyền", value: model.statusText)
                Text("Ra ngoài trời thoáng, độ chính xác thu hẹp dần xuống dưới 20 m là đạt.")
                    .font(.footnote).foregroundStyle(.secondary)
                LiveContainerNote(text: "Quyền vị trí trong LiveContainer theo app chủ LiveContainer. Không lấy được tọa độ thì cấp quyền vị trí cho LiveContainer, hoặc cài thẳng để test mục này.")
            }
            Section { ResultButtons(id: "sensors-gps") }
        }
        .navigationTitle("GPS vị trí")
        .onAppear { model.start() }
        .onDisappear { model.stop() }
    }
}

final class PressureModel: ObservableObject {
    @Published var text = "—"
    @Published var available = CMAltimeter.isRelativeAltitudeAvailable()
    private let altimeter = CMAltimeter()
    func start() {
        guard available else { return }
        altimeter.startRelativeAltitudeUpdates(to: .main) { [weak self] data, _ in
            guard let p = data?.pressure.doubleValue else { return }
            self?.text = String(format: "%.2f kPa (%.0f hPa)", p, p * 10)
        }
    }
    func stop() { altimeter.stopRelativeAltitudeUpdates() }
}

struct PressureView: View {
    @StateObject private var model = PressureModel()
    var body: some View {
        List {
            Section("Áp suất khí quyển") {
                if model.available {
                    InfoRow(label: "Áp suất", value: model.text)
                    Text("Áp suất quanh mức 100–102 kPa ở vùng thấp là bình thường. Số liệu cập nhật được là đạt.")
                        .font(.footnote).foregroundStyle(.secondary)
                } else {
                    Text("Máy không có cảm biến áp suất hoặc iOS không báo.").foregroundStyle(.secondary)
                }
            }
            Section { ResultButtons(id: "sensors-pressure") }
        }
        .navigationTitle("Áp suất")
        .onAppear { model.start() }
        .onDisappear { model.stop() }
    }
}

struct ProximityView: View {
    @State private var near = false
    @State private var events: [String] = []
    @State private var observer: NSObjectProtocol?
    var body: some View {
        List {
            Section("Cảm biến tiệm cận") {
                InfoRow(label: "Trạng thái", value: near ? "Đang che gần" : "Không che")
                Text("Dùng tay che vùng loa thoại phía trên màn hình rồi bỏ ra. Trạng thái đổi theo là đạt. Màn hình có thể tắt khi che, đó là dấu hiệu cảm biến hoạt động.")
                    .font(.footnote).foregroundStyle(.secondary)
                LiveContainerNote(text: "Trong LiveContainer, cảm biến tiệm cận có thể không báo về app khách. Che không thấy đổi trạng thái thì cài thẳng để test mục này.")
            }
            if !events.isEmpty {
                Section("Đã ghi nhận") {
                    ForEach(Array(events.enumerated()), id: \.offset) { _, e in Text(e) }
                }
            }
            Section { ResultButtons(id: "sensors-proximity") }
        }
        .navigationTitle("Tiệm cận")
        .onAppear {
            UIDevice.current.isProximityMonitoringEnabled = true
            if observer == nil {
                observer = NotificationCenter.default.addObserver(forName: UIDevice.proximityStateDidChangeNotification, object: nil, queue: .main) { _ in
                    near = UIDevice.current.proximityState
                    events.append(near ? "Che gần" : "Bỏ che")
                }
            }
        }
        .onDisappear {
            UIDevice.current.isProximityMonitoringEnabled = false
            if let observer { NotificationCenter.default.removeObserver(observer) }
            observer = nil
        }
    }
}
