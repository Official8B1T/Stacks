# ─────────────────────────────────────────────────────
#   project · Stacks
#   module  · web/taint/taint.py — run Psalm over site/ and judge what it found
#   author  · Jiří "8B1T" Lhotský
# ─────────────────────────────────────────────────────
# Usage: python3 taint.py <psalm.phar> <temp dir>, in the site's root.
# Exit 0 clean, 1 findings, 2 the analysis did not work (fail closed).
# A false positive is silenced where it is reported, with a reason:
#   /** @psalm-suppress TaintedInput -- why it is safe */
# NOTE · only TaintedInput works, Psalm ignores a specific type (TaintedHtml …)
#        here; it silences every taint passing through that one statement.
# NOTE · data handed from a controller to a template in an array is not
#        followed; escaping in templates stays the author's job.

import fnmatch
import json
import pathlib
import shutil
import subprocess
import sys

here = pathlib.Path(__file__).resolve().parent
phar, temp = sys.argv[1], pathlib.Path(sys.argv[2])
config, report = temp / "psalm.xml", temp / "taint.json"
canary = pathlib.Path("site/taint-canary.php")

if canary.exists():
    sys.exit(f"{canary} is in the way")
report.unlink(missing_ok=True)
config.write_text((here / "psalm.xml").read_text("utf-8").replace("@HERE@", here.as_posix()), "utf-8")

# The canary is analysed with the site: a Kirby update that renames what the
# stub describes would otherwise turn every run green.
shutil.copy(here / "canary.php", canary)
try:
    run = subprocess.run(
        ["php", phar, "-c", str(config), "--taint-analysis", "--no-cache", "--no-progress", f"--report={report}"],
        capture_output=True, text=True, encoding="utf-8", errors="replace",
    )
finally:
    canary.unlink()

# 0 = nothing found, 2 = issues found, anything else = Psalm itself failed
if run.returncode not in (0, 2) or not report.exists():
    print((run.stdout + run.stderr)[-4000:])
    print(f"::error title=Taint analysis::Psalm did not finish (exit {run.returncode})")
    sys.exit(2)

# TaintedTimingComparison fires on any == with visitor input (a chosen option, an
# empty field), secret or not; secrets are compared with hash_equals()
issues = [
    i for i in json.loads(report.read_text("utf-8"))
    if i["type"] == "ParseError" or (i["type"].startswith("Tainted") and i["type"] != "TaintedTimingComparison")
]
name = canary.as_posix()
caught = {i["line_from"] for i in issues if i["file_name"] == name}
planted = {n for n, line in enumerate((here / "canary.php").read_text("utf-8").splitlines(), 1) if "// caught" in line}
if caught != planted:
    print(f"::error title=Taint analysis::blind or wrong: canary lines caught {sorted(caught)}, expected {sorted(planted)}")
    sys.exit(2)


# Kirby sends emails/<name>.php as plain text, HTML is its <name>.html.php twin
def plain_text(issue):
    path = issue["file_name"]
    return (
        issue["type"] in ("TaintedHtml", "TaintedTextWithQuotes")
        and fnmatch.fnmatch(path, "site/templates/emails/*.php")
        and not path.endswith(".html.php")
    )


found = {(i["file_name"], i["line_from"], i["type"], i["message"]) for i in issues if i["file_name"] != name and not plain_text(i)}
for path, line, kind, message in sorted(found):
    print(f"::error file={path},line={line},title={kind}::{path}:{line} {message}")
print(f"{len(found)} finding(s), canary caught {len(planted)}/{len(planted)}")
sys.exit(1 if found else 0)
