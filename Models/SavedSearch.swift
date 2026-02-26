//
//  SavedSearch.swift
//  Phototagger
//
//  Created by dsawyer on 2/16/26.
//

import Foundation
@preconcurrency import GRDB

/// A saved search query (Smart Collection)
struct SavedSearch: Codable, Identifiable, Hashable, Sendable {
    var id: Int64?
    var name: String
    var tagIds: [Int64]
    var assetTypes: [AssetType]
    var searchOperator: SearchOperator
    var dateRangeStart: Date?
    var dateRangeEnd: Date?
    var includeVideos: Bool
    var includePhotos: Bool
    var createdAt: Date
    
    enum SearchOperator: String, Codable, Sendable {
        case and = "AND"
        case or = "OR"
    }
    
    init(
        id: Int64? = nil,
        name: String,
        tagIds: [Int64] = [],
        assetTypes: [AssetType] = [],
        searchOperator: SearchOperator = .and,
        dateRangeStart: Date? = nil,
        dateRangeEnd: Date? = nil,
        includeVideos: Bool = true,
        includePhotos: Bool = true,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.name = name
        self.tagIds = tagIds
        self.assetTypes = assetTypes
        self.searchOperator = searchOperator
        self.dateRangeStart = dateRangeStart
        self.dateRangeEnd = dateRangeEnd
        self.includeVideos = includeVideos
        self.includePhotos = includePhotos
        self.createdAt = createdAt
    }
}

// MARK: - GRDB Conformance

extension SavedSearch: FetchableRecord, PersistableRecord {
    static let databaseTableName = "saved_searches"
    
    enum Columns {
        static let id = Column(CodingKeys.id)
        static let name = Column(CodingKeys.name)
        static let tagIds = Column(CodingKeys.tagIds)
        static let assetTypes = Column(CodingKeys.assetTypes)
        static let searchOperator = Column(CodingKeys.searchOperator)
        static let dateRangeStart = Column(CodingKeys.dateRangeStart)
        static let dateRangeEnd = Column(CodingKeys.dateRangeEnd)
        static let includeVideos = Column(CodingKeys.includeVideos)
        static let includePhotos = Column(CodingKeys.includePhotos)
        static let createdAt = Column(CodingKeys.createdAt)
    }
    
    mutating func didInsert(_ inserted: InsertionSuccess) {
        id = inserted.rowID
    }
}
