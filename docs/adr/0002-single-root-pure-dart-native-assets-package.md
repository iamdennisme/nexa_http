# ADR 0002: Single Root Pure Dart Native Assets Package

- Status: Accepted
- Date: 2026-11-29

## Context

Previously, `nexa_http` maintained six workspace packages: `packages/nexa_http`, `packages/nexa_http_native_internal`, and four Flutter plugin platform carriers (`nexa_http_native_android`, `nexa_http_native_ios`, `nexa_http_native_macos`, `nexa_http_native_windows`). Consumers had to declare multiple Git dependencies (the core package plus every target platform carrier), each carrier duplicated `ffigen` bindings and build hooks, and the Flutter `plugin:` native shells were empty placeholders because Dart Native Assets already handled binary bundling.

## Decision

1. Consolidate the SDK into a single Pure Dart Native Assets package at the repository root (`pubspec.yaml`, `name: nexa_http`, `version: 3.0.0`).
2. Delete `packages/nexa_http`, `packages/nexa_http_native_internal`, and all four `packages/nexa_http_native_*` carrier packages.
3. Maintain one `hook/build.dart`, one `ffigen.yaml`, and one generated FFI binding file (`lib/src/native/nexa_http_native_ffi.dart`) using `@ffi.DefaultAsset('package:nexa_http/src/native/nexa_http_native_ffi.dart')`.
4. Support five platforms across six canonical targets (`android/arm64`, `ios/arm64/iphoneos`, `ios/arm64/iphonesimulator`, `macos/arm64`, `windows/x64`, `linux/x64`). `hook/build.dart` materializes only the active target requested by the Dart/Flutter build (workspace local build, staged candidate directory, or pinned GitHub Release download with SHA-256 verification).

## Consequences

- Consumers add a single dependency (`nexa_http`) via Git or path—zero carrier packages and zero platform-specific `pubspec.yaml` boilerplate.
- Pure `dart test` runs directly against real compiled Rust native assets without requiring a Flutter host.
- Target matrix, manifest generation, and ABI verification operate on one canonical package and one native asset ID.
