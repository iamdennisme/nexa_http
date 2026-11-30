#!/usr/bin/env bash
set -euo pipefail

source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/build_native_common.sh"

parse_native_build_args "$@"
validate_requested_targets x86_64-unknown-linux-gnu
RUST_CRATE_DIR="${REPO_ROOT}/native/nexa_http_native_linux_ffi"
CARGO_MANIFEST_PATH="${RUST_CRATE_DIR}/Cargo.toml"

if [[ "${OSTYPE:-}" != linux* ]]; then
  die 'Linux build must run on a Linux host.'
fi

require_command cargo
require_command rustup

ensure_rust_targets "${TARGETS[@]}"

for target in "${TARGETS[@]}"; do
  build_args=(build --manifest-path "${CARGO_MANIFEST_PATH}" --target "${target}")
  if [[ "${PROFILE}" == 'release' ]]; then
    build_args+=(--release)
  fi
  log "Building Linux native library (${target}, ${PROFILE})"
  cargo "${build_args[@]}"
  source_file="${WORKSPACE_CARGO_TARGET_DIR}/${target}/${PROFILE}/libnexa_http_native_linux_ffi.so"
  [[ -f "${source_file}" ]] || die "Expected output not found: ${source_file}"
  atomic_copy "${source_file}" "${OUTPUT_DIR}/nexa_http-native-linux-x64.so"
done

log "Prepared Linux native library in ${OUTPUT_DIR}"
