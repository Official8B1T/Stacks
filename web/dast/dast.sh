#!/usr/bin/env bash
# ─────────────────────────────────────────────────────
#   project · Stacks
#   module  · web/dast/dast.sh — offensive scan of a running site: ZAP active scan + Nuclei
#   author  · Jiří "8B1T" Lhotský
# ─────────────────────────────────────────────────────
# Usage: dast.sh <base-url> <gate|report> [accepted.txt]   (needs docker, jq, curl, unzip, RUNNER_TEMP)
# ZAP spiders the site and attacks every request it found (injection, XSS,
# path traversal …); Nuclei probes known CVEs and misconfigurations.
# WARN · real attacks: point it only at a copy booted for this run, never at
#        production — our own scan from outside looks like an intrusion.
# NOTE · gate fails on any finding of low risk or above and on a scanner that
#        did not finish; report lists the same and always passes.
# NOTE · known false positives are set aside by the Stack's accepted.txt
#        and the site's own list (see accept.sh); they stay listed in the
#        summary with their reason.
set -euo pipefail

# Pinned scanners, bumped by hand (Dependabot cannot see them): ZAP image by
# digest (tag 2.17.1 = stable, 2026-12-07), Nuclei by its release asset digest.
ZAP_IMAGE=ghcr.io/zaproxy/zaproxy:2.17.1@sha256:d0fa70b1d435b883ed66ab97f8b50a5406dc75e9fbaeef80a8884293c8f9437c
NUCLEI_VERSION=3.11.1
NUCLEI_SHA256=ea63d4ae232808cd7c6bc00d0142428e231fab59dae01042246097d195835ab6

base=$1
mode=$2
# a typo must not turn the gate into a report
[[ "$mode" == gate || "$mode" == report ]] || { echo "::error title=DAST::unknown mode '$mode', use gate or report"; exit 2; }
accepted=${3:-}
work="$RUNNER_TEMP/dast"
summary=${GITHUB_STEP_SUMMARY:-/dev/null}
mkdir -p "$work"
chmod 777 "$work" # ZAP runs as uid 1000 inside its image and writes the report here
: > "$work/zap.inst.tsv"
: > "$work/nuc.inst.tsv"

# a scan of nothing finds nothing: an unreachable target is a failure, not a pass
if ! curl -sS -o /dev/null --max-time 10 "$base"; then
  echo "::error title=DAST::$base does not answer, nothing was scanned"
  [[ "$mode" == gate ]] && exit 1
  exit 0
fi

# ── ZAP ─────────────────────────────────────────────────
# Exit 0 clean, 1 FAIL, 2 WARN (every alert is WARN without a rules file), 3 error.
# ZAP caps its own active scan, so it still writes the report; the shell
# timeout is only the last resort for a ZAP that hangs.
# NOTE · rules.csrf: <form role="search"> changes nothing and needs no token,
# ZAP lists it as informational; every other form is still judged
zap=0
timeout --signal=KILL 70m docker run --rm --name dast-zap --network host -v "$work:/zap/wrk:rw" "$ZAP_IMAGE" \
  zap-full-scan.py -t "$base" -m 2 -J zap.json -s -d \
  -z "-config scanner.maxRuleDurationInMins=40 -config scanner.maxScanDurationInMins=60 -config rules.csrf.ignore.attname=role -config rules.csrf.ignore.attvalue=search" \
  > "$work/zap.log" 2>&1 || zap=$?
docker rm -f dast-zap > /dev/null 2>&1 || true # timeout kills the client; the container would attack on
zap_found=0
zap_error=""
if [[ $zap -gt 2 || ! -s "$work/zap.json" ]]; then
  zap_error="ZAP did not finish (exit $zap)"
  tail -n 40 "$work/zap.log"
else
  # -d logs one progress line, every rule as ['name', 'id', 'quality', 'status', …];
  # a rule the caps cut short is a hole in the scan, not a clean result
  # NOTE · DOM XSS drives a browser per URL and is the slow one (153 s Luthea, 2026-12-07;
  # TechLines needs more than 15 min, hence the 40 min rule cap)
  cut=$(grep -oP "\['\K[^']+(?=', '[0-9]+', '[a-z]+', '(Skipped, exceeded max|Pending|Running|Stopped))" "$work/zap.log" | sort -u | paste -sd ';' - || true)
  if ! grep -q "HostProcess" "$work/zap.log"; then
    zap_error="ZAP wrote no scan progress, completeness unknown"
  elif [[ -n "$cut" ]]; then
    zap_error="ZAP incomplete, cut by the time cap: $cut"
    grep "HostProcess" "$work/zap.log" | tail -n 1 # time and requests per rule, to size the caps
  fi
  # riskcode 0 = informational, not a finding; one line per instance, an alert
  # without instances still counts once
  jq -r '.site[]?.alerts[]? | select((.riskcode | tonumber) >= 1) | . as $a
    | (.instances | if length == 0 then [{}] else . end)[]
    | ["ZAP", $a.riskdesc, ($a.alertRef // $a.pluginid), $a.name, (.uri // "")] | @tsv' \
    "$work/zap.json" > "$work/zap.inst.tsv"
  # one example per finding, for triage: what was sent and what gave it away
  jq -r '.site[]?.alerts[]? | select((.riskcode | tonumber) >= 1) | .instances[0] as $i
    | "\(.alertRef // .pluginid) \(.name)\n    \($i.method // "") \($i.uri // "") param=\($i.param // "") attack=\($i.attack // "")\n    evidence=\($i.evidence // "") · \((.otherinfo // "") | gsub("\\s+"; " ") | .[0:300])"' \
    "$work/zap.json"
fi

# ── Nuclei ──────────────────────────────────────────────
# Binary pinned by checksum; templates are fetched fresh, like an advisory feed.
# dos templates stay out: they would take the copy down, not test it.
# A failed download is a scanner that did not finish: ZAP's findings still get listed.
nuc=0
(
  cd "$work" &&
  curl -sSfL --retry 3 -o nuclei.zip "https://github.com/projectdiscovery/nuclei/releases/download/v${NUCLEI_VERSION}/nuclei_${NUCLEI_VERSION}_linux_amd64.zip" &&
  echo "${NUCLEI_SHA256}  nuclei.zip" | sha256sum -c - &&
  unzip -oq nuclei.zip nuclei
) > "$work/nuclei.log" 2>&1 || nuc=$?
: > "$work/nuclei.jsonl" # Nuclei may not create the file when it finds nothing
[[ $nuc -ne 0 ]] || "$work/nuclei" -update-templates -silent >> "$work/nuclei.log" 2>&1 || nuc=$?
if [[ $nuc -eq 0 ]]; then
  timeout --signal=KILL 20m "$work/nuclei" -u "$base" -etags dos -rate-limit 50 -duc -silent \
    -jsonl -o "$work/nuclei.jsonl" >> "$work/nuclei.log" 2>&1 || nuc=$?
fi
nuc_error=""
if [[ $nuc -ne 0 ]]; then
  nuc_error="Nuclei did not finish (exit $nuc)"
  tail -n 40 "$work/nuclei.log"
else
  jq -r '["Nuclei", .info.severity, ."template-id", .info.name, ."matched-at"] | @tsv' "$work/nuclei.jsonl" \
    | sort -u > "$work/nuc.inst.tsv"
fi

# ── ACCEPTED ────────────────────────────────────────────
# the Stack's list first, then the site's; only the site's entries warn when stale
acc_site=/dev/null
[[ -n "$accepted" && -f "$accepted" ]] && acc_site=$accepted
acc_error=""
: > "$work/acc.stack.tsv"
: > "$work/acc.site.tsv"
cat "$work/zap.inst.tsv" "$work/nuc.inst.tsv" > "$work/all.tsv"
if bash "$(dirname "$0")/accept.sh" "$(dirname "$0")/accepted.txt" "$work/acc.stack.tsv" \
    < "$work/all.tsv" > "$work/kept.stack.tsv" 2> "$work/accept.stack.err" \
  && bash "$(dirname "$0")/accept.sh" "$acc_site" "$work/acc.site.tsv" \
    < "$work/kept.stack.tsv" > "$work/kept.tsv" 2> "$work/accept.err"; then
  cat "$work/acc.stack.tsv" "$work/acc.site.tsv" > "$work/accepted.tsv"
else
  # fail closed: a broken list accepts nothing
  acc_error="accepted list malformed, nothing accepted: $(grep -hv '^stale: ' "$work/accept.stack.err" "$work/accept.err" 2> /dev/null | paste -sd ";" || true)"
  cp "$work/all.tsv" "$work/kept.tsv"
  : > "$work/accepted.tsv"
  : > "$work/accept.err"
fi
# one row per finding: instances counted, first URL shown
group() {
  awk -F'\t' -v OFS='\t' -v tool="$1" '$1 == tool { k = $2 OFS $3 OFS $4 ($6 == "" ? "" : OFS $6)
    if (!(k in n)) { o[++m] = k; f[k] = $5 }; n[k]++ }
    END { for (i = 1; i <= m; i++) print o[i], n[o[i]] " × " f[o[i]] }' "$2"
}
group ZAP "$work/kept.tsv" > "$work/zap.tsv"
group Nuclei "$work/kept.tsv" > "$work/nuclei.tsv"
zap_found=$(wc -l < "$work/zap.tsv")
nuc_found=$(awk -F'\t' '$1 != "info" && $1 != "unknown"' "$work/nuclei.tsv" | wc -l)

# ── REPORT ──────────────────────────────────────────────
{
  echo "### Offensive scan (DAST) · $mode"
  echo "${zap_error:-ZAP exit $zap}: $zap_found finding(s) low or above · ${nuc_error:-Nuclei ok}: $nuc_found finding(s) low or above"
  echo
  echo "| Tool | Risk | Rule | Finding | Where / count |"
  echo "|---|---|---|---|---|"
  [[ -s "$work/zap.tsv" ]] && sed 's/|/\\|/g; s/^/| ZAP | /; s/\t/ | /g; s/$/ |/' "$work/zap.tsv"
  [[ -s "$work/nuclei.tsv" ]] && sed 's/|/\\|/g; s/^/| Nuclei | /; s/\t/ | /g; s/$/ |/' "$work/nuclei.tsv"
  if [[ -s "$work/accepted.tsv" ]]; then
    echo
    echo "Accepted on purpose, not counted:"
    echo
    echo "| Tool | Risk | Rule | Finding | Reason | Where / count |"
    echo "|---|---|---|---|---|---|"
    for t in ZAP Nuclei; do group "$t" "$work/accepted.tsv" | sed "s/|/\\\\|/g; s/^/| $t | /; s/\t/ | /g; s/\$/ |/"; done
  fi
  true
} | tee -a "$summary"

problems=$((zap_found + nuc_found))
awk '/^stale: / { print "::warning title=DAST accepted list::" substr($0, 8) }' "$work/accept.err"
for err in "$zap_error" "$nuc_error" "$acc_error"; do
  [[ -n "$err" ]] && { echo "::warning title=DAST::$err"; problems=$((problems + 1)); }
done
if [[ $problems -gt 0 ]]; then
  if [[ "$mode" == gate ]]; then
    echo "::error title=DAST::$zap_found ZAP + $nuc_found Nuclei finding(s), see the run summary"
    exit 1
  fi
  echo "::warning title=DAST::$zap_found ZAP + $nuc_found Nuclei finding(s), report mode, not blocking"
fi
