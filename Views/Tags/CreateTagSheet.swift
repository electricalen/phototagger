//
//  CreateTagSheet.swift
//  Phototagger
//
//  Created by dsawyer on 2/16/26.
//

import SwiftUI

// MARK: - Create Tag Sheet

struct CreateTagSheet: View {
    @Bindable var appState: AppState
    var onTagCreated: ((Tag) -> Void)?
    @Environment(\.dismiss) private var dismiss
    
    @State private var name = ""
    @State private var groupName = ""
    @State private var selectedColor = "#007AFF"
    @State private var isPinned = false
    @State private var didStripWhitespace = false
    
    private let colors = [
        "#007AFF", "#34C759", "#FF9500", "#FF2D55",
        "#AF52DE", "#5856D6", "#FF3B30", "#00C7BE"
    ]
    
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Tag name", text: $name)
                        .onChange(of: name) { _, newValue in
                            let sanitized = sanitizedTagName(newValue)
                            if sanitized != newValue {
                                name = sanitized
                                didStripWhitespace = true
                            }
                        }
                    TextField("Group (optional)", text: $groupName)
                    
                    if didStripWhitespace {
                        Text("Tags cannot include spaces. We'll remove them as you type.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                
                Section("Color") {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 4), spacing: 16) {
                        ForEach(colors, id: \.self) { color in
                            Circle()
                                .fill(Color(hex: color))
                                .frame(width: 44, height: 44)
                                .overlay {
                                    if selectedColor == color {
                                        Image(systemName: "checkmark")
                                            .foregroundStyle(.white)
                                            .fontWeight(.bold)
                                    }
                                }
                                .onTapGesture {
                                    selectedColor = color
                                }
                        }
                    }
                    .padding(.vertical, 8)
                }
                
                Section {
                    Toggle("Pin to favorites", isOn: $isPinned)
                }
            }
            .navigationTitle("New Tag")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                
                ToolbarItem(placement: .confirmationAction) {
                    Button("Create") {
                        createTag()
                    }
                    .disabled(sanitizedTagName(name).isEmpty)
                }
            }
        }
    }
    
    private func createTag() {
        Task {
            let group = groupName.trimmingCharacters(in: .whitespaces)
            if let newTag = try? await appState.createTag(
                name: sanitizedTagName(name),
                groupName: group.isEmpty ? nil : group,
                colorHex: selectedColor,
                isPinned: isPinned
            ) {
                onTagCreated?(newTag)
            }
            dismiss()
        }
    }

    private func sanitizedTagName(_ name: String) -> String {
        name.filter { !$0.isWhitespace }
    }
}
