//
//  VideoRecording.swift
//  EvidenceCam
//
//  Created for iOS version of Evidence Cam
//

import Foundation
import CoreData

// MARK: - VideoRecording Entity

@objc(VideoRecording)
public class VideoRecording: NSManagedObject {
    @NSManaged public var id: UUID
    @NSManaged public var fileName: String
    @NSManaged public var filePath: String
    @NSManaged public var fileSize: Int64
    @NSManaged public var durationMs: Int64
    @NSManaged public var recordedAt: Date
    @NSManaged public var uploadStatusRaw: String
    @NSManaged public var uploadedAt: Date?
    @NSManaged public var uploadDestinationRaw: String
    @NSManaged public var remoteUrl: String?
    @NSManaged public var retryCount: Int16
    @NSManaged public var lastError: String?

    // Computed properties for enum access
    var uploadStatus: UploadStatus {
        get { UploadStatus(rawValue: uploadStatusRaw) ?? .pending }
        set { uploadStatusRaw = newValue.rawValue }
    }

    var uploadDestination: UploadDestination {
        get { UploadDestination(rawValue: uploadDestinationRaw) ?? .localOnly }
        set { uploadDestinationRaw = newValue.rawValue }
    }

    // Convenience initializer
    convenience init(context: NSManagedObjectContext,
                    fileName: String,
                    filePath: String,
                    fileSize: Int64,
                    durationMs: Int64,
                    uploadStatus: UploadStatus,
                    uploadDestination: UploadDestination) {
        self.init(context: context)
        self.id = UUID()
        self.fileName = fileName
        self.filePath = filePath
        self.fileSize = fileSize
        self.durationMs = durationMs
        self.recordedAt = Date()
        self.uploadStatus = uploadStatus
        self.uploadDestination = uploadDestination
        self.retryCount = 0
    }
}

// MARK: - Fetch Request Helper

extension VideoRecording {
    @nonobjc public class func fetchRequest() -> NSFetchRequest<VideoRecording> {
        return NSFetchRequest<VideoRecording>(entityName: "VideoRecording")
    }

    static func allRecordingsFetchRequest() -> NSFetchRequest<VideoRecording> {
        let request = fetchRequest()
        request.sortDescriptors = [NSSortDescriptor(keyPath: \VideoRecording.recordedAt, ascending: false)]
        return request
    }
}

// MARK: - Helper Extensions

extension VideoRecording {
    var formattedDate: String {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter.string(from: recordedAt)
    }

    var formattedSize: String {
        let formatter = ByteCountFormatter()
        formatter.allowedUnits = [.useAll]
        formatter.countStyle = .file
        return formatter.string(fromByteCount: fileSize)
    }

    var formattedDuration: String {
        let totalSeconds = Int(durationMs / 1000)
        let hours = totalSeconds / 3600
        let minutes = (totalSeconds % 3600) / 60
        let seconds = totalSeconds % 60

        if hours > 0 {
            return String(format: "%02d:%02d:%02d", hours, minutes, seconds)
        } else {
            return String(format: "%02d:%02d", minutes, seconds)
        }
    }
}
