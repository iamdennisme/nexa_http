# ADR 0006: Request Body Zero-Extra-Copy Ownership Transfer

- Status: Accepted
- Date: 2026-11-29

## Context

HTTP request bodies in Dart arrive as `Uint8List?` (directly from `NexaHttpClient.send` or buffered from `Dio`'s `Stream<Uint8List>` in `NexaDioHttpClientAdapter`). Copying payloads through intermediate Dart wrappers or base64/JSON envelopes wastes memory and CPU across FFI.

## Decision

1. Accept `Uint8List? bodyBytes` directly on `NexaHttpClient.send(...)` with no wrapper `RequestBody` hierarchy.
2. At FFI dispatch, allocate a single contiguous native byte buffer (`calloc<Uint8>(bodyBytes.length)`), copy `bodyBytes` once, pass `(body_ptr, body_len)` into `nexa_http_client_execute_async`, and immediately free the temporary FFI staging buffer after Rust takes ownership of its `Vec<u8>` copy before spawning the Tokio task.
3. For empty or null bodies, pass `(nullptr, 0)` with zero native allocation.

## Consequences

- Request dispatch incurs zero intermediate Dart encoding or wrapper allocations.
- Rust owns its request payload buffer independently of Dart GC and FFI call stack lifetime once `nexa_http_client_execute_async` returns.
