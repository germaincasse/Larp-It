class_name WebExtractors
extends RefCounted
## Petits programmes JavaScript executes DANS le navigateur cache (voir HiddenBrowser).
## Chacun lit la page affichee et renvoie du JSON que le jeu sait reafficher a sa sauce.
## Ils ne modifient rien et n'envoient rien : ils lisent, c'est tout.

## Lit une page de resultats Google.
## Renvoie { "results": [ { "title", "url", "display", "host", "snippet" } ], "has_more", "blocked" }.
## Google ne donne plus l'adresse des sites : `url` est son lien de redirection
## (https://www.google.com/goto?url=...), a suivre dans le navigateur cache. `display` est
## l'adresse telle que Google l'affiche, `host` le nom du site.
## `blocked` : Google affiche sa page "trafic exceptionnel" au lieu des resultats.
const GOOGLE_RESULTS := """
(() => {
  const out = [];
  const seen = new Set();
  const root = document.querySelector('#search') || document.querySelector('#rso') || document.body;
  for (const h3 of (root ? root.querySelectorAll('a h3') : [])) {
    const a = h3.closest('a');
    if (!a || !a.href || !/^https?:/.test(a.href)) continue;
    let url = a.href;
    let direct = true;
    try {
      const u = new URL(url);
      if (/(^|\\.)google\\./.test(u.hostname)) {
        direct = false;
        if (u.pathname === '/url' && /^https?:/.test(u.searchParams.get('q') || '')) { url = u.searchParams.get('q'); direct = true; }
        else if (u.pathname !== '/goto' && u.pathname !== '/url') continue;
      }
    } catch (e) { continue; }
    if (seen.has(url)) continue;
    // Le bloc du resultat : on remonte tant qu'on ne deborde pas sur le resultat voisin.
    let box = a.parentElement || a;
    for (let i = 0; i < 8; i++) {
      const up = box.parentElement;
      if (!up || up.querySelectorAll('a h3').length > 1) break;
      box = up;
    }
    const title = (h3.innerText || '').trim();
    if (!title) continue;
    const lines = (box.innerText || '').split('\\n').map(l => l.trim()).filter(l => l.length > 0);
    let cite = '';
    for (const c of box.querySelectorAll('cite')) {
      const t = (c.innerText || '').trim();
      if (/^https?:/.test(t)) { cite = t; break; }
    }
    const at = lines.indexOf(title);
    const site = (at >= 0 && at + 1 < lines.length) ? lines[at + 1] : '';
    let host = site.split(' \\u00b7 ')[0];
    if (direct) { try { host = new URL(url).hostname.replace(/^www\\./, ''); } catch (e) {} }
    else if (cite) { try { host = new URL(cite.split(' ')[0]).hostname.replace(/^www\\./, ''); } catch (e) {} }
    let snippet = '';
    for (const t of lines) {
      if (t.length > snippet.length && t !== title && t !== site && !/^https?:/.test(t)) snippet = t;
    }
    seen.add(url);
    out.push({title: title, url: url, display: (direct ? url : (cite || site)).slice(0, 110), host: host.slice(0, 60), snippet: snippet.slice(0, 300)});
  }
  const text = document.body ? (document.body.innerText || '').slice(0, 3000) : '';
  const blocked = location.pathname.indexOf('/sorry') === 0 || /trafic exceptionnel|unusual traffic/i.test(text);
  const more = !!document.querySelector('#pnnext, a[aria-label*="suivante"], a[aria-label*="Next"], a[aria-label="Page 2"]');
  return JSON.stringify({results: out, has_more: more || out.length >= 8, blocked: blocked});
})()
"""

## Ferme la fenetre de consentement aux cookies de Google en refusant tout, si elle est la.
## Renvoie "clicked" ou "none".
const GOOGLE_REJECT_CONSENT := """
(() => {
  const byId = document.querySelector('#W0wltc');
  if (byId) { byId.click(); return 'clicked'; }
  for (const b of document.querySelectorAll('button, [role=button], input[type=submit]')) {
    const label = ((b.innerText || b.value || '') + ' ' + (b.getAttribute('aria-label') || '')).toLowerCase();
    if (/tout refuser|reject all|alle ablehnen|rechazar todo|rifiuta tutto/.test(label)) { b.click(); return 'clicked'; }
  }
  return 'none';
})()
"""

## Lit le contenu utile de n'importe quelle page web ("mode lecture") : titres, paragraphes,
## elements de liste et grandes images, dans l'ordre de la page. Les liens et le gras sont
## rendus en BBCode. Menus, pieds de page, bandeaux de cookies et encarts sont ecartes.
## Renvoie { "title", "url", "blocks": [...], "text_length": int } au format de HtmlReader.
const READ_PAGE := """
(() => {
  const esc = s => s.replace(/\\[/g, '[lb]');
  const SKIP = 'nav,footer,aside,form,script,style,noscript,iframe,svg,button,select,dialog,'
    + '[role=navigation],[role=banner],[role=contentinfo],[role=dialog],[aria-hidden=true],'
    + '[class*=cookie i],[id*=cookie i],[class*=consent i],[id*=consent i],[class*=newsletter i],'
    + '[class*=popup i],[class*=modal i],[class*=share i],[class*=social i],[class*=comment i],'
    + '[class*=sidebar i],[class*=related i],[class*=breadcrumb i],[class*=advert i],[class*=promo i]';
  const visible = el => {
    if (!el.getClientRects().length) return false;
    const cs = getComputedStyle(el);
    return cs.visibility !== 'hidden' && cs.display !== 'none';
  };
  const inline = node => {
    let out = '';
    for (const child of node.childNodes) {
      if (child.nodeType === 3) { out += esc(child.textContent.replace(/\\s+/g, ' ')); continue; }
      if (child.nodeType !== 1) continue;
      const tag = child.tagName;
      if (tag === 'SCRIPT' || tag === 'STYLE' || tag === 'NOSCRIPT' || tag === 'SUP') continue;
      if (tag === 'BR') { out += '\\n'; continue; }
      const inner = inline(child);
      if (!inner.trim()) continue;
      if (tag === 'A' && child.href && /^https?:/.test(child.href)) {
        out += '[url=' + child.href.replace(/\\[/g, '%5B').replace(/\\]/g, '%5D') + ']' + inner + '[/url]';
      } else if (tag === 'B' || tag === 'STRONG') out += '[b]' + inner + '[/b]';
      else if (tag === 'I' || tag === 'EM') out += '[i]' + inner + '[/i]';
      else out += inner;
    }
    return out;
  };
  // Zone principale : le plus gros bloc "article" ou "main", sinon toute la page.
  let root = null, best = 0;
  for (const cand of document.querySelectorAll('article, main, [role=main], #content, #main, .post, .article, .entry-content')) {
    const len = (cand.innerText || '').length;
    if (len > best) { best = len; root = cand; }
  }
  if (!root || best < 600) root = document.body;
  const skipped = el => {
    const bad = el.closest(SKIP);
    return !!bad && bad !== root && bad !== document.body && bad !== document.documentElement && !bad.contains(root);
  };
  const blocks = [];
  const seenImages = new Set();
  let images = 0, total = 0;
  for (const el of (root ? root.querySelectorAll('h1,h2,h3,h4,p,li,blockquote,img') : [])) {
    if (blocks.length >= 140) break;
    if (skipped(el) || !visible(el)) continue;
    const tag = el.tagName;
    if (tag === 'IMG') {
      const src = el.currentSrc || el.src || '';
      if (images >= 6 || !/^https?:/.test(src) || seenImages.has(src)) continue;
      if (el.naturalWidth < 220 || el.naturalHeight < 120 || /\\.(svg|gif)(\\?|$)/i.test(src)) continue;
      seenImages.add(src);
      images++;
      blocks.push({type: 'img', src: src, alt: (el.alt || '').slice(0, 160)});
      continue;
    }
    if ((tag === 'LI' || tag === 'BLOCKQUOTE') && el.querySelector('li, p')) continue;
    const plain = (el.innerText || '').replace(/\\s+/g, ' ').trim();
    if (!plain) continue;
    let linked = 0;
    for (const a of el.querySelectorAll('a')) linked += (a.innerText || '').length;
    const ratio = linked / Math.max(plain.length, 1);
    if (tag[0] === 'H') {
      if (plain.length <= 160) blocks.push({type: 'h', level: +tag[1], text: esc(plain), length: plain.length});
    } else if (tag === 'LI') {
      if (plain.length >= 12 && ratio < 0.7) { blocks.push({type: 'li', text: inline(el).trim(), length: plain.length}); total += plain.length; }
    } else if (plain.length >= 40 && (ratio < 0.6 || plain.length > 300)) {
      blocks.push({type: 'p', text: inline(el).trim(), length: plain.length});
      total += plain.length;
    }
  }
  return JSON.stringify({title: document.title, url: location.href, blocks: blocks, text_length: total});
})()
"""
