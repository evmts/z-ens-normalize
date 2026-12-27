// Exercise the example's actual startup script with a small DOM fixture.
import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import { runInNewContext } from 'node:vm';

const html = await readFile(new URL('../examples/example.html', import.meta.url), 'utf8');
const source = html.match(/<script type="module">([\s\S]*?)<\/script>/)[1];

async function load(response) {
    const status = { style: {} };
    const control = () => ({ disabled: true, addEventListener() {} });
    const elements = { status, normalize: control(), beautify: control(), nameInput: control() };
    let decodes = 0;
    await runInNewContext(source, {
        TextEncoder, TextDecoder,
        console: { error() {} },
        document: { getElementById: (id) => elements[id] },
        fetch: async () => response,
        WebAssembly: {
            async instantiate(bytes, imports) {
                decodes++;
                return WebAssembly.instantiate(bytes, imports);
            },
        },
    });
    assert.equal(elements.normalize.disabled, elements.beautify.disabled);
    return { decodes, disabled: elements.normalize.disabled, status: status.textContent };
}

for (const code of [404, 503]) {
    const failed = await load(new Response('HTTP error page', { status: code }));
    assert.match(failed.status, new RegExp('HTTP ' + code));
    assert.equal(failed.decodes, 0);
    assert.equal(failed.disabled, true);
}
const malformed = await load(new Response('not wasm'));
assert.equal(malformed.disabled, true);
assert.equal(malformed.decodes, 1);
assert.match(malformed.status, /Error loading WebAssembly/);
const ok = await load(new Response(await readFile(process.argv[2])));
assert.equal(ok.disabled, false);
assert.equal(ok.decodes, 1);
assert.match(ok.status, /loaded successfully/);
