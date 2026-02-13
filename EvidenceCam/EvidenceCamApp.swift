//
//  EvidenceCamApp.swift
//  EvidenceCam
//
//  Created for iOS version of Evidence Cam
//

import SwiftUI
import BackgroundTasks
import os

private let logger = Logger(subsystem: "com.evidencecam.app", category: "EvidenceCamApp")

@main
struct EvidenceCamApp: App {
    // MARK: - State

    @StateObject private var settingsRepository: SettingsRepository
    @StateObject private var recordingRepository: RecordingRepository
    @StateObject private var dropboxAuthService: DropboxAuthService

    @State private var showPrivacyPolicy = false

    // MARK: - Initialization

    init() {
        let settings = SettingsRepository()
        let recordings = RecordingRepository()
        _settingsRepository = StateObject(wrappedValue: settings)
        _recordingRepository = StateObject(wrappedValue: recordings)
        _dropboxAuthService = StateObject(wrappedValue: DropboxAuthService(settingsRepository: settings))

        // Register background tasks
        BackgroundTaskManager.registerBackgroundTasks()

        logger.info("Evidence Cam iOS initialized")
    }

    // MARK: - Body

    var body: some Scene {
        WindowGroup {
            if settingsRepository.privacyPolicyAccepted {
                MainView()
                    .environmentObject(settingsRepository)
                    .environmentObject(recordingRepository)
                    .environmentObject(dropboxAuthService)
                    .onOpenURL { url in
                        handleIncomingURL(url)
                    }
                    .onReceive(NotificationCenter.default.publisher(for: UIApplication.didEnterBackgroundNotification)) { _ in
                        handleAppEnteringBackground()
                    }
                    .onReceive(NotificationCenter.default.publisher(for: UIApplication.willEnterForegroundNotification)) { _ in
                        handleAppBecomingActive()
                    }
            } else {
                PrivacyPolicyView(isPresented: $showPrivacyPolicy)
                    .environmentObject(settingsRepository)
                    .onAppear {
                        showPrivacyPolicy = true
                    }
            }
        }
    }

    // MARK: - Lifecycle Handlers

    private func handleIncomingURL(_ url: URL) {
        logger.info("Received URL: \(url, privacy: .public)")

        // Handle Dropbox OAuth callback
        if dropboxAuthService.handleAuthCallback(url: url) {
            logger.info("Dropbox OAuth handled")
        }
    }

    private func handleAppEnteringBackground() {
        logger.info("App entering background")

        let dropboxService = DropboxUploadService(
            authService: dropboxAuthService,
            recordingRepository: recordingRepository,
            settingsRepository: settingsRepository
        )
        let icloudService = ICloudUploadService(
            recordingRepository: recordingRepository,
            settingsRepository: settingsRepository
        )

        let backgroundTaskManager = BackgroundTaskManager(
            dropboxUploadService: dropboxService,
            icloudUploadService: icloudService,
            recordingRepository: recordingRepository,
            settingsRepository: settingsRepository
        )

        backgroundTaskManager.handleAppEnteringBackground()
    }

    private func handleAppBecomingActive() {
        logger.info("App becoming active")

        let dropboxService = DropboxUploadService(
            authService: dropboxAuthService,
            recordingRepository: recordingRepository,
            settingsRepository: settingsRepository
        )
        let icloudService = ICloudUploadService(
            recordingRepository: recordingRepository,
            settingsRepository: settingsRepository
        )

        let backgroundTaskManager = BackgroundTaskManager(
            dropboxUploadService: dropboxService,
            icloudUploadService: icloudService,
            recordingRepository: recordingRepository,
            settingsRepository: settingsRepository
        )

        backgroundTaskManager.handleAppBecomingActive()
    }
}
