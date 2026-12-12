// Images de la page Steam, style Office OS : rend les planches de art/steam/boards/ (validees sur
// le canvas) dans art/steam/. Capsules, bibliotheque et icones n'ont que le nom du jeu : une seule
// version. Les bannieres sortent dans les 10 langues, banner_<nom>[.<langue>].png (transparent) et
// .gif (anime : les lettres sautent en vague, l'icone se dandine). Anglais sans suffixe.
// Besoin de Node 22+, Microsoft Edge (ou BROWSER=chemin d'un Chrome) et ffmpeg.
// Depuis la racine du depot : node tools/capsule/render.mjs [filtre sur le nom de sortie] [--no-gif]
import { spawn, execFileSync } from 'node:child_process';
import { existsSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join, resolve } from 'node:path';
import { pathToFileURL } from 'node:url';

const ROOT = resolve(import.meta.dirname, '../..');
const OUT = join(ROOT, 'art/steam');
const BROWSER = process.env.BROWSER || 'C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe';
const args = process.argv.slice(2);
const FILTER = new RegExp(args.find(a => !a.startsWith('--')) || '');
const GIFS = !args.includes('--no-gif');

// planche -> [sortie, largeur, hauteur]
const ART = {
  'Store-Main': ['capsule_main.png', 1232, 706], 'Store-Header': ['capsule_header.png', 920, 430],
  'Store-Small': ['capsule_small.png', 462, 174], 'Store-Vertical': ['capsule_vertical.png', 748, 896],
  'Store-Library': ['library_capsule.png', 600, 900], 'Store-Hero': ['library_hero.png', 3840, 1240],
  'Store-Logo': ['library_logo.png', 1280, 313], 'Store-Background': ['page_background.png', 1438, 810],
  'Store-AppIcon': ['app_icon.jpg', 184, 184], 'Store-Shortcut': ['shortcut_icon.png', 512, 512],
};
// planche -> [sortie, hauteur, bord droit que le titre ne doit pas depasser (debut du dessin)]
const BANNERS = {
  'Banner-Intro': ['banner_intro', 312, 610], 'Banner-Suspect': ['banner_suspect', 264, 590],
  'Banner-Sabotage': ['banner_sabotage', 264, 696], 'Banner-WingIt': ['banner_wing_it', 264, 716],
  'Banner-SpinIt': ['banner_spin_it', 264, 592], 'Banner-Present': ['banner_present', 264, 572],
  'Banner-Vote': ['banner_vote', 264, 566], 'Banner-LevelUp': ['banner_level_up', 264, 606],
  'Banner-Twitch': ['banner_twitch', 264, 545],
};
const COLS = ['Banner-Intro', 'Banner-Suspect', 'Banner-Sabotage', 'Banner-WingIt', 'Banner-SpinIt', 'Banner-Present',
  'Banner-Vote', 'Banner-LevelUp', 'word'];
// "word" : le mot ecrit au feutre sur la banniere Present. Anglais : les planches telles quelles.
const TEXT = Object.fromEntries(`
fr|Le jeu d'impro/et de déduction sociale|Suspect|Sabotage|Improvise|La roue|Sur scène|Vote|Monte de niveau|exposé
de|Das Impro-Spiel/mit Social Deduction|Verdacht|Sabotage|Improvisieren|Glücksrad|Auf die Bühne|Abstimmung|Aufsteigen|Vortrag
es|El juego de impro/y deducción social|Sospecha|Sabotaje|Improvisa|La ruleta|Al escenario|Votación|Sube de nivel|charla
pt_BR|O jogo de improviso/e dedução social|Suspeita|Sabotagem|Improvise|A roleta|No palco|Votação|Suba de nível|apresente
pl|Gra improwizacji/i dedukcji społecznej|Podejrzenia|Sabotaż|Improwizuj|Koło|Na scenę|Głosowanie|Awans|wystąp
ru|Импровизация/и социальная дедукция|Подозрения|Саботаж|Импровизируй|Колесо|На сцену|Голосование|Новый уровень|доклад
zh_CN|即兴表演/社交推理游戏|怀疑|破坏|即兴发挥|转盘|登台|投票|升级|演讲
ja|即興 × 正体隠匿/推理ゲーム|疑惑|妨害|アドリブ|ルーレット|ステージへ|投票|レベルアップ|発表
ko|즉흥 연기/소셜 추리 게임|의심|방해|애드리브|룰렛|무대로|투표|레벨 업|발표
`.trim().split('\n').map(l => l.split('|')).map(([lang, ...t]) => [lang, Object.fromEntries(t.map((v, i) => [COLS[i], v]))]));
const CJK = { zh_CN: 'SC', ja: 'JP', ko: 'KR' };
// Mots hors de Patrick Hand (police du jeu, alphabet latin), traces au feutre dans la boite 240 x 88
// du mot anglais : [decalage x, traits].
const DRAWN = {
  ru: [[6, 'M2 70L4 58L30 58L32 69M8 57C14 48 15 34 16 22L27 21L27 57'], [48, 'M24 25C10 14 0 32 3 46C6 64 28 62 29 42C30 32 26 24 18 23'],
    [88, 'M4 20L3 61M25 21C18 32 12 37 4 42C13 45 20 53 27 61'], [122, 'M1 60C9 58 10 40 12 22L26 21L27 60'],
    [158, 'M27 26C14 14 1 28 3 45C5 63 24 62 27 40M27 22C26 38 26 52 31 60'], [198, 'M2 70L4 58L30 58L32 69M8 57C14 48 15 34 16 22L27 21L27 57']],
  ja: [[34, 'M10 12L30 11C26 24 17 33 4 41M12 21L19 28M42 7C45 20 56 33 72 41M56 10L47 19M66 19L56 28M20 43L56 42M12 56L64 55M31 43C31 58 25 68 10 76M46 43L46 66C46 75 52 75 68 74L70 65'],
    [120, 'M16 12L62 11M20 24L58 23M8 37L70 35M39 3L39 36M37 37C28 49 18 57 5 63M26 50L27 75L42 67M66 43L54 52M40 44C47 58 56 68 73 75']],
  ko: [[38, 'M8 6L8 36L34 35L34 6M8 21L34 20M54 3L54 40M54 21L68 20M12 47L54 46L54 57L13 58L13 70L58 69'],
    [120, 'M12 10L64 9M28 11L29 33M48 11L47 33M8 35L68 33M29 45L29 64M48 44L48 64M4 66L73 64']],
  zh_CN: [[34, 'M8 10L16 17M4 28L12 34M4 64C10 56 14 48 17 40M46 3L49 10M26 22L27 14L70 13L67 22M32 27L64 26M33 60L33 35L64 34L63 59M34 47L63 46M34 59L63 58M48 27L48 59M41 64L29 75M55 64L68 74'],
    [120, 'M9 9L16 17M4 31L16 30L15 66L26 57M31 24L70 22M27 45L73 43M43 8C43 40 42 58 31 74M58 7L58 76']],
};

// Animation, comme l'ancienne version : 36 images de 50 ms.
const FRAMES = 36;

// --- dans la page ---------------------------------------------------------------------------------
const titles = () => [...document.querySelectorAll('span')].filter(s => /font-size: (104|84|54)px/.test(s.getAttribute('style'))
  && !s.closest('[style*="rotate(-4deg)"]'));

function translate(texts, word, strokes, right, family) {
  const spans = titles();
  if (spans.length !== texts.length) throw new Error('titres : ' + spans.length);
  document.querySelector('[style*="rotate(-4deg)"]')?.remove();  // pastille IT_ : jeu de mots anglais
  spans.forEach((span, i) => {
    span.textContent = texts[i];
    span.style.fontFamily = family;
    if (family !== 'Inter') span.style.letterSpacing = '0';
    // le texte, pas le span : sur l'ouverture, les deux lignes ont la largeur de la plus longue
    const text = document.createRange();
    text.selectNodeContents(span);
    let size = parseFloat(span.style.fontSize);
    while (text.getBoundingClientRect().right > right) span.style.fontSize = --size + 'px';
  });
  const svg = document.querySelector('[aria-label^="present,"]');
  if (!svg) return;
  const ink = '#1A4DE6', rule = [...svg.querySelectorAll('path')].filter(p => p.getAttribute('stroke') === '#E61F1A')[0];
  const draw = (color, width) => strokes
    ? strokes.map(([x, d]) => `<path transform="translate(${x} ${strokes.length > 2 ? 0 : -9})" d="${d}" stroke="${color}" stroke-width="${width}"/>`).join('')
    : `<text x="120" y="60" text-anchor="middle" font-family="Patrick Hand" fill="${color}" stroke="${color}" stroke-width="${width - 6}">${word}</text>`;
  const thick = strokes ? (strokes.length > 2 ? 9 : 6.5) : 9;
  svg.innerHTML = draw('#fff', thick + 4) + rule.outerHTML.replace('#E61F1A', '#fff').replace('"9"', '"13"') + draw(ink, thick) + rule.outerHTML;
  for (const text of svg.querySelectorAll('text')) {
    let size = 92;
    do text.setAttribute('font-size', --size); while (text.getBBox().width > 226);
  }
}

// Une lettre = un span pose a sa place exacte (le crenage du titre fixe est garde).
function split() {
  const letters = [];
  for (const span of titles()) {
    const node = span.firstChild, box = span.getBoundingClientRect(), text = node.data, range = document.createRange();
    const at = [...text].map((c, i) => { range.setStart(node, i); range.setEnd(node, i + 1); return range.getBoundingClientRect().left - box.left; });
    Object.assign(span.style, { display: 'inline-block', position: 'relative', width: box.width + 'px', height: box.height + 'px' });
    span.textContent = '';
    [...text].forEach((c, i) => {
      const s = document.createElement('span');
      s.textContent = c;
      Object.assign(s.style, { position: 'absolute', left: at[i] + 'px', top: 0, whiteSpace: 'pre' });
      span.append(s);
      if (c.trim()) letters.push([s, parseFloat(span.style.fontSize)]);
    });
  }
  const icon = document.querySelector('span[style*="width: 104px"]'), chip = document.querySelector('[style*="rotate(-4deg)"]');
  window.pose = t => {
    letters.forEach(([s, size], i) => {
      const p = (t - 0.55 * i / letters.length + 1) % 1;
      s.style.transform = p < 0.22 ? `translateY(${-0.15 * size * Math.sin(Math.PI * p / 0.22)}px)` : '';
    });
    if (icon) icon.style.transform = `rotate(${9 * Math.sin(2 * Math.PI * t + 0.6)}deg)`;
    if (chip) chip.style.transform = `rotate(${-4 + 4 * Math.sin(2 * Math.PI * t + 1.5)}deg)`;
  };
}

// --- navigateur -----------------------------------------------------------------------------------
const profile = mkdtempSync(join(tmpdir(), 'steam-render-'));
spawn(BROWSER, ['--headless=new', '--remote-debugging-port=0', `--user-data-dir=${profile}`, '--no-first-run',
  '--hide-scrollbars', '--force-device-scale-factor=1', '--allow-file-access-from-files', 'about:blank'], { stdio: 'ignore' });
// Edge se relance dans un autre processus : le port se lit dans le profil, la fermeture passe par CDP.
const pause = ms => new Promise(ok => setTimeout(ok, ms));
const portFile = join(profile, 'DevToolsActivePort');
for (let i = 0; !existsSync(portFile); i++) {
  if (i > 200) throw new Error('le navigateur ne demarre pas : ' + BROWSER);
  await pause(100);
}
await pause(200);
const port = readFileSync(portFile, 'utf8').split('\n')[0];
const target = (await (await fetch(`http://127.0.0.1:${port}/json`)).json()).find(t => t.type === 'page');
const ws = new WebSocket(target.webSocketDebuggerUrl);
await new Promise(ok => { ws.onopen = ok; });
let id = 0;
const waiting = new Map();
let loaded = () => {};
ws.onmessage = ({ data }) => {
  const m = JSON.parse(data);
  if (m.method === 'Page.loadEventFired') loaded();
  waiting.get(m.id)?.(m);
  waiting.delete(m.id);
};
const send = (method, params = {}) => new Promise((ok, no) => {
  waiting.set(++id, m => (m.error ? no(new Error(method + ' : ' + m.error.message)) : ok(m.result)));
  ws.send(JSON.stringify({ id, method, params }));
});
const run = async js => {
  const r = await send('Runtime.evaluate', { expression: js, awaitPromise: true, returnByValue: true });
  if (r.exceptionDetails) throw new Error(r.exceptionDetails.exception?.description || r.exceptionDetails.text);
  return r.result.value;
};
const shot = async (format = 'png') => Buffer.from((await send('Page.captureScreenshot',
  format === 'png' ? { format } : { format, quality: 95 })).data, 'base64');

const font = (name, file) => `@font-face{font-family:'${name}';src:url('${pathToFileURL(join(ROOT, 'assets/fonts', file))}');font-weight:100 900}`;
const CSS = font('Inter', 'Inter-Variable.ttf') + font('Patrick Hand', 'PatrickHand-Regular.ttf')
  + Object.values(CJK).map(c => font('Noto ' + c, `NotoSans${c}-Variable.ttf`)).join('')
  + 'html{font-optical-sizing:none}';

async function open(board, w, h) {
  await send('Emulation.setDeviceMetricsOverride', { width: w, height: h, deviceScaleFactor: 1, mobile: false });
  const load = new Promise(ok => { loaded = ok; });
  await send('Page.navigate', { url: pathToFileURL(join(OUT, 'boards', board + '.html')).href });
  await load;
  await run(`(async () => {
    const style = document.createElement('style'); style.textContent = ${JSON.stringify(CSS)}; document.head.append(style);
    await Promise.all([...document.fonts].map(f => f.load()));
    await Promise.all([...document.images].map(i => i.decode()));
    globalThis.root = [...document.body.children].find(e => e.tagName === 'DIV');
  })()`);
}

const save = (name, data) => { writeFileSync(join(OUT, name), data); console.log(name, Math.round(data.length / 1024) + ' Ko'); };

async function gif(name) {
  await run(`(${split})()`);
  const frames = [];
  for (let f = 0; f < FRAMES; f++) {
    await run(`pose(${f / FRAMES})`);
    frames.push(await shot());
  }
  // 924 px de large ; trame ordonnee : les zones fixes ne scintillent pas d'une image a l'autre
  const out = join(OUT, name);
  execFileSync('ffmpeg', ['-y', '-v', 'error', '-f', 'image2pipe', '-framerate', '20', '-c:v', 'png', '-i', '-', '-vf',
    'scale=924:-1:flags=lanczos,split[a][b];[a]palettegen=stats_mode=full[p];[b][p]paletteuse=dither=bayer:bayer_scale=4:diff_mode=rectangle',
    '-loop', '0', out], { input: Buffer.concat(frames), maxBuffer: 1 << 28 });
  console.log(name);
}

try {
  await send('Page.enable');
  await send('Emulation.setDefaultBackgroundColorOverride', { color: { r: 0, g: 0, b: 0, a: 0 } });
  for (const [board, [name, w, h]] of Object.entries(ART)) {
    if (!FILTER.test(name)) continue;
    await open(board, w, h);
    if (/Logo|Shortcut/.test(board)) await run('root.style.background = "none"');
    save(name, await shot(name.endsWith('jpg') ? 'jpeg' : 'png'));
  }
  for (const lang of ['en', ...Object.keys(TEXT)]) {
    for (const [board, [base, h, right]] of Object.entries(BANNERS)) {
      const name = base + (lang === 'en' ? '' : '.' + lang);
      if (!FILTER.test(name)) continue;
      await open(board, 1232, h);
      await run(`globalThis.titles = ${titles}`);
      if (lang !== 'en' && TEXT[lang][board])
        await run(`(${translate})(${JSON.stringify(TEXT[lang][board].split('/'))}, ${JSON.stringify(TEXT[lang].word)}, ${JSON.stringify(DRAWN[lang] || null)}, ${right}, ${JSON.stringify(CJK[lang] ? 'Noto ' + CJK[lang] : 'Inter')})`);
      await run('root.style.background = "none"');
      save(name + '.png', await shot());
      if (!GIFS) continue;
      await run('root.style.background = "#1B2838"');  // le GIF n'a pas de demi-transparence : fond de la page Steam
      await gif(name + '.gif');
    }
  }
} finally {
  await send('Browser.close');
  await pause(500);
  rmSync(profile, { recursive: true, force: true, maxRetries: 10, retryDelay: 200 });
}
