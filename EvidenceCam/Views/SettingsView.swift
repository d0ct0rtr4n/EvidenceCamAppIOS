//
//  SettingsView.swift
//  EvidenceCam
//
//  Settings screen
//

import SwiftUI

struct SettingsView: View {
    // MARK: - Environment

    @Environment(\.dismiss) var dismiss
    @EnvironmentObject var settingsRepository: SettingsRepository

    // MARK: - State

    @State private var settings: AppSettings = .default
    @EnvironmentObject var dropboxAuthService: DropboxAuthService
    @State private var showAlert = false
    @State private var alertMessage = ""

    // MARK: - Body

    var body: some View {
        NavigationView {
            Form {
                // Recording Settings
                Section("Recording") {
                    Picker("Video Quality", selection: $settings.videoQuality) {
                        ForEach(VideoQuality.allCases, id: \.self) { quality in
                            Text(quality.displayName).tag(quality)
                        }
                    }

                    Picker("Segment Duration", selection: $settings.segmentDuration) {
                        ForEach(SegmentDuration.allCases, id: \.self) { duration in
                            Text(duration.displayName).tag(duration)
                        }
                    }

                    Toggle("Record Audio", isOn: $settings.enableAudio)

                    VStack(alignment: .leading, spacing: 4) {
                        Toggle("Prevent Screen Lock", isOn: $settings.preventScreenLock)

                        Text("Leaving the app or locking the screen will pause recording. Keep this enabled to avoid interruptions.")
                            .font(.caption)
                            .foregroundColor(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    Toggle("Show Preview", isOn: $settings.showPreview)

                    VStack(alignment: .leading, spacing: 4) {
                        Toggle("Enable Background Location", isOn: $settings.enableBackgroundLocation)

                        if settings.enableBackgroundLocation {
                            Text("⚠️ GPS will continue updating when app is backgrounded. This will request 'Always' location permission.")
                                .font(.caption)
                                .foregroundColor(.orange)
                                .fixedSize(horizontal: false, vertical: true)
                        } else {
                            Text("GPS updates only while app is active. Uses 'When In Use' permission.")
                                .font(.caption)
                                .foregroundColor(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }

                // Storage
                Section("Storage") {
                    VStack(alignment: .leading) {
                        Text("Max Storage: \(settings.maxStoragePercent)%")
                        Slider(value: Binding(
                            get: { Double(settings.maxStoragePercent) },
                            set: { settings.maxStoragePercent = Int($0) }
                        ), in: 50...95, step: 5)
                    }
                }

                // Cloud Upload
                Section("Cloud Upload") {
                    Picker("Upload Destination", selection: $settings.uploadDestination) {
                        ForEach(UploadDestination.allCases, id: \.self) { destination in
                            Text(destination.displayName).tag(destination)
                        }
                    }
                    .onChange(of: settings.uploadDestination) { _ in
                        settingsRepository.updateSettings(settings)
                    }

                    if settings.uploadDestination == .dropbox {
                        if dropboxAuthService.isAuthenticated {
                            HStack {
                                VStack(alignment: .leading) {
                                    Text("Connected")
                                        .font(.subheadline)
                                        .foregroundColor(.green)
                                    if let email = dropboxAuthService.accountEmail {
                                        Text(email)
                                            .font(.caption)
                                            .foregroundColor(.secondary)
                                    }
                                }
                                Spacer()
                                Button("Disconnect", role: .destructive) {
                                    dropboxAuthService.disconnect()
                                }
                            }
                        } else {
                            Button("Connect to Dropbox") {
                                connectToDropbox()
                            }
                        }

                        Toggle("WiFi Only", isOn: $settings.uploadOnWifiOnly)

                        Toggle("Auto-Delete After Upload", isOn: $settings.autoDeleteAfterUpload)
                    }

                    if settings.uploadDestination == .icloud {
                        if ICloudUploadService.isAvailable {
                            HStack {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundColor(.green)
                                Text("iCloud signed in")
                                    .font(.subheadline)
                                    .foregroundColor(.green)
                            }
                        } else {
                            HStack {
                                Image(systemName: "exclamationmark.triangle.fill")
                                    .foregroundColor(.orange)
                                Text("Sign in to iCloud in device Settings")
                                    .font(.subheadline)
                                    .foregroundColor(.orange)
                            }
                        }

                        Text("Files upload to iCloud Drive and appear in the Files app. Enable cellular iCloud sync in device Settings for mobile data uploads.")
                            .font(.caption)
                            .foregroundColor(.secondary)
                            .fixedSize(horizontal: false, vertical: true)

                        Toggle("Auto-Delete After Upload", isOn: $settings.autoDeleteAfterUpload)
                    }
                }

                // Tips
                Section {
                    VStack(alignment: .leading, spacing: 10) {
                        Label("Tips for Best Results", systemImage: "lightbulb.fill")
                            .font(.subheadline.bold())
                            .foregroundColor(.yellow)

                        tipRow("Use HD quality for balance of clarity and storage")
                        tipRow("Disable WiFi-only if you need quick uploads over mobile data")
                        tipRow("Share your Dropbox folder with a trusted contact beforehand so they can access recordings in real-time, even if you are unable to share later")
                        tipRow("Keep segments short for faster uploads")
                        tipRow("Enable auto-delete to save local storage")
                        tipRow("Mount your phone securely for stable footage")
                    }
                    .padding(.vertical, 4)
                }

                // App Info
                Section {
                    HStack {
                        Text("Version")
                        Spacer()
                        Text(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0")
                            .foregroundColor(.secondary)
                    }
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") {
                        settingsRepository.updateSettings(settings)
                        dismiss()
                    }
                }
            }
            .onAppear {
                settings = settingsRepository.settings
            }
            .alert("Info", isPresented: $showAlert) {
                Button("OK") {}
            } message: {
                Text(alertMessage)
            }
        }
    }

    // MARK: - Helpers

    private func tipRow(_ text: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Text("•")
                .foregroundColor(.secondary)
            Text(text)
                .font(.caption)
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: - Dropbox Actions

    private func connectToDropbox() {
        dropboxAuthService.authorize()
    }

}

// MARK: - Preview

struct SettingsView_Previews: PreviewProvider {
    static var previews: some View {
        SettingsView()
            .environmentObject(SettingsRepository())
    }
}
