import SwiftUI
import AVFoundation
import AudioToolbox

final class CameraModel: NSObject, ObservableObject, AVCapturePhotoCaptureDelegate {
    @Published var authorized = false
    @Published var captured: UIImage?
    @Published var torchOn = false
    @Published var zoom: CGFloat = 1.0
    @Published var errorText: String?
    let session = AVCaptureSession()
    private var device: AVCaptureDevice?
    private let photoOutput = AVCapturePhotoOutput()
    private let position: AVCaptureDevice.Position

    init(position: AVCaptureDevice.Position) {
        self.position = position
        super.init()
    }

    func start() {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            authorized = true; configure()
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
                DispatchQueue.main.async {
                    self?.authorized = granted
                    if granted { self?.configure() }
                }
            }
        default:
            errorText = RuntimeEnvironment.isLiveContainer
                ? "Chưa cấp quyền camera cho LiveContainer. Vào Cài đặt cấp quyền camera cho LiveContainer rồi mở lại, hoặc cài thẳng để test mục này."
                : "Chưa cấp quyền camera. Vào Cài đặt cấp quyền rồi mở lại."
        }
    }

    private func configure() {
        guard !session.isRunning else { return }
        session.beginConfiguration()
        session.sessionPreset = .photo
        guard let dev = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: position),
              let input = try? AVCaptureDeviceInput(device: dev),
              session.canAddInput(input) else {
            errorText = "Không tìm thấy camera \(position == .back ? "sau" : "trước")."
            session.commitConfiguration()
            return
        }
        device = dev
        session.addInput(input)
        if session.canAddOutput(photoOutput) { session.addOutput(photoOutput) }
        session.commitConfiguration()
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in self?.session.startRunning() }
    }

    func stop() {
        if session.isRunning { session.stopRunning() }
        setTorch(false)
    }

    func capture() {
        guard session.isRunning, photoOutput.connection(with: .video) != nil else {
            errorText = "Camera chưa sẵn sàng để chụp. Kiểm tra quyền camera rồi mở lại mục này."
            return
        }
        photoOutput.capturePhoto(with: AVCapturePhotoSettings(), delegate: self)
    }

    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        guard let data = photo.fileDataRepresentation(), let image = UIImage(data: data) else { return }
        DispatchQueue.main.async { self.captured = image }
    }

    func setTorch(_ on: Bool) {
        guard let dev = device, dev.hasTorch else { return }
        try? dev.lockForConfiguration()
        dev.torchMode = on ? .on : .off
        dev.unlockForConfiguration()
        torchOn = on
    }

    func setZoom(_ value: CGFloat) {
        guard let dev = device else { return }
        let clamped = min(max(value, 1.0), dev.activeFormat.videoMaxZoomFactor)
        try? dev.lockForConfiguration()
        dev.videoZoomFactor = clamped
        dev.unlockForConfiguration()
        zoom = clamped
    }

    func focus(at point: CGPoint) {
        guard let dev = device, dev.isFocusPointOfInterestSupported else { return }
        try? dev.lockForConfiguration()
        dev.focusPointOfInterest = point
        dev.focusMode = .autoFocus
        if dev.isExposurePointOfInterestSupported {
            dev.exposurePointOfInterest = point
            dev.exposureMode = .autoExpose
        }
        dev.unlockForConfiguration()
    }

    var hasTorch: Bool { device?.hasTorch ?? false }
    var maxZoom: CGFloat { device?.activeFormat.videoMaxZoomFactor ?? 1 }
}

struct CameraPreview: UIViewRepresentable {
    let session: AVCaptureSession
    var onTap: (CGPoint) -> Void
    func makeUIView(context: Context) -> PreviewView {
        let v = PreviewView()
        v.previewLayer.session = session
        v.previewLayer.videoGravity = .resizeAspectFill
        v.onTap = onTap
        return v
    }
    func updateUIView(_ uiView: PreviewView, context: Context) { uiView.onTap = onTap }
    final class PreviewView: UIView {
        var onTap: ((CGPoint) -> Void)?
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var previewLayer: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
            guard let t = touches.first else { return }
            let p = t.location(in: self)
            onTap?(previewLayer.captureDevicePointConverted(fromLayerPoint: p))
        }
    }
}

struct CameraTestView: View {
    let position: AVCaptureDevice.Position
    let testID: String
    @StateObject private var model: CameraModel
    init(position: AVCaptureDevice.Position, testID: String) {
        self.position = position
        self.testID = testID
        _model = StateObject(wrappedValue: CameraModel(position: position))
    }
    var body: some View {
        VStack(spacing: 12) {
            if let err = model.errorText {
                Text(err).foregroundStyle(.red).padding()
            }
            CameraPreview(session: model.session) { model.focus(at: $0) }
                .frame(maxHeight: .infinity)
                .cornerRadius(12)
                .padding(.horizontal)
            Text("Chạm vào hình để lấy nét. Kiểm tra độ nét, đốm đen, rung hình.")
                .font(.footnote).foregroundStyle(.secondary)
            LiveContainerNote(text: "Quyền camera trong LiveContainer theo app chủ LiveContainer. Hình không lên thì cấp quyền camera cho LiveContainer, hoặc cài thẳng để test mục này.")
                .padding(.horizontal)
            HStack {
                Text("Zoom \(String(format: "%.1f", model.zoom))x")
                Slider(value: Binding(get: { Double(model.zoom) }, set: { model.setZoom(CGFloat($0)) }),
                       in: 1...Double(max(model.maxZoom, 1.01)))
            }.padding(.horizontal)
            HStack(spacing: 12) {
                Button("Chụp thử") { model.capture() }
                    .buttonStyle(.borderedProminent)
                if model.hasTorch {
                    Button(model.torchOn ? "Tắt đèn flash" : "Bật đèn flash") {
                        model.setTorch(!model.torchOn)
                    }.buttonStyle(.bordered)
                }
                if let img = model.captured {
                    Image(uiImage: img).resizable().scaledToFill()
                        .frame(width: 56, height: 56).cornerRadius(8).clipped()
                }
            }
            ResultButtons(id: testID).padding(.horizontal)
        }
        .navigationTitle(position == .back ? "Camera sau" : "Camera trước")
        .onAppear { model.start() }
        .onDisappear { model.stop() }
    }
}

// MARK: - Âm thanh

enum TonePlayer {
    static var player: AVAudioPlayer?
    static func playTone(earpiece: Bool) {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playAndRecord, mode: .default, options: earpiece ? [] : [.defaultToSpeaker])
        try? session.setActive(true)
        try? session.overrideOutputAudioPort(earpiece ? .none : .speaker)
        let data = sineWAV(frequency: 880, seconds: 2.0)
        player = try? AVAudioPlayer(data: data)
        player?.play()
    }
    static func sineWAV(frequency: Double, seconds: Double) -> Data {
        let sampleRate = 44100
        let count = Int(Double(sampleRate) * seconds)
        var samples = [Int16]()
        for i in 0..<count {
            let t = Double(i) / Double(sampleRate)
            samples.append(Int16(sin(2 * Double.pi * frequency * t) * 16000))
        }
        var data = Data()
        let byteCount = count * 2
        func appendString(_ s: String) { data.append(s.data(using: .ascii)!) }
        func appendU32(_ v: UInt32) { var x = v.littleEndian; data.append(Data(bytes: &x, count: 4)) }
        func appendU16(_ v: UInt16) { var x = v.littleEndian; data.append(Data(bytes: &x, count: 2)) }
        appendString("RIFF"); appendU32(UInt32(36 + byteCount)); appendString("WAVE")
        appendString("fmt "); appendU32(16); appendU16(1); appendU16(1)
        appendU32(UInt32(sampleRate)); appendU32(UInt32(sampleRate * 2)); appendU16(2); appendU16(16)
        appendString("data"); appendU32(UInt32(byteCount))
        samples.withUnsafeBufferPointer { data.append(Data(buffer: $0)) }
        return data
    }
}

struct SpeakerTestView: View {
    let earpiece: Bool
    var body: some View {
        List {
            Section(earpiece ? "Loa thoại" : "Loa ngoài") {
                Text(earpiece
                     ? "Bấm phát tiếng, áp tai vào loa thoại phía trên màn hình. Nghe rõ, không rè là đạt."
                     : "Bấm phát tiếng qua loa ngoài. Nghe rõ, không rè, không mất tiếng là đạt.")
                    .font(.footnote).foregroundStyle(.secondary)
                Button("Phát tiếng kiểm tra") { TonePlayer.playTone(earpiece: earpiece) }
            }
            Section { ResultButtons(id: earpiece ? "audio-earpiece" : "audio-speaker") }
        }
        .navigationTitle(earpiece ? "Loa thoại" : "Loa ngoài")
    }
}

final class MicModel: NSObject, ObservableObject, AVAudioRecorderDelegate {
    @Published var recording = false
    @Published var level: Float = -160
    @Published var hasRecording = false
    @Published var errorText: String?
    private var recorder: AVAudioRecorder?
    private var player: AVAudioPlayer?
    private var timer: Timer?
    private let url = FileManager.default.temporaryDirectory.appendingPathComponent("nvd-doctor-mic.m4a")

    func toggleRecord() {
        if recording { stopRecord(); return }
        AVAudioSession.sharedInstance().requestRecordPermission { [weak self] granted in
            DispatchQueue.main.async {
                guard let self else { return }
                guard granted else {
                    self.errorText = RuntimeEnvironment.isLiveContainer
                        ? "Chưa cấp quyền micro cho LiveContainer. Vào Cài đặt cấp quyền micro cho LiveContainer rồi thử lại, hoặc cài thẳng để test mục này."
                        : "Chưa cấp quyền micro."
                    return
                }
                self.startRecord()
            }
        }
    }
    private func startRecord() {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker])
        try? session.setActive(true)
        let settings: [String: Any] = [
            AVFormatIDKey: Int(kAudioFormatMPEG4AAC),
            AVSampleRateKey: 44100,
            AVNumberOfChannelsKey: 1,
            AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue,
        ]
        recorder = try? AVAudioRecorder(url: url, settings: settings)
        guard let recorder else {
            errorText = RuntimeEnvironment.isLiveContainer
                ? "Không ghi âm được trong LiveContainer. Cài thẳng để test mục này."
                : "Không khởi tạo được bộ ghi âm."
            return
        }
        recorder.isMeteringEnabled = true
        guard recorder.record() else {
            errorText = RuntimeEnvironment.isLiveContainer
                ? "Không ghi âm được trong LiveContainer. Cài thẳng để test mục này."
                : "Không bắt đầu ghi âm được."
            return
        }
        recording = true
        timer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
            self?.recorder?.updateMeters()
            self?.level = self?.recorder?.averagePower(forChannel: 0) ?? -160
        }
    }
    private func stopRecord() {
        recorder?.stop()
        recording = false
        hasRecording = true
        timer?.invalidate()
    }
    func playBack() {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .default)
        try? session.setActive(true)
        player = try? AVAudioPlayer(contentsOf: url)
        player?.play()
    }
}

struct MicTestView: View {
    @StateObject private var model = MicModel()
    var body: some View {
        List {
            Section("Micro") {
                if let err = model.errorText { Text(err).foregroundStyle(.red) }
                InfoRow(label: "Mức âm", value: model.recording ? "\(Int(model.level)) dB" : "—")
                ProgressView(value: Double(max(0, (model.level + 60) / 60)))
                Button(model.recording ? "Dừng ghi" : "Bắt đầu ghi") { model.toggleRecord() }
                if model.hasRecording {
                    Button("Phát lại bản ghi") { model.playBack() }
                }
                Text("Nói vài câu khi ghi, sau đó phát lại. Nghe rõ tiếng, không rè, không mất đoạn là đạt.")
                    .font(.footnote).foregroundStyle(.secondary)
                LiveContainerNote(text: "Quyền micro trong LiveContainer theo app chủ LiveContainer. Ghi không được thì cấp quyền micro cho LiveContainer, hoặc cài thẳng để test mục này.")
            }
            Section { ResultButtons(id: "audio-mic") }
        }
        .navigationTitle("Micro")
    }
}

struct VibrationView: View {
    var body: some View {
        List {
            Section("Rung") {
                Button("Rung thử") {
                    AudioServicesPlaySystemSound(kSystemSoundID_Vibrate)
                    UINotificationFeedbackGenerator().notificationOccurred(.success)
                }
                Text("Máy rung rõ, không kêu rè là đạt. Nhớ tắt chế độ im lặng nếu không thấy rung.")
                    .font(.footnote).foregroundStyle(.secondary)
                LiveContainerNote(text: "Trong LiveContainer, lệnh rung có thể bị app chủ chặn. Bấm không thấy rung thì cài thẳng để test mục này.")
            }
            Section { ResultButtons(id: "vibration") }
        }
        .navigationTitle("Rung")
    }
}
