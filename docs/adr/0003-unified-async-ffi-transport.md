# ADR 0003: Unified Async FFI Transport & Simplified Uniform C ABI

- Status: Accepted
- Date: 2026-11-29

## Context

Supporting five platforms across Dart (and future non-Dart hosts) requires a narrow, stable ABI that avoids platform-specific C signatures, blocking host UI threads, or redundant JSON serialization of binary payloads.

## Decision

1. All five platform FFI crates (`android`, `ios`, `macos`, `windows`, `linux`) re-export the exact same 7-symbol public C ABI declared in `native/nexa_http_native_core/include/nexa_http_native.h`:
   - `nexa_http_client_create`
   - `nexa_http_client_destroy`
   - `nexa_http_client_execute_async`
   - `nexa_http_client_cancel_request`
   - `nexa_http_binary_result_free`
   - `nexa_http_response_body_free`
   - `nexa_http_string_free`
2. Requests execute asynchronously on a shared Tokio runtime inside `nexa_http_native_core` and deliver completion via `NativeCallable.listener` callbacks—never blocking the Dart isolate or UI thread.
3. Client configuration passes only `timeout_ms` and `user_agent` (`NexaHttpClientConfigArgs`). Per-request headers are owned by the caller/adapter and passed on `NexaHttpRequestArgs`.
4. Every platform artifact is verified by `scripts/native_abi_verifier.dart` to export the exact canonical symbol set (zero missing, zero unexpected `nexa_http_*` exports).

## Consequences

- Dart interacts with one binding file and one `NativeTransport` implementation across all five platforms.
- Adding or auditing a platform FFI crate requires only wiring its platform `ProxySource` into `nexa_http_native_core::export_uniform_ffi!`.
- Callback delivery and cancellation follow Callback Commit Linearization: a request completes via callback or is suppressed by cancellation, never both.
