//
//  QRScannerView.swift
//  inventory app
//

import SwiftUI
import AVFoundation

// MARK: - AVFoundation scanner controller

protocol ScannerVCDelegate: AnyObject {
    func didFind(code: String)
    func didFail(_ message: String)
}

final class ScannerVC: UIViewController, AVCaptureMetadataOutputObjectsDelegate {
    weak var delegate: ScannerVCDelegate?
    var isPaused = false                 // ignore detections while a prompt/sheet is showing

    private let session = AVCaptureSession()
    private var preview: AVCaptureVideoPreviewLayer?

    // A code is reported once, then locked until it leaves the frame.
    private var lastReported: String?
    private var lastSeen = Date.distantPast
    private let clearDelay: TimeInterval = 0.4   // tolerate brief flicker before re-arming

    /// Clear the scan lock so the next code — even the same product — fires
    /// again. Called when scanning resumes after a confirm card/sheet closes.
    func rearm() {
        lastReported = nil
        lastSeen = .distantPast
        if !session.isRunning {
            DispatchQueue.global(qos: .userInitiated).async { [weak self] in
                self?.session.startRunning()
            }
        }
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        requestAccessAndConfigure()
    }

    private func requestAccessAndConfigure() {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            configure()
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { granted in
                DispatchQueue.main.async {
                    granted ? self.configure()
                            : self.delegate?.didFail("Camera access was denied.")
                }
            }
        default:
            delegate?.didFail("Camera access is off. Enable it in Settings to scan.")
        }
    }

    private func configure() {
        guard
            let device = AVCaptureDevice.default(for: .video),
            let input = try? AVCaptureDeviceInput(device: device),
            session.canAddInput(input)
        else {
            delegate?.didFail("Camera is unavailable on this device.")
            return
        }
        session.addInput(input)

        let output = AVCaptureMetadataOutput()
        guard session.canAddOutput(output) else {
            delegate?.didFail("Scanner could not start.")
            return
        }
        session.addOutput(output)
        output.setMetadataObjectsDelegate(self, queue: .main)
        // QR plus common retail barcodes — so existing product codes work too.
        output.metadataObjectTypes = [.qr, .ean13, .ean8, .code128, .code39, .upce]

        let layer = AVCaptureVideoPreviewLayer(session: session)
        layer.videoGravity = .resizeAspectFill
        layer.frame = view.bounds
        view.layer.insertSublayer(layer, at: 0)   // keep preview BEHIND any overlay
        preview = layer

        DispatchQueue.global(qos: .userInitiated).async {
            self.session.startRunning()
        }
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        preview?.frame = view.bounds
        if preview != nil, !session.isRunning {
            DispatchQueue.global(qos: .userInitiated).async { self.session.startRunning() }
        }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        preview?.frame = view.bounds
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        if session.isRunning {
            DispatchQueue.global(qos: .userInitiated).async { self.session.stopRunning() }
        }
    }

    func metadataOutput(_ output: AVCaptureMetadataOutput,
                        didOutput metadataObjects: [AVMetadataObject],
                        from connection: AVCaptureConnection) {
        // Frozen while a confirmation / share sheet is on screen.
        guard !isPaused else { return }

        guard
            let obj = metadataObjects.first as? AVMetadataMachineReadableCodeObject,
            let value = obj.stringValue, !value.isEmpty
        else {
            // Nothing in view — once the code has truly left, allow it to be scanned again.
            if Date().timeIntervalSince(lastSeen) > clearDelay {
                lastReported = nil
            }
            return
        }

        lastSeen = Date()
        // Same code still sitting in the frame after we handled it → don't fire again.
        guard value != lastReported else { return }

        lastReported = value
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        delegate?.didFind(code: value)
    }
}

// MARK: - SwiftUI bridge

struct QRScannerView: UIViewControllerRepresentable {
    var paused = false
    var onFound: (String) -> Void
    var onFail: (String) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIViewController(context: Context) -> ScannerVC {
        let vc = ScannerVC()
        vc.delegate = context.coordinator
        vc.isPaused = paused
        return vc
    }

    func updateUIViewController(_ vc: ScannerVC, context: Context) {
        context.coordinator.parent = self
        // Detect the pause→unpause transition: when a confirm card/sheet closes
        // and scanning resumes, clear the last code so the SAME or a NEW item can
        // be scanned again immediately (fixes "scanner only works once").
        if vc.isPaused && !paused {
            vc.rearm()
        }
        vc.isPaused = paused
    }

    final class Coordinator: NSObject, ScannerVCDelegate {
        var parent: QRScannerView
        init(_ parent: QRScannerView) { self.parent = parent }
        func didFind(code: String) { parent.onFound(code) }
        func didFail(_ message: String) { parent.onFail(message) }
    }
}

// MARK: - Full scanner screen with overlay

struct ScannerScreen: View {
    var onFound: (String) -> Void
    @Environment(\.dismiss) private var dismiss

    @State private var errorMessage: String?
    @State private var scanLine = false

    var body: some View {
        ZStack {
            QRScannerView(
                onFound: { code in onFound(code); dismiss() },
                onFail: { errorMessage = $0 }
            )
            .ignoresSafeArea()

            if let errorMessage {
                errorOverlay(errorMessage)
            } else {
                reticle
                topBar
            }
        }
        .background(Color.black)
    }

    private var reticle: some View {
        VStack {
            Spacer()
            ZStack {
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .stroke(Color.white.opacity(0.9), lineWidth: 3)
                    .frame(width: 240, height: 240)

                // Animated scan line
                Rectangle()
                    .fill(LinearGradient(colors: [.clear, Theme.accent, .clear],
                                         startPoint: .leading, endPoint: .trailing))
                    .frame(width: 220, height: 3)
                    .offset(y: scanLine ? 110 : -110)
                    .animation(.easeInOut(duration: 1.4).repeatForever(autoreverses: true),
                               value: scanLine)
            }
            Text("qr.pointHint".loc)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.white)
                .padding(.top, 28)
            Spacer()
        }
        .onAppear { scanLine = true }
    }

    private var topBar: some View {
        VStack {
            HStack {
                Spacer()
                Button { dismiss() } label: {
                    Image(systemName: "xmark")
                        .font(.headline.weight(.bold))
                        .foregroundStyle(.white)
                        .frame(width: 40, height: 40)
                        .background(.ultraThinMaterial, in: Circle())
                }
            }
            .padding()
            Spacer()
        }
    }

    private func errorOverlay(_ message: String) -> some View {
        VStack(spacing: 18) {
            Image(systemName: "camera.fill")
                .font(.system(size: 44))
                .foregroundStyle(.white.opacity(0.8))
            Text(message)
                .font(.headline)
                .multilineTextAlignment(.center)
                .foregroundStyle(.white)
                .padding(.horizontal, 40)
            Button {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(url)
                }
            } label: {
                Text("common.openSettings".loc)
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 22).padding(.vertical, 12)
                    .background(Theme.brand, in: Capsule())
                    .foregroundStyle(.white)
            }
            Button("common.close".loc) { dismiss() }
                .foregroundStyle(.white.opacity(0.8))
        }
    }
}
