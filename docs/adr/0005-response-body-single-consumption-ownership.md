# ADR 0005: ResponseBody Single-Consumption Ownership & Deterministic Release

- Status: Accepted
- Date: 2026-11-29

## Context

Response payloads are allocated in Rust and returned to Dart as a raw pointer (`body_handle`) paired with `body_len`. Copying response bytes eagerly on every callback wastes memory if the caller discards the body (e.g. non-2xx checks or `HEAD`), while allowing repeated reads from an unmanaged pointer risks use-after-free or native memory leaks.

## Decision

1. Wrap every response payload in `ResponseBody` backed by a `ResponseBodyOwner` (`NativeResponseBodyOwner` in production, `BufferedResponseBodyOwner` for empty bodies and tests).
2. Enforce strict single-consumption semantics:
   - `await body.bytes()` copies bytes into a Dart `Uint8List` and immediately releases the native buffer via `nexa_http_response_body_free`.
   - `await body.string()` decodes UTF-8 from `bytes()` and releases the buffer.
   - `body.close()` releases the buffer without copying. Calling `close()` repeatedly is idempotent.
   - Calling `bytes()` or `string()` after consumption or `close()` throws `StateError`.
3. Attach a Dart `Finalizer` to `NativeResponseBodyOwner` as a leak safety net; detach it immediately on explicit release so native memory is never double-freed.
4. Capture all response metadata (`status_code`, `final_url`, `headers_json`, `body_len`, `body_handle`) from the C result struct before calling `nexa_http_binary_result_free`.

## Consequences

- Callers get deterministic native memory release with zero double-free or use-after-free risk.
- Empty bodies (`body_len == 0`) free the result struct immediately after reading `status_code` and metadata, avoiding unnecessary native handles.
