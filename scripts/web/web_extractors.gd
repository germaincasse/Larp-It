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
    let host = site.split(/\\s*\\u00b7\\s*/)[0];
    if (direct) { try { host = new URL(url).hostname.replace(/^www\\./, ''); } catch (e) {} }
    else if (cite) { try { host = new URL(cite.split(' ')[0]).hostname.replace(/^www\\./, ''); } catch (e) {} }
    let snippet = '';
    for (const t of lines) {
      if (t.length > snippet.length && t !== title && t !== site && !/^https?:/.test(t)) snippet = t;
    }
    seen.add(url);
    // Google etiquette les resultats qui sont des fichiers : rien a afficher dans le jeu.
    const file = lines.some(l => /^(PDF|DOC|DOCX|PPT|PPTX|XLS|XLSX)$/.test(l));
    out.push({title: title, url: url, display: (direct ? url : (cite || site)).slice(0, 110), host: host.slice(0, 60), snippet: snippet.slice(0, 300), file: file});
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
##
## Le texte est pris la ou il se trouve : dans les balises p, li, blockquote, mais aussi
## directement dans les div, cellules de tableau et sections (vieux sites sans paragraphes,
## sites dont tout le texte est dans des span). Un bloc designe comme "encart" par son nom
## de classe (newsletter, comment, share...) n'est ecarte que s'il est petit : s'il porte
## l'essentiel du texte de la page, c'est l'article lui-meme.
##
## Renvoie { "title", "url", "blocks": [...], "text_length": int, "wall": String } au format
## de HtmlReader. `wall` signale une page qui n'est pas le contenu demande :
##   "consent"   mur de cookies qui remplace la page (YouTube, Google)
##   "challenge" verification anti-robot qui se resout seule en quelques secondes
##   "blocked"   acces refuse au navigateur cache
const READ_PAGE := """
(() => {
  const esc = s => s.replace(/\\[/g, '[lb]');
  const SKIP = 'nav,footer,aside,form,script,style,noscript,iframe,svg,button,select,dialog,'
    + '[role=navigation],[role=banner],[role=contentinfo],[role=dialog],[aria-hidden=true],'
    + '[class*=cookie i],[id*=cookie i],[class*=consent i],[id*=consent i],[class*=newsletter i],'
    + '[class*=popup i],[class*=modal i],[class*=share i],[class*=social i],[class*=comment i],'
    + '[class*=sidebar i],[class*=related i],[class*=breadcrumb i],[class*=advert i],[class*=promo i]';
  const NEVER = 'script,style,noscript,iframe,svg,button,select';
  const INLINE = new Set(['A', 'B', 'STRONG', 'I', 'EM', 'SPAN', 'FONT', 'U', 'SMALL', 'MARK', 'SUB', 'CODE',
    'ABBR', 'CITE', 'Q', 'TIME', 'BIG', 'S', 'LABEL', 'INS', 'DEL', 'KBD', 'VAR', 'SAMP', 'TT']);
  const BOXES = new Set(['DIV', 'TD', 'TH', 'SECTION', 'ARTICLE', 'MAIN', 'DD', 'DT', 'CENTER', 'FIGCAPTION', 'PRE', 'BODY']);
  const visible = el => {
    if (!el.getClientRects().length) return false;
    const cs = getComputedStyle(el);
    return cs.visibility !== 'hidden' && cs.display !== 'none';
  };
  const plainOf = t => t.replace(/\\[url=[^\\]]*\\]|\\[\\/url\\]|\\[\\/?[bi]\\]/g, '').replace(/\\[lb\\]/g, '[').replace(/\\s+/g, ' ').trim();
  const linkedOf = t => {
    let n = 0;
    for (const m of t.matchAll(/\\[url=[^\\]]*\\]([\\s\\S]*?)\\[\\/url\\]/g)) n += plainOf(m[1]).length;
    return n;
  };

  const extract = root => {
    const rootLength = Math.max((root.textContent || '').length, 1);
    const verdicts = new WeakMap();
    // Un encart est ecarte, sauf s'il porte une grosse part du texte de la page.
    const isWidget = box => {
      if (verdicts.has(box)) return verdicts.get(box);
      const big = !box.matches(NEVER) && (box.matches('article, main, [role=main]') || (box.textContent || '').length > rootLength * 0.35);
      verdicts.set(box, !big);
      return !big;
    };
    const skipped = el => {
      let box = el.closest(SKIP);
      while (box && box !== root && box !== document.body && box !== document.documentElement && !box.contains(root)) {
        if (isWidget(box)) return true;
        box = box.parentElement ? box.parentElement.closest(SKIP) : null;
      }
      return false;
    };
    // Chaque bout de texte n'est lu qu'une fois, quel que soit l'empilement des balises.
    const used = new WeakSet();
    const consume = el => {
      const walker = document.createTreeWalker(el, NodeFilter.SHOW_TEXT);
      let node;
      while ((node = walker.nextNode())) used.add(node);
    };
    // Texte d'un element en BBCode. deep : tout ce qu'il contient ; sinon son texte direct et
    // ses balises en ligne, les blocs enfants (lus a part) laissant une coupure.
    const gather = (node, deep) => {
      let out = '';
      for (const child of node.childNodes) {
        if (child.nodeType === 3) {
          if (used.has(child)) continue;
          used.add(child);
          out += esc(child.textContent.replace(/\\s+/g, ' '));
          continue;
        }
        if (child.nodeType !== 1) continue;
        const tag = child.tagName;
        if (tag === 'SCRIPT' || tag === 'STYLE' || tag === 'NOSCRIPT' || tag === 'SUP' || tag === 'BUTTON' || tag === 'svg') continue;
        if (tag === 'BR') { out += '\\n'; continue; }
        if (!deep && (!INLINE.has(tag) || child.querySelector('p, div, li, h1, h2, h3, h4, table'))) { out += '\\u0001'; continue; }
        const inner = gather(child, true);
        if (!inner.trim()) continue;
        if (tag === 'A' && child.href && /^https?:/.test(child.href)) {
          out += '[url=' + child.href.replace(/\\[/g, '%5B').replace(/\\]/g, '%5D') + ']' + inner + '[/url]';
        } else if (tag === 'B' || tag === 'STRONG') out += '[b]' + inner + '[/b]';
        else if (tag === 'I' || tag === 'EM') out += '[i]' + inner + '[/i]';
        else out += inner;
      }
      return out;
    };

    const blocks = [];
    const seenImages = new Set();
    let images = 0, total = 0;
    for (const el of root.querySelectorAll('*')) {
      if (blocks.length >= 140) break;
      const tag = el.tagName;
      if (tag === 'IMG') {
        const src = el.currentSrc || el.src || '';
        if (images >= 6 || !/^https?:/.test(src) || seenImages.has(src)) continue;
        if (el.naturalWidth < 220 || el.naturalHeight < 120 || /\\.(svg|gif)(\\?|$)/i.test(src)) continue;
        if (skipped(el) || !visible(el)) continue;
        seenImages.add(src);
        images++;
        blocks.push({type: 'img', src: src, alt: (el.alt || '').slice(0, 160)});
        continue;
      }
      const isHeading = tag === 'H1' || tag === 'H2' || tag === 'H3' || tag === 'H4';
      const isLeaf = tag === 'P' || tag === 'LI' || tag === 'BLOCKQUOTE';
      if (!isHeading && !isLeaf && !BOXES.has(tag)) continue;
      if (!isHeading && !isLeaf) {
        // Une boite ne compte que si elle porte du texte a elle (hors de ses blocs enfants).
        let own = 0;
        for (const child of el.childNodes) {
          if (child.nodeType === 3) own += child.textContent.trim().length;
          else if (child.nodeType === 1 && INLINE.has(child.tagName)) own += (child.textContent || '').trim().length;
          if (own >= 80) break;
        }
        if (own < 80) continue;
      }
      if (skipped(el) || !visible(el)) continue;
      if (isHeading) {
        const plain = (el.innerText || '').replace(/\\s+/g, ' ').trim();
        consume(el);
        if (plain && plain.length <= 160) blocks.push({type: 'h', level: +tag[1], text: esc(plain), length: plain.length});
        continue;
      }
      if (isLeaf) {
        if ((tag === 'LI' || tag === 'BLOCKQUOTE') && el.querySelector('li, p')) continue;
        const text = gather(el, true).trim();
        const length = plainOf(text).length;
        if (!length) continue;
        const ratio = linkedOf(text) / length;
        if (tag === 'LI') {
          if (length >= 12 && ratio < 0.7) { blocks.push({type: 'li', text: text, length: length}); total += length; }
        } else if (length >= 40 && (ratio < 0.6 || length > 300)) {
          blocks.push({type: 'p', text: text, length: length});
          total += length;
        }
        continue;
      }
      // Boite : son texte, coupe aux blocs enfants et aux doubles retours a la ligne.
      for (const raw of gather(el, false).split(/\\u0001|\\n\\s*\\n/)) {
        const text = raw.trim();
        const length = plainOf(text).length;
        if (length >= 80 && linkedOf(text) / length < 0.5) {
          blocks.push({type: 'p', text: text, length: length});
          total += length;
        }
      }
    }
    return {blocks: blocks, total: total};
  };

  // Zone principale : le plus gros bloc "article" ou "main", sinon toute la page.
  let root = null, best = 0;
  for (const cand of document.querySelectorAll('article, main, [role=main], #content, #main, .post, .article, .entry-content')) {
    const len = (cand.innerText || '').length;
    if (len > best) { best = len; root = cand; }
  }
  if (!root || best < 600) root = document.body;
  let result = root ? extract(root) : {blocks: [], total: 0};
  // La zone choisie ne donne presque rien : on relit toute la page.
  if (root && root !== document.body && result.total < 400) {
    const whole = extract(document.body);
    if (whole.total > result.total) result = whole;
  }

  const title = document.title || '';
  let wall = '';
  if (/^consent\\./.test(location.hostname) || /^(before you continue|avant d.acc.der|avant de continuer|bevor sie|antes de (continuar|ir)|prima di continuare)/i.test(title)) wall = 'consent';
  else if (/^(just a moment|un instant|einen moment|un momento|checking your browser)/i.test(title)) wall = 'challenge';
  else if (/^(access denied|attention required|403 forbidden|forbidden|are you a robot|robot check|pardon our interruption)/i.test(title)) wall = 'blocked';
  return JSON.stringify({title: title, url: location.href, blocks: result.blocks, text_length: result.total, wall: wall});
})()
"""
