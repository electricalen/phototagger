# Phototagger Engineering Journal

## The Big Picture

Imagine you have 10,000 photos on your iPhone. You know that somewhere in there is a receipt from that restaurant you loved, photos from your kid's birthday party, and screenshots of important information. But finding them? That's where things get frustrating.

**Phototagger is your personal photo librarian.** It sits alongside Apple's Photos app and adds what Apple never gave us: custom tags. Tag a photo as "receipt" or "kids" or "work-travel" and find it instantly, even years later.

The magic trick? Since Apple doesn't let apps write custom metadata to photos, we maintain our own database that maps your tags to Apple's photo identifiers. It's like keeping a card catalog for a library that doesn't have one.

---

## Architecture Deep Dive

### The Restaurant Kitchen Analogy

Think of Phototagger like a restaurant kitchen:

- **The Dining Room (Views)**: What customers see. Pretty SwiftUI views that display photos and let users interact.
- **The Kitchen (Services)**: Where the real work happens. `AppState` is the head chef coordinating everything. `PhotoLibraryService` is the sous chef who knows where all the ingredients (photos) are.
- **The Pantry (Database)**: Where we store our recipes. GRDB holds all our tags, asset records, and relationships.
- **The Delivery Dock (PhotoKit)**: Our connection to the outside world - Apple's photo library.

```
┌─────────────────────────────────────────────────┐
│                    Views                         │
│   (Library, Tags, Cleanup, Capture tabs)        │
└─────────────────────────────────────────────────┘
                      │
                      ▼
┌─────────────────────────────────────────────────┐
│                  AppState                        │
│   (@Observable, @MainActor, single source)      │
└─────────────────────────────────────────────────┘
         │                    │
         ▼                    ▼
┌─────────────────┐  ┌─────────────────┐
│  GRDB Database  │  │  PhotoKit API   │
│  (Our data)     │  │  (Apple's data) │
└─────────────────┘  └─────────────────┘
```

### Why GRDB Instead of Core Data?

We chose GRDB over Core Data for a few key reasons:

1. **Speed**: Tagging operations need to be instant. GRDB's direct SQLite access is blazingly fast.
2. **Simplicity**: No managed object contexts, no fetch request controllers. Just Swift structs and SQL.
3. **Control**: We can write custom SQL when needed (like finding duplicates by hash).
4. **Codable Support**: Our models are just `Codable` structs - easy to understand and debug.

---

## The Codebase Map

### Where Things Live

```
Phototagger/
├── Models/                 # "What" - Data structures
│   ├── AssetType.swift     # Categories (screenshot, receipt, etc.)
│   ├── Tag.swift           # User-created tags
│   ├── IndexedAsset.swift  # Photo metadata we track
│   ├── AssetTag.swift      # Many-to-many junction table
│   ├── SmartRule.swift     # Auto-tagging rules
│   ├── SavedSearch.swift   # Smart collections
│   └── Outtake.swift       # Inbox dismissals (the "not tagging this" pile)
│
├── Database/               # "Storage" - Persistence layer
│   └── AppDatabase.swift   # All GRDB operations + high-performance search
│
├── Services/               # "How" - Business logic
│   ├── AppState.swift      # Central state management
│   ├── PhotoLibraryService.swift  # PhotoKit wrapper
│   └── IndexingService.swift      # Syncs photos to our DB
│
└── Views/                  # "Show" - User interface
    ├── Components/         # Reusable pieces (TagChip, FlowLayout, PhotoGridItem)
    ├── Inbox/              # Untagged photos "to-do" view
    ├── Browse/             # Tag-based search and browsing
    ├── Library/            # Photo details (legacy library view)
    ├── Tags/               # Tag management
    ├── Cleanup/            # Duplicates, screenshots, etc.
    ├── Capture/            # Camera + immediate tagging
    └── Onboarding/         # First-run experience
```

### Navigation Flow

```
App Launch
    │
    ├── First time? → Onboarding → Permission → Main App
    │
    └── Returning user → Main App
                           │
                           ├── Inbox Tab (default) - Focus on untagged photos
                           ├── Browse Tab - Search by tag names
                           ├── Tags Tab - Manage tags
                           ├── Cleanup Tab
                           └── Capture Tab
```

---

## Tech Stack & Why

### Swift & SwiftUI (The Foundation)
- **Why**: Native performance, direct system access, modern declarative UI
- **Pattern**: Using `@Observable` (iOS 17+) instead of older `ObservableObject`

### GRDB (The Database)
- **Why**: Fast SQLite wrapper, type-safe, great async support
- **Trade-off**: Learning curve for SQL vs. Core Data's abstraction

### PhotoKit (The Bridge)
- **Why**: It's the only way to access the user's photo library
- **Challenge**: Limited access mode adds complexity

### AVFoundation (The Camera)
- **Why**: Full control over capture pipeline for immediate tagging

---

## The Journey

### The "Aha!" Moments

#### 1. The Environment Key Gotcha
When setting up `@Observable`, we initially forgot that environment values need to be writable. The fix:
```swift
extension EnvironmentValues {
    var appState: AppState? {
        get { self[AppStateKey.self] }
        set { self[AppStateKey.self] = newValue }  // Need setter!
    }
}
```

#### 2. PHAsset Local Identifiers Are Stable (Mostly)
Apple's `localIdentifier` is your friend. It survives app restarts, iCloud sync, even device restores. Store it, trust it, use it to reconnect your tags to photos.

#### 3. Batch Operations Are Everything
Indexing 10,000 photos one-by-one would take forever. Processing in batches of 200 with a single database transaction? Fast and efficient.

#### 4. The Inbox Sprint Finish Line (Feb 16, 2026)
We wanted inbox cleanup to feel like a tiny game. So we introduced **Inbox Sprint**: one photo at a time, a tight row of quick tags, and a big Finish Line progress bar. Every tap moves you forward, and when you reach the end, you get a victory screen. It’s simple, but that tiny sense of momentum makes you want to keep going.

The secret sauce was a new concept we call **Outtakes** — photos you’re explicitly choosing not to tag. They get pulled out of the inbox queue so you can keep sprinting without guilt or clutter. Think of it like telling the bouncer, “Not tonight.”

#### 5. The "Top Tags" Memory Trick (Feb 16, 2026)
We noticed that quick tagging was only fast if the right tags were visible. So we taught the app to remember which tags are actually used, not just which ones exist. Every tag tap now bumps a usage counter and refreshes its “last used” timestamp, both stored in `UserDefaults` like a tiny scorecard.

That gives us a **Top Tags** list that feels personal: it blends what you use most with what you used most recently, then shows those tags front-and-center in Inbox Sprint and as hints in Browse. It’s like the app is quietly learning your habits without any extra setup.

#### 6. The "Memory That Survives Reinstalls" Upgrade (Feb 16, 2026)
We later moved tag usage tracking into the database. The reason: `UserDefaults` is convenient, but it’s also fragile if the app is restored or synced across installs. By putting usage counts into SQLite (via GRDB), the app can treat tag usage like real data instead of a preference.

The result is the same friendly **Top Tags** experience, but with sturdier roots — more like a library record than a sticky note.

#### 7. The "Create It While Sprinting" Shortcut (Feb 16, 2026)
In Inbox Sprint, we realized there was a frustrating dead end: if you didn’t already have tags, you couldn’t add one mid‑flow. We added a **New Tag** button right in the Quick Tags header, plus a prominent call-to-action when the list is empty. It keeps the sprint moving and removes the “exit to set up tags” detour.

#### 8. The "Top Tags Dropdown" Behavior (Feb 16, 2026)
We noticed the Browse tab was showing **Top Tags** in two different places: the empty-state prompt and a lightweight hint list. That split attention and made the search area feel inconsistent. So we aligned it with the search behavior: when the search field is empty, the dropdown shows top tags; when you type, it shows matching tags. One place, one pattern, less visual noise.

#### 9. The "No Spaces in Tag Names" Rule (Feb 16, 2026)
We decided tags should be single, clean tokens (no spaces). The fix was two-layered: the UI gently strips spaces as you type and explains what's happening, while the app state also sanitizes names before saving. That way, even if a tag sneaks through a different entry point, it still lands in the database space-free.

#### 10. The "Similarity Dial" for Duplicates (Feb 17, 2026)
Our duplicate detector started as a hard yes/no hash match, which made it feel too rigid. We added a similarity slider in the Cleanup screen, turning the search into a dial: crank it down for near-identical shots, turn it up when you want “same vibe” matches. It’s the same algorithm, but now it’s in the user’s hands.

#### 11. The "Are We There Yet?" Progress Meter (Feb 17, 2026)
Duplicate scanning used to feel like a black box: a spinner, a couple of vague messages, and no idea how long you had to wait. We wired progress callbacks into the duplicate matcher itself, so the UI can show a real percentage while it compares photos. It feels like swapping a foggy windshield for a GPS with a visible ETA.

#### 12. The "--% Mystery" (Feb 17, 2026)
Sometimes the progress UI just showed "--%" forever. The culprit wasn't the progress bar, it was the math: when there were zero photos eligible to hash or compare, the percentage had no denominator. We now detect the zero-total case and show a clear "No new hashes needed" / "No eligible photos to compare" message, with progress snapped to 100%. No more shruggy UI.

#### 13. The "Frozen Cleanup Tab" (Feb 17, 2026)
We hit a nasty UX glitch: after changing scan settings and tapping Cleanup, the tab would look frozen until scanning finished. The root cause was synchronous duplicate matching running on the main actor. Fix: move the heavy duplicate scan into a detached task inside the database layer, and report progress back to the UI on the main actor. Result: the progress overlay shows instantly and the UI stays responsive.

#### 14. The "60-Second Fence" (Feb 17, 2026)
We discovered that visual similarity alone could lump together photos from totally different moments. The fix was a simple time fence: duplicates must also be close in capture time (default 60 seconds), and users can tune that window in Settings. It’s like telling the bouncer, “Only let in people who arrived together.”

#### 15. The "Dial, Not Buttons" Shift (Feb 17, 2026)
The time fence needed a more precise feel than +/- nudges. We swapped the stepper for a direct seconds entry and added a toggle to disable time filtering entirely. Now it’s a dial you can set, or switch off when it gets in the way.

### Bugs We Squashed

#### The Disappearing Thumbnails
**Problem**: Thumbnails would sometimes fail to load.
**Cause**: We weren't waiting for the non-degraded image in `requestImage`.
**Fix**: Check `PHImageResultIsDegradedKey` and only use the final image.

#### The Selection State Mystery
**Problem**: Selection mode wasn't persisting correctly.
**Cause**: Using a Set of optional IDs caused comparison issues.
**Fix**: Always unwrap IDs before adding to the selection set.

#### The Build-Stopper Trio (Feb 16, 2026)
**Problem**: The build died on PhotoKit access, asset resource lookups, and a GRDB type reference.
**Cause**: We were calling the limited library picker without PhotosUI imported, relying on an ambiguous static method, and trying to use GRDB TableRecord helpers from a Sendable closure.
**Fix**: Import PhotosUI, call `PHAssetResource.assetResources(for:)` directly, convert PhotoKit UInt values to Int, and move the "missing hash" query into `AppDatabase` so the GRDB work stays in a sync read.

#### The "Get Started" Button That Did Nothing (Feb 16, 2026)
**Problem**: Tapping "Get Started" on the permission page did nothing even though permissions were granted.
**Cause**: `hasCompletedOnboarding` was a computed property backed by `UserDefaults`, so @Observable never saw a state change to refresh `ContentView`.
**Fix**: Store onboarding state in observable properties with `didSet` syncing to `UserDefaults`, so the UI transitions immediately.

#### The Premature Photo Permission Prompt (Feb 16, 2026)
**Problem**: The app asked for photo access immediately on first launch, before onboarding reached the permission step.
**Cause**: We registered as a `PHPhotoLibraryChangeObserver` during service initialization, which touched PhotoKit too early.
**Fix**: Defer change observation until permission is granted (or until onboarding is complete for returning users).

#### The Silent Rescan (Feb 17, 2026)
**Problem**: Tapping “Rescan” in Duplicates felt like nothing happened — no spinner, no “Scanning...” feedback.
**Cause**: The scan kicked off long work immediately, leaving SwiftUI no chance to render the loading state first.
**Fix**: Yield to the main actor right after toggling loading flags so the UI can paint the progress UI before heavy work continues.

#### The Missing Settings Jump (Feb 17, 2026)
**Problem**: The “Adjust in Settings” hint in Duplicates didn’t actually go anywhere.
**Cause**: It was static text, not a button wired to the Settings tab.
**Fix**: Turn the label into a button and bubble an action up to the tab container so it can switch to Settings.

#### The Flickering Scan Indicator (Feb 17, 2026)
**Problem**: Sometimes the Duplicates rescan spinner never appeared because the scan finished too quickly.
**Cause**: The loading state flipped on and off in the same run loop turn, so SwiftUI never rendered it.
**Fix**: Enforce a tiny minimum display window for the loading UI so it reliably shows up, even for fast scans.

#### The Stuck Scan Mystery (Feb 17, 2026)
**Problem**: The Duplicates screen occasionally stayed in “Scanning…” forever.
**Cause**: Unknown, so we added instrumentation to see which step never returns.
**Fix**: Added targeted logging with scan IDs around hash generation and duplicate fetch to pinpoint the hang.

#### The Invisible Logs (Feb 17, 2026)
**Problem**: We weren't seeing any scan logs in Xcode's console.
**Cause**: `print` output can be filtered or dropped depending on console settings.
**Fix**: Switched to `Logger` so logs appear reliably in Xcode's console and Console.app.

#### The On-Screen Breadcrumbs (Feb 17, 2026)
**Problem**: Even with Logger, device runs sometimes showed no output.
**Cause**: Console visibility can still be inconsistent depending on the run target and device settings.
**Fix**: Added a small in-app debug overlay showing the last few scan events.

#### The Scan That Never Started (Feb 17, 2026)
**Problem**: Duplicates could get stuck on “Scanning…” with no debug overlay.
**Cause**: A guard blocked scans when `isLoading` started as true, so the initial scan never ran.
**Fix**: Start with `isLoading = false` and gate concurrent scans with a separate `isScanning` flag.

### Potential Pitfalls

1. **Don't fetch assets in `body`**: Always use `.task` or `onAppear`. Fetching in `body` causes infinite loops.

2. **Watch out for retain cycles**: Services holding references to views can cause memory leaks. Use `[weak self]` in closures.

3. **Limited access means limited features**: Always have a fallback for when the user grants limited photo access.

---

## Engineer's Wisdom

### What Good Engineers Do Here

1. **Separation of Concerns**: Notice how `PhotoLibraryService` doesn't know about tags? It just fetches photos. `AppState` coordinates everything.

2. **Type Safety**: `AssetType` is an enum, not a string. Can't typo "screenshto" into existence.

3. **Defensive Programming**: Every database operation is wrapped in try/catch. Photo library access always checks authorization first.

4. **Progressive Enhancement**: The app works with limited photo access. It works better with full access. It never crashes due to missing permissions.

### Patterns to Steal

**The FlowLayout**: A custom SwiftUI `Layout` that wraps tags naturally. Copy this whenever you need tag-cloud-style layouts.

**The Database Migration Pattern**: Version your schema changes. GRDB's migrator runs them in order, safely.

**The Service-Based Architecture**: Services don't know about UI. UI doesn't know about databases. `AppState` is the translator.

---

## If I Were Starting Over...

### What We'd Do Differently

1. **Start with SwiftData**: If targeting iOS 17+, SwiftData might be simpler than GRDB for most use cases. But GRDB's raw performance for tag queries is hard to beat.

2. **Add Combine for Observation**: While we use async/await throughout, Combine's `@Published` properties would make some real-time updates smoother.

3. **Design Offline-First**: The app assumes online access for iCloud photos. A true offline-first approach would cache more aggressively.

4. **Test Database Migrations Early**: Write migration tests from day one. Database migrations are scary in production.

### Features We'd Prioritize

1. **Widget Support**: Showing recent tagged photos on the home screen would increase engagement.
2. **Shortcuts Integration**: "Tag last photo as receipt" would be killer for power users.
3. **Export/Import Tags**: Users want to back up their tagging work.

---

## Recent Updates

### Stability + Safety Audit (Feb 26, 2026)

Today was a "tighten every bolt before takeoff" day.

**Bug Hunt Highlights**:
- Found an indexing race: batched inserts were launched in fire-and-forget tasks, so writes could fail silently or complete out of order.
- Found nil-ID fallback traps (`id ?? 0`) in selection and tagging paths. If IDs were ever missing, items could look selected or be counted under a fake shared ID.
- Found a SQL edge case in batch tag-count lookup where an empty list could produce an invalid `IN ()` query.
- Found swipe animation timing using `DispatchQueue.main.asyncAfter`, which we replaced with structured concurrency.

**Fixes Applied**:
- Indexing now inserts batches synchronously in-order and bubbles insertion errors instead of swallowing them.
- Feature-print image requests now correctly wait for non-degraded images and handle cancellation/error paths cleanly.
- Replaced fragile nil-ID fallbacks in key views with safe optional handling.
- Hardened `fetchTagCounts` with an empty-input guard and parameterized placeholders.
- Replaced `DispatchQueue.main.asyncAfter` with `Task.sleep(for:)` in sprint swipe handling.
- Upgraded project settings to Swift 6.2 and `SWIFT_STRICT_CONCURRENCY = complete`.
- Improved local DB setup to modern URL APIs and applied file protection metadata for the sqlite file.
- Fixed tag-name sanitization so names are trimmed instead of stripping every whitespace character.

**Lesson Learned**:
Silent failure paths are like loose floorboards: you don't notice until someone steps in exactly the wrong place. The app got safer by removing "it probably works" code paths.

### Inbox + Browse Tab Redesign (Feb 16, 2026)

**The Problem**: The original Library tab tried to do everything - show all photos, search, filter, and tag. It was overwhelming.

**The Solution**: Split into two focused tabs:

1. **Inbox Tab** - Your "to-do list" for photos
   - Shows untagged photos prominently 
   - Tagged photos are de-emphasized (faded) and collapsed by default
   - Big header showing "X photos to tag" creates a satisfying goal
   - "Select All" makes batch tagging quick
   - Clear "All Caught Up!" celebration when inbox is empty

2. **Browse Tab** - Find your tagged photos instantly
   - Type-ahead tag search (50ms debounce for smooth typing)
   - Multi-tag support (AND logic - all tags must match)
   - Selected tags shown as removable chips
   - Quick access to pinned/favorite tags
   - Statistics showing tagged photo count

**Performance Optimizations**:
- Added `searchTagsByName()` for instant prefix matching
- Added `fetchTagCounts()` batch query for tagged status
- Debounced search to prevent excessive queries while typing

**Visual Indicators**:
- Green tag icon on thumbnails shows tagged photos
- Faded appearance in inbox for already-tagged items
- Collapsible "Already Tagged" section in inbox

**Why This Works**: It's like email - you have an inbox (things to process) and search (things you've filed). Photos now have the same workflow.

---

## Quick Reference

### Key Classes
- `AppState`: The god object. Knows everything, coordinates everything.
- `AppDatabase`: Your CRUD friend. Create, Read, Update, Delete tags and assets.
- `IndexingService`: Keeps our database in sync with the photo library.

### Key Patterns
- `@MainActor`: Thread safety for UI updates
- `@Observable`: Modern observation without Combine
- `@Bindable`: Two-way bindings with @Observable

### Key APIs
- `PHPhotoLibrary.requestAuthorization(for:)`: Get photo access
- `PHAsset.fetchAssets(with:)`: Query photos
- `PHImageManager.requestImage(for:)`: Load thumbnails

---

### Public Portfolio Hardening (Apr 20, 2026)

This was less about product code and more about repo credibility. The app itself had real substance, but the repository looked like it had been yanked straight out of a private worktree: no README, checked-in Firebase config, a few leftover PhotoCrate strings, and diagnostics that assumed a personal setup.

So we treated the repository like part of the product. Crash reporting and analytics now only turn on when local config exists, the public repo ships with a safe example plist instead of a real one, and the new README explains the app like a serious portfolio piece rather than a folder of source files.

*Last updated: April 20, 2026*
*Written by Claude + Human collaboration*
