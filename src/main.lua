-- HD2-Addon: mods/minimal_hud/main
local VERSION = 'minimal_hud v3.1.10'
local Presets = require('mods/minimal_hud/presets')
local Stages = require('mods/minimal_hud/reload_stages')
local RATE_OWNER = 'mods/minimal_hud/main'

local i18n        = require('mods/minimal_hud/i18n')
local ModStamina  = require('mods/minimal_hud/stamina')
local ModStrat    = require('mods/minimal_hud/stratagems')
local ModWeapon   = require('mods/minimal_hud/weapon_state')
local ModSupply3D = require('mods/minimal_hud/supply_3d')
local ModHolo = require('mods/minimal_hud/holo_anchor')

local ENT_FILTER_ALL      = { kinds = { 'sentry', 'emplacement', 'vehicle', 'enemy_turret' }, max = 64 }
local ENT_FILTER_FRIENDLY = { kinds = { 'sentry', 'emplacement', 'vehicle' }, max = 48 }
local ENT_FILTER_VEH      = { kinds = { 'vehicle' }, max = 16 }

local CFG = {
    lang = 1,          -- 1 = 中文, 2 = English
    enabled = true,
    scale = 1.0,
    hide_in_menu = true,
    fade_on = false, fade_idle = 25, fade_hold_sg = false,
    ads_dim_on = false, ads_dim = 45,
    hdr_mode = 1, hdr_cap = 88,
    hub_guard = true,

    -- Center curved arc
    arc_show = true,
    stage_arc = true,
    bg_heat = true,
    preset = 1,
    arc_radius = 52,
    arc_dy = 0,

    -- Right minimalist HUD cluster (offsets relative to screen center in 1080p ref units)
    hud_dx = 156,
    hud_dy = 104,
    hud_mode = 1, -- 1=3D全息投影(默认), 2=混合(右侧3D+中心弧2D), 3=原版2D平面HUD
    holo_ui_hz = 1,
    holo_3d = true,
    holo_arc_3d = true,
    holo_tilt = 18,
    holo_follow = 60,
    only_loadout_sg = true,
    show_resupply_sg = true,
    nade_auto_icon = true,
    bp_boost_hz = true,

    -- 3D pickups
    pickup_on = true,
    show_ammo = true,   range_ammo = 50,
    show_stim = true,   range_stim = 50,
    show_gren = true,   range_gren = 50,
    show_supply = true, range_supply = 90,
    pickup_max = 12,
    pickup_hz = 0,

    -- Mech & Vehicle HUD (v1.1 / v1.8)
    mech_on = true,
    mech_parts_on = true,
    veh_on = true,
    veh_fuel_on = true,
    veh_seats_on = true,
    veh_ammo_on = true,
    veh_dx = -322,
    veh_dy = 104,

    -- 3D Map-Pin Waypoint Tether (v1.8, independent toggle)
    tether_on = true,
    tether_style = 1,
    tether_color = 1,
    tether_xray = 1,
    tether_ads_fade = true,
    tether_alpha = 80,

    -- Tiered Enemy Target Health Bar (v1.8 / v2.0: Q-marks + armor zones)
    target_on = true,
    target_t1 = false,
    target_t2 = true,
    target_t3 = true,
    target_t4 = true,
    target_marks_on = true,
    target_zones_on = true,
    target_direct_only = true,
    target_dx = 0,
    target_dy = 0,

    -- 3D Field Entities HUD (v2.0: Sentries / Emplacements / Vehicles / Hostile Turrets via D.entities())
    field_on = true,
    field_sentry_on = true,
    field_veh_on = true,
    field_turret_on = true,
    field_range = 75,
    field_turret_range = 80,
    field_max = 10,

    -- 3D Ballistic Trajectory & Blast Radius Preview (v2.2)
    blast_on = true,
    blast_color = 1,          -- 1=Ice White, 2=Sky Blue, 3=Amber Gold, 4=Emerald, 5=Pink-Violet
    blast_glow = 3,
    blast_ring_style = 2,     -- 1=Filled, 2=Solid Ring, 3=Dashed Ring
    blast_arc_style = 1,      -- 1=Tracer Flow, 2=Solid Line
    blast_arc_alpha = 85,
    blast_arc_width = 100,
    blast_arc = true,
    blast_landing = true,
    blast_circle = true,
    blast_inner = true,
    blast_nades = true,
    blast_nade_blast = true,
    blast_primary = true,
    blast_secondary = true,
    blast_support_mode = 1,   -- 1=Explosives Only, 2=All Support, 3=Off
    blast_ball_arc = true,
    blast_strat = true,
    blast_hazards = true,
    blast_enemy_appearance = 1,
    blast_first_person = true,
    blast_net_stats = false,
    blast_length = 350,

    -- Top Navigation Compass & Objective Tracker (v2.4)
    cmp_on = true,
    cmp_main = true,
    cmp_side = true,
    cmp_ext = 1,          -- 1=After Main / Pinned, 2=Always, 3=Hidden
    cmp_bases = true,
    cmp_pins = true,
    cmp_mate_pins = true,
    cmp_mates = false,
    cmp_dir_lang = 1,     -- 1=EN (N/NE), 2=ZH (北/东北)
    cmp_dy = 0,
    cmp_w = 100,
    cmp_deg = 120,
    cmp_isz = 100,
    cmp_alpha = 92,
    cmp_back = 24,
    cmp_ads_fade = true,
    cmp_north = 1,        -- 1=0°, 2=90°, 3=180°, 4=270°
    cmp_host_gs = true,

    -- Sniper Third-Person / Hipfire In-Game Reticle (v2.5)
    ret_on = true,
    ret_marksman = false,
    ret_show_mode = 2,    -- 1=3rd Person Always (Hipfire+Aim), 2=Right-Click Aim Only (Default), 3=Hipfire Only
    ret_pos_mode = 1,
    ret_style = 1,
    ret_color = 1,        -- 1=Sync Game Setting, 2=HD2 Cream, 3=Ice White, 4=Green, 5=Turquoise, 6=Yellow, 7=Red
    ret_outline = 1,      -- 1=Sync Game Setting, 2=Force On, 3=Force Off
    ret_scale = 100,
    ret_alpha = 92,
    ret_hide_scope = true,
}

local LAYER = {
    arc_sh    = 22,
    ret_sh    = 25,
    bars_sh   = 26,
    veh_sh    = 28,
    cmp_sh    = 62,
    ret_ui    = 63,
    hud_icons = 64,
    cmp_ui    = 68,
    hud_nums  = 70,
    bp_time   = 78,
    veh_ui    = 80,
    sg_icons  = 82,
    target    = 90,
    field_3d  = 93,
    supply    = 94,
    sg_time   = 96,
}
local CANVAS_NAMES = { 'arc_sh', 'target', 'ret_sh', 'bars_sh', 'veh_sh', 'cmp_sh', 'ret_ui', 'hud_icons', 'cmp_ui', 'hud_nums', 'bp_time', 'veh_ui', 'sg_icons', 'sg_time', 'supply', 'field_3d' }

local ST = {
    holo_merged = false,
    txt_style = {}, img_style = {}, img_paths = {},
    sg_paths = {},
    sg_styles = { {}, {}, {}, {} },
    guard = require('mods/minimal_hud/hub_guard').new(),
    fade = require('mods/minimal_hud/hud_fade').new(),
    hdr = require('mods/minimal_hud/hdr_ink').new(),
    hdr_sig = '0',
    cmp_players = nil, cmp_players_at = -99, cmp_players_good = -99,
    gui = nil,
    canvases = {},
    dedup = {},
    opt_done = false,
    opt_deadline = 0,
    epoch = nil,
    in_mission = false,
    render_t = 0,
    frame_seq = 0,
    -- Scene & mission settle gate
    sc_world = nil, sc_at = -1e9, sc_ok = false, sc_live = false, mission_at = -1e9,
    -- Window focus / ESC menu gate
    win_at = -99, win_focused = true, win_was_focused = true, win_menu = false, win_hidden = false, win_resume_at = -99,
    -- Health smoothing / ghost trail
    hp_disp = -1, hp_raw = 1, hp_ghost = 1, hp_ghost_hold = 0,
    -- Subsystems
    stam = ModStamina.new(),
    strat = ModStrat.new(),
    wpn = ModWeapon.new(),
    sup = nil,
    holo = nil, holo_opts = {},
    sup_opts = {},
    veh = nil,
    veh_opts = {},
    nade = nil,
    nade_mod = nil,
    tether = nil,
    tether_opts = {},
    tgt = nil,
    tgt_opts = {},
    field = nil,
    field_opts = {},
    blast = nil,
    blast_error_logged = false,
    blast_opts = {},
    cmp = nil,
    cmp_opts = {},
    ret = nil,
    ret_opts = {},
    bp_rate_cur = nil,
    ent_cache = nil, ent_cache_at = -99, ent_cache_filt = nil,
    bp_dep = { active = false, entity = nil, count = nil, max = nil, fill = nil, pack_kind = nil, pack_tid = nil },
    cons = { valid = false, stims = 0, grens = 0, nade_slug = 'nadev_g_frag' },
    bp_mob = {
        active = false, kind = nil,
        dep_cnt = 0, dep_max = 0, low = false, crit = false,
        heat = 0, heat_max = 100, warn_at = nil, heat_per_warp = 33,
        safe_h = 15, lethal_h = 45,
        cooling = 6, cool_time = 0, safe_time = 0, low = false,
        fill = 1, cd_left = 0, cd_max = 0, ready = true,
        in_use = false, thrust = false,
        hover_prev_fuel = nil, hover_prev_t = 0, hover_rate = 1.0,
        dog_entity = nil, dog_kind = nil, dog_rounds = 0, dog_cap = 0,
        dog_refills = nil, dog_refills_max = nil, dog_docked = false, dog_action = nil,
        dog_heat_frac = 0, dog_heat_locked = false,
        sh_broken = false, sh_recharging = false, sh_up = false, sh_delay = 0, sh_delay_max = 0,
    },
    last_now = 0, cur_wpn_tid = nil,
    -- Runtime pooled colors & buffers (0 GC hot path)
    col_pool = {}, col_n = 0,
    str_buf = {},
}

-- Minimalist muted tactical palette matching reference aesthetic
local COL = {
    INVIS        = { 0, 0, 0, 0 },
    SHADOW       = { 10, 12, 16, 120 },
    WHITE        = { 234, 238, 242 },
    MUTED        = { 192, 200, 208 },
    TRACK        = { 150, 158, 166 },
    WARN         = { 242, 178, 72 },
    DANGER       = { 236, 78, 72 },
    DANGER_DARK  = { 165, 42, 38 },
    RELOAD       = { 226, 238, 248 },
    RELOAD_TAC   = { 214, 236, 248 },
    RELOAD_EMPTY = { 242, 184, 78 },
    SAFE_MINT    = { 206, 236, 228 },
    THRUST       = { 196, 232, 248 },
    HEAT_PRI     = { 126, 218, 252 }, -- Slot 1 Primary laser cooling (Glacier Cyan)
    HEAT_SEC     = { 122, 236, 174 }, -- Slot 2 Secondary laser cooling (Tactical Emerald)
    HEAT_SUP     = { 196, 146, 252 }, -- Slot 3 Support laser cooling (Tactical Violet)
    FLASH        = { 250, 252, 255 },
    CHAMBER      = { 240, 172, 82 },
}

local function finite(v)
    return type(v) == 'number' and v == v and math.abs(v) < 1e9
end

local function clamp(v, lo, hi)
    if not finite(v) then return lo end
    if v < lo then return lo elseif v > hi then return hi end
    return v
end

local function safe_call(fn, ...)
    if type(fn) ~= 'function' then return nil end
    local ok, r = pcall(fn, ...)
    if ok then return r end
    return nil
end

local opacity = 1

local function pooled(r, g, b, a)
    local n = ST.col_n + 1
    ST.col_n = n
    local c = ST.col_pool[n]
    if not c then
        c = { r, g, b, a }
        ST.col_pool[n] = c
    else
        c[1], c[2], c[3], c[4] = r, g, b, a
    end
    return c
end

local function p_col(r, g, b, a)
    return pooled(r, g, b, opacity == 1 and a or math.floor(a * opacity + 0.5))
end

local function rgba(rgb, a)
    return p_col(rgb[1], rgb[2], rgb[3], a)
end

local function draw_pass(alpha, draw, ...)
    opacity = alpha
    pcall(draw, ...)
    opacity = 1
end

-- ---------------------------------------------------------------- Canvas Lifecycle
local function get_gui()
    local m = rawget(_G, 'MDL3')
    if type(m) == 'table' and type(m.gui) == 'table' then return m.gui end
    local host = rawget(_G, 'MDL')
    if type(host) == 'table' and type(host.gui) == 'table' then return host.gui end
    local g = rawget(_G, 'Gui')
    if type(g) == 'table' then return g end
    return nil
end

local function cv_fin(v)
    return type(v) == 'number' and v == v and v < 12000 and v > -12000
end

local function hdr_c(c)
    if not ST.hdr.out.active or type(c) ~= 'table' then return c end
    local r, g, b = ST.hdr.apply(c[1], c[2], c[3])
    if r == c[1] and g == c[2] and b == c[3] then return c end
    return pooled(r, g, b, c[4])
end

local function guard_cv(cv)
    if type(cv) ~= 'table' then return end
    local o_rect, o_tri, o_circle, o_text, o_image = cv.rect, cv.triangle, cv.circle, cv.text, cv.image
    if type(o_rect) == 'function' then
        cv.rect = function(self, x, y, w, h, c)
            if not (cv_fin(x) and cv_fin(y) and cv_fin(w) and cv_fin(h)) or w < 0 or h < 0 then return end
            return o_rect(self, x, y, w, h, hdr_c(c))
        end
    end
    if type(o_tri) == 'function' then
        cv.triangle = function(self, x1, y1, x2, y2, x3, y3, c)
            if not (cv_fin(x1) and cv_fin(y1) and cv_fin(x2) and cv_fin(y2) and cv_fin(x3) and cv_fin(y3)) then return end
            return o_tri(self, x1, y1, x2, y2, x3, y3, hdr_c(c))
        end
    end
    if type(o_circle) == 'function' then
        cv.circle = function(self, x, y, r, c, o)
            if not (cv_fin(x) and cv_fin(y) and cv_fin(r)) or r < 0 or r > 4000 then return end
            return o_circle(self, x, y, r, hdr_c(c), o)
        end
    end
    if type(o_text) == 'function' then
        cv.text = function(self, str, x, y, o)
            if type(str) ~= 'string' or #str > 600 or not (cv_fin(x) and cv_fin(y)) then return end
            if type(o) == 'table' and o.size ~= nil and not (cv_fin(o.size) and o.size >= 1 and o.size <= 400) then return end
            if ST.hdr.out.active and type(o) == 'table' and type(o.color) == 'table' then
                local oc = o.color
                o.color = hdr_c(oc)
                local res = o_text(self, str, x, y, o)
                o.color = oc
                return res
            end
            return o_text(self, str, x, y, o)
        end
    end
    if type(o_image) == 'function' then
        cv.image = function(self, nm, x, y, w, h, o)
            if type(nm) ~= 'string' or not (cv_fin(x) and cv_fin(y) and cv_fin(w) and cv_fin(h)) or w <= 0 or h <= 0 then return end
            if ST.hdr.out.active and type(o) == 'table' and type(o.color) == 'table' then
                local oc = o.color
                o.color = hdr_c(oc)
                local res = o_image(self, nm, x, y, w, h, o)
                o.color = oc
                return res
            end
            return o_image(self, nm, x, y, w, h, o)
        end
    end
end

local function make_canvases()
    if ST.gui then return true end
    local g = get_gui()
    if not g or (g.api or 0) < 1 or type(g.canvas) ~= 'function' then return false end
    ST.gui = g
    for i = 1, #CANVAS_NAMES do
        local name = CANVAS_NAMES[i]
        local ok, cv = pcall(g.canvas, { layer = LAYER[name] })
        if ok and cv then
            guard_cv(cv)
            ST.canvases[name] = cv
        else
            print('[minimal_hud] canvas failed: ' .. name)
        end
    end
    return true
end

local function clear_all()
    ST.holo_merged, ST.dedup.holo_ui = false, nil
    for i = 1, #CANVAS_NAMES do
        local name = CANVAS_NAMES[i]
        local cv = ST.canvases[name]
        if cv then pcall(cv.clear, cv) end
        ST.dedup[name] = nil
    end
    if ST.sup then pcall(ST.sup.clear, ST.canvases.supply) end
    if ST.field then pcall(ST.field.clear, ST.canvases.field_3d) end
    if ST.veh then pcall(ST.veh.clear, ST.canvases.veh_sh, ST.canvases.veh_ui) end
    if ST.tgt then pcall(ST.tgt.clear, ST.canvases.target) end
    if ST.tether then pcall(ST.tether.clear) end
    if ST.blast then pcall(ST.blast.clear) end
    if ST.cmp then pcall(ST.cmp.clear, ST.canvases.cmp_sh, ST.canvases.cmp_ui) end
    if ST.ret then pcall(ST.ret.clear, ST.canvases.ret_sh, ST.canvases.ret_ui) end
end

local function set_all_hidden(want_hide)
    if want_hide then
        if not ST.win_hidden then
            ST.win_hidden = true
            for i = 1, #CANVAS_NAMES do
                local cv = ST.canvases[CANVAS_NAMES[i]]
                if cv then pcall(cv.show, cv, false) end
            end
            if ST.tether then pcall(ST.tether.clear) end
            if ST.blast then pcall(ST.blast.clear) end
        end
    elseif ST.win_hidden then
        ST.win_hidden = false
        ST.dedup.holo_ui = nil
        for i = 1, #CANVAS_NAMES do
            local name = CANVAS_NAMES[i]
            local cv = ST.canvases[name]
            if cv then pcall(cv.show, cv, true) end
            ST.dedup[name] = nil
        end
    end
end

-- ---------------------------------------------------------------- Scene & Window Gates
local function world_live(w)
    if w == nil then return false end
    local SR = rawget(_G, 'stingray')
    local A = type(SR) == 'table' and SR.Application or nil
    if not (A and type(A.worlds) == 'function') then return true end
    local ws = safe_call(A.worlds)
    if type(ws) ~= 'table' then return false end
    for _, v in pairs(ws) do if v == w then return true end end
    return false
end

local function main_world()
    local SR = rawget(_G, 'stingray')
    local A = type(SR) == 'table' and SR.Application or nil
    if A and type(A.main_world) == 'function' then
        return safe_call(A.main_world)
    end
    return nil
end

local function scene_gate(now)
    local w = main_world()
    if w == nil then
        ST.sc_world = nil
        ST.sc_ok = false
        ST.sc_live = false
        return false
    end
    local live = world_live(w)
    ST.sc_live = live
    if w ~= ST.sc_world then
        local first = (ST.sc_world == nil)
        ST.sc_world = w
        ST.sc_at = first and -1e9 or now
        ST.sc_ok = first and live
        return ST.sc_ok
    end
    ST.sc_ok = live and ((now - ST.sc_at) >= 4.0)
    return ST.sc_ok
end

local function window_state(now, raw_dt)
    local big_gap = finite(raw_dt) and raw_dt > 0.22
    if big_gap or now < ST.win_at or (now - ST.win_at) >= 0.08 then
        ST.win_at = now
        local focused, cursor = true, false
        local m3 = rawget(_G, 'MDL3')
        local mdl_open = (type(m3) == 'table' and type(m3.panel) == 'table' and m3.panel.visible == true)
        local host = rawget(_G, 'MDL')
        if type(host)=='table' and type(host.panel)=='table' and host.panel.visible==true then mdl_open=true end
        local SR = rawget(_G, 'stingray')
        local Win = type(SR) == 'table' and SR.Window or nil
        if Win and type(Win.get_main_window) == 'function' then
            local w = safe_call(Win.get_main_window)
            if w ~= nil then
                local f = safe_call(Win.has_focus, w)
                if type(f) == 'boolean' then focused = f end
                local c = safe_call(Win.show_cursor, w)
                if type(c) == 'boolean' then cursor = c end
            end
        end
        if (not ST.win_was_focused and focused) or (big_gap and focused) then
            ST.win_resume_at = now
        end
        ST.win_was_focused = focused
        ST.win_focused = focused
        ST.win_menu = mdl_open or cursor
    end
end

-- ---------------------------------------------------------------- Mod Options Registration
local function options_api()
    local mom = rawget(_G, 'ModOptionsMenu')
    if type(mom) == 'table' and tonumber(mom.api) == 1
       and type(mom.register_option) == 'function' and type(mom.on_change) == 'function' then
        return mom
    end
    for _, host_name in ipairs({ 'MDL3', 'MDL' }) do
        local host = rawget(_G, host_name)
        if type(host) == 'table' then
            for _, key in ipairs({ 'mod_options_menu', 'mod_options' }) do
                local cand = host[key]
                if type(cand) == 'table' and tonumber(cand.api) == 1
                   and type(cand.register_option) == 'function' and type(cand.on_change) == 'function' then
                    return cand
                end
            end
        end
    end
    return nil
end

local function register_compass_options(reg, toggle, slider, P_CMP, T)
    toggle('cmp_on', P_CMP, '启用顶部导航方位栏', 'Enable Top Navigation Compass', true,
        '总开关：在屏幕顶部显示极简导航刻度条、主线/支线任务方位图标、距离与超框方向指示。',
        'Master toggle: minimalist top navigation compass bar with primary/secondary objective icons, distances, and off-strip direction arrows.',
        function(v) CFG.cmp_on = v end)

    toggle('cmp_main', P_CMP, '显示主线任务方位与距离 (金色)', 'Show Primary Objectives (Amber)', true,
        '在方位栏上方以金色图标与距离标注当前未完成的主线任务目标（未解锁步骤自动灰暗显示）。',
        'Display active primary objectives above the strip with amber icons and distances (locked prerequisites dim grey).',
        function(v) CFG.cmp_main = v end)

    toggle('cmp_side', P_CMP, '显示支线任务方位与距离 (青色)', 'Show Secondary Objectives (Turquoise)', true,
        '在方位栏上方以青色图标与距离标注支线任务（雷达、炮台、追猎虫巢、干扰塔、孢子、非法广播等）。',
        'Display secondary tactical objectives above the strip in turquoise (LiDAR, SEAF Artillery, Stalkers, Jammers, etc.).',
        function(v) CFG.cmp_side = v end)

    reg('cmp_ext', {
        type = 'choice', mod = P_CMP.title, mod_id = P_CMP.id,
        label = T('撤离点显示时机', 'Extraction Display Mode'),
        choices = {
            T('主线完成或地图标点后显示 (默认)', 'After Main Objectives / Pinned (Default)'),
            T('始终显示撤离点 (薄荷绿)', 'Always Visible (Mint)'),
            T('隐藏撤离点', 'Hidden'),
        },
        default = 1,
        description = T('默认在主线清空后显示撤离点，或对撤离点打地图标点也可随时高亮查看。', 'Shows Extraction automatically once primary objectives finish (or anytime you map-pin Extraction).'),
    }, function(v) CFG.cmp_ext = clamp(math.floor(tonumber(v) or 1), 1, 3) end)

    toggle('cmp_bases', P_CMP, '显示敌方据点 (虫巢/工厂/飞船 红标)', 'Show Enemy Outposts (Red)', true,
        '在方位栏中合并显示尚未清空的敌方虫巢、机器人工厂及光能者飞船营地方位与距离。',
        'Show clustered active enemy bug nests, automaton fabricators, and illuminate warp-ship encampments.',
        function(v) CFG.cmp_bases = v end)

    toggle('cmp_pins', P_CMP, '联动本机地图标点 (目标框选高亮)', 'My Map Pin', true,
        '显示自己的地图标点，并高亮附近的任务目标。',
        'Display your own map pin and highlight nearby objectives.',
        function(v) CFG.cmp_pins = v end)

    toggle('cmp_team_pins', P_CMP, '显示队友地图标点 (仅房主)', 'Squad Map Pins (Host Only)', true,
        '仅确认本机是房主后读取队友标点。客机仍可单独开启队友方向三角。',
        'Read squad map pins only when hosting. Direction pips are independent and also work as a guest.',
        function(v) CFG.cmp_mate_pins = v end)

    toggle('cmp_mates', P_CMP, '在刻度条下显示队友方向三角', 'Show Squad Mate Pips', false,
        '在导航刻度条下方显示 P1–P4 队友对应的分色小三角指示。',
        'Display compact squad-colored teammate direction pips below the compass rail.',
        function(v) CFG.cmp_mates = v end)

    reg('cmp_dlang', {
        type = 'choice', mod = P_CMP.title, mod_id = P_CMP.id,
        label = T('方位文字样式', 'Cardinal Label Style'),
        choices = { T('英文缩写 (N / NE / E)', 'English (N / NE / E)'), T('中文汉字 (北 / 东北 / 东)', 'Chinese (北 / 东北 / 东)') },
        default = 1,
        description = T('切换导航条上方向刻度的文字语言及完成提示语。', 'Switch cardinal/direction labels and DONE flash language.'),
    }, function(v) CFG.cmp_dir_lang = (tonumber(v) == 2) and 2 or 1 end)

    slider('cmp_dy', P_CMP, '顶部垂直偏移 (px)', 'Top Vertical Offset (px)', -24, 180, 2, 0,
        '微调导航条在屏幕顶部的上下位置（默认契合原版指南针槽位）。', 'Adjust vertical position near the top of the screen.',
        function(n) CFG.cmp_dy = n end)

    slider('cmp_w', P_CMP, '方位栏宽度 (%)', 'Compass Width (%)', 70, 170, 5, 100,
        '调整顶部导航方位条的水平跨度宽度。', 'Adjust horizontal strip width percentage.',
        function(n) CFG.cmp_w = n end)

    slider('cmp_deg', P_CMP, '视野角度跨度 (°)', 'Angular Span (deg)', 60, 180, 10, 120,
        '同时在导航条上展开的角度范围（默认 120°，即 ±60°）。', 'Total angular span displayed on the strip (default 120 deg = +-60 deg).',
        function(n) CFG.cmp_deg = n end)

    slider('cmp_isz', P_CMP, '任务图标缩放 (%)', 'Objective Icon Scale (%)', 70, 150, 5, 100,
        '调整导航条上任务图标与距离数字的大小。', 'Adjust objective icon and distance label size.',
        function(n) CFG.cmp_isz = n end)

    slider('cmp_alpha', P_CMP, '导航栏不透明度 (%)', 'Compass Opacity (%)', 30, 100, 5, 92,
        '调整导航方位栏整体亮度与不透明度。', 'Overall compass opacity percentage.',
        function(n) CFG.cmp_alpha = n end)

    slider('cmp_back', P_CMP, '暗色背板透明度 (%)', 'Backdrop Shade (%)', 0, 80, 5, 24,
        '为顶部导航栏添加柔和暗色衬底以提升雪地/沙漠或强火光下的辨识度（0% 为完全透明）。',
        'Subtle dark backing strip behind compass icons and ticks for readability over bright sky/snow (0% = none).',
        function(n) CFG.cmp_back = n end)

    toggle('cmp_ads', P_CMP, '举镜瞄准时略微淡化', 'Fade Slightly While Aiming (ADS)', true,
        '举枪精确瞄准时降低导航栏不透明度以减少上半视野干扰。', 'Subtly dim the top compass bar while aiming down sights.',
        function(v) CFG.cmp_ads_fade = v end)

    reg('cmp_north', {
        type = 'choice', mod = P_CMP.title, mod_id = P_CMP.id,
        label = T('正北方向校准', 'North Orientation Calibration'),
        choices = { T('标准 (+Y 为北)', 'Standard (+Y = North)'), '+90°', '+180°', '+270°' },
        default = 1,
        description = T('若需与特定地图方位习惯一致，可按 90° 旋转 N/E/S/W 标签朝向。', 'Rotate cardinal N/E/S/W ticks in 90-degree increments if desired.'),
    }, function(v) CFG.cmp_north = clamp(math.floor(tonumber(v) or 1), 1, 4) end)

    toggle('cmp_gs', P_CMP, '房主/单人模式任务状态直读增强', 'Host/Solo GameSession State Sync', true,
        '确认本机是房主后直读任务状态；客机或房主身份未知时仅通过本地场景探测任务。',
        'Read objective states when confirmed as host. Guests and unknown roles use local scene detection.',
        function(v) CFG.cmp_host_gs = v end)
end

local function register_reticle_options(reg, toggle, slider, P_RET, T)
    toggle('ret_on', P_RET, '启用狙击步枪腰射与肩射准心', 'Enable Sniper Hipfire and Shoulder-Aim Reticle', true,
        '默认仅为没有第三人称准心的 APW-1、AMW-20 和 R-40 显示原生风格双翼、圆点和枪口摆动圆环。',
        'By default, only the APW-1, AMW-20 and R-40 get native-style wings, a center dot and a moving barrel-sway circle.',
        function(v) CFG.ret_on = v end)

    toggle('ret_dmr', P_RET, '扩展至精确射手步枪和 PLAS-39', 'Include Marksman Rifles and PLAS-39', false,
        '手动开启后也为 R-72、R-63CS、R-63、R-2、R-2124、R-6、R-4、R/40-K 和 PLAS-39 显示准心。所有预设均默认关闭。',
        'Also show the reticle for R-72, R-63CS, R-63, R-2, R-2124, R-6, R-4, R/40-K and PLAS-39. Off in every preset.',
        function(v) CFG.ret_marksman = v end)

    reg('ret_timing', {
        type = 'choice', mod = P_RET.title, mod_id = P_RET.id,
        label = T('准心显示时机', 'Reticle Display Timing'),
        choices = {
            T('仅第三人称右键瞄准时 (默认)', '3rd Person Right-Click Aim Only (Default)'),
            T('第三人称全时段 (腰射 + 肩射)', '3rd Person Always (Hipfire + Shoulder Aim)'),
            T('仅未开瞄腰射时', 'Un-Aimed Hipfire Only'),
        },
        default = 1,
        description = T('控制准心在第三人称未举枪腰射与肩射举枪时的显示时机。', 'Control whether the reticle shows during hipfire, 3rd-person aim, or both.'),
    }, function(v)
        local choice = tonumber(v)
        CFG.ret_show_mode = choice == 2 and 1 or choice == 3 and 3 or 2
    end)

    reg('ret_pos', {
        type = 'choice', mod = P_RET.title, mod_id = P_RET.id,
        label = T('腰射与肩射准心跟随模式', 'Hipfire and Shoulder-Aim Sway Mode'),
        choices = {
            T('原生双准心 (固定双翼和圆点 + 摆动圆环, 默认)', 'Fixed Wings and Dot + Sway Circle (Default)'),
            T('仅屏幕中心固定', 'Fixed Screen Center Only'),
            T('整体跟随枪口摆动', 'Entire Reticle Follows Barrel Sway'),
        },
        default = 1,
        description = T('腰射和肩射时均跟踪枪口指向。缺少实时数据时，根据镜头转动模拟枪口惯性。', 'Tracks barrel sway during hipfire and shoulder aim. Camera movement simulates barrel lag when live data is unavailable.'),
    }, function(v) CFG.ret_pos_mode = clamp(math.floor(tonumber(v) or 1), 1, 3) end)

    reg('ret_sty', {
        type = 'choice', mod = P_RET.title, mod_id = P_RET.id,
        label = T('准心外观样式', 'Reticle Visual Style'),
        choices = {
            T('游戏原生双翼 + 圆点 + 摆动圆环 (默认)', 'Native HD2 Wings + Dot + Sway Circle (Default)'),
            T('经典精准十字准星', 'Classic Precision Cross'),
            T('极简中心圆点 + 细圆环', 'Minimal Center Dot + Thin Circle'),
            T('极简单点', 'Center Dot Only'),
        },
        default = 1,
        description = T('切换准心的几何样式（支持腰射/肩射动态缩扩反馈）。', 'Select the reticle silhouette (dynamically tightens when shoulder-aiming).'),
    }, function(v) CFG.ret_style = clamp(math.floor(tonumber(v) or 1), 1, 4) end)

    reg('ret_col', {
        type = 'choice', mod = P_RET.title, mod_id = P_RET.id,
        label = T('准心配色', 'Reticle Color'),
        choices = {
            T('自动同步游戏内准心颜色设置 (默认)', 'Sync In-Game Reticle Color Setting (Default)'),
            T('游戏原生米白', 'HD2 Vanilla Cream'),
            T('极简冷白', 'Minimal HUD Ice White'),
            T('战术荧光绿', 'Tactical Green'),
            T('冰青色', 'Ice Turquoise'),
            T('琥珀亮黄', 'Amber Yellow'),
            T('高对比红', 'Alert Red'),
        },
        default = 1,
        description = T('默认读取游戏存档 user_settings.config 的 reticle_color，也可手动指定高对比配色。', 'Reads your in-game reticle_color setting automatically or lets you pick an explicit high-contrast preset.'),
    }, function(v) CFG.ret_color = clamp(math.floor(tonumber(v) or 1), 1, 7) end)

    reg('ret_out', {
        type = 'choice', mod = P_RET.title, mod_id = P_RET.id,
        label = T('准心暗色描边', 'Reticle Dark Outline'),
        choices = {
            T('自动同步游戏内描边设置 (默认)', 'Sync In-Game Outline Setting (Default)'),
            T('强制开启黑边 (雪地/火光推荐)', 'Force Outline On (Snow / Explosion Readable)'),
            T('关闭描边', 'Force Outline Off'),
        },
        default = 1,
        description = T('读取游戏 reticle_outline 设置或强制开启 360° 柔和黑边，避免强白雪地背景下丢失准心。', 'Syncs with reticle_outline or forces a crisp 360-degree dark halo over bright snow and muzzle flashes.'),
    }, function(v) CFG.ret_outline = clamp(math.floor(tonumber(v) or 1), 1, 3) end)

    slider('ret_sz', P_RET, '准心尺寸缩放 (%)', 'Reticle Scale (%)', 70, 160, 5, 100,
        '独立微调狙击准心的视觉大小。', 'Adjust sniper reticle visual scale percentage.',
        function(n) CFG.ret_scale = n end)

    slider('ret_al', P_RET, '准心不透明度 (%)', 'Reticle Opacity (%)', 30, 100, 5, 92,
        '调整狙击准心的透明亮度（换弹时自动略微柔暗）。', 'Adjust sniper reticle opacity percentage (subtly dims during reload).',
        function(n) CFG.ret_alpha = n end)

    toggle('ret_scope', P_RET, '第一人称开镜 / 机瞄时自动隐藏', 'Auto-Hide in First-Person / Magnified Scope', true,
        '通过视角 FOV 缩放与第一人称机位双重检测，切入瞄准镜视野时立即隐藏第三人称准心避免遮挡。',
        'Dual-checks camera FOV magnification and head proximity so the 3rd-person reticle hides cleanly inside scopes and iron sights.',
        function(v) CFG.ret_hide_scope = v end)
end

local function register_blast_options(reg, toggle, slider, P_BLST, T)
    toggle('bl_on', P_BLST, '启用弹道计算器与爆炸范围预览', 'Enable Ballistic Arc & Blast Radius', true,
        '弹道与范围预览。客机自动限制为本机对象列表；部分队友战备与借用装备的预览可能缺失。',
        'Trajectory and area previews. Guests scan only their own object lists. Some squad and borrowed equipment previews may be unavailable.',
        function(v) CFG.blast_on = v end)

    reg('bl_col', {
        type = 'choice', mod = P_BLST.title, mod_id = P_BLST.id,
        label = T('弹道与光环配色', 'Trajectory & Ring Theme'),
        choices = {
            T('极简冷白 (默认)', 'Minimal Ice White'),
            T('战术天蓝', 'Tactical Sky Blue'),
            T('战术琥珀', 'Tactical Amber Gold'),
            T('夜视翠绿', 'Night-Ops Emerald'),
            T('幻影粉紫', 'Pixel Pink-Violet'),
        },
        default = 1,
        description = T('切换抛物线轨迹、落点圆环及地面爆炸预警圈的颜色风格（危险警示仍自动高亮红色）。', 'Select palette for trajectory lines, landing ring, and blast decals (self-hazard turns red automatically).'),
    }, function(v) CFG.blast_color = clamp(math.floor(tonumber(v) or 1), 1, 5) end)

    reg('bl_rstyle', {
        type = 'choice', mod = P_BLST.title, mod_id = P_BLST.id,
        label = T('地面爆炸圈样式', 'Blast Circle Style'),
        choices = {
            T('纯实线描边', 'Outline Ring'),
            T('极简虚线光环 (推荐)', 'Dashed Ring'),
            T('战术半透填色', 'Tinted Fill'),
        },
        default = 2,
        description = T('选择地面爆炸范围贴花的呈现风格。', 'Select visual style for ground blast radius decals.'),
    }, function(v)
        local n = clamp(math.floor(tonumber(v) or 2), 1, 3)
        -- blast_battle/assets style mapping: 1=Filled(s1), 2=Dashed(s3), 3=Outline(s4)
        CFG.blast_ring_style = (n == 3) and 1 or ((n == 2) and 3 or 2)
    end)

    reg('bl_glow', {
        type = 'choice', mod = P_BLST.title, mod_id = P_BLST.id,
        label = T('夜战/迷雾贴花自发光', 'Decal Glow Intensity'),
        choices = {
            T('标准无发光', 'Standard (No Glow)'),
            T('微弱发光', 'Faint Glow'),
            T('柔和发光 (推荐)', 'Soft Glow'),
            T('中等发光', 'Medium Glow'),
            T('强效发光', 'Strong Glow'),
        },
        default = 3,
        description = T('提升孢子迷雾与夜间作战时地面爆炸圈的辨识度（内含安全自检防崩）。', 'Improves ground decal visibility in fog and at night (crash-guarded).'),
    }, function(v) CFG.blast_glow = clamp(math.floor(tonumber(v) or 3), 1, 5) end)

    reg('bl_astyle', {
        type = 'choice', mod = P_BLST.title, mod_id = P_BLST.id,
        label = T('抛物线轨迹样式', 'Trajectory Arc Style'),
        choices = { T('流光脉冲轨迹 (推荐)', 'Animated Flow Arc'), T('纯洁极简实线', 'Solid Clean Line') },
        default = 1,
        description = T('选择 3D 弹道抛物线的线条样式。', 'Select 3D ballistic trajectory line style.'),
    }, function(v) CFG.blast_arc_style = (tonumber(v) == 2) and 2 or 1 end)

    slider('bl_aalpha', P_BLST, '抛物线不透明度 (%)', 'Trajectory Opacity (%)', 15, 100, 5, 85,
        '调整 3D 弹道线整体透明程度。', 'Adjust 3D ballistic trajectory opacity.',
        function(n) CFG.blast_arc_alpha = n end)

    slider('bl_awidth', P_BLST, '抛物线线条视觉权重 (%)', 'Trajectory Visual Weight (%)', 50, 200, 10, 100,
        '调整弹道与标记线条密度宽度。', 'Adjust trajectory line visual thickness.',
        function(n) CFG.blast_arc_width = n end)

    toggle('bl_arc', P_BLST, '显示 3D 飞行弹道线', 'Show Trajectory Arc', true,
        '瞄准爆炸类枪械与榴弹发射器时绘制实时飞行抛物线。', 'Draw ballistic arc while aiming explosive weapons.',
        function(v) CFG.blast_arc = v end)

    toggle('bl_land', P_BLST, '显示落点预判环', 'Show Landing Oval Marker', true,
        '在弹道预测落点处绘制朝向地形贴合的准星圆环与中心点。', 'Show landing marker ring at predicted impact point.',
        function(v) CFG.blast_landing = v end)

    toggle('bl_circ', P_BLST, '显示手持武器爆炸半径圈', 'Show Weapon Blast Radius Circle', true,
        '瞄准发射器、等离子、弩箭或榴弹武器时在预判落点投射实时爆炸范围贴花。', 'Project ground blast radius decal at weapon impact point.',
        function(v) CFG.blast_circle = v end)

    toggle('bl_inner', P_BLST, '显示中心致死内圈', 'Show Inner Lethal Ring', true,
        '区分外圈冲击/弹片范围与核心致死杀伤半径。', 'Display inner core lethal blast ring inside outer radius.',
        function(v) CFG.blast_inner = v end)

    toggle('bl_nade', P_BLST, '手雷 / C4 投掷弹道预览', 'Grenades & C4 Throw Arc', true,
        '握持或拉栓手雷、地雷、飞刀与 C4 时显示精准投掷抛物线。', 'Show throw arc for grenades, mines, knives, and C4.',
        function(v) CFG.blast_nades = v end)

    toggle('bl_nblast', P_BLST, '手雷 / C4 地面爆炸半径', 'Grenades & C4 Blast Circles', true,
        '预测手雷落点及已黏附地面/墙体的 C4 引爆范围。', 'Show blast circles at grenade landing & armed C4 charges.',
        function(v) CFG.blast_nade_blast = v end)

    toggle('bl_pri', P_BLST, '主武器爆炸弹道（爆裂弩/焦土/惩罚者等）', 'Primary Weapons (Crossbow / Eruptor / Plasma)', true,
        '包含 R-36 爆裂铳、CB-9 爆破弩、SG-8P 惩罚者等离子及 AR/GL-21 下挂榴弹。', 'Enable trajectory & blast preview for explosive primaries.',
        function(v) CFG.blast_primary = v end)

    toggle('bl_sec', P_BLST, '副武器爆炸弹道（通牒/榴弹手枪/破墙枪）', 'Secondary Weapons (Ultimatum / GP-31 / Breacher)', true,
        '包含 GP-20 通牒、GP-31 榴弹手枪、P-34 破墙枪。', 'Enable trajectory & blast preview for explosive secondaries.',
        function(v) CFG.blast_secondary = v end)

    reg('bl_sup', {
        type = 'choice', mod = P_BLST.title, mod_id = P_BLST.id,
        label = T('支援武器预测模式', 'Support Weapons Mode'),
        choices = {
            T('仅爆炸/炮弹类支援武器 (推荐)', 'Explosives & Launchers Only'),
            T('全部支援武器含单兵火箭筒', 'All Supported Launchers & Guns'),
            T('关闭支援武器弹道', 'Disabled'),
        },
        default = 1,
        description = T('覆盖榴弹发射器、无后坐力炮、EAT-17/411/700、时代等离子、空爆火箭筒、单兵发射井与榴弹阵地。', 'Covers GL-21/28/52, Recoilless, EATs, Epoch, Airburst, Solo Silo, Speargun & Grenadier Battlement.'),
    }, function(v) CFG.blast_support_mode = clamp(math.floor(tonumber(v) or 1), 1, 3) end)

    toggle('bl_ball', P_BLST, '战备信标球投掷抛物线', 'Stratagem Beacon Throw Arc', true,
        '捏着战备信标球准备投掷时，实时显示信标落地位置避免扔偏或粘身。', 'Show real-time throw trajectory while holding a stratagem beacon.',
        function(v) CFG.blast_ball_arc = v end)

    toggle('bl_strat', P_BLST, '红战备 / 飞鹰 / SEAF / 迫击炮范围预览', 'Stratagems, Eagles, SEAF & Mortars', true,
        '显示轨道 380/120/行进/凝固汽油/空爆/精确/毒气/EMS 火力圈、飞鹰投弹条带、SEAF 装填弹种及迫击炮落点。', 'Render ground danger zones for Orbital barrages, Eagle runs, SEAF shells, and Mortar Sentry rounds.',
        function(v) CFG.blast_strat = v end)

    toggle('bl_haz', P_BLST, '地狱火炸弹 / 特斯拉塔 / 敌方火炮预警', 'Hellbombs, Tesla Spires & Enemy Artillery', true,
        '显示已激活地狱火炸弹/便携式核弹、钻机、我方/敌方特斯拉塔电弧半径及敌方迫击炮/火箭坦克落点。', 'Show warning circles for armed Hellbombs, Drills, Tesla Towers, Illuminates Spires, and enemy artillery.',
        function(v) CFG.blast_hazards = v end)

    toggle('bl_fp', P_BLST, '第一人称瞄准时保留弹道线', 'Keep Arc in First-Person Aim', true,
        '开启第一人称机械瞄具时仍显示弹道预测与落点范围。', 'Keep trajectory arc active while in first-person ADS.',
        function(v) CFG.blast_first_person = v end)

    toggle('bl_net_stats', P_BLST, '联机诊断日志 (弹道与预警)', 'Network Diagnostics (Blast & Arc)', false,
        '每分钟输出本机与其他玩家对象列表读取次数、字段读取次数和拦截次数。不记录玩家 ID。客机保护始终生效。',
        'Log local/remote list calls, field reads and blocked calls once per minute without player IDs. Guest protection is always on.',
        function(v) CFG.blast_net_stats = v end)
end

local function register_options(now)
    if ST.opt_done or now < (ST.opt_deadline or 0) then return end
    local api = options_api()
    if not api then
        ST.opt_deadline = now + 0.5
        return
    end
    ST.opt_done = true
    local T = function(zh, en) return { zh = zh, en = en } end
    local ID = 'minimal_hud.'
    local P_MAIN = { id = 'minimal_hud.main',    title = T('简约战术HUD · 主界面', 'Minimal HUD · Main') }
    local P_HOLO = { id = 'minimal_hud.holo',    title = T('简约战术HUD · 2D/3D切换', 'Minimal HUD · 2D / 3D Mode') }
    local P_PICK = { id = 'minimal_hud.pickup',  title = T('简约战术HUD · 3D补给', 'Minimal HUD · 3D Pickups') }
    local P_VEH  = { id = 'minimal_hud.vehicle', title = T('简约战术HUD · 载具机甲', 'Minimal HUD · Vehicle & Mech') }
    local P_TETH = { id = 'minimal_hud.tether',  title = T('简约战术HUD · 标点连线', 'Minimal HUD · Waypoint Tether') }
    local P_TGT  = { id = 'minimal_hud.target',  title = T('简约战术HUD · 敌方血条', 'Minimal HUD · Enemy Health') }
    local P_FLD  = { id = 'minimal_hud.field',   title = T('简约战术HUD · 战场部署', 'Minimal HUD · Field Tactical') }
    local P_BLST = { id = 'minimal_hud.blast',   title = T('简约战术HUD · 弹道爆炸', 'Minimal HUD · Blast & Arc') }
    local P_CMP  = { id = 'minimal_hud.compass', title = T('简约战术HUD · 导航方位', 'Minimal HUD · Compass') }
    local P_RET  = { id = 'minimal_hud.reticle', title = T('简约战术HUD · 狙击准心', 'Minimal HUD · Sniper Reticle') }

    local setters, hydrating, applying = {}, true, false
    local function reg(key, spec, apply, interactive)
        setters[key] = apply
        local id = ID .. key
        local ok, acc = pcall(api.register_option, id, spec)
        if not ok or acc ~= true then
            ok, acc = pcall(api.register_option, id, i18n.flatten_spec(spec))
        end
        if ok and acc == true then
            pcall(api.on_change, id, function(value)
                if applying then return end
                apply(value)
                if interactive and not hydrating then interactive() end
            end)
            if type(api.get) == 'function' then
                local gok, val = pcall(api.get, id)
                if gok and val ~= nil then apply(val) end
            end
        end
    end

    local function toggle(key, page, zh, en, def, desc_zh, desc_en, setter)
        reg(key, {
            type = 'toggle', mod = page.title, mod_id = page.id,
            label = T(zh, en), description = T(desc_zh, desc_en), default = def,
        }, function(v)
            setter(v == true or tonumber(v) == 1)
            ST.dedup = {}
        end)
    end

    local function slider(key, page, zh, en, lo, hi, step, def, desc_zh, desc_en, setter)
        reg(key, {
            type = 'slider', mod = page.title, mod_id = page.id,
            label = T(zh, en), description = T(desc_zh, desc_en),
            min = lo, max = hi, step = step, default = def,
        }, function(v)
            local n = tonumber(v)
            if finite(n) then setter(clamp(n, lo, hi)) end
            ST.dedup = {}
        end)
    end

    reg('preset', {
        type = 'choice', mod = P_MAIN.title, mod_id = P_MAIN.id,
        label = T('战术 HUD 预设', 'Tactical HUD Preset'), default = 1,
        choices = Presets.choices(T), description = T('选择预设以更新当前设置。', 'Select a preset to update current settings.'),
    }, function(value)
        local preset = tonumber(value)
        CFG.preset = (preset == 2 or preset == 3 or preset == 4 or preset == 5) and preset or 1
    end, function()
        if CFG.preset == 1 then return end
        applying = true
        Presets.apply(CFG.preset, api, ID, function(key, value) setters[key](value) end)
        applying = false
        ST.dedup = {}
    end)

    -- Main Page
    reg('lang', {
        type = 'choice', mod = P_MAIN.title, mod_id = P_MAIN.id,
        label = T('菜单语言', 'Menu Language'),
        choices = { '中文', 'English' }, default = 1,
        description = T('切换设置界面显示语言', 'Switch Mod Options language'),
    }, function(v)
        local n = tonumber(v) or 1
        CFG.lang = (n == 2) and 2 or 1
        i18n.lang = CFG.lang
    end)

    toggle('enabled', P_MAIN, '启用 简约战术HUD', 'Enable Minimal Tactical HUD', true,
        '总开关：开启/关闭整套 HUD 绘制。', 'Master toggle for the HUD.',
        function(v) CFG.enabled = v end)

    slider('scale', P_MAIN, '整体缩放 (%)', 'HUD Scale (%)', 70, 140, 5, 100,
        '同步缩放弧形弹药条、右侧状态栏与 3D 标记大小。', 'Global UI scale percentage.',
        function(n) CFG.scale = n * 0.01 end)

    toggle('hide_menu', P_MAIN, 'ESC / 模组菜单时自动隐藏', 'Auto-Hide in ESC / Mod Menu', true,
        '打开暂停菜单、ESC 或 MDL3 面板时自动隐藏 HUD。', 'Automatically hides HUD when menus or cursor are active.',
        function(v) CFG.hide_in_menu = v end)

    toggle('fade_on', P_MAIN, '沉浸式脱战自动淡隐', 'Immersive Idle Fade', false,
        '脱战 2.5 秒后淡隐，进入战斗立即恢复。', 'Fade after 2.5 seconds at rest. Combat restores visibility immediately.',
        function(v) CFG.fade_on = v end)
    slider('fade_idle', P_MAIN, '脱战保留不透明度 (%)', 'Idle HUD Opacity (%)', 0, 70, 5, 25,
        '设为 0 可完全隐藏核心 HUD。', 'Set to zero to hide the core HUD completely at rest.',
        function(n) CFG.fade_idle = n end)
    toggle('fade_hold_sg', P_MAIN, '战备冷却期间保持显示', 'Stay Visible During Stratagem Cooldowns', false,
        '任一显示的战备冷却时暂停自动淡隐。', 'Suspend idle fade while a displayed stratagem cools down.',
        function(v) CFG.fade_hold_sg = v end)
    toggle('ads_dim_on', P_MAIN, '开镜时淡化右侧面板', 'Dim Right Cluster While Aiming', false,
        '保持中心弧清晰，受伤或换弹时恢复右侧面板。', 'Keep the arc clear. Damage and reloads restore the right panel.',
        function(v) CFG.ads_dim_on = v end)
    slider('ads_dim', P_MAIN, '开镜右侧面板不透明度 (%)', 'ADS Right Cluster Opacity (%)', 15, 100, 5, 45,
        '独立于脱战淡隐。', 'Independent of idle fade.', function(n) CFG.ads_dim = n end)
    reg('hdr_mode', {
        type = 'choice', mod = P_MAIN.title, mod_id = P_MAIN.id,
        label = T('HDR 护眼亮度适配', 'HDR Eye-Care Brightness'),
        choices = {
            T('自动检测 HDR (推荐)', 'Auto-Detect HDR (Recommended)'),
            T('始终开启护眼柔光', 'Always On (Soft Eye-Care)'),
            T('关闭 (原色)', 'Off (Original RGB)'),
        },
        default = 1,
        description = T('检测到开启 HDR 时自动柔化纯白高光，防止 OLED/HDR 屏过曝刺眼（零额外开销）。',
            'Automatically limits peak UI white brightness on HDR displays to prevent glare (zero overhead).'),
    }, function(v) CFG.hdr_mode = tonumber(v) or 1 end)
    slider('hdr_cap', P_MAIN, 'HDR 护眼亮度上限 (%)', 'HDR Brightness Cap (%)', 68, 100, 4, 88,
        '护眼柔光生效时的最大通道亮度百分比（默认 88% ≈ 224/255）。', 'Peak RGB channel cap when HDR eye-care is active (default 88%).',
        function(v) CFG.hdr_cap = v end)
    toggle('hub_guard', P_MAIN, 'Data Hub 稳帧护航 (错峰 + 自动降级)', 'Data Hub Stability Guard (Stagger & Auto-Degrade)', true,
        '进任务前 2.5 秒错峰拉取重型租约，高负载丢步时自动分档暂缓非核心 3D 扫描并自恢复，全力保核心战斗 HUD 流畅。',
        'Staggers heavy Data Hub leases during mission entry and auto-degrades non-core 3D scans when Hub steps fail, auto-recovering once stable.',
        function(v) CFG.hub_guard = v end)
    toggle('arc_show', P_MAIN, '中心弧形弹药/热量条', 'Center Curved Ammo/Heat Arc', true,
        '在准星下方显示分段弹药/装弹进度/能量过热与爆炸警示弧。', 'Show center curved segmented ammo, reload, heat & danger arc.',
        function(v) CFG.arc_show = v end)

    toggle('stage_arc', P_MAIN, '分段换弹刻度弧与打断续接提示', 'Staged Reload Checkpoints & Resume Timer', true,
        '显示已保存的换弹进度与剩余时间。', 'Show saved checkpoints and remaining reload time.',
        function(value) CFG.stage_arc = value end)
    toggle('bg_heat', P_MAIN, '后台激光/热能武器散热余温条', 'Background Heat Weapon Cooling Bar', true,
        '显示收起武器的余温和就绪闪光。', 'Show stowed weapon heat and ready flash.',
        function(value) CFG.bg_heat = value end)

    slider('arc_radius', P_MAIN, '弧形条半径', 'Center Arc Radius', 36, 84, 2, 52,
        '调整屏幕中心弧形条与准星的距离。', 'Curved arc radius around screen center.',
        function(n) CFG.arc_radius = n end)

    slider('arc_dy', P_MAIN, '弧形条垂直偏移', 'Center Arc Vertical Offset', -60, 120, 2, 0,
        '上下微调中心弧形条位置。', 'Vertical offset of center arc (px in 1080p ref).',
        function(n) CFG.arc_dy = n end)

    slider('hud_dx', P_MAIN, '右侧面板水平偏移', 'Right Cluster X Offset', -100, 360, 4, 156,
        '相对屏幕中心的水平偏移。', 'Right HUD cluster horizontal offset from screen center.',
        function(n) CFG.hud_dx = n end)

    slider('hud_dy', P_MAIN, '右侧面板垂直偏移', 'Right Cluster Y Offset', -150, 280, 4, 104,
        '相对屏幕中心的垂直偏移。', 'Right HUD cluster vertical offset from screen center.',
        function(n) CFG.hud_dy = n end)

    toggle('only_lo_sg', P_MAIN, '战备行仅显示本局携行战备', 'Show Mission Loadout Stratagems Only', true,
        '开启：仅显示本局携带的 4 槽战备（含补给）；关闭：追加显示其它任务配发战备。', 'On: show your 4 equipped loadout stratagems (plus Resupply); Off: include other mission-granted stratagems.',
        function(v) CFG.only_loadout_sg = v end)

    toggle('show_resup_sg', P_MAIN, '战备行显示补给冷却', 'Show Resupply Cooldown in Stratagem Row', true,
        '在战备冷却行末尾显示补给空投仓图标与全队共享冷却进度。', 'Include the Resupply pod icon & shared cooldown timer in the stratagem cooldown row.',
        function(v) CFG.show_resupply_sg = v end)

    toggle('nade_auto', P_MAIN, '手雷图标自动识别种类', 'Auto-Detect Grenade Icon', true,
        '根据实际携带/投掷的手雷种类（铝热/高爆/毒气/震撼/飞刀/BE-3蜂巢等 25 种）自动切换对应极简白图。', 'Automatically switches the grenade icon to match your equipped throwable (25 types incl. BE-3 Hive).',
        function(v) CFG.nade_auto_icon = v end)

    toggle('bp_boost', P_MAIN, '动态背包高频丝滑刷新 (24 Hz)', 'High-Rate Dynamic Backpack Bars (24 Hz)', true,
        '背负悬浮/喷气/护盾/传送背包或护卫犬时按需拉高背包刷新率至 24 Hz，换回弹药包或离局时自动恢复省电。', 'Dynamically boosts Data Hub backpack rate to 24 Hz only while wearing active mobility/shield/drone packs; auto-revokes otherwise.',
        function(v) CFG.bp_boost_hz = v end)

    -- 2D / 3D HUD Mode Page
    reg('hud_mode', {
        type = 'choice', mod = P_HOLO.title, mod_id = P_HOLO.id,
        label = T('HUD 显示模式 (原版 2D / 3D 全息)', 'HUD Display Mode (Classic 2D / 3D Holo)'),
        choices = {
            T('3D 全息投影 HUD (默认)', '3D Holographic HUD (Default)'),
            T('混合模式 (右侧 3D + 中心弧 2D)', 'Hybrid (3D Panel + 2D Center Arc)'),
            T('原版 2D 平面 HUD (经典固定)', 'Classic 2D Flat HUD (Fixed Screen)'),
        },
        default = 1,
        description = T(
            '一键切换原版 2D 固定 HUD 与 3D 人物全息投影 HUD（含仅右侧 3D 混合模式）；其余性能优化全部保留。',
            'Switch between Classic 2D flat HUD and 3D diegetic holographic HUD (or 3D right panel + 2D center arc). All performance optimizations remain active.'
        ),
    }, function(v)
        local n = tonumber(v) or 1
        n = (n == 2 or n == 3) and n or 1
        CFG.hud_mode = n
        CFG.holo_3d = (n ~= 3)
        CFG.holo_arc_3d = (n == 1)
        ST.dedup = {}
    end)

    reg('holo_ui_hz', {
        type = 'choice', mod = P_HOLO.title, mod_id = P_HOLO.id,
        label = T('3D 投影文字刷新模式', '3D Projection UI Refresh'),
        choices = {
            T('原生同步 · 丝滑优先 (推荐)', 'Native Sync (Smooth, Default)'),
            T('均衡限频 · 60 Hz (省性能)', 'Balanced 60 Hz (Lower CPU)'),
            T('极限省性能 · 30 Hz', 'Max Performance (30 Hz)'),
        },
        default = 1,
        description = T('原生同步让移动更流畅；限制至 60 Hz 或 30 Hz 可降低 CPU 占用。',
            'Native Sync keeps motion smooth. Limit updates to 60 Hz or 30 Hz to reduce CPU use.'),
    }, function(value)
        CFG.holo_ui_hz = clamp(math.floor(tonumber(value) or 1), 1, 3)
        ST.dedup = {}
    end)

    slider('holo_tilt', P_HOLO, '3D 投影透视倾角 (°)', '3D Projection Perspective Tilt (deg)', 0, 30, 2, 18,
        '仅 3D 模式下生效：调整全息面板的透视倾角。', '3D mode only: adjust the perspective tilt angle of the projected HUD.',
        function(value) CFG.holo_tilt = value end)

    slider('holo_follow', P_HOLO, '3D 投影惯性跟随强度 (%)', '3D Inertial Sway & Turn Coupling (%)', 0, 100, 10, 60,
        '仅 3D 模式下生效：调整镜头摆动和身体转向的惯性跟随。', '3D mode only: adjust camera sway and torso turn coupling.',
        function(value) CFG.holo_follow = value end)

    -- 3D Pickups Page
    toggle('pickup_on', P_PICK, '启用周围 3D 补给标记', 'Enable 3D Pickup Markers', true,
        '在世界空间标注周围的弹药箱、针剂包、榴弹包与补给仓/补给包。', 'Show world-space markers for nearby ammo, stims, grenades, and resupplies.',
        function(v) CFG.pickup_on = v end)

    toggle('show_ammo', P_PICK, '显示弹药箱', 'Show Ammo Boxes', true,
        '开关地面弹药箱 3D 标记。', 'Toggle world-space ammo box markers.',
        function(v) CFG.show_ammo = v end)
    slider('range_ammo', P_PICK, '弹药箱显示范围 (m)', 'Ammo Range (m)', 15, 120, 5, 50,
        '弹药箱最大探测与显示距离。', 'Maximum detection range for ammo boxes.',
        function(n) CFG.range_ammo = n end)

    toggle('show_stim', P_PICK, '显示针剂包', 'Show Stim Packs', true,
        '开关地面治疗针剂箱 3D 标记。', 'Toggle world-space stim pack markers.',
        function(v) CFG.show_stim = v end)
    slider('range_stim', P_PICK, '针剂包显示范围 (m)', 'Stim Range (m)', 15, 120, 5, 50,
        '针剂包最大探测与显示距离。', 'Maximum detection range for stim packs.',
        function(n) CFG.range_stim = n end)

    toggle('show_gren', P_PICK, '显示榴弹包', 'Show Grenade Boxes', true,
        '开关地面手雷/榴弹补充箱 3D 标记。', 'Toggle world-space grenade box markers.',
        function(v) CFG.show_gren = v end)
    slider('range_gren', P_PICK, '榴弹包显示范围 (m)', 'Grenade Range (m)', 15, 120, 5, 50,
        '榴弹/手雷箱最大探测与显示距离。', 'Maximum detection range for grenade boxes.',
        function(n) CFG.range_gren = n end)

    toggle('show_supply', P_PICK, '显示补给仓 / 补给包', 'Show Resupply Pods & Packs', true,
        '开关补给空投仓(含4格余量)与散落补给包 3D 标记。', 'Toggle world-space resupply pods & loose supply packs.',
        function(v) CFG.show_supply = v end)
    slider('range_supply', P_PICK, '补给仓/包显示范围 (m)', 'Resupply Range (m)', 20, 180, 5, 90,
        '补给仓与补给包最大显示距离。', 'Maximum detection range for resupply pods & packs.',
        function(n) CFG.range_supply = n end)

    slider('pickup_max', P_PICK, '同时显示数量上限', 'Max Visible Markers', 4, 20, 1, 12,
        '限制屏幕同时显示的补给标记数量以减少遮挡并节约性能。', 'Cap simultaneously displayed markers.',
        function(n) CFG.pickup_max = n end)

    reg('pickup_hz', {
        type = 'choice', mod = P_PICK.title, mod_id = P_PICK.id,
        label = T('3D 标记追踪刷新率', '3D Marker Update Rate'),
        choices = { T('30 Hz (省性能)', '30 Hz (Low CPU)'), T('原生满帧 (丝滑无拖影)', 'Native FPS (Zero Lag)') },
        default = 2,
        description = T('30 Hz 降低移动视角时的重绘开销；原生满帧每渲染帧实时跟随，消除拖影；镜头静止时均为 0 Hz。', '30 Hz lowers redraw cost during motion; Native FPS tracks every render frame with zero ghosting; 0 Hz when still.'),
    }, function(v)
        CFG.pickup_hz = (tonumber(v) == 2) and 0 or 30
    end)

    -- Vehicle & Mech Page (v1.1)
    toggle('mech_on', P_VEH, '显示机甲血量', 'Show Mech Health', true,
        '乘坐 EXO 机甲时显示机体生命值条与百分比/精准数值。', 'Show Mech chassis HP bar, percentage and exact values.',
        function(v) CFG.mech_on = v end)

    toggle('mech_parts_on', P_VEH, '显示机甲部位血量（左右臂）', 'Show Mech Part Health (Arms)', true,
        '显示机甲左右武装臂剩余耐久百分比与损毁提示。', 'Show Mech left/right weapon arm integrity & destruction status.',
        function(v) CFG.mech_parts_on = v end)

    toggle('veh_on', P_VEH, '显示载具血量', 'Show Vehicle Health', true,
        '乘坐侦察车、GATER 钻探车或堡垒坦克时显示载具生命值状态。', 'Show HP status for FRV, GATER, and Bastion Tank.',
        function(v) CFG.veh_on = v end)

    toggle('veh_fuel_on', P_VEH, '显示机甲/载具燃料条', 'Show Mech / Vehicle Fuel Bar', true,
        '显示机甲及侦察车燃料余量条（补给车自动避让游戏原生补给条）。', 'Show fuel bar on Mechs and regular FRVs (auto-omitted on Supply FRV).',
        function(v) CFG.veh_fuel_on = v end)

    toggle('veh_seats_on', P_VEH, '显示载具乘员座位点', 'Show Vehicle Crew Seat Pips', true,
        '在侦察车面板下方显示车内乘员人数与座位占用点位。', 'Show crew count and seat occupancy pips on FRVs.',
        function(v) CFG.veh_seats_on = v end)

    toggle('veh_ammo_on', P_VEH, '显示坦克主炮与机枪余弹', 'Show Tank Cannon & MG Ammo', true,
        '驾驶堡垒坦克时显示主炮剩余炮弹与同轴机枪弹药数。', 'Show remaining main cannon shells and coaxial MG rounds in Bastion Tank.',
        function(v) CFG.veh_ammo_on = v end)

    slider('veh_dx', P_VEH, '载具机甲面板水平偏移', 'Vehicle/Mech Panel X Offset', -800, 600, 4, -322,
        '相对屏幕中心的水平偏移（默认与右侧主面板镜像对称）。', 'Horizontal offset from screen center.',
        function(n) CFG.veh_dx = n end)

    slider('veh_dy', P_VEH, '载具机甲面板垂直偏移', 'Vehicle/Mech Panel Y Offset', -400, 420, 4, 104,
        '相对屏幕中心的垂直偏移。', 'Vertical offset from screen center.',
        function(n) CFG.veh_dy = n end)

    -- 3D Waypoint Tether Page (v1.8, independent toggle)
    toggle('tether_on', P_TETH, '启用 3D 地图标点连线引导', 'Enable 3D Map-Pin Waypoint Tether', true,
        '独立总开关：打地图标点后从角色向标点拉出极简 3D 引导线（零 UI 画布开销）。', 'Independent master switch: draws a 3D LineObject tether from your diver to your map pin (0 GUI canvas cost).',
        function(v)
            CFG.tether_on = v
            if not v and ST.tether then pcall(ST.tether.clear) end
        end)

    reg('tether_style', {
        type = 'choice', mod = P_TETH.title, mod_id = P_TETH.id,
        label = T('引导线样式', 'Tether Line Style'),
        choices = { T('极简纤丝 + 流星脉冲 (推荐)', 'Minimal Filament + Comet'), T('全息牵引丝 + 流光珠', 'Hologram Silk + Pearls'), T('苍穹高弧牵引索', 'Sky High Arc') },
        default = 1,
        description = T('切换 3D 标点引导线的造型风格。', 'Select 3D waypoint tether visual style.'),
    }, function(v)
        CFG.tether_style = clamp(math.floor(tonumber(v) or 1), 1, 3)
    end)

    reg('tether_color', {
        type = 'choice', mod = P_TETH.title, mod_id = P_TETH.id,
        label = T('引导线配色', 'Tether Color Theme'),
        choices = { T('极简冷白 (默认)', 'Minimal Ice White'), T('战术天蓝', 'Tactical Cyan'), T('战术暖金', 'Tactical Amber'), T('夜视薄荷', 'Tactical Mint') },
        default = 1,
        description = T('选择与极简 HUD 协调的引导线颜色。', 'Select minimalist tether color palette.'),
    }, function(v)
        CFG.tether_color = clamp(math.floor(tonumber(v) or 1), 1, 4)
    end)

    reg('tether_xray', {
        type = 'choice', mod = P_TETH.title, mod_id = P_TETH.id,
        label = T('地形遮挡模式', 'Terrain Occlusion Mode'),
        choices = { T('仅地形遮挡 (推荐)', 'Terrain Occluded'), T('智能半透穿墙', 'Smart Semi-X-Ray'), T('始终透视可见', 'Always Visible X-Ray') },
        default = 1,
        description = T('控制引导线被山体或建筑遮挡时的显示方式。', 'Control whether the tether is occluded by terrain or shown through walls.'),
    }, function(v)
        CFG.tether_xray = clamp(math.floor(tonumber(v) or 1), 1, 3)
    end)

    toggle('tether_ads', P_TETH, '举镜瞄准自动淡隐', 'Auto-Fade While Aiming (ADS)', true,
        '举镜瞄准时自动降低引导线亮度，避免干扰准星视野。', 'Smoothly fades the tether while aiming down sights.',
        function(v) CFG.tether_ads_fade = v end)

    slider('tether_alpha', P_TETH, '引导线亮度 (%)', 'Tether Opacity (%)', 30, 100, 5, 80,
        '调整 3D 地图标点引导线的整体不透明度。', 'Adjust overall tether brightness/opacity.',
        function(n) CFG.tether_alpha = n end)

    -- Tiered Enemy Target Health Bar Page (v1.8 FIX, world-space near monster, per-tier switches)
    toggle('tgt_on', P_TGT, '启用极简敌方目标血条', 'Enable Enemy Target Health Bar', true,
        '事件驱动总开关：命中敌人后在怪物附近实时追踪显示极简血条与精准生命值（关闭时 0 开销）。', 'Event-driven master switch: shows a world-space minimalist HP bar tracked above/near the damaged monster (0 CPU when off).',
        function(v) CFG.target_on = v end)

    toggle('tgt_t1', P_TGT, '轻型 / 杂兵级敌人', 'Tier 1: Light / Chaff Enemies', false,
        '食腐虫、追猎虫、尖啸虫、装甲兵、奇袭者、无票者、守望者等轻甲杂兵。', 'Scavengers, Hunters, Shriekers, Troopers, Raiders, Voteless, Watchers, etc.',
        function(v) CFG.target_t1 = v end)

    toggle('tgt_t2', P_TGT, '中型 / 精锐级敌人', 'Tier 2: Medium / Specialist Enemies', true,
        '武斗虫、虫巢守卫、指挥官、喷涌虫、追踪虫、蹂躏者、狂暴者、侦察纵步者、监视者等。', 'Warriors, Hive Guards, Commanders, Spewers, Stalkers, Devastators, Berserkers, Striders, Overseers.',
        function(v) CFG.target_t2 = v end)

    toggle('tgt_t3', P_TGT, '重甲 / 精英级敌人', 'Tier 3: Heavy / Elite Enemies', true,
        '强袭虫、穿刺虫、蟑龙、巨型者、各类坦克、战争纵步者、炮舰、运输船、猎杀器、肉瘤体、刺魟等。', 'Chargers, Impalers, Dragonroaches, Hulks, Tanks, War Striders, Gunships, Harvesters, Fleshmobs, Stingrays.',
        function(v) CFG.target_t3 = v end)

    toggle('tgt_t4', P_TGT, '巨兽 / 首领级敌人', 'Tier 4: Super-Heavy / Boss Enemies', true,
        '吐酸泰坦、孢子泰坦、霸王虫、移动工厂、噪轰引擎、利维坦等超重型巨兽。', 'Bile Titans, Hive Lords, Factory Striders, Vox Engines, Leviathans.',
        function(v) CFG.target_t4 = v end)

    toggle('tgt_direct', P_TGT, '仅武器命中触发（过滤战备/手雷溅射）', 'Weapon Hits Only (Filter Strikes/Grenades)', true,
        '开启：仅主/副/支援武器命中时弹出，不被轨道轰炸/飞鹰/手雷溅射抢占目标；关闭：所有伤害均触发。', 'On: only primary/secondary/support weapon hits trigger the bar; Off: stratagems & grenades also trigger.',
        function(v) CFG.target_direct_only = v end)

    toggle('tgt_marks', P_TGT, 'Q 标记目标提前显示 3D 血条', 'Show 3D HP Bar on Q-Marked Enemies', true,
        '接入 Data Hub 0.7 D.marks()：自己或队友按 Q 标记符合级别的敌人时，无需开火即可提前在怪物上方显示 3D 血条。', 'Uses Data Hub 0.7 D.marks(): displays the 3D HP bar above any allowed-tier enemy marked with Q before firing.',
        function(v) CFG.target_marks_on = v end)

    toggle('tgt_zones', P_TGT, '显示受击部位 / 破甲细条', 'Show Armor / Limb Damage Zone Sub-Bar', true,
        '接入 Data Hub 0.7 部位血量事件：命中护甲片、炮塔、肢体等部位时，在主血条下方显示对应部位剩余耐久与破甲提示。', 'Uses Data Hub 0.7 damage zone events: shows a sleek sub-bar for hit armor plates, turrets, or limbs below the main HP bar.',
        function(v) CFG.target_zones_on = v end)

    slider('tgt_dx', P_TGT, '目标血条水平微调', 'Target Bar X Offset', -200, 200, 4, 0,
        '相对怪物头顶锚点的水平偏移微调。', 'Horizontal offset relative to the monster anchor.',
        function(n) CFG.target_dx = n end)

    slider('tgt_dy', P_TGT, '目标血条垂直微调', 'Target Bar Y Offset', -200, 200, 4, 0,
        '相对怪物头顶锚点的垂直偏移微调（负值更高，正值更靠近躯干）。', 'Vertical offset relative to the monster anchor (negative = higher, positive = lower).',
        function(n) CFG.target_dy = n end)

    -- 3D Field Entities Page (v2.0: Data Hub 0.7 D.entities())
    toggle('fld_on', P_FLD, '启用 3D 战场部署物状态标记', 'Enable 3D Field Entities HUD', true,
        '总开关：基于 Data Hub 0.7 D.entities() 在世界空间显示哨戒炮、阵地、空置载具与敌方炮塔的极简状态（关闭时零租约开销）。', 'Master toggle: world-space telemetry for sentries, emplacements, parked vehicles, and hostile turrets via Data Hub 0.7 D.entities().',
        function(v) CFG.field_on = v end)

    toggle('fld_sentry', P_FLD, '显示己方哨戒炮 / 阵地（血量 + 弹药）', 'Show Sentries & Emplacements (HP + Ammo)', true,
        '在附近哨戒炮与武器阵地上方显示极简血量条、剩余弹药或激光过热条。', 'Display compact HP and remaining ammo/heat bars above nearby friendly sentries and emplacements.',
        function(v) CFG.field_sentry_on = v end)

    toggle('fld_veh', P_FLD, '显示下车后载具 / 机甲 3D 状态', 'Show Parked Vehicles & Mechs (On Foot)', true,
        '徒步时在附近机甲、侦察车、补给车、堡垒坦克上方显示剩余血量与弹药（上车后自动隐藏避让左侧载具面板）。', 'Show compact HP & weapon ammo above nearby unboarded vehicles/mechs while on foot.',
        function(v) CFG.field_veh_on = v end)

    toggle('fld_turret', P_FLD, '显示周围敌方炮塔预警', 'Show Hostile Turret Warning', true,
        '在探测范围内出现敌方重型加农炮塔、地堡炮塔、凝视塔或工厂顶炮时显示极简红色距离标与受损血条。', 'Highlight nearby hostile cannon turrets, bunker turrets, gazers, and strider cannons with a compact red marker.',
        function(v) CFG.field_turret_on = v end)

    slider('fld_range', P_FLD, '己方炮台 / 载具显示范围 (m)', 'Friendly Sentry / Vehicle Range (m)', 25, 140, 5, 75,
        '哨戒炮、阵地与空置载具的最大 3D 显示距离。', 'Maximum display distance for friendly sentries, emplacements, and parked vehicles.',
        function(n) CFG.field_range = n end)

    slider('fld_trange', P_FLD, '敌方炮塔预警范围 (m)', 'Hostile Turret Alert Range (m)', 40, 140, 5, 80,
        '敌方炮塔 3D 预警的最大显示距离。', 'Maximum alert distance for hostile turrets.',
        function(n) CFG.field_turret_range = n end)

    slider('fld_max', P_FLD, '同时显示数量上限', 'Max Visible Field Markers', 4, 16, 1, 10,
        '限制屏幕同时显示的部署物状态标数量以保持视野清爽。', 'Cap simultaneous 3D field markers on screen.',
        function(n) CFG.field_max = n end)

    register_blast_options(reg, toggle, slider, P_BLST, T)
    register_compass_options(reg, toggle, slider, P_CMP, T)
    register_reticle_options(reg, toggle, slider, P_RET, T)
    hydrating = false
end

-- ---------------------------------------------------------------- Constant-Count Shape Drawing Helpers
local function emit_blank_quad(cv)
    cv:triangle(0, 0, 0, 0, 0, 0, COL.INVIS)
    cv:triangle(0, 0, 0, 0, 0, 0, COL.INVIS)
end

-- Split target alpha into (soft 1px AA halo, exact-composited core) so curved triangle edges stay smooth without MSAA
local function aa_pair(rgb, a)
    local ca = clamp(math.floor(a * opacity + 0.5), 0, 255)
    local ha = math.floor(ca * 0.34 + 0.5)
    local denom = 1 - ha / 255
    local ma = (denom > 0.05) and clamp(math.floor((ca - ha) / denom + 0.5), 0, 255) or ca
    return pooled(rgb[1], rgb[2], rgb[3], ha), pooled(rgb[1], rgb[2], rgb[3], ma)
end

local function heat_slot_rgb(slot)
    if slot == 'secondary' then return COL.HEAT_SEC end
    if slot == 'support' then return COL.HEAT_SUP end
    return COL.HEAT_PRI
end

local function emit_cooling_lane(cv, show, slot, raw_frac, locked, flash, multi, plane, inner, outer, now)
    if not show then
        for _ = 1, 28 do emit_blank_quad(cv) end
        return
    end
    local fl = flash or 0
    local frac = fl > 0 and 1 or clamp(raw_frac or 0, 0, 1)
    local srgb = heat_slot_rgb(slot)
    local rgb, fill_a, track_rgb, track_a
    if fl > 0 then
        rgb, fill_a = COL.FLASH, 255 * fl
        track_rgb, track_a = COL.SHADOW, 105 * fl
    elseif locked then
        rgb = COL.DANGER
        fill_a = clamp(190 + math.floor(55 * math.sin((now or 0) * 14)), 135, 245)
        track_rgb = multi and srgb or COL.SHADOW
        track_a = multi and 115 or 105
    elseif multi then
        rgb, fill_a = srgb, 238
        track_rgb, track_a = COL.SHADOW, 112
    else
        rgb, fill_a = frac >= 0.65 and COL.WARN or COL.THRUST, 235
        track_rgb, track_a = COL.SHADOW, 105
    end
    local track = rgba(track_rgb, track_a)
    local fill = rgba(rgb, fill_a)
    for index = 1, 14 do
        local start = 109 - (index - 1) * 38 / 14
        local finish = 109 - index * 38 / 14
        plane.arc_quad(cv, inner, outer, start, finish, track)
        local edge = math.max(finish, 109 - frac * 38)
        if edge < start then plane.arc_quad(cv, inner, outer, start, edge, fill)
        else emit_blank_quad(cv) end
    end
end

local function cooling_strip(cv, ws, plane, radius, sc, now)
    if CFG.bg_heat == false then
        for _ = 1, 56 do emit_blank_quad(cv) end
        return
    end
    local multi = (ws.bg_heat_count or 0) >= 2
    emit_cooling_lane(cv, ws.bg_heat_show == true, ws.bg_heat_slot, ws.bg_heat_frac,
        ws.bg_heat_locked == true, ws.bg_heat_flash, multi, plane, radius + 5.2 * sc, radius + 7.4 * sc, now)
    emit_cooling_lane(cv, multi and ws.bg_heat2_show == true, ws.bg_heat2_slot, ws.bg_heat2_frac,
        ws.bg_heat2_locked == true, ws.bg_heat2_flash, multi, plane, radius + 8.8 * sc, radius + 11.0 * sc, now)
end

local arc_cos, arc_sin = {}, {}
local function cache_arc_angles(start_angle, span, count)
    local step = span / count
    for index = 0, count do
        local angle = (start_angle - index * step) * (math.pi / 180)
        arc_cos[index], arc_sin[index] = math.cos(angle), math.sin(angle)
    end
end

local function arc_slices(cv, plane, inner, outer, count, color)
    for index = 1, count do
        plane.arc_quad_cs(cv, inner, outer, arc_cos[index-1], arc_sin[index-1], arc_cos[index], arc_sin[index], color)
    end
end

local function draw_center_arc(cv, plane, scr, ws, sc, now)
    if not cv then return end
    local show = (CFG.arc_show ~= false) and ws.visible and (ws.arc_mode ~= 'hidden')
    local r_mid = (CFG.arc_radius or 52) * sc
    local half_th = 2.75 * sc
    local r_in, r_out = r_mid - half_th, r_mid + half_th
    local px_unit = 1.0 / math.max(1.0, scr.scale or 1.0)
    local aa = 1.15 * px_unit
    local r_in_aa, r_out_aa = r_in - aa, r_out + aa

    -- Arc sweeps left-to-right across bottom smile: 129 deg -> 51 deg (78 deg total span)
    local A_START, A_END = 129.0, 51.0
    local SPAN = A_START - A_END -- 78 deg

    local trk_h_used, trk_used, fil_h_used, fil_used, wrn_used, tick_used = 0, 0, 0, 0, 0, 0
    local marks = show and CFG.stage_arc ~= false and ws.stage_marks
    local paused = marks and ws.stage_active == 'paused'

    local gap, step_a
    if show then
        local mode = ws.arc_mode
        if mode == 'ballistic' then
            local N = clamp(math.floor(ws.cells_total or 1), 1, 40)
            gap = (N == 1) and 0 or ((N <= 16) and 1.6 or 0.9)
            step_a = SPAN / N
            local sub = ws.mode_icon1 == 'solo_silo' and 40 or math.max(1, math.min(8, math.floor(40 / N)))
            local filled = clamp(ws.cells_filled or 0, 0, N)
            local f_rgb = (ws.alert == 'red' and COL.DANGER)
                       or (ws.alert == 'warn' and COL.WARN)
                       or COL.WHITE
            local col_trk_aa, col_trk = aa_pair(COL.TRACK, 92)
            local col_fil_aa, col_fil = aa_pair(f_rgb, 235)

            for i = 1, N do
                local ca0 = A_START - (i - 1) * step_a - (i == 1 and 0 or gap * 0.5)
                local ca1 = A_START - i * step_a + (i == N and 0 or gap * 0.5)
                if ca0 > ca1 + 0.05 then
                    local cell_span = ca0 - ca1
                    cache_arc_angles(ca0, cell_span, sub)
                    local track_count = math.min(sub, 40 - trk_used)
                    arc_slices(cv, plane, r_in_aa, r_out_aa, track_count, col_trk_aa)
                    arc_slices(cv, plane, r_in, r_out, track_count, col_trk)
                    trk_h_used, trk_used = trk_h_used + track_count, trk_used + track_count
                    local cell_fill = clamp(filled - (i - 1), 0, 1)
                    if cell_fill > 0.01 then
                        local f_sub = math.ceil(sub * cell_fill)
                        if cell_fill < 1 then cache_arc_angles(ca0, cell_span * cell_fill, f_sub) end
                        local fill_count = math.min(f_sub, 40 - fil_used)
                        arc_slices(cv, plane, r_in_aa, r_out_aa, fill_count, col_fil_aa)
                        arc_slices(cv, plane, r_in, r_out, fill_count, col_fil)
                        fil_h_used, fil_used = fil_h_used + fill_count, fil_used + fill_count
                    end
                end
            end
        else
            -- Continuous smooth arc: 'reload', 'heat', 'charge', 'explode' (40 segs + 1px AA halo)
            local SEG = 40
            local seg_a = SPAN / SEG
            local frac = clamp(ws.arc_frac or 0, 0, 1)
            local col_trk_aa, col_trk = aa_pair(COL.TRACK, (mode == 'reload') and 95 or 85)
            for s = 1, SEG do
                plane.arc_quad(cv, r_in_aa, r_out_aa, A_START - (s - 1) * seg_a, A_START - s * seg_a, col_trk_aa)
                trk_h_used = trk_h_used + 1
            end
            for s = 1, SEG do
                plane.arc_quad(cv, r_in, r_out, A_START - (s - 1) * seg_a, A_START - s * seg_a, col_trk)
                trk_used = trk_used + 1
            end

            -- Fill color logic (tactical reload vs empty reload vs heat/charge)
            local is_empty = (mode == 'reload' and ws.reload_kind == 'empty')
            local fill_rgb = COL.WHITE
            if mode == 'reload' then
                if ws.alert == 'ready' then
                    fill_rgb = COL.FLASH
                elseif is_empty then
                    fill_rgb = COL.RELOAD_EMPTY
                else
                    fill_rgb = COL.RELOAD_TAC
                end
            elseif ws.alert == 'overheat' then
                fill_rgb = COL.DANGER
            elseif ws.alert == 'warn' then
                fill_rgb = COL.WARN
            end
            local pulse = (ws.alert == 'overheat') and (195 + math.floor(48 * math.sin(now * 15))) or 236
            local col_fil_aa, col_fil = aa_pair(fill_rgb, clamp(pulse, 140, 245))

            if frac > 0.005 then
                local f_total_deg = SPAN * frac
                local f_segs = math.max(1, math.min(SEG, math.ceil(SEG * frac)))
                local f_step = f_total_deg / f_segs
                for s = 1, f_segs do
                    plane.arc_quad(cv, r_in_aa, r_out_aa, A_START - (s - 1) * f_step, A_START - s * f_step, col_fil_aa)
                    fil_h_used = fil_h_used + 1
                end
                for s = 1, f_segs do
                    plane.arc_quad(cv, r_in, r_out, A_START - (s - 1) * f_step, A_START - s * f_step, col_fil)
                    fil_used = fil_used + 1
                end
            end

            -- Outer accent rail: Empty Reload outer amber rail OR overheat-explosion Warning Strip
            if mode == 'reload' then
                if is_empty and ws.alert ~= 'ready' then
                    local W_SEGS = 16
                    local wrn_r_in = r_out + 1.4 * sc
                    local wrn_r_out = r_out + 3.1 * sc
                    for s = 1, W_SEGS do
                        local u = (s - 0.5) / W_SEGS
                        local wa = (u <= frac) and 215 or 105
                        plane.arc_quad(cv, wrn_r_in, wrn_r_out,
                                      A_START - (s - 1) * (SPAN / W_SEGS),
                                      A_START - s * (SPAN / W_SEGS), rgba(COL.RELOAD_EMPTY, wa))
                        wrn_used = wrn_used + 1
                    end
                end
            else
                local wf = ws.warn_start
                if not paused and ws.danger_zone and wf and wf < 0.99 then
                    local W_SEGS = 16
                    local w_a0 = A_START - wf * SPAN
                    local w_span = w_a0 - A_END
                    local active_danger = (frac >= wf)
                    local crit = ws.crit_mark or wf
                    local hot_alpha = (frac >= crit)
                        and (195 + math.floor(55 * math.sin(now * 18)))
                        or (active_danger and 215 or 115)
                    local wrn_r_in = r_out + 1.4 * sc
                    local wrn_r_out = r_out + 4.0 * sc
                    for s = 1, W_SEGS do
                        local u = (s - 0.5) / W_SEGS
                        local rgb = (u >= 0.45 or frac >= crit) and COL.DANGER or COL.WARN
                        local col_w = p_col(rgb[1], rgb[2], rgb[3], clamp(hot_alpha, 80, 250))
                        plane.arc_quad(cv, wrn_r_in, wrn_r_out,
                                      w_a0 - (s - 1) * (w_span / W_SEGS),
                                      w_a0 - s * (w_span / W_SEGS), col_w)
                        wrn_used = wrn_used + 1
                    end
                end
            end

            -- Sharp radial threshold markers (reload leading cursor + empty chambering notch, OR warn/crit marks)
            if mode == 'reload' then
                if frac > 0.01 and frac < 0.995 then
                    local ta = A_START - frac * SPAN
                    plane.arc_quad(cv, r_in - 1.2 * sc, r_out + 1.5 * sc, ta + 0.7, ta - 0.7, rgba(COL.FLASH, 245))
                    tick_used = tick_used + 1
                end
                if not marks and is_empty and ws.alert ~= 'ready' then
                    local ca = A_START - 0.78 * SPAN
                    plane.arc_quad(cv, r_in - 0.8 * sc, r_out + 3.4 * sc, ca + 0.65, ca - 0.65, rgba(COL.RELOAD_EMPTY, 210))
                    tick_used = tick_used + 1
                end
            else
                local wf = ws.warn_start
                if wf and wf > 0.05 and wf < 0.99 then
                    local ta = A_START - wf * SPAN
                    local tr_out = ws.danger_zone and (r_out + 4.4 * sc) or (r_out + 1.6 * sc)
                    plane.arc_quad(cv, r_in - 1.0 * sc, tr_out, ta + 0.65, ta - 0.65, rgba(COL.WARN, 230))
                    tick_used = tick_used + 1
                end
                local cm = ws.crit_mark
                if cm and cm ~= wf and cm > 0.05 and cm < 0.99 then
                    local ta = A_START - cm * SPAN
                    plane.arc_quad(cv, r_in - 1.2 * sc, r_out + 4.6 * sc, ta + 0.7, ta - 0.7, rgba(COL.DANGER, 245))
                    tick_used = tick_used + 1
                end
            end
        end
    end

    if marks then
        local progress = paused and ws.stage_saved_frac or ws.arc_frac
        if paused then
            local step = progress * SPAN / 16
            for index = 1, 16 do
                plane.arc_quad(cv, r_out + 1.4 * sc, r_out + 2.8 * sc,
                    A_START - (index - 1) * step, A_START - index * step, rgba(COL.RELOAD_TAC, 195))
            end
            wrn_used = 16
        end
        for _, mark in ipairs(marks) do
            local angle = A_START - mark * SPAN
            local color = progress >= mark and rgba(COL.FLASH, 250) or rgba(COL.WARN, 165)
            plane.arc_quad(cv, paused and r_out + 0.6 * sc or r_in - 0.8 * sc,
                r_out + (paused and 3.2 or 2.0) * sc, angle + 0.75, angle - 0.75, color)
            tick_used = tick_used + 1
        end
    end
    if show and ws.arc_mode == 'ballistic' and ws.over_cap == true and tick_used <= 6 then
        local c0, c_span = A_END - gap, clamp(step_a - gap, 2.2, 6.8)
        local halo, core = aa_pair(COL.CHAMBER, 232)
        if tick_used <= 4 then
            cache_arc_angles(c0, c_span, 2)
            arc_slices(cv, plane, r_in_aa, r_out_aa, 2, halo)
            arc_slices(cv, plane, r_in, r_out, 2, core)
            tick_used = tick_used + 4
        else
            plane.arc_quad(cv, r_in_aa, r_out_aa, c0, c0 - c_span, halo)
            plane.arc_quad(cv, r_in, r_out, c0, c0 - c_span, core)
            tick_used = tick_used + 2
        end
    end
    cooling_strip(cv, ws, plane, r_out, sc, now)
    for _ = trk_h_used + 1, 40 do emit_blank_quad(cv) end
    for _ = trk_used + 1, 40 do emit_blank_quad(cv) end
    for _ = fil_h_used + 1, 40 do emit_blank_quad(cv) end
    for _ = fil_used + 1, 40 do emit_blank_quad(cv) end
    for _ = wrn_used + 1, 16 do emit_blank_quad(cv) end
    for _ = tick_used + 1, 8 do emit_blank_quad(cv) end
end

-- ---------------------------------------------------------------- Right Cluster Layout & Rendering
local function compute_cluster_geom(scr, sc)
    local w = 166 * sc
    local h = 128 * sc
    local x = clamp(scr.w * 0.5 + CFG.hud_dx * sc, 16, math.max(16, scr.w - w - 76 * sc))
    local y = clamp(scr.h * 0.5 + CFG.hud_dy * sc, 16, math.max(16, scr.h - h - 16))
    return math.floor(x + 0.5), math.floor(y + 0.5), w
end

local function draw_bars(cv, plane, cluster_w, sc, dt, hp_frac, stam_st, bp_mob, now)
    if not cv then return end
    local hp_tgt = clamp(hp_frac or 1, 0, 1)
    if ST.hp_disp < 0 then ST.hp_disp, ST.hp_ghost = hp_tgt, hp_tgt end
    if hp_tgt < ST.hp_disp - 0.005 then
        ST.hp_ghost = math.max(ST.hp_ghost, ST.hp_disp)
        ST.hp_ghost_hold = 0.24
    elseif hp_tgt > ST.hp_disp + 0.005 then
        ST.hp_ghost = math.max(ST.hp_ghost, hp_tgt)
    end
    local sdt = clamp(dt or 0.016, 0.001, 0.1)
    ST.hp_disp = ST.hp_disp + (hp_tgt - ST.hp_disp) * clamp(sdt * 18, 0, 1)
    if math.abs(hp_tgt - ST.hp_disp) < 0.002 then ST.hp_disp = hp_tgt end
    if ST.hp_ghost_hold > 0 then
        ST.hp_ghost_hold = math.max(0, ST.hp_ghost_hold - sdt)
    elseif ST.hp_ghost > ST.hp_disp then
        ST.hp_ghost = math.max(ST.hp_disp, ST.hp_ghost - sdt * 0.75)
    else
        ST.hp_ghost = ST.hp_disp
    end

    -- Bar 1: Health bar (clean horizontal strip under Row 1)
    local hp_y = 28 * sc
    local hp_h = 5.5 * sc
    local hp_w = cluster_w
    local hp_rgb = (ST.hp_disp <= 0.35) and COL.DANGER or COL.WHITE
    local hp_fill_w = math.max(0, hp_w * clamp(ST.hp_disp, 0, 1))
    local ghost_w = math.max(0, hp_w * clamp(ST.hp_ghost, 0, 1))

    plane.quad(cv, 0, hp_y, hp_w, hp_h, rgba(COL.SHADOW, 85), 1, 1)
    plane.quad(cv, 0, hp_y, hp_w, hp_h, p_col(COL.TRACK[1], COL.TRACK[2], COL.TRACK[3], 92))
    if ghost_w > hp_fill_w + 0.5 then
        plane.quad(cv, hp_fill_w, hp_y, ghost_w - hp_fill_w, hp_h, p_col(245, 165, 150, 150))
    else
        plane.quad(cv, 0, 0, 0, 0, COL.INVIS)
    end
    plane.quad(cv, 0, hp_y, hp_fill_w, hp_h, rgba(hp_rgb, 236))

    -- Bar 2: Stamina bar directly underneath
    local st_y = hp_y + hp_h + 4 * sc
    local st_h = 3.5 * sc
    if stam_st and stam_st.active then
        local sf = clamp(stam_st.frac or 1, 0, 1)
        local ex = stam_st.exhausted
        local sa = ex and (175 + math.floor(55 * math.sin(now * 10))) or 224
        local s_rgb = ex and COL.WARN or COL.MUTED
        plane.quad(cv, 0, st_y, hp_w, st_h, rgba(COL.SHADOW, 75), 1, 1)
        plane.quad(cv, 0, st_y, hp_w, st_h, p_col(COL.TRACK[1], COL.TRACK[2], COL.TRACK[3], 76))
        plane.quad(cv, 0, st_y, hp_w * sf, st_h, rgba(s_rgb, clamp(sa, 100, 240)))
        -- subtle 30% recovery threshold notch while exhausted
        if ex then
            plane.quad(cv, hp_w * 0.30, st_y - 0.5, 1.2 * sc, st_h + 1, rgba(COL.FLASH, 190))
        else
            plane.quad(cv, 0, 0, 0, 0, COL.INVIS)
        end
    else
        -- Keep primitive count fixed when vehicle/fallback hides stamina
        plane.quad(cv, 0, st_y, hp_w, st_h, rgba(COL.SHADOW, 45), 1, 1)
        plane.quad(cv, 0, st_y, hp_w, st_h, p_col(COL.TRACK[1], COL.TRACK[2], COL.TRACK[3], 55))
        plane.quad(cv, 0, st_y, hp_w, st_h, p_col(COL.MUTED[1], COL.MUTED[2], COL.MUTED[3], 95))
        plane.quad(cv, 0, 0, 0, 0, COL.INVIS)
    end

    -- Bar 3: Backpack bar (Warp Pack / Guard Dog segmented cells / Deposit Pack ammo cells / Shield & Mobility; always 25 quads)
    local bp_y = st_y + st_h + 4.5 * sc
    local bp_h = 3.5 * sc
    if not (bp_mob and bp_mob.active) then
        for _ = 1, 25 do plane.quad(cv, 0, 0, 0, 0, COL.INVIS) end
    elseif bp_mob.kind == 'deposit' or bp_mob.kind == 'guard_dog' then
        local n_cells, filled, fill_rgb, fill_a
        if bp_mob.kind == 'deposit' then
            local dm = math.max(1, bp_mob.dep_max or 1)
            local dc = math.max(0, bp_mob.dep_cnt or 0)
            local disc = (dm <= 12)
            n_cells = disc and dm or 10
            filled = disc and clamp(dc, 0, n_cells) or (clamp(bp_mob.fill or 0, 0, 1) * n_cells)
            fill_rgb = bp_mob.crit and COL.DANGER or (bp_mob.low and COL.WARN or COL.WHITE)
            fill_a = 234
        else
            n_cells = 10
            filled = clamp(bp_mob.fill or 0, 0, 1) * 10
            if bp_mob.in_use then
                fill_rgb, fill_a = COL.THRUST, 240
            elseif (bp_mob.dog_rounds or 0) <= 0 and (bp_mob.dog_refills == nil or bp_mob.dog_refills <= 0) then
                fill_rgb, fill_a = COL.DANGER, 234
            elseif bp_mob.low then
                fill_rgb, fill_a = COL.WARN, 230
            else
                fill_rgb, fill_a = COL.WHITE, 232
            end
        end
        local gap = (n_cells <= 1) and 0 or 2.0 * sc
        local cell_w = math.max(1.0, (hp_w - gap * (n_cells - 1)) / n_cells)
        local col_trk = p_col(COL.TRACK[1], COL.TRACK[2], COL.TRACK[3], 82)
        local col_fil = p_col(fill_rgb[1], fill_rgb[2], fill_rgb[3], fill_a)
        plane.quad(cv, 0, bp_y, hp_w, bp_h, rgba(COL.SHADOW, 70), 1, 1)
        for ci = 1, 12 do
            if ci <= n_cells then
                local cx_i = (ci - 1) * (cell_w + gap)
                plane.quad(cv, cx_i, bp_y, cell_w, bp_h, col_trk)
                local cf = clamp(filled - (ci - 1), 0, 1)
                if cf > 0.01 then
                    plane.quad(cv, cx_i, bp_y, cell_w * cf, bp_h, col_fil)
                else
                    plane.quad(cv, 0, 0, 0, 0, COL.INVIS)
                end
            else
                plane.quad(cv, 0, 0, 0, 0, COL.INVIS)
                plane.quad(cv, 0, 0, 0, 0, COL.INVIS)
            end
        end
    elseif bp_mob.kind == 'warp' then
        local hmax = math.max(1, bp_mob.heat_max or 100)
        local heat = clamp(bp_mob.heat or 0, 0, hmax)
        local safe_h = bp_mob.safe_h or 15
        local lethal_h = bp_mob.lethal_h or 45
        local e_lethal = clamp(1 - lethal_h / hmax, 0.30, 0.70)
        local e_safe = clamp(1 - safe_h / hmax, e_lethal + 0.10, 0.92)
        local ef = clamp(1 - heat / hmax, 0, 1)
        local gap = 2.5 * sc
        local usable = hp_w - gap * 2
        local w1 = usable * e_lethal
        local w2 = usable * (e_safe - e_lethal)
        local w3 = usable * (1 - e_safe)
        local x1 = 0
        local x2 = x1 + w1 + gap
        local x3 = x2 + w2 + gap

        local fill_rgb, fill_a = COL.SAFE_MINT, 236
        if heat > lethal_h then
            fill_rgb = COL.DANGER
            fill_a = clamp(185 + math.floor(55 * math.sin(now * 14)), 130, 245)
        elseif heat > safe_h then
            fill_rgb = COL.WARN
        end
        local col_fill = p_col(fill_rgb[1], fill_rgb[2], fill_rgb[3], fill_a)

        plane.quad(cv, 0, bp_y, hp_w, bp_h, rgba(COL.SHADOW, 65), 1, 1)
        plane.quad(cv, x1, bp_y, w1, bp_h, p_col(COL.DANGER[1], COL.DANGER[2], COL.DANGER[3], 68))
        local f1 = clamp(ef / e_lethal, 0, 1)
        if f1 > 0.005 then plane.quad(cv, x1, bp_y, w1 * f1, bp_h, col_fill) else plane.quad(cv, 0, 0, 0, 0, COL.INVIS) end

        plane.quad(cv, x2, bp_y, w2, bp_h, p_col(COL.WARN[1], COL.WARN[2], COL.WARN[3], 58))
        local f2 = clamp((ef - e_lethal) / (e_safe - e_lethal), 0, 1)
        if f2 > 0.005 then plane.quad(cv, x2, bp_y, w2 * f2, bp_h, col_fill) else plane.quad(cv, 0, 0, 0, 0, COL.INVIS) end

        plane.quad(cv, x3, bp_y, w3, bp_h, p_col(COL.SAFE_MINT[1], COL.SAFE_MINT[2], COL.SAFE_MINT[3], 54))
        local f3 = clamp((ef - e_safe) / (1 - e_safe), 0, 1)
        if f3 > 0.005 then plane.quad(cv, x3, bp_y, w3 * f3, bp_h, col_fill) else plane.quad(cv, 0, 0, 0, 0, COL.INVIS) end

        plane.quad(cv, x1 + w1 + gap * 0.5 - 0.5 * sc, bp_y - 1 * sc, 1.0 * sc, bp_h + 2 * sc, rgba(COL.DANGER, 215))
        plane.quad(cv, x2 + w2 + gap * 0.5 - 0.5 * sc, bp_y - 1 * sc, 1.0 * sc, bp_h + 2 * sc, rgba(COL.FLASH, 215))
        for _ = 1, 16 do plane.quad(cv, 0, 0, 0, 0, COL.INVIS) end
    elseif bp_mob.kind == 'guard_dog_heat' then
        local hf = clamp(bp_mob.dog_heat_frac or 0, 0, 1)
        local locked = (bp_mob.dog_heat_locked == true)
        local h_rgb, h_a = COL.WHITE, 232
        if locked or hf >= 0.88 then
            h_rgb = COL.DANGER
            h_a = clamp(185 + math.floor(55 * math.sin(now * 14)), 130, 245)
        elseif hf >= 0.65 then
            h_rgb = COL.WARN
        elseif bp_mob.dog_docked and hf > 0.02 then
            h_rgb = COL.THRUST
            h_a = 216
        end
        plane.quad(cv, 0, bp_y, hp_w, bp_h, rgba(COL.SHADOW, 70), 1, 1)
        plane.quad(cv, 0, bp_y, hp_w, bp_h, p_col(COL.TRACK[1], COL.TRACK[2], COL.TRACK[3], 82))
        plane.quad(cv, hp_w * 0.80, bp_y, hp_w * 0.20, bp_h, p_col(COL.DANGER[1], COL.DANGER[2], COL.DANGER[3], 48))
        if hf > 0.005 then
            plane.quad(cv, 0, bp_y, hp_w * hf, bp_h, p_col(h_rgb[1], h_rgb[2], h_rgb[3], h_a))
        else
            plane.quad(cv, 0, 0, 0, 0, COL.INVIS)
        end
        plane.quad(cv, hp_w * 0.80, bp_y - 0.8 * sc, 1.0 * sc, bp_h + 1.6 * sc, rgba(COL.WARN, 210))
        for _ = 1, 20 do plane.quad(cv, 0, 0, 0, 0, COL.INVIS) end
    elseif bp_mob.kind == 'shield' then
        local sf = clamp(bp_mob.fill or 0, 0, 1)
        plane.quad(cv, 0, bp_y, hp_w, bp_h, rgba(COL.SHADOW, 70), 1, 1)
        if bp_mob.sh_broken then
            plane.quad(cv, 0, bp_y, hp_w, bp_h, p_col(COL.DANGER[1], COL.DANGER[2], COL.DANGER[3], 64))
            if sf > 0.005 then
                local pa = clamp(165 + math.floor(55 * math.sin(now * 10)), 115, 235)
                plane.quad(cv, 0, bp_y, hp_w * sf, bp_h, p_col(COL.DANGER[1], COL.DANGER[2], COL.DANGER[3], pa))
            else
                plane.quad(cv, 0, 0, 0, 0, COL.INVIS)
            end
        else
            plane.quad(cv, 0, bp_y, hp_w, bp_h, p_col(COL.TRACK[1], COL.TRACK[2], COL.TRACK[3], 82))
            local s_rgb
            if sf <= 0.20 then
                s_rgb = COL.DANGER
            elseif sf <= 0.45 or (bp_mob.sh_delay and bp_mob.sh_delay > 0.08) then
                s_rgb = COL.WARN
            else
                s_rgb = COL.THRUST
            end
            local s_a = bp_mob.sh_recharging and clamp(195 + math.floor(38 * math.sin(now * 9)), 155, 240) or 234
            plane.quad(cv, 0, bp_y, hp_w * sf, bp_h, p_col(s_rgb[1], s_rgb[2], s_rgb[3], s_a))
        end
        for _ = 1, 22 do plane.quad(cv, 0, 0, 0, 0, COL.INVIS) end
    else
        plane.quad(cv, 0, bp_y, hp_w, bp_h, rgba(COL.SHADOW, 70), 1, 1)
        plane.quad(cv, 0, bp_y, hp_w, bp_h, p_col(COL.TRACK[1], COL.TRACK[2], COL.TRACK[3], 82))
        local bfill = clamp(bp_mob.fill or 0, 0, 1)
        local bcol
        if bp_mob.kind == 'shield_hp' then
            if bfill <= 0.25 then
                bcol = rgba(COL.DANGER, 234)
            elseif bfill <= 0.45 then
                bcol = rgba(COL.WARN, 230)
            else
                bcol = rgba(COL.WHITE, 228)
            end
        elseif bp_mob.in_use or bp_mob.thrust then
            bcol = rgba(COL.THRUST, 240)
        elseif bp_mob.ready then
            bcol = rgba(COL.WHITE, 224)
        else
            bcol = rgba(COL.WARN, 222)
        end
        plane.quad(cv, 0, bp_y, hp_w * bfill, bp_h, bcol)
        for _ = 1, 22 do plane.quad(cv, 0, 0, 0, 0, COL.INVIS) end
    end
end

local function icon_box(plane, lu, lv, width, height, sc)
    local cx, cy, local_sc = plane.pt(lu + width * 0.5, lv + height * 0.5)
    local ratio = local_sc / sc
    width, height = width * ratio, height * ratio
    return cx - width * 0.5, cy - height * 0.5, width, height
end

local function img_path(slug)
    local path = ST.img_paths[slug]
    if not path then
        path = 'mods/minimal_hud/img/' .. slug
        ST.img_paths[slug] = path
    end
    return path
end

local function cluster_image(cv, plane, sc, slug, lu, lv, width, height, color)
    local px, py, wide, tall = icon_box(plane, lu, lv, width, height, sc)
    ST.img_style.color = color
    cv:image(img_path(slug), px, py, wide, tall, ST.img_style)
end

local function put_text(cv, text, px, py, size, color, align, max_width)
    local style = ST.txt_style
    style.size, style.color, style.align, style.max_width = size, color, align, max_width
    cv:text(text, px, py, style)
end

local function cluster_text(cv, plane, sc, text, lu, lv, size, color, align, max_width, shadow)
    local px, py, local_sc = plane.pt(lu, lv)
    local ratio = local_sc / sc
    put_text(cv, text, px + (shadow or 0), py + (shadow or 0), size * ratio, color, align, max_width and max_width * ratio)
end

local function sg_slot_geom(cluster_w, sg_n, sc, bp_active)
    local sg_y = (bp_active and 75.5 or 68.0) * sc
    local sz = (sg_n > 4) and (24 * sc) or (28 * sc)
    local step
    if sg_n <= 1 then
        step = sz + 12 * sc
    elseif sg_n <= 4 then
        step = (cluster_w - sz) / 3
    else
        step = (cluster_w - sz) / (sg_n - 1)
    end
    return sg_y, sz, step
end

-- Layer 82: Deduped Stratagem Icons (white default; light-gray base + 16-slice bottom-up white reveal on cooldown)
local function sg_icon_key(sg_items, sg_n)
    if sg_n <= 0 then return '' end
    local kb = ST.str_buf
    for i = 1, sg_n do
        local s = sg_items[i]
        if s.cooling then
            local step = clamp(math.floor(clamp(s.ready_frac, 0, 1) * 16 + 0.5), 0, 16)
            kb[i] = s.slug .. ':C' .. tostring(step)
        elseif s.exhausted then
            kb[i] = s.slug .. ':E'
        else
            kb[i] = s.slug .. ':R'
        end
    end
    for i = sg_n + 1, #kb do kb[i] = nil end
    return table.concat(kb, ',')
end

local function sg_paths(slug)
    local paths = ST.sg_paths[slug]
    if not paths then
        local base = img_path(slug)
        paths = { [0] = base }
        for index = 1, 16 do paths[index] = base .. '_s' .. index end
        ST.sg_paths[slug] = paths
    end
    return paths
end

local function draw_sg_icons(cv, plane, cluster_w, sg_items, sg_n, sc, bp_active)
    local styles = ST.sg_styles
    styles[1].color, styles[2].color = p_col(168, 174, 182, 148), rgba(COL.WHITE, 248)
    styles[3].color, styles[4].color = p_col(112, 118, 126, 98), rgba(COL.WHITE, 238)
    local row, size, step_x = sg_slot_geom(cluster_w, sg_n, sc, bp_active)
    for i = 1, sg_n do
        local s = sg_items[i]
        local paths = sg_paths(s.slug)
        local sx, sg_y, sz = icon_box(plane, (i - 1) * step_x, row, size, size, sc)
        if s.cooling then
            -- Light tactical gray base silhouette (cleanly distinct from bright white reveal)
            cv:image(paths[0], sx, sg_y, sz, sz, styles[1])
            -- Crisp white bottom-up reveal strictly matching the icon's alpha silhouette
            local st = clamp(math.floor(clamp(s.ready_frac, 0, 1) * 16 + 0.5), 0, 16)
            for k = 1, st do
                local y_top = sg_y + sz * (16 - k) / 16
                local y_bot = sg_y + sz * (17 - k) / 16
                local h_k = (y_bot - y_top) + ((k > 1) and 0.35 or 0)
                cv:image(paths[k], sx, y_top, sz, h_k,
                         styles[2])
            end
        elseif s.exhausted then
            cv:image(paths[0], sx, sg_y, sz, sz, styles[3])
        else
            cv:image(paths[0], sx, sg_y, sz, sz, styles[4])
        end
    end
end

local function sg_time_key(sg_items, sg_n)
    local kb = ST.str_buf
    local any = false
    for i = 1, sg_n do
        local s = sg_items[i]
        local t = (s.cooling and s.timer_str) or ''
        local u = (s.show_uses and s.uses ~= nil) and tostring(s.uses) or ''
        kb[i] = t .. '/' .. u
        if t ~= '' or u ~= '' then any = true end
    end
    for i = sg_n + 1, #kb do kb[i] = nil end
    return any and table.concat(kb, ',') or ''
end

local function draw_sg_time(cv, plane, cluster_w, sg_items, sg_n, sc, bp_active)
    local sg_y, sz, step = sg_slot_geom(cluster_w, sg_n, sc, bp_active)
    local ty = sg_y + sz + 3.0 * sc
    local tsz = 11 * sc
    local u_sz = 10.5 * sc
    local uy = sg_y - 4.0 * sc
    for i = 1, sg_n do
        local s = sg_items[i]
        local sx = (i - 1) * step
        if s.cooling and s.timer_str ~= '' then
            local cx = sx + sz * 0.5
            cluster_text(cv, plane, sc, s.timer_str, cx, ty, tsz, rgba(COL.SHADOW, COL.SHADOW[4]), 'center', nil, 1)
            cluster_text(cv, plane, sc, s.timer_str, cx, ty, tsz, rgba(COL.WHITE, 232), 'center')
        end
        if s.show_uses and s.uses ~= nil then
            local u_txt = 'x' .. tostring(s.uses)
            local u_rgb = (s.uses <= 0) and COL.DANGER or ((s.uses == 1) and COL.WARN or COL.WHITE)
            local u_a = (s.uses <= 0) and 238 or ((s.uses == 1) and 244 or 242)
            local ux = sx + sz + 1.5 * sc
            cluster_text(cv, plane, sc, u_txt, ux, uy, u_sz, rgba(COL.SHADOW, COL.SHADOW[4]), 'right', nil, 1)
            cluster_text(cv, plane, sc, u_txt, ux, uy, u_sz, rgba(u_rgb, u_a), 'right')
        end
    end
end

local function format_bp_timer(sec)
    if not sec or sec <= 0.05 then return '' end
    if sec >= 10 then
        return string.format('%ds', math.ceil(sec))
    end
    return string.format('%.1fs', math.ceil(sec * 2) * 0.5)
end

-- Layer 78: Deduped Backpack Cooldown / Cooling Timer right beside Backpack bar
local function bp_time_key(bp_mob)
    if not (bp_mob and bp_mob.active) then return '' end
    local txt = ''
    local tone = 'white'
    if bp_mob.kind == 'jump' then
        if not bp_mob.ready and bp_mob.cd_left and bp_mob.cd_left > 0.05 then
            txt = format_bp_timer(bp_mob.cd_left)
        end
    elseif bp_mob.kind == 'hover' then
        if not bp_mob.ready and not bp_mob.in_use and not bp_mob.thrust and bp_mob.cd_left and bp_mob.cd_left > 0.05 then
            txt = format_bp_timer(bp_mob.cd_left)
        end
    elseif bp_mob.kind == 'warp' then
        if (bp_mob.safe_time or 0) > 0.05 then
            txt = format_bp_timer(bp_mob.safe_time)
            tone = bp_mob.low and 'danger' or 'warn'
        end
    elseif bp_mob.kind == 'deposit' then
        local dc = bp_mob.dep_cnt or 0
        local dm = bp_mob.dep_max or 0
        if dm > 0 then
            txt = (dm <= 12) and string.format('%d/%d', dc, dm) or tostring(dc)
            tone = bp_mob.crit and 'danger' or (bp_mob.low and 'warn' or 'white')
        end
    elseif bp_mob.kind == 'guard_dog' then
        local rds = bp_mob.dog_rounds or 0
        local cap = bp_mob.dog_cap or 0
        if cap > 0 then
            if bp_mob.dog_refills ~= nil then
                txt = string.format('%d/%d x%d', rds, cap, bp_mob.dog_refills)
            else
                txt = string.format('%d/%d', rds, cap)
            end
            if bp_mob.in_use then
                tone = 'thrust'
            elseif rds <= 0 and (bp_mob.dog_refills == nil or bp_mob.dog_refills <= 0) then
                tone = 'danger'
            elseif bp_mob.low or (bp_mob.dog_refills ~= nil and bp_mob.dog_refills <= 1 and rds <= cap * 0.5) then
                tone = 'warn'
            else
                tone = 'white'
            end
        end
    elseif bp_mob.kind == 'guard_dog_heat' then
        local pct = clamp(math.floor((bp_mob.dog_heat_frac or 0) * 100 + 0.5), 0, 100)
        txt = string.format('%d%%', pct)
        if bp_mob.dog_heat_locked or pct >= 88 then
            tone = 'danger'
        elseif pct >= 65 then
            tone = 'warn'
        elseif bp_mob.dog_docked and pct > 0 then
            tone = 'thrust'
        elseif pct <= 0 then
            tone = 'muted'
        else
            tone = 'white'
        end
    elseif bp_mob.kind == 'shield' then
        if bp_mob.sh_broken then
            if bp_mob.sh_delay and bp_mob.sh_delay > 0.05 then
                txt = format_bp_timer(bp_mob.sh_delay)
            else
                txt = (CFG.lang == 2) and 'BRK' or '破盾'
            end
            tone = 'danger'
        elseif bp_mob.sh_delay and bp_mob.sh_delay > 0.08 then
            txt = format_bp_timer(bp_mob.sh_delay)
            tone = 'warn'
        elseif bp_mob.sh_recharging or (bp_mob.fill or 1) < 0.995 then
            local pct = clamp(math.floor((bp_mob.fill or 0) * 100 + 0.5), 0, 100)
            txt = string.format('%d%%', pct)
            if pct <= 20 then
                tone = 'danger'
            elseif pct <= 45 then
                tone = 'warn'
            else
                tone = 'thrust'
            end
        end
    elseif bp_mob.kind == 'shield_hp' then
        local pct = clamp(math.floor((bp_mob.fill or 1) * 100 + 0.5), 0, 100)
        if pct < 100 then
            txt = string.format('%d%%', pct)
            tone = (pct <= 25) and 'danger' or ((pct <= 45) and 'warn' or 'white')
        end
    end

    if txt == '' then return '' end
    return txt .. ':' .. tone, txt, tone
end

local function draw_bp_time(cv, plane, cluster_w, txt, tone, sc)
    local fg = (tone == 'danger') and COL.DANGER
            or ((tone == 'warn') and COL.WARN
            or ((tone == 'thrust') and COL.THRUST
            or ((tone == 'muted') and COL.MUTED or COL.WHITE)))
    local tx = cluster_w + 5 * sc
    local ty = 40.5 * sc
    local tsz = 11 * sc
    cluster_text(cv, plane, sc, txt, tx, ty, tsz, rgba(COL.SHADOW, COL.SHADOW[4]), nil, nil, 1)
    cluster_text(cv, plane, sc, txt, tx, ty, tsz, rgba(fg, 232))
end

-- Layer 64: Deduped Row 1 Icons (Tilted Mag Icon + Mode Icons OR Held Stratagem Icon) & Consumables Icons
local MODE_TEXT = {
    mode_auto = { '全自动', 'AUTO' }, mode_semi = { '半自动', 'SEMI' },
    mode_burst = { '点射', 'BURST' }, mode_volley = { '齐射', 'VOLLEY' },
    mode_safe = { '安全', 'SAFE' }, mode_unsafe = { '不安全', 'UNSAFE' },
    mode_heat = { '破甲', 'HEAT' }, mode_he = { '高爆', 'HE' },
    mode_aphet = { '穿甲高爆曳光弹', 'APHET' }, mode_flak = { '高射炮弹', 'FLAK' },
    mode_cluster = { '集束弹', 'CLUSTER' }, mode_artillery = { '炮击', 'ARTILLERY' },
    mode_guided = { '制导', 'GUIDED' }, mode_unguided = { '无制导', 'UNGUIDED' },
    mode_laser = { '激光制导', 'LASER' }, mode_nolaser = { '关闭制导', 'NO LASER' },
    mode_deploy = { '部署', 'DEPLOY' }, mode_detonate = { '引爆', 'DETONATE' },
}

local function hud_keys(plane, ws, cons, held_sg)
    local show_ball = (held_sg and held_sg.active) == true
    local show_wpn = (ws.visible == true) and (not ws.holding_item) and (not show_ball)
    local show_c = (cons and cons.valid) == true
    if not show_wpn and not show_ball and not show_c then
        return '', ''
    end
    local s_str = show_c and tostring(cons.stims) or ''
    local g_str = show_c and tostring(cons.grens) or ''
    local n_slug = (show_c and cons.nade_slug) or 'nadev_g_frag'
    local c_key = show_c and string.format('%d:%d:%s:%s:%s', #s_str, #g_str,
        cons.stims <= 0 and '0' or '1', cons.grens <= 0 and '0' or '1', n_slug) or '-'
    local digits = #(ws.rounds_str or '')
    local b_key = show_ball and ('B:' .. tostring(held_sg.slug or '')) or '-'
    local icons = string.format('%d|%s|%s|%s|%s|%s|%s|%s', digits,
        show_wpn and 'W' or '-',
        b_key,
        ws.show_mags and ((ws.mag_icon or 'ui_mag') .. ':' .. tostring(#(ws.mags_str or ''))) or '-',
        tostring(ws.mode_icon1 or '') .. ':' .. tostring(CFG.lang) .. ':' .. (ws.rpm_text or ''), tostring(ws.mode_icon2 or ''),
        ws.mode_unsafe and 'U' or 'S',
        c_key)
    local numbers = string.format('%s|%s|%s|%s|%s|%s|%s|%s',
        show_wpn and 'W' or '-', show_ball and ('B:' .. tostring(held_sg.name or '')) or '-',
        ws.rounds_str or '', ws.show_mags and (ws.mags_str or '') or '-',
        ws.alert or 'normal', ws.mags_low and 'L' or 'N', s_str, g_str)
    local label = show_wpn and CFG.arc_show and CFG.stage_arc and Stages.format_label(ws) or ''
    if label ~= '' then
        numbers = numbers .. '|' .. label .. (ws.bg_heat_show and ':hot' or ':cold')
            .. '|C' .. ST.fade.out.arc_q .. '|P' .. plane.arc_ui_sig
    end
    return icons, numbers, show_ball, show_wpn, show_c, s_str, g_str, n_slug, digits, label
end

local function draw_hud_icons(cv, plane, cluster_w, ws, cons, held_sg, bp_active, sc,
                              show_ball, show_wpn, show_c, s_str, g_str, n_slug, digits)
    if show_ball then
        if held_sg.slug then
            local ic_sz = 18 * sc
            local m1_x = cluster_w - ic_sz - 1 * sc
            local m_y = 3.5 * sc
            cluster_image(cv, plane, sc, held_sg.slug, m1_x, m_y, ic_sz, ic_sz, rgba(COL.WHITE, 238))
        end
    elseif show_wpn then
        -- Weapon-specific minimalist magazine icon immediately after rounds number
        if ws.show_mags then
            local mag_x = (digits * 13.5 + 6.5) * sc
            local mag_y = 4.5 * sc
            local m_col = ws.mags_low and rgba(COL.WARN, 232) or rgba(COL.MUTED, 218)
            cluster_image(cv, plane, sc, (ws.mag_icon or 'ui_mag'), mag_x, mag_y, 14 * sc, 15 * sc, m_col)
        end
        -- Right-aligned weapon mode icon(s)
        local m1 = ws.mode_icon1
        local ic_sz = 18 * sc
        local m1_x = cluster_w - ic_sz - 1 * sc
        local m_y = 3.5 * sc
        local m1_col = ws.mode_unsafe and rgba(COL.DANGER, 240) or rgba(COL.WHITE, 224)
        if m1 then
            cluster_image(cv, plane, sc, m1, m1_x, m_y, ic_sz, ic_sz, m1_col)
        else
            cluster_text(cv, plane, sc, '—', m1_x + ic_sz / 2, m_y + 2 * sc, 12 * sc, rgba(COL.MUTED, 176), 'center')
        end
        local label = MODE_TEXT[m1]
        local ammo_first = m1 == 'mode_aphet' or m1 == 'mode_flak'
        local secondary_size = (ammo_first and 13 or 18) * sc
        if m1 == 'solo_silo' then
            local name = CFG.lang == 2 and 'Solo Silo Launcher' or '导弹井发射器'
            local left = 20 * sc
            local top = 5.5 * sc
            local room = m1_x - left - 4 * sc
            local size = (CFG.lang == 2 and 12 or 14) * sc
            cluster_text(cv, plane, sc, name, left, top, size, rgba(COL.SHADOW, COL.SHADOW[4]), nil, room, 1)
            cluster_text(cv, plane, sc, name, left, top, size, m1_col, nil, room)
        elseif label or ws.rpm_text then
            local right = m1_x - (ws.mode_icon2 and secondary_size + 7 * sc or 3 * sc)
            local room = right - (digits * 13.5 + (ws.show_mags and 26 + #(ws.mags_str or '') * 9 or 5)) * sc
            if room >= (ws.rpm_text and 32 or CFG.lang == 2 and 44 or 36) * sc then
                local text = ws.rpm_text or label[CFG.lang == 2 and 2 or 1]
                local size = (ws.rpm_text and 11 or 10) * sc
                if m1 == 'mode_aphet' and CFG.lang ~= 2 then
                    if room >= 60 * sc then size = math.min(size, room / 7.2) else text = '穿甲高爆' end
                end
                cluster_text(cv, plane, sc, text, right, m_y + 3 * sc, size, m1_col, 'right', room)
            end
        end
        if ws.mode_icon2 then
            cluster_image(cv, plane, sc, ws.mode_icon2, m1_x - secondary_size - 4 * sc,
                     m_y + (ic_sz - secondary_size) / 2, secondary_size, secondary_size,
                     rgba(COL.MUTED, 215))
        end
    end

    if show_c then
        local cons_y = (bp_active and 53.0 or 45.5) * sc
        local right_x = cluster_w
        local g_num_x = right_x - #g_str * 8.5 * sc
        local g_ic_w, g_ic_h = 13 * sc, 14 * sc
        local g_ic_x = g_num_x - g_ic_w - 2.5 * sc
        local s_num_x = g_ic_x - 10 * sc - #s_str * 8.5 * sc
        local s_ic_w, s_ic_h = 19 * sc, 14 * sc
        local s_ic_x = s_num_x - s_ic_w - 3 * sc
        local s_col = (cons.stims <= 0) and rgba(COL.DANGER, 224) or rgba(COL.WHITE, 226)
        local g_col = (cons.grens <= 0) and rgba(COL.DANGER, 224) or rgba(COL.MUTED, 224)
        cluster_image(cv, plane, sc, 'stim', s_ic_x, cons_y + 0.5 * sc, s_ic_w, s_ic_h, s_col)
        cluster_image(cv, plane, sc, n_slug, g_ic_x, cons_y, g_ic_w, g_ic_h, g_col)
    end
end

local function draw_hud_nums(cv, plane, cluster_w, ws, cons, held_sg, bp_active, sc,
                             show_ball, show_wpn, show_c, s_str, g_str, label)
    if label ~= '' then
        opacity = ST.fade.out.arc_q / 100
        local oy_lbl = ((ws.bg_heat_show and CFG.bg_heat ~= false and 12 or 6) + CFG.arc_radius) * sc
        local lx, ly, lsc = plane.arc_pt(0, oy_lbl)
        local lsz = 10 * lsc
        put_text(cv, label, lx + 1, ly + 1, lsz, rgba(COL.SHADOW, COL.SHADOW[4]), 'center')
        put_text(cv, label, lx, ly, lsz, rgba(COL.WHITE, 215), 'center')
        opacity = ST.fade.out.right_q / 100
    end
    if show_ball then
        if held_sg.name and held_sg.name ~= '' then
            local b_sz = (#held_sg.name > 18) and (13 * sc) or (15 * sc)
            local b_y = 5.5 * sc
            local max_w = cluster_w - 24 * sc
            cluster_text(cv, plane, sc, held_sg.name, 0, b_y, b_sz, rgba(COL.SHADOW, COL.SHADOW[4]), nil, max_w, 1)
            cluster_text(cv, plane, sc, held_sg.name, 0, b_y, b_sz, rgba(COL.WHITE, 242), nil, max_w)
        end
    elseif show_wpn then
        local r_rgb = (ws.alert == 'red' or ws.alert == 'overheat') and COL.DANGER
                   or (ws.alert == 'warn' and COL.WARN)
                   or COL.WHITE
        local m_rgb = ws.mags_low and COL.WARN or COL.MUTED
        local digits = #(ws.rounds_str or '')

        -- Remaining rounds (or heat %)
        cluster_text(cv, plane, sc, ws.rounds_str, 0, 0, 23 * sc, rgba(COL.SHADOW, COL.SHADOW[4]), nil, nil, 1)
        cluster_text(cv, plane, sc, ws.rounds_str, 0, 0, 23 * sc, rgba(r_rgb, 240))

        -- Remaining magazines right of tilted mag icon
        if ws.show_mags and ws.mags_str ~= '' then
            local mx = (digits * 13.5 + 22) * sc
            local my = 6.5 * sc
            cluster_text(cv, plane, sc, ws.mags_str, mx, my, 14 * sc, rgba(COL.SHADOW, COL.SHADOW[4]), nil, nil, 1)
            cluster_text(cv, plane, sc, ws.mags_str, mx, my, 14 * sc, rgba(m_rgb, 226))
        end
    end

    if show_c then
        local cons_y = (bp_active and 53.0 or 45.5) * sc
        local right_x = cluster_w
        local g_num_x = right_x - #g_str * 8.5 * sc
        local g_ic_w = 13 * sc
        local g_ic_x = g_num_x - g_ic_w - 2.5 * sc
        local s_num_x = g_ic_x - 10 * sc - #s_str * 8.5 * sc
        local n_y = cons_y + 0.5 * sc
        local n_sz = 13.5 * sc
        local s_rgb = (cons.stims <= 0) and COL.DANGER or COL.WHITE
        local g_rgb = (cons.grens <= 0) and COL.DANGER or COL.WHITE
        cluster_text(cv, plane, sc, s_str, s_num_x, n_y, n_sz, rgba(COL.SHADOW, COL.SHADOW[4]), nil, nil, 1)
        cluster_text(cv, plane, sc, s_str, s_num_x, n_y, n_sz, rgba(s_rgb, 236))
        cluster_text(cv, plane, sc, g_str, g_num_x, n_y, n_sz, rgba(COL.SHADOW, COL.SHADOW[4]), nil, nil, 1)
        cluster_text(cv, plane, sc, g_str, g_num_x, n_y, n_sz, rgba(g_rgb, 236))
    end
end

local flat_sections = { 'hud_icons', 'hud_nums', 'bp_time', 'sg_icons' }

local function ui_section(merged, prefix, name, key, draw, ...)
    if merged then
        if key ~= '' then draw(merged, ...) end
        return
    end
    local cv = ST.canvases[name]
    if not cv then return end
    if key ~= '' then key = prefix .. key end
    if ST.dedup[name] == key then return end
    if key == '' then
        cv:clear()
    else
        cv:begin()
        draw(cv, ...)
        cv:finish()
    end
    ST.dedup[name] = key
end

local function draw_right_ui(plane, cluster_w, ws, cons, held_sg, bp_active, sc, bp_mob, sg_items, sg_n)
    local merged = plane.active and ST.canvases.sg_time
    if plane.active and not merged then return end
    if merged and not ST.holo_merged then
        for index = 1, #flat_sections do
            local cv = ST.canvases[flat_sections[index]]
            if cv then cv:clear() end
        end
        ST.holo_merged, ST.dedup.holo_ui = true, nil
    elseif not merged and ST.holo_merged then
        ST.canvases.sg_time:clear()
        ST.dedup, ST.holo_merged = {}, false
        ST.dedup.sg_time = ''
    end
    local icons, numbers, show_ball, show_wpn, show_c, s_str, g_str, n_slug, digits, label = hud_keys(plane, ws, cons, held_sg)
    local backpack, txt, tone = bp_time_key(bp_mob)
    local strat, timers = sg_icon_key(sg_items, sg_n), sg_time_key(sg_items, sg_n)
    local prefix = plane.ui_sig .. '|A' .. ST.fade.out.right_q .. (bp_active and '|1|' or '|0|')
    local key
    if merged then
        key = prefix .. icons .. ';' .. numbers .. ';' .. backpack .. ';' .. strat .. ';' .. timers
        if ST.dedup.holo_ui == key then return end
        merged:begin()
    end
    ui_section(merged, prefix, 'hud_icons', icons, draw_hud_icons, plane, cluster_w, ws, cons, held_sg, bp_active, sc,
               show_ball, show_wpn, show_c, s_str, g_str, n_slug, digits)
    ui_section(merged, prefix, 'hud_nums', numbers, draw_hud_nums, plane, cluster_w, ws, cons, held_sg, bp_active, sc,
               show_ball, show_wpn, show_c, s_str, g_str, label)
    ui_section(merged, prefix, 'bp_time', backpack, draw_bp_time, plane, cluster_w, txt, tone, sc)
    ui_section(merged, prefix, 'sg_icons', strat, draw_sg_icons, plane, cluster_w, sg_items, sg_n, sc, bp_active)
    ui_section(merged, prefix, 'sg_time', timers, draw_sg_time, plane, cluster_w, sg_items, sg_n, sc, bp_active)
    if merged then
        merged:finish()
        ST.dedup.holo_ui = key
    end
end

-- ---------------------------------------------------------------- Main Update Loop
local function sync_bp_rate(D, want_hz)
    if want_hz == ST.bp_rate_cur then return end
    if type(D) == 'table' and type(D.set_rate) == 'function' then
        pcall(D.set_rate, 'backpacks', want_hz, RATE_OWNER)
    end
    ST.bp_rate_cur = want_hz
end

local function reset_mission_state()
    ST.blast_error_logged = false
    ST.guard.reset()
    clear_all()
    ST.fade.reset()
    ST.hdr.reset()
    ST.hdr_sig = '0'
    ST.cmp_players, ST.cmp_players_at, ST.cmp_players_good = nil, -99, -99
    sync_bp_rate(rawget(_G, 'HD2Data'), nil)
    ST.stam.reset()
    ST.strat.reset()
    ST.wpn.reset()
    if ST.sup then pcall(ST.sup.reset) end
    if ST.holo then pcall(ST.holo.reset) end
    if ST.field then pcall(ST.field.reset) end
    if ST.veh then
        if type(ST.veh.shutdown) == 'function' then pcall(ST.veh.shutdown) end
        pcall(ST.veh.reset)
    end
    if ST.nade then pcall(ST.nade.reset) end
    if ST.tether then pcall(ST.tether.reset) end
    if ST.tgt then pcall(ST.tgt.reset) end
    if ST.blast then pcall(ST.blast.reset) end
    if ST.cmp then pcall(ST.cmp.reset) end
    if ST.ret then pcall(ST.ret.reset) end
    ST.ent_cache, ST.ent_cache_at, ST.ent_cache_filt = nil, -99, nil
    ST.hp_disp, ST.hp_raw, ST.hp_ghost, ST.hp_ghost_hold = -1, 1, 1, 0
    ST.bp_mob.active = false
    ST.bp_mob.kind = nil
    ST.bp_mob.sh_broken = false
    ST.bp_mob.sh_recharging = false
    ST.bp_mob.sh_up = false
    ST.bp_mob.sh_delay = 0
    ST.bp_mob.sh_delay_max = 0
    ST.bp_mob.hover_prev_fuel = nil
    ST.bp_mob.hover_prev_t = 0
    ST.bp_mob.hover_rate = 1.0
    ST.bp_mob.dog_entity = nil
    ST.bp_mob.dog_kind = nil
    ST.bp_mob.dog_rounds = 0
    ST.bp_mob.dog_cap = 0
    ST.bp_mob.dog_refills = nil
    ST.bp_mob.dog_refills_max = nil
    ST.bp_mob.dog_docked = false
    ST.bp_mob.dog_action = nil
    ST.bp_mob.dog_heat_frac = 0
    ST.bp_mob.dog_heat_locked = false
    ST.cons.valid = false
    ST.cons.nade_slug = 'nadev_g_frag'
end

local function read_hp_frac(me, hp_disp)
    if type(me) == 'table' then
        if me.life == 'dead' then
            ST.hp_raw = 0
            return 0
        end
        if me.health and type(me.health_frac) == 'number' and me.health_frac == me.health_frac then
            ST.hp_raw = clamp(me.health_frac, 0, 1)
            return ST.hp_raw
        end
    end
    if hp_disp >= 0 then return ST.hp_raw end
    return 1
end

local function poll_compass_players(D, now)
    if CFG.cmp_on == false or (CFG.cmp_mates ~= true and CFG.cmp_team_pins ~= true) then
        ST.cmp_players, ST.cmp_players_at, ST.cmp_players_good = nil, -99, -99
        return nil
    end
    if now < ST.cmp_players_at then ST.cmp_players_at, ST.cmp_players_good = -99, -99 end
    if now - ST.cmp_players_at >= 0.099999 and type(D.players) == 'function' then
        ST.cmp_players_at = now
        local ok, list = pcall(D.players, false)
        if ok and type(list) == 'table' then
            ST.cmp_players, ST.cmp_players_good = list, now
        end
    end
    if ST.cmp_players and now - ST.cmp_players_good >= 0.30 then ST.cmp_players = nil end
    return ST.cmp_players
end

local function update_hdr_state(now)
    local SR = rawget(_G, 'stingray')
    ST.hdr.update(type(SR) == 'table' and SR.Application or nil, now, CFG)
    if ST.hdr.out.sig ~= ST.hdr_sig then
        ST.hdr_sig = ST.hdr.out.sig
        clear_all()
    end
end

local function call_blast_frame(now, m, me, bo, live_world)
    local ok, err = pcall(ST.blast.frame, now, m, me, ST.wpn, bo, ST.veh, live_world)
    if not ok and not ST.blast_error_logged then
        ST.blast_error_logged = true
        print('[minimal_hud] blast controller error: ' .. tostring(err))
    end
end

local function frame(dt)
    if not make_canvases() then return end
    local D = rawget(_G, 'HD2Data')
    if type(D) ~= 'table' or type(D.mission) ~= 'function' then return end

    local m = safe_call(D.mission)
    if type(m) ~= 'table' then m = { in_mission = false, now = 0, epoch = 0 } end
    local now = tonumber(m.now) or 0
    ST.last_now = now
    ST.render_t = (ST.render_t or 0) + clamp(dt or 0, 0, 0.1)
    ST.frame_seq = (ST.frame_seq or 0) + 1

    scene_gate(now)
    register_options(now)

    if ST.epoch ~= m.epoch then
        ST.epoch = m.epoch
        ST.mission_at = now
        reset_mission_state()
    end

    if not m.in_mission or not CFG.enabled then
        if ST.win_hidden then set_all_hidden(false) end
        if ST.in_mission or not CFG.enabled then
            ST.in_mission = false
            reset_mission_state()
        end
        return
    end
    if not ST.in_mission then
        ST.in_mission = true
        ST.mission_at = now
    end
    ST.guard.update(D, now, ST.mission_at, CFG.hub_guard ~= false)

    -- ESC / Mod Options / Alt-Tab hide & staggered resume
    window_state(now, dt)
    local want_hide = (CFG.hide_in_menu ~= false) and ST.win_menu
    if want_hide or not ST.win_focused then
        set_all_hidden(true)
        return
    elseif ST.win_hidden then
        set_all_hidden(false)
    end

    local res_age = now - (ST.win_resume_at or -99)
    local settled = now - ST.mission_at >= 2.5
    local eng_ok = ST.sc_ok and settled
    local scr = safe_call(ST.canvases.arc_sh.screen, ST.canvases.arc_sh)
    if type(scr) ~= 'table' or (scr.w or 0) <= 0 then return end

    local sc = clamp(CFG.scale or 1.0, 0.5, 2.0)
    ST.col_n = 0
    update_hdr_state(now)

    local me = safe_call(D.player_ammo)
    local aim = safe_call(D.aim)
    local cons = ST.cons
    local st_n = (type(me) == 'table') and tonumber(me.stims) or nil
    local gr_n = (type(me) == 'table') and tonumber(me.grenades) or nil
    if st_n ~= nil or gr_n ~= nil then
        cons.valid = true
        cons.stims = math.max(0, math.floor((st_n or 0) + 0.5))
        cons.grens = math.max(0, math.floor((gr_n or 0) + 0.5))
    else
        cons.valid = false
    end
    -- Stratagems updated first so Guard Dog loadout (e.g. K-9 exclusion) is known before backpack bar logic
    local sg_items, sg_n = ST.strat.update(D, m, now, CFG.only_loadout_sg ~= false, CFG.show_resupply_sg ~= false)
    local has_k9_sg, has_ammo_dog_sg, has_rover_sg, has_c4_sg, has_supply_sg = false, false, false, false, false
    for i = 1, sg_n do
        local sl = sg_items[i] and sg_items[i].slug
        if sl == 'guard_dog_k_9' then
            has_k9_sg = true
        elseif sl == 'guard_dog' or sl == 'guard_dog_breath' or sl == 'guard_dog_hot_dog' then
            has_ammo_dog_sg = true
        elseif sl == 'guard_dog_rover' then
            has_rover_sg = true
        elseif sl == 'c4_pack' then
            has_c4_sg = true
        elseif sl == 'supply_pack' then
            has_supply_sg = true
        end
    end

    local bp_dep = ST.bp_dep
    bp_dep.active, bp_dep.entity, bp_dep.count, bp_dep.max, bp_dep.fill = false, nil, nil, nil, nil
    bp_dep.pack_kind, bp_dep.pack_tid = nil, nil
    local bp_mob = ST.bp_mob
    bp_mob.active, bp_mob.kind = false, nil
    local wearing_guard_dog = false
    if type(D.backpacks) == 'function' then
        local packs = safe_call(D.backpacks)
        if type(packs) == 'table' then
            for i = 1, #packs do
                local row = packs[i]
                if type(row) == 'table' and row.is_local and type(row.backpack) == 'table' then
                    local b = row.backpack
                    local bt = b.type
                    if bt == 'deposit' then
                        bp_dep.active = true
                        bp_dep.entity = b.entity
                        bp_dep.count = tonumber(b.count)
                        bp_dep.max = tonumber(b.max)
                        bp_dep.fill = tonumber(b.fill)
                    elseif bt == 'shield' or bt == 'directional_shield' then
                        local sh = type(b.shield) == 'table' and b.shield or nil
                        bp_mob.active = true
                        bp_mob.kind = 'shield'
                        bp_mob.sh_broken = (sh ~= nil and sh.broken == true)
                        bp_mob.sh_recharging = (sh ~= nil and sh.recharging == true)
                        bp_mob.sh_up = (sh ~= nil and sh.up == true)
                        local dl = sh and tonumber(sh.delay_left) or nil
                        bp_mob.sh_delay = (dl and finite(dl) and dl > 0) and dl or 0
                        local dmax = sh and tonumber(bp_mob.sh_broken and sh.delay_after_break or sh.delay_after_hit) or 0
                        bp_mob.sh_delay_max = (dmax and finite(dmax) and dmax > 0) and dmax or 0
                        local sv = sh and tonumber(sh.value) or nil
                        local sm = sh and tonumber(sh.max) or nil
                        if bp_mob.sh_broken then
                            if bp_mob.sh_delay > 0 and bp_mob.sh_delay_max > 0 then
                                bp_mob.fill = clamp(1 - bp_mob.sh_delay / bp_mob.sh_delay_max, 0, 1)
                            else
                                bp_mob.fill = 0
                            end
                            bp_mob.low = true
                            bp_mob.ready = false
                        else
                            if sv ~= nil and sm ~= nil and sm > 0 then
                                bp_mob.fill = clamp(sv / sm, 0, 1)
                            else
                                bp_mob.fill = clamp(tonumber(b.fill) or 1, 0, 1)
                            end
                            bp_mob.low = (bp_mob.fill <= 0.25)
                            bp_mob.ready = (bp_mob.fill >= 0.995)
                        end
                        bp_mob.in_use = false
                        bp_mob.thrust = false
                    elseif bt == 'health' then
                        local hv = tonumber(b.health)
                        local hm = tonumber(b.health_max)
                        if (hv ~= nil and hm ~= nil and hm > 0) or tonumber(b.fill) ~= nil then
                            bp_mob.active = true
                            bp_mob.kind = 'shield_hp'
                            bp_mob.fill = (hv ~= nil and hm ~= nil and hm > 0) and clamp(hv / hm, 0, 1) or clamp(tonumber(b.fill) or 1, 0, 1)
                            bp_mob.low = (bp_mob.fill <= 0.25)
                            bp_mob.ready = (bp_mob.fill >= 0.995)
                            bp_mob.in_use = false
                            bp_mob.thrust = false
                        end
                    elseif bt == 'warp_pack' then
                        bp_mob.active = true
                        bp_mob.kind = 'warp'
                        bp_mob.heat_max = tonumber(b.heat_max) or 100
                        bp_mob.heat = clamp(tonumber(b.heat) or 0, 0, bp_mob.heat_max)
                        bp_mob.warn_at = tonumber(b.warn_at)
                        bp_mob.heat_per_warp = tonumber(b.heat_per_warp) or 33
                        local safe_h = (bp_mob.warn_at and bp_mob.warn_at >= 8 and bp_mob.warn_at <= 25) and bp_mob.warn_at or 15
                        local lethal_h = (bp_mob.warn_at and bp_mob.warn_at >= 35 and bp_mob.warn_at <= 60) and bp_mob.warn_at or 45
                        bp_mob.safe_h = safe_h
                        bp_mob.lethal_h = lethal_h
                        local cr = tonumber(b.cooling) or 0
                        if cr <= 0.5 then cr = 6.0 end
                        bp_mob.cooling = cr
                        bp_mob.cool_time = tonumber(b.cool_time) or (bp_mob.heat / cr)
                        bp_mob.safe_time = (bp_mob.heat > safe_h) and ((bp_mob.heat - safe_h) / cr) or 0
                        bp_mob.low = (bp_mob.heat > lethal_h)
                        bp_mob.fill = clamp(1 - bp_mob.heat / math.max(1, bp_mob.heat_max), 0, 1)
                    elseif bt == 'jump_pack' or bt == 'recharge' then
                        bp_mob.active = true
                        bp_mob.kind = 'jump'
                        bp_mob.cd_left = math.max(0, tonumber(b.cooldown_left) or 0)
                        bp_mob.cd_max = math.max(0, tonumber(b.cooldown) or 0)
                        bp_mob.in_use = (b.in_use == true)
                        bp_mob.thrust = false
                        bp_mob.ready = (b.ready == true) or (bp_mob.cd_left <= 0.05)
                        bp_mob.fill = tonumber(b.fill) or (bp_mob.cd_max > 0 and clamp(1 - bp_mob.cd_left / bp_mob.cd_max, 0, 1) or 1)
                    elseif bt == 'hover_pack' then
                        bp_mob.active = true
                        bp_mob.kind = 'hover'
                        bp_mob.in_use = (b.in_use == true)
                        bp_mob.thrust = (b.thrust == true)
                        local fuel = tonumber(b.fuel)
                        local fmax = tonumber(b.fuel_max)
                        bp_mob.cd_max = (fmax and fmax > 0) and fmax or 0
                        local raw_rem = (fuel and fmax and fmax > 0) and math.max(0, fmax - fuel) or 0
                        bp_mob.ready = (b.ready == true) or (raw_rem <= 0.05 and not bp_mob.in_use and not bp_mob.thrust)
                        bp_mob.fill = tonumber(b.fill) or ((fuel and fmax and fmax > 0) and clamp(fuel / fmax, 0, 1) or 1)
                        if fuel ~= nil then
                            if not bp_mob.ready and not bp_mob.in_use and not bp_mob.thrust
                               and bp_mob.hover_prev_fuel ~= nil and now > bp_mob.hover_prev_t + 0.05
                               and fuel > bp_mob.hover_prev_fuel + 0.005 then
                                local inst_rate = (fuel - bp_mob.hover_prev_fuel) / (now - bp_mob.hover_prev_t)
                                bp_mob.hover_rate = clamp(bp_mob.hover_rate * 0.75 + clamp(inst_rate, 0.25, 4.0) * 0.25, 0.25, 4.0)
                            end
                            bp_mob.hover_prev_fuel = fuel
                            bp_mob.hover_prev_t = now
                        end
                        bp_mob.cd_left = (not bp_mob.ready and raw_rem > 0) and (raw_rem / math.max(0.25, bp_mob.hover_rate)) or 0
                    elseif bt == 'guard_dog' then
                        wearing_guard_dog = true
                        local dr = type(b.drone) == 'table' and b.drone or nil
                        local wp = dr and type(dr.weapon) == 'table' and dr.weapon or nil
                        local rf = type(b.refills) == 'table' and b.refills or nil
                        local wh = wp and type(wp.heat) == 'table' and wp.heat or nil
                        local wh_max = wh and (tonumber(wh.max) or tonumber(wh.overheat)) or nil
                        local wh_has_frac = wh and (tonumber(wh.frac) ~= nil or tonumber(wh.temperature) ~= nil or tonumber(wh.value) ~= nil) or false
                        local cap = wp and tonumber(wp.capacity) or nil
                        local rds = wp and tonumber(wp.rounds) or nil
                        local rf_max = rf and tonumber(rf.max) or nil
                        local wp_mmax = wp and tonumber(wp.mags_max) or nil
                        local is_inf = (wp ~= nil) and (wp.ammo_type == 'infinite' or wp.ammo_type == 'none' or wp.ammo_type == 'charge')
                        local has_refills = (rf_max ~= nil and rf_max > 0) or (wp_mmax ~= nil and wp_mmax > 0)
                        -- K-9 (AX/ARC-3) & Laser Rover (AX/LAS-5) do not expose reliable bar telemetry: hide Bar 3 cleanly
                        local own_k9 = (b.owned ~= false) and has_k9_sg and (not has_ammo_dog_sg) and (not has_rover_sg)
                        local own_rover = (b.owned ~= false) and has_rover_sg and (not has_ammo_dog_sg) and (not has_k9_sg) and (not has_refills)
                        local is_heat = ((wp ~= nil) and (wp.ammo_type == 'heat' or (wh_max ~= nil and wh_max > 0) or wh_has_frac))
                            or (own_rover and not is_inf)
                        local has_ammo = (not is_heat) and (not is_inf) and (not own_k9)
                            and (wp ~= nil and cap ~= nil and cap > 1 and rds ~= nil and has_refills)
                        local ent = b.entity
                        local same_ent = (ent ~= nil and ent == bp_mob.dog_entity)
                        if not same_ent then
                            bp_mob.dog_entity = ent
                            bp_mob.dog_kind = nil
                        end
                        if is_heat or own_k9 or is_inf or (not has_refills) then
                            bp_mob.dog_kind = nil
                        elseif has_ammo then
                            bp_mob.dog_kind = 'guard_dog'
                            bp_mob.dog_cap = math.floor(cap + 0.5)
                        end
                        local dk = bp_mob.dog_kind
                        if dk == 'guard_dog' then
                            -- Ballistic / Fire / Gas Guard Dog: live rounds & spare backpack refills
                            bp_mob.active = true
                            bp_mob.kind = 'guard_dog'
                            local d_cap = (cap and cap > 0) and math.floor(cap + 0.5) or (bp_mob.dog_cap or 1)
                            local d_rds = (rds ~= nil) and math.max(0, math.floor(rds + 0.5)) or 0
                            bp_mob.dog_rounds = d_rds
                            bp_mob.dog_cap = d_cap
                            local rc = rf and tonumber(rf.count) or nil
                            if rf_max ~= nil and rf_max > 0 and rc ~= nil then
                                bp_mob.dog_refills = math.max(0, math.floor(rc + 0.5))
                                bp_mob.dog_refills_max = math.floor(rf_max + 0.5)
                            elseif wp and wp_mmax and wp_mmax > 0 and tonumber(wp.mags) then
                                bp_mob.dog_refills = math.max(0, math.floor(tonumber(wp.mags) + 0.5))
                                bp_mob.dog_refills_max = math.floor(wp_mmax + 0.5)
                            else
                                bp_mob.dog_refills = nil
                                bp_mob.dog_refills_max = nil
                            end
                            bp_mob.dog_docked = (dr and dr.docked == true) or false
                            bp_mob.dog_action = dr and dr.action or nil
                            bp_mob.in_use = (bp_mob.dog_action == 'rearm' or bp_mob.dog_action == 'reload')
                            bp_mob.thrust = false
                            bp_mob.fill = tonumber(b.fill) or clamp(d_rds / math.max(1, d_cap), 0, 1)
                            bp_mob.low = (b.low == true) or (bp_mob.fill <= 0.31)
                            bp_mob.ready = (not bp_mob.low) and (d_rds > 0)
                        end
                    end
                end
            end
        end
    end
    local is_dog_active = bp_mob.active and bp_mob.kind == 'guard_dog'
    if not is_dog_active then
        bp_mob.dog_entity = nil
        bp_mob.dog_kind = nil
    end
    -- Synchronize deposit backpacks from frame-rate me.backpack (Bar 3 activation deferred until evaluate() classifies pack_kind)
    if (not wearing_guard_dog) and type(me) == 'table' and type(me.backpack) == 'table' then
        local mc, mm = tonumber(me.backpack.count), tonumber(me.backpack.max)
        if mc ~= nil and mm ~= nil and mm > 0 and (not bp_mob.active or bp_dep.active) then
            bp_dep.active = true
            bp_dep.entity = bp_dep.entity or me.backpack.entity
            bp_dep.count = mc
            bp_dep.max = (bp_dep.max and bp_dep.max > 0) and bp_dep.max or mm
            bp_dep.fill = clamp(mc / math.max(1, bp_dep.max), 0, 1)
        end
    end

    -- Shared field entities snapshot (D.entities v0.7.0) shared by Vehicle HUD fallback & 3D Field Entities HUD
    -- Throttled snapshot (12 Hz) and skipped on foot when 3D Field HUD is off.
    local field_ents = nil
    local want_field = (CFG.field_on ~= false) and (CFG.field_sentry_on ~= false or CFG.field_veh_on ~= false or CFG.field_turret_on ~= false)
    local want_veh_fb = (CFG.veh_on ~= false or CFG.mech_on ~= false)
        and ((ST.veh and type(ST.veh.is_seated) == 'function' and ST.veh.is_seated())
            or (type(me) == 'table' and type(me.weapon) == 'table' and me.weapon.slot == nil))
    if (want_veh_fb or (want_field and ST.guard.out.allow_entities)) and type(D.entities) == 'function' then
        local filt = want_veh_fb and ENT_FILTER_VEH or ((CFG.field_turret_on ~= false) and ENT_FILTER_ALL or ENT_FILTER_FRIENDLY)
        if not want_veh_fb and ST.ent_cache_filt == filt and (now - ST.ent_cache_at) < ST.guard.out.entities_dt then
            field_ents = ST.ent_cache
        else
            field_ents = safe_call(D.entities, filt)
            ST.ent_cache = field_ents
            ST.ent_cache_at = now
            ST.ent_cache_filt = filt
        end
    else
        ST.ent_cache, ST.ent_cache_filt = nil, nil
    end

    -- 0. Auto Grenade / Throwable Icon Detector (v1.8, locks on drop/throw -> 0 us steady state)
    if not ST.nade then
        local SR = rawget(_G, 'stingray')
        local ok_g, mod_g = pcall(require, 'mods/minimal_hud/grenade_id')
        if ok_g and type(mod_g) == 'table' and type(mod_g.new) == 'function' then
            ST.nade_mod = mod_g
            ST.nade = mod_g.new(SR)
        end
    end
    if ST.nade then
        local track_hex = (CFG.target_on ~= false) and (CFG.target_direct_only ~= false)
        local ok_ns, nslug = pcall(ST.nade.step, now, m, me, cons.valid and cons.grens or nil,
            eng_ok and res_age >= 0.16, ST.sc_live and ST.sc_world or nil, CFG.nade_auto_icon ~= false, track_hex)
        if ok_ns and type(nslug) == 'string' and nslug ~= '' then
            cons.nade_slug = nslug
        else
            cons.nade_slug = 'nadev_g_frag'
        end
    end

    -- 1. Evaluate weapon state & classify worn deposit backpack before deciding Bar 3
    local ws = ST.wpn.evaluate(m, me, now, dt, eng_ok and res_age >= 0.08, bp_dep,
        ST.sc_live and ST.sc_world or nil, has_c4_sg, has_supply_sg, settled and res_age >= 0.08)
    ST.cur_wpn_tid = ws and ws.tid or nil

    -- Non-weapon supply packs (B-1 Supply Pack) show Bar 3 cells; weapon/ammo/belt/C4 packs render segmented cells on the curved arc only.
    if not bp_mob.active and bp_dep.active and bp_dep.pack_kind == 'supply'
       and bp_dep.count ~= nil and bp_dep.max ~= nil and bp_dep.max > 0 then
        bp_mob.active = true
        bp_mob.kind = 'deposit'
        bp_mob.dep_cnt = math.max(0, math.floor(bp_dep.count + 0.5))
        bp_mob.dep_max = math.max(1, math.floor(bp_dep.max + 0.5))
        bp_mob.fill = clamp(bp_mob.dep_cnt / bp_mob.dep_max, 0, 1)
        bp_mob.crit = (bp_mob.dep_cnt <= 0 or bp_mob.fill <= 0.16)
        bp_mob.low = (not bp_mob.crit) and ((bp_mob.dep_max <= 6 and bp_mob.dep_cnt <= 1) or bp_mob.fill <= 0.34)
        bp_mob.in_use = false
        bp_mob.thrust = false
    end

    -- Edge-triggered dynamic backpack refresh boost (Data Hub 0.6.5+ / 0.7.0 D.set_rate)
    -- Boosts backpacks to 24 Hz only while wearing active mobility/shield/warp/drone packs; auto-revokes otherwise.
    local want_bp_hz = (CFG.bp_boost_hz ~= false and bp_mob.active and bp_mob.kind ~= 'deposit') and 24 or nil
    sync_bp_rate(D, ST.guard.out.allow_bp_boost and want_bp_hz or nil)

    -- 2. Stamina (safe 4-gate vvhx8ga reader, staggered after resume)
    local stam_st = nil
    if res_age >= 0.12 then
        stam_st = ST.stam.step(now, dt, eng_ok, ST.sc_live, true, m.epoch, me)
    end

    -- 3. Held stratagem ball detector (sg_items already updated above)
    local held_sg = ST.strat.step_held(me, now, CFG.lang)
    ST.fade.step(now, dt, me, aim, ws, stam_st, bp_mob, held_sg, sg_items, sg_n, CFG)
    local fade = ST.fade.out

    local hx, hy, cluster_w = compute_cluster_geom(scr, sc)
    local bp_on = bp_mob.active
    if CFG.holo_3d ~= false and res_age >= 0.16 and not ST.sup then
        local SR = rawget(_G, 'stingray')
        if type(SR) == 'table' then ST.sup = ModSupply3D.new(SR) end
    end
    if ST.sup and ST.sup.begin_frame then ST.sup.begin_frame(ST.frame_seq, ST.render_t) end
    if not ST.holo then ST.holo = ModHolo.new(rawget(_G, 'stingray') or {}) end
    local ho = ST.holo_opts
    ho.enabled, ho.scr, ho.sc = CFG.holo_3d ~= false, scr, sc
    ho.render_t = ST.render_t
    ho.ui_hz_mode = CFG.holo_ui_hz
    ho.hx, ho.hy, ho.w2d, ho.h2d = hx, hy, cluster_w, 128 * sc
    ho.hud_dx, ho.hud_dy, ho.arc_radius = CFG.hud_dx, CFG.hud_dy, CFG.arc_radius
    ho.arc_3d, ho.arc_dy = CFG.holo_arc_3d ~= false, CFG.arc_dy
    ho.tilt_deg, ho.follow_pct, ho.has_pack = CFG.holo_tilt, CFG.holo_follow, bp_on
    ho.riding_veh = (ST.veh and type(ST.veh.is_active) == 'function' and ST.veh.is_active()) or false
    ho.world, ho.load_level = ST.sc_live and ST.sc_world or nil, ST.guard.out.level
    ho.has_camera = ST.sup and ST.sup.has_camera
    ho.project_world = ST.sup and ST.sup.project_world
    ho.get_fov = ST.sup and ST.sup.get_camera_fov
    local plane = ST.holo.step(now, dt, m, me, aim, ho)

    -- 4. Draw low-layer constant-count shape canvases (0 rebuilds)
    if ST.canvases.arc_sh then
        ST.canvases.arc_sh:begin()
        draw_pass(fade.arc, draw_center_arc, ST.canvases.arc_sh, plane, scr, ws, sc, now)
        ST.canvases.arc_sh:finish()
    end

    local hp_frac = read_hp_frac(me, ST.hp_disp)

    if ST.canvases.bars_sh then
        ST.canvases.bars_sh:begin()
        draw_pass(fade.right, draw_bars, ST.canvases.bars_sh, plane, cluster_w, sc, dt, hp_frac, stam_st, bp_mob, now)
        ST.canvases.bars_sh:finish()
    end

    -- 5. Draw high-layer deduped icon & text canvases
    draw_pass(fade.right_q / 100, draw_right_ui, plane, cluster_w, ws, cons, held_sg, bp_on, sc, bp_mob, sg_items, sg_n)

    -- 6. World-space 3D ammo / stim / grenade / resupply markers (top layer = zero cascade)
    if res_age >= 0.18 and ST.canvases.supply then
        if not ST.sup then
            local SR = rawget(_G, 'stingray')
            if type(SR) == 'table' then
                ST.sup = ModSupply3D.new(SR)
                if ST.sup and ST.sup.begin_frame then ST.sup.begin_frame(ST.frame_seq, ST.render_t) end
            end
        end
        if ST.sup then
            local so = ST.sup_opts
            so.cv = ST.canvases.supply
            so.enabled = (CFG.pickup_on ~= false) and ST.guard.out.allow_supply
            so.scene_ok = eng_ok
            so.world = ST.sc_live and ST.sc_world or nil
            so.show_ammo = (CFG.show_ammo ~= false)
            so.range_ammo = CFG.range_ammo
            so.show_stim = (CFG.show_stim ~= false)
            so.range_stim = CFG.range_stim
            so.show_gren = (CFG.show_gren ~= false)
            so.range_gren = CFG.range_gren
            so.show_supply = (CFG.show_supply ~= false)
            so.range_supply = CFG.range_supply
            so.max_items = CFG.pickup_max
            so.hz = (CFG.pickup_hz == 0) and 0 or (CFG.pickup_hz or 30)
            so.render_t = ST.render_t
            ST.sup.step(now, m, me, aim, so, sc)
        end
    end

    -- 7. Mech, Mech Parts & Vehicle Health HUD (v1.1, independently toggleable)
    if res_age >= 0.15 and ST.canvases.veh_sh and ST.canvases.veh_ui then
        if not ST.veh then
            local SR = rawget(_G, 'stingray')
            local ok_m, mod_v = pcall(require, 'mods/minimal_hud/vehicle_hud')
            if ok_m and type(mod_v) == 'table' and type(mod_v.new) == 'function' then
                ST.veh = mod_v.new(SR)
            end
        end
        if ST.veh then
            local vo = ST.veh_opts
            vo.cv_sh = ST.canvases.veh_sh
            vo.cv_ui = ST.canvases.veh_ui
            vo.scr = scr
            vo.sc = sc
            vo.mech_on = (CFG.mech_on ~= false)
            vo.mech_parts_on = (CFG.mech_parts_on ~= false)
            vo.veh_on = (CFG.veh_on ~= false)
            vo.fuel_on = (CFG.veh_fuel_on ~= false)
            vo.seats_on = (CFG.veh_seats_on ~= false)
            vo.tank_ammo_on = (CFG.veh_ammo_on ~= false)
            vo.dx = CFG.veh_dx
            vo.dy = CFG.veh_dy
            vo.lang = CFG.lang
            vo.scene_ok = eng_ok
            vo.world = ST.sc_live and ST.sc_world or nil
            vo.aim = aim
            vo.field_ents = field_ents
            pcall(ST.veh.step, now, dt, m, me, vo)
        end
    end

    -- 7b. World-Space 3D Field Entities HUD (v2.0: Sentries / Emplacements / Parked Vehicles / Hostile Turrets)
    if ST.canvases.field_3d then
        if res_age >= 0.18 and want_field and ST.guard.out.allow_entities then
            if not ST.field then
                local ok_f, mod_f = pcall(require, 'mods/minimal_hud/field_hud')
                if ok_f and type(mod_f) == 'table' and type(mod_f.new) == 'function' then
                    ST.field = mod_f.new()
                end
            end
            if ST.field then
                local fo = ST.field_opts
                fo.cv = ST.canvases.field_3d
                fo.enabled = true
                fo.scr = scr
                fo.lang = CFG.lang
                fo.world = ST.sc_live and ST.sc_world or nil
                fo.project_world = ST.sup and ST.sup.project_world or nil
                fo.show_sentry = (CFG.field_sentry_on ~= false)
                fo.show_veh = (CFG.field_veh_on ~= false)
                fo.show_turret = (CFG.field_turret_on ~= false)
                fo.range_friendly = CFG.field_range
                fo.range_turret = CFG.field_turret_range
                fo.max_items = CFG.field_max
                fo.hz = (ST.guard.out.hz_cap < 2) and 30 or ((CFG.pickup_hz == 0) and 0 or (CFG.pickup_hz or 30))
                fo.render_t = ST.render_t
                fo.riding_veh = (ST.veh and type(ST.veh.is_active) == 'function' and ST.veh.is_active()) or false
                pcall(ST.field.step, now, m, me, aim, field_ents, fo, sc)
            end
        elseif ST.field then
            pcall(ST.field.clear, ST.canvases.field_3d)
        end
    end

    -- 8. 3D Map-Pin Waypoint Tether (v1.8, pure 3D LineObject, independent switch)
    if CFG.tether_on ~= false then
        if eng_ok and res_age >= 0.18 then
            if not ST.tether then
                local SR = rawget(_G, 'stingray')
                local ok_t, mod_t = pcall(require, 'mods/minimal_hud/waypoint_tether')
                if ok_t and type(mod_t) == 'table' and type(mod_t.new) == 'function' then
                    ST.tether = mod_t.new(SR)
                end
            end
            if ST.tether then
                local to = ST.tether_opts
                to.on = true
                to.load_level = ST.guard.out.level
                to.style = CFG.tether_style
                to.color = CFG.tether_color
                to.xray = CFG.tether_xray
                to.ads_fade = (CFG.tether_ads_fade ~= false)
                to.alpha = CFG.tether_alpha
                pcall(ST.tether.step, now, m, me, aim, to, ST.sc_live and ST.sc_world or nil)
            end
        elseif ST.tether then
            pcall(ST.tether.clear)
        end
    elseif ST.tether then
        pcall(ST.tether.clear)
    end

    -- 9. World-Space Minimalist Tiered Enemy Target Health Bar (v1.8 FIX, tracks monster in 3D, per-tier switches)
    if ST.canvases.target then
        if not ST.tgt and CFG.target_on ~= false then
            local SR = rawget(_G, 'stingray')
            local ok_e, mod_e = pcall(require, 'mods/minimal_hud/target_hud')
            if ok_e and type(mod_e) == 'table' and type(mod_e.new) == 'function' then
                ST.tgt = mod_e.new(SR)
            end
        end
        if ST.tgt then
            local eo = ST.tgt_opts
            eo.canvas = ST.canvases.target
            eo.scr = scr
            eo.sc = sc
            eo.lang = CFG.lang
            eo.on = (CFG.target_on ~= false)
            eo.t1 = (CFG.target_t1 == true)
            eo.t2 = (CFG.target_t2 ~= false)
            eo.t3 = (CFG.target_t3 ~= false)
            eo.t4 = (CFG.target_t4 ~= false)
            eo.marks_on = (CFG.target_marks_on ~= false) and ST.guard.out.allow_marks
            eo.zones_on = (CFG.target_zones_on ~= false)
            eo.direct_only = (CFG.target_direct_only ~= false)
            eo.dx = CFG.target_dx
            eo.dy = CFG.target_dy
            eo.aim = aim
            eo.scene_ok = eng_ok
            eo.world = ST.sc_live and ST.sc_world or nil
            eo.load_level = ST.guard.out.level
            eo.project_world = ST.sup and ST.sup.project_world or nil
            eo.is_nade_hex = ST.nade and ST.nade.is_nade_hex or nil
            eo.is_nade_name = ST.nade_mod and ST.nade_mod.is_known_name or nil
            local drawn, reason = pcall(ST.tgt.step, now, dt, m, me, eo)
            if not drawn then
                pcall(ST.tgt.clear, eo.canvas)
                if not ST.tgt_error_logged then
                    ST.tgt_error_logged = true
                    print('[minimal_hud] target HUD error: ' .. tostring(reason))
                end
            end
        end
    end

    -- 10. 3D Ballistic Trajectory Arc & Explosive / Stratagem Blast Radius Preview (v2.2)
    if eng_ok and res_age >= 0.18 and CFG.blast_on ~= false then
        if not ST.blast then
            local SR = rawget(_G, 'stingray')
            local ok_b, mod_b = pcall(require, 'mods/minimal_hud/blast_adapter')
            if ok_b and type(mod_b) == 'table' and type(mod_b.create_controller) == 'function' and type(SR) == 'table' then
                ST.blast = mod_b.create_controller({
                    D = D,
                    wm_catalog = ModWeapon.get_wm_catalog(),
                    World = SR.World,
                    Unit = SR.Unit,
                    LineObject = SR.LineObject,
                    Application = SR.Application,
                    GameSession = SR.GameSession,
                    Network = SR.Network,
                    Vector3 = SR.Vector3,
                    Quaternion = SR.Quaternion,
                    Matrix4x4 = SR.Matrix4x4,
                    Material = SR.Material,
                    Mesh = SR.Mesh,
                    IdString64 = SR.IdString64,
                    Color = SR.Color,
                    Mouse = SR.Mouse,
                    Keyboard = SR.Keyboard,
                })
            end
        end
        if ST.blast then
            local bo = ST.blast_opts
            bo.on = true
            bo.aim = aim
            bo.load_level = ST.guard.out.level
            bo.color = CFG.blast_color
            bo.glow = CFG.blast_glow
            bo.ring_style = CFG.blast_ring_style
            bo.arc_style = CFG.blast_arc_style
            bo.arc_alpha = CFG.blast_arc_alpha
            bo.arc_width = CFG.blast_arc_width
            bo.arc = CFG.blast_arc
            bo.landing = CFG.blast_landing
            bo.blast = CFG.blast_circle
            bo.inner = CFG.blast_inner
            bo.nades = CFG.blast_nades
            bo.nade_blast = CFG.blast_nade_blast
            bo.primary = CFG.blast_primary
            bo.secondary = CFG.blast_secondary
            bo.support_mode = CFG.blast_support_mode
            bo.ball_arc = CFG.blast_ball_arc
            bo.strat = (CFG.blast_strat == true) and ST.guard.out.allow_battle
            bo.hazards = (CFG.blast_hazards == true) and ST.guard.out.allow_battle
            bo.enemy_appearance = CFG.blast_enemy_appearance
            bo.first_person = CFG.blast_first_person
            bo.net_stats = CFG.blast_net_stats
            bo.length = CFG.blast_length
            call_blast_frame(now, m, me, bo, ST.sc_live and ST.sc_world or nil)
        end
    elseif ST.blast then
        if CFG.blast_on == false then
            local bo = ST.blast_opts
            bo.on = false
            call_blast_frame(now, m, me, bo, ST.sc_live and ST.sc_world or nil)
        else
            pcall(ST.blast.clear)
        end
    end

    -- 11. Top Navigation Compass Bar with Primary / Secondary Objectives & Extraction (v2.4)
    if ST.canvases.cmp_sh and ST.canvases.cmp_ui then
        if CFG.cmp_on ~= false then
            if not ST.cmp then
                local SR = rawget(_G, 'stingray')
                local ok_c, mod_c = pcall(require, 'mods/minimal_hud/compass')
                if ok_c and type(mod_c) == 'table' and type(mod_c.new) == 'function' then
                    ST.cmp = mod_c.new(SR)
                end
            end
            if ST.cmp then
                local players = poll_compass_players(D, now)
                local co = ST.cmp_opts
                co.cv_sh = ST.canvases.cmp_sh
                co.cv_ui = ST.canvases.cmp_ui
                co.enabled = true
                co.scr = scr
                co.sc = sc
                co.scene_ok = eng_ok
                co.world = ST.sc_live and ST.sc_world or nil
                co.res_age = res_age
                co.load_level = ST.guard.out.level
                co.aiming = (type(aim) == 'table') and (aim.aiming == true or aim.frozen == true) or false
                co.show_main = (CFG.cmp_main ~= false)
                co.show_side = (CFG.cmp_side ~= false)
                co.ext_mode = CFG.cmp_ext
                co.show_bases = (CFG.cmp_bases ~= false)
                co.show_pins = (CFG.cmp_pins ~= false)
                co.show_mate_pins = (CFG.cmp_mate_pins == true)
                co.show_mates = (CFG.cmp_mates == true)
                co.dir_lang = CFG.cmp_dir_lang
                co.dy = CFG.cmp_dy
                co.width_pct = CFG.cmp_w
                co.deg = CFG.cmp_deg
                co.icon_scale = CFG.cmp_isz
                co.alpha = CFG.cmp_alpha
                co.back_alpha = CFG.cmp_back
                co.ads_fade = (CFG.cmp_ads_fade ~= false)
                co.north = CFG.cmp_north
                co.host_gs = (CFG.cmp_host_gs ~= false)
                pcall(ST.cmp.step, now, m, me, aim, players, co)
            end
        elseif ST.cmp then
            pcall(ST.cmp.clear, ST.canvases.cmp_sh, ST.canvases.cmp_ui)
        end
    end

    -- 12. Native-Style Third-Person / Hipfire In-Game Reticle for Crosshair-Less Sniper Rifles (v2.5)
    if ST.canvases.ret_sh and ST.canvases.ret_ui then
        if CFG.ret_on ~= false then
            if not ST.ret then
                local ok_r, mod_r = pcall(require, 'mods/minimal_hud/sniper_reticle')
                if ok_r and type(mod_r) == 'table' and type(mod_r.new) == 'function' then
                    ST.ret = mod_r.new()
                end
            end
            if ST.ret then
                local ro = ST.ret_opts
                ro.cv_sh = ST.canvases.ret_sh
                ro.cv_ui = ST.canvases.ret_ui
                ro.enabled = true
                ro.scr = scr
                ro.sc = sc
                ro.world = ST.sc_live and ST.sc_world or nil
                ro.get_fov = ST.sup and ST.sup.get_camera_fov or nil
                ro.project_world = ST.sup and ST.sup.project_world or nil
                ro.dt = dt
                ro.riding_veh = (ST.veh and type(ST.veh.is_active) == 'function' and ST.veh.is_active()) or false
                ro.include_marksman = (CFG.ret_marksman == true)
                ro.show_mode = CFG.ret_show_mode
                ro.pos_mode = CFG.ret_pos_mode
                ro.style = CFG.ret_style
                ro.color_mode = CFG.ret_color
                ro.outline_mode = CFG.ret_outline
                ro.size_pct = CFG.ret_scale
                ro.alpha_pct = CFG.ret_alpha
                ro.hide_in_scope = (CFG.ret_hide_scope ~= false)
                local drawn, reason = pcall(ST.ret.step, now, m, me, aim, ws, held_sg, ro)
                if not drawn then
                    pcall(ST.ret.clear, ro.cv_sh, ro.cv_ui)
                    if not ST.ret_error_logged then
                        ST.ret_error_logged = true
                        print('[minimal_hud] reticle error: ' .. tostring(reason))
                    end
                end
            end
        elseif ST.ret then
            pcall(ST.ret.clear, ST.canvases.ret_sh, ST.canvases.ret_ui)
        end
    end
end

local previous_update = update
local previous_shutdown = shutdown

local my_update
my_update = function(dt, ...)
    local ok, err = pcall(frame, dt)
    if not ok and not ST.err_logged then
        ST.err_logged = true
        print('[minimal_hud] frame error: ' .. tostring(err))
    end
    if type(previous_update) == 'function' then return previous_update(dt, ...) end
end

update = my_update
shutdown = function(...)
    ST.blast_error_logged = false
    ST.guard.reset()
    ST.fade.reset()
    ST.hdr.reset()
    ST.hdr_sig = '0'
    ST.cmp_players, ST.cmp_players_at, ST.cmp_players_good = nil, -99, -99
    sync_bp_rate(rawget(_G, 'HD2Data'), nil)
    if ST.sup then pcall(ST.sup.reset) end
    if ST.holo then pcall(ST.holo.reset) end
    if ST.field then pcall(ST.field.reset) end
    if ST.veh then
        if type(ST.veh.shutdown) == 'function' then pcall(ST.veh.shutdown) end
        pcall(ST.veh.reset)
    end
    if ST.nade then pcall(ST.nade.shutdown) end
    if ST.tether then pcall(ST.tether.shutdown) end
    if ST.tgt then pcall(ST.tgt.shutdown) end
    if ST.blast then pcall(ST.blast.shutdown) end
    if ST.cmp then
        pcall(ST.cmp.clear, ST.canvases.cmp_sh, ST.canvases.cmp_ui)
        pcall(ST.cmp.reset)
    end
    if ST.ret then
        pcall(ST.ret.clear, ST.canvases.ret_sh, ST.canvases.ret_ui)
        pcall(ST.ret.reset)
    end
    for _, cv in pairs(ST.canvases) do pcall(cv.destroy, cv) end
    ST.canvases = {}
    ST.gui = nil
    if update == my_update then update = previous_update end
    if type(previous_shutdown) == 'function' then return previous_shutdown(...) end
end

print('[' .. VERSION .. '] loaded')
