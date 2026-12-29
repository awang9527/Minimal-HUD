"""Static syntax, local-variable budget, texture hash, GPU slice & ZIP integrity auditor."""
import json
import pathlib
import re
import struct
import zipfile
from PIL import Image

root = pathlib.Path(__file__).resolve().parent.parent
mf = json.loads((root / 'manifest.json').read_text(encoding='utf-8'))
m_ver = re.search(r'v(\d+\.\d+(?:\.\d+)?)', mf.get('Name', ''))
release_tag = f'v{m_ver.group(1)}' if m_ver else f"ver{mf['Version']}"

zpath = root / 'outputs' / f'Minimal_Tactical_HUD_{release_tag}.zip'
patch_path = root / 'build' / 'data' / '9ba626afa44a3aa3.patch_0'

print('Manifest:', mf['Name'], 'Version:', mf['Version'])
assert isinstance(mf['Version'], int) and mf['Version'] >= 30, f"Unexpected manifest Version: {mf['Version']}"

with zipfile.ZipFile(zpath) as zf:
    bad = zf.testzip()
    assert bad is None, f'Corrupt zip entry: {bad}'
    assert json.loads(zf.read('manifest.json')) == mf
    assert zf.read('data/' + patch_path.name) == patch_path.read_bytes()
    gpu = zf.read('data/' + patch_path.name + '.gpu_resources')
    for info in zf.infolist():
        print(f'  zip: {info.filename:45s} {info.file_size:>10} bytes')

raw = patch_path.read_bytes()
magic, nt, cnt = struct.unpack_from('<III', raw, 0)
pos = 72 + 32 * nt
packed_tex = set()
texture_offsets = {}
packed_lua = set()
TEX_TYPE = 0xCD4238C6A0C69E32
LUA_TYPE = 0xA14E8DFA2CD117E2
for i in range(cnt):
    name, kind, off, _u1, goff, _u2, _u3, dlen, _u4, glen, _al, _gal, idx = struct.unpack_from('<7Q6I', raw, pos + i * 80)
    if kind == TEX_TYPE:
        packed_tex.add(f'{name:016x}')
        texture_offsets[f'{name:016x}'] = goff
    elif kind == LUA_TYPE:
        packed_lua.add(f'{name:016x}')

# Verify all 53 decal hex IDs in blast_assets.lua exist in packed_tex
assets_txt = (root / 'src' / 'blast_assets.lua').read_text(encoding='utf-8')
needed_decals = sorted(set(re.findall(r"'([0-9a-f]{16})'", assets_txt)))
missing_decals = [h for h in needed_decals if h not in packed_tex]
print(f'Decal verification: {len(needed_decals)} referenced in blast_assets.lua, missing={missing_decals}')
assert not missing_decals, f'Missing decals in patch_0: {missing_decals}'

# Check all Lua modules
src_dir = root / 'src'
for fp in sorted(src_dir.glob('*.lua')):
    txt = fp.read_text(encoding='utf-8')
    assert (txt.startswith('-- HD2-Addon:') == (fp.name == 'main.lua')), fp.name
    assert 'mods/hd2demo/' not in txt, f'Leftover mods/hd2demo/ ref in {fp.name}'

    cleaned = re.sub(r'--\[=*\[.*?\]=*\]', '', txt, flags=re.S)
    cleaned = re.sub(r'--[^\n]*', '', cleaned)
    cleaned = re.sub(r'"(?:\\.|[^"\\])*"|\'(?:\\.|[^\'\\])*\'', '""', cleaned)
    cleaned = re.sub(r'\[=*\[.*?\]=*\]', '""', cleaned, flags=re.S)

    opens = len(re.findall(r'\b(?:function|if|for|while|repeat)\b', cleaned))
    standalone_do = len(re.findall(r'(?:^|[;\n])\s*do\b', cleaned))
    opens += standalone_do
    ends = len(re.findall(r'\bend\b', cleaned))
    untils = len(re.findall(r'\buntil\b', cleaned))
    bad_ops = re.findall(r'//|::\w+::|\bgoto\b', cleaned)
    top_locals = len(re.findall(r'^local\s+', txt, flags=re.M))

    p_bal = cleaned.count('(') - cleaned.count(')')
    b_bal = cleaned.count('[') - cleaned.count(']')
    c_bal = cleaned.count('{') - cleaned.count('}')

    print(
        f'  lua: {fp.name:20s} lines={len(txt.splitlines()):4d} '
        f'top_loc={top_locals:3d} blk={opens}/{ends + untils} '
        f'bal=({p_bal},{b_bal},{c_bal}) bad={bad_ops}'
    )
    assert not bad_ops, f'Lua 5.2+ syntax in {fp.name}: {bad_ops}'
    assert 'game_object_fields' not in cleaned, f'Unsafe crashing API GameSession.game_object_fields found in {fp.name}!'
    assert opens == ends + untils, f'Block mismatch in {fp.name}: opens={opens} vs ends+until={ends + untils}'
    assert p_bal == 0 and b_bal == 0 and c_bal == 0, f'Delimiter imbalance in {fp.name}: {(p_bal, b_bal, c_bal)}'
    assert top_locals < 180, f'Too many top-level locals in {fp.name}: {top_locals}'

cmp_lua_txt = (src_dir / 'compass.lua').read_text(encoding='utf-8')
cmp_slugs = sorted(set(re.findall(r"'((?:gm_|wk_|pack_)[a-z0-9_]+)'", cmp_lua_txt)))


def rhash(name: str) -> str:
    data = name.encode('utf-8')
    mask, mix = (1 << 64) - 1, 0xC6A4A7935BD1E995
    v = len(data) * mix & mask
    end = len(data) // 8 * 8
    for (w,) in struct.iter_unpack('<Q', data[:end]):
        w = w * mix & mask
        w ^= w >> 47
        v = (v ^ (w * mix & mask)) * mix & mask
    if data[end:]:
        v = (v ^ int.from_bytes(data[end:], 'little')) * mix & mask
    v ^= v >> 47
    v = v * mix & mask
    return f'{(v ^ (v >> 47)):016x}'


missing_cmp = [s for s in cmp_slugs if rhash('mods/minimal_hud/img/' + s + '/tex') not in packed_tex]
leftover_cmp = [p.name for p in (root / 'assets' / 'img').glob('cmp_*.png')]
print(f'Official compass icons verified: {len(cmp_slugs)}, missing={missing_cmp}, leftover_custom={leftover_cmp}')
assert not missing_cmp, f'Missing compass icons in patch_0: {missing_cmp}'
assert not leftover_cmp, f'Leftover custom cmp_* icons: {leftover_cmp}'
assert rhash('mods/minimal_hud/holo_anchor') in packed_lua, 'Missing holo_anchor Lua module in patch_0!'
assert rhash('mods/minimal_hud/net_scope') in packed_lua, 'Missing net_scope Lua module in patch_0!'
assert rhash('mods/minimal_hud/module_menu') not in packed_lua
assert not any(token in raw for token in (b'module_menu', b'open_modules', b'minimal_hud.modules', b'ui_menu_'))
for icon in ('scope', 'compass', 'curve', 'pin', 'target', 'supply', 'sentry', 'mech'):
    assert rhash('mods/minimal_hud/img/ui_menu_' + icon + '/tex') not in packed_tex, icon
assert rhash('mods/minimal_hud/compass') in packed_lua, 'Missing compass Lua module in patch_0!'
assert rhash('mods/minimal_hud/sniper_reticle') in packed_lua, 'Missing sniper_reticle Lua module in patch_0!'
for ret_slug in ('ui_ret_dot', 'ui_ret_dot_bg', 'ui_ret_ring', 'ui_ret_ring_bg'):
    assert rhash('mods/minimal_hud/img/' + ret_slug + '/tex') in packed_tex, f'Missing reticle texture: {ret_slug}'

for check_fn in ('main.lua', 'compass.lua', 'sniper_reticle.lua'):
    t = (src_dir / check_fn).read_text(encoding='utf-8')
    if check_fn == 'main.lua':
        tail = t[t.find('local function frame('):]
        locs = len(re.findall(r'\blocal\b', tail))
        print(f'  budget check main.lua frame()..EOF locals={locs}/200')
        assert locs < 160, f'frame() local count too close to 200: {locs}'
    elif check_fn == 'compass.lua':
        for fname in ('step_unit_scan', 'step_unit_states', 'step_unit_rules', 'step_sessions_and_pins', 'collect_markers', 'draw_shapes', 'draw_ui', 'render', 'step_body'):
            m_fn = re.search(rf'local function {fname}\b(.*?)\n    end', t, flags=re.S)
            if m_fn:
                locs = len(re.findall(r'\blocal\b', m_fn.group(1)))
                print(f'  budget check compass.lua {fname}() locals={locs}/200')
                assert locs < 100, f'{fname}() local count high: {locs}'
    elif check_fn == 'sniper_reticle.lua':
        for fname in ('step', 'update_scope_gate', 'resolve_colors'):
            m_fn = re.search(rf'local function {fname}\b(.*?)\n    end', t, flags=re.S)
            if m_fn:
                locs = len(re.findall(r'\blocal\b', m_fn.group(1)))
                print(f'  budget check sniper_reticle.lua {fname}() locals={locs}/200')
                assert locs < 80, f'{fname}() local count high: {locs}'

slugs = set(re.findall(r"'(mode_\w+)'", (root / 'src/weapon_state.lua').read_text(encoding='utf-8')))
assert len(slugs) >= 30
for slug in slugs:
    assert rhash('mods/minimal_hud/img/' + slug + '/tex') in packed_tex, slug

sg_source = (src_dir / 'stratagems.lua').read_text(encoding='utf-8')
icons = set(re.findall(r"\['([a-z0-9_]+)'\]\s*=", sg_source.split('local SG_NAMES = {')[1].split('\n}')[0]))
orbital_pixels = set()
for icon in sorted(icons):
    base = Image.open(root / 'assets' / 'img' / (icon + '.png')).convert('RGBA')
    assert base.getbbox(), icon
    scaled = base.resize((64, 64), Image.LANCZOS)
    if icon.startswith('orbital_'):
        orbital_pixels.add(scaled.getchannel('A').tobytes())
    for index in range(17):
        texture = icon if not index else f'{icon}_s{index}'
        offset = texture_offsets[rhash(f'mods/minimal_hud/img/{texture}/tex')]
        top = 64 - index * 4
        expected = (base if not index else scaled.crop((0, top, 64, top + 4))).tobytes()
        assert gpu[offset:offset + len(expected)] == expected, texture
assert len(orbital_pixels) == 15
assert {'eagle_strafing_run', 'eagle_airstrike', 'solo_silo'} <= icons
print(f'ALL {release_tag} AUDITS PASSED!', len(slugs), 'mode textures,', len(icons), 'icons,', len(icons) * 16, 'cooldown slices')
