# Phototagger - Claude Project Memory

## Project Overview

Phototagger is an iOS app that creates a metadata and discovery layer on top of the user's photo library. Since iOS Photos doesn't support custom tags as first-class metadata, this app maintains its own SQLite database (via GRDB) that maps tags to PHAsset local identifiers.

## Key Architecture Decisions

### Database Layer (GRDB)
- **Why GRDB**: Chosen for high-performance tagging queries. GRDB provides type-safe Swift integration, excellent concurrency support with async/await, and efficient batch operations.
- **Schema Design**: Uses a many-to-many relationship between assets and tags via a junction table (`asset_tags`). Includes indexes on frequently queried columns for fast lookups.

### State Management (@Observable)
- Using modern `@Observable` macro instead of `ObservableObject` for better performance
- `AppState` is marked `@MainActor` for thread safety
- Services are injected via the app state singleton

### PhotoKit Integration
- `PhotoLibraryService` wraps PHPhotoLibrary interactions
- Uses `PHPhotoLibraryChangeObserver` for real-time library updates
- Supports both full library and limited access modes

## Important Conventions

### SwiftUI Patterns
- Views receive `@Bindable` AppState for two-way bindings
- Use `@State` for local view state only
- FlowLayout custom layout for tag chips
- Prefer `.sheet(item:)` over `.sheet(isPresented:)` for model-based content

### Naming Conventions
- `*View` suffix for SwiftUI views
- `*Service` suffix for service classes
- `*Sheet` suffix for sheet/modal views

### File Organization
```
Phototagger/
├── Models/          # Data models (GRDB records)
├── Database/        # AppDatabase and migrations
├── Services/        # Business logic services
└── Views/
    ├── Components/  # Reusable UI components
    ├── Library/     # Library tab views
    ├── Tags/        # Tags tab views
    ├── Cleanup/     # Cleanup tab views
    ├── Capture/     # Camera capture views
    └── Onboarding/  # First-run experience
```

## Build/Run Instructions

### Prerequisites
1. **Add GRDB Package**: In Xcode, go to File > Add Package Dependencies
   - URL: `https://github.com/groue/GRDB.swift`
   - Version: 6.0.0 or later

2. **Add Privacy Descriptions**: In your target's Info tab or Info.plist:
   - `NSPhotoLibraryUsageDescription`: "Phototagger needs access to your photos to help you organize and tag them."
   - `NSCameraUsageDescription`: "Phototagger uses the camera to capture photos that you can immediately tag."
   - Optional: set `TELEMETRYDECK_APP_ID` in build settings to enable analytics in local builds
   - Optional: add your own `GoogleService-Info.plist` to enable Crashlytics locally

3. **Add Files to Build Phase**: Ensure all Swift files in Models/, Database/, Services/, and Views/ are added to the "Compile Sources" build phase.

### Running
- Select an iOS simulator or device
- Build and run (Cmd+R)
- On first run, complete the onboarding flow to grant photo library access

### Building from Command Line
- **Scheme name**: `PhotoShelf`
- **Build command**: `xcodebuild -project PhotoShelf.xcodeproj -scheme PhotoShelf -destination 'generic/platform=iOS Simulator' build`
- To see only errors: append `2>&1 | grep -E "error:|Build (Succeeded|FAILED)"`

## Quirks and Gotchas

### Photo Library Access
- Always check authorization status before accessing photos
- Handle `.limited` access mode gracefully - user can add more photos anytime
- Assets can be optimized/stored in iCloud; always allow network access in image requests

### PhotoKit + Swift 6 @MainActor Isolation
- `PHPhotoLibrary.performChanges` runs its closure on a background queue (`com.apple.PHPhotoLibrary.changes`)
- In Swift 6, closures created inside `@MainActor`-isolated contexts (SwiftUI View methods, `@MainActor` classes) inherit that isolation. The runtime asserts `@MainActor` when the closure runs on the background queue, causing a crash.
- **Fix**: Any code calling `performChanges` with `PHAssetChangeRequest` or `PHAssetCreationRequest` must do so from a **non-isolated context** — either a free function at file scope or a `nonisolated static` method. Pass only `Sendable` values (e.g. `[String]` identifiers) across the boundary.

### GRDB Concurrency
- Database writes must use `dbWriter.write { }`
- Database reads can use `dbWriter.read { }` or the reader
- Never hold database connections across await boundaries

### Perceptual Hashing
- Hash generation is CPU-intensive; process in batches
- 64-bit hash stored as hex string
- Duplicates are detected by matching hashes, not exact comparison

### Camera Integration
- Camera session must run on a background thread
- Preview layer needs to be set up on main thread
- Always request camera permission before showing preview
