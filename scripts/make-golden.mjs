// Author: Claude Opus 5.6 Low
// Date: 22-December-2026
// PURPOSE: Runs every DASH transform in Node over a fixed set of awkward inputs and records a SHA-256 of
//          each result (or of its error) in Tests/DashCoreTests/Resources/golden.json. The Swift tests run
//          the same inputs through Apple's engine and must match. Hashes keep the file small.
// SRP/DRY check: Pass - uses the same generated bundle the app ships.
import { createHash } from 'node:crypto';
import { mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import vm from 'node:vm';

const root = new URL('..', import.meta.url);
vm.runInThisContext(readFileSync(new URL('Sources/DashCore/Resources/dash-engine.js', root), 'utf8'));
const engine = globalThis.DashEngine;
const inputs = [
  'Hello, World! 123', '', 'The quick brown fox\njumps over the lazy dog.\n\n  Indented\ttab.',
  'Caf\u00e9 na\u00efve \u00dcber \u00df \u0130stanbul', '\u{1F468}\u200D\u{1F469}\u200D\u{1F467} \u{1F1FA}\u{1F1F8} e\u0301', '\u4f60\u597d \u0645\u0631\u062d\u0628\u0627 \u0e2a\u0e27\u0e31\u0e2a\u0e14\u0e35',
  '{"a": [1, 2.5], "b": "x\\"y"}', '\ufeffBOM and \u0000 nul', 'word '.repeat(400),
];
const sha = (text) => createHash('sha256').update(text, 'utf8').digest('hex');
const results = {};
for (const { id } of JSON.parse(engine.catalog()).transforms) {
  results[id] = inputs.map((input) => {
    const steps = JSON.stringify([{ id }]);
    const first = engine.run(steps, input);
    if (engine.run(steps, input) !== first) throw new Error(`${id} is not repeatable, so it cannot be compared`);
    const { output, error } = JSON.parse(first);
    return sha(error ? `error|${output}` : output);
  });
}
const dir = new URL('Tests/DashCoreTests/Resources/', root);
mkdirSync(dir, { recursive: true });
writeFileSync(new URL('golden.json', dir), JSON.stringify({ inputs, results }, null, 1) + '\n');
console.log(`golden: ${Object.keys(results).length} transforms x ${inputs.length} inputs`);
