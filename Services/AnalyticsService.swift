//
//  AnalyticsService.swift
//  Phototagger
//
//  Created by dsawyer on 2/26/26.
//

import Foundation
import TelemetryDeck

// MARK: - Provider Protocol

/// Abstraction over any analytics backend (TelemetryDeck, Mixpanel, PostHog, etc.).
/// Conform to this protocol and assign to `AnalyticsService.provider` to swap implementations.
protocol AnalyticsProvider: Sendable {
    func track(_ event: String, parameters: [String: String])
}

struct NoOpAnalyticsProvider: AnalyticsProvider {
    func track(_ event: String, parameters: [String: String]) {}
}

// MARK: - TelemetryDeck Provider

struct TelemetryDeckProvider: AnalyticsProvider {
    func track(_ event: String, parameters: [String: String]) {
        TelemetryDeck.signal(event, parameters: parameters)
    }
}

// MARK: - Analytics Service

/// Centralized analytics facade. All app code calls these static methods;
/// the actual delivery is delegated to whatever `provider` is set.
///
/// To swap backends, create a new `AnalyticsProvider` conformance and set
/// `AnalyticsService.provider` before (or instead of) calling `initialize()`.
enum AnalyticsService {

    /// The active analytics backend. Defaults to a no-op implementation until
    /// a valid diagnostics configuration is present in the app bundle.
    nonisolated(unsafe) static var provider: AnalyticsProvider = NoOpAnalyticsProvider()

    // MARK: - Configuration

    /// One-time TelemetryDeck SDK setup. Call from the app entry point.
    /// If you switch to a different provider you can replace or skip this call.
    static func initialize() {
        guard let appID = DiagnosticsConfiguration.telemetryDeckAppID else {
            provider = NoOpAnalyticsProvider()
            return
        }

        let config = TelemetryDeck.Config(appID: appID)
        TelemetryDeck.initialize(config: config)
        provider = TelemetryDeckProvider()
    }

    // MARK: - App Lifecycle

    static func trackAppLaunched() {
        provider.track("App.launched", parameters: [:])
    }

    static func trackOnboardingCompleted() {
        provider.track("App.onboardingCompleted", parameters: [:])
    }

    static func trackPhotoAuthorizationStatus(_ status: String) {
        provider.track("App.photoAuthorization", parameters: ["status": status])
    }

    // MARK: - Navigation

    static func trackScreen(_ name: String) {
        provider.track("Navigation.screenView", parameters: ["screen": name])
    }

    // MARK: - Sprint (core feature)

    static func trackSprintStarted(photoCount: Int) {
        provider.track("Sprint.started", parameters: ["photoCount": "\(photoCount)"])
    }

    static func trackSprintCompleted(tagged: Int, skipped: Int) {
        provider.track("Sprint.completed", parameters: [
            "tagged": "\(tagged)",
            "skipped": "\(skipped)"
        ])
    }

    // MARK: - Tagging

    static func trackTagCreated() {
        provider.track("Tags.created", parameters: [:])
    }

    static func trackTagDeleted() {
        provider.track("Tags.deleted", parameters: [:])
    }

    static func trackTagsAssigned(tagCount: Int, assetCount: Int) {
        provider.track("Tags.assigned", parameters: [
            "tagCount": "\(tagCount)",
            "assetCount": "\(assetCount)"
        ])
    }

    static func trackTagPinToggled(pinned: Bool) {
        provider.track("Tags.pinToggled", parameters: ["pinned": "\(pinned)"])
    }

    // MARK: - Search

    static func trackSearchPerformed(resultCount: Int) {
        provider.track("Search.performed", parameters: ["resultCount": "\(resultCount)"])
    }

    // MARK: - Photo Actions

    static func trackPhotoShared() {
        provider.track("Photo.shared", parameters: [:])
    }

    static func trackPhotosDeleted(context: String, count: Int) {
        provider.track("Photo.deleted", parameters: [
            "context": context,
            "count": "\(count)"
        ])
    }

    static func trackDescriptionSaved() {
        provider.track("Photo.descriptionSaved", parameters: [:])
    }

    // MARK: - Capture

    static func trackCaptureUsed() {
        provider.track("Capture.photoTaken", parameters: [:])
    }

    // MARK: - Cleanup

    static func trackDuplicateScanCompleted(groupsFound: Int) {
        provider.track("Cleanup.duplicateScanCompleted", parameters: [
            "groupsFound": "\(groupsFound)"
        ])
    }

    static func trackScreenshotsDeleted(count: Int) {
        provider.track("Cleanup.screenshotsDeleted", parameters: ["count": "\(count)"])
    }

    static func trackLargeVideosDeleted(count: Int) {
        provider.track("Cleanup.largeVideosDeleted", parameters: ["count": "\(count)"])
    }

    // MARK: - Settings

    static func trackSettingChanged(_ setting: String) {
        provider.track("Settings.changed", parameters: ["setting": setting])
    }

    static func trackSkippedPhotosReset(count: Int) {
        provider.track("Settings.skippedPhotosReset", parameters: ["count": "\(count)"])
    }
}
