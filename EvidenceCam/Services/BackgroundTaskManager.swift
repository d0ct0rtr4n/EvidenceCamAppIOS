//
//  BackgroundTaskManager.swift
//  EvidenceCam
//
//  Manages background tasks for video uploads and processing
//

import Foundation
import BackgroundTasks
import UIKit
import os

private let logger = Logger(subsystem: "com.evidencecam.app", category: "BackgroundTaskManager")

class BackgroundTaskManager {
    // MARK: - Constants

    static let uploadTaskIdentifier = "com.evidencecam.upload"
    static let refreshTaskIdentifier = "com.evidencecam.refresh"

    // MARK: - Properties

    private let dropboxUploadService: DropboxUploadService
    private let icloudUploadService: ICloudUploadService
    private let recordingRepository: RecordingRepository
    private let settingsRepository: SettingsRepository

    // MARK: - Initialization

    init(dropboxUploadService: DropboxUploadService,
         icloudUploadService: ICloudUploadService,
         recordingRepository: RecordingRepository,
         settingsRepository: SettingsRepository) {
        self.dropboxUploadService = dropboxUploadService
        self.icloudUploadService = icloudUploadService
        self.recordingRepository = recordingRepository
        self.settingsRepository = settingsRepository
    }

    // MARK: - Registration

    /// Register background tasks with the system
    /// Call this in AppDelegate's application(_:didFinishLaunchingWithOptions:)
    static func registerBackgroundTasks() {
        // Register upload processing task
        BGTaskScheduler.shared.register(
            forTaskWithIdentifier: uploadTaskIdentifier,
            using: nil
        ) { task in
            guard let processingTask = task as? BGProcessingTask else {
                task.setTaskCompleted(success: false)
                return
            }
            BackgroundTaskManager.handleUploadTask(processingTask)
        }

        // Register app refresh task
        BGTaskScheduler.shared.register(
            forTaskWithIdentifier: refreshTaskIdentifier,
            using: nil
        ) { task in
            guard let refreshTask = task as? BGAppRefreshTask else {
                task.setTaskCompleted(success: false)
                return
            }
            BackgroundTaskManager.handleRefreshTask(refreshTask)
        }
    }

    // MARK: - Scheduling

    /// Schedule a background upload task
    func scheduleUploadTask() {
        let request = BGProcessingTaskRequest(identifier: Self.uploadTaskIdentifier)

        // Require network and allow over cellular if setting allows
        request.requiresNetworkConnectivity = true
        request.requiresExternalPower = false

        // Try to schedule earliest (iOS will optimize actual timing)
        request.earliestBeginDate = Date(timeIntervalSinceNow: 60) // 1 minute

        do {
            try BGTaskScheduler.shared.submit(request)
            logger.info("Upload task scheduled")
        } catch {
            logger.error("Failed to schedule upload task: \(error, privacy: .public)")
        }
    }

    /// Schedule app refresh for checking pending uploads
    func scheduleAppRefresh() {
        let request = BGAppRefreshTaskRequest(identifier: Self.refreshTaskIdentifier)
        request.earliestBeginDate = Date(timeIntervalSinceNow: 15 * 60) // 15 minutes

        do {
            try BGTaskScheduler.shared.submit(request)
            logger.info("App refresh scheduled")
        } catch {
            logger.error("Failed to schedule app refresh: \(error, privacy: .public)")
        }
    }

    // MARK: - Task Handlers

    /// Handle background upload task
    private static func handleUploadTask(_ task: BGProcessingTask) {
        logger.info("Background upload task started")

        let settingsRepo = SettingsRepository()
        let recordingsRepo = RecordingRepository()
        let manager = BackgroundTaskManager(
            dropboxUploadService: DropboxUploadService(
                authService: DropboxAuthService(settingsRepository: settingsRepo),
                recordingRepository: recordingsRepo,
                settingsRepository: settingsRepo
            ),
            icloudUploadService: ICloudUploadService(
                recordingRepository: recordingsRepo,
                settingsRepository: settingsRepo
            ),
            recordingRepository: recordingsRepo,
            settingsRepository: settingsRepo
        )
        manager.scheduleUploadTask()

        // Set expiration handler
        task.expirationHandler = {
            logger.warning("Background upload task expired")
            manager.dropboxUploadService.cancelAllUploads()
            manager.icloudUploadService.cancelAllUploads()
        }

        // Perform upload based on current destination
        manager.triggerPendingUploads()
        task.setTaskCompleted(success: true)
    }

    /// Handle app refresh task
    private static func handleRefreshTask(_ task: BGAppRefreshTask) {
        logger.info("Background refresh task started")

        let settingsRepo = SettingsRepository()
        let recordingsRepo = RecordingRepository()
        let manager = BackgroundTaskManager(
            dropboxUploadService: DropboxUploadService(
                authService: DropboxAuthService(settingsRepository: settingsRepo),
                recordingRepository: recordingsRepo,
                settingsRepository: settingsRepo
            ),
            icloudUploadService: ICloudUploadService(
                recordingRepository: recordingsRepo,
                settingsRepository: settingsRepo
            ),
            recordingRepository: recordingsRepo,
            settingsRepository: settingsRepo
        )

        // Schedule next refresh
        manager.scheduleAppRefresh()

        // Set expiration handler
        task.expirationHandler = {
            logger.warning("Background refresh expired")
            task.setTaskCompleted(success: false)
        }

        // Check for pending uploads
        let pendingCount = manager.recordingRepository.getPendingUploads().count

        if pendingCount > 0 {
            logger.info("Found \(pendingCount, privacy: .public) pending uploads")
            manager.scheduleUploadTask()
        }

        task.setTaskCompleted(success: true)
    }

    // MARK: - Upload Trigger

    private func triggerPendingUploads() {
        switch settingsRepository.settings.uploadDestination {
        case .dropbox:
            dropboxUploadService.uploadPendingRecordings()
        case .icloud:
            icloudUploadService.uploadPendingRecordings()
        case .localOnly:
            break
        }
    }

    // MARK: - Manual Background Execution

    /// Begin a background task when app enters background
    /// Returns a UIBackgroundTaskIdentifier that should be ended when done
    static func beginBackgroundTask(name: String, completion: @escaping () -> Void) -> UIBackgroundTaskIdentifier {
        var taskID: UIBackgroundTaskIdentifier = .invalid

        taskID = UIApplication.shared.beginBackgroundTask(withName: name) {
            // Task is about to expire
            logger.warning("Background task '\(name, privacy: .public)' expiring")
            completion()
            if taskID != .invalid {
                UIApplication.shared.endBackgroundTask(taskID)
                taskID = .invalid
            }
        }

        return taskID
    }

    /// End a background task
    static func endBackgroundTask(_ taskID: UIBackgroundTaskIdentifier) {
        if taskID != .invalid {
            UIApplication.shared.endBackgroundTask(taskID)
        }
    }
}

// MARK: - App Lifecycle Integration

extension BackgroundTaskManager {
    /// Call this when app enters background with active recordings or pending uploads
    func handleAppEnteringBackground() {
        let pendingCount = recordingRepository.getPendingUploads().count

        if pendingCount > 0 {
            logger.info("App entering background with \(pendingCount, privacy: .public) pending uploads")
            scheduleUploadTask()
            scheduleAppRefresh()
        }
    }

    /// Call this when app becomes active
    func handleAppBecomingActive() {
        logger.info("App becoming active")

        // Trigger any pending uploads immediately
        triggerPendingUploads()
    }
}
