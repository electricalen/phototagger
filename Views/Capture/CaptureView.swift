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
    @State private var descriptionText = ""
    @State private var isSaving = false
    @State private var permissionIssue: PhotoPermissionIssue?
    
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
            
            .navigationBarTitleDisplayMode(.inline)
            .task {
                checkPermissions()
            }
            .photoPermissionAlert(issue: $permissionIssue)
            .sheet(isPresented: $showingTagSheet) {
                CaptureTagSheet(
                    appState: appState,
                    selectedTags: $selectedTags,
                    selectedType: $selectedType,
                    descriptionText: $descriptionText,
                    onSave: savePhoto,
                    onCancel: {
                        capturedImage = nil
                        selectedTags = []
                        selectedType = .general
                        descriptionText = ""
                    }
                )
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
            
            // Capture controls
            HStack {
                // Empty spacer for balance
                Spacer()
                    .frame(width: 50)
                
                Spacer()
                
                // Shutter button (centered)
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
                
                Spacer()
                
                // Flip camera button
                Button {
                    CameraManager.shared.switchCamera()
                } label: {
                    Image(systemName: "camera.rotate")
                        .font(.title2)
                        .foregroundStyle(.white)
                        .frame(width: 50, height: 50)
                        .background(Color.black.opacity(0.3))
                        .clipShape(Circle())
                }
            }
            .padding(.horizontal, 30)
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
    
    private func checkPermissions() {
        if let issue = appState.checkPhotoPermission() {
            permissionIssue = issue
        }
    }
    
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
        
        // Capture values before async work to ensure we have current state
        let tagsToAssign = selectedTags
        let typeToAssign = selectedType
        let descriptionToSave = descriptionText
        
        isSaving = true
        
        Task {
            do {
                // Always save to photos
                guard let localIdentifier = try await appState.photoLibrary.saveImage(image) else {
                    print("Error: Failed to get local identifier for saved photo")
                    isSaving = false
                    return
                }
                
                // Create indexed asset with description and add tags
                var indexedAsset = IndexedAsset(
                    localIdentifier: localIdentifier,
                    creationDate: Date(),
                    mediaType: 1,
                    pixelWidth: Int(image.size.width),
                    pixelHeight: Int(image.size.height),
                    assetType: typeToAssign,
                    description: descriptionToSave.isEmpty ? nil : descriptionToSave
                )
                
                // Check if asset already exists in database (from indexer)
                if let existingAsset = try appState.database.fetchAsset(byLocalIdentifier: localIdentifier) {
                    print("[CaptureView] Asset already exists in DB with id=\(existingAsset.id ?? -1), updating...")
                    // Update the existing asset with our metadata
                    var updatedAsset = existingAsset
                    updatedAsset.assetType = typeToAssign
                    updatedAsset.description = descriptionToSave.isEmpty ? nil : descriptionToSave
                    try appState.database.saveAsset(&updatedAsset)
                    indexedAsset = updatedAsset
                } else {
                    print("[CaptureView] Asset not in DB yet, inserting new...")
                    try appState.database.saveAsset(&indexedAsset)
                }
                
                // Fetch the asset to get the actual database ID
                guard let savedAsset = try appState.database.fetchAsset(byLocalIdentifier: localIdentifier),
                      let assetId = savedAsset.id else {
                    print("[CaptureView] ERROR: Could not fetch saved asset from database")
                    isSaving = false
                    return
                }
                
                print("[CaptureView] Asset saved with id=\(assetId)")
                
                // Assign tags
                let tagIds = tagsToAssign.compactMap { $0.id }
                if !tagIds.isEmpty {
                    try appState.database.assignTags(tagIds, toAsset: assetId)
                    print("[CaptureView] Assigned \(tagIds.count) tags to asset \(assetId)")
                    // Record tag usage for analytics
                    try appState.database.recordTagUsage(tagIds: tagIds)
                } else {
                    print("[CaptureView] No tags to assign")
                }
                
                await appState.refreshStatistics()
                
                isSaving = false
                
                // Reset state
                capturedImage = nil
                selectedTags = []
                selectedType = .general
                descriptionText = ""
                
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
