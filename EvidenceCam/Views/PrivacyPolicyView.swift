//
//  PrivacyPolicyView.swift
//  EvidenceCam
//
//  Privacy policy acceptance screen
//

import SwiftUI

struct PrivacyPolicyView: View {
    // MARK: - Environment

    @EnvironmentObject var settingsRepository: SettingsRepository
    @Binding var isPresented: Bool

    // MARK: - State

    @State private var showFullPolicy = false

    // MARK: - Body

    var body: some View {
        NavigationView {
            VStack(spacing: 20) {
                Spacer()

                Image(systemName: "hand.raised.fill")
                    .font(.system(size: 60))
                    .foregroundColor(.blue)

                Text("Privacy Policy")
                    .font(.title.bold())

                Text("This app records video and audio. You are responsible for complying with local recording laws.")
                    .multilineTextAlignment(.center)
                    .padding(.horizontal)

                Spacer()

                Button(action: {
                    settingsRepository.acceptPrivacyPolicy()
                }) {
                    Text("I Accept")
                        .font(.headline)
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(Color.blue)
                        .cornerRadius(10)
                }
                .padding(.horizontal)

                Button("View Full Policy") {
                    showFullPolicy = true
                }
                .padding(.bottom)
            }
            .navigationBarHidden(true)
            .sheet(isPresented: $showFullPolicy) {
                FullPolicyView()
            }
        }
    }
}

// MARK: - Full Policy View

private struct FullPolicyView: View {
    @Environment(\.dismiss) var dismiss

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Group {
                        sectionHeader("1. Information We Collect")
                        Text("Evidence Cam records video and audio using your device's camera and microphone. The app also collects GPS location data to embed coordinates in video overlays. All data is stored locally on your device unless you choose to upload to a cloud service.")

                        sectionHeader("2. How We Use Your Information")
                        Text("Video, audio, and location data are used solely to create timestamped recordings with GPS overlays. We do not access, analyze, or share your recordings. All processing happens on your device.")

                        sectionHeader("3. Cloud Storage")
                        Text("If you choose to upload recordings to Dropbox or iCloud Drive, your files are transferred directly to your personal account on those services. Evidence Cam does not store your recordings on any third-party servers. Your cloud provider's privacy policy governs data stored on their platform.")
                    }

                    Group {
                        sectionHeader("4. Data Storage & Security")
                        Text("Recordings are stored in the app's private document directory on your device. Dropbox authentication tokens are stored securely in the iOS Keychain. You can delete recordings at any time from the Gallery screen.")

                        sectionHeader("5. Permissions")
                        Text("The app requests the following permissions:\n\n\u{2022} Camera: Required to record video\n\u{2022} Microphone: Required to record audio\n\u{2022} Location: Used to embed GPS coordinates in recordings\n\u{2022} Photos: Used only when you export a video to your photo library\n\nYou can revoke any permission at any time in your device Settings.")

                        sectionHeader("6. Your Responsibilities")
                        Text("You are solely responsible for complying with all applicable laws regarding recording video, audio, and location data in your jurisdiction. Many locations require consent from all parties being recorded.")
                    }

                    Group {
                        sectionHeader("7. Data Retention")
                        Text("Recordings remain on your device until you delete them or enable auto-delete after upload. The app may automatically remove the oldest recordings when device storage reaches the threshold you configure in Settings.")

                        sectionHeader("8. Children's Privacy")
                        Text("Evidence Cam is not intended for use by children under 13. We do not knowingly collect personal information from children.")

                        sectionHeader("9. Changes to This Policy")
                        Text("We may update this privacy policy from time to time. Changes will be reflected in app updates.")

                        sectionHeader("10. Contact")
                        Text("If you have questions about this privacy policy, please contact us through the App Store listing.")
                    }
                }
                .font(.body)
                .padding()
            }
            .navigationTitle("Privacy Policy")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") {
                        dismiss()
                    }
                }
            }
        }
    }

    private func sectionHeader(_ text: String) -> some View {
        Text(text)
            .font(.headline)
    }
}
