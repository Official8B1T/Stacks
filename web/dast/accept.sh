#!/usr/bin/env bash
# ─────────────────────────────────────────────────────
#   project · Stacks
#   module  · web/dast/accept.sh — sets aside findings a site accepted on purpose
#   author  · Jiří "8B1T" Lhotský
# ─────────────────────────────────────────────────────
# Usage: accept.sh ACCEPTED OUT < FINDINGS > KEPT
# FINDINGS: "tool\trisk\trule\tname\turl" per instance.
# ACCEPTED: "rule\tpath regex\treason" per line, # starts a comment; the regex
# (ERE) must match the whole path + query, scheme and host left out.
# Kept findings go to stdout, accepted ones to out with the reason appended,
# entries that matched nothing to stderr as stale. A line without a reason
# exits 2: an unexplained exception must not pass the gate.
set -euo pipefail

# NOTE · awk inline, not a .awk file: Code Security has no scanner for .awk
exec awk -F'\t' -v out="$2" '
FILENAME == ARGV[1] {
  if ($0 ~ /^[[:space:]]*(#|$)/) next
  if (NF < 3 || $1 == "" || $2 == "" || $3 ~ /^[[:space:]]*$/) {
    print "accepted findings, line " FNR ": needs rule, path regex and reason, tab-separated" > "/dev/stderr"
    bad = 1
    next
  }
  n++; rule[n] = $1; path[n] = $2; why[n] = $3
  next
}

{
  p = $5
  sub(/^[a-z]+:\/\/[^\/]+/, "", p)
  for (i = 1; i <= n; i++) {
    if ($3 == rule[i] && p ~ ("^(" path[i] ")$")) {
      print $0 "\t" why[i] > out
      hit[i] = 1
      next
    }
  }
  print
}

END {
  for (i = 1; i <= n; i++) if (!hit[i]) print "stale: " rule[i] " " path[i] " matched nothing" > "/dev/stderr"
  exit bad ? 2 : 0
}
' "$1" -
