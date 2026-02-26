//
//  PhotoPermissionAlert.swift
//  Phototagger
//
//  Created by dsawyer on 2/26/26.
//

import SwiftUI
import Photos

/// Enum representing the different permission states that need user action
enum PhotoPermissionIssue: Identifiable {
    case denied
    case restricted
    case noAccess
    
    var id: String {
        switch self {
        case .denied: return "denied"
        case .restricted: return "restricted"
        case .noAccess: return "noAccess"
        }
    }
    
    var title: String {
        switch self {
        case .denied:
            return "Photo Access Denied"
        case .restricted:
            return "Photo Access Restricted"
        case .noAccess:
            return "Photo Access Required"
        }
    }
    
    var message: String {
        switch self {
        case .denied:
            return "Phototagger needs access to your photos to help you organize and find them. Please enable photo access in Settings."
        case .restricted:
            return "Photo access is restricted on this device. This may be due to parental controls or device management policies."
        case .noAccess:
            return "Phototagger needs access to your photos to work properly. Please grant photo access to continue."
        }
    }
    
    var canOpenSettings: Bool {
        switch self {
        case .denied, .noAccess:
            return true
        case .restricted:
            return false
        }
    }
}

/// A reusable view modifier that shows a permission alert when photo access is missing
struct PhotoPermissionAlertModifier: ViewModifier {
    @Binding var permissionIssue: PhotoPermissionIssue?
    
    func body(content: Content) -> some View {
        content
            .alert(
                permissionIssue?.title ?? "Permission Required",
                isPresented: Binding(
                    get: { permissionIssue != nil },
                    set: { if !$0 { permissionIssue = nil } }
                )
            ) {
                if permissionIssue?.canOpenSettings == true {
                    Button("Open Settings") {
                        openSettings()
                    }
                    Button("Cancel", role: .cancel) {
                        permissionIssue = nil
                    }
                } else {
                    Button("OK", role: .cancel) {
                        permissionIssue = nil
                    }
                }
            } message: {
                Text(permissionIssue?.message ?? "")
            }
    }
    
    private func openSettings() {
        if let url = URL(string: UIApplication.openSettingsURLString) {
            UIApplication.shared.open(url)
        }
    }
}

/// Extension to easily add the permission alert modifier to any view
extension View {
    /// Adds a photo permission alert that displays when the binding is set
    func photoPermissionAlert(issue: Binding<PhotoPermissionIssue?>) -> some View {
        modifier(PhotoPermissionAlertModifier(permissionIssue: issue))
    }
}

/// A banner view that can be shown inline when permissions are missing
struct PhotoPermissionBanner: View {
    let issue: PhotoPermissionIssue
    let onOpenSettings: () -> Void
    let onDismiss: (() -> Void)?
    
    init(
        issue: PhotoPermissionIssue,
        onOpenSettings: @escaping () -> Void,
        onDismiss: (() -> Void)? = nil
    ) {
        self.issue = issue
        self.onOpenSettings = onOpenSettings
        self.onDismiss = onDismiss
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
                    .font(.title2)
                
                VStack(alignment: .leading, spacing: 4) {
                    Text(issue.title)
                        .font(.headline)
                    
                    Text(issue.message)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                
                Spacer()
                
                if let onDismiss {
                    Button {
                        onDismiss()
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                }
            }
            
            if issue.canOpenSettings {
                Button {
                    onOpenSettings()
                } label: {
                    HStack {
                        Image(systemName: "gear")
                        Text("Open Settings")
                    }
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                    .background(Color.blue)
                    .clipShape(.capsule)
                }
            }
        }
        .padding()
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(.rect(cornerRadius: 12))
        .padding(.horizontal)
    }
}

/// A full-screen view shown when photo access is completely denied
struct PhotoPermissionRequiredView: View {
    let issue: PhotoPermissionIssue
    let onOpenSettings: () -> Void
    
    var body: some View {
        ContentUnavailableView {
            Label(issue.title, systemImage: "photo.badge.exclamationmark")
        } description: {
            Text(issue.message)
        } actions: {
            if issue.canOpenSettings {
                Button {
                    onOpenSettings()
                } label: {
                    HStack {
                        Image(systemName: "gear")
                        Text("Open Settings")
                    }
                }
                .buttonStyle(.borderedProminent)
            }
        }
    }
}

#Preview("Alert Modifier") {
    struct PreviewWrapper: View {
        @State private var issue: PhotoPermissionIssue? = .denied
        
        var body: some View {
            VStack {
                Button("Show Denied Alert") {
                    issue = .denied
                }
                Button("Show Restricted Alert") {
                    issue = .restricted
                }
            }
            .photoPermissionAlert(issue: $issue)
        }
    }
    return PreviewWrapper()
}

#Preview("Banner") {
    VStack {
        PhotoPermissionBanner(
            issue: .denied,
            onOpenSettings: {},
            onDismiss: {}
        )
        
        PhotoPermissionBanner(
            issue: .restricted,
            onOpenSettings: {},
            onDismiss: nil
        )
    }
    .padding()
}

#Preview("Full Screen") {
    PhotoPermissionRequiredView(
        issue: .denied,
        onOpenSettings: {}
    )
}
