//
//  CameraService.swift
//  EvidenceCam
//
//  Camera recording service using AVFoundation
//

import Foundation
import AVFoundation
import Combine
import UIKit
import os

private let logger = Logger(subsystem: "com.evidencecam.app", category: "CameraService")

class CameraService: NSObject, ObservableObject {
    // MARK: - Published Properties

    @Published var recordingState: RecordingState = .idle
    @Published var currentSegment: Int = 0

    // MARK: - Properties

    private var captureSession: AVCaptureSession?
    private var videoOutput: AVCaptureMovieFileOutput?
    private var audioSession: AVAudioSession?
    private var previewLayer: AVCaptureVideoPreviewLayer?

    private var currentFileURL: URL?
    private var segmentTimer: Timer?
    private var recordingStartTime: Date?
    private var segmentStartTime: Date?

    private var settings: AppSettings
    private var onSegmentCompleted: ((URL, TimeInterval) -> Void)?

    /// Tracks whether we were actively recording when the session was interrupted (e.g. app backgrounded)
    private(set) var wasRecordingWhenInterrupted = false
    /// True while we are intentionally stopping due to interruption (not a real error)
    private var isHandlingInterruption = false

    // MARK: - Initialization

    override init() {
        self.settings = .default
        super.init()
        setupAudioSession()
        setupInterruptionHandling()
    }

    // MARK: - Setup

    private func setupAudioSession() {
        audioSession = AVAudioSession.sharedInstance()
        do {
            try audioSession?.setCategory(.playAndRecord, mode: .videoRecording, options: [.defaultToSpeaker, .allowBluetoothA2DP])
            try audioSession?.setActive(true)
        } catch {
            logger.error("Failed to setup audio session: \(error, privacy: .public)")
        }
    }

    func setupCaptureSession(settings: AppSettings) -> AVCaptureSession? {
        self.settings = settings

        let session = AVCaptureSession()
        session.beginConfiguration()

        // Set session preset based on quality
        session.sessionPreset = getSessionPreset(for: settings.videoQuality)

        // Add video input
        guard let videoDevice = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
              let videoInput = try? AVCaptureDeviceInput(device: videoDevice),
              session.canAddInput(videoInput) else {
            logger.error("Failed to add video input")
            return nil
        }
        session.addInput(videoInput)

        // Add audio input if enabled
        if settings.enableAudio {
            if let audioDevice = AVCaptureDevice.default(for: .audio),
               let audioInput = try? AVCaptureDeviceInput(device: audioDevice),
               session.canAddInput(audioInput) {
                session.addInput(audioInput)
            }
        }

        // Setup movie file output
        let output = AVCaptureMovieFileOutput()
        if session.canAddOutput(output) {
            session.addOutput(output)

            // Configure output connection
            if let connection = output.connection(with: .video) {
                if connection.isVideoStabilizationSupported {
                    connection.preferredVideoStabilizationMode = .auto
                }
            }

            self.videoOutput = output
        }

        session.commitConfiguration()
        self.captureSession = session

        return session
    }

    func getPreviewLayer(for session: AVCaptureSession) -> AVCaptureVideoPreviewLayer {
        let preview = AVCaptureVideoPreviewLayer(session: session)
        preview.videoGravity = .resizeAspectFill
        self.previewLayer = preview
        return preview
    }

    // MARK: - Interruption Handling

    private func setupInterruptionHandling() {
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(sessionWasInterrupted),
            name: .AVCaptureSessionWasInterrupted,
            object: nil
        )

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(sessionInterruptionEnded),
            name: .AVCaptureSessionInterruptionEnded,
            object: nil
        )
    }

    @objc private func sessionWasInterrupted(_ notification: Notification) {
        guard let userInfo = notification.userInfo,
              let reasonValue = userInfo[AVCaptureSessionInterruptionReasonKey] as? Int,
              let reason = AVCaptureSession.InterruptionReason(rawValue: reasonValue) else {
            return
        }

        logger.warning("Capture session interrupted: \(reason.rawValue, privacy: .public)")

        // If we were recording, gracefully stop the current segment
        if let videoOutput = videoOutput, videoOutput.isRecording {
            wasRecordingWhenInterrupted = true
            isHandlingInterruption = true
            segmentTimer?.invalidate()
            segmentTimer = nil
            videoOutput.stopRecording()
            logger.info("Saving current segment due to interruption")
        }
    }

    @objc private func sessionInterruptionEnded(_ notification: Notification) {
        logger.info("Capture session interruption ended")

        // Resume the capture session
        if let session = captureSession, !session.isRunning {
            DispatchQueue.global(qos: .userInitiated).async {
                session.startRunning()
            }
        }

        // If we were recording before the interruption, start a new segment
        if wasRecordingWhenInterrupted {
            wasRecordingWhenInterrupted = false
            isHandlingInterruption = false

            // Brief delay to let the session stabilize
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
                guard let self = self else { return }
                self.currentSegment += 1
                self.startNewSegment()
                logger.info("Resumed recording after interruption")
            }
        }
    }

    // MARK: - Recording Control

    func startRecording(settings: AppSettings, onSegmentCompleted: @escaping (URL, TimeInterval) -> Void) {
        guard let captureSession = captureSession,
              let videoOutput = videoOutput,
              !videoOutput.isRecording else {
            return
        }

        self.settings = settings
        self.onSegmentCompleted = onSegmentCompleted
        self.recordingStartTime = Date()
        self.currentSegment = 1

        recordingState = .starting

        // Start capture session if not running
        if !captureSession.isRunning {
            DispatchQueue.global(qos: .userInitiated).async {
                captureSession.startRunning()
            }
        }

        // Start first segment
        startNewSegment()
    }

    private func startNewSegment() {
        guard let videoOutput = videoOutput else { return }

        // Generate filename with date/time
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd_HH-mm-ss"
        let filename = "EvidenceCam_\(formatter.string(from: Date())).mov"

        guard let documentsURL = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else {
            recordingState = .error("Failed to access documents directory")
            return
        }

        let fileURL = documentsURL.appendingPathComponent(filename)
        currentFileURL = fileURL
        segmentStartTime = Date()

        // Start recording to file
        videoOutput.startRecording(to: fileURL, recordingDelegate: self)

        // Update state
        if let startTime = recordingStartTime, let segmentStart = segmentStartTime {
            recordingState = .recording(startTime: startTime, currentSegment: currentSegment, segmentStartTime: segmentStart)
        }

        // Schedule segment rotation
        scheduleSegmentRotation()
    }

    private func scheduleSegmentRotation() {
        segmentTimer?.invalidate()

        let duration = settings.segmentDuration.seconds
        segmentTimer = Timer.scheduledTimer(withTimeInterval: duration, repeats: false) { [weak self] _ in
            self?.rotateSegment()
        }
    }

    private func rotateSegment() {
        guard let videoOutput = videoOutput, videoOutput.isRecording else { return }

        // Stop current segment
        videoOutput.stopRecording()

        // Increment segment counter
        currentSegment += 1

        // Start new segment after brief pause
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak self] in
            self?.startNewSegment()
        }
    }

    func stopRecording() {
        guard let videoOutput = videoOutput, videoOutput.isRecording else { return }

        recordingState = .stopping

        segmentTimer?.invalidate()
        segmentTimer = nil

        videoOutput.stopRecording()
    }

    func pauseSession() {
        captureSession?.stopRunning()
    }

    func resumeSession() {
        if let session = captureSession, !session.isRunning {
            DispatchQueue.global(qos: .userInitiated).async {
                session.startRunning()
            }
        }
    }

    // MARK: - Screen Lock Prevention

    func setScreenLockPrevention(_ prevent: Bool) {
        DispatchQueue.main.async {
            UIApplication.shared.isIdleTimerDisabled = prevent
        }
    }

    // MARK: - Helpers

    private func getSessionPreset(for quality: VideoQuality) -> AVCaptureSession.Preset {
        switch quality {
        case .sd:
            return .vga640x480
        case .hd:
            return .hd1280x720
        case .fhd:
            return .hd1920x1080
        }
    }

    // MARK: - Cleanup

    func cleanup() {
        stopRecording()
        segmentTimer?.invalidate()
        captureSession?.stopRunning()
        captureSession = nil
        videoOutput = nil
        setScreenLockPrevention(false)
        NotificationCenter.default.removeObserver(self)
    }
}

// MARK: - AVCaptureFileOutputRecordingDelegate

extension CameraService: AVCaptureFileOutputRecordingDelegate {
    func fileOutput(_ output: AVCaptureFileOutput,
                   didStartRecordingTo fileURL: URL,
                   from connections: [AVCaptureConnection]) {
        logger.info("Started recording segment: \(fileURL.lastPathComponent, privacy: .public)")
    }

    func fileOutput(_ output: AVCaptureFileOutput,
                   didFinishRecordingTo outputFileURL: URL,
                   from connections: [AVCaptureConnection],
                   error: Error?) {
        if let error = error {
            // Check if this was an interruption-based stop (not a real error)
            let nsError = error as NSError

            // AVError code -11818 = recording stopped due to session interruption
            // Also check if we flagged this as an interruption
            let isInterruptionError = nsError.domain == AVFoundationErrorDomain &&
                (nsError.code == -11818 || isHandlingInterruption)

            if isInterruptionError {
                logger.warning("Recording stopped due to session interruption - saving segment")
                // Fall through to save the segment normally
            } else {
                logger.error("Recording error: \(error.localizedDescription, privacy: .public)")
                recordingState = .error(error.localizedDescription)
                return
            }
        }

        // Get actual duration from the recorded file
        let asset = AVURLAsset(url: outputFileURL)
        let duration = CMTimeGetSeconds(asset.duration)

        // Only save if we got meaningful content (> 0.5 seconds)
        if duration > 0.5 {
            onSegmentCompleted?(outputFileURL, duration)
        } else {
            // Too short, clean up the file
            try? FileManager.default.removeItem(at: outputFileURL)
        }

        // Check if we should continue or stop (but not if interrupted - interruption handler manages resume)
        if recordingState == .stopping {
            recordingState = .idle
            currentSegment = 0
            recordingStartTime = nil
            segmentStartTime = nil
            isHandlingInterruption = false
        }
    }
}
