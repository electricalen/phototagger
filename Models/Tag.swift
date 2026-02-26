//
//  Tag.swift
//  Phototagger
//
//  Created by dsawyer on 2/16/26.
//

import Foundation
@preconcurrency import GRDB

/// A user-defined tag that can be applied to photos
struct Tag: Codable, Identifiable, Hashable, Sendable {
    var id: Int64?
    var name: String
    var groupName: String?
    var colorHex: String
    var isPinned: Bool
    var createdAt: Date
    var sortOrder: Int
    
    init(
        id: Int64? = nil,
        name: String,
        groupName: String? = nil,
        colorHex: String = "#007AFF",
        isPinned: Bool = false,
        createdAt: Date = Date(),
        sortOrder: Int = 0
    ) {
        self.id = id
        self.name = name
        self.groupName = groupName
        self.colorHex = colorHex
        self.isPinned = isPinned
        self.createdAt = createdAt
        self.sortOrder = sortOrder
    }
}

// MARK: - GRDB Conformance

extension Tag: FetchableRecord, PersistableRecord {
    static let databaseTableName = "tags"
    
    enum Columns {
        static let id = Column(CodingKeys.id)
        static let name = Column(CodingKeys.name)
        static let groupName = Column(CodingKeys.groupName)
        static let colorHex = Column(CodingKeys.colorHex)
        static let isPinned = Column(CodingKeys.isPinned)
        static let createdAt = Column(CodingKeys.createdAt)
        static let sortOrder = Column(CodingKeys.sortOrder)
    }
    
    // Relationship to assets through AssetTag
    static let assetTags = hasMany(AssetTag.self)
    static let assets = hasMany(IndexedAsset.self, through: assetTags, using: AssetTag.asset)
    
    mutating func didInsert(_ inserted: InsertionSuccess) {
        id = inserted.rowID
    }
}
