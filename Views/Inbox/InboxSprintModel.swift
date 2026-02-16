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
    var totalCount = 0
    var isLoading = false

    init(appState: AppState) {
        self.appState = appState
    }

    var currentAsset: IndexedAsset? {
        guard currentIndex < queue.count else { return nil }
        return queue[currentIndex]
    }

    var remainingCount: Int {
        max(queue.count - currentIndex, 0)
    }

    var processedCount: Int {
        max(totalCount - remainingCount, 0)
    }

    var quickTags: [Tag] {
        var ordered: [Tag] = []
        var seen = Set<Int64>()

        func appendIfNeeded(_ tag: Tag) {
            guard let tagId = tag.id, !seen.contains(tagId) else { return }
            ordered.append(tag)
            seen.insert(tagId)
        }

        for tag in appState.recentTags {
            appendIfNeeded(tag)
        }

        for tag in appState.pinnedTags {
            appendIfNeeded(tag)
        }

        for tag in appState.tags {
            appendIfNeeded(tag)
        }

        return Array(ordered.prefix(8))
    }

    func loadQueue() async {
        isLoading = true
        defer { isLoading = false }

        do {
            queue = try appState.database.fetchInboxAssets()
            totalCount = queue.count
            currentIndex = 0
        } catch {
            print("Error loading inbox queue: \(error)")
        }
    }

    func applyTag(_ tag: Tag) async {
        guard let assetId = currentAsset?.id, let tagId = tag.id else { return }

        do {
            try appState.database.assignTag(tagId, toAsset: assetId)
            appState.recordRecentTag(tag)
            await appState.refreshStatistics()
            advance()
        } catch {
            print("Error assigning tag in sprint: \(error)")
        }
    }

    func dismissCurrentAsset() async {
        guard let assetId = currentAsset?.id else { return }
        await appState.addOuttake(for: assetId)
        await appState.refreshStatistics()
        advance()
    }

    func restart() async {
        await loadQueue()
    }

    private func advance() {
        currentIndex = min(currentIndex + 1, queue.count)
    }
}
