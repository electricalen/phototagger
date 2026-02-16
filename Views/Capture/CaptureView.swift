//
//  CaptureView.swift
//  Phototagger
//
//  Created by dsawyer on 2/16/26.
//

import SwiftUI
import AVFoundation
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
                            Button {
                                toggleTag(tag)
                            } label: {
                                HStack(spacing: 4) {
                                    Circle()
                                        .fill(Color(hex: tag.colorHex))
                                        .frame(width: 8, height: 8)
                                    
                                    Text(tag.name)
                                        .font(.caption)
                                    
                                    if selectedTags.contains(where: { $0.id == tag.id }) {
                                        Image(systemName: "checkmark")
                                            .font(.caption2)
                                    }
                                }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .background(
                                    selectedTags.contains(where: { $0.id == tag.id })
                                    ? Color(hex: tag.colorHex).opacity(0.3)
                                    : Color.black.opacity(0.5)
                                )
                                .foregroundStyle(.white)
                                .clipShape(.capsule)
                            }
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
        // For now, we'll simulate with a placeholder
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

// MARK: - Camera Preview

struct CameraPreview: UIViewRepresentable {
    func makeUIView(context: Context) -> UIView {
        let view = UIView(frame: .zero)
        view.backgroundColor = .black
        
        CameraManager.shared.setupPreview(in: view)
        
        return view
    }
    
    func updateUIView(_ uiView: UIView, context: Context) {}
}

// MARK: - Camera Manager

@MainActor
class CameraManager: NSObject {
    static let shared = CameraManager()
    
    private var captureSession: AVCaptureSession?
    private var photoOutput: AVCapturePhotoOutput?
    private var previewLayer: AVCaptureVideoPreviewLayer?
    private var captureCompletion: ((UIImage?) -> Void)?
    
    private override init() {
        super.init()
    }
    
    func setupPreview(in view: UIView) {
        Task {
            await setupCamera()
            
            if let session = captureSession {
                let previewLayer = AVCaptureVideoPreviewLayer(session: session)
                previewLayer.frame = view.bounds
                previewLayer.videoGravity = .resizeAspectFill
                view.layer.addSublayer(previewLayer)
                self.previewLayer = previewLayer
                
                Task.detached { [session] in
                    session.startRunning()
                }
            }
        }
    }
    
    private func setupCamera() async {
        let status = AVCaptureDevice.authorizationStatus(for: .video)
        
        if status == .notDetermined {
            let granted = await AVCaptureDevice.requestAccess(for: .video)
            if !granted { return }
        } else if status != .authorized {
            return
        }
        
        let session = AVCaptureSession()
        session.sessionPreset = .photo
        
        guard let camera = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
              let input = try? AVCaptureDeviceInput(device: camera) else {
            return
        }
        
        if session.canAddInput(input) {
            session.addInput(input)
        }
        
        let output = AVCapturePhotoOutput()
        if session.canAddOutput(output) {
            session.addOutput(output)
        }
        
        captureSession = session
        photoOutput = output
    }
    
    func capturePhoto(completion: @escaping (UIImage?) -> Void) {
        guard let output = photoOutput else {
            completion(nil)
            return
        }
        
        captureCompletion = completion
        
        let settings = AVCapturePhotoSettings()
        output.capturePhoto(with: settings, delegate: self)
    }
}

extension CameraManager: AVCapturePhotoCaptureDelegate {
    nonisolated func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        guard let data = photo.fileDataRepresentation(),
              let image = UIImage(data: data) else {
            Task { @MainActor in
                captureCompletion?(nil)
            }
            return
        }
        
        Task { @MainActor in
            captureCompletion?(image)
        }
    }
}

// MARK: - Capture Tag Sheet

struct CaptureTagSheet: View {
    @Bindable var appState: AppState
    @Binding var selectedTags: [Tag]
    @Binding var selectedType: AssetType
    @Binding var saveToPhotos: Bool
    let onSave: () -> Void
    let onCancel: () -> Void
    
    @Environment(\.dismiss) private var dismiss
    @State private var searchText = ""
    
    private var filteredTags: [Tag] {
        if searchText.isEmpty {
            return appState.tags
        }
        return appState.tags.filter { $0.name.localizedStandardContains(searchText) }
    }
    
    var body: some View {
        NavigationStack {
            List {
                // Selected tags
                if !selectedTags.isEmpty {
                    Section("Selected Tags") {
                        FlowLayout(spacing: 8) {
                            ForEach(selectedTags) { tag in
                                TagChip(tag: tag) {
                                    selectedTags.removeAll { $0.id == tag.id }
                                }
                            }
                        }
                    }
                }
                
                // Type selection
                Section("Type") {
                    Picker("Type", selection: $selectedType) {
                        ForEach(AssetType.allCases) { type in
                            Label(type.displayName, systemImage: type.icon)
                                .tag(type)
                        }
                    }
                    .pickerStyle(.menu)
                }
                
                // Save option
                Section {
                    Toggle("Save to Photos", isOn: $saveToPhotos)
                } footer: {
                    Text("If disabled, the photo will only be tracked in Phototagger's database.")
                }
                
                // Pinned tags
                if !appState.pinnedTags.isEmpty {
                    Section("Favorites") {
                        FlowLayout(spacing: 8) {
                            ForEach(appState.pinnedTags.filter { tag in
                                !selectedTags.contains(where: { $0.id == tag.id })
                            }) { tag in
                                Button {
                                    selectedTags.append(tag)
                                } label: {
                                    HStack(spacing: 4) {
                                        Image(systemName: "plus")
                                            .font(.caption2)
                                        Text(tag.name)
                                            .font(.caption)
                                    }
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .background(Color(hex: tag.colorHex).opacity(0.2))
                                    .foregroundStyle(Color(hex: tag.colorHex))
                                    .clipShape(.capsule)
                                }
                            }
                        }
                    }
                }
                
                // All tags
                Section("All Tags") {
                    ForEach(filteredTags.filter { tag in
                        !selectedTags.contains(where: { $0.id == tag.id })
                    }) { tag in
                        Button {
                            selectedTags.append(tag)
                        } label: {
                            HStack {
                                Circle()
                                    .fill(Color(hex: tag.colorHex))
                                    .frame(width: 12, height: 12)
                                
                                Text(tag.name)
                                    .foregroundStyle(.primary)
                                
                                Spacer()
                                
                                Image(systemName: "plus.circle")
                                    .foregroundStyle(.blue)
                            }
                        }
                    }
                }
            }
            .searchable(text: $searchText, prompt: "Search tags")
            .navigationTitle("Tag Photo")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        onCancel()
                        dismiss()
                    }
                }
                
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        onSave()
                        dismiss()
                    }
                }
            }
        }
    }
}

#Preview {
    CaptureView(appState: try! AppState())
}
