# nexa_http

[English README](README.md)

`nexa_http` 是一个与 UI 框架解耦的 Rust HTTP 传输内核（`reqwest` + Tokio + 统一 7 符号 C ABI），以单一根包 Pure Dart Native Assets（`v3.0.0`）交付，并提供可选的薄层 Dio 适配器（`packages/nexa_http_dio`）。

## 核心特性

- **单一根包 Pure Dart Native Assets**：只需引入 1 个依赖（`nexa_http`），零平台 carrier 空壳包、零 `flutter: plugin:` 配置、根包零 `dio` 依赖、零代码生成（`freezed` / `build_runner`）。
- **五平台六目标全覆盖**：
  - Android（`arm64-v8a`）
  - iOS（`arm64` 真机 + `arm64` 模拟器）
  - macOS（`arm64`，Apple Silicon）
  - Windows（`x64`）
  - Linux（`x64`）
- **极简传输层 API**：与 Dio `HttpClientAdapter` 1:1 对齐（`NexaHttpClient`、`NexaHttpResponse`、`ResponseBody`、`NexaHttpException`、`NexaHttpFailureKind`）。
- **原生系统代理发现**：Android 系统属性、Apple `CFNetwork`（iOS/macOS）、WinHTTP（Windows）、Linux 环境变量（`HTTP(S)_PROXY`/`ALL_PROXY`/`NO_PROXY`）。
- **确定性内存与取消语义**：单次消费 `ResponseBody`（显式 `close()` + `Finalizer` 兜底）、非阻塞异步 FFI 回调以及飞行中请求取消。

## 安装

### 仅使用传输层根包（`nexa_http`）

```yaml
dependencies:
  nexa_http:
    git:
      url: https://github.com/iamdennisme/nexa_http.git
      ref: v3.0.0
```

### 搭配 Dio 使用（`nexa_http_dio`）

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

## 快速开始

### 直接调用 `NexaHttpClient`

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

### 作为 Dio 底层适配器使用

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

## 仓库结构

- `native/` — Rust 工作区（`nexa_http_native_core`、`nexa_http_native_apple_proxy` 及 5 个平台 FFI crate：`android`、`ios`、`macos`、`windows`、`linux`）。
- `lib/` 与 `hook/` — 根包 Pure Dart Native Assets（`nexa_http`）。
- `packages/nexa_http_dio/` — 可选薄层 Dio `HttpClientAdapter`。
- `app/demo/` — 面向 `https://httpbin.org` 的 Flutter Playground 与 Benchmark 示例应用。
- `scripts/` — 原生构建脚本、Verification Catalog（`workspace_tools.dart`）与不可变发布事务（`release_transaction.dart`）。

## 开发与验证

```bash
# 一键运行静态检查、Rust、Dart、Flutter 与实时 httpbin.org 测试门禁
dart run scripts/workspace_tools.dart verify-static --execution static-linux

# 启动 macOS 示例应用
cd app/demo && flutter run -d macos
```

## 相关文档

- [架构设计](docs/architecture.md)
- [限界上下文地图](CONTEXT-MAP.md)
- [编码规范](CODING_STANDARDS.md)
- [验证手册](docs/verification-playbook.md)
- [架构决策记录（ADR）](docs/adr/)
