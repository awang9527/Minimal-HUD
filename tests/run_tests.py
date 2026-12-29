"""Run the full Lua 5.1 + LuaJIT 2.1 regression probe suite for Minimal Tactical HUD."""
import argparse
import importlib
import json
import os
import pathlib
import re
import struct
import sys
import zipfile

REPO_ROOT = pathlib.Path(__file__).resolve().parent.parent
PROBES_DIR = REPO_ROOT / 'tests' / 'probes'
FIXTURES_DIR = REPO_ROOT / 'tests' / 'fixtures'

for candidate in (
    REPO_ROOT / 'tools' / 'lua-runtime',
    pathlib.Path(r'C:\Users\77\Documents\Codex\2026-12-11\thread-01a263e2-ef66-7a83-8822-b7167d304b33\work\lua-runtime'),
):
    if candidate.exists() and str(candidate) not in sys.path:
        sys.path.insert(0, str(candidate))

ALL_PROBES = [
    'blast_controller_probe.lua',
    'perf_probe.lua',
    'hud_fade_probe.lua',
    'hdr_perf3d_probe.lua',
    'holo_3d_probe.lua',
    'v290_features_probe.lua',
    'support_modes_probe.lua',
    'orbital_probe.lua',
    'silo_probe.lua',
    'eagle_probe.lua',
    'support_probe.lua',
    'native_settings_probe.lua',
    'inventory_probe.lua',
    'canvas_probe.lua',
    'target_probe.lua',
    'continuity_probe.lua',
    'mode_probe.lua',
    'reticle_probe.lua',
    'probe.lua',
]

RETICLE_PREFIX_PROBES = {
    'hud_fade_probe.lua',
    'hdr_perf3d_probe.lua',
    'holo_3d_probe.lua',
    'canvas_probe.lua',
    'target_probe.lua',
    'native_settings_probe.lua',
    'eagle_probe.lua',
    'orbital_probe.lua',
}

DUMP_PROBES = {
    'v290_features_probe.lua',
    'mode_probe.lua',
    'continuity_probe.lua',
    'inventory_probe.lua',
    'support_probe.lua',
    'silo_probe.lua',
    'support_modes_probe.lua',
}


def resolve_types_dump() -> pathlib.Path:
    live = pathlib.Path(os.environ.get('APPDATA', ''), 'Arrowhead/Helldivers2/minimal_hud_types.txt')
    if live.exists():
        return live
    fixture = FIXTURES_DIR / 'minimal_hud_types.txt'
    if fixture.exists():
        return fixture
    raise SystemExit(f'Missing minimal_hud_types.txt in both {live} and {fixture}')


def verify_zip_matches_sources(sources: dict, mf: dict) -> None:
    m_ver = re.search(r'v(\d+\.\d+(?:\.\d+)?)', mf.get('Name', ''))
    tag = f'v{m_ver.group(1)}' if m_ver else f"ver{mf['Version']}"
    zpath = REPO_ROOT / 'outputs' / f'Minimal_Tactical_HUD_{tag}.zip'
    with zipfile.ZipFile(zpath) as package:
        assert not package.testzip(), f'Corrupt zip: {zpath}'
        assert json.loads(package.read('manifest.json'))['Version'] == mf['Version']
        raw = package.read('data/9ba626afa44a3aa3.patch_0')
        _, types, total = struct.unpack_from('<III', raw)
        modules = []
        for idx in range(total):
            _, kind, start = struct.unpack_from('<QQQ', raw, 72 + 32 * types + 80 * idx)
            if kind == 0xA14E8DFA2CD117E2:
                length, marker = struct.unpack_from('<II', raw, start)
                assert marker == 2
                modules.append(raw[start + 8:start + 8 + length])
        assert len(sources) == len(modules) and sorted(sources.values()) == sorted(modules), (
            f'ZIP Lua payload out of sync with src/ (src={len(sources)}, zip={len(modules)}). '
            'Run `python scripts/build_mod.py --pack-only --zip` first.'
        )
    print(f'[OK] ZIP verified against src/: {zpath.name} ({len(modules)} Lua modules)')


def main() -> int:
    ap = argparse.ArgumentParser(description='Run Minimal Tactical HUD Lua 5.1 / LuaJIT regression suite')
    ap.add_argument('--skip-zip', action='store_true', help='Skip verifying outputs/*.zip against src/')
    ap.add_argument('--runtime', choices=['all', 'lua51', 'luajit21'], default='all')
    ap.add_argument('--probe', help='Run only probes whose filename contains this substring')
    args = ap.parse_args()

    mf = json.loads((REPO_ROOT / 'manifest.json').read_bytes())
    version = mf['Version']
    sources = {p.stem: p.read_bytes() for p in sorted((REPO_ROOT / 'src').glob('*.lua'))}

    if not args.skip_zip:
        verify_zip_matches_sources(sources, mf)

    runtimes = ['lua51', 'luajit21'] if args.runtime == 'all' else [args.runtime]
    probes = [p for p in ALL_PROBES if not args.probe or args.probe in p]
    if not probes:
        raise SystemExit(f'No probes matched --probe={args.probe!r}')

    dump_text = resolve_types_dump().read_text(encoding='utf-8')
    reticle_prefix = (PROBES_DIR / 'reticle_probe.lua').read_bytes().split(b"require('mods/minimal_hud/main')")[0]
    mode_prefix = (PROBES_DIR / 'mode_probe.lua').read_bytes().split(b'local active = equip')[0]

    passed = 0
    for runtime in runtimes:
        mod = importlib.import_module('lupa.' + runtime)
        for probe in probes:
            lua = mod.LuaRuntime(unpack_returned_tuples=True)
            for name, source in sources.items():
                lua.globals().package.preload['mods/minimal_hud/' + name] = lua.compile(source, name=name + '.lua')
            lua.globals().baseline = False
            lua.globals().lite = False
            lua.globals().full = False
            script = (PROBES_DIR / probe).read_bytes()
            if probe in RETICLE_PREFIX_PROBES:
                script = reticle_prefix + script
                lua.globals().original = False
            elif probe in DUMP_PROBES:
                lua.globals().dump = dump_text
                if probe != 'mode_probe.lua':
                    script = mode_prefix + script
                script = reticle_prefix + script
                lua.globals().original = False
                lua.globals().separate_ids = version >= 23
                lua.globals().support_priority = version >= 30
            result = lua.execute(script, name=probe)
            print(f'[{runtime:8s}] {probe:26s} -> {result}')
            passed += 1

    print(f'ALL REGRESSION PROBES PASSED ({passed} runs across {runtimes})!')
    return 0


if __name__ == '__main__':
    sys.exit(main())
