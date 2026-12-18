import SwiftUI
import Network
import CoreBluetooth
import CoreTelephony
import CoreNFC

final class NetworkModel: ObservableObject {
    @Published var status = "Đang kiểm tra"
    @Published var interfaces = "—"
    private let monitor = NWPathMonitor()
    func start() {
        monitor.pathUpdateHandler = { [weak self] path in
            DispatchQueue.main.async {
                self?.status = path.status == .satisfied ? "Có mạng" : "Không có mạng"
                var names: [String] = []
                if path.usesInterfaceType(.wifi) { names.append("Wi-Fi") }
                if path.usesInterfaceType(.cellular) { names.append("Di động") }
                if path.usesInterfaceType(.wiredEthernet) { names.append("Có dây") }
                if path.usesInterfaceType(.other) { names.append("Khác (VPN)") }
                self?.interfaces = names.isEmpty ? "Không có" : names.joined(separator: ", ")
            }
        }
        monitor.start(queue: DispatchQueue(label: "nvd.doctor.network"))
    }
    func stop() { monitor.cancel() }
}

struct NetworkView: View {
    @StateObject private var model = NetworkModel()
    var body: some View {
        List {
            Section("Wi-Fi / mạng") {
                InfoRow(label: "Trạng thái mạng", value: model.status)
                InfoRow(label: "Đường mạng đang dùng", value: model.interfaces)
                Text("Bật Wi-Fi, nối một mạng rồi quay lại màn này. Hiện Wi-Fi trong đường mạng đang dùng là đạt. Tên mạng Wi-Fi (SSID) iOS không cấp cho app thường nếu không có quyền vị trí và entitlement riêng.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            Section("Mạng di động") {
                InfoRow(label: "Công nghệ sóng", value: radioText)
                InfoRow(label: "Nhà mạng", value: carrierText)
                Text("Thông tin nhà mạng iOS cấp rất hạn chế cho app thường, nhiều máy hiện Không lấy được. Kiểm tra thực tế bằng cách tắt Wi-Fi, mở trang web qua 4G/5G.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            Section("Kết quả Wi-Fi") { ResultButtons(id: "conn-wifi") }
            Section("Kết quả mạng di động") { ResultButtons(id: "conn-cellular") }
        }
        .navigationTitle("Kết nối mạng")
        .onAppear { model.start() }
        .onDisappear { model.stop() }
    }
    private var radioText: String {
        let info = CTTelephonyNetworkInfo()
        guard let tech = info.serviceCurrentRadioAccessTechnology?.values.first else { return "Không lấy được" }
        switch tech {
        case CTRadioAccessTechnologyLTE: return "4G LTE"
        case CTRadioAccessTechnologyNR, CTRadioAccessTechnologyNRNSA: return "5G"
        case CTRadioAccessTechnologyWCDMA, CTRadioAccessTechnologyHSDPA, CTRadioAccessTechnologyHSUPA: return "3G"
        case CTRadioAccessTechnologyGPRS, CTRadioAccessTechnologyEdge: return "2G"
        default: return tech
        }
    }
    private var carrierText: String {
        let info = CTTelephonyNetworkInfo()
        let names = info.serviceSubscriberCellularProviders?.values.compactMap { $0.carrierName } ?? []
        return names.isEmpty ? "Không lấy được" : names.joined(separator: ", ")
    }
}

final class BluetoothModel: NSObject, ObservableObject, CBCentralManagerDelegate {
    @Published var stateText = "Đang kiểm tra"
    @Published var devices: [String] = []
    @Published var scanning = false
    private var central: CBCentralManager?
    private var seen = Set<UUID>()

    func start() {
        if central == nil { central = CBCentralManager(delegate: self, queue: nil) }
    }
    func scan() {
        guard let central, central.state == .poweredOn else { return }
        devices = []
        seen = []
        scanning = true
        central.scanForPeripherals(withServices: nil, options: [CBCentralManagerScanOptionAllowDuplicatesKey: false])
        DispatchQueue.main.asyncAfter(deadline: .now() + 15) { [weak self] in self?.stopScan() }
    }
    func stopScan() {
        central?.stopScan()
        scanning = false
    }
    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        switch central.state {
        case .poweredOn: stateText = "Bluetooth đang bật"
        case .poweredOff: stateText = "Bluetooth đang tắt"
        case .unauthorized:
            stateText = RuntimeEnvironment.isLiveContainer
                ? "Chưa cấp quyền Bluetooth cho LiveContainer"
                : "Chưa cấp quyền Bluetooth"
        case .unsupported: stateText = "Máy không hỗ trợ Bluetooth"
        case .resetting: stateText = "Bluetooth đang khởi động lại"
        default: stateText = "Không rõ"
        }
    }
    func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral,
                        advertisementData: [String: Any], rssi RSSI: NSNumber) {
        guard !seen.contains(peripheral.identifier) else { return }
        seen.insert(peripheral.identifier)
        let name = peripheral.name ?? (advertisementData[CBAdvertisementDataLocalNameKey] as? String) ?? "Thiết bị không tên"
        devices.append("\(name) · sóng \(RSSI.intValue) dBm")
    }
}

struct BluetoothView: View {
    @StateObject private var model = BluetoothModel()
    var body: some View {
        List {
            Section("Bluetooth") {
                InfoRow(label: "Trạng thái", value: model.stateText)
                Button(model.scanning ? "Đang quét…" : "Quét thiết bị gần (15 giây)") { model.scan() }
                    .disabled(model.scanning)
                Text("Quét thấy thiết bị Bluetooth xung quanh là đạt. Bật/tắt Bluetooth trong Cài đặt rồi quay lại để kiểm tra trạng thái đổi theo.")
                    .font(.footnote).foregroundStyle(.secondary)
                LiveContainerNote(text: "Quyền Bluetooth trong LiveContainer theo app chủ LiveContainer. Quét không ra thiết bị thì cấp quyền Bluetooth cho LiveContainer, hoặc cài thẳng để test mục này.")
            }
            if !model.devices.isEmpty {
                Section("Thiết bị tìm thấy (\(model.devices.count))") {
                    ForEach(model.devices, id: \.self) { Text($0) }
                }
            }
            Section { ResultButtons(id: "conn-bluetooth") }
        }
        .navigationTitle("Bluetooth")
        .onAppear { model.start() }
        .onDisappear { model.stopScan() }
    }
}

final class NFCModel: NSObject, ObservableObject, NFCNDEFReaderSessionDelegate {
    @Published var status = "Chưa đọc"
    @Published var supported = NFCNDEFReaderSession.readingAvailable
    private var session: NFCNDEFReaderSession?

    func start() {
        if RuntimeEnvironment.isLiveContainer {
            status = RuntimeEnvironment.unavailableText("NFC")
            return
        }
        guard supported else { status = "Máy không hỗ trợ đọc NFC"; return }
        session = NFCNDEFReaderSession(delegate: self, queue: nil, invalidateAfterFirstRead: true)
        session?.alertMessage = "Đưa thẻ NFC lại gần mặt lưng phía trên của máy"
        session?.begin()
        status = "Đang chờ thẻ…"
    }
    func readerSession(_ session: NFCNDEFReaderSession, didDetectNDEFs messages: [NFCNDEFMessage]) {
        var texts: [String] = []
        for message in messages {
            for record in message.records {
                if let s = String(data: record.payload, encoding: .utf8) {
                    texts.append(s)
                }
            }
        }
        DispatchQueue.main.async {
            self.status = texts.isEmpty ? "Đọc được thẻ nhưng không có nội dung chữ" : "Đọc được: \(texts.joined(separator: " · "))"
        }
    }
    func readerSession(_ session: NFCNDEFReaderSession, didInvalidateWithError error: Error) {
        DispatchQueue.main.async {
            if self.status == "Đang chờ thẻ…" {
                self.status = "Phiên đọc kết thúc: \(error.localizedDescription)"
            }
        }
    }
}

struct NFCView: View {
    @StateObject private var model = NFCModel()
    var body: some View {
        List {
            Section("NFC") {
                InfoRow(label: "Hỗ trợ đọc thẻ", value: model.supported ? "Có" : "Không")
                InfoRow(label: "Trạng thái", value: RuntimeEnvironment.isLiveContainer ? RuntimeEnvironment.unavailableText("NFC") : model.status)
                Button("Đọc thẻ NFC") { model.start() }
                    .disabled(!model.supported || RuntimeEnvironment.isLiveContainer)
                LiveContainerNote(text: "Entitlement NFC của app khách không được cấp trong LiveContainer nên mục này không test được tại đây.")
                Text("Đưa thẻ NFC, thẻ ngân hàng không tiếp xúc hoặc hộ chiếu gắn chip lại gần mặt lưng phía trên. Đọc được nội dung là đạt. Lưu ý: đọc NFC cần entitlement riêng khi ký app, bản ký Apple ID thường có thể bị iOS từ chối phiên đọc.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            Section { ResultButtons(id: "conn-nfc") }
        }
        .navigationTitle("NFC")
    }
}
