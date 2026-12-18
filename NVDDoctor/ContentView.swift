import SwiftUI

struct ContentView: View {
    @EnvironmentObject var store: ResultsStore
    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack {
                        Image(systemName: "stethoscope")
                            .font(.largeTitle).foregroundStyle(.green)
                        VStack(alignment: .leading) {
                            Text("NVD Doctor").font(.title2.bold())
                            Text(DeviceInfo.summaryLine()).font(.caption).foregroundStyle(.secondary)
                            Text(RuntimeEnvironment.statusLine)
                                .font(.caption)
                                .foregroundStyle(RuntimeEnvironment.isLiveContainer ? .orange : .secondary)
                            Text("Đạt \(store.passCount)/\(allTests.count) · Không đạt \(store.failCount)")
                                .font(.caption)
                        }
                    }
                    NavigationLink("Kiểm tra tổng thể (tự động)") { AutoCheckView() }
                    NavigationLink("Kiểm tra linh kiện chính hãng") { GenuinePartsView() }
                    NavigationLink("Tổng kết và xuất báo cáo") { SummaryView() }
                    NavigationLink("Nâng cao (sandbox): trạng thái lõi") { AdvancedHomeView() }
                }
                ForEach(groupedTests, id: \.0) { group, items in
                    Section(group) {
                        ForEach(items) { item in
                            NavigationLink {
                                destination(for: item.id)
                            } label: {
                                HStack {
                                    Text(item.title)
                                    Spacer()
                                    statusIcon(store.get(item.id))
                                }
                            }
                        }
                    }
                }
                Section("Giới hạn của app thường") {
                    Text("Các mục sau không kiểm tra được bằng app thường (iOS không cấp API): sức khỏe pin theo phần trăm chai, True Tone, cảm biến ánh sáng, chi tiết phần cứng Face ID. App không hiển thị kết quả suy đoán cho các mục này.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Kiểm tra máy")
        }
    }

    private var groupedTests: [(String, [TestItem])] {
        var order: [String] = []
        var dict: [String: [TestItem]] = [:]
        for t in allTests {
            if dict[t.group] == nil { order.append(t.group) }
            dict[t.group, default: []].append(t)
        }
        return order.map { ($0, dict[$0] ?? []) }
    }

    @ViewBuilder
    private func statusIcon(_ r: TestResult) -> some View {
        switch r {
        case .pass: Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
        case .fail: Image(systemName: "xmark.circle.fill").foregroundStyle(.red)
        case .untested: Image(systemName: "circle").foregroundStyle(.gray)
        }
    }

    @ViewBuilder
    private func destination(for id: String) -> some View {
        switch id {
        case "overview": OverviewView()
        case "genuine-parts": GenuinePartsView()
        case "screen-color": ColorTestView()
        case "screen-touch": TouchGridView()
        case "screen-multitouch": MultiTouchView()
        case "biometrics": BiometricsView()
        case "camera-back": CameraTestView(position: .back, testID: "camera-back")
        case "camera-front": CameraTestView(position: .front, testID: "camera-front")
        case "audio-speaker": SpeakerTestView(earpiece: false)
        case "audio-earpiece": SpeakerTestView(earpiece: true)
        case "audio-mic": MicTestView()
        case "vibration": VibrationView()
        case "sensors-motion": MotionView()
        case "sensors-compass": CompassView()
        case "sensors-pressure": PressureView()
        case "sensors-gps": GPSView()
        case "sensors-proximity": ProximityView()
        case "conn-wifi", "conn-cellular": NetworkView()
        case "conn-bluetooth": BluetoothView()
        case "conn-nfc": NFCView()
        case "buttons-volume": VolumeButtonsView()
        case "buttons-manual": ManualButtonsView()
        case "charging": ChargingView()
        case "adv-logs": CrashLogView()
        case "adv-containers": ContainerSizesView()
        case "adv-gestalt": MobileGestaltView()
        default: OverviewView()
        }
    }
}

struct SummaryView: View {
    @EnvironmentObject var store: ResultsStore
    var body: some View {
        List {
            Section("Tổng kết") {
                InfoRow(label: "Đạt", value: "\(store.passCount)/\(allTests.count)")
                InfoRow(label: "Không đạt", value: "\(store.failCount)")
                InfoRow(label: "Chưa test", value: "\(allTests.count - store.passCount - store.failCount)")
            }
            ForEach(allTests) { t in
                HStack {
                    Text(t.title)
                    Spacer()
                    Text(store.get(t.id).rawValue)
                        .foregroundStyle(store.get(t.id) == .pass ? .green : (store.get(t.id) == .fail ? .red : .secondary))
                }
            }
            Section {
                ShareLink(item: store.reportText()) {
                    Label("Xuất báo cáo qua Share Sheet", systemImage: "square.and.arrow.up")
                }
            }
        }
        .navigationTitle("Tổng kết")
    }
}
