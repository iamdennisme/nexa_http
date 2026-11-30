# ADR 0004: Platform-Owned Proxy Runtime State (Five Platforms)

- Status: Accepted
- Date: 2026-11-29

## Context

Each operating system exposes proxy configuration differently, and reading proxy settings on every request or leaking OS types across the C ABI would hurt latency and portability.

## Decision

Keep proxy discovery strictly inside each platform's Rust FFI crate behind `nexa_http_native_core::ProxySource`, with explicit refresh policies:

- **Android (`nexa_http_native_android_ffi`)**: Reads JVM/system proxy properties (`http.proxyHost`, `http.proxyPort`, `https.proxyHost`, `https.proxyPort`, `http.nonProxyHosts`) at client construction boundary (`RefreshMode::ConstructionBoundary`).
- **iOS (`nexa_http_native_ios_ffi`) & macOS (`nexa_http_native_macos_ffi`)**: Share `native/nexa_http_native_apple_proxy`, reading Apple `CFNetworkCopySystemProxySettings` with live change refresh (`RefreshMode::Dynamic`).
- **Windows (`nexa_http_native_windows_ffi`)**: Reads WinHTTP current-user IE proxy configuration with dynamic refresh (`RefreshMode::Dynamic`).
- **Linux (`nexa_http_native_linux_ffi`)**: Reads standard environment variables (`HTTPS_PROXY`, `HTTP_PROXY`, `ALL_PROXY`, `SOCKS_PROXY`, `NO_PROXY` and lowercase variants) with `RefreshMode::ConstructionBoundary`.

## Consequences

- `nexa_http_native_core` normalizes proxy snapshots uniformly (scheme validation, `NO_PROXY` matching, `reqwest::Proxy` construction) and shares one cross-platform normalization test fixture (`proxy_normalization_cases.rs`).
- Dart and future host bindings require zero proxy-specific FFI configuration or platform channel boilerplate.
