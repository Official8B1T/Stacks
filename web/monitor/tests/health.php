<?php
// ─────────────────────────────────────────────────────
//   project · Stacks
//   module  · web/monitor/tests/health.php — fake site for the health check test
//   author  · Jiří "8B1T" Lhotský
// ─────────────────────────────────────────────────────
// php -S 127.0.0.1:8902 web/monitor/tests/health.php
// "/" is a healthy page. /health-<case> answers like the site's health plugin in
// that state, only to X-Health-Token: new-token, beat {run: {…}}; /zdravi-<case>
// like the pre-rename plugin, only to X-Zdravi: old-token, beat {beh: {…}} as
// aktualizace.sh writes it. Anything else is 404, like the plugin.

$path = parse_url($_SERVER['REQUEST_URI'], PHP_URL_PATH);
if ($path === '/') {
    echo '<!doctype html><html lang="cs"><head><title>Test</title></head><body>' . str_repeat('<p>Zdravá stránka.</p>', 20) . '</body></html>';
    return;
}
[$plugin, $case] = explode('-', ltrim($path, '/'), 2) + ['', ''];
$allowed = match ($plugin) {
    'health' => ($_SERVER['HTTP_X_HEALTH_TOKEN'] ?? '') === 'new-token',
    'zdravi' => ($_SERVER['HTTP_X_ZDRAVI'] ?? '') === 'old-token',
    default  => false,
};
if (!$allowed || $case === 'missing') {
    http_response_code(404);
    return;
}

// both shapes written out, not derived, so the monitor's key mapping is tested, not mirrored
if ($plugin === 'health') {
    $ok = ['time' => date('c'), 'code' => 0, 'error' => '', 'head' => str_repeat('a', 40), 'target' => str_repeat('a', 40), 'current' => true];
    $beat = match ($case) {
        'ok'       => $ok,
        'stale'    => ['time' => date('c', time() - 5 * 3600)] + $ok,
        'failed'   => ['code' => 1, 'error' => 'composer install selhal, podrobnosti výš'] + $ok,
        'diverged' => ['current' => false, 'target' => str_repeat('b', 40), 'error' => 'historie na serveru se rozjela s originem, nedoháním'] + $ok,
        'no-beat'  => null,
        default    => $ok,
    };
    $key = 'run';
} else {
    $ok = ['cas' => date('c'), 'kod' => 0, 'chyba' => '', 'head' => str_repeat('a', 40), 'cil' => str_repeat('a', 40), 'aktualni' => true];
    $beat = match ($case) {
        'ok'       => $ok,
        'stale'    => ['cas' => date('c', time() - 5 * 3600)] + $ok,
        'failed'   => ['kod' => 1, 'chyba' => 'composer install selhal, podrobnosti výš'] + $ok,
        'diverged' => ['aktualni' => false, 'cil' => str_repeat('b', 40), 'chyba' => 'historie na serveru se rozjela s originem, nedoháním'] + $ok,
        'no-beat'  => null,
        default    => $ok,
    };
    $key = 'beh';
}
header('Content-Type: application/json');
echo json_encode([$key => $beat, 'disk' => $case === 'disk' ? 4.2 : 55.0]);
