---
name: structuring-swift-packages
description: "Place Apple app code in the right local Swift package and target, and keep the dependency graph a DAG. Use proactively when adding a feature package, moving a type between targets, adding a product or dependency, or resolving an import cycle."
---

# Structuring Swift Packages

The Apple app is a thin composition of local Swift packages under `packages/apple/`, following the approved micro-app architecture (proposal 0002 in the template repository). This skill says where code goes; `AGENTS.md` ("Platform rules and preview") says how to write a feature with Cider.

## One package per capability

Group by capability: one local package per feature whose dependencies and reuse justify a boundary, plus small shared packages such as `DesignSystem`. A package holds several targets. Do not create a package per class, split a feature into every target below by reflex, or grow a catch-all `Core` package that eventually imports the whole product. A domain concept that two features genuinely share moves to a small shared package of its own.

## Target roles

The `Library` package is the worked example. Name a new feature's targets the same way.

| Target              | Holds                                                                                                                             | May import                                                                                                             |
| ------------------- | --------------------------------------------------------------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------- |
| `<Name>Domain`      | Plain values and rules. No effects.                                                                                               | Foundation only                                                                                                        |
| `<Name>Feature`     | The `@MainActor @Observable` model, its typed outputs, service contracts (protocols) and shared product state the feature defines | Domain, Cider's `LatestTask`                                                                                           |
| `<Name>Services`    | Concrete implementations of the feature's service contracts                                                                       | Domain, Feature                                                                                                        |
| `<Name>Content`     | Shared SwiftUI content that reads the feature's model                                                                             | Domain, Feature, `DesignSystem`                                                                                        |
| `<Name>UIKit`       | UIKit controllers and views: the iOS and iPadOS adapter                                                                           | Domain, Feature, Content, `DesignSystem`, Cider's `UIObservationBinding`, `Layout`, `Configurable`                     |
| `<Name>AppKit`      | AppKit controllers and views: the macOS adapter                                                                                   | Domain, Feature, Content, `DesignSystem`, Cider's `CocoaObservation`, `UIObservationBinding`, `Layout`, `Configurable` |
| `<Name>TestSupport` | Test doubles and waiting helpers, under `Tests/`                                                                                  | Domain, Feature                                                                                                        |

Only create the targets a feature needs. A feature with no shared SwiftUI content has no `Content` target; a macOS-only feature has no `UIKit` target.

Dependency direction, with no exceptions and no cycles:

```text
application shell or feature harness
  -> platform adapter (UIKit / AppKit) and concrete services
  -> shared content
  -> feature state and service contracts
  -> domain values and rules
```

## Rules

1. **Domain and feature state import no UI framework.** Only `UIKit`/`AppKit` adapter targets and `Content` import UI frameworks. `Feature` may import Cider's UI-free `LatestTask`, never the umbrella `Cider` product.
2. **Choose Cider products per target.** Depend on the individual products a target uses. Gate them by platform in `Package.swift` (`.when(platforms: [.iOS])` for UIKit, `.when(platforms: [.macOS])` for AppKit) and gate each adapter source file with `#if os(macOS)` or `#if os(iOS)`, so `swift test` on macOS builds every target. Use one Cider requirement everywhere: `.upToNextMinor(from: "<version>")` in every `Package.swift` and in `apps/apple/Project.swift`.
3. **Services depend on contracts, not on UI.** A concrete service imports the feature's contract, never an adapter.
4. **Features don't know their siblings.** A feature never imports another feature's targets. It leaves its boundary through a typed output (an enum such as `LibraryOutput`) that the shell resolves. Shared data that several features read lives in a small shared package or in the composition root, with one owner.
5. **Protocols at real boundaries only.** Introduce a protocol for an effect or substitution boundary (a catalog, a store, a clock), not for every type. Compose with initializer injection and small explicit factories at the shell; no service locator or registry.
6. **Public API is what another target needs.** Keep adapter view controllers' internals `internal`; the entry point (`LibraryViewController`) and its initializer are public.
7. **Products for every target an app or harness imports**, plus the `TestSupport` target as a product when an app's test bundle uses it. Never link a `TestSupport` product into an app target.

## Tests and harnesses

- `Tests/<Name>DomainTests` and `Tests/<Name>FeatureTests`: headless Swift Testing suites; `xcrun swift test --package-path packages/apple/<Name>` runs them.
- `Tests/<Name>AppKitTests`: the AppKit adapter, driven through its controls; also headless under `swift test`.
- UIKit adapter tests need a window scene, so they live in the iOS app's test target (`apps/apple/iOS/Tests`) and run on a simulator with `mise run test:ios`.
- An optional runnable harness lives in `Tests/Harnesses/<platform>/` with its own Tuist `Project.swift`, listed in `apps/apple/Workspace.swift`. It uses the same public products as the app and chooses fixture services explicitly. It is not a SwiftPM target, and no shipping target or release depends on it.

## Adding a package to the app

1. Create `packages/apple/<Name>/Package.swift` modeled on `packages/apple/Library/Package.swift` (tools version 6.4, OS 27 platforms, Swift 6 language mode, `treatAllWarnings(as: .error)`).
2. In `apps/apple/Project.swift`, add `.local(path: "../../packages/apple/<Name>")` to `packages` and `.package(product: "<Name>UIKit")` (and so on) to each app target that composes it.
3. Add `xcrun swift test --package-path packages/apple/<Name>` to the `test:packages` task in `mise.toml`.
4. Run `xcrun swift package --package-path packages/apple/<Name> resolve` and commit its `Package.resolved` if it has remote dependencies; `mise run generate` updates `apps/apple/.package.resolved`.

## Verify a boundary

- `xcrun swift package --package-path packages/apple/<Name> show-dependencies` shows the package graph.
- `grep -rn '^import' packages/apple/<Name>/Sources/<Name>Domain packages/apple/<Name>/Sources/<Name>Feature` must show no UIKit, AppKit, SwiftUI or umbrella `Cider` import.
- `mise run check`, then `mise run test:ios` on an iPhone and on an iPad (`SIMULATOR_FAMILY=iPad`) when UIKit code changed: a target that compiles on macOS can still fail on iOS.
