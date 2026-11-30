# Architecture

`nexa_http` (`v3.0.0`) is a framework-agnostic Rust HTTP transport (`reqwest` + Tokio + uniform C ABI) delivered as a single Pure Dart Native Assets root package, with an optional thin Dio adapter in `packages/nexa_http_dio`.

## Three-Layer Design

```mermaid
flowchart TB
  subgraph Layer3["Layer 3 — Optional Framework Adapter"]
    DioAdapter["packages/nexa_http_dio\nNexaDioHttpClientAdapter implements HttpClientAdapter"]
  end

  subgraph Layer2["Layer 2 — Root Pure Dart Native Assets Package (nexa_http)"]
    PublicApi["lib/nexa_http.dart\nNexaHttpClient · NexaHttpResponse · ResponseBody · NexaHttpException"]
    Transport["lib/src/transport/\nNativeTransport · NativeBindings · NativeErrorDecoder · ResponseBodyOwner"]
    BuildHook["hook/build.dart + lib/src/native/\nSingle ffigen binding · 5-platform / 6-target matrix · SHA-256 verification"]
  end

  subgraph Layer1["Layer 1 — Framework-Agnostic Rust Transport (native/)"]
    Core["native/nexa_http_native_core\nUniform 7-symbol C ABI · Tokio runtime · reqwest · Proxy normalization"]
    AppleProxy["native/nexa_http_native_apple_proxy\nCFNetwork system proxy"]
    AndroidFFI["nexa_http_native_android_ffi\n(arm64)"]
    IosFFI["nexa_http_native_ios_ffi\n(arm64 device + sim)"]
    MacosFFI["nexa_http_native_macos_ffi\n(arm64)"]
    WindowsFFI["nexa_http_native_windows_ffi\n(x64)"]
    LinuxFFI["nexa_http_native_linux_ffi\n(x64)"]
  end

  DioAdapter --> PublicApi
  PublicApi --> Transport
  Transport --> BuildHook
  BuildHook --> AndroidFFI & IosFFI & MacosFFI & WindowsFFI & LinuxFFI
  AndroidFFI & WindowsFFI & LinuxFFI --> Core
  IosFFI & MacosFFI --> AppleProxy --> Core
```

### Layer 1: Rust Native Transport (`native/`)

- **`native/nexa_http_native_core`**: Owns Tokio runtime lifecycle, `reqwest::Client` pool, TLS, redirects, timeouts, inflight cancellation, response-body handles, structured JSON errors, and shared proxy normalization. Contains zero Dart, Flutter, or Dio semantics so future runtimes (such as React Native) can bind directly to the same C ABI.
- **`native/nexa_http_native_apple_proxy`**: Shared `CFNetwork` proxy reader used by iOS and macOS (`RefreshMode::Dynamic`).
- **Five thin platform FFI crates (`android`, `ios`, `macos`, `windows`, `linux`)**: Each supplies its OS `ProxySource` and expands `nexa_http_native_core::export_uniform_ffi!` to export the exact 7-symbol C ABI declared in `native/nexa_http_native_core/include/nexa_http_native.h`.

### Layer 2: Root Pure Dart Native Assets Package (`nexa_http`)

- **Minimal API (`lib/nexa_http.dart`)**:
  - `NexaHttpClient({Duration? timeout, String? userAgent})`
    - `send({required String method, required Uri uri, Map<String, List<String>> headers = const {}, Uint8List? bodyBytes, Duration? timeout, Future<void>? cancelFuture})`
    - `close()`
  - `NexaHttpResponse` (`statusCode`, `headers`, `finalUrl`, `body`)
  - `ResponseBody` (`bytes()`, `string()`, `close()` — strict single consumption + deterministic release)
  - `NexaHttpException` & `NexaHttpFailureKind` (`invalidRequest`, `timeout`, `canceled`, `tls`, `network`, `clientClosed`, `unknown`)
- **Zero forced dependencies**: Pure Dart package (no `flutter`, no `dio`, no `freezed`/`build_runner`).
- **Single Native Assets Hook (`hook/build.dart`)**: Materializes only the active target binary for the current build via one of three verified modes:
  1. Workspace local Cargo build (when developing inside this repo).
  2. Staged candidate directory (`hooks.user_defines.nexa_http.candidate_directory` + `candidate_ref`) with SHA-256 verification.
  3. Pinned GitHub Release download verified against `nexa_http_native_assets_manifest.json` and `SHA256SUMS`.

### Layer 3: Optional Dio Adapter (`packages/nexa_http_dio`)

- Provides `NexaDioHttpClientAdapter implements HttpClientAdapter`.
- Buffers Dio's `Stream<Uint8List>?` request stream into `Uint8List?`, forwards `cancelFuture`, delegates execution to `NexaHttpClient.send(...)`, maps `NexaHttpException` to `DioException`, and returns Dio's `ResponseBody` with status, headers, and redirect metadata.

## Supported Platform & Target Matrix

| Platform | Architecture | SDK | Rust Triple | Release Artifact | Proxy Source |
| --- | --- | --- | --- | --- | --- |
| Android | `arm64` | — | `aarch64-linux-android` | `nexa_http-native-android-arm64-v8a.so` | JVM/system properties (`ConstructionBoundary`) |
| iOS | `arm64` | `iphoneos` | `aarch64-apple-ios` | `nexa_http-native-ios-arm64.dylib` | `CFNetwork` (`Dynamic`) |
| iOS | `arm64` | `iphonesimulator` | `aarch64-apple-ios-sim` | `nexa_http-native-ios-sim-arm64.dylib` | `CFNetwork` (`Dynamic`) |
| macOS | `arm64` | — | `aarch64-apple-darwin` | `nexa_http-native-macos-arm64.dylib` | `CFNetwork` (`Dynamic`) |
| Windows | `x64` | — | `x86_64-pc-windows-msvc` | `nexa_http-native-windows-x64.dll` | WinHTTP (`Dynamic`) |
| Linux | `x64` | — | `x86_64-unknown-linux-gnu` | `nexa_http-native-linux-x64.so` | Env vars (`ConstructionBoundary`) |

## Request & Memory Lifecycle

1. **Dispatch**: Dart validates method/URI/headers, allocates a single contiguous native byte buffer if `bodyBytes != null`, invokes `nexa_http_client_execute_async`, and frees the staging buffer immediately after Rust clones it into its owned `Vec<u8>`.
2. **Async Execution**: Rust runs the request on Tokio and invokes the Dart `NativeCallable.listener` callback once with a pointer to `NexaHttpBinaryResult`.
3. **Cancellation**: Completing `cancelFuture` calls `nexa_http_client_cancel_request(client_handle, request_id)` and completes the Dart future with `NexaHttpFailureKind.canceled`. Rust's Callback Commit Linearization guarantees the request either commits its callback or is canceled, never both.
4. **Metadata & Body Ownership**: Dart copies `status_code`, `final_url`, `headers_json`, and `error_json` out of `NexaHttpBinaryResult` *before* calling `nexa_http_binary_result_free`. Non-empty payloads transfer ownership of `body_handle` to `NativeResponseBodyOwner`, released deterministically by `bytes()`, `string()`, or `close()` (with a `Finalizer` fallback).

## Further Reading

- [CONTEXT-MAP.md](../CONTEXT-MAP.md) — bounded contexts and invariants.
- [CODING_STANDARDS.md](../CODING_STANDARDS.md) — Rust, Dart, FFI, and testing standards.
- [docs/verification-playbook.md](verification-playbook.md) — Verification Catalog, CI matrices, and release transaction workflow.
- [docs/adr/](adr/) — Architecture Decision Records (`0001`–`0008`).
