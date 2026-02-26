//
//  SettingsView.swift
//  Phototagger
//
//  Created by dsawyer on 2/17/26.
//

import SwiftUI

/// The main settings view
struct SettingsView: View {
    @Bindable var appState: AppState
    @State private var showingAbout = false
    @State private var showingResetSkippedConfirmation = false
    @State private var skippedPhotosCount = 0
    
    var body: some View {
        NavigationStack {
            List {
                // MARK: - Detection Settings
                Section {
                    NavigationLink {
                        DuplicateDetectionSettingsView(appState: appState)
                    } label: {
                        Label {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Duplicate Detection")
                                Text(sensitivityLabel)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        } icon: {
                            Image(systemName: "doc.on.doc")
                        }
                    }
                } header: {
                    Text("Detection")
                } footer: {
                    Text("Configure how sensitive duplicate detection is when scanning your library.")
                }
                
                // MARK: - Data Management Section
                Section {
                    Button {
                        showingResetSkippedConfirmation = true
                    } label: {
                        Label {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Reset Skipped Photos")
                                if skippedPhotosCount > 0 {
                                    Text("\(skippedPhotosCount) photo\(skippedPhotosCount == 1 ? "" : "s") currently skipped")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                } else {
                                    Text("No photos currently skipped")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        } icon: {
                            Image(systemName: "arrow.counterclockwise")
                        }
                    }
                    .disabled(skippedPhotosCount == 0)
                } header: {
                    Text("Data Management")
                } footer: {
                    Text("Skipped photos are hidden from the Inbox. Resetting will make them appear again.")
                }
                
                // MARK: - About Section
                Section {
                    NavigationLink {
                        AboutView()
                    } label: {
                        Label("About Phototagger", systemImage: "info.circle")
                    }
                }
            }
            .navigationTitle("Settings")
            .trackScreen("SettingsView")
            .onAppear {
                skippedPhotosCount = appState.fetchSkippedPhotosCount()
            }
            .confirmationDialog(
                "Reset Skipped Photos",
                isPresented: $showingResetSkippedConfirmation,
                titleVisibility: .visible
            ) {
                Button("Reset \(skippedPhotosCount) Photo\(skippedPhotosCount == 1 ? "" : "s")", role: .destructive) {
                    AnalyticsService.trackSkippedPhotosReset(count: skippedPhotosCount)
                    Task {
                        await appState.resetAllSkippedPhotos()
                        skippedPhotosCount = 0
                    }
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("This will move all skipped photos back to your Inbox. This action cannot be undone.")
            }
        }
    }
    
    private var sensitivityLabel: String {
        let level: String
        switch Int(appState.duplicateSimilarityThreshold) {
        case 0...2:
            level = "Strict"
        case 3...5:
            level = "Normal"
        case 6...8:
            level = "Relaxed"
        default:
            level = "Very relaxed"
        }
        return "\(appState.duplicateHashAlgorithm.shortName) · \(level)"
    }
}

// MARK: - Duplicate Detection Settings

struct DuplicateDetectionSettingsView: View {
    @Bindable var appState: AppState
    @FocusState private var isTimeWindowFieldFocused: Bool
    
    private var sensitivityLabel: String {
        switch Int(appState.duplicateSimilarityThreshold) {
        case 0...2:
            return "Strict"
        case 3...5:
            return "Normal"
        case 6...8:
            return "Relaxed"
        default:
            return "Very relaxed"
        }
    }
    
    private var sensitivityColor: Color {
        switch Int(appState.duplicateSimilarityThreshold) {
        case 0...2:
            return .green
        case 3...5:
            return .blue
        case 6...8:
            return .orange
        default:
            return .red
        }
    }
    
    var body: some View {
        List {
            // MARK: - Algorithm Selection
            Section {
                ForEach(AppState.HashAlgorithm.allCases, id: \.self) { algorithm in
                    Button {
                        appState.duplicateHashAlgorithm = algorithm
                        AnalyticsService.trackSettingChanged("hashAlgorithm")
                    } label: {
                        HStack(alignment: .top, spacing: 12) {
                            Image(systemName: appState.duplicateHashAlgorithm == algorithm ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(appState.duplicateHashAlgorithm == algorithm ? .blue : .secondary)
                                .font(.title3)
                            
                            VStack(alignment: .leading, spacing: 4) {
                                Text(algorithm.displayName)
                                    .foregroundStyle(.primary)
                                    .fontWeight(appState.duplicateHashAlgorithm == algorithm ? .medium : .regular)
                                
                                Text(algorithm.description)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        .padding(.vertical, 4)
                    }
                    .buttonStyle(.plain)
                }
            } header: {
                Text("Detection Algorithm")
            } footer: {
                Text("Vision uses Apple's ML-based feature analysis. pHash uses classic DCT-based hashing which is faster but less flexible.")
            }
            
            // MARK: - Sensitivity Slider
            Section {
                VStack(alignment: .leading, spacing: 16) {
                    HStack {
                        Text("Sensitivity")
                        Spacer()
                        HStack(spacing: 6) {
                            Circle()
                                .fill(sensitivityColor)
                                .frame(width: 8, height: 8)
                            Text("\(Int(appState.duplicateSimilarityThreshold)) - \(sensitivityLabel)")
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                        }
                    }
                    
                    Slider(value: $appState.duplicateSimilarityThreshold, in: 0...10, step: 1) {
                        Text("Sensitivity")
                    } minimumValueLabel: {
                        Text("0")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } maximumValueLabel: {
                        Text("10")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 8)
            } header: {
                Text("Similarity Threshold")
            } footer: {
                sensitivityFooterText
            }

            // MARK: - Time Window
            Section {
                VStack(alignment: .leading, spacing: 12) {
                    Toggle("Limit by capture time", isOn: $appState.duplicateTimeWindowEnabled)

                    HStack {
                        Text("Max Time Difference")
                        Spacer()
                        TextField("Seconds", value: $appState.duplicateTimeWindowSeconds, format: .number)
                            .multilineTextAlignment(.trailing)
                            .keyboardType(.numberPad)
                            .monospacedDigit()
                            .textFieldStyle(.roundedBorder)
                            .frame(width: 110)
                            .disabled(!appState.duplicateTimeWindowEnabled)
                            .focused($isTimeWindowFieldFocused)
                        Text("sec")
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 8)
            } header: {
                Text("Time Window")
            } footer: {
                if appState.duplicateTimeWindowEnabled {
                    Text("Photos taken more than \(appState.duplicateTimeWindowSeconds) seconds apart will not be grouped together.")
                } else {
                    Text("Time filtering is off. Duplicate grouping ignores capture time.")
                }
            }
            .onChange(of: appState.duplicateTimeWindowSeconds) { _, newValue in
                if newValue < 1 {
                    appState.duplicateTimeWindowSeconds = 1
                }
            }
            
            // MARK: - Sensitivity Guide
            Section {
                SensitivityGuideRow(
                    color: .green,
                    label: "Strict (0-2)",
                    description: sensitivityDescriptionForAlgorithm(range: .strict)
                )
                
                SensitivityGuideRow(
                    color: .blue,
                    label: "Normal (3-5)",
                    description: sensitivityDescriptionForAlgorithm(range: .normal)
                )
                
                SensitivityGuideRow(
                    color: .orange,
                    label: "Relaxed (6-8)",
                    description: sensitivityDescriptionForAlgorithm(range: .relaxed)
                )
                
                SensitivityGuideRow(
                    color: .red,
                    label: "Very Relaxed (9-10)",
                    description: sensitivityDescriptionForAlgorithm(range: .veryRelaxed)
                )
            } header: {
                Text("Sensitivity Guide")
            }
        }
        .contentShape(.rect)
        .onTapGesture {
            isTimeWindowFieldFocused = false
        }
        .scrollDismissesKeyboard(.immediately)
        .navigationTitle("Duplicate Detection")
        .navigationBarTitleDisplayMode(.inline)
    }
    
    private var sensitivityFooterText: Text {
        if appState.duplicateHashAlgorithm == .pHash {
            return Text("For pHash, the value represents the maximum Hamming distance (differing bits). Lower values require more exact matches.")
        } else {
            return Text("For Vision, lower values find only near-identical images. Higher values find images that look similar but may have differences.")
        }
    }
    
    private enum SensitivityRange {
        case strict, normal, relaxed, veryRelaxed
    }
    
    private func sensitivityDescriptionForAlgorithm(range: SensitivityRange) -> String {
        if appState.duplicateHashAlgorithm == .pHash {
            switch range {
            case .strict:
                return "0-4 bits different"
            case .normal:
                return "6-10 bits different"
            case .relaxed:
                return "12-16 bits different"
            case .veryRelaxed:
                return "20+ bits different"
            }
        } else {
            switch range {
            case .strict:
                return "Near-identical only"
            case .normal:
                return "Recommended"
            case .relaxed:
                return "More false positives"
            case .veryRelaxed:
                return "May match different images"
            }
        }
    }
}

// MARK: - Sensitivity Guide Row

private struct SensitivityGuideRow: View {
    let color: Color
    let label: String
    let description: String
    
    var body: some View {
        HStack {
            Circle()
                .fill(color)
                .frame(width: 8, height: 8)
            Text(label)
            Spacer()
            Text(description)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}

#Preview {
    SettingsView(appState: try! AppState())
}
