//
//  DuplicateFullScreenView.swift
//  Phototagger
//
//  Created by dsawyer on 2/16/26.
//

import SwiftUI

struct DuplicateFullScreenView: View {
    let group: [IndexedAsset]
    let initialIndex: Int
    let photoLibrary: PhotoLibraryService
    @Binding var checkedAssetIds: Set<Int64>
    let onDismiss: () -> Void

    @State private var currentIndex: Int

    init(group: [IndexedAsset], initialIndex: Int, photoLibrary: PhotoLibraryService, checkedAssetIds: Binding<Set<Int64>>, onDismiss: @escaping () -> Void) {
        self.group = group
        self.initialIndex = initialIndex
        self.photoLibrary = photoLibrary
        self._checkedAssetIds = checkedAssetIds
        self.onDismiss = onDismiss
        self._currentIndex = State(initialValue: initialIndex)
    }

    private var currentAsset: IndexedAsset? {
        guard currentIndex >= 0 && currentIndex < group.count else { return nil }
        return group[currentIndex]
    }

    private var isCurrentChecked: Bool {
        guard let asset = currentAsset, let id = asset.id else { return false }
        return checkedAssetIds.contains(id)
    }

    var body: some View {
        NavigationStack {
            TabView(selection: $currentIndex) {
                ForEach(Array(group.enumerated()), id: \.element.id) { index, asset in
                    DuplicateFullScreenPage(
                        asset: asset,
                        photoLibrary: photoLibrary
                    )
                    .tag(index)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .background(Color.black)
            .ignoresSafeArea()
            .navigationTitle("\(currentIndex + 1) of \(group.count)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbarBackground(Color.black.opacity(0.8), for: .navigationBar)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(action: onDismiss) {
                        Image(systemName: "xmark")
                            .font(.headline)
                    }
                }

                ToolbarItem(placement: .topBarTrailing) {
                    Button(action: toggleCurrentCheck) {
                        HStack(spacing: 6) {
                            Image(systemName: isCurrentChecked ? "checkmark.circle.fill" : "circle")
                            Text(isCurrentChecked ? "Selected" : "Select")
                        }
                    }
                    .tint(isCurrentChecked ? .blue : .white)
                }
            }
        }
    }

    private func toggleCurrentCheck() {
        guard let asset = currentAsset, let id = asset.id else { return }
        if checkedAssetIds.contains(id) {
            checkedAssetIds.remove(id)
        } else {
            checkedAssetIds.insert(id)
        }
    }
}

private struct DuplicateFullScreenPage: View {
    let asset: IndexedAsset
    let photoLibrary: PhotoLibraryService

    @State private var fullImage: UIImage?

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                Color.black

                if let fullImage {
                    Image(uiImage: fullImage)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(maxWidth: geometry.size.width, maxHeight: geometry.size.height)
                } else {
                    ProgressView()
                        .tint(.white)
                }
            }
        }
        .task {
            await loadFullImage()
        }
    }

    private func loadFullImage() async {
        guard let phAsset = photoLibrary.fetchAsset(identifier: asset.localIdentifier) else {
            return
        }
        fullImage = await photoLibrary.requestFullSizeImage(for: phAsset)
    }
}
