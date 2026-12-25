// Iscrtavanje filma kadar po kadar: node video/render.js <izlazna mapa> [od] [do] [korak] [fps] [širina] [visina] [gustoća piksela]
// Treba: playwright i lokalni paket three@0.180.0 (npm i three@0.180.0) ili pristup CDN-u; ffmpeg spaja kadrove.
const { chromium } = require('playwright'), fs = require('fs'), path = require('path'), http = require('http');
const [, , izlaz, od = 0, dok = 1e9, korak = 1, fps = 30, W = 1920, H = 1080, G = 4 / 3] = process.argv, korijen = path.resolve(__dirname, '..');
(async () => {
  fs.mkdirSync(izlaz, { recursive: true });
  const srv = http.createServer((q, r) => { const f = path.join(korijen, q.url === '/' ? 'index.html' : path.normalize(q.url)); if (!fs.existsSync(f)) { r.statusCode = 404; return r.end(); } r.setHeader('content-type', f.endsWith('.js') ? 'text/javascript' : 'text/html; charset=utf-8'); r.end(fs.readFileSync(f)); }).listen(0);
  const b = await chromium.launch({ args: ['--use-gl=angle', '--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist'] });
  const pg = await b.newPage({ viewport: { width: +W, height: +H }, deviceScaleFactor: +G }); pg.on('pageerror', e => console.log('GREŠKA', e.stack)); pg.on('console', m => m.type() === 'error' && console.log(m.text()));
  let three = null; try { three = path.dirname(path.dirname(require.resolve('three', { paths: [process.cwd()] }))); } catch { }
  if (three) await pg.route('https://cdn.jsdelivr.net/npm/three@0.180.0/**', r => r.fulfill({ contentType: 'text/javascript', headers: { 'access-control-allow-origin': '*' }, body: fs.readFileSync(path.join(three, new URL(r.request().url()).pathname.split('three@0.180.0/')[1])) }));
  await pg.goto(`http://localhost:${srv.address().port}/`); await pg.waitForFunction(() => window.sat && document.querySelector('#load.done'));
  await pg.evaluate(async () => { window.film = await import('/video/film.js'); });
  const N = Math.min(+dok, Math.round(await pg.evaluate(() => film.TRAJANJE) * fps)); let zadnji = -1;
  for (let i = +od; i < N; i += +korak) {
    const f = path.join(izlaz, String(i).padStart(5, '0') + '.jpg'); if (fs.existsSync(f)) continue; const t0 = Date.now();
    await pg.evaluate(([a, i, fps]) => { for (let k = a; k < i; k++) film.kadar(k, fps, false); film.kadar(i, fps, true); }, [zadnji + 1, i, +fps]); zadnji = i;
    const t1 = Date.now(); await pg.screenshot({ path: f + '.tmp', type: 'jpeg', quality: 96 }); fs.renameSync(f + '.tmp', f); if (process.env.V) console.log(i, t1 - t0, Date.now() - t1);
  }
  await b.close(); srv.close();
})();
