//
//  CaptureView.swift
//  Phototagger
//
//  Created by dsawyer on 2/16/26.
//

import SwiftUI
import Photos

/// The capture view for taking photos with immediate tagging
struct CaptureView: View {
    @Bindable var appState: AppState
    @State private var capturedImage: UIImage?
    @State private var showingTagSheet = false
    @State private var selectedTags: [Tag] = []
    @State private var selectedType: AssetType = .general
    @State private var saveToPhotos = true
    @State private var isSaving = false
    @State private var showingSavedAlert = false
    
    var body: some View {
        NavigationStack {
            ZStack {
                // Camera view
                CameraPreview()
                    .ignoresSafeArea()
                
                // Captured image overlay
                if let image = capturedImage {
                    capturedImageOverlay(image)
                }
                
                // Controls overlay
                if capturedImage == nil {
                    controlsOverlay
                }
            }
            .navigationTitle("Capture")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if capturedImage == nil {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button {
                            // Settings
                        } label: {
                            Image(systemName: "gear")
                        }
                    }
                }
            }
            .sheet(isPresented: $showingTagSheet) {
                CaptureTagSheet(
                    appState: appState,
                    selectedTags: $selectedTags,
                    selectedType: $selectedType,
                    saveToPhotos: $saveToPhotos,
                    onSave: savePhoto,
                    onCancel: {
                        capturedImage = nil
                        selectedTags = []
                        selectedType = .general
                    }
                )
            }
            .alert("Saved!", isPresented: $showingSavedAlert) {
                Button("OK") {}
            } message: {
                Text("Photo saved with \(selectedTags.count) tags")
            }
        }
    }
    
    // MARK: - Controls Overlay
    
    private var controlsOverlay: some View {
        VStack {
            Spacer()
            
            // Quick tag chips
            if !appState.pinnedTags.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(appState.pinnedTags) { tag in
                            CaptureTagChip(
                                tag: tag,
                                isSelected: selectedTags.contains(where: { $0.id == tag.id }),
                                onTap: { toggleTag(tag) }
                            )
                        }
                    }
                    .padding(.horizontal)
                }
                .padding(.bottom, 16)
            }
            
            // Capture button
            HStack(spacing: 40) {
                // Photo library button
                Button {
                    // Open photo picker
                } label: {
                    Image(systemName: "photo.on.rectangle")
                        .font(.title2)
                        .foregroundStyle(.white)
                        .frame(width: 50, height: 50)
                }
                
                // Shutter button
                Button {
                    capturePhoto()
                } label: {
                    ZStack {
                        Circle()
                            .stroke(.white, lineWidth: 4)
                            .frame(width: 70, height: 70)
                        
                        Circle()
                            .fill(.white)
                            .frame(width: 60, height: 60)
                    }
                }
                
                // Flip camera button
                Button {
                    // Flip camera
                } label: {
                    Image(systemName: "camera.rotate")
                        .font(.title2)
                        .foregroundStyle(.white)
                        .frame(width: 50, height: 50)
                }
            }
            .padding(.bottom, 30)
        }
    }
    
    // MARK: - Captured Image Overlay
    
    private func capturedImageOverlay(_ image: UIImage) -> some View {
        ZStack {
            Color.black.ignoresSafeArea()
            
            Image(uiImage: image)
                .resizable()
                .aspectRatio(contentMode: .fit)
            
            VStack {
                Spacer()
                
                HStack(spacing: 40) {
                    Button {
                        capturedImage = nil
                    } label: {
                        VStack(spacing: 4) {
                            Image(systemName: "xmark.circle.fill")
                                .font(.largeTitle)
                            Text("Retake")
                                .font(.caption)
                        }
                        .foregroundStyle(.white)
                    }
                    
                    Spacer()
                    
                    Button {
                        showingTagSheet = true
                    } label: {
                        VStack(spacing: 4) {
                            Image(systemName: "tag.circle.fill")
                                .font(.largeTitle)
                            Text("Tag & Save")
                                .font(.caption)
                        }
                        .foregroundStyle(.white)
                    }
                }
                .padding(.horizontal, 60)
                .padding(.bottom, 30)
            }
        }
    }
    
    // MARK: - Actions
    
    private func toggleTag(_ tag: Tag) {
        if let index = selectedTags.firstIndex(where: { $0.id == tag.id }) {
            selectedTags.remove(at: index)
        } else {
            selectedTags.append(tag)
        }
    }
    
    private func capturePhoto() {
        // In a real implementation, this would capture from the camera
        CameraManager.shared.capturePhoto { image in
            capturedImage = image
        }
    }
    
    private func savePhoto() {
        guard let image = capturedImage else { return }
        
        isSaving = true
        
        Task {
            do {
                var localIdentifier: String?
                
                if saveToPhotos {
                    localIdentifier = try await appState.photoLibrary.saveImage(image)
                }
                
                // If saved to photos, create indexed asset and add tags
                if let identifier = localIdentifier {
                    var indexedAsset = IndexedAsset(
                        localIdentifier: identifier,
                        creationDate: Date(),
                        mediaType: 1,
                        pixelWidth: Int(image.size.width),
                        pixelHeight: Int(image.size.height),
                        assetType: selectedType
                    )
                    
                    try appState.database.saveAsset(&indexedAsset)
                    
                    if let assetId = indexedAsset.id {
                        let tagIds = selectedTags.compactMap { $0.id }
                        try appState.database.assignTags(tagIds, toAsset: assetId)
                    }
                }
                
                await appState.refreshStatistics()
                
                isSaving = false
                showingSavedAlert = true
                
                // Reset state
                capturedImage = nil
                selectedTags = []
                selectedType = .general
                
            } catch {
                print("Error saving photo: \(error)")
                isSaving = false
            }
        }
    }
}

// MARK: - Capture Tag Chip

private struct CaptureTagChip: View {
    let tag: Tag
    let isSelected: Bool
    let onTap: () -> Void
    
    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 4) {
                Circle()
                    .fill(Color(hex: tag.colorHex))
                    .frame(width: 8, height: 8)
                
                Text(tag.name)
                    .font(.caption)
                
                if isSelected {
                    Image(systemName: "checkmark")
                        .font(.caption2)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(
                isSelected
                ? Color(hex: tag.colorHex).opacity(0.3)
                : Color.black.opacity(0.5)
            )
            .foregroundStyle(.white)
            .clipShape(.capsule)
        }
    }
}

#Preview {
    CaptureView(appState: try! AppState())
}
