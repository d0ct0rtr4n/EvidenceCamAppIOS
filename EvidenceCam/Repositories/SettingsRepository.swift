//
//  SettingsRepository.swift
//  EvidenceCam
//
//  Created for iOS version of Evidence Cam
//

import Foundation
import Combine
import Security

class SettingsRepository: ObservableObject {
    // MARK: - Published Properties

    @Published private(set) var settings: AppSettings
    @Published private(set) var dropboxConfig: DropboxConfig?
    @Published private(set) var privacyPolicyAccepted: Bool

    // MARK: - UserDefaults Keys

    private enum Keys {
        static let settings = "app_settings"
        static let privacyPolicyAccepted = "privacy_policy_accepted"
        static let dropboxConfig = "dropbox_config"
    }

    // MARK: - Initialization

    init() {
        // Load settings
        if let data = UserDefaults.standard.data(forKey: Keys.settings),
           let decoded = try? JSONDecoder().decode(AppSettings.self, from: data) {
            self.settings = decoded
        } else {
            self.settings = .default
        }

        // Load privacy policy acceptance
        self.privacyPolicyAccepted = UserDefaults.standard.bool(forKey: Keys.privacyPolicyAccepted)

        // Load Dropbox config from Keychain (secure storage)
        self.dropboxConfig = loadDropboxConfigFromKeychain()
    }

    // MARK: - Settings Updates

    func updateSettings(_ newSettings: AppSettings) {
        settings = newSettings
        save()
    }

    func updateVideoQuality(_ quality: VideoQuality) {
        settings.videoQuality = quality
        save()
    }

    func updateSegmentDuration(_ duration: SegmentDuration) {
        settings.segmentDuration = duration
        save()
    }

    func updateMaxStoragePercent(_ percent: Int) {
        settings.maxStoragePercent = percent
        save()
    }

    func updateUploadOnWifiOnly(_ wifiOnly: Bool) {
        settings.uploadOnWifiOnly = wifiOnly
        save()
    }

    func updateEnableAudio(_ enabled: Bool) {
        settings.enableAudio = enabled
        save()
    }

    func updateAutoDeleteAfterUpload(_ autoDelete: Bool) {
        settings.autoDeleteAfterUpload = autoDelete
        save()
    }

    func updatePreventScreenLock(_ prevent: Bool) {
        settings.preventScreenLock = prevent
        save()
    }

    func updateShowPreview(_ show: Bool) {
        settings.showPreview = show
        save()
    }

    func updateEnableBackgroundLocation(_ enable: Bool) {
        settings.enableBackgroundLocation = enable
        save()
    }

    func updateUploadDestination(_ destination: UploadDestination) {
        settings.uploadDestination = destination
        save()
    }

    private func save() {
        if let encoded = try? JSONEncoder().encode(settings) {
            UserDefaults.standard.set(encoded, forKey: Keys.settings)
        }
    }

    // MARK: - Privacy Policy

    func acceptPrivacyPolicy() {
        privacyPolicyAccepted = true
        UserDefaults.standard.set(true, forKey: Keys.privacyPolicyAccepted)
    }

    // MARK: - Dropbox Configuration (Keychain Storage)

    func saveDropboxConfig(_ config: DropboxConfig?) {
        dropboxConfig = config

        if let config = config {
            // Store in Keychain (secure)
            if let encoded = try? JSONEncoder().encode(config) {
                let query: [String: Any] = [
                    kSecClass as String: kSecClassGenericPassword,
                    kSecAttrAccount as String: "dropbox_token",
                    kSecValueData as String: encoded
                ]

                // Delete existing
                SecItemDelete(query as CFDictionary)

                // Add new
                SecItemAdd(query as CFDictionary, nil)
            }
        } else {
            // Remove from Keychain
            let query: [String: Any] = [
                kSecClass as String: kSecClassGenericPassword,
                kSecAttrAccount as String: "dropbox_token"
            ]
            SecItemDelete(query as CFDictionary)
        }
    }

    private func loadDropboxConfigFromKeychain() -> DropboxConfig? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrAccount as String: "dropbox_token",
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]

        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)

        guard status == errSecSuccess,
              let data = result as? Data,
              let config = try? JSONDecoder().decode(DropboxConfig.self, from: data) else {
            return nil
        }

        return config
    }
}
