# EatMe iOS

SwiftUI iOS application scaffold for an App Store product.

## Structure

- `App/`: app entry point and root navigation shell
- `Features/`: user-facing product areas separated by tab/feature
- `Core/`: app-wide theme and infrastructure
- `Shared/`: reusable UI components
- `Resources/`: asset catalogs and preview assets
- `Tests/`: baseline unit tests

## Current baseline

- Native `TabView` app shell with per-feature `NavigationStack`
- Minimal feature screens with navigation titles only
- Separate feature files for Home, Stats, Assistant, and Profile

## Next product steps

- Replace placeholder content with real domain models and API-backed data
- Add app icons and launch assets
- Configure a real bundle identifier and signing team for App Store delivery
- Expand unit tests and add UI tests for primary flows
