//
//  ICloudUploadService.swift
//  EvidenceCam
//
//  Service for uploading videos to iCloud Drive
//

import Foundation
import Combine
import os

private let logger = Logger(subsystem: "com.evidencecam.app", category: "ICloudUploadService")

class ICloudUploadService: ObservableObject {
    // MARK: - Published Properties

    @Published var uploadProgress: [UUID: Double] = [:]
    @Published var activeUploads: Set<UUID> = []

    // MARK: - Properties

    private let recordingRepository: RecordingRepository
    private let settingsRepository: SettingsRepository
    private var metadataQueries: [UUID: NSMetadataQuery] = [:]
    private let uploadQueue = DispatchQueue(label: "com.evidencecam.icloud-upload", qos: .userInitiated)

    // MARK: - Constants

    private let maxRetries = 3

    // MARK: - Initialization

    init(recordingRepository: RecordingRepository, settingsRepository: SettingsRepository) {
        self.recordingRepository = recordingRepository
        self.settingsRepository = settingsRepository
    }

    // MARK: - Availability

    static var isAvailable: Bool {
        FileManager.default.ubiquityIdentityToken != nil
    }

    // MARK: - Upload Operations

    func uploadRecording(_ recording: VideoRecording) {
        guard ICloudUploadService.isAvailable else {
            logger.error("Cannot upload: iCloud not available")
            recordingRepository.updateUploadStatus(recording: recording, status: .failed)
            recordingRepository.setError(recording: recording, error: "iCloud not signed in")
            return
        }

        guard !activeUploads.contains(recording.id) else {
            logger.warning("Upload already in progress for: \(recording.fileName, privacy: .public)")
            return
        }

        DispatchQueue.main.async {
            self.activeUploads.insert(recording.id)
        }
        recordingRepository.updateUploadStatus(recording: recording, status: .uploading)

        let sourceURL = URL(fileURLWithPath: recording.filePath)
        let recordingId = recording.id
        let fileName = recording.fileName

        logger.info("Starting iCloud upload: \(fileName, privacy: .public)")

        uploadQueue.async { [weak self] in
            guard let self = self else { return }

            guard let containerURL = FileManager.default.url(forUbiquityContainerIdentifier: nil)?.appendingPathComponent("Documents") else {
                logger.error("Failed to access iCloud container")
                DispatchQueue.main.async {
                    self.activeUploads.remove(recordingId)
                    self.recordingRepository.updateUploadStatus(recording: recording, status: .failed)
                    self.recordingRepository.setError(recording: recording, error: "Cannot access iCloud Drive container")
                }
                return
            }

            // Ensure Documents directory exists
            if !FileManager.default.fileExists(atPath: containerURL.path) {
                try? FileManager.default.createDirectory(at: containerURL, withIntermediateDirectories: true)
            }

            let destinationURL = containerURL.appendingPathComponent(fileName)

            // Use NSFileCoordinator for safe file operations
            let coordinator = NSFileCoordinator(filePresenter: nil)
            var coordinationError: NSError?

            coordinator.coordinate(writingItemAt: destinationURL, options: .forMerging, error: &coordinationError) { newURL in
                do {
                    // Remove existing file if present (re-upload case)
                    if FileManager.default.fileExists(atPath: newURL.path) {
                        try FileManager.default.removeItem(at: newURL)
                    }

                    try FileManager.default.copyItem(at: sourceURL, to: newURL)
                    logger.info("File copied to iCloud container: \(fileName, privacy: .public)")

                    // Start monitoring upload progress
                    DispatchQueue.main.async {
                        self.monitorUploadProgress(for: newURL, recordingId: recordingId, recording: recording)
                    }
                } catch {
                    logger.error("Failed to copy file to iCloud: \(error.localizedDescription, privacy: .public)")
                    DispatchQueue.main.async {
                        self.activeUploads.remove(recordingId)
                        self.uploadProgress.removeValue(forKey: recordingId)
                    }
                    self.handleUploadError(recording: recording, errorMessage: error.localizedDescription)
                }
            }

            if let error = coordinationError {
                logger.error("File coordination error: \(error.localizedDescription, privacy: .public)")
                DispatchQueue.main.async {
                    self.activeUploads.remove(recordingId)
                    self.uploadProgress.removeValue(forKey: recordingId)
                }
                self.handleUploadError(recording: recording, errorMessage: error.localizedDescription)
            }
        }
    }

    func uploadPendingRecordings() {
        let pendingRecordings = recordingRepository.getPendingUploads()

        guard !pendingRecordings.isEmpty else {
            logger.debug("No pending iCloud uploads")
            return
        }

        logger.info("Uploading \(pendingRecordings.count, privacy: .public) pending recording(s) to iCloud")

        for recording in pendingRecordings {
            uploadRecording(recording)
        }
    }

    func cancelAllUploads() {
        for (id, query) in metadataQueries {
            query.stop()
            activeUploads.remove(id)
            uploadProgress.removeValue(forKey: id)
        }
        metadataQueries.removeAll()
    }

    // MARK: - Progress Monitoring

    private func monitorUploadProgress(for fileURL: URL, recordingId: UUID, recording: VideoRecording) {
        let query = NSMetadataQuery()
        query.searchScopes = [NSMetadataQueryUbiquitousDocumentsScope]
        query.predicate = NSPredicate(format: "%K == %@", NSMetadataItemFSNameKey, fileURL.lastPathComponent)

        metadataQueries[recordingId] = query

        // Observe query updates
        NotificationCenter.default.addObserver(
            forName: .NSMetadataQueryDidUpdate,
            object: query,
            queue: .main
        ) { [weak self] _ in
            self?.checkProgress(query: query, recordingId: recordingId, recording: recording)
        }

        NotificationCenter.default.addObserver(
            forName: .NSMetadataQueryDidFinishGathering,
            object: query,
            queue: .main
        ) { [weak self] _ in
            self?.checkProgress(query: query, recordingId: recordingId, recording: recording)
        }

        query.start()
    }

    private func checkProgress(query: NSMetadataQuery, recordingId: UUID, recording: VideoRecording) {
        query.disableUpdates()
        defer { query.enableUpdates() }

        guard let item = query.results.first as? NSMetadataItem else { return }

        // Check upload progress
        if let percentUploaded = item.value(forAttribute: NSMetadataUbiquitousItemPercentUploadedKey) as? NSNumber {
            let progress = Double(truncating: percentUploaded) / 100.0
            uploadProgress[recordingId] = progress
        }

        // Check if fully uploaded
        if let isUploaded = item.value(forAttribute: NSMetadataUbiquitousItemIsUploadedKey) as? Bool, isUploaded {
            logger.info("iCloud upload complete: \(recording.fileName, privacy: .public)")

            // Clean up monitoring
            query.stop()
            metadataQueries.removeValue(forKey: recordingId)
            activeUploads.remove(recordingId)
            uploadProgress.removeValue(forKey: recordingId)

            recordingRepository.updateUploadStatus(recording: recording, status: .completed)
            recordingRepository.updateRemoteUrl(recording: recording, url: "icloud://Documents/\(recording.fileName)")

            // Auto-delete if enabled
            if settingsRepository.settings.autoDeleteAfterUpload {
                recordingRepository.deleteRecording(recording)
                logger.info("Auto-deleted local file after iCloud upload")
            }
        }

        // Check for errors
        if let uploadError = item.value(forAttribute: NSMetadataUbiquitousItemUploadingErrorKey) as? NSError {
            logger.error("iCloud upload error: \(uploadError.localizedDescription, privacy: .public)")

            query.stop()
            metadataQueries.removeValue(forKey: recordingId)
            activeUploads.remove(recordingId)
            uploadProgress.removeValue(forKey: recordingId)

            handleUploadError(recording: recording, errorMessage: uploadError.localizedDescription)
        }
    }

    // MARK: - Error Handling

    private func handleUploadError(recording: VideoRecording, errorMessage: String) {
        if recording.retryCount < maxRetries {
            recordingRepository.incrementRetryCount(recording: recording)
            recordingRepository.setError(recording: recording, error: errorMessage)

            let retryDelay = Double(recording.retryCount + 1) * 5.0
            logger.warning("Retrying iCloud upload in \(retryDelay, privacy: .public)s (attempt \(recording.retryCount + 1, privacy: .public)/\(self.maxRetries, privacy: .public))")

            DispatchQueue.main.asyncAfter(deadline: .now() + retryDelay) { [weak self] in
                self?.uploadRecording(recording)
            }
        } else {
            logger.error("Max retries reached for: \(recording.fileName, privacy: .public)")
            recordingRepository.updateUploadStatus(recording: recording, status: .failed)
            recordingRepository.setError(recording: recording, error: errorMessage)
        }
    }
}
