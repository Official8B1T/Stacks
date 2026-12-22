<?php
// ─────────────────────────────────────────────────────
//   project · Stacks
//   module  · web/dast/tests/index.php — deliberately vulnerable page for the DAST self-test
//   author  · Jiří "8B1T" Lhotský
// ─────────────────────────────────────────────────────
// WARN · reflects ?q= unescaped ON PURPOSE: the offensive scan must report it
//        (web-test.yml → dast). Never deploy; only php -S in CI serves it.
// NOTE · of the two forms without a token only the POST one is a finding
$q = $_GET['q'] ?? 'hello';
?>
<!doctype html>
<html lang="en">
<title>DAST fixture</title>
<p>You searched: <?= $q ?></p>
<a href="/?q=hello">search</a>
<form role="search" action="/"><input name="q"></form>
<form method="post" action="/"><input name="note"><button>Save</button></form>
</html>
