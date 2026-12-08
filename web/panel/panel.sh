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
die() { echo "::error title=Panel branding::$1, nothing proven"; exit 2; }
# sorted matches of $1 in $src; no match is fine, a failing grep or sort is not
pick() { local out=; out=$(grep -oP -- "$1" <<< "$src") || [[ $? -eq 1 ]] || return 2; sort -u <<< "$out"; }

for css in "$@"; do
  src=$(perl -0pe 's{/\*.*?\*/}{}gs' "$css") || die "cannot read $css" # comments may name classes that are not used
  classes=$(pick '\.k-[a-z0-9-]+') || die "reading classes of $css failed"
  set_=$(pick '--[a-z0-9-]+(?=\s*:)') || die "reading tokens of $css failed"
  read_=$(pick 'var\(\s*\K--[a-z0-9-]+') || die "reading tokens of $css failed"
  tokens=$(printf '%s\n' "$set_" "$read_" | sort | uniq -u) || die "comparing tokens of $css failed" # set xor read
  urls=$(pick "url\(\s*['\"]?\K/[^'\")]+") || die "reading urls of $css failed"

  for name in $classes $tokens; do
    # whole name only: .k-label must not pass on .k-label-text
    if grep -qP -- "\Q$name\E(?![a-z0-9-])" "$kirby"; then continue
    elif [[ $? -gt 1 ]]; then die "grep failed on $name"; fi
    echo "::error file=$css,title=Panel branding::$name is gone from Kirby, the Panel falls back to stock looks"
    fail=1
  done

  for path in $urls; do
    [[ -f ".$path" ]] && continue
    echo "::error file=$css,title=Panel branding::$path does not exist"
    fail=1
  done
  [[ $fail -eq 0 ]] && echo "ok    $css: $(wc -w <<< "$classes $tokens") Kirby name(s) present"
done
exit $fail
