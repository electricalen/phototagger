//
//  SkippedAsset.swift
//  Phototagger
//
//  Created by dsawyer on 2/16/26.
//

import Foundation
@preconcurrency import GRDB

/// Represents a photo the user chose to skip in the inbox
struct SkippedAsset: Codable, FetchableRecord, PersistableRecord, Identifiable, Sendable {
    var assetId: Int64
    var skippedAt: Date

    var id: Int64 { assetId }

    init(assetId: Int64, skippedAt: Date = Date()) {
        self.assetId = assetId
        self.skippedAt = skippedAt
    }

    // Keep the same table name to avoid migration
    static let databaseTableName = "outtakes"

    // Map Swift property to database column
    enum CodingKeys: String, CodingKey {
        case assetId
        case skippedAt = "dismissedAt"
    }

    enum Columns {
        static let assetId = Column(CodingKeys.assetId)
        static let skippedAt = Column(CodingKeys.skippedAt)
    }
}
