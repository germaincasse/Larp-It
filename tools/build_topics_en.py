"""Construit data/topics_en.json a partir de data/topics_fr.json.

Pour chaque sujet francais, demande a Wikipedia le titre de l'article anglais equivalent
(liens interlangues). Les sujets sans article anglais sont ecartes. Les noms des themes
sont traduits a la main dans THEME_NAMES.

Lancer depuis la racine du projet :  py -I tools/build_topics_en.py
"""
import json
import os
import sys
import time
import urllib.parse
import urllib.request

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SOURCE = os.path.join(ROOT, "data", "topics_fr.json")
TARGET = os.path.join(ROOT, "data", "topics_en.json")
API = "https://fr.wikipedia.org/w/api.php"
USER_AGENT = "TopicsBuilder/1.0"
MIN_SUBJECTS = 8  # un theme avec moins de sujets que cela est ecarte

THEME_NAMES = {
    "Cryptides et monstres introuvables": "Cryptids and monsters nobody can find",
    "Micronations": "Micronations",
    "Sports franchement bizarres": "Seriously weird sports",
    "Instruments de musique improbables": "Unlikely musical instruments",
    "Excentriques de l'Histoire": "History's eccentrics",
    "Arnaques et canulars célèbres": "Famous scams and hoaxes",
    "Guerres absurdes": "Absurd wars",
    "Animaux qui semblent inventés": "Animals that look made up",
    "Inventions ratées": "Failed inventions",
    "Fromages hors normes": "Extreme cheeses",
    "Épidémies et maladies historiques": "Historic plagues and diseases",
    "Objets du quotidien, version histoire": "Everyday objects and their history",
    "Phénomènes météo rares": "Rare weather phenomena",
    "Lieux abandonnés": "Abandoned places",
    "Créatures du folklore japonais": "Creatures of Japanese folklore",
    "Folklore slave": "Slavic folklore",
    "Plantes qui vous veulent du mal": "Plants that want to hurt you",
    "Métiers disparus": "Lost professions",
    "Jeux et jouets d'avant les écrans": "Games and toys from before screens",
    "Illusions d'optique et de perception": "Optical and perceptual illusions",
    "Paradoxes et casse-têtes logiques": "Paradoxes and logic puzzles",
    "Catastrophes industrielles insolites": "Unusual industrial disasters",
    "Traditions populaires déroutantes": "Baffling folk traditions",
    "Mystères jamais résolus": "Mysteries never solved",
}


def english_titles(french_titles):
    """Renvoie { titre francais: titre anglais } pour les articles qui ont un equivalent."""
    found = {}
    for start in range(0, len(french_titles), 40):
        batch = french_titles[start:start + 40]
        params = {
            "action": "query", "format": "json", "redirects": "1", "prop": "langlinks",
            "lllang": "en", "lllimit": "500", "titles": "|".join(batch),
        }
        request = urllib.request.Request(API + "?" + urllib.parse.urlencode(params), headers={"User-Agent": USER_AGENT})
        for attempt in range(5):
            try:
                with urllib.request.urlopen(request, timeout=30) as reply:
                    data = json.load(reply)
                break
            except Exception as error:  # 429 ou coupure : on attend et on reessaie
                print("   nouvel essai dans 15 s (%s)" % error)
                time.sleep(15)
        else:
            raise SystemExit("Wikipedia ne repond pas.")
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


def main():
    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(encoding="utf-8")
    with open(SOURCE, encoding="utf-8") as f:
        french = json.load(f)
    all_titles = [subject["wiki"] for theme in french["themes"] for subject in theme["subjects"]]
    titles = english_titles(all_titles)
    themes = []
    dropped = 0
    for theme in french["themes"]:
        subjects = []
        for subject in theme["subjects"]:
            english = titles.get(subject["wiki"])
            if not english:
                dropped += 1
                continue
            # Nom affiche : le titre sans sa precision entre parentheses.
            name = english.split(" (")[0]
            subjects.append({"name": name, "wiki": english})
        name = THEME_NAMES.get(theme["name"])
        if name is None:
            print("Theme sans traduction, ecarte : " + theme["name"])
            continue
        if len(subjects) < MIN_SUBJECTS:
            print("Theme trop pauvre en anglais (%d sujets), ecarte : %s" % (len(subjects), theme["name"]))
            continue
        themes.append({"id": theme["id"], "name": name, "subjects": subjects})
    with open(TARGET, "w", encoding="utf-8", newline="\n") as f:
        json.dump({"version": 1, "lang": "en", "themes": themes}, f, ensure_ascii=False, indent="\t")
        f.write("\n")
    total = sum(len(theme["subjects"]) for theme in themes)
    print("%d themes, %d sujets ecrits dans data/topics_en.json (%d sujets sans article anglais)" % (len(themes), total, dropped))


main()
