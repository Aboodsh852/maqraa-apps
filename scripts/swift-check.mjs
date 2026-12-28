// Syntax only: parses every Swift file and prints what the grammar could not read. It does not type-check.
import { createRequire } from 'node:module';
import { readdirSync, readFileSync } from 'node:fs';
const req = createRequire('D:/tmp/swiftparse/'), Parser = req('web-tree-sitter');
await Parser.init();
const p = new Parser(); p.setLanguage(await Parser.Language.load(req.resolve('tree-sitter-wasms/out/tree-sitter-swift.wasm')));
const dir = new URL('../ios/Sources/', import.meta.url); let n = 0;
for (const f of readdirSync(dir)) {
  const src = readFileSync(new URL(f, dir), 'utf8'), lines = src.split('\n'), seen = new Set();
  const walk = (x) => { if (x.type === 'ERROR' || x.isMissing) { const l = x.startPosition.row; if (!seen.has(l)) { seen.add(l); n++; console.log(`${f}:${l + 1}:${x.startPosition.column} ${x.isMissing ? 'missing ' + x.type : JSON.stringify(x.text.slice(0, 70))} | ${lines[l].slice(Math.max(0, x.startPosition.column - 40), x.startPosition.column + 60)}`); } return; } if (x.hasError) for (const c of x.children) walk(c); };
  const t = p.parse(src); walk(t.rootNode); t.delete();
}
console.log(n, 'places');
