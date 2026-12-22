// ─────────────────────────────────────────────────────
//   project · Stacks
//   module  · security/eslint/rules.mjs — the rules: code execution and unescaped HTML
//   author  · Jiří "8B1T" Lhotský
// ─────────────────────────────────────────────────────
import noUnsanitized from "eslint-plugin-no-unsanitized";
import security from "eslint-plugin-security";

// 116 hits in our own code, none real (measured 2026-12-23): any obj[key],
// any computed file name or pattern in command-line tools
const NOISE = ["detect-object-injection", "detect-non-literal-fs-filename", "detect-non-literal-regexp"];

export default [{
  files: ["**/*.{js,mjs,cjs}", "**/!(*.*)"], // the second: node scripts without an extension
  plugins: { "no-unsanitized": noUnsanitized, security },
  languageOptions: {
    sourceType: "module",
    // WARN · without these no-eval and no-implied-eval miss window.eval() and setTimeout("code")
    globals: Object.fromEntries(["window", "globalThis", "self", "global", "setTimeout", "setInterval"].map((g) => [g, "readonly"])),
  },
  rules: {
    "no-eval": "error",
    "no-implied-eval": "error",
    "no-new-func": "error",
    "no-script-url": "error",
    "no-unsanitized/method": "error",
    "no-unsanitized/property": "error",
    ...Object.fromEntries(Object.keys(security.rules).filter((r) => !NOISE.includes(r)).map((r) => [`security/${r}`, "error"])),
  },
}];
