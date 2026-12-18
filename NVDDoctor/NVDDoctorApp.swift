import SwiftUI
import MachO

@main
struct NVDDoctorApp: App {
    @StateObject private var store = ResultsStore()
    var body: some Scene {
        WindowGroup {
            ContentView().environmentObject(store)
        }
    }
}

enum TestResult: String, Codable {
    case pass = "Đạt"
    case fail = "Không đạt"
    case untested = "Chưa test"
}

struct TestItem: Identifiable {
    let id: String
    let title: String
    let group: String
}

let allTests: [TestItem] = [
    .init(id: "overview", title: "Tổng quan máy", group: "Tổng quan"),
    .init(id: "genuine-parts", title: "Linh kiện chính hãng (pin/màn hình)", group: "Tổng quan"),
    .init(id: "screen-color", title: "Màn hình: màu đơn sắc", group: "Màn hình"),
    .init(id: "screen-touch", title: "Màn hình: cảm ứng vẽ lưới", group: "Màn hình"),
    .init(id: "screen-multitouch", title: "Màn hình: đa điểm chạm", group: "Màn hình"),
    .init(id: "biometrics", title: "Face ID / Touch ID", group: "Sinh trắc"),
    .init(id: "camera-back", title: "Camera sau + đèn flash", group: "Camera"),
    .init(id: "camera-front", title: "Camera trước", group: "Camera"),
    .init(id: "audio-speaker", title: "Loa ngoài", group: "Âm thanh"),
    .init(id: "audio-earpiece", title: "Loa thoại", group: "Âm thanh"),
    .init(id: "audio-mic", title: "Micro ghi và phát lại", group: "Âm thanh"),
    .init(id: "vibration", title: "Rung", group: "Âm thanh"),
    .init(id: "sensors-motion", title: "Gia tốc + con quay", group: "Cảm biến"),
    .init(id: "sensors-compass", title: "La bàn", group: "Cảm biến"),
    .init(id: "sensors-pressure", title: "Áp suất khí quyển", group: "Cảm biến"),
    .init(id: "sensors-gps", title: "GPS vị trí", group: "Cảm biến"),
    .init(id: "sensors-proximity", title: "Cảm biến tiệm cận", group: "Cảm biến"),
    .init(id: "conn-wifi", title: "Wi-Fi", group: "Kết nối"),
    .init(id: "conn-bluetooth", title: "Bluetooth quét thiết bị", group: "Kết nối"),
    .init(id: "conn-cellular", title: "Mạng di động", group: "Kết nối"),
    .init(id: "conn-nfc", title: "NFC đọc thẻ", group: "Kết nối"),
    .init(id: "buttons-volume", title: "Nút tăng/giảm âm lượng", group: "Nút bấm"),
    .init(id: "buttons-manual", title: "Nút nguồn + gạt im lặng", group: "Nút bấm"),
    .init(id: "charging", title: "Sạc và tốc độ sạc", group: "Pin"),
    .init(id: "adv-logs", title: "Nâng cao: log panic/crash", group: "Nâng cao (sandbox)"),
    .init(id: "adv-containers", title: "Nâng cao: dung lượng từng app", group: "Nâng cao (sandbox)"),
    .init(id: "adv-gestalt", title: "Nâng cao: MobileGestalt", group: "Nâng cao (sandbox)"),
]

final class ResultsStore: ObservableObject {
    @Published var results: [String: TestResult] = [:]
    @Published var notes: [String: String] = [:]
    func set(_ id: String, _ r: TestResult) { results[id] = r }
    func setNote(_ id: String, _ note: String) { notes[id] = note }
    func get(_ id: String) -> TestResult { results[id] ?? .untested }
    var passCount: Int { results.values.filter { $0 == .pass }.count }
    var failCount: Int { results.values.filter { $0 == .fail }.count }

    func reportText() -> String {
        var lines: [String] = []
        lines.append("BÁO CÁO KIỂM TRA MÁY — NVD Doctor")
        lines.append("Thời gian: \(DateFormatter.localizedString(from: Date(), dateStyle: .medium, timeStyle: .medium))")
        lines.append(DeviceInfo.summaryLine())
        lines.append("Môi trường chạy: \(RuntimeEnvironment.statusLine)")
        if RuntimeEnvironment.isLiveContainer {
            lines.append("Lưu ý LiveContainer: quyền camera/micro/vị trí/Bluetooth theo app chủ LiveContainer; NFC, module nâng cao (sandbox) và App Group không khả dụng; tiệm cận, rung, nút âm lượng, Face ID có thể không phản hồi. Các mục đó cần cài thẳng để test.")
        }
        lines.append("Kết quả: Đạt \(passCount)/\(allTests.count), Không đạt \(failCount)")
        lines.append("")
        var currentGroup = ""
        for t in allTests {
            if t.group != currentGroup {
                currentGroup = t.group
                lines.append("[\(currentGroup)]")
            }
            var line = "- \(t.title): \(get(t.id).rawValue)"
            if let note = notes[t.id], !note.isEmpty { line += " (\(note))" }
            lines.append(line)
        }
        lines.append("")
        lines.append("Mục không kiểm tra được bằng app thường: sức khỏe pin (phần trăm chai), True Tone, cảm biến ánh sáng, chi tiết phần cứng Face ID.")
        return lines.joined(separator: "\n")
    }
}

struct ResultButtons: View {
    @EnvironmentObject var store: ResultsStore
    let id: String
    var body: some View {
        HStack(spacing: 12) {
            Button {
                store.set(id, .pass)
            } label: {
                Label("Đạt", systemImage: "checkmark.circle.fill")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .tint(store.get(id) == .pass ? .green : .gray)

            Button {
                store.set(id, .fail)
            } label: {
                Label("Không đạt", systemImage: "xmark.circle.fill")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .tint(store.get(id) == .fail ? .red : .gray)
        }
        .padding(.vertical, 8)
    }
}

struct InfoRow: View {
    let label: String
    let value: String
    var body: some View {
        HStack {
            Text(label).foregroundStyle(.secondary)
            Spacer()
            Text(value).multilineTextAlignment(.trailing)
        }
    }
}

/// Nhận diện môi trường chạy: cài thẳng hay chạy khách trong LiveContainer.
/// Trong LiveContainer, quyền (camera/micro/vị trí/Bluetooth) thuộc về app
/// chủ LiveContainer, App Group và entitlement NFC của app khách không được
/// cấp, một số API (tiệm cận, rung, nút âm lượng, Face ID) có thể không
/// phản hồi. App chỉ ghi rõ giới hạn, không crash, không treo.
enum RuntimeEnvironment {
    static let isLiveContainer: Bool = {
        let paths = [
            Bundle.main.bundlePath,
            Bundle.main.executablePath ?? "",
            NSHomeDirectory(),
            FileManager.default.temporaryDirectory.path,
        ]
        if paths.contains(where: { $0.localizedCaseInsensitiveContains("LiveContainer") }) {
            return true
        }
        if ProcessInfo.processInfo.environment.keys.contains(where: {
            $0.localizedCaseInsensitiveContains("LiveContainer")
        }) {
            return true
        }
        for i in 0..<_dyld_image_count() {
            if let name = _dyld_get_image_name(i),
               String(cString: name).localizedCaseInsensitiveContains("LiveContainer") {
                return true
            }
        }
        return false
    }()

    static var statusLine: String {
        isLiveContainer ? "Đang chạy trong LiveContainer" : "Đang chạy cài thẳng trên máy"
    }

    static func unavailableText(_ feature: String) -> String {
        "Không test được \(feature) trong LiveContainer, cài thẳng để test mục này."
    }
}

/// Dòng cảnh báo hiển thị khi chạy trong LiveContainer.
struct LiveContainerNote: View {
    let text: String
    var body: some View {
        if RuntimeEnvironment.isLiveContainer {
            Label(text, systemImage: "exclamationmark.triangle.fill")
                .font(.footnote)
                .foregroundStyle(.orange)
        }
    }
}

enum DeviceInfo {
    static func modelIdentifier() -> String {
        var sys = utsname()
        uname(&sys)
        let mirror = Mirror(reflecting: sys.machine)
        return mirror.children.reduce("") { acc, el in
            guard let v = el.value as? Int8, v != 0 else { return acc }
            return acc + String(UnicodeScalar(UInt8(v)))
        }
    }
    static func summaryLine() -> String {
        let d = UIDevice.current
        return "Máy: \(d.model) (\(modelIdentifier())), iOS \(d.systemVersion)"
    }
}
