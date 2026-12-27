<h1 align="center">
  <img src="docs/screenshots/app-icon.png" width="96" alt="Miryam app icon" /><br/>
  Miryam
</h1>

<p align="center">
  <a href="https://github.com/RafaelPlantard/Miryam/actions/workflows/ci.yml"><img src="https://github.com/RafaelPlantard/Miryam/actions/workflows/ci.yml/badge.svg?branch=main" alt="CI"/></a>
  <a href="https://app.codecov.io/github/RafaelPlantard/Miryam"><img src="https://img.shields.io/endpoint?url=https://gist.githubusercontent.com/RafaelPlantard/1b309b73189be09d6e6a1a163c7693e6/raw/miryam-coverage.json" alt="codecov"/></a>
  <a href="https://github.com/RafaelPlantard/Miryam/tags"><img src="https://img.shields.io/endpoint?url=https://gist.githubusercontent.com/RafaelPlantard/1b309b73189be09d6e6a1a163c7693e6/raw/miryam-version.json" alt="Version"/></a>
</p>

> Named after Miriam (Miryam) — Moses' sister, prophet, and musician who played the timbrel and led song after the crossing of the Red Sea (Exodus 15:20-21). The design system even names its accent color **Acqua** — a quiet callback to that crossing.

Miryam is a SwiftUI music search app spanning six Apple platforms — iPhone, iPad, Apple Watch, Apple TV, CarPlay, and visionOS — from a single modular architecture. Built on Swift 6 with complete strict concurrency, SwiftData for offline-first caching, and MVVM split across six local SPM packages. The iTunes Search API powers song search, preview playback, album browsing, and a recently-played history that survives offline.

> A portfolio piece demonstrating end-to-end Apple platform engineering: concurrency correctness, package-graph-enforced layering, and consistent design tokens across every Apple surface.

## Getting Started

**Prerequisites:** [Homebrew](https://brew.sh)

```bash
brew install just       # one-time: install the task runner
just bootstrap          # installs everything else, generates project, opens Xcode
```

`bootstrap` auto-detects and installs missing tools (rbenv, Mint, Ruby, SwiftLint, SwiftFormat, XcodeGen) — just confirm with Enter.

Validated on Xcode 27.3. Local checks and CI share the simulators pinned in [`scripts/ci/simulators.conf`](scripts/ci/simulators.conf); install a missing runtime with `xcodebuild -downloadPlatform <platform>`.

## Tour

What this project demonstrates, beyond shipping a working music app:

- **Swift 6 concurrency story** in `MiryamPlayer` — `AsyncStream` bridges `actor`-isolated AVFoundation state into a `@MainActor` ViewModel, with `@preconcurrency import` and a defensible `nonisolated(unsafe)` boundary documented in code.
- **Protocol-gated package graph** — `MiryamCore` declares zero external dependencies, so MVVM layering is enforced by SPM resolution itself: a ViewModel importing `MiryamNetworking` simply fails to compile.
- **Design-token pipeline** — colors, fonts, and strings live in the asset catalog and `.xcstrings`; views never hardcode literals.
- **Snapshot + accessibility test stack** — Point-Free's snapshot testing, runtime accessibility audits, and a small XCUITest smoke surface, all gated by `just` and CI lanes.
- **CI on self-hosted macOS runners** — the full Apple simulator matrix runs in CI with tools auto-installed on demand.

Original v1 scope and per-requirement code map live in [SPEC.md](SPEC.md) and [docs/spec-audit.md](docs/spec-audit.md).

## Platforms

iPhone · iPad · Apple Watch · Apple TV · CarPlay · visionOS

## Compatibility

| Platform | Minimum Version |
| -------- | --------------- |
| iOS      | 17.0            |
| watchOS  | 10.0            |
| tvOS     | 17.0            |
| visionOS | 1.0             |
| macOS    | 14.0            |

## Architecture

```mermaid
graph TD
    iOS[iOS] --> UI[MiryamUI]
    iPadOS[iPadOS] --> UI
    watchOS[watchOS] --> UI
    tvOS[tvOS] --> UI
    CarPlay[CarPlay] --> UI
    visionOS[visionOS] --> UI
    UI --> Features[MiryamFeatures]
    Features --> Networking[MiryamNetworking]
    Features --> Persistence[MiryamPersistence]
    Features --> Player[MiryamPlayer]
    Networking --> Core[MiryamCore]
    Persistence --> Core
    Player --> Core
```

**Dependency rule:** ViewModels depend only on protocols in MiryamCore. Concrete implementations are injected via `DependencyContainer`. No ViewModel imports Networking or Persistence directly — the rule is enforced by the SPM package graph, not by convention: `MiryamCore` declares zero external dependencies, so a violating import simply fails to resolve.

### Packages

| Package | Role |
| --- | --- |
| `MiryamCore` | Domain models, `Sendable` protocols, `AppError` enum — zero external deps, leaf of the graph |
| `MiryamNetworking` | `actor HTTPClient` with typed throws, `ITunesEndpoint` enum, DTO-to-domain mapping at the boundary |
| `MiryamPersistence` | `@ModelActor CacheActor` over SwiftData — offline-first storage |
| `MiryamPlayer` | `actor AudioPlayer` over AVFoundation, `AsyncStream` publishing playback state |
| `MiryamFeatures` | `@Observable @MainActor` ViewModels, typed `AppRoute` router, `DependencyContainer` |
| `MiryamUI` | Design tokens bound to the asset catalog, SwiftUI components — no hardcoded colors or strings |

### Where The Depth Lives

- **Swift 6 concurrency story (`MiryamPlayer`).** `@preconcurrency import AVFoundation` in `AudioPlayer` because AVPlayer's APIs predate `Sendable`; an `AsyncStream` bridges actor-isolated state to a `@MainActor` ViewModel; `PlayerViewModel` holds a deliberate `nonisolated(unsafe) var stateTask` as a defensible tradeoff.
- **Offline-first policy (`MiryamFeatures`).** Concentrated in `SongsViewModel.search`, which catches `AppError.noInternetConnection` and falls back to `cacheRepository.cachedSongs(for:)`. The same fallback covers refresh and pagination.

## Features

### Core Flow

- **Song Search** — Real-time search with 300ms debounce, pagination, pull-to-refresh
- **Audio Playback** — 30-second iTunes previews with play/pause, skip forward/backward, drag-to-seek timeline
- **Album View** — Browse all tracks in an album, tap to play
- **Recently Played** — Persisted via SwiftData, shown on home screen
- **Offline-First** — Search results cached; falls back to cache on network errors
- **iPad Responsive** — Adaptive artwork sizing and spacing for larger displays
- **Accessibility** — WCAG AA contrast, VoiceOver labels, 44pt tap targets, Dynamic Type

### Screenshots

<p align="center">
  <img src="docs/screenshots/splash.png" width="180" alt="Splash screen with the Miryam mark"/>
  <img src="docs/screenshots/songs.png" width="180" alt="Songs screen with search results and recently played"/>
  <img src="docs/screenshots/player.png" width="180" alt="Player screen with playback controls and timeline"/>
  <img src="docs/screenshots/album.png" width="180" alt="Album screen with track listing"/>
</p>
<p align="center">
  <img src="docs/screenshots/more-options.png" width="370" alt="More options bottom sheet"/>
</p>

### Additive Platforms And Polish

- **Dark & Light Mode** — Semantic color tokens adapt automatically
- **Apple Watch** — Now playing controls on watchOS
- **Apple TV** — Full-screen experience with focus-based navigation
- **CarPlay** — Now playing template for in-car audio control

## Tech Stack


| Category         | Technology                                     |
| ---------------- | ---------------------------------------------- |
| Language         | Swift 6 (strict concurrency)                   |
| IDE              | Xcode 27.3                                     |
| UI               | SwiftUI                                        |
| Architecture     | MVVM (enforced by SPM package graph)           |
| State            | `@Observable`, `@MainActor` ViewModels, actors |
| Persistence      | SwiftData                                      |
| Networking       | URLSession, iTunes Search API                  |
| Audio            | AVFoundation                                   |
| Navigation       | NavigationStack + typed `AppRoute` enum        |
| Font             | DM Sans (Google Fonts)                         |
| Snapshot Testing | swift-snapshot-testing (Point-Free)            |
| Testing          | Swift Testing, XCTest, XCUITest                |
| Tooling          | XcodeGen, Mint, Fastlane, Just                 |
| CI/CD            | GitHub Actions                                 |


## Testing

The test strategy is split into explicit lanes so the pyramid stays focused on unit and snapshot coverage, with only the smallest necessary XCUITest surface area.


| Lane          | Local Entry Points                                                                 | Responsibility                                        |
| ------------- | ---------------------------------------------------------------------------------- | ---------------------------------------------------- |
| Unit          | `MiryamAppUnitTests`, `MiryamWatchUnitTests`, `MiryamVisionUnitTests`, `swift test --package-path Packages/MiryamCore`, `Packages/MiryamNetworking`, `Packages/MiryamPersistence`, `Packages/MiryamPlayer`, `Packages/MiryamFeatures` | Logic, repositories, state machines, view models, watchOS smoke coverage, visionOS smoke coverage |
| Snapshot      | `MiryamSnapshotTests`, `MiryamTVSnapshotTests`                                     | Visual regressions, layout states, screen fidelity   |
| Accessibility | `MiryamAccessibilityXCUITests`                                                     | Runtime accessibility audits and app accessibility    |
| UI Smoke      | `MiryamSmokeXCUITests`                                                             | Minimal end-to-end launch, player, and album flows   |


```bash
just test           # run every lane in order
just test-unit      # iOS + watchOS + visionOS app unit suites + package tests
just test-snapshots # iOS + tvOS snapshot suites
just test-a11y      # runtime accessibility audits
just test-ui-smoke  # minimal end-to-end XCUI flows
just snapshot-update # re-record iOS + tvOS reference images
just lint           # SwiftLint + SwiftFormat check
```

`AllTests` is available as a shared Xcode scheme for app-owned test targets. For the full cross-platform run, `just test` remains the authoritative local entry point.

CI runs the same gated lane sequence after `lint`, then publishes reporting per lane to Codecov. `Unit Tests` uploads normalized Cobertura coverage for iOS, watchOS, and visionOS app targets plus normalized SwiftPM LCOV coverage and JUnit/xUnit reports, `Snapshot Tests` uploads normalized iOS and tvOS Cobertura coverage plus JUnit reports, and the `Accessibility` and `UI Smoke` lanes upload normalized coverage derived from their `.xcresult` bundles along with JUnit analytics.

Raw `.xcresult` bundles remain attached to each GitHub Actions run as artifacts for debugging, alongside the generated JUnit and normalized coverage exports. Local `just test*` commands mirror the lane structure, but report generation and Codecov uploads remain CI-only.

## Project Structure

```
Miryam/
  Miryam/                    # iOS app target (MiryamApp.swift, CarPlay, Assets)
  MiryamWatch/               # watchOS app target
  MiryamTV/                  # tvOS app target
  MiryamVision/              # visionOS app target
  MiryamTests/               # App-owned unit tests
  MiryamWatchTests/          # watchOS unit smoke tests
  MiryamVisionTests/         # visionOS unit smoke tests
  MiryamSmokeXCUITests/      # Minimal smoke XCUITests
  MiryamAccessibilityXCUITests/ # Runtime accessibility XCUITests
  Packages/
    MiryamCore/              # Domain models, protocols, errors
    MiryamNetworking/        # iTunes API client, DTOs
    MiryamPersistence/       # SwiftData cache, offline-first
    MiryamPlayer/            # AVFoundation audio player
    MiryamFeatures/          # ViewModels, Router, DI container
    MiryamUI/                # Design system, views, components
  project.yml                # XcodeGen project definition
  justfile                   # Task runner
  fastlane/                  # Automation lanes
  .github/workflows/         # CI/CD pipelines
```

## Original Spec

See [SPEC.md](SPEC.md) for the v1 requirements this implementation was built against.

[docs/spec-audit.md](docs/spec-audit.md) maps each requirement to its implementation and highlights which extra platform surfaces are additive rather than core-flow.
