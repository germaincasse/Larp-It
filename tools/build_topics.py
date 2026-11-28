"""Construit data/topics_<langue>.json a partir de data/topics_fr.json.

Pour chaque sujet francais, demande a Wikipedia le titre de l'article equivalent dans la
langue cible (liens interlangues). Les sujets sans article sont ecartes. Les noms des
themes sont traduits a la main dans THEME_NAMES.

Lancer depuis la racine du projet :  py -I tools/build_topics.py <langue>
(langue du jeu, ex. "en", "de", "zh_CN" ; sans argument : toutes celles de THEME_NAMES).
"""
import json
import os
import sys
import time
import urllib.parse
import urllib.request

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SOURCE = os.path.join(ROOT, "data", "topics_fr.json")
API = "https://%s.wikipedia.org/w/api.php"
USER_AGENT = "TopicsBuilder/1.0"
MIN_SUBJECTS = 8  # un theme avec moins de sujets que cela est ecarte

## Noms des themes, dans l'ordre de topics_fr.json : en, zh_CN, ru, es, pt_BR, de, ja, pl, ko.
LANGS = ["en", "zh_CN", "ru", "es", "pt_BR", "de", "ja", "pl", "ko"]
THEMES = {
    "Cryptides et monstres introuvables": ["Cryptids and monsters nobody can find", "找不到的神秘生物与怪兽", "Криптиды и монстры, которых никто не нашёл", "Críptidos y monstruos que nadie encuentra", "Criptídeos e monstros que ninguém encontra", "Kryptiden und Monster, die keiner findet", "誰も見つけられないUMAと怪物", "Kryptydy i potwory, których nikt nie znalazł", "아무도 못 찾은 미확인 생물과 괴물"],
    "Micronations": ["Micronations", "微型国家", "Микрогосударства", "Micronaciones", "Micronações", "Mikronationen", "ミクロネーション", "Mikronacje", "초소형국가"],
    "Sports franchement bizarres": ["Seriously weird sports", "真的很奇怪的运动", "Очень странные виды спорта", "Deportes rarísimos", "Esportes muito esquisitos", "Echt seltsame Sportarten", "本当に変なスポーツ", "Naprawdę dziwne sporty", "진짜 이상한 스포츠"],
    "Instruments de musique improbables": ["Unlikely musical instruments", "匪夷所思的乐器", "Невероятные музыкальные инструменты", "Instrumentos musicales improbables", "Instrumentos musicais improváveis", "Unwahrscheinliche Musikinstrumente", "ありえない楽器", "Nieprawdopodobne instrumenty muzyczne", "말도 안 되는 악기"],
    "Excentriques de l'Histoire": ["History's eccentrics", "历史上的怪人", "Чудаки в истории", "Excéntricos de la historia", "Excêntricos da história", "Exzentriker der Geschichte", "歴史上の変わり者", "Ekscentrycy w historii", "역사 속 괴짜들"],
    "Arnaques et canulars célèbres": ["Famous scams and hoaxes", "著名骗局与恶作剧", "Знаменитые аферы и мистификации", "Estafas y engaños famosos", "Golpes e farsas famosos", "Berühmte Betrügereien und Schwindel", "有名な詐欺とデマ", "Słynne oszustwa i mistyfikacje", "유명한 사기와 날조"],
    "Guerres absurdes (presque) sans morts": ["Absurd wars where (almost) nobody died", "（几乎）没有死人的荒唐战争", "Абсурдные войны (почти) без жертв", "Guerras absurdas (casi) sin muertos", "Guerras absurdas (quase) sem mortos", "Absurde Kriege (fast) ohne Tote", "（ほぼ）死者ゼロのばかげた戦争", "Absurdalne wojny (prawie) bez ofiar", "(거의) 아무도 안 죽은 황당한 전쟁"],
    "Animaux qui semblent inventés": ["Animals that look made up", "看起来像编出来的动物", "Животные, которые кажутся выдуманными", "Animales que parecen inventados", "Animais que parecem inventados", "Tiere, die erfunden wirken", "作り話みたいな動物", "Zwierzęta, które wyglądają na zmyślone", "지어낸 것 같은 동물"],
    "Inventions ratées": ["Failed inventions", "失败的发明", "Неудачные изобретения", "Inventos fallidos", "Invenções fracassadas", "Gescheiterte Erfindungen", "失敗した発明", "Nieudane wynalazki", "실패한 발명품"],
    "Fromages hors normes": ["Extreme cheeses", "非同寻常的奶酪", "Необычные сыры", "Quesos fuera de serie", "Queijos fora do comum", "Außergewöhnliche Käse", "規格外のチーズ", "Niezwykłe sery", "범상치 않은 치즈"],
    "Objets du quotidien, version histoire": ["Everyday objects and their history", "日常用品的历史", "Повседневные вещи и их история", "Objetos cotidianos y su historia", "Objetos do dia a dia e sua história", "Alltagsgegenstände und ihre Geschichte", "日用品の歴史", "Przedmioty codziennego użytku i ich historia", "일상 물건의 역사"],
    "Phénomènes météo rares": ["Rare weather phenomena", "罕见天气现象", "Редкие погодные явления", "Fenómenos meteorológicos raros", "Fenômenos meteorológicos raros", "Seltene Wetterphänomene", "珍しい気象現象", "Rzadkie zjawiska pogodowe", "희귀한 기상 현상"],
    "Lieux abandonnés": ["Abandoned places", "废弃之地", "Заброшенные места", "Lugares abandonados", "Lugares abandonados", "Verlassene Orte", "廃墟", "Opuszczone miejsca", "버려진 장소"],
    "Créatures du folklore japonais": ["Creatures of Japanese folklore", "日本民间传说中的生物", "Существа японского фольклора", "Criaturas del folclore japonés", "Criaturas do folclore japonês", "Wesen der japanischen Folklore", "日本の妖怪", "Stwory japońskiego folkloru", "일본 민담 속 요괴"],
    "Folklore slave": ["Slavic folklore", "斯拉夫民间传说", "Славянский фольклор", "Folclore eslavo", "Folclore eslavo", "Slawische Folklore", "スラヴの民間伝承", "Folklor słowiański", "슬라브 민담"],
    "Plantes qui vous veulent du mal": ["Plants that want to hurt you", "想要害你的植物", "Растения, которые хотят тебе навредить", "Plantas que quieren hacerte daño", "Plantas que querem te machucar", "Pflanzen, die dir schaden wollen", "あなたを傷つけたい植物", "Rośliny, które chcą ci zaszkodzić", "너를 해치고 싶은 식물"],
    "Métiers disparus": ["Lost professions", "消失的职业", "Исчезнувшие профессии", "Oficios desaparecidos", "Profissões extintas", "Ausgestorbene Berufe", "消えた職業", "Zaginione zawody", "사라진 직업"],
    "Jeux et jouets d'avant les écrans": ["Games and toys from before screens", "屏幕时代之前的游戏与玩具", "Игры и игрушки до эпохи экранов", "Juegos y juguetes de antes de las pantallas", "Jogos e brinquedos de antes das telas", "Spiele und Spielzeug aus der Zeit vor Bildschirmen", "画面以前の遊びとおもちゃ", "Gry i zabawki sprzed ery ekranów", "화면 이전 시대의 놀이와 장난감"],
    "Illusions d'optique et de perception": ["Optical and perceptual illusions", "视错觉与知觉错觉", "Оптические иллюзии и обманы восприятия", "Ilusiones ópticas y de percepción", "Ilusões de ótica e de percepção", "Optische und Wahrnehmungstäuschungen", "錯視と知覚の錯覚", "Złudzenia optyczne i percepcyjne", "착시와 지각 착각"],
    "Paradoxes et casse-têtes logiques": ["Paradoxes and logic puzzles", "悖论与逻辑谜题", "Парадоксы и логические головоломки", "Paradojas y acertijos lógicos", "Paradoxos e enigmas lógicos", "Paradoxien und Logikrätsel", "パラドックスと論理パズル", "Paradoksy i łamigłówki logiczne", "역설과 논리 퍼즐"],
    "Traditions populaires déroutantes": ["Baffling folk traditions", "令人费解的民间传统", "Обескураживающие народные традиции", "Tradiciones populares desconcertantes", "Tradições populares desconcertantes", "Verblüffende Volksbräuche", "不可解な民間の風習", "Zaskakujące tradycje ludowe", "황당한 민속 전통"],
    "Mystères jamais résolus": ["Mysteries never solved", "从未解开的谜团", "Нераскрытые тайны", "Misterios nunca resueltos", "Mistérios nunca resolvidos", "Nie gelöste Rätsel", "未解決のミステリー", "Nigdy nierozwiązane zagadki", "끝내 풀리지 않은 미스터리"],
}


def wiki_code(lang):
    """Edition de Wikipedia d'une langue du jeu ("zh_CN" -> "zh", "pt_BR" -> "pt")."""
    return lang.split("_")[0]


def _get(site, params):
    request = urllib.request.Request(API % site + "?" + urllib.parse.urlencode(params), headers={"User-Agent": USER_AGENT})
    for attempt in range(5):
        try:
            with urllib.request.urlopen(request, timeout=30) as reply:
                return json.load(reply)
        except Exception as error:  # 429 ou coupure : on attend et on reessaie
            print("   nouvel essai dans 15 s (%s)" % error)
            time.sleep(15)
    raise SystemExit("Wikipedia ne repond pas.")


def target_titles(french_titles, site):
    """Renvoie { titre francais: titre dans `site` } pour les articles qui ont un equivalent."""
    found = {}
    for start in range(0, len(french_titles), 40):
        batch = french_titles[start:start + 40]
        data = _get("fr", {
            "action": "query", "format": "json", "redirects": "1", "prop": "langlinks",
            "lllang": site, "lllimit": "500", "titles": "|".join(batch),
        })
        query = data.get("query", {})
        renamed = {}
        for entry in query.get("normalized", []) + query.get("redirects", []):
            renamed[entry["to"]] = entry["from"]
        for page in query.get("pages", {}).values():
            links = page.get("langlinks", [])
            if not links:
                continue
            title = page["title"]
            # remonte au titre d'origine si Wikipedia l'a normalise ou redirige
            origin = title
            while origin in renamed:
                origin = renamed[origin]
            found[origin] = links[0]["*"]
            found[title] = links[0]["*"]
        time.sleep(1.0)
    return found


def simplified_titles(titles):
    """Wikipedia en chinois melange traditionnel et simplifie : { titre: titre en simplifie }."""
    found = {}
    for start in range(0, len(titles), 40):
        batch = titles[start:start + 40]
        data = _get("zh", {
            "action": "query", "format": "json", "prop": "info", "inprop": "varianttitles",
            "titles": "|".join(batch),
        })
        for page in data.get("query", {}).get("pages", {}).values():
            found[page["title"]] = page.get("varianttitles", {}).get("zh-cn", page["title"])
        time.sleep(1.0)
    return found


def display_name(title):
    """Le titre sans sa precision entre parentheses ("Bunyip (mythologie)" -> "Bunyip")."""
    for mark in (" (", "（"):
        title = title.split(mark)[0]
    return title


def build(lang, french):
    site = wiki_code(lang)
    column = LANGS.index(lang)
    all_titles = [subject["wiki"] for theme in french["themes"] for subject in theme["subjects"]]
    titles = target_titles(all_titles, site)
    shown = simplified_titles(sorted(set(titles.values()))) if site == "zh" else {}
    themes = []
    dropped = 0
    for theme in french["themes"]:
        subjects = []
        for subject in theme["subjects"]:
            target = titles.get(subject["wiki"])
            if not target:
                dropped += 1
                continue
            subjects.append({"name": display_name(shown.get(target, target)), "wiki": target})
        names = THEMES.get(theme["name"])
        if names is None:
            print("Theme sans traduction, ecarte : " + theme["name"])
            continue
        if len(subjects) < MIN_SUBJECTS:
            print("[%s] theme trop pauvre (%d sujets), ecarte : %s" % (lang, len(subjects), theme["name"]))
            continue
        themes.append({"id": theme["id"], "name": names[column], "subjects": subjects})
    target_path = os.path.join(ROOT, "data", "topics_%s.json" % lang)
    with open(target_path, "w", encoding="utf-8", newline="\n") as f:
        json.dump({"version": 1, "lang": lang, "themes": themes}, f, ensure_ascii=False, indent="\t")
        f.write("\n")
    total = sum(len(theme["subjects"]) for theme in themes)
    print("[%s] %d themes, %d sujets ecrits dans data/topics_%s.json (%d sujets sans article)" % (lang, len(themes), total, lang, dropped))


def main():
    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(encoding="utf-8")
    with open(SOURCE, encoding="utf-8") as f:
        french = json.load(f)
    langs = sys.argv[1:] or LANGS
    for lang in langs:
        if lang not in LANGS:
            raise SystemExit("Langue inconnue : %s (connues : %s)" % (lang, ", ".join(LANGS)))
        build(lang, french)


main()
