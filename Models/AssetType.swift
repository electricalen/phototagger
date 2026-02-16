//
//  AssetType.swift
//  Phototagger
//
//  Created by dsawyer on 2/16/26.
//

import Foundation

/// The type category for a photo asset - separate from tags for fast filtering
enum AssetType: String, Codable, CaseIterable, Identifiable, Sendable {
    case general = "general"
    case screenshot = "screenshot"
    case note = "note"
    case receipt = "receipt"
    case document = "document"
    
    var id: String { rawValue }
    
    var displayName: String {
        switch self {
        case .general: "General"
        case .screenshot: "Screenshot"
        case .note: "Note"
        case .receipt: "Receipt"
        case .document: "Document"
        }
    }
    
    var icon: String {
        switch self {
        case .general: "photo"
        case .screenshot: "camera.viewfinder"
        case .note: "note.text"
        case .receipt: "receipt"
        case .document: "doc.text"
        }
    }
    
    var color: String {
        switch self {
        case .general: "blue"
        case .screenshot: "purple"
        case .note: "orange"
        case .receipt: "green"
        case .document: "gray"
        }
    }
}
