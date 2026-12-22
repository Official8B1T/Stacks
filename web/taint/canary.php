<?php
// ─────────────────────────────────────────────────────
//   project · Stacks
//   module  · web/taint/canary.php — known holes, one per source and sink
//   author  · Jiří "8B1T" Lhotský
// ─────────────────────────────────────────────────────
// Never deployed: taint.py copies it into site/ for the run and deletes it.
// Every line marked "caught" must be reported and no other.
echo get('a'); // caught
echo $_GET['a']; // caught
echo $kirby->request()->get('a'); // caught
echo $kirby->request()->data()['a']; // caught
echo $kirby->request()->header('a'); // caught
echo $kirby->request()->body()->toArray()['a']; // caught
echo $kirby->request()->body()->get('a'); // caught
echo $kirby->request()->query()->toArray()['a']; // caught
echo $kirby->request()->query()->get('a'); // caught
exec('ls ' . get('a')); // caught
include get('a'); // caught
file_put_contents('/tmp/' . get('a'), 'x'); // caught
header('Location: ' . get('a')); // caught
echo esc(get('a'));
echo htmlspecialchars((string) get('a'));
/** @psalm-suppress TaintedHtml, TaintedTextWithQuotes -- proves an exception works */
echo get('a');
