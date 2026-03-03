//
//  AppDatabase.swift
//  Phototagger
//
//  Created by dsawyer on 2/16/26.
//

import Foundation
@preconcurrency import GRDB
import Vision

/// The application's database manager
/// Handles all database operations with GRDB for high performance tagging
final class AppDatabase: Sendable {
    
    /// The database connection
    private let dbWriter: any DatabaseWriter
    
    /// Creates an AppDatabase and initializes the schema
    init(_ dbWriter: any DatabaseWriter) throws {
        self.dbWriter = dbWriter
        try migrator.migrate(dbWriter)
    }
    
    /// The DatabaseMigrator that defines the database schema
    private var migrator: DatabaseMigrator {
        var migrator = DatabaseMigrator()
        
        // Never erase user data automatically in-app, even in debug.
        migrator.eraseDatabaseOnSchemaChange = false
        
        // v1: Initial schema
        migrator.registerMigration("v1") { db in
            // Tags table
            try db.create(table: "tags") { t in
                t.autoIncrementedPrimaryKey("id")
                t.column("name", .text).notNull().unique()
                t.column("groupName", .text)
                t.column("colorHex", .text).notNull().defaults(to: "#007AFF")
                t.column("isPinned", .boolean).notNull().defaults(to: false)
                t.column("createdAt", .datetime).notNull()
                t.column("sortOrder", .integer).notNull().defaults(to: 0)
            }
            
            // Indexed assets table
            try db.create(table: "indexed_assets") { t in
                t.autoIncrementedPrimaryKey("id")
                t.column("localIdentifier", .text).notNull().unique()
                t.column("creationDate", .datetime)
                t.column("modificationDate", .datetime)
                t.column("mediaType", .integer).notNull().defaults(to: 1)
                t.column("mediaSubtypes", .integer).notNull().defaults(to: 0)
                t.column("pixelWidth", .integer).notNull().defaults(to: 0)
                t.column("pixelHeight", .integer).notNull().defaults(to: 0)
                t.column("duration", .double).notNull().defaults(to: 0)
                t.column("fileSize", .integer)
                t.column("perceptualHash", .text)
                t.column("indexedAt", .datetime).notNull()
                t.column("needsReindex", .boolean).notNull().defaults(to: false)
            }
            
            // Asset-Tag join table
            try db.create(table: "asset_tags") { t in
                t.column("assetId", .integer).notNull()
                    .references("indexed_assets", onDelete: .cascade)
                t.column("tagId", .integer).notNull()
                    .references("tags", onDelete: .cascade)
                t.column("assignedAt", .datetime).notNull()
                t.primaryKey(["assetId", "tagId"])
            }
            
            // Smart rules table
            try db.create(table: "smart_rules") { t in
                t.autoIncrementedPrimaryKey("id")
                t.column("name", .text).notNull()
                t.column("isEnabled", .boolean).notNull().defaults(to: true)
                t.column("conditionType", .text).notNull()
                t.column("conditionValue", .text).notNull().defaults(to: "")
                t.column("assignedTagIds", .blob).notNull() // JSON encoded
                t.column("createdAt", .datetime).notNull()
            }
            
            // Saved searches table
            try db.create(table: "saved_searches") { t in
                t.autoIncrementedPrimaryKey("id")
                t.column("name", .text).notNull()
                t.column("tagIds", .blob).notNull() // JSON encoded
                t.column("searchOperator", .text).notNull().defaults(to: "AND")
                t.column("dateRangeStart", .datetime)
                t.column("dateRangeEnd", .datetime)
                t.column("includeVideos", .boolean).notNull().defaults(to: true)
                t.column("includePhotos", .boolean).notNull().defaults(to: true)
                t.column("createdAt", .datetime).notNull()
            }
            
            // Performance indexes
            try db.create(index: "idx_assets_localIdentifier", on: "indexed_assets", columns: ["localIdentifier"])
            try db.create(index: "idx_assets_creationDate", on: "indexed_assets", columns: ["creationDate"])
            try db.create(index: "idx_assets_perceptualHash", on: "indexed_assets", columns: ["perceptualHash"])
            try db.create(index: "idx_tags_name", on: "tags", columns: ["name"])
            try db.create(index: "idx_tags_isPinned", on: "tags", columns: ["isPinned"])
            try db.create(index: "idx_asset_tags_tagId", on: "asset_tags", columns: ["tagId"])
        }

        // v2: Skipped assets (dismissed inbox items)
        migrator.registerMigration("v2") { db in
            try db.create(table: "outtakes") { t in
                t.column("assetId", .integer).notNull()
                    .references("indexed_assets", onDelete: .cascade)
                t.column("dismissedAt", .datetime).notNull()
                t.primaryKey(["assetId"])
            }

            try db.create(index: "idx_outtakes_assetId", on: "outtakes", columns: ["assetId"])
        }

        // v3: Tag usage tracking
        migrator.registerMigration("v3") { db in
            try db.create(table: "tag_usage") { t in
                t.column("tagId", .integer).notNull()
                    .references("tags", onDelete: .cascade)
                t.column("usageCount", .integer).notNull().defaults(to: 0)
                t.column("lastUsed", .datetime)
                t.primaryKey(["tagId"])
            }

            try db.create(index: "idx_tag_usage_tagId", on: "tag_usage", columns: ["tagId"])
            try db.create(index: "idx_tag_usage_count", on: "tag_usage", columns: ["usageCount"])
        }

        // v4: Vision feature print data for accurate duplicate detection
        migrator.registerMigration("v4") { db in
            try db.alter(table: "indexed_assets") { t in
                t.add(column: "featurePrintData", .blob)
            }
        }

        // v5: DCT-based pHash for fast duplicate detection
        migrator.registerMigration("v5") { db in
            try db.alter(table: "indexed_assets") { t in
                t.add(column: "pHashDCT", .text)
            }
            try db.create(index: "idx_assets_pHashDCT", on: "indexed_assets", columns: ["pHashDCT"])
        }

        // v6: Photo descriptions (originally called captions)
        migrator.registerMigration("v6") { db in
            try db.alter(table: "indexed_assets") { t in
                t.add(column: "description", .text)
            }
        }

        // v7: FTS5 full-text search for descriptions
        migrator.registerMigration("v7") { db in
            // Create FTS5 virtual table for fast description search
            // Using content-less FTS (contentless=delete) for efficiency
            // We sync content manually for better control
            try db.execute(sql: """
                CREATE VIRTUAL TABLE IF NOT EXISTS asset_descriptions_fts USING fts5(
                    description,
                    content='indexed_assets',
                    content_rowid='id',
                    tokenize='porter unicode61 remove_diacritics 2'
                )
                """)
            
            // Populate FTS table with existing descriptions
            try db.execute(sql: """
                INSERT INTO asset_descriptions_fts(rowid, description)
                SELECT id, description FROM indexed_assets WHERE description IS NOT NULL
                """)
            
            // Triggers to keep FTS in sync with main table
            try db.execute(sql: """
                CREATE TRIGGER IF NOT EXISTS asset_descriptions_ai AFTER INSERT ON indexed_assets 
                WHEN NEW.description IS NOT NULL
                BEGIN
                    INSERT INTO asset_descriptions_fts(rowid, description) VALUES (NEW.id, NEW.description);
                END
                """)
            
            try db.execute(sql: """
                CREATE TRIGGER IF NOT EXISTS asset_descriptions_ad AFTER DELETE ON indexed_assets
                WHEN OLD.description IS NOT NULL
                BEGIN
                    INSERT INTO asset_descriptions_fts(asset_descriptions_fts, rowid, description) 
                    VALUES ('delete', OLD.id, OLD.description);
                END
                """)
            
            try db.execute(sql: """
                CREATE TRIGGER IF NOT EXISTS asset_descriptions_au_delete AFTER UPDATE OF description ON indexed_assets
                WHEN OLD.description IS NOT NULL AND OLD.description IS NOT NEW.description
                BEGIN
                    INSERT INTO asset_descriptions_fts(asset_descriptions_fts, rowid, description) 
                    VALUES ('delete', OLD.id, OLD.description);
                END
                """)
            
            try db.execute(sql: """
                CREATE TRIGGER IF NOT EXISTS asset_descriptions_au_insert AFTER UPDATE OF description ON indexed_assets
                WHEN NEW.description IS NOT NULL AND OLD.description IS NOT NEW.description
                BEGIN
                    INSERT INTO asset_descriptions_fts(rowid, description) VALUES (NEW.id, NEW.description);
                END
                """)
        }

        // v8: Add isFavorite column for tracking favorites
        migrator.registerMigration("v8") { db in
            try db.alter(table: "indexed_assets") { t in
                t.add(column: "isFavorite", .boolean).notNull().defaults(to: false)
            }
        }
        
        // v9: Rebuild FTS and triggers with null-safe update semantics.
        migrator.registerMigration("v9") { db in
            try db.execute(sql: "DROP TRIGGER IF EXISTS asset_descriptions_ai")
            try db.execute(sql: "DROP TRIGGER IF EXISTS asset_descriptions_ad")
            try db.execute(sql: "DROP TRIGGER IF EXISTS asset_descriptions_au")
            try db.execute(sql: "DROP TRIGGER IF EXISTS asset_descriptions_au_delete")
            try db.execute(sql: "DROP TRIGGER IF EXISTS asset_descriptions_au_insert")
            try db.execute(sql: "DROP TABLE IF EXISTS asset_descriptions_fts")
            
            try db.execute(sql: """
                CREATE VIRTUAL TABLE asset_descriptions_fts USING fts5(
                    description,
                    content='indexed_assets',
                    content_rowid='id',
                    tokenize='porter unicode61 remove_diacritics 2'
                )
                """)
            
            try db.execute(sql: """
                INSERT INTO asset_descriptions_fts(rowid, description)
                SELECT id, description FROM indexed_assets WHERE description IS NOT NULL
                """)
            
            try db.execute(sql: """
                CREATE TRIGGER asset_descriptions_ai AFTER INSERT ON indexed_assets
                WHEN NEW.description IS NOT NULL
                BEGIN
                    INSERT INTO asset_descriptions_fts(rowid, description) VALUES (NEW.id, NEW.description);
                END
                """)
            
            try db.execute(sql: """
                CREATE TRIGGER asset_descriptions_ad AFTER DELETE ON indexed_assets
                WHEN OLD.description IS NOT NULL
                BEGIN
                    INSERT INTO asset_descriptions_fts(asset_descriptions_fts, rowid, description)
                    VALUES ('delete', OLD.id, OLD.description);
                END
                """)
            
            try db.execute(sql: """
                CREATE TRIGGER asset_descriptions_au_delete AFTER UPDATE OF description ON indexed_assets
                WHEN OLD.description IS NOT NULL AND OLD.description IS NOT NEW.description
                BEGIN
                    INSERT INTO asset_descriptions_fts(asset_descriptions_fts, rowid, description)
                    VALUES ('delete', OLD.id, OLD.description);
                END
                """)
            
            try db.execute(sql: """
                CREATE TRIGGER asset_descriptions_au_insert AFTER UPDATE OF description ON indexed_assets
                WHEN NEW.description IS NOT NULL AND OLD.description IS NOT NEW.description
                BEGIN
                    INSERT INTO asset_descriptions_fts(rowid, description) VALUES (NEW.id, NEW.description);
                END
                """)
        }

        // v10: Remove assetType concept (guards for fresh installs where columns never existed)
        migrator.registerMigration("v10") { db in
            try db.execute(sql: "DROP INDEX IF EXISTS idx_assets_assetType")

            let assetColumns = try db.columns(in: "indexed_assets").map(\.name)
            if assetColumns.contains("assetType") {
                try db.alter(table: "indexed_assets") { t in
                    t.drop(column: "assetType")
                }
            }

            let ruleColumns = try db.columns(in: "smart_rules").map(\.name)
            if ruleColumns.contains("assignedAssetType") {
                try db.alter(table: "smart_rules") { t in
                    t.drop(column: "assignedAssetType")
                }
            }

            let searchColumns = try db.columns(in: "saved_searches").map(\.name)
            if searchColumns.contains("assetTypes") {
                try db.alter(table: "saved_searches") { t in
                    t.drop(column: "assetTypes")
                }
            }
        }

        return migrator
    }
}

// MARK: - Database Access

extension AppDatabase {
    /// Erases and recreates the local database schema after corruption.
    func rebuildAfterCorruption() throws {
        try dbWriter.erase()
        try migrator.migrate(dbWriter)
    }
    
    /// Provides a read-only database access
    var reader: any DatabaseReader {
        dbWriter
    }
    
    /// Provides a read-write database access
    var writer: any DatabaseWriter {
        dbWriter
    }
}

// MARK: - Tag Operations

extension AppDatabase {
    
    /// Fetches all tags ordered by pinned status and name
    func fetchAllTags() throws -> [Tag] {
        try dbWriter.read { db in
            try Tag
                .order(Tag.Columns.isPinned.desc, Tag.Columns.sortOrder, Tag.Columns.name)
                .fetchAll(db)
        }
    }
    
    /// Fetches only pinned tags
    func fetchPinnedTags() throws -> [Tag] {
        try dbWriter.read { db in
            try Tag
                .filter(Tag.Columns.isPinned == true)
                .order(Tag.Columns.sortOrder, Tag.Columns.name)
                .fetchAll(db)
        }
    }
    
    /// Saves a tag (insert or update)
    @discardableResult
    func saveTag(_ tag: inout Tag) throws -> Tag {
        try dbWriter.write { db in
            try tag.save(db)
        }
        return tag
    }
    
    /// Deletes a tag
    func deleteTag(_ tag: Tag) throws {
        try dbWriter.write { db in
            _ = try tag.delete(db)
        }
    }
    
    /// Fetches tags for a specific asset
    func fetchTags(for assetId: Int64) throws -> [Tag] {
        try dbWriter.read { db in
            try Tag
                .joining(required: Tag.assetTags.filter(AssetTag.Columns.assetId == assetId))
                .fetchAll(db)
        }
    }
}

// MARK: - Tag Usage

extension AppDatabase {
    /// Fetches all tag usage records keyed by tag ID
    func fetchTagUsageByTagId() throws -> [Int64: TagUsageRecord] {
        try dbWriter.read { db in
            let records = try TagUsageRecord.fetchAll(db)
            return Dictionary(uniqueKeysWithValues: records.map { ($0.tagId, $0) })
        }
    }

    /// Records tag usage by incrementing count and updating last used date
    func recordTagUsage(tagId: Int64, date: Date = Date()) throws {
        try dbWriter.write { db in
            try db.execute(
                sql: """
                INSERT INTO tag_usage (tagId, usageCount, lastUsed)
                VALUES (?, 1, ?)
                ON CONFLICT(tagId) DO UPDATE SET
                    usageCount = usageCount + 1,
                    lastUsed = excluded.lastUsed
                """,
                arguments: [tagId, date]
            )
        }
    }

    /// Records usage for multiple tags
    func recordTagUsage(tagIds: [Int64], date: Date = Date()) throws {
        guard !tagIds.isEmpty else { return }
        try dbWriter.write { db in
            for tagId in tagIds {
                try db.execute(
                    sql: """
                    INSERT INTO tag_usage (tagId, usageCount, lastUsed)
                    VALUES (?, 1, ?)
                    ON CONFLICT(tagId) DO UPDATE SET
                        usageCount = usageCount + 1,
                        lastUsed = excluded.lastUsed
                    """,
                    arguments: [tagId, date]
                )
            }
        }
    }
}

// MARK: - Asset Operations

extension AppDatabase {
    
    /// Fetches an indexed asset by its local identifier
    func fetchAsset(byLocalIdentifier identifier: String) throws -> IndexedAsset? {
        try dbWriter.read { db in
            try IndexedAsset
                .filter(IndexedAsset.Columns.localIdentifier == identifier)
                .fetchOne(db)
        }
    }
    
    /// Fetches all indexed assets
    func fetchAllAssets() throws -> [IndexedAsset] {
        try dbWriter.read { db in
            try IndexedAsset
                .order(IndexedAsset.Columns.creationDate.desc)
                .fetchAll(db)
        }
    }
    
    /// Fetches screenshot assets (mediaSubtypes contains PHAssetMediaSubtype.photoScreenshot bit)
    func fetchScreenshots() throws -> [IndexedAsset] {
        try dbWriter.read { db in
            try IndexedAsset.fetchAll(db, sql: """
                SELECT * FROM indexed_assets
                WHERE (mediaSubtypes & 4) != 0
                ORDER BY creationDate DESC
                """)
        }
    }

    /// Fetches assets that have a specific tag
    func fetchAssets(withTagId tagId: Int64) throws -> [IndexedAsset] {
        try dbWriter.read { db in
            try IndexedAsset
                .joining(required: IndexedAsset.assetTags.filter(AssetTag.Columns.tagId == tagId))
                .order(IndexedAsset.Columns.creationDate.desc)
                .fetchAll(db)
        }
    }
    
    /// Fetches untagged assets
    func fetchUntaggedAssets() throws -> [IndexedAsset] {
        try dbWriter.read { db in
            try IndexedAsset
                .having(IndexedAsset.assetTags.isEmpty)
                .order(IndexedAsset.Columns.creationDate.desc)
                .fetchAll(db)
        }
    }

    /// Fetches inbox assets (untagged and not dismissed)
    func fetchInboxAssets(limit: Int? = nil) throws -> [IndexedAsset] {
        try dbWriter.read { db in
            var sql = """
            SELECT indexed_assets.*
            FROM indexed_assets
            LEFT JOIN asset_tags ON asset_tags.assetId = indexed_assets.id
            LEFT JOIN outtakes ON outtakes.assetId = indexed_assets.id
            WHERE asset_tags.assetId IS NULL
              AND outtakes.assetId IS NULL
            ORDER BY indexed_assets.creationDate DESC
            """

            if let limit {
                sql += " LIMIT \(limit)"
            }

            return try IndexedAsset.fetchAll(db, sql: sql)
        }
    }

    /// Fetches assets that are missing a perceptual hash
    func fetchAssetsWithoutHash(limit: Int) throws -> [IndexedAsset] {
        try dbWriter.read { db in
            try IndexedAsset
                .filter(IndexedAsset.Columns.perceptualHash == nil)
                .limit(limit)
                .fetchAll(db)
        }
    }
    
    /// Fetches assets that are missing Vision feature print data
    func fetchAssetsWithoutFeaturePrint(limit: Int) throws -> [IndexedAsset] {
        try dbWriter.read { db in
            try IndexedAsset
                .filter(IndexedAsset.Columns.featurePrintData == nil)
                .filter(IndexedAsset.Columns.mediaType == 1) // Photos only
                .limit(limit)
                .fetchAll(db)
        }
    }
    
    /// Fetches assets that are missing DCT-based pHash data
    func fetchAssetsWithoutPHashDCT(limit: Int) throws -> [IndexedAsset] {
        try dbWriter.read { db in
            try IndexedAsset
                .filter(IndexedAsset.Columns.pHashDCT == nil)
                .filter(IndexedAsset.Columns.mediaType == 1) // Photos only
                .limit(limit)
                .fetchAll(db)
        }
    }
    
    /// Fetches assets that are missing either hash type (for generating both)
    func fetchAssetsWithoutAnyHash(limit: Int) throws -> [IndexedAsset] {
        try dbWriter.read { db in
            // Use raw SQL for the OR condition to ensure it works correctly
            try IndexedAsset.fetchAll(db, sql: """
                SELECT * FROM indexed_assets
                WHERE (featurePrintData IS NULL OR pHashDCT IS NULL)
                AND mediaType = 1
                LIMIT ?
                """, arguments: [limit])
        }
    }
    
    /// Fetches all assets that have feature print data for duplicate detection
    func fetchAssetsWithFeaturePrint() throws -> [IndexedAsset] {
        try dbWriter.read { db in
            try IndexedAsset
                .filter(IndexedAsset.Columns.featurePrintData != nil)
                .order(IndexedAsset.Columns.creationDate)
                .fetchAll(db)
        }
    }
    
    /// Counts assets that have hashes for the specified algorithm
    /// Used to determine if the duplicate cache is still valid
    func countAssetsWithHashes(algorithm: String) throws -> Int {
        try dbWriter.read { db in
            if algorithm == "pHash" {
                return try IndexedAsset
                    .filter(IndexedAsset.Columns.pHashDCT != nil)
                    .fetchCount(db)
            } else {
                return try IndexedAsset
                    .filter(IndexedAsset.Columns.featurePrintData != nil)
                    .fetchCount(db)
            }
        }
    }
    
    /// Clears all feature print data to force regeneration
    func clearAllFeaturePrints() throws {
        try dbWriter.write { db in
            try db.execute(sql: "UPDATE indexed_assets SET featurePrintData = NULL")
        }
    }
    
    /// Saves an indexed asset (insert or update)
    @discardableResult
    func saveAsset(_ asset: inout IndexedAsset) throws -> IndexedAsset {
        try dbWriter.write { db in
            try asset.save(db)
        }
        return asset
    }
    
    /// Batch insert assets
    func insertAssets(_ assets: [IndexedAsset]) throws {
        try dbWriter.write { db in
            for asset in assets {
                try asset.insert(db)
            }
        }
    }
    
    /// Deletes assets that are no longer in the photo library
    func deleteAssets(notIn identifiers: Set<String>) throws -> Int {
        try dbWriter.write { db in
            try IndexedAsset
                .filter(!identifiers.contains(IndexedAsset.Columns.localIdentifier))
                .deleteAll(db)
        }
    }
    
    /// Fetches potential duplicates using the specified algorithm
    /// The similarity threshold slider goes from 0-10:
    /// - 0-2: Strict (only near-identical)
    /// - 3-5: Normal (recommended)
    /// - 6-8: Relaxed (more matches, some false positives)
    /// - 9-10: Very relaxed (may match different images)
    func fetchPotentialDuplicates(
        similarityThreshold: Int,
        algorithm: String = "visionPrint",
        timeWindowSeconds: Int?,
        onGroupFound: (([IndexedAsset]) -> Void)? = nil,
        onProgress: ((Int, Int) -> Void)? = nil
    ) throws -> [[IndexedAsset]] {
        if algorithm == "pHash" {
            return try fetchPotentialDuplicatesUsingPHashDCT(
                similarityThreshold: similarityThreshold,
                timeWindowSeconds: timeWindowSeconds,
                onGroupFound: onGroupFound,
                onProgress: onProgress
            )
        } else {
            return try fetchPotentialDuplicatesUsingVisionPrint(
                similarityThreshold: similarityThreshold,
                timeWindowSeconds: timeWindowSeconds,
                onGroupFound: onGroupFound,
                onProgress: onProgress
            )
        }
    }

    func fetchPotentialDuplicatesAsync(
        similarityThreshold: Int,
        algorithm: String = "visionPrint",
        timeWindowSeconds: Int?,
        onProgress: (@MainActor @Sendable (Int, Int) -> Void)? = nil
    ) async throws -> [[IndexedAsset]] {
        try await Task.detached(priority: .userInitiated) {
            try self.fetchPotentialDuplicates(
                similarityThreshold: similarityThreshold,
                algorithm: algorithm,
                timeWindowSeconds: timeWindowSeconds,
                onProgress: { processed, total in
                    guard let onProgress else { return }
                    Task { @MainActor in
                        onProgress(processed, total)
                    }
                }
            )
        }
        .value
    }

    /// Streaming variant that calls onGroupFound as each duplicate group is discovered
    func fetchPotentialDuplicatesStreamingAsync(
        similarityThreshold: Int,
        algorithm: String = "visionPrint",
        timeWindowSeconds: Int?,
        onGroupFound: @escaping @MainActor @Sendable ([IndexedAsset]) -> Void,
        onProgress: (@MainActor @Sendable (Int, Int) -> Void)? = nil
    ) async throws -> [[IndexedAsset]] {
        try await Task.detached(priority: .userInitiated) {
            try self.fetchPotentialDuplicates(
                similarityThreshold: similarityThreshold,
                algorithm: algorithm,
                timeWindowSeconds: timeWindowSeconds,
                onGroupFound: { group in
                    Task { @MainActor in
                        onGroupFound(group)
                    }
                },
                onProgress: { processed, total in
                    guard let onProgress else { return }
                    Task { @MainActor in
                        onProgress(processed, total)
                    }
                }
            )
        }
        .value
    }
    
    /// Fetch duplicates using Vision feature prints with cosine distance
    private func fetchPotentialDuplicatesUsingVisionPrint(
        similarityThreshold: Int,
        timeWindowSeconds: Int?,
        onGroupFound: (([IndexedAsset]) -> Void)? = nil,
        onProgress: ((Int, Int) -> Void)? = nil
    ) throws -> [[IndexedAsset]] {
        // Map slider value (0-10) to distance thresholds
        // Based on observed distances: similar images are ~0.3-0.5, different images are ~1.0+
        let maxDistance: Float
        switch similarityThreshold {
        case 0: maxDistance = 0.10     // Very strict - nearly identical only
        case 1: maxDistance = 0.15
        case 2: maxDistance = 0.20     // Strict
        case 3: maxDistance = 0.25
        case 4: maxDistance = 0.30     // Normal
        case 5: maxDistance = 0.35
        case 6: maxDistance = 0.45     // Relaxed
        case 7: maxDistance = 0.55
        case 8: maxDistance = 0.65
        case 9: maxDistance = 0.80     // Very relaxed
        default: maxDistance = 1.0
        }
        
        let assetsWithFeaturePrint = try fetchAssetsWithFeaturePrint()
        
        // Parse raw feature print data
        var assetFeatureVectors: [(IndexedAsset, [Float])] = []
        for asset in assetsWithFeaturePrint {
            if let floats = parseFeaturePrintData(asset.featurePrintData) {
                assetFeatureVectors.append((asset, floats))
            }
        }
        
        var groups: [[IndexedAsset]] = []
        var consumed = Set<Int64>()
        let totalCount = assetFeatureVectors.count
        var processedCount = 0
        onProgress?(processedCount, totalCount)
        
        for (asset, baseVector) in assetFeatureVectors {
            if Task.isCancelled {
                throw CancellationError()
            }
            guard let assetId = asset.id, !consumed.contains(assetId) else { continue }
            
            var group: [IndexedAsset] = [asset]
            consumed.insert(assetId)
            
            for (candidate, candidateVector) in assetFeatureVectors {
                guard let candidateId = candidate.id, !consumed.contains(candidateId) else { continue }
                guard isWithinDuplicateTimeWindow(base: asset, candidate: candidate, maxSeconds: timeWindowSeconds) else {
                    continue
                }
                
                // Compute cosine distance between feature vectors
                let distance = cosineDistance(baseVector, candidateVector)
                
                if distance <= maxDistance {
                    group.append(candidate)
                    consumed.insert(candidateId)
                }
            }
            
            if group.count > 1 {
                groups.append(group)
                onGroupFound?(group)
            }

            processedCount += 1
            if processedCount % 5 == 0 || processedCount == totalCount {
                onProgress?(processedCount, totalCount)
            }
        }

        return groups
    }

    /// Fetch duplicates using DCT-based pHash with Hamming distance
    private func fetchPotentialDuplicatesUsingPHashDCT(
        similarityThreshold: Int,
        timeWindowSeconds: Int?,
        onGroupFound: (([IndexedAsset]) -> Void)? = nil,
        onProgress: ((Int, Int) -> Void)? = nil
    ) throws -> [[IndexedAsset]] {
        // Map slider value (0-10) to Hamming distance thresholds
        // pHash is 64 bits, so max distance is 64
        // Lower threshold = stricter matching
        let maxHammingDistance: Int
        switch similarityThreshold {
        case 0: maxHammingDistance = 0     // Exact match only
        case 1: maxHammingDistance = 2     // 2 bits difference
        case 2: maxHammingDistance = 4     // Strict
        case 3: maxHammingDistance = 6
        case 4: maxHammingDistance = 8     // Normal
        case 5: maxHammingDistance = 10
        case 6: maxHammingDistance = 12    // Relaxed
        case 7: maxHammingDistance = 14
        case 8: maxHammingDistance = 16
        case 9: maxHammingDistance = 20    // Very relaxed
        default: maxHammingDistance = 24
        }
        
        let assetsWithPHash = try fetchAssetsWithPHashDCT()
        print("[AppDatabase] pHash: Found \(assetsWithPHash.count) assets with pHashDCT, maxHammingDistance: \(maxHammingDistance)")
        
        var groups: [[IndexedAsset]] = []
        var consumed = Set<Int64>()
        let totalCount = assetsWithPHash.count
        var processedCount = 0
        onProgress?(processedCount, totalCount)
        
        for asset in assetsWithPHash {
            if Task.isCancelled {
                throw CancellationError()
            }
            guard let assetId = asset.id, !consumed.contains(assetId),
                  let baseHash = asset.pHashDCT,
                  let baseValue = UInt64(baseHash, radix: 16) else { continue }
            
            var group: [IndexedAsset] = [asset]
            consumed.insert(assetId)
            
            for candidate in assetsWithPHash {
                guard let candidateId = candidate.id, !consumed.contains(candidateId),
                      let candidateHash = candidate.pHashDCT,
                      let candidateValue = UInt64(candidateHash, radix: 16) else { continue }
                guard isWithinDuplicateTimeWindow(base: asset, candidate: candidate, maxSeconds: timeWindowSeconds) else {
                    continue
                }
                
                // Compute Hamming distance (number of differing bits)
                let distance = hammingDistance(baseValue, candidateValue)
                
                if distance <= maxHammingDistance {
                    group.append(candidate)
                    consumed.insert(candidateId)
                }
            }
            
            if group.count > 1 {
                groups.append(group)
                onGroupFound?(group)
            }

            processedCount += 1
            if processedCount % 5 == 0 || processedCount == totalCount {
                onProgress?(processedCount, totalCount)
            }
        }

        return groups
    }

    /// Fetches all assets that have DCT-based pHash data for duplicate detection
    func fetchAssetsWithPHashDCT() throws -> [IndexedAsset] {
        try dbWriter.read { db in
            try IndexedAsset
                .filter(IndexedAsset.Columns.pHashDCT != nil)
                .order(IndexedAsset.Columns.creationDate)
                .fetchAll(db)
        }
    }
    
    /// Compute Hamming distance between two 64-bit values (number of differing bits)
    private func hammingDistance(_ a: UInt64, _ b: UInt64) -> Int {
        return (a ^ b).nonzeroBitCount
    }

    private func isWithinDuplicateTimeWindow(base: IndexedAsset, candidate: IndexedAsset, maxSeconds: Int?) -> Bool {
        guard let maxSeconds else { return true }
        guard let baseDate = base.creationDate, let candidateDate = candidate.creationDate else { return true }
        return abs(baseDate.timeIntervalSince(candidateDate)) <= Double(maxSeconds)
    }
    
    /// Parse feature print data into float array
    /// Format: [elementType (4 bytes)][elementCount (4 bytes)][raw float data]
    private func parseFeaturePrintData(_ data: Data?) -> [Float]? {
        guard let data, data.count > 8 else { return nil }
        
        // Read header
        let elementCount = data.withUnsafeBytes { ptr -> Int in
            // Skip first 4 bytes (element type), read next 4 bytes (count)
            let countPtr = ptr.baseAddress!.advanced(by: 4).assumingMemoryBound(to: UInt32.self)
            return Int(countPtr.pointee)
        }
        
        guard elementCount > 0 && data.count >= 8 + elementCount * 4 else { return nil }
        
        // Extract float data
        let floatData = data.dropFirst(8)
        var floats = [Float](repeating: 0, count: elementCount)
        floatData.withUnsafeBytes { ptr in
            let floatPtr = ptr.bindMemory(to: Float.self)
            for i in 0..<elementCount {
                floats[i] = floatPtr[i]
            }
        }
        
        return floats
    }
    
    /// Compute cosine distance between two vectors (0 = identical, 2 = opposite)
    private func cosineDistance(_ a: [Float], _ b: [Float]) -> Float {
        guard a.count == b.count && !a.isEmpty else { return Float.greatestFiniteMagnitude }
        
        var dotProduct: Float = 0
        var normA: Float = 0
        var normB: Float = 0
        
        for i in 0..<a.count {
            dotProduct += a[i] * b[i]
            normA += a[i] * a[i]
            normB += b[i] * b[i]
        }
        
        let denominator = sqrt(normA) * sqrt(normB)
        guard denominator > 0 else { return Float.greatestFiniteMagnitude }
        
        let cosineSimilarity = dotProduct / denominator
        // Convert similarity to distance: 1 - similarity
        // Clamp to avoid floating point errors giving negative distances
        return max(0, 1.0 - cosineSimilarity)
    }
}

// MARK: - Asset-Tag Operations

extension AppDatabase {
    
    /// Assigns a tag to an asset
    func assignTag(_ tagId: Int64, toAsset assetId: Int64) throws {
        try dbWriter.write { db in
            let assetTag = AssetTag(assetId: assetId, tagId: tagId)
            try assetTag.insert(db, onConflict: .ignore)
        }
    }
    
    /// Assigns multiple tags to an asset
    func assignTags(_ tagIds: [Int64], toAsset assetId: Int64) throws {
        try dbWriter.write { db in
            for tagId in tagIds {
                let assetTag = AssetTag(assetId: assetId, tagId: tagId)
                try assetTag.insert(db, onConflict: .ignore)
            }
        }
    }
    
    /// Removes a tag from an asset
    func removeTag(_ tagId: Int64, fromAsset assetId: Int64) throws {
        _ = try dbWriter.write { db in
            try AssetTag
                .filter(AssetTag.Columns.assetId == assetId && AssetTag.Columns.tagId == tagId)
                .deleteAll(db)
        }
    }
    
    /// Batch assign tags to multiple assets
    func assignTags(_ tagIds: [Int64], toAssets assetIds: [Int64]) throws {
        _ = try dbWriter.write { db in
            for assetId in assetIds {
                for tagId in tagIds {
                    let assetTag = AssetTag(assetId: assetId, tagId: tagId)
                    try assetTag.insert(db, onConflict: .ignore)
                }
            }
        }
    }
}

// MARK: - Skipped Asset Operations

extension AppDatabase {
    /// Marks an asset as skipped (dismissed from inbox)
    func addSkippedAsset(for assetId: Int64) throws {
        try dbWriter.write { db in
            let skipped = SkippedAsset(assetId: assetId)
            try skipped.insert(db, onConflict: .ignore)
        }
    }

    /// Removes an asset from the skipped list
    func removeSkippedAsset(for assetId: Int64) throws {
        try dbWriter.write { db in
            _ = try SkippedAsset
                .filter(SkippedAsset.Columns.assetId == assetId)
                .deleteAll(db)
        }
    }

    /// Fetches all skipped asset IDs
    func fetchSkippedAssetIds() throws -> Set<Int64> {
        try dbWriter.read { db in
            try Int64.fetchSet(db, sql: "SELECT assetId FROM outtakes")
        }
    }

    /// Returns the count of skipped photos
    func fetchSkippedAssetCount() throws -> Int {
        try dbWriter.read { db in
            try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM outtakes") ?? 0
        }
    }

    /// Clears all skipped assets, resetting them
    func clearAllSkippedAssets() throws {
        try dbWriter.write { db in
            try db.execute(sql: "DELETE FROM outtakes")
        }
    }
}

// MARK: - Search Operations

extension AppDatabase {
    
    /// Search assets with filters
    func searchAssets(
        tagIds: [Int64] = [],
        searchOperator: SavedSearch.SearchOperator = .and,
        dateRange: ClosedRange<Date>? = nil,
        includePhotos: Bool = true,
        includeVideos: Bool = true
    ) throws -> [IndexedAsset] {
        try dbWriter.read { db in
            var request = IndexedAsset.all()

            // Filter by media type
            var mediaTypes: [Int] = []
            if includePhotos { mediaTypes.append(1) }
            if includeVideos { mediaTypes.append(2) }
            if !mediaTypes.isEmpty {
                request = request.filter(mediaTypes.contains(IndexedAsset.Columns.mediaType))
            }
            
            // Filter by date range
            if let dateRange = dateRange {
                request = request.filter(
                    IndexedAsset.Columns.creationDate >= dateRange.lowerBound &&
                    IndexedAsset.Columns.creationDate <= dateRange.upperBound
                )
            }
            
            // Filter by tags
            if !tagIds.isEmpty {
                if searchOperator == .and {
                    // All tags must match
                    for tagId in tagIds {
                        request = request.joining(required: IndexedAsset.assetTags.filter(AssetTag.Columns.tagId == tagId))
                    }
                } else {
                    // Any tag matches
                    request = request.joining(required: IndexedAsset.assetTags.filter(tagIds.contains(AssetTag.Columns.tagId)))
                }
            }
            
            return try request
                .order(IndexedAsset.Columns.creationDate.desc)
                .fetchAll(db)
        }
    }
}

// MARK: - Smart Rules Operations

extension AppDatabase {
    
    /// Fetches all smart rules
    func fetchAllSmartRules() throws -> [SmartRule] {
        try dbWriter.read { db in
            try SmartRule.fetchAll(db)
        }
    }
    
    /// Saves a smart rule
    @discardableResult
    func saveSmartRule(_ rule: inout SmartRule) throws -> SmartRule {
        try dbWriter.write { db in
            try rule.save(db)
        }
        return rule
    }
    
    /// Deletes a smart rule
    func deleteSmartRule(_ rule: SmartRule) throws {
        try dbWriter.write { db in
            _ = try rule.delete(db)
        }
    }
}

// MARK: - Saved Search Operations

extension AppDatabase {
    
    /// Fetches all saved searches
    func fetchAllSavedSearches() throws -> [SavedSearch] {
        try dbWriter.read { db in
            try SavedSearch.order(SavedSearch.Columns.name).fetchAll(db)
        }
    }
    
    /// Saves a saved search
    @discardableResult
    func saveSavedSearch(_ search: inout SavedSearch) throws -> SavedSearch {
        try dbWriter.write { db in
            try search.save(db)
        }
        return search
    }
    
    /// Deletes a saved search
    func deleteSavedSearch(_ search: SavedSearch) throws {
        try dbWriter.write { db in
            _ = try search.delete(db)
        }
    }
}

// MARK: - High-Performance Tag Search

extension AppDatabase {
    
    /// Searches for tags by name prefix for instant filtering (optimized for typing)
    func searchTagsByName(_ query: String) throws -> [Tag] {
        guard !query.isEmpty else { return try fetchAllTags() }
        
        return try dbWriter.read { db in
            try Tag
                .filter(Tag.Columns.name.like("\(query)%") || Tag.Columns.name.like("% \(query)%"))
                .order(Tag.Columns.isPinned.desc, Tag.Columns.name)
                .fetchAll(db)
        }
    }
    
    /// Fetches assets matching multiple tag names (case-insensitive, instant search)
    func searchAssetsByTagNames(_ tagNames: [String]) throws -> [IndexedAsset] {
        guard !tagNames.isEmpty else { return [] }
        
        return try dbWriter.read { db in
            // First find matching tag IDs
            var tagIds: [Int64] = []
            for name in tagNames {
                let lowercaseName = name.lowercased()
                let matchingTags = try Tag
                    .filter(Tag.Columns.name.collating(.localizedCaseInsensitiveCompare) == lowercaseName)
                    .fetchAll(db)
                tagIds.append(contentsOf: matchingTags.compactMap { $0.id })
            }
            
            guard !tagIds.isEmpty else { return [] }
            
            // Find assets with ALL matching tags (AND logic)
            var request = IndexedAsset.all()
            for tagId in tagIds {
                request = request.joining(required: IndexedAsset.assetTags.filter(AssetTag.Columns.tagId == tagId))
            }
            
            return try request
                .order(IndexedAsset.Columns.creationDate.desc)
                .fetchAll(db)
        }
    }
    
    /// Fetches assets with tag info for display (whether asset is tagged)
    func fetchAssetsWithTagStatus() throws -> [(asset: IndexedAsset, isTagged: Bool)] {
        try dbWriter.read { db in
            let assets = try IndexedAsset
                .order(IndexedAsset.Columns.creationDate.desc)
                .fetchAll(db)
            
            // Get all tagged asset IDs in one query for performance
            let taggedIds = try Int64.fetchSet(db, sql: "SELECT DISTINCT assetId FROM asset_tags")
            
            return assets.map { asset in
                let isTagged = asset.id.map { taggedIds.contains($0) } ?? false
                return (asset: asset, isTagged: isTagged)
            }
        }
    }
    
    /// Fetches tag count for a specific asset
    func fetchTagCount(for assetId: Int64) throws -> Int {
        try dbWriter.read { db in
            try AssetTag
                .filter(AssetTag.Columns.assetId == assetId)
                .fetchCount(db)
        }
    }
    
    /// Batch fetch tag counts for multiple assets (optimized)
    func fetchTagCounts(for assetIds: [Int64]) throws -> [Int64: Int] {
        guard !assetIds.isEmpty else { return [:] }
        
        return try dbWriter.read { db in
            let placeholders = Array(repeating: "?", count: assetIds.count).joined(separator: ",")
            let rows = try Row.fetchAll(
                db,
                sql: """
                    SELECT assetId, COUNT(*) as count
                    FROM asset_tags
                    WHERE assetId IN (\(placeholders))
                    GROUP BY assetId
                    """,
                arguments: StatementArguments(assetIds)
            )
            var counts: [Int64: Int] = [:]
            for row in rows {
                counts[row["assetId"]] = row["count"]
            }
            return counts
        }
    }
}

// MARK: - Statistics

extension AppDatabase {
    
    /// Returns comprehensive library statistics
    func fetchStatistics() throws -> LibraryStatistics {
        try dbWriter.read { db in
            // Basic counts
            let totalAssets = try IndexedAsset.fetchCount(db)
            let taggedAssets = try Int.fetchOne(db, sql: """
                SELECT COUNT(DISTINCT assetId) FROM asset_tags
                """) ?? 0
            let untaggedAssets = totalAssets - taggedAssets
            let totalTags = try Tag.fetchCount(db)
            
            // Media type breakdown
            // Screenshots: using mediaSubtypes bit flag (PHAssetMediaSubtype.photoScreenshot = 4)
            let screenshotCount = try Int.fetchOne(db, sql: """
                SELECT COUNT(*) FROM indexed_assets WHERE (mediaSubtypes & 4) != 0
                """) ?? 0

            // Photos: mediaType == 1 AND NOT screenshot
            let photoCount = try Int.fetchOne(db, sql: """
                SELECT COUNT(*) FROM indexed_assets
                WHERE mediaType = 1 AND (mediaSubtypes & 4) = 0
                """) ?? 0
            
            // Videos: mediaType == 2
            let videoCount = try Int.fetchOne(db, sql: """
                SELECT COUNT(*) FROM indexed_assets WHERE mediaType = 2
                """) ?? 0
            
            // Live Photos: mediaSubtypes contains Live Photo flag (bit 3 = 8)
            let livePhotoCount = try Int.fetchOne(db, sql: """
                SELECT COUNT(*) FROM indexed_assets WHERE (mediaSubtypes & 8) != 0
                """) ?? 0
            
            // Favorites
            let favoritedCount = try Int.fetchOne(db, sql: """
                SELECT COUNT(*) FROM indexed_assets WHERE isFavorite = 1
                """) ?? 0
            
            // Storage usage
            let photoStorageBytes = try Int64.fetchOne(db, sql: """
                SELECT COALESCE(SUM(fileSize), 0) FROM indexed_assets WHERE mediaType = 1
                """) ?? 0
            
            let videoStorageBytes = try Int64.fetchOne(db, sql: """
                SELECT COALESCE(SUM(fileSize), 0) FROM indexed_assets WHERE mediaType = 2
                """) ?? 0
            
            // Descriptions
            let withDescriptionCount = try Int.fetchOne(db, sql: """
                SELECT COUNT(*) FROM indexed_assets WHERE description IS NOT NULL AND description != ''
                """) ?? 0
            
            return LibraryStatistics(
                totalAssets: totalAssets,
                taggedAssets: taggedAssets,
                untaggedAssets: untaggedAssets,
                totalTags: totalTags,
                photoCount: photoCount,
                videoCount: videoCount,
                screenshotCount: screenshotCount,
                livePhotoCount: livePhotoCount,
                favoritedCount: favoritedCount,
                photoStorageBytes: photoStorageBytes,
                videoStorageBytes: videoStorageBytes,
                withDescriptionCount: withDescriptionCount
            )
        }
    }
    
    /// Returns tag usage counts
    func fetchTagUsageCounts() throws -> [Int64: Int] {
        try dbWriter.read { db in
            let rows = try Row.fetchAll(db, sql: """
                SELECT tagId, COUNT(*) as count FROM asset_tags GROUP BY tagId
                """)
            var counts: [Int64: Int] = [:]
            for row in rows {
                counts[row["tagId"]] = row["count"]
            }
            return counts
        }
    }
}

// MARK: - FTS5 Description Search

extension AppDatabase {
    
    /// Represents a parsed search query with tags and description terms
    struct ParsedSearchQuery {
        var tags: [String]        // Tags prefixed with #
        var descriptionTerms: String  // Free text for description search
        
        var isEmpty: Bool {
            tags.isEmpty && descriptionTerms.trimmingCharacters(in: .whitespaces).isEmpty
        }
    }
    
    /// Parses search text into tags (prefixed with #) and description terms
    /// Example: "#vacation beach sunset" -> tags: ["vacation"], description: "beach sunset"
    func parseSearchQuery(_ searchText: String) -> ParsedSearchQuery {
        var tags: [String] = []
        var descriptionParts: [String] = []
        
        let words = searchText.components(separatedBy: .whitespaces)
        for word in words {
            let trimmed = word.trimmingCharacters(in: .whitespaces)
            guard !trimmed.isEmpty else { continue }
            
            if trimmed.hasPrefix("#") {
                let tagName = String(trimmed.dropFirst())
                if !tagName.isEmpty {
                    tags.append(tagName)
                }
            } else {
                descriptionParts.append(trimmed)
            }
        }
        
        return ParsedSearchQuery(
            tags: tags,
            descriptionTerms: descriptionParts.joined(separator: " ")
        )
    }
    
    /// High-performance search using FTS5 for descriptions
    /// Supports fuzzy matching via porter stemming and prefix matching
    func searchAssetsByDescription(_ query: String, limit: Int = 200) throws -> [IndexedAsset] {
        let trimmed = query.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return [] }
        
        return try dbWriter.read { db in
            // Build FTS5 query with prefix matching for instant search
            // Add * suffix to each word for prefix matching
            let ftsQuery = trimmed
                .components(separatedBy: .whitespaces)
                .filter { !$0.isEmpty }
                .map { "\($0)*" }
                .joined(separator: " ")
            
            guard !ftsQuery.isEmpty else { return [] }
            
            // Use FTS5 MATCH with ranking by bm25
            let sql = """
                SELECT indexed_assets.*, bm25(asset_descriptions_fts) as rank
                FROM indexed_assets
                INNER JOIN asset_descriptions_fts ON asset_descriptions_fts.rowid = indexed_assets.id
                WHERE asset_descriptions_fts MATCH ?
                ORDER BY rank
                LIMIT ?
                """
            
            return try IndexedAsset.fetchAll(db, sql: sql, arguments: [ftsQuery, limit])
        }
    }
    
    /// Combined search: tags (prefixed with #) and description (free text)
    /// Returns assets matching ALL specified tags AND matching description terms
    func searchAssetsCombined(_ searchText: String, limit: Int = 200) throws -> [IndexedAsset] {
        let parsed = parseSearchQuery(searchText)
        
        if parsed.isEmpty {
            return []
        }
        
        return try dbWriter.read { db in
            var assetIds: Set<Int64>? = nil
            
            // First: Filter by tags if any
            if !parsed.tags.isEmpty {
                var tagMatchedIds = Set<Int64>()
                var isFirst = true
                
                for tagName in parsed.tags {
                    // Find tag IDs matching this name (case-insensitive prefix match)
                    let matchingTagIds = try Int64.fetchAll(db, sql: """
                        SELECT id FROM tags WHERE name LIKE ? COLLATE NOCASE
                        """, arguments: ["\(tagName)%"])
                    
                    guard !matchingTagIds.isEmpty else {
                        // No matching tags found, return empty
                        return []
                    }
                    
                    // Find assets with any of these matching tags
                    let placeholders = matchingTagIds.map { _ in "?" }.joined(separator: ",")
                    let matchedAssetIds = try Int64.fetchSet(db, sql: """
                        SELECT DISTINCT assetId FROM asset_tags WHERE tagId IN (\(placeholders))
                        """, arguments: StatementArguments(matchingTagIds))
                    
                    if isFirst {
                        tagMatchedIds = matchedAssetIds
                        isFirst = false
                    } else {
                        // AND logic: intersect with previous results
                        tagMatchedIds.formIntersection(matchedAssetIds)
                    }
                    
                    if tagMatchedIds.isEmpty {
                        return []
                    }
                }
                
                assetIds = tagMatchedIds
            }
            
            // Second: Filter by description if any
            if !parsed.descriptionTerms.isEmpty {
                let ftsQuery = parsed.descriptionTerms
                    .components(separatedBy: .whitespaces)
                    .filter { !$0.isEmpty }
                    .map { "\($0)*" }
                    .joined(separator: " ")
                
                if !ftsQuery.isEmpty {
                    let descriptionMatchedIds = try Int64.fetchSet(db, sql: """
                        SELECT rowid FROM asset_descriptions_fts WHERE asset_descriptions_fts MATCH ?
                        """, arguments: [ftsQuery])
                    
                    if let existingIds = assetIds {
                        // AND with tag results
                        assetIds = existingIds.intersection(descriptionMatchedIds)
                    } else {
                        assetIds = descriptionMatchedIds
                    }
                }
            }
            
            guard let finalIds = assetIds, !finalIds.isEmpty else {
                return []
            }
            
            // Fetch the matching assets
            let sortedIds = Array(finalIds.prefix(limit))
            let placeholders = sortedIds.map { _ in "?" }.joined(separator: ",")
            
            return try IndexedAsset.fetchAll(db, sql: """
                SELECT * FROM indexed_assets 
                WHERE id IN (\(placeholders))
                ORDER BY creationDate DESC
                """, arguments: StatementArguments(sortedIds))
        }
    }
    
    /// Instant search optimized for typing - very fast, used for live results
    /// Uses FTS5 prefix matching for near-zero latency
    func instantSearch(_ searchText: String, limit: Int = 100) throws -> (assets: [IndexedAsset], matchingTags: [Tag]) {
        let parsed = parseSearchQuery(searchText)
        
        var matchingTags: [Tag] = []
        var assets: [IndexedAsset] = []
        
        try dbWriter.read { db in
            // Find matching tags for the last incomplete tag (for autocomplete)
            if let lastTag = parsed.tags.last, !lastTag.isEmpty {
                matchingTags = try Tag
                    .filter(Tag.Columns.name.like("\(lastTag)%"))
                    .order(Tag.Columns.isPinned.desc, Tag.Columns.name)
                    .limit(10)
                    .fetchAll(db)
            }
            
            // Also search tags if there's description text that might be a tag
            if !parsed.descriptionTerms.isEmpty && matchingTags.isEmpty {
                let firstWord = parsed.descriptionTerms.components(separatedBy: .whitespaces).first ?? ""
                if !firstWord.isEmpty {
                    matchingTags = try Tag
                        .filter(Tag.Columns.name.like("\(firstWord)%"))
                        .order(Tag.Columns.isPinned.desc, Tag.Columns.name)
                        .limit(5)
                        .fetchAll(db)
                }
            }
        }
        
        // Get matching assets
        assets = try searchAssetsCombined(searchText, limit: limit)
        
        return (assets, matchingTags)
    }
}
