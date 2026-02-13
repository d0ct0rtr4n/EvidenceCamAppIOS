# Evidence Cam iOS - Setup Guide

This guide walks through the complete setup required to build and run the Evidence Cam iOS app.

---

## 1. Prerequisites

- **Xcode 15+** (requires macOS)
- **iOS 15.0+** target device or simulator
- **Dropbox Developer Account** (for cloud upload feature)
- **Apple Developer Account** (for device testing and App Store submission)

---

## 2. Info.plist Configuration

Add the following keys to your `Info.plist` file to request required permissions:

```xml
<!-- Camera Permission -->
<key>NSCameraUsageDescription</key>
<string>Evidence Cam needs camera access to record videos.</string>

<!-- Microphone Permission -->
<key>NSMicrophoneUsageDescription</key>
<string>Evidence Cam needs microphone access to record audio with your videos.</string>

<!-- Location Permission (When In Use) -->
<key>NSLocationWhenInUseUsageDescription</key>
<string>Evidence Cam uses your location to add GPS coordinates to video overlays while recording.</string>

<!-- Location Permission (Always) - OPTIONAL -->
<!-- Only needed if user enables "Background Location" in settings -->
<key>NSLocationAlwaysAndWhenInUseUsageDescription</key>
<string>Enable to continue GPS tracking when the app is in the background. This is optional and can be controlled in settings.</string>

<!-- Background Modes -->
<key>UIBackgroundModes</key>
<array>
    <string>audio</string>
    <string>location</string>
    <string>processing</string>
</array>

<!-- Background Task Identifiers -->
<key>BGTaskSchedulerPermittedIdentifiers</key>
<array>
    <string>com.evidencecam.upload</string>
    <string>com.evidencecam.refresh</string>
</array>

<!-- Dropbox URL Scheme -->
<key>CFBundleURLTypes</key>
<array>
    <dict>
        <key>CFBundleURLSchemes</key>
        <array>
            <string>evidencecam</string>
        </array>
        <key>CFBundleURLName</key>
        <string>com.evidencecam.dropbox</string>
    </dict>
</array>

<!-- Allow HTTP for Dropbox OAuth (if needed) -->
<key>NSAppTransportSecurity</key>
<dict>
    <key>NSAllowsArbitraryLoads</key>
    <false/>
</dict>
```

---

## 3. Dropbox Integration Setup

### 3.1 Create Dropbox App

1. Go to [Dropbox App Console](https://www.dropbox.com/developers/apps)
2. Click **"Create app"**
3. Choose:
   - **Scoped access**
   - **Full Dropbox** access
   - Name: `EvidenceCam` (or your app name)
4. Click **Create app**

### 3.2 Configure Permissions

In the **Permissions** tab, enable:
- `files.content.write` - Upload videos
- `account_info.read` - Get user email

### 3.3 Configure OAuth Redirect

In the **Settings** tab:
1. Add **Redirect URI**: `evidencecam://dropbox/oauth`
2. Copy your **App key**

### 3.4 Add App Key to Code

Open `EvidenceCam/Services/DropboxAuthService.swift` and replace:

```swift
private static let APP_KEY = "YOUR_DROPBOX_APP_KEY"
```

With your actual App Key:

```swift
private static let APP_KEY = "abc123xyz456"  // Your actual key
```

---

## 4. SwiftyDropbox SDK Installation

The project uses Swift Package Manager for dependencies.

### In Xcode:

1. Go to **File → Add Package Dependencies...**
2. Enter URL: `https://github.com/dropbox/SwiftyDropbox.git`
3. Select **Version**: `10.0.0` or higher
4. Add to target: **EvidenceCam**

Or add to `Package.swift`:

```swift
dependencies: [
    .package(url: "https://github.com/dropbox/SwiftyDropbox.git", from: "10.0.0")
],
targets: [
    .target(
        name: "EvidenceCam",
        dependencies: ["SwiftyDropbox"]),
]
```

---

## 5. Core Data Model Setup

The app uses Core Data for storing recording metadata.

### 5.1 Verify Data Model

Ensure `EvidenceCam.xcdatamodeld` contains the `VideoRecording` entity with attributes:

- `id` (UUID)
- `fileName` (String)
- `filePath` (String)
- `fileSize` (Integer 64)
- `durationMs` (Integer 64)
- `recordedAt` (Date)
- `uploadStatusRaw` (String)
- `uploadedAt` (Date, optional)
- `uploadDestinationRaw` (String)
- `remoteUrl` (String, optional)
- `retryCount` (Integer 16)
- `lastError` (String, optional)

### 5.2 Code Generation

Set **Codegen** to:
- Class Definition: **Manual/None**
- Module: **Current Product Module**

---

## 6. App Delegate / Scene Delegate Setup

### 6.1 Register Background Tasks

In `AppDelegate.swift` or your app's `@main` struct:

```swift
import SwiftUI
import BackgroundTasks

@main
struct EvidenceCamApp: App {
    init() {
        // Register background tasks
        BackgroundTaskManager.registerBackgroundTasks()
    }

    var body: some Scene {
        WindowGroup {
            // Your root view
        }
    }
}
```

### 6.2 Handle URL Schemes (Dropbox OAuth)

Add to your `AppDelegate` or `SceneDelegate`:

```swift
func application(_ app: UIApplication, open url: URL, options: [UIApplication.OpenURLOptionsKey : Any] = [:]) -> Bool {
    // Handle Dropbox OAuth callback
    let dropboxAuthService = DropboxAuthService(settingsRepository: SettingsRepository())
    if dropboxAuthService.handleAuthCallback(url: url) {
        return true
    }
    return false
}
```

Or in SwiftUI using `.onOpenURL`:

```swift
.onOpenURL { url in
    let dropboxAuthService = DropboxAuthService(settingsRepository: SettingsRepository())
    _ = dropboxAuthService.handleAuthCallback(url: url)
}
```

### 6.3 Handle App Lifecycle

```swift
.onReceive(NotificationCenter.default.publisher(for: UIApplication.didEnterBackgroundNotification)) { _ in
    // Schedule background uploads
    backgroundTaskManager.handleAppEnteringBackground()
}
.onReceive(NotificationCenter.default.publisher(for: UIApplication.willEnterForegroundNotification)) { _ in
    // Resume uploads when app becomes active
    backgroundTaskManager.handleAppBecomingActive()
}
```

---

## 7. Capabilities Configuration

In Xcode project settings:

1. Select your target → **Signing & Capabilities**
2. Add the following capabilities:

### 7.1 Background Modes
- ✅ Audio, AirPlay, and Picture in Picture
- ✅ Location updates
- ✅ Background fetch
- ✅ Background processing

### 7.2 Push Notifications (Optional)
- Only if you plan to add upload completion notifications

---

## 8. Build and Run

### 8.1 Build for Simulator

```bash
xcodebuild -scheme EvidenceCam -sdk iphonesimulator -configuration Debug
```

### 8.2 Build for Device

1. Connect your iOS device
2. Select your device as the build target
3. Click **Run** (⌘R)

### 8.3 Common Build Issues

**Issue**: "SwiftyDropbox not found"
- **Solution**: File → Packages → Reset Package Caches

**Issue**: "Core Data entity not found"
- **Solution**: Clean build folder (⌘⇧K) and rebuild

**Issue**: "Dropbox auth fails"
- **Solution**: Verify URL scheme in Info.plist matches redirect URI

---

## 9. Testing Checklist

### 9.1 Permissions
- [ ] Camera permission prompt appears on first use
- [ ] Microphone permission prompt appears
- [ ] Location permission prompt appears
- [ ] All permissions can be granted/denied

### 9.2 Recording
- [ ] Camera preview displays correctly
- [ ] Recording starts successfully
- [ ] Segmented recording works (splits at configured interval)
- [ ] GPS overlay appears during recording
- [ ] Video file is saved to local storage

### 9.3 Gallery
- [ ] Recordings appear in gallery
- [ ] Video playback works
- [ ] Share functionality works
- [ ] Export to Photos works
- [ ] Delete works correctly

### 9.4 Settings
- [ ] All settings persist after app restart
- [ ] Video quality changes take effect
- [ ] Segment duration changes work
- [ ] Dropbox connection succeeds

### 9.5 Dropbox Upload
- [ ] Videos upload after recording
- [ ] Upload progress shows correctly
- [ ] Failed uploads retry automatically
- [ ] Uploaded videos marked as completed
- [ ] Auto-delete after upload works (if enabled)

### 9.6 Background Behavior
- [ ] Recording continues when screen locks
- [ ] Recording continues when app backgrounds
- [ ] Uploads continue in background (iOS limitations apply)

---

## 10. App Store Submission Notes

### 10.1 Privacy Declarations

You MUST explain in App Store Connect:
- **Camera**: "Records video evidence"
- **Microphone**: "Records audio with video"
- **Location**: "Adds GPS coordinates to video overlay"

### 10.2 Background Location Warning

If you request `NSLocationAlwaysAndWhenInUseUsageDescription`:
- Apple will scrutinize heavily
- You MUST justify why background location is essential
- Consider making it **opt-in only** (default OFF)
- Show clear UI explaining what it does

### 10.3 App Review Guidelines

- Clearly state legal responsibility for recording laws
- Include privacy policy accessible in-app
- Do not position as "secret" or "spy" recording
- Position as "documentation" and "evidence" tool

---

## 11. Troubleshooting

### Background Uploads Not Working?

iOS severely limits background execution. For reliable uploads:
1. Use WiFi (cellular is rate-limited)
2. Keep app in foreground during uploads if possible
3. Background tasks may be deferred by hours

### Videos Not Saving?

Check:
- Sufficient storage space
- Document directory permissions
- Core Data save errors in console

### Dropbox Auth Loop?

Check:
- URL scheme matches redirect URI exactly
- App Key is correct
- Scopes are approved in Dropbox console

---

## 12. Development Environment

Recommended Xcode settings:

```bash
# Build Settings
IPHONEOS_DEPLOYMENT_TARGET = 15.0
SWIFT_VERSION = 5.9
TARGETED_DEVICE_FAMILY = 1  # iPhone only
```

---

## 13. Next Steps

After completing setup:

1. **Test thoroughly** on physical device (simulators have limited camera/location)
2. **Configure Dropbox** with your own app credentials
3. **Customize branding** (app icon, colors, name)
4. **Add analytics** (if desired, respecting privacy)
5. **Submit for TestFlight** beta testing
6. **Submit to App Store**

---

## Support

For issues:
- Check console logs for detailed error messages
- Verify all Info.plist keys are present
- Ensure signing certificates are valid
- Test on iOS 15+ device

---

**Good luck with your Evidence Cam iOS app! 📱🎥**
