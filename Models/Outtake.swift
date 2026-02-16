//
//  Outtake.swift
//  Phototagger
//
//  Created by dsawyer on 2/16/26.
//

import Foundation
import GRDB

/// Represents a photo the user chose not to tag in the inbox
struct Outtake: Codable, FetchableRecord, PersistableRecord, Identifiable, Sendable {
    var assetId: Int64
    var dismissedAt: Date

    var id: Int64 { assetId }

    init(assetId: Int64, dismissedAt: Date = Date()) {
        self.assetId = assetId
        self.dismissedAt = dismissedAt
    }

    static let databaseTableName = "outtakes"

    enum Columns {
        static let assetId = Column(CodingKeys.assetId)
        static let dismissedAt = Column(CodingKeys.dismissedAt)
    }
}
