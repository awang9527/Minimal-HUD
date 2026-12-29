"""Minimal Tactical HUD - Asset Extractor, Custom Icon Generator & MDL3 Patch Packager."""
import argparse
import json
import math
import pathlib
import re
import struct
import sys
import zipfile
from PIL import Image, ImageDraw

LUA_TYPE = 0xA14E8DFA2CD117E2
ARCHIVE = '9ba626afa44a3aa3.patch_0'
GUI_MATERIAL = {0x00: 0x120, 0x04: 1, 0x08: 0x18, 0x0C: 0x7C, 0x40: 1, 0x80: 0xBA25DE35, 0x88: 0x3AA8B87E}
GUI_TEXTURE_AT = 0x8C
MAX_SIDE = 4096
SG_SLICES = 16

MOD_ROOT = pathlib.Path(__file__).resolve().parent.parent
SRC_DIR = MOD_ROOT / 'src'
IMG_DIR = MOD_ROOT / 'assets' / 'img'
DECAL_DIR = MOD_ROOT / 'assets' / 'decal'
DATA_DIR = MOD_ROOT / 'build' / 'data'
OUTPUTS_DIR = MOD_ROOT / 'outputs'

REF_PATCH = pathlib.Path(r'E:\HD2 Mods\Pixel_Tactical_HUD_AmmoBar\orig_base\9ba626afa44a3aa3.patch_0')
REF_GPU = pathlib.Path(r'E:\HD2 Mods\Pixel_Tactical_HUD_AmmoBar\data\9ba626afa44a3aa3.patch_0.gpu_resources')
REF_HUD_LUA = pathlib.Path(r'E:\HD2 Mods\Pixel_Tactical_HUD_AmmoBar\src\mods__hd2demo__ds2_hud.lua')

LUA_MODULES = [
    ('src/main.lua', 'mods/minimal_hud/main', True),
    ('src/i18n.lua', 'mods/minimal_hud/i18n', False),
    ('src/stamina.lua', 'mods/minimal_hud/stamina', False),
    ('src/stratagems.lua', 'mods/minimal_hud/stratagems', False),
    ('src/reload_rigs.lua', 'mods/minimal_hud/reload_rigs', False),
    ('src/reload_stages.lua', 'mods/minimal_hud/reload_stages', False),
    ('src/presets.lua', 'mods/minimal_hud/presets', False),
    ('src/hud_fade.lua', 'mods/minimal_hud/hud_fade', False),
    ('src/hdr_ink.lua', 'mods/minimal_hud/hdr_ink', False),
    ('src/hub_guard.lua', 'mods/minimal_hud/hub_guard', False),
    ('src/weapon_state.lua', 'mods/minimal_hud/weapon_state', False),
    ('src/holo_anchor.lua', 'mods/minimal_hud/holo_anchor', False),
    ('src/supply_3d.lua', 'mods/minimal_hud/supply_3d', False),
    ('src/vehicle_hud.lua', 'mods/minimal_hud/vehicle_hud', False),
    ('src/grenade_id.lua', 'mods/minimal_hud/grenade_id', False),
    ('src/waypoint_tether.lua', 'mods/minimal_hud/waypoint_tether', False),
    ('src/target_hud.lua', 'mods/minimal_hud/target_hud', False),
    ('src/field_hud.lua', 'mods/minimal_hud/field_hud', False),
    ('src/compass.lua', 'mods/minimal_hud/compass', False),
    ('src/net_scope.lua', 'mods/minimal_hud/net_scope', False),
    ('src/sniper_reticle.lua', 'mods/minimal_hud/sniper_reticle', False),
    ('src/blast_assets.lua', 'mods/minimal_hud/blast_assets', False),
    ('src/blast_core.lua', 'mods/minimal_hud/blast_core', False),
    ('src/blast_battle.lua', 'mods/minimal_hud/blast_battle', False),
    ('src/blast_adapter.lua', 'mods/minimal_hud/blast_adapter', False),
]


def resolve_release_zip_path() -> pathlib.Path:
    manifest = MOD_ROOT / 'manifest.json'
    if not manifest.exists():
        raise SystemExit(f'Missing manifest.json at {manifest}')
    mf = json.loads(manifest.read_text(encoding='utf-8'))
    m = re.search(r'v(\d+\.\d+(?:\.\d+)?)', mf.get('Name', ''))
    tag = f'v{m.group(1)}' if m else f"ver{mf.get('Version', 'unknown')}"
    return OUTPUTS_DIR / f'Minimal_Tactical_HUD_{tag}.zip'


def resource_hash(name: str) -> int:
    """Seed-zero MurmurHash64A of a Stingray resource name."""
    data = name.encode('utf-8')
    mask, mix = (1 << 64) - 1, 0xC6A4A7935BD1E995
    value = len(data) * mix & mask
    end = len(data) // 8 * 8
    for (word,) in struct.iter_unpack('<Q', data[:end]):
        word = word * mix & mask
        word ^= word >> 47
        value = (value ^ (word * mix & mask)) * mix & mask
    if data[end:]:
        value = (value ^ int.from_bytes(data[end:], 'little')) * mix & mask
    value ^= value >> 47
    value = value * mix & mask
    return value ^ (value >> 47)


TEXTURE_TYPE = resource_hash('texture')
MATERIAL_TYPE = resource_hash('material')


def required_extracted_slugs() -> list:
    """Collect the exact deduplicated set of stratagem, weapon-mode, and pickup icon slugs."""
    if not REF_HUD_LUA.exists():
        raise SystemExit(f'Reference Lua not found: {REF_HUD_LUA}')
    lines = REF_HUD_LUA.read_text(encoding='utf-8').splitlines()
    sg_block = '\n'.join(lines[5641:5817])
    sg_slugs = set(re.findall(r"=\s*'([a-z0-9_]+)'", sg_block))
    sg_slugs.add('_unknown')
    wm_block = '\n'.join(lines[6440:6496])
    wm_slugs = set(re.findall(r"'(mode_[a-z0-9_]+)'", wm_block))
    nade_block = '\n'.join(lines[88:115])
    nade_slugs = set(re.findall(r"'(nadev_[a-z0-9_]+)'", nade_block))
    pick_slugs = {'resupply', 'stim', 'nadev_g_frag', 'mode_auto'}
    return sorted(sg_slugs | wm_slugs | nade_slugs | pick_slugs)


def extract_reference_icons() -> int:
    """Extract only the needed verified icons from the reference orig_base archive."""
    if not REF_PATCH.exists() or not REF_GPU.exists():
        raise SystemExit(f'Reference archive missing: {REF_PATCH} / {REF_GPU}')
    raw = REF_PATCH.read_bytes()
    gpu = REF_GPU.read_bytes()
    magic, num_types, count = struct.unpack_from('<III', raw, 0)
    if magic != 0xF0000011:
        raise SystemExit(f'Unexpected reference archive magic: {hex(magic)}')
    pos = 72 + 32 * num_types
    mats, texs = {}, {}
    for i in range(count):
        name, kind, off, _u1, goff, _u2, _u3, dlen, _u4, glen, _al, _gal, _idx = struct.unpack_from('<7Q6I', raw, pos + i * 80)
        data = raw[off:off + dlen]
        if kind == MATERIAL_TYPE and len(data) >= 0x94:
            mats[name] = struct.unpack_from('<Q', data, 0x8C)[0]
        elif kind == TEXTURE_TYPE and len(data) >= 216:
            h, w = struct.unpack_from('<II', data, 192 + 12)
            texs[name] = (w, h, goff, glen)

    IMG_DIR.mkdir(parents=True, exist_ok=True)
    slugs = required_extracted_slugs()
    extracted = 0
    for slug in slugs:
        mh = resource_hash('mods/hd2demo/ds2_hud/img/' + slug)
        if mh not in mats:
            raise SystemExit(f'Missing material hash for icon slug: {slug}')
        th = mats[mh]
        if th not in texs:
            raise SystemExit(f'Missing texture hash {th:016x} for icon slug: {slug}')
        w, h, goff, glen = texs[th]
        mip0_len = w * h * 4
        if w <= 0 or h <= 0 or goff + mip0_len > len(gpu):
            raise SystemExit(f'Invalid texture dimensions/bounds for {slug}: {w}x{h}')
        im = Image.frombytes('RGBA', (w, h), gpu[goff:goff + mip0_len])
        if (w & (w - 1)) or (h & (h - 1)):
            tw = 1 << (w - 1).bit_length()
            th_pot = 1 << (h - 1).bit_length()
            canvas = Image.new('RGBA', (tw, th_pot), (0, 0, 0, 0))
            canvas.paste(im, ((tw - w) // 2, (th_pot - h) // 2))
            im = canvas
        im.save(IMG_DIR / f'{slug}.png')
        extracted += 1
    return extracted


def generate_custom_ui_icons(generated=None) -> int:
    """Generate crisp white anti-aliased custom UI icons matching the minimalist tactical aesthetic."""
    IMG_DIR.mkdir(parents=True, exist_ok=True)
    W_FILL = (255, 255, 255, 255)
    W_SOFT = (255, 255, 255, 232)
    CLR = (0, 0, 0, 0)

    def store(image: Image.Image, name: str) -> None:
        if generated is None:
            image.save(IMG_DIR / name)
        else:
            generated[IMG_DIR / name] = image

    def save_icon(im: Image.Image, name: str, rot: float = 0.0) -> None:
        if rot:
            im = im.rotate(rot, resample=Image.BICUBIC, expand=False)
        store(im.resize((64, 64), Image.LANCZOS), name)

    white, cut = W_FILL, CLR

    def poly(*points, ink=white):
        draw.polygon(points, fill=ink)

    def box(left, top, right, bottom, radius=0, ink=white):
        draw.rounded_rectangle((left, top, right, bottom), radius, fill=ink)

    def hole(left, top, right, bottom, radius=0):
        box(left, top, right, bottom, radius, cut)

    def disc(center, height, radius, ink=white):
        draw.ellipse((center-radius, height-radius, center+radius, height+radius), fill=ink)

    def plate(left, top, right, bottom, bevel, ink=white):
        poly(left+bevel, top, right-bevel, top, right, top+bevel, right, bottom-bevel,
             right-bevel, bottom, left+bevel, bottom, left, bottom-bevel, left, top+bevel, ink=ink)

    def save_mag(canvas, name, angle=0):
        if angle:
            canvas = canvas.rotate(angle, Image.BICUBIC)
        alpha = canvas.resize((64, 64), Image.LANCZOS).getchannel('A')
        output = Image.new('RGBA', alpha.size, white)
        output.putalpha(alpha)
        store(output, name)

    canvas = Image.new('RGBA', (256, 256), CLR)
    draw = ImageDraw.Draw(canvas)
    poly(46, 42, 144, 22, 157, 88, 179, 144, 212, 187, 115, 234, 76, 168, 55, 104)
    poly(45, 85, 166, 60, 170, 81, 48, 106, ink=cut)
    poly(74, 197, 202, 134, 211, 152, 83, 215, ink=cut)
    save_mag(canvas, 'ui_mag.png', 4)

    canvas = Image.new('RGBA', (256, 256), CLR)
    draw = ImageDraw.Draw(canvas)
    box(96, 45, 160, 202, 6)
    box(82, 183, 188, 215, 5)
    save_mag(canvas, 'ui_mag_pistol.png', 32)

    # 3) ui_mag_smg.png — Tall straight narrow stick SMG magazine
    im = Image.new('RGBA', (256, 256), CLR)
    d = ImageDraw.Draw(im)
    d.rounded_rectangle([100, 32, 156, 216], radius=5, fill=W_FILL)
    d.rectangle([112, 22, 144, 36], fill=W_SOFT)
    d.rounded_rectangle([92, 204, 164, 224], radius=5, fill=W_FILL)
    for ry in (66, 102, 138, 172):
        d.rectangle([108, ry, 148, ry + 8], fill=CLR)
    save_icon(im, 'ui_mag_smg.png', 10)

    canvas = Image.new('RGBA', (256, 256), CLR)
    draw = ImageDraw.Draw(canvas)
    box(95, 20, 161, 93, 5)
    disc(128, 146, 91)
    disc(128, 146, 54, cut)
    disc(128, 146, 25)
    save_mag(canvas, 'ui_mag_drum.png')

    canvas = Image.new('RGBA', (256, 256), CLR)
    draw = ImageDraw.Draw(canvas)
    for center, top in [(79, 25), (177, 45)]:
        box(center-38, top, center+38, top+117, 9)
        box(center-38, top+60, center+38, top+105)
        hole(center-40, top+105, center+40, top+120)
        box(center-38, top+127, center+38, top+169)
        box(center-43, top+159, center+43, top+180, 4)
    save_mag(canvas, 'ui_mag_shell.png', 12)

    canvas = Image.new('RGBA', (256, 256), CLR)
    draw = ImageDraw.Draw(canvas)
    plate(44, 25, 212, 231, 34)
    poly(126, 48, 174, 48, 135, 108, 185, 108, 95, 213, 118, 143, 73, 143, ink=cut)
    save_mag(canvas, 'ui_mag_cell.png', -8)

    for tank in ('fuel', 'chem'):
        canvas = Image.new('RGBA', (256, 256), CLR)
        draw = ImageDraw.Draw(canvas)
        box(91, 20, 165, 44, 5)
        box(110, 40, 146, 78)
        plate(46, 64, 210, 232, 26)
        if tank == 'fuel':
            poly(126, 82, 155, 128, 171, 111, 180, 162, 162, 194, 139, 205,
                 143, 178, 125, 152, 110, 183, 118, 205, 92, 193, 76, 166,
                 80, 128, 99, 144, ink=cut)
        else:
            box(68, 86, 188, 181, 42, cut)
            hole(94, 161, 162, 209, 7)
            for axis in (102, 154):
                disc(axis, 139, 16)
            box(122, 186, 134, 211)
        save_mag(canvas, f'ui_mag_{tank}.png')

    canvas = Image.new('RGBA', (256, 256), CLR)
    draw = ImageDraw.Draw(canvas)
    poly(115, 14, 141, 14, 188, 81, 188, 139, 158, 169, 98, 169, 68, 139, 68, 81)
    hole(66, 85, 190, 109)
    box(108, 164, 148, 240)
    poly(128, 149, 207, 205, 207, 235, 128, 205, 49, 235, 49, 205)
    save_mag(canvas, 'ui_mag_rocket.png')

    canvas = Image.new('RGBA', (256, 256), CLR)
    draw = ImageDraw.Draw(canvas)
    poly(54, 127, 54, 74, 100, 28, 156, 28, 202, 74, 202, 127)
    hole(109, 78, 147, 101)
    box(54, 148, 202, 220, 4)
    box(44, 205, 212, 228, 4)
    save_mag(canvas, 'ui_mag_grenade.png')

    canvas = Image.new('RGBA', (256, 256), CLR)
    draw = ImageDraw.Draw(canvas)
    box(112, 65, 144, 232)
    poly(128, 12, 184, 99, 128, 80, 72, 99)
    poly(128, 143, 181, 224, 128, 207, 75, 224)
    save_mag(canvas, 'ui_mag_bolt.png', -29)

    # 12) ui_mag_clip.png — 5-round stripper / autocannon clip
    im = Image.new('RGBA', (256, 256), CLR)
    d = ImageDraw.Draw(im)
    d.rounded_rectangle([38, 180, 218, 210], radius=6, fill=W_FILL)
    for cx in (56, 92, 128, 164, 200):
        d.polygon([(cx, 44), (cx + 12, 82), (cx + 12, 174), (cx - 12, 174), (cx - 12, 82)], fill=W_FILL)
    save_icon(im, 'ui_mag_clip.png', 0)

    # 13) ui_bullet.png — Sleek horizontal right-pointing cartridge silhouette
    im = Image.new('RGBA', (256, 256), CLR)
    d = ImageDraw.Draw(im)
    d.rounded_rectangle([32, 98, 52, 158], radius=4, fill=W_FILL)
    d.rectangle([60, 98, 146, 158], fill=W_FILL)
    pts = [(146, 98)]
    for step in range(0, 17):
        t = step / 16.0
        x = 146 + t * 80
        half_h = 30.0 * math.cos(t * math.pi * 0.46)
        pts.append((x, 128 - half_h))
    for step in range(16, -1, -1):
        t = step / 16.0
        x = 146 + t * 80
        half_h = 30.0 * math.cos(t * math.pi * 0.46)
        pts.append((x, 128 + half_h))
    d.polygon(pts, fill=W_FILL)
    save_icon(im, 'ui_bullet.png', 0)

    # 14) ui_energy.png — Minimalist horizontal heat-sink / energy cell silhouette
    im = Image.new('RGBA', (256, 256), CLR)
    d = ImageDraw.Draw(im)
    d.rounded_rectangle([38, 92, 198, 164], radius=14, outline=W_FILL, width=16)
    d.rounded_rectangle([204, 110, 222, 146], radius=5, fill=W_FILL)
    d.rounded_rectangle([64, 112, 92, 144], radius=4, fill=W_FILL)
    d.rounded_rectangle([104, 112, 132, 144], radius=4, fill=W_FILL)
    d.rounded_rectangle([144, 112, 172, 144], radius=4, fill=W_FILL)
    save_icon(im, 'ui_energy.png', 0)

    # 15) nadev_be_3_hive.png — BE-3 Hive micro-missile swarm grenade silhouette
    im = Image.new('RGBA', (256, 256), CLR)
    d = ImageDraw.Draw(im)
    d.rounded_rectangle([104, 24, 152, 52], radius=6, fill=W_FILL)
    d.polygon([(148, 30), (186, 44), (194, 96), (176, 98), (168, 56), (146, 46)], fill=W_SOFT)
    d.polygon([(92, 62), (164, 62), (192, 114), (192, 178), (164, 224), (92, 224), (64, 178), (64, 114)], fill=W_FILL)
    for cx, cy in ((128, 142), (96, 118), (160, 118), (96, 166), (160, 166), (128, 96), (128, 188)):
        d.ellipse([cx - 12, cy - 12, cx + 12, cy + 12], fill=CLR)
    save_icon(im, 'nadev_be_3_hive.png', 0)

    # 16) ui_ret_dot.png & 17) ui_ret_dot_bg.png
    im = Image.new('RGBA', (256, 256), CLR)
    d = ImageDraw.Draw(im)
    d.ellipse([86, 86, 170, 170], fill=W_FILL)
    save_icon(im, 'ui_ret_dot.png', 0)

    im = Image.new('RGBA', (256, 256), CLR)
    d = ImageDraw.Draw(im)
    d.ellipse([64, 64, 192, 192], fill=(255, 255, 255, 210))
    save_icon(im, 'ui_ret_dot_bg.png', 0)

    # 18) ui_ret_ring.png & 19) ui_ret_ring_bg.png
    im = Image.new('RGBA', (512, 512), CLR)
    d = ImageDraw.Draw(im)
    d.ellipse([56, 56, 456, 456], outline=W_FILL, width=34)
    store(im.resize((128, 128), Image.LANCZOS), 'ui_ret_ring.png')

    im = Image.new('RGBA', (512, 512), CLR)
    d = ImageDraw.Draw(im)
    d.ellipse([44, 44, 468, 468], outline=(255, 255, 255, 200), width=58)
    store(im.resize((128, 128), Image.LANCZOS), 'ui_ret_ring_bg.png')

    globe = Image.open(IMG_DIR / 'orbital_precision_strike.png').convert('RGBA')
    globe = globe.crop((0, 32, 64, 64))
    for name in ('orbital_confetti', 'orbital_walking_barrage_smoke'):
        emblem = Image.new('RGBA', (256, 256), CLR)
        pen = ImageDraw.Draw(emblem)
        if name == 'orbital_confetti':
            for offset, height in ((-76, 62), (-48, 26), (0, 12), (48, 26), (76, 62)):
                center = 128 + offset
                pen.polygon([(center, height), (center+14, height+14), (center, height+28), (center-14, height+14)], fill=W_FILL)
            for offset in (-46, 0, 46):
                pen.line([(128+offset, 59+abs(offset)//3), (128+offset//2, 110)], fill=W_FILL, width=12)
        else:
            for bounds in ((30, 48, 102, 115), (65, 13, 164, 115), (130, 37, 205, 115)):
                pen.ellipse(bounds, fill=W_FILL)
            pen.rectangle([66, 70, 168, 115], fill=W_FILL)
            for start in (76, 121):
                pen.line([(start, 54), (start+26, 78), (start, 101)], fill=CLR, width=15, joint='curve')
        emblem = emblem.resize((64, 64), Image.LANCZOS)
        emblem.paste(globe, (0, 32))
        store(emblem, f'{name}.png')

    artillery = Image.new('RGBA', (256, 256), CLR)
    pen = ImageDraw.Draw(artillery)
    pen.polygon([(45, 86), (70, 53), (165, 128), (135, 164)], fill=W_FILL)
    pen.polygon([(16, 72), (51, 26), (77, 46), (42, 92)], fill=W_FILL)
    pen.polygon([(74, 190), (105, 124), (180, 124), (211, 190)], fill=W_FILL)
    pen.ellipse([127, 140, 160, 173], fill=CLR)
    pen.polygon([(39, 229), (65, 201), (219, 201), (243, 229)], fill=W_FILL)
    save_icon(artillery, 'seaf_artillery.png')

    drive = Image.new('RGBA', (256, 256), CLR)
    pen = ImageDraw.Draw(drive)
    pen.polygon([(110, 15), (146, 15), (146, 56), (181, 56), (128, 104), (75, 56), (110, 56)], fill=W_FILL)
    pen.rounded_rectangle([26, 117, 230, 227], radius=14, fill=W_FILL)
    pen.rectangle([51, 143, 204, 165], fill=CLR)
    for left in (51, 85, 119):
        pen.rectangle([left, 183, left+16, 201], fill=CLR)
    save_icon(drive, 'sssd_delivery.png')

    return 23


def rgba_texture(width: int, height: int, levels: int) -> bytes:
    """Texture resource header matching MDL3 gui_assets.py."""
    head = bytearray(192)
    struct.pack_into('<I', head, 8, 0xFFFFFFFF)
    dds = bytearray(148)
    dds[0:4] = b'DDS '
    struct.pack_into('<7I', dds, 4, 124, 0x00021007, height, width, width * 4, 0, levels)
    struct.pack_into('<2I4s', dds, 4 + 72, 32, 4, b'DX10')
    struct.pack_into('<I', dds, 4 + 104, 0x00401008)
    struct.pack_into('<5I', dds, 128, 28, 3, 0, 1, 0)
    return bytes(head + dds)


def gui_material(texture_id: int) -> bytes:
    data = bytearray(160)
    for at, value in GUI_MATERIAL.items():
        struct.pack_into('<I', data, at, value)
    struct.pack_into('<Q', data, GUI_TEXTURE_AT, texture_id)
    return bytes(data)


def make_archive(rows_in: list) -> tuple:
    rows_in = sorted(rows_in, key=lambda r: (r[0], r[1]))
    types = sorted({r[0] for r in rows_in})
    count = len(rows_in)
    offset = (72 + 32 * len(types) + 80 * count + 15) & ~15
    body, gpu, rows = bytearray(offset), bytearray(), bytearray()
    for index, (kind, name, data, gdata) in enumerate(rows_in):
        goff = 0
        if gdata:
            gpu += b'\0' * (-len(gpu) % 64)
            goff = len(gpu)
            gpu += gdata
        gpu_align = 16 if kind == LUA_TYPE else 64
        rows += struct.pack('<7Q6I', name, kind, offset, 0, goff, 0, 0, len(data), 0, len(gdata or b''), 16, gpu_align, index)
        body += data
        body += b'\0' * (-len(body) % 16)
        offset = len(body)
    header = struct.pack('<III20sQQ24s', 0xF0000011, len(types), count, b'', offset, 0, b'')
    type_rows = b''.join(
        struct.pack('<IIQIIII', 0, 0, t, sum(1 for r in rows_in if r[0] == t), 0, 16, 16 if t == LUA_TYPE else 64)
        for t in types
    )
    table = header + type_rows + rows
    body[:len(table)] = table
    return bytes(body), bytes(gpu)


def is_stratagem_icon(stem: str) -> bool:
    return not stem.startswith(('mode_', 'ui_', 'nadev_', 'gm_', 'wk_', 'pack_')) and stem != 'stim'


def pack_rgba_image(rows: list, packed_slugs: set, res_slug: str, image: Image.Image) -> None:
    w, h = image.size
    if w > MAX_SIDE or h > MAX_SIDE:
        raise SystemExit(f'{res_slug}: {w}x{h} exceeds {MAX_SIDE}')
    levels, level = [], image
    while True:
        levels.append(level.tobytes())
        if level.size == (1, 1):
            break
        level = level.resize((max(1, level.size[0] // 2), max(1, level.size[1] // 2)), Image.BOX)
    res_name = f'mods/minimal_hud/img/{res_slug}'
    tex_id, mat_id = resource_hash(res_name + '/tex'), resource_hash(res_name)
    rows.append((TEXTURE_TYPE, tex_id, rgba_texture(w, h, len(levels)), b''.join(levels)))
    rows.append((MATERIAL_TYPE, mat_id, gui_material(tex_id), b''))
    packed_slugs.add(res_slug)


def pack_decal_textures(rows: list, packed_decals: set) -> int:
    """Pack raw terrain decal PNGs as texture-only resources (keyed by exact 64-bit hex ID)."""
    decal_pngs = sorted(DECAL_DIR.glob('*.png')) if DECAL_DIR.exists() else []
    for path in decal_pngs:
        stem = path.stem.lower()
        if len(stem) != 16 or any(c not in '0123456789abcdef' for c in stem):
            raise SystemExit(f'Unexpected decal filename (expected 16-hex ID): {path.name}')
        image = Image.open(path).convert('RGBA')
        w, h = image.size
        levels, level = [], image
        while True:
            levels.append(level.tobytes())
            if level.size == (1, 1):
                break
            level = level.resize((max(1, level.size[0] // 2), max(1, level.size[1] // 2)), Image.BOX)
        tex_id = int(stem, 16)
        rows.append((TEXTURE_TYPE, tex_id, rgba_texture(w, h, len(levels)), b''.join(levels)))
        packed_decals.add(stem)
    return len(decal_pngs)


def build_pack(generated=None) -> None:
    generated = generated or {}
    pngs = sorted(set(IMG_DIR.glob('*.png')).union(generated))
    if not pngs:
        raise SystemExit(f'No PNG files found in {IMG_DIR}; run without --pack-only first.')

    rows, packed_slugs = [], set()
    for path in pngs:
        image = generated[path] if path in generated else Image.open(path).convert('RGBA')
        pack_rgba_image(rows, packed_slugs, path.stem, image)
        if is_stratagem_icon(path.stem):
            im64 = image if image.size == (64, 64) else image.resize((64, 64), Image.LANCZOS)
            for s in range(1, SG_SLICES + 1):
                y0 = 64 - s * 4
                strip = im64.crop((0, y0, 64, y0 + 4))
                pack_rgba_image(rows, packed_slugs, f'{path.stem}_s{s}', strip)

    packed_decals = set()
    decal_count = pack_decal_textures(rows, packed_decals)
    if (MOD_ROOT / 'src/blast_assets.lua').exists():
        assets_lua = (MOD_ROOT / 'src/blast_assets.lua').read_text(encoding='utf-8')
        needed_decals = set(re.findall(r"'([0-9a-f]{16})'", assets_lua))
        missing_decals = sorted(needed_decals - packed_decals)
        if missing_decals:
            raise SystemExit(f'Missing decal PNGs referenced by blast_assets.lua: {missing_decals[:10]}')

    for rel_path, mod_name, is_entry in LUA_MODULES:
        fp = MOD_ROOT / rel_path
        if not fp.exists():
            raise SystemExit(f'Missing Lua file: {fp}')
        src = fp.read_bytes()
        first = src.split(b'\n', 1)[0].strip()
        expected = f'-- HD2-Addon: {mod_name}'.encode('utf-8')
        if is_entry:
            if first != expected:
                raise SystemExit(f'{fp}: line 1 must be "{expected.decode()}" (got "{first.decode(errors="replace")}")')
        else:
            if first.startswith(b'-- HD2-Addon:'):
                raise SystemExit(f'{fp}: helper module must NOT start with -- HD2-Addon:')
        rows.append((LUA_TYPE, resource_hash(mod_name), struct.pack('<II', len(src), 2) + src, b''))

    all_lua = '\n'.join((MOD_ROOT / r).read_text(encoding='utf-8') for r, _, _ in LUA_MODULES)
    referenced = set(re.findall(r"mods/minimal_hud/img/([a-z0-9_]+)", all_lua))
    missing_refs = sorted(referenced - packed_slugs)
    if missing_refs:
        raise SystemExit(f'Missing PNGs referenced by Lua: {missing_refs}')

    sg_lua = (MOD_ROOT / 'src/stratagems.lua').read_text(encoding='utf-8').split('-- SG_NAMES_START', 1)[0]
    sg_slugs = sorted(s for s in set(re.findall(r"(?<![=!~<>])=\s*'([a-z0-9_]+)'", sg_lua)) if len(s) > 1)
    missing_strips = []
    for slug in sg_slugs:
        if slug not in packed_slugs:
            missing_strips.append(slug)
        for s in range(1, SG_SLICES + 1):
            st_slug = f'{slug}_s{s}'
            if st_slug not in packed_slugs:
                missing_strips.append(st_slug)
    if missing_strips:
        raise SystemExit(f'Missing stratagem textures/strips: {missing_strips[:10]}')

    patch_bytes, gpu_bytes = make_archive(rows)
    DATA_DIR.mkdir(parents=True, exist_ok=True)
    patch_file = DATA_DIR / ARCHIVE
    gpu_file = DATA_DIR / (ARCHIVE + '.gpu_resources')
    stream_file = DATA_DIR / (ARCHIVE + '.stream')
    patch_file.write_bytes(patch_bytes)
    gpu_file.write_bytes(gpu_bytes)
    stream_file.write_bytes(b'')

    verify_archive(patch_file, gpu_file, decal_count)
    print(f'Packed {len(pngs)} base icons ({len(packed_slugs)} UI textures w/ {SG_SLICES}-slice strips for {len(sg_slugs)} stratagems) + {decal_count} terrain decals + {len(LUA_MODULES)} Lua modules -> {patch_file} ({len(patch_bytes)//1024} KiB patch, {len(gpu_bytes)//1024} KiB gpu)')


def verify_archive(patch_file: pathlib.Path, gpu_file: pathlib.Path, decal_count: int = 0) -> None:
    raw = patch_file.read_bytes()
    gpu = gpu_file.read_bytes()
    magic, num_types, count = struct.unpack_from('<III', raw, 0)
    assert magic == 0xF0000011, f'Bad magic: {hex(magic)}'
    pos = 72 + 32 * num_types
    prev_key = None
    seen_tex, seen_mat, seen_lua = 0, 0, 0
    for i in range(count):
        name, kind, off, _u1, goff, _u2, _u3, dlen, _u4, glen, _al, _gal, idx = struct.unpack_from('<7Q6I', raw, pos + i * 80)
        assert idx == i, f'Bad row index {idx} != {i}'
        key = (kind, name)
        if prev_key is not None:
            assert key > prev_key, f'Unsorted row at {i}: {key} <= {prev_key}'
        prev_key = key
        assert off + dlen <= len(raw), f'CPU bounds overflow at row {i}'
        assert goff + glen <= len(gpu), f'GPU bounds overflow at row {i}'
        data = raw[off:off + dlen]
        if kind == TEXTURE_TYPE:
            assert data[192:196] == b'DDS ', f'Invalid DDS magic in texture row {i}'
            seen_tex += 1
        elif kind == MATERIAL_TYPE:
            assert len(data) == 160, f'Invalid material size {len(data)}'
            seen_mat += 1
        elif kind == LUA_TYPE:
            slen, flags = struct.unpack_from('<II', data, 0)
            assert slen + 8 == len(data) and flags == 2, f'Invalid Lua blob at row {i}'
            seen_lua += 1
    assert seen_tex == seen_mat + decal_count and seen_lua == len(LUA_MODULES), (
        f'Resource count mismatch: tex={seen_tex}, mat={seen_mat}, decals={decal_count}, lua={seen_lua}'
    )


def build_zip(zip_path: pathlib.Path) -> None:
    manifest = MOD_ROOT / 'manifest.json'
    if not manifest.exists():
        raise SystemExit(f'Missing manifest.json at {manifest}')
    zip_path.parent.mkdir(parents=True, exist_ok=True)
    with zipfile.ZipFile(zip_path, 'w', compression=zipfile.ZIP_DEFLATED, compresslevel=6) as zf:
        zf.write(manifest, 'manifest.json')
        for name in (ARCHIVE, ARCHIVE + '.gpu_resources', ARCHIVE + '.stream'):
            fp = DATA_DIR / name
            if not fp.exists():
                raise SystemExit(f'Missing packed file: {fp}')
            zf.write(fp, f'data/{name}')
    print(f'Created ZIP: {zip_path} ({zip_path.stat().st_size // 1024} KiB)')


def main() -> int:
    default_zip = resolve_release_zip_path()
    ap = argparse.ArgumentParser(description='Minimal Tactical HUD asset & patch builder')
    ap.add_argument('--extract-only', action='store_true', help='Extract reference icons and generate custom UI icons only')
    ap.add_argument('--pack-only', action='store_true', help='Skip reference icon extraction and pack existing PNGs + Lua')
    ap.add_argument('--zip', action='store_true', help=f'Also create release ZIP (default: {default_zip})')
    ap.add_argument('--zip-path', type=pathlib.Path, default=default_zip, help='Custom output ZIP path')
    args = ap.parse_args()

    generated = {} if args.pack_only and not args.extract_only else None
    if not args.pack_only:
        n_ext = extract_reference_icons()
        n_cus = generate_custom_ui_icons()
        print(f'Assets ready: {n_ext} extracted + {n_cus} custom UI icons in {IMG_DIR}')
    else:
        n_cus = generate_custom_ui_icons(generated)
        print(f'Generated {n_cus} custom UI icons')
    if not args.extract_only:
        build_pack(generated)
        if args.zip:
            build_zip(args.zip_path)
    return 0


if __name__ == '__main__':
    sys.exit(main())
