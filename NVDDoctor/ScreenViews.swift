import SwiftUI
import LocalAuthentication

struct ColorTestView: View {
    @State private var index: Int? = nil
    private let colors: [(String, Color)] = [
        ("Đỏ", .red), ("Xanh lá", .green), ("Xanh dương", .blue),
        ("Trắng", .white), ("Đen", .black), ("Xám", .gray),
    ]
    var body: some View {
        List {
            Section("Màu đơn sắc toàn màn") {
                Text("Chạm một màu để hiển thị toàn màn hình. Kiểm tra điểm chết, ám màu, vệt sáng. Chạm vào màn hình để chuyển màu tiếp theo, chạm giữ để thoát.")
                    .font(.footnote).foregroundStyle(.secondary)
                ForEach(Array(colors.enumerated()), id: \.offset) { i, c in
                    Button(c.0) { index = i }
                }
            }
            Section("Độ sáng") {
                InfoRow(label: "Độ sáng hiện tại", value: "\(Int(UIScreen.main.brightness * 100))%")
                Button("Tăng sáng tối đa để kiểm tra") { UIScreen.main.brightness = 1.0 }
            }
            Section { ResultButtons(id: "screen-color") }
        }
        .navigationTitle("Màu đơn sắc")
        .fullScreenCover(item: Binding(
            get: { index.map { ColorIndex(value: $0) } },
            set: { index = $0?.value }
        )) { item in
            ZStack {
                colors[item.value].1.ignoresSafeArea()
                Text(colors[item.value].0)
                    .foregroundStyle(item.value == 3 ? .black : .white)
                    .font(.headline)
            }
            .onTapGesture {
                if item.value + 1 < colors.count { index = item.value + 1 } else { index = nil }
            }
            .onLongPressGesture { index = nil }
        }
    }
}

private struct ColorIndex: Identifiable { let value: Int; var id: Int { value } }

struct TouchGridView: View {
    @State private var points: [CGPoint] = []
    var body: some View {
        VStack {
            Text("Vẽ ngón tay khắp màn hình, đặc biệt các góc và mép. Vùng nào không vẽ được là vùng cảm ứng chết.")
                .font(.footnote).foregroundStyle(.secondary).padding(.horizontal)
            GeometryReader { geo in
                ZStack {
                    gridLines(size: geo.size)
                    Path { path in
                        guard let first = points.first else { return }
                        path.move(to: first)
                        for p in points.dropFirst() { path.addLine(to: p) }
                    }
                    .stroke(Color.green, lineWidth: 3)
                }
                .background(Color.black.opacity(0.05))
                .gesture(DragGesture(minimumDistance: 0).onChanged { points.append($0.location) })
            }
            HStack {
                Button("Xóa nét vẽ") { points = [] }
                Spacer()
                Text("Số điểm đã vẽ: \(points.count)").font(.caption)
            }.padding(.horizontal)
            ResultButtons(id: "screen-touch").padding(.horizontal)
        }
        .navigationTitle("Cảm ứng vẽ lưới")
    }
    private func gridLines(size: CGSize) -> some View {
        Path { path in
            let step: CGFloat = 44
            var x: CGFloat = 0
            while x <= size.width { path.move(to: CGPoint(x: x, y: 0)); path.addLine(to: CGPoint(x: x, y: size.height)); x += step }
            var y: CGFloat = 0
            while y <= size.height { path.move(to: CGPoint(x: 0, y: y)); path.addLine(to: CGPoint(x: size.width, y: y)); y += step }
        }
        .stroke(Color.gray.opacity(0.35), lineWidth: 0.5)
    }
}

struct MultiTouchView: View {
    @State private var current = 0
    @State private var maximum = 0
    var body: some View {
        VStack(spacing: 16) {
            Text("Đặt nhiều ngón tay cùng lúc lên vùng dưới. App đếm số điểm chạm đồng thời tối đa ghi nhận được.")
                .font(.footnote).foregroundStyle(.secondary).padding(.horizontal)
            InfoRow(label: "Đang chạm", value: "\(current) ngón").padding(.horizontal)
            InfoRow(label: "Tối đa ghi nhận", value: "\(maximum) ngón").padding(.horizontal)
            MultiTouchPad { count in
                current = count
                if count > maximum { maximum = count }
            }
            .frame(maxHeight: .infinity)
            .background(Color.black.opacity(0.05))
            Button("Đặt lại số tối đa") { maximum = 0 }
            ResultButtons(id: "screen-multitouch").padding(.horizontal)
        }
        .navigationTitle("Đa điểm chạm")
    }
}

private struct MultiTouchPad: UIViewRepresentable {
    var onChange: (Int) -> Void
    func makeUIView(context: Context) -> TouchView {
        let v = TouchView()
        v.isMultipleTouchEnabled = true
        v.onChange = onChange
        return v
    }
    func updateUIView(_ uiView: TouchView, context: Context) { uiView.onChange = onChange }
    final class TouchView: UIView {
        var onChange: ((Int) -> Void)?
        private var active = Set<ObjectIdentifier>()
        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
            touches.forEach { active.insert(ObjectIdentifier($0)) }; onChange?(active.count)
        }
        override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
            touches.forEach { active.remove(ObjectIdentifier($0)) }; onChange?(active.count)
        }
        override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
            touches.forEach { active.remove(ObjectIdentifier($0)) }; onChange?(active.count)
        }
    }
}

struct BiometricsView: View {
    @State private var status = "Chưa kiểm tra"
    var body: some View {
        List {
            Section("Sinh trắc học") {
                InfoRow(label: "Loại sinh trắc", value: biometryName)
                InfoRow(label: "Trạng thái", value: status)
                Button("Xác thực thử") { authenticate() }
                Text("Chi tiết phần cứng Face ID (camera hồng ngoại, cụm chiếu điểm) không kiểm tra được bằng app thường. App chỉ xác nhận hệ thống nhận diện và xác thực được hay không.")
                    .font(.footnote).foregroundStyle(.secondary)
                LiveContainerNote(text: "Trong LiveContainer, xác thực Face ID có thể bị iOS từ chối vì quyền thuộc app chủ. Xác thực không chạy thì cài thẳng để test mục này.")
            }
            Section { ResultButtons(id: "biometrics") }
        }
        .navigationTitle("Face ID / Touch ID")
    }
    private var biometryName: String {
        let ctx = LAContext()
        var err: NSError?
        _ = ctx.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &err)
        switch ctx.biometryType {
        case .faceID: return "Face ID"
        case .touchID: return "Touch ID"
        case .opticID: return "Optic ID"
        default: return "Không có hoặc chưa thiết lập"
        }
    }
    private func authenticate() {
        let ctx = LAContext()
        var err: NSError?
        guard ctx.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &err) else {
            status = RuntimeEnvironment.isLiveContainer
                ? "Không test được sinh trắc học trong LiveContainer (\(err?.localizedDescription ?? "không rõ")), cài thẳng để test mục này."
                : "Không dùng được: \(err?.localizedDescription ?? "không rõ")"
            return
        }
        ctx.evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, localizedReason: "Kiểm tra sinh trắc học") { ok, error in
            DispatchQueue.main.async {
                status = ok ? "Xác thực thành công" : "Xác thực thất bại: \(error?.localizedDescription ?? "")"
            }
        }
    }
}
