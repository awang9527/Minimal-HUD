# Codex Session Handoff — Minimal Tactical HUD (`简约战术HUD`)

> Written on 2026-12-09 so OpenAI Codex (CLI / Desktop / IDE) can seamlessly take over development from this Antigravity session.

## 1. Project Location & Current State

- **Staging Root**: `work/v286` (from v2.8.5; original project unchanged)
- **Current Version**: **v2.8.6** (`manifest.json` `"Version": 30`)
- **Latest Release Package**: `Minimal_Tactical_HUD_v2.8.6.zip`
- **Build Output**: `data/9ba626afa44a3aa3.patch_0` + `.gpu_resources` + `.stream`
- **Validation**: run `python audit_v22.py` and `python ../check.py v286` after building. In game change the MG speed and both AC-8 selectors independently before firing.

## 2. Recent Version History (v2.0 -> v2.8.6)

v2.8.6: Machine guns and GL-28 display measured RPM, not inferred rounds per minute. AC-8 uses the left ammo setting as the main label and the trigger setting as a smaller icon. Display changes only; no additional network polling.

v2.8.5: Use known game IDs before ambiguous names, sequences and build-dependent types. Resolve once per local stratagem per update. Orbital Confetti, Walking Smoke, SEAF Artillery and SSSD Delivery have custom symbols. Preserve the MS-11 handheld state and the separate targeting and blast data.

v2.8.4: Local Solo Silo targeting remote (`913cc553` / `bsb6dbb`, equipment model `2df871f15eaf91d9`) uses a one-cell HUD display without modifying raw ammunition or the trajectory input. The display shows a fixed 1 while the remote is held, not a live missile counter.

v2.8.3: `EagleCAS` and type 33 now resolve to the strafing icon, consistent with the existing blast definitions. Exact catalog sequences distinguish strafing (`wdd`) from airstrike (`wdsd`) in both HUD slots and held stratagems.

v2.8.2: Removed the custom module panel, its launcher, and eight dedicated icons. The nine native settings pages use their existing option IDs and callbacks. The v2.8.1 weapon decoder is unchanged.

v2.8.1: `weapon_state.lua` narrows tactical belt identification to the local C4 remote before considering ordinary weapons. A confirmed belt binding can exclude a stowed remote from a different support slot. Only `ozvglfc` determines C4 mode; no trigger, pack-count or cached-mode fallback. Initial support reads retry briefly. `main.lua` supplies Chinese and English labels. The module panel and canvas count are unchanged.

v2.8.0: `minimal_hud.modules` contains one temporary launcher. Its panel reuses `field_3d` only while the native MDL settings menu is open. The original 104 IDs remain authoritative. With no selected group but an identifiable panel generation, use the middle button instead of left-click; if pointer input is unavailable use the numbered shortcuts. Missing visibility or ambiguous context keeps the native pages available.

v2.7.4: Keep Hub inventory entity IDs separate from locally owned GameSession IDs. Verify direct type hints or classify progressively, match chamber and shared pools, keep classification across throwables and clear selector samples on weapon switch. Read modes independently of 3D world availability. Draw a dash rather than a false single-shot icon if unresolved. Look for `[minimal_hud] wm` in MDL.log for rate-limited diagnostics.

v2.7.3: Merge target shapes and text on layer 24 to stay within MDL3's 16-canvas limit. Restore armor-only hits, stabilize Q mark and combat health precedence, and retry missing Data Hub subscriptions and interrupted target draws. No new world scans.

v2.7.2: Share one local object list between pack and weapon matching. Preserve individual samples through short read gaps only within the same validated binding, never assume railgun safety. Reuse the existing static reload catalog.

v2.7.1: Prefer a validated local object matching the equipped entity. Support sidearms without a carry field, discard stale modes, retry unavailable type metadata and interrupted icon draws. Preserve the v2.7 weapon and stratagem tables.

- **v2.0**: Adapted for Helldivers 2 Update 8.0.0 / Patch 12.08 (`MDL3-3.0.0-dev.67-preview-Data-Hub-0.7.0`) — added `D.marks()`, `entity_zone_damaged`, `D.entities()` (`field_hud.lua` for friendly sentries/emplacements/parked vehicles & hostile turrets).
- **v2.1 / v2.2**: Integrated 3D ballistic trajectory arc & ground blast radius decals (`blast_assets.lua`, `blast_core.lua`, `blast_battle.lua`, `blast_adapter.lua`), fixed Breacher / Sterilizer icons, set clean cool-white default styling, added recent weapons (e.g., MGX-42, SG-97).
- **v2.3**: First-reload Layer-11 animation sync (`reload_rigs.lua`), fixed Dec 8 Tactical Belt `slot_1c` / `slot_20` linking between C4 remote & B/MD C4 Pack, unified backpack-fed / belt-fed / C4 ammo cells onto the center curved arc.
- **v2.4**: Added top navigation compass bar (`compass.lua`) showing Primary/Secondary objectives, Extraction, clustered Enemy Outposts, squad pins, distances, edge overflow arrows, and `DONE` flashes — using **125 official in-game HD2 sprites** (`gm_*`, `wk_*`, `pack_supply`, zero custom `cmp_*` icons).
- **v2.5**: Added native-style in-game 3rd-person / hipfire sniper reticle (`sniper_reticle.lua`) for crosshair-less sniper rifles (`APW-1`, `AMW-20`, `R-40 Sightliner`, `PLAS-39 Accelerator`) + optional marksman rifles (`R-72`, `R-63CS`, `R-63`, `R-2`, `R-2124`, `R-6`, `R-4`, `R/40-K`), with dual-reticle muzzle-sway (`aim.screen`), `user_settings.config` color/outline sync, and FOV + head-proximity scope auto-hide (`supply_3d.get_camera_fov`).

- **v2.6** (2026-12-12): Guests and unknown roles only enumerate locally owned objects in blast/trajectory modules. The old `bl_gsafe` preference is ignored. Only a confirmed host can fetch other peers, check borrowed equipment on demand, read team map pins (`cmp_team_pins`) or use the live C4 network-position fallback. Local pins (`cmp_pins`), world detection and squad direction indicators are independent. `bl_net_stats` is opt-in; guest blast logs should show `remote=0`. Expect reduced previews of squad actions. Validate as a guest for at least two 25-minute missions and test host migration.

- **v2.6.1** (2026-12-14): Fixed an extra format placeholder in the shared sniper reticle cache key that stopped drawing before the first canvas command. Commit the key only after rendering succeeds, clear stale output when weapon state is hidden, and report a caught draw failure once. Guest restrictions and settings keys are unchanged.

## 3. Source Architecture (`src/` — 20 Lua Modules)

| File | Module Name | Role |
|---|---|---|
| `src/main.lua` | `mods/minimal_hud/main` (Entry) | Canvas lifecycle (`LAYER` / `CANVAS_NAMES`), Mod Options (`minimal_hud.*`), `frame()` loop, `reset_mission_state()`, `shutdown()` |
| `src/i18n.lua` | `mods/minimal_hud/i18n` | Bilingual ZH/EN helper |
| `src/stamina.lua` | `mods/minimal_hud/stamina` | Stamina reader |
| `src/stratagems.lua` | `mods/minimal_hud/stratagems` | Loadout/Resupply stratagem cooldowns & held stratagem ball detector |
| `src/reload_rigs.lua` | `mods/minimal_hud/reload_rigs` | Full weapon network catalog & measured reload animation rig clip lengths |
| `src/weapon_state.lua` | `mods/minimal_hud/weapon_state` | Weapon mode decoder, live reload sync, C4 tactical belt linking, arc evaluation |
| `src/supply_3d.lua` | `mods/minimal_hud/supply_3d` | 3D world-space pickups, `project_world()`, `get_camera_fov()` |
| `src/vehicle_hud.lua` | `mods/minimal_hud/vehicle_hud` | Mech / FRV / Bastion Tank / Emplacement HUD |
| `src/grenade_id.lua` | `mods/minimal_hud/grenade_id` | Auto grenade/throwable icon detector |
| `src/waypoint_tether.lua` | `mods/minimal_hud/waypoint_tether` | 3D map-pin waypoint tether |
| `src/target_hud.lua` | `mods/minimal_hud/target_hud` | Tiered enemy HP bars, Q-marks, armor/limb zone sub-bars |
| `src/field_hud.lua` | `mods/minimal_hud/field_hud` | World-space friendly sentries/vehicles & hostile turret warnings |
| `src/compass.lua` | `mods/minimal_hud/compass` | Top navigation compass bar (Host GameSession + Guest unit scan) |
| `src/sniper_reticle.lua` | `mods/minimal_hud/sniper_reticle` | Sniper 3rd-person / hipfire reticle & scope FOV/head auto-hide |
| `src/blast_*.lua` | `mods/minimal_hud/blast_*` | Ballistic trajectory prediction, hazard & blast decals |
| `src/net_scope.lua` | `mods/minimal_hud/net_scope` | Shared role check, owner-list permission and session/peer changes |

## 4. Build, Packaging & Verification Commands

Run from `E:\HD2 Mods\Minimal_Tactical_HUD`:

```powershell
# 1. Repack existing assets/img + assets/decal + src/*.lua into patch_0 & ZIP
python build_mod.py --pack-only --zip

# 2. Run static Lua syntax, delimiter, local-budget, texture hash & ZIP integrity audit
python audit_v22.py
```

Note on showcase posters:
- Poster generation script (used for v2.4): `C:\Users\77\.gemini\antigravity\brain\afdd0a3d-8b9d-42f0-8fc8-19c44f0c2140\scratch\make_showcase_v24.py`

## 5. Hard Constraints (Do Not Break)

1. **Lua 5.1 / LuaJIT Compatibility**:
   - No Lua 5.2+ syntax (`//`, `goto`, `::label::`, bitwise operators).
   - Strict **200 local variables** limit per function/chunk (`main.lua frame()..EOF` is currently `105/200`; keep new features inside separate modules!).
2. **Entry Header Rule (`build_mod.py`)**:
   - Only `src/main.lua` starts with `-- HD2-Addon: mods/minimal_hud/main`.
   - Helper modules MUST NOT start with `-- HD2-Addon:`.
   - Zero `mods/hd2demo/` references anywhere in `src/*.lua`.
3. **Icon Packing Rule (`is_stratagem_icon()` in `build_mod.py`)**:
   - Stratagem icons automatically generate 16 vertical slices (`_s1.._s16`). Non-stratagem icons (`mode_*`, `ui_*`, `nadev_*`, `gm_*`, `wk_*`, `pack_*`, `stim`) are excluded and packed as single UI textures.
   - User preference from v2.4: compass objective icons MUST use official in-game `gm_*`/`wk_*`/`pack_*` icons, never self-created `cmp_*.png`.
4. **Update `audit_v22.py`** whenever bumping `manifest.json` `Version` or `ZIP_PATH`.

## 6. Reference Mods & SDK Docs Available Locally

- **HD2 Data Hub 0.7.0 Docs**: `E:\HD2 Mods\MDL3-3.0.0-dev.67-preview-Data-Hub-0.7.0_b929cb0dd941\For Modder\`
  - `hd2data_field_reference_v0_7_0.md`
  - `HD2Data_API_zh_en.md`
  - `MDL3_GUI_API_zh.md`
  - `MDL3_AUDIO_API_zh.md`
- **HUDdle 0.8.0 Reference**: `E:\HD2 Mods\HUDdle 0.8.0_a03f5751a2b0`
- **Previous Session Transcript (if full context is needed)**:
  - `C:\Users\77\.gemini\antigravity\brain\afdd0a3d-8b9d-42f0-8fc8-19c44f0c2140\.system_generated\logs\transcript.jsonl`
  - `C:\Users\77\.gemini\antigravity\brain\afdd0a3d-8b9d-42f0-8fc8-19c44f0c2140\.system_generated\logs\transcript_full.jsonl`
