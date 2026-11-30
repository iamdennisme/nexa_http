# Context: `transport-api`

## Purpose

Provide a minimal, framework-agnostic Pure Dart HTTP transport surface (`nexa_http`) aligned 1:1 with Dio's `HttpClientAdapter`, plus an optional thin Dio adapter (`packages/nexa_http_dio`).

## Owned Modules

- `lib/nexa_http.dart` — public barrel exporting exactly 5 symbols:
  - `NexaHttpClient`
  - `NexaHttpResponse`
  - `ResponseBody`
  - `NexaHttpException`
  - `NexaHttpFailureKind`
- `lib/src/api/` — immutable public types and request/client validation.
- `packages/nexa_http_dio/` — `NexaDioHttpClientAdapter implements HttpClientAdapter`.

## Invariants

- Root `nexa_http` has zero `dio`, zero `flutter`, and zero codegen (`freezed`/`build_runner`) dependencies.
- `NexaHttpClient.send(...)` returns `NexaHttpResponse` for all valid HTTP status codes (including `4xx`/`5xx`) and throws `NexaHttpException` only for transport, timeout, cancellation, TLS, client-closed, or invalid-request failures.
- `ResponseBody` enforces single consumption (`bytes()` / `string()`) and idempotent `close()`.
- `NexaHttpClient` performs zero silent retries.
