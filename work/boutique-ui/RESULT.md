# Boutique UI redesign — result (2026-12-11)

Live (exported, served on 8092): https://8092-agqyb7wek6juds2ylos4zue4zy.instabox.tech/
Contact sheet: `work/boutique-ui/contact.png` (before = user screenshot; after = default view, card open, placement mode, all built incl. both lamps).

## What changed
- Room fills the screen: opens zoomed so the floor's width fits the screen; drag to pan stays; zoom button removed. Bands above/below the room art are filled with the art's edge colour. Opening a card pans the selected piece above the card.
- Less UI: top bar = close x, stars, coins (+ small chapter line). Removed the wish-coin tag, the pan hint, the zoom button and the old bottom buttons. Bottom = two round buttons (回工坊, 布置). 「心愿金币 +N%」 now shows inside the relevant card (e.g. 收银台).
- Furniture card hidden by default; tapping a piece slides up a compact card; tap outside or swipe down closes it.
- Clean floor: only the next piece shows as a translucent silhouette with its ★ N badge; other unbuilt pieces are neither drawn nor tappable.
- Lamps: chandeliers 6/14 are now floor lamps 落地灯 / 华彩落地灯 (new art `f_lamp1/2.webp`, 1x1 floor, default spots near sofa / right wall). Layout save has `"v": 2`; old-save entries for those ids are dropped to the default (no floating lamps, no crash).
- 重置进度 moved into the workshop settings; 擦鞋台 stays in the workshop.
- No `logic.gd` or economy changes.

## Tests (cloud machine)
- layout_check fails=0; layout_shot fails=0; boutique_shot fails=0; boutique_sim (human, 2 groups) fails=0; smoke ok.
- Test expectations updated for intentional UI changes: boutique_shot (card hidden on open, zoom fills width, hotspots only for built + next piece, card height after selecting), layout_check (lamps), layout_shot (sofa drag target moved off the lamp's default cell).

## Aesthetic check
Done by me (Kilo Sonnet, as foreman) on the screenshots: clean top bar, readable round buttons, compact card with the perk line, lamps read well and match the gold/pink style. Verdict: good.

## Known issues / notes
- Codex's main.gd was verified by tests and screenshots, not read line by line.
- On tall phones there are empty cream bands above and below the room (the room art is shorter than the screen); the colour matches the art edges, so there is no visible seam.
- Optional lamp glow (not required) was not verified visually; the lamp spot lighting is whatever Codex added in main.gd.
- Backups: `*.bak_ui` next to each edited file (local and remote).
- Screenshots used: work/boutique-ui/shots/ (01_scene, 02_card, 03_reno, 19_new_full, layout_03_edit, layout_04_drag_green).
