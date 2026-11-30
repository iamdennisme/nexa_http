# Context: `native-transport`

## Purpose

Bridge Dart (and future non-Dart hosts) to the shared Rust `reqwest` + Tokio HTTP engine over one uniform, non-blocking C ABI.

## Owned Modules

- `native/nexa_http_native_core/` — C header (`include/nexa_http_native.h`), `export_uniform_ffi!` macro, client registry, Tokio runtime, request execution, cancellation registry, proxy normalization, and structured error serialization.
- `lib/src/native/nexa_http_native_ffi.dart` — single `ffigen`-generated Dart FFI binding file.
- `lib/src/transport/` — `NativeBindings`, `NativeTransport`, `NativeErrorDecoder`, and `ResponseBodyOwner`.

## Invariants

- The public C ABI consists of exactly 7 symbols (`nexa_http_client_{create,destroy,execute_async,cancel_request}`, `nexa_http_{binary_result,response_body,string}_free`).
- Every async call delivers either its completion callback or cancellation suppression—never both (Callback Commit Linearization).
- Dart copies every scalar and metadata field out of `NexaHttpBinaryResult` before calling `freeBinaryResult`.
- `NativeResponseBodyOwner` releases native buffers deterministically on consumption/`close()`, backed by a `Finalizer` safety net.
- Rust core remains 100% free of Dart, Flutter, or Dio concepts.
