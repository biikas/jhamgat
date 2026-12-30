// Keep the generated, immutable release intact. Only /app uses the combined document.
import fs from 'node:fs';
const root = 'public/app';
if (fs.existsSync(root + '/VERSION')) {
  const version = fs.readFileSync(root + '/VERSION', 'utf8').trim();
  if (!/^\d{10,}$/.test(version)) throw Error('Invalid Flutter release');
  const dir = root + '/' + version;
  const html = fs.readFileSync(dir + '/index.html', 'utf8');
  const bootstrap = fs.readFileSync(dir + '/flutter_bootstrap.js', 'utf8');
  const call = bootstrap.lastIndexOf('_flutter.loader.load(');
  if (call < 0) throw Error('Missing Flutter loader invocation');
  const loader = bootstrap.slice(0, call) + fs.readFileSync('deploy/startup.js', 'utf8');
  const tag = '<script src="flutter_bootstrap.js" async></script>';
  if (!html.includes(tag) || /<\/script/i.test(loader)) throw Error('Unexpected Flutter bootstrap');
  // Flutter normally discovers fonts only after the engine and manifest arrive.
  // Start the small, public assets alongside the engine, including on direct visits.
  const manifest = JSON.parse(fs.readFileSync(dir + '/assets/FontManifest.json', 'utf8'));
  const fonts = manifest.flatMap(family => family.fonts.map(font => font.asset));
  const hints = ['FontManifest.json', ...fonts]
    .filter(file => /^[a-zA-Z0-9_./-]+$/.test(file) && !file.includes('..') && fs.existsSync(dir + '/assets/' + file))
    .map(file => 'assets/' + file);
  // The Flutter build waits for this PNG before runApp. Serve that single static
  // GET from the page and restore fetch immediately, even on a failed startup.
  const symbol = fs.readFileSync(dir + '/assets/assets/brand/symbol.png').toString('base64');
  const icon = fs.readFileSync(dir + '/icons/Icon-192.png').toString('base64');
  const inlineSymbol = `(() => {
    const original = window.fetch;
    const url = new URL('assets/assets/brand/symbol.png', document.baseURI).href;
    const restore = () => { if (window.fetch === load) window.fetch = original; };
    function load(input, init) {
      const target = input instanceof Request ? input.url : String(input);
      const method = init?.method || (input instanceof Request ? input.method : 'GET');
      if (method === 'GET' && target.endsWith('/symbol.png') && new URL(target, document.baseURI).href === url) {
        restore();
        const bytes = Uint8Array.from(atob('${symbol}'), c => c.charCodeAt(0));
        return Promise.resolve(new Response(bytes, {headers: {'Content-Type': 'image/png'}}));
      }
      return original.call(window, input, init);
    }
    window.fetch = load;
    setTimeout(restore, 60000);
  })();`;
  const page = html
    .replace('src="icons/Icon-192.png"', 'src="data:image/png;base64,' + icon + '"')
    .replace(tag, () => '<script>\n' + inlineSymbol + '\n' + loader.replace('__JW_HINTS__', JSON.stringify(hints)) + '\n</script>');
  fs.writeFileSync('public/launch.html', page);
}
