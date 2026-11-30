# Context: `platform-capability`

## Purpose

Compile per-platform dynamic libraries (`cdylib`) that re-export the uniform C ABI while injecting each operating system's native proxy configuration source.

## Owned Modules

- `native/nexa_http_native_apple_proxy/` — shared `CFNetwork` system proxy reader (`RefreshMode::Dynamic`).
- `native/nexa_http_native_android_ffi/` — JVM/system property proxy source (`RefreshMode::ConstructionBoundary`), target `aarch64-linux-android`.
- `native/nexa_http_native_ios_ffi/` — Apple proxy source (`RefreshMode::Dynamic`), targets `aarch64-apple-ios` and `aarch64-apple-ios-sim`.
- `native/nexa_http_native_macos_ffi/` — Apple proxy source (`RefreshMode::Dynamic`), target `aarch64-apple-darwin`.
- `native/nexa_http_native_windows_ffi/` — WinHTTP IE proxy source (`RefreshMode::Dynamic`), target `x86_64-pc-windows-msvc`.
- `native/nexa_http_native_linux_ffi/` — environment proxy source (`HTTPS_PROXY`/`HTTP_PROXY`/`ALL_PROXY`/`SOCKS_PROXY`/`NO_PROXY`, `RefreshMode::ConstructionBoundary`), target `x86_64-unknown-linux-gnu`.

## Invariants

- Each platform crate re-exports the exact 7 public C ABI symbols and zero extra `nexa_http_*` symbols.
- All five crates pass the shared `proxy_normalization_cases.rs` contract suite.
- OS-specific proxy details never leak across the C ABI boundary.
