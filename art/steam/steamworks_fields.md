# Larp It: Steamworks store page fields

Everything to enter in Steamworks besides the description text, which lives in
`store_page.md`. Checked against Valve's public Steamworks documentation on 2026-11-30.
Lines marked TO CONFIRM need a decision before the page is submitted.

## The app

The app exists in Steamworks: **Larp It, AppID 5779910**. The name can no longer be changed
once the page has been reviewed.

Still to do in the game: replace the test AppID 480 in `autoloads/steam_service.gd`
(`APP_ID`) and in `steam_appid.txt` for builds.

## Status in Steamworks (2026-11-30)

Entered and saved: system requirements, languages, players, genres, 15 tags, controller
support, description and short description, the 8 description banners, store capsules,
library assets and logo placement, 8 screenshots, app and shortcut icons.

Still missing before the page can be sent to review: developer and publisher names,
planned release date, support contact, content survey.

## Timeline rules

- Review of the store page: 3 to 5 business days, submit at least 7 business days ahead.
- After approval, the page must be posted manually ("Post as Coming Soon").
- The Coming Soon page must be public for at least two weeks before release.
- 21 days must pass between paying the fee and releasing.
- Before release (not needed for the page review): at least one gameplay trailer, the
  build review, and the price.

## Basic info

| Field | Value |
|---|---|
| Name | Larp It |
| Type | Game |
| Developer | TO CONFIRM |
| Publisher | TO CONFIRM |
| Release date | TO CONFIRM (exact date required internally, display can be "Coming soon") |
| Platforms | Windows (64-bit) |
| Players | Multi-player, Online PvP |
| Genres | Casual, Indie |
| Controller support | Full controller support (Xbox controllers), once the build with the `Gamepad` autoload is online |
| Support contact | TO CONFIRM (email or website, required) |
| Legal line | TO CONFIRM, optional, for example `(c) 2026 <studio>` |

Supported languages, interface only (no voiced audio, no subtitles): English, French,
German, Spanish (Spain), Portuguese (Brazil), Polish, Russian, Japanese, Korean,
Simplified Chinese.

Tags: Social Deduction, Party Game, Comedy, Funny, Online PvP.

## Steam Deck review

"Verified" is given by Valve after its own review, not by the build. Rules and process:
https://partner.steamgames.com/doc/steamhardware/compat

- Steam Input: leave the default template on "Gamepad". The game reads the pad itself and
  shows its buttons (`autoloads/gamepad.gd`).
- What the build does on a Deck (Steam sets `SteamDeck=1`): pad prompts from the first
  screen, no text under 12 px at 1280x800, Steam's on-screen keyboard on every text field.
- To check on a real Deck before asking: every screen with the pad only, the on-screen
  keyboard, voice chat with the built-in mic, frame rate on stage with 8 players.
- To simulate the prompts and text size on a PC: set the environment variable
  `SteamDeck=1` before starting the game.

## System requirements (proposal, not tested on low-end hardware)

| | Minimum | Recommended |
|---|---|---|
| OS | Windows 10 (64-bit) | Windows 11 (64-bit) |
| Processor | Dual-core 2.5 GHz | Quad-core 3 GHz |
| Memory | 4 GB RAM | 8 GB RAM |
| Graphics | DirectX 12 capable GPU, 2 GB VRAM | GeForce GTX 1060 or Radeon RX 580 |
| DirectX | Version 12 | Version 12 |
| Network | Broadband Internet connection | Broadband Internet connection |
| Storage | 1 GB available space | 1 GB available space |

Additional notes: Google Chrome or Microsoft Edge must be installed (used for the in-game
web research). A microphone is recommended for voice chat.

## Graphical assets (all present, dimensions verified)

| Steamworks slot | File | Size |
|---|---|---|
| Header capsule | `capsule_header.png` | 920x430 |
| Small capsule | `capsule_small.png` | 462x174 |
| Main capsule | `capsule_main.png` | 1232x706 |
| Vertical capsule | `capsule_vertical.png` | 748x896 |
| Page background | `page_background.png` | 1438x810 |
| Library capsule | `library_capsule.png` | 600x900 |
| Library header | `capsule_header.png` | 920x430 |
| Library hero | `library_hero.png` | 3840x1240 |
| Library logo | `library_logo.png` | 1280x313, transparent |
| App icon | `app_icon.jpg` | 184x184 |
| Shortcut icon | `shortcut_icon.png` | 512x512 |

The `cast_*.png` files are transparent source layers, not for upload.

## Screenshots (`screenshots/`, 1920x1080, at least 5 required)

1. `01_stage_blobfish.png`
2. `02_popup_hack.png`
3. `03_larper_hack_console.png`
4. `04_speaker_view.png`
5. `05_vote.png`
6. `06_larper_reveal.png`
7. `07_twist_wheel.png`
8. `08_lobby.png` (category: in-game menu)
9. `09_router_code.png`
10. `10_server_room.png`
11. `11_glowing_routers.png`
12. `12_router_closeup.png`

Upload in this order, marked suitable for all ages, category gameplay unless noted. Not uploaded
yet: the page still shows the previous set, with the old dark interface.

## Content survey (proposal, the answers are a legal declaration)

- Violence: cartoon slapstick only (thrown tomatoes, ragdolls). No blood, no gore.
- Nudity or sexual content: none.
- Alcohol, drugs, tobacco: none shown. One twist is named "Drunk View" (wobbly camera).
- Gambling: none. The wheel picks a twist, nothing is wagered.
- Frightening content: one optional hack shows a brief jumpscare.
- Online interactions: voice chat and player-written subjects, with a profanity filter option.
- Generative AI, pre-generated content: TO CONFIRM. Valve asks to disclose any shipped
  content made with the help of AI tools (artwork, sound, narrative, localization).
  Draft: "AI tools helped draft the lists of talk subjects and translate the game's text
  into languages other than English. 3D models and interface graphics were built with
  scripts written with AI assistance." (The origin of the music tracks still has to be
  confirmed before this is final.)
- Generative AI, live-generated content: none.

## Differences between `store_page.md` and what is on Steam

- The text was rewritten in all 10 languages on 2026-12-12 and is not on Steam yet: 3 to 8
  players, 49 twists, the Larper + Accomplice mode, a ninth banner (`banner_twitch`).
- 2026-12-21: the text was rewritten in all 10 languages in a playful tone with the current
  rules (5 min research, larper phone, Wi-Fi drops, Pointless slide, 2 rounds, 48 twists,
  29 hats). Teams mode and solo with bots are left out on purpose.
- The new Steam editor references images as `[img src="{STEAM_APP_IMAGE}/extras/<name>"][/img]`
  (no extension, `banner_wing` and `banner_spin` for the two files ending in `_it`, which
  Steam reads as the Italian language suffix).
