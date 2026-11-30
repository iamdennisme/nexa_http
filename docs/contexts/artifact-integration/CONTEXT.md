# Context: `artifact-integration`

## Purpose

Own the canonical 5-platform / 6-target matrix, Dart Native Assets build hook materialization, clean-host verification, Verification Catalog, and gated immutable release publication.

## Owned Modules

- `hook/build.dart` & `lib/src/native/` — target matrix (`nexa_http_native_target_matrix.dart`), build hook (`nexa_http_native_build_hook.dart`), release consumer downloader + SHA-256 verification (`nexa_http_native_release_consumer.dart`).
- `scripts/build_native_{android,ios,macos,windows,linux,all}.sh` — canonical Rust cross-compilation scripts.
- `scripts/generate_native_asset_manifest.dart`, `scripts/native_abi_verifier.dart`, `scripts/native_artifact_uniqueness.dart`, `scripts/native_payload_identity.dart`.
- `scripts/verification/` & `scripts/workspace_tools.dart` — Verification Catalog (`verify-static`, `verify-integration`, `verify-release-candidate`, `check`, `matrix`).
- `scripts/release/` & `scripts/release_transaction.dart` — immutable candidate assembly, preflight, and compensating GitHub Release publication.
- `.github/workflows/ci.yml` & `.github/workflows/release-native-assets.yml`.

## Invariants

- Only the single active target binary is materialized during a Dart/Flutter build.
- Every staged or downloaded binary must pass SHA-256 digest verification before binding.
- Clean-host runtime smokes and live integration tests run against `https://httpbin.org` (overridable via `--fixture-url`), with zero local HTTP fixture servers.
- Release publication promotes only the exact candidate artifact verified across all 5 blocking platforms (`candidate-android`, `candidate-ios`, `candidate-macos`, `candidate-windows`, `candidate-linux`).
