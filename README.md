# Evidence Cam - iOS

Professional body camera application for iOS with continuous video recording, GPS overlay, and automatic cloud backup.

![iOS 15.0+](https://img.shields.io/badge/iOS-15.0%2B-blue)
![Swift 5.9](https://img.shields.io/badge/Swift-5.9-orange)
![SwiftUI](https://img.shields.io/badge/UI-SwiftUI-blue)

---

## Features

### ✅ Implemented

- **Continuous Video Recording**
  - Segmented recording (15s - 10min intervals)
  - Quality options: SD (480p), HD (720p), FHD (1080p)
  - Background recording support
  - Audio recording with optional disable

- **GPS Overlay**
  - Real-time timestamp and GPS coordinates
  - Burned directly into video using AVFoundation
  - Optional "Always" location permission for background tracking

- **Local Storage**
  - Core Data for recording metadata
  - Automatic cleanup when storage reaches threshold
  - Video playback in-app

- **Gallery Management**
  - View all recordings with thumbnails
  - Video playback with AVKit
  - Share to other apps
  - Export to Photos library
  - Batch delete

- **Cloud Backup (Dropbox)**
  - OAuth2 authentication with SwiftyDropbox SDK
  - Automatic upload after recording
  - Retry logic (up to 3 attempts)
  - WiFi-only option
  - Auto-delete after successful upload

- **Background Uploads**
  - BGTaskScheduler integration
  - Background app refresh for checking pending uploads
  - Handles app lifecycle transitions

- **Settings**
  - All preferences persist via UserDefaults
  - Secure Dropbox token storage in Keychain
  - Privacy policy acceptance flow

---

## Architecture

### Tech Stack

- **Language**: Swift 5.9
- **UI Framework**: SwiftUI
- **Database**: Core Data
- **Camera**: AVFoundation (AVCaptureSession)
- **Video Processing**: AVFoundation (AVAssetExportSession)
- **Location**: CoreLocation
- **Cloud**: SwiftyDropbox SDK
- **Background**: BackgroundTasks framework

### Design Pattern

- **MVVM** (Model-View-ViewModel)
- **Repository Pattern** for data access
- **Service Layer** for business logic

### Project Structure

```
EvidenceCam/
├── Models/
│   ├── AppSettings.swift         # User preferences
│   ├── Enums.swift               # Quality, Duration, Upload enums
│   └── VideoRecording.swift      # Core Data entity
├── Repositories/
│   ├── SettingsRepository.swift  # UserDefaults + Keychain
│   └── RecordingRepository.swift # Core Data CRUD
├── Services/
│   ├── CameraService.swift       # AVFoundation recording
│   ├── LocationService.swift     # GPS tracking
│   ├── OverlayService.swift      # Video processing
│   ├── DropboxAuthService.swift  # OAuth2 authentication
│   ├── DropboxUploadService.swift# Upload with retry
│   └── BackgroundTaskManager.swift # Background tasks
├── ViewModels/
│   └── MainViewModel.swift       # Recording coordinator
└── Views/
    ├── MainView.swift            # Camera + recording UI
    ├── GalleryView.swift         # Video gallery
    ├── SettingsView.swift        # Configuration
    └── PrivacyPolicyView.swift   # Initial acceptance
```

---

## Setup

See **[SETUP_GUIDE.md](SETUP_GUIDE.md)** for complete instructions.

### Quick Start

1. **Clone the repository**
   ```bash
   cd EvidenceCamAppIOS
   ```

2. **Open in Xcode**
   ```bash
   open EvidenceCam.xcodeproj
   ```

3. **Configure Info.plist**
   - Add camera, microphone, and location usage descriptions
   - Add background modes
   - Add URL scheme for Dropbox OAuth

4. **Install SwiftyDropbox**
   ```swift
   // Add via Swift Package Manager
   https://github.com/dropbox/SwiftyDropbox.git
   ```

5. **Set Dropbox App Key**
   - Create app at [Dropbox Developers](https://www.dropbox.com/developers/apps)
   - Copy App Key
   - Update `DropboxAuthService.swift`:
     ```swift
     private static let APP_KEY = "YOUR_DROPBOX_APP_KEY"
     ```

6. **Build and Run**
   - Select iOS device or simulator
   - Press ⌘R

---

## Required Permissions

Add to `Info.plist`:

```xml
<!-- Camera -->
<key>NSCameraUsageDescription</key>
<string>Evidence Cam needs camera access to record videos.</string>

<!-- Microphone -->
<key>NSMicrophoneUsageDescription</key>
<string>Evidence Cam needs microphone access to record audio with your videos.</string>

<!-- Location (When In Use) -->
<key>NSLocationWhenInUseUsageDescription</key>
<string>Evidence Cam uses your location to add GPS coordinates to video overlays.</string>

<!-- Location (Always) - Optional -->
<key>NSLocationAlwaysAndWhenInUseUsageDescription</key>
<string>Enable to continue GPS tracking when app is in the background.</string>
```

---

## Usage

### Recording

1. **Grant Permissions**: Camera, microphone, and location access
2. **Start Recording**: Tap red record button on main screen
3. **GPS Overlay**: Timestamp and coordinates appear on video
4. **Stop Recording**: Tap button again (becomes square)

### Playback

1. **Open Gallery**: Tap gallery icon on main screen
2. **View Recording**: Tap any recording to play
3. **Share**: Swipe left → Share
4. **Export**: Swipe left → Export to Photos
5. **Delete**: Swipe left → Delete

### Cloud Backup

1. **Open Settings**: Tap gear icon
2. **Upload Destination**: Select "Dropbox"
3. **Connect**: Tap "Connect to Dropbox"
4. **Authorize**: Sign in and grant permissions
5. **Auto Upload**: Videos upload after recording

---

## Configuration

### Video Quality

- **SD (480p)**: 2 Mbps, smallest file size
- **HD (720p)**: 5 Mbps, balanced (default)
- **FHD (1080p)**: 10 Mbps, highest quality

### Segment Duration

- 15 seconds - 10 minutes
- Default: 2 minutes
- Prevents massive single files

### Storage Management

- Set max storage threshold (50-95%)
- Auto-deletes oldest recordings when exceeded
- Default: 90%

### Upload Options

- **WiFi Only**: Prevent cellular uploads
- **Auto-Delete**: Remove local copy after successful upload

---

## Development

### Building

```bash
# Debug build
xcodebuild -scheme EvidenceCam -sdk iphonesimulator -configuration Debug

# Release build
xcodebuild -scheme EvidenceCam -sdk iphoneos -configuration Release
```

### Testing

```bash
# Run tests
xcodebuild test -scheme EvidenceCam -destination 'platform=iOS Simulator,name=iPhone 15'
```

### Debugging

Enable verbose logging:
```swift
// In EvidenceCamApp.swift
init() {
    UserDefaults.standard.set(true, forKey: "VerboseLogging")
}
```

---

## Comparison with Android Version

| Feature | iOS | Android |
|---------|-----|---------|
| Recording | ✅ AVFoundation | ✅ CameraX |
| Segmentation | ✅ Manual timer | ✅ CameraX built-in |
| Overlay | ✅ AVAssetExportSession | ✅ Media3 Transformer |
| Database | ✅ Core Data | ✅ Room |
| DI | ⚠️ Manual | ✅ Hilt |
| Cloud | ✅ SwiftyDropbox | ✅ Dropbox SDK |
| Background Upload | ⚠️ Limited by iOS | ✅ WorkManager |
| Architecture | ✅ MVVM | ✅ MVVM |

---

## Known Limitations

### iOS Background Restrictions

- **Background uploads** are deferred by system (not immediate)
- **Background recording** pauses if app is killed
- **Location updates** stop after ~3-5 minutes in background (unless "Always" permission)

### Dropbox SDK

- OAuth requires browser redirect
- Token refresh handled automatically by SDK
- Large uploads (>150MB) may timeout in background

---

## Roadmap

### Completed ✅

- [x] Core recording functionality
- [x] GPS overlay
- [x] Local storage with Core Data
- [x] Gallery with playback
- [x] Dropbox integration
- [x] Background upload support
- [x] Settings persistence

### Future Enhancements 🚀

- [ ] iCloud backup option
- [ ] Apple Watch companion app
- [ ] Video compression before upload
- [ ] Face/license plate blurring
- [ ] Push notifications for upload completion
- [ ] Multiple camera support (wide, telephoto)
- [ ] Export to other cloud services (Google Drive, OneDrive)

---

## Contributing

This is a port of the Android Evidence Cam app. Key differences from Android:

1. **No Dependency Injection framework** - Using manual DI
2. **SwiftUI instead of Jetpack Compose**
3. **Core Data instead of Room**
4. **More restrictive background execution**

---

## Privacy

- **No analytics** or tracking
- **No data sent to developer**
- All videos stored locally
- Cloud uploads use **your** Dropbox account
- Dropbox credentials stored securely in Keychain

See [Privacy Policy](../BodyCam-Claude-03/Play%20Store/PRIVACY_POLICY.md)

---

## Legal Notice

⚠️ **You are responsible for complying with local recording laws.**

Many jurisdictions require consent before recording others. This app is a tool - you must use it legally and ethically.

---

## License

MIT License - See [LICENSE](../BodyCam-Claude-03/LICENSE)

---

## Support

- **Issues**: [GitHub Issues](https://github.com/yourusername/EvidenceCam/issues)
- **Android Version**: See `../BodyCam-Claude-03/`
- **Documentation**: [SETUP_GUIDE.md](SETUP_GUIDE.md)

---

**Built with SwiftUI • iOS 15+ • Evidence Cam**
