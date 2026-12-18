import SwiftUI
import AVFoundation
import AudioToolbox
import CoreMotion
import CoreLocation
import CoreBluetooth
import Network
import LocalAuthentication

// MARK: - Kiểm tra tổng thể (tự động)
//
// Tự chạy các mục không cần thao tác tay, hiện tiến độ từng mục, ghi kết quả
// vào Tổng kết + báo cáo. Mục cần tay liệt kê riêng, không tự chấm đạt.
// Loa và rung: app chỉ phát được tín hiệu, nghe/cảm nhận phải xác nhận bằng
// tay nên kết quả tự động là "Không kiểm tra được", không tự chấm đạt.

enum AutoState {
    case waiting, running, pass, fail, unknown
    var text: String {
        switch self {
        case .waiting: return "Chưa chạy"
        case .running: return "Đang kiểm tra…"
        case .pass: return "Đạt"
        case .fail: return "Không đạt"
        case .unknown: return "Không kiểm tra được"
        }
    }
    var icon: String {
        switch self {
        case .waiting: return "circle"
        case .running: return "hourglass"
        case .pass: return "checkmark.circle.fill"
        case .fail: return "xmark.circle.fill"
        case .unknown: return "questionmark.circle.fill"
        }
    }
    var color: Color {
        switch self {
        case .pass: return .green
        case .fail: return .red
        case .unknown: return .orange
        default: return .gray
        }
    }
}

struct AutoStep: Identifiable {
    let id: String
    let title: String
    var state: AutoState = .waiting
    var detail: String = ""
}

private final class ResumeOnce<T> {
    private var continuation: CheckedContinuation<T, Never>?
    private var done = false
    func wait() async -> T {
        await withCheckedContinuation { continuation = $0 }
    }
    func resume(_ value: T) {
        guard !done, let continuation else { return }
        done = true
        self.continuation = nil
        continuation.resume(returning: value)
    }
}

@MainActor
final class AutoCheckModel: ObservableObject {
    @Published var steps: [AutoStep] = [
        .init(id: "overview", title: "Tổng quan máy"),
        .init(id: "charging", title: "Pin và trạng thái sạc"),
        .init(id: "storage", title: "Dung lượng trống"),
        .init(id: "sensors-motion", title: "Gia tốc + con quay"),
        .init(id: "sensors-compass", title: "La bàn"),
        .init(id: "sensors-pressure", title: "Áp suất khí quyển"),
        .init(id: "sensors-gps", title: "GPS vị trí"),
        .init(id: "conn-wifi", title: "Wi-Fi / mạng"),
        .init(id: "conn-bluetooth", title: "Bluetooth"),
        .init(id: "audio-speaker", title: "Loa ngoài (phát tiếng)"),
        .init(id: "vibration", title: "Rung (gửi lệnh rung)"),
        .init(id: "biometrics", title: "Face ID / Touch ID khả dụng"),
    ]
    @Published var running = false
    @Published var finished = false

    private var locationHolder: AutoLocationHolder?
    private var bluetoothHolder: AutoBluetoothHolder?

    var doneCount: Int { steps.filter { $0.state != .waiting && $0.state != .running }.count }

    func runAll(store: ResultsStore) async {
        guard !running else { return }
        running = true
        finished = false
        for i in steps.indices {
            steps[i].state = .waiting
            steps[i].detail = ""
        }
        for i in steps.indices {
            steps[i].state = .running
            let (state, detail) = await run(stepID: steps[i].id)
            steps[i].state = state
            steps[i].detail = detail
            record(stepID: steps[i].id, state: state, detail: detail, store: store)
        }
        running = false
        finished = true
    }

    private func record(stepID: String, state: AutoState, detail: String, store: ResultsStore) {
        // Dung lượng ghi chú vào mục Tổng quan, không có mục riêng.
        let targetID = stepID == "storage" ? "overview" : stepID
        store.setNote(targetID, "Tự động: \(state.text). \(detail)")
        switch state {
        case .pass: store.set(targetID, .pass)
        case .fail: store.set(targetID, .fail)
        default: break // Không kiểm tra được: không ghi đè kết quả chấm tay.
        }
    }

    private func run(stepID: String) async -> (AutoState, String) {
        switch stepID {
        case "overview":
            return (.pass, DeviceInfo.summaryLine())
        case "charging":
            UIDevice.current.isBatteryMonitoringEnabled = true
            let level = UIDevice.current.batteryLevel
            guard level >= 0 else { return (.unknown, "Không lấy được mức pin.") }
            let state: String
            switch UIDevice.current.batteryState {
            case .charging: state = "đang sạc"
            case .full: state = "đã đầy"
            case .unplugged: state = "không cắm sạc"
            default: state = "không rõ trạng thái sạc"
            }
            return (.pass, "Pin \(Int(level * 100))%, \(state).")
        case "storage":
            let url = URL(fileURLWithPath: NSHomeDirectory())
            let free = (try? url.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]))?
                .volumeAvailableCapacityForImportantUsage ?? 0
            guard free > 0 else { return (.unknown, "Không lấy được dung lượng trống.") }
            return (.pass, "Còn trống \(ByteCountFormatter.string(fromByteCount: free, countStyle: .file)).")
        case "sensors-motion":
            return await checkMotion()
        case "sensors-compass":
            return await checkLocation(heading: true)
        case "sensors-pressure":
            return await checkPressure()
        case "sensors-gps":
            return await checkLocation(heading: false)
        case "conn-wifi":
            return await checkNetwork()
        case "conn-bluetooth":
            return await checkBluetooth()
        case "audio-speaker":
            TonePlayer.playTone(earpiece: false)
            return (.unknown, "Đã phát tiếng kiểm tra. Nghe xác nhận bằng tai rồi chấm tay ở mục Loa ngoài.")
        case "vibration":
            AudioServicesPlaySystemSound(kSystemSoundID_Vibrate)
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            return (.unknown, RuntimeEnvironment.isLiveContainer
                ? "Đã gửi lệnh rung, trong LiveContainer có thể bị chặn. Cảm nhận bằng tay, không rung thì cài thẳng để test."
                : "Đã gửi lệnh rung. Cảm nhận bằng tay rồi chấm tay ở mục Rung.")
        case "biometrics":
            let ctx = LAContext()
            var err: NSError?
            if ctx.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &err) {
                let name: String
                switch ctx.biometryType {
                case .faceID: name = "Face ID"
                case .touchID: name = "Touch ID"
                case .opticID: name = "Optic ID"
                default: name = "Sinh trắc học"
                }
                return (.pass, "\(name) khả dụng. Xác thực thật kiểm tra tay ở mục Face ID / Touch ID.")
            }
            return (.unknown, RuntimeEnvironment.isLiveContainer
                ? "Không kiểm tra được sinh trắc học trong LiveContainer, cài thẳng để test mục này."
                : "Sinh trắc học không khả dụng: \(err?.localizedDescription ?? "không rõ").")
        default:
            return (.unknown, "Không có kiểm tra tự động cho mục này.")
        }
    }

    private func checkMotion() async -> (AutoState, String) {
        let manager = CMMotionManager()
        guard manager.isAccelerometerAvailable || manager.isGyroAvailable else {
            return (.fail, "Máy không báo có cảm biến gia tốc/con quay.")
        }
        let box = ResumeOnce<Bool>()
        manager.accelerometerUpdateInterval = 0.1
        manager.startAccelerometerUpdates(to: .main) { data, _ in
            if data != nil { box.resume(true) }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { box.resume(false) }
        let ok = await box.wait()
        manager.stopAccelerometerUpdates()
        return ok ? (.pass, "Nhận được số liệu gia tốc.")
                  : (.unknown, "Không nhận được số liệu cảm biến trong 2,5 giây.")
    }

    private func checkPressure() async -> (AutoState, String) {
        guard CMAltimeter.isRelativeAltitudeAvailable() else {
            return (.unknown, "Máy không có cảm biến áp suất hoặc iOS không báo.")
        }
        let altimeter = CMAltimeter()
        let box = ResumeOnce<Double?>()
        altimeter.startRelativeAltitudeUpdates(to: .main) { data, _ in
            if let p = data?.pressure.doubleValue { box.resume(p) }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { box.resume(nil) }
        let pressure = await box.wait()
        altimeter.stopRelativeAltitudeUpdates()
        guard let pressure else { return (.unknown, "Không nhận được số liệu áp suất trong 2,5 giây.") }
        return (.pass, String(format: "Áp suất %.2f kPa.", pressure))
    }

    private func checkLocation(heading: Bool) async -> (AutoState, String) {
        let holder = AutoLocationHolder(heading: heading)
        locationHolder = holder
        let result = await holder.run()
        locationHolder = nil
        return result
    }

    private func checkNetwork() async -> (AutoState, String) {
        let monitor = NWPathMonitor()
        let box = ResumeOnce<(Bool, Bool)>()
        monitor.pathUpdateHandler = { path in
            box.resume((path.status == .satisfied, path.usesInterfaceType(.wifi)))
        }
        monitor.start(queue: DispatchQueue(label: "nvd.doctor.autocheck.network"))
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { box.resume((false, false)) }
        let (satisfied, wifi) = await box.wait()
        monitor.cancel()
        if satisfied && wifi { return (.pass, "Đang có mạng qua Wi-Fi.") }
        if satisfied { return (.unknown, "Có mạng nhưng không qua Wi-Fi. Bật Wi-Fi, nối một mạng rồi chạy lại.") }
        return (.unknown, "Không thấy mạng. Kiểm tra Wi-Fi rồi chạy lại.")
    }

    private func checkBluetooth() async -> (AutoState, String) {
        let holder = AutoBluetoothHolder()
        bluetoothHolder = holder
        let result = await holder.run()
        bluetoothHolder = nil
        return result
    }
}

@MainActor
private final class AutoLocationHolder: NSObject, CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    private let heading: Bool
    private let box = ResumeOnce<(AutoState, String)>()

    init(heading: Bool) {
        self.heading = heading
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBest
    }

    func run() async -> (AutoState, String) {
        if heading && !CLLocationManager.headingAvailable() {
            return (.unknown, "Máy không báo có la bàn.")
        }
        switch manager.authorizationStatus {
        case .denied, .restricted:
            return (.unknown, RuntimeEnvironment.isLiveContainer
                ? "Quyền vị trí bị từ chối. Cấp quyền vị trí cho LiveContainer, hoặc cài thẳng để test mục này."
                : "Quyền vị trí bị từ chối.")
        case .notDetermined:
            manager.requestWhenInUseAuthorization()
        default:
            break
        }
        if heading {
            manager.startUpdatingHeading()
        } else {
            manager.startUpdatingLocation()
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 6) { [weak self] in
            self?.box.resume((.unknown, "Không nhận được dữ liệu trong 6 giây. Ra ngoài trời thoáng rồi chạy lại."))
        }
        let result = await box.wait()
        manager.stopUpdatingLocation()
        manager.stopUpdatingHeading()
        return result
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        if manager.authorizationStatus == .denied || manager.authorizationStatus == .restricted {
            box.resume((.unknown, RuntimeEnvironment.isLiveContainer
                ? "Quyền vị trí bị từ chối. Cấp quyền vị trí cho LiveContainer, hoặc cài thẳng để test mục này."
                : "Quyền vị trí bị từ chối."))
        }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateHeading newHeading: CLHeading) {
        box.resume((.pass, String(format: "Hướng %.0f° (sai số ±%.0f°).",
                                   newHeading.magneticHeading, newHeading.headingAccuracy)))
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let loc = locations.last else { return }
        box.resume((.pass, String(format: "Tọa độ %.6f, %.6f, độ chính xác ±%.0f m.",
                                   loc.coordinate.latitude, loc.coordinate.longitude,
                                   loc.horizontalAccuracy)))
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        box.resume((.unknown, "Lỗi vị trí: \(error.localizedDescription)"))
    }
}

@MainActor
private final class AutoBluetoothHolder: NSObject, CBCentralManagerDelegate {
    private var central: CBCentralManager?
    private let box = ResumeOnce<(AutoState, String)>()

    func run() async -> (AutoState, String) {
        central = CBCentralManager(delegate: self, queue: nil)
        DispatchQueue.main.asyncAfter(deadline: .now() + 4) { [weak self] in
            self?.box.resume((.unknown, "Không lấy được trạng thái Bluetooth trong 4 giây."))
        }
        return await box.wait()
    }

    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        switch central.state {
        case .poweredOn:
            box.resume((.pass, "Bluetooth đang bật."))
        case .poweredOff:
            box.resume((.unknown, "Bluetooth đang tắt. Bật Bluetooth rồi chạy lại."))
        case .unauthorized:
            box.resume((.unknown, RuntimeEnvironment.isLiveContainer
                ? "Chưa cấp quyền Bluetooth cho LiveContainer, hoặc cài thẳng để test mục này."
                : "Chưa cấp quyền Bluetooth."))
        case .unsupported:
            box.resume((.fail, "Máy không hỗ trợ Bluetooth."))
        default:
            break
        }
    }
}

struct AutoCheckView: View {
    @EnvironmentObject var store: ResultsStore
    @StateObject private var model = AutoCheckModel()

    private let manualItems = [
        "Màn hình: màu đơn sắc tìm điểm chết",
        "Màn hình: cảm ứng vẽ lưới, đa điểm chạm",
        "Camera trước và camera sau + đèn flash",
        "Micro ghi và phát lại",
        "Loa thoại, loa ngoài nghe xác nhận",
        "Rung cảm nhận bằng tay",
        "Face ID / Touch ID xác thực thật",
        "Nút tăng/giảm âm lượng, nút nguồn, gạt im lặng",
        "NFC đọc thẻ, cảm biến tiệm cận",
    ]

    var body: some View {
        List {
            Section {
                Text("Tự chạy các mục không cần thao tác tay, ghi kết quả vào Tổng kết và báo cáo. Mục cần tay liệt kê riêng ở dưới, app không tự chấm đạt.")
                    .font(.footnote).foregroundStyle(.secondary)
                LiveContainerNote(text: "Đang chạy trong LiveContainer: quyền theo app chủ LiveContainer, một số mục sẽ hiện Không kiểm tra được. Cài thẳng để test đầy đủ.")
                if model.running {
                    ProgressView(value: Double(model.doneCount), total: Double(model.steps.count)) {
                        Text("Đang kiểm tra \(model.doneCount)/\(model.steps.count)")
                    }
                }
                Button(model.running ? "Đang kiểm tra…" : "Kiểm tra tổng thể") {
                    Task { await model.runAll(store: store) }
                }
                .disabled(model.running)
                .buttonStyle(.borderedProminent)
            }
            Section("Kết quả tự động") {
                ForEach(model.steps) { step in
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: step.state.icon).foregroundStyle(step.state.color)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(step.title)
                            Text(step.detail.isEmpty ? step.state.text : "\(step.state.text) — \(step.detail)")
                                .font(.footnote).foregroundStyle(.secondary)
                        }
                    }
                }
            }
            Section("Cần kiểm tra tay") {
                ForEach(manualItems, id: \.self) { item in
                    Label(item, systemImage: "hand.tap")
                        .font(.footnote)
                }
            }
        }
        .navigationTitle("Kiểm tra tổng thể")
    }
}

// MARK: - Linh kiện chính hãng (pin / màn hình)
//
// Giới hạn thẳng: app thường không có API công khai đọc lịch sử linh kiện
// chính hãng. Phần này chỉ thử các nguồn đọc được (MobileGestalt/SystemGroup
// nếu module sandbox chạm được, thư mục log hệ thống đọc được) và hiện đúng
// trạng thái. Không có dữ liệu xác nhận thì kết quả là "Không xác định
// được", tuyệt đối không bịa "Chính hãng". Chỗ xem đúng là Lịch sử linh
// kiện trong Cài đặt.

struct GenuinePartsView: View {
    @EnvironmentObject var store: ResultsStore
    @State private var status = "Chưa kiểm tra"
    @State private var sources: [String] = []

    var body: some View {
        List {
            Section("Kết quả") {
                InfoRow(label: "Pin / màn hình chính hãng", value: status)
                Button("Kiểm tra linh kiện chính hãng") { probe() }
                    .buttonStyle(.borderedProminent)
                Text("App thường không có API công khai đọc lịch sử linh kiện chính hãng. App chỉ thử các nguồn đọc được trên máy và hiện đúng trạng thái, không suy đoán kết quả chính hãng khi không có dữ liệu.")
                    .font(.footnote).foregroundStyle(.secondary)
                LiveContainerNote(text: "Trong LiveContainer không đọc được nguồn hệ thống nào, mục này chắc chắn Không xác định được tại đây.")
            }
            if !sources.isEmpty {
                Section("Nguồn đã thử") {
                    ForEach(sources, id: \.self) { Text($0).font(.footnote) }
                }
            }
            Section("Chỗ xem đúng trong iOS") {
                Text("Mở Cài đặt > Cài đặt chung > Giới thiệu > Lịch sử linh kiện và dịch vụ. Mục Pin và Màn hình hiện \"Linh kiện chính hãng của Apple\" là chính hãng; hiện cảnh báo linh kiện không xác định hoặc không có mục đó thì iOS không xác nhận được linh kiện.")
                    .font(.footnote).foregroundStyle(.secondary)
                Text("Xem xong trong Cài đặt, chấm kết quả ở nút dưới đây để ghi vào báo cáo.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            Section { ResultButtons(id: "genuine-parts") }
        }
        .navigationTitle("Linh kiện chính hãng")
        .onAppear { if status == "Chưa kiểm tra" { probe() } }
    }

    private func probe() {
        var tried: [String] = []
        var foundConfirmation = false

        if RuntimeEnvironment.isLiveContainer {
            tried.append("LiveContainer: không đọc được nguồn hệ thống, bỏ qua thử đọc.")
        } else {
            let gestaltPaths = [
                "/var/containers/Shared/SystemGroup/systemgroup.com.apple.mobilegestaltcache/Library/Caches/com.apple.MobileGestalt.plist",
                "/private/var/containers/Shared/SystemGroup/systemgroup.com.apple.mobilegestaltcache/Library/Caches/com.apple.MobileGestalt.plist",
            ]
            var gestaltRead = false
            for path in gestaltPaths {
                guard let data = FileManager.default.contents(atPath: path),
                      let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
                else { continue }
                gestaltRead = true
                // Chỉ coi là xác nhận khi có trường ghi rõ linh kiện chính hãng.
                // MobileGestalt không có trường như vậy trong dữ liệu đọc được
                // thông thường, nên thực tế không kết luận chính hãng tại đây.
                func search(_ dict: [String: Any]) {
                    for (k, v) in dict {
                        let key = k.lowercased()
                        if (key.contains("genuine") || key.contains("partshistory")),
                           let s = v as? String, s.lowercased().contains("genuine") {
                            foundConfirmation = true
                        } else if let sub = v as? [String: Any] {
                            search(sub)
                        }
                    }
                }
                search(plist)
                break
            }
            tried.append(gestaltRead
                ? "MobileGestalt/SystemGroup: đọc được, không có trường xác nhận linh kiện chính hãng."
                : "MobileGestalt/SystemGroup: không đọc được bằng quyền hiện tại (module sandbox chưa chạm được).")

            let logRoots = ["/var/mobile/Library/Logs", "/private/var/mobile/Library/Logs"]
            let logsReadable = logRoots.contains {
                (try? FileManager.default.contentsOfDirectory(atPath: $0)) != nil
            }
            tried.append(logsReadable
                ? "Log hệ thống: đọc được thư mục, không có dữ liệu xác nhận linh kiện chính hãng."
                : "Log hệ thống: không đọc được bằng quyền hiện tại.")
        }

        sources = tried
        status = foundConfirmation ? "Chính hãng" : "Không xác định được"
        store.setNote("genuine-parts",
                      "\(status) bằng app. Nguồn đã thử: \(tried.joined(separator: " ")) Xem Lịch sử linh kiện và dịch vụ trong Cài đặt > Cài đặt chung > Giới thiệu.")
    }
}
