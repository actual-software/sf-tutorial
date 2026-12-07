#!/usr/bin/env bash
#
# Preflight for the Software Factory Intensive.
#
# Runs every check the first session depends on and prints ONE pass-or-fail
# line at the end. Anyone whose last line reads FAIL gets paired before the
# first block starts.
#
#   ./preflight.sh            # local path (default)
#   ./preflight.sh --cloud    # local path, plus the sfbox check for a cloud box
#   ./preflight.sh --install  # run deps.sh first, then check
#
# Safe to run repeatedly. Without --install it changes nothing on your machine.

set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
INSTALL_DIR="${HOME}/.local/bin"

MODE_CLOUD=0
MODE_INSTALL=0
for arg in "$@"; do
  case "$arg" in
    --cloud)   MODE_CLOUD=1 ;;
    --install) MODE_INSTALL=1 ;;
    -h|--help)
      sed -n '2,14p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'
      exit 0 ;;
    *) echo "unknown argument: $arg" >&2; exit 2 ;;
  esac
done

FAILURES=0
WARNINGS=0

ok()   { printf '  [ ok ] %s\n' "$*"; }
fail() { printf '  [FAIL] %s\n' "$*"; FAILURES=$((FAILURES + 1)); }
warn() { printf '  [warn] %s\n' "$*"; WARNINGS=$((WARNINGS + 1)); }
note() { printf '  [note] %s\n' "$*"; }
head2() { printf '\n%s\n' "$*"; }

# The pinned versions live in deps.sh so there is exactly one place to change
# them. Read them from there rather than restating them here.
pinned() {
  local var="$1"
  grep -E "^[[:space:]]*${var}=" "${HERE}/deps.sh" 2>/dev/null \
    | head -1 | cut -d= -f2 | tr -d '[:space:]'
}
BD_PINNED="$(pinned BD_VERSION)"
DOLT_PINNED="$(pinned DOLT_VERSION)"
GC_PINNED="$(pinned GC_VERSION)"
GC_BOX_COMMIT="$(pinned GC_BOX_COMMIT)"

# gc is checked against a floor rather than an exact version, matching the gate
# in bootstrap.sh so this script's verdict predicts that one. bootstrap.sh
# carries its own copy of this function, the same way it carries its own
# pinned() — the two scripts are run standalone and share no library.
version_at_least() {
  local have="$1" want="$2" i have_part want_part
  local -a have_parts want_parts
  IFS=. read -r -a have_parts <<< "$have"
  IFS=. read -r -a want_parts <<< "$want"
  for ((i = 0; i < 3; i++)); do
    # Trim any pre-release suffix so 1.4.0-rc1 compares on its numbers, and
    # force base 10 so a zero-padded component is not read as octal.
    have_part="${have_parts[i]:-0}"; have_part="${have_part%%[!0-9]*}"
    want_part="${want_parts[i]:-0}"; want_part="${want_part%%[!0-9]*}"
    if (( 10#${have_part:-0} > 10#${want_part:-0} )); then return 0; fi
    if (( 10#${have_part:-0} < 10#${want_part:-0} )); then return 1; fi
  done
  return 0
}

# A cloud box's gc reports `dev` instead of a version. Prints the commit
# `gc version --long` names when it is the box build pinned in deps.sh; the
# commit is abbreviated, so a prefix matches. bootstrap.sh carries a copy.
gc_box_commit() {
  local commit
  [ -n "$GC_BOX_COMMIT" ] || return 1
  commit="$(gc version --long 2>/dev/null \
    | sed -n '1s/^[^ ]* (commit: \([0-9a-f]\{7,40\}\), built: .*/\1/p')"
  [ -n "$commit" ] && [ "${GC_BOX_COMMIT#"$commit"}" != "$GC_BOX_COMMIT" ] || return 1
  printf '%s\n' "$commit"
}

# --------------------------------------------------------------------------
head2 "Platform"

os="$(uname -s | tr '[:upper:]' '[:lower:]')"
arch="$(uname -m)"
case "$os" in
  darwin|linux) ok "os: $os" ;;
  *) fail "os: $os is not supported (need darwin or linux)" ;;
esac
case "$arch" in
  x86_64|amd64|arm64|aarch64) ok "arch: $arch" ;;
  *) fail "arch: $arch is not supported (need amd64 or arm64)" ;;
esac

# --------------------------------------------------------------------------
head2 "Required tools"

# git, tmux and jq are also hard dependencies of gc itself, along with lsof,
# pgrep, flock and one of timeout/gtimeout/python3. `gc init` and `gc start`
# refuse to start a city without them (checkHardDependencies in gascity's
# cmd/gc/init_provider_readiness.go), so check the whole list here rather than
# let preflight pass and the first city fail.
check_tool() {
  local tool="$1" hint="$2"
  if command -v "$tool" >/dev/null 2>&1; then
    ok "$tool: $(command -v "$tool")"
  else
    fail "$tool: not found on PATH${hint:+ — $hint}"
  fi
}
check_tool git   ""
check_tool tmux  ""
check_tool curl  ""
check_tool jq    "brew install jq (macOS) or apt install jq (Linux)"
check_tool lsof  "brew install lsof (macOS) or apt install lsof (Linux)"
check_tool pgrep "brew install proctools (macOS) or apt install procps (Linux)"
check_tool flock "brew install flock (macOS) or apt install util-linux (Linux)"

timeout_tool=""
for candidate in timeout gtimeout python3; do
  if command -v "$candidate" >/dev/null 2>&1; then timeout_tool="$candidate"; break; fi
done
if [ -n "$timeout_tool" ]; then
  ok "timeout: $(command -v "$timeout_tool")"
else
  fail "timeout: none of timeout, gtimeout or python3 found on PATH — brew install coreutils (macOS) or apt install coreutils (Linux)"
fi

# --------------------------------------------------------------------------
head2 "GitHub (optional)"

# gh signs git in to GitHub and opens the base factory's pull requests. A rig
# whose remote isn't on GitHub never calls it, so a missing or signed-out gh
# is a warning.
if command -v gh >/dev/null 2>&1; then
  ok "gh: $(gh --version 2>/dev/null | head -1)"
  if gh auth status >/dev/null 2>&1; then
    ok "gh auth: authenticated"
  else
    warn "gh auth: not signed in — needed only for a rig on GitHub; if yours is, run 'gh auth login' as W2's 'Sign in to GitHub' step describes"
  fi
else
  warn "gh: not found on PATH — needed only for a rig on GitHub"
fi

# --------------------------------------------------------------------------
head2 "Pinned dependencies"

if [ "$MODE_INSTALL" -eq 1 ]; then
  echo "  running deps.sh ..."
  if bash "${HERE}/deps.sh"; then ok "deps.sh completed"; else fail "deps.sh failed"; fi
fi

case ":${PATH}:" in
  *":${INSTALL_DIR}:"*) ok "PATH includes ${INSTALL_DIR}" ;;
  *) fail "PATH is missing ${INSTALL_DIR} — add: export PATH=\"\$HOME/.local/bin:\$PATH\"" ;;
esac

check_pin() {
  local name="$1" pinned_version="$2" actual
  if ! command -v "$name" >/dev/null 2>&1; then
    fail "$name: not found — run ./deps.sh (or ./preflight.sh --install)"
    return
  fi
  actual="$("$name" --version 2>/dev/null | head -1 | grep -oE '[0-9]+\.[0-9]+\.[0-9]+' | head -1)"
  if [ -z "$pinned_version" ]; then
    ok "$name: ${actual:-present} (no pin found in deps.sh)"
  elif [ "$actual" = "$pinned_version" ]; then
    ok "$name: $actual (pinned)"
  elif [ "${actual%.*}" = "${pinned_version%.*}" ] && version_at_least "$actual" "$pinned_version"; then
    ok "$name: $actual (a later patch release of the pinned $pinned_version)"
  else
    warn "$name: ${actual:-unknown}, expected the pinned $pinned_version — re-run ./deps.sh if a step misbehaves"
  fi
}
check_pin bd "$BD_PINNED"

if command -v dolt >/dev/null 2>&1; then
  dolt_actual="$(dolt version 2>/dev/null | head -1 | grep -oE '[0-9]+\.[0-9]+\.[0-9]+' | head -1)"
  if [ -n "$DOLT_PINNED" ] && ! version_at_least "${dolt_actual:-0}" "$DOLT_PINNED"; then
    warn "dolt: ${dolt_actual:-unknown}, expected the pinned $DOLT_PINNED or newer"
  else
    ok "dolt: ${dolt_actual:-present}"
  fi
else
  fail "dolt: not found — run ./deps.sh (or ./preflight.sh --install)"
fi

# deps.sh installs the pinned gc release, and bootstrap.sh refuses to run below
# that version — so a gc under the floor is a FAIL here, not the warning the
# bd and dolt pins get. A newer gc passes: the gate is a floor, not a match.
if command -v gc >/dev/null 2>&1; then
  gc_actual="$(gc version 2>/dev/null | grep -oE '[0-9]+\.[0-9]+\.[0-9]+' | head -1)"
  if [ -z "$GC_PINNED" ]; then
    ok "gc: ${gc_actual:-present} (no pin found in deps.sh)"
  elif version_at_least "${gc_actual:-0}" "$GC_PINNED"; then
    ok "gc: ${gc_actual:-unknown} (at or above the pinned $GC_PINNED)"
  elif [ -z "$gc_actual" ] && gc_commit="$(gc_box_commit)"; then
    ok "gc: source build at commit $gc_commit (the cloud box build)"
  else
    fail "gc: ${gc_actual:-unknown} is older than the pinned $GC_PINNED — run ./deps.sh (or ./preflight.sh --install)"
  fi
else
  fail "gc: not found — run ./deps.sh (or ./preflight.sh --install)"
fi

# --------------------------------------------------------------------------
head2 "Dolt identity"

# Dolt will not commit without a name and an email, and the first `gc start` on
# a machine that has neither fails outright. bootstrap.sh now fills them in from
# GITHUB_USERNAME; this check only reports, so anyone working through the pages
# by hand sees the gap before it stops them.
if command -v dolt >/dev/null 2>&1; then
  dolt_name="$(dolt config --get user.name 2>/dev/null)"
  dolt_email="$(dolt config --get user.email 2>/dev/null)"
  if [ -n "$dolt_name" ] && [ -n "$dolt_email" ]; then
    ok "dolt identity: $dolt_name <$dolt_email>"
  else
    missing=""
    [ -z "$dolt_name" ] && missing="user.name"
    [ -z "$dolt_email" ] && missing="${missing:+$missing and }user.email"
    warn "dolt identity: $missing unset — gc start needs both; W3 step 1 sets them (bootstrap.sh sets them from GITHUB_USERNAME)"
  fi
else
  warn "dolt identity: not checked, dolt is not installed"
fi

# --------------------------------------------------------------------------
head2 "Local path"

if [ -n "${SFI_PATH:-}" ]; then
  if [ -d "$SFI_PATH" ]; then
    ok "workspace: $SFI_PATH"
  else
    fail "workspace: \$SFI_PATH is set but does not exist"
  fi
else
  warn "workspace: \$SFI_PATH is unset — bootstrap.sh needs it, the progression pages do not"
fi

if [ -w "$HOME" ]; then ok "home directory is writable"; else fail "home directory is not writable"; fi

# --------------------------------------------------------------------------
if [ "$MODE_CLOUD" -eq 1 ]; then
  head2 "Cloud path"

  # The boxes take sfbox v2, which its installer puts on PATH. The bash script
  # in participant-box-cli/ is v1 and can't reach them, so it is no fallback,
  # and finding it first on PATH is a failure.
  if ! command -v sfbox >/dev/null 2>&1; then
    fail "sfbox: not found on PATH — install it as CLOUD_BOX_GUIDE.md describes"
  else
    SFBOX="$(command -v sfbox)"
    sfbox_actual="$("$SFBOX" version 2>/dev/null | head -1 | grep -oE '[0-9]+\.[0-9]+\.[0-9]+' | head -1)"
    if [ -z "$sfbox_actual" ]; then
      warn "sfbox: $SFBOX reported no version — the boxes need v2, installed as CLOUD_BOX_GUIDE.md describes"
    elif version_at_least "$sfbox_actual" 2.0.0; then
      ok "sfbox: $SFBOX (v$sfbox_actual)"
    else
      fail "sfbox: $SFBOX is the old $sfbox_actual script, which can't reach the boxes — install v2 as CLOUD_BOX_GUIDE.md describes, and take the old one off your PATH"
    fi
  fi

  # sfbox v2 can't check a box without opening its terminal, so this script
  # can't either. Say where that check runs instead.
  note "box: checked on the box itself — run 'sfbox ssh <box>', then 'gas-city-boot-status', which prints nothing once the box is ready"
fi

# --------------------------------------------------------------------------
printf '\n'
if [ "$FAILURES" -eq 0 ]; then
  if [ "$WARNINGS" -gt 0 ]; then
    echo "PREFLIGHT: PASS (${WARNINGS} warning(s) — you are good to start)"
  else
    echo "PREFLIGHT: PASS"
  fi
  exit 0
else
  echo "PREFLIGHT: FAIL (${FAILURES} check(s) failed) — get paired before the first session"
  exit 1
fi
