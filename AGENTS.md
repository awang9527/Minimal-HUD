# AGENTS.md — Minimal Tactical HUD Multi-Agent Collaboration Guide

This repository is the **single source of truth** for `Minimal Tactical HUD` (Helldivers 2 MDL3 / Data Hub Lua mod), organized for collaborative development across **Antigravity (Orchestrator)**, **Codex**, and **DSH**.

## 1. Repository Layout

- `src/` — Active Lua 5.1 / LuaJIT source modules (19 files, `src/main.lua` is the sole `-- HD2-Addon:` entry).
- `assets/img/` & `assets/decal/` — Source PNG icons & 64-bit hex terrain decals.
- `manifest.json` — Mod version metadata (`Name` contains `vX.Y.Z`, `Version` integer monotonically increments).
- `scripts/build_mod.py` — Packs `src/` + `assets/` into `build/data/9ba626afa44a3aa3.patch_0*` and `outputs/Minimal_Tactical_HUD_v<ver>.zip`.
- `scripts/audit.py` — Static Lua 5.1 syntax/delimiter/local-budget auditor + texture hash / 16-slice GPU pixel verification + ZIP check.
- `tests/run_tests.py` + `tests/probes/` — Full Lua 5.1 & LuaJIT 2.1 regression probe suite (uses `tools/lua-runtime/`).
- `docs/` — Handoff notes and release checklists.
- `archive/` — Gitignored historical backups (`v26`–`v286` legacy folders). **Do not edit files in `archive/`.**

## 2. Standard Dev / Verify Workflow

Always run from the repository root (`G:\workspace unit\Minimal-HUD`):

```powershell
# 1. Build patch archive & release ZIP
python scripts/build_mod.py --pack-only --zip

# 2. Run static syntax, local-budget, texture & ZIP audit
python scripts/audit.py

# 3. Run full Lua 5.1 + LuaJIT 2.1 regression suite
python tests/run_tests.py
```

Fast iteration during coding (before repacking ZIP):
```powershell
python tests/run_tests.py --skip-zip
python tests/run_tests.py --skip-zip --probe support_modes
```

## 3. Hard Technical Constraints (Never Break)

1. **Lua 5.1 / LuaJIT Compatibility**:
   - No Lua 5.2+ syntax (`//`, `goto`, `::label::`, bitwise operators).
   - Strict **200 local variables** limit per function/chunk (`main.lua frame()..EOF` must stay `< 160`; keep new features in dedicated submodules under `src/`).
2. **MDL3 16-Canvas Hard Limit**:
   - `CANVAS_NAMES` in `src/main.lua` is currently at **16/16 canvases**. Do NOT allocate a 17th canvas; share/merge layers if adding new draw elements.
3. **Entry Header & Clean Namespace**:
   - Only `src/main.lua` may start with `-- HD2-Addon: mods/minimal_hud/main`.
   - Helper modules MUST NOT start with `-- HD2-Addon:`.
   - Zero `mods/hd2demo/` references anywhere in `src/`.
4. **Guest / Network Safety**:
   - Guests and unknown roles must only enumerate locally owned objects (`net_scope.lua`); never introduce unguarded remote GameSession enumeration.
5. **Icon Packing Rules**:
   - Stratagem icons automatically generate 16 vertical cooldown strips (`_s1.._s16`).
   - Compass icons must use official `gm_*`, `wk_*`, or `pack_*` sprites (never custom `cmp_*`).
6. **Version Bumps**:
   - When cutting a release, update `VERSION` in `src/main.lua` and `Name` / `Version` / `Description` in `manifest.json`, then run all three verification commands and tag the commit (`git tag vX.Y.Z`).
