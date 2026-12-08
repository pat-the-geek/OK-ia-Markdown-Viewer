// 1.7 — Charge le moteur de rendu de l'app (OKiaMarkdownViewer/Web/render.js) dans Node, sans
// navigateur : marked et KaTeX tels qu'embarqués, un faux DOM qui ne fait rien, et `OKIA_TESTS`
// pour que render.js expose ses transformations du texte (`OKIA._tests`).
import vm from 'node:vm';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const WEB = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../../OKiaMarkdownViewer/Web');

// Un objet qui accepte tout (appels, propriétés, `new`) et ne fait rien : le DOM que render.js
// touche au chargement (écouteurs, messages à l'app).
function rien() {
  const f = function () {};
  return new Proxy(f, {
    get: (_, k) => (k === Symbol.toPrimitive ? () => '' : rien()),
    apply: () => rien(),
    construct: () => rien(),
  });
}

/** Le moteur dans une langue d'app donnée (« fr » par défaut). */
export function charger(langue = 'fr') {
  const ctx = {
    console: { ...console, warn: () => {} },   // KaTeX prévient du « quirks mode » : sans objet ici
    setTimeout, clearTimeout, Intl, URL, btoa, atob, escape, unescape,
    encodeURIComponent, decodeURIComponent,
  };
  ctx.window = ctx;
  ctx.self = ctx;
  ctx.document = rien();
  ctx.navigator = { userAgent: 'node' };
  ctx.OKIA_LANG_APP = langue;
  ctx.OKIA_TESTS = true;
  vm.createContext(ctx);
  for (const f of ['vendor/marked.min.js', 'vendor/katex.min.js', 'render.js']) {
    vm.runInContext(fs.readFileSync(path.join(WEB, f), 'utf8'), ctx, { filename: f });
  }
  // `ctx` : le contexte global, pour poser un document ou un écran tactile le temps d'un test.
  return { ...ctx.OKIA._tests, marked: ctx.marked, langue: ctx.OKIA.langue(), ctx };
}
