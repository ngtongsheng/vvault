#!/usr/bin/env bash
# Gives the vvault skill to the agents on this machine. Run it again to update.
# It does not install the program: `on` and `off` need the service, which only the MSI installs, after an administrator
# prompt; a second vvault in ~/.cargo/bin would hide the installed one. This file belongs to the repo.
set -euo pipefail
cd "$(dirname "$0")/.."

name="vvault"
skill="skills/$name"
marker=".installed-by-$name"

if [ ! -f "$skill/SKILL.md" ]; then
  echo "$skill/SKILL.md is missing. Write it first." >&2
  exit 1
fi

if grep -rq "Fill in:" "$skill"; then
  echo "$skill still has a line with \"Fill in:\". Write it first." >&2
  exit 1
fi

# An agent that is not on this machine has no folder. All targets are checked before anything changes.
targets=()
for agent in "$HOME/.claude" "$HOME/.agents"; do
  [ -d "$agent" ] || continue
  target="$agent/skills/$name"
  if [ -L "$target" ] || { [ -e "$target" ] && [ ! -f "$target/$marker" ]; }; then
    echo "$target was not made by this script. Move it away, then run this again." >&2
    exit 1
  fi
  targets+=("$target")
done

if command -v "$name" >/dev/null 2>&1; then
  "$name" --version
else
  echo "$name is not installed. How to install it: docs/install.md"
fi

if [ -z "${targets[*]:-}" ]; then
  echo "No agent folder (~/.claude or ~/.agents): skill not installed."
  exit 0
fi
for target in "${targets[@]}"; do
  mkdir -p "$(dirname "$target")"
  # Only a folder with our marker gets here.
  rm -rf "$target"
  cp -R "$skill" "$target"
  : >"$target/$marker"
  echo "skill: $target"
done
