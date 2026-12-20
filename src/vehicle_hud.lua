-- Minimal Tactical HUD v1.8 — Minimalist Mech, Mech Parts, Fuel, Tank Ammo & Vehicle Seat HUD Reader/Renderer
-- Safe dual-gated GameSession + Network.object_info reader; constant-rect shape canvas + deduped UI canvas.
local M = {}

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
    local ok, v
    if d ~= nil then
        ok, v = pcall(fn, a, b, c, d)
    elseif c ~= nil then
        ok, v = pcall(fn, a, b, c)
    elseif b ~= nil then
        ok, v = pcall(fn, a, b)
    elseif a ~= nil then
        ok, v = pcall(fn, a)
    else
        ok, v = pcall(fn)
    end
    if ok then return v end
    return nil
end

local function safe_call3(fn, a, b)
    if type(fn) ~= 'function' then return nil end
    local ok, x, y, z
    if b ~= nil then
        ok, x, y, z = pcall(fn, a, b)
    elseif a ~= nil then
        ok, x, y, z = pcall(fn, a)
    else
        ok, x, y, z = pcall(fn)
    end
    if ok then return x, y, z end
    return nil
end

local function fn_of(api, name)
    if api == nil then return nil end
    local ok, fn = pcall(function() return api[name] end)
    if ok and type(fn) == 'function' then return fn end
    return nil
end

local function norm_fid(v)
    if type(v) == 'number' then
        v = string.format('%x', v % 4294967296)
    elseif type(v) ~= 'string' and v ~= nil then
        v = tostring(v)
    end
    if type(v) ~= 'string' then return nil end
    return v:lower():gsub('^0x', ''):gsub('^0+', '')
end

local MECH_TYPES = {
    { id = 'ff3cf8d8', names = { 'oxqa86c' }, slug = 'patriot_exosuit',     zh = 'EXO-45 爱国者', en = 'EXO-45 PATRIOT' },
    { id = '5c957a4f', names = { 'sc209a'  }, slug = 'emancipator_exosuit', zh = 'EXO-49 解放者', en = 'EXO-49 EMANCIPATOR' },
    { id = 'd4398a6d', names = { 'yhia2xc' }, slug = 'lumberer_exosuit',    zh = 'EXO 伐木工',    en = 'EXO LUMBERER' },
    { id = '2c0c01f7', names = { 'thovzda' }, slug = 'breakthrough_exosuit',zh = 'EXO 破阵者',    en = 'EXO BREAKTHROUGH' },
}

local VEH_TYPES = {
    { id = '34e1bc3a', names = { 'lcrjw4a', 'MJAkcNku' }, kind = 'frv',   slug = 'fast_recon_vehicle', zh = 'M-102 侦察车',     en = 'M-102 FRV',        seats = { 8, 16, 1, 2, 4 } },
    { id = '388b859b', names = { 'cozbx0a' },             kind = 'frv',   slug = 'fast_recon_vehicle', zh = 'M-102 超级地球车', en = 'M-102 SE FRV',     seats = { 8, 16, 1, 2, 4 } },
    { id = '96cb35d7', names = { 'qp_xmbb' },             kind = 'frv',   slug = 'supply_frv',         zh = 'M-103 补给车',     en = 'M-103 SUPPLY FRV', seats = { 8, 16, 1, 2 } },
    { id = '5e95439c', names = { 'm_lpruc' },             kind = 'frv',   slug = 'incinerator_frv',    zh = 'M-104 焚化车',     en = 'M-104 FLAMER FRV', seats = { 2, 4, 1 } },
    { id = 'f439bdce', names = { 'uo1re8c' },             kind = 'gater', slug = 'bastion_mk_xvi',     zh = 'GATER 钻探车',     en = 'GATER RIG' },
    { id = '0dff968f', names = { 'ped7xtd' },             kind = 'gater', slug = 'bastion_mk_xvi',     zh = 'GATER 钻探车',     en = 'GATER RIG' },
}

local TANK_NAMES = { 'gy7kqp', 'rHVbvgIu', 'fZwFCDKT' }
local SHUTTLE_NAMES = { 'ama9sqi', 'k477i5a', 'dtmgy_d', 'aup5eiw', 'bosz5e5', 'cdx3go0', '2amgf9d' }
local EMPLACEMENT_NAMES = { '9ce82ac5', 'z2j6__c', 'lp5jqga', 'bf0m9l', 'fde8ab3d', '17db8107' }

-- Ground-truth 64-bit world unit resource hashes for FRVs & Tanks (gives exact 3D unit position even when field 64.25 == 32767)
local WORLD_VEH_KINDS = {
    { hex = 'cc21c7ffd3ebefb9', cat = 'veh',  slug = 'fast_recon_vehicle', prof_i = 1 },
    { hex = 'e9cd1d0d118886af', cat = 'veh',  slug = 'fast_recon_vehicle', prof_i = 2 },
    { hex = '9b2140378640432e', cat = 'veh',  slug = 'supply_frv',         prof_i = 3 },
    { hex = '2d85bfe3d8717fe5', cat = 'veh',  slug = 'incinerator_frv',    prof_i = 4 },
    { hex = '0df7e312f561f8b9', cat = 'veh',  slug = 'incinerator_frv',    prof_i = 4 },
    { hex = '16474112801385b6', cat = 'tank', slug = 'bastion_mk_xvi',     prof_i = nil },
    { hex = 'b0c9faf4af8903f9', cat = 'tank', slug = 'bastion_mk_xvi',     prof_i = nil },
}

-- HD2Data entity type hashes for FRV variants (live engine health fallback when GameSession omits FRV HP, e.g. M-103 Supply FRV)
local HUB_VEH_SLUGS = {
    ['9B2140378640432E'] = 'supply_frv',
    ['CC21C7FFD3EBEFB9'] = 'fast_recon_vehicle',
    ['E9CD1D0D118886AF'] = 'fast_recon_vehicle',
    ['2D85BFE3D8717FE5'] = 'incinerator_frv',
    ['0DF7E312F561F8B9'] = 'incinerator_frv',
}

local WANTED_HASHES = {
    health     = 'cb0453ea',
    max_health = '9ddf0683',
    fuel       = 'd9810f60',
    zone       = '9d550ad3',
    carry      = '788b9753',
    operator   = '6fa852e3',
    flag_a     = '4441caf8',
    flag_b     = 'a09ccd0a',
    motion     = 'd49efb40',
    avatar     = 'f27c68e',
    position   = '8bbeb160',
}

local COL = {
    INVIS  = { 0, 0, 0, 0 },
    SHADOW = { 10, 12, 16, 120 },
    WHITE  = { 234, 238, 242 },
    MUTED  = { 192, 200, 208 },
    TRACK  = { 150, 158, 166 },
    WARN   = { 242, 178, 72 },
    DANGER = { 236, 78, 72 },
    GHOST  = { 245, 165, 150 },
}

function M.new(E)
    local N  = type(E) == 'table' and E.Network or nil
    local G  = type(E) == 'table' and E.GameSession or nil
    local W  = type(E) == 'table' and E.World or nil
    local U  = type(E) == 'table' and E.Unit or nil
    local US = type(E) == 'table' and E.UnitSynchronizer or nil
    local V3 = type(E) == 'table' and E.Vector3 or nil
    local ID64 = type(E) == 'table' and E.IdString64 or nil
    local fn_sess    = fn_of(N, 'game_session')
    local fn_peer    = fn_of(N, 'peer_id')
    local fn_objinfo = fn_of(N, 'object_info')
    local fn_insess  = fn_of(G, 'in_session')
    local fn_exists  = fn_of(G, 'game_object_exists')
    local fn_istype  = fn_of(G, 'game_object_is_type')
    local fn_field   = fn_of(G, 'game_object_field')
    local fn_batched = fn_of(G, 'game_object_field_batched')
    local fn_owned   = fn_of(G, 'objects_owned_by')
    local fn_sync    = fn_of(G, 'unit_synchronizer')
    local fn_id2u    = fn_of(US, 'game_object_id_to_unit')
    local fn_w_ubr   = fn_of(W, 'units_by_resource')
    local fn_id_hex  = fn_of(ID64, 'from_hex')
    local fn_u_alive = fn_of(U, 'alive')
    local fn_u_nsgi  = fn_of(U, 'num_scene_graph_items')
    local fn_u_wpos  = fn_of(U, 'world_position')
    local fn_v3_el   = fn_of(V3, 'to_elements')
    local fn_v3_x    = fn_of(V3, 'x')
    local fn_v3_y    = fn_of(V3, 'y')
    local fn_v3_z    = fn_of(V3, 'z')

    local st = {
        ep = nil,
        schemas = {},
        av_player = nil,
        av_goid = nil,
        av_next = 0,
        owned = {},
        owned_set = {},
        owned_next = 0,
        obj_prof = {},
        obj_queue = {},
        obj_retry = {},
        arm_cache = {},
        was_seated = false,
        board_at = 0,
        unseated_ref = nil,
        foot_x = nil,
        foot_y = nil,
        foot_z = nil,
        foot_next = 0,
        bound_id = nil,
        bound_cat = nil,
        bound_prof = nil,
        bound_tname = nil,
        bound_hull = nil,
        read_next = 0,
        -- Live state
        active = false,
        kind = nil,
        slug = 'patriot_exosuit',
        title = '',
        hp = nil,
        hp_max = nil,
        hp_frac = nil,
        fuel = nil,
        fuel_top = 100,
        fuel_frac = nil,
        main_ammo = nil,
        main_ch = nil,
        mg_ammo = nil,
        seat_count = 0,
        seat_occ = 0,
        seat_mask = nil,
        seat_bits = { 0, 0, 0, 0, 0 },
        zone_damaged = false,
        arms_mech = nil,
        arms_next = 0,
        arm_l = { active = false, goid = nil, hp_i = nil, hp = 800, top = 800, frac = 1, gone = false },
        arm_r = { active = false, goid = nil, hp_i = nil, hp = 800, top = 800, frac = 1, gone = false },
        hub_veh = {},
        hub_subs = nil,
        -- Smoothing & dedup
        disp_hp = -1,
        ghost_hp = -1,
        ghost_hold = 0,
        shown_sh = false,
        ui_key = '',
        err_logged = false,
    }

    local col_pool, col_n = {}, 0
    local opt_img = { color = { 234, 238, 242, 238 } }
    local opt_txt = { size = 12, color = { 234, 238, 242, 238 }, align = 'left' }

    local function rgba(rgb, a)
        col_n = col_n + 1
        local c = col_pool[col_n]
        if not c then c = { 0, 0, 0, 0 }; col_pool[col_n] = c end
        c[1], c[2], c[3], c[4] = rgb[1], rgb[2], rgb[3], clamp(math.floor(a + 0.5), 0, 255)
        return c
    end

    local function set_img_opt(rgb, a)
        local c = opt_img.color
        c[1], c[2], c[3], c[4] = rgb[1], rgb[2], rgb[3], clamp(math.floor(a + 0.5), 0, 255)
        return opt_img
    end

    local function set_txt_opt(sz, rgb, a, align)
        opt_txt.size = sz
        opt_txt.align = align or 'left'
        local c = opt_txt.color
        c[1], c[2], c[3], c[4] = rgb[1], rgb[2], rgb[3], clamp(math.floor(a + 0.5), 0, 255)
        return opt_txt
    end

    local function reset_arm(ad)
        ad.active, ad.goid, ad.hp_i = false, nil, nil
        ad.hp, ad.top, ad.frac, ad.gone = 800, 800, 1, false
    end

    local function reset_mission(ep)
        st.ep = ep
        st.schemas = {}
        st.av_player = nil
        st.av_goid = nil
        st.av_next = 0
        st.owned = {}
        st.owned_set = {}
        st.owned_next = 0
        st.obj_prof = {}
        st.obj_queue = {}
        st.obj_retry = {}
        st.arm_cache = {}
        st.was_seated = false
        st.board_at = 0
        st.unseated_ref = nil
        st.foot_x, st.foot_y, st.foot_z, st.foot_next = nil, nil, nil, 0
        st.wv_units, st.wv_next, st.wv_world = nil, 0, nil
        st.bound_id = nil
        st.bound_key = nil
        st.bound_cat = nil
        st.bound_prof = nil
        st.bound_tname = nil
        st.bound_hull = nil
        st.read_next = 0
        st.active = false
        st.kind = nil
        st.hp = nil
        st.hp_max = nil
        st.hp_frac = nil
        st.fuel = nil
        st.fuel_top = 100
        st.fuel_frac = nil
        st.main_ammo = nil
        st.main_ch = nil
        st.mg_ammo = nil
        st.seat_count = 0
        st.seat_occ = 0
        st.seat_mask = nil
        st.zone_damaged = false
        st.arms_mech = nil
        st.arms_next = 0
        reset_arm(st.arm_l)
        reset_arm(st.arm_r)
        st.hub_veh = {}
        st.disp_hp = -1
        st.ghost_hp = -1
        st.ghost_hold = 0
        st.shown_sh = false
        st.ui_key = ''
    end

    local function clear(cv_sh, cv_ui)
        if st.shown_sh and cv_sh then safe_call(cv_sh.clear, cv_sh) end
        if st.ui_key ~= '' and cv_ui then safe_call(cv_ui.clear, cv_ui) end
        st.shown_sh = false
        st.ui_key = ''
    end

    local function reset()
        reset_mission(nil)
    end

    local function unsubscribe_hub()
        if st.hub_subs then
            for i = 1, #st.hub_subs do
                local sub = st.hub_subs[i]
                if sub and type(sub.unsubscribe) == 'function' then pcall(sub.unsubscribe, sub) end
            end
            st.hub_subs = nil
        end
    end

    local function ensure_hub_subs()
        if st.hub_subs then return end
        local D = rawget(_G, 'HD2Data')
        if type(D) ~= 'table' or type(D.on) ~= 'function' then return end
        local function read_ev_pos(ev)
            local ent = type(ev) == 'table' and ev.entity or nil
            if type(ent) == 'table' and type(ent.position) == 'function' then
                local p = safe_call(ent.position, ent)
                if type(p) == 'table' and finite(p.x) and finite(p.y) and finite(p.z) then
                    return p.x, p.y, p.z
                end
            end
            return nil
        end
        local s_sp = safe_call(D.on, 'entity_spawned', function(ev)
            if type(ev) ~= 'table' or not ev.entity_id or not ev.type then return end
            local slug = HUB_VEH_SLUGS[string.upper(tostring(ev.type))]
            if not slug then return end
            local ent = ev.entity
            local mx = (type(ent) == 'table' and type(ent.max_health) == 'function') and safe_call(ent.max_health, ent) or nil
            local x, y, z = read_ev_pos(ev)
            st.hub_veh[ev.entity_id] = {
                eid = ev.entity_id, slug = slug,
                net_id = ev.network_id, unit_id = ev.unit_id,
                hp = (finite(mx) and mx > 0) and mx or nil,
                max = (finite(mx) and mx > 0) and mx or nil,
                x = x, y = y, z = z, dead = false,
            }
        end, { owner = 'mods/minimal_hud/vehicle_hud', id = 'veh_spawn' })
        local s_dm = safe_call(D.on, 'entity_damaged', function(ev)
            if type(ev) ~= 'table' or not ev.entity_id or not ev.type then return end
            local slug = HUB_VEH_SLUGS[string.upper(tostring(ev.type))]
            if not slug then return end
            local rec = st.hub_veh[ev.entity_id]
            if not rec then
                rec = { eid = ev.entity_id, slug = slug }
                st.hub_veh[ev.entity_id] = rec
            end
            if finite(ev.health) then rec.hp = ev.health end
            local ent = ev.entity
            local mx = finite(ev.max_health) and ev.max_health
                or ((type(ent) == 'table' and type(ent.max_health) == 'function') and safe_call(ent.max_health, ent) or nil)
            if finite(mx) and mx > 0 then rec.max = mx end
            if ev.network_id then rec.net_id = ev.network_id end
            if ev.unit_id then rec.unit_id = ev.unit_id end
            local x, y, z = read_ev_pos(ev)
            if x then rec.x, rec.y, rec.z = x, y, z end
            rec.dead = false
        end, { owner = 'mods/minimal_hud/vehicle_hud', id = 'veh_dmg' })
        local s_di = safe_call(D.on, 'entity_died', function(ev)
            local rec = type(ev) == 'table' and ev.entity_id and st.hub_veh[ev.entity_id] or nil
            if rec then rec.hp = 0; rec.dead = true end
        end, { owner = 'mods/minimal_hud/vehicle_hud', id = 'veh_die' })
        st.hub_subs = { s_sp, s_dm, s_di }
    end

    local function find_hub_veh_hp(slug, net_id, vx, vy, vz)
        if net_id ~= nil then
            for _, rec in pairs(st.hub_veh) do
                if rec.net_id == net_id and finite(rec.hp) then
                    return rec.hp, rec.max
                end
            end
        end
        local best, best_d, n_slug, only = nil, 1e9, 0, nil
        for _, rec in pairs(st.hub_veh) do
            if rec.slug == slug and finite(rec.hp) and not rec.dead then
                n_slug = n_slug + 1
                only = rec
                if vx and rec.x then
                    local dx, dy, dz = vx - rec.x, vy - rec.y, vz - rec.z
                    local d = math.sqrt(dx * dx + dy * dy + dz * dz)
                    if d < best_d then best, best_d = rec, d end
                end
            end
        end
        if best and best_d <= 12.0 then return best.hp, best.max end
        if n_slug == 1 and only then return only.hp, only.max end
        if best then return best.hp, best.max end
        return nil, nil
    end

    local function get_schema(tname)
        if not tname or not fn_objinfo then return nil end
        local cached = st.schemas[tname]
        if cached ~= nil then return cached ~= false and cached or nil end
        local info = safe_call(fn_objinfo, tname)
        if type(info) ~= 'table' or type(info.fields) ~= 'table' then return nil end
        local by_hash = {}
        for _, r in pairs(info.fields) do
            if type(r) == 'table' then
                local fid = norm_fid(r.id)
                local fname = (type(r.name) == 'string' and r.name ~= '') and r.name or nil
                if fid and fname then
                    by_hash[fid] = fname
                elseif fid then
                    by_hash[fid] = true
                end
            end
        end
        local map = {}
        for role, hash in pairs(WANTED_HASHES) do
            local v = by_hash[hash:lower():gsub('^0+', '')]
            if type(v) == 'string' then
                map[role] = v
            elseif v == true then
                if role == 'health' or role == 'max_health' or role == 'fuel' then
                    map[role] = role
                elseif role == 'zone' then
                    map[role] = 'zone_health'
                elseif role == 'carry' then
                    map[role] = 'n5jmvf'
                elseif role == 'avatar' then
                    map[role] = 'u4d1h9a'
                elseif role == 'flag_a' then
                    map[role] = 'm0pod6f'
                elseif role == 'flag_b' then
                    map[role] = 'lhixsu'
                elseif role == 'operator' then
                    map[role] = 'lnj1mv'
                elseif role == 'motion' then
                    map[role] = 'motion_enabled'
                elseif role == 'position' then
                    map[role] = 'position'
                end
            end
        end
        local rec = { ok = true, map = map }
        st.schemas[tname] = rec
        return rec
    end

    local function read_typed(sess, id, tname, role)
        local sc = get_schema(tname)
        local fn = sc and sc.map[role]
        if not fn then return nil end
        if safe_call(fn_exists, sess, id) ~= true then return nil end
        if safe_call(fn_istype, sess, id, tname) ~= true then return nil end
        return safe_call(fn_field, sess, id, fn)
    end

    local function read_batch_safe(sess, id, tname)
        if not fn_batched or not id then return nil end
        if safe_call(fn_exists, sess, id) ~= true then return nil end
        if tname and safe_call(fn_istype, sess, id, tname) ~= true then return nil end
        return safe_call(fn_batched, sess, id, {})
    end

    local function vnum_int(v, hi)
        return type(v) == 'number' and v >= 0 and v <= hi and v == math.floor(v)
    end

    local function hull_ok(f)
        return type(f) == 'table' and type(f[15]) == 'number'
           and math.abs(f[15] - 8000) < 0.01
           and type(f[30]) == 'number' and f[30] >= 0 and f[30] <= f[15]
    end

    local function v3_xyz(p)
        if p == nil then return nil end
        local tp = type(p)
        if tp == 'table' then
            local x, y, z = p.x, p.y, p.z
            if finite(x) and finite(y) and finite(z) then return x, y, z end
            return nil
        end
        if tp ~= 'userdata' then return nil end
        local x, y, z
        if fn_v3_el then x, y, z = safe_call3(fn_v3_el, p) end
        if not finite(x) and fn_v3_x and fn_v3_y and fn_v3_z then
            x = safe_call(fn_v3_x, p); y = safe_call(fn_v3_y, p); z = safe_call(fn_v3_z, p)
        end
        if finite(x) and finite(y) and finite(z) and math.abs(x) < 4000 and math.abs(y) < 4000 then
            return x, y, z
        end
        return nil
    end

    local function dist3(x1, y1, z1, x2, y2, z2)
        local dx, dy, dz = x1 - x2, y1 - y2, z1 - z2
        return math.sqrt(dx * dx + dy * dy + dz * dz)
    end

    local function obj_pos(sess, id, tname)
        if not id or safe_call(fn_exists, sess, id) ~= true then return nil end
        if tname then
            local p = read_typed(sess, id, tname, 'position')
            local x, y, z = v3_xyz(p)
            if x and (math.abs(x) + math.abs(y) > 0.5) then return x, y, z end
        end
        if fn_sync and fn_id2u and fn_u_alive and fn_u_wpos then
            local sy = safe_call(fn_sync, sess)
            local u = sy and safe_call(fn_id2u, sy, id)
            if u and safe_call(fn_u_alive, u) == true then
                local ns = fn_u_nsgi and safe_call(fn_u_nsgi, u) or 1
                if finite(ns) and ns >= 1 then
                    local x, y, z = v3_xyz(safe_call(fn_u_wpos, u, 1))
                    if not x then x, y, z = v3_xyz(safe_call(fn_u_wpos, u, 0)) end
                    if x and (math.abs(x) + math.abs(y) > 0.5) then return x, y, z end
                end
            end
        end
        local bf = read_batch_safe(sess, id, tname)
        if type(bf) == 'table' then
            local lim = math.min(68, #bf)
            for i = 1, lim do
                local v = bf[i]
                if type(v) == 'userdata' then
                    local x, y, z = v3_xyz(v)
                    if x and (x * x + y * y + z * z) > 2.0 then
                        return x, y, z
                    end
                end
            end
        end
        return nil
    end

    local function unit_xyz(u)
        if not u or safe_call(fn_u_alive, u) ~= true then return nil end
        local ns = fn_u_nsgi and safe_call(fn_u_nsgi, u) or 1
        if not (finite(ns) and ns >= 1) then return nil end
        local x, y, z = v3_xyz(safe_call(fn_u_wpos, u, 1))
        if not x then x, y, z = v3_xyz(safe_call(fn_u_wpos, u, 0)) end
        if x and (math.abs(x) + math.abs(y) > 0.5) then return x, y, z end
        return nil
    end

    -- Avatar's live unit position (the Helldiver unit is attached to the seat it sits in)
    local function avatar_unit_pos(sess, av)
        if not (av and fn_sync and fn_id2u and fn_u_alive and fn_u_wpos) then return nil end
        if safe_call(fn_exists, sess, av) ~= true then return nil end
        local sy = safe_call(fn_sync, sess)
        local u = sy and safe_call(fn_id2u, sy, av)
        return unit_xyz(u)
    end

    -- Horizontal distance (stingray: z up) with vertical gate; mech cockpit sits right above the mech root
    local function hdist(x1, y1, z1, x2, y2, z2)
        if not (x1 and x2) then return nil end
        if math.abs(z1 - z2) > 5.0 then return 1e9 end
        local dx, dy = x1 - x2, y1 - y2
        return math.sqrt(dx * dx + dy * dy)
    end

    -- Cached world-unit list of FRVs/Tanks (rescanned once a second); positions re-read on every poll
    local function nearest_world_veh(world, now, px, py, pz)
        if not (world and px and fn_w_ubr and fn_id_hex and fn_u_alive and fn_u_wpos) then return nil end
        if st.wv_world ~= world or not st.wv_units or now >= (st.wv_next or 0) then
            st.wv_world = world
            st.wv_next = now + 1.0
            local list = {}
            for i = 1, #WORLD_VEH_KINDS do
                local vk = WORLD_VEH_KINDS[i]
                local id_obj = safe_call(fn_id_hex, vk.hex)
                if id_obj ~= nil then
                    local us = safe_call(fn_w_ubr, world, id_obj)
                    if type(us) == 'table' then
                        for j = 1, #us do
                            if us[j] then list[#list + 1] = { u = us[j], vk = vk } end
                        end
                    end
                end
            end
            st.wv_units = list
        end
        local best = nil
        local list = st.wv_units
        for i = 1, #list do
            local it = list[i]
            local x, y, z = unit_xyz(it.u)
            if x then
                local d = hdist(px, py, pz, x, y, z)
                if d and (not best or d < best.d) then
                    best = { vk = it.vk, x = x, y = y, z = z, d = d }
                end
            end
        end
        return best
    end

    local function resolve_avatar(sess, now)
        if st.av_player and safe_call(fn_exists, sess, st.av_player) == true
           and safe_call(fn_istype, sess, st.av_player, 'un6y1d') == true then
            local a_id = read_typed(sess, st.av_player, 'un6y1d', 'avatar')
            if a_id and safe_call(fn_exists, sess, a_id) == true
               and safe_call(fn_istype, sess, a_id, 'vvhx8ga') == true then
                st.av_goid = a_id
                return a_id
            end
        end
        if now < st.av_next then return nil end
        st.av_next = now + 0.35
        local peer = safe_call(fn_peer)
        if peer == nil or not fn_owned then return nil end
        local owned = safe_call(fn_owned, sess, peer)
        if type(owned) ~= 'table' then return nil end
        for _, id in pairs(owned) do
            if safe_call(fn_exists, sess, id) == true and safe_call(fn_istype, sess, id, 'un6y1d') == true then
                local a_id = read_typed(sess, id, 'un6y1d', 'avatar')
                if a_id and safe_call(fn_exists, sess, a_id) == true
                   and safe_call(fn_istype, sess, a_id, 'vvhx8ga') == true then
                    st.av_player = id
                    st.av_goid = a_id
                    return a_id
                end
            end
        end
        st.av_goid = nil
        return nil
    end

    local function update_owned_roster(sess, now)
        if now >= st.owned_next then
            st.owned_next = now + 0.50
            local peer = safe_call(fn_peer)
            local raw_list = (peer ~= nil and fn_owned) and safe_call(fn_owned, sess, peer) or nil
            if type(raw_list) == 'table' then
                local next_list, next_set, q = {}, {}, {}
                for _, id in pairs(raw_list) do
                    if finite(id) and id >= 0 and id < 32767 and id == math.floor(id) and not next_set[id] then
                        next_set[id] = true
                        next_list[#next_list + 1] = id
                        if st.obj_prof[id] == nil and (not st.obj_retry[id] or now >= st.obj_retry[id]) then
                            q[#q + 1] = id
                        end
                    end
                end
                for id in pairs(st.obj_prof) do
                    if not next_set[id] then
                        st.obj_prof[id] = nil
                        st.obj_retry[id] = nil
                    end
                end
                st.owned = next_list
                st.owned_set = next_set
                st.obj_queue = q
            end
        end
        local obj_budget = 4
        while obj_budget > 0 and #st.obj_queue > 0 do
            local id = st.obj_queue[#st.obj_queue]
            st.obj_queue[#st.obj_queue] = nil
            obj_budget = obj_budget - 1
            if st.obj_prof[id] == nil and safe_call(fn_exists, sess, id) == true then
                local found = false
                for i = 1, #MECH_TYPES do
                    local m = MECH_TYPES[i]
                    for j = 1, #m.names do
                        if safe_call(fn_istype, sess, id, m.names[j]) == true then
                            found = { cat = 'mech', prof = m, tname = m.names[j] }
                            break
                        end
                    end
                    if found then break end
                end
                if not found then
                    for i = 1, #VEH_TYPES do
                        local v = VEH_TYPES[i]
                        for j = 1, #v.names do
                            if safe_call(fn_istype, sess, id, v.names[j]) == true then
                                found = { cat = 'veh', prof = v, tname = v.names[j] }
                                break
                            end
                        end
                        if found then break end
                    end
                end
                if found then
                    st.obj_prof[id] = found
                else
                    st.obj_prof[id] = false
                end
            end
        end
    end

    local function classify_ref(sess, ref)
        if not (finite(ref) and ref > 0 and ref < 32767 and ref == math.floor(ref)) then return nil end
        if safe_call(fn_exists, sess, ref) ~= true then return nil end
        if st.obj_prof[ref] and st.obj_prof[ref] ~= false then return st.obj_prof[ref] end
        for i = 1, #SHUTTLE_NAMES do
            if safe_call(fn_istype, sess, ref, SHUTTLE_NAMES[i]) == true then return { cat = 'shuttle' } end
        end
        for i = 1, #EMPLACEMENT_NAMES do
            if safe_call(fn_istype, sess, ref, EMPLACEMENT_NAMES[i]) == true then return { cat = 'emp' } end
        end
        for i = 1, #MECH_TYPES do
            local m = MECH_TYPES[i]
            for j = 1, #m.names do
                if safe_call(fn_istype, sess, ref, m.names[j]) == true then
                    return { cat = 'mech', prof = m, tname = m.names[j] }
                end
            end
        end
        for i = 1, #VEH_TYPES do
            local v = VEH_TYPES[i]
            for j = 1, #v.names do
                if safe_call(fn_istype, sess, ref, v.names[j]) == true then
                    return { cat = 'veh', prof = v, tname = v.names[j] }
                end
            end
        end
        for i = 1, #TANK_NAMES do
            if safe_call(fn_istype, sess, ref, TANK_NAMES[i]) == true then
                local hull = nil
                if i == 2 and hull_ok(read_batch_safe(sess, ref + 2)) then hull = ref + 2
                elseif i == 3 and hull_ok(read_batch_safe(sess, ref + 1)) then hull = ref + 1
                elseif hull_ok(read_batch_safe(sess, ref)) then hull = ref
                else
                    local offsets = { 1, -1, 2, -2, 3, -3, 4, -4 }
                    for oi = 1, #offsets do
                        local d = offsets[oi]
                        if hull_ok(read_batch_safe(sess, ref + d)) then hull = ref + d; break end
                    end
                end
                return { cat = 'tank', tname = TANK_NAMES[i], hull = hull }
            end
        end
        for d = -3, 3 do
            local p = st.obj_prof[ref + d]
            if p and p.cat == 'mech' then return p, ref + d end
        end
        local bf = read_batch_safe(sess, ref)
        if hull_ok(bf) then return { cat = 'tank', hull = ref } end
        if type(bf) == 'table' and #bf >= 80 then return { cat = 'shuttle' } end
        return nil
    end

    local function update_mech_arms(sess, mech_id, now)
        if st.arms_mech ~= mech_id then
            st.arms_mech = mech_id
            st.arms_next = 0
            reset_arm(st.arm_l)
            reset_arm(st.arm_r)
        else
            if st.arm_l.goid then st.arm_l.active = true end
            if st.arm_r.goid then st.arm_r.active = true end
        end
        if now < st.arms_next then return end
        st.arms_next = now + 0.16

        if not st.arm_l.goid and not st.arm_r.goid then
            local cands = {}
            for d = -4, 4 do
                local aid = mech_id + d
                if d ~= 0 and aid > 0 and aid < 32767
                   and not (st.obj_prof[aid] and st.obj_prof[aid] ~= false)
                   and safe_call(fn_exists, sess, aid) == true then
                    local cached = st.arm_cache[aid]
                    if cached then
                        cands[#cands + 1] = { goid = aid, hp_i = cached.hp_i, top = cached.top, val = cached.top }
                    else
                        local bf = read_batch_safe(sess, aid)
                        if type(bf) == 'table' and #bf >= 10 then
                            local hp_i = nil
                            for k = 1, math.min(40, #bf) do
                                local val = bf[k]
                                if type(val) == 'number' and val == 800 then
                                    hp_i = k
                                    break
                                end
                            end
                            if hp_i then
                                st.arm_cache[aid] = { hp_i = hp_i, top = 800 }
                                cands[#cands + 1] = { goid = aid, hp_i = hp_i, top = 800, val = bf[hp_i] }
                            end
                        end
                    end
                end
            end
            table.sort(cands, function(a, b) return a.goid < b.goid end)
            if cands[1] then
                st.arm_l.goid, st.arm_l.hp_i, st.arm_l.active = cands[1].goid, cands[1].hp_i, true
                st.arm_l.top = cands[1].top or 800
                st.arm_l.gone = false
            end
            if cands[2] then
                st.arm_r.goid, st.arm_r.hp_i, st.arm_r.active = cands[2].goid, cands[2].hp_i, true
                st.arm_r.top = cands[2].top or 800
                st.arm_r.gone = false
            end
        end

        for idx = 1, 2 do
            local ad = (idx == 1) and st.arm_l or st.arm_r
            if ad.goid then
                ad.active = true
                if safe_call(fn_exists, sess, ad.goid) ~= true then
                    ad.gone = true
                    ad.hp = 0
                    ad.frac = 0
                elseif ad.hp_i then
                    local bf = read_batch_safe(sess, ad.goid)
                    local v = type(bf) == 'table' and bf[ad.hp_i] or nil
                    if finite(v) and v >= 0 and v <= 1600 then
                        if v > ad.top then
                            ad.top = v
                            if st.arm_cache[ad.goid] then st.arm_cache[ad.goid].top = v end
                        end
                        ad.hp = clamp(v, 0, ad.top)
                        ad.frac = clamp(ad.hp / math.max(1, ad.top), 0, 1)
                        ad.gone = (ad.hp <= 0)
                    end
                end
            end
        end
    end

    local function poll(now, opts)
        if not fn_sess or not fn_insess or not fn_exists or not fn_istype or not fn_field then
            st.active = false
            return
        end
        local sess = safe_call(fn_sess)
        if not sess or safe_call(fn_insess, sess) ~= true then
            st.av_player, st.av_goid, st.active, st.bound_id = nil, nil, false, nil
            return
        end
        local av = resolve_avatar(sess, now)
        if not av then
            st.active, st.bound_id = false, nil
            return
        end

        update_owned_roster(sess, now)

        local fa = read_typed(sess, av, 'vvhx8ga', 'flag_a')
        local fb = read_typed(sess, av, 'vvhx8ga', 'flag_b')
        local mot = read_typed(sess, av, 'vvhx8ga', 'motion')
        local seated = false
        if type(fa) == 'boolean' and type(fb) == 'boolean' then
            seated = (not fa and not fb)
        elseif type(mot) == 'boolean' then
            seated = not mot
        end

        if not seated then
            if st.was_seated then st.foot_next = 0 end
            st.was_seated = false
            st.bound_id, st.bound_key, st.bound_cat, st.bound_prof, st.bound_tname, st.bound_hull = nil, nil, nil, nil, nil, nil
            st.active = false
            st.disp_hp, st.ghost_hp = -1, -1
            st.arms_next = 0
            st.arm_l.active, st.arm_r.active = false, false
            if now >= st.foot_next then
                st.foot_next = now + 0.15
                local bf_foot = read_batch_safe(sess, av, 'vvhx8ga')
                local ur = (type(bf_foot) == 'table' and type(bf_foot[64]) == 'table') and bf_foot[64][25] or nil
                if finite(ur) and ur > 0 and ur < 32767 and ur == math.floor(ur) then
                    st.unseated_ref = ur
                else
                    st.unseated_ref = nil
                end
            end
            return
        end

        if not st.was_seated then
            st.was_seated = true
            st.board_at = now
            st.read_next = 0
            st.arms_next = 0
            st.wv_next = 0
            st.owned_next = 0
        end
        if now < st.read_next then return end
        st.read_next = now + (st.bound_key and 0.05 or 0.25)

        -- Live reference point: Helldiver unit (if near live camera), else camera orbit pivot (camera + forward * 4.5m)
        local aim = opts and opts.aim or nil
        local cx, cy, cz = v3_xyz(type(aim) == 'table' and aim.camera or nil)
        local fx, fy, fz = v3_xyz(type(aim) == 'table' and aim.forward or nil)
        local px, py, pz = avatar_unit_pos(sess, av)
        if px and cx and dist3(px, py, pz, cx, cy, cz) > 12.0 then
            px, py, pz = nil, nil, nil
        end
        local tol = 0
        if not px and cx then
            if fx then
                px, py, pz = cx + fx * 4.5, cy + fy * 4.5, cz + fz * 4.5
                tol = 2.0
            else
                px, py, pz = cx, cy, cz
                tol = 4.0
            end
        end
        local VEH_R, TANK_R, MECH_R = 3.5 + tol, 5.5 + tol, 3.8 + tol

        -- A) Nearest FRV/Tank world unit (works for own & teammates' vehicles)
        local wv = px and nearest_world_veh(opts and opts.world or nil, now, px, py, pz) or nil
        if wv and wv.d > ((wv.vk.cat == 'tank') and TANK_R or VEH_R) then wv = nil end

        -- B) Nearest owned Mech / owned vehicle object by its own position
        local mech_id, mech_info, mech_d = nil, nil, 1e9
        local oveh_id, oveh_info, oveh_d = nil, nil, 1e9
        for i = 1, #st.owned do
            local id = st.owned[i]
            local p = st.obj_prof[id]
            if p and p ~= false and (p.cat == 'mech' or p.cat == 'veh') and safe_call(fn_exists, sess, id) == true then
                local vx, vy, vz = obj_pos(sess, id, p.tname)
                local d = (px and vx) and hdist(px, py, pz, vx, vy, vz) or nil
                if d then
                    if p.cat == 'mech' and d <= MECH_R and d < mech_d then
                        mech_id, mech_info, mech_d = id, p, d
                    elseif p.cat == 'veh' and d <= VEH_R and d < oveh_d then
                        oveh_id, oveh_info, oveh_d = id, p, d
                    end
                end
            end
        end

        -- C) Seat ref (field 64.25); "fresh" = changed since we were on foot (a stale value survives exiting a vehicle)
        local ref = nil
        local bf_av = read_batch_safe(sess, av, 'vvhx8ga')
        if type(bf_av) == 'table' and type(bf_av[64]) == 'table' then
            local r = bf_av[64][25]
            if finite(r) and r > 0 and r < 32767 and r == math.floor(r) then ref = r end
        end
        local fresh = (ref ~= nil and ref ~= st.unseated_ref)
        local ref_info, ref_id = nil, nil
        if ref then
            local ci, cid = classify_ref(sess, ref)
            if ci then
                if ci.cat == 'shuttle' or ci.cat == 'emp' then
                    if fresh or (not mech_id and not wv) then
                        st.active, st.bound_id, st.bound_key = false, nil, nil
                        return
                    end
                else
                    ref_info, ref_id = ci, (cid or ref)
                end
            end
        end

        local function veh_from_world(w)
            local vk = w.vk
            if ref_info and ref_info.cat == vk.cat
               and (vk.cat == 'tank' or (ref_info.prof and ref_info.prof.slug == vk.slug)) then
                return ref_id, ref_info
            end
            if vk.cat == 'tank' then
                return nil, { cat = 'tank', hull = nil }
            end
            -- Match an owned vehicle object of the same model: prefer one physically near w, else newest with no readable pos
            local mid, mp, md = nil, nil, 1e9
            local fb_id, fb_p = nil, nil
            for i = 1, #st.owned do
                local id = st.owned[i]
                local p = st.obj_prof[id]
                if p and p ~= false and p.cat == 'veh' and p.prof and p.prof.slug == vk.slug
                   and safe_call(fn_exists, sess, id) == true then
                    local vx, vy, vz = obj_pos(sess, id, p.tname)
                    if vx then
                        local d = dist3(vx, vy, vz, w.x, w.y, w.z)
                        if d < md then mid, mp, md = id, p, d end
                    elseif not fb_id or id > fb_id then
                        fb_id, fb_p = id, p
                    end
                end
            end
            if mid and md <= 8.0 then return mid, mp end
            if fb_id and md > 8.0 then return fb_id, fb_p end
            return nil, { cat = 'veh', prof = VEH_TYPES[vk.prof_i] or VEH_TYPES[1], tname = nil }
        end

        local mech_dom = (mech_id ~= nil) and (not wv or (mech_d < 1.8 and wv.d > 4.0))
        local veh_dom = (wv ~= nil) and (not mech_id or wv.d < mech_d)
        local target_id, info = nil, nil
        if ref_info and fresh and (ref_info.cat == 'veh' or ref_info.cat == 'tank') and not mech_dom then
            -- 1) Seat ref changed on boarding and points at an FRV / tank / GATER: authoritative
            target_id, info = ref_id, ref_info
        elseif ref_info and fresh and ref_info.cat == 'mech' and not veh_dom then
            -- 2) Seat ref changed on boarding and points at a mech
            target_id, info = ref_id, ref_info
        elseif veh_dom then
            -- 3) Physically seated inside an FRV / tank unit (strictly closer than any mech)
            target_id, info = veh_from_world(wv)
        elseif mech_id then
            -- 4) Physically inside a mech
            target_id, info = mech_id, mech_info
        elseif oveh_id then
            target_id, info = oveh_id, oveh_info
        elseif ref_info and (not px or not (opts and opts.world)) then
            -- 5) No physical data available at all: fall back to the seat ref
            target_id, info = ref_id, ref_info
        elseif st.bound_key and st.bound_cat and (st.bound_id == nil or safe_call(fn_exists, sess, st.bound_id) == true)
               and (now - (st.board_at or 0)) > 1.0 then
            -- 6) Brief data dropout mid-ride: keep the current binding
            target_id = st.bound_id
            info = { cat = st.bound_cat, prof = st.bound_prof, tname = st.bound_tname, hull = st.bound_hull }
        end

        local function find_field_veh(ents, want_cat, want_slug, rx, ry, rz)
            if type(ents) ~= 'table' or #ents == 0 or not (rx and ry and rz) then return nil end
            local best, best_d = nil, 7.5
            for i = 1, #ents do
                local x = ents[i]
                if type(x) == 'table' and x.kind == 'vehicle' and x.life ~= 'dead'
                   and type(x.position) == 'table' and finite(x.position.x) then
                    local d = dist3(rx, ry, rz, x.position.x, x.position.y, x.position.z)
                    if d <= best_d then
                        local nm = type(x.name) == 'string' and x.name:lower() or ''
                        local bonus = 0
                        if want_cat == 'tank' and nm:find('bastion', 1, true) then bonus = -2.0
                        elseif want_cat == 'mech' and (nm:find('exo', 1, true) or nm:find('exosuit', 1, true)) then bonus = -2.0
                        elseif want_slug == 'supply_frv' and nm:find('supply', 1, true) then bonus = -2.0
                        elseif want_cat == 'veh' and (nm:find('frv', 1, true) or nm:find('recon', 1, true)) then bonus = -1.5 end
                        if (d + bonus) < best_d then
                            best_d = d + bonus
                            best = x
                        end
                    end
                end
            end
            return best
        end

        local function classify_field_veh(fv)
            if type(fv) ~= 'table' then return nil end
            local hx = type(fv.type) == 'string' and fv.type:upper():gsub('%s+', '') or ''
            local nm = type(fv.name) == 'string' and fv.name:lower() or ''
            if hx == '16474112801385B6' or nm:find('bastion', 1, true) then
                return { cat = 'tank', hull = nil, fv = fv }
            elseif hx == '79E4B3D2DA5E45E3' or nm:find('patriot', 1, true) then
                return { cat = 'mech', prof = { slug = 'patriot_exosuit', en = 'EXO-45 PATRIOT', zh = '爱国者机甲' }, fv = fv }
            elseif hx == 'C2D449ECF7FACAB1' or nm:find('emancipator', 1, true) then
                return { cat = 'mech', prof = { slug = 'emancipator_exosuit', en = 'EXO-49 EMANCIPATOR', zh = '解放者机甲' }, fv = fv }
            elseif hx == '7B2326F6FD9C8069' or nm:find('lumberer', 1, true) then
                return { cat = 'mech', prof = { slug = 'lumberer_exosuit', en = 'EXO-51 LUMBERER', zh = '伐木工机甲' }, fv = fv }
            elseif hx == '35DBF54F016F3624' or nm:find('breakthrough', 1, true) or nm:find('exosuit', 1, true) or nm:find('exo-', 1, true) then
                return { cat = 'mech', prof = { slug = 'breakthrough_exosuit', en = 'EXO-55 BREAKTHROUGH', zh = '突破者机甲' }, fv = fv }
            elseif hx == '9B2140378640432E' or nm:find('supply', 1, true) then
                return { cat = 'veh', prof = { slug = 'supply_frv', kind = 'frv', en = 'M-103 SUPPLY FRV', zh = 'M-103 补给车' }, fv = fv }
            elseif hx == '2D85BFE3D8717FE5' or nm:find('incinerator', 1, true) then
                return { cat = 'veh', prof = { slug = 'incinerator_frv', kind = 'frv', en = 'M-104 INCINERATOR', zh = 'M-104 焚烧车' }, fv = fv }
            else
                return { cat = 'veh', prof = VEH_TYPES[1] or { slug = 'fast_recon_vehicle', kind = 'frv', en = 'M-102 FRV', zh = 'M-102 侦察车' }, fv = fv }
            end
        end

        local field_ents = opts and opts.field_ents or nil
        if not info and field_ents and px then
            -- 7) HD2 Data Hub 0.7.0 D.entities() official fallback for newly added / undetected vehicles & mechs
            local fv_any = find_field_veh(field_ents, nil, nil, px, py, pz)
            if fv_any then
                info = classify_field_veh(fv_any)
            end
        end

        if not info then
            st.active = false
            return
        end

        if info.cat == 'mech' and opts.mech_on == false and opts.mech_parts_on == false then
            st.active = false
            return
        end
        if (info.cat == 'veh' or info.cat == 'tank') and opts.veh_on == false then
            st.active = false
            return
        end

        local new_key = tostring(target_id or 0) .. ':' .. tostring(info.cat or '') .. ':' .. tostring(info.prof and info.prof.slug or '')
        if st.bound_key ~= new_key then
            st.bound_key = new_key
            st.disp_hp, st.ghost_hp = -1, -1
            st.fuel_top = 100
        end
        st.bound_id = target_id
        st.bound_cat = info.cat
        st.bound_prof = info.prof
        st.bound_tname = info.tname
        st.bound_hull = info.hull

        local is_en = (opts.lang == 2)
        if info.cat == 'mech' then
            local hp, mx, zh, fl = nil, nil, nil, nil
            if target_id and info.tname then
                hp = read_typed(sess, target_id, info.tname, 'health')
                mx = read_typed(sess, target_id, info.tname, 'max_health')
                zh = read_typed(sess, target_id, info.tname, 'zone')
                fl = read_typed(sess, target_id, info.tname, 'fuel')
            end
            if not (finite(hp) and finite(mx) and mx > 0) then
                local fv = info.fv or find_field_veh(field_ents, 'mech', info.prof and info.prof.slug, px, py, pz)
                if fv and finite(fv.health) and finite(fv.health_max) and fv.health_max > 0 then
                    hp, mx = fv.health, fv.health_max
                end
            end
            if not (finite(hp) and finite(mx) and mx > 0) then
                st.active = false
                return
            end
            if finite(fl) and fl > st.fuel_top then st.fuel_top = fl end
            st.active = true
            st.kind = 'mech'
            st.slug = info.prof.slug
            st.title = is_en and info.prof.en or info.prof.zh
            st.hp = clamp(hp, 0, mx)
            st.hp_max = mx
            st.hp_frac = clamp(hp / mx, 0, 1)
            st.fuel = (finite(fl) and fl >= 0) and fl or nil
            st.fuel_frac = (finite(fl) and fl >= 0) and clamp(fl / math.max(1, st.fuel_top), 0, 1) or nil
            st.main_ammo, st.main_ch, st.mg_ammo = nil, nil, nil
            st.seat_count, st.seat_occ, st.seat_mask = 0, 0, nil
            st.zone_damaged = (type(zh) == 'number' and zh ~= -1 and zh ~= 4294967295 and zh >= 0)
            if target_id and opts.mech_parts_on ~= false then
                update_mech_arms(sess, target_id, now)
            else
                st.arm_l.active, st.arm_r.active = false, false
            end
        elseif info.cat == 'veh' then
            local prof = info.prof
            local hp, mx, fl, carry = nil, nil, nil, nil
            if target_id and info.tname then
                hp = read_typed(sess, target_id, info.tname, 'health')
                mx = read_typed(sess, target_id, info.tname, 'max_health')
                -- Never draw a custom fuel/supply bar on M-103 Supply FRV (game has native supply bar)
                if prof.slug ~= 'supply_frv' then
                    fl = read_typed(sess, target_id, info.tname, 'fuel')
                end
                carry = read_typed(sess, target_id, info.tname, 'carry')
                if not finite(hp) and prof.kind == 'frv'
                   and safe_call(fn_exists, sess, target_id) == true
                   and safe_call(fn_istype, sess, target_id, info.tname) == true then
                    hp = safe_call(fn_field, sess, target_id, 'sd7m7FWA')
                    mx = safe_call(fn_field, sess, target_id, 'nZ5Vxt8x')
                end
            end
            if not finite(hp) then
                local vx = wv and wv.x or px
                local vy = wv and wv.y or py
                local vz = wv and wv.z or pz
                -- Official HD2 Data Hub 0.7.0 D.entities() fallback (reliable for Supply FRV & teammate vehicles)
                local fv = info.fv or find_field_veh(field_ents, 'veh', prof.slug, vx, vy, vz)
                if fv and finite(fv.health) and finite(fv.health_max) and fv.health_max > 0 then
                    hp, mx = fv.health, fv.health_max
                else
                    local h2, m2 = find_hub_veh_hp(prof.slug, target_id, vx, vy, vz)
                    if finite(h2) then hp, mx = h2, m2 end
                end
            end
            st.active = true
            st.kind = prof.kind or 'frv'
            st.slug = prof.slug
            st.title = is_en and prof.en or prof.zh
            st.zone_damaged = false
            st.arm_l.active, st.arm_r.active = false, false
            st.main_ammo, st.main_ch, st.mg_ammo = nil, nil, nil
            if finite(hp) and finite(mx) and mx > 0 then
                st.hp = clamp(hp, 0, mx)
                st.hp_max = mx
                st.hp_frac = clamp(hp / mx, 0, 1)
            elseif finite(hp) and hp >= 0 then
                st.hp, st.hp_max, st.hp_frac = hp, nil, nil
            else
                st.hp, st.hp_max, st.hp_frac = nil, nil, nil
            end
            if prof.slug ~= 'supply_frv' and finite(fl) and fl > 0 then
                if fl > st.fuel_top then st.fuel_top = fl end
                st.fuel = fl
                st.fuel_frac = clamp(fl / math.max(1, st.fuel_top), 0, 1)
            else
                st.fuel, st.fuel_frac = nil, nil
            end
            local seats = prof.seats
            if seats and finite(carry) and carry >= 0 and carry <= 255 then
                local occ = 0
                local bits = st.seat_bits
                for si = 1, #seats do
                    local taken = (math.floor(carry / seats[si]) % 2 == 0)
                    bits[si] = taken and 1 or 0
                    if taken then occ = occ + 1 end
                end
                st.seat_count = #seats
                st.seat_occ = occ
                st.seat_mask = carry
            else
                st.seat_count, st.seat_occ, st.seat_mask = 0, 0, nil
            end
        elseif info.cat == 'tank' then
            local hull = info.hull
            local hf = hull and read_batch_safe(sess, hull) or nil
            st.active = true
            st.kind = 'tank'
            st.slug = 'bastion_mk_xvi'
            st.title = is_en and 'TD-220 BASTION' or 'TD-220 堡垒坦克'
            st.zone_damaged = false
            st.arm_l.active, st.arm_r.active = false, false
            st.fuel, st.fuel_frac = nil, nil
            st.seat_count, st.seat_occ, st.seat_mask = 0, 0, nil
            if hull_ok(hf) then
                st.hp = clamp(hf[30], 0, hf[15])
                st.hp_max = hf[15]
                st.hp_frac = clamp(hf[30] / hf[15], 0, 1)
                local mf = read_batch_safe(sess, hull - 2)
                if type(mf) == 'table' and vnum_int(mf[5], 30) and vnum_int(mf[6], 1) then
                    st.main_ammo = mf[5]
                    st.main_ch = mf[6]
                else
                    st.main_ammo, st.main_ch = nil, nil
                end
                local cf = read_batch_safe(sess, hull - 1)
                if type(cf) == 'table' and vnum_int(cf[6], 2000) then
                    st.mg_ammo = cf[6]
                else
                    st.mg_ammo = nil
                end
            else
                st.hp, st.hp_max, st.hp_frac = nil, nil, nil
                st.main_ammo, st.main_ch, st.mg_ammo = nil, nil, nil
                -- Official HD2 Data Hub 0.7.0 D.entities() fallback for Bastion Tank HP & weapons
                local vx = wv and wv.x or px
                local vy = wv and wv.y or py
                local vz = wv and wv.z or pz
                local fv = info.fv or find_field_veh(field_ents, 'tank', 'bastion_mk_xvi', vx, vy, vz)
                if fv then
                    if finite(fv.health) and finite(fv.health_max) and fv.health_max > 0 then
                        st.hp = clamp(fv.health, 0, fv.health_max)
                        st.hp_max = fv.health_max
                        st.hp_frac = clamp(fv.health / fv.health_max, 0, 1)
                    end
                    if type(fv.weapons) == 'table' then
                        for wi = 1, #fv.weapons do
                            local fw = fv.weapons[wi]
                            local fa = type(fw) == 'table' and type(fw.ammo) == 'table' and fw.ammo or nil
                            if fa and finite(fa.rounds) and finite(fa.capacity) then
                                if fa.capacity <= 30 and st.main_ammo == nil then
                                    st.main_ammo = math.max(0, math.floor((fa.mags or 0) + 0.5))
                                    st.main_ch = math.max(0, math.floor(fa.rounds + 0.5))
                                elseif fa.capacity > 30 and st.mg_ammo == nil then
                                    st.mg_ammo = math.max(0, math.floor(fa.rounds + 0.5))
                                end
                            end
                        end
                    end
                end
            end
        end
    end

    local function hp_color(frac)
        if frac <= 0.25 then return COL.DANGER end
        if frac <= 0.45 then return COL.WARN end
        return COL.WHITE
    end

    local function render(cv_sh, cv_ui, scr, sc, dt, opts)
        local panel_w = 166 * sc
        local panel_h = 92 * sc
        local px = math.floor(clamp(scr.w * 0.5 + (opts.dx or -322) * sc, 16, math.max(16, scr.w - panel_w - 16)) + 0.5)
        local py = math.floor(clamp(scr.h * 0.5 + (opts.dy or 104) * sc, 16, math.max(16, scr.h - panel_h - 16)) + 0.5)

        local is_mech = (st.kind == 'mech')
        local is_tank = (st.kind == 'tank')
        local show_main = (not is_mech) or (opts.mech_on ~= false)
        local show_parts = is_mech and (opts.mech_parts_on ~= false)
        local show_fuel = (opts.fuel_on ~= false) and (st.fuel_frac ~= nil) and (st.slug ~= 'supply_frv')
        local show_seats = (opts.seats_on ~= false) and (st.seat_count > 0)
        local show_tank_ammo = is_tank and (opts.tank_ammo_on ~= false) and (st.main_ammo ~= nil or st.mg_ammo ~= nil)
        local is_en = (opts.lang == 2)

        -- Smooth HP & ghost trail
        local hp_tgt = st.hp_frac
        if hp_tgt ~= nil then
            if st.disp_hp < 0 then st.disp_hp, st.ghost_hp = hp_tgt, hp_tgt end
            if hp_tgt < st.disp_hp - 0.005 then
                st.ghost_hp = math.max(st.ghost_hp, st.disp_hp)
                st.ghost_hold = 0.24
            elseif hp_tgt > st.disp_hp + 0.005 then
                st.ghost_hp = math.max(st.ghost_hp, hp_tgt)
            end
            local sdt = clamp(dt or 0.016, 0.001, 0.1)
            st.disp_hp = st.disp_hp + (hp_tgt - st.disp_hp) * clamp(sdt * 18, 0, 1)
            if math.abs(hp_tgt - st.disp_hp) < 0.002 then st.disp_hp = hp_tgt end
            if st.ghost_hold > 0 then
                st.ghost_hold = math.max(0, st.ghost_hold - sdt)
            elseif st.ghost_hp > st.disp_hp then
                st.ghost_hp = math.max(st.disp_hp, st.ghost_hp - sdt * 0.75)
            else
                st.ghost_hp = st.disp_hp
            end
        end

        -- Vertical layout anchor positions (non-overlapping across Mech / FRV / Supply FRV / Tank)
        local has_hp_bar = show_main and (hp_tgt ~= nil)
        local arms_on = show_parts and (st.arm_l.active or st.arm_r.active)
        local arms_y = has_hp_bar and (py + 47 * sc) or (py + 25 * sc)
        local fuel_y = arms_on and (arms_y + 20.5 * sc) or arms_y
        local seats_y = show_fuel and (fuel_y + 19.5 * sc) or (has_hp_bar and (py + 46.5 * sc) or (py + 25 * sc))

        -- 1) Low-layer constant 20-rect shape canvas (0 rebuilds while active)
        if cv_sh then
            cv_sh:begin()
            -- Rects 1..4: Main Chassis/Hull HP bar
            if has_hp_bar then
                local bar_y = py + 24 * sc
                local bar_h = 5.5 * sc
                local df = clamp(st.disp_hp, 0, 1)
                local gf = clamp(st.ghost_hp, 0, 1)
                local fw = panel_w * df
                local gw = panel_w * gf
                cv_sh:rect(px + 1, bar_y + 1, panel_w, bar_h, rgba(COL.SHADOW, 85))
                cv_sh:rect(px, bar_y, panel_w, bar_h, rgba(COL.TRACK, 92))
                if gw > fw + 0.5 then
                    cv_sh:rect(px + fw, bar_y, gw - fw, bar_h, rgba(COL.GHOST, 150))
                else
                    cv_sh:rect(0, 0, 0, 0, COL.INVIS)
                end
                cv_sh:rect(px, bar_y, fw, bar_h, rgba(hp_color(df), 236))
            else
                for _ = 1, 4 do cv_sh:rect(0, 0, 0, 0, COL.INVIS) end
            end

            -- Rects 5..10: Left Arm & Right Arm bars
            local half_w = 79 * sc
            local arm_h = 3.5 * sc
            for side = 1, 2 do
                local ad = (side == 1) and st.arm_l or st.arm_r
                if show_parts and ad.active then
                    local ax = (side == 1) and px or (px + panel_w - half_w)
                    local af = ad.gone and 0 or clamp(ad.frac, 0, 1)
                    local ac = (ad.gone or af <= 0.25) and COL.DANGER or ((af <= 0.45) and COL.WARN or COL.WHITE)
                    cv_sh:rect(ax + 1, arms_y + 1, half_w, arm_h, rgba(COL.SHADOW, 75))
                    cv_sh:rect(ax, arms_y, half_w, arm_h, rgba(COL.TRACK, 82))
                    cv_sh:rect(ax, arms_y, half_w * af, arm_h, rgba(ac, 232))
                else
                    for _ = 1, 3 do cv_sh:rect(0, 0, 0, 0, COL.INVIS) end
                end
            end

            -- Rects 11..13: Fuel bar (Mech & non-supply FRV)
            if show_fuel then
                local ff = clamp(st.fuel_frac, 0, 1)
                local fh = 3.0 * sc
                local fc = (ff <= 0.20) and COL.DANGER or ((ff <= 0.40) and COL.WARN or COL.MUTED)
                cv_sh:rect(px + 1, fuel_y + 1, panel_w, fh, rgba(COL.SHADOW, 72))
                cv_sh:rect(px, fuel_y, panel_w, fh, rgba(COL.TRACK, 76))
                cv_sh:rect(px, fuel_y, panel_w * ff, fh, rgba(fc, 224))
            else
                for _ = 1, 3 do cv_sh:rect(0, 0, 0, 0, COL.INVIS) end
            end

            -- Rects 14..18: Vehicle Seat Occupancy Pips (up to 5 seats, right-aligned)
            local ps = 5.5 * sc
            local pgap = 3.5 * sc
            local py_pip = seats_y + 2.5 * sc
            local scnt = show_seats and math.min(5, st.seat_count) or 0
            for si = 1, 5 do
                if si <= scnt then
                    local sx = px + panel_w - (scnt - si + 1) * ps - (scnt - si) * pgap
                    local taken = st.seat_bits and st.seat_bits[si] == 1
                    cv_sh:rect(sx, py_pip, ps, ps, rgba(taken and COL.WHITE or COL.TRACK, taken and 236 or 72))
                else
                    cv_sh:rect(0, 0, 0, 0, COL.INVIS)
                end
            end

            -- Rects 19..20: Subtle zone-damage notch beside main bar + pad
            if has_hp_bar and is_mech and st.zone_damaged then
                cv_sh:rect(px + panel_w + 4 * sc, py + 24 * sc, 2.2 * sc, 5.5 * sc, rgba(COL.WARN, 228))
                cv_sh:rect(0, 0, 0, 0, COL.INVIS)
            else
                cv_sh:rect(0, 0, 0, 0, COL.INVIS)
                cv_sh:rect(0, 0, 0, 0, COL.INVIS)
            end
            cv_sh:finish()
            st.shown_sh = true
        end

        -- 2) High-layer deduped icon + text canvas
        if not cv_ui then return end
        local pct_str = (show_main and hp_tgt ~= nil) and (tostring(math.floor(hp_tgt * 100 + 0.5)) .. '%') or ''
        local val_str = (show_main and st.hp ~= nil and st.hp_max ~= nil)
            and string.format('%d/%d', math.floor(st.hp + 0.5), math.floor(st.hp_max + 0.5)) or ''
        local l_pct = (show_parts and st.arm_l.active)
            and (st.arm_l.gone and 'X' or (tostring(math.floor(st.arm_l.frac * 100 + 0.5)) .. '%')) or '-'
        local r_pct = (show_parts and st.arm_r.active)
            and (st.arm_r.gone and 'X' or (tostring(math.floor(st.arm_r.frac * 100 + 0.5)) .. '%')) or '-'
        local fuel_str = show_fuel and (tostring(math.floor(clamp(st.fuel_frac, 0, 1) * 100 + 0.5)) .. '%') or '-'
        local seat_str = show_seats and string.format('%d/%d', st.seat_occ or 0, st.seat_count) or '-'
        local tank_str = show_tank_ammo
            and string.format('%s:%s:%s', tostring(st.main_ammo or '-'), tostring(st.main_ch or 0), tostring(st.mg_ammo or '-'))
            or '-'

        local key = string.format('%d:%d:%.2f|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s',
            px, py, sc, is_en and 'E' or 'Z', st.slug or '', st.title or '',
            pct_str, val_str, st.zone_damaged and 'Z' or 'N', l_pct, r_pct, fuel_str, seat_str, tank_str)
        if st.ui_key == key then return end
        st.ui_key = key

        cv_ui:begin()
        -- Row 1: White silhouette icon + title + right-aligned HP%
        local ic_sz = 18 * sc
        cv_ui:image('mods/minimal_hud/img/' .. (st.slug or 'patriot_exosuit'),
            px, py + 1 * sc, ic_sz, ic_sz, set_img_opt(COL.WHITE, 238))
        local title_sz = 13 * sc
        local title_y = py + 2.5 * sc
        cv_ui:text(st.title, px + 22 * sc + 1, title_y + 1, set_txt_opt(title_sz, COL.SHADOW, 120, 'left'))
        cv_ui:text(st.title, px + 22 * sc, title_y, set_txt_opt(title_sz, COL.WHITE, 238, 'left'))

        if pct_str ~= '' then
            local p_rgb = hp_color(hp_tgt)
            local p_sz = 14.5 * sc
            local p_y = py + 1.5 * sc
            cv_ui:text(pct_str, px + panel_w + 1, p_y + 1, set_txt_opt(p_sz, COL.SHADOW, 120, 'right'))
            cv_ui:text(pct_str, px + panel_w, p_y, set_txt_opt(p_sz, p_rgb, 240, 'right'))
        end

        -- Row 2 sub-line under main bar: chassis / zone label (left) + exact HP (right)
        if val_str ~= '' then
            local sy = py + 31.5 * sc
            local ssz = 10.5 * sc
            local lbl = (is_mech and st.zone_damaged)
                and (is_en and 'ARMOR DMG' or '装甲受损')
                or (is_mech and (is_en and 'CHASSIS' or '机体') or (is_en and 'HULL' or '车体'))
            local lrgb = (is_mech and st.zone_damaged) and COL.WARN or COL.MUTED
            local vrgb = (hp_tgt and hp_tgt <= 0.25) and COL.DANGER or ((hp_tgt and hp_tgt <= 0.45) and COL.WARN or COL.MUTED)
            cv_ui:text(lbl, px + 1, sy + 1, set_txt_opt(ssz, COL.SHADOW, 120, 'left'))
            cv_ui:text(lbl, px, sy, set_txt_opt(ssz, lrgb, 215, 'left'))
            cv_ui:text(val_str, px + panel_w + 1, sy + 1, set_txt_opt(ssz, COL.SHADOW, 120, 'right'))
            cv_ui:text(val_str, px + panel_w, sy, set_txt_opt(ssz, vrgb, 224, 'right'))
        end

        -- Row 3: Left / Right Mech Arm health readouts
        if arms_on then
            local ay = arms_y + 5.0 * sc
            local asz = 10.5 * sc
            local half_w = 79 * sc
            for side = 1, 2 do
                local ad = (side == 1) and st.arm_l or st.arm_r
                if ad.active then
                    local ax = (side == 1) and px or (px + panel_w - half_w)
                    local lbl = (side == 1) and (is_en and 'L-ARM' or '左臂') or (is_en and 'R-ARM' or '右臂')
                    local txt = ad.gone and (is_en and 'LOST' or '损毁') or (tostring(math.floor(ad.frac * 100 + 0.5)) .. '%')
                    local col = (ad.gone or ad.frac <= 0.25) and COL.DANGER or ((ad.frac <= 0.45) and COL.WARN or COL.WHITE)
                    cv_ui:text(lbl, ax + 1, ay + 1, set_txt_opt(asz, COL.SHADOW, 120, 'left'))
                    cv_ui:text(lbl, ax, ay, set_txt_opt(asz, COL.MUTED, 214, 'left'))
                    cv_ui:text(txt, ax + half_w + 1, ay + 1, set_txt_opt(asz, COL.SHADOW, 120, 'right'))
                    cv_ui:text(txt, ax + half_w, ay, set_txt_opt(asz, col, 234, 'right'))
                end
            end
        end

        -- Row 4: Fuel readout (Mech & regular FRV; excluded on M-103 Supply FRV)
        if show_fuel then
            local fy = fuel_y + 4.5 * sc
            local fsz = 10.5 * sc
            local fcol = (st.fuel_frac <= 0.20) and COL.DANGER or ((st.fuel_frac <= 0.40) and COL.WARN or COL.MUTED)
            local flbl = is_en and 'FUEL' or '燃料'
            cv_ui:text(flbl, px + 1, fy + 1, set_txt_opt(fsz, COL.SHADOW, 120, 'left'))
            cv_ui:text(flbl, px, fy, set_txt_opt(fsz, COL.MUTED, 210, 'left'))
            cv_ui:text(fuel_str, px + panel_w + 1, fy + 1, set_txt_opt(fsz, COL.SHADOW, 120, 'right'))
            cv_ui:text(fuel_str, px + panel_w, fy, set_txt_opt(fsz, fcol, 226, 'right'))
        end

        -- Row 5: FRV Seat occupancy label (pips drawn right-aligned on veh_sh)
        if show_seats then
            local ssz = 10.5 * sc
            local slbl = (is_en and 'CREW ' or '乘员 ') .. seat_str
            cv_ui:text(slbl, px + 1, seats_y + 1, set_txt_opt(ssz, COL.SHADOW, 120, 'left'))
            cv_ui:text(slbl, px, seats_y, set_txt_opt(ssz, COL.MUTED, 214, 'left'))
        end

        -- Row 5b: Tank Main Cannon & Coaxial MG Ammo
        if show_tank_ammo then
            local ty = has_hp_bar and (py + 46.0 * sc) or (py + 25.0 * sc)
            local tsz = 11.0 * sc
            if st.main_ammo ~= nil then
                local m_txt = string.format('%s %d%s', is_en and 'MAIN' or '主炮', st.main_ammo, st.main_ch == 1 and '+1' or '')
                local m_tot = st.main_ammo + (st.main_ch == 1 and 1 or 0)
                local m_col = (m_tot <= 0) and COL.DANGER or ((m_tot <= 3) and COL.WARN or COL.WHITE)
                cv_ui:text(m_txt, px + 1, ty + 1, set_txt_opt(tsz, COL.SHADOW, 120, 'left'))
                cv_ui:text(m_txt, px, ty, set_txt_opt(tsz, m_col, 236, 'left'))
            end
            if st.mg_ammo ~= nil then
                local g_txt = string.format('%s %d', is_en and 'MG' or '机枪', st.mg_ammo)
                local g_col = (st.mg_ammo <= 0) and COL.DANGER or ((st.mg_ammo <= 100) and COL.WARN or COL.MUTED)
                cv_ui:text(g_txt, px + panel_w + 1, ty + 1, set_txt_opt(tsz, COL.SHADOW, 120, 'right'))
                cv_ui:text(g_txt, px + panel_w, ty, set_txt_opt(tsz, g_col, 232, 'right'))
            end
        end
        cv_ui:finish()
    end

    local function step(now, dt, m, me, opts)
        col_n = 0
        local cv_sh = opts and opts.cv_sh or nil
        local cv_ui = opts and opts.cv_ui or nil
        local scr = opts and opts.scr or nil
        local any_on = opts and (opts.mech_on ~= false or opts.mech_parts_on ~= false or opts.veh_on ~= false)
        if not any_on or not (m and m.in_mission) or type(me) ~= 'table' or me.life == 'dead'
           or not (opts and opts.scene_ok) or type(scr) ~= 'table' or (scr.w or 0) <= 0 then
            st.active = false
            clear(cv_sh, cv_ui)
            return
        end

        if st.ep ~= m.epoch then
            reset_mission(m.epoch)
        end
        if opts.veh_on ~= false then
            ensure_hub_subs()
        end

        local ok_p, err_p = pcall(poll, now, opts)
        if not ok_p and not st.err_logged then
            st.err_logged = true
            print('[minimal_hud] vehicle_hud poll err: ' .. tostring(err_p))
        end

        if not st.active then
            clear(cv_sh, cv_ui)
            return
        end

        local ok_r, err_r = pcall(render, cv_sh, cv_ui, scr, opts.sc or 1.0, dt, opts)
        if not ok_r and not st.err_logged then
            st.err_logged = true
            print('[minimal_hud] vehicle_hud render err: ' .. tostring(err_r))
        end
    end

    local function is_active()
        return st.active == true
    end

    local function active_slug()
        return st.active and st.slug or nil
    end

    return {
        step = step,
        clear = clear,
        reset = reset,
        shutdown = unsubscribe_hub,
        is_active = is_active,
        active_slug = active_slug,
    }
end

return M
