//
//  CameraManager.swift
//  Phototagger
//
//  Created by dsawyer on 2/16/26.
//

import SwiftUI
import AVFoundation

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
    private var currentPosition: AVCaptureDevice.Position = .back
    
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
    
    func switchCamera() {
        guard let session = captureSession else { return }
        
        let newPosition: AVCaptureDevice.Position = currentPosition == .back ? .front : .back
        
        guard let newCamera = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: newPosition),
              let newInput = try? AVCaptureDeviceInput(device: newCamera) else {
            return
        }
        
        Task.detached { [session, newInput] in
            session.beginConfiguration()
            
            // Remove existing input
            for input in session.inputs {
                session.removeInput(input)
            }
            
            // Add new input
            if session.canAddInput(newInput) {
                session.addInput(newInput)
            }
            
            session.commitConfiguration()
        }
        
        currentPosition = newPosition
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
