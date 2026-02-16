//
//  AppState.swift
//  Phototagger
//
//  Created by dsawyer on 2/16/26.
//

import Foundation
import SwiftUI
import Photos
import GRDB

/// The main application state using @Observable for modern SwiftUI integration
@MainActor
@Observable
final class AppState {
    
    // MARK: - Services
    
    let database: AppDatabase
    let photoLibrary: PhotoLibraryService
    let indexingService: IndexingService
    
    // MARK: - App State
    
    /// Whether the user has completed onboarding
    var hasCompletedOnboarding: Bool {
        didSet {
            UserDefaults.standard.set(hasCompletedOnboarding, forKey: "hasCompletedOnboarding")
        }
    }
    
    /// The access mode selected during onboarding
    var accessMode: AccessMode {
        didSet {
            UserDefaults.standard.set(accessMode.rawValue, forKey: "accessMode")
        }
    }
    
    enum AccessMode: String, Sendable {
        case full = "full"
        case selective = "selective"
    }
    
    // MARK: - Photo Library State
    
    var authorizationStatus: PHAuthorizationStatus = .notDetermined
    
    var hasPhotoAccess: Bool {
        authorizationStatus == .authorized || authorizationStatus == .limited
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
    
    var tags: [Tag] = []
    var pinnedTags: [Tag] = []
    var recentTags: [Tag] = []
    var statistics: (totalAssets: Int, taggedAssets: Int, untaggedAssets: Int, totalTags: Int) = (0, 0, 0, 0)
    
    // MARK: - Selection State
    
    var selectedAssetIds: Set<Int64> = []
    var isInSelectionMode = false
    
    // MARK: - Search State
    
    var searchQuery = ""
    var selectedTagFilters: Set<Int64> = []
    var selectedTypeFilters: Set<AssetType> = []
    var searchDateRange: ClosedRange<Date>?
    
    // MARK: - Initialization
    
    init() throws {
        let storedHasCompletedOnboarding = UserDefaults.standard.bool(forKey: "hasCompletedOnboarding")
        let storedAccessMode = UserDefaults.standard.string(forKey: "accessMode") ?? "full"
        let storedLastIndexDate = UserDefaults.standard.object(forKey: "lastIndexDate") as? Date
        
        self.hasCompletedOnboarding = storedHasCompletedOnboarding
        self.accessMode = AccessMode(rawValue: storedAccessMode) ?? .full
        self.lastIndexDate = storedLastIndexDate
        
        // Initialize database
        let databaseURL = try FileManager.default
            .url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
            .appendingPathComponent("phototagger.sqlite")
        
        let dbQueue = try DatabaseQueue(path: databaseURL.path)
        self.database = try AppDatabase(dbQueue)
        
        // Initialize services
        self.photoLibrary = PhotoLibraryService()
        self.indexingService = IndexingService(database: database, photoLibrary: photoLibrary)
        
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
        
        // Indexing progress
        indexingService.onProgress = { [weak self] processed, total in
            self?.indexingProgress = (processed, total)
        }
    }
    
    // MARK: - Data Loading
    
    func loadInitialData() async {
        authorizationStatus = PHPhotoLibrary.authorizationStatus(for: .readWrite)
        
        do {
            tags = try database.fetchAllTags()
            pinnedTags = try database.fetchPinnedTags()
            statistics = try database.fetchStatistics()
        } catch {
            print("Error loading initial data: \(error)")
        }
    }
    
    func refreshTags() async {
        do {
            tags = try database.fetchAllTags()
            pinnedTags = try database.fetchPinnedTags()
        } catch {
            print("Error refreshing tags: \(error)")
        }
    }
    
    func refreshStatistics() async {
        do {
            statistics = try database.fetchStatistics()
        } catch {
            print("Error refreshing statistics: \(error)")
        }
    }
    
    // MARK: - Authorization
    
    func requestPhotoAuthorization() async {
        authorizationStatus = await photoLibrary.requestAuthorization()
    }
    
    // MARK: - Indexing
    
    func startIndexing() async {
        guard hasPhotoAccess, !isIndexing else { return }
        
        isIndexing = true
        
        do {
            if let lastDate = lastIndexDate {
                try await indexingService.performIncrementalIndex(since: lastDate)
            } else {
                try await indexingService.performFullIndex()
            }
            
            lastIndexDate = Date()
            await refreshStatistics()
        } catch {
            print("Indexing error: \(error)")
        }
        
        isIndexing = false
    }
    
    func syncDeletions() async {
        do {
            let deleted = try await indexingService.syncDeletions()
            if deleted > 0 {
                await refreshStatistics()
            }
        } catch {
            print("Sync deletions error: \(error)")
        }
    }
    
    private func handleLibraryChange() async {
        // Perform incremental index on library changes
        if let lastDate = lastIndexDate {
            do {
                try await indexingService.performIncrementalIndex(since: lastDate)
                lastIndexDate = Date()
                await refreshStatistics()
            } catch {
                print("Error handling library change: \(error)")
            }
        }
    }
    
    // MARK: - Tag Operations
    
    @discardableResult
    func createTag(name: String, groupName: String? = nil, colorHex: String = "#007AFF", isPinned: Bool = false) async throws -> Tag {
        var tag = Tag(name: name, groupName: groupName, colorHex: colorHex, isPinned: isPinned)
        try database.saveTag(&tag)
        await refreshTags()
        return tag
    }
    
    func updateTag(_ tag: Tag) async throws {
        var mutableTag = tag
        try database.saveTag(&mutableTag)
        await refreshTags()
    }
    
    func deleteTag(_ tag: Tag) async throws {
        try database.deleteTag(tag)
        await refreshTags()
    }
    
    func assignTagsToSelectedAssets(_ tagIds: [Int64]) async throws {
        let assetIds = Array(selectedAssetIds)
        try database.assignTags(tagIds, toAssets: assetIds)
        await refreshStatistics()
    }
    
    func removeTagFromAsset(_ tagId: Int64, assetId: Int64) async throws {
        try database.removeTag(tagId, fromAsset: assetId)
        await refreshStatistics()
    }

    func addOuttake(for assetId: Int64) async {
        do {
            try database.addOuttake(for: assetId)
        } catch {
            print("Error adding outtake: \(error)")
        }
    }

    func recordRecentTag(_ tag: Tag) {
        guard let tagId = tag.id else { return }
        recentTags.removeAll { $0.id == tagId }
        recentTags.insert(tag, at: 0)
        if recentTags.count > 10 {
            recentTags = Array(recentTags.prefix(10))
        }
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
            assetTypes: Array(selectedTypeFilters),
            dateRange: searchDateRange
        )
    }
    
    func clearSearch() {
        searchQuery = ""
        selectedTagFilters.removeAll()
        selectedTypeFilters.removeAll()
        searchDateRange = nil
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
