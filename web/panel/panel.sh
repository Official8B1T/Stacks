#!/usr/bin/env bash
# ─────────────────────────────────────────────────────
#   project · Stacks
#   module  · web/panel/panel.sh — the client's Panel branding still fits the installed Kirby
#   author  · Jiří "8B1T" Lhotský
# ─────────────────────────────────────────────────────
# Usage: panel.sh <kirby-panel-css> <plugin-css>…   (run from the site root)
# Branding lives in a plugin's index.css and leans on Kirby's own class
# names and custom properties. A Kirby update that renames one does not
# break anything loudly, the Panel just falls back to stock looks; this
# makes the update PR fail instead.
# NOTE · a property both set and read in the plugin is the plugin's own
#        (--tl-barva) and is skipped; one only set or only read is Kirby's.
set -euo pipefail

kirby=$1; shift
[[ -s "$kirby" ]] || { echo "::error title=Panel branding::$kirby missing, nothing to check against"; exit 2; }
fail=0

for css in "$@"; do
  src=$(perl -0pe 's{/\*.*?\*/}{}gs' "$css") # comments may name classes that are not used
  classes=$(grep -oP '\.k-[a-z0-9-]+' <<< "$src" | sort -u || true)
  set_=$(grep -oP -- '--[a-z0-9-]+(?=\s*:)' <<< "$src" | sort -u || true)
  read_=$(grep -oP -- 'var\(\s*\K--[a-z0-9-]+' <<< "$src" | sort -u || true)
  tokens=$(comm -3 <(echo "$set_") <(echo "$read_") | tr -d '\t' | grep . || true)

  for name in $classes $tokens; do
    # whole name only: .k-label must not pass on .k-label-text
    if grep -qP -- "\Q$name\E(?![a-z0-9-])" "$kirby"; then continue
    elif [[ $? -gt 1 ]]; then echo "::error title=Panel branding::grep failed on $name, nothing proven"; exit 2; fi
    echo "::error file=$css,title=Panel branding::$name is gone from Kirby, the Panel falls back to stock looks"
    fail=1
  done

  for path in $(grep -oP "url\(\s*['\"]?\K/[^'\")]+" <<< "$src" | sort -u || true); do
    [[ -f ".$path" ]] && continue
    echo "::error file=$css,title=Panel branding::$path does not exist"
    fail=1
  done
  [[ $fail -eq 0 ]] && echo "ok    $css: $(wc -w <<< "$classes $tokens") Kirby name(s) present"
done
exit $fail
