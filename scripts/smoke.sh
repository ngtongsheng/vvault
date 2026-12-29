#!/usr/bin/env bash
# Builds vvault and the Vault window as users get them and runs each once, in a temporary home. A release needs exit 0.
# It turns no vault on: that needs the service, which only the MSI installs. This file belongs to the repo.
set -euo pipefail
cd "$(dirname "$0")/.."

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
home="$work"
# A Windows program does not understand the paths of git-bash.
if command -v cygpath >/dev/null 2>&1; then home="$(cygpath -w "$work")"; fi

cargo build --release --locked
target="${CARGO_TARGET_DIR:-target}/release"
# The real vault list is in the folders these name. cargo above still needs the real ones.
export HOME="$home" USERPROFILE="$home" APPDATA="$home" LOCALAPPDATA="$home"
# No vault of the owner has this name.
name="smoke-$$"
password="dummy password"

# expect <exit code> <arguments>: runs the tool with the password on stdin; stdout is in $out, stderr in $err.
expect() {
  local want=$1 got=0
  shift
  out="$(printf '%s\n' "$password" | "$target/vvault" "$@" 2>"$work/stderr")" || got=$?
  err="$(cat "$work/stderr")"
  [ "$got" -eq "$want" ] && return
  echo "FAIL  vvault $*: exit $got, expected $want" >&2
  printf '%s\n' "$out" "$err" >&2
  exit 1
}

# has <text> <pattern> <what>: the text must match.
has() {
  if printf '%s' "$1" | grep -Eq "$2"; then
    echo "pass  $3"
    return
  fi
  echo "FAIL  $3: got: $1" >&2
  exit 1
}

version="$(sed -n 's/^version = "\(.*\)"/\1/p' Cargo.toml | head -n 1)"
expect 0 --version
has "$out" "^vvault $version" "version"
# clap prints its own text for wrong usage, also with --json: see skills/vvault/SKILL.md.
expect 2 --json --no-such-flag
has "$err" "no-such-flag" "usage error"
expect 0 --json status
has "$out" '"vaults":\[\]' "empty list"
expect 7 --json create
has "$err" '"code":"input_needed"' "missing input"
expect 0 create "$name" --size 32M --shared --quick --password-stdin --json
has "$out" '"size_bytes":33554432' "create"
expect 0 status --json
has "$out" "\"name\":\"$name\".*\"kind\":\"shared\"" "status"
right="$password"
password="not the password"
expect 4 delete "$name" --yes --password-stdin --json
has "$err" '"code":"wrong_password"' "wrong password is refused"
password="$right"
expect 0 delete "$name" --yes --password-stdin --json
has "$out" '"command":"delete"' "delete"
expect 0 --json status
has "$out" '"vaults":\[\]' "empty list again"

case "$(uname -s)" in
  MINGW* | MSYS*) ;;
  *)
    echo "skip  the Vault window: checked on Windows only"
    exit 0
    ;;
esac
VAULT_WINDOW="$(cygpath -w "$(cd "$target" && pwd)/vvault-gui.exe")" powershell -NoProfile -Command '
  $ErrorActionPreference = "Stop"
  $window = Start-Process -FilePath $env:VAULT_WINDOW -PassThru
  try {
    $end = (Get-Date).AddSeconds(30)
    do {
      Start-Sleep -Milliseconds 300
      $window.Refresh()
      if ($window.HasExited) { throw "the window ended with exit code $($window.ExitCode)" }
    } until ($window.MainWindowTitle -eq "Vault" -or (Get-Date) -gt $end)
    if ($window.MainWindowTitle -ne "Vault") { throw "no window after 30 s" }
    Start-Sleep -Seconds 2
    $window.Refresh()
    if ($window.HasExited) { throw "the window ended by itself" }
  } finally {
    if (-not $window.HasExited) { $window.Kill(); $window.WaitForExit() }
  }'
echo "pass  the Vault window opens"
