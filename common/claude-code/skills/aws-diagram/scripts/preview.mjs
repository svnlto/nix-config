// Render a built page's diagram to SVG without a browser. Usage: node preview.mjs <page.html> <out.svg>
import fs from 'node:fs';

const [page, out] = process.argv.slice(2);
const html = fs.readFileSync(page, 'utf8');
const model = html.match(/<script type="application\/json" id="model">([\s\S]*?)<\/script>/)[1];
const code = [...html.matchAll(/<script>([\s\S]*?)<\/script>/g)].at(-1)[1];

const els = {};
const el = id => (els[id] ??= {
  id, attrs: {}, innerHTML: '', textContent: id === 'model' ? model : '', hidden: false,
  setAttribute(k, v) { this.attrs[k] = v; }, querySelectorAll: () => [], querySelector: () => null, addEventListener() {},
});
globalThis.document = { getElementById: el };
globalThis.CSS = { escape: s => s };
new Function(code)();

// Light theme: take the first light-dark() branch, then resolve var() chains.
const css = html.match(/<style>([\s\S]*?)<\/style>/)[1].replace(/light-dark\(([^,]+),[^)]+\)/g, '$1');
const vars = Object.fromEntries([...css.matchAll(/(--[\w-]+):([^;}]+)/g)].map(m => [m[1], m[2].trim()]));
const resolve = s => s.replace(/var\((--[\w-]+)\)/g, (_, v) => resolve(vars[v] ?? '#f0f'));
const style = resolve(css.replace(/:root[^{]*\{[^}]*\}/g, ''));

const svg = els.iso;
const width = Math.round(Number(svg.attrs.viewBox.split(' ')[2]) * 1.2);
fs.writeFileSync(out, `<svg xmlns="http://www.w3.org/2000/svg" class="iso" viewBox="${svg.attrs.viewBox}" width="${width}"><style>${style}</style><rect x="-1e5" y="-1e5" width="2e5" height="2e5" fill="#fff"/>${resolve(svg.innerHTML)}</svg>`);
console.log(`wrote ${out} (viewBox ${svg.attrs.viewBox})`);
