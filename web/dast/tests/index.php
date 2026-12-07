<?php
// ─────────────────────────────────────────────────────
//   project · Stacks
//   module  · web/dast/tests/index.php — deliberately vulnerable page for the DAST self-test
//   author  · Jiří "8B1T" Lhotský
// ─────────────────────────────────────────────────────
// WARN · reflects ?q= unescaped ON PURPOSE: the offensive scan must report it
//        (web-test.yml → dast). Never deploy; only php -S in CI serves it.
$q = $_GET['q'] ?? 'hello';
?>
<!doctype html>
<html lang="en">
<title>DAST fixture</title>
<p>You searched: <?= $q ?></p>
<a href="/?q=hello">search</a>
</html>
