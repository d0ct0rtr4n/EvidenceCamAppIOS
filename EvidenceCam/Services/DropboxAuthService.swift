//
//  DropboxAuthService.swift
//  EvidenceCam
//
//  Dropbox OAuth2 authentication service using SwiftyDropbox SDK
//

import Foundation
import SwiftyDropbox
import Combine
import UIKit
import os

private let logger = Logger(subsystem: "com.evidencecam.app", category: "DropboxAuthService")

class DropboxAuthService: ObservableObject {
    // MARK: - Published Properties

    @Published var isAuthenticated: Bool = false
    @Published var accountEmail: String?

    // MARK: - Properties

    private let settingsRepository: SettingsRepository
    private var cancellables = Set<AnyCancellable>()

    // MARK: - Configuration

    /// Loaded from Secrets.plist (gitignored). See Secrets.plist.example for template.
    private static let APP_KEY: String = {
        guard let path = Bundle.main.path(forResource: "Secrets", ofType: "plist"),
              let dict = NSDictionary(contentsOfFile: path),
              let key = dict["DROPBOX_APP_KEY"] as? String else {
            logger.error("Missing Secrets.plist or DROPBOX_APP_KEY. Copy Secrets.plist.example to Secrets.plist and add your key.")
            return ""
        }
        return key
    }()
    private static let REDIRECT_URI = "evidencecam://dropbox/oauth"

    // MARK: - Initialization

    init(settingsRepository: SettingsRepository) {
        self.settingsRepository = settingsRepository

        // Setup Dropbox SDK
        setupDropboxSDK()

        // Check if already authenticated
        checkAuthenticationStatus()
    }

    // MARK: - SDK Setup

    private static var isSDKSetup = false

    private func setupDropboxSDK() {
        guard !Self.isSDKSetup else { return }
        Self.isSDKSetup = true
        DropboxClientsManager.setupWithAppKey(Self.APP_KEY)
    }

    // MARK: - Authentication Status

    private func checkAuthenticationStatus() {
        if let config = settingsRepository.dropboxConfig {
            isAuthenticated = true
            accountEmail = config.accountEmail
        } else {
            isAuthenticated = false
            accountEmail = nil
        }
    }

    // MARK: - OAuth Flow

    /// Start OAuth2 authorization flow
    /// Call this when user taps "Connect Dropbox" button
    func authorize() {
        // Configure scopes
        let scopeRequest = ScopeRequest(
            scopeType: .user,
            scopes: [
                "files.content.write",
                "account_info.read"
            ],
            includeGrantedScopes: false
        )

        // Get the topmost view controller for presenting OAuth
        guard let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
              var topVC = scene.windows.first?.rootViewController else {
            logger.error("Could not find root view controller for Dropbox OAuth")
            return
        }
        while let presented = topVC.presentedViewController {
            topVC = presented
        }

        // Start OAuth flow
        DropboxClientsManager.authorizeFromControllerV2(
            UIApplication.shared,
            controller: topVC,
            loadingStatusDelegate: nil,
            openURL: { (url: URL) -> Void in
                UIApplication.shared.open(url, options: [:], completionHandler: nil)
            },
            scopeRequest: scopeRequest
        )
    }

    /// Handle OAuth callback from URL
    /// Call this in your AppDelegate/SceneDelegate when handling URL schemes
    func handleAuthCallback(url: URL) -> Bool {
        let oauthCompletion: DropboxOAuthCompletion = { result in
            guard let result = result else { return }
            switch result {
            case .success(let token):
                logger.info("Dropbox authentication successful")
                self.saveAuthToken(token)

            case .cancel:
                logger.warning("Dropbox authentication cancelled")

            case .error(let error, let description):
                logger.error("Dropbox authentication error: \(error, privacy: .public) - \(description ?? "", privacy: .public)")

            @unknown default:
                logger.error("Unknown Dropbox authentication result")
            }
        }

        let canHandle = DropboxClientsManager.handleRedirectURL(url, includeBackgroundClient: false, completion: oauthCompletion)
        return canHandle
    }

    // MARK: - Token Management

    private func saveAuthToken(_ token: DropboxAccessToken) {
        // Fetch account info
        if let client = DropboxClientsManager.authorizedClient {
            client.users.getCurrentAccount().response { response, error in
                let email = response?.email ?? "Unknown"
                let accountId = response?.accountId ?? ""

                // Create and save config
                let expiresAt = token.tokenExpirationTimestamp.map { Date(timeIntervalSince1970: $0) }
                let config = DropboxConfig(
                    accessToken: token.accessToken,
                    refreshToken: token.refreshToken,
                    expiresAt: expiresAt,
                    accountId: accountId,
                    accountEmail: email
                )

                self.settingsRepository.saveDropboxConfig(config)

                DispatchQueue.main.async {
                    self.isAuthenticated = true
                    self.accountEmail = email
                }
            }
        }
    }

    /// Disconnect Dropbox account
    func disconnect() {
        // Revoke token and clear local credentials
        DropboxClientsManager.unlinkClients()
        settingsRepository.saveDropboxConfig(nil)

        isAuthenticated = false
        accountEmail = nil
    }

    // MARK: - Client Access

    /// Get authorized Dropbox client for API calls
    /// Returns nil if not authenticated
    func getClient() -> DropboxClient? {
        // First try to use the SDK's authorized client
        if let client = DropboxClientsManager.authorizedClient {
            return client
        }

        // If not available, try to restore from saved config
        guard let config = settingsRepository.dropboxConfig else {
            return nil
        }

        // Create client from saved token
        let client = DropboxClient(accessToken: config.accessToken)
        return client
    }

    /// Test the connection by fetching account info
    func testConnection(completion: @escaping (Result<String, Error>) -> Void) {
        guard let client = getClient() else {
            completion(.failure(DropboxError.notAuthenticated))
            return
        }

        client.users.getCurrentAccount().response { response, error in
            if let error = error {
                completion(.failure(error))
            } else if let account = response {
                completion(.success(account.email))
            } else {
                completion(.failure(DropboxError.unknownError))
            }
        }
    }
}

// MARK: - Errors

enum DropboxError: LocalizedError {
    case notAuthenticated
    case uploadFailed(String)
    case unknownError

    var errorDescription: String? {
        switch self {
        case .notAuthenticated:
            return "Not authenticated with Dropbox"
        case .uploadFailed(let message):
            return "Upload failed: \(message)"
        case .unknownError:
            return "An unknown error occurred"
        }
    }
}
