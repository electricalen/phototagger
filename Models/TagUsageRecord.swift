//
//  TagUsageRecord.swift
//  Phototagger
//
//  Created by dsawyer on 2/16/26.
//

import Foundation
@preconcurrency import GRDB

struct TagUsageRecord: Codable, FetchableRecord, PersistableRecord, Sendable {
    static let databaseTableName = "tag_usage"

    var tagId: Int64
    var usageCount: Int
    var lastUsed: Date?

    enum Columns {
        static let tagId = Column(CodingKeys.tagId)
        static let usageCount = Column(CodingKeys.usageCount)
        static let lastUsed = Column(CodingKeys.lastUsed)
    }
}
