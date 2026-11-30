# nexa_http

[中文说明](README.zh-CN.md)

A framework-agnostic Rust HTTP transport (`reqwest` + Tokio + uniform 7-symbol C ABI) delivered as a single Pure Dart Native Assets package (`v3.0.0`), with an optional thin Dio adapter (`packages/nexa_http_dio`).

## Highlights

- **Single root Pure Dart Native Assets package**: Add one dependency (`nexa_http`) with zero platform carrier packages, zero `flutter: plugin:` shells, zero `dio`, and zero codegen (`freezed`/`build_runner`).
- **Five platforms, six canonical targets**:
  - Android (`arm64-v8a`)
  - iOS (`arm64` device + `arm64` simulator)
  - macOS (`arm64`, Apple Silicon)
  - Windows (`x64`)
  - Linux (`x64`)
- **Minimal transport API**: Aligned 1:1 with Dio's `HttpClientAdapter` (`NexaHttpClient`, `NexaHttpResponse`, `ResponseBody`, `NexaHttpException`, `NexaHttpFailureKind`).
- **OS-native proxy discovery**: Android system properties, Apple `CFNetwork` (iOS/macOS), WinHTTP (Windows), and `HTTP(S)_PROXY`/`ALL_PROXY`/`NO_PROXY` (Linux).
- **Deterministic memory ownership**: Single-consumption `ResponseBody` with explicit `close()` and `Finalizer` safety net, non-blocking async FFI callbacks, and inflight request cancellation.

## Installation

### Root Transport Package (`nexa_http`)

```yaml
dependencies:
  nexa_http:
    git:
      url: https://github.com/iamdennisme/nexa_http.git
      ref: v3.0.0
```

### Optional Dio Adapter (`nexa_http_dio`)

```yaml
dependencies:
  dio: ^5.8.0
  nexa_http:
    git:
      url: https://github.com/iamdennisme/nexa_http.git
      ref: v3.0.0
  nexa_http_dio:
    git:
      url: https://github.com/iamdennisme/nexa_http.git
      ref: v3.0.0
      path: packages/nexa_http_dio
```

## Quick Start

### Direct Transport Usage

```dart
import 'dart:convert';
import 'dart:typed_data';

import 'package:nexa_http/nexa_http.dart';

Future<void> main() async {
  final client = NexaHttpClient(
    timeout: const Duration(seconds: 15),
    userAgent: 'my-app/1.0',
  );
  try {
    final response = await client.send(
      method: 'POST',
      uri: Uri.parse('https://httpbin.org/post'),
      headers: const {'content-type': ['application/json']},
      bodyBytes: Uint8List.fromList(utf8.encode('{"hello":"nexa"}')),
    );
    print('status=${response.statusCode} finalUrl=${response.finalUrl}');
    print(await response.body.string());
  } finally {
    await client.close();
  }
}
```

### With Dio (`NexaDioHttpClientAdapter`)

```dart
import 'package:dio/dio.dart';
import 'package:nexa_http_dio/nexa_http_dio.dart';

Future<void> main() async {
  final dio = Dio(BaseOptions(baseUrl: 'https://httpbin.org'))
    ..httpClientAdapter = NexaDioHttpClientAdapter();
  try {
    final response = await dio.get<Map<String, dynamic>>('/get');
    print(response.statusCode);
    print(response.data);
  } finally {
    dio.close();
  }
}
```

## Repository Layout

- `native/` — Rust workspace (`nexa_http_native_core`, `nexa_http_native_apple_proxy`, and 5 platform FFI crates: `android`, `ios`, `macos`, `windows`, `linux`).
- `lib/` & `hook/` — Root Pure Dart Native Assets package (`nexa_http`).
- `packages/nexa_http_dio/` — Optional thin Dio `HttpClientAdapter`.
- `app/demo/` — Flutter Playground & Benchmark app targeting `https://httpbin.org`.
- `scripts/` — Native build scripts, Verification Catalog (`workspace_tools.dart`), and immutable release transaction (`release_transaction.dart`).

## Development & Verification

```bash
# Full static + Rust + Dart + Flutter + live httpbin.org test gate
dart run scripts/workspace_tools.dart verify-static --execution static-linux

# Run the Flutter demo app on macOS
cd app/demo && flutter run -d macos
```

## Documentation

- [Architecture](docs/architecture.md)
- [Context Map](CONTEXT-MAP.md)
- [Coding Standards](CODING_STANDARDS.md)
- [Verification Playbook](docs/verification-playbook.md)
- [ADRs](docs/adr/)
