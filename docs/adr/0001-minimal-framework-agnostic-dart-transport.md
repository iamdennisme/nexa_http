# ADR 0001: Minimal Framework-Agnostic Dart Transport & Optional Dio Adapter

- Status: Accepted
- Date: 2026-11-29

## Context

Earlier versions of `nexa_http` exposed an OkHttp-style builder/call/request surface (`NexaHttpClientBuilder`, `NexaHttpRequest`, `NexaHttpCall`, `NexaHttpHeaders`, `NexaHttpClientConfig`) alongside internal `freezed` and `json_serializable` codegen. At the same time, real Dart/Flutter applications rely on high-level HTTP clients such as Dio for interceptors, JSON serialization, `FormData`, base URLs, and retry policies—while `nexa_http` also aims to reuse its Rust core from future host runtimes (such as React Native).

Duplicating high-level HTTP client ergonomics inside `nexa_http` adds API bloat, extra dependencies, and boilerplate without replacing Dio.

## Decision

1. Split the repository into three clean layers:
   - **Layer 1 (`native/`)**: Framework-agnostic Rust HTTP transport (`reqwest` + Tokio + uniform C ABI) with zero Dart or Flutter semantics.
   - **Layer 2 (Root package `nexa_http`)**: Pure Dart transport exposing a minimal 4-type API aligned 1:1 with Dio's `HttpClientAdapter`:
     - `NexaHttpClient({Duration? timeout, String? userAgent})` with `send({required String method, required Uri uri, Map<String, List<String>> headers = const {}, Uint8List? bodyBytes, Duration? timeout, Future<void>? cancelFuture})` and `close()`.
     - `NexaHttpResponse` (`statusCode`, `headers`, `finalUrl`, `body`).
     - `ResponseBody` (`bytes()`, `string()`, `close()`).
     - `NexaHttpException` + `NexaHttpFailureKind`.
   - **Layer 3 (`packages/nexa_http_dio/`)**: Optional thin adapter package providing `NexaDioHttpClientAdapter implements HttpClientAdapter`.
2. Remove `freezed`, `json_serializable`, `build_runner`, and `dio` from the root `nexa_http` package.

## Consequences

- Root `nexa_http` is usable in pure Dart CLI/server apps, Flutter apps, or behind Dio with zero forced framework or codegen dependencies.
- High-level client features (interceptors, retries, transformers, base URLs) stay in Dio or caller code; transport performance, TLS, redirects, proxies, and cancellation stay in Rust.
- Future bindings (e.g. React Native TurboModule/JSI) can sit directly on Layer 1 without touching Layer 2 or Layer 3.
