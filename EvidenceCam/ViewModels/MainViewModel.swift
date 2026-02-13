//
//  MainViewModel.swift
//  EvidenceCam
//
//  Main view model coordinating camera, location, and overlay services
//

import Foundation
import AVFoundation
import Combine
import UIKit
import os

private let logger = Logger(subsystem: "com.evidencecam.app", category: "MainViewModel")

class MainViewModel: ObservableObject {
    // MARK: - Published Properties

    @Published var recordingState: RecordingState = .idle
    @Published var durationSeconds: Int = 0
    @Published var currentSegment: Int = 0
    @Published var captureSession: AVCaptureSession?

    // MARK: - Services

    let cameraService = CameraService()
    let locationService = LocationService()
    private let overlayService = OverlayService()

    // MARK: - Repositories

    private var settingsRepository: SettingsRepository?
    private var recordingRepository: RecordingRepository?
    private var uploadService: DropboxUploadService?
    private var icloudUploadService: ICloudUploadService?

    // MARK: - Properties

    private var durationTimer: Timer?
    private var recordingStartTime: Date?
    private var cancellables = Set<AnyCancellable>()
    private var isConfigured = false
    private var durationAtBackground: Int = 0

    // MARK: - Initialization

    init() {
        setupBindings()
    }

    func configure(settingsRepository: SettingsRepository, recordingRepository: RecordingRepository, dropboxAuthService: DropboxAuthService? = nil) {
        guard !isConfigured else { return }
        isConfigured = true
        self.settingsRepository = settingsRepository
        self.recordingRepository = recordingRepository
        if let authService = dropboxAuthService {
            self.uploadService = DropboxUploadService(
                authService: authService,
                recordingRepository: recordingRepository,
                settingsRepository: settingsRepository
            )
        }

        self.icloudUploadService = ICloudUploadService(
            recordingRepository: recordingRepository,
            settingsRepository: settingsRepository
        )

        // Set up camera now that we have settings
        captureSession = setupCamera()
        if let session = captureSession {
            DispatchQueue.global(qos: .userInitiated).async {
                session.startRunning()
            }
        }
    }

    // MARK: - Setup

    private func setupBindings() {
        // Sync camera service state to viewmodel
        cameraService.$recordingState
            .receive(on: DispatchQueue.main)
            .sink { [weak self] state in
                self?.recordingState = state
                if case .recording = state {
                    self?.startDurationTimer()
                } else if state == .idle || state == .stopping {
                    // Only reset duration if we're truly stopping (not an interruption)
                    if self?.cameraService.wasRecordingWhenInterrupted == false {
                        self?.stopDurationTimer()
                    }
                }
            }
            .store(in: &cancellables)

        cameraService.$currentSegment
            .receive(on: DispatchQueue.main)
            .assign(to: &$currentSegment)

        // Observe app lifecycle for background/foreground transitions
        NotificationCenter.default.publisher(for: UIApplication.didEnterBackgroundNotification)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.handleDidEnterBackground()
            }
            .store(in: &cancellables)

        NotificationCenter.default.publisher(for: UIApplication.willEnterForegroundNotification)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.handleWillEnterForeground()
            }
            .store(in: &cancellables)
    }

    // MARK: - App Lifecycle

    private func handleDidEnterBackground() {
        // Save current duration so we can continue the counter when we come back
        if recordingStartTime != nil {
            durationAtBackground = durationSeconds
        }
        // The CameraService's interruption handler will save the current segment
        // and set wasRecordingWhenInterrupted = true
    }

    private func handleWillEnterForeground() {
        // Restore the duration timer if we were recording
        if cameraService.wasRecordingWhenInterrupted, recordingStartTime != nil {
            // The CameraService's interruptionEnded handler will auto-resume recording
            // We just need to keep the duration timer running
            startDurationTimer()
        }

        // Resume the capture session preview
        cameraService.resumeSession()
    }

    // MARK: - Camera Setup

    func setupCamera() -> AVCaptureSession? {
        guard let settingsRepository = settingsRepository else { return nil }
        return cameraService.setupCaptureSession(settings: settingsRepository.settings)
    }

    func getPreviewLayer(for session: AVCaptureSession) -> AVCaptureVideoPreviewLayer {
        return cameraService.getPreviewLayer(for: session)
    }

    // MARK: - Recording Control

    func startRecording() {
        guard let settingsRepository = settingsRepository else { return }
        let settings = settingsRepository.settings

        // Request location permission and start tracking
        let requireBackground = settings.preventScreenLock // If screen stays on, likely want background location
        locationService.startLocationUpdates(requireBackground: requireBackground)

        // Enable screen lock prevention if setting enabled
        if settings.preventScreenLock {
            cameraService.setScreenLockPrevention(true)
        }

        recordingStartTime = Date()
        durationSeconds = 0

        // Start camera recording
        cameraService.startRecording(settings: settings) { [weak self] fileURL, duration in
            self?.handleSegmentCompleted(fileURL: fileURL, duration: duration)
        }
    }

    func stopRecording() {
        cameraService.stopRecording()
        locationService.stopLocationUpdates()
        cameraService.setScreenLockPrevention(false)
        recordingStartTime = nil
        durationAtBackground = 0
    }

    // MARK: - Segment Handling

    private func handleSegmentCompleted(fileURL: URL, duration: TimeInterval) {
        guard let recordingStart = recordingStartTime else { return }

        // Get current location string for overlay
        let locationString = locationService.locationString

        // Process video with overlay
        let overlayInfo = OverlayService.OverlayInfo(
            timestamp: recordingStart,
            locationString: locationString
        )

        overlayService.processVideo(inputURL: fileURL, overlayInfo: overlayInfo) { [weak self] result in
            guard let self = self else { return }

            switch result {
            case .success(let processedURL):
                self.saveRecording(fileURL: processedURL, duration: duration)

            case .failure(let error):
                logger.error("Failed to process overlay: \(error.localizedDescription, privacy: .public)")
                // Still save the recording without overlay
                self.saveRecording(fileURL: fileURL, duration: duration)
            }
        }
    }

    private func saveRecording(fileURL: URL, duration: TimeInterval) {
        guard let settingsRepository = settingsRepository,
              let recordingRepository = recordingRepository else { return }

        let fileName = fileURL.lastPathComponent
        let filePath = fileURL.path

        // Get file size
        let fileSize: Int64
        if let attributes = try? FileManager.default.attributesOfItem(atPath: filePath),
           let size = attributes[.size] as? Int64 {
            fileSize = size
        } else {
            fileSize = 0
        }

        let durationMs = Int64(duration * 1000)
        let settings = settingsRepository.settings

        // Determine upload status
        let uploadStatus: UploadStatus = (settings.uploadDestination == .localOnly) ? .skipped : .pending

        // Insert into database
        _ = recordingRepository.insertRecording(
            fileName: fileName,
            filePath: filePath,
            fileSize: fileSize,
            durationMs: durationMs,
            uploadStatus: uploadStatus,
            uploadDestination: settings.uploadDestination
        )

        // Check storage and cleanup if needed
        recordingRepository.cleanupOldestRecordings(untilBelowPercent: settings.maxStoragePercent)

        // Trigger upload based on destination
        switch settings.uploadDestination {
        case .dropbox:
            uploadService?.uploadPendingRecordings()
        case .icloud:
            icloudUploadService?.uploadPendingRecordings()
        case .localOnly:
            break
        }
    }

    // MARK: - Duration Timer

    private func startDurationTimer() {
        durationTimer?.invalidate()

        durationTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            guard let self = self, let startTime = self.recordingStartTime else { return }
            self.durationSeconds = Int(Date().timeIntervalSince(startTime))
        }
    }

    private func stopDurationTimer() {
        durationTimer?.invalidate()
        durationTimer = nil
        durationSeconds = 0
    }

    // MARK: - Cleanup

    deinit {
        cameraService.cleanup()
        stopDurationTimer()
    }
}
