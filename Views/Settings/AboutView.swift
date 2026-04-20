//
//  AboutView.swift
//  Phototagger
//
//  Created by dsawyer on 2/17/26.
//

import SwiftUI

/// About screen showing app information
struct AboutView: View {
    private var appVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
    }
    
    private var buildNumber: String {
        Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
    }
    
    var body: some View {
        List {
            // App Icon and Name
            Section {
                VStack(spacing: 16) {
                    Image(systemName: "tag.fill")
                        .font(.system(size: 60))
                        .foregroundStyle(.blue)
                        .padding()
                        .background(
                            RoundedRectangle(cornerRadius: 20)
                                .fill(Color(.systemGray6))
                        )
                    
                    VStack(spacing: 4) {
                        Text("Phototagger")
                            .font(.title2)
                            .fontWeight(.semibold)
                        
                        Text("Version \(appVersion) (\(buildNumber))")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 20)
                .listRowBackground(Color.clear)
            }
            
            // Description
            Section {
                Text("Phototagger helps you organize your photo library with custom tags and smart cleanup tools. Tag your photos, find duplicates, and keep your library tidy.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            
            // Credits
            Section {
                LabeledContent("Developer", value: "dsawyer")
            } header: {
                Text("Credits")
            }
            
            // Legal
            Section {
                NavigationLink("Privacy Policy") {
                    PrivacyPolicyView()
                }
                
                NavigationLink("Terms of Use") {
                    TermsOfUseView()
                }
            } header: {
                Text("Legal")
            }
        }
        .navigationTitle("About")
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - Privacy Policy View

private struct PrivacyPolicyView: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Privacy Policy")
                    .font(.title2)
                    .fontWeight(.semibold)
                
                Text("Last updated: February 2026")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                
                Group {
                    Text("Your Privacy Matters")
                        .font(.headline)
                    
                    Text("Phototagger is designed around a local-first model. Your tags, search metadata, and cleanup state stay on your device by default.")
                    
                    Text("Data Collection")
                        .font(.headline)
                        .padding(.top, 8)
                    
                    Text("• Analytics and crash reporting are disabled unless you add your own local service configuration\n• Your photos and tags stay on your device\n• If you add your own Firebase or TelemetryDeck configuration locally, those services may receive crash or anonymous product telemetry data that you explicitly enable")
                    
                    Text("Photo Library Access")
                        .font(.headline)
                        .padding(.top, 8)
                    
                    Text("Phototagger requires access to your photo library to function. This access is used solely to display and organize your photos within the app. Your photos are never uploaded or shared.")
                    
                    Text("Contact")
                        .font(.headline)
                        .padding(.top, 8)
                    
                    Text("If you have any questions about this privacy policy, please contact us through the App Store.")
                }
                .font(.subheadline)
            }
            .padding()
        }
        .navigationTitle("Privacy Policy")
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - Terms of Use View

private struct TermsOfUseView: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Terms of Use")
                    .font(.title2)
                    .fontWeight(.semibold)
                
                Text("Last updated: February 2026")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                
                Group {
                    Text("Acceptance of Terms")
                        .font(.headline)
                    
                    Text("By using Phototagger, you agree to these terms of use.")
                    
                    Text("Use of the App")
                        .font(.headline)
                        .padding(.top, 8)
                    
                    Text("Phototagger is provided as-is. You may use the app to organize and tag your personal photo library.")
                    
                    Text("Disclaimer")
                        .font(.headline)
                        .padding(.top, 8)
                    
                    Text("The app is provided \"as is\" without warranty of any kind. We are not responsible for any loss of data that may occur while using the app.")
                    
                    Text("Photo Deletion")
                        .font(.headline)
                        .padding(.top, 8)
                    
                    Text("When you delete photos through Phototagger, they are moved to the Recently Deleted album in your Photos app. You can recover them within 30 days. After 30 days, deletions are permanent.")
                }
                .font(.subheadline)
            }
            .padding()
        }
        .navigationTitle("Terms of Use")
        .navigationBarTitleDisplayMode(.inline)
    }
}

#Preview {
    NavigationStack {
        AboutView()
    }
}
