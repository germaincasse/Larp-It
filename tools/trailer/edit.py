"""Monte le trailer a partir des plans de film.sh. Besoin de numpy et de ffmpeg.

    python edit.py PLANS titles            ecrit PLANS/titles.json (lu par titles.gd)
    python edit.py PLANS render SORTIE.mp4 monte, pose les titres, mixe

Tout est en temps de musique : B = un temps de "Hard Boiled" (126 a la minute).
"""
import json, subprocess, sys, wave
from pathlib import Path
import numpy as np

ROOT = Path(__file__).resolve().parents[2]
SFX = ROOT / "assets/audio/sfx"
FPS, SR = 60, 48000
B = 60 / 126
ACCENT = 1.72  # temps ou tombe le gros coup de basse de chaque mesure du refrain : c'est lui qu'on cale sur l'image

cuts, titles, sounds = [], [], []
now = 0.0


def cut(clip, at, length, zoom=1.0, cx=0.5, cy=0.5, punch=0.05, gain=0.8):
    """Plan `clip` pris a partir de `at` s, pendant `length` s. punch : coup de zoom sur la coupe."""
    global now
    cuts.append(dict(clip=clip, at=at, start=now, end=now + length, zoom=zoom, cx=cx, cy=cy, punch=punch, gain=gain))
    now += length
    return now - length


def title(text, at, end, style="slam", **more):
    titles.append(dict(text=text, at=round(at, 4), end=round(end, 4), style=style, **more))


def sound(name, at, gain=1.0, src=0.0, length=None, fade_in=0.003, fade_out=0.02, tempo=1.0, stop=0.0):
    """Son du projet a `at` s. stop : s d'arret de bande a la fin (la musique ralentit et tombe)."""
    sounds.append(dict(name=name, at=at, gain=gain, src=src, length=length, fade_in=fade_in, fade_out=fade_out,
                       tempo=tempo, stop=stop))


def boiled(beat):
    """Position dans Hard Boiled du temps n (mesuree sur les attaques, a 2 ms pres)."""
    return 0.508 + beat * B


# --- 1. Le trac : presque rien, un coeur qui bat -----------------------------------
t = cut("fright_back", 0.3, 2.35, punch=0)
title("YOUR TURN TO PRESENT.", t + 0.35, now, step=0.12)
t = cut("fright_face", 0.0, 2.0, punch=0.03)
title("TODAY'S TOPIC: *BLOBFISH*", t + 0.15, now, step=0.12)
t = cut("fright_face", 2.6, 1.9, zoom=1.35, cy=0.42, punch=0.03)
title("YOU KNOW *NOTHING* ABOUT BLOBFISH.", t + 0.15, now, size=76, y=900, step=0.1)
t = cut("tomato_cam", 4 / FPS, 86 / FPS, punch=0)
for i, beat in enumerate((0.25, 1.15, 2.05, 2.9, 3.7, 4.4, 5.0, 5.5, 5.95, 6.3, 6.6, 6.88, 7.1)):
    sound("thud_soft", beat, 0.55 + 0.05 * i)
    sound("thud_soft", beat + 0.14, 0.35 + 0.04 * i)
sound("what", 3.1, 0.35)
sound("throw_whoosh", t - 0.05, 1.0)
# 0.2 s de silence juste avant l'impact : c'est lui qui donne son poids a la musique
sound("drumroll", now - 3.7, 0.5, length=3.5, fade_in=2.0)

# --- 2. La tomate touche : la musique part, les regles du jeu ------------------------
drop = now
cut("splat", 90 / FPS, (4 - ACCENT) * B, punch=0.16, gain=1.3)
title("", drop, drop + 0.22, "flash", alpha=0.85)
sound("splat_1", drop, 1.3)
sound("thud_soft", drop, 1.3)
sound("crowd_gasp", drop + 0.12, 0.9)
t = cut("letters", 0.08, 3 * B, punch=0.0)
sound("phase_whoosh", t - 0.1, 0.9)
sound("reveal_sting", t + 0.12, 0.55)
title("", t + 0.18, t + 0.42, "flash", alpha=0.5)
cut("disco", 1.2, B, punch=0.1)
cut("foodfight_front", 1.1, B, punch=0.1)
cut("cheer", 0.3, B, punch=0.1)
sound("applause", now - 3 * B, 0.4, length=2.6, fade_out=1.0)
t = cut("office", 0.0, 6 * B)
title("3 MINUTES TO RESEARCH", t, t + 3 * B, y=170, step=B / 4)
title("A *RANDOM TOPIC*", t + 3 * B, now, y=170, step=B / 2)
cut("research", 0.25, 2 * B)
t = cut("research", 1.45, 2 * B, zoom=2.3, cx=0.86, cy=0.62, punch=0.03)
t = cut("draw", 0.35, 5 * B, zoom=1.12, cy=0.0, punch=0.03)
title("THEN GIVE THE *TALK*", t, now, y=930, step=B / 2)
sound("marker_draw_loop", t, 0.45, length=5 * B)
t = cut("pov_throw", 0.02, 2 * B)
cut("pov_splat", 0.3, 2 * B, gain=1.1)
title("AND *SURVIVE* IT", t, now, y=345, step=B / 2)
rules = now
sound("search_music_3", drop, 1.0, src=boiled(24 * 4 + ACCENT), length=rules - drop + 0.1, stop=0.55)
sound("ui_shutdown", rules + 0.05, 0.6)

# --- 3. La trahison --------------------------------------------------------------------
S = 60 / 110  # temps de "Spy Glass"
t = cut("office_close", 1.15, 4.6 * S, punch=0.0, gain=0.35)
title("BUT ONE OF YOU", t + 0.25, t + 2.3 * S, y=930, step=0.12)
title("DID *ZERO* RESEARCH", t + 2.3 * S, now, y=930, step=0.12)
t = cut("brief", 0.3, 3.4 * S, zoom=1.15, cy=1.0, punch=0.08, gain=0.5)
title("YOU ARE THE LARPER", t + 0.3, now, "term", y=852, size=100, width=770)
sound("larper_music_2", rules + 0.3, 1.0, src=0.02, length=now - rules - 0.3, fade_out=0.06)
sound("reveal_sting", t, 0.75)

# --- 4. Les hacks : le chiptune du keygen, remis a 126 ----------------------------------
hacks = now
t = cut("console", 0.45, 5 * B, punch=0.1, gain=0.7)
title("SABOTAGE EVERYONE", t + 0.1, now, "term", y=880, size=104, width=790)
cut("hack_popup_storm", 0.8, 2 * B, gain=0.6)
cut("hack_gravity", 0.45, 2 * B, zoom=1.35, cx=0.42, cy=0.45, gain=0.6)
cut("hack_maxwell", 1.0, 2 * B, zoom=1.25, cx=0.4, cy=0.45, gain=0.6)
for clip, at in (("hack_captcha", 1.0), ("hack_pate_clicker", 1.0), ("hack_keygen", 1.0), ("hack_download_car", 2.2)):
    cut(clip, at, B, zoom=1.3, punch=0.08, gain=0.4)
cut("hack_breakout", 1.2, B, zoom=1.35, cx=0.42, cy=0.42, gain=0.5)
cut("hack_wizz", 0.4, 2 * B, zoom=1.12, gain=0.8)
quiet = now
sound("keygen_loop", hacks, 0.85, length=quiet - hacks, tempo=126 / 106.56, fade_out=0.01)
t = cut("hack_jumpscare", 134 / FPS - 0.75, 0.75, punch=0, gain=0.0)
t = cut("hack_jumpscare", 134 / FPS, 2 * B, punch=0.2, gain=0.8)

# --- 5. Le Wi-Fi, la roue, la bataille : le refrain, basse a fond -------------------------
chorus = now
title("", chorus, chorus + 0.2, "flash", alpha=0.6)
t = cut("server_run", 0.1, (6 - ACCENT) * B, gain=0.6)
title("LOST THE WI-FI?", t, now, y=930, step=B / 4)
t = cut("router", 0.15, 3 * B)
title("RUN FOR YOUR *CODE*", t, now, y=940, step=B / 4)
t = cut("wheel", 0.5, 3 * B, zoom=1.12, cx=0.2, cy=1.0, punch=0)
title("EVERY ROUND, A *TWIST*", t, now, y=965, step=B / 4)
for clip, at, name, color in (("disco", 1.2, "DISCO", "#D93BB8"), ("blackout", 1.0, "BLACKOUT", "#1B1B2F"),
                              ("upside", 0.75, "UPSIDE DOWN", "#EE5253")):
    t = cut(clip, at, 2 * B)
    title(name, t, now, "tag", color=color, y=920, size=104)
t = cut("wheel", 3.0, 2 * B, zoom=1.35, cx=0.36, cy=0.5)
sound("win_fanfare", t + 0.08, 0.35, length=1.0, fade_out=0.3)
fight = now
cut("foodfight_front", 0.75, 3 * B, gain=1.0)
cut("pov_throw", 0.02, B, gain=1.0)
cut("foodfight", 1.5, 2 * B, gain=1.0)
cut("foodfight_front", 2.9, 2 * B, gain=1.0)
cut("foodfight", 4.3, 2 * B, gain=1.0)
cut("pov_splat", 0.3, 2 * B, gain=1.1)
sound("laugh", fight + 4 * B, 0.5)
t = cut("buzz", 0.65, 2 * B, gain=0.6)
cut("buzz", 2.3, 4 * B, punch=0.08, gain=0.6)  # saute le passage ou l'orateur bouche la vue
title("BORED? *BUZZ THEM OFF*", t, now, y=930, step=B / 2)
sound("boo", t + 2 * B, 0.6)
stop = now
sound("search_music_3", chorus, 1.0, src=boiled(72 * 4 + ACCENT), length=stop - chorus + 0.1, stop=0.6)

# --- 6. L'accusation --------------------------------------------------------------------
t = cut("vote", 0.0, 2.9, punch=0.05)
title("SO WHO WAS *LARPING?*", t + 0.3, now, y=955, size=100, step=0.14)
t = cut("reveal", 0.0, 2.3, zoom=1.25, cy=0.36, punch=0.04, gain=0.0)
sound("drumroll", now - 3.68, 1.0)
t = cut("reveal", 0.0, 0.75, gain=0.0)
title("", t, now, "black")

# --- 7. Carton de fin : les dernieres mesures du morceau, jusqu'a son accord final ---------
end = now
last = end + (367.1 - 88 * 4 - ACCENT) * B  # accord final
cut("cast", 0.2, last - end + 2.5 * B, punch=0.1, gain=0.5)
title("", end, end + 0.25, "flash", alpha=0.8)
title("3-8 PLAYERS. 1 LARPER.", end + (4 - ACCENT) * B, now, y=735, size=92, step=B / 2)
title("COMING SOON TO STEAM", end + (8 - ACCENT) * B, now, "tag", y=890, size=76, tilt=0.0)
title("Music: \"Hard Boiled\" and \"Spy Glass\" by Kevin MacLeod (incompetech.com), CC BY 4.0", end + (8 - ACCENT) * B, now,
      "credit", y=1022, size=27)
title("", last, now, "splat")
title("", last + 1.3 * B, now, "black", fade=0.45)
sound("applause", end, 0.5, fade_out=1.5)
sound("splat_2", last, 1.5)
sound("search_music_3", end, 1.05, src=boiled(88 * 4 + ACCENT), length=now - end, fade_out=0.7)
total = now


# --- Rendu --------------------------------------------------------------------------------

def load(path, start=0.0, length=None, tempo=1.0):
    command = ["ffmpeg", "-v", "error", "-ss", f"{max(start, 0):.5f}"]
    if length:
        command += ["-t", f"{length:.5f}"]
    command += ["-i", str(path)]
    if tempo != 1.0:
        command += ["-af", f"atempo={tempo:.5f}"]
    raw = subprocess.run(command + ["-f", "f32le", "-ac", "2", "-ar", str(SR), "-"], check=True, capture_output=True).stdout
    return np.frombuffer(raw, np.float32).reshape(-1, 2).astype(np.float64)


def fades(x, fade_in, fade_out):
    a, b = min(int(fade_in * SR), len(x)), min(int(fade_out * SR), len(x))
    if a:
        x[:a] *= np.linspace(0, 1, a)[:, None]
    if b:
        x[-b:] *= np.linspace(1, 0, b)[:, None]
    return x


def tape_stop(x, seconds):
    """La fin de x ralentit jusqu'a l'arret, comme une platine qu'on debranche."""
    n = int(seconds * SR)
    head, tail = x[:-n], x[-n:]
    p = np.linspace(0, 1, n)
    read = (p - p * p / 2) * (n - 2)
    i = read.astype(int)
    f = (read - i)[:, None]
    return np.concatenate([head, (tail[i] * (1 - f) + tail[i + 1] * f) * (1 - p[:, None]) ** 0.5])


def mix(clips):
    out = np.zeros((int((total + 0.2) * SR), 2))

    def add(x, at):
        i = int(round(at * SR))
        x = x[: len(out) - i]
        out[i:i + len(x)] += x

    for c in cuts:
        if c["gain"] > 0:
            x = load(clips / f"{c['clip']}.mov", c["at"], c["end"] - c["start"])
            add(fades(x * c["gain"], 0.004, 0.03), c["start"])
    for s in sounds:
        path = next(p for ext in (".wav", ".ogg", ".mp3") if (p := SFX / (s["name"] + ext)).exists())
        want = s["length"]
        x = load(path, s["src"], want * s["tempo"] if want else None, s["tempo"])
        if want:
            x = x[: int(want * SR)]
        if s["stop"]:
            x = tape_stop(x, s["stop"])
        add(fades(x * s["gain"], s["fade_in"], s["fade_out"]), s["at"])
    return out


def render(clips, target):
    with wave.open(str(clips / "mix.wav"), "wb") as w:
        w.setnchannels(2), w.setsampwidth(2), w.setframerate(SR)
        # limiteur doux : les coups (splat, jumpscare) se tassent au lieu de craquer
        w.writeframes((np.tanh(mix(clips) * 0.9) * 32000).astype("<i2").tobytes())
    # gain unique sur toute la bande : loudnorm en une passe remonterait le debut calme et tuerait le contraste
    measure = subprocess.run(["ffmpeg", "-i", str(clips / "mix.wav"), "-af", "ebur128", "-f", "null", "-"],
                             capture_output=True, text=True).stderr
    gain = -14 - float(measure.rsplit("I:", 1)[1].split()[0])
    command, graph = ["ffmpeg", "-y", "-v", "error"], []
    for i, c in enumerate(cuts):
        first, stop_at = round(c["start"] * FPS), round(c["end"] * FPS)
        n = stop_at - first
        command += ["-ss", f"{c['at']:.5f}", "-i", str(clips / f"{c['clip']}.mov")]
        # rectangle source (w, h) qui se resserre puis s'ouvre : zoom fixe + coup de zoom sur la coupe
        w, h = f"(W/({c['zoom']}*(1+{c['punch']}*exp(-on/5))))", f"(H/({c['zoom']}*(1+{c['punch']}*exp(-on/5))))"
        x0, y0 = f"((W-{w})*{c['cx']})", f"((H-{h})*{c['cy']})"
        warp = f"perspective=x0={x0}:y0={y0}:x1={x0}+{w}:y1={y0}:x2={x0}:y2={y0}+{h}:x3={x0}+{w}:y3={y0}+{h}:interpolation=cubic:sense=source:eval=frame,"
        graph.append(f"[{i}:v]fps={FPS},tpad=stop_mode=clone:stop_duration=2,trim=end_frame={n},setpts=PTS-STARTPTS,"
                     + (warp if c["zoom"] != 1 or c["punch"] else "") + f"setsar=1,format=yuv420p[v{i}]")
    n = len(cuts)
    for name in ("color", "matte"):
        command += ["-i", str(clips / f"{name}.mov")]
    command += ["-i", str(clips / "mix.wav")]
    graph.append("".join(f"[v{i}]" for i in range(n)) + f"concat=n={n}:v=1:a=0[base]")
    graph.append(f"[{n}:v]format=gbrp[c];[{n + 1}:v]format=gray[m];[c][m]alphamerge,format=gbrap[over]")
    graph.append("[base]format=gbrp[b];[b][over]overlay=alpha=premultiplied:format=gbrp:eof_action=pass,"
                 "scale=out_color_matrix=bt709:out_range=tv,format=yuv420p,"
                 "setparams=range=tv:color_primaries=bt709:color_trc=bt709:colorspace=bt709[v]")
    graph.append(f"[{n + 2}:a]volume={gain:.2f}dB,alimiter=limit=0.78:level=disabled:release=80[a]")
    # dans un fichier : la commande depasserait la longueur permise par Windows
    (clips / "graph.txt").write_text(";\n".join(graph), encoding="utf-8")
    command += ["-/filter_complex", str(clips / "graph.txt"), "-map", "[v]", "-map", "[a]", "-t", f"{total:.3f}",
                "-c:v", "libx264", "-preset", "slow", "-crf", "17", "-maxrate", "11M", "-bufsize", "22M", "-profile:v", "high", "-c:a", "aac", "-b:a", "320k", "-movflags", "+faststart",
                str(target)]
    subprocess.run(command, check=True)


def check():
    """Le montage tient : pas de trou, pas de titre hors champ, les sons existent."""
    assert all(abs(a["end"] - b["start"]) < 1e-6 for a, b in zip(cuts, cuts[1:]))
    assert all(0 <= x["at"] < x["end"] <= total + 1e-3 for x in titles), [x for x in titles if x["end"] > total + 1e-3]
    assert all(any((SFX / (s["name"] + e)).exists() for e in (".wav", ".ogg", ".mp3")) for s in sounds)


if __name__ == "__main__":
    check()
    folder = Path(sys.argv[1])
    print(f"{total:.2f} s, {len(cuts)} plans, {len(titles)} titres ; drop {drop:.2f}, hacks {hacks:.2f}, refrain {chorus:.2f}, fin {end:.2f}")
    if sys.argv[2] == "titles":
        (folder / "titles.json").write_text(json.dumps(titles), encoding="utf-8")
    else:
        render(folder, sys.argv[3])
