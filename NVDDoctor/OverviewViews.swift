import SwiftUI
import AVFoundation

final class BatteryMonitor: ObservableObject {
    @Published var level: Float = -1
    @Published var state: UIDevice.BatteryState = .unknown
    private var timer: Timer?
    init() {
        UIDevice.current.isBatteryMonitoringEnabled = true
        refresh()
        timer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in self?.refresh() }
    }
    func refresh() {
        level = UIDevice.current.batteryLevel
        state = UIDevice.current.batteryState
    }
    var stateText: String {
        switch state {
        case .charging: return "Đang sạc"
        case .full: return "Đã đầy"
        case .unplugged: return "Không cắm sạc"
        default: return "Không rõ"
        }
    }
}

struct OverviewView: View {
    @StateObject private var battery = BatteryMonitor()
    var body: some View {
        List {
            Section("Thiết bị") {
                InfoRow(label: "Dòng máy", value: UIDevice.current.model)
                InfoRow(label: "Mã máy", value: DeviceInfo.modelIdentifier())
                InfoRow(label: "Tên máy", value: UIDevice.current.name)
                InfoRow(label: "Hệ điều hành", value: "iOS \(UIDevice.current.systemVersion)")
                InfoRow(label: "Thời gian chạy liên tục", value: uptimeText)
            }
            Section("Môi trường chạy") {
                InfoRow(label: "Trạng thái", value: RuntimeEnvironment.statusLine)
                if RuntimeEnvironment.isLiveContainer {
                    Text("Đang chạy khách trong LiveContainer: quyền camera/micro/vị trí/Bluetooth theo app chủ LiveContainer; NFC, module nâng cao (sandbox) và App Group không khả dụng; tiệm cận, rung, nút âm lượng, Face ID có thể không phản hồi. Các mục đó cài thẳng để test.")
                        .font(.footnote).foregroundStyle(.orange)
                }
            }
            Section("Dung lượng") {
                InfoRow(label: "Tổng dung lượng", value: byteText(totalCapacity))
                InfoRow(label: "Còn trống", value: byteText(freeCapacity))
                if RuntimeEnvironment.isLiveContainer {
                    Text("Dung lượng đo theo vùng chứa của LiveContainer trên cùng ổ đĩa của máy.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            Section("Pin") {
                InfoRow(label: "Mức pin", value: battery.level >= 0 ? "\(Int(battery.level * 100))%" : "Không lấy được")
                InfoRow(label: "Trạng thái sạc", value: battery.stateText)
                Text("Sức khỏe pin theo phần trăm chai: không kiểm tra được bằng app thường.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            Section("Nhiệt độ trạng thái") {
                InfoRow(label: "Trạng thái nhiệt", value: thermalText)
            }
            Section("Màn hình") {
                InfoRow(label: "Độ phân giải điểm", value: "\(Int(UIScreen.main.bounds.width)) × \(Int(UIScreen.main.bounds.height))")
                InfoRow(label: "Tỉ lệ điểm ảnh", value: "\(Int(UIScreen.main.scale))x")
                InfoRow(label: "Tốc độ làm tươi tối đa", value: "\(UIScreen.main.maximumFramesPerSecond) Hz")
                InfoRow(label: "Độ sáng hiện tại", value: "\(Int(UIScreen.main.brightness * 100))%")
                Text("True Tone và cảm biến ánh sáng: không kiểm tra được bằng app thường.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            Section { ResultButtons(id: "overview") }
        }
        .navigationTitle("Tổng quan máy")
    }

    private var uptimeText: String {
        let s = Int(ProcessInfo.processInfo.systemUptime)
        return "\(s / 3600) giờ \((s % 3600) / 60) phút"
    }
    private var totalCapacity: Int64 {
        let attrs = try? FileManager.default.attributesOfFileSystem(forPath: NSHomeDirectory())
        return (attrs?[.systemSize] as? NSNumber)?.int64Value ?? 0
    }
    private var freeCapacity: Int64 {
        let url = URL(fileURLWithPath: NSHomeDirectory())
        let values = try? url.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
        return values?.volumeAvailableCapacityForImportantUsage ?? 0
    }
    private func byteText(_ bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }
    private var thermalText: String {
        switch ProcessInfo.processInfo.thermalState {
        case .nominal: return "Bình thường"
        case .fair: return "Hơi nóng"
        case .serious: return "Nóng"
        case .critical: return "Quá nóng"
        @unknown default: return "Không rõ"
        }
    }
}

struct ChargingView: View {
    @StateObject private var battery = BatteryMonitor()
    @State private var startLevel: Float = -1
    @State private var startDate: Date?
    @State private var log: [String] = []
    var body: some View {
        List {
            Section("Trạng thái sạc") {
                InfoRow(label: "Mức pin", value: battery.level >= 0 ? "\(Int(battery.level * 100))%" : "Không lấy được")
                InfoRow(label: "Trạng thái", value: battery.stateText)
                Text("Cắm sạc rồi bấm bắt đầu đo. Để máy sạc vài phút, app tính tốc độ tăng pin theo phần trăm mỗi giờ. Lưu ý iOS chỉ báo pin theo nấc 1% nên cần đo đủ lâu mới có số.")
                    .font(.footnote).foregroundStyle(.secondary)
                if startDate == nil {
                    Button("Bắt đầu đo tốc độ sạc") {
                        startLevel = battery.level
                        startDate = Date()
                        log = ["Bắt đầu: \(Int(battery.level * 100))% lúc \(timeText(Date()))"]
                    }
                } else {
                    Button("Dừng đo") {
                        if let start = startDate {
                            let minutes = Date().timeIntervalSince(start) / 60
                            let delta = (battery.level - startLevel) * 100
                            let perHour = minutes > 0 ? Double(delta) / minutes * 60 : 0
                            log.append("Kết thúc: \(Int(battery.level * 100))% sau \(String(format: "%.1f", minutes)) phút, tăng \(Int(delta))%, tốc độ khoảng \(String(format: "%.1f", perHour))%/giờ")
                        }
                        startDate = nil
                    }
                }
            }
            if !log.isEmpty {
                Section("Nhật ký đo") {
                    ForEach(log, id: \.self) { Text($0).font(.footnote) }
                }
            }
            Section { ResultButtons(id: "charging") }
        }
        .navigationTitle("Sạc và tốc độ sạc")
    }
    private func timeText(_ d: Date) -> String {
        DateFormatter.localizedString(from: d, dateStyle: .none, timeStyle: .medium)
    }
}

struct VolumeButtonsView: View {
    @State private var volume: Float = AVAudioSession.sharedInstance().outputVolume
    @State private var changes: [String] = []
    @State private var observation: NSKeyValueObservation?
    var body: some View {
        List {
            Section("Nút âm lượng") {
                InfoRow(label: "Mức âm hiện tại", value: "\(Int(volume * 100))%")
                Text("Bấm nút tăng và giảm âm lượng ở cạnh máy. App ghi nhận mỗi lần mức âm thay đổi để xác nhận hai nút còn hoạt động. Nếu mức âm đã ở 0% hoặc 100% thì bấm nút ngược lại trước.")
                    .font(.footnote).foregroundStyle(.secondary)
                LiveContainerNote(text: "Trong LiveContainer, thay đổi mức âm có thể không báo về app khách. Bấm nút không thấy ghi nhận thì cài thẳng để test mục này.")
            }
            if !changes.isEmpty {
                Section("Đã ghi nhận") {
                    ForEach(Array(changes.enumerated()), id: \.offset) { _, c in Text(c) }
                }
            }
            Section { ResultButtons(id: "buttons-volume") }
        }
        .navigationTitle("Nút âm lượng")
        .onAppear { startObserving() }
        .onDisappear { observation?.invalidate() }
    }
    private func startObserving() {
        try? AVAudioSession.sharedInstance().setActive(true)
        volume = AVAudioSession.sharedInstance().outputVolume
        observation = AVAudioSession.sharedInstance().observe(\.outputVolume, options: [.new]) { session, _ in
            DispatchQueue.main.async {
                let new = session.outputVolume
                if new > volume { changes.append("Tăng âm lượng → \(Int(new * 100))%") }
                else if new < volume { changes.append("Giảm âm lượng → \(Int(new * 100))%") }
                volume = new
            }
        }
    }
}

struct ManualButtonsView: View {
    @State private var powerOK = false
    @State private var silentOK = false
    var body: some View {
        List {
            Section("Ghi nhận thủ công") {
                Text("iOS không cho app thường đọc trực tiếp nút nguồn và gạt im lặng. Thực hiện thao tác rồi đánh dấu kết quả quan sát được.")
                    .font(.footnote).foregroundStyle(.secondary)
                Toggle("Nút nguồn: bấm tắt/mở màn hình bình thường", isOn: $powerOK)
                Toggle("Gạt im lặng: chuyển chế độ chuông/rung bình thường", isOn: $silentOK)
            }
            Section { ResultButtons(id: "buttons-manual") }
        }
        .navigationTitle("Nút nguồn + gạt im lặng")
    }
}
