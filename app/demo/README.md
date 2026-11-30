# nexa_http Demo App

Two-part interactive Flutter demo targeting `https://httpbin.org`:

- **Functional**: 15 built-in scenarios (`GET`, `POST`, `PUT`, `PATCH`, `DELETE`, `HEAD`, `Headers & UA`, `Redirect`, `204`, `404`, `500`, `Binary 4 KB`, `PNG Image`, `Timeout`, `Cancel`) with single-engine (`Dio`, `Dio (Rust)`, `nexa_http`) and side-by-side **Compare** (`Dio` vs `Dio (Rust)`) modes plus `Run All`.
- **Performance**: Concurrent benchmark comparing `Dio` vs `Dio (Rust)` (or `Dart HttpClient` vs `nexa_http`) with latency bars (`First`, `P50`, `Avg`, `P95`, `P99`), throughput, and failure breakdown.

## Run & Test

```bash
cd app/demo
flutter pub get
flutter run -d macos

# Unit & widget tests
flutter analyze && flutter test

# Live macOS integration test
flutter test integration_test/macos_live_httpbin_test.dart -d macos
```
