# Context Map

Bounded contexts in `nexa_http` (`v3.0.0`) and their explicit seams.

```mermaid
flowchart LR
  Caller["Dart / Flutter App or Dio"] --> TransportApi["transport-api\n(lib/nexa_http.dart,\npackages/nexa_http_dio)"]
  TransportApi --> NativeTransport["native-transport\n(lib/src/transport,\nnative/nexa_http_native_core)"]
  NativeTransport --> PlatformCap["platform-capability\n(native/nexa_http_native_*_ffi,\napple_proxy)"]
  ArtifactInt["artifact-integration\n(hook/build.dart,\nscripts/verification, scripts/release)"] -. "materializes & verifies\n6 target binaries" .-> NativeTransport
```

| Context | Code Roots | Responsibility | Reference |
| --- | --- | --- | --- |
| `transport-api` | `lib/nexa_http.dart`, `lib/src/api/`, `packages/nexa_http_dio/` | Minimal Pure Dart transport contract (`NexaHttpClient`, `NexaHttpResponse`, `ResponseBody`, `NexaHttpException`) and optional Dio `HttpClientAdapter`. | [CONTEXT.md](docs/contexts/transport-api/CONTEXT.md) |
| `native-transport` | `lib/src/transport/`, `lib/src/native/nexa_http_native_ffi.dart`, `native/nexa_http_native_core/` | Uniform C ABI, Tokio + `reqwest` async execution, cancellation linearization, error decoding, and response body ownership. | [CONTEXT.md](docs/contexts/native-transport/CONTEXT.md) |
| `platform-capability` | `native/nexa_http_native_{android,ios,macos,windows,linux}_ffi/`, `native/nexa_http_native_apple_proxy/` | Platform FFI cdylib exports and OS-native proxy discovery (`ProxySource`). | [CONTEXT.md](docs/contexts/platform-capability/CONTEXT.md) |
| `artifact-integration` | `hook/build.dart`, `lib/src/native/`, `scripts/`, `.github/workflows/` | 5-platform / 6-target matrix, Native Assets materialization, ABI/uniqueness verification, Verification Catalog, and immutable release transaction. | [CONTEXT.md](docs/contexts/artifact-integration/CONTEXT.md) |
