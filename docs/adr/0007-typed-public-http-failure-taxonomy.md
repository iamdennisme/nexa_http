# ADR 0007: Typed Public HTTP Failure Taxonomy

- Status: Accepted
- Date: 2026-11-29

## Context

Transport consumers and adapters (such as `NexaDioHttpClientAdapter`) need stable, programmatic error classification (timeout vs. cancellation vs. TLS vs. network vs. invalid request) without parsing free-form error strings or depending on Rust `reqwest` internals.

## Decision

1. Surface all transport and validation failures as `NexaHttpException` with a closed 7-value `NexaHttpFailureKind` enum:
   - `invalidRequest` — invalid method, relative/unsupported URI, malformed headers, or invalid configuration.
   - `timeout` — connect, read, or request timeout exceeded.
   - `canceled` — canceled before dispatch (`cancelFuture` already completed) or mid-flight (`nexa_http_client_cancel_request`).
   - `tls` — TLS handshake or certificate verification failure.
   - `network` — DNS, TCP connect, connection reset, or proxy transport error.
   - `clientClosed` — request dispatched after `NexaHttpClient.close()`.
   - `unknown` — unclassified native or runtime failure.
2. Rust serializes structured errors into `error_json` (`code`, `message`, optional `details` map including `source_chain`), and `native_error_decoder.dart` decodes them into `NexaHttpException(kind:, message:, uri:, diagnostics:)`.
3. Non-2xx HTTP responses (`4xx`, `5xx`) are normal `NexaHttpResponse` values—never thrown as `NexaHttpException`.
4. Neither Rust nor Dart performs implicit retries on failure.

## Consequences

- `NexaDioHttpClientAdapter` maps `NexaHttpFailureKind` cleanly into `DioExceptionType` (`receiveTimeout`, `cancel`, `badCertificate`, `connectionError`, `unknown`).
- Structured `diagnostics` preserve the Rust error source chain for debugging without coupling callers to Rust error types.
