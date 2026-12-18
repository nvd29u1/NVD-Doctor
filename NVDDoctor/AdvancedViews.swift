import SwiftUI

// Module nâng cao (sandbox) — chỉ đọc, không ghi/xoá file hệ thống,
// tuyệt đối không đụng Accounts/iCloud.
//
// Trạng thái tích hợp lõi trong bản này:
// - hotd0g: CHƯA tích hợp mã lõi (xem NOTES.md). Giao diện đọc log/container
//   đã sẵn sàng: nếu tiến trình được cấp quyền truy cập (vd ký kèm
//   entitlement đặc biệt) thì liệt kê được ngay, không thì báo không khả dụng.
// - worse_query / evenworse_query: mới ở mức dò/thử đọc MobileGestalt và
//   kiểm tra App Group, chưa tích hợp mã lõi.

enum SandboxCore {
    static var iosVersion: (Int, Int) {
        let v = UIDevice.current.systemVersion.split(separator: ".").compactMap { Int($0) }
        return (v.first ?? 0, v.count > 1 ? v[1] : 0)
    }
    static var appGroupAvailable: Bool {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: "group.com.NVD.doctor") != nil
    }
    static var hotd0gInRange: Bool {
        let (maj, min) = iosVersion
        if maj < 15 { return false }
        if maj > 27 { return false }
        if maj == 27 && min > 3 { return false }
        return true
    }
    static var worseQueryInRange: Bool {
        let (maj, min) = iosVersion
        if maj == 26 { return true }
        if maj == 27 && min <= 3 { return true }
        return false
    }
}

struct AdvancedHomeView: View {
    var body: some View {
        List {
            if RuntimeEnvironment.isLiveContainer {
                Section("LiveContainer") {
                    Text("Module nâng cao (sandbox) không khả dụng trong LiveContainer: app khách không được cấp App Group và entitlement riêng, app không thử chạy lõi tại đây. Cài thẳng để dùng module này.")
                        .font(.footnote).foregroundStyle(.orange)
                }
            }
            Section("Trạng thái lõi sandbox") {
                InfoRow(label: "iOS hiện tại", value: UIDevice.current.systemVersion)
                InfoRow(label: "App Group group.com.NVD.doctor",
                        value: SandboxCore.appGroupAvailable ? "Có (ký đúng App Group)" : "Không (ký thiếu App Group)")
                VStack(alignment: .leading, spacing: 4) {
                    Text("hotd0g (iOS 15.0–27.3 RC)").bold()
                    Text(SandboxCore.hotd0gInRange
                         ? "Máy nằm trong vùng iOS hỗ trợ, nhưng mã lõi chưa được tích hợp trong bản này. Mục đọc log/container bên dưới chỉ hoạt động nếu tiến trình đã có quyền truy cập."
                         : "Không khả dụng trên máy này: iOS ngoài vùng 15.0–27.3 RC.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text("worse_query (iOS 26.0–27.3 beta 1)").bold()
                    Text(SandboxCore.worseQueryInRange
                         ? "Máy nằm trong vùng iOS hỗ trợ. Bản này mới dò/thử đọc MobileGestalt, chưa tích hợp mã lõi."
                         : "Không khả dụng trên máy này: iOS ngoài vùng 26.0–27.3 beta 1.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text("evenworse_query (PoC, cần App Group)").bold()
                    Text(SandboxCore.appGroupAvailable
                         ? "Có App Group. Bản này mới dò/thử đọc SystemGroup, chưa tích hợp mã lõi PoC."
                         : "Không khả dụng trên máy này: ký thiếu App Group nên lõi PoC không chạy được.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                Text("Module này chỉ đọc. Không ghi, không xoá file hệ thống, không đụng Accounts/iCloud. Không có lõi khả dụng thì các mục test thường vẫn chạy bình thường.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            Section("Chức năng nâng cao") {
                NavigationLink("Log panic / crash") { CrashLogView() }
                NavigationLink("Dung lượng + cache từng app") { ContainerSizesView() }
                NavigationLink("Thông tin máy thật (MobileGestalt)") { MobileGestaltView() }
            }
            .disabled(RuntimeEnvironment.isLiveContainer)
        }
        .navigationTitle("Nâng cao (sandbox)")
    }
}

private struct LogFile: Identifiable {
    let id = UUID()
    let name: String
    let path: String
    let size: Int64
    let date: Date?
}

struct CrashLogView: View {
    @State private var logs: [LogFile] = []
    @State private var errorText: String?
    @State private var selected: LogFile?
    @State private var content = ""

    private let roots = [
        "/var/mobile/Library/Logs/CrashReporter",
        "/var/mobile/Library/Logs",
        "/private/var/mobile/Library/Logs/CrashReporter",
        "/private/var/mobile/Library/Logs",
    ]

    var body: some View {
        List {
            if let err = errorText {
                Section {
                    Text(err).foregroundStyle(.secondary)
                }
            }
            ForEach(logs) { log in
                Button {
                    selected = log
                    content = readContent(log.path)
                } label: {
                    VStack(alignment: .leading) {
                        Text(log.name).font(.footnote).lineLimit(2)
                        Text("\(log.date.map { DateFormatter.localizedString(from: $0, dateStyle: .short, timeStyle: .short) } ?? "—") · \(ByteCountFormatter.string(fromByteCount: log.size, countStyle: .file))")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            Section { ResultButtons(id: "adv-logs") }
        }
        .navigationTitle("Log panic / crash")
        .onAppear { load() }
        .sheet(item: $selected) { log in
            NavigationStack {
                ScrollView {
                    Text(content).font(.system(.caption, design: .monospaced))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding()
                }
                .navigationTitle(log.name)
                .navigationBarTitleDisplayMode(.inline)
            }
        }
    }

    private func load() {
        if RuntimeEnvironment.isLiveContainer {
            logs = []
            errorText = "Module nâng cao không khả dụng trong LiveContainer, cài thẳng để test mục này."
            return
        }
        var found: [LogFile] = []
        var seen = Set<String>()
        for root in roots {
            guard let items = try? FileManager.default.contentsOfDirectory(atPath: root) else { continue }
            for name in items {
                let path = root + "/" + name
                if seen.contains(name) { continue }
                var isDir: ObjCBool = false
                guard FileManager.default.fileExists(atPath: path, isDirectory: &isDir), !isDir.boolValue else { continue }
                let attrs = try? FileManager.default.attributesOfItem(atPath: path)
                seen.insert(name)
                found.append(LogFile(name: name, path: path,
                                     size: (attrs?[.size] as? NSNumber)?.int64Value ?? 0,
                                     date: attrs?[.modificationDate] as? Date))
            }
        }
        logs = found.sorted { ($0.date ?? .distantPast) > ($1.date ?? .distantPast) }
        if logs.isEmpty {
            errorText = "Không khả dụng trên máy này: chưa đọc được thư mục log hệ thống. Cần lõi sandbox được tích hợp và cấp quyền truy cập mới liệt kê được log panic/crash."
        }
    }

    private func readContent(_ path: String) -> String {
        guard let handle = FileHandle(forReadingAtPath: path) else { return "Không mở được file." }
        defer { try? handle.close() }
        let data = handle.readData(ofLength: 200_000)
        return String(data: data, encoding: .utf8) ?? "Nội dung không phải văn bản UTF-8."
    }
}

private struct AppContainerInfo: Identifiable {
    let id = UUID()
    let bundleID: String
    let size: Int64
    let cacheSize: Int64
}

struct ContainerSizesView: View {
    @State private var apps: [AppContainerInfo] = []
    @State private var errorText: String?
    @State private var loading = false

    var body: some View {
        List {
            if loading { Section { ProgressView("Đang đo dung lượng…") } }
            if let err = errorText {
                Section { Text(err).foregroundStyle(.secondary) }
            }
            ForEach(apps) { app in
                VStack(alignment: .leading) {
                    Text(app.bundleID).font(.footnote).lineLimit(1)
                    Text("Tổng \(ByteCountFormatter.string(fromByteCount: app.size, countStyle: .file)) · Cache \(ByteCountFormatter.string(fromByteCount: app.cacheSize, countStyle: .file))")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            Section { ResultButtons(id: "adv-containers") }
        }
        .navigationTitle("Dung lượng từng app")
        .onAppear { load() }
    }

    private func load() {
        if RuntimeEnvironment.isLiveContainer {
            apps = []
            errorText = "Module nâng cao không khả dụng trong LiveContainer, cài thẳng để test mục này."
            return
        }
        guard apps.isEmpty, !loading else { return }
        loading = true
        DispatchQueue.global(qos: .userInitiated).async {
            let roots = ["/var/mobile/Containers/Data/Application",
                         "/private/var/mobile/Containers/Data/Application"]
            var result: [AppContainerInfo] = []
            for root in roots {
                guard let uuids = try? FileManager.default.contentsOfDirectory(atPath: root) else { continue }
                for uuid in uuids {
                    let dir = root + "/" + uuid
                    var bundleID = uuid
                    let metaPath = dir + "/.com.apple.mobile_container_manager.metadata.plist"
                    if let data = FileManager.default.contents(atPath: metaPath),
                       let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
                       let bid = plist["MCMMetadataIdentifier"] as? String {
                        bundleID = bid
                    }
                    let total = directorySize(dir)
                    let cache = directorySize(dir + "/Library/Caches")
                    result.append(AppContainerInfo(bundleID: bundleID, size: total, cacheSize: cache))
                }
                if !result.isEmpty { break }
            }
            DispatchQueue.main.async {
                loading = false
                apps = result.sorted { $0.size > $1.size }
                if apps.isEmpty {
                    errorText = "Không khả dụng trên máy này: chưa đọc được Containers của app khác. Cần lõi sandbox được tích hợp và cấp quyền truy cập mới đo được dung lượng từng app."
                }
            }
        }
    }

    private func directorySize(_ path: String) -> Int64 {
        guard let enumerator = FileManager.default.enumerator(atPath: path) else { return 0 }
        var total: Int64 = 0
        var count = 0
        for case let file as String in enumerator {
            count += 1
            if count > 20000 { break }
            let attrs = try? FileManager.default.attributesOfItem(atPath: path + "/" + file)
            total += (attrs?[.size] as? NSNumber)?.int64Value ?? 0
        }
        return total
    }
}

struct MobileGestaltView: View {
    @State private var rows: [(String, String)] = []
    @State private var errorText: String?

    private let paths = [
        "/var/containers/Shared/SystemGroup/systemgroup.com.apple.mobilegestaltcache/Library/Caches/com.apple.MobileGestalt.plist",
        "/private/var/containers/Shared/SystemGroup/systemgroup.com.apple.mobilegestaltcache/Library/Caches/com.apple.MobileGestalt.plist",
    ]
    private let wantedKeys = ["ProductType", "ProductVersion", "BuildVersion", "DeviceClass",
                              "HardwareModel", "RegionCode", "ModelNumber", "SerialNumber"]

    var body: some View {
        List {
            if let err = errorText {
                Section { Text(err).foregroundStyle(.secondary) }
            }
            ForEach(rows, id: \.0) { row in
                InfoRow(label: row.0, value: row.1)
            }
            Section { ResultButtons(id: "adv-gestalt") }
        }
        .navigationTitle("MobileGestalt")
        .onAppear { load() }
    }

    private func load() {
        if RuntimeEnvironment.isLiveContainer {
            rows = []
            errorText = "Module nâng cao không khả dụng trong LiveContainer, cài thẳng để test mục này."
            return
        }
        for path in paths {
            guard let data = FileManager.default.contents(atPath: path),
                  let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
            else { continue }
            var found: [(String, String)] = []
            func search(_ dict: [String: Any]) {
                for (k, v) in dict {
                    if wantedKeys.contains(k), let s = v as? String {
                        found.append((k, s))
                    } else if let sub = v as? [String: Any] {
                        search(sub)
                    }
                }
            }
            search(plist)
            if !found.isEmpty {
                rows = found
                return
            }
        }
        errorText = "Không chạm được MobileGestalt/SystemGroup trên máy này bằng quyền hiện tại. worse_query/evenworse_query mới ở mức dò/thử trong bản này, chưa tích hợp mã lõi, nên app không hiển thị thông tin suy đoán."
    }
}
