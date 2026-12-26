-- Minimal Tactical HUD v2.4 — Top Navigation Compass & Objective Tracker
-- Dual-layer objective & base discovery (Host + Guest compatible, zero external loader dependency):
--   1) Local World objective unit scanner via World.units_by_resource (sliced across frames, 0 GC)
--      + safe staggered ruin-mesh (DEAD_LOOKS), animation-state lock/unlock (ICBM), & dwell completion rules.
--   2) Solo/Host GameSession objective reader via Network.object_info + objective_state (0b7b56cc == 2/3)
--      + local/squad map-pin integration (4b7fae39 / wfxoobb).
-- Renders an ultra-clean minimalist top compass strip (Main=Amber, Side=Turquoise, Extraction=Mint, Base=Coral)
-- with non-overlapping icons, distances, off-screen directional edge arrows, and completion flash.
local M = {}
local CIRCLE_SEG14 = { segments = 14 }

local function cmp_lk_cand(first, second)
    local first_ob = first.o.lk0 == nil and first.o.g == 'ob'
    local second_ob = second.o.lk0 == nil and second.o.g == 'ob'
    if first_ob ~= second_ob then return first_ob end
    return first.d2 < second.d2
end

local function distance_key(distance)
    if distance >= 1000 then return -math.floor(distance * 0.01 + 0.5) end
    return math.floor(distance + 0.5)
end
local Scope = require('mods/minimal_hud/net_scope')

local function finite(v)
    return type(v) == 'number' and v == v and v > -1e9 and v < 1e9
end

local function clamp(v, lo, hi)
    if not finite(v) then return lo end
    if v < lo then return lo elseif v > hi then return hi end
    return v
end

local function safe_call(fn, a, b, c, d)
    if type(fn) ~= 'function' then return nil end
    local ok, r1, r2, r3, r4
    if d ~= nil then
        ok, r1, r2, r3, r4 = pcall(fn, a, b, c, d)
    elseif c ~= nil then
        ok, r1, r2, r3, r4 = pcall(fn, a, b, c)
    elseif b ~= nil then
        ok, r1, r2, r3, r4 = pcall(fn, a, b)
    elseif a ~= nil then
        ok, r1, r2, r3, r4 = pcall(fn, a)
    else
        ok, r1, r2, r3, r4 = pcall(fn)
    end
    if ok then return r1, r2, r3, r4 end
    return nil
end

local function fn_of(api, name)
    if api == nil then return nil end
    local ok, f = pcall(function() return api[name] end)
    return (ok and type(f) == 'function') and f or nil
end

local function read_ud_xyz(p)
    return p.x, p.y, p.z
end

local function norm_fid(v)
    if type(v) == 'number' then
        v = string.format('%x', v % 4294967296)
    elseif type(v) ~= 'string' and v ~= nil then
        v = tostring(v)
    end
    if type(v) ~= 'string' then return nil end
    local s = v:lower():gsub('^0x', ''):gsub('^0+', '')
    if #s < 8 then s = string.rep('0', 8 - #s) .. s end
    return s
end

-- Local objective, base, and extraction unit resource hashes (64-bit hex -> { group, rule, label })
-- Wait/gone/dwell/item rules verified against HUDdle 0.8.0 (host + guest compatible)
local UOBJ = {
    ['01581038809418dd'] = { 'ob',   'dwell', 'se_defense_cannon' },
    ['01587771e4aa46b8'] = { 'ob',   'gone',  'truth_transmitter' },
    ['019f988fa225dd1c'] = { 'ob',   'dwell', 'escape_pod' },
    ['01f7cbd8f74ffcae'] = { 'ob',   'stay',  'landing_zone_no_lights' },
    ['06d3c4720e642fc1'] = { 'ob',   'gone',  'purge_hatchery' },
    ['095686275a113614'] = { 'ob',   'gone',  'shrieker_nest' },
    ['0dd6465ae1db62b7'] = { 'ob',   'dwell', 'platinum_rf' },
    ['0f17b9bdbf91862d'] = { 'ob',   'gone',  'weather_device_exospire' },
    ['1445df29152c9be2'] = { 'ob',   'gone',  'weather_device_scrambler' },
    ['1448d494665d01a0'] = { 'ob',   'gone',  'il_gazer_spire' },
    ['19fe882f5106dfc1'] = { 'ob',   'dwell', 'water_temple' },
    ['1e1ff43e60d4bb9a'] = { 'ob',   'dwell', 'thumper' },
    ['206ac4aff536b8ff'] = { 'ob',   'dwell', 'military_uplink' },
    ['20c0a84619a68f1d'] = { 'ob',   'gone',  'stalker_lair' },
    ['22c5179731f8e503'] = { 'ob',   'dwell', 'seismic_probe' },
    ['22e61566e4a2a4f1'] = { 'ob',   'dwell', 'water_temple' },
    ['2670e0047b2eb409'] = { 'ob',   'gone',  'detector_tower' },
    ['2d3bc1683a54298d'] = { 'ob',   'item',  'infiltration_package' },
    ['2e454bd4d24eb04a'] = { 'nest', 'gone',  'bug_nest_hole' },
    ['2f60e948e779045f'] = { 'ob',   'gone',  'truth_transmitter' },
    ['31fb6b52446d42ec'] = { 'ob',   'gone',  'weather_device_exospire' },
    ['372481e910c05a76'] = { 'ob',   'item',  'shoulder_mounted_camera' },
    ['3b3327050e8c2c23'] = { 'nest', 'gone',  'bug_nest_hole' },
    ['3b3ffd0bda28fac8'] = { 'ob',   'dwell', 'central_core_drill' },
    ['3de2415ea33b6897'] = { 'ob',   'item',  'black_box' },
    ['3e993c23a25e6b88'] = { 'ob',   'item',  'carry_data' },
    ['415fb8f8013cc896'] = { 'ob',   'gone',  'destroy_fuel_silo' },
    ['42786dc1dd1eacad'] = { 'ob',   'gone',  'icbm' },
    ['43b218610d5acef5'] = { 'ob',   'dwell', 'cooling_pipe' },
    ['43ec60f66e7e046b'] = { 'ob',   'item',  'chemicals_backpack' },
    ['4776a1cf3f19a13b'] = { 'ob',   'gone',  'stalker_lair' },
    ['47de712d8c63c0c5'] = { 'ob',   'dwell', 'oil_hose' },
    ['48d71ca5d261c852'] = { 'ob',   'gone',  'assembly_site' },
    ['4a4bb603a28f40ef'] = { 'ob',   'dwell', 'organic_soup_valve' },
    ['4aff102712823c1e'] = { 'ob',   'item',  'carry_battery' },
    ['4b33e6db50c42a20'] = { 'ob',   'dwell', 'seaf_gun' },
    ['4caa534edab20521'] = { 'nest', 'gone',  'bug_nest_hole' },
    ['57db57121f3e7ed2'] = { 'ob',   'gone',  'truth_transmitter' },
    ['590ef15c6070de0d'] = { 'ob',   'gone',  'il_portal_batteries' },
    ['5fbf41e3daedc606'] = { 'ob',   'gone',  'control_tower' },
    ['60302481eef86dd1'] = { 'ob',   'dwell', 'research_station' },
    ['6293d7ab6e681855'] = { 'ob',   'gone',  'mortar_emplacement' },
    ['62d2c45a8b9703cc'] = { 'ob',   'dwell', 'colony_relay_lidar' },
    ['6518266a4837f788'] = { 'ob',   'stay',  'landing_zone_optional' },
    ['6838d8c197cc9c78'] = { 'ob',   'gone',  'orbital_cannon' },
    ['691d6c666bfaccf5'] = { 'ob',   'gone',  'il_monolith' },
    ['6e499c5c95b019fc'] = { 'ob',   'gone',  'command_bunker' },
    ['6ef13a2eaca2f67a'] = { 'ob',   'dwell', 'drop_off' },
    ['71beb419b209c173'] = { 'ob',   'gone',  'weather_device_exospire' },
    ['791cd696c88317d9'] = { 'ob',   'gone',  'cy_aa_emplacement' },
    ['7a3f213c2f58b5fa'] = { 'ob',   'dwell', 'extraction_secondary' },
    ['7d8498cc8b90135b'] = { 'ob',   'dwell', 'prospecting_drill' },
    ['7d8876ea6f29b7f6'] = { 'ob',   'stay',  'landing_zone' },
    ['7d96c57604e61c3a'] = { 'ob',   'gone',  'truth_transmitter' },
    ['813d73b22b65eb2d'] = { 'ob',   'dwell', 'oil_valve' },
    ['8504aad5d6404d79'] = { 'ob',   'dwell', 'upload_data_terminal' },
    ['8a25a08b7d4a2653'] = { 'ob',   'item',  'cy_coordinates' },
    ['8fda04d2d85e87ae'] = { 'ob',   'gone',  'invasionship' },
    ['90001feac563d6a1'] = { 'ob',   'item',  'briefcase' },
    ['9117bf8b035c9618'] = { 'ob',   'dwell', 'footage' },
    ['9319f40e5bdc6155'] = { 'ob',   'dwell', 'bug_tcs' },
    ['9a1f728716da05b5'] = { 'ob',   'dwell', 'raise_flag' },
    ['9a61cd939a7e0256'] = { 'ob',   'dwell', 'seaf_gun' },
    ['9e0e5e86a44c62a1'] = { 'ob',   'item',  'carry_data' },
    ['9ea89ceea6f8e766'] = { 'ob',   'item',  'larva_container' },
    ['a1bdb3a13e3633dd'] = { 'ob',   'dwell', 'sam_site' },
    ['a21f08920052c27e'] = { 'ob',   'dwell', 'power_station' },
    ['a2a86454f67fbc47'] = { 'fab',  'gone',  'fabricator_building' },
    ['a57ae2a703c02899'] = { 'fab',  'gone',  'fabricator_building' },
    ['a6e4f1bad23a8f36'] = { 'ob',   'gone',  'cy_aa_emplacement' },
    ['a83587cbff25c79e'] = { 'nest', 'gone',  'bug_nest_hole' },
    ['a8ae6952b375ef6c'] = { 'ob',   'gone',  'gunship' },
    ['aa28caf964d05500'] = { 'ob',   'gone',  'fog_generator' },
    ['af1bbff0be7d35de'] = { 'ob',   'dwell', 'cooling_pipe' },
    ['b6e76076e5c6fe44'] = { 'ob',   'dwell', 'footage' },
    ['b8fe3a0fe1a58465'] = { 'ob',   'gone',  'ammunition_stockpile' },
    ['baf9dbd86b22270a'] = { 'ob',   'gone',  'invasionship_overship' },
    ['bb2984b9b83ebfd1'] = { 'ob',   'gone',  'il_harvester' },
    ['bded1d9037c9f0f9'] = { 'ob',   'dwell', 'platinum_rf' },
    ['bdf743b3686eede4'] = { 'ob',   'gone',  'weather_device_scrambler' },
    ['c262f0f2c78729f4'] = { 'ob',   'gone',  'truth_transmitter' },
    ['c58b576bad92f4b1'] = { 'ob',   'gone',  'truth_transmitter' },
    ['c58fa5d32a28c016'] = { 'ob',   'dwell', 'evacuate_civilians' },
    ['cdb573e646581547'] = { 'ob',   'gone',  'stratagem_blocker' },
    ['d0444f56a7d86e2b'] = { 'ob',   'dwell', 'power_station' },
    ['d1717575f26cccf8'] = { 'ob',   'gone',  'truth_transmitter' },
    ['d6a27adb179ad4ff'] = { 'nest', 'gone',  'bug_nest_hole' },
    ['d6c719e3fea7cdab'] = { 'ob',   'dwell', 'evacuate_civilians' },
    ['db59777f0abaf6af'] = { 'ob',   'dwell', 'cargo_container' },
    ['dbeec18f32bd0f0d'] = { 'ob',   'gone',  'control_tower_antenna' },
    ['dd2dac48bc52d2be'] = { 'ob',   'gone',  'fog_generator_large' },
    ['ddac869536264ef7'] = { 'ob',   'gone',  'cy_aa_emplacement' },
    ['df3c4f91e298bfa4'] = { 'ob',   'dwell', 'central_core_drill' },
    ['e02e6bd34b606a85'] = { 'ob',   'gone',  'fog_generator' },
    ['e15bcc903a3cd973'] = { 'ob',   'dwell', 'power_station_horde' },
    ['e1ad3fb42ecd1b80'] = { 'ob',   'dwell', 'hack_turrets' },
    ['e3e46678b5b441fa'] = { 'ob',   'dwell', 'sam_site' },
    ['e405918464bcdb07'] = { 'ob',   'gone',  'truth_transmitter' },
    ['e432929e520fddfb'] = { 'ob',   'gone',  'cooling_tower' },
    ['e64b41f88d319d90'] = { 'ob',   'dwell', 'central_core_drill' },
    ['e6d3a961347be4e3'] = { 'ob',   'dwell', 'drop_off' },
    ['e979fe35857c54d9'] = { 'ob',   'dwell', 'bug_tcs' },
    ['ea014a7f47052935'] = { 'ob',   'dwell', 'colony_relay_lidar' },
    ['ec78da1825e15a1d'] = { 'ob',   'dwell', 'se_defense_cannon' },
    ['ee85d252f2b4b03d'] = { 'ob',   'dwell', 'filling_station' },
    ['f41432892465c5fd'] = { 'ob',   'item',  'carry_data' },
    ['f48e9dec9cc20d8a'] = { 'ob',   'item',  'icbm_launch_codes' },
    ['f5f3207ca1b3a5d6'] = { 'warp', 'gone',  'warp_ship_unit' },
    ['f6dbfef0b94f41b2'] = { 'ob',   'dwell', 'extraction_secondary' },
    ['fe8b306de9948f67'] = { 'ob',   'dwell', 'cooling_pipe' },
}

local UOBJ_KEYS = {}
for h in pairs(UOBJ) do UOBJ_KEYS[#UOBJ_KEYS + 1] = h end
table.sort(UOBJ_KEYS)

-- Permanent site marker sub-units whose mesh never changes (not allowed to hold a site open alone)
local MARK_UNITS = {
    ['1445df29152c9be2'] = true,
    ['20c0a84619a68f1d'] = true,
    ['43b218610d5acef5'] = true,
    ['4b33e6db50c42a20'] = true,
    ['4caa534edab20521'] = true,
    ['7d96c57604e61c3a'] = true,
    ['c58b576bad92f4b1'] = true,
    ['d1717575f26cccf8'] = true,
}

-- Destroyed ruin mesh visibility bitstrings (detects objectives/holes destroyed before late join or from afar)
local DEAD_LOOKS = {
    ['095686275a113614'] = { ['1110001111100000'] = true },
    ['2670e0047b2eb409'] = { ['00011111111111111100000'] = true },
    ['2e454bd4d24eb04a'] = { ['1110001111111100000'] = true },
    ['3b3327050e8c2c23'] = { ['1110001111111100000'] = true },
    ['5fbf41e3daedc606'] = { ['111000111111111111111100'] = true },
    ['691d6c666bfaccf5'] = { ['111000111111111111111110'] = true },
    ['a2a86454f67fbc47'] = { ['11111100000111111111'] = true },
    ['a83587cbff25c79e'] = { ['1110001111111100000'] = true },
    ['a8ae6952b375ef6c'] = { ['11100000111111000000000'] = true },
    ['aa28caf964d05500'] = { ['11100011111000000'] = true },
    ['bdf743b3686eede4'] = { ['000111100000'] = true },
    ['d6a27adb179ad4ff'] = { ['1110001111111100000'] = true },
    ['e02e6bd34b606a85'] = { ['11100011111000000'] = true },
    ['f5f3207ca1b3a5d6'] = { ['1110001111100000'] = true },
}

-- Locked prerequisite animations (e.g. ICBM locked until codes/power/valve steps are done)
local LOCK_STATES = {
    icbm = { ['0,nil,nil,nil'] = true },
}
local CHAIN_STEPS = {
    icbm = { icbm_launch_codes = true, power_station = true, oil_valve = true },
}

-- GameSession objective short names (Solo / Host fast-path, verified at runtime via Network.object_info)
local OB_NET_TYPES = {
    { t = '0ha4f0p',  lb = 'objective' },
    { t = 'a39bbf8d', lb = 'landing_zone' },
    { t = 'ac8o8u3',  lb = 'landing_zone_no_lights' },
    { t = 'dr83hg_',  lb = 'hellpod_extraction_beacon' },
    { t = 'a45c4f5f', lb = 'gen_icbm' },
    { t = 'cbv2_z6',  lb = 'gen_retrieve_codes' },
    { t = 'bh773zs',  lb = 'gen_oilpump' },
    { t = '07ofqwl',  lb = 'gen_oil_pickup' },
    { t = 'bdl0j8z',  lb = 'gen_restore_power' },
    { t = 'bpudl6g',  lb = 'gen_military_uplink' },
    { t = 'a0hnhzt',  lb = 'gen_upload_data' },
    { t = 'c8k8azb',  lb = 'gen_collect_data' },
    { t = 'ac3bhbl',  lb = 'gen_evacuate_civilians' },
    { t = '0lbp8m4',  lb = 'gen_extract_civilians' },
    { t = 'a2k3x9j',  lb = 'gen_raise_flag' },
    { t = 'dfn7291',  lb = 'gen_prospecting_drill' },
    { t = 'buc_vm8',  lb = 'gen_seismic_probe' },
    { t = 'fg9_u2v',  lb = 'gen_refueling_station' },
    { t = 'cjg5b6k',  lb = 'gen_colony_relay' },
    { t = 'bdfj4ao',  lb = 'gen_seaf_gun' },
    { t = 'ajb4lv4',  lb = 'gen_radar_station' },
    { t = 'd2rhdhk',  lb = 'gen_destroy_research_station' },
    { t = '3mfvxcj',  lb = 'gen_investigate_research_station' },
    { t = 'aql43bq',  lb = 'gen_find_escape_pod' },
    { t = 'dezg77h',  lb = 'gen_truth_transmitter' },
    { t = 'efj7wsc',  lb = 'gen_horde_collect' },
    { t = 'gs16gsg',  lb = 'bug_central_core' },
    { t = 'bi2stxj',  lb = 'bug_shrieker_nest' },
    { t = 'dcvjbkr',  lb = 'bug_destroy_stalker_lair' },
    { t = 'csu5zvd',  lb = 'bug_foggenerator' },
    { t = 'aq4m9m3',  lb = 'bug_purge_hatchery' },
    { t = 'diaoylb',  lb = 'bug_retrieve_larva' },
    { t = '0133q9h',  lb = 'bug_assassinate_striders' },
    { t = 'csigti6',  lb = 'bug_assassinate_commander' },
    { t = 'dm7yg6s',  lb = 'bug_assassinate_chargers' },
    { t = 'dgzkuph',  lb = 'bug_kill' },
    { t = 'cwda0fd',  lb = 'bug_destroy_stratagem_blocker' },
    { t = 'ahne0wl',  lb = 'bug_tcs_01' },
    { t = 'bofnu5q',  lb = 'bug_tcs_02' },
    { t = 'cag5zjf',  lb = 'bug_tcs_02_destroy_eggs' },
    { t = 'cd1k0zo',  lb = 'cy_destroy_airbase' },
    { t = 'c9v9t37',  lb = 'cy_destroy_stratagem_blocker' },
    { t = '1peseww',  lb = 'cy_neutralize_cannon' },
    { t = 'caanlow',  lb = 'cy_destroy_fuel' },
    { t = 'a1tzz3f',  lb = 'cy_chemicals' },
    { t = 'c8zo8wn',  lb = 'cy_orbital_cannon' },
    { t = 'chhjrgc',  lb = 'cy_destroy_detector_tower' },
    { t = 'cf2vbno',  lb = 'cy_destroy_ammo' },
    { t = 'a1knuwv',  lb = 'cy_hack_refinery' },
    { t = 'dxa4djb',  lb = 'cy_assassinate_fabricator' },
    { t = 'bka3f5r',  lb = 'cy_destroy_communication' },
    { t = '0fz45z9',  lb = 'cy_samsite' },
    { t = 'b9jnk8q',  lb = 'cy_mortar_emplacement' },
    { t = 'f4x44ky',  lb = 'cy_assassinate_devastator' },
    { t = 'd_jw57g',  lb = 'cy_destroy_control_tower' },
    { t = 'dhmw911',  lb = 'cy_destroy_gunship' },
    { t = 'ccc7cf4',  lb = 'cy_shutdown_grinder' },
    { t = 'cd8_vnu',  lb = 'cy_destroy_command_bunker' },
    { t = 'dvgzk8r',  lb = 'cy_assassinate_lt' },
    { t = 'dg1_hmi',  lb = 'cy_aa_emplacement' },
    { t = 'a8ja45e',  lb = 'cy_kill' },
    { t = 'beckoe5',  lb = 'il_flesh_labs' },
    { t = 'bep6nmz',  lb = 'il_raise_flag' },
    { t = 'bkq0ycs',  lb = 'il_investigate_crashed_harvester' },
    { t = 'a12gknc',  lb = 'il_retrieve_artifact' },
    { t = 'aeemb10',  lb = 'il_upload_data' },
}

-- Tier classification + official in-game Helldivers 2 icon tables (verbatim from HUDdle 0.8.0 WK_GROUPS & GPAT)
local WK_GROUPS = {
    { k = 'pside', m = 'wk_lidar_station_to',                        s = 'wk_lidar_station_to',                        n = 'LiDAR',             p = { 'colony_relay_lidar' } },
    { k = 'dual',  m = 'wk_retrieve_valuable_data_mission',          s = 'wk_retrieve_valuable_data_mission',          n = 'Uplink',            p = { 'military_uplink' } },
    { k = 'side',  m = 'wk_seaf_artillery_to',                       s = 'wk_seaf_artillery_to',                       n = 'SEAF artillery',    p = { 'seaf_gun' } },
    { k = 'side',  m = 'wk_seaf_sam_site_to',                        s = 'wk_seaf_sam_site_to',                        n = 'SEAF SAM',          p = { 'sam_site' } },
    { k = 'dual',  m = 'gm_codes',                                   s = 'gm_codes',                                   n = 'Launch codes',      p = { 'icbm_launch_codes' } },
    { k = 'dual',  m = 'wk_launch_icbm_mission',                     s = 'wk_launch_icbm_mission',                     n = 'ICBM',              p = { 'icbm' } },
    { k = 'pside', m = 'wk_upload_escape_pod_data_mission',          s = 'wk_upload_escape_pod_data_to',               n = 'Escape pod',        p = { 'escape_pod' } },
    { k = 'dual',  m = 'wk_activate_e_710_pumps_mission',            s = 'wk_activate_e_710_pumps_mission',            n = 'Pump valves',       p = { 'oil_valve' } },
    { k = 'dual',  m = 'wk_enable_e_710_extraction_mission',         s = 'wk_enable_e_710_extraction_mission',         n = 'Hose',              p = { 'oil_hose' } },
    { k = 'dual',  m = 'wk_commando_extract_intel_mission',          s = 'wk_commando_extract_intel_mission',          n = 'Coordinates',       p = { 'cy_coordinates' } },
    { k = 'side',  m = 'wk_package_to',                              s = 'wk_package_to',                              n = 'Intel package',     p = { 'infiltration_package' } },
    { k = 'side',  m = 'wk_mobile_radar_to',                         s = 'wk_mobile_radar_to',                         n = 'Mobile radar',      p = { 'radar_mobile' } },
    { k = 'main',  m = 'wk_retrieve_valuable_data_mission',          s = 'wk_retrieve_valuable_data_mission',          n = 'SSSD drop',         p = { 'drop_off' } },
    { k = 'dual',  m = 'wk_commando_secure_black_box_mission',       s = 'wk_commando_secure_black_box_mission',       n = 'Black box',         p = { 'black_box' } },
    { k = 'main',  m = 'wk_retrieve_valuable_data_mission',          s = 'wk_retrieve_valuable_data_mission',          n = 'SSSD',              p = { 'carry_data' } },
    { k = 'main',  m = 'gm_power',                                   s = 'gm_power',                                   n = 'Defend generators', p = { 'power_station_horde' } },
    { k = 'dual',  m = 'wk_power_generator',                         s = 'wk_power_generator',                         n = 'Power generator',   p = { 'power_station' } },
    { k = 'main',  m = 'wk_emergency_evacuation_mission',            s = 'wk_emergency_evacuation_mission',            n = 'Evacuation',        p = { 'evacuate_civilians' } },
    { k = 'dual',  m = '',                                           s = '',                                           n = 'Defense cannon',    p = { 'se_defense_cannon' } },
    { k = 'main',  m = 'wk_activate_terminid_control_system_mission',s = 'wk_activate_terminid_control_system_mission',n = 'TCS',               p = { 'bug_tcs' } },
    { k = 'main',  m = 'wk_nuke_nursery_mission',                    s = 'wk_nuke_nursery_mission',                    n = 'Hive Breaker',      p = { 'central_core_drill' } },
    { k = 'side',  m = 'wk_retrieve_mutant_larva_to',                s = 'wk_retrieve_mutant_larva_to',                n = 'Mutant larva',      p = { 'larva_container' } },
    { k = 'side',  m = 'wk_compromise_automaton_defenses_to',        s = 'wk_compromise_automaton_defenses_to',        n = 'Hack turrets',      p = { 'hack_turrets' } },
    { k = 'dual',  m = 'wk_retrieve_valuable_data_mission',          s = 'wk_retrieve_valuable_data_mission',          n = 'Terminal',          p = { 'upload_data_terminal' } },
    { k = 'main',  m = 'wk_confiscate_assets_mission',               s = 'wk_confiscate_assets_mission',               n = 'Platinum',          p = { 'platinum_rf' } },
    { k = 'dual',  m = 'wk_retrieve_valuable_data_mission',          s = 'wk_retrieve_valuable_data_mission',          n = 'Battery',           p = { 'carry_battery' } },
    { k = 'dual',  m = 'wk_retrieve_valuable_data_mission',          s = 'wk_retrieve_valuable_data_mission',          n = 'Battery station',   p = { 'filling_station' } },
    { k = 'main',  m = 'wk_confiscate_assets_mission',               s = 'wk_confiscate_assets_mission',               n = 'Cargo container',   p = { 'cargo_container' } },
    { k = 'main',  m = 'wk_sabotage_orgo_plasma_synthesis_mission',  s = 'wk_sabotage_orgo_plasma_synthesis_mission',  n = 'Pipeline',          p = { 'cooling_pipe' } },
    { k = 'main',  m = 'wk_sabotage_orgo_plasma_synthesis_mission',  s = 'wk_sabotage_orgo_plasma_synthesis_mission',  n = 'Plasma',            p = { 'organic_soup_valve' } },
    { k = 'main',  m = 'wk_sabotage_orgo_plasma_synthesis_mission',  s = 'wk_sabotage_orgo_plasma_synthesis_mission',  n = 'Cooling tower',     p = { 'cooling_tower' } },
    { k = 'main',  m = 'pack_supply',                                s = 'pack_supply',                                n = 'Chemicals',         p = { 'chemicals_backpack' } },
    { k = 'dual',  m = 'wk_infiltrate_illuminate_lair_mission',      s = 'wk_infiltrate_illuminate_lair_mission',      n = 'Foul shrine',       p = { 'water_temple' } },
    { k = 'dual',  m = 'wk_conduct_geological_survey_mission',       s = 'wk_conduct_geological_survey_mission',       n = 'Seismic probe',     p = { 'seismic_probe' } },
    { k = 'dual',  m = 'wk_conduct_geological_survey_mission',       s = 'wk_conduct_geological_survey_mission',       n = 'Drill',             p = { 'prospecting_drill' } },
    { k = 'dual',  m = 'wk_raise_flag_of_super_earth_primary_objective', s = 'wk_raise_flag_of_super_earth_primary_objective', n = 'Raise flag', p = { 'raise_flag' } },
    { k = 'dual',  m = 'wk_commando_acquire_evidence_mission',       s = 'wk_commando_acquire_evidence_mission',       n = 'Camera',            p = { 'shoulder_mounted_camera' } },
    { k = 'dual',  m = 'wk_document_evidence_primary_objective',     s = 'wk_document_evidence_primary_objective',     n = 'Footage',           p = { 'footage' } },
    { k = 'dual',  m = 'wk_package_to',                              s = 'wk_package_to',                              n = 'Briefcase',         p = { 'briefcase' } },
    { k = 'dual',  m = '',                                           s = '',                                           n = 'Thumper',           p = { 'thumper' } },
    { k = 'pside', m = 'wk_destroy_transmission_network_mission',    s = 'wk_destroy_transmission_network_to',         n = 'Antenna',           p = { 'control_tower_antenna' } },
    { k = 'pside', m = 'wk_destroy_transmission_network_mission',    s = 'wk_destroy_transmission_network_to',         n = 'Control tower',     p = { 'control_tower' } },
    { k = 'pside', m = 'wk_destroy_rogue_research_station_to',       s = 'wk_destroy_rogue_research_station_to',       n = 'Research station',  p = { 'research_station' } },
    { k = 'side',  m = 'wk_detector_tower_to',                       s = 'wk_detector_tower_to',                       n = 'Detector tower',    p = { 'detector_tower' } },
    { k = 'side',  m = 'wk_stratagem_jammer',                        s = 'wk_stratagem_jammer',                        n = 'Jammer',            p = { 'stratagem_blocker' } },
    { k = 'side',  m = 'wk_cognitive_disruptor_to',                  s = 'wk_cognitive_disruptor_to',                  n = 'Disruptor',         p = { 'weather_device_scrambler' } },
    { k = 'main',  m = 'wk_destroy_exospire_mission',                s = 'wk_destroy_exospire_mission',                n = 'Exospire',          p = { 'weather_device_exospire' } },
    { k = 'side',  m = 'wk_gunship_facility_to',                     s = 'wk_gunship_facility_to',                     n = 'Gunship fab',       p = { 'gunship' } },
    { k = 'pside', m = 'wk_terminate_illegal_broadcast_mission',     s = 'wk_terminate_illegal_broadcast_to',          n = 'Broadcast',         p = { 'truth_transmitter' } },
    { k = 'side',  m = 'wk_shrieker_nest_to',                        s = 'wk_shrieker_nest_to',                        n = 'Shrieker nest',     p = { 'shrieker_nest', 'spawner_shrieker', 'city_mega_shrieker' } },
    { k = 'dual',  m = 'wk_purge_hatcheries_mission',                s = 'wk_purge_hatcheries_to',                     n = 'Hatchery',          p = { 'purge_hatchery', 'embryo' } },
    { k = 'side',  m = 'wk_stalker_lair_to',                         s = 'wk_stalker_lair_to',                         n = 'Stalker lair',      p = { 'stalker_lair', 'spawner_stalker' } },
    { k = 'main',  m = 'wk_spore_lung',                              s = 'wk_spore_lung',                              n = 'Spore lung',        p = { 'fog_generator_large' } },
    { k = 'side',  m = 'wk_spore_spewer_to',                         s = 'wk_spore_spewer_to',                         n = 'Spore spewer',      p = { 'fog_generator', 'foggenerator' } },
    { k = 'side',  m = 'wk_destroy_stockpiled_ammunition_to',        s = 'wk_destroy_stockpiled_ammunition_to',        n = 'Ammo stockpile',    p = { 'ammunition_stockpile', 'destroy_ammo' } },
    { k = 'side',  m = 'wk_destroy_fuel_reserves_to',                s = 'wk_destroy_fuel_reserves_to',                n = 'Fuel silo',         p = { 'destroy_fuel_silo', 'destroy_fuel', 'refuel' } },
    { k = 'main',  m = 'wk_destroy_command_bunkers_mission',         s = 'wk_destroy_command_bunkers_mission',         n = 'Command bunker',    p = { 'command_bunker' } },
    { k = 'main',  m = 'wk_seize_industrial_complex_mission',        s = 'wk_seize_industrial_complex_mission',        n = 'Assembly unit',     p = { 'assembly_site', 'energy_core', 'core_production', 'destroy_factories', 'factory_' } },
    { k = 'main',  m = 'wk_neutralize_orbital_defenses_mission',     s = 'wk_neutralize_orbital_defenses_mission',     n = 'Orbital cannon',    p = { 'orbital_cannon', 'neutralize_cannon' } },
    { k = 'side',  m = 'wk_mortar_emplacement_to',                   s = 'wk_mortar_emplacement_to',                   n = 'Mortar',            p = { 'mortar_emplacement' } },
    { k = 'main',  m = 'wk_destroy_monolith_primary_objective',      s = 'wk_destroy_monolith_primary_objective',      n = 'Monolith',          p = { 'il_monolith' } },
    { k = 'main',  m = 'wk_destroy_gazer_spire_mission',             s = 'wk_destroy_gazer_spire_mission',             n = 'Gazer spire',       p = { 'il_gazer_spire' } },
    { k = 'main',  m = 'wk_take_down_overship_mission',              s = 'wk_take_down_overship_mission',              n = 'Overship',          p = { 'invasionship_overship' } },
    { k = 'main',  m = 'wk_repel_invasion_fleet_mission',            s = 'wk_repel_invasion_fleet_mission',            n = 'Invasion ship',     p = { 'invasionship' } },
    { k = 'main',  m = 'wk_destroy_harvesters_mission',              s = 'wk_destroy_harvesters_mission',              n = 'Harvester',         p = { 'il_harvester', 'crashed_harvester' } },
    { k = 'main',  m = '',                                           s = '',                                           n = 'Portal batteries',  p = { 'il_portal_batteries' } },
    { k = 'side',  m = 'wk_anti_air_emplacement_to',                 s = 'wk_anti_air_emplacement_to',                 n = 'AA emplacement',    p = { 'cy_aa_emplacement' } },
    { k = 'main',  m = 'wk_deploy_dark_fluid_mission',               s = 'wk_deploy_dark_fluid_mission',               n = 'Dark fluid',        p = { 'darkfluid' } },
    { k = 'main',  m = 'wk_eliminate_chargers_mission',              s = 'wk_eliminate_chargers_mission',              n = 'Chargers',          p = { 'bug_assassinate_chargers' } },
    { k = 'main',  m = 'wk_eliminate_brood_commanders_mission',      s = 'wk_eliminate_brood_commanders_mission',      n = 'Commanders',        p = { 'bug_assassinate_commander' } },
    { k = 'dual',  m = 'wk_eliminate_automaton_factory_strider_mission', s = 'wk_eliminate_automaton_factory_strider_to', n = 'Factory Strider', p = { 'bug_assassinate_striders', 'cy_assassinate_fabricator' } },
    { k = 'main',  m = 'wk_eradicate_terminid_swarm_mission',        s = 'wk_eradicate_terminid_swarm_mission',        n = 'Eradicate bugs',    p = { 'bug_kill' } },
    { k = 'side',  m = 'wk_stratagem_jammer_to',                     s = 'wk_stratagem_jammer_to',                     n = 'Jammer TO',         p = { 'stratagem_blocker' } },
    { k = 'main',  m = 'wk_nuke_nursery_mission',                    s = 'wk_nuke_nursery_mission',                    n = 'Nuke Nursery',      p = { 'central_core', 'poison_drill' } },
    { k = 'main',  m = 'wk_eliminate_devastators_mission',           s = 'wk_eliminate_devastators_mission',           n = 'Devastators',       p = { 'assassinate_devastator' } },
    { k = 'dual',  m = 'wk_eliminate_automaton_hulks_mission',       s = 'wk_eliminate_hulk_to',                       n = 'Hulks',             p = { 'assassinate_lt' } },
    { k = 'main',  m = 'wk_sabotage_air_base_mission',               s = 'wk_sabotage_air_base_mission',               n = 'Air base',          p = { 'destroy_airbase' } },
    { k = 'main',  m = 'wk_eradicate_automaton_forces_mission',      s = 'wk_eradicate_automaton_forces_mission',      n = 'Eradicate bots',    p = { 'cy_kill' } },
    { k = 'main',  m = 'wk_sabotage_orgo_plasma_synthesis_mission',  s = 'wk_sabotage_orgo_plasma_synthesis_mission',  n = 'Orgo plasma',       p = { 'cooling', 'grinder', 'organic_soup', 'hack_refinery', 'refinery', 'chemicals' } },
    { k = 'side',  m = 'wk_intercept_convoy_to',                     s = 'wk_intercept_convoy_to',                     n = 'Convoy',            p = { 'convoy' } },
    { k = 'dual',  m = 'wk_launch_icbm_mission',                     s = 'wk_launch_icbm_to',                          n = 'Warhead',           p = { 'warhead' } },
    { k = 'main',  m = 'wk_emergency_evacuation_mission',            s = 'wk_emergency_evacuation_mission',            n = 'Evacuate',          p = { 'evacuate', 'extract_civilians', 'rescue_point', 'defend_horde' } },
    { k = 'main',  m = 'wk_activate_e_710_pumps_mission',            s = 'wk_activate_e_710_pumps_mission',            n = 'Oil pumps',         p = { 'oil', 'valve', 'unclog' } },
    { k = 'side',  m = 'wk_radar_station',                           s = 'wk_radar_station',                           n = 'Radar',             p = { 'radar' } },
    { k = 'dual',  m = 'wk_lidar_station_to',                        s = 'wk_lidar_station_to',                        n = 'LiDAR',             p = { 'lidar' } },
    { k = 'dual',  m = 'wk_restore_air_quality_mission',             s = 'wk_restore_air_quality_mission',             n = 'Air quality',       p = { 'restore_air', 'air_quality' } },
    { k = 'dual',  m = 'wk_spread_democracy_mission',                s = 'wk_spread_democracy_to',                     n = 'Relay',             p = { 'communications_relay', 'relay_alignment', 'uplink' } },
    { k = 'dual',  m = 'wk_retrieve_valuable_data_mission',          s = 'wk_retrieve_valuable_data_mission',          n = 'Data / delivery',   p = { 'colony_relay', 'collect_data', 'upload_data', 'gen_upload', 'delivery', 'retrieve_codes' } },
    { k = 'main',  m = 'wk_repel_invasion_fleet_mission',            s = 'wk_repel_invasion_fleet_mission',            n = 'City defence',      p = { 'capital_defense' } },
    { k = 'dual',  m = 'wk_extract_anomalous_material_mission',      s = 'wk_extract_anomalous_material_to',           n = 'Artifact',          p = { 'il_artifact', 'retrieve_artifact', 'sarcophagus' } },
    { k = 'side',  m = 'wk_enemy_bio_processors_to',                 s = 'wk_enemy_bio_processors_to',                 n = 'Bio-processors',    p = { 'il_flesh', 'corrupted_growth' } },
    { k = 'side',  m = 'wk_cognitive_disruptor_to',                  s = 'wk_cognitive_disruptor_to',                  n = 'Weather device',    p = { 'weather_device' } },
    { k = 'dual',  m = 'wk_spread_democracy_mission',                s = 'wk_spread_democracy_to',                     n = 'Illuminate tower',  p = { 'il_raise_building', 'il_upload' } },
    { k = 'ext',   m = 'gm_extract',                                 s = 'gm_extract',                                 n = 'Extraction',        p = { 'landing_zone', 'hellpod_extraction', 'shuttle_escape', 'extraction' } },
    { k = 'side',  m = 'wk_reinforcement_pods_to',                   s = 'wk_reinforcement_pods_to',                   n = 'Reinforce',         p = { 'respawn_point' } },
    { k = 'base',  m = 'gm_nest',                                    s = 'gm_nest',                                    n = 'Bug nest',          p = { 'bug_nest' } },
    { k = 'base',  m = 'gm_fab',                                     s = 'gm_fab',                                     n = 'Bot outpost',       p = { 'fabricator' } },
    { k = 'base',  m = 'gm_warp',                                    s = 'gm_warp',                                    n = 'Squid camp',        p = { 'warp_ship' } },
}

local BASE_SIZES = {
    bug   = { { 3, 'wk_light_bug_nest' }, { 6, 'wk_medium_bug_nest' }, { 12, 'wk_heavy_bug_nest' }, { 999, 'wk_terminid_mega_nest' } },
    bot   = { { 1, 'wk_light_automaton_outpost' }, { 3, 'wk_medium_automaton_outpost' }, { 5, 'wk_heavy_automaton_outpost' }, { 999, 'wk_automaton_fortress' } },
    squid = { { 1, 'wk_light_illuminate_encampment' }, { 2, 'wk_medium_illuminate_encampment' }, { 999, 'wk_heavy_illuminate_encampment' } },
}

local TIER_PATTERNS = {
    { 'ext',  { 'landing_zone', 'hellpod_extraction', 'extraction_secondary', 'extraction' } },
    { 'base', { 'bug_nest', 'fabricator_building', 'warp_ship' } },
    { 'side', {
        'colony_relay_lidar', 'lidar', 'seaf_gun', 'sam_site', 'samsite',
        'infiltration_package', 'radar_station', 'gen_radar', 'escape_pod', 'find_escape_pod',
        'larva_container', 'retrieve_larva', 'hack_turrets', 'research_station',
        'detector_tower', 'stratagem_blocker', 'weather_device_scrambler', 'gunship',
        'truth_transmitter', 'shrieker_nest', 'stalker_lair', 'fog_generator', 'foggenerator',
        'ammunition_stockpile', 'destroy_ammo', 'destroy_fuel_silo', 'destroy_fuel',
        'mortar_emplacement', 'cy_aa_emplacement', 'convoy', 'respawn_point', 'il_flesh',
    } },
}

-- Direct fallback to Helldivers 2's in-game gm_* map sprites when WK_GROUPS leaves icon blank or unmapped
local GPAT_FALLBACK = {
    { 'gm_shrieker',  { 'spawner_shrieker', 'shrieker_nest' } },
    { 'gm_stalker',   { 'spawner_stalker', 'stalker_lair' } },
    { 'gm_nest',      { 'bug_nest_' } },
    { 'gm_fab',       { 'fabricator_' } },
    { 'gm_warp',      { 'warp_ship_' } },
    { 'gm_lung',      { 'fog_generator_large' } },
    { 'gm_spore',     { 'fog_generator', 'foggenerator' } },
    { 'gm_jammer',    { 'stratagem_blocker' } },
    { 'gm_detector',  { 'detector_tower' } },
    { 'gm_aa',        { 'aa_emplacement', 'cy_samsite', 'gunship' } },
    { 'gm_mortar',    { 'mortar' } },
    { 'gm_bunker',    { 'command_bunker' } },
    { 'gm_research',  { 'research_station' } },
    { 'gm_extract',   { 'landing_zone', 'extraction' } },
    { 'gm_flag',      { 'flag' } },
    { 'gm_upload',    { 'upload_data', 'collect_data' } },
    { 'gm_codes',     { 'retrieve_codes', 'icbm_launch_codes' } },
    { 'gm_icbm',      { 'icbm' } },
    { 'gm_radar',     { 'radar_station' } },
    { 'gm_uplink',    { 'military_uplink', 'truth_transmitter', 'colony_relay' } },
    { 'gm_drill',     { 'prospecting_drill', 'central_core_drill' } },
    { 'gm_probe',     { 'seismic_probe' } },
    { 'gm_oil',       { 'oilpump', 'oil_pickup', 'oil_' } },
    { 'gm_fuel',      { 'refueling', 'destroy_fuel' } },
    { 'gm_power',     { 'restore_power', 'power_station', 'power_generator', 'generator' } },
    { 'gm_artillery', { 'seaf_gun' } },
    { 'gm_cannon',    { 'orbital_cannon', 'neutralize_cannon', 'se_defense_cannon' } },
    { 'gm_civ',       { 'civilians' } },
    { 'gm_pod',       { 'escape_pod' } },
    { 'gm_kill',      { 'assassinate', '_kill' } },
    { 'gm_eggs',      { 'eggs', 'hatchery' } },
    { 'gm_larva',     { 'larva' } },
    { 'gm_artifact',  { 'artifact' } },
    { 'gm_convoy',    { 'convoy' } },
}

local COL = {
    WHITE   = { 234, 238, 242 },
    MUTED   = { 188, 196, 206 },
    TRACK   = { 150, 158, 166 },
    MAIN    = { 246, 196, 78 },  -- Tactical Amber Gold (Primary Objective)
    SIDE    = { 112, 236, 250 }, -- Tactical Ice Turquoise (Secondary Objective)
    EXT     = { 132, 238, 186 }, -- Tactical Mint Green (Extraction)
    BASE    = { 240, 96, 88 },   -- Tactical Coral Red (Enemy Outpost / Nest)
    LOCKED  = { 148, 158, 168 }, -- Muted Cool Grey (Locked step)
    CREAM   = { 244, 248, 252 },
    DONE    = { 132, 240, 182 },
    SHADOW  = { 8, 10, 14 },
}

local SQUAD_COLS = {{244,156,86}, {112,204,255}, {226,146,244}, {148,236,168}}

local DIRS_EN = { 'N', 'NE', 'E', 'SE', 'S', 'SW', 'W', 'NW' }
local DIRS_ZH = { '北', '东北', '东', '东南', '南', '西南', '西', '西北' }

local WK_CACHE = {}
local TIER_CACHE = {}
local ICON_CACHE = {}

local function find_wk_group(label)
    local k = label or ''
    local cached = WK_CACHE[k]
    if cached ~= nil then return cached or nil end
    local hit = false
    for i = 1, #WK_GROUPS do
        local g = WK_GROUPS[i]
        local pats = g.p
        for j = 1, #pats do
            if k:find(pats[j], 1, true) then
                hit = g
                break
            end
        end
        if hit then break end
    end
    WK_CACHE[k] = hit
    return hit or nil
end

local function classify_tier_and_wk(label)
    local k = label or ''
    local g = find_wk_group(k)
    if g then
        if (g.k == 'dual' or g.k == 'pside') and g.n == 'Escape pod' then
            return 'side', g.s
        end
        if (g.k == 'dual' or g.k == 'pside') and type(g.m) == 'string' and g.m:find('_to$') then
            return 'side', g.s
        end
        if g.k == 'main' or g.k == 'dual' or g.k == 'pside' then
            return 'main', g.m
        elseif g.k == 'ext' then
            return 'ext', g.m
        elseif g.k == 'base' then
            return 'base', g.m
        else
            return 'side', g.s
        end
    end
    local cached = TIER_CACHE[k]
    if cached ~= nil then return cached, '' end
    local res = 'main'
    for i = 1, #TIER_PATTERNS do
        local row = TIER_PATTERNS[i]
        local pats = row[2]
        for j = 1, #pats do
            if k:find(pats[j], 1, true) then
                res = row[1]
                break
            end
        end
        if res ~= 'main' then break end
    end
    TIER_CACHE[k] = res
    return res, ''
end

local function classify_tier(label)
    local tier = classify_tier_and_wk(label)
    return tier
end

local function classify_icon(cat, label)
    if cat == 'wp' then return 'gm_pin' end
    local k = label or ''
    local cached = ICON_CACHE[k]
    if cached ~= nil then return cached end
    local _, wi = classify_tier_and_wk(k)
    if type(wi) == 'string' and wi ~= '' then
        ICON_CACHE[k] = wi
        return wi
    end
    local res = 'gm_objective'
    for i = 1, #GPAT_FALLBACK do
        local row = GPAT_FALLBACK[i]
        local pats = row[2]
        for j = 1, #pats do
            if k:find(pats[j], 1, true) then
                res = row[1]
                break
            end
        end
        if res ~= 'gm_objective' then break end
    end
    ICON_CACHE[k] = res
    return res
end

local function fmt_dist(d)
    if d >= 1000 then
        return string.format('%.1fk', d * 0.001)
    end
    return tostring(math.floor(d + 0.5)) .. 'm'
end

local function dist2_xy(x1, y1, x2, y2)
    local dx, dy = x1 - x2, y1 - y2
    return dx * dx + dy * dy
end

local function dist3(x1, y1, z1, x2, y2, z2)
    local dx, dy, dz = x1 - x2, y1 - y2, z1 - z2
    return math.sqrt(dx * dx + dy * dy + dz * dz)
end

function M.new(E)
    local W    = type(E) == 'table' and E.World or {}
    local U    = type(E) == 'table' and E.Unit or {}
    local MS   = type(E) == 'table' and E.Mesh or {}
    local G    = type(E) == 'table' and E.GameSession or {}
    local N    = type(E) == 'table' and E.Network or {}
    local A    = type(E) == 'table' and E.Application or {}
    local V3   = type(E) == 'table' and E.Vector3 or nil
    local ID64 = type(E) == 'table' and E.IdString64 or nil

    local FN = {
        v3_elems  = fn_of(V3, 'to_elements'),
        v3_x      = fn_of(V3, 'x'),
        v3_y      = fn_of(V3, 'y'),
        v3_z      = fn_of(V3, 'z'),
        id_hex    = fn_of(ID64, 'from_hex'),
        w_ubr     = fn_of(W, 'units_by_resource'),
        u_alive   = fn_of(U, 'alive'),
        u_nsgi    = fn_of(U, 'num_scene_graph_items'),
        u_wpos    = fn_of(U, 'world_position'),
        u_has_sm  = fn_of(U, 'has_animation_state_machine'),
        u_get_st  = fn_of(U, 'animation_get_state'),
        u_nmesh   = fn_of(U, 'num_meshes'),
        u_mesh    = fn_of(U, 'mesh'),
        m_vis     = fn_of(MS, 'visibility'),
        n_sess    = fn_of(N, 'game_session'),
        n_peer    = fn_of(N, 'peer_id'),
        n_objinfo = fn_of(N, 'object_info'),
        g_insess  = fn_of(G, 'in_session'),
        g_host    = fn_of(G, 'game_session_host'),
        g_owned   = fn_of(G, 'objects_owned_by'),
        g_exists  = fn_of(G, 'game_object_exists'),
        g_istype  = fn_of(G, 'game_object_is_type'),
        g_field   = fn_of(G, 'game_object_field'),
        a_worlds  = fn_of(A, 'worlds'),
    }

    local ST = {
        scope = {},
        epoch = nil,
        world = nil,
        live_world = nil,
        alive_since = nil,
        heading = nil,

        -- Sliced local unit scan state
        scan_idx = 0,
        scan_seen = {},
        uo = {},          -- unit -> record
        learned_as = {},  -- kind -> { [state_key] = true }
        learned_lk = {},  -- kind -> { [look_str] = true }
        cleared = {},     -- list of { x, y, t }
        flashes = {},     -- active DONE flashes
        base_out = {},    -- cached unit pois

        -- Host/solo GameSession schema & object state
        gs_schema_at = 0,
        gs_probe_i = 0,
        gs_types = {},    -- short_t -> { lb, pos_n, ost_n, act_n, hid_n, prg_n } or false
        gs_type_list = {},
        gs_seen = {},     -- goid -> true/obj
        gs_objs = {},     -- goid -> rec
        gs_pend = {},
        gs_scan_at = 0,
        gs_read_at = 0,
        gs_pois = {},
        gs_pin_schema = nil,
        gs_pins = {},     -- peer/avatar -> { base, key, set }
        wp_pois = {},

        next_as_t = 0,
        next_lk_t = 0,
        next_logic_t = 0,
        next_scan_t = 0,

        sh_key = nil, ui_key = nil, last_render_at = -99,
        lk_cand = {}, lk_pool = {}, on_ob = {}, marked_ob = {}, prev_kb = {}, pin_pool = {},
        sh_cv = nil,
        ui_cv = nil,
        col_pool = {}, col_n = 0,
        img_pool = {}, img_n = 0,
        txt_pool = {}, txt_n = 0,
        placed = {},
        edge_l = {}, edge_r = {},
        vis_buf = {}, all_buf = {}, mk_pool = {}, kb_buf = {}, draw_vis_buf = {}, sq_buf = {},
        err_logged = false,
    }

    local function alloc_col(r, g, b, a)
        ST.col_n = ST.col_n + 1
        local c = ST.col_pool[ST.col_n]
        if not c then
            c = { r, g, b, a }
            ST.col_pool[ST.col_n] = c
        else
            c[1], c[2], c[3], c[4] = r, g, b, a
        end
        return c
    end

    local function alloc_img(r, g, b, a)
        local c = alloc_col(r, g, b, a)
        ST.img_n = ST.img_n + 1
        local o = ST.img_pool[ST.img_n]
        if not o then
            o = { color = c }
            ST.img_pool[ST.img_n] = o
        else
            o.color = c
        end
        return o
    end

    local function alloc_txt(sz, r, g, b, a, align)
        local c = alloc_col(r, g, b, a)
        ST.txt_n = ST.txt_n + 1
        local o = ST.txt_pool[ST.txt_n]
        if not o then
            o = { size = sz, align = align or 'center', color = c }
            ST.txt_pool[ST.txt_n] = o
        else
            o.size = sz
            o.align = align or 'center'
            o.color = c
        end
        return o
    end

    local function xyz(p)
        if p == nil then return nil end
        local tp = type(p)
        if tp == 'table' then
            local x, y, z = p.x, p.y, p.z
            if finite(x) and finite(y) and finite(z) then return x, y, z end
            return nil
        end
        if tp ~= 'userdata' then return nil end
        local x, y, z
        if FN.v3_elems then x, y, z = safe_call(FN.v3_elems, p) end
        if not finite(x) and FN.v3_x and FN.v3_y and FN.v3_z then
            x = safe_call(FN.v3_x, p); y = safe_call(FN.v3_y, p); z = safe_call(FN.v3_z, p)
        end
        if not finite(x) then
            local ok, ux, uy, uz = pcall(read_ud_xyz, p)
            if ok then x, y, z = ux, uy, uz end
        end
        if finite(x) and finite(y) and finite(z) and math.abs(x) < 4000 and math.abs(y) < 4000 then
            return x, y, z
        end
        return nil
    end

    local function live_world(w)
        if w == nil then return false end
        if ST.live_world ~= nil and w == ST.live_world then return true end
        local ws = safe_call(FN.a_worlds)
        if type(ws) ~= 'table' then return false end
        for _, v in pairs(ws) do
            if v == w then return true end
        end
        return false
    end

    local function clear_canvases(cv_sh, cv_ui)
        local cs = cv_sh or ST.sh_cv
        local cu = cv_ui or ST.ui_cv
        if cs and ST.sh_key then safe_call(cs.clear, cs) end
        if cu and ST.ui_key then safe_call(cu.clear, cu) end
        ST.sh_key, ST.ui_key = nil, nil
        ST.last_render_at, ST.last_h_disp = -99, nil
    end

    local function clear_session()
        ST.gs_seen, ST.gs_objs, ST.gs_pend = {}, {}, {}
        ST.gs_scan_at, ST.gs_read_at = 0, 0
        ST.gs_pois, ST.gs_pins, ST.wp_pois = {}, {}, {}
        ST.gs_probe_i, ST.gs_types, ST.gs_type_list = 0, {}, {}
        ST.gs_pin_schema = nil
    end

    local function reset()
        clear_canvases()
        ST.world = nil
        ST.live_world = nil
        ST.alive_since = nil
        ST.heading = nil
        ST.scan_idx = 0
        ST.scan_seen = {}
        ST.uo = {}
        ST.cleared = {}
        ST.flashes = {}
        ST.base_out = {}
        clear_session()
        ST.scope = {}
        ST.next_as_t = 0
        ST.next_lk_t = 0
        ST.lk_cand, ST.lk_pool, ST.on_ob, ST.marked_ob = {}, {}, {}, {}
        ST.next_logic_t = 0
        ST.next_scan_t = 0
    end

    local function mark_cleared(now, x, y)
        if not (finite(x) and finite(y)) then return end
        ST.cleared[#ST.cleared + 1] = { x, y, now }
        ST.flashes[#ST.flashes + 1] = { x = x, y = y, t = now }
    end

    -- Safe single-unit mesh visibility signature (never called on fresh/dead units)
    local function read_mesh_look(u)
        if not (FN.u_nmesh and FN.u_mesh and FN.m_vis) then return nil end
        local ok, n = pcall(FN.u_nmesh, u)
        if not ok or type(n) ~= 'number' then return false end
        if n < 1 then return nil end
        local lim = math.min(n, 24)
        local buf = {}
        for i = 1, lim do
            local ok1, m = pcall(FN.u_mesh, u, i)
            if not ok1 then return false end
            local ch = '?'
            if m ~= nil then
                local ok2, vis = pcall(FN.m_vis, m)
                if not ok2 then return false end
                ch = (vis == true and '1') or (vis == false and '0') or '?'
            end
            buf[i] = ch
        end
        return table.concat(buf)
    end

    local function seed_dead_look(kind)
        local k = ST.learned_lk[kind]
        if k ~= nil then return k end
        k = {}
        local preset = DEAD_LOOKS[kind]
        if preset then
            for lk in pairs(preset) do k[lk] = true end
        end
        ST.learned_lk[kind] = k
        return k
    end

    local function learn_as_done(o)
        if not (o.as and o.as0 and o.as ~= o.as0 and (o.as_n or 0) <= 4) then return end
        if o.as_un and o.as == o.as_un then return end
        local tbl = ST.learned_as[o.kind]
        if not tbl then
            tbl = {}
            ST.learned_as[o.kind] = tbl
        end
        tbl[o.as] = true
    end

    -- Step 1: Time-paced sliced local World.units_by_resource sweep (8 hashes / 40ms -> decoupled from FPS)
    local function step_unit_scan(now, world)
        if not (FN.w_ubr and FN.id_hex and FN.u_wpos) then return end
        if now < ST.next_scan_t then return end
        ST.next_scan_t = now + 0.04
        local total = #UOBJ_KEYS
        local n_slice = 8
        local idx = ST.scan_idx
        local seen = ST.scan_seen
        local st = ST.uo

        for _ = 1, n_slice do
            idx = idx + 1
            if idx > total then break end
            local hex = UOBJ_KEYS[idx]
            local def = UOBJ[hex]
            local id64 = safe_call(FN.id_hex, hex)
            if id64 ~= nil then
                local us = safe_call(FN.w_ubr, world, id64)
                if type(us) == 'table' then
                    for j = 1, #us do
                        local u = us[j]
                        if u and (not FN.u_alive or safe_call(FN.u_alive, u) == true) then
                            local ns = FN.u_nsgi and safe_call(FN.u_nsgi, u) or 1
                            if finite(ns) and ns >= 1 then
                                local pos = safe_call(FN.u_wpos, u, 0)
                                local x, y, z = xyz(pos)
                                if not x then
                                    pos = safe_call(FN.u_wpos, u, 1)
                                    x, y, z = xyz(pos)
                                end
                                if x then
                                    seen[u] = true
                                    local rec = st[u]
                                    if not rec then
                                        rec = {
                                            u = u, kind = hex, g = def[1], rule = def[2], label = def[3],
                                            x0 = x, y0 = y, x = x, y = y, z = z,
                                            t0 = now, miss = 0, near = 0,
                                            marker = MARK_UNITS[hex] or nil,
                                        }
                                        for _, prev in pairs(st) do
                                            if prev.kept and not prev.done and prev.kind == hex and prev.x
                                               and dist2_xy(prev.x, prev.y, x, y) < 9 then
                                                prev.done = 'restreamed'
                                            end
                                        end
                                        st[u] = rec
                                    else
                                        rec.x, rec.y, rec.z, rec.miss = x, y, z, 0
                                        if rec.rule == 'item' and not rec.done and dist2_xy(x, y, rec.x0, rec.y0) > 225 then
                                            rec.done = 'carried'
                                            mark_cleared(now, rec.x0, rec.y0)
                                        end
                                    end
                                end
                            end
                        end
                    end
                end
            end
        end

        if idx >= total then
            ST.scan_idx = 0
            -- Finalize sweep: detect missing units ONLY when squad has a member within 120m (14400 m^2)
            ST.scan_seen = {}
            local sq = ST.sq_pos or {}
            for u, rec in pairs(st) do
                if not seen[u] and not rec.done then
                    local close = false
                    for i = 1, #sq do
                        local p = sq[i]
                        if rec.x and dist2_xy(p[1], p[2], rec.x, rec.y) < 14400 then
                            close = true
                            break
                        end
                    end
                    if close then
                        rec.miss = rec.miss + 1
                        if rec.miss >= 2 then
                            rec.done = 'gone'
                            if rec.g == 'ob' and not rec.marker then
                                mark_cleared(now, rec.x, rec.y)
                            end
                        end
                    else
                        rec.kept = true
                        rec.miss = 0
                    end
                end
            end
        else
            ST.scan_idx = idx
        end
    end

    -- Step 2: Rate-limited state-machine & mesh-ruin checks (max 4 units/s, guarded against crashes)
    local function step_unit_states(now, hold, world_ok)
        if hold or not world_ok then return end
        local st = ST.uo

        if now >= ST.next_as_t and FN.u_has_sm and FN.u_get_st then
            ST.next_as_t = now + 1.5
            local checked = 0
            for u, o in pairs(st) do
                if checked >= 4 then break end
                if not o.done and not o.kept and o.g == 'ob' and o.as_sm ~= false
                   and (now - o.t0) >= 10 and (now >= (o.as_next or 0))
                   and safe_call(FN.u_alive, u) == true then
                    checked = checked + 1
                    o.as_next = now + 1.5
                    local okm, sm = pcall(FN.u_has_sm, u)
                    if okm and sm == true then
                        o.as_sm = true
                        local oks, a1, a2, a3, a4 = pcall(FN.u_get_st, u)
                        if oks and a1 ~= nil then
                            local key = tostring(a1) .. ',' .. tostring(a2) .. ',' .. tostring(a3) .. ',' .. tostring(a4)
                            if o.as0 == nil then
                                o.as0, o.as = key, key
                                local kd = ST.learned_as[o.kind]
                                if kd and kd[key] then o.done = 'learned_as' end
                            elseif key ~= o.as then
                                o.as_n = (o.as_n or 0) + 1
                                o.as, o.as_ch = key, now
                            end
                        end
                    else
                        o.as_sm = nil
                    end
                end
            end
        end

        if now >= ST.next_lk_t and FN.u_nmesh then
            ST.next_lk_t = now + 1.0
            local cand, pool = ST.lk_cand, ST.lk_pool
            for index = 1, #cand do
                cand[index].u, cand[index].o = nil, nil
                cand[index] = nil
            end
            for u, o in pairs(st) do
                if (o.g == 'nest' or o.rule == 'gone') and not o.done and not o.kept
                   and not o.marker and o.x and (now - o.t0) >= 10 and now >= (o.lk_next or 0) then
                    local mx = ST.px or o.x
                    local my = ST.py or o.y
                    local index = #cand + 1
                    local row = pool[index]
                    if not row then row = {}; pool[index] = row end
                    row.u, row.o, row.d2 = u, o, dist2_xy(mx, my, o.x, o.y)
                    cand[index] = row
                end
            end
            table.sort(cand, cmp_lk_cand)
            for i = 1, math.min(4, #cand) do
                local u, o = cand[i].u, cand[i].o
                o.lk_next = now + 1.5
                if safe_call(FN.u_alive, u) == true then
                    local lk = read_mesh_look(u)
                    if lk == nil then
                        o.marker = true
                    elseif lk ~= false then
                        local known = seed_dead_look(o.kind)
                        if o.lk0 == nil and not (not lk:find('[^1]') and (now - o.t0) < 15) then
                            o.lk0 = lk
                        end
                        if o.lk0 ~= nil then
                            if known[lk] then
                                o.done = 'destroyed'
                                if o.g == 'ob' then mark_cleared(now, o.x, o.y) end
                            elseif lk ~= o.lk0 then
                                local shows = (#lk ~= #o.lk0) or not o.lk0:find('0', 1, true)
                                if not shows then
                                    for k = 1, math.min(#lk, #o.lk0) do
                                        if lk:sub(k, k) == '1' and o.lk0:sub(k, k) == '0' then
                                            shows = true
                                            break
                                        end
                                    end
                                end
                                if shows then
                                    o.done = 'destroyed'
                                    if o.g == 'ob' then
                                        learn_as_done(o)
                                        mark_cleared(now, o.x, o.y)
                                    end
                                    known[lk] = true
                                else
                                    o.lk0 = lk
                                end
                            end
                        end
                    end
                end
            end
        end
    end

    -- Step 3: Completion rules (Site propagation, ICBM unlock chains, Hatchery/Lair clustering, Dwell)
    local function step_unit_rules(now)
        if now < ST.next_logic_t then return end
        local dt_l = (ST.next_logic_t > 0) and (now - ST.next_logic_t + 0.5) or 0.5
        if dt_l > 1.0 then dt_l = 0.5 end
        ST.next_logic_t = now + 0.5

        local st = ST.uo
        local sq = ST.sq_pos or {}

        -- Site propagation
        for _, o in pairs(st) do
            if o.done and not o.site_done and o.g == 'ob' and o.rule == 'gone' and o.done ~= 'site' and o.x then
                o.site_done = true
                for _, p in pairs(st) do
                    if p ~= o and not p.done and p.g == 'ob' and p.label == o.label and p.x
                       and dist2_xy(p.x, p.y, o.x, o.y) < 1600 then
                        p.done = 'site'
                    end
                end
            end
        end

        -- ICBM lock/unlock step chains
        for _, o in pairs(st) do
            local lock_tbl = LOCK_STATES[o.label or '']
            local locked = lock_tbl ~= nil and o.as ~= nil and lock_tbl[o.as] == true
            o.locked = locked or nil
            local ch = CHAIN_STEPS[o.label or '']
            if ch and o.g == 'ob' and o.as ~= nil and not locked and not o.chained then
                o.chained, o.as_un = true, o.as
                for _, p in pairs(st) do
                    if p ~= o and not p.done and p.g == 'ob' and ch[p.label or ''] then
                        p.done = 'steps_done'
                        mark_cleared(now, p.x, p.y)
                    end
                end
            end
            if ch and o.as_un and not o.done and o.as ~= o.as_un then
                local kd = ST.learned_as[o.kind]
                if kd and kd[o.as] then
                    o.done = 'done_state'
                    mark_cleared(now, o.x, o.y)
                end
            end
        end

        -- GameSession clear feedback clears local units within 50m
        local cleared = ST.cleared
        for _, o in pairs(st) do
            if not o.done and o.g == 'ob' and o.rule ~= 'item' and o.x then
                for i = 1, #cleared do
                    local c = cleared[i]
                    if dist2_xy(o.x, o.y, c[1], c[2]) < 2500 then
                        o.done = 'site_cleared'
                        break
                    end
                end
            end
        end

        -- Dwell / visit rule
        for _, o in pairs(st) do
            if not o.done and o.x and o.g == 'ob' then
                local asd = (o.rule == 'gone') and o.as_ch and o.as ~= o.as0
                if LOCK_STATES[o.label or ''] and o.as ~= o.as0 and not (o.as_un and o.as ~= o.as_un) then
                    asd = false
                end
                local lair = (o.label == 'stalker_lair')
                if o.rule == 'dwell' or asd or lair or o.rule == 'item' then
                    local inn, far = false, true
                    local r2_in = lair and 1225 or 400
                    for i = 1, #sq do
                        local q = sq[i]
                        local d2 = dist2_xy(q[1], q[2], o.x, o.y)
                        if d2 < r2_in then inn = true end
                        if d2 < 2500 then far = false end
                    end
                    if inn then
                        o.near = o.near + dt_l
                        o.away = nil
                    elseif far and (o.near >= 20 or (o.as_ch and o.as ~= o.as0 and (o.near >= 3 or asd))) then
                        o.away = o.away or now
                        if (now - o.away) >= 15 then
                            o.done = 'visited'
                            learn_as_done(o)
                            mark_cleared(now, o.x, o.y)
                            for _, p in pairs(st) do
                                if p ~= o and not p.done and p.g == 'ob' and p.rule ~= 'item' and p.x
                                   and dist2_xy(p.x, p.y, o.x, o.y) < 1600 then
                                    p.done = 'site'
                                end
                            end
                        end
                    else
                        o.away = nil
                    end
                end
            end
        end

        -- Hatchery & Stalker Lair bug-hole ownership + Hatchery 95% egg check
        local hat_of = {}
        for _, h in pairs(st) do
            local hr2 = (h.label == 'purge_hatchery' and 3600) or (h.label == 'stalker_lair' and 1225)
            if h.g == 'ob' and hr2 and h.x then
                local n_, open_ = 0, 0
                for _, q in pairs(st) do
                    if q.g == 'nest' and not q.marker and q.x and dist2_xy(q.x, q.y, h.x, h.y) < hr2 then
                        hat_of[q] = h
                        n_ = n_ + 1
                        if not q.done then open_ = open_ + 1 end
                    end
                end
                if not h.done and n_ > 0 and open_ == 0 then
                    h.done = 'holes_closed'
                    mark_cleared(now, h.x, h.y)
                end
            end
        end
        for _, h in pairs(st) do
            if h.g == 'ob' and h.label == 'purge_hatchery' and h.x and not h.done then
                local n_, gone_, grp = 0, 0, {}
                for _, q in pairs(st) do
                    if q.g == 'ob' and q.label == 'purge_hatchery' and not q.marker and q.x
                       and dist2_xy(q.x, q.y, h.x, h.y) < 3600 then
                        n_ = n_ + 1
                        grp[#grp + 1] = q
                        if q.done or (q.as0 ~= nil and q.as ~= q.as0) then gone_ = gone_ + 1 end
                    end
                end
                if n_ >= 5 and gone_ >= math.ceil(n_ * 0.95 - 1e-6) then
                    for i = 1, #grp do
                        if not grp[i].done then grp[i].done = 'hatchery_cleared' end
                    end
                    mark_cleared(now, h.x, h.y)
                end
            end
        end

        -- Build clean output list + cluster enemy outposts (within 50m -> 1 outpost marker)
        local out, bases = {}, {}
        local fac_map = { nest = 'bug', fab = 'bot', warp = 'squid' }
        for _, o in pairs(st) do
            local fac = fac_map[o.g]
            if fac and not hat_of[o] and not o.marker and o.x then
                local b = nil
                for i = 1, #bases do
                    local q = bases[i]
                    if q.fac == fac then
                        for j = 1, #q.m do
                            if dist2_xy(q.m[j].x, q.m[j].y, o.x, o.y) < 2500 then
                                b = q
                                break
                            end
                        end
                    end
                    if b then break end
                end
                if not b then
                    b = { fac = fac, m = {}, live = 0 }
                    bases[#bases + 1] = b
                end
                local dup = false
                for j = 1, #b.m do
                    if dist2_xy(b.m[j].x, b.m[j].y, o.x, o.y) < 16 then
                        dup = true
                        break
                    end
                end
                if not dup then
                    b.m[#b.m + 1] = o
                    if not o.done then b.live = b.live + 1 end
                end
            elseif o.g == 'ob' and not o.done and o.x then
                out[#out + 1] = {
                    cat = 'ob', x = o.x, y = o.y, z = o.z,
                    label = o.label, locked = o.locked,
                    tier = classify_tier(o.label),
                    icon = classify_icon('ob', o.label),
                }
            end
        end

        for i = 1, #bases do
            local b = bases[i]
            if b.live > 0 then
                local n = #b.m
                local sx, sy, sz = 0, 0, 0
                for j = 1, n do
                    sx = sx + b.m[j].x
                    sy = sy + b.m[j].y
                    sz = sz + (b.m[j].z or 0)
                end
                local ic_name = (b.fac == 'bug' and 'gm_nest') or ((b.fac == 'bot' and 'gm_fab') or 'gm_warp')
                local sz_list = BASE_SIZES[b.fac]
                if sz_list then
                    for j = 1, #sz_list do
                        ic_name = sz_list[j][2]
                        if n <= sz_list[j][1] then break end
                    end
                end
                local big = (ic_name == 'wk_terminid_mega_nest' or ic_name == 'wk_automaton_fortress')
                out[#out + 1] = {
                    cat = 'ob', x = sx / n, y = sy / n, z = sz / n,
                    label = 'outpost_' .. b.fac,
                    tier = big and 'bigbase' or 'base',
                    icon = ic_name,
                }
            end
        end
        ST.base_out = out
    end

    -- Step 4: Solo/Host GameSession objective + local/squad map-pin reader
    local function probe_gs_types(session)
        if not FN.n_objinfo or ST.gs_probe_i >= #OB_NET_TYPES then return end
        local limit = math.min(#OB_NET_TYPES, ST.gs_probe_i + 6)
        for i = ST.gs_probe_i + 1, limit do
            local entry = OB_NET_TYPES[i]
            local info = safe_call(FN.n_objinfo, entry.t)
            if type(info) == 'table' and type(info.fields) == 'table' then
                local rec = { lb = entry.lb }
                for _, f in ipairs(info.fields) do
                    if type(f) == 'table' then
                        local h = norm_fid(f.id)
                        local nm = (type(f.name) == 'string' and f.name ~= '') and f.name or nil
                        if h == '8bbeb160' then rec.pos_n = nm or 'position'
                        elseif h == '0b7b56cc' then rec.ost_n = nm or 'objective_state'
                        elseif h == '49de1d41' or h == 'b19ad128' then rec.act_n = nm or rec.act_n
                        elseif h == '2cbc16a4' then rec.hid_n = nm or rec.hid_n
                        elseif h == '242dcfa5' then rec.prg_n = nm or rec.prg_n end
                    end
                end
                if rec.pos_n then
                    ST.gs_types[entry.t] = rec
                    ST.gs_type_list[#ST.gs_type_list + 1] = entry.t
                else
                    ST.gs_types[entry.t] = false
                end
            else
                ST.gs_types[entry.t] = false
            end
        end
        ST.gs_probe_i = limit
    end

    local function verify_pin_schema()
        if ST.gs_pin_schema ~= nil then return ST.gs_pin_schema end
        if not FN.n_objinfo then ST.gs_pin_schema = false; return false end
        local info = safe_call(FN.n_objinfo, 'vvhx8ga')
        if type(info) ~= 'table' or type(info.fields) ~= 'table' then
            ST.gs_pin_schema = false
            return false
        end
        local pos_n, flg_n = nil, nil
        for _, r in pairs(info.fields) do
            if type(r) == 'table' then
                local h = norm_fid(r.id)
                local nm = (type(r.name) == 'string' and r.name ~= '') and r.name or nil
                if h == '4b7fae39' then pos_n = nm or 'wfxoobb'
                elseif h == 'b463e168' then flg_n = nm or 'kv9qrhc' end
            end
        end
        if pos_n then
            ST.gs_pin_schema = { pos = pos_n, flg = flg_n }
        else
            ST.gs_pin_schema = false
        end
        return ST.gs_pin_schema
    end

    local function step_sessions_and_pins(now, me, players, opts)
        local sess = FN.n_sess and safe_call(FN.n_sess) or nil
        if not sess or safe_call(FN.g_insess, sess) ~= true then
            if Scope.update(ST.scope, nil, nil, nil) then clear_session() end
            return
        end
        if Scope.update(ST.scope, sess, safe_call(FN.n_peer), safe_call(FN.g_host, sess)) then clear_session() end
        local me_peer = ST.scope.peer
        if not me_peer then return end
        local local_pins = opts.show_pins ~= false
        local team_pins = ST.scope.hosting and opts.show_mate_pins == true

        -- Read map pins directly from active avatar goids (safe verified vvhx8ga schema)
        local wps = ST.wp_pois
        for index = 1, #wps do wps[index] = nil end
        local p_schema = (local_pins or team_pins) and verify_pin_schema() or false
        if p_schema and FN.g_exists and FN.g_istype and FN.g_field then
            local count = team_pins and type(players) == 'table' and #players or 0
            for index = 0, count do
                local mine = index == 0
                local p = me
                if not mine then p = players[index] end
                local av = type(p) == 'table' and p.entity or nil
                if av and ((mine and local_pins and p.is_local ~= false) or (not mine and p.is_local == false))
                   and safe_call(FN.g_exists, sess, av) == true
                   and safe_call(FN.g_istype, sess, av, 'vvhx8ga') == true then
                    local flag = p_schema.flg and tonumber(safe_call(FN.g_field, sess, av, p_schema.flg)) or 1
                    local px, py, pz = xyz(safe_call(FN.g_field, sess, av, p_schema.pos))
                    if px then
                        local qx, qy = math.floor(px * 10 + 0.5), math.floor(py * 10 + 0.5)
                        local st_p = ST.gs_pins[av]
                        if not st_p then
                            st_p = { qx = qx, qy = qy, set = false }
                            ST.gs_pins[av] = st_p
                        elseif qx ~= st_p.qx or qy ~= st_p.qy then
                            st_p.qx, st_p.qy = qx, qy
                            st_p.set = true
                        end
                        local empty = (math.abs(px) + math.abs(py) < 0.05) or (pz and pz >= 899)
                        if (flag == nil or flag ~= 0) and (mine or st_p.set) and not empty then
                            local slot = tonumber(p.slot) or 0
                            local next_pin = #wps + 1
                            local pin = ST.pin_pool[next_pin]
                            if not pin then
                                pin = { cat = 'wp', tier = 'pin', icon = 'gm_pin', flat = true, label = 'map_pin' }
                                ST.pin_pool[next_pin] = pin
                            end
                            pin.x, pin.y, pin.z, pin.slot = px, py, pz or 0, (slot % 4) + 1
                            wps[next_pin] = pin
                        end
                    end
                end
            end
        end

        -- Host / Solo GameSession objective boost (never lists another peer's objects as guest)
        if not ST.scope.hosting or opts.host_gs == false then
            if next(ST.gs_pois) then ST.gs_pois = {} end
            return
        end

        probe_gs_types(sess)
        local tlist = ST.gs_type_list
        if #tlist == 0 then return end

        if now >= ST.gs_scan_at and FN.g_owned then
            ST.gs_scan_at = now + 2.0
            local ids = safe_call(FN.g_owned, sess, me_peer)
            local now_g = {}
            if type(ids) == 'table' then
                for _, goid in pairs(ids) do
                    if type(goid) == 'number' then
                        now_g[goid] = true
                        if ST.gs_seen[goid] == nil then
                            ST.gs_seen[goid] = false
                            ST.gs_pend[#ST.gs_pend + 1] = { g = goid, k = 0 }
                        end
                    end
                end
            end
            for goid in pairs(ST.gs_seen) do
                if not now_g[goid] then
                    ST.gs_seen[goid] = nil
                    ST.gs_objs[goid] = nil
                end
            end
        end

        -- Type queued GameSession objects with strict per-frame budget
        local pend = ST.gs_pend
        if #pend > 0 and FN.g_exists and FN.g_istype then
            local budget = 40
            local i = 1
            while i <= #pend and budget > 0 do
                local e = pend[i]
                if ST.gs_seen[e.g] ~= false then
                    i = i + 1
                else
                    budget = budget - 1
                    if safe_call(FN.g_exists, sess, e.g) ~= true then
                        ST.gs_seen[e.g] = true
                        i = i + 1
                    else
                        while not e.typ and e.k < #tlist and budget > 0 do
                            e.k = e.k + 1
                            budget = budget - 1
                            local tid = tlist[e.k]
                            if safe_call(FN.g_istype, sess, e.g, tid) == true then
                                e.typ = tid
                            end
                        end
                        if e.typ or e.k >= #tlist then
                            ST.gs_seen[e.g] = e.typ or true
                            if e.typ then
                                ST.gs_objs[e.g] = { t = e.typ, g = e.g, lb = ST.gs_types[e.typ].lb, done = false, was_ost = false }
                            end
                            i = i + 1
                        end
                    end
                end
            end
            if i > 1 then
                local rest = {}
                for j = i, #pend do rest[#rest + 1] = pend[j] end
                ST.gs_pend = rest
            end
        end

        if now >= ST.gs_read_at and FN.g_exists and FN.g_istype and FN.g_field then
            ST.gs_read_at = now + 0.4
            local out = {}
            for goid, o in pairs(ST.gs_objs) do
                local sc_info = ST.gs_types[o.t]
                if sc_info and not o.done
                   and safe_call(FN.g_exists, sess, goid) == true
                   and safe_call(FN.g_istype, sess, goid, o.t) == true then
                    local px, py, pz = xyz(safe_call(FN.g_field, sess, goid, sc_info.pos_n))
                    if px and (math.abs(px) + math.abs(py) + math.abs(pz) > 0.05) then
                        if sc_info.ost_n then
                            local ost = safe_call(FN.g_field, sess, goid, sc_info.ost_n)
                            if ost == 2 or ost == 3 then
                                o.done = true
                                mark_cleared(now, px, py)
                            elseif ost == 0 or ost == 1 then
                                o.was_ost = true
                            end
                        end
                        if sc_info.act_n and not o.done then
                            local av = safe_call(FN.g_field, sess, goid, sc_info.act_n)
                            if av == true then o.was_act = true
                            elseif av == false and o.was_act then o.done = true; mark_cleared(now, px, py) end
                        end
                        if sc_info.hid_n and not o.done then
                            local hv = safe_call(FN.g_field, sess, goid, sc_info.hid_n)
                            if hv == false then o.was_hid = true
                            elseif hv == true and o.was_hid then o.done = true; mark_cleared(now, px, py) end
                        end
                        if not o.done then
                            out[#out + 1] = {
                                cat = 'ob', x = px, y = py, z = pz,
                                label = sc_info.lb,
                                tier = classify_tier(sc_info.lb),
                                icon = classify_icon('ob', sc_info.lb),
                            }
                        end
                    end
                end
            end
            ST.gs_pois = out
        end
    end

    local function marker_color(e)
        if e.cat == 'wp' then
            return SQUAD_COLS[((e.slot or 1) - 1) % #SQUAD_COLS + 1]
        end
        if e.locked then return COL.LOCKED end
        if e.tier == 'ext' then return COL.EXT end
        if e.tier == 'side' then return COL.SIDE end
        if e.tier == 'base' or e.tier == 'bigbase' then return COL.BASE end
        return COL.MAIN
    end

    local function marker_prio(e)
        if e.marked then return 0 end
        if e.tier == 'main' or e.tier == 'ext' then return 1 end
        if e.cat == 'wp' then return 2 end
        if e.tier == 'side' then return 3 end
        if e.tier == 'bigbase' then return 4 end
        return 5
    end

    local function est_tw(s, sz)
        return #s * sz * 0.56
    end

    local function draw_corner_brackets(cv, cx, cy, sz, col, sc)
        local h = sz * 0.54
        local l = sz * 0.30
        local w = math.max(1, math.floor(1.3 * sc + 0.5))
        cv:rect(cx - h, cy - h, l, w, col)
        cv:rect(cx - h, cy - h, w, l, col)
        cv:rect(cx + h - l, cy - h, l, w, col)
        cv:rect(cx + h - w, cy - h, w, l, col)
        cv:rect(cx - h, cy + h - w, l, w, col)
        cv:rect(cx - h, cy + h - l, w, l, col)
        cv:rect(cx + h - l, cy + h - w, l, w, col)
        cv:rect(cx + h - w, cy + h - l, w, l, col)
    end

    local function cmp_markers(a, b)
        if a.pr ~= b.pr then return a.pr < b.pr end
        return a.d < b.d
    end

    local function collect_markers(ox, oy, oz, heading_raw, cx, span, ppd, opts)
        local all = ST.all_buf
        for k = 1, #all do all[k] = nil end
        local uo_list, gs_list = ST.base_out, ST.gs_pois
        for i = 1, #uo_list do all[#all + 1] = uo_list[i] end
        for i = 1, #gs_list do
            local g, dup = gs_list[i], false
            for j = 1, #all do
                if all[j].cat == 'ob' and dist2_xy(all[j].x, all[j].y, g.x, g.y) < 1225 then
                    dup = true
                    break
                end
            end
            if not dup then all[#all + 1] = g end
        end

        local pins = ST.wp_pois
        local on_ob, marked_ob = ST.on_ob, ST.marked_ob
        for pin in pairs(on_ob) do on_ob[pin] = nil end
        for marker in pairs(marked_ob) do marked_ob[marker] = nil end
        for i = 1, #pins do
            local q = pins[i]
            local best, bd2 = nil, 2500
            for j = 1, #all do
                local o = all[j]
                if o.cat == 'ob' then
                    local lim = (o.tier == 'base' or o.tier == 'bigbase') and 1225 or 2500
                    local d2 = dist2_xy(q.x, q.y, o.x, o.y)
                    if d2 < lim and d2 < bd2 then best, bd2 = o, d2 end
                end
            end
            if best then
                marked_ob[best] = q
                on_ob[q] = true
            else
                all[#all + 1] = q
            end
        end

        local main_left = false
        for i = 1, #all do
            if all[i].cat == 'ob' and all[i].tier == 'main' then
                main_left = true
                break
            end
        end

        local show_main = (opts.show_main ~= false)
        local show_side = (opts.show_side ~= false)
        local ext_mode  = tonumber(opts.ext_mode) or 1
        local show_base = (opts.show_bases ~= false)

        local vis, edge_l, edge_r = ST.vis_buf, ST.edge_l, ST.edge_r
        for k = 1, #vis do vis[k] = nil end
        for k = 1, #edge_l do edge_l[k] = nil end
        for k = 1, #edge_r do edge_r[k] = nil end
        local mk_pool, mk_n = ST.mk_pool, 0

        for i = 1, #all do
            local p = all[i]
            if not on_ob[p] then
                local want = true
                if p.cat == 'ob' then
                    local mk = marked_ob[p]
                    if p.tier == 'main' and not show_main and not mk then want = false
                    elseif p.tier == 'side' and not show_side and not mk then want = false
                    elseif (p.tier == 'base' or p.tier == 'bigbase') and not show_base and not mk then want = false
                    elseif p.tier == 'ext' then
                        if ext_mode == 3 then want = false
                        elseif ext_mode == 1 and main_left and not mk then want = false end
                    end
                end
                if want then
                    local dx, dy = p.x - ox, p.y - oy
                    if dx * dx + dy * dy > 0.25 then
                        local dist = (oz and not p.flat and p.z) and dist3(ox, oy, oz, p.x, p.y, p.z) or math.sqrt(dx * dx + dy * dy)
                        local rel = (math.deg(math.atan2(dx, dy)) - heading_raw + 540) % 360 - 180
                        mk_n = mk_n + 1
                        local e = mk_pool[mk_n]
                        if not e then e = {}; mk_pool[mk_n] = e end
                        e.p, e.d, e.rel, e.sx = p, dist, rel, cx + rel * ppd
                        e.tier, e.icon, e.cat, e.slot = p.tier, p.icon, p.cat, p.slot
                        e.locked, e.marked = p.locked, marked_ob[p]
                        e.pr = marker_prio(e)
                        if math.abs(rel) <= span then
                            vis[#vis + 1] = e
                        elseif rel < 0 then
                            edge_l[#edge_l + 1] = e
                        else
                            edge_r[#edge_r + 1] = e
                        end
                    end
                end
            end
        end

        table.sort(vis, cmp_markers)
        if #edge_l > 1 then table.sort(edge_l, cmp_markers) end
        if #edge_r > 1 then table.sort(edge_r, cmp_markers) end
        return vis, edge_l, edge_r
    end

    local function draw_shapes(cv_sh, sc, cx, y, hw, span, ppd, h_disp, mast_a, back_a, ic_sz, ic_cy, draw_vis, edge_l, edge_r, players, ox, oy, heading_raw, opts)
        cv_sh:begin()
        if back_a > 0.01 then
            cv_sh:rect(cx - hw - 12 * sc, y - 34 * sc, (hw + 12 * sc) * 2, 52 * sc,
                alloc_col(8, 10, 14, math.floor(back_a * 200)))
        end

        cv_sh:rect(cx - hw, y, hw * 2, math.max(1, sc),
            alloc_col(COL.TRACK[1], COL.TRACK[2], COL.TRACK[3], math.floor(95 * mast_a)))
        local tick_w = math.max(1, math.floor(1.3 * sc + 0.5))
        local deg_d = math.ceil((h_disp - span) / 15) * 15
        while deg_d <= h_disp + span do
            local o = deg_d - h_disp
            local m360 = math.floor(deg_d + 0.5) % 360
            local th = (m360 % 90 == 0) and (7.5 * sc) or ((m360 % 45 == 0) and (4.8 * sc) or (2.6 * sc))
            local fade = clamp(1 - math.abs(o) / span * 0.78, 0.15, 1)
            local rgb = (m360 == 0) and COL.MAIN or ((m360 % 45 == 0) and COL.WHITE or COL.TRACK)
            local ta = math.floor(((m360 == 0) and 240 or ((m360 % 45 == 0) and 205 or 145)) * fade * mast_a)
            cv_sh:rect(cx + o * ppd - tick_w * 0.5, y - th, tick_w, th, alloc_col(rgb[1], rgb[2], rgb[3], ta))
            deg_d = deg_d + 15
        end

        cv_sh:triangle(cx - 3.2 * sc, y + 4.5 * sc, cx + 3.2 * sc, y + 4.5 * sc, cx, y + 0.5 * sc,
            alloc_col(COL.WHITE[1], COL.WHITE[2], COL.WHITE[3], math.floor(235 * mast_a)))

        if opts.show_mates and type(players) == 'table' then
            local ts = 3.6 * sc
            for i = 1, #players do
                local pl = players[i]
                if type(pl) == 'table' and not pl.is_local and pl.life ~= 'dead' and type(pl.position) == 'table' and finite(pl.position.x) then
                    local dx, dy = pl.position.x - ox, pl.position.y - oy
                    if dx * dx + dy * dy > 1 then
                        local rel = (math.deg(math.atan2(dx, dy)) - heading_raw + 540) % 360 - 180
                        if math.abs(rel) <= span then
                            local sc_rgb = SQUAD_COLS[((tonumber(pl.slot) or 0) % #SQUAD_COLS) + 1]
                            local mx = cx + rel * ppd
                            cv_sh:triangle(mx - ts, y + 5.5 * sc, mx + ts, y + 5.5 * sc, mx, y + 1.2 * sc,
                                alloc_col(sc_rgb[1], sc_rgb[2], sc_rgb[3], math.floor(230 * mast_a)))
                        end
                    end
                end
            end
        end

        for i = 1, #draw_vis do
            local e = draw_vis[i]
            local rgb = marker_color(e)
            local ma = e.locked and math.floor(175 * mast_a) or math.floor(245 * mast_a)
            local sz = ic_sz * (e.s_mul or 1)
            cv_sh:rect(e.sx - tick_w * 0.5, y - 4.5 * sc, tick_w, 5 * sc, alloc_col(rgb[1], rgb[2], rgb[3], ma))
            cv_sh:circle(e.sx, ic_cy, sz * 0.62, alloc_col(COL.SHADOW[1], COL.SHADOW[2], COL.SHADOW[3], math.floor(148 * mast_a)), CIRCLE_SEG14)
            if e.marked then
                draw_corner_brackets(cv_sh, e.sx, ic_cy, sz * 1.18, alloc_col(COL.MAIN[1], COL.MAIN[2], COL.MAIN[3], math.floor(240 * mast_a)), sc)
            end
        end

        for sd = -1, 1, 2 do
            local lst = (sd < 0) and edge_l or edge_r
            if #lst > 0 then
                local rgb = marker_color(lst[1])
                local ex, ey = cx + sd * (hw + 6 * sc), ic_cy + 3 * sc
                cv_sh:triangle(ex, ey - 4.2 * sc, ex, ey + 4.2 * sc, ex + sd * 6.5 * sc, ey,
                    alloc_col(rgb[1], rgb[2], rgb[3], math.floor(235 * mast_a)))
            end
        end
        cv_sh:finish()
    end

    local function draw_ui(cv_ui, now, sc, cx, y, hw, span, ppd, h_disp, mast_a, ic_sz, ic_cy, d_sz, c_sz, dist_y, draw_vis, edge_l, edge_r, fl_keep, ox, oy, heading_raw, opts)
        local dir_tbl = (opts.dir_lang == 2) and DIRS_ZH or DIRS_EN
        cv_ui:begin()
        local c_deg = math.ceil((h_disp - span) / 45) * 45
        while c_deg <= h_disp + span do
            local o = c_deg - h_disp
            local m360 = math.floor(c_deg + 0.5) % 360
            if m360 % 45 == 0 then
                local idx_d = (math.floor(m360 / 45) % 8) + 1
                local fade = clamp(1 - math.abs(o) / span * 0.85, 0.12, 1)
                local is_n = (idx_d == 1)
                local rgb = is_n and COL.MAIN or ((m360 % 90 == 0) and COL.WHITE or COL.MUTED)
                local tx, ty_d, lbl = cx + o * ppd, y + 5.5 * sc, dir_tbl[idx_d]
                cv_ui:text(lbl, tx + 1, ty_d + 1, alloc_txt(c_sz, 6, 8, 12, math.floor(150 * fade * mast_a), 'center'))
                cv_ui:text(lbl, tx, ty_d, alloc_txt(c_sz, rgb[1], rgb[2], rgb[3], math.floor((is_n and 245 or 210) * fade * mast_a), 'center'))
            end
            c_deg = c_deg + 45
        end

        for i = 1, #draw_vis do
            local e = draw_vis[i]
            local rgb = marker_color(e)
            local ma = e.locked and math.floor(175 * mast_a) or math.floor(245 * mast_a)
            local sz = ic_sz * (e.s_mul or 1)
            local slug = 'mods/minimal_hud/img/' .. (e.icon or 'gm_objective')
            cv_ui:image(slug, e.sx - sz * 0.5, ic_cy - sz * 0.5, sz, sz, alloc_img(rgb[1], rgb[2], rgb[3], ma))
            local d_str = fmt_dist(e.d)
            local dc = d_sz * ((e.s_mul or 1) >= 1 and 1.0 or 0.90)
            local dy_t = ic_cy - sz * 0.5 - dc - 1.5 * sc
            cv_ui:text(d_str, e.sx + 1, dy_t + 1, alloc_txt(dc, 6, 8, 12, math.floor(165 * mast_a), 'center'))
            cv_ui:text(d_str, e.sx, dy_t, alloc_txt(dc, COL.CREAM[1], COL.CREAM[2], COL.CREAM[3], ma, 'center'))
        end

        local done_s = (opts.dir_lang == 2) and '完成' or 'DONE'
        for i = 1, #fl_keep do
            local f = fl_keep[i]
            local rel = (math.deg(math.atan2(f.x - ox, f.y - oy)) - heading_raw + 540) % 360 - 180
            if math.abs(rel) <= span then
                local fx_s = cx + rel * ppd
                local fa = math.floor(245 * math.min(1, (2.5 - (now - f.t)) / 0.6) * mast_a)
                cv_ui:text(done_s, fx_s + 1, dist_y + 1, alloc_txt(d_sz, 6, 8, 12, math.floor(fa * 0.65), 'center'))
                cv_ui:text(done_s, fx_s, dist_y, alloc_txt(d_sz, COL.DONE[1], COL.DONE[2], COL.DONE[3], fa, 'center'))
            end
        end

        for sd = -1, 1, 2 do
            local lst = (sd < 0) and edge_l or edge_r
            local n = #lst
            if n > 0 then
                local top = lst[1]
                local rgb = marker_color(top)
                local ex = cx + sd * (hw + 16 * sc)
                local align = (sd < 0) and 'right' or 'left'
                local s_d = fmt_dist(top.d)
                local ey_d = ic_cy - d_sz * 0.45
                if n > 1 then
                    local s_cnt = 'x' .. tostring(n)
                    cv_ui:text(s_cnt, ex + 1, ey_d - d_sz - 1 * sc + 1, alloc_txt(d_sz * 0.88, 6, 8, 12, math.floor(155 * mast_a), align))
                    cv_ui:text(s_cnt, ex, ey_d - d_sz - 1 * sc, alloc_txt(d_sz * 0.88, rgb[1], rgb[2], rgb[3], math.floor(230 * mast_a), align))
                end
                cv_ui:text(s_d, ex + 1, ey_d + 3.5 * sc + 1, alloc_txt(d_sz * 0.92, 6, 8, 12, math.floor(155 * mast_a), align))
                cv_ui:text(s_d, ex, ey_d + 3.5 * sc, alloc_txt(d_sz * 0.92, COL.CREAM[1], COL.CREAM[2], COL.CREAM[3], math.floor(225 * mast_a), align))
            end
        end
        cv_ui:finish()
    end

    local function render(now, scr, sc, ox, oy, oz, heading_raw, players, opts, cv_sh, cv_ui)
        local min_dt = (opts.load_level or 0) >= 1 and 0.032 or 0.015
        if ST.sh_key and ST.ui_key and now - ST.last_render_at < min_dt then return end
        ST.last_render_at = now
        local wf = clamp(tonumber(opts.width_pct) or 100, 60, 180) * 0.01
        local span = clamp(tonumber(opts.deg) or 120, 60, 180) * 0.5
        local hw = 155 * sc * wf
        local ppd = hw / span
        local cx = scr.w * 0.5
        local y = clamp(scr.h * 0.048 + (tonumber(opts.dy) or 0) * sc, 36 * sc, scr.h * 0.42)
        local north = ((tonumber(opts.north) or 1) - 1) * 90
        local h_disp = (heading_raw + north) % 360
        if not ST.last_h_disp or math.abs((h_disp - ST.last_h_disp + 180) % 360 - 180) >= 0.30 then
            ST.last_h_disp = h_disp
        end
        h_disp = ST.last_h_disp
        heading_raw = (h_disp - north) % 360

        local mast_a = clamp(tonumber(opts.alpha) or 90, 20, 100) * 0.01
        if opts.ads_fade ~= false and opts.aiming then mast_a = mast_a * 0.55 end
        local back_a = clamp(tonumber(opts.back_alpha) or 28, 0, 90) * 0.01 * mast_a

        local vis, edge_l, edge_r = collect_markers(ox, oy, oz, heading_raw, cx, span, ppd, opts)

        local flashes = ST.flashes
        local fl_w = 0
        for i = 1, #flashes do
            local fl = flashes[i]
            if (now - fl.t) < 2.5 then
                fl_w = fl_w + 1
                if fl_w ~= i then flashes[fl_w] = fl end
            end
        end
        for i = fl_w + 1, #flashes do flashes[i] = nil end

        local kb = ST.kb_buf
        local kb_n = 18
        kb[1] = math.floor(ST.last_h_disp * 3 + 0.5)
        kb[2] = math.floor(y)
        kb[3] = math.floor(mast_a * 50)
        kb[4] = (fl_w > 0) and math.floor(now * 10) or -1
        kb[5] = #vis
        kb[6] = #edge_l
        kb[7] = #edge_r
        kb[8], kb[9] = edge_l[1] and distance_key(edge_l[1].d), edge_r[1] and distance_key(edge_r[1].d)
        kb[10], kb[11], kb[12], kb[13], kb[14] = cx, hw, span, back_a, opts.icon_scale
        kb[15], kb[16] = sc, opts.dir_lang
        kb[17], kb[18] = edge_l[1] and marker_color(edge_l[1]), edge_r[1] and marker_color(edge_r[1])
        for i = 1, math.min(#vis, 8) do
            local e = vis[i]
            kb[kb_n + 1] = math.floor(e.sx * 2 + 0.5)
            kb[kb_n + 2] = distance_key(e.d)
            kb[kb_n + 3] = e.icon or ''
            kb[kb_n + 4], kb[kb_n + 5] = e.locked, not not e.marked
            kb[kb_n + 6], kb[kb_n + 7] = e.slot, e.tier
            kb_n = kb_n + 7
        end
        if opts.show_mates and type(players) == 'table' then
            for i = 1, #players do
                local pl = players[i]
                if type(pl) == 'table' and not pl.is_local and pl.life ~= 'dead' and type(pl.position) == 'table' and finite(pl.position.x) then
                    kb[kb_n + 1], kb[kb_n + 2], kb[kb_n + 3] = i, math.floor(pl.position.x * 0.5), math.floor(pl.position.y * 0.5)
                    kb_n = kb_n + 3
                end
            end
        end
        local previous = ST.prev_kb
        local changed = ST.sh_key ~= kb_n or ST.ui_key ~= kb_n
        for index = 1, kb_n do
            if previous[index] ~= kb[index] then changed = true; break end
        end
        if not changed then return end
        for index = 1, kb_n do previous[index] = kb[index] end
        ST.sh_key, ST.ui_key = kb_n, kb_n
        ST.col_n, ST.img_n, ST.txt_n = 0, 0, 0

        local isz_mul = clamp(tonumber(opts.icon_scale) or 100, 60, 160) * 0.01
        local d_sz, ic_sz, c_sz = clamp(10 * sc * isz_mul, 8, 16), clamp(15 * sc * isz_mul, 10, 26), 10.5 * sc
        local ic_cy = y - 11.5 * sc
        local dist_y = ic_cy - ic_sz * 0.5 - d_sz - 1.5 * sc

        local placed, draw_vis, n_placed = ST.placed, ST.draw_vis_buf, 0
        for k = 1, #draw_vis do draw_vis[k] = nil end
        for i = 1, #vis do
            if n_placed >= 7 then break end
            local e = vis[i]
            local big = (e.tier == 'main' or e.tier == 'ext' or e.cat == 'wp' or e.tier == 'bigbase')
            local s_mul = (big and 1.08 or 0.90) * isz_mul
            local half = math.max(ic_sz * s_mul * 0.55, est_tw(fmt_dist(e.d), d_sz) * 0.5) + 4 * sc
            if e.marked then half = math.max(half, ic_sz * s_mul * 0.85) end
            local free = true
            for j = 1, n_placed do
                if math.abs(placed[j].sx - e.sx) < (placed[j].half + half) then free = false; break end
            end
            if free then
                n_placed = n_placed + 1
                local pl_slot = placed[n_placed]
                if pl_slot then pl_slot.sx, pl_slot.half = e.sx, half
                else placed[n_placed] = { sx = e.sx, half = half } end
                e.s_mul = s_mul
                draw_vis[#draw_vis + 1] = e
            end
        end

        draw_shapes(cv_sh, sc, cx, y, hw, span, ppd, h_disp, mast_a, back_a, ic_sz, ic_cy, draw_vis, edge_l, edge_r, players, ox, oy, heading_raw, opts)
        draw_ui(cv_ui, now, sc, cx, y, hw, span, ppd, h_disp, mast_a, ic_sz, ic_cy, d_sz, c_sz, dist_y, draw_vis, edge_l, edge_r, flashes, ox, oy, heading_raw, opts)
    end

    local function step_body(now, mis, me, aim, players, opts)
        local cv_sh = opts and opts.cv_sh or nil
        local cv_ui = opts and opts.cv_ui or nil
        if cv_sh then ST.sh_cv = cv_sh end
        if cv_ui then ST.ui_cv = cv_ui end

        if not (cv_sh and cv_ui) or not (opts and opts.enabled ~= false) or not (mis and mis.in_mission) then
            clear_canvases(cv_sh, cv_ui)
            return
        end

        if ST.epoch ~= mis.epoch or (opts.world ~= nil and ST.world ~= nil and opts.world ~= ST.world) then
            reset()
            ST.epoch = mis.epoch
        end
        ST.live_world = (opts.scene_ok and opts.world) or nil

        local is_alive = (type(me) == 'table' and me.life ~= 'dead')
        if is_alive then
            ST.alive_since = ST.alive_since or now
        else
            ST.alive_since = nil
        end

        -- Read camera orientation & player origin
        if type(aim) ~= 'table' or type(aim.forward) ~= 'table' or type(aim.camera) ~= 'table' then
            clear_canvases(cv_sh, cv_ui)
            return
        end
        local fx, fy = aim.forward.x, aim.forward.y
        if finite(fx) and finite(fy) and (fx * fx + fy * fy) > 0.0025 then
            ST.heading = math.deg(math.atan2(fx, fy)) % 360
        end
        if not ST.heading then
            clear_canvases(cv_sh, cv_ui)
            return
        end

        local ox, oy, oz = aim.camera.x, aim.camera.y, aim.camera.z
        if type(me) == 'table' and type(me.position) == 'table' and finite(me.position.x) then
            ox, oy, oz = me.position.x, me.position.y, me.position.z
        end
        if not (finite(ox) and finite(oy)) then
            clear_canvases(cv_sh, cv_ui)
            return
        end
        ST.px, ST.py = ox, oy

        -- Build squad positions table (reused buffer) for gone & dwell completion checks
        local sq = ST.sq_buf
        local sq_n = 1
        if sq[1] then sq[1][1], sq[1][2] = ox, oy else sq[1] = { ox, oy } end
        if type(players) == 'table' then
            for i = 1, #players do
                local p = players[i]
                if type(p) == 'table' and not p.is_local and p.life ~= 'dead' and type(p.position) == 'table' and finite(p.position.x) then
                    sq_n = sq_n + 1
                    if sq[sq_n] then sq[sq_n][1], sq[sq_n][2] = p.position.x, p.position.y
                    else sq[sq_n] = { p.position.x, p.position.y } end
                end
            end
        end
        for i = sq_n + 1, #sq do sq[i] = nil end
        ST.sq_pos = sq

        -- Safe engine probing (strictly gated after landing settle & never while dead/dropping)
        local world = ST.live_world
        local world_ok = (opts.scene_ok == true and world ~= nil and live_world(world))
        local hold = (not is_alive) or (ST.alive_since == nil) or ((now - ST.alive_since) < 10.0) or ((opts.res_age or 99) < 1.0)
        if world_ok then
            ST.world = world
            if is_alive and (opts.res_age or 99) >= 0.25 then
                step_unit_scan(now, world)
            end
        end
        step_unit_states(now, hold, world_ok)
        step_unit_rules(now)
        if opts.scene_ok == true and (opts.res_age or 99) >= 0.25 then
            step_sessions_and_pins(now, me, players, opts)
        end

        local scr = opts.scr
        if type(scr) ~= 'table' or (scr.w or 0) <= 0 then
            clear_canvases(cv_sh, cv_ui)
            return
        end
        render(now, scr, opts.sc or 1, ox, oy, oz, ST.heading, players, opts, cv_sh, cv_ui)
    end

    local function step(now, mis, me, aim, players, opts)
        local ok, err = pcall(step_body, now, mis, me, aim, players, opts)
        if not ok then
            clear_canvases(opts and opts.cv_sh, opts and opts.cv_ui)
            if not ST.err_logged then
                ST.err_logged = true
                print('[minimal_hud] compass error: ' .. tostring(err))
            end
        end
    end

    return {
        step = step,
        clear = clear_canvases,
        reset = reset,
    }
end

return M
