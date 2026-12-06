import { Flow } from "@smthrs/flow"
import { Node } from "@smthrs/plan"
import { CiJob } from "@smthrs/sandbox"
import { Schema } from "effect"

const promptCheck = CiJob.make("gardening-prompt", {
  steps: [
    {
      name: "verify-prompt",
      run: "test -s .smithers/prompts/gardening.md && head -n 5 .smithers/prompts/gardening.md",
      timeoutSeconds: 60,
    },
    {
      name: "verify-manifest",
      run: "node -e 'const fs = require(\"node:fs\"); const m = JSON.parse(fs.readFileSync(\".smithers/factory.json\", \"utf8\")); if (m.apiVersion !== 1 || !Array.isArray(m.contributes?.triggers)) process.exit(1); console.log(\"triggers:\", m.contributes.triggers.length)'",
      timeoutSeconds: 60,
    },
  ],
})

const docsAndGuards = CiJob.make("docs-and-guards", {
  steps: [
    {
      name: "verify-conformance-assertions-enforced",
      run: "node -e 'const fs = require(\"node:fs\"); for (const f of [\"tests/ensip15_test.zig\", \"tests/nf_test.zig\"]) { const s = fs.readFileSync(f, \"utf8\"); if (!s.includes(\"expectEqual(@as(usize, 0), failed_tests)\") && !s.includes(\"expectEqual(0, failed_tests)\") && !s.includes(\"expectEqual(total_tests, passed_tests)\")) { console.error(\"Conformance failure assertion missing in\", f); process.exit(1); } } console.log(\"conformance assertions active\");'",
      timeoutSeconds: 60,
    },
    {
      name: "verify-readme-links-and-zon",
      run: "node -e 'const fs = require(\"node:fs\"); const readme = fs.readFileSync(\"README.md\", \"utf8\"); if (readme.includes(\"YOUR_USERNAME\")) { console.error(\"Placeholder URL found in README.md\"); process.exit(1); } for (const f of [\"AGENTS.md\", \"docs/architecture.md\", \"formal/EnsNormFormal.lean\", \"tests/bench.zig\"]) { if (!fs.existsSync(f) || fs.statSync(f).size === 0) { console.error(\"Missing required artifact:\", f); process.exit(1); } } const lean = fs.readFileSync(\"formal/EnsNormFormal.lean\", \"utf8\"); if (/\\bsorry\\b|\\badmit\\b|^\\s*axiom\\b/m.test(lean)) { console.error(\"sorry/admit/axiom found in formal/EnsNormFormal.lean\"); process.exit(1); } const zon = fs.readFileSync(\"build.zig.zon\", \"utf8\"); for (const p of [\"LICENSE\", \"README.md\"]) { if (!zon.includes(p)) { console.error(\"build.zig.zon missing\", p); process.exit(1); } } console.log(\"README, docs, formal, and build.zig.zon hygiene OK\");'",
      timeoutSeconds: 60,
    },
  ],
})

const zigSuite = CiJob.make("zig-conformance-suite", {
  steps: [
    {
      name: "zig-build-test-fuzz-e2e-bench",
      run: "if command -v zig >/dev/null 2>&1; then zig version && zig build install c-lib wasm-all copy-test-data -Doptimize=ReleaseSafe && zig build test -Doptimize=ReleaseSafe && zig build fuzz -Doptimize=ReleaseSafe && zig build e2e && zig build bench -Doptimize=ReleaseSafe && node examples/example_node.mjs; else echo 'SKIP: zig not installed in sandbox container'; fi",
      timeoutSeconds: 540,
    },
    {
      name: "lean-formal-check",
      run: "if command -v lake >/dev/null 2>&1; then (cd formal && lake build); else echo 'SKIP: lake not installed in sandbox container'; fi",
      timeoutSeconds: 300,
    },
  ],
})

export default Flow.make("gardening", {
  description:
    "Daily repository gardening for evmts/z-ens-normalize: prompt hygiene, conformance assertion & packaging guards, and Zig build/test/fuzz/e2e verification.",
  capabilities: ["sandbox:job"],
  modelInvocable: true,
  payload: {
    run: Schema.String,
    repo: Schema.String,
    sha: Schema.String,
    ref: Schema.String,
    event: Schema.String,
  },
  success: Schema.Struct({
    promptCheck: CiJob.Result,
    docsAndGuards: CiJob.Result,
    zigSuite: CiJob.Result,
  }),
  body: (target) =>
    Node.all({
      promptCheck: promptCheck.call(target),
      docsAndGuards: docsAndGuards.call(target),
      zigSuite: zigSuite.call(target),
    }),
})
