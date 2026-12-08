// Holds skills/z-ens-normalize/SKILL.md to the code it describes.
// Usage: node tests/skill_test.mjs <examples/example.zig binary> <examples/minimal.c binary>
import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import { readFileSync } from 'node:fs';

const root = new URL('..', import.meta.url);
const read = (path) => readFileSync(new URL(path, root), 'utf8');
const skill = read('skills/z-ens-normalize/SKILL.md');
const [zigBinary, cBinary] = process.argv.slice(2);
assert.ok(zigBinary && cBinary, 'pass the two example binaries');

const front = skill.match(/^---\nname: (.+)\ndescription: (.+)\n---\n/);
assert.ok(front, 'frontmatter has exactly name and description');
assert.equal(front[1], 'z-ens-normalize');
assert.ok(front[2].length > 100 && front[2].length <= 1024);

// Each runnable example is a real file, shown whole, followed by its exact output.
function example(language, file) {
    const source = read(file);
    const shown = skill.indexOf('```' + language + '\n' + source + '```\n');
    assert.notEqual(shown, -1, `${file} is not shown unchanged in the skill`);
    const output = skill.slice(shown).match(/```\n\n```text\n([\s\S]*?)```\n/);
    assert.ok(output, `${file} has no output block`);
    return output[1];
}

const zig = spawnSync(zigBinary, { encoding: 'utf8' });
assert.equal(zig.status, 0, zig.stderr);
assert.equal(zig.stderr, example('zig', 'examples/example.zig'));

const c = spawnSync(cBinary, { encoding: 'utf8' });
assert.equal(c.status, 0, c.stderr);
assert.equal(c.stdout, example('c', 'examples/minimal.c'));

// The error table lists every member of Error with its C code.
const zigErrors = read('src/root.zig').match(/pub const Error = error\{([\s\S]*?)\n\};/)[1];
const names = [...zigErrors.matchAll(/^\s+([A-Z]\w+),$/gm)].map((m) => m[1]);
assert.equal(names.length, 15);
const header = read('include/z_ens_normalize.h');
const codes = new Map(
    [...header.matchAll(/ZENS_ERROR_(\w+) = (-\d+)/g)].map((m) => [m[1].replaceAll('_', ''), m[2]]),
);
const rows = new Map([...skill.matchAll(/^\| `(\w+)` \| `(-\d+)` \|/gm)].map((m) => [m[1], m[2]]));
assert.deepEqual([...rows.keys()].sort(), [...names].sort());
for (const [name, code] of rows) {
    assert.equal(code, codes.get(name.toUpperCase()), `${name} has the wrong C code`);
}

// Every C symbol the skill names is declared in the header.
const symbols = new Set(skill.match(/\bzens_\w+/g));
assert.ok(symbols.size >= 8);
for (const symbol of symbols) {
    assert.ok(new RegExp(`\\b${symbol}\\(`).test(header), `${symbol} is not in the header`);
}

// The package ships the skill and the example it shows.
const paths = read('build.zig.zon').match(/\.paths = \.\{([\s\S]*?)\}/)[1];
for (const path of ['skills', 'examples', 'src', 'include']) {
    assert.ok(paths.includes(`"${path}"`), `build.zig.zon paths misses ${path}`);
}

// The README sends agents to the skill with the command the skills CLI accepts.
assert.ok(read('README.md').includes('npx skills add evmts/z-ens-normalize'));
console.log('skill examples and tables match the code');
