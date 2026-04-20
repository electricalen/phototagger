//
//  CrashlyticsService.swift
//  Phototagger
//
//  Created by dsawyer on 2/26/26.
//

import Foundation
import FirebaseCrashlytics

/// Centralized wrapper around Firebase Crashlytics for breadcrumb logging,
/// screen tracking, non-fatal error reporting, and custom key-value pairs.
///
/// All methods are safe to call from any thread — Crashlytics handles
/// its own synchronization internally.
enum CrashlyticsService {
    private static var isEnabled: Bool {
        DiagnosticsConfiguration.isCrashReportingEnabled
    }


    // MARK: - Screen Tracking

    /// Log the currently visible screen. This appears in the Crashlytics
    /// breadcrumb trail so you can see exactly which screen was showing
    /// before a crash.
    static func logScreen(_ name: String) {
        guard isEnabled else { return }
        let crashlytics = Crashlytics.crashlytics()
        crashlytics.log("screen:\(name)")
        crashlytics.setCustomValue(name, forKey: "last_screen")
    }

    // MARK: - User Actions

    /// Log a discrete user action (tap, swipe, toggle, etc.).
    /// Parameters provide additional context that shows up in the
    /// breadcrumb trail.
    static func logAction(_ action: String, parameters: [String: String] = [:]) {
        guard isEnabled else { return }
        var message = "action:\(action)"
        if !parameters.isEmpty {
            let extras = parameters.map { "\($0.key)=\($0.value)" }.joined(separator: ", ")
            message += " [\(extras)]"
        }
        Crashlytics.crashlytics().log(message)
    }

    // MARK: - State Transitions

    /// Log a state change in the app (indexing started, sync completed, etc.).
    static func logState(_ state: String) {
        guard isEnabled else { return }
        Crashlytics.crashlytics().log("state:\(state)")
    }

    // MARK: - Non-Fatal Errors

    /// Record a non-fatal error. These show up as separate issues in the
    /// Crashlytics dashboard alongside crashes.
    static func recordError(
        _ error: Error,
        context: String,
        extras: [String: Any] = [:]
    ) {
        guard isEnabled else { return }
        var userInfo: [String: Any] = ["context": context]
        for (key, value) in extras {
            userInfo[key] = value
        }
        Crashlytics.crashlytics().log("error:\(context) — \(error.localizedDescription)")
        Crashlytics.crashlytics().record(
            error: error,
            userInfo: userInfo
        )
    }

    // MARK: - Custom Keys

    /// Set a persistent custom key-value pair. These are included with
    /// every subsequent crash or non-fatal report until overwritten.
    static func setCustomValue(_ value: Any, forKey key: String) {
        guard isEnabled else { return }
        Crashlytics.crashlytics().setCustomValue(value, forKey: key)
    }

    /// Convenience: set multiple custom key-value pairs at once.
    static func setCustomValues(_ values: [String: Any]) {
        guard isEnabled else { return }
        let crashlytics = Crashlytics.crashlytics()
        for (key, value) in values {
            crashlytics.setCustomValue(value, forKey: key)
        }
    }

    // MARK: - User Identity

    /// Set the Crashlytics user identifier so crash reports can be
    /// correlated with a specific device / install.
    static func setUserId(_ id: String) {
        guard isEnabled else { return }
        Crashlytics.crashlytics().setUserID(id)
    }

    // MARK: - App Info

    /// Push a snapshot of the app's current high-level state so it
    /// always accompanies crash reports.
    static func updateAppContext(
        totalAssets: Int,
        tagCount: Int,
        photoAccess: String,
        onboardingComplete: Bool,
        hashAlgorithm: String
    ) {
        setCustomValues([
            "total_assets": totalAssets,
            "tag_count": tagCount,
            "photo_access": photoAccess,
            "onboarding_complete": onboardingComplete,
            "hash_algorithm": hashAlgorithm,
        ])
    }
}

// MARK: - SwiftUI View Modifier

import SwiftUI

/// Automatically logs a screen view when the view appears.
private struct CrashlyticsScreenModifier: ViewModifier {
    let screenName: String

    func body(content: Content) -> some View {
        content.onAppear {
            CrashlyticsService.logScreen(screenName)
        }
    }
}

extension View {
    /// Attach to any view to log a Crashlytics screen breadcrumb on appear.
    func trackScreen(_ name: String) -> some View {
        modifier(CrashlyticsScreenModifier(screenName: name))
    }
}
