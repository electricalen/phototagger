//
//  InboxSprintModel.swift
//  Phototagger
//
//  Created by dsawyer on 2/16/26.
//

import Foundation

@MainActor
@Observable
final class InboxSprintModel {
    let appState: AppState

    var queue: [IndexedAsset] = []
    var currentIndex = 0
    var initialCount = 0
    var categorizedCount = 0
    var isLoading = false
    var selectedTags: Set<Int64> = []
    var currentDescription: String = ""

    // MARK: - Undo Support

    enum UndoAction {
        case tagsApplied(asset: IndexedAsset, tagIds: Set<Int64>)
        case skipped(asset: IndexedAsset)
    }

    private(set) var undoStack: [UndoAction] = []

    var canUndo: Bool {
        !undoStack.isEmpty
    }

    init(appState: AppState) {
        self.appState = appState
    }

    var currentAsset: IndexedAsset? {
        guard currentIndex < queue.count else { return nil }
        return queue[currentIndex]
    }
    
    /// Updates currentDescription when the current asset changes
    func updateDescriptionForCurrentAsset() {
        currentDescription = currentAsset?.description ?? ""
    }

    /// How many photos still need to be categorized
    var remainingToCategorize: Int {
        queue.count
    }

    /// Current browsing position (1-indexed for display)
    var currentPosition: Int {
        guard !queue.isEmpty else { return 0 }
        return currentIndex + 1
    }

    var quickTags: [Tag] {
        Array(appState.topTags.prefix(12))
    }

    func loadQueue() async {
        isLoading = true
        defer { isLoading = false }

        do {
            queue = try appState.database.fetchInboxAssets()
            initialCount = queue.count
            categorizedCount = 0
            currentIndex = 0
            updateDescriptionForCurrentAsset()
        } catch {
            print("Error loading inbox queue: \(error)")
        }
    }

    func toggleTagSelection(_ tag: Tag) {
        guard let tagId = tag.id else { return }
        if selectedTags.contains(tagId) {
            selectedTags.remove(tagId)
        } else {
            selectedTags.insert(tagId)
        }
    }

    func isTagSelected(_ tag: Tag) -> Bool {
        guard let tagId = tag.id else { return false }
        return selectedTags.contains(tagId)
    }

    func applySelectedTags() async {
        guard let asset = currentAsset, let assetId = asset.id else { return }
        guard !selectedTags.isEmpty else { return }

        do {
            // Save description if changed
            await saveDescriptionIfNeeded()
            
            for tagId in selectedTags {
                try appState.database.assignTag(tagId, toAsset: assetId)
                if let tag = quickTags.first(where: { $0.id == tagId }) {
                    appState.recordRecentTag(tag)
                }
            }
            undoStack.append(.tagsApplied(asset: asset, tagIds: selectedTags))
            selectedTags.removeAll()
            await appState.refreshStatistics()
            advance()
            updateDescriptionForCurrentAsset()
        } catch {
            print("Error applying tags in sprint: \(error)")
        }
    }

    func skipCurrentAsset() async {
        guard let asset = currentAsset, let assetId = asset.id else { return }
        
        // Save description if changed before skipping
        await saveDescriptionIfNeeded()
        
        await appState.addSkippedAsset(for: assetId)
        undoStack.append(.skipped(asset: asset))
        selectedTags.removeAll()
        await appState.refreshStatistics()
        advance()
        updateDescriptionForCurrentAsset()
    }
    
    /// Saves the current description immediately
    func saveCurrentDescription() async {
        await saveDescriptionIfNeeded()
    }
    
    /// Saves description to the database
    private func saveDescriptionIfNeeded() async {
        guard let asset = currentAsset else { return }
        
        // Fetch fresh asset from database to get latest state
        guard let freshAsset = try? appState.database.fetchAsset(byLocalIdentifier: asset.localIdentifier) else {
            print("Error saving description: asset not found in database")
            return
        }
        
        let trimmed = currentDescription.trimmingCharacters(in: .whitespacesAndNewlines)
        let newDescription = trimmed.isEmpty ? nil : trimmed
        
        // Only save if description actually changed
        if newDescription != freshAsset.description {
            do {
                try await appState.saveDescription(newDescription, for: freshAsset)
            } catch {
                print("Error saving description in sprint: \(error)")
            }
        }
    }

    func restart() async {
        await loadQueue()
        undoStack.removeAll()
    }

    func undo() async {
        guard let action = undoStack.popLast() else { return }

        do {
            switch action {
            case .tagsApplied(let asset, let tagIds):
                guard let assetId = asset.id else { return }
                for tagId in tagIds {
                    try appState.database.removeTag(tagId, fromAsset: assetId)
                }
                // Re-insert the asset back into the queue at current position
                queue.insert(asset, at: currentIndex)
                categorizedCount -= 1
                // Restore the selected tags so user can see what was applied
                selectedTags = tagIds

            case .skipped(let asset):
                guard let assetId = asset.id else { return }
                try appState.database.removeSkippedAsset(for: assetId)
                // Re-insert the asset back into the queue at current position
                queue.insert(asset, at: currentIndex)
                categorizedCount -= 1
                // Clear selection for skipped items
                selectedTags.removeAll()
            }
            await appState.refreshStatistics()
        } catch {
            print("Error undoing action: \(error)")
        }
    }

    var canGoBack: Bool {
        currentIndex > 0
    }

    var canGoForward: Bool {
        currentIndex < queue.count - 1
    }

    func goToPrevious() {
        guard canGoBack else { return }
        currentIndex -= 1
        updateDescriptionForCurrentAsset()
    }

    func goToNext() {
        guard canGoForward else { return }
        currentIndex += 1
        updateDescriptionForCurrentAsset()
    }

    private func advance() {
        // Remove the current item from the queue since it's been processed
        guard currentIndex < queue.count else { return }
        queue.remove(at: currentIndex)
        categorizedCount += 1
        // currentIndex now points to the next item (or past the end if empty)
        if currentIndex >= queue.count && currentIndex > 0 {
            currentIndex = queue.count - 1
        }
    }
}
