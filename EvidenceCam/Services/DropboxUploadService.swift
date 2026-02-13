//
//  DropboxUploadService.swift
//  EvidenceCam
//
//  Service for uploading videos to Dropbox with retry logic
//

import Foundation
import SwiftyDropbox
import Combine
import os

private let logger = Logger(subsystem: "com.evidencecam.app", category: "DropboxUploadService")

class DropboxUploadService: ObservableObject {
    // MARK: - Published Properties

    @Published var uploadProgress: [UUID: Double] = [:]
    @Published var activeUploads: Set<UUID> = []

    // MARK: - Properties

    private let authService: DropboxAuthService
    private let recordingRepository: RecordingRepository
    private let settingsRepository: SettingsRepository

    private var uploadTasks: [UUID: URLSessionUploadTask] = [:]
    private var cancellables = Set<AnyCancellable>()

    // MARK: - Constants

    private let maxRetries = 3
    private let uploadFolder = "/EvidenceCam" // Folder in Dropbox

    // MARK: - Initialization

    init(authService: DropboxAuthService,
         recordingRepository: RecordingRepository,
         settingsRepository: SettingsRepository) {
        self.authService = authService
        self.recordingRepository = recordingRepository
        self.settingsRepository = settingsRepository
    }

    // MARK: - Upload Operations

    /// Upload a single recording to Dropbox
    func uploadRecording(_ recording: VideoRecording) {
        guard let client = authService.getClient() else {
            logger.error("Cannot upload: Not authenticated with Dropbox")
            recordingRepository.updateUploadStatus(recording: recording, status: .failed)
            recordingRepository.setError(recording: recording, error: "Not authenticated")
            return
        }

        guard !activeUploads.contains(recording.id) else {
            logger.warning("Upload already in progress for: \(recording.fileName, privacy: .public)")
            return
        }

        // Check WiFi requirement
        let settings = settingsRepository.settings
        if settings.uploadOnWifiOnly && !isConnectedToWiFi() {
            logger.warning("WiFi required for upload, waiting...")
            return
        }

        // Mark as uploading
        activeUploads.insert(recording.id)
        recordingRepository.updateUploadStatus(recording: recording, status: .uploading)

        let fileURL = URL(fileURLWithPath: recording.filePath)
        let remotePath = "/\(recording.fileName)"

        logger.info("Starting upload: \(recording.fileName, privacy: .public)")

        // Start upload
        client.files.upload(
            path: remotePath,
            mode: .add,
            autorename: true,
            clientModified: recording.recordedAt,
            mute: false,
            input: fileURL
        )
        .progress { progress in
            DispatchQueue.main.async {
                self.uploadProgress[recording.id] = progress.fractionCompleted
            }
        }
        .response { response, error in
            self.handleUploadResponse(recording: recording, response: response, error: error)
        }
    }

    /// Upload all pending recordings
    func uploadPendingRecordings() {
        let pendingRecordings = recordingRepository.getPendingUploads()

        guard !pendingRecordings.isEmpty else {
            logger.debug("No pending uploads")
            return
        }

        logger.info("Uploading \(pendingRecordings.count, privacy: .public) pending recording(s)")

        for recording in pendingRecordings {
            uploadRecording(recording)
        }
    }

    /// Cancel an active upload
    func cancelUpload(for recordingId: UUID) {
        if let task = uploadTasks[recordingId] {
            task.cancel()
            uploadTasks.removeValue(forKey: recordingId)
        }

        activeUploads.remove(recordingId)
        uploadProgress.removeValue(forKey: recordingId)
    }

    // MARK: - Response Handling

    private func handleUploadResponse(recording: VideoRecording,
                                     response: Files.FileMetadata?,
                                     error: CallError<Files.UploadError>?) {
        DispatchQueue.main.async {
            self.activeUploads.remove(recording.id)
            self.uploadProgress.removeValue(forKey: recording.id)
        }

        if let error = error {
            logger.error("Upload failed: \(recording.fileName, privacy: .public) - \(error, privacy: .public)")
            handleUploadError(recording: recording, error: error)
            return
        }

        if let metadata = response {
            logger.info("Upload successful: \(recording.fileName, privacy: .public)")
            let remoteUrl = "https://www.dropbox.com/home\(metadata.pathDisplay ?? "")"

            recordingRepository.updateUploadStatus(recording: recording, status: .completed)
            recordingRepository.updateRemoteUrl(recording: recording, url: remoteUrl)

            // Auto-delete if enabled
            let settings = settingsRepository.settings
            if settings.autoDeleteAfterUpload {
                recordingRepository.deleteRecording(recording)
                logger.info("Auto-deleted local file after successful upload")
            }
        }
    }

    private func handleUploadError(recording: VideoRecording, error: CallError<Files.UploadError>) {
        let errorMessage = error.description

        // Check if we should retry
        if recording.retryCount < maxRetries {
            recordingRepository.incrementRetryCount(recording: recording)
            recordingRepository.setError(recording: recording, error: errorMessage)

            // Retry after delay
            let retryDelay = Double(recording.retryCount) * 5.0 // 5s, 10s, 15s
            logger.warning("Retrying upload in \(retryDelay, privacy: .public)s (attempt \(recording.retryCount + 1, privacy: .public)/\(self.maxRetries, privacy: .public))")

            DispatchQueue.main.asyncAfter(deadline: .now() + retryDelay) { [weak self] in
                self?.uploadRecording(recording)
            }
        } else {
            // Max retries reached
            logger.error("Max retries reached for: \(recording.fileName, privacy: .public)")
            recordingRepository.updateUploadStatus(recording: recording, status: .failed)
            recordingRepository.setError(recording: recording, error: errorMessage)
        }
    }

    // MARK: - Network Helpers

    private func isConnectedToWiFi() -> Bool {
        // TODO: Implement proper network type detection
        // For now, return true to allow uploads
        // You can use NWPathMonitor from Network framework for proper detection
        return true
    }

    // MARK: - Batch Operations

    /// Retry all failed uploads
    func retryFailedUploads() {
        let request = VideoRecording.fetchRequest()
        request.predicate = NSPredicate(format: "uploadStatusRaw == %@", UploadStatus.failed.rawValue)

        guard let context = recordingRepository.recordings.first?.managedObjectContext,
              let failedRecordings = try? context.fetch(request) else {
            return
        }

        logger.info("Retrying \(failedRecordings.count, privacy: .public) failed upload(s)")

        for recording in failedRecordings {
            // Reset retry count and status
            recording.retryCount = 0
            recordingRepository.updateUploadStatus(recording: recording, status: .pending)

            // Start upload
            uploadRecording(recording)
        }
    }

    // MARK: - Cleanup

    func cancelAllUploads() {
        for (id, task) in uploadTasks {
            task.cancel()
            activeUploads.remove(id)
            uploadProgress.removeValue(forKey: id)
        }
        uploadTasks.removeAll()
    }
}

// MARK: - Background Upload Support

extension DropboxUploadService {
    /// Register background upload task
    /// Called when app enters background with pending uploads
    func scheduleBackgroundUpload(completion: @escaping (Bool) -> Void) {
        // Background uploads in iOS require URLSession background configuration
        // or using BGAppRefreshTask for periodic checks

        let pendingCount = recordingRepository.getPendingUploads().count

        guard pendingCount > 0 else {
            logger.debug("No pending uploads to schedule")
            completion(false)
            return
        }

        logger.info("Scheduled background upload for \(pendingCount, privacy: .public) recording(s)")

        // For now, just trigger immediate upload
        // In production, you would schedule a BGAppRefreshTask here
        uploadPendingRecordings()

        completion(true)
    }
}
