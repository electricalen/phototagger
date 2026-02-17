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

    // MARK: - Undo Support

    enum UndoAction {
        case tagApplied(asset: IndexedAsset, tagId: Int64)
        case outtakeAdded(asset: IndexedAsset)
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
        } catch {
            print("Error loading inbox queue: \(error)")
        }
    }

    func applyTag(_ tag: Tag) async {
        guard let asset = currentAsset, let assetId = asset.id, let tagId = tag.id else { return }

        do {
            try appState.database.assignTag(tagId, toAsset: assetId)
            appState.recordRecentTag(tag)
            undoStack.append(.tagApplied(asset: asset, tagId: tagId))
            await appState.refreshStatistics()
            advance()
        } catch {
            print("Error assigning tag in sprint: \(error)")
        }
    }

    func dismissCurrentAsset() async {
        guard let asset = currentAsset, let assetId = asset.id else { return }
        await appState.addOuttake(for: assetId)
        undoStack.append(.outtakeAdded(asset: asset))
        await appState.refreshStatistics()
        advance()
    }

    func restart() async {
        await loadQueue()
        undoStack.removeAll()
    }

    func undo() async {
        guard let action = undoStack.popLast() else { return }

        do {
            switch action {
            case .tagApplied(let asset, let tagId):
                guard let assetId = asset.id else { return }
                try appState.database.removeTag(tagId, fromAsset: assetId)
                // Re-insert the asset back into the queue at current position
                queue.insert(asset, at: currentIndex)
                categorizedCount -= 1

            case .outtakeAdded(let asset):
                guard let assetId = asset.id else { return }
                try appState.database.removeOuttake(for: assetId)
                // Re-insert the asset back into the queue at current position
                queue.insert(asset, at: currentIndex)
                categorizedCount -= 1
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
    }

    func goToNext() {
        guard canGoForward else { return }
        currentIndex += 1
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
