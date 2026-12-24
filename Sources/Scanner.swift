import SwiftUI
import AVFoundation

// MARK: - Barcode parsing

enum BarcodeParser {
    /// Turns any scanned payload (EAN/UPC, GS1 DataMatrix «Честный знак», GS1 Digital Link QR) into a GTIN.
    static func gtin(from raw: String) -> String? {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        for prefix in ["]d2", "]C1", "]Q3", "]e0", "\u{1D}", "\u{E8}"] where s.hasPrefix(prefix) {
            s.removeFirst(prefix.count)
        }
        // GS1 Digital Link: https://.../01/04600605003527/...
        if let r = s.range(of: #"/01/(\d{8,14})"#, options: .regularExpression) {
            let digits = s[r].dropFirst(4)
            return normalize(String(digits))
        }
        // GS1 element string (DataMatrix): 01 + 14 digits GTIN
        if s.hasPrefix("01"), s.count >= 16 {
            let g = String(s.dropFirst(2).prefix(14))
            if g.allSatisfy(\.isNumber), isValidGTIN(g) { return normalize(g) }
        }
        if s.allSatisfy(\.isNumber), (6...14).contains(s.count) {
            if s.count == 8, !isValidGTIN(s), let upca = expandUPCE(s), isValidGTIN(upca) {
                return upca
            }
            if [8, 12, 13, 14].contains(s.count) {
                return isValidGTIN(s) ? normalize(s) : nil
            }
            return s
        }
        return nil
    }

    /// UPC-E (8 digits: number system + 6 + check) → UPC-A (12 digits).
    static func expandUPCE(_ s: String) -> String? {
        let d = s.compactMap { $0.wholeNumberValue }
        guard d.count == 8, d[0] == 0 || d[0] == 1 else { return nil }
        let ns = d[0], x = Array(d[1...6]), check = d[7]
        var body: [Int]
        switch x[5] {
        case 0, 1, 2: body = [x[0], x[1], x[5], 0, 0, 0, 0, x[2], x[3], x[4]]
        case 3: body = [x[0], x[1], x[2], 0, 0, 0, 0, 0, x[3], x[4]]
        case 4: body = [x[0], x[1], x[2], x[3], 0, 0, 0, 0, 0, x[4]]
        default: body = [x[0], x[1], x[2], x[3], x[4], 0, 0, 0, 0, x[5]]
        }
        return ([ns] + body + [check]).map(String.init).joined()
    }

    static func normalize(_ g: String) -> String {
        var s = g
        while s.count > 13 && s.hasPrefix("0") { s.removeFirst() }
        return s
    }

    /// GS1 mod-10 checksum for EAN-8 / UPC-A / EAN-13 / GTIN-14.
    static func isValidGTIN(_ s: String) -> Bool {
        let digits = s.compactMap { $0.wholeNumberValue }
        guard digits.count == s.count, digits.count >= 8 else { return false }
        let check = digits.last!
        let body = digits.dropLast().reversed()
        var sum = 0
        for (i, d) in body.enumerated() { sum += d * (i % 2 == 0 ? 3 : 1) }
        return (10 - sum % 10) % 10 == check
    }
}

enum ScanGeometry {
    static func frame(in size: CGSize) -> CGRect {
        let w = min(size.width * 0.8, 380)
        let h = w * 0.62
        return CGRect(x: (size.width - w) / 2, y: size.height * 0.4 - h / 2, width: w, height: h)
    }
}

// MARK: - Camera controller

final class ScannerVC: UIViewController, AVCaptureMetadataOutputObjectsDelegate {
    var onCode: ((String) -> Void)?
    var paused = false {
        didSet { if !paused { lastCode = nil } }
    }

    private let session = AVCaptureSession()
    private let sessionQueue = DispatchQueue(label: "u7fit.scanner")
    private let output = AVCaptureMetadataOutput()
    private var preview: AVCaptureVideoPreviewLayer?
    private var device: AVCaptureDevice?
    private var lastCode: String?
    private var configured = false

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        configure()
    }

    private func configure() {
        guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back)
                ?? AVCaptureDevice.default(for: .video),
              let input = try? AVCaptureDeviceInput(device: device) else { return }
        self.device = device
        session.beginConfiguration()
        if session.canSetSessionPreset(.hd1920x1080) { session.sessionPreset = .hd1920x1080 }
        if session.canAddInput(input) { session.addInput(input) }
        if session.canAddOutput(output) { session.addOutput(output) }
        session.commitConfiguration()

        output.setMetadataObjectsDelegate(self, queue: .main)
        var wanted: [AVMetadataObject.ObjectType] = [.ean13, .ean8, .upce, .code128, .code39, .code93,
                                                     .itf14, .interleaved2of5, .dataMatrix, .qr]
        if #available(iOS 15.4, *) {
            wanted += [.gs1DataBar, .gs1DataBarExpanded, .gs1DataBarLimited]
        }
        output.metadataObjectTypes = wanted.filter { output.availableMetadataObjectTypes.contains($0) }

        let p = AVCaptureVideoPreviewLayer(session: session)
        p.videoGravity = .resizeAspectFill
        view.layer.addSublayer(p)
        preview = p

        tuneFocus(device)
        configured = true
        startSession()
    }

    private func startSession() {
        sessionQueue.async { [weak self] in
            guard let self, !self.session.isRunning else { return }
            self.session.startRunning()
            DispatchQueue.main.async { self.updateRectOfInterest() }
        }
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        if configured { startSession() }
    }

    private func tuneFocus(_ device: AVCaptureDevice) {
        do {
            try device.lockForConfiguration()
            if device.isFocusModeSupported(.continuousAutoFocus) { device.focusMode = .continuousAutoFocus }
            if device.isAutoFocusRangeRestrictionSupported { device.autoFocusRangeRestriction = .near }
            if device.isExposureModeSupported(.continuousAutoExposure) { device.exposureMode = .continuousAutoExposure }
            if device.isSmoothAutoFocusSupported { device.isSmoothAutoFocusEnabled = false }
            device.videoZoomFactor = 1
            device.unlockForConfiguration()
        } catch {}
    }

    private var currentZoom: CGFloat = 1

    func setZoom(_ z: CGFloat) {
        guard let device, abs(z - currentZoom) > 0.01 else { return }
        currentZoom = z
        do {
            try device.lockForConfiguration()
            let target = min(max(1, z), device.activeFormat.videoMaxZoomFactor)
            device.ramp(toVideoZoomFactor: target, withRate: 6)
            device.unlockForConfiguration()
        } catch {}
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        preview?.frame = view.bounds
        updateRectOfInterest()
    }

    private func updateRectOfInterest() {
        guard let preview, session.isRunning else { return }
        let r = ScanGeometry.frame(in: view.bounds.size).insetBy(dx: -40, dy: -110)
        let converted = preview.metadataOutputRectConverted(fromLayerRect: r)
        sessionQueue.async { [output] in output.rectOfInterest = converted }
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        if configured { startSession() }
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        setTorch(false)
        sessionQueue.async { [weak self] in
            if self?.session.isRunning == true { self?.session.stopRunning() }
        }
    }

    func setTorch(_ on: Bool) {
        guard let device, device.hasTorch else { return }
        if on && (paused || !device.isTorchAvailable) { return }
        if (device.torchMode == .on) == on { return }
        do {
            try device.lockForConfiguration()
            device.torchMode = on ? .on : .off
            device.unlockForConfiguration()
        } catch {}
    }

    func metadataOutput(_ output: AVCaptureMetadataOutput, didOutput metadataObjects: [AVMetadataObject],
                        from connection: AVCaptureConnection) {
        guard !paused else { return }
        for obj in metadataObjects {
            guard let code = obj as? AVMetadataMachineReadableCodeObject,
                  let value = code.stringValue,
                  let gtin = BarcodeParser.gtin(from: value) else { continue }
            if lastCode == gtin { return }
            lastCode = gtin
            paused = true
            setTorch(false)
            onCode?(gtin)
            return
        }
    }
}

struct CameraScanner: UIViewControllerRepresentable {
    var torch: Bool
    var zoom: CGFloat = 1
    var paused: Bool
    var onCode: (String) -> Void

    func makeUIViewController(context: Context) -> ScannerVC {
        let vc = ScannerVC()
        vc.onCode = onCode
        return vc
    }

    func updateUIViewController(_ vc: ScannerVC, context: Context) {
        vc.onCode = onCode
        vc.paused = paused
        vc.setTorch(torch && !paused)
        vc.setZoom(zoom)
    }

    static func dismantleUIViewController(_ vc: ScannerVC, coordinator: ()) { vc.setTorch(false) }
}

// MARK: - Scan flow

enum ScanRoute: Hashable {
    case product(ScannedProduct)
    case manual(code: String, partial: ScannedProduct?)
}

struct ScanFlowView: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    var date: Date
    @State var meal: MealType
    var onAdded: () -> Void

    enum Phase: Equatable { case scanning, loading(String), error(String) }

    @State private var phase: Phase = .scanning
    @State private var path: [ScanRoute] = []
    @State private var torch = false
    @Environment(\.scenePhase) private var scenePhase
    @State private var zoom: CGFloat = 1
    @State private var laser = false
    @State private var flash = false
    @State private var showManual = false
    @State private var manualCode = ""
    @State private var permission = AVCaptureDevice.authorizationStatus(for: .video)

    private var paused: Bool { !path.isEmpty || phase != .scanning || showManual }

    var body: some View {
        NavigationStack(path: $path) {
            ZStack {
                Color.black.ignoresSafeArea()
                switch permission {
                case .authorized:
                    CameraScanner(torch: torch, zoom: zoom, paused: paused) { code in handle(code) }
                        .ignoresSafeArea()
                    overlay
                case .notDetermined:
                    ProgressView().tint(.white)
                default:
                    noPermission
                }
                topBar
                bottomPanel
                statusOverlay
            }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: ScanRoute.self) { route in
                switch route {
                case .product(let p):
                    ProductView(product: p, meal: $meal, date: date) { onAdded() }
                case .manual(let code, let partial):
                    ManualBarcodeView(code: code, partial: partial, meal: $meal, date: date) { onAdded() }
                }
            }
            // the light goes off as soon as scanning stops and stays off until it is switched on again
            .onChange(of: paused) { p in if p { torch = false } }
            .onChange(of: scenePhase) { p in if p != .active { torch = false } }
            .onDisappear { torch = false }
            .onChange(of: path) { newValue in
                if newValue.isEmpty { phase = .scanning }
            }
            .alert(L("Ввести штрих-код"), isPresented: $showManual) {
                TextField(L("Цифры под штрих-кодом"), text: $manualCode).keyboardType(.numberPad)
                Button(L("Найти")) { handle(manualCode.filter(\.isNumber)) }
                Button(L("Отмена"), role: .cancel) {}
            } message: {
                Text(L("8–14 цифр, напечатанные под полосками"))
            }
            .onAppear {
                if permission == .notDetermined {
                    AVCaptureDevice.requestAccess(for: .video) { _ in
                        DispatchQueue.main.async { permission = AVCaptureDevice.authorizationStatus(for: .video) }
                    }
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    // MARK: Overlay

    private var overlay: some View {
        GeometryReader { geo in
            let rect = ScanGeometry.frame(in: geo.size)
            ZStack {
                Color.black.opacity(0.58)
                    .mask(
                        ZStack {
                            Rectangle()
                            RoundedRectangle(cornerRadius: 26, style: .continuous)
                                .frame(width: rect.width, height: rect.height)
                                .position(x: rect.midX, y: rect.midY)
                                .blendMode(.destinationOut)
                        }
                        .compositingGroup()
                    )
                RoundedRectangle(cornerRadius: 26, style: .continuous)
                    .stroke(Color.white.opacity(0.12), lineWidth: 1)
                    .frame(width: rect.width, height: rect.height)
                    .position(x: rect.midX, y: rect.midY)
                ScanCorners(radius: 26, length: 34)
                    .stroke(flash ? AnyShapeStyle(Theme.good) : AnyShapeStyle(Theme.accentGradient),
                            style: StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round))
                    .shadow(color: (flash ? Theme.good : Theme.accent).opacity(0.9), radius: 10)
                    .frame(width: rect.width, height: rect.height)
                    .scaleEffect(flash ? 0.96 : 1)
                    .position(x: rect.midX, y: rect.midY)
                Capsule()
                    .fill(LinearGradient(colors: [.clear, Theme.accent2, Theme.accent2, .clear], startPoint: .leading, endPoint: .trailing))
                    .frame(width: rect.width - 30, height: 2.5)
                    .position(x: rect.midX, y: laser ? rect.maxY - 16 : rect.minY + 16)
                    .opacity(phase == .scanning ? 1 : 0)
                Text(L("Наведи камеру на штрих-код"))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.text)
                    .position(x: rect.midX, y: rect.maxY + 34)
            }
            .ignoresSafeArea()
            .onAppear {
                withAnimation(.easeInOut(duration: 1.5).repeatForever(autoreverses: true)) { laser = true }
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }

    private var topBar: some View {
        VStack {
            HStack {
                circleButton("xmark") { dismiss() }
                Spacer()
                VStack(spacing: 2) {
                    Text(L("Сканер")).font(.headline)
                    Text(meal.title).font(.caption).foregroundStyle(Theme.text2)
                }
                Spacer()
                HStack(spacing: 8) {
                    Button {
                        haptic()
                        withAnimation(.spring(response: 0.3)) {
                            zoom = zoom < 1.25 ? 1.5 : (zoom < 1.75 ? 2 : 1)
                        }
                    } label: {
                        Text(zoom == 1 ? "1×" : (zoom == 1.5 ? "1,5×" : "2×"))
                            .font(.system(size: 14, weight: .bold))
                            .frame(width: 44, height: 44)
                            .background(Circle().fill(.ultraThinMaterial))
                            .foregroundStyle(zoom == 1 ? Color.white : Theme.fat)
                    }
                    .buttonStyle(.plain)
                    circleButton(torch ? "bolt.fill" : "bolt.slash.fill", active: torch) { torch.toggle(); haptic() }
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 8)
            Spacer()
        }
    }

    private var bottomPanel: some View {
        VStack {
            Spacer()
            VStack(spacing: 14) {
                HStack(spacing: 10) {
                    formatChip("barcode", "EAN / UPC")
                    formatChip("qrcode", "QR")
                    formatChip("square.grid.3x3.fill", L("Честный знак"))
                }
                let recent = (store.db.scans ?? []).filter { $0.complete == true }.prefix(10)
                if !recent.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(Array(recent)) { p in
                                Button {
                                    haptic()
                                    path.append(.product(p))
                                } label: {
                                    HStack(spacing: 6) {
                                        Image(systemName: "clock.arrow.circlepath").font(.caption)
                                        Text(p.displayName).font(.caption.weight(.semibold)).lineLimit(1)
                                    }
                                    .padding(.horizontal, 12).padding(.vertical, 8)
                                    .background(Capsule().fill(.ultraThinMaterial))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 18)
                    }
                }
                Button {
                    manualCode = ""
                    showManual = true
                } label: {
                    Label(L("Ввести код вручную"), systemImage: "keyboard")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: 50)
                        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(.ultraThinMaterial))
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 18)
            }
            .padding(.bottom, 20)
        }
        .foregroundStyle(Theme.text)
    }

    @ViewBuilder
    private var statusOverlay: some View {
        switch phase {
        case .scanning:
            EmptyView()
        case .loading(let code):
            statusCard {
                PanTossView(size: 150)
                Text(L("Ищу товар в базах…")).font(.headline)
                Text(code).font(.caption.monospaced()).foregroundStyle(Theme.text2)
            }
        case .error(let msg):
            statusCard {
                Image(systemName: "wifi.exclamationmark").font(.system(size: 34)).foregroundStyle(Theme.fat)
                Text(msg).font(.subheadline.weight(.semibold)).multilineTextAlignment(.center)
                Button(L("Сканировать снова")) { phase = .scanning }
                    .font(.headline)
                    .padding(.horizontal, 22).padding(.vertical, 12)
                    .background(Capsule().fill(Theme.accent))
                    .foregroundStyle(Theme.onAccent)
                    .buttonStyle(.plain)
            }
        }
    }

    private func statusCard<C: View>(@ViewBuilder _ content: () -> C) -> some View {
        ZStack {
            Color.black.opacity(0.35).ignoresSafeArea()
            VStack(spacing: 12) { content() }
                .padding(26)
                .frame(maxWidth: 300)
                .background(RoundedRectangle(cornerRadius: 26, style: .continuous).fill(.ultraThinMaterial))
                .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).stroke(Theme.stroke))
        }
        .foregroundStyle(Theme.text)
        .transition(.opacity.combined(with: .scale(scale: 0.95)))
    }

    private var noPermission: some View {
        VStack(spacing: 16) {
            Image(systemName: "camera.fill").font(.system(size: 44)).foregroundStyle(Theme.accentGradient)
            Text(L("Нужен доступ к камере")).font(.title3.bold())
            Text(L("Разреши камеру в настройках, чтобы сканировать штрих-коды. Или введи код вручную."))
                .font(.subheadline).foregroundStyle(Theme.text2).multilineTextAlignment(.center)
            Button(L("Открыть настройки")) {
                if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
            }
            .font(.headline)
            .padding(.horizontal, 22).padding(.vertical, 12)
            .background(Capsule().fill(Theme.accent))
            .foregroundStyle(Theme.onAccent)
            .buttonStyle(.plain)
        }
        .foregroundStyle(Theme.text)
        .padding(32)
    }

    private func circleButton(_ icon: String, active: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .bold))
                .frame(width: 44, height: 44)
                .background(Circle().fill(active ? AnyShapeStyle(Theme.fat) : AnyShapeStyle(.ultraThinMaterial)))
                .foregroundStyle(active ? Color.black : Color.white)
        }
        .buttonStyle(.plain)
    }

    private func formatChip(_ icon: String, _ title: String) -> some View {
        HStack(spacing: 5) {
            Image(systemName: icon).font(.caption2)
            Text(title).font(.caption2.weight(.semibold))
        }
        .padding(.horizontal, 10).padding(.vertical, 6)
        .background(Capsule().fill(Color.white.opacity(0.12)))
        .foregroundStyle(Theme.text2)
    }

    // MARK: Logic

    private func handle(_ code: String) {
        guard !code.isEmpty, phase == .scanning else { return }
        guard let gtin = BarcodeParser.gtin(from: code) ?? (code.count >= 6 ? code : nil) else {
            withAnimation { phase = .error(L("Не похоже на штрих-код товара")) }
            return
        }
        torch = false
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        withAnimation(.easeOut(duration: 0.15)) { flash = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { flash = false }
        withAnimation { phase = .loading(gtin) }
        Task {
            do {
                let result = try await store.lookupBarcode(gtin)
                await MainActor.run {
                    switch result {
                    case .found(let p):
                        if p.complete == true {
                            path.append(.product(p))
                        } else {
                            path.append(.manual(code: gtin, partial: p))
                        }
                    case .notFound(let c):
                        path.append(.manual(code: c, partial: nil))
                    }
                }
            } catch {
                await MainActor.run {
                    UINotificationFeedbackGenerator().notificationOccurred(.error)
                    withAnimation { phase = .error(error.localizedDescription) }
                }
            }
        }
    }
}

/// Four rounded corner brackets of a rectangle.
struct ScanCorners: Shape {
    var radius: CGFloat
    var length: CGFloat

    func path(in rect: CGRect) -> Path {
        var p = Path()
        let r = radius, l = length
        // top-left
        p.move(to: CGPoint(x: rect.minX, y: rect.minY + r + l))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.minY + r))
        p.addQuadCurve(to: CGPoint(x: rect.minX + r, y: rect.minY), control: CGPoint(x: rect.minX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.minX + r + l, y: rect.minY))
        // top-right
        p.move(to: CGPoint(x: rect.maxX - r - l, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX - r, y: rect.minY))
        p.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.minY + r), control: CGPoint(x: rect.maxX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + r + l))
        // bottom-right
        p.move(to: CGPoint(x: rect.maxX, y: rect.maxY - r - l))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - r))
        p.addQuadCurve(to: CGPoint(x: rect.maxX - r, y: rect.maxY), control: CGPoint(x: rect.maxX, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.maxX - r - l, y: rect.maxY))
        // bottom-left
        p.move(to: CGPoint(x: rect.minX + r + l, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.minX + r, y: rect.maxY))
        p.addQuadCurve(to: CGPoint(x: rect.minX, y: rect.maxY - r), control: CGPoint(x: rect.minX, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY - r - l))
        return p
    }
}
