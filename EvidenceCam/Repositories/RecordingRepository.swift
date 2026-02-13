//
//  RecordingRepository.swift
//  EvidenceCam
//
//  Created for iOS version of Evidence Cam
//

import Foundation
import CoreData
import Combine
import os

private let logger = Logger(subsystem: "com.evidencecam.app", category: "RecordingRepository")

class RecordingRepository: ObservableObject {
    // MARK: - Properties

    private let persistentContainer: NSPersistentContainer
    private let context: NSManagedObjectContext

    @Published private(set) var recordings: [VideoRecording] = []

    // MARK: - Initialization

    init() {
        persistentContainer = NSPersistentContainer(name: "EvidenceCam")
        persistentContainer.loadPersistentStores { _, error in
            if let error = error {
                logger.error("Core Data failed to load: \(error.localizedDescription, privacy: .public)")
            }
        }

        context = persistentContainer.viewContext
        context.automaticallyMergesChangesFromParent = true

        fetchRecordings()
    }

    // MARK: - Fetch Operations

    func fetchRecordings() {
        let request = VideoRecording.allRecordingsFetchRequest()

        do {
            recordings = try context.fetch(request)
        } catch {
            logger.error("Failed to fetch recordings: \(error, privacy: .public)")
        }
    }

    // MARK: - Create

    func insertRecording(fileName: String,
                        filePath: String,
                        fileSize: Int64,
                        durationMs: Int64,
                        uploadStatus: UploadStatus,
                        uploadDestination: UploadDestination) -> VideoRecording {
        let recording = VideoRecording(
            context: context,
            fileName: fileName,
            filePath: filePath,
            fileSize: fileSize,
            durationMs: durationMs,
            uploadStatus: uploadStatus,
            uploadDestination: uploadDestination
        )

        saveContext()
        fetchRecordings()

        return recording
    }

    // MARK: - Update

    func updateUploadStatus(recording: VideoRecording, status: UploadStatus) {
        recording.uploadStatus = status
        if status == .completed {
            recording.uploadedAt = Date()
        }
        saveContext()
        fetchRecordings()
    }

    func updateRemoteUrl(recording: VideoRecording, url: String) {
        recording.remoteUrl = url
        saveContext()
    }

    func incrementRetryCount(recording: VideoRecording) {
        recording.retryCount += 1
        saveContext()
    }

    func setError(recording: VideoRecording, error: String) {
        recording.lastError = error
        saveContext()
    }

    // MARK: - Delete

    func deleteRecording(_ recording: VideoRecording) {
        // Delete the video file
        let fileURL = URL(fileURLWithPath: recording.filePath)
        try? FileManager.default.removeItem(at: fileURL)

        // Delete the Core Data entity
        context.delete(recording)
        saveContext()
        fetchRecordings()
    }

    func deleteMultipleRecordings(_ recordings: [VideoRecording]) {
        for recording in recordings {
            let fileURL = URL(fileURLWithPath: recording.filePath)
            try? FileManager.default.removeItem(at: fileURL)
            context.delete(recording)
        }

        saveContext()
        fetchRecordings()
    }

    // MARK: - Storage Management

    func getOldestRecordings(limit: Int) -> [VideoRecording] {
        let request = VideoRecording.fetchRequest()
        request.sortDescriptors = [NSSortDescriptor(keyPath: \VideoRecording.recordedAt, ascending: true)]
        request.fetchLimit = limit

        return (try? context.fetch(request)) ?? []
    }

    func getTotalStorageUsed() -> Int64 {
        let request = VideoRecording.fetchRequest()
        let recordings = (try? context.fetch(request)) ?? []
        return recordings.reduce(0) { $0 + $1.fileSize }
    }

    func getRecordingCount() -> Int {
        let request = VideoRecording.fetchRequest()
        return (try? context.count(for: request)) ?? 0
    }

    func cleanupOldestRecordings(untilBelowPercent targetPercent: Int) {
        let fileManager = FileManager.default

        guard let documentsURL = fileManager.urls(for: .documentDirectory, in: .userDomainMask).first,
              let attributes = try? fileManager.attributesOfFileSystem(forPath: documentsURL.path),
              let totalSpace = attributes[.systemSize] as? Int64,
              let freeSpace = attributes[.systemFreeSize] as? Int64 else {
            return
        }

        let usedSpace = totalSpace - freeSpace
        let usedPercent = Int((Double(usedSpace) / Double(totalSpace)) * 100)

        guard usedPercent > targetPercent else { return }

        // Delete oldest recordings until below threshold
        let targetUsedSpace = Int64(Double(totalSpace) * (Double(targetPercent) / 100.0))
        var currentUsedSpace = usedSpace

        let oldestRecordings = getOldestRecordings(limit: 100) // Process in batches

        for recording in oldestRecordings {
            if currentUsedSpace <= targetUsedSpace {
                break
            }

            deleteRecording(recording)
            currentUsedSpace -= recording.fileSize
        }
    }

    // MARK: - Query Helpers

    func getPendingUploads() -> [VideoRecording] {
        let request = VideoRecording.fetchRequest()
        request.predicate = NSPredicate(format: "uploadStatusRaw == %@", UploadStatus.pending.rawValue)
        return (try? context.fetch(request)) ?? []
    }

    // MARK: - Private Helpers

    private func saveContext() {
        if context.hasChanges {
            do {
                try context.save()
            } catch {
                logger.error("Failed to save context: \(error, privacy: .public)")
            }
        }
    }
}
