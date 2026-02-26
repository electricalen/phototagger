//
//  AssetTag.swift
//  Phototagger
//
//  Created by dsawyer on 2/16/26.
//

import Foundation
@preconcurrency import GRDB

/// Join table linking assets to tags (many-to-many relationship)
struct AssetTag: Codable, Hashable, Sendable {
    var assetId: Int64
    var tagId: Int64
    var assignedAt: Date
    
    init(assetId: Int64, tagId: Int64, assignedAt: Date = Date()) {
        self.assetId = assetId
        self.tagId = tagId
        self.assignedAt = assignedAt
    }
}

// MARK: - GRDB Conformance

extension AssetTag: FetchableRecord, PersistableRecord {
    static let databaseTableName = "asset_tags"
    
    enum Columns {
        static let assetId = Column(CodingKeys.assetId)
        static let tagId = Column(CodingKeys.tagId)
        static let assignedAt = Column(CodingKeys.assignedAt)
    }
    
    // Relationships
    static let asset = belongsTo(IndexedAsset.self, using: ForeignKey(["assetId"]))
    static let tag = belongsTo(Tag.self, using: ForeignKey(["tagId"]))
}
