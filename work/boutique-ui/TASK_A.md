# TASK A — boutique screen redesign (main.gd)

Project: Godot 4.7 portrait mobile game, folder `godot-shoeshop/` (you are in it). Boutique screen = end of `main.gd`,
section 「精品店全屏场景」 (`_bq_*` functions, ~line 3236 onward). Layout rules in `bq_layout.gd` (BL). Read README.md
sections 「精品店全屏场景」「等距房间」 first. You cannot run Godot here (no engine, no network) — write careful,
type-correct GDScript 4 (static typing where the file already uses it; tabs for indent). The foreman will run tests.

DO NOT change `logic.gd`. DO NOT change economy numbers. Do not touch `.bak*` files. Keep all existing action ids that
tests use unless the feature is intentionally removed (see list). Viewport is 720 wide logical (portrait, ~720×1558).
Rules: body text ≥22px (main ≥28px; existing consts F_MAIN/F_SUB etc.), tap targets ≥88px.

Already done by the foreman (don't redo): `bq_layout.gd` now has pieces 6 and 14 as kind "floor" 1×1 with art
"lamp1"/"lamp2" (sprites `assets/iso/f_lamp1.webp` 128×248, `f_lamp2.webp` 128×268, anchor = bottom-centre of canvas
like flowers: Vector2(64, h)). Layout save now has a "v": 2 key; `_bq_load_layout` keeps it.

## Changes to make in main.gd

1. **Lamps (pieces 6, 14)**: add `"lamp1": Vector2(64, 248), "lamp2": Vector2(64, 268)` to `ISO_ANCHOR` (keep the
   chandelier entries or remove; nothing uses them now). Rename in `PIECE_NAMES`: 「水晶吊灯」→「落地灯」, 「华彩水晶灯」→「华彩落地灯」
   (same perk text). Make sure nothing still assumes pieces 6/14 hang (`BQ_ORDER` comment, hit tests, `_bq_focus`,
   any `"hang"` branches must just fall through to the floor path — leave generic hang code harmless). If any other UI
   (workshop list, chapter popups, DECOR_BOX/DECOR_HIT based thumbnails) shows the chandelier image for these pieces,
   switch it to the lamp art (grep for `chandelier`). Optional: a soft warm radial glow (additive-looking, low alpha
   ~0.18–0.25, ellipse on the floor + faint halo around the shade) drawn for BUILT lamps only.

2. **Room fills the screen**: the boutique opens already zoomed so the room fills the scene area with no empty
   margins (pick a zoom so the room floor+walls cover the full scene width/height; the old `BQ_ZOOM` 1.8× may be too
   much — the user wants to see most of the room; the room image crop is `ISO_CROP`; choose the smallest scale that
   covers the scene rect, i.e. "cover" not "contain"). Remove the zoom toggle button (缩小/放大, action `bq_zoom`);
   drag-to-pan on empty space always works (clamped so no margins show). The scene area should now use (almost) the
   whole screen below the top bar down to the bottom (the bottom furniture card is no longer always shown).

3. **Card hidden by default**: no piece selected on open (`bq_sel = -1` → no card). Single tap on a piece selects it
   and slides up a compact card (≈ half height of the old card or less; animate ~0.2 s slide from the bottom). Tap on
   empty room / outside the card closes it; a downward swipe on the card closes it. Keep the existing card content
   that matters (name, stars, perk text, now → after, cost, upgrade/renovate button, collect button for the counter),
   arranged compactly. The 「心愿金币 +N%」 info moves into the card of the relevant piece (find which piece gives the
   wish-coin bonus — see where `bonus := "心愿金币 +%d%%"` is computed — and show it as a small line in that card).
   Keep existing double-tap conventions if any. Placement mode (「布置」) keeps working as before (its own card/controls).

4. **Less UI**: top bar keeps only close ×, stars, coins (the small chapter line may stay). Remove the
   「心愿金币 +8%」 tag, the 「拖动空白处看房间」 hint (show at most once per session, e.g. first open only, ~3 s, then never),
   and the zoom button. Bottom: only two ROUND icon buttons (≥88px diameter, with a small label under or inside,
   pastel style matching the game): 「回工坊」 (action `bq_close`) and 「布置」 (existing placement action). Place them at
   the bottom corners/bottom edge over the room; hide them while the card is open or while in placement mode if they
   would overlap. Remove 「去工坊赚星星」/「擦鞋台」/「重置进度」 buttons from the boutique screen. Note: there is a
   similar 3-button row at ~line 1589–1591 (non-scene boutique sheet) — check whether it is still reachable; if it is
   the old sheet, apply the same removal of 重置进度 there.
   - Move 「重置进度」 (action `ask_reset`, keep it) into the workshop settings sheet 「我的工坊」 bottom, next to the
     「声音」 row (~line 4364): a row/button ≥88px tall, secondary style.
   - 「擦鞋台」 must stay reachable from the workshop as before (row at ~line 1387 already exists — verify).

5. **Clean floor**: unbuilt pieces no longer draw faint ghosts everywhere. Only the NEXT piece to renovate (the one
   the game currently targets — find how the next piece is determined, e.g. first piece with level 0 in renovate
   order / current task) shows as a translucent silhouette with its 「★ N」 cost badge, and it is tappable (opens its
   card). Other unbuilt pieces: not drawn, not tappable. In placement mode only built pieces are movable (as before).

6. Keep `bq_rects` (tests read it) populated for drawn pieces. Keep test hooks/vars working. Any new Chinese text:
   list the new strings at the end of your answer (the font subset must be rebuilt).

When done, print a short summary: what changed, function names touched, new Chinese strings, and anything uncertain.
