//
//  Enums.swift
//  EvidenceCam
//
//  Created for iOS version of Evidence Cam
//

import Foundation

// MARK: - Video Quality

enum VideoQuality: String, CaseIterable, Codable {
    case sd = "SD"
    case hd = "HD"
    case fhd = "FHD"

    var displayName: String {
        switch self {
        case .sd: return "SD (480p)"
        case .hd: return "HD (720p)"
        case .fhd: return "Full HD (1080p)"
        }
    }

    var resolution: CGSize {
        switch self {
        case .sd: return CGSize(width: 854, height: 480)
        case .hd: return CGSize(width: 1280, height: 720)
        case .fhd: return CGSize(width: 1920, height: 1080)
        }
    }

    var bitrate: Int {
        switch self {
        case .sd: return 2_000_000  // 2 Mbps
        case .hd: return 5_000_000  // 5 Mbps
        case .fhd: return 10_000_000 // 10 Mbps
        }
    }
}

// MARK: - Segment Duration

enum SegmentDuration: String, CaseIterable, Codable {
    case sec15 = "15s"
    case sec30 = "30s"
    case min1 = "1min"
    case min2 = "2min"
    case min5 = "5min"
    case min10 = "10min"

    var displayName: String {
        switch self {
        case .sec15: return "15 seconds"
        case .sec30: return "30 seconds"
        case .min1: return "1 minute"
        case .min2: return "2 minutes"
        case .min5: return "5 minutes"
        case .min10: return "10 minutes"
        }
    }

    var seconds: TimeInterval {
        switch self {
        case .sec15: return 15
        case .sec30: return 30
        case .min1: return 60
        case .min2: return 120
        case .min5: return 300
        case .min10: return 600
        }
    }
}

// MARK: - Upload Destination

enum UploadDestination: String, CaseIterable, Codable {
    case localOnly = "LOCAL_ONLY"
    case dropbox = "DROPBOX"
    case icloud = "ICLOUD"

    var displayName: String {
        switch self {
        case .localOnly: return "Local Only"
        case .dropbox: return "Dropbox"
        case .icloud: return "iCloud Drive"
        }
    }
}

// MARK: - Upload Status

enum UploadStatus: String, Codable {
    case pending = "PENDING"
    case uploading = "UPLOADING"
    case completed = "COMPLETED"
    case failed = "FAILED"
    case skipped = "SKIPPED"

    var displayName: String {
        switch self {
        case .pending: return "Pending upload"
        case .uploading: return "Uploading..."
        case .completed: return "Uploaded"
        case .failed: return "Upload failed"
        case .skipped: return "Skipped"
        }
    }
}

// MARK: - Recording State

enum RecordingState: Equatable {
    case idle
    case starting
    case recording(startTime: Date, currentSegment: Int, segmentStartTime: Date)
    case stopping
    case error(String)

    var isRecording: Bool {
        if case .recording = self {
            return true
        }
        return false
    }

    var statusText: String {
        switch self {
        case .idle:
            return "Ready"
        case .starting:
            return "Starting..."
        case .recording(_, let segment, _):
            return "Recording (Segment \(segment))"
        case .stopping:
            return "Stopping..."
        case .error(let message):
            return "Error: \(message)"
        }
    }
}
