<?php
// ─────────────────────────────────────────────────────
//   project · Stacks
//   module  · web/taint/kirby.stub.php — where visitor input enters a Kirby site
//   author  · Jiří "8B1T" Lhotský
// ─────────────────────────────────────────────────────
// Psalm knows $_GET and friends, not Kirby's wrappers. Signatures as in Kirby 6.
namespace {
    /** @psalm-taint-source input */
    function get(mixed $key = null, mixed $default = null): mixed {}
}
namespace Kirby\Http {
    class Request {
        /** @psalm-taint-source input */
        public function get(string|array|null $key = null, mixed $fallback = null): mixed {}
        /** @psalm-taint-source input */
        public function data(): array {}
        /** @psalm-taint-source input */
        public function header(string $key, mixed $default = null): string|null {}
    }
}
namespace Kirby\Http\Request {
    class Body {
        /** @psalm-taint-source input */
        public function toArray(): array {}
        /** @psalm-taint-source input */
        public function get(string|array|null $key = null, mixed $default = null): mixed {}
    }
    class Query {
        /** @psalm-taint-source input */
        public function toArray(): array {}
        /** @psalm-taint-source input */
        public function get(string|array|null $key = null, mixed $default = null): mixed {}
    }
}
