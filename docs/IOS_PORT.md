# iOS/iPadOS ARM64 port status

The iOS port is a native ARM64 Apple platform target. It does not use an
emulator or Wine.

## Current implementation

- Apple sandbox entry point and lifecycle bridge
- SDL3 iOS application target
- iOS/iPadOS AArch64 Rust/Cranelift build target
- Sandboxed Documents and Library directory mapping
- AOT-only runtime linkage with no lazy or compile-on-miss fallback
- ARM64 iOS Xcode/CMake build entry

## Not yet implemented

- MoltenVK/DXVK iOS graphics backend and WSI
- UIDocumentPicker game-folder import
- iOS audio/input/controller integration beyond the SDL3 bridge
- iOS save/export UI
- Jailbreak/device entitlement work (none is required or assumed)
- Device boot, first-Present, logo, menu, and gameplay proof

The existing runtime creates executable ARM64 pages while loading AOT code.
On ordinary iOS app entitlements, executable-memory policy may reject this;
the current configuration has not demonstrated that path. A signed offline
translation/package flow or an Apple-approved executable-memory entitlement
may be necessary. This is an architectural gate, not a build flag.

## Sandbox layout

- `Documents/game`: owned PC game copy
- `Library/rottr`: saves, registry, caches, logs, and AOT cache

No game files or generated AOT bundles are committed or redistributed.

## Build

Run on macOS with Xcode command-line tools:

```sh
./tools/build_ios.sh
```

The script builds the AArch64 Apple AOT library and configures
`build/ios/RiseOfTheTombRaider.xcodeproj`. The build requires SDL3 and an
iOS graphics backend to be supplied in `third_party/`; the repository does
not contain a redistributable DXVK/MoltenVK bundle.
