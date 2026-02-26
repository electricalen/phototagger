//
//  AppState.swift
//  Phototagger
//
//  Created by dsawyer on 2/16/26.
//

import Foundation
import SwiftUI
import Photos
@preconcurrency import GRDB

/// The main application state using @Observable for modern SwiftUI integration
@MainActor
@Observable
final class AppState {
    
    // MARK: - Services
    
    private(set) var database: AppDatabase
    let photoLibrary: PhotoLibraryService
    private(set) var indexingService: IndexingService
    
    // MARK: - App State
    
    /// Whether the user has completed onboarding
    var hasCompletedOnboarding: Bool {
        didSet {
            UserDefaults.standard.set(hasCompletedOnboarding, forKey: "hasCompletedOnboarding")
        }
    }
    

    /// Similarity threshold for duplicate detection (lower = stricter).
    var duplicateSimilarityThreshold: Double {
        didSet {
            UserDefaults.standard.set(duplicateSimilarityThreshold, forKey: "duplicateSimilarityThreshold")
            invalidateDuplicateCache()
        }
    }
    
    /// The hash algorithm to use for duplicate detection
    var duplicateHashAlgorithm: HashAlgorithm {
        didSet {
            UserDefaults.standard.set(duplicateHashAlgorithm.rawValue, forKey: "duplicateHashAlgorithm")
            invalidateDuplicateCache()
        }
    }

    /// Maximum allowed time difference (in seconds) when grouping duplicates.
    var duplicateTimeWindowSeconds: Int {
        didSet {
            UserDefaults.standard.set(duplicateTimeWindowSeconds, forKey: "duplicateTimeWindowSeconds")
            invalidateDuplicateCache()
        }
    }

    /// Whether to enforce the max time difference when grouping duplicates.
    var duplicateTimeWindowEnabled: Bool {
        didSet {
            UserDefaults.standard.set(duplicateTimeWindowEnabled, forKey: "duplicateTimeWindowEnabled")
            invalidateDuplicateCache()
        }
    }
    
    // MARK: - Duplicate Detection Cache
    
    /// Cached duplicate groups from the last scan
    private(set) var cachedDuplicateGroups: [[IndexedAsset]]?
    
    /// Hash of settings used when cache was generated
    private var duplicateCacheSettingsHash: Int?
    
    /// Count of assets with hashes when cache was generated
    private var duplicateCacheAssetHashCount: Int?
    
    /// Invalidates the duplicate detection cache
    func invalidateDuplicateCache() {
        cachedDuplicateGroups = nil
        duplicateCacheSettingsHash = nil
        duplicateCacheAssetHashCount = nil
    }
    
    /// Returns whether the duplicate cache is valid
    func isDuplicateCacheValid() -> Bool {
        guard cachedDuplicateGroups != nil,
              let cachedSettingsHash = duplicateCacheSettingsHash,
              let cachedAssetCount = duplicateCacheAssetHashCount else {
            return false
        }
        
        // Check if settings have changed
        let currentSettingsHash = computeDuplicateSettingsHash()
        guard cachedSettingsHash == currentSettingsHash else {
            return false
        }
        
        // Check if asset hash count has changed (new hashes generated or photos deleted)
        let currentAssetCount = (try? database.countAssetsWithHashes(algorithm: duplicateHashAlgorithm.rawValue)) ?? 0
        guard cachedAssetCount == currentAssetCount else {
            return false
        }
        
        return true
    }
    
    /// Updates the duplicate cache with new results
    func updateDuplicateCache(groups: [[IndexedAsset]]) {
        cachedDuplicateGroups = groups
        duplicateCacheSettingsHash = computeDuplicateSettingsHash()
        duplicateCacheAssetHashCount = (try? database.countAssetsWithHashes(algorithm: duplicateHashAlgorithm.rawValue)) ?? 0
    }
    
    private func computeDuplicateSettingsHash() -> Int {
        var hasher = Hasher()
        hasher.combine(duplicateSimilarityThreshold)
        hasher.combine(duplicateHashAlgorithm.rawValue)
        hasher.combine(duplicateTimeWindowSeconds)
        hasher.combine(duplicateTimeWindowEnabled)
        return hasher.finalize()
    }
    
    /// Hash algorithm options for duplicate detection
    enum HashAlgorithm: String, CaseIterable, Sendable {
        case visionPrint = "visionPrint"
        case pHash = "pHash"
        
        var displayName: String {
            switch self {
            case .visionPrint: return "Vision Feature Print"
            case .pHash: return "Perceptual Hash (pHash)"
            }
        }
        
        var shortName: String {
            switch self {
            case .visionPrint: return "Vision"
            case .pHash: return "pHash"
            }
        }
        
        var description: String {
            switch self {
            case .visionPrint:
                return "Uses Apple's Vision framework to generate feature prints based on image content. Best for finding visually similar images even with different crops or filters."
            case .pHash:
                return "Classic perceptual hash using DCT (Discrete Cosine Transform). Faster and robust against resizing, compression, and minor edits."
            }
        }
    }
    
    // MARK: - Photo Library State
    
    var authorizationStatus: PHAuthorizationStatus = .notDetermined
    
    var hasPhotoAccess: Bool {
        authorizationStatus == .authorized || authorizationStatus == .limited
    }
    
    /// Returns the current permission issue if photo access is not available, nil otherwise
    var photoPermissionIssue: PhotoPermissionIssue? {
        switch authorizationStatus {
        case .authorized, .limited:
            return nil
        case .denied:
            return .denied
        case .restricted:
            return .restricted
        case .notDetermined:
            return .noAccess
        @unknown default:
            return .noAccess
        }
    }
    
    /// Checks if we need to show a permission alert and returns the issue if so
    /// This refreshes the authorization status before checking
    func checkPhotoPermission() -> PhotoPermissionIssue? {
        authorizationStatus = PHPhotoLibrary.authorizationStatus(for: .readWrite)
        return photoPermissionIssue
    }
    
    // MARK: - Indexing State
    
    var isIndexing = false
    var indexingProgress: (processed: Int, total: Int) = (0, 0)
    var lastIndexDate: Date? {
        didSet {
            if let lastIndexDate {
                UserDefaults.standard.set(lastIndexDate, forKey: "lastIndexDate")
            } else {
                UserDefaults.standard.removeObject(forKey: "lastIndexDate")
            }
        }
    }
    
    // MARK: - Data State

    private struct TagUsage: Codable, Sendable {
        let count: Int
        let lastUsed: Date?
    }

    var tags: [Tag] = []
    var pinnedTags: [Tag] = []
    var recentTags: [Tag] = []
    private var tagUsageById: [Int64: TagUsage] = [:]
    var statistics: LibraryStatistics = .empty
    private var isRecoveringCorruptedDatabase = false
    
    // MARK: - Selection State
    
    var selectedAssetIds: Set<Int64> = []
    var isInSelectionMode = false
    
    // MARK: - Search State
    
    var searchQuery = ""
    var selectedTagFilters: Set<Int64> = []
    var searchDateRange: ClosedRange<Date>?
    
    // MARK: - Initialization
    
    init() throws {
        let storedHasCompletedOnboarding = UserDefaults.standard.bool(forKey: "hasCompletedOnboarding")
        let storedLastIndexDate = UserDefaults.standard.object(forKey: "lastIndexDate") as? Date
        let storedSimilarityThreshold = UserDefaults.standard.object(forKey: "duplicateSimilarityThreshold") as? Double
        let storedHashAlgorithm = UserDefaults.standard.string(forKey: "duplicateHashAlgorithm")
        let storedTimeWindowSeconds = UserDefaults.standard.object(forKey: "duplicateTimeWindowSeconds") as? Int
        let storedTimeWindowEnabled = UserDefaults.standard.object(forKey: "duplicateTimeWindowEnabled") as? Bool
        
        self.hasCompletedOnboarding = storedHasCompletedOnboarding
        self.lastIndexDate = storedLastIndexDate
        self.duplicateSimilarityThreshold = storedSimilarityThreshold ?? 3
        self.duplicateHashAlgorithm = HashAlgorithm(rawValue: storedHashAlgorithm ?? "") ?? .visionPrint
        self.duplicateTimeWindowSeconds = max(1, storedTimeWindowSeconds ?? 60)
        self.duplicateTimeWindowEnabled = storedTimeWindowEnabled ?? true
        // Default threshold: 3 = "Normal" for Vision-based detection
        
        // Initialize database
        let appSupportDirectory = URL.applicationSupportDirectory
        try FileManager.default.createDirectory(
            at: appSupportDirectory,
            withIntermediateDirectories: true
        )
        let databaseURL = appSupportDirectory.appending(path: "phototagger.sqlite")
        
        let databasePath = databaseURL.path(percentEncoded: false)
        let dbQueue = try DatabaseQueue(path: databasePath)
        let appDatabase = try AppDatabase(dbQueue)
        self.database = appDatabase
        try? FileManager.default.setAttributes(
            [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication],
            ofItemAtPath: databasePath
        )
        
        // Initialize services
        self.photoLibrary = PhotoLibraryService()
        self.indexingService = IndexingService(database: appDatabase, photoLibrary: photoLibrary)
        
        // Set up callbacks
        setupCallbacks()
        
        // Load initial data
        Task {
            await loadInitialData()
        }
    }
    
    private func setupCallbacks() {
        // Photo library changes
        photoLibrary.onLibraryChange = { [weak self] in
            Task { @MainActor in
                await self?.handleLibraryChange()
            }
        }
        setupIndexingProgressCallback()
    }
    
    private func setupIndexingProgressCallback() {
        indexingService.onProgress = { [weak self] processed, total in
            self?.indexingProgress = (processed, total)
        }
    }
    
    // MARK: - Data Loading
    
    func loadInitialData() async {
        authorizationStatus = PHPhotoLibrary.authorizationStatus(for: .readWrite)
        CrashlyticsService.logState("load_initial_data")
        if hasCompletedOnboarding && hasPhotoAccess {
            photoLibrary.startObservingLibraryChanges()

            // Sync with photo library on app launch to handle changes while app was closed
            // This removes deleted photos, updates modified photos, and adds new photos
            await syncWithPhotoLibrary()
        }

        do {
            tags = try database.fetchAllTags()
            pinnedTags = try database.fetchPinnedTags()
            loadTagUsage()
            statistics = try database.fetchStatistics()
            updateCrashlyticsContext()
        } catch {
            CrashlyticsService.recordError(error, context: "load_initial_data")
            print("Error loading initial data: \(error)")
        }
    }
    
    func refreshTags() async {
        do {
            tags = try database.fetchAllTags()
            pinnedTags = try database.fetchPinnedTags()
            loadTagUsage()
        } catch {
            CrashlyticsService.recordError(error, context: "refresh_tags")
            print("Error refreshing tags: \(error)")
        }
    }

    func refreshStatistics() async {
        do {
            statistics = try database.fetchStatistics()
            updateCrashlyticsContext()
        } catch {
            CrashlyticsService.recordError(error, context: "refresh_statistics")
            print("Error refreshing statistics: \(error)")
        }
    }
    
    // MARK: - Authorization
    
    func requestPhotoAuthorization() async {
        CrashlyticsService.logAction("request_photo_authorization")
        authorizationStatus = await photoLibrary.requestAuthorization()
        AnalyticsService.trackPhotoAuthorizationStatus(String(describing: authorizationStatus))
        CrashlyticsService.setCustomValue(String(describing: authorizationStatus), forKey: "photo_access")
    }
    
    // MARK: - Indexing
    
    func startIndexing() async {
        guard hasPhotoAccess, !isIndexing else { return }

        isIndexing = true
        CrashlyticsService.logState("indexing_started")

        do {
            if let lastDate = lastIndexDate {
                try await indexingService.performIncrementalIndex(since: lastDate)
            } else {
                try await indexingService.performFullIndex()
            }

            lastIndexDate = Date()
            await refreshStatistics()
            CrashlyticsService.logState("indexing_completed")
        } catch {
            if await recoverFromDatabaseCorruptionIfNeeded(error, context: "startIndexing") {
                isIndexing = false
                return
            }
            CrashlyticsService.recordError(error, context: "indexing")
            print("Indexing error: \(error)")
        }

        isIndexing = false
    }
    
    func syncDeletions() async {
        do {
            let deleted = try await indexingService.syncDeletions()
            if deleted > 0 {
                CrashlyticsService.logState("sync_deleted_\(deleted)_assets")
                await refreshStatistics()
            }
        } catch {
            if await recoverFromDatabaseCorruptionIfNeeded(error, context: "syncDeletions") {
                return
            }
            CrashlyticsService.recordError(error, context: "sync_deletions")
            print("Sync deletions error: \(error)")
        }
    }
    
    /// Syncs photos that have been modified since they were indexed
    /// Updates metadata like modification date, dimensions (after edit), etc.
    private func syncModifiedPhotos() async throws {
        try await indexingService.syncModifiedPhotos()
    }
    
    /// Full sync with photo library - call on app launch to handle changes while app was closed
    /// This removes deleted photos, updates modified photos, and adds new photos
    func syncWithPhotoLibrary() async {
        guard hasPhotoAccess else { return }
        CrashlyticsService.logState("library_sync_started")

        do {
            // 1. Remove assets that no longer exist in the photo library
            let deleted = try await indexingService.syncDeletions()
            if deleted > 0 {
                print("[AppState] Removed \(deleted) deleted photos from index")
            }

            // 2. Update any photos that were modified since last indexed
            let updated = try await indexingService.syncModifiedPhotos()
            if updated > 0 {
                print("[AppState] Updated \(updated) modified photos in index")
            }

            // 3. Add any new photos (always full index to catch photos that became
            // accessible after an authorization upgrade from limited to full)
            try await indexingService.performFullIndex()

            lastIndexDate = Date()
            await refreshStatistics()
            CrashlyticsService.logState("library_sync_completed")
        } catch {
            if await recoverFromDatabaseCorruptionIfNeeded(error, context: "syncWithPhotoLibrary") {
                return
            }
            CrashlyticsService.recordError(error, context: "library_sync")
            print("Error syncing with photo library: \(error)")
        }
    }
    
    /// Save a description for an asset to the local database
    func saveDescription(_ description: String?, for asset: IndexedAsset) async throws {
        // Normalize empty strings to nil
        let normalized = description?.trimmingCharacters(in: .whitespacesAndNewlines)
        let finalDescription = (normalized?.isEmpty ?? true) ? nil : normalized

        // Save to database
        var mutableAsset = asset
        mutableAsset.description = finalDescription
        try database.saveAsset(&mutableAsset)
        AnalyticsService.trackDescriptionSaved()
        CrashlyticsService.logAction("save_description")

        print("[AppState] Saved description '\(finalDescription ?? "nil")' to database for asset \(asset.localIdentifier)")
    }
    
    private func handleLibraryChange() async {
        CrashlyticsService.logState("library_change_detected")
        // Sync deletions first, then perform incremental index
        do {
            // Remove assets that no longer exist in the photo library
            let deleted = try await indexingService.syncDeletions()
            if deleted > 0 {
                print("[AppState] Synced \(deleted) deleted photos")
            }

            // Update any modified photos
            try await syncModifiedPhotos()

            // Then add any new photos
            if let lastDate = lastIndexDate {
                try await indexingService.performIncrementalIndex(since: lastDate)
                lastIndexDate = Date()
            }

            await refreshStatistics()
        } catch {
            if await recoverFromDatabaseCorruptionIfNeeded(error, context: "handleLibraryChange") {
                return
            }
            CrashlyticsService.recordError(error, context: "handle_library_change")
            print("Error handling library change: \(error)")
        }
    }
    
    // MARK: - Tag Operations
    
    enum TagValidationError: Error {
        case emptyName
    }
    
    @discardableResult
    func createTag(name: String, groupName: String? = nil, colorHex: String = "#007AFF", isPinned: Bool = false) async throws -> Tag {
        let sanitizedName = sanitizedTagName(name)
        guard !sanitizedName.isEmpty else {
            throw TagValidationError.emptyName
        }

        var tag = Tag(name: sanitizedName, groupName: groupName, colorHex: colorHex, isPinned: isPinned)
        try database.saveTag(&tag)
        await refreshTags()
        AnalyticsService.trackTagCreated()
        CrashlyticsService.logAction("tag_created", parameters: ["name": sanitizedName])
        return tag
    }
    
    func updateTag(_ tag: Tag) async throws {
        var mutableTag = tag
        mutableTag.name = sanitizedTagName(tag.name)
        guard !mutableTag.name.isEmpty else {
            throw TagValidationError.emptyName
        }
        try database.saveTag(&mutableTag)
        await refreshTags()
    }

    private func sanitizedTagName(_ name: String) -> String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }
    
    func deleteTag(_ tag: Tag) async throws {
        try database.deleteTag(tag)
        await refreshTags()
        AnalyticsService.trackTagDeleted()
        CrashlyticsService.logAction("tag_deleted", parameters: ["name": tag.name])
    }

    func assignTagsToSelectedAssets(_ tagIds: [Int64]) async throws {
        let assetIds = Array(selectedAssetIds)
        try database.assignTags(tagIds, toAssets: assetIds)
        recordTagUsage(for: tagIds)
        await refreshStatistics()
        AnalyticsService.trackTagsAssigned(tagCount: tagIds.count, assetCount: assetIds.count)
        CrashlyticsService.logAction("tags_assigned", parameters: [
            "tag_count": "\(tagIds.count)",
            "asset_count": "\(assetIds.count)"
        ])
    }
    
    func removeTagFromAsset(_ tagId: Int64, assetId: Int64) async throws {
        try database.removeTag(tagId, fromAsset: assetId)
        await refreshStatistics()
    }

    func addSkippedAsset(for assetId: Int64) async {
        do {
            try database.addSkippedAsset(for: assetId)
            CrashlyticsService.logAction("asset_skipped")
        } catch {
            CrashlyticsService.recordError(error, context: "add_skipped_asset")
            print("Error adding skipped asset: \(error)")
        }
    }

    func fetchSkippedPhotosCount() -> Int {
        do {
            return try database.fetchSkippedAssetCount()
        } catch {
            CrashlyticsService.recordError(error, context: "fetch_skipped_count")
            print("Error fetching skipped asset count: \(error)")
            return 0
        }
    }

    func resetAllSkippedPhotos() async {
        do {
            try database.clearAllSkippedAssets()
            await refreshStatistics()
            CrashlyticsService.logAction("reset_skipped_photos")
        } catch {
            CrashlyticsService.recordError(error, context: "reset_skipped_photos")
            print("Error clearing skipped assets: \(error)")
        }
    }

    func recordRecentTag(_ tag: Tag) {
        recordTagUsage(tag)
    }

    func recordTagUsage(_ tag: Tag) {
        guard let tagId = tag.id else { return }
        let now = Date()
        updateUsageCache(tagId: tagId, date: now)
        do {
            try database.recordTagUsage(tagId: tagId, date: now)
        } catch {
            print("Error recording tag usage: \(error)")
        }

        recentTags.removeAll { $0.id == tagId }
        recentTags.insert(tag, at: 0)
        if recentTags.count > 10 {
            recentTags = Array(recentTags.prefix(10))
        }
    }

    func recordTagUsage(for tagIds: [Int64]) {
        let now = Date()
        for tagId in tagIds {
            updateUsageCache(tagId: tagId, date: now)
        }
        do {
            try database.recordTagUsage(tagIds: tagIds, date: now)
        } catch {
            print("Error recording tag usage: \(error)")
        }
    }

    var topTags: [Tag] {
        let tagIdSet = Set(tags.compactMap { $0.id })
        let scoredTags = tags.compactMap { tag -> (Tag, Int, Date?)? in
            guard let tagId = tag.id, tagIdSet.contains(tagId) else { return nil }
            let usage = tagUsageById[tagId]
            return (tag, usage?.count ?? 0, usage?.lastUsed)
        }

        let sorted = scoredTags.sorted { lhs, rhs in
            if lhs.0.isPinned != rhs.0.isPinned {
                return lhs.0.isPinned && !rhs.0.isPinned
            }
            if lhs.1 != rhs.1 {
                return lhs.1 > rhs.1
            }
            let lhsDate = lhs.2 ?? .distantPast
            let rhsDate = rhs.2 ?? .distantPast
            if lhsDate != rhsDate {
                return lhsDate > rhsDate
            }
            return lhs.0.name.localizedStandardCompare(rhs.0.name) == .orderedAscending
        }

        return sorted.map { $0.0 }
    }
    
    // MARK: - Selection
    
    func toggleSelection(for assetId: Int64) {
        if selectedAssetIds.contains(assetId) {
            selectedAssetIds.remove(assetId)
        } else {
            selectedAssetIds.insert(assetId)
        }
    }
    
    func selectAll(_ assetIds: [Int64]) {
        selectedAssetIds = Set(assetIds)
    }
    
    func clearSelection() {
        selectedAssetIds.removeAll()
        isInSelectionMode = false
    }
    
    func enterSelectionMode() {
        isInSelectionMode = true
    }
    
    func exitSelectionMode() {
        isInSelectionMode = false
        selectedAssetIds.removeAll()
    }
    
    // MARK: - Search
    
    func searchAssets() async throws -> [IndexedAsset] {
        try database.searchAssets(
            tagIds: Array(selectedTagFilters),
            dateRange: searchDateRange
        )
    }

    func clearSearch() {
        searchQuery = ""
        selectedTagFilters.removeAll()
        searchDateRange = nil
    }
    
    func recoverDatabaseIfNeeded(for error: Error, context: String) async -> Bool {
        await recoverFromDatabaseCorruptionIfNeeded(error, context: context)
    }

    /// Push the latest app state snapshot to Crashlytics custom keys.
    func updateCrashlyticsContext() {
        CrashlyticsService.updateAppContext(
            totalAssets: statistics.totalAssets,
            tagCount: tags.count,
            photoAccess: String(describing: authorizationStatus),
            onboardingComplete: hasCompletedOnboarding,
            hashAlgorithm: duplicateHashAlgorithm.rawValue
        )
    }
}

// MARK: - Tag Usage

private extension AppState {
    func recoverFromDatabaseCorruptionIfNeeded(_ error: Error, context: String) async -> Bool {
        guard isDatabaseCorruption(error) else { return false }
        guard !isRecoveringCorruptedDatabase else { return true }

        isRecoveringCorruptedDatabase = true
        defer { isRecoveringCorruptedDatabase = false }

        CrashlyticsService.logState("database_corruption_detected")
        CrashlyticsService.recordError(error, context: "database_corruption_\(context)")
        print("[AppState] Corrupted database detected during \(context). Rebuilding local index...")

        do {
            try database.rebuildAfterCorruption()
            invalidateDuplicateCache()
            selectedAssetIds.removeAll()
            lastIndexDate = nil
            tags = []
            pinnedTags = []
            recentTags = []

            if hasPhotoAccess {
                try await indexingService.performFullIndex()
                lastIndexDate = Date()
            }

            await refreshTags()
            await refreshStatistics()
            CrashlyticsService.logState("database_recovery_completed")
            print("[AppState] Database recovery completed successfully.")
            return true
        } catch {
            CrashlyticsService.recordError(error, context: "database_recovery_failed")
            print("[AppState] Database recovery failed: \(error)")
            return false
        }
    }
    
    func isDatabaseCorruption(_ error: Error) -> Bool {
        guard let dbError = error as? DatabaseError else {
            return false
        }
        
        return dbError.resultCode == .SQLITE_CORRUPT ||
               dbError.resultCode == .SQLITE_NOTADB ||
               dbError.extendedResultCode == .SQLITE_CORRUPT ||
               dbError.extendedResultCode == .SQLITE_CORRUPT_VTAB ||
               dbError.extendedResultCode == .SQLITE_CORRUPT_INDEX ||
               dbError.extendedResultCode == .SQLITE_CORRUPT_SEQUENCE ||
               dbError.extendedResultCode == .SQLITE_NOTADB
    }
    
    func loadTagUsage() {
        do {
            let records = try database.fetchTagUsageByTagId()
            let tagIds = Set(tags.compactMap(\.id))
            let filtered = records.filter { tagIds.contains($0.key) }
            tagUsageById = filtered.mapValues { record in
                TagUsage(count: record.usageCount, lastUsed: record.lastUsed)
            }
        } catch {
            CrashlyticsService.recordError(error, context: "load_tag_usage")
            print("Error loading tag usage: \(error)")
        }
    }

    func updateUsageCache(tagId: Int64, date: Date) {
        let previousUsage = tagUsageById[tagId] ?? TagUsage(count: 0, lastUsed: nil)
        tagUsageById[tagId] = TagUsage(count: previousUsage.count + 1, lastUsed: date)
    }
}

// MARK: - Environment Key

private struct AppStateKey: EnvironmentKey {
    static let defaultValue: AppState? = nil
}

extension EnvironmentValues {
    var appState: AppState? {
        get { self[AppStateKey.self] }
        set { self[AppStateKey.self] = newValue }
    }
}
