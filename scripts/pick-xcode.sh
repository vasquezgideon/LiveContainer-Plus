#!/usr/bin/env bash
# Picks the Xcode version and the GitHub runner for a LiveContainer source tree: the ones LiveContainer's own workflow
# uses, so a version is built the way its authors build it.
#
#   usage: pick-xcode.sh <source tree>        XCODE=<version> overrides the version
#
# Prints and writes "xcode=<version>" and "runner=<label>" to $GITHUB_OUTPUT.
set -euo pipefail

tree="${1:-lc}"
workflow="$tree/.github/workflows/build.yml"
xcode="${XCODE:-}"
runner=""

if [ -z "$xcode" ] && [ -f "$workflow" ]; then
  xcode=$(sed -nE "s/^[[:space:]]*xcode-version:[[:space:]]*['\"]?([0-9][0-9.]*).*/\1/p" "$workflow" | head -1)
  # its first job is the build; -latest labels move on to newer systems, so they are not taken over
  runner=$(sed -nE "s/^[[:space:]]*runs-on:[[:space:]]*['\"]?((macos|xcode)-[0-9]+)['\"]?[[:space:]]*$/\1/p" "$workflow" | head -1)
fi
[ -n "$xcode" ] || { xcode=26.2; echo "::warning::no Xcode version found in the source; using $xcode" >&2; }
echo "$xcode" | grep -Eq '^[0-9]+(\.[0-9]+)*$' || { echo "::error::'$xcode' is not an Xcode version" >&2; exit 1; }

if [ -z "$runner" ]; then
  major=${xcode%%.*}
  if [ "$major" -ge 27 ]; then runner="xcode-$major"
  elif [ "$major" -eq 26 ]; then runner="macos-26"
  else runner="macos-15"
  fi
fi

echo "xcode=$xcode"
echo "runner=$runner"
if [ -n "${GITHUB_OUTPUT:-}" ]; then
  { echo "xcode=$xcode"; echo "runner=$runner"; } >> "$GITHUB_OUTPUT"
fi
