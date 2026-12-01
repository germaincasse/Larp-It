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
## listes, citations, tableaux simples et grandes images, dans l'ordre de la page. Les liens
## et le gras sont rendus en BBCode. Pieds de page, bandeaux de cookies et encarts sont ecartes.
##
## Le texte est pris la ou il se trouve : dans les balises p, li, blockquote, mais aussi
## directement dans les div, cellules de tableau et sections (vieux sites sans paragraphes,
## sites dont tout le texte est dans des span). Un bloc designe comme "encart" par son nom
## de classe (newsletter, comment, share...) n'est ecarte que s'il est petit : s'il porte
## l'essentiel du texte de la page, c'est l'article lui-meme.
##
## Images : la vraie source est cherchee dans srcset et les attributs des images chargees
## en differe (data-src...), en evitant les formats que le jeu ne sait pas lire (AVIF, GIF,
## SVG). Icones, logos, pubs et pixels de suivi sont ecartes. La legende vient de la figure.
##
## Renvoie { "title", "headline", "url", "blocks": [...], "nav": [{ "text", "url" }],
## "text_length": int, "wall": String }. Blocs au format de HtmlReader, plus :
##   { "type": "li", "depth": 0..3, "marker": "3." }       element de liste (numerote ou non)
##   { "type": "quote", "text" }                           citation
##   { "type": "table", "rows": [[bbcode, ...], ...] }      tableau simple (fiche, donnees)
##   { "type": "img", "src", "alt", "caption", "w", "h" }  w et h : taille connue, ou 0
## `headline` : le titre principal (h1) de la page, retire des blocs. `nav` : le menu
## principal du site (liens de premier niveau du meme site).
## `wall` signale une page qui n'est pas le contenu demande :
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
    + '[class*=sidebar i],[class*=related i],[class*=breadcrumb i],[class*=advert i],[class*=promo i],'
    + '[class*=reflist i],[class*=references i],[class*=navbox i],'
    + '[class*=twitter-tweet i],[class*=instagram-media i],[class*=tiktok-embed i]';
  const NEVER = 'script,style,noscript,iframe,svg,button,select';
  const INLINE = new Set(['A', 'B', 'STRONG', 'I', 'EM', 'SPAN', 'FONT', 'U', 'SMALL', 'MARK', 'SUB', 'CODE',
    'ABBR', 'CITE', 'Q', 'TIME', 'BIG', 'S', 'LABEL', 'INS', 'DEL', 'KBD', 'VAR', 'SAMP', 'TT']);
  const BOXES = new Set(['DIV', 'TD', 'TH', 'SECTION', 'ARTICLE', 'MAIN', 'DD', 'DT', 'CENTER', 'FIGCAPTION', 'PRE', 'BODY']);
  const MAX_IMAGES = 12;
  const MAX_BLOCKS = 160;
  // Formats que le jeu ne decode pas, et adresses d'icones, de pubs ou de pixels de suivi.
  const BAD_FORMAT = /\\.(svg|gif|avif|jxl|ico|bmp)(\\?|#|$)|[?&](fm|format|f|output)=(avif|jxl|gif|svg)|\\/f_avif|\\/format:avif/i;
  const ICON_URL = /(^|[\\/_.=-])(logos?|icons?|avatars?|sprites?|badges?|emojis?|spacer|blank|placeholder|pixel|favicon|gravatar|transparent|loader|loading|buttons?|btn|cta)([\\/_.?=-]|\\d|$)/i;
  const AD_URL = /doubleclick|googlesyndication|googleadservices|adservice|amazon-adsystem|adnxs|taboola|outbrain|criteo|scorecardresearch|facebook\\.com\\/tr|quantserve|moatads|\\/ads?\\//i;
  const ICON_ATTR = /logo|icon|avatar|sprite|badge|emoji|author|byline|profile-pic|gravatar/i;
  const here = location.hostname.replace(/^www\\./, '');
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
  const abs = u => { try { return new URL(u, location.href).href; } catch (e) { return ''; } };
  const cleanLine = t => (t || '').replace(/\\s+/g, ' ').trim();
  // "Histoire[modifier]", "History edit" : le lien d'edition des wikis n'a rien a faire dans un titre.
  const cleanHeading = t => cleanLine(t).replace(/\\s*\\[\\s*(edit|modifier|bearbeiten|editar|modifica|edytuj)[^\\]]*\\]\\s*$/i, '').replace(/[\\u00b6#]\\s*$/, '').trim();

  // Plus grande variante d'un srcset qui reste raisonnable (environ 1000 pixels de large).
  const bestOfSrcset = set => {
    const options = [];
    for (const part of (set || '').split(/,\\s+(?=\\S)/)) {
      const bits = part.trim().split(/\\s+/);
      const url = bits[0] || '';
      if (!url || /^data:/.test(url)) continue;
      const d = bits[1] || '';
      const w = /w$/.test(d) ? parseInt(d) : (/x$/.test(d) ? parseFloat(d) * 600 : 600);
      const full = abs(url);
      if (full && !BAD_FORMAT.test(full)) options.push({url: full, w: w || 600});
    }
    if (!options.length) return '';
    options.sort((a, b) => a.w - b.w);
    const fitting = options.find(o => o.w >= 900);
    return (fitting || options[options.length - 1]).url;
  };
  // Vraie adresse d'une image : celle affichee, sinon srcset, sinon les attributs du chargement differe.
  const imageSource = img => {
    const options = [];
    const shown = img.currentSrc || '';
    if (shown && !/^data:/.test(shown)) options.push(shown);
    for (const name of ['data-srcset', 'data-lazy-srcset', 'srcset']) options.push(bestOfSrcset(img.getAttribute(name)));
    const picture = img.parentElement && img.parentElement.tagName === 'PICTURE' ? img.parentElement : null;
    if (picture) {
      for (const source of picture.querySelectorAll('source')) {
        if (!/avif|jxl|svg|gif/i.test(source.type || '')) options.push(bestOfSrcset(source.getAttribute('srcset') || source.getAttribute('data-srcset')));
      }
    }
    for (const name of ['data-src', 'data-lazy-src', 'data-original', 'data-url', 'data-image', 'data-full-src', 'data-hi-res-src', 'src']) {
      const value = img.getAttribute(name);
      if (value && !/^data:/.test(value)) options.push(abs(value));
    }
    for (const url of options) {
      if (url && /^https?:/.test(url) && !BAD_FORMAT.test(url)) return url;
    }
    // Rien dans un format lisible : l'adresse AVIF ou GIF quand meme, le jeu la fera convertir.
    for (const url of options) {
      if (url && /^https?:/.test(url) && !/\\.(svg|ico)(\\?|#|$)/i.test(url)) return url;
    }
    return '';
  };
  // Image affichee dans un format que le jeu ne lit pas (AVIF, GIF) : le navigateur la
  // redessine en JPEG. Seulement si elle est deja chargee et du meme site (sinon le
  // navigateur interdit de la relire). Renvoie une adresse "data:" ou "".
  let converted = 0;
  const toJpeg = img => {
    const shown = img.currentSrc || '';
    if (converted >= 8 || !img.complete || img.naturalWidth < 200 || img.naturalHeight < 110 || !/^https?:/.test(shown) || /\\.svg(\\?|#|$)/i.test(shown)) return '';
    try {
      const scale = Math.min(1, 1000 / img.naturalWidth);
      const canvas = document.createElement('canvas');
      canvas.width = Math.round(img.naturalWidth * scale);
      canvas.height = Math.round(img.naturalHeight * scale);
      const pen = canvas.getContext('2d');
      pen.fillStyle = '#ffffff';
      pen.fillRect(0, 0, canvas.width, canvas.height);
      pen.drawImage(img, 0, 0, canvas.width, canvas.height);
      const data = canvas.toDataURL('image/jpeg', 0.85);
      if (data.length > 600000) return '';
      converted++;
      return data;
    } catch (e) { return ''; }
  };
  // Taille de l'image : la vraie si elle est chargee, sinon celle annoncee par la page.
  const sizeOf = img => {
    const rect = img.getBoundingClientRect();
    const placeholder = !img.currentSrc || /^data:/.test(img.currentSrc) || img.naturalWidth <= 2;
    let w = placeholder ? 0 : img.naturalWidth, h = placeholder ? 0 : img.naturalHeight;
    if (!w || !h) {
      w = parseInt(img.getAttribute('width')) || parseInt(img.getAttribute('data-width')) || Math.round(rect.width);
      h = parseInt(img.getAttribute('height')) || parseInt(img.getAttribute('data-height')) || Math.round(rect.height);
    }
    return {w: w || 0, h: h || 0, shownW: rect.width, shownH: rect.height};
  };
  // Meme image en plusieurs tailles (diaporama puis grand format, variantes "-300x200") : une seule fois.
  const imageKey = url => {
    let path = url;
    try { path = new URL(url).pathname; } catch (e) {}
    return path.replace(/\\/(rt|rs|w|h|q|sm|scp|ar|g|c|f|fit|resize|crop|width|height|quality)[:_=][^\\/]*/gi, '')
      .replace(/[-_]\\d{2,4}x\\d{2,4}(?=\\.\\w+$)/, '').replace(/\\.(webp|jpe?g|png)$/i, '').toLowerCase();
  };
  // Logo, photo d'auteur : l'image est dans une petite boite nommee ainsi. Seulement les
  // boites proches : WordPress met "wp-custom-logo" sur le body de toute la page.
  const inIconBox = img => {
    let box = img.parentElement;
    for (let i = 0; i < 3 && box && box !== document.body; i++, box = box.parentElement) {
      const name = (typeof box.className === 'string' ? box.className : '') + ' ' + (box.id || '');
      if (/author|avatar|logo|byline/i.test(name) || (box.tagName === 'A' && /\\/author/i.test(box.getAttribute('href') || ''))) return true;
    }
    return false;
  };
  // Vignette d'une carte "a lire aussi" : l'image est dans un lien vers une autre page, avec un titre.
  const isCard = img => {
    const link = img.closest('a[href]');
    if (!link || /\\.(jpe?g|png|webp)(\\?|$)|\\/(file|image|fichier|datei|archivo|media):/i.test(link.href)) return false;
    return cleanLine(link.innerText).length > 0 || !!link.closest('article article, li');
  };
  // Legende : cherchee dans les quelques boites qui entourent l'image (figure, vignette de
  // wiki, bloc WordPress), sans remonter jusqu'a un bloc qui contient d'autres images.
  const CAPTION = 'figcaption, .thumbcaption, .wp-caption-text, .wp-element-caption, .lightbox-caption, .image-caption, .caption';
  const captionOf = (img, consume) => {
    let box = img.parentElement;
    for (let i = 0; i < 4 && box && box !== document.body; i++, box = box.parentElement) {
      const caption = box.querySelector(CAPTION);
      if (caption && !caption.contains(img) && cleanLine(caption.innerText)) {
        if (!box.matches('figure') && box.querySelectorAll('img').length > 1) return '';
        consume(caption);
        return cleanLine(caption.innerText).slice(0, 220);
      }
      if (box.matches('figure, p, li, section, article, main')) break;
    }
    return '';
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
        if (child.classList && child.classList.contains('mw-editsection')) continue;
        if (!deep && (!INLINE.has(tag) || child.querySelector('p, div, li, h1, h2, h3, h4, table, ul, ol'))) { out += '\\u0001'; continue; }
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
    let images = 0, total = 0, headline = '';
    // Tableau ou fiche deja lu en entier : ses descendants sont sautes.
    let fence = null;

    const addImage = (img, force) => {
      if (images >= MAX_IMAGES) return false;
      let src = imageSource(img);
      const key = imageKey(src);
      if (!src || seenImages.has(key) || AD_URL.test(src) || ICON_URL.test(src.split('?')[0])) return false;
      const attrs = (img.className && img.className.baseVal === undefined ? img.className : '') + ' ' + (img.id || '') + ' ' + (img.alt || '');
      if (ICON_ATTR.test(attrs) || inIconBox(img)) return false;
      // Image cassee (adresse morte) : le navigateur n'a rien pu afficher.
      if (img.complete && !img.naturalWidth && img.currentSrc === src) return false;
      const size = sizeOf(img);
      // Pas affichee du tout (taille nulle) alors qu'elle n'attend pas un chargement differe.
      const lazy = !img.complete || /^data:/.test(img.currentSrc || '') || img.getAttribute('loading') === 'lazy'
        || img.hasAttribute('data-src') || img.hasAttribute('data-lazy-src') || img.hasAttribute('data-srcset');
      if (!size.shownW && !size.shownH && !lazy) return false;
      // Taille connue : assez grande et pas en forme de bandeau. Inconnue (image chargee en
      // differe pas encore affichee) : le jeu verifiera une fois l'image telechargee.
      if (size.w && size.h && (size.w < 200 || size.h < 110 || size.w > size.h * 4.5 || size.h > size.w * 3.5)) return false;
      if (size.shownW && size.shownW < 140 && size.shownH && size.shownH < 140) return false;
      if (!force && (skipped(img) || !visible(img) || isCard(img))) return false;
      // Galerie ou diaporama : trois images d'affilee suffisent, le texte doit suivre.
      let inRow = 0;
      for (let i = blocks.length - 1; i >= 0 && blocks[i].type === 'img'; i--) inRow++;
      if (inRow >= 3) return false;
      if (BAD_FORMAT.test(src)) src = toJpeg(img) || src;
      seenImages.add(key);
      images++;
      blocks.push({type: 'img', src: src, alt: cleanLine(img.alt).slice(0, 160), caption: captionOf(img, consume), w: size.w, h: size.h});
      return true;
    };

    // Tableau de donnees ou fiche (infobox) : quelques colonnes de texte court. Les tableaux
    // de mise en page des vieux sites (cellules pleines de texte, tableaux imbriques) n'en sont pas.
    const addTable = table => {
      if (table.querySelector('table') || table.getAttribute('role') === 'presentation') return false;
      const rows = [...table.rows].filter(r => r.closest('table') === table);
      if (rows.length < 2 || rows.length > 60) return false;
      let width = 0, chars = 0;
      for (const r of rows) {
        width = Math.max(width, r.cells.length);
        for (const c of r.cells) { const n = cleanLine(c.innerText).length; chars += n; if (n > 320) return false; }
      }
      if (width < 2 || width > 6 || chars > 5000 || chars < 20) return false;
      for (const img of table.querySelectorAll('img')) { if (addImage(img, false)) break; }
      const out = [];
      for (const r of rows.slice(0, 30)) {
        const cells = [];
        for (const c of r.cells) cells.push(gather(c, true).replace(/\\s+/g, ' ').trim());
        if (cells.some(c => plainOf(c).length > 0)) out.push(cells);
      }
      consume(table);
      if (out.length < 1) return true;
      let length = 0;
      for (const row of out) for (const c of row) length += plainOf(c).length;
      blocks.push({type: 'table', rows: out, length: length});
      total += length;
      return true;
    };
    // Fiche des wikis Fandom : rangees "libelle / valeur" en div dans un aside.
    const addPortableInfobox = box => {
      for (const img of box.querySelectorAll('.pi-image img, figure img')) { if (addImage(img, true)) break; }
      const out = [];
      for (const item of box.querySelectorAll('.pi-data')) {
        const label = item.querySelector('.pi-data-label');
        const value = item.querySelector('.pi-data-value');
        if (!label || !value) continue;
        out.push([esc(cleanLine(label.innerText)), gather(value, true).replace(/\\s+/g, ' ').trim()]);
        if (out.length >= 25) break;
      }
      consume(box);
      if (out.length < 2) return;
      let length = 0;
      for (const row of out) for (const c of row) length += plainOf(c).length;
      blocks.push({type: 'table', rows: out, length: length});
      total += length;
    };

    for (const el of root.querySelectorAll('*')) {
      if (blocks.length >= MAX_BLOCKS) break;
      if (fence && fence.contains(el)) continue;
      fence = null;
      const tag = el.tagName;
      if (tag === 'IMG') {
        addImage(el, false);
        continue;
      }
      if (tag === 'ASIDE' && el.classList.contains('portable-infobox')) {
        if (visible(el)) addPortableInfobox(el);
        fence = el;
        continue;
      }
      if (tag === 'TABLE') {
        if (!skipped(el) && visible(el) && addTable(el)) fence = el;
        continue;
      }
      const isHeading = /^H[1-6]$/.test(tag);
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
        const plain = cleanHeading(el.innerText);
        consume(el);
        // Le premier grand titre est le titre de la page : il passe en tete, pas dans les blocs.
        if (tag === 'H1' && !headline && plain) { headline = plain.slice(0, 200); continue; }
        // Un autre grand titre apres un vrai texte : c'est l'article suivant (defilement
        // infini des sites d'actualite et des encyclopedies). On s'arrete la.
        if (tag === 'H1' && headline && total > 800) break;
        if (plain && plain.length <= 160 && !el.closest('a[href]')) blocks.push({type: 'h', level: +tag[1], text: esc(plain), length: plain.length});
        continue;
      }
      const quoted = tag === 'BLOCKQUOTE' || !!(el.parentElement && el.parentElement.closest('blockquote'));
      if (isLeaf) {
        if (tag === 'BLOCKQUOTE' && el.querySelector('li, p')) continue;
        let text = '';
        if (tag === 'LI') {
          // Element de liste qui contient une sous-liste : seulement son texte a lui.
          const nested = el.querySelector('li, p, div, ul, ol, table');
          text = nested ? (gather(el, false).split('\\u0001').map(s => s.trim()).find(s => s.length > 0) || '') : gather(el, true);
        } else text = gather(el, true);
        text = text.trim();
        const length = plainOf(text).length;
        if (!length) continue;
        const ratio = linkedOf(text) / length;
        if (tag === 'LI') {
          // Note de bas de page ("[3] Keel, 1975", "^ ...") : rien a lire pour un expose.
          if (/^(\\[\\d+\\]|\\^|\\u2191)/.test(plainOf(text))) continue;
          if (length >= 12 && ratio < 0.7) {
            let depth = 0;
            for (let up = el.parentElement; up && up !== root; up = up.parentElement) {
              if (up.tagName === 'UL' || up.tagName === 'OL') depth++;
            }
            const list = el.parentElement;
            let marker = '';
            if (list && list.tagName === 'OL' && !/none/.test(getComputedStyle(list).listStyleType)) {
              let n = parseInt(list.getAttribute('start')) || 1;
              for (let s = el.previousElementSibling; s; s = s.previousElementSibling) if (s.tagName === 'LI') n++;
              marker = n + '.';
            }
            blocks.push({type: 'li', text: text, length: length, depth: Math.min(Math.max(depth - 1, 0), 3), marker: marker});
            total += length;
          }
        } else if (quoted && length >= 20 && ratio < 0.6) {
          blocks.push({type: 'quote', text: text, length: length});
          total += length;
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
    return {blocks: blocks, total: total, headline: headline};
  };

  // Menu principal du site : les liens visibles de premier niveau de son en-tete.
  const readMenu = () => {
    const seenMenus = new Set();
    const candidates = document.querySelectorAll('header nav, nav[aria-label*=main i], nav[class*=main i], nav[id*=main i], '
      + '[role=navigation], #site-navigation, .main-navigation, nav, header');
    for (const menu of candidates) {
      if (seenMenus.has(menu)) continue;
      seenMenus.add(menu);
      const label = (typeof menu.className === 'string' ? menu.className : '') + ' ' + (menu.id || '') + ' ' + (menu.getAttribute('aria-label') || '');
      if (menu.closest('footer, [role=contentinfo], main, article') || /breadcrumb|pagination|pager|footer|social|share|lang|toc|table-of-contents|skip/i.test(label)) continue;
      const out = [];
      const texts = new Set();
      for (const a of menu.querySelectorAll('a[href]')) {
        if (out.length >= 8) break;
        const text = cleanLine(a.innerText || '');
        if (text.length < 2 || text.length > 26 || !/^https?:/.test(a.href)) continue;
        if (a.href.split('#')[0] === location.href.split('#')[0]) continue;
        let host = '';
        try { host = new URL(a.href).hostname.replace(/^www\\./, ''); } catch (e) { continue; }
        if (host !== here && !host.endsWith('.' + here)) continue;
        if (/sign ?in|log ?in|sign ?up|register|subscribe|account|cart|basket|donate|newsletter|skip to|search|menu|privacy|cookie|shop|store|careers|jobs/i.test(text)) continue;
        if (!a.getClientRects().length || texts.has(text.toLowerCase())) continue;
        texts.add(text.toLowerCase());
        out.push({text: text, url: a.href});
      }
      if (out.length >= 3) return out;
    }
    return [];
  };

  // Zone principale : le plus gros bloc "article" ou "main", sinon toute la page.
  let root = null, best = 0;
  for (const cand of document.querySelectorAll('article, main, [role=main], #content, #main, .post, .article, .entry-content, .mw-parser-output')) {
    const len = (cand.innerText || '').length;
    if (len > best) { best = len; root = cand; }
  }
  if (!root || best < 600) root = document.body;
  let result = root ? extract(root) : {blocks: [], total: 0, headline: ''};
  // La zone choisie ne donne presque rien : on relit toute la page.
  if (root && root !== document.body && result.total < 400) {
    const whole = extract(document.body);
    if (whole.total > result.total) result = whole;
  }
  // "A lire aussi", sources, commentaires : une fois l'article lu, la suite n'est que des
  // liens vers d'autres pages. On coupe au premier de ces titres passe la moitie du texte.
  const TAIL = /^(related|you (may|might) (also )?(like|enjoy)|more (from|stories|like this|to explore|on this)|recommended|read (more|next)|popular|trending|latest (news|stories|articles)|keep exploring|community contributors|comments?|leave a (reply|comment)|share this|about the author|references|sources|bibliography|external links|see also|further reading|footnotes)\\b/i;
  let before = 0;
  for (let i = 0; i < result.blocks.length; i++) {
    const block = result.blocks[i];
    if (block.type === 'h' && TAIL.test(plainOf(block.text)) && before >= result.total * 0.5) {
      result.blocks.length = i;
      result.total = before;
      break;
    }
    before += block.length || 0;
  }
  let headline = result.headline;
  if (!headline) {
    const h1 = document.querySelector('h1');
    if (h1 && visible(h1)) headline = cleanHeading(h1.innerText).slice(0, 200);
  }

  // Image d'en-tete annoncee par la page (partage sur les reseaux), si l'article n'en a pas en haut.
  const blocks = result.blocks;
  const firstImage = blocks.findIndex(b => b.type === 'img');
  if (firstImage < 0 || firstImage > 3) {
    const meta = document.querySelector('meta[property="og:image"], meta[name="og:image"], meta[name="twitter:image"], meta[property="twitter:image"]');
    const lead = meta ? abs(meta.getAttribute('content') || '') : '';
    if (/^https?:/.test(lead) && !BAD_FORMAT.test(lead) && !ICON_URL.test(lead.split('?')[0]) && !AD_URL.test(lead)
        && !/default|fallback|placeholder|share[-_]?image|site[-_]?image/i.test(lead) && !blocks.some(b => b.src === lead)) {
      blocks.unshift({type: 'img', src: lead, alt: '', caption: '', w: 0, h: 0, lead: true});
    }
  }

  const title = document.title || '';
  let wall = '';
  if (/^consent\\./.test(location.hostname) || /^(before you continue|avant d.acc.der|avant de continuer|bevor sie|antes de (continuar|ir)|prima di continuare)/i.test(title)) wall = 'consent';
  else if (/^(just a moment|un instant|einen moment|un momento|checking your browser)/i.test(title)) wall = 'challenge';
  else if (/^(access denied|attention required|403 forbidden|forbidden|are you a robot|robot check|pardon our interruption)/i.test(title)) wall = 'blocked';
  return JSON.stringify({title: title, headline: headline, url: location.href, blocks: blocks, nav: readMenu(),
    text_length: result.total, wall: wall});
})()
"""

## Telecharge une image PAR le navigateur cache et la renvoie en JPEG (base64, "" en cas
## d'echec), reduite a 1000 pixels de large. Sert quand le jeu ne peut pas la lire seul :
## format AVIF ou GIF, ou site qui refuse les requetes du jeu (protection anti-robot qui
## laisse passer un vrai navigateur). Ne marche que si le site autorise la lecture de ses
## images depuis une autre page (en-tete CORS), ce qui est le cas des grands hebergeurs
## d'images. "__URL__" est remplace par l'adresse, en JSON.
const FETCH_IMAGE := """
(async () => {
  const url = __URL__;
  const control = new AbortController();
  const timer = setTimeout(() => control.abort(), 8000);
  try {
    const reply = await fetch(url, {mode: 'cors', credentials: 'omit', referrerPolicy: 'no-referrer', signal: control.signal});
    if (!reply.ok) return '';
    const blob = await reply.blob();
    if (blob.size > 8000000 || (blob.type && !/^image\\//.test(blob.type))) return '';
    const bitmap = await createImageBitmap(blob);
    const scale = Math.min(1, 1000 / bitmap.width);
    const canvas = new OffscreenCanvas(Math.max(1, Math.round(bitmap.width * scale)), Math.max(1, Math.round(bitmap.height * scale)));
    const pen = canvas.getContext('2d');
    pen.fillStyle = '#ffffff';
    pen.fillRect(0, 0, canvas.width, canvas.height);
    pen.drawImage(bitmap, 0, 0, canvas.width, canvas.height);
    const jpeg = new Uint8Array(await (await canvas.convertToBlob({type: 'image/jpeg', quality: 0.85})).arrayBuffer());
    let text = '';
    for (let i = 0; i < jpeg.length; i += 32768) text += String.fromCharCode.apply(null, jpeg.subarray(i, i + 32768));
    return btoa(text);
  } catch (e) {
    return '';
  } finally {
    clearTimeout(timer);
  }
})()
"""
