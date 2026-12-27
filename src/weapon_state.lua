-- Minimal Tactical HUD v2.3 - Weapon Mode Decoder, Live Engine Reload Sync, C4 Belt Link & Unified Curved Arc Cells
local M = {}

local Stages = require('mods/minimal_hud/reload_stages')
local ok_rr, Rigs = pcall(require, 'mods/minimal_hud/reload_rigs')
if not ok_rr or type(Rigs) ~= 'table' then Rigs = nil end

local function finite(v)
    return type(v) == 'number' and v == v and math.abs(v) < 1e9
end

local function clamp(v, lo, hi)
    if not finite(v) then return lo end
    if v < lo then return lo elseif v > hi then return hi end
    return v
end

local function norm_str(v)
    if type(v) == 'number' then v = string.format('%x', v) end
    if type(v) == 'userdata' then v = tostring(v) end
    if type(v) ~= 'string' then return nil end
    local text = v:lower()
    text = text:match('^#id%[(%x+)%]$') or text:gsub('^0x', '')
    return (text:gsub('^0+', ''))
end

local function norm_type(value)
    if type(value) == 'number' then
        if value ~= math.floor(value) or math.abs(value) >= 4294967296 then return nil end
        value = value % 4294967296
    end
    return norm_str(value)
end

local function wm_call(fn, ...)
    if type(fn) ~= 'function' then return nil end
    local ok, a = pcall(fn, ...)
    if ok then return a end
    return nil
end

-- Weapon mode tables (Build 26251122 / 26926980 + Dec 8 Tactical Belt slot_1c / slot_20 support)
local WM_SLOT_OF = { primary = 1, secondary = 2, support = 3, slot_1c = 3, slot_20 = 3 }
local OWNED_SLOTS = { 'primary', 'secondary', 'support' }
local TACTICAL_BELT_SLOTS = { slot_1c = true, slot_20 = true }
local C4_ID = '6b2c3bed'
local SILO_ID = '913cc553'
local SILO_MODEL = { model = '2df871f15eaf91d9' }
local BELT_GROUP = 4
local DRAW_WINDOW = 0.35
local MODE_GRACE = 0.65
local BIND_GRACE = 0.45
local SINGLE_LAUNCHER = {
    ['8a3c6fee'] = true, ['b2bfd847'] = true, ['83d1036e'] = true, ['a88284b9'] = true,
}

local WM_OPTIONS = {
    ['7bfb2e06'] = { 4, 'APHET', 'FLAK' },
    ['b2bfd847'] = { 4, 'HEAT', 'HE' },
    ['8a3c6fee'] = { 4, 'FLAK', 'CLUSTER' },
    [C4_ID] = { 256, 'DEPLOY', 'DETONATE' },
    ['656d507b'] = { 4, 'BURST', 'ARTILLERY' },
    ['a88284b9'] = { 4, 'GUIDED', 'UNGUIDED' }, -- DI-2 Shield Piercer
    ['c920c2d3'] = { 4, 'GUIDED', 'UNGUIDED' }, -- P-92 Warrant
    ['fd585726'] = { 4, 'GUIDED', 'UNGUIDED' }, -- P-33 Missile Pistol
}

local WM_UB = {
    ['cd0e4b4a'] = { '12MM', 'FLAME' },
    ['8fcdd35c'] = { '4MM', '10G' },
    ['3244dc49'] = { '8MM', '40MM HE' },
}

local WM_FM_LABEL = { [1] = 'AUTO', [2] = 'SEMI', [3] = 'BURST' }

local WM_FM_VALUES = {
    ['11d8c98b'] = '1,2,3', ['1962a5a9'] = '1,2', ['26acc614'] = '5,6',
    ['30b55bbc'] = '1,2,3', ['3244dc49'] = '1,2,3', ['3bf357e5'] = '1,2',
    ['3e51c09b'] = '1,2', ['3f87a7e8'] = '2,4', ['437d9eed'] = '2,4',
    ['5590232e'] = '1,2,3', ['56e55184'] = '1,2', ['5f3517bf'] = '1,2,3',
    ['6876b30a'] = '1,2', ['69971ef9'] = '1,2,3', ['7bfb2e06'] = '1,2',
    ['82a8d3c2'] = '2,3', ['8583e435'] = '1,2,3', ['8c0aee6e'] = '1,2',
    ['8fcdd35c'] = '1,3', ['967a3fed'] = '1,2', ['96c8cffd'] = '1,2,3',
    ['a41ddfcd'] = '1,2', ['b30f446f'] = '2,3', ['e1f10066'] = '1,2',
    ['e42d5902'] = '1,2,3', ['fbc7f2e1'] = '1,2,3', ['fe760204'] = '1,2',
}

local WM_ZERO_CAPABLE = {
    ['15ae0889'] = true, ['30294946'] = true, ['a4eff4fa'] = true, ['b697955d'] = true,
}
local WM_ZERO_ICON = { [0] = 'mode_zero_low', [1] = 'mode_zero_mid', [2] = 'mode_zero_high' }

local WM_RPM_LEVELS = {
    ['e645b6ee'] = { 630, 760, 900 },
    ['521229d8'] = { 700, 850, 1150 },
    ['9e18f0cf'] = { 450, 600, 750 },
    ['6b47e064'] = { 160, 240, 320 },
    ['cfaa9ddc'] = { 300, 550, 750 },
}
local WM_RPM_ICON = { low = 'mode_rof_low', mid = 'mode_rof_mid', high = 'mode_rof_high' }
local SUPPORT_RPM = {
    ['e645b6ee'] = true, ['521229d8'] = true, ['9e18f0cf'] = true,
    ['6b47e064'] = true, ['b3246bb7'] = true, ['9c2e7f43'] = true,
}

local WM_ICON = {
    GUIDED = 'mode_guided', UNGUIDED = 'mode_unguided', APHET = 'mode_aphet', FLAK = 'mode_flak',
    HEAT = 'mode_heat', HE = 'mode_he', DEPLOY = 'mode_deploy', DETONATE = 'mode_detonate',
    CLUSTER = 'mode_cluster', BURST = 'mode_burst', ARTILLERY = 'mode_artillery',
    AUTO = 'mode_auto', SEMI = 'mode_semi', VOLLEY = 'mode_volley', TOTAL = 'mode_total',
    FLECHETTE = 'mode_flechette', STUN = 'mode_stun', SAFE = 'mode_safe', UNSAFE = 'mode_unsafe',
    LASER = 'mode_laser', ['NO LASER'] = 'mode_nolaser', ['12MM'] = 'mode_h12mm',
    FLAME = 'mode_flame', ['4MM'] = 'mode_h4mm', ['10G'] = 'mode_h10g',
    ['8MM'] = 'mode_h8mm', ['40MM HE'] = 'mode_h40mm',
}

local WM_ROLES = {
    options   = { 'ozvglfc', 'x', '31f86165' },
    fire_mode = { 'if5_pz',  'f', '49c250a6' },
    rpm       = { 'v7xdy8',  'q', '4cbcc2a2' },
    selected  = { 'x97c5fa', 's', 'a74ef0d5' },
    guide     = { 'vnbwh6a', 'v', 'f8d23bd2' },
    carry     = { 'n5jmvf',  'k', '788b9753' },
    owner     = { 'g5g7b9d', 'n', '3ccffa7f' },
    floor     = { 'dvpupm',  'j', 'c3a3f66c' },
    rounds    = { 'hhrfiqc', 'r', 'd7a5d63e' },
    slot0     = { 'ip47m3',  'a', '04ec5b95' },
    slot1     = { 'agg1dab', 'b', 'e525fa9c' },
    chamber   = { 'q6nx6da', 'c', '4a893e74' },
    heat      = { 'v0zaf3',  'h', 'a5023836' },
    held      = { 'jkcsuw',  'y', '3132608f' },
}

local WM_SLOTS = {
    ['0fe87029'] = 2, ['104184f7'] = 1, ['15ae0889'] = 1, ['15f1a9f0'] = 3, ['17783758'] = 3,
    ['17b02218'] = 1, ['193ffddf'] = 1, ['1d3b01d7'] = 2, ['26acc614'] = 3, ['2ac9b588'] = 2,
    ['2df95dfe'] = 3, ['30294946'] = 1, ['303d2220'] = 1, ['314a1bf5'] = 3, ['3244dc49'] = 1,
    ['3622f8dc'] = 1, ['362577f7'] = 2, ['366d3622'] = 3, ['36fcbd00'] = 2, ['3b60cae4'] = 2, ['3b718900'] = 1,
    ['3d538455'] = 3, ['3e51c09b'] = 2, ['437d9eed'] = 2, ['4e87d68d'] = 2, ['603f3825'] = 3,
    ['5ada6b71'] = 1, ['9c2e7f43'] = 3,
    ['656d507b'] = 3, ['6b2c3bed'] = 3, ['6b47e064'] = 3, ['6c26a65d'] = 1, ['6cc38f79'] = 1, ['6ec2a850'] = 3,
    ['7bfb2e06'] = 3, ['7e9d6e15'] = 1, ['83d1036e'] = 3, ['8a3c6fee'] = 3, ['8c0aee6e'] = 3, ['8fcdd35c'] = 1,
    ['960653cb'] = 1, ['9c06f074'] = 1, ['9f16a5a2'] = 1, ['a4eff4fa'] = 3, ['a6445802'] = 1, ['a88284b9'] = 3, ['aca565f4'] = 1, ['b2bfd847'] = 3,
    ['b697955d'] = 3, ['bd5f17dd'] = 1, ['be9b793e'] = 1, ['c0e5aa7f'] = 1, ['c0ff5282'] = 3, ['c7dfd9eb'] = 2, ['c920c2d3'] = 2, ['cd0e4b4a'] = 1,
    ['cfaa9ddc'] = 1, ['d100e0c8'] = 3, ['d724a2f9'] = 3, ['e1f10066'] = 3, ['eb38d34e'] = 1,
    ['f18d75e5'] = 1, ['f2c595ea'] = 3, ['f94a73b3'] = 2, ['fc1ece86'] = 1, ['fd585726'] = 2, ['fe760204'] = 1, ['feae4480'] = 2,
}

local WM_TYPES = {
    [SILO_ID] = { 'bsb6dbb', 'jknv' },
    ['0fe87029'] = { 'baj_bt',  'cflmnrtuxy' },
    ['104184f7'] = { 'xtkwjc',  'cfklmnrtuxy' },
    ['15ae0889'] = { 'zoaemkb', 'cfklmnqrtuxy' },
    ['15f1a9f0'] = { 'hsiotza', 'fjklntuxy' },
    ['17783758'] = { 'h9cayib', 'fghjkmnoqtuxy' },
    ['17b02218'] = { 'pyo51wa', 'abcfklnpqstuxy' },
    ['193ffddf'] = { 'fhqmg0a', 'abcfklnpqstuxy' },
    ['1d3b01d7'] = { 'vygkbwa', 'cflmnqrtuxy' },
    ['26acc614'] = { 'bhy750',  'cfjklmnqrtuxy' },
    ['2ac9b588'] = { 'zjqdu0',  'abcfklnpqstuxy' },
    ['2df95dfe'] = { 'jq39fx',  'cfjklmnqrtuxy' },
    ['30294946'] = { 'h2zhqia', 'cfklmnqrtuxy' },
    ['303d2220'] = { 'cltj79b', 'cfklmnqrtuxy' },
    ['314a1bf5'] = { 'hg8xdoa', 'cfjklmnqrtuxy' },
    ['3244dc49'] = { 'na3ik9',  'cfklmnqrtuxy' },
    ['3622f8dc'] = { 'khs7fa',  'fghklmnoqtuxy' },
    ['362577f7'] = { 'vqjgpra', 'abcflnpqstuxy' },
    ['366d3622'] = { 'q3otzqb', 'fghjkmnoqtuxy' },
    ['36fcbd00'] = { 'rl1ken',  'cflmnqrtuxy' },
    ['3b60cae4'] = { 'o_fyw1b', 'abcflnpqstuxy' },
    ['3d538455'] = { 'nu2o21a', 'cfjkmnqrtuvwxyz' },
    ['3e51c09b'] = { 'j8kw9_',  'cflmnqrtuxy' },
    ['437d9eed'] = { 'cf635_f', 'abcflnpqstuxy' },
    ['4e87d68d'] = { 'dtkk1fb', 'fghlmnoqtuxy' },
    ['603f3825'] = { 'xwyv6va', 'cfkmnqrtxy' },
    ['656d507b'] = { 'v_6isba', 'cfjklmnqrtuwxyz' },
    ['6b2c3bed'] = { 'kbv6zx',  'abcfjklnpstuxy' },
    ['6b47e064'] = { 'yl2gysa', 'fjklnqtuxy' },
    ['6cc38f79'] = { 'kur75r',  'cfklmnqrtuxy' },
    ['6ec2a850'] = { 'lh9psp',  'cfjkmnqrtuxy' },
    ['7bfb2e06'] = { 'wg3mv1a', 'abcfjklnpqstuxy', 1 },
    ['83d1036e'] = { 't2a5_nb', 'cfjklmnqrtuwxyz' },
    ['8a3c6fee'] = { 'atz1va',  'cfjklmnqrtuxy' },
    ['8c0aee6e'] = { 'pcdv3w',  'cfjklmnqrtuxy' },
    ['8fcdd35c'] = { 'vqgjhhc', 'cfklmnqrtuxy' },
    ['960653cb'] = { 'kzxaipa', 'fghklmnoqtuxy' },
    ['9c06f074'] = { 'ub3mcka', 'abcfklnpqstuxy', 1 },
    ['5ada6b71'] = { 'oafcf7',  'fghklmnotuxy' },
    ['7e9d6e15'] = { 'vqsf6e',  'fghklmnotuxy' },
    ['a4eff4fa'] = { 'gqvwvd',  'cfjklmnqrtuxy' },
    ['a88284b9'] = { 'kajsf1e', 'abcfjklnpqstuwxyz' },
    ['aca565f4'] = { 'n4vziwa', 'abcfklnpqstuxy' },
    ['b2bfd847'] = { 'mxfr0g',  'cfjklmnqrtuxy' },
    ['bd5f17dd'] = { 'k04_p7e', 'abcfklnpqstuxy' },
    ['c0ff5282'] = { 'xbn9pc',  'cfjkmnqrtuxy' },
    ['c7dfd9eb'] = { 'vdvv_d',  'cfklmnqrtuxy' },
    ['c920c2d3'] = { 'v7fgk0b', 'cfklmnqrtuwxyz' },
    ['cd0e4b4a'] = { 'ptqxg5',  'cfklmnqrtuxy' },
    ['cfaa9ddc'] = { 'mbahpjb', 'cfklmnqrtuxy' },
    ['d100e0c8'] = { 'rdl422a', 'fghjklmnotuxy' },
    ['d724a2f9'] = { 'v9tes',   'cfjkmnqrtuxy' },
    ['e1f10066'] = { 'x4eez5',  'abcfjklnpqstuxy' },
    ['eb38d34e'] = { 'zshdarb', 'cfklmnqrtuxy' },
    ['f2c595ea'] = { 'so5lnk',  'cfjklmnrtuxy' },
    ['f94a73b3'] = { 'iw3a4hj', 'cflmnqrtuxy' },
    ['fd585726'] = { 'e5j54r',  'cfklmnqrtuwxyz' },
    ['feae4480'] = { 'jnqcrdc', 'fghlmnotuxy' },
}

local WM_EXTRA = {
    ['1220e497'] = { 'fy1w9ra', 'cflmnqrtuxy' },
    ['2166c7a1'] = { 'yqgkp5b', 'cflmnrtuxy' },
    ['2ddd091d'] = { 'tnc2nwa', 'cfjklmnrtuxy' },
    ['42a6b5ba'] = { 't24vbr',  'fghklmnotuxy' },
    ['4e64c4dc'] = { 'cioda4',  'cfmnqruxy' },
    ['521229d8'] = { 'o6pa72',  'cfjklmnqrtuxy' },
    ['5590232e'] = { 'a1nulw',  'cfklmnqrtuxy' },
    ['56e55184'] = { 'l6t3hub', 'cflmnqrtuxy' },
    ['61e573c5'] = { 'xq431j',  'cflmnqrtuxy' },
    ['7dce85e3'] = { 'mfjhk7',  'fghklmnotuxy' },
    ['82a8d3c2'] = { 'en4ydjb', 'cfklmnqrtuxy' },
    ['9e18f0cf'] = { 'znvy6p',  'cfjklmnqrtuxy' },
    ['9f16a5a2'] = { 'ia44ole', 'cfklmnqrtuxy' },
    ['ab38cade'] = { 'bhd28qa', 'cfklmnqrtuxy' },
    ['b3246bb7'] = { 'sv_6kpa', 'fjklnqtuxy' },
    ['ba161726'] = { 'w6vav9',  'cfklmnqrtuxy' },
    ['c4235b66'] = { 'nqeyoda', 'cfklmnqrtuxy' },
    ['d496b132'] = { 'tt8fmz',  'fghklmnoqtuxy' },
    ['e645b6ee'] = { 'htx7gy',  'cfklmnqrtuxy' },
    ['f18d75e5'] = { 'utnls5a', 'abcfklnpqstuxy' },
}

-- Fallback Steam Build 26251122 aliases for critical hazard/laser & backpack-fed weapons
local WM_SPECIAL_FALLBACK = {
    { id = '26acc614', name = 'qciZDjGk', roles = 'cfjklmnqrtuxyz' }, -- RS-422 Railgun
    { id = '314a1bf5', name = 'gyoiTQ0i', roles = 'cfjklmnqrtuxyz' }, -- PLAS-45 Epoch
    { id = '960653cb', name = 'Lb61a53D', roles = 'fghklmnoqtuxyz' }, -- LAS-17 Double-Edge Sickle
    { id = '17783758', name = 'FZk9npaR', roles = 'fghjkmnoqtuxyz' }, -- LAS-44 Nova
    { id = '366d3622', name = 'mT3ZTjfY', roles = 'fghjkmnoqtuxyz' }, -- LAS-99 Quasar
    { id = '15f1a9f0', name = 'syKK0kQ5', roles = 'fjklnxz' },        -- B/FLAM-80 Cremator
    { id = 'b3246bb7', name = 'sv_6kpa',  roles = 'fjklnqtuxy' },     -- M-1000 Maxigun
    { id = '656d507b', name = 'GKerelq0', roles = 'cfjkmnqrxz' },     -- StA-X3 W.A.S.P.
    { id = '6b47e064', name = 'qv0OOKOH', roles = 'fjklnqxz' },       -- GL-28 Belt-Fed GL
    { id = '7bfb2e06', name = 'FlxCS9q5', roles = 'abcfjknqsxz' },    -- AC-8 Autocannon
    { id = '83d1036e', name = 'sPQLfFt2', roles = 'cfjkmnqrxz' },     -- FAF-14 Spear
    { id = '8a3c6fee', name = 'XGR2nJo4', roles = 'cfjkmnqrxz' },     -- RL-77 Airburst
    { id = 'b2bfd847', name = 'o2akuixy', roles = 'cfjkmnqrxz' },     -- GR-8 Recoilless Rifle
}

local BACKPACK_WEAPONS = {
    ['15f1a9f0'] = true, ['b3246bb7'] = true, ['656d507b'] = true, ['6b47e064'] = true,
    ['7bfb2e06'] = true, ['83d1036e'] = true, ['8a3c6fee'] = true, ['b2bfd847'] = true,
    ['6b2c3bed'] = true,
}

-- Direct backpack-fed (belt / hose / pack-pool) weapons + default full capacity fallback
local BELT_BP_DEFAULTS = {
    ['b3246bb7'] = 750, -- M-1000 Maxigun
    ['6b47e064'] = 50,  -- GL-28 Belt-Fed Grenade Launcher
    ['15f1a9f0'] = 200, -- B/FLAM-80 Cremator
    ['6b2c3bed'] = 6,   -- B/MD C4 Pack
}

-- Single-shot / chambered backpack weapons spare pack capacity defaults
local BP_PACK_DEFAULTS = {
    ['b2bfd847'] = 5, -- GR-8 Recoilless Rifle (1 in tube + 5 in pack = 6 cells)
    ['8a3c6fee'] = 5, -- RL-77 Airburst Rocket Launcher (1 in tube + 5 in pack = 6 cells)
    ['83d1036e'] = 3, -- FAF-14 Spear (1 in tube + 3 in pack = 4 cells)
}

local WM_BY_SLOT = { {}, {}, {} }
local SLOT_COUNT = {}
do
    if Rigs then
        for tid, sl in pairs(Rigs.SLOTS or {}) do
            if not WM_SLOTS[tid] then WM_SLOTS[tid] = sl end
        end
        for tid, mv in pairs(Rigs.FM_VALUES or {}) do
            if not WM_FM_VALUES[tid] then WM_FM_VALUES[tid] = mv end
        end
        for tid, rv in pairs(Rigs.RPM_LEVELS or {}) do
            if not WM_RPM_LEVELS[tid] then WM_RPM_LEVELS[tid] = rv end
        end
        for tid, row in pairs(Rigs.TYPES or {}) do
            if not WM_TYPES[tid] then WM_TYPES[tid] = row end
        end
    end
    for tid, row in pairs(WM_EXTRA) do
        if not WM_TYPES[tid] then WM_TYPES[tid] = row end
    end
    local unk_hi, unk_lo = {}, {}
    local seen_tid = {}
    for tid, row in pairs(WM_TYPES) do
        seen_tid[tid] = true
        local entry = { id = tid, name = row[1], roles = row[2] }
        local slot = tid == SILO_ID and 3 or WM_SLOTS[tid]
        if slot and WM_BY_SLOT[slot] then
            WM_BY_SLOT[slot][#WM_BY_SLOT[slot] + 1] = entry
        else
            local has_cap = (WM_FM_VALUES[tid] ~= nil) or (WM_RPM_LEVELS[tid] ~= nil)
                or (WM_OPTIONS[tid] ~= nil) or (WM_UB[tid] ~= nil) or (WM_ZERO_CAPABLE[tid] ~= nil)
                or (Rigs and Rigs.RELOAD and Rigs.RELOAD[tid] ~= nil)
            if has_cap then unk_hi[#unk_hi + 1] = entry else unk_lo[#unk_lo + 1] = entry end
        end
    end
    for i = 1, #WM_SPECIAL_FALLBACK do
        local fb = WM_SPECIAL_FALLBACK[i]
        if not seen_tid[fb.id] then
            local slot = WM_SLOTS[fb.id] or 3
            WM_BY_SLOT[slot][#WM_BY_SLOT[slot] + 1] = fb
        end
    end
    for slot2 = 1, 3 do
        local dst = WM_BY_SLOT[slot2]
        SLOT_COUNT[slot2] = #dst
        for i = 1, #unk_hi do dst[#dst + 1] = unk_hi[i] end
        for i = 1, #unk_lo do dst[#dst + 1] = unk_lo[i] end
    end
end

-- Build quick lookup for Tactical Belt (slot_1c / slot_20: C4 remote first, then slot 3, 2, 1)
local WM_BY_BELT = {}
do
    local added = {}
    for i = 1, #WM_BY_SLOT[3] do
        local e = WM_BY_SLOT[3][i]
        if e.id == C4_ID then WM_BY_BELT[#WM_BY_BELT + 1] = e; added[e.id] = true end
    end
    for _, entry in ipairs(WM_BY_SLOT[3]) do
        if entry.id == SILO_ID then
            WM_BY_BELT[#WM_BY_BELT + 1] = entry
            added[entry.id] = true
        end
    end
    SLOT_COUNT[BELT_GROUP] = #WM_BY_BELT
    for _, sl in ipairs({ 3, 2, 1 }) do
        for i = 1, #WM_BY_SLOT[sl] do
            local e = WM_BY_SLOT[sl][i]
            if not added[e.id] then WM_BY_BELT[#WM_BY_BELT + 1] = e; added[e.id] = true end
        end
    end
end

local TYPES_BY_ID, TYPES_BY_NAME = {}, {}
for _, entry in ipairs(WM_BY_BELT) do
    TYPES_BY_ID[norm_type(entry.id)] = entry
    TYPES_BY_NAME[entry.name] = entry
end

local function direct_type(raw)
    if type(raw) == 'number' then return TYPES_BY_ID[norm_type(raw)], 'number' end
    if type(raw) ~= 'string' and type(raw) ~= 'userdata' then return nil end
    local text = tostring(raw)
    if TYPES_BY_NAME[text] then return TYPES_BY_NAME[text], 'name' end
    local key = norm_type(text)
    if key and #key <= 8 and key:match('^%x+$') then return TYPES_BY_ID[key], 'hash' end
    if text:match('^[%w_%-]+$') then return nil, 'name' end
end

local DEPOSIT_PACK_TYPES = {
    g5hky2c = { kind = 'c4',     weapon = '6b2c3bed' }, -- B/MD C4 Pack
    mbe7zzc = { kind = 'supply', weapon = nil },        -- B-1 Supply Pack
    xan7ggd = { kind = 'ammo',   weapon = '7bfb2e06' }, -- AC-8 Autocannon
    kfc4b8  = { kind = 'ammo',   weapon = 'b2bfd847' }, -- GR-8 Recoilless Rifle
    uubzxyb = { kind = 'ammo',   weapon = '83d1036e' }, -- FAF-14 Spear
    oxgf3v  = { kind = 'ammo',   weapon = '8a3c6fee' }, -- RL-77 Airburst
    zd15_ke = { kind = 'ammo',   weapon = '656d507b' }, -- StA-X3 W.A.S.P.
    m4hit2  = { kind = 'ammo',   weapon = 'a4eff4fa' }, -- AMW-20
    gm_1w9  = { kind = 'belt',   weapon = '15f1a9f0' }, -- B/FLAM-80 Cremator
    wsf9spc = { kind = 'belt',   weapon = '6b47e064' }, -- GL-28 Belt-Fed GL
    raqnyi  = { kind = 'belt',   weapon = 'b3246bb7' }, -- M-1000 Maxigun
}

local FUEL_TIDS = {
    ['def25ee4']=true, ['104184f7']=true, ['0fe87029']=true, ['2166c7a1']=true,
    ['15f1a9f0']=true, ['f8508b98']=true, ['66f5d393']=true, ['2ddd091d']=true,
}
local HEAT_SLOTS = {'primary', 'secondary', 'support'}
local HEAT_SLOT_RANK = { primary = 1, secondary = 2, support = 3 }
local LASER_TYPES = {
    ['366d3622'] = 'LAS-99', ['17783758'] = 'LAS-44', ['d100e0c8'] = 'LAS-98',
    ['9d474323'] = 'LAS-98', ['fb8c4465'] = 'LAS-98',
    ['42a6b5ba'] = 'LAS-5',  ['3622f8dc'] = 'LAS-12', ['7dce85e3'] = 'LAS-13',
    ['d496b132'] = 'LAS-16', ['960653cb'] = 'LAS-17', ['e3d29b1f'] = 'LAS-22',
    ['feae4480'] = 'LAS-7',  ['0fab788f'] = 'LAS-7',  ['4e87d68d'] = 'LAS-58',
}

-- Weapon network type ID -> minimalist magazine icon slug (v1.3)
local WM_MAG_ICON = {
    -- Rockets / Anti-Tank / Missiles / Speargun
    ['b2bfd847'] = 'ui_mag_rocket', ['83d1036e'] = 'ui_mag_rocket', ['8a3c6fee'] = 'ui_mag_rocket',
    ['656d507b'] = 'ui_mag_rocket', ['603f3825'] = 'ui_mag_rocket', ['6ec2a850'] = 'ui_mag_rocket',
    ['c0ff5282'] = 'ui_mag_rocket', ['d724a2f9'] = 'ui_mag_rocket', ['3d538455'] = 'ui_mag_rocket',
    ['118f3c7c'] = 'ui_mag_rocket', ['2df95dfe'] = 'ui_mag_rocket', ['a88284b9'] = 'ui_mag_rocket', ['fd585726'] = 'ui_mag_rocket',
    -- Stripper clips / Autocannon clips / Revolver / Lever-action
    ['7bfb2e06'] = 'ui_mag_clip', ['3b60cae4'] = 'ui_mag_clip',
    ['fc1ece86'] = 'ui_mag_clip', ['f18d75e5'] = 'ui_mag_clip',
    -- Grenade launchers / Grenade pistols
    ['8c0aee6e'] = 'ui_mag_grenade', ['6b47e064'] = 'ui_mag_grenade', ['e1f10066'] = 'ui_mag_grenade',
    ['17b02218'] = 'ui_mag_grenade', ['16425925'] = 'ui_mag_grenade', ['362577f7'] = 'ui_mag_grenade',
    ['36fcbd00'] = 'ui_mag_grenade',
    -- Crossbow bolts
    ['eb38d34e'] = 'ui_mag_bolt',
    -- Chemical sterilizer canister
    ['2ddd091d'] = 'ui_mag_chem',
    -- Flamethrower fuel canisters
    ['def25ee4'] = 'ui_mag_fuel', ['104184f7'] = 'ui_mag_fuel', ['0fe87029'] = 'ui_mag_fuel',
    ['2166c7a1'] = 'ui_mag_fuel', ['15f1a9f0'] = 'ui_mag_fuel', ['f8508b98'] = 'ui_mag_fuel',
    ['66f5d393'] = 'ui_mag_fuel',
    -- Laser heat-sinks, plasma cells, railgun & arc/melta
    ['d496b132'] = 'ui_mag_cell', ['960653cb'] = 'ui_mag_cell', ['42a6b5ba'] = 'ui_mag_cell',
    ['4e87d68d'] = 'ui_mag_cell', ['0fab788f'] = 'ui_mag_cell', ['feae4480'] = 'ui_mag_cell',
    ['9d474323'] = 'ui_mag_cell', ['d100e0c8'] = 'ui_mag_cell', ['fb8c4465'] = 'ui_mag_cell',
    ['366d3622'] = 'ui_mag_cell', ['17783758'] = 'ui_mag_cell', ['3622f8dc'] = 'ui_mag_cell',
    ['7dce85e3'] = 'ui_mag_cell', ['e3d29b1f'] = 'ui_mag_cell', ['a41ddfcd'] = 'ui_mag_cell',
    ['ba161726'] = 'ui_mag_cell', ['2605e68d'] = 'ui_mag_cell', ['6cc38f79'] = 'ui_mag_cell',
    ['314a1bf5'] = 'ui_mag_cell', ['303d2220'] = 'ui_mag_cell', ['26acc614'] = 'ui_mag_cell',
    ['f2c595ea'] = 'ui_mag_cell', ['33a9a66c'] = 'ui_mag_cell', ['903649ec'] = 'ui_mag_cell',
    -- Shotgun shells
    ['aca565f4'] = 'ui_mag_shell', ['193ffddf'] = 'ui_mag_shell', ['bd5f17dd'] = 'ui_mag_shell',
    ['9c06f074'] = 'ui_mag_shell', ['437d9eed'] = 'ui_mag_shell', ['6876b30a'] = 'ui_mag_shell',
    ['3478da46'] = 'ui_mag_shell', ['3f87a7e8'] = 'ui_mag_shell', ['32fba243'] = 'ui_mag_shell',
    ['5e0cd6f6'] = 'ui_mag_shell',
    -- Drum mags & Machine guns
    ['b30f446f'] = 'ui_mag_drum', ['1962a5a9'] = 'ui_mag_drum', ['e645b6ee'] = 'ui_mag_drum',
    ['eed3b279'] = 'ui_mag_drum', ['3d7ed060'] = 'ui_mag_drum', ['521229d8'] = 'ui_mag_drum',
    ['7ea9ed9a'] = 'ui_mag_drum', ['c3457794'] = 'ui_mag_drum', ['0df6deff'] = 'ui_mag_drum',
    ['1fffb81f'] = 'ui_mag_drum', ['9e18f0cf'] = 'ui_mag_drum', ['b3246bb7'] = 'ui_mag_drum',
    ['9c2e7f43'] = 'ui_mag_drum',
    -- Submachine gun stick mags
    ['11d8c98b'] = 'ui_mag_smg', ['61e573c5'] = 'ui_mag_smg', ['5590232e'] = 'ui_mag_smg',
    ['22929ccb'] = 'ui_mag_smg', ['ab38cade'] = 'ui_mag_smg', ['942a0601'] = 'ui_mag_smg',
    ['4321fb69'] = 'ui_mag_smg', ['69971ef9'] = 'ui_mag_smg', ['cd0e4b4a'] = 'ui_mag_smg',
    -- Pistols
    ['4daea8e1'] = 'ui_mag_pistol', ['3e51c09b'] = 'ui_mag_pistol', ['c7dfd9eb'] = 'ui_mag_pistol',
    ['efa02c2f'] = 'ui_mag_pistol', ['b4ac0dfa'] = 'ui_mag_pistol', ['f94a73b3'] = 'ui_mag_pistol',
    ['1d3b01d7'] = 'ui_mag_pistol', ['2ac9b588'] = 'ui_mag_pistol', ['c920c2d3'] = 'ui_mag_pistol',
    ['1220e497'] = 'ui_mag_pistol',
}

local function resolve_mag_icon(tid, w, has_heat, is_fuel, is_bp_weapon, cap, shell_mode)
    if tid and WM_MAG_ICON[tid] then return WM_MAG_ICON[tid] end
    if is_fuel then return 'ui_mag_fuel' end
    if has_heat then return 'ui_mag_cell' end
    if w.slot == 'support' and cap == 1 and (is_bp_weapon or w.backpack_fed == true) then return 'ui_mag_rocket' end
    if w.slot == 'support' and cap and cap >= 50 then return 'ui_mag_drum' end
    if w.slot == 'secondary' and cap == 1 then return 'ui_mag_grenade' end
    if w.slot == 'secondary' then return 'ui_mag_pistol' end
    if cap and cap >= 60 then return 'ui_mag_drum' end
    if shell_mode or w.ammo_type == 'rounds' then return 'ui_mag_shell' end
    return 'ui_mag'
end

local RAILGUN_ID = '26acc614'
local EPOCH_ID = '314a1bf5'
local DOUBLE_EDGE_ID = '960653cb'
local QUASAR_COOLDOWN_EST = 15.0
local EPOCH_FULL_DMG = 2.6
local EPOCH_EXPLODE = 3.25
local RAILGUN_SAFE_CAP = 0.70
local RAILGUN_WARN = 0.94

local function sort_desc(a, b) return a > b end

local function rpm_tier(val, lv)
    if type(lv) ~= 'table' or #lv < 2 then return 'mid' end
    if #lv == 3 then
        for index, rate in ipairs(lv) do
            if math.abs(val - rate * 0.9) <= 1.5 then
                return index == 1 and 'low' or index == 3 and 'high' or 'mid'
            end
        end
        if val < (lv[1] + lv[2]) / 2 then return 'low' end
        return val > (lv[2] + lv[3]) / 2 and 'high' or 'mid'
    end
    local lo, hi = lv[1], lv[#lv]
    if hi <= lo then return 'mid' end
    local f = (val - lo) / (hi - lo)
    if f < 0.34 then return 'low' elseif f < 0.67 then return 'mid' else return 'high' end
end

local function heat_frac(h)
    local f = tonumber(h.frac)
    if f and f == f then return clamp(f, 0, 1) end
    local v, m = tonumber(h.value), tonumber(h.max)
    if v and v == v and m and m > 0 then return clamp(v / m, 0, 1) end
    return nil
end

-- Verified per-weapon base reload durations (seconds at speed = 1.0): { tactical, empty }
-- Automatically scaled by engine w.reload.speed (e.g. Siege-Ready +30%) and tightly refined by live w.reload.elapsed.
local WM_RELOAD_DUR = {
    -- Support weapons
    ['26acc614'] = { 1.15, 1.15 }, -- RS-422 Railgun
    ['b2bfd847'] = { 5.50, 5.50 }, -- GR-8 Recoilless Rifle
    ['83d1036e'] = { 4.60, 4.60 }, -- FAF-14 Spear
    ['a88284b9'] = { 3.50, 4.00 }, -- DI-2 Shield Piercer
    ['8a3c6fee'] = { 6.50, 6.50 }, -- RL-77 Airburst Rocket Launcher
    ['7bfb2e06'] = { 1.70, 4.50 }, -- AC-8 Autocannon (1 clip vs 2 clips)
    ['656d507b'] = { 5.00, 5.00 }, -- StA-X3 W.A.S.P. Launcher
    ['521229d8'] = { 3.00, 3.50 }, -- M-105 Stalwart
    ['e645b6ee'] = { 3.50, 4.00 }, -- MG-43 Machine Gun
    ['9e18f0cf'] = { 5.50, 6.00 }, -- MG-206 Heavy Machine Gun
    ['a4eff4fa'] = { 2.50, 3.40 }, -- AMW-20 Apex
    ['b697955d'] = { 2.50, 3.40 }, -- APW-1 Anti-Materiel Rifle
    ['8c0aee6e'] = { 3.00, 3.50 }, -- GL-21 Grenade Launcher
    ['e1f10066'] = { 3.20, 3.80 }, -- GL-52 De-Escalator
    ['314a1bf5'] = { 4.00, 4.00 }, -- PLAS-45 Epoch
    ['d100e0c8'] = { 3.00, 3.00 }, -- LAS-98 Laser Cannon
    ['2df95dfe'] = { 2.60, 2.60 }, -- S-11 Speargun
    ['2ddd091d'] = { 2.80, 2.80 }, -- TX-41 Sterilizer
    ['f2c595ea'] = { 2.80, 3.20 }, -- 40-K Meltagun
    -- Primaries
    ['15ae0889'] = { 2.40, 4.45 }, -- R-36 Eruptor
    ['eb38d34e'] = { 2.40, 3.30 }, -- CB-9 Exploding Crossbow
    ['82a8d3c2'] = { 2.80, 3.50 }, -- JAR-5 Dominator
    ['ba161726'] = { 2.40, 3.20 }, -- PLAS-101 Purifier
    ['6cc38f79'] = { 2.50, 3.20 }, -- PLAS-39 Accelerator Rifle
    ['303d2220'] = { 2.40, 3.10 }, -- SG-8P Punisher Plasma
    ['104184f7'] = { 2.60, 2.60 }, -- FLAM-66 Torcher
    ['42a6b5ba'] = { 2.60, 2.60 }, -- LAS-5 Scythe
    ['d496b132'] = { 2.50, 2.50 }, -- LAS-16 Sickle
    ['960653cb'] = { 2.50, 2.50 }, -- LAS-17 Double-Edge Sickle
    ['7dce85e3'] = { 2.50, 2.50 }, -- LAS-13 Trident
    ['3622f8dc'] = { 2.40, 2.40 }, -- LAS-12 Sai
    ['61e573c5'] = { 2.00, 2.60 }, -- SMG-37 Defender
    ['5590232e'] = { 2.00, 2.60 }, -- SMG-72 Pummeler
    ['ab38cade'] = { 2.50, 3.20 }, -- SMG-32 Reprimand
    ['c4235b66'] = { 2.00, 2.80 }, -- AR-23L Liberator Legacy
    ['3244dc49'] = { 2.20, 3.00 }, -- AR/GL-21 One-Two
    ['8fcdd35c'] = { 2.20, 3.00 }, -- AR-11 Arbitrator
    ['9f16a5a2'] = { 2.20, 3.00 }, -- R-4 Hyena
    ['17b02218'] = { 2.80, 3.40 }, -- GL-15 Evictor
    -- Secondaries
    ['362577f7'] = { 2.30, 2.30 }, -- GP-31 Grenade Pistol
    ['36fcbd00'] = { 2.50, 2.50 }, -- GP-20 Ultimatum
    ['3e51c09b'] = { 1.60, 2.15 }, -- P-19 Redeemer
    ['c7dfd9eb'] = { 1.65, 2.20 }, -- P-113 Verdict
    ['0fe87029'] = { 2.30, 2.30 }, -- P-72 Crisper
    ['2166c7a1'] = { 2.30, 2.30 }, -- P-72 Crisper
    ['feae4480'] = { 2.20, 2.20 }, -- LAS-7 Dagger
    ['4e87d68d'] = { 2.20, 2.20 }, -- LAS-58 Talon
    ['c920c2d3'] = { 1.75, 2.30 }, -- P-92 Warrant
    ['1d3b01d7'] = { 1.75, 2.30 }, -- P-35 Re-Educator
    ['f94a73b3'] = { 1.90, 2.40 }, -- P-34 Breacher
    ['fd585726'] = { 2.20, 2.20 }, -- P-33 Missile Pistol
    ['1220e497'] = { 1.85, 2.40 }, -- P/40-K Bolt Pistol
    ['2ac9b588'] = { 1.75, 2.30 }, -- P-69 Veto
    ['3b60cae4'] = { 2.30, 2.50 }, -- P-4 Senator (speedloader when empty)
}

local RIG_BY_MODEL = {}
if Rigs and type(Rigs.RELOAD) == 'table' then
    for tid, rig in pairs(Rigs.RELOAD) do
        if type(rig) == 'table' then
            if type(rig.model) == 'string' then
                local mh = rig.model:lower()
                local prev = RIG_BY_MODEL[mh]
                RIG_BY_MODEL[mh] = (prev == nil or prev == rig) and rig or false
            end
            if not WM_RELOAD_DUR[tid] and type(rig.layers) == 'table' then
                local lo, hi = nil, nil
                for _, states in pairs(rig.layers) do
                    if type(states) == 'table' then
                        for _, clip in pairs(states) do
                            if type(clip) == 'table' then
                                local d = (tonumber(clip[1]) or 0) - (tonumber(clip[2]) or 0)
                                if d >= 0.70 then
                                    lo = lo and math.min(lo, d) or d
                                    hi = hi and math.max(hi, d) or d
                                end
                            end
                        end
                    end
                end
                if lo and hi then
                    WM_RELOAD_DUR[tid] = { lo, hi }
                end
            end
        end
    end
end

local function anim_v3_xyz(S, v)
    if v == nil then return nil end
    local ok, x, y, z = pcall(function() return v.x, v.y, v.z end)
    if ok and finite(x) and finite(y) and finite(z) then return x, y, z end
    local V = S.Vector3
    if V and type(V.to_elements) == 'function' then
        ok, x, y, z = pcall(V.to_elements, v)
        if ok and finite(x) and finite(y) and finite(z) then return x, y, z end
    end
    return nil
end

local function anim_unit_dist2(S, u, node, x, y, z)
    local U = S.Unit
    if not u or wm_call(U.alive, u) ~= true then return nil end
    local cnt = wm_call(U.num_scene_graph_items, u)
    if not finite(cnt) or cnt < 1 or cnt % 1 ~= 0 then return nil end
    if node == nil then node = (cnt == 1) and 0 or 1 end
    if not finite(node) or node < 0 or node >= cnt or node % 1 ~= 0 then return nil end
    local ux, uy, uz = anim_v3_xyz(S, wm_call(U.world_position, u, node))
    if ux then return (ux - x) ^ 2 + (uy - y) ^ 2 + (uz - z) ^ 2 end
    return nil
end

local function make_reload_anim_reader()
    local ac = {}
    local AVATAR_HEX = '4d1c334d294dfa97'

    local function find_body(S, world, now, me)
        local x, y, z = anim_v3_xyz(S, me.position)
        if not x then return nil end
        local bound = ac.body and anim_unit_dist2(S, ac.body, nil, x, y, z)
        if now < (ac.body_at or 0) then
            if bound and bound <= 1.44 then return ac.body end
            return nil
        end
        ac.body_at, ac.body = now + 0.30, nil
        local id64 = wm_call(S.IdString64.from_hex, AVATAR_HEX)
        local found = id64 and wm_call(S.World.units_by_resource, world, id64)
        if type(found) ~= 'table' then return nil end
        local closest, next_closest, best, cnt = 1.44, math.huge, nil, 0
        for _, u in pairs(found) do
            cnt = cnt + 1
            if cnt > 32 then return nil end
            local d = anim_unit_dist2(S, u, nil, x, y, z)
            if d and d < closest then
                if best then next_closest = closest end
                closest, best = d, u
            elseif d and d < next_closest then
                next_closest = d
            end
        end
        if best and next_closest - closest >= 0.08 then ac.body = best end
        return ac.body
    end

    local function find_gun(S, world, now, body, rig)
        local U = S.Unit
        if ac.anchor_body ~= body then
            ac.anchor_body, ac.node, ac.gun, ac.gun_at = body, nil, nil, 0
        end
        if ac.node == nil and wm_call(U.has_node, body, 'attach_hand_r') == true then
            ac.node = wm_call(U.node, body, 'attach_hand_r')
        end
        if ac.node == nil then return nil end
        local x, y, z = anim_v3_xyz(S, wm_call(U.world_position, body, ac.node))
        if not x then return nil end
        local hoff = rig.hand_offset or 0
        local lo = math.max(0, hoff - 0.04) ^ 2
        local hi = (hoff + 0.04) ^ 2
        if now < (ac.gun_at or 0) then
            local gd = ac.gun and anim_unit_dist2(S, ac.gun, 1, x, y, z)
            if gd and gd >= lo and gd <= hi then return ac.gun end
            return nil
        end
        ac.gun_at, ac.gun = now + 0.18, nil
        local id64 = wm_call(S.IdString64.from_hex, rig.model)
        local found = id64 and wm_call(S.World.units_by_resource, world, id64)
        if type(found) ~= 'table' then return nil end
        local match, cnt = nil, 0
        for _, u in pairs(found) do
            cnt = cnt + 1
            if cnt > 32 then return nil end
            local gd = anim_unit_dist2(S, u, 1, x, y, z)
            if gd and gd >= lo and gd <= hi then
                if match and match ~= u then return nil end
                match = u
            end
        end
        ac.gun = match
        return match
    end

    local function unit_states(U, u)
        if not u or wm_call(U.has_animation_state_machine, u) ~= true then return nil end
        local st = { pcall(U.animation_get_state, u) }
        if st[1] == true then return st end
        return nil
    end

    return function(now, me, w, world, tid, epoch)
        if not (world and me and me.entity and w and Rigs) then return nil end
        local S = rawget(_G, 'stingray')
        if not (S and S.World and S.Unit and S.IdString64) then return nil end
        local U = S.Unit
        if world ~= ac.world or epoch ~= ac.epoch or me.entity ~= ac.entity then
            ac = { world = world, epoch = epoch, entity = me.entity }
        end
        if w.entity ~= ac.weapon or w.slot ~= ac.slot or tid ~= ac.tid then
            ac.weapon, ac.slot, ac.tid = w.entity, w.slot, tid
            ac.gun_at, ac.gun = 0, nil
        end
        local body = find_body(S, world, now, me)
        if not body then return nil end
        if tid == SILO_ID then return find_gun(S, world, now, body, SILO_MODEL) ~= nil end
        local bs = unit_states(U, body)
        local b_st = bs and bs[13] or nil
        if b_st == nil or type(U.animation_layer_info) ~= 'function' then return nil end
        local ok, el, len = pcall(U.animation_layer_info, body, 11)
        if not (ok and finite(el) and finite(len) and el >= 0 and len > 0.15) then return nil end

        local rig = tid and Rigs.RELOAD and Rigs.RELOAD[tid] or nil
        if rig and type(rig.layers) == 'table' then
            local gun = find_gun(S, world, now, body, rig)
            local gs = gun and unit_states(U, gun) or nil
            if gs then
                local matched, l_idx, g_st
                for idx, allowed in pairs(rig.layers) do
                    local id = gs[idx + 2]
                    if id ~= nil and allowed[id] then
                        if matched then matched = nil; break end
                        matched, l_idx, g_st = allowed[id], idx, id
                    end
                end
                if matched then
                    local expected, tail = matched[1], matched[2] or 0
                    if math.abs(len - expected) <= math.max(0.20, expected * 0.35) then
                        return el, math.min(len, expected), tostring(l_idx) .. ':' .. tostring(g_st) .. ':' .. tostring(b_st), tail, true
                    end
                end
            end
        end
        -- Unrigged / new Dec 8 weapons layer-11 fallback
        if len >= 0.85 and len <= 10.5 and el <= len + 0.05 then
            return el, len, 'B:' .. tostring(b_st), math.min(0.09, len * 0.14), false
        end
        return nil
    end
end

local function estimate_reload_dur(tid, ent, slot, cap, ammo_type, is_heat_bar, dur_empty, learned)
    local wid = tid or (tostring(slot or '?') .. ':' .. tostring(cap or 0) .. ':' .. (is_heat_bar and 'H' or tostring(ammo_type or 'B')))
    local suf = dur_empty and ':E' or ':T'
    local key = wid .. suf
    local ent_key = (ent ~= nil) and ('E:' .. tostring(ent) .. suf) or nil
    if learned[key] then return learned[key], key, ent_key end
    if ent_key and learned[ent_key] then return learned[ent_key], key, ent_key end

    local base
    local row = tid and WM_RELOAD_DUR[tid] or nil
    if row then
        base = dur_empty and row[2] or row[1]
    elseif is_heat_bar then
        base = (slot == 'secondary') and 2.20 or ((slot == 'support') and 3.00 or 2.55)
    elseif cap == 1 then
        base = (slot == 'secondary') and 2.25 or ((slot == 'support') and 3.80 or 2.50)
    elseif slot == 'secondary' then
        base = dur_empty and 2.25 or 1.70
    elseif slot == 'support' then
        base = (cap and cap >= 70) and (dur_empty and 4.50 or 3.50) or (dur_empty and 3.50 or 2.80)
    elseif cap and cap >= 60 then
        base = dur_empty and 3.40 or 2.60
    else
        base = dur_empty and 2.85 or 2.05
    end
    return base, key, ent_key
end

function M.new()
    local WM = {
        verified = {}, schema_retry = {}, has_held = {}, zero_seen = {}, rpm_adj = {}, rpm_seen = {},
        objects = {}, ids = {}, refresh = 0,
        bound = nil, session = nil, epoch = nil,
        next_read = 0, last_id = nil, last_slot = nil, last_result = nil, out = nil,
        G = nil, N = nil,
    }
    local ST = {
        paused_stage = {}, slot_entities = {}, weapon_ids = {}, heat_kind = {}, bg_heat = {},
        bg_cands = { {}, {}, {} },
        epoch = nil,
        quasar_cd = nil,
        epoch_charge = nil,
        rld = {
            active = false, entity = nil, slot = nil, start_t = 0,
            start_rounds = 0, start_heat = nil, cap = 0, dur = 2.1, base_dur = 2.1, spd = 1.0,
            key = nil, ent_key = nil, shell_key = nil, tid_bound = false, dur_empty = false, ammo_type = nil,
            is_empty = false, is_heat = false, resumed = false, last_kind = 'tactical',
            shell_mode = false, shell_t = 0, shell_dur = 0.52, last_r = 0,
            has_hub_el = false, hub_el_raw = 0, hub_el_start = 0, hub_el_anim = 0, hub_el_t = 0, peak_el = 0,
            flash_until = 0,
            anim_floor = 0, anim_st = nil, anim_len = nil, anim_last = nil, anim_prog = 0,
            full_t = nil, unrigged_ok = false,
        },
        el_prescaled = nil,
        learned_reload = {},
        bp_peak = {},
        pack_cache = { ent = nil, sess = nil, goid = nil, kind = nil, weapon = nil, next_t = 0, tried = {} },
        read_anim = make_reload_anim_reader(),
        out = {
            visible = false,
            holding_item = false,
            arc_mode = 'hidden',
            arc_frac = 0,
            reload_kind = nil,
            cells_total = 0,
            cells_filled = 0,
            over_cap = false,
            warn_start = nil,
            crit_mark = nil,
            danger_zone = false,
            alert = 'normal',
            rounds_str = '',
            show_mags = false,
            mag_icon = 'ui_mag',
            mags_str = '',
            mags_low = false,
            mode_icon1 = nil,
            mode_icon2 = nil,
            mode_unsafe = false,
            tid = nil,
        },
    }

    local function release_weapon()
        WM.last_id, WM.last_slot, WM.bound = nil, nil, nil
        WM.last_result, WM.out, WM.missing_since = nil, nil, nil
        WM.next_read, WM.pending, WM.use_generic = 0, false, false
        WM.retry_at, WM.reason, WM.draw_until, WM.draw_reads = nil, nil, nil, 0
    end

    local function wm_reset()
        release_weapon()
        WM.objects = {}
        WM.formats = {}
        WM.present = {}
        WM.direct_done, WM.log_at, WM.logged = nil, nil, {}
        WM.verified = {}
        WM.schema_retry = {}
        WM.has_held = {}
        WM.ids = {}
        WM.list_session, WM.list_peer, WM.list_ready = nil, nil, false
        WM.refresh = 0
        WM.session, WM.belt_remote = nil, nil
    end

    local function wm_env()
        if not WM.G then
            local SR = rawget(_G, 'stingray')
            if type(SR) == 'table' and type(SR.GameSession) == 'table' and type(SR.Network) == 'table' then
                WM.G, WM.N = SR.GameSession, SR.Network
            end
        end
        return WM.G
    end

    local function wm_has(t, role)
        local row = WM_ROLES[role]
        return row ~= nil and t.roles:find(row[2], 1, true) ~= nil
    end

    local function wm_field(s, id, t, role)
        local row = WM_ROLES[role]
        local fields = WM.verified[t.name]
        if row and fields and fields[role]
           and wm_call(WM.G.game_object_exists, s, id) == true then
            return wm_call(WM.G.game_object_field, s, id, row[1])
        end
        return nil
    end

    local function wm_valid(t, now)
        if WM.verified[t.name] then return true end
        local support = WM_SLOTS[t.id] == 3 and t.id ~= C4_ID and t.id ~= SILO_ID
        if support then
            if now < (WM.schema_retry[t.name] or 0) then return false end
            WM.schema_retry[t.name] = now + 0.25
        end
        local info = wm_call(WM.N.object_info, t.name)
        if type(info) ~= 'table' or type(info.fields) ~= 'table' then
            return false
        end
        local found = {}
        for _, f in pairs(info.fields) do
            if type(f) == 'table' and f.id ~= nil then
                local fid = norm_type(f.id)
                if fid then found[fid] = true end
            end
        end
        local fields = {}
        for role, row in pairs(WM_ROLES) do
            if wm_has(t, role) and found[norm_str(row[3])] then fields[role] = true end
        end
        if not fields.owner or (wm_has(t, 'carry') and not fields.carry)
           or (wm_has(t, 'floor') and not fields.floor)
           or (t.id == C4_ID and not fields.options)
           or (t.id == SILO_ID and not fields.guide)
           or (support and WM_OPTIONS[t.id] and not fields.options)
           or (SUPPORT_RPM[t.id] and not fields.rpm)
           or (t.id == RAILGUN_ID and not fields.fire_mode)
           or (wm_has(t, 'fire_mode') and not fields.fire_mode and not (WM_OPTIONS[t.id] and fields.options)
               and not (SUPPORT_RPM[t.id] and fields.rpm)) then
            return false
        end
        WM.has_held[t.name] = (found['3132608f'] == true)
        WM.schema_retry[t.name] = nil
        WM.verified[t.name] = fields
        return true
    end

    local function wm_read_held(s, id, t)
        if WM.has_held[t.name] and wm_call(WM.G.game_object_exists, s, id) == true then
            return wm_call(WM.G.game_object_field, s, id, 'jkcsuw')
        end
        return nil
    end

    local function wm_other_slot(me, id)
        local cur = me and me.weapon and me.weapon.slot
        if not cur then return false end
        local slots = type(me.loadout) == 'table' and me.loadout or me
        for _, slot_name in ipairs(OWNED_SLOTS) do
            if slot_name ~= cur then
                local item = slots[slot_name]
                local stored = type(me.weapons) == 'table' and me.weapons[slot_name] or nil
                local same = type(item) == 'table' and item.entity == id
                local alias = TACTICAL_BELT_SLOTS[cur] and slot_name == 'support' and same
                    and item.held == true and (not stored or stored == id)
                if (same or stored == id) and not alias then return true end
            end
        end
        return false
    end

    local function wm_local_weapon(session, id, entry, peer, slot, equipped)
        local owner = norm_str(wm_field(session, id, entry, 'owner'))
        if not owner then return nil end
        if owner ~= peer then return false end
        if wm_has(entry, 'carry') then
            local carry = wm_field(session, id, entry, 'carry')
            if not finite(carry) then return nil end
            if carry % 4 ~= 0 and (entry.id == SILO_ID or not equipped) then return false end
        elseif slot ~= 2 and not (equipped and WM_SLOTS[entry.id] == slot) then
            return false
        end
        local floor = wm_field(session, id, entry, 'floor')
        if entry.id == SILO_ID then return floor == 32767 end
        return not finite(floor) or floor == 32767
    end

    local function owned_ids(session, local_peer, now)
        if WM.list_session == session and WM.list_peer == local_peer and now < WM.refresh then
            if WM.list_ready then return WM.ids end
            return nil
        end
        WM.list_session, WM.list_peer, WM.list_ready = session, local_peer, false
        WM.refresh = now + 0.15
        local owned = wm_call(WM.G.objects_owned_by, session, local_peer)
        if type(owned) ~= 'table' then return nil end
        local ids, seen = {}, {}
        for _, id in pairs(owned) do
            if finite(id) and id >= 0 and id < 32767 and id == math.floor(id) and not seen[id] then
                seen[id] = true
                ids[#ids + 1] = id
            end
        end
        for id in pairs(WM.objects) do if not seen[id] then WM.objects[id] = nil end end
        if WM.belt_remote and not seen[WM.belt_remote.id] then WM.belt_remote = nil end
        table.sort(ids, sort_desc)
        WM.ids, WM.present, WM.list_ready, WM.refresh = ids, seen, true, now + 0.5
        return ids
    end

    local function ammo_matches(session, id, entry, weapon, belt, equipped)
        if wm_has(entry, 'heat') then
            local heat = type(weapon.heat) == 'table' and weapon.heat.value
            if not finite(heat) then return false end
            local measured = wm_field(session, id, entry, 'heat')
            return finite(measured) and math.abs(measured - heat) <= 16
        end
        if weapon.ammo_type == 'heat' then return false end
        if weapon.slot == 'support' and weapon.backpack_fed and equipped
            and (entry.id == '6b47e064' or entry.id == 'b3246bb7') then
            return true
        end
        if not finite(weapon.rounds) then
            return weapon.slot == 'support' and (equipped or weapon.ammo_type == nil)
                or belt and entry.id == C4_ID
        end
        local rounds = wm_field(session, id, entry, 'rounds')
        if not finite(rounds) then
            local first = wm_field(session, id, entry, 'slot0')
            local second = wm_field(session, id, entry, 'slot1')
            if weapon.shared_pool and finite(first) and finite(second) then
                rounds = first + second
            else
                rounds = wm_field(session, id, entry, 'selected') == 1 and second or first
            end
        end
        if not finite(rounds) then return false end
        local chamber = wm_field(session, id, entry, 'chamber')
        if weapon.chambered ~= false and (chamber == false or chamber == 0) then
            if weapon.chambered == nil and rounds == weapon.rounds then return true end
            if SINGLE_LAUNCHER[entry.id] and weapon.capacity == 1 and rounds == 1 and weapon.rounds == 1 then
                return true
            end
            rounds = rounds + 1
        end
        return rounds == weapon.rounds
    end

    local function identify(session, id, record, group, candidates)
        if record.t then
            if wm_call(WM.G.game_object_exists, session, id) ~= true then WM.objects[id] = nil; return nil end
            if wm_call(WM.G.game_object_is_type, session, id, record.t.name) == true then return record.t end
            record = {}
            WM.objects[id] = record
        end
        local cursor = record[group] or 1
        local limit = not WM.use_generic and SLOT_COUNT[group] or #candidates
        if record.skip or cursor > limit then return nil end
        if record.format and WM.formats[record.format] then record.skip = true; return nil end
        if WM.direct_pending and record.probed and group ~= BELT_GROUP then WM.pending = true; return nil end
        if WM.budget <= 0 or WM.tests <= 0 then WM.pending = true; return nil end
        WM.budget = WM.budget - 1
        if wm_call(WM.G.game_object_exists, session, id) ~= true then return nil end
        if not record.probed and type(WM.G.game_object_type) == 'function' then
            local entry, format = direct_type(wm_call(WM.G.game_object_type, session, id))
            if entry then
                if wm_call(WM.G.game_object_is_type, session, id, entry.name) ~= true then return nil end
                WM.formats[format] = true
                record.t = entry
                return entry
            end
            record.probed, record.format = true, format
        end
        if record.format and WM.formats[record.format] then record.skip = true; return nil end
        if WM.direct_pending and group ~= BELT_GROUP then WM.pending = true; return nil end
        if group ~= BELT_GROUP then
            for index = record[BELT_GROUP] or 1, SLOT_COUNT[BELT_GROUP] do
                if WM.tests <= 0 then WM.pending = true; return nil end
                WM.tests = WM.tests - 1
                local remote_type = WM_BY_BELT[index]
                local is_remote = wm_call(WM.G.game_object_is_type, session, id, remote_type.name)
                if is_remote == true then record.t = remote_type; return remote_type end
                if is_remote == nil then break end
                record[BELT_GROUP] = index + 1
            end
        end
        while cursor <= limit do
            if WM.tests <= 0 then record[group] = cursor; WM.pending = true; return nil end
            local candidate = candidates[cursor]
            WM.tests = WM.tests - 1
            local matches = wm_call(WM.G.game_object_is_type, session, id, candidate.name)
            if matches == nil and group == BELT_GROUP and not WM.use_generic then return nil end
            if matches == true then
                record.t = candidate
                return candidate
            end
            cursor = cursor + 1
        end
        record[group] = cursor
    end

    local function silo_shape(weapon)
        if not TACTICAL_BELT_SLOTS[weapon.slot] and finite(weapon.mags_max) and weapon.mags_max > 0 then return false end
        if not (TACTICAL_BELT_SLOTS[weapon.slot] or weapon.slot == 'support')
            or weapon.heat or weapon.ammo_type == 'heat' then return false end
        return (not finite(weapon.rounds) or weapon.rounds <= 1)
            and (not finite(weapon.capacity) or weapon.capacity <= 1
                or (TACTICAL_BELT_SLOTS[weapon.slot] and weapon.capacity == 6))
    end

    local function wm_resolve(session, entity, now, me, pack_kind)
        local weapon = me.weapon
        local slot = WM_SLOT_OF[weapon.slot]
        local belt = TACTICAL_BELT_SLOTS[weapon.slot] == true
        local local_peer = wm_call(WM.N.peer_id)
        local peer = norm_str(local_peer)
        if not peer or peer == '' or (me.peer ~= nil and norm_str(me.peer) ~= peer) then
            WM.reason = 'local-peer'
            return nil
        end
        local current = type(me.loadout) == 'table' and me.loadout[weapon.slot]
        local equipped = type(current) == 'table' and current.held == true and current.entity == entity
        if (type(current) == 'table' and (current.held == false or (current.entity and current.entity ~= entity)))
            or (type(me.weapons) == 'table' and me.weapons[weapon.slot] and me.weapons[weapon.slot] ~= entity) then
            WM.reason = 'inventory-transition'
            return nil
        end
        local bound = WM.bound
        local watching = false
        local ids = owned_ids(session, local_peer, now)
        if not ids then WM.reason = 'local-list'; return nil, nil, bound and bound.peer == peer end
        if bound and bound.peer == peer and WM.present[bound.id] then
            local exists = wm_call(WM.G.game_object_exists, session, bound.id)
            if exists == nil then return nil, nil, true end
            if exists then
                local typed = wm_call(WM.G.game_object_is_type, session, bound.id, bound.t.name)
                if typed == nil then return nil, nil, true end
                if typed then
                    local eligible = wm_local_weapon(session, bound.id, bound.t, peer, slot, equipped)
                    if not eligible or (bound.t.id == SILO_ID and not silo_shape(weapon)) then
                        WM.reason = 'owner-or-carry'
                        return nil, nil, eligible == nil
                    end
                    if not bound.selector or bound.list == ids then return bound.id, bound.t end
                    bound.list = ids
                    local expired = now - (bound.mode_ok_at or bound.started) > MODE_GRACE
                    if not expired and wm_read_held(session, bound.id, bound.t) ~= false then
                        return bound.id, bound.t
                    end
                    watching = true
                end
            end
        end
        if not watching then WM.bound = nil end
        if WM.retry_at and now >= WM.retry_at then
            for id, record in pairs(WM.objects) do if not record.t then WM.objects[id] = nil end end
            WM.retry_at = nil
        end
        local group, candidates = belt and BELT_GROUP or slot, belt and WM_BY_BELT or WM_BY_SLOT[slot]
        local belt_remote = belt and not WM.use_generic
        local has_mags = finite(weapon.mags_max) and weapon.mags_max > 0
        local single = (not finite(weapon.capacity) or weapon.capacity <= 1)
            and (not finite(weapon.rounds) or weapon.rounds <= 1)
            and (belt or not has_mags)
        local linked = weapon.capacity == BELT_BP_DEFAULTS[C4_ID]
            and (belt or (weapon.backpack_fed == true and not has_mags))
            and (weapon.backpack_fed or pack_kind == 'c4')
        local remote_shape = weapon.ammo_type ~= 'heat' and not weapon.heat and (single or linked)
        WM.budget, WM.tests, WM.pending = 128, 512, false
        WM.direct_pending = type(WM.G.game_object_type) == 'function' and not WM.direct_done
        local found, matches, typed, valid, owned = nil, 0, 0, 0, 0
        local held, held_count = nil, 0
        local support_found, support_matches, remote_held_any = nil, 0, false
        local normal_support = slot == 3 and not belt
        local sole_remote
        for _, id in ipairs(ids) do
            local record = WM.objects[id]
            if not record then record = {}; WM.objects[id] = record end
            local entry = identify(session, id, record, group, candidates)
            local remote_type = entry and (entry.id == C4_ID or entry.id == SILO_ID)
            if entry and WM.belt_remote and WM.belt_remote.id == id and entry.id ~= WM.belt_remote.tid then WM.belt_remote = nil end
            local stored_remote = not belt and WM.belt_remote and WM.belt_remote.id == id
                and WM.belt_remote.entity ~= entity
            if entry and not stored_remote and (not belt_remote or remote_type)
                and (entry.id ~= C4_ID or belt or remote_shape)
                and (entry.id ~= SILO_ID or silo_shape(weapon))
                and (belt or not WM_SLOTS[entry.id] or WM_SLOTS[entry.id] == slot) then
                typed = typed + 1
                if wm_valid(entry, now) then
                    valid = valid + 1
                    local eligible = wm_local_weapon(session, id, entry, peer, slot, equipped)
                    local is_held = eligible and slot == 3 and wm_read_held(session, id, entry)
                    if eligible and not (normal_support and remote_type and is_held == false) then
                        owned = owned + 1
                        local detonator = entry.id == SILO_ID or (entry.id == C4_ID and remote_shape)
                        if detonator and not belt then sole_remote = { id = id, t = entry, peer = peer, entity = entity } end
                        if (detonator and belt) or (entry.id ~= SILO_ID and ammo_matches(session, id, entry, weapon, belt, equipped)) then
                            matches = matches + 1
                            found = { id = id, t = entry, peer = peer, entity = entity }
                            if is_held == true then
                                held, held_count = found, held_count + 1
                                if remote_type then remote_held_any = true end
                            end
                            if slot == 3 and not remote_type then
                                support_found, support_matches = found, support_matches + 1
                            end
                        end
                    end
                end
            end
        end
        if WM.direct_pending and WM.budget > 0 then WM.direct_done = true end
        if matches > 1 and slot == 3 and held_count == 1 then
            found, matches = held, 1
        elseif matches > 1 and normal_support and support_matches == 1 and not remote_held_any then
            found, matches = support_found, 1
        end
        if watching and (WM.pending or not normal_support or held_count ~= 1 or found.id == bound.id) then
            if not WM.pending then WM.retry_at = WM.retry_at or now + 5 end
            return bound.id, bound.t
        end
        if WM.pending then WM.reason = 'classifying'; return nil end
        if matches == 0 and owned == 1 and sole_remote then
            found, matches = sole_remote, 1
        end
        if matches == 0 and not WM.use_generic and (not belt or (not remote_shape and (finite(weapon.rounds) or weapon.heat))) then
            WM.use_generic, WM.pending, WM.reason = true, true, 'generic'
            return nil
        end
        if matches ~= 1 then
            WM.reason = matches > 1 and 'ambiguous' or typed == 0 and 'type' or valid == 0 and 'schema'
                or owned == 0 and 'owner-or-carry' or 'ammo'
            if typed == 0 or (slot == 3 and not belt) then
                local retry_draw = belt_remote and WM.draw_reads == 1 and #ids <= 128
                WM.retry_at = WM.retry_at or (retry_draw and now or now + 5)
            end
            return nil
        end
        if normal_support and found.t.id ~= C4_ID and found.t.id ~= SILO_ID then
            found.selector = WM_OPTIONS[found.t.id] and 'options' or SUPPORT_RPM[found.t.id] and 'rpm'
                or found.t.id == RAILGUN_ID and 'fire_mode'
            found.started, found.list = now, ids
        end
        WM.bound = found
        if belt and (found.t.id == C4_ID or found.t.id == SILO_ID) then
            WM.belt_remote = { id = found.id, entity = entity, tid = found.t.id }
        elseif WM.belt_remote and WM.belt_remote.entity == entity and found.t.id ~= WM.belt_remote.tid then
            WM.belt_remote = nil
        end
        WM.retry_at = nil
        return found.id, found.t
    end

    local function wm_zero_learn(tid, z)
        local seen = WM.zero_seen[tid]
        if not seen then seen = {}; WM.zero_seen[tid] = seen end
        seen[z] = true
        local n = 0
        for _ in pairs(seen) do n = n + 1 end
        return n >= 2
    end

    local function mode_field(session, binding, role, now)
        if not WM.verified[binding.t.name][role] then return nil end
        local value = wm_field(session, binding.id, binding.t, role)
        if role == 'guide' then
            if value == 0 or value == 1 then value = value == 1 end
            if type(value) ~= 'boolean' then value = nil end
        else
            value = tonumber(value)
            if not finite(value) or value < 0 or (role ~= 'rpm' and value % 1 ~= 0)
                or (role == 'rpm' and (value < 1 or value >= 10000)) then value = nil end
        end
        if (binding.t.id == RAILGUN_ID and role == 'fire_mode') or binding.t.id == C4_ID then return value end
        local sample = binding[role]
        if value ~= nil then
            if not sample then sample = {}; binding[role] = sample end
            sample.value, sample.at = value, now
            return value
        end
        if sample and now - sample.at <= MODE_GRACE then return sample.value end
        return nil
    end

    local function wm_decode(s, binding, now)
        local t = binding.t
        if t.id == SILO_ID then return { tid = SILO_ID } end
        local out = { tid = t.id }
        if SUPPORT_RPM[t.id] then
            local rate = mode_field(s, binding, 'rpm', now)
            if rate then
                local rounded = math.floor(rate + 0.5)
                local levels = WM_RPM_LEVELS[t.id]
                out.rpm_slug = levels and WM_RPM_ICON[rpm_tier(rounded, levels)] or WM_ICON.AUTO
                out.rpm_text = tostring(rounded) .. ' RPM'
            end
            return out
        end
        local options = mode_field(s, binding, 'options', now)

        local names = WM_OPTIONS[t.id]
        if names and finite(options) then
            out.ammo = names[math.floor(options / names[1]) % 4 + 2]
        end
        if t.id == C4_ID then return out end
        local fm = mode_field(s, binding, 'fire_mode', now)
        local selected = mode_field(s, binding, 'selected', now)
        local guide = mode_field(s, binding, 'guide', now)
        if t.id == '9c06f074' and finite(selected) then
            out.ammo = ({ [0] = 'FLECHETTE', [1] = 'STUN' })[selected]
        end
        local main_barrel = finite(fm) and math.floor(fm / 8) % 2 == 0
        if WM_UB[t.id] and fm then
            out.ammo = WM_UB[t.id][main_barrel and 1 or 2]
        end
        if main_barrel and finite(fm) then
            local v = fm % 8
            if t.id == 'cfaa9ddc' then
                out.mode = ({ [1] = 'AUTO', [4] = 'VOLLEY', [7] = 'TOTAL' })[v]
            elseif t.id == RAILGUN_ID then
                out.mode = ({ [5] = 'SAFE', [6] = 'UNSAFE' })[v]
                out.rail_selected = v
            else
                local modes = WM_FM_VALUES[t.id]
                if modes and (',' .. modes .. ','):find(',' .. tostring(v) .. ',', 1, true) then
                    out.mode = WM_FM_LABEL[v] or (v == 4 and 'VOLLEY' or nil)
                end
            end
        end
        if not out.mode and (guide == true or guide == false) then
            out.mode = guide and 'LASER' or 'NO LASER'
        end
        if finite(options) then
            local z = math.floor(options / 16) % 4
            if z <= 2 and (WM_ZERO_CAPABLE[t.id] or wm_zero_learn(t.id, z)) then
                out.zero_slug = WM_ZERO_ICON[z]
            end
        end

        local rpm = mode_field(s, binding, 'rpm', now)
        if finite(rpm) and rpm > 0 and not wm_has(t, 'heat') then
            local rval = math.floor(rpm + 0.5)
            local rlv = WM_RPM_LEVELS[t.id]
            local adj = (rlv ~= nil) or (WM.rpm_adj[t.id] == true)
            if not adj then
                local pr = WM.rpm_seen[t.id]
                local cold = pr ~= nil and (math.abs(rval - pr.rpm * 0.9) <= 1.5
                                            or math.abs(pr.rpm - rval * 0.9) <= 1.5)
                if pr == nil then
                    WM.rpm_seen[t.id] = { rpm = rval, fm = fm }
                else
                    if pr.cand == rval and finite(pr.fm) and pr.fm == fm then
                        WM.rpm_adj[t.id] = true; adj = true
                    elseif pr.rpm ~= rval and finite(pr.fm) and pr.fm == fm and not cold then
                        pr.cand = rval
                    else
                        pr.cand = nil
                    end
                    pr.rpm, pr.fm = rval, fm
                end
            end
            if adj then
                out.rpm_slug = WM_RPM_ICON[rlv and rpm_tier(rval, rlv) or 'mid']
            end
        end
        if main_barrel and not out.mode and not out.ammo
           and not WM_FM_VALUES[t.id] and not WM_OPTIONS[t.id] and not wm_has(t, 'guide') then
            out.mode = WM_FM_LABEL[fm % 8]
        end
        return out
    end

    local function update_wm(m, me, now, session_ready, pack_kind)
        local w = type(me) == 'table' and me.weapon
        if not (m and m.in_mission and w and type(w.entity) == 'number' and WM_SLOT_OF[w.slot]) then
            if WM.last_id ~= nil then release_weapon() end
            return nil
        end
        if WM.epoch ~= m.epoch then wm_reset(); WM.epoch = m.epoch end
        local conflict = wm_other_slot(me, w.entity)
        if w.entity ~= WM.last_id or w.slot ~= WM.last_slot or conflict then
            release_weapon()
            WM.last_id, WM.last_slot = w.entity, w.slot
            if WM_SLOT_OF[w.slot] == 3 then WM.draw_until = now + DRAW_WINDOW end
            WM.refresh = 0
            if conflict then WM.reason = 'slot-conflict'; return nil end
        end
        if not session_ready or not wm_env() then
            WM.reason = session_ready and 'engine' or 'scene'
            WM.out = nil
            return WM.out
        end
        if now < WM.next_read then
            WM.out = WM.last_result
            return WM.out
        end
        WM.next_read = now + 0.10
        local s = wm_call(WM.N.game_session)
        if not s or wm_call(WM.G.in_session, s) ~= true then
            if WM.session ~= nil then wm_reset(); WM.epoch = m.epoch end
            return nil
        end
        if s ~= WM.session then
            wm_reset(); WM.epoch = m.epoch; WM.session = s
            WM.last_id, WM.last_slot, WM.next_read = w.entity, w.slot, now + 0.10
            if WM_SLOT_OF[w.slot] == 3 then WM.draw_until = now + DRAW_WINDOW end
        end
        local drawing = WM.draw_until and now < WM.draw_until
        if drawing then WM.draw_reads = WM.draw_reads + 1 end
        local retry = drawing and (WM.draw_reads <= 2 and now or now + 0.03)
        WM.pending, WM.reason = false, nil
        local id, t, interrupted = wm_resolve(s, w.entity, now, me, pack_kind)
        if not id or not t then
            local binding = WM.bound
            if interrupted and binding and binding.t.id ~= C4_ID and binding.checked and now - binding.checked <= BIND_GRACE then
                if binding.t.id == RAILGUN_ID then
                    WM.last_result = { tid = binding.t.id }
                end
                WM.out = WM.last_result
                return WM.out
            end
            if drawing and (WM.reason == 'type' or WM.reason == 'generic' or WM.reason == 'local-list') then
                WM.refresh = math.min(WM.refresh, WM.draw_reads == 1 and now or now + 0.10)
            end
            WM.next_read = WM.pending and now or retry or now + 0.20
            WM.last_result, WM.out, WM.bound = nil, nil, nil
            return nil
        end
        WM.bound.checked = now
        WM.last_result = wm_decode(s, WM.bound, now)
        local selector = WM.bound.selector
        if selector and ((selector == 'options' and WM.last_result.ammo)
            or (selector == 'rpm' and WM.last_result.rpm_text)
            or (selector == 'fire_mode' and WM.last_result.mode)) then
            local sample = WM.bound[selector]
            WM.bound.mode_ok_at = sample and sample.at or now
        end
        if drawing and t.id ~= SILO_ID and not WM.last_result.ammo and not WM.last_result.rpm_text
            and (WM_OPTIONS[t.id] or not WM.last_result.mode) then
            WM.next_read = retry
        end
        WM.out = WM.last_result
        return WM.out
    end

    local function classify_deposit_pack(now, bp_ent, dep_max, me, has_c4_sg, has_supply_sg)
        local pc = ST.pack_cache
        if not bp_ent then
            pc.ent, pc.goid, pc.kind, pc.weapon = nil, nil, nil, nil
            return nil, nil
        end
        if pc.ent ~= bp_ent then
            pc.ent, pc.goid, pc.kind, pc.weapon, pc.next_t = bp_ent, nil, nil, nil, 0
        end
        if not wm_env() then
            if has_c4_sg and dep_max == 6 then return 'c4', '6b2c3bed'
            elseif has_supply_sg and dep_max == 4 then return 'supply', nil end
            return pc.kind, pc.weapon
        end
        local s = wm_call(WM.N.game_session)
        local local_peer = s and wm_call(WM.N.peer_id) or nil
        if not s or wm_call(WM.G.in_session, s) ~= true or local_peer == nil then
            pc.sess = nil
            return pc.kind, pc.weapon
        end
        if pc.sess ~= s then
            pc.sess, pc.goid, pc.kind, pc.weapon, pc.tried, pc.next_t = s, nil, nil, nil, {}, 0
        end
        if pc.goid and pc.type_name
           and wm_call(WM.G.game_object_exists, s, pc.goid) == true
           and wm_call(WM.G.game_object_is_type, s, pc.goid, pc.type_name) == true then
            local carry = wm_call(WM.G.game_object_field, s, pc.goid, 'n5jmvf')
            local owner = wm_call(WM.G.game_object_field, s, pc.goid, 'g5g7b9d')
            if finite(carry) and carry % 4 == 0 and norm_str(owner) == norm_str(local_peer) then
                return pc.kind, pc.weapon
            end
            pc.goid, pc.type_name, pc.kind, pc.weapon = nil, nil, nil, nil
        end
        if now < (pc.next_t or 0) then
            if not pc.kind and has_c4_sg and dep_max == 6 then return 'c4', '6b2c3bed'
            elseif not pc.kind and has_supply_sg and dep_max == 4 then return 'supply', nil end
            return pc.kind, pc.weapon
        end
        pc.next_t = now + 0.25
        local ids = owned_ids(s, local_peer, now)
        if not ids then return pc.kind, pc.weapon end
        local budget, hit_cap = 128, false
        for i = 1, #ids do
            local id = ids[i]
            if not pc.tried[id] then
                if budget <= 0 then hit_cap = true; break end
                budget = budget - 1
                if wm_call(WM.G.game_object_exists, s, id) == true then
                    local matched = false
                    for pname, pinfo in pairs(DEPOSIT_PACK_TYPES) do
                        if wm_call(WM.G.game_object_is_type, s, id, pname) == true then
                            matched = true
                            local carry = wm_call(WM.G.game_object_field, s, id, 'n5jmvf')
                            local owner = wm_call(WM.G.game_object_field, s, id, 'g5g7b9d')
                            if finite(carry) and carry % 4 == 0 and norm_str(owner) == norm_str(local_peer) then
                                pc.goid, pc.type_name = id, pname
                                pc.kind, pc.weapon = pinfo.kind, pinfo.weapon
                                return pc.kind, pc.weapon
                            end
                            break
                        end
                    end
                    if not matched then pc.tried[id] = true end
                end
            end
        end
        if not hit_cap then pc.next_t = now + 2.0 end
        if dep_max == 10 then return 'ammo', '7bfb2e06'
        elseif dep_max == 120 then return 'belt', '6b47e064'
        elseif dep_max == 500 then return 'belt', '15f1a9f0'
        elseif dep_max == 1000 then return 'belt', 'b3246bb7'
        elseif has_c4_sg and dep_max == 6 then return 'c4', '6b2c3bed'
        elseif has_supply_sg and dep_max == 4 then return 'supply', nil end
        return nil, nil
    end

    local function make_stage(tid, weapon, rounds, empty, heat, shell)
        local cap = tonumber(weapon.capacity)
        local tactical = estimate_reload_dur(tid, weapon.entity, weapon.slot, cap, weapon.ammo_type, heat, false, ST.learned_reload)
        local duration = estimate_reload_dur(tid, weapon.entity, weapon.slot, cap, weapon.ammo_type, heat, true, ST.learned_reload)
        local marks, is_shell = Stages.resolve(tid, empty, shell, heat, weapon.ammo_type, cap, rounds, tactical, duration)
        if not marks then return end
        return { marks=marks, is_shell=is_shell, tid=tid, cap=cap, start=rounds, heat=heat, empty=empty,
            duration=empty and duration or tactical, saved=0, progress=0 }
    end

    local function ammo_checkpoint(stage, rounds)
        if not stage.empty or stage.is_shell or stage.heat or not rounds or rounds <= 0 then return 0 end
        if stage.tid == '7bfb2e06' then
            if rounds >= (stage.cap or 10) then return stage.marks[2] end
            return rounds >= 5 and stage.marks[1] or 0
        end
        return #stage.marks >= 2 and stage.marks[#stage.marks] or 0
    end

    local function checkpoint(stage, rounds)
        local index = Stages.stage_from_frac(stage.marks, stage.progress) - 1
        local inserted = ammo_checkpoint(stage, rounds)
        if stage.tid == '7bfb2e06' and inserted > 0 then return inserted end
        return math.max(stage.marks[index] or 0, inserted)
    end

    local function pause_stage(st, rounds)
        local stage = st.stage
        if not st.active or not st.entity or not stage or st.shell_mode or stage.is_shell then return end
        if rounds and st.last_r and rounds < st.last_r then return end
        local saved = checkpoint(stage, rounds)
        if saved <= 0 then return end
        stage.saved, stage.progress, stage.at_rounds = saved, saved, rounds or st.last_r
        ST.paused_stage[st.entity] = stage
    end

    local function switch_weapon(weapon)
        local st = ST.rld
        local entity, slot = weapon and weapon.entity, weapon and weapon.slot
        if entity ~= st.entity or slot ~= st.slot then
            if st.active then pause_stage(st, st.last_r) end
            st.active, st.stage, st.shell_mode = false, nil, false
            st.entity, st.slot, st.flash_until = entity, slot, 0
        end
    end

    local function update_reload(me, w, now, tid, is_heat_bar, no_empty_rld, world)
        local st = ST.rld
        local rtab = type(w.reload) == 'table' and w.reload or nil
        local active = (rtab ~= nil and rtab.active == true)
        local rounds = tonumber(w.rounds)
        local cap = tonumber(w.capacity)
        local ent, slot = w.entity, w.slot
        local raw_el = rtab and tonumber(rtab.elapsed) or nil
        local spd_now = clamp((rtab and tonumber(rtab.speed)) or 1.0, 0.4, 3.0)

        local phase = (rtab and tonumber(rtab.phase)) or 0
        local saved = ST.paused_stage[ent]
        local shell = not is_heat_bar and (w.ammo_type == 'rounds' or tid == 'e1f10066' or tid == '3b60cae4'
            or tid == 'fc1ece86' or tid == 'f18d75e5')
            and cap and cap >= 3 and tid ~= '7bfb2e06' and not (tid == '3b60cae4' and rounds == 0)
        if saved and rounds and saved.at_rounds and (rounds < saved.at_rounds or (not active and rounds > saved.at_rounds)) then
            saved, ST.paused_stage[ent] = nil, nil
        end
        if saved and not active and phase == 0 then
            local heat = saved.heat and type(w.heat) == 'table' and heat_frac(w.heat)
            if (heat and (heat <= 0.05 or (saved.initial_heat and heat < saved.initial_heat - 0.15)))
                or (not saved.heat and rounds and rounds > 0) then
                saved, ST.paused_stage[ent] = nil, nil
            end
        end
        if saved and tid and saved.tid ~= tid then
            local resolved = make_stage(tid, w, saved.start, saved.empty, is_heat_bar, shell)
            if resolved and not resolved.is_shell then
                resolved.progress, resolved.initial_heat = saved.progress, saved.initial_heat
                resolved.saved = checkpoint(resolved, saved.at_rounds)
                resolved.progress, resolved.at_rounds = resolved.saved, saved.at_rounds
            end
            saved = resolved and resolved.saved > 0 and resolved or nil
            ST.paused_stage[ent] = saved
        end

        if active and not st.active then
            if not tid then WM.next_read = 0 end
            local r0 = rounds or 0
            local raw_empty = r0 == 0
            if saved then raw_empty = saved.empty end
            local style_empty = (not no_empty_rld) and raw_empty
            local dur_empty = raw_empty
            local base_dur, key, ent_key = estimate_reload_dur(
                tid, ent, slot, cap, w.ammo_type, is_heat_bar, dur_empty, ST.learned_reload)

            st.stage = saved or make_stage(tid, w, r0, raw_empty, is_heat_bar, shell)
            if saved then
                ST.paused_stage[ent] = nil
                base_dur = saved.duration * (1 - saved.saved)
            end
            local skey = (tid or (tostring(slot or '?') .. ':' .. tostring(cap or 0))) .. ':S'

            st.active = true
            st.start_t = now
            st.start_rounds = r0
            st.start_heat = (is_heat_bar and type(w.heat) == 'table') and heat_frac(w.heat) or nil
            if st.stage then st.stage.initial_heat = st.start_heat end
            st.last_r = r0
            st.cap = cap or 0
            st.base_dur = base_dur
            st.dur = base_dur
            st.spd = spd_now
            st.key = key
            st.ent_key = ent_key
            st.shell_key = skey
            st.tid_bound = (tid ~= nil)
            st.dur_empty = dur_empty
            st.ammo_type = w.ammo_type
            st.is_empty = style_empty
            st.is_heat = (is_heat_bar == true)
            st.resumed = saved ~= nil
            st.last_kind = style_empty and 'empty' or 'tactical'
            st.shell_mode = st.stage and st.stage.is_shell or false
            st.shell_dur = ST.learned_reload[skey] or 0.52
            st.shell_t = 0
            st.shell_prev_loaded, st.shell_anim_reset, st.shell_last_anim_e = 0, false, nil
            st.flash_until = 0
            st.anim_floor = 0
            st.anim_st = nil
            st.anim_len = nil
            st.anim_last = nil
            st.anim_prog = 0
            st.full_t = nil
            st.unrigged_ok = false

            if finite(raw_el) and raw_el >= 0 and raw_el < 12.0 then
                st.has_hub_el = true
                st.hub_el_raw = raw_el
                st.hub_el_start = raw_el
                st.hub_el_anim = (ST.el_prescaled == false) and (raw_el * spd_now) or raw_el
                st.hub_el_t = now
                st.peak_el = saved and 0 or st.hub_el_anim
            else
                st.has_hub_el = false
                st.hub_el_raw = 0
                st.hub_el_start = 0
                st.hub_el_anim = 0
                st.hub_el_t = now
                st.peak_el = 0
            end
        elseif st.active and not active then
            local wall_el = math.max(0, now - st.start_t) * (st.spd or 1.0)
            local measured = (st.peak_el and st.peak_el > 0.35) and st.peak_el or wall_el
            local completed = phase == 0 and rounds and rounds > st.start_rounds
            if st.is_heat then
                local cur_h = (type(w.heat) == 'table') and heat_frac(w.heat) or nil
                completed = phase == 0 and cur_h ~= nil and (cur_h <= 0.05 or (st.start_heat and cur_h < st.start_heat - 0.15))
            elseif st.shell_mode then
                completed = rounds and cap and rounds >= cap
            elseif rounds and cap and cap > 0 and rounds >= cap and st.anim_prog >= 0.90 then
                completed = true
            elseif st.resumed and phase == 0 and rounds and rounds > 0 and (st.dur_empty or (cap and rounds >= cap)) then
                completed = true
            end
            if not completed and (phase ~= 0 or not rounds or rounds == 0 or st.is_heat) then
                pause_stage(st, rounds)
            end
            if st.shell_mode and completed and st.full_t and tid then
                local close_d = clamp(wall_el - st.full_t, 0.07, 2.5)
                ST.learned_reload[tid .. ':C'] = close_d
            end
            if not st.shell_mode and not st.resumed and completed and measured >= 0.45 and measured <= 10.0 then
                if st.key then
                    local prev = ST.learned_reload[st.key]
                    ST.learned_reload[st.key] = prev and (prev * 0.25 + measured * 0.75) or measured
                end
                if st.ent_key then
                    local prev_e = ST.learned_reload[st.ent_key]
                    ST.learned_reload[st.ent_key] = prev_e and (prev_e * 0.25 + measured * 0.75) or measured
                end
            end
            if completed then
                st.flash_until = now + 0.22
            end
            st.active, st.stage = false, nil
        end

        if st.active then
            if not st.tid_bound and tid ~= nil then
                st.tid_bound = true
                local previous = st.stage
                st.stage = make_stage(tid, w, st.start_rounds, st.dur_empty, st.is_heat, shell)
                if st.stage and previous then
                    st.stage.initial_heat, st.stage.progress = st.start_heat, previous.progress
                    if previous.saved > 0 then st.stage.saved = checkpoint(st.stage, rounds) end
                end
                st.shell_mode = st.stage and st.stage.is_shell or false
                local new_dur, new_key, new_ek = estimate_reload_dur(
                    tid, ent, slot, cap, st.ammo_type, st.is_heat, st.dur_empty, ST.learned_reload)
                if st.stage and st.stage.saved > 0 then
                    new_dur = st.stage.duration * (1 - st.stage.saved)
                end
                st.base_dur = new_dur
                st.dur = new_dur
                st.key = new_key
                st.ent_key = new_ek
                st.shell_key = tid .. ':S'
                if ST.learned_reload[st.shell_key] then
                    st.shell_dur = ST.learned_reload[st.shell_key]
                end
                if tid == '7bfb2e06' or (tid == '3b60cae4' and st.start_rounds == 0) then
                    st.shell_mode = false
                end
            end

            local spd = spd_now
            st.spd = spd
            local wall_dt = math.max(0, now - st.start_t)
            local el
            local el_valid = finite(raw_el) and raw_el >= 0 and raw_el < 12.0 and (raw_el > 0.001 or wall_dt < 0.18)

            if el_valid then
                if not st.has_hub_el then
                    st.has_hub_el = true
                    st.hub_el_raw = raw_el
                    st.hub_el_start = raw_el
                    st.hub_el_anim = (ST.el_prescaled == false) and (raw_el * spd) or raw_el
                    st.hub_el_t = now
                else
                    if ST.el_prescaled == nil and math.abs(spd - 1.0) > 0.05 and wall_dt >= 0.12 then
                        local d_raw = raw_el - st.hub_el_start
                        if d_raw > 0.04 then
                            local rate = d_raw / wall_dt
                            ST.el_prescaled = (math.abs(rate - spd) < math.abs(rate - 1.0))
                        end
                    end
                    local scale_mul = (ST.el_prescaled == false) and spd or 1.0
                    if math.abs(raw_el - st.hub_el_raw) > 1e-4 then
                        if raw_el < st.hub_el_start then st.hub_el_start = 0 end
                        st.hub_el_raw = raw_el
                        st.hub_el_anim = raw_el * scale_mul
                        st.hub_el_t = now
                    end
                end
                local interp = clamp(now - st.hub_el_t, 0, 0.14) * spd
                el = st.hub_el_anim + interp
                if st.stage and st.stage.saved > 0 then
                    local origin = st.hub_el_start * (ST.el_prescaled == false and spd or 1)
                    el = math.max(0, el - origin)
                end
            else
                el = wall_dt * spd
            end
            if el > st.peak_el then st.peak_el = el end

            local prev_r = st.last_r
            local delta = (rounds and prev_r) and (rounds - prev_r) or 0
            if delta == 1 and cap and cap >= 3 and rounds < cap and tid ~= '7bfb2e06'
                and (st.shell_mode or w.ammo_type ~= 'magazine')
                and not (tid == '3b60cae4' and st.start_rounds == 0) then
                if not st.shell_mode then st.stage = make_stage(tid, w, st.start_rounds, st.dur_empty, st.is_heat, true) end
                if st.shell_mode and el > st.shell_t + 0.12 then
                    local sd = clamp(el - st.shell_t, 0.22, 1.50)
                    st.shell_dur = st.shell_dur * 0.35 + sd * 0.65
                    if st.shell_key then ST.learned_reload[st.shell_key] = st.shell_dur end
                end
                st.shell_mode = true
                st.shell_t = el
            end
            if st.shell_mode and rounds and cap and rounds >= cap and not st.full_t then st.full_t = el end
            if rounds and (not st.last_r or rounds > st.last_r) then st.last_r = rounds end

            -- Path 1: Live Game Engine Animation Layer-11 Sync (syncs 100% on the VERY FIRST reload!)
            -- Skip multi-subclip Path 1 for P-4 Senator empty speedloader so sub-clips never outrun the full reload timer.
            if world and ST.read_anim and not (tid == '3b60cae4' and not st.shell_mode) then
                local anim_e, anim_len, anim_st, anim_tail, rig_ok = ST.read_anim(now, me, w, world, tid, ST.epoch)
                if anim_e and anim_len and (rig_ok or st.unrigged_ok or anim_e <= 0.42
                   or (el_valid and math.abs(anim_e - raw_el) <= 0.38)
                   or (st.anim_st ~= nil and st.anim_st ~= anim_st)) then
                    local tail = anim_tail or math.min(0.09, anim_len * 0.16)
                    local eff_len = math.max(0.12, anim_len - tail)
                    local short_subclip = (not st.shell_mode and not st.resumed and st.base_dur and st.base_dur > 0.4 and eff_len < st.base_dur * 0.80)
                    if not short_subclip then
                    if not rig_ok then st.unrigged_ok = true end
                    if not st.shell_mode and not st.resumed and st.base_dur and st.base_dur > 0.4 and eff_len > st.base_dur * 1.25 then
                        eff_len = st.base_dur
                    end
                    st.live_rem = math.max(0, (eff_len - anim_e) / math.max(0.4, spd))
                    if st.stage and not st.resumed and eff_len > 0.4 then st.stage.duration = eff_len end
                    if st.shell_mode and cap and cap > 0 then
                        local needed = math.max(1, cap - st.start_rounds)
                        local loaded = clamp(st.last_r - st.start_rounds, 0, needed)
                        if loaded > st.shell_prev_loaded then st.shell_anim_reset = true end
                        if anim_e < eff_len * 0.35 or (st.shell_last_anim_e and anim_e < st.shell_last_anim_e - 0.05) then
                            st.shell_anim_reset = false
                        end
                        st.shell_prev_loaded, st.shell_last_anim_e = loaded, anim_e
                        local seg_f = st.shell_anim_reset and 0 or clamp(anim_e / eff_len, 0, 1)
                        local progress = loaded < needed and math.min(0.96, (loaded + seg_f * 0.96) / needed)
                            or 0.96 + seg_f * 0.03
                        st.anim_prog = math.max(st.anim_prog, progress)
                        return true, clamp(st.anim_prog, 0, 0.99), false, st.last_kind
                    end
                    local cut = (st.anim_st ~= nil and (st.anim_st ~= anim_st or st.anim_len ~= anim_len
                        or (st.anim_last and anim_e < st.anim_last - 0.05)))
                    if st.anim_st == nil then
                        st.anim_floor = 0
                        st.anim_origin = st.stage and st.stage.saved > 0 and anim_e or 0
                    elseif cut then
                        st.anim_origin = 0
                        st.anim_floor = clamp(st.anim_prog or 0, 0, 0.92)
                    end
                    st.anim_st, st.anim_len, st.anim_last = anim_st, anim_len, anim_e
                    local seg_p = clamp((anim_e - st.anim_origin) / math.max(0.01, eff_len - st.anim_origin), 0, 1)
                    local a_prog = (st.anim_floor or 0) + (1 - (st.anim_floor or 0)) * seg_p
                    st.anim_prog = math.max(st.anim_prog or 0, a_prog)
                    return true, clamp(st.anim_prog, 0.01, 0.99), false, st.last_kind
                    end
                end
            end

            -- Path 2: Fallback timed tracker
            st.live_rem = math.max(0, (st.base_dur - el) / math.max(0.4, spd))
            if st.shell_mode and rounds and cap and cap > 0 then
                local sub = clamp((el - st.shell_t) / math.max(0.22, st.shell_dur), 0, 0.96)
                local progress = math.min(0.96, (rounds - st.start_rounds + sub) / math.max(1, cap - st.start_rounds))
                if rounds >= cap then
                    local close = tid and ST.learned_reload[tid .. ':C'] or 0.32
                    progress = 0.96 + 0.03 * clamp((el - st.full_t) / close, 0, 1)
                end
                st.anim_prog = math.max(st.anim_prog, progress)
                return true, clamp(st.anim_prog, 0, 0.99), false, st.last_kind
            end
            return true, clamp(el / math.max(0.45, st.base_dur), 0.01, 0.99), false, st.last_kind
        end

        local paused = ST.paused_stage[ent]
        if paused and not paused.is_shell then Stages.publish(ST.out, paused, true, spd_now) end
        if now < st.flash_until then
            return true, 1.0, true, st.last_kind
        end
        return false, 0, false, nil
    end

    local function heat_kind(weapon, tid)
        local entity = weapon.entity
        local kind = ST.heat_kind[entity]
        local heat = type(weapon.heat) == 'table' and weapon.heat
        if FUEL_TIDS[tid] then
            kind = 'fuel'
        elseif LASER_TYPES[tid] then
            kind = 'heat'
        elseif heat and ((tonumber(heat.warn) or 0) > 0 or (tonumber(heat.overheat) or 0) > 0) then
            kind = 'heat'
        elseif not kind and heat then
            if (tonumber(heat.sinks_max) or 0) > 0 or (tonumber(weapon.mags) or 0) > 0 then
                kind = 'fuel'
            elseif weapon.ammo_type == 'heat' or heat.locked ~= nil then
                kind = 'heat'
            end
        end
        if entity then ST.heat_kind[entity] = kind end
        return kind
    end

    local function update_slot(slot, weapon, held, now)
        local item = ST.bg_heat[slot]
        local entity = weapon and weapon.entity or ST.slot_entities[slot]
        if not entity then return false, nil end
        local previous = ST.slot_entities[slot]
        if previous and entity ~= previous then
            ST.heat_kind[previous], ST.weapon_ids[previous], ST.paused_stage[previous] = nil, nil, nil
            if ST.quasar_cd and ST.quasar_cd.entity == previous then ST.quasar_cd = nil end
            ST.bg_heat[slot], item = nil, nil
        end
        ST.slot_entities[slot] = entity
        local tid = (weapon and weapon.tid) or ST.weapon_ids[entity]
        if weapon and heat_kind(weapon, tid) ~= 'heat' then
            ST.bg_heat[slot] = nil
            return false, nil
        end
        local is_heat_slot = (weapon and ST.heat_kind[entity] == 'heat') or (item ~= nil)
        local heat = weapon and type(weapon.heat) == 'table' and weapon.heat or nil
        local raw = heat and heat_frac(heat)
        local quasar = tid == '366d3622' or (ST.quasar_cd and ST.quasar_cd.entity == entity) or false
        if not item then
            if not raw and not (quasar and heat and heat.locked) then return is_heat_slot, nil end
            item = {entity=entity, heat_kind='heat', peak_frac=0, last_frac=raw or 1,
                time=now, rate=0.11, locked=false, flash_until=0}
            ST.bg_heat[slot] = item
        end
        item.is_quasar = quasar
        local delta = math.max(0, now - item.time)
        local locked = item.locked
        if heat and heat.locked ~= nil then locked = heat.locked == true or heat.locked == 1 end
        if heat and (tonumber(heat.overheat) or 0) > 0 and (tonumber(heat.value) or 0) >= tonumber(heat.overheat) then
            locked = true
        end
        local frac = raw or item.last_frac
        if held then
            if item.held and raw and delta > 0 then
                local rate = (item.last_frac - raw) / delta
                if rate > 0 and rate <= 1 then item.rate = rate end
            end
            item.flash_until = 0
        elseif not raw or raw == item.raw then
            frac = math.max(0, item.last_frac - delta * (quasar and 1 / QUASAR_COOLDOWN_EST or item.rate))
        end
        if quasar and locked and not (heat and heat.charging == true) then
            local cd = ST.quasar_cd
            if not cd or cd.entity ~= entity or now < cd.started then
                cd = {entity=entity, started=now}
                ST.quasar_cd = cd
            end
            if not raw or raw == 0 or raw == 1 then
                frac = math.min(frac > 0 and frac or 1, clamp(1 - (now - cd.started) / QUASAR_COOLDOWN_EST, 0, 1))
            end
        elseif quasar and not locked and ST.quasar_cd and ST.quasar_cd.entity == entity then
            ST.quasar_cd = nil
        end
        if frac >= 0.12 or locked then
            item.flashed, item.flash_until = false, 0
        end
        item.peak_frac = math.max(item.peak_frac, frac)
        item.was_locked = item.was_locked or locked
        if frac <= 0.015 and not locked and not item.flashed and (item.peak_frac >= 0.12 or item.was_locked) then
            item.flashed, item.peak_frac, item.was_locked = true, 0, false
            if not held then item.flash_until = now + 0.65 end
        end
        item.time, item.held, item.last_frac, item.locked = now, held, frac, locked
        item.raw = raw or item.raw
        if held or (frac <= 0.015 and not locked and now >= item.flash_until) then return true, nil end
        return true, slot, frac, locked, clamp((item.flash_until - now) / 0.65, 0, 1)
    end

    local function bg_more_urgent(a, b)
        if a.flash ~= b.flash then return a.flash > b.flash end
        if a.locked ~= b.locked then return a.locked end
        if a.frac ~= b.frac then return a.frac > b.frac end
        return (HEAT_SLOT_RANK[a.slot] or 9) < (HEAT_SLOT_RANK[b.slot] or 9)
    end

    local function background(me, held, now, silo)
        local loadout = type(me.loadout) == 'table' and me.loadout
        local cands = ST.bg_cands
        local n_cands, heat_cnt = 0, 0
        for _, slot in ipairs(HEAT_SLOTS) do
            local current = not silo and held and held.slot == slot
            local weapon = current and held or (loadout and loadout[slot])
            if silo and type(weapon) == 'table' and weapon.entity == held.entity then weapon = nil end
            local has_heat, aslot, afrac, alocked, aflash = update_slot(slot, type(weapon) == 'table' and weapon or nil, current, now)
            if has_heat then heat_cnt = heat_cnt + 1 end
            if aslot then
                n_cands = n_cands + 1
                local dst = cands[n_cands]
                dst.slot, dst.frac, dst.locked, dst.flash = aslot, afrac, alocked, aflash
            end
        end
        local out = ST.out
        out.bg_heat_count = heat_cnt
        if n_cands == 0 then return end
        local first, second = cands[1], nil
        if n_cands == 2 then
            -- Already in canonical slot order (primary < secondary < support)
            second = cands[2]
        elseif n_cands == 3 then
            -- Pick top 2 by urgency, then place in canonical slot order so lanes never swap mid-cooling
            local a, b, c = cands[1], cands[2], cands[3]
            if bg_more_urgent(b, a) then a, b = b, a end
            if bg_more_urgent(c, b) then b = c end
            if bg_more_urgent(b, a) then a, b = b, a end
            if (HEAT_SLOT_RANK[a.slot] or 9) <= (HEAT_SLOT_RANK[b.slot] or 9) then
                first, second = a, b
            else
                first, second = b, a
            end
        end
        out.bg_heat_show, out.bg_heat_slot, out.bg_heat_frac = true, first.slot, first.frac
        out.bg_heat_locked, out.bg_heat_flash = first.locked, first.flash
        if second and heat_cnt >= 2 then
            out.bg_heat2_show, out.bg_heat2_slot, out.bg_heat2_frac = true, second.slot, second.frac
            out.bg_heat2_locked, out.bg_heat2_flash = second.locked, second.flash
        end
    end

    local function clear_output()
        ST.out.over_cap = false
        Stages.clear(ST.out)
        ST.out.bg_heat_count = 0
        ST.out.bg_heat_show, ST.out.bg_heat_frac, ST.out.bg_heat_locked = false, 0, false
        ST.out.bg_heat_flash, ST.out.bg_heat_slot = 0, nil
        ST.out.bg_heat2_show, ST.out.bg_heat2_frac, ST.out.bg_heat2_locked = false, 0, false
        ST.out.bg_heat2_flash, ST.out.bg_heat2_slot = 0, nil
    end

    local function reset()
        wm_reset()
        clear_output()
        ST.paused_stage, ST.slot_entities, ST.weapon_ids, ST.heat_kind, ST.bg_heat = {}, {}, {}, {}, {}
        ST.rld.stage, ST.rld.entity, ST.rld.slot = nil, nil, nil
        ST.quasar_cd = nil
        ST.epoch_charge = nil
        ST.rld.active = false
        ST.rld.is_empty = false
        ST.rld.flash_until = 0
        ST.bp_peak = {}
        ST.pack_cache = { ent = nil, sess = nil, goid = nil, kind = nil, weapon = nil, next_t = 0, tried = {} }
        ST.out.visible = false
        ST.out.holding_item = false
        ST.out.arc_mode = 'hidden'
        ST.out.reload_kind = nil
    end

    local function evaluate(m, me, now, _dt, scene_ok, bp_dep, world, has_c4_sg, has_supply_sg, session_ready)
        local o = ST.out
        o.rpm_text = nil
        o.idle_ready = false
        clear_output()
        if not (m and m.in_mission and type(me) == 'table' and me.life ~= 'dead') then
            if ST.epoch ~= nil or ST.rld.active or next(ST.slot_entities) then reset(); ST.epoch = nil end
            o.visible = false
            o.holding_item = false
            o.arc_mode = 'hidden'
            return o
        end
        if ST.epoch ~= m.epoch then
            reset()
            ST.epoch = m.epoch
        end

        -- Extract backpack deposit counts & classify exact backpack type (C4 / Supply / Ammo / Belt)
        local me_bk_ent = type(me.backpack) == 'table' and me.backpack.entity or nil
        local me_bk_cnt = type(me.backpack) == 'table' and tonumber(me.backpack.count) or nil
        local me_bk_max = type(me.backpack) == 'table' and tonumber(me.backpack.max) or nil
        local dep_ent = (type(bp_dep) == 'table' and bp_dep.active) and bp_dep.entity or me_bk_ent
        local dep_cnt = (type(bp_dep) == 'table' and bp_dep.active) and tonumber(bp_dep.count) or nil
        local dep_max = (type(bp_dep) == 'table' and bp_dep.active) and tonumber(bp_dep.max) or nil
        local pack_cnt = (me_bk_cnt ~= nil) and me_bk_cnt or dep_cnt
        local pack_max = (dep_max ~= nil and dep_max > 0) and dep_max or me_bk_max
        local pack_kind, pack_wpn = nil, nil
        if scene_ok and dep_ent ~= nil then
            pack_kind, pack_wpn = classify_deposit_pack(now, dep_ent, pack_max, me, has_c4_sg == true, has_supply_sg == true)
        elseif has_c4_sg and pack_max == 6 then
            pack_kind, pack_wpn = 'c4', '6b2c3bed'
        elseif has_supply_sg and pack_max == 4 then
            pack_kind, pack_wpn = 'supply', nil
        end
        if type(bp_dep) == 'table' then
            bp_dep.pack_kind = pack_kind
            bp_dep.pack_tid = pack_wpn
        end

        local w = me.weapon
        switch_weapon(type(w) == 'table' and w or nil)
        if type(w) ~= 'table' then
            background(me, nil, now)
            if WM.last_id ~= nil then release_weapon() end
            o.tid, o.mode_icon1, o.mode_icon2, o.mode_unsafe = nil, nil, nil, false
            o.visible = false
            o.holding_item = false
            o.arc_mode = 'hidden'
            return o
        end

        -- Resolve WM early so Dec 8 Tactical Belt slots (slot_1c / slot_20) identify B/MD C4 Detonator immediately
        local is_extra_slot = TACTICAL_BELT_SLOTS[w.slot] == true
        local dec = update_wm(m, me, now, session_ready or scene_ok, pack_kind)
        local tid = (dec and dec.tid) or w.tid
        if not tid and scene_ok and world and w.entity and silo_shape(w)
            and (WM.reason == 'ambiguous' or WM.reason == 'type' or WM.reason == 'generic' or WM.reason == 'schema')
            and ST.read_anim(now, me, w, world, SILO_ID, ST.epoch) then
            tid = SILO_ID
        end
        if w.entity and tid and tid ~= SILO_ID and (w.slot == 'primary' or w.slot == 'secondary' or w.slot == 'support') then
            ST.weapon_ids[w.entity] = tid
        end
        background(me, w, now, tid == SILO_ID)
        if tid == SILO_ID and silo_shape(w) then
            ST.rld.active, ST.rld.is_empty, ST.rld.flash_until = false, false, 0
            ST.epoch_charge, WM.missing_since = nil, nil
            o.tid, o.visible, o.holding_item = SILO_ID, true, false
            o.arc_mode, o.arc_frac, o.cells_total, o.cells_filled = 'ballistic', 1, 1, 1
            o.reload_kind, o.warn_start, o.crit_mark = nil, nil, nil
            o.alert, o.danger_zone, o.over_cap = 'normal', false, false
            o.rounds_str, o.show_mags, o.mags_str, o.mags_low = '1', false, '', false
            o.mode_icon1, o.mode_icon2, o.mode_unsafe = 'solo_silo', nil, false
            return o
        end
        local is_c4 = tid == C4_ID or (not tid and is_extra_slot and (
            (WM.belt_remote and WM.belt_remote.tid == C4_ID and w.entity == WM.belt_remote.entity) or pack_kind == 'c4'
            or (has_c4_sg and (w.rounds == nil or me_bk_ent == nil))))
        local extra_no_ammo = is_extra_slot and (not is_c4) and (w.rounds == nil and w.capacity == nil and w.heat == nil
            and w.backpack_fed ~= true and tonumber(w.mags) == nil and tonumber(w.mags_max) == nil)
        local is_held_item = (w.slot == 'held_item' or w.slot == 'slot_0c' or extra_no_ammo)
        o.holding_item = is_held_item
        if is_held_item then
            o.tid = nil
            o.visible = true
            o.arc_mode = 'hidden'
            o.arc_frac = 0
            o.reload_kind = nil
            o.warn_start = nil
            o.crit_mark = nil
            o.danger_zone = false
            o.over_cap = false
            o.alert = 'normal'
            o.rounds_str = ''
            o.show_mags = false
            o.mags_str = ''
            o.mags_low = false
            o.mode_icon1 = nil
            o.mode_icon2 = nil
            o.mode_unsafe = false
            return o
        end

        o.tid = tid
        o.visible = true
        o.warn_start = nil
        o.crit_mark = nil
        o.danger_zone = false
        o.over_cap = false
        o.alert = 'normal'

        -- 1. Heat / Energy / Charge state
        local h = type(w.heat) == 'table' and w.heat or nil
        local has_heat = (w.ammo_type == 'heat' or h ~= nil)
        local hf = h and heat_frac(h) or nil
        local heat_locked = h and (h.locked == true or h.locked == 1) or false
        local h_val = h and tonumber(h.value) or nil
        local h_over = h and tonumber(h.overheat) or nil
        local overheat = (h_val ~= nil and h_over ~= nil and h_over > 0 and h_val >= h_over)
        local is_quasar = (tid == '366d3622') or (LASER_TYPES[tid] == 'LAS-99')
        local is_nova = (tid == '17783758')

        if is_quasar and ST.quasar_cd and ST.quasar_cd.entity == w.entity and (not hf or hf == 0 or hf == 1) then
            hf = clamp(1 - (now - ST.quasar_cd.started) / QUASAR_COOLDOWN_EST, 0.01, 1)
        end

        -- Read raw charge (Hub w.charge table or number)
        local raw_charge = nil
        if type(w.charge) == 'table' then
            local cf = tonumber(w.charge.frac)
            if cf then raw_charge = cf
            else
                local cv, cm = tonumber(w.charge.value), tonumber(w.charge.max)
                if cv and cm and cm > 0 then raw_charge = cv / cm else raw_charge = cv end
            end
        elseif type(w.charge) == 'number' then
            raw_charge = w.charge
        end
        if raw_charge and raw_charge > 1.5 then raw_charge = raw_charge / 100 end

        -- Epoch fallback timer via GameSession 'held' if Hub doesn't report linear charge
        local epoch_fill = nil
        if tid == EPOCH_ID then
            local r_now = tonumber(w.rounds)
            if raw_charge and raw_charge > 0.015 then
                epoch_fill = clamp(raw_charge, 0, 1)
            elseif WM.bound and WM.bound.entity == w.entity and WM.G and WM.N and scene_ok then
                local s = wm_call(WM.N.game_session)
                local held_now = s and wm_read_held(s, WM.bound.id, WM.bound.t) == true
                local rld_now = type(w.reload) == 'table' and w.reload.active == true
                if held_now and not rld_now and r_now and r_now > 0 then
                    local ec = ST.epoch_charge
                    if not ec or ec.entity ~= w.entity then
                        ec = { entity = w.entity, start = now, rounds = r_now, fired = false }
                        ST.epoch_charge = ec
                    end
                    if ec.rounds and r_now < ec.rounds then ec.fired = true end
                    ec.rounds = r_now
                    if not ec.fired then
                        epoch_fill = clamp((now - ec.start) / EPOCH_EXPLODE, 0, 1)
                    end
                else
                    ST.epoch_charge = nil
                end
            else
                ST.epoch_charge = nil
            end
        else
            ST.epoch_charge = nil
        end

        -- Flame fuel detection (heat field with NO overheat/warn threshold and positive sinks/mags)
        local is_fuel = has_heat and heat_kind(w, tid) == 'fuel'

        -- 2. Reload check (heat-bar, single-shot & backpack-fed support weapons always use default reload bar)
        -- Avoid falsely binding a 4-box Supply Pack onto support melee weapons (CQC-1 / CQC-9 / CQC-20 / BOM-30)
        local rounds = tonumber(w.rounds)
        local cap = tonumber(w.capacity)
        local is_heat_bar = has_heat and not is_fuel
        local is_c4_pack = is_c4 and ((pack_kind == 'c4') or (pack_kind == nil and pack_max == 6))
        local is_bp_weapon = is_c4 or ((w.slot == 'support' or is_extra_slot) and (
            w.backpack_fed == true
            or (tid ~= nil and BACKPACK_WEAPONS[tid] == true)
            or (pack_wpn ~= nil and tid == pack_wpn)
            or (not has_heat and (w.mags_max == nil or w.mags_max <= 0)
                and pack_max ~= nil and pack_max > 4 and pack_kind ~= 'supply' and pack_kind ~= 'c4')
        ))
        local no_empty_rld = is_heat_bar or is_bp_weapon or (cap ~= nil and cap <= 1)
        local rld_show, rld_frac, rld_flash, rld_kind = update_reload(me, w, now, tid, is_heat_bar, no_empty_rld, world)
        local stage = ST.rld.stage
        if stage and ST.rld.active and not ST.rld.shell_mode then
            stage.progress = math.max(stage.progress, stage.saved + (1 - stage.saved) * rld_frac, ammo_checkpoint(stage, rounds))
            rld_frac = stage.progress
            Stages.publish(o, stage, false, ST.rld.spd, ST.rld.live_rem)
        end
        o.reload_kind = rld_show and (ST.rld.shell_mode and 'shell' or rld_kind) or nil

        -- Track matching backpack pool per weapon entity (strictly matches pack to weapon; never steals Supply/C4 into launchers)
        local is_belt_bp = (tid ~= nil and BELT_BP_DEFAULTS[tid] ~= nil) or (pack_kind == 'belt') or is_c4
            or (w.slot == 'support' and w.backpack_fed == true and not has_heat and (rounds == nil or cap == nil or cap <= 0))
        local pack_matches = false
        if dep_ent ~= nil or pack_cnt ~= nil or (pack_max ~= nil and pack_max > 0) then
            if is_c4 then
                pack_matches = is_c4_pack
            elseif pack_wpn ~= nil and tid ~= nil then
                pack_matches = (pack_wpn == tid)
            elseif w.mags_backpack ~= nil or is_bp_weapon then
                pack_matches = (pack_kind ~= 'supply' and pack_kind ~= 'c4')
            end
        end
        local eff_pack_cnt = is_c4 and (is_c4_pack and (pack_cnt or 0) or 0)
            or (pack_matches and pack_cnt or nil)
        local eff_pack_max = is_c4 and ((is_c4_pack and pack_max and pack_max > 0) and pack_max or 6)
            or (pack_matches and pack_max or nil)
        if is_bp_weapon and pack_matches and eff_pack_cnt ~= nil and w.entity ~= nil and not is_c4 then
            local pk = ST.bp_peak[w.entity] or 0
            if eff_pack_cnt > pk then pk = eff_pack_cnt; ST.bp_peak[w.entity] = pk end
            if not (eff_pack_max and eff_pack_max > 0) then
                eff_pack_max = math.max(pk, (tid and BELT_BP_DEFAULTS[tid]) or (tid and BP_PACK_DEFAULTS[tid]) or 0)
            end
        end
        if is_belt_bp and not is_c4 and (not pack_matches or eff_pack_cnt == nil) then
            eff_pack_cnt = (rounds ~= nil) and rounds or 0
            eff_pack_max = (eff_pack_max and eff_pack_max > 0) and eff_pack_max or (tid and BELT_BP_DEFAULTS[tid]) or (cap and cap > 1 and cap) or 1
        end
        local bp_reserve, bp_mags_max = nil, nil
        if is_bp_weapon and not is_c4 and not is_belt_bp and rounds ~= nil then
            local w_mags = tonumber(w.mags)
            local w_mbp = tonumber(w.mags_backpack)
            local w_mm = tonumber(w.mags_max)
            local r_res = w_mags or 0
            if pack_matches then
                if w_mbp ~= nil and w_mbp >= 0 then
                    r_res = math.max(r_res, w_mbp)
                    if eff_pack_cnt ~= nil and (w_mags == nil or w_mags <= 0) and eff_pack_cnt > r_res then
                        r_res = eff_pack_cnt
                    end
                elseif eff_pack_cnt ~= nil then
                    r_res = math.max(r_res, eff_pack_cnt)
                end
            elseif w_mbp ~= nil and w_mbp >= 0 then
                -- Data Hub adds any worn deposit pack into w.mags for backpack_fed weapons; strip mismatched Supply/C4/other pack
                r_res = math.max(0, r_res - w_mbp)
                if w_mm ~= nil and pack_max ~= nil and pack_max > 0 then
                    w_mm = math.max(0, w_mm - pack_max)
                end
            end
            bp_reserve = math.max(0, math.floor(r_res + 0.5))
            bp_mags_max = w_mm
        end

        -- 3. Decide center curved arc mode
        if rld_show then
            o.arc_mode = 'reload'
            o.arc_frac = rld_frac
            o.alert = rld_flash and 'ready' or 'normal'
        elseif tid == RAILGUN_ID and dec and dec.mode == 'UNSAFE' then
            local cf = (raw_charge and raw_charge > 0.005) and clamp(raw_charge, 0, 1) or 0
            o.arc_mode = 'explode'
            o.arc_frac = cf
            o.warn_start = RAILGUN_SAFE_CAP
            o.crit_mark = RAILGUN_WARN
            o.danger_zone = true
            o.alert = (cf >= RAILGUN_WARN and 'overheat') or (cf >= RAILGUN_SAFE_CAP and 'warn') or 'normal'
        elseif tid == RAILGUN_ID and raw_charge and raw_charge > 0.005 then
            local cf = clamp(raw_charge / RAILGUN_SAFE_CAP, 0, 1)
            o.arc_mode = 'charge'
            o.arc_frac = cf
            o.alert = (cf >= 0.95 and 'warn') or 'normal'
        elseif tid == EPOCH_ID and (epoch_fill ~= nil or (rounds and rounds > 0)) then
            local ef = epoch_fill or 0
            o.arc_mode = 'explode'
            o.arc_frac = ef
            o.warn_start = EPOCH_FULL_DMG / EPOCH_EXPLODE -- 0.80
            o.crit_mark = EPOCH_FULL_DMG / EPOCH_EXPLODE
            o.danger_zone = true
            o.alert = (ef >= 0.94 and 'overheat') or (ef >= o.warn_start and 'warn') or 'normal'
        elseif tid == DOUBLE_EDGE_ID and has_heat then
            local f = hf or 0
            o.arc_mode = 'explode'
            o.arc_frac = f
            o.warn_start = 0.50
            o.crit_mark = 0.90
            o.danger_zone = true
            o.alert = (heat_locked or overheat or f >= 0.90) and 'overheat' or (f >= 0.50 and 'warn' or 'normal')
        elseif has_heat and not is_fuel then
            -- Quasar / Nova active spin-up charge takes priority while charging
            local ch_pct = h and tonumber(h.charge) or nil
            if (is_quasar or is_nova) and h and (h.charging == true or h.charging == 1) and not heat_locked and ch_pct and ch_pct > 0.5 then
                o.arc_mode = 'charge'
                o.arc_frac = clamp(ch_pct / 100, 0, 1)
                o.warn_start = 0.85
                o.alert = (o.arc_frac >= 0.90 and 'warn') or 'normal'
            elseif raw_charge and raw_charge > 0.015 and not heat_locked and h and (h.charging == true or h.charging == 1) then
                o.arc_mode = 'charge'
                o.arc_frac = clamp(raw_charge / 0.70, 0, 1)
                o.warn_start = 0.85
                o.alert = (o.arc_frac >= 0.85 and 'warn') or 'normal'
            else
                local f = clamp(hf or 0, 0, 1)
                local wf = 0.85
                local hm = h and tonumber(h.max)
                local hw = h and tonumber(h.warn)
                if hw and hm and hm > 0 and hw > 0 and hw < hm then
                    wf = clamp(hw / hm, 0.25, 0.96)
                end
                o.arc_mode = 'heat'
                o.arc_frac = f
                o.warn_start = wf
                o.alert = (heat_locked or overheat or f >= 0.97) and 'overheat' or (f >= wf and 'warn' or 'normal')
            end
        elseif raw_charge and raw_charge > 0.015 then
            -- Non-heat charge weapon (Purifier / Arc Thrower / etc.)
            local cf = clamp(raw_charge, 0, 1)
            o.arc_mode = 'charge'
            o.arc_frac = cf
            o.warn_start = 0.85
            o.alert = (cf >= 0.90 and 'warn') or 'normal'
        elseif is_bp_weapon and (is_c4 or (eff_pack_cnt ~= nil and (rounds == nil or cap == nil or cap <= 0 or (is_belt_bp and cap <= 1)))) then
            -- Direct belt/hose/C4 backpack weapons (Maxigun / GL-28 / Cremator / C4): crisp curved segmented cells like normal primaries
            if eff_pack_max and eff_pack_max > 0 and eff_pack_cnt ~= nil then
                local f = clamp(eff_pack_cnt / eff_pack_max, 0, 1)
                local n_cells = (eff_pack_max <= 36) and math.max(1, math.floor(eff_pack_max + 0.5)) or 30
                o.arc_mode = 'ballistic'
                o.arc_frac = f
                o.cells_total = n_cells
                o.cells_filled = (eff_pack_max <= 36) and clamp(eff_pack_cnt, 0, n_cells) or (f * n_cells)
                o.alert = (eff_pack_cnt <= 0 or f <= 0.15) and 'red' or (f <= 0.30 and 'warn' or 'normal')
            else
                o.arc_mode = 'hidden'
            end
        elseif is_bp_weapon and cap == 1 and rounds ~= nil and not is_belt_bp and not is_c4 then
            -- Single-shot chambered backpack launchers (GR-8 / Spear / RL-77): show total tube + backpack cells on curved arc
            local res = bp_reserve or 0
            local w_mmax = bp_mags_max or tonumber(w.mags_max)
            local p_cap = (eff_pack_max and eff_pack_max > 0) and eff_pack_max
                or (tid and BP_PACK_DEFAULTS[tid])
                or ((w_mmax and w_mmax > 0) and w_mmax)
                or math.max(res, 1)
            local in_tube = clamp(rounds, 0, cap)
            local n_cells = clamp(math.floor(cap + p_cap + 0.5), 1, 36)
            local tot = clamp(in_tube + res, 0, n_cells)
            local f = clamp(tot / n_cells, 0, 1)
            o.arc_mode = 'ballistic'
            o.arc_frac = f
            o.cells_total = n_cells
            o.cells_filled = tot
            o.alert = (tot <= 0) and 'red' or ((in_tube <= 0 or f <= 0.30) and 'warn' or 'normal')
        elseif rounds and cap and cap > 0 then
            local f = clamp(rounds / cap, 0, 1)
            o.arc_mode = 'ballistic'
            o.arc_frac = f
            -- Multi-ammo backpack weapons (AC-8, W.A.S.P.) and standard primaries share identical segmented cell scaling
            o.cells_total = (cap <= 36) and math.max(1, math.floor(cap + 0.5)) or 30
            o.cells_filled = (cap <= 36) and clamp(rounds, 0, o.cells_total) or (f * 30)
            o.over_cap = (w.chambered == true) and (rounds > cap) and (cap > 1) and (not is_heat_bar) and (not is_fuel)
                and not is_belt_bp and not (type(w.reload) == 'table' and w.reload.active == true)
            o.alert = (rounds <= 0 or f <= 0.15) and 'red' or (f <= 0.30 and 'warn' or 'normal')
        elseif is_fuel and has_heat and hf ~= nil then
            -- Fuel-based flamethrowers / canisters without rounds field: 16-cell segmented fuel bar
            local f = clamp(1 - hf, 0, 1)
            o.arc_mode = 'ballistic'
            o.arc_frac = f
            o.cells_total = 16
            o.cells_filled = f * 16
            o.alert = (f <= 0.15) and 'red' or (f <= 0.30 and 'warn' or 'normal')
        else
            o.arc_mode = 'hidden'
        end

        -- 4. Right HUD Row 1 numbers (rounds, backpack reserve / mags)
        if is_c4 or (is_bp_weapon and (rounds == nil or (is_belt_bp and (cap == nil or cap <= 1)))) then
            -- C4 & Belt-fed backpack weapons (Maxigun / GL-28 / Cremator): single unified belt/tank/charge pool
            local cnt = eff_pack_cnt or 0
            o.rounds_str = tostring(math.max(0, math.floor(cnt + 0.5)))
            o.show_mags = false
            o.mags_str = ''
            o.mags_low = false
        elseif is_bp_weapon and rounds ~= nil then
            o.rounds_str = tostring(math.max(0, math.floor(rounds + 0.5)))
            local reserve = bp_reserve or 0
            o.show_mags = true
            o.mags_str = tostring(reserve)
            o.mags_low = (reserve <= 1) or (eff_pack_max ~= nil and eff_pack_max > 0 and reserve <= math.floor(eff_pack_max * 0.25))
        else
            if rounds then
                o.rounds_str = tostring(math.max(0, math.floor(rounds + 0.5)))
            elseif has_heat and hf then
                o.rounds_str = tostring(math.floor(hf * 100 + 0.5)) .. '%'
            else
                o.rounds_str = 'INF'
            end

            local mags = tonumber(w.mags)
            if not mags and h and tonumber(h.sinks) then mags = tonumber(h.sinks) end
            if mags ~= nil then
                mags = math.max(0, math.floor(mags + 0.5))
                o.show_mags = true
                o.mags_str = tostring(mags)
                o.mags_low = (mags <= 1)
            else
                o.show_mags = false
                o.mags_str = ''
                o.mags_low = false
            end
        end

        o.mag_icon = resolve_mag_icon(tid, w, has_heat, is_fuel, is_bp_weapon, cap, ST.rld.shell_mode)
        local icon1, icon2 = nil, nil
        if dec then
            local m_ic = dec.mode and WM_ICON[dec.mode] or nil
            local a_ic = dec.ammo and WM_ICON[dec.ammo] or nil
            local r_ic = dec.rpm_slug
            local z_ic = dec.zero_slug
            if SUPPORT_RPM[tid] then
                icon1, o.rpm_text = r_ic, dec.rpm_text
            elseif WM_OPTIONS[tid] and WM_SLOTS[tid] == 3 then
                icon1 = a_ic
                if tid == '7bfb2e06' and a_ic then icon2 = m_ic end
            else
                icon1 = m_ic or a_ic or r_ic or z_ic
                if m_ic and a_ic and a_ic ~= m_ic then
                    icon2 = a_ic
                elseif icon1 ~= r_ic and r_ic then
                    icon2 = r_ic
                elseif icon1 ~= z_ic and z_ic then
                    icon2 = z_ic
                end
            end
        end
        if icon1 or not WM_SLOT_OF[w.slot] or WM.reason == 'scene' then
            WM.missing_since = nil
        else
            WM.missing_since = WM.missing_since or now
            local reason = WM.reason or (tid and 'selector' or 'session')
            if now - WM.missing_since >= 1.5 and now >= (WM.log_at or 0) and not WM.logged[reason] then
                print(string.format('[minimal_hud] wm slot=%s reason=%s local=%d direct=%s type=%s ammo=%s',
                    w.slot, reason, #WM.ids, WM.G and type(WM.G.game_object_type) == 'function' and 'yes' or 'no',
                    tid or '-', tostring(w.ammo_type or '-')))
                WM.logged[reason] = true
                WM.log_at = now + 2
            end
        end
        o.mode_icon1 = icon1
        o.mode_icon2 = icon2
        o.mode_unsafe = (dec ~= nil and dec.mode == 'UNSAFE')
        if is_heat_bar or (is_fuel and not rounds) then
            o.idle_ready = hf ~= nil and hf <= 0.02 and not heat_locked and not overheat
                and not (h and (h.charging == true or h.charging == 1))
        elseif is_belt_bp and eff_pack_max and eff_pack_max > 0 and eff_pack_cnt then
            o.idle_ready = eff_pack_cnt >= eff_pack_max
        else
            o.idle_ready = rounds ~= nil and cap ~= nil and cap > 0 and rounds >= cap
        end
        return o
    end

    local function get_wm()
        return WM
    end

    return {
        evaluate = evaluate,
        reset = reset,
        get_wm = get_wm,
    }
end

function M.get_wm_catalog()
    return { SLOTS = WM_SLOTS, RELOAD = WM_EXTRA }
end

return M
