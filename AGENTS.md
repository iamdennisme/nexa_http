# AGENTS.md

`nexa_http` is a framework-agnostic Rust HTTP transport (`reqwest` + Tokio + uniform C ABI) shipped as a single Pure Dart Native Assets root package (`v3.0.0`), with an optional thin Dio adapter in `packages/nexa_http_dio`.

## Architecture Boundaries

- **Rust (`native/`)**: Owns HTTP execution, TLS, redirects, timeouts, cancellation, response-body lifecycle, and platform proxy discovery across 5 platforms / 6 targets. Keep zero Dart or Flutter semantics here so future bindings (e.g. React Native) reuse the same C ABI.
- **Root Dart package (`lib/`, `hook/`)**: Owns the minimal `NexaHttpClient` transport API (aligned 1:1 with Dio's `HttpClientAdapter`), single `ffigen` bindings, Native Assets build hook, and deterministic native memory release. Zero `dio`, zero `flutter: plugin:`, zero codegen (`freezed`/`build_runner`).
- **Optional Dio adapter (`packages/nexa_http_dio/`)**: Owns `NexaDioHttpClientAdapter implements HttpClientAdapter` and nothing else.
- **Demo (`app/demo/`)**: Flutter Playground + Benchmark targeting `https://httpbin.org`.

## Five Platforms, Six Targets

| Platform | Target | Rust Triple | Artifact |
| --- | --- | --- | --- |
| Android | `arm64` | `aarch64-linux-android` | `nexa_http-native-android-arm64-v8a.so` |
| iOS | `arm64` (device) | `aarch64-apple-ios` | `nexa_http-native-ios-arm64.dylib` |
| iOS | `arm64` (simulator) | `aarch64-apple-ios-sim` | `nexa_http-native-ios-sim-arm64.dylib` |
| macOS | `arm64` (Apple Silicon) | `aarch64-apple-darwin` | `nexa_http-native-macos-arm64.dylib` |
| Windows | `x64` | `x86_64-pc-windows-msvc` | `nexa_http-native-windows-x64.dll` |
| Linux | `x64` | `x86_64-unknown-linux-gnu` | `nexa_http-native-linux-x64.so` |

## Context Pointers

- Read [CODING_STANDARDS.md](CODING_STANDARDS.md) before editing Rust/Dart code, adding public APIs, changing FFI signatures, or writing tests.
- Read [docs/architecture.md](docs/architecture.md) and [CONTEXT-MAP.md](CONTEXT-MAP.md) when changing module boundaries, Native Assets hooks, proxy behavior, or ownership rules.
- Read [docs/verification-playbook.md](docs/verification-playbook.md) before editing `scripts/verification/`, `scripts/release/`, or `.github/workflows/`.
- Read [docs/adr/](docs/adr/) before revisiting architectural decisions (C ABI, single root package, failure taxonomy, release transaction).

## Verification Commands

- Full static + unit + live `httpbin.org` gate: `dart run scripts/workspace_tools.dart verify-static --execution static-linux`
- Regenerate FFI bindings after editing `native/nexa_http_native_core/include/nexa_http_native.h`: `dart run ffigen --config ffigen.yaml`
- Rust checks: `cargo fmt --all -- --check && cargo clippy --workspace --all-targets -- -D warnings && cargo test --workspace`
- Dart root package: `dart analyze && dart test`
- Dio adapter: `cd packages/nexa_http_dio && dart analyze && dart test`
- Demo app: `cd app/demo && flutter analyze && flutter test`
