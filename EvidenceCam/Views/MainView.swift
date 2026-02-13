//
//  MainView.swift
//  EvidenceCam
//
//  Main recording screen
//

import SwiftUI
import AVFoundation

struct MainView: View {
    // MARK: - Environment

    @EnvironmentObject var settingsRepository: SettingsRepository
    @EnvironmentObject var recordingRepository: RecordingRepository
    @EnvironmentObject var dropboxAuthService: DropboxAuthService

    // MARK: - State

    @StateObject private var viewModel = MainViewModel()
    @State private var showSettings = false
    @State private var showGallery = false
    @State private var showPermissionAlert = false
    @State private var permissionAlertMessage = ""
    @State private var stopHoldProgress: CGFloat = 0
    @State private var stopHoldTimer: Timer?

    // MARK: - Body

    var body: some View {
        NavigationView {
            ZStack {
                // Background
                Color.black.ignoresSafeArea()

                VStack(spacing: 0) {
                    // Top Bar
                    topBar

                    Spacer()

                    // Camera Preview
                    CameraPreviewView(viewModel: viewModel)
                        .overlay(alignment: .bottomLeading) {
                            // GPS Overlay
                            if viewModel.recordingState.isRecording {
                                gpsOverlay
                            }
                        }

                    Spacer()

                    // Bottom Bar
                    bottomBar
                }
            }
            .sheet(isPresented: $showSettings) {
                SettingsView()
            }
            .sheet(isPresented: $showGallery) {
                GalleryView()
            }
            .alert("Permission Required", isPresented: $showPermissionAlert) {
                Button("OK") {}
                Button("Settings") {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        UIApplication.shared.open(url)
                    }
                }
            } message: {
                Text(permissionAlertMessage)
            }
            .onAppear {
                viewModel.configure(settingsRepository: settingsRepository, recordingRepository: recordingRepository, dropboxAuthService: dropboxAuthService)
                checkPermissions()
            }
        }
    }

    // MARK: - Top Bar

    private var topBar: some View {
        HStack {
            // Recording indicator
            if viewModel.recordingState.isRecording {
                Circle()
                    .fill(Color.red)
                    .frame(width: 12, height: 12)
            }

            // Status text
            Text(viewModel.recordingState.statusText)
                .font(.subheadline)
                .foregroundColor(.white)

            Spacer()

            // Duration
            Text(formattedDuration)
                .font(.system(.body, design: .monospaced))
                .foregroundColor(.white)

            Spacer()

            // Settings button
            Button(action: { showSettings = true }) {
                Image(systemName: "gearshape.fill")
                    .foregroundColor(.white)
                    .font(.title3)
            }
            .disabled(viewModel.recordingState.isRecording)
        }
        .padding()
        .background(Color.black.opacity(0.6))
    }

    // MARK: - GPS Overlay

    private var gpsOverlay: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(Date(), style: .date)
                .font(.caption.monospaced())
            Text(Date(), style: .time)
                .font(.caption.monospaced())
            Text(viewModel.locationService.locationString)
                .font(.caption2.monospaced())
        }
        .foregroundColor(.white)
        .padding(8)
        .background(Color.black.opacity(0.6))
        .cornerRadius(8)
        .padding()
    }

    // MARK: - Bottom Bar

    private var bottomBar: some View {
        VStack(spacing: 16) {
            // Storage info
            storageInfo

            // Buttons
            HStack(spacing: 40) {
                // Gallery button
                Button(action: { showGallery = true }) {
                    Image(systemName: "photo.on.rectangle.angled")
                        .font(.title)
                        .foregroundColor(.white)
                        .frame(width: 50, height: 50)
                        .background(Circle().stroke(Color.white, lineWidth: 2))
                }

                // Record button
                recordButton

                // Spacer (symmetry)
                Color.clear.frame(width: 50, height: 50)
            }

            // Hint text
            Text(viewModel.recordingState.isRecording ? "Hold to stop recording" : "Tap to start recording")
                .font(.caption)
                .foregroundColor(.white.opacity(0.7))
        }
        .padding()
        .background(Color.black.opacity(0.6))
    }

    // MARK: - Storage Info

    private var storageInfo: some View {
        VStack(spacing: 4) {
            HStack {
                Image(systemName: "folder.fill")
                    .foregroundColor(.white)

                Text("\(recordingRepository.getRecordingCount()) recordings • \(ByteCountFormatter.string(fromByteCount: recordingRepository.getTotalStorageUsed(), countStyle: .file))")
                    .font(.caption)
                    .foregroundColor(.white)
            }

            ProgressView(value: 0.45)
                .tint(.blue)
        }
    }

    // MARK: - Record Button

    private var recordButton: some View {
        ZStack {
            if viewModel.recordingState.isRecording {
                // Stop button with hold-to-stop
                ZStack {
                    // Background circle
                    Circle()
                        .fill(Color.white)
                        .frame(width: 70, height: 70)

                    // Progress ring
                    Circle()
                        .trim(from: 0, to: stopHoldProgress)
                        .stroke(Color.red, lineWidth: 5)
                        .frame(width: 78, height: 78)
                        .rotationEffect(.degrees(-90))

                    // Stop icon
                    RoundedRectangle(cornerRadius: 4)
                        .fill(Color.red)
                        .frame(width: 30, height: 30)
                }
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { _ in
                            startStopHold()
                        }
                        .onEnded { _ in
                            cancelStopHold()
                        }
                )
            } else {
                // Start button - simple tap
                Button(action: handleRecordButtonTap) {
                    Circle()
                        .fill(Color.red)
                        .frame(width: 70, height: 70)
                }
                .disabled(viewModel.recordingState == .starting || viewModel.recordingState == .stopping)
            }
        }
    }

    // MARK: - Helpers

    private var formattedDuration: String {
        let hours = viewModel.durationSeconds / 3600
        let minutes = (viewModel.durationSeconds % 3600) / 60
        let seconds = viewModel.durationSeconds % 60

        if hours > 0 {
            return String(format: "%02d:%02d:%02d", hours, minutes, seconds)
        } else {
            return String(format: "%02d:%02d", minutes, seconds)
        }
    }

    private func checkPermissions() {
        // Check camera permission
        let cameraStatus = AVCaptureDevice.authorizationStatus(for: .video)
        let micStatus = AVCaptureDevice.authorizationStatus(for: .audio)

        if cameraStatus == .denied || micStatus == .denied {
            permissionAlertMessage = "Camera and microphone access are required to record videos. Please enable them in Settings."
            showPermissionAlert = true
        }
    }

    private func handleRecordButtonTap() {
        // Only handles starting recording; stopping uses hold gesture
        AVCaptureDevice.requestAccess(for: .video) { videoGranted in
            if videoGranted {
                AVCaptureDevice.requestAccess(for: .audio) { audioGranted in
                    DispatchQueue.main.async {
                        if audioGranted || !settingsRepository.settings.enableAudio {
                            viewModel.startRecording()
                        } else {
                            permissionAlertMessage = "Microphone access is required to record audio."
                            showPermissionAlert = true
                        }
                    }
                }
            } else {
                DispatchQueue.main.async {
                    permissionAlertMessage = "Camera access is required to record videos."
                    showPermissionAlert = true
                }
            }
        }
    }

    private func startStopHold() {
        guard stopHoldTimer == nil else { return }
        let interval: TimeInterval = 0.05
        let totalDuration: TimeInterval = 2.0
        let increment = CGFloat(interval / totalDuration)

        stopHoldTimer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { timer in
            stopHoldProgress += increment
            if stopHoldProgress >= 1.0 {
                timer.invalidate()
                stopHoldTimer = nil
                stopHoldProgress = 0
                viewModel.stopRecording()
            }
        }
    }

    private func cancelStopHold() {
        stopHoldTimer?.invalidate()
        stopHoldTimer = nil
        withAnimation(.easeOut(duration: 0.2)) {
            stopHoldProgress = 0
        }
    }
}

// MARK: - Camera Preview View

struct CameraPreviewView: UIViewRepresentable {
    @ObservedObject var viewModel: MainViewModel

    func makeUIView(context: Context) -> UIView {
        let view = UIView(frame: .zero)
        view.backgroundColor = .black
        return view
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        // Add preview layer when capture session becomes available
        if context.coordinator.previewLayer == nil, let session = viewModel.captureSession {
            let previewLayer = viewModel.getPreviewLayer(for: session)
            previewLayer.frame = uiView.bounds
            uiView.layer.addSublayer(previewLayer)
            context.coordinator.previewLayer = previewLayer
        }

        if let previewLayer = context.coordinator.previewLayer {
            previewLayer.frame = uiView.bounds
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    class Coordinator {
        var previewLayer: AVCaptureVideoPreviewLayer?
    }
}

// MARK: - Preview

struct MainView_Previews: PreviewProvider {
    static var previews: some View {
        MainView()
            .environmentObject(SettingsRepository())
            .environmentObject(RecordingRepository())
    }
}
