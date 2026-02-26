//
//  SmartRule.swift
//  Phototagger
//
//  Created by dsawyer on 2/16/26.
//

import Foundation
@preconcurrency import GRDB

/// A user-defined rule for automatic tagging
struct SmartRule: Codable, Identifiable, Hashable, Sendable {
    var id: Int64?
    var name: String
    var isEnabled: Bool
    var conditionType: ConditionType
    var conditionValue: String
    var assignedTagIds: [Int64]
    var assignedAssetType: AssetType?
    var createdAt: Date
    
    enum ConditionType: String, Codable, CaseIterable, Sendable {
        case isScreenshot = "is_screenshot"
        case containsText = "contains_text"
        case fromCamera = "from_camera"
        case mediaType = "media_type"
        
        var displayName: String {
            switch self {
            case .isScreenshot: "Is Screenshot"
            case .containsText: "Contains Text (OCR)"
            case .fromCamera: "From Camera"
            case .mediaType: "Media Type"
            }
        }
    }
    
    init(
        id: Int64? = nil,
        name: String,
        isEnabled: Bool = true,
        conditionType: ConditionType,
        conditionValue: String = "",
        assignedTagIds: [Int64] = [],
        assignedAssetType: AssetType? = nil,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.name = name
        self.isEnabled = isEnabled
        self.conditionType = conditionType
        self.conditionValue = conditionValue
        self.assignedTagIds = assignedTagIds
        self.assignedAssetType = assignedAssetType
        self.createdAt = createdAt
    }
}

// MARK: - GRDB Conformance

extension SmartRule: FetchableRecord, PersistableRecord {
    static let databaseTableName = "smart_rules"
    
    enum Columns {
        static let id = Column(CodingKeys.id)
        static let name = Column(CodingKeys.name)
        static let isEnabled = Column(CodingKeys.isEnabled)
        static let conditionType = Column(CodingKeys.conditionType)
        static let conditionValue = Column(CodingKeys.conditionValue)
        static let assignedTagIds = Column(CodingKeys.assignedTagIds)
        static let assignedAssetType = Column(CodingKeys.assignedAssetType)
        static let createdAt = Column(CodingKeys.createdAt)
    }
    
    mutating func didInsert(_ inserted: InsertionSuccess) {
        id = inserted.rowID
    }
}
