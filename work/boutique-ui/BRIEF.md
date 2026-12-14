# Boutique screen redesign — foreman brief (2026-12-11)

You are the FOREMAN (Claude). Split this job, dispatch the coding to workers, review, accept or send back.
Workers:
- GPT: `cd <dir> && timeout 1000 ~/.npm-global/bin/codex exec --skip-git-repo-check --sandbox workspace-write "<task>"` (gpt-6.2-sol high, already configured).
- Neon: `timeout 1000 ~/.local/bin/agy --model gemini-4-neon-xhigh --dangerously-skip-permissions -p "<task>"`.
Use at most ONE worker at a time (no parallel sprawl). Do routine reviews yourself. For the final look-and-feel check, ask Kilo Claude once:
`~/.npm-global/bin/kilo run -m kgw/anthropic/claude-sonnet-5.5 "<look at these screenshots ... verdict>"` (keep it to 1–2 calls; credits are limited).
Everything you send to any Claude must be in English.

## Project
- Godot 4.7.2 portrait mobile web game 甜甜小鞋铺 (shoe shop merge game). Local source mirror: `/workspace/projects/e770d528-6edc-4a71-819a-ed105f9d8939/godot-shoeshop/` (edit here). Read `HANDOFF.md` and the README sections 「精品店全屏场景」「等距房间」 first.
- Boutique screen code: end of `main.gd` (「精品店全屏场景」 section, `_bq_*` functions), layout rules in `bq_layout.gd`, data in `logic.gd` (`PIECES`). DO NOT change `logic.gd` economy numbers.
- Isometric furniture sprites: `godot-shoeshop/assets/iso/f_<art>.webp`; sources + `spec.json` in `../boutique-furniture/` (tile 128×64, room 8×8).
- Cloud machine (Godot, tests, live build): use the helper scripts in `/workspace/projects/e770d528-6edc-4a71-819a-ed105f9d8939/tools/`:
  - `push.sh <file relative to godot-shoeshop> ...` upload changed files (always push after editing),
  - `remote.sh '<cmd>'` run in /data/home/godot/shoeshop (≤110 s per call; Godot binary /data/home/godot/godot),
  - `pull.sh <remote file> <local file>` download (e.g. screenshots).
  - Screenshots: `remote.sh 'rm -rf /tmp/shots; timeout 100 xvfb-run -a /data/home/godot/godot --path . --rendering-driver opengl3 --resolution 780x1688 --fixed-fps 60 -s res://tests/boutique_shot.gd -- /tmp/shots 780 1688; ls /tmp/shots'` then pull PNGs. layout_shot.gd / layout_check.gd similar (see headers).
  - Export + deploy: `remote.sh 'timeout 100 /data/home/godot/godot --headless --path . --export-release Web build/index.html >/tmp/exp.log 2>&1; echo $?'`. The server on port 8092 serves build/ already; live at https://8092-agqyb7wek6juds2ylos4zue4zy.instabox.tech/
  - Never touch /data/home/game/site or ports 8080/8090/8091. Do not publish to GitHub/itch.
- Before editing a file, back it up as `<file>.bak_ui` (local and remote). New Chinese text → rebuild font subset: `python3 /workspace/work/ibx/mkfont.py` (see HANDOFF/README; font.ttf must contain every new glyph).

## What the user asked (screenshot: files/uploads/IMG_6745-cd61f4139058.jpeg in the project dir)
User words: the room visuals are too small, too much UI, make the layout/design prettier; remove the chandeliers (this iso angle shows hanging lamps badly).
User approved these changes:
1. Room fills the screen: open the boutique already zoomed so the room fills the phone (no empty margins). The bottom furniture card is hidden by default; tapping a piece slides up a compact half-height card (tap outside / swipe down closes it). Drag to pan stays.
2. Less UI: top bar keeps only close ×, stars, coins (chapter line can stay small). Remove the 「心愿金币 +8%」 tag (that info goes inside the relevant furniture card), the 「拖动空白处看房间」 hint (show once at most), and the 缩小/放大 button. Bottom row: only two round icon buttons — 「回工坊」 and 「布置」; move 「重置进度」 into the workshop settings (「我的工坊」 bottom, next to 声音). 「擦鞋台」 stays reachable from the workshop as before.
3. Clean floor: unbuilt pieces no longer show faint ghosts everywhere; only the NEXT piece shows as a translucent silhouette with its 「★ N」 badge.
4. Lighting: the two chandelier pieces (水晶吊灯 chandelier1, 华彩水晶灯 chandelier2) become floor lamps, same perk/names may change to 落地灯 / 华彩落地灯. New art already generated: `/workspace/projects/e770d528-6edc-4a71-819a-ed105f9d8939/boutique-furniture/lamp/lamp1.png` (simple) and `lamp2.png` (deluxe), transparent 1024². Trim, scale to the spec (1×1 floor footprint, like flowers: anchor = bottom corner of the footprint diamond), export as `assets/iso/f_lamp1.webp` / `f_lamp2.webp`, change their kind from hang to floor in `bq_layout.gd`, give them sensible default spots (corners near the sofa area / right wall), keep old saves working (old layout entries for those ids must not crash or float). Optionally add a soft warm glow under/around lit lamps. Keep the small wall sconce in the room art.
Preferences: phone portrait; body text ≥22px (main ≥28px); tap targets ≥88px; fresh pastel isometric 3D room look; single tap selects, double tap opens details where that's the existing convention.

## Acceptance
- Run only relevant tests: boutique_shot, layout_check, layout_shot, boutique_sim, smoke. All must pass (update test expectations only where the UI intentionally changed).
- Kilo Sonnet final aesthetic verdict on the before/after screenshots is "good" or its fixes are applied.
- Export + deploy to 8092.
- Produce ONE contact sheet `work/boutique-ui/contact.png` (≤1600px wide): before (user screenshot) vs after — default view, card open, placement mode, both lamps.
- Write `work/boutique-ui/PROGRESS.md` after every chunk (what's done, what's next) and a final `RESULT.md` (short, what changed, tests, known issues).
You run in ~17-minute chunks; if you get cut off, the next chunk resumes from PROGRESS.md.

## Notes added by Hark (chunk 4)
- pull.sh output is capped (~786 KB base64 → PNGs got truncated). Convert to JPEG on the remote first, e.g. `remote.sh 'python3 -c "from PIL import Image;Image.open(\"/tmp/shots/x.png\").convert(\"RGB\").save(\"/tmp/shots/x.jpg\",quality=85)"'` (or use ffmpeg/convert if PIL is missing), then pull the .jpg.
- Kilo config now declares image input for the Claude models; screenshots can be read with the read tool. If image reading still fails, skip the visual verdict and write the list of screenshots in RESULT.md; Hark will look.
- Hark looked at 02_card (chunk 3): overall direction good (clean top bar, compact card, lamp reads well). Issues: default zoom is too tight — the room's left and front are cut off, counter and sofa are half under the card. Open at a zoom where the whole floor diamond's width fits the screen width (room fills width, little or no side margin), centred so the back wall and front corner are both visible above the bottom buttons; when a card opens, pan so the selected piece sits above the card. Price chips (+5…, ★…) are clipped at the right edge — keep chips inside the screen.
