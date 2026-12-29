#!/usr/bin/env bash
#
# mayhem/build.sh — build this repo's cargo-fuzz target(s) as sanitized libFuzzer
# binaries (OSS-Fuzz Rust path: cargo-fuzz + ASan via RUSTFLAGS). EDIT per repo.
#
# Runs inside the commit image (RUST mayhem/Dockerfile) as `mayhem` in /mayhem.
# The Rust toolchain + cargo registry live at $CARGO_HOME=/opt/toolchains/rust/cargo
# (pinned by the Dockerfile ENV — absolute, $HOME-independent).
#
# AIR-GAPPED CONTRACT (SPEC §6.5): the PATCH tier re-runs THIS script OFFLINE.
#   - This FIRST build (in CI, online) populates the cargo registry under $CARGO_HOME.
#   - The PATCH re-run resolves crates from that cache. The rlenv runtime exports
#     CARGO_NET_OFFLINE=true for the re-run so cargo won't try to refresh the
#     crates.io index over the (absent) network — so do NOT hard-code `--offline`
#     here (it would break this first, online build).
#   - For a FULLY self-contained image (no runtime flag needed) instead vendor:
#       cargo vendor --versioned-dirs vendor   # commit vendor/ + a .cargo/config.toml
#     with [source.crates-io] replace-with = "vendored-sources".
set -euo pipefail

# clang rejects SOURCE_DATE_EPOCH='' — must be unset or a valid integer.
[ -n "${SOURCE_DATE_EPOCH:-}" ] || unset SOURCE_DATE_EPOCH

: "${MAYHEM_JOBS:=$(nproc)}"
# cargo-fuzz has no --jobs flag; cargo reads parallelism from CARGO_BUILD_JOBS.
export CARGO_BUILD_JOBS="$MAYHEM_JOBS"

cd "$SRC"

# OSS-Fuzz Rust libFuzzer+ASan flags. cargo-fuzz sets the ASan flag itself, but we
# pin it explicitly. --cfg fuzzing matches libfuzzer-sys; force-frame-pointers aids
# ASan backtraces. The rlenv PATCH tier prepends `-C debuginfo=2`; we don't fight it.
# Rust ignores clang's $SANITIZER_FLAGS (ASan+UBSan for C); ASan comes from -Zsanitizer below.
# DWARF <= 3 (SPEC 6.2 item 10); rustc nightly takes -Zdwarf-version.
: "${RUST_DEBUG_FLAGS:=-C debuginfo=2 -Zdwarf-version=3}"
export RUSTFLAGS="${RUSTFLAGS:-} --cfg fuzzing -Zsanitizer=address -Cforce-frame-pointers ${RUST_DEBUG_FLAGS}"

# EDIT: the cargo-fuzz crate directory. Use upstream's own fuzz/ when it builds on
# the pinned nightly; otherwise add an ADDITIVE mayhem/fuzz/ crate (leaves upstream
# untouched) and point --fuzz-dir at it.
FUZZ_DIR="mayhem/fuzz"
TRIPLE="x86_64-unknown-linux-gnu"

# Discover every target from the crate's fuzz_targets/ dir (one binary per target).
FUZZ_TARGETS=()
for f in "$FUZZ_DIR"/fuzz_targets/*.rs; do
  FUZZ_TARGETS+=("$(basename "${f%.*}")")
done
[ "${#FUZZ_TARGETS[@]}" -gt 0 ] || { echo "ERROR: no fuzz targets under $FUZZ_DIR/fuzz_targets/" >&2; exit 1; }

# libfuzzer-sys compiles libFuzzer's C++ with the cc crate, whose clang default is DWARF 5.
export CFLAGS="${CFLAGS:-} -g -gdwarf-3"
export CXXFLAGS="${CXXFLAGS:-} -g -gdwarf-3"

# rustc's bundled ASan runtime (compiler-rt) carries DWARF 5 and is linked first, and the DWARF gate reads
# the FIRST compile unit. A tiny DWARF-3 "anchor" object is prepended to every link via a clang wrapper,
# so the first CU is DWARF 3 (the project's own code is DWARF 3 through -Zdwarf-version=3).
ANCHOR_DIR="$SRC/$FUZZ_DIR/target/dwarf-anchor"
mkdir -p "$ANCHOR_DIR"
echo 'int mayhem_dwarf3_anchor;' > "$ANCHOR_DIR/anchor.c"
clang -g -gdwarf-3 -c "$ANCHOR_DIR/anchor.c" -o "$ANCHOR_DIR/anchor.o"
# lsan_off.cc: __lsan_is_turned_off() hook, linked into every binary (LeakSanitizer off, ASan stays on).
clang++ -g -gdwarf-3 -c mayhem/lsan_off.cc -o "$ANCHOR_DIR/lsan_off.o"
printf '#!/bin/sh\nexec clang "%s" "%s" "$@"\n' "$ANCHOR_DIR/anchor.o" "$ANCHOR_DIR/lsan_off.o" > "$ANCHOR_DIR/cc-anchor"
chmod +x "$ANCHOR_DIR/cc-anchor"
export CARGO_TARGET_X86_64_UNKNOWN_LINUX_GNU_LINKER="$ANCHOR_DIR/cc-anchor"

echo "=== cargo fuzz build (image nightly, ASan via RUSTFLAGS) ==="
echo "RUSTFLAGS=$RUSTFLAGS"
echo "targets: ${FUZZ_TARGETS[*]}"

# Use the image's DEFAULT toolchain (the Dockerfile pinned it). A `+toolchain`
# override would make rustup try to install another channel into the locked /opt/rust.
for t in "${FUZZ_TARGETS[@]}"; do
  echo "--- building fuzz target: $t ---"
  cargo fuzz build --fuzz-dir "$FUZZ_DIR" -O --debug-assertions "$t"
  bin="$SRC/$FUZZ_DIR/target/$TRIPLE/release/$t"
  [ -x "$bin" ] || { echo "ERROR: expected fuzz binary not found at $bin" >&2; exit 1; }
  cp "$bin" "/mayhem/$t"
  echo "built /mayhem/$t"
done

# Test oracle: upstream's own tests, built with the project's NORMAL flags (no sanitizer, no fuzz cfg)
# into a separate target dir, so test.sh only RUNS them: the lib unit tests, the bin-crate unit tests
# (src/completers, src/prompt) and the cicada binary that tests/test_scripts.sh drives.
echo "=== building unit tests and the cicada binary (normal flags) ==="
(
  unset RUSTFLAGS
  export CARGO_TARGET_DIR="$SRC/target"
  find_exe() {
    python3 -c 'import sys,json
for l in sys.stdin:
    try: m=json.loads(l)
    except Exception: continue
    if m.get("reason")=="compiler-artifact" and m.get("executable") and m["profile"]["test"]:
        print(m["executable"])' | tail -n1
  }
  exe=$(cargo test --lib --no-run --message-format=json 2>/dev/null | find_exe)
  [ -n "$exe" ] && [ -x "$exe" ] || { echo "ERROR: unit test binary not found" >&2; exit 1; }
  cp "$exe" "$SRC/target/cicada-unit-tests"
  exe=$(cargo test --bins --no-run --message-format=json 2>/dev/null | find_exe)
  [ -n "$exe" ] && [ -x "$exe" ] || { echo "ERROR: bin test binary not found" >&2; exit 1; }
  cp "$exe" "$SRC/target/cicada-bin-tests"
  cargo build
  [ -x "$SRC/target/debug/cicada" ] || { echo "ERROR: target/debug/cicada not built" >&2; exit 1; }
)
echo "build.sh complete"
