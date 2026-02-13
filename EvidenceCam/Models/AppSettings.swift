//
//  AppSettings.swift
//  EvidenceCam
//
//  Created for iOS version of Evidence Cam
//

import Foundation

struct AppSettings: Codable {
    var uploadDestination: UploadDestination
    var videoQuality: VideoQuality
    var segmentDuration: SegmentDuration
    var maxStoragePercent: Int
    var uploadOnWifiOnly: Bool
    var enableAudio: Bool
    var autoDeleteAfterUpload: Bool
    var preventScreenLock: Bool
    var showPreview: Bool
    var enableBackgroundLocation: Bool  // App Store compliance: opt-in only

    static var `default`: AppSettings {
        AppSettings(
            uploadDestination: .localOnly,
            videoQuality: .hd,
            segmentDuration: .min2,
            maxStoragePercent: 90,
            uploadOnWifiOnly: false,
            enableAudio: true,
            autoDeleteAfterUpload: false,
            preventScreenLock: true,
            showPreview: true,
            enableBackgroundLocation: false  // Default OFF for App Store approval
        )
    }
}

// MARK: - Dropbox Configuration

struct DropboxConfig: Codable {
    var accessToken: String
    var refreshToken: String?
    var expiresAt: Date?
    var accountId: String
    var accountEmail: String

    init(accessToken: String, refreshToken: String? = nil, expiresAt: Date? = nil, accountId: String, accountEmail: String) {
        self.accessToken = accessToken
        self.refreshToken = refreshToken
        self.expiresAt = expiresAt
        self.accountId = accountId
        self.accountEmail = accountEmail
    }
}
