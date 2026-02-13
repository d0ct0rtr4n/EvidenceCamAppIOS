//
//  OverlayService.swift
//  EvidenceCam
//
//  Service for adding timestamp/GPS overlay to video files
//

import Foundation
import AVFoundation
import CoreImage
import UIKit

class OverlayService {
    // MARK: - Types

    struct OverlayInfo {
        let timestamp: Date
        let locationString: String
    }

    // MARK: - Processing

    /// Process a video file and add timestamp/GPS overlay
    /// Returns URL of the processed file
    func processVideo(inputURL: URL,
                     overlayInfo: OverlayInfo,
                     completion: @escaping (Result<URL, Error>) -> Void) {
        DispatchQueue.global(qos: .userInitiated).async {
            do {
                let outputURL = self.generateOutputURL(from: inputURL)
                try self.addOverlay(inputURL: inputURL, outputURL: outputURL, overlayInfo: overlayInfo)

                // Replace original with overlaid version
                try FileManager.default.removeItem(at: inputURL)
                try FileManager.default.moveItem(at: outputURL, to: inputURL)

                DispatchQueue.main.async {
                    completion(.success(inputURL))
                }
            } catch {
                DispatchQueue.main.async {
                    completion(.failure(error))
                }
            }
        }
    }

    // MARK: - Private Methods

    private func addOverlay(inputURL: URL, outputURL: URL, overlayInfo: OverlayInfo) throws {
        let asset = AVAsset(url: inputURL)

        guard let videoTrack = asset.tracks(withMediaType: .video).first else {
            throw OverlayError.noVideoTrack
        }

        let videoSize = videoTrack.naturalSize
        let composition = AVMutableComposition()

        // Add video track
        guard let compositionVideoTrack = composition.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid) else {
            throw OverlayError.failedToCreateTrack
        }
        try compositionVideoTrack.insertTimeRange(CMTimeRange(start: .zero, duration: asset.duration), of: videoTrack, at: .zero)

        // Add audio track if present
        if let audioTrack = asset.tracks(withMediaType: .audio).first {
            if let compositionAudioTrack = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid) {
                try compositionAudioTrack.insertTimeRange(CMTimeRange(start: .zero, duration: asset.duration), of: audioTrack, at: .zero)
            }
        }

        // Create overlay layer
        let overlayLayer = createOverlayLayer(size: videoSize, overlayInfo: overlayInfo)

        // Create video composition with overlay
        let videoComposition = AVMutableVideoComposition()
        videoComposition.renderSize = videoSize
        videoComposition.frameDuration = CMTime(value: 1, timescale: 30)

        // Add overlay instruction
        let instruction = AVMutableVideoCompositionInstruction()
        instruction.timeRange = CMTimeRange(start: .zero, duration: asset.duration)

        let layerInstruction = AVMutableVideoCompositionLayerInstruction(assetTrack: compositionVideoTrack)
        instruction.layerInstructions = [layerInstruction]
        videoComposition.instructions = [instruction]

        // Set up animation layer
        let parentLayer = CALayer()
        let videoLayer = CALayer()
        parentLayer.frame = CGRect(origin: .zero, size: videoSize)
        videoLayer.frame = CGRect(origin: .zero, size: videoSize)
        parentLayer.addSublayer(videoLayer)
        parentLayer.addSublayer(overlayLayer)

        videoComposition.animationTool = AVVideoCompositionCoreAnimationTool(postProcessingAsVideoLayer: videoLayer, in: parentLayer)

        // Export
        guard let exportSession = AVAssetExportSession(asset: composition, presetName: AVAssetExportPresetHighestQuality) else {
            throw OverlayError.failedToCreateExportSession
        }

        exportSession.videoComposition = videoComposition
        exportSession.outputURL = outputURL
        exportSession.outputFileType = .mov

        let semaphore = DispatchSemaphore(value: 0)
        var exportError: Error?

        exportSession.exportAsynchronously {
            if exportSession.status == .failed {
                exportError = exportSession.error ?? OverlayError.exportFailed
            }
            semaphore.signal()
        }

        semaphore.wait()

        if let error = exportError {
            throw error
        }
    }

    private func createOverlayLayer(size: CGSize, overlayInfo: OverlayInfo) -> CALayer {
        let overlayLayer = CALayer()
        overlayLayer.frame = CGRect(origin: .zero, size: size)

        // Format timestamp
        let dateFormatter = DateFormatter()
        dateFormatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        let timestampString = dateFormatter.string(from: overlayInfo.timestamp)

        // Create text layer
        let textLayer = CATextLayer()
        textLayer.string = "\(timestampString)\n\(overlayInfo.locationString)"
        textLayer.font = UIFont.monospacedSystemFont(ofSize: 36, weight: .regular)
        textLayer.fontSize = 36
        textLayer.foregroundColor = UIColor.white.cgColor
        textLayer.alignmentMode = .left
        textLayer.isWrapped = true

        // Background box
        let padding: CGFloat = 16
        let textSize = calculateTextSize(text: textLayer.string as? String ?? "", fontSize: 36, maxWidth: size.width - 2 * padding)
        let boxWidth = textSize.width + 2 * padding
        let boxHeight = textSize.height + 2 * padding

        let backgroundLayer = CALayer()
        backgroundLayer.frame = CGRect(x: padding, y: size.height - boxHeight - padding, width: boxWidth, height: boxHeight)
        backgroundLayer.backgroundColor = UIColor.black.withAlphaComponent(0.5).cgColor
        backgroundLayer.cornerRadius = 8

        textLayer.frame = CGRect(x: padding, y: padding / 2, width: textSize.width, height: textSize.height)
        backgroundLayer.addSublayer(textLayer)

        overlayLayer.addSublayer(backgroundLayer)

        return overlayLayer
    }

    private func calculateTextSize(text: String, fontSize: CGFloat, maxWidth: CGFloat) -> CGSize {
        let font = UIFont.monospacedSystemFont(ofSize: fontSize, weight: .regular)
        let attributes: [NSAttributedString.Key: Any] = [.font: font]
        let size = (text as NSString).boundingRect(
            with: CGSize(width: maxWidth, height: .greatestFiniteMagnitude),
            options: .usesLineFragmentOrigin,
            attributes: attributes,
            context: nil
        ).size
        return CGSize(width: ceil(size.width), height: ceil(size.height))
    }

    private func generateOutputURL(from inputURL: URL) -> URL {
        let directory = inputURL.deletingLastPathComponent()
        let filename = inputURL.deletingPathExtension().lastPathComponent + "_overlay.mov"
        return directory.appendingPathComponent(filename)
    }
}

// MARK: - Errors

enum OverlayError: LocalizedError {
    case noVideoTrack
    case failedToCreateTrack
    case failedToCreateExportSession
    case exportFailed

    var errorDescription: String? {
        switch self {
        case .noVideoTrack:
            return "No video track found in file"
        case .failedToCreateTrack:
            return "Failed to create composition track"
        case .failedToCreateExportSession:
            return "Failed to create export session"
        case .exportFailed:
            return "Video export failed"
        }
    }
}
