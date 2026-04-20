//
//  DiagnosticsConfiguration.swift
//  Phototagger
//
//  Created by Codex on 4/20/26.
//

import Foundation

enum DiagnosticsConfiguration {
    private static let telemetryDeckAppIDKey = "TELEMETRYDECK_APP_ID"

    static var hasFirebaseConfiguration: Bool {
        Bundle.main.path(forResource: "GoogleService-Info", ofType: "plist") != nil
    }

    static var telemetryDeckAppID: String? {
        sanitizedString(for: telemetryDeckAppIDKey)
    }

    static var isCrashReportingEnabled: Bool {
        hasFirebaseConfiguration
    }

    static var isAnalyticsEnabled: Bool {
        telemetryDeckAppID != nil
    }

    private static func sanitizedString(for key: String) -> String? {
        guard let rawValue = Bundle.main.object(forInfoDictionaryKey: key) as? String else {
            return nil
        }

        let value = rawValue.trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty ? nil : value
    }
}
