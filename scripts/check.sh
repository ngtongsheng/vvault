#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

cargo fmt --all --check
cargo clippy --locked --all-targets -- -D warnings
cargo test --locked
case "$(uname -s)" in
  MINGW* | MSYS*)
    # Type-checks the Mac code without a Mac; running it needs one.
    cargo check --locked --all-targets --target aarch64-apple-darwin
    ;;
esac
