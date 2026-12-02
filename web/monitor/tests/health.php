<?php
// ─────────────────────────────────────────────────────
//   project · Stacks
//   module  · web/monitor/tests/health.php — fake site for the health check test
//   author  · Jiří "8B1T" Lhotský
// ─────────────────────────────────────────────────────
// php -S 127.0.0.1:8902 web/monitor/tests/health.php
// "/" is a healthy page. /health-<case> answers like the site's health plugin in
// that state, only to X-Health-Token: new-token, beat {run: {…}} as update.sh
// writes it. Anything else is 404, like the plugin.

$path = parse_url($_SERVER['REQUEST_URI'], PHP_URL_PATH);
if ($path === '/') {
    echo '<!doctype html><html lang="cs"><head><title>Test</title></head><body>' . str_repeat('<p>Zdravá stránka.</p>', 20) . '</body></html>';
    return;
}
[$plugin, $case] = explode('-', ltrim($path, '/'), 2) + ['', ''];
$allowed = $plugin === 'health' && ($_SERVER['HTTP_X_HEALTH_TOKEN'] ?? '') === 'new-token';
if (!$allowed || $case === 'missing') {
    http_response_code(404);
    return;
}

// written out, not derived from the monitor's keys, so the monitor is tested, not mirrored
$ok = ['time' => date('c'), 'code' => 0, 'error' => '', 'head' => str_repeat('a', 40), 'target' => str_repeat('a', 40), 'current' => true];
$beat = match ($case) {
    'ok'       => $ok,
    'stale'    => ['time' => date('c', time() - 5 * 3600)] + $ok,
    'failed'   => ['code' => 1, 'error' => 'composer install selhal, podrobnosti výš'] + $ok,
    'diverged' => ['current' => false, 'target' => str_repeat('b', 40), 'error' => 'historie na serveru se rozjela s originem, nedoháním'] + $ok,
    'no-beat'  => null,
    default    => $ok,
};
header('Content-Type: application/json');
echo json_encode(['run' => $beat, 'disk' => $case === 'disk' ? 4.2 : 55.0]);
