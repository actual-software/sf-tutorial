#!/usr/bin/env bash

# Install the pinned versions of bd, dolt and gc into ~/.local/bin.
#
# The constants below are the single source of truth for all three pins.
# preflight.sh and bootstrap.sh read them from here rather than restating them,
# so changing a version means editing exactly one line, plus Dolt's digests
# below when DOLT_VERSION moves. All three come from release archives, each
# checked against its release's SHA-256 before it is installed.
  set -euo pipefail

  BD_VERSION=1.3.4
  DOLT_VERSION=2.7.9
  GC_VERSION=1.5.1
  # Not installed here. Cloud boxes ship gc built from source at this commit,
  # which reports `dev` instead of a version, so preflight.sh and bootstrap.sh
  # accept it by commit.
  GC_BOX_COMMIT=6112963d2b85086adccb9457751c6d8572aed9c1
  INSTALL_DIR="${HOME}/.local/bin"
  mkdir -p "$INSTALL_DIR"
  
  # Detect OS + arch (darwin/linux, amd64/arm64)
  os=$(uname -s | tr '[:upper:]' '[:lower:]')
  arch=$(uname -m)
  case "$arch" in
    x86_64|amd64) arch=amd64 ;;
    arm64|aarch64) arch=arm64 ;;
    *) echo "Unsupported arch: $arch" >&2; exit 1 ;;
  esac
  case "$os" in
    darwin|linux) ;;
    *) echo "Unsupported OS: $os" >&2; exit 1 ;;
  esac

  # Pick an available SHA-256 checker: sha256sum on Linux, shasum on macOS (and Linux with Perl).
  if command -v sha256sum >/dev/null 2>&1; then
    SHA256_CHECK=(sha256sum -c)
  elif command -v shasum >/dev/null 2>&1; then
    SHA256_CHECK=(shasum -a 256 -c)
  else
    echo "Neither sha256sum nor shasum found; cannot verify checksums." >&2
    exit 1
  fi

  # Dolt publishes no checksum file, so these are the SHA-256 asset digests its
  # GitHub release lists for DOLT_VERSION.
  case "$os-$arch" in
    darwin-amd64) dolt_sha=132d25ac45e522d4262109881fc2ccc683feb73e1f3406bf55c7c36fdef67365 ;;
    darwin-arm64) dolt_sha=50c9d7e3be0a322f3e53047c6c5f61a944c599f4c90e18c5d1474fbd769e3f7f ;;
    linux-amd64) dolt_sha=f0967dfa540c029ccb0d38adc8f27ef2048abd8e33576c1ab8ea57961f57e08f ;;
    linux-arm64) dolt_sha=193585c3abb28ae8385bfb4efef0110867f81eec5b353a4f55a50684648c3f7e ;;
  esac

  tmp=$(mktemp -d) && trap 'rm -rf "$tmp"' EXIT
  cd "$tmp"

  # --- beads (bd) ---
  bd_asset="beads_${BD_VERSION}_${os}_${arch}.tar.gz"
  curl -fsSL -o "$bd_asset" \
    "https://github.com/gastownhall/beads/releases/download/v${BD_VERSION}/${bd_asset}"
  curl -fsSL -o checksums.txt \
    "https://github.com/gastownhall/beads/releases/download/v${BD_VERSION}/checksums.txt"
  "${SHA256_CHECK[@]}" <(grep " ${bd_asset}\$" checksums.txt)
  tar -xzf "$bd_asset"
  install -m 755 bd "${INSTALL_DIR}/bd"

  # --- dolt ---
  dolt_dir="dolt-${os}-${arch}"
  curl -fsSL -o dolt.tar.gz \
    "https://github.com/dolthub/dolt/releases/download/v${DOLT_VERSION}/${dolt_dir}.tar.gz"
  "${SHA256_CHECK[@]}" <(printf '%s  dolt.tar.gz\n' "$dolt_sha")
  tar -xzf dolt.tar.gz
  install -m 755 "${dolt_dir}/bin/dolt" "${INSTALL_DIR}/dolt"

  # --- gascity (gc) ---
  gc_asset="gascity_${GC_VERSION}_${os}_${arch}.tar.gz"
  curl -fsSL -o "$gc_asset" \
    "https://github.com/gastownhall/gascity/releases/download/v${GC_VERSION}/${gc_asset}"
  curl -fsSL -o gc-checksums.txt \
    "https://github.com/gastownhall/gascity/releases/download/v${GC_VERSION}/gascity_${GC_VERSION}_checksums.txt"
  "${SHA256_CHECK[@]}" <(grep " ${gc_asset}\$" gc-checksums.txt)
  mkdir gc-release
  tar -xzf "$gc_asset" -C gc-release
  install -m 755 gc-release/gc "${INSTALL_DIR}/gc"

  # Verify. Each tool's first line comes from captured output: under pipefail,
  # `| head -1` ends the script when a tool prints more, as dolt does with its
  # newer-release warning.
  first_line() { local out; out="$("$@")"; printf '%s\n' "${out%%$'\n'*}"; }
  "${INSTALL_DIR}/bd" --version
  first_line "${INSTALL_DIR}/dolt" version
  first_line "${INSTALL_DIR}/gc" version --long

  echo "Installed to ${INSTALL_DIR}. Ensure it's on your PATH:"
  echo '  export PATH="$HOME/.local/bin:$PATH"'