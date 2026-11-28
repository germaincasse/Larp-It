"""Verifie data/topics_<langue>.json contre l'API de Wikipedia dans cette langue.

Pour chaque sujet : l'article doit exister, ne pas etre une page d'homonymie,
avoir une image principale et faire au moins 2500 octets. Le champ `wiki` est
corrige avec le titre canonique (apres redirection).
Usage : py -I tools/verify_topics.py [langue]   (langue du jeu, "fr" par defaut)
"""
import json
import sys
import os
import time
import urllib.error
import urllib.parse
import urllib.request

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
LANG = sys.argv[1] if len(sys.argv) > 1 else "fr"
PATH = os.path.join(ROOT, "data", "topics_%s.json" % LANG)
API = "https://%s.wikipedia.org/w/api.php" % LANG.split("_")[0]  # "zh_CN" -> zh.wikipedia.org
UA = "TopicsVerifier/1.0"
MIN_LENGTH = 2500
BATCH = 20
PAUSE = 0.6


def fetch(titles):
    params = {
        "action": "query",
        "format": "json",
        "redirects": "1",
        "prop": "pageimages|pageprops|info",
        "piprop": "thumbnail",
        "pithumbsize": "640",
        "titles": "|".join(titles),
    }
    url = API + "?" + urllib.parse.urlencode(params)
    req = urllib.request.Request(url, headers={"User-Agent": UA})
    for attempt in range(6):
        try:
            with urllib.request.urlopen(req, timeout=30) as resp:
                return json.loads(resp.read().decode("utf-8"))
        except urllib.error.HTTPError as exc:
            wait = 10 * (attempt + 1)
            try:
                wait = max(wait, int(exc.headers.get("Retry-After", "0")))
            except ValueError:
                pass
            print("  erreur HTTP %s, pause %ds" % (exc.code, wait))
            time.sleep(wait)
        except Exception as exc:
            print("  erreur reseau (%s), nouvel essai" % exc)
            time.sleep(2 * (attempt + 1))
    raise SystemExit("API injoignable")


def main():
    sys.stdout.reconfigure(encoding="utf-8")
    with open(PATH, encoding="utf-8") as f:
        data = json.load(f)

    entries = []
    for theme in data["themes"]:
        for subj in theme["subjects"]:
            entries.append((theme, subj))

    failures = []
    for i in range(0, len(entries), BATCH):
        chunk = entries[i:i + BATCH]
        res = fetch([s["wiki"] for _, s in chunk])
        q = res.get("query", {})
        # chaine de normalisation puis de redirection : titre d'origine -> titre final
        mapping = {}
        for n in q.get("normalized", []):
            mapping[n["from"]] = n["to"]
        redirects = {r["from"]: r["to"] for r in q.get("redirects", [])}
        pages = {p["title"]: p for p in q.get("pages", {}).values()}
        for theme, subj in chunk:
            title = subj["wiki"]
            title = mapping.get(title, title)
            title = redirects.get(title, title)
            page = pages.get(title)
            if page is None or "missing" in page:
                failures.append((theme["id"], subj["name"], "introuvable"))
                continue
            if "disambiguation" in page.get("pageprops", {}):
                failures.append((theme["id"], subj["name"], "homonymie"))
                continue
            if "thumbnail" not in page:
                failures.append((theme["id"], subj["name"], "sans image"))
                continue
            if page.get("length", 0) < MIN_LENGTH:
                failures.append((theme["id"], subj["name"], "trop court (%d)" % page.get("length", 0)))
                continue
            subj["wiki"] = page["title"]
        time.sleep(PAUSE)

    with open(PATH, "w", encoding="utf-8", newline="\n") as f:
        json.dump(data, f, ensure_ascii=False, indent="\t")
        f.write("\n")

    total = len(entries)
    print("Themes : %d, sujets : %d" % (len(data["themes"]), total))
    for theme in data["themes"]:
        if len(theme["subjects"]) < 9:
            print("ATTENTION theme %s : %d sujets" % (theme["id"], len(theme["subjects"])))
    ids = [t["id"] for t in data["themes"]]
    if len(ids) != len(set(ids)):
        print("ATTENTION : ids dupliques")
    if failures:
        print("%d echec(s) :" % len(failures))
        for tid, name, why in failures:
            print("  [%s] %s : %s" % (tid, name, why))
    else:
        print("Zero echec.")


if __name__ == "__main__":
    main()
