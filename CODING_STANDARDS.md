# Coding Standards

Engineering rules for `nexa_http`. Every change in Rust, Dart, Native Assets, verification tooling, or tests must satisfy these standards.

## 1. Layering & Public Surface

- **Framework-agnostic Rust**: `native/` exposes only HTTP transport primitives over `native/nexa_http_native_core/include/nexa_http_native.h`. Keep Dart, Flutter, and Dio concepts out of Rust crates.
- **Minimal root Dart surface**: `lib/nexa_http.dart` exports only `NexaHttpClient`, `NexaHttpResponse`, `ResponseBody`, `NexaHttpException`, and `NexaHttpFailureKind`. Hide FFI bindings, hooks, target matrix, and transport internals under `lib/src/`.
- **Zero hidden dependencies in root package**: Root `pubspec.yaml` stays pure Dart (`hooks`, `code_assets`, `ffi`, `crypto`, `path`, `http`). Keep `dio` isolated to `packages/nexa_http_dio`.
- **Hand-written value types**: Write plain immutable Dart classes without `freezed`, `json_serializable`, or `build_runner`.

## 2. FFI & Memory Ownership

- **Single FFI seam**: `lib/src/native/nexa_http_native_ffi.dart` (generated via `dart run ffigen --config ffigen.yaml`) is the sole FFI binding file. Keep `@ffi.DefaultAsset('package:nexa_http/src/native/nexa_http_native_ffi.dart')` intact.
- **Copy before free**: Capture every scalar field (`status_code`, `final_url`, `headers_json`, `error_json`, `body_len`) from a native result struct before calling `freeBinaryResult`.
- **Single-consumption `ResponseBody`**: Every `NexaHttpResponse.body` is consumed at most once (`bytes()` or `string()`) or explicitly released via `close()`. Attach a `Finalizer` as a leak safety net and detach it immediately on explicit release.
- **Callback Commit Linearization (Rust)**: A request completes either by delivering its async callback or by cancellation suppressing the callback—never both. Keep request registry removal and `close()` drain checks atomic under the same state transition.
- **Platform proxy isolation**: Keep OS proxy discovery inside platform FFI crates (`android`, `ios`, `macos`, `windows`, `linux`) and shared Apple `CFNetwork` logic in `nexa_http_native_apple_proxy`. Never leak platform proxy types into the C ABI.

## 3. Clean Cutover Discipline

- **Single authoritative path**: Replace legacy structures directly rather than adding compatibility aliases, dual-track fallbacks, or deprecated wrappers.
- **No silent SDK retries**: Production transport code in `native/` and `lib/` must surface failures directly via `NexaHttpException`. Never add implicit retry loops in SDK code.
- **Single source of truth for targets**: `lib/src/native/nexa_http_native_target_matrix.dart` is the sole authority for the 5-platform / 6-target matrix and asset naming. Verification scripts and release transactions derive from it.

## 4. Testing & Live Integration

- **No local HTTP test servers**: Live integration tests target `https://httpbin.org` (overridable via `NEXA_HTTP_TEST_BASE_URL` or `--fixture-url`). Do not add `TcpListener`, `HttpServer.bind`, or `fixture_server` suites.
- **Harness-only transient retries**: Test harnesses may retry transient `502`/`503`/`504` responses from public `httpbin.org` with bounded backoff. Keep retry helpers strictly inside `test/`, `native/.../tests/`, and `scripts/verification/`.
- **Test the public contract and seam**: Exercise `NexaHttpClient` through `NexaHttpTransport` fakes for deterministic edge cases (validation, pre-cancel, failure mapping, single consumption) and through live Native Assets FFI tests for end-to-end verification.
- **Keep generated bindings fresh**: Any change to `nexa_http_native.h` must be accompanied by `dart run ffigen --config ffigen.yaml` so `git diff --exit-code lib/src/native/nexa_http_native_ffi.dart` stays clean.
