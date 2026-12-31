# Unveil — Visual Style Bible (One-Page Law)

> **Principle (Technique 01 — One Style Everywhere):** Every biome, character, prop, rune, shader, and UI panel in *Unveil* must obey one unified gothic lunar pixel-art language. No mixed art styles, no smooth vector overlays, and no conflicting lighting models.

---

## 1. Master Color Palette

| Role | Name | Hex | Usage |
| :--- | :--- | :--- | :--- |
| **Deep Void / Shadow** | Midnight Indigo | `#0D111C` | Night sky base, deep shadows, UI backplates, 1px sprite outlines (`#0D111C` / `#14192A`). |
| **Architecture / Stone** | Slate Stone | `#252A3C` | Gothic ruins, columns, tombstones, stone altars, muted UI borders. |
| **Sacred / Ornament** | Antique Gold | `#C8A24A` / `#F2D27A` | Filigree frames, lore plaque titles, discovered shrines, checkpoint braziers, HUD accents. |
| **Light / Revelation** | Lunar Silver-White | `#DCEAF8` / `#F8FBFF` | Moonlight shafts, lantern beam, moving-platform runes (rim `#6F8BB8`), primary readability highlights. |
| **Danger / Eclipse** | Crimson Blood | `#B81D2B` | Low-health vignette pulse, sanctuary embers, boss telegraphs, hazard accents. |

Biome tinting shifts *mood* without abandoning the master palette:
- **Fase 1 (Floresta Noturna):** Midnight Indigo + Lunar Silver moonlight + warm amber campfires.
- **Fase 2 (Ruínas das Colunas):** Slate Indigo-Violet + arcane lavender braziers + gold checkpoints.
- **Fase 3 (Santuário do Véu):** Obsidian-Plum + Crimson Blood embers + sacred gold pre-boss chapel.

---

## 2. Pixel Art & Line Weight Law

- **Texture Filtering:** Strictly `CanvasItem.TEXTURE_FILTER_NEAREST` on all sprites, tiles, runes, world particles, and gothic UI filigree. Never allow linear/blurry upscaling on pixel art.
- **Outlines:** Consistent `1px` dark outlines (`#0D111C` or `#14192A`) so silhouettes read cleanly against dark parallax backgrounds.
- **Zero Smooth Vector Shapes:** Procedural `draw_circle()`, `draw_colored_polygon()`, `draw_polyline()`, and smooth `Polygon2D` world props or rune indicators are **forbidden**. All procedural indicators must be generated as crisp `NEAREST`-filtered `Image` (`Image.FORMAT_RGBA8`) -> `ImageTexture` pixel-art sprites.
- **Torch Flame Atlas Standard:** `TX FX Torch Flame.png` (`128x128`) is always sliced on its native `6x6` grid (`21x21` cells, rows `1..4`, 24-frame loop) across all biomes.

---

## 3. Typography Law (Two Fonts Only)

| Role | Font Asset | Rules |
| :--- | :--- | :--- |
| **Gothic Display Headers** | `res://assets/fonts/Chomsky.otf` | Title Case only. Used for menus, chapter headers, and Lore Plaque titles. |
| **Body, HUD & World Prompts** | `res://assets/fonts/BradleyGratis.ttf` | Used for all lore prose, diegetic onboarding signposts, `[E]` prompts, and HUD counters. |

- **Forbidden:** `EBGaramond`, `Cinzel`, `Jacquard24`, `Jersey20`, or unstyled fallback system fonts anywhere in the project.

---

## 4. One Light Direction, Contact Shadows & Post-Processing (Technique 08)

- **Single Light Direction:** Top-Right Moon across all three biomes → consistent **bottom-left `-3px` X shadow offset** (`ContactShadow.LIGHT_OFFSET_X = -3.0`).
- **Dynamic Contact Shadows:** Every player, enemy, and hovering collectible projects an altitude-responsive ellipse via `ContactShadow.attach_dynamic(...)` (scales wider and fades lighter with height).
- **Static Contact Shadows:** Every grounded world prop—Lore Altars (`58x12`, alpha `0.60`), statues, tombstones, obelisks, gothic arches, columns, braziers, and signposts (`alpha 0.52`)—attaches `ContactShadow.attach_static(...)` at its ground contact point (`y = 0`) so **zero props look pasted on**.
- **Unified Biome Lighting (`Fase1.tscn`, `Fase2.tscn`, `Fase3.tscn`):**
  - `DirectionalLight2D` uses **additive moonlight** (`blend_mode = 0`, never subtractive `blend_mode = 1`).
  - `WorldEnvironment` uses **Filmic tonemapping** (`tonemap_mode = 2`), `glow_enabled = true`, `glow_blend_mode = 0`, and `glow_hdr_threshold = 1.0`.
- **Unified Atmospheric Shaders:**
  - Volumetric fog (`shaders/fog.gdshader`) uses `fog_color`, `speed`, `scale`, `density = 1.0`, `softness = 0.50`.
  - Atmospheric vignette (`shaders/vignette_atmosphere.gdshader`) mounts on `CanvasLayer` (`layer = 5`) using `biome_tint`, `vignette_strength`, `low_health_pulse`, and `reduced_motion`.
