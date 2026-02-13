//
//  GalleryView.swift
//  EvidenceCam
//
//  Gallery screen for viewing recordings
//

import SwiftUI

struct GalleryView: View {
    // MARK: - Environment

    @Environment(\.dismiss) var dismiss
    @EnvironmentObject var recordingRepository: RecordingRepository

    // MARK: - State

    @State private var selectedRecordings: Set<UUID> = []
    @State private var isSelectionMode = false

    // MARK: - Body

    var body: some View {
        NavigationView {
            Group {
                if recordingRepository.recordings.isEmpty {
                    emptyState
                } else {
                    recordingsList
                }
            }
            .navigationTitle(isSelectionMode ? "\(selectedRecordings.count) selected" : "Recordings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Done") {
                        dismiss()
                    }
                }

                ToolbarItem(placement: .navigationBarTrailing) {
                    if !recordingRepository.recordings.isEmpty {
                        Button(isSelectionMode ? "Cancel" : "Select") {
                            isSelectionMode.toggle()
                            if !isSelectionMode {
                                selectedRecordings.removeAll()
                            }
                        }
                    }
                }
            }
            .overlay(alignment: .bottom) {
                if isSelectionMode && !selectedRecordings.isEmpty {
                    selectionToolbar
                }
            }
        }
    }

    // MARK: - Empty State

    private var emptyState: some View {
        VStack(spacing: 16) {
            Image(systemName: "video.slash")
                .font(.system(size: 60))
                .foregroundColor(.secondary)

            Text("No recordings yet")
                .font(.title3)
                .foregroundColor(.secondary)

            Text("Start recording from the main screen")
                .font(.caption)
                .foregroundColor(.secondary)
        }
    }

    // MARK: - Recordings List

    private var recordingsList: some View {
        List {
            ForEach(recordingRepository.recordings, id: \.id) { recording in
                RecordingRow(
                    recording: recording,
                    isSelected: selectedRecordings.contains(recording.id),
                    isSelectionMode: isSelectionMode
                )
                .contentShape(Rectangle())
                .onTapGesture {
                    if isSelectionMode {
                        toggleSelection(recording.id)
                    }
                }
                .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                    Button(role: .destructive) {
                        recordingRepository.deleteRecording(recording)
                    } label: {
                        Label("Delete", systemImage: "trash")
                    }

                    Button {
                        shareRecording(recording)
                    } label: {
                        Label("Share", systemImage: "square.and.arrow.up")
                    }
                    .tint(.blue)

                    Button {
                        exportRecording(recording)
                    } label: {
                        Label("Export", systemImage: "square.and.arrow.down")
                    }
                    .tint(.green)
                }
            }
        }
        .listStyle(.plain)
    }

    // MARK: - Selection Toolbar

    private var selectionToolbar: some View {
        HStack(spacing: 24) {
            Button(action: selectAll) {
                Label("Select All", systemImage: "checkmark.circle")
            }

            Spacer()

            Button(action: shareSelected) {
                Label("Share", systemImage: "square.and.arrow.up")
            }

            Button(action: exportSelected) {
                Label("Export", systemImage: "square.and.arrow.down")
            }

            Button(role: .destructive, action: deleteSelected) {
                Label("Delete", systemImage: "trash")
            }
        }
        .padding()
        .background(.regularMaterial)
    }

    // MARK: - Actions

    private func toggleSelection(_ id: UUID) {
        if selectedRecordings.contains(id) {
            selectedRecordings.remove(id)
        } else {
            selectedRecordings.insert(id)
        }
    }

    private func selectAll() {
        selectedRecordings = Set(recordingRepository.recordings.map { $0.id })
    }

    private func shareRecording(_ recording: VideoRecording) {
        let url = URL(fileURLWithPath: recording.filePath)
        let activityVC = UIActivityViewController(activityItems: [url], applicationActivities: nil)

        if let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
           let rootVC = windowScene.windows.first?.rootViewController {
            rootVC.present(activityVC, animated: true)
        }
    }

    private func exportRecording(_ recording: VideoRecording) {
        let url = URL(fileURLWithPath: recording.filePath)

        // Export to Photos library
        UISaveVideoAtPathToSavedPhotosAlbum(url.path, nil, nil, nil)
    }

    private func shareSelected() {
        let recordingsToShare = recordingRepository.recordings.filter { selectedRecordings.contains($0.id) }
        let urls = recordingsToShare.map { URL(fileURLWithPath: $0.filePath) }

        let activityVC = UIActivityViewController(activityItems: urls, applicationActivities: nil)

        if let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
           let rootVC = windowScene.windows.first?.rootViewController {
            rootVC.present(activityVC, animated: true)
        }
    }

    private func exportSelected() {
        let recordingsToExport = recordingRepository.recordings.filter { selectedRecordings.contains($0.id) }

        for recording in recordingsToExport {
            let url = URL(fileURLWithPath: recording.filePath)
            UISaveVideoAtPathToSavedPhotosAlbum(url.path, nil, nil, nil)
        }
    }

    private func deleteSelected() {
        let recordingsToDelete = recordingRepository.recordings.filter { selectedRecordings.contains($0.id) }
        recordingRepository.deleteMultipleRecordings(recordingsToDelete)
        selectedRecordings.removeAll()
        isSelectionMode = false
    }
}

// MARK: - Recording Row

struct RecordingRow: View {
    let recording: VideoRecording
    let isSelected: Bool
    let isSelectionMode: Bool

    var body: some View {
        HStack(spacing: 12) {
            if isSelectionMode {
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .foregroundColor(isSelected ? .blue : .secondary)
            }

            // Thumbnail placeholder
            Rectangle()
                .fill(Color.gray.opacity(0.3))
                .frame(width: 80, height: 60)
                .cornerRadius(8)
                .overlay(
                    Image(systemName: "video.fill")
                        .foregroundColor(.white)
                )

            VStack(alignment: .leading, spacing: 4) {
                Text(recording.fileName)
                    .font(.subheadline)
                    .lineLimit(1)

                Text(recording.formattedDate)
                    .font(.caption)
                    .foregroundColor(.secondary)

                HStack {
                    Text(recording.formattedSize)
                    Text("•")
                    Text(recording.formattedDuration)
                }
                .font(.caption2)
                .foregroundColor(.secondary)

                Text(recording.uploadStatus.displayName)
                    .font(.caption2)
                    .foregroundColor(uploadStatusColor)
            }

            Spacer()
        }
        .padding(.vertical, 4)
    }

    private var uploadStatusColor: Color {
        switch recording.uploadStatus {
        case .completed: return .green
        case .uploading: return .blue
        case .failed: return .red
        case .pending: return .orange
        case .skipped: return .secondary
        }
    }
}

// MARK: - Preview

struct GalleryView_Previews: PreviewProvider {
    static var previews: some View {
        GalleryView()
            .environmentObject(RecordingRepository())
    }
}
