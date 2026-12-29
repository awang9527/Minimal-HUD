-- Minimal Tactical HUD v2.2 — World-Space Blast & Trajectory Adapter
-- Bridges Minimal HUD options, weapon_state WM & HD2Data Hub 0.7.0 into blast_core & blast_battle.
-- Based on Blast & Trajectory Markers 1.2.6 by mctimel and NarrowHUD by luka189.
local Module = {}
local Scope = require('mods/minimal_hud/net_scope')

-- Precomputed 64-segment unit circle for 3D blast/landing rings (zero per-frame trig)
local CIRCLE_N = 64
local CIRCLE_COS, CIRCLE_SIN = {}, {}
for i = 1, CIRCLE_N do
    local a = (2 * math.pi / CIRCLE_N) * i
    CIRCLE_COS[i], CIRCLE_SIN[i] = math.cos(a), math.sin(a)
end

local function finite(v)
    return type(v) == 'number' and v == v and math.abs(v) < 1e6
end

local function call(fn, ...)
    if type(fn) ~= 'function' then return nil end
    local ok, a, b, c, d = pcall(fn, ...)
    if ok then return a, b, c, d end
end

local function read_method(api, name) return api and api[name] end
local function method(api, name)
    local ok, fn = pcall(read_method, api, name)
    return ok and type(fn) == 'function' and fn or nil
end

local function read_xyz(p) return p.x, p.y, p.z end
local function point(p, out)
    local px, py, pz
    if type(p) == 'table' and getmetatable(p) == nil then
        px, py, pz = p.x, p.y, p.z
    elseif type(p) == 'table' or type(p) == 'userdata' then
        px, py, pz = call(read_xyz, p)
    end
    if not (finite(px) and finite(py) and finite(pz)) then return nil end
    if not out then return { px, py, pz } end
    out[1], out[2], out[3] = px, py, pz
    return out
end

local AVATAR_RESOURCES = { '4d1c334d294dfa97', 'd0cf4d493ca08bed' }
local EMPTY = {}

local function clear_list(list)
    for index = 1, #list do list[index] = nil end
    return list
end

local function nearer_charge(first, second)
    if first.d2 ~= second.d2 then return first.d2 < second.d2 end
    return tostring(first.id) < tostring(second.id)
end

local function clamp(v, fallback, lo, hi)
    return finite(v) and math.max(lo, math.min(hi, v)) or fallback
end

local function gun_enabled(slot, opts)
    if slot == 'primary' then return opts.primary == true end
    if slot == 'secondary' then return opts.secondary == true end
    if slot == 'support' then
        local m = tonumber(opts.support_mode) or 1
        return m ~= 3
    end
    return false
end

function Module.new(E)
    local assets = require('mods/minimal_hud/blast_assets')
    local wm_cat = type(E.wm_catalog) == 'table' and E.wm_catalog or nil
    local R = { status = 'IDLE', line_count = 0 }
    local W = E.World or {}
    local U = E.Unit or {}
    local L = E.LineObject or {}
    local A = E.Application or {}
    local G = E.GameSession or {}
    local N = E.Network or {}
    local scope, stats = {}, nil
    local host_id = method(G, 'game_session_host')
    local V3 = E.Vector3
    local crash_call
    local traced_api = {
        ['World.units_by_resource'] = true,
        ['World.create_line_object'] = true,
        ['LineObject.dispatch'] = true,
        ['Unit.animation_find_variable'] = true,
        ['Unit.animation_get_variable'] = true,
    }

    local function checked(name, fn, ...)
        if crash_call and type(fn) == 'function' then
            local ok, a, b, c, d = crash_call(name, fn, ...)
            if ok then return a, b, c, d end
            return nil, a
        end
        return call(fn, ...)
    end

    local now, world, epoch, core, battle, line, dirty = 0, nil, nil, nil, nil, nil, false

    local function update_stats(enabled, changed)
        if not enabled then stats = nil; return end
        if not stats or changed then
            stats = { due = now + 60, own = 0, remote = 0, fields = 0, blocked = 0 }
        elseif now >= stats.due then
            print(string.format('[minimal_hud] blast scope=%s own=%d remote=%d fields=%d blocked=%d',
                scope.hosting and 'host' or 'local', stats.own, stats.remote, stats.fields, stats.blocked))
            stats.due, stats.own, stats.remote, stats.fields, stats.blocked = now + 60, 0, 0, 0, 0
        end
    end

    local function read_owned(session, peer)
        if not Scope.allows(scope, session, peer) then
            if stats then stats.blocked = stats.blocked + 1 end
            return nil
        end
        if stats then
            if peer == scope.peer then stats.own = stats.own + 1 else stats.remote = stats.remote + 1 end
        end
        return checked('GameSession.objects_owned_by', G.objects_owned_by, session, peer)
    end

    local function read_field(session, object, field)
        if stats then stats.fields = stats.fields + 1 end
        return call(G.game_object_field, session, object, field)
    end
    local retry, battle_retry, battle_due, battle_time, battle_key = 0, 0, 0, nil, nil
    local step_error_logged, battle_error_logged = false, false
    local prev_t = 0
    local queue, queue_n, kinds, units, lines = {}, 0, {}, {}, {}
    local function clear_queue()
        for i = 1, queue_n do
            local s = queue[i]
            if s then s[7] = nil end
        end
        queue_n = 0
    end
    local current_camera, active_aim, D_ref = nil, nil, nil
    local cur_theme, cur_ring_style, cur_glow = 1, 2, 3
    local shared = { glow = 3, style = 1, ring_style = 2, theme = 1, huds_paint = true, debug = false }
    local glow_mem = {}

    local function glow_path(name)
        local app = os.getenv('APPDATA')
        if not app or app == '' then return nil end
        return app .. '/Arrowhead/Helldivers2/minimal_hud_' .. tostring(name) .. '.txt'
    end

    local function save_table(name, tbl)
        local st = type(tbl) == 'table' and tbl.state or nil
        glow_mem[name] = st and { state = st } or nil
        local p = glow_path(name)
        if not p then return true end
        local ok = pcall(function()
            if st == nil then
                os.remove(p)
            else
                local f = io.open(p, 'w')
                if f then f:write(tostring(st)); f:close() end
            end
        end)
        return ok
    end

    local function load_table(name)
        if glow_mem[name] ~= nil then return glow_mem[name] end
        local p = glow_path(name)
        if not p then return nil end
        local ok, st = pcall(function()
            local f = io.open(p, 'r')
            if not f then return nil end
            local s = f:read('*a')
            f:close()
            return type(s) == 'string' and s:match('^%s*(%S+)') or nil
        end)
        if ok and st then
            glow_mem[name] = { state = st }
            return glow_mem[name]
        end
        return nil
    end

    -- Local player / avatar / third-person unit cache (dev.57 verified)
    local av_next, av_player, av_goid = 0, nil, nil
    local lu_stamp, lu_world, lu_avatar, lu_unit = nil, nil, nil, nil
    local lu_units = {}
    local frame_live_world = nil

    local function live(w)
        if w == nil then return false end
        if frame_live_world ~= nil and w == frame_live_world then return true end
        if call(A.main_world) ~= w then return false end
        local worlds = call(A.worlds)
        if type(worlds) ~= 'table' then return false end
        for _, v in pairs(worlds) do
            if v == w then return true end
        end
        return false
    end

    local function vector(x, y, z)
        return V3(x, y, z)
    end

    local function xyz(v)
        if v == nil then return nil end
        local tv = type(v)
        if tv == 'table' then
            local x, y, z = v.x, v.y, v.z
            if finite(x) and finite(y) and finite(z) then return x, y, z end
            return nil
        end
        -- Stingray Vector3 is a lightuserdata whose tostring does NOT necessarily say 'Vector3';
        -- only pass known engine Vector3 values (from Vector3(...), Unit.world_position, or typed position fields).
        if tv ~= 'userdata' then return nil end
        local x, y, z = call(method(V3, 'to_elements'), v)
        if not finite(x) then
            x = call(method(V3, 'x'), v)
            y = call(method(V3, 'y'), v)
            z = call(method(V3, 'z'), v)
        end
        if finite(x) and finite(y) and finite(z) then return x, y, z end
    end

    local function kind(u)
        local k = kinds[u]
        if k == nil then
            local n = call(U.debug_name, u)
            k = type(n) == 'string' and n:match('#ID%[(%x+)%]')
            k = k and k:lower() or false
            kinds[u] = k
        end
        return k or nil
    end

    local function ready(u, node)
        if not live(world) or (units[u] and units[u] ~= world) then return false end
        if call(U.alive, u) ~= true then return false end
        local k = kind(u)
        if not k or k == '46cab355bd8d4d37' then return false end
        local n = call(U.num_scene_graph_items, u)
        return finite(n) and n >= 1 and n == math.floor(n)
            and (node == nil or (finite(node) and node >= 0 and node < n))
    end

    local function unit_ready_local(u)
        if not u or not lu_units[u] or not live(world) then return false end
        if call(U.alive, u) ~= true then return false end
        local n = call(U.num_scene_graph_items, u)
        return finite(n) and n == math.floor(n) and n >= 2
            and call(U.has_animation_state_machine, u) == true
    end

    local function resolve_avatar(session)
        if not session or call(G.in_session, session) ~= true then
            av_player, av_goid = nil, nil
            return nil
        end
        -- Fast re-verify cached player + avatar
        if av_player and call(G.game_object_exists, session, av_player) == true
           and call(G.game_object_is_type, session, av_player, 'un6y1d') == true then
            local av = read_field(session, av_player, 'u4d1h9a')
            if av and call(G.game_object_exists, session, av) == true
               and call(G.game_object_is_type, session, av, 'vvhx8ga') == true then
                av_goid = av
                return av_goid
            end
        end
        av_player, av_goid = nil, nil
        if now < av_next then return nil end
        av_next = now + 1.0
        local owned = read_owned(session, scope.peer)
        if type(owned) ~= 'table' then return nil end
        local ids = {}
        for _, id in pairs(owned) do
            if finite(id) and id >= 0 and id < 32767 and id == math.floor(id) then
                ids[#ids + 1] = id
                if #ids >= 4096 then break end
            end
        end
        if #ids > 256 then table.sort(ids) end
        local limit = math.min(#ids, 256)
        for idx = 1, limit do
            local id = ids[idx]
            if call(G.game_object_exists, session, id) == true
               and call(G.game_object_is_type, session, id, 'un6y1d') == true then
                local av = read_field(session, id, 'u4d1h9a')
                if av and call(G.game_object_exists, session, av) == true
                   and call(G.game_object_is_type, session, av, 'vvhx8ga') == true then
                    av_player, av_goid = id, av
                    return av_goid
                end
            end
        end
        av_goid = nil
        return nil
    end

    local function resolve_local_unit(session, avatar)
        if lu_stamp == now and lu_world == world and lu_avatar == avatar then
            return lu_unit
        end
        lu_stamp, lu_world, lu_avatar, lu_unit = now, world, avatar, nil
        for unit in pairs(lu_units) do lu_units[unit] = nil end
        if not avatar or not session or not live(world) then return nil end
        if call(G.game_object_exists, session, avatar) ~= true
           or call(G.game_object_is_type, session, avatar, 'vvhx8ga') ~= true then
            return nil
        end
        if read_field(session, avatar, 'state') ~= 0 then return nil end
        local pos = read_field(session, avatar, 'position')
        if not pos then return nil end
        local best, second, found = math.huge, math.huge, nil
        local vdist = method(V3, 'distance')
        for _, resource in ipairs(AVATAR_RESOURCES) do
            local hash = call(method(E.IdString64, 'from_hex'), resource)
            local list = hash and checked('World.units_by_resource (local avatar)', W.units_by_resource, world, hash)
            local n = 0
            for _, u in pairs(type(list) == 'table' and list or EMPTY) do
                n = n + 1
                if n > 8 then return nil end
                lu_units[u] = true
                if unit_ready_local(u) then
                    local p = call(U.world_position, u, 1)
                    local d = p and vdist and call(vdist, pos, p)
                    if finite(d) and d <= 2.2 then
                        if d < best then
                            second, best, found = best, d, u
                        elseif d < second then
                            second = d
                        end
                    end
                end
            end
            if found then break end
        end
        if second - best < 0.15 or (best > 0.6 and second < math.huge) then found = nil end
        lu_unit = found
        return found
    end

    local function enqueue(x, y, z, a, b, c, color)
        if queue_n >= 4096 then return end
        if not (finite(x) and finite(y) and finite(z) and finite(a) and finite(b) and finite(c)) then return end
        queue_n = queue_n + 1
        local s = queue[queue_n]
        if s then
            s[1], s[2], s[3], s[4], s[5], s[6], s[7] = x, y, z, a, b, c, color
        else
            queue[queue_n] = { x, y, z, a, b, c, color }
        end
    end

    local function engine(name, ...)
        if name == 'GameSession.objects_owned_by' then return read_owned(...) end
        if name == 'GameSession.game_object_field' then return read_field(...) end
        if name == 'Network.game_session' then return scope.session end
        if name == 'Network.peer_id' then return scope.peer end
        if name == 'GameSession.other_peers' or name == 'GameSession.peers' then
            local session = ...
            if not scope.hosting or scope.session ~= session then
                if stats then stats.blocked = stats.blocked + 1 end
                return nil
            end
        end
        if name == 'Vector3' then return vector(...) end
        local group, key = name:match('^([^.]+)%.(.+)$')
        if not group then return call(method(E, name), ...) end
        if group == 'Unit' then
            local u = ...
            if not live(world) or (units[u] and units[u] ~= world) then return nil end
            if call(U.alive, u) ~= true then return nil end
            if key:match('^animation_') or key == 'has_animation_state_machine' then
                if not ready(u) then return nil end
            end
            if key == 'world_position' or key == 'world_rotation' then
                local _, node = ...
                if not ready(u, node or 1) then return nil end
            end
            if key:match('^set_') and not (units[u] and live(units[u])) then
                return nil, 'unit is not owned by this addon'
            end
            if key == 'set_local_position' or key == 'set_local_scale' then
                local _, _, v = ...
                if not xyz(v) then return nil, 'nonfinite unit transform' end
            end
        elseif group == 'LineObject' then
            local obj = ...
            if key == 'dispatch' then
                local w, o = ...
                if not (lines[o] and lines[o] == w and live(w)) then return nil end
            elseif not (lines[obj] and live(lines[obj])) then
                return nil
            end
        elseif group == 'World' and key == 'units_by_resource' then
            local w = ...
            if not live(w) then return nil end
        elseif group == 'World' and key == 'create_line_object' then
            local w = ...
            if not live(w) then return nil end
            local obj, err = checked(name, W.create_line_object, ...)
            if obj then lines[obj] = w end
            return obj, err
        end
        local fn = method(E[group], key)
        if crash_call and traced_api[name] then return checked(name, fn, ...) end
        return call(fn, ...)
    end

    local function read_hand_pose(u)
        -- The unit must come from this frame's local-avatar lookup.
        if u ~= lu_unit or lu_stamp ~= now or not lu_units[u] or not ready(u) then return nil end
        if checked('Unit.has_animation_state_machine (hand pose)', U.has_animation_state_machine, u) ~= true then return nil end
        if checked('Unit.animation_has_variable (hand pose)', U.animation_has_variable, u, 'weapon_selected') ~= true then return nil end
        local index = checked('Unit.animation_find_variable (hand pose)', U.animation_find_variable, u, 'weapon_selected')
        if not finite(index) or index < 0 or index ~= math.floor(index) then return nil end
        return checked('Unit.animation_get_variable (hand pose)', U.animation_get_variable, u, index)
    end

    local function spawn(resource, x, y, z)
        if not live(world) or not (finite(x) and finite(y) and finite(z)) then return nil end
        local id = call(method(E.IdString64, 'from_hex'), resource)
        if not id then return nil, 'missing resource hash API' end
        local u, err = call(W.spawn_unit, world, id, vector(x, y, z))
        if u then units[u] = world end
        return u, err
    end

    local function despawn(u)
        local w = units[u]
        if w and live(w) and call(U.alive, u) == true then
            checked('World.destroy_unit (owned decal)', W.destroy_unit, w, u)
        end
        units[u] = nil
    end

    local function arc_palette(is_red)
        if is_red then return assets.palettes.red end
        return assets.palettes[cur_theme] or assets.palettes[1]
    end

    local function decal_tex(role, is_red)
        local T = assets.tex
        local pk = is_red and 'red' or cur_theme
        local rs = cur_ring_style
        if role == 'chain' then return T.s3_fill[cur_theme] end
        if role == 'inner' then
            if rs == 1 then return T.s1_inner[pk]
            elseif rs == 2 then return T.s3_fill[pk]
            else return T.s4_inner[pk] end
        end
        if rs == 1 then return T.s1_outer[pk]
        elseif rs == 2 then return T.s3_outer[pk]
        else return T.s4_outer[pk] end
    end

    local col_cache = {}
    shared.color_frame = 0
    local function cached_color(alpha, red, green, blue)
        local quant = math.floor(clamp(alpha, 255, 0, 255) / 4 + 0.5)
        local key = ((red * 256 + green) * 256 + blue) * 65 + quant
        local color = col_cache[key]
        if not color then
            color = E.Color(math.min(255, quant * 4), red, green, blue)
            col_cache[key] = color
        end
        return color
    end

    local host = {
        scope = scope,
        cfg = shared,
        assets = assets,
        arc_palette = arc_palette,
        decal_tex = decal_tex,
        log = function() end,
        save_table = save_table,
        load_table = load_table,
        call = engine,
        call_kind = function(name, _, ...) return engine(name, ...) end,
        has = function() return false end,
        time = function() return now end,
        world = function() return world end,
        world_id = function() return epoch or world end,
        in_mission = function() return live(world) end,
        color = function(red, green, blue, alpha) return cached_color(alpha, red, green, blue) end,
        line = enqueue,
        camera = function() return current_camera end,
        spawn = spawn,
        despawn = despawn,
        unit_alive = function(u)
            if not live(world) or (units[u] and units[u] ~= world) then return false end
            return call(U.alive, u) == true
        end,
        read_hand_pose = read_hand_pose,
        unit_kind = kind,
        unit_position = function(u, node)
            if not ready(u) then return nil end
            if node == nil then
                node = call(U.num_scene_graph_items, u) == 1 and 0 or 1
            end
            if ready(u, node) then return xyz(call(U.world_position, u, node)) end
        end,
        unit_node = function(u, name)
            if not ready(u) then return nil end
            if method(U, 'has_node') and call(U.has_node, u, name) ~= true then return nil end
            local n = call(U.node, u, name)
            if finite(n) and ready(u, n) then return n end
        end,
        screen = function() return call(A.back_buffer_size) end,
        setting = function() return nil end,
        mouse_down = function(button)
            if button == 'right' then return active_aim and active_aim.aiming == true end
            local m = call(method(E.Mouse, 'button_index') or method(E.Mouse, 'button_id'), button)
            local v = m ~= nil and call(method(E.Mouse, 'button'), m)
            return v == true or (type(v) == 'number' and v > 0.5)
        end,
        key_down = function(key)
            local id = call(method(E.Keyboard, 'button_index') or method(E.Keyboard, 'button_id'), key)
            local v = id ~= nil and call(method(E.Keyboard, 'button'), id)
            return v == 1 or v == true
        end,
    }

    -- Stuck C4 charge tracker (c4_charge unit: 9b75217d8312dd67; inner 3m / outer 7m)
    -- and MS-11 Solo Silo remote state (stratagem 92 / MiniMissile; inner 10m / outer 25m)
    local C4_CHARGE_HEX = '9b75217d8312dd67'
    local C4_DET_HEX = '51f50d6321f52f3d'
    local ARC_THROWER_HEX = '96de9cd50f7306e6'
    local SILO_HEX, SILO_RACK_HEX = 'dddb2910ff2b24e9', 'de18775fa447a9bf'
    local SOLO_SILO_W = {
        id = 'ms11_silo_remote', name = 'MS-11 Solo Silo', slot = 3,
        solid = 10, faint = 25, ring_only = true, silo_remote = true,
        m = 100, v = 500, drag = 0, g = 0, d = 20, life = 1.0, expire = false,
    }
    local SOLO_SILO_B = { v = 500, k = 0, g = 0, life = 1.0, expire = false }
    local c4_track, c4_next_id, c4_idle_next = {}, 0, 0
    local c4_pos_schema, last_c4_aim = {}, nil
    local silo_present, silo_check_next, silo_remote_ent = false, 0, nil
    local support_ent, support_preview, previous_support_preview
    local unit_fb = { ent = nil, slot = nil, w = nil, next_t = 0 }

    -- Read LIVE 3D world position of a networked c4_charge GameObject ONLY via schema-verified position field (8bbeb160).
    -- NEVER scans untyped game_object_field_batched entries (calling Vector3.to_elements on non-Vector3 crashes C++!).
    local function read_c4_live_pos(session, goid)
        if not (session and type(goid) == 'number' and goid > 0 and goid < 32767 and goid == math.floor(goid)) then
            return nil, false
        end
        if call(G.game_object_exists, session, goid) ~= true then
            return nil, true
        end
        local gtype = type(G.game_object_type) == 'function' and call(G.game_object_type, session, goid) or nil
        if not gtype then return nil, false end
        local sc = c4_pos_schema[gtype]
        if sc == nil then
            sc = false
            if type(N.object_info) == 'function' then
                local info = call(N.object_info, gtype)
                local fs = type(info) == 'table' and info.fields
                if type(fs) == 'table' then
                    for _, row in pairs(fs) do
                        local fid = type(row) == 'table' and type(row.id) == 'string' and row.id:lower():gsub('^0+', '')
                        local ftp = type(row) == 'table' and tonumber(row.type) or nil
                        if fid == '8bbeb160' and (ftp == nil or ftp == 3) then
                            sc = { kind = 'field', name = 'yapgpda' }
                            break
                        end
                    end
                end
            end
            c4_pos_schema[gtype] = sc
        end
        if not sc then return nil, false end
        local raw_v = read_field(session, goid, sc.name)
        if raw_v ~= nil then
            local vx, vy, vz = xyz(raw_v)
            if vx and (vx ~= 0 or vy ~= 0 or vz ~= 0) then
                return { vx, vy, vz }, false
            end
        end
        return nil, false
    end

    local charge_list, charge_pool, seen_charges = {}, {}, {}
    local function add_charge(id, px, py, pz, d2)
        local index = #charge_list + 1
        local row = charge_pool[index]
        if not row then
            row = { pos = {}, r = 7.0, inner = 3.0 }
            charge_pool[index] = row
        end
        row.id, row.d2 = id, d2
        row.pos[1], row.pos[2], row.pos[3] = px, py, pz
        charge_list[index] = row
    end

    local function c4_scan(session, player_pos, camera_pos, tower_ranges)
        local out = clear_list(charge_list)
        local ref = player_pos or camera_pos

        -- Source 1 (Primary): Stingray World.units_by_resource (FRESH IdString64 every scan — never cached!)
        -- Discovery of new C4 units is throttled at 250ms; already-tracked units update positions every frame.
        if live(world) and W.units_by_resource then
            local tracked_any = (next(c4_track) ~= nil)
            if now >= c4_idle_next then
                c4_idle_next = now + 0.25
                local hash = call(method(E.IdString64, 'from_hex'), C4_CHARGE_HEX)
                local list = hash and checked('World.units_by_resource (c4 charge)', W.units_by_resource, world, hash)
                if type(list) ~= 'table' or next(list) == nil then
                    if tracked_any then c4_track = {}; tracked_any = false end
                else
                    local seen = seen_charges
                    for unit in pairs(seen) do seen[unit] = nil end
                    local n_live = 0
                    for _, u in pairs(list) do
                        n_live = n_live + 1
                        if n_live > 64 then break end
                        local x, y, z = host.unit_position(u)
                        if finite(x) and finite(y) and finite(z) then
                            seen[u] = true
                            local st = c4_track[u]
                            if not st then
                                c4_next_id = c4_next_id + 1
                                c4_track[u] = {
                                    id = c4_next_id, born = now,
                                    px = x, py = y, pz = z, pt = now,
                                    stuck = false, slow_n = 0, flat_n = 0, vz = nil,
                                }
                            elseif not st.stuck then
                                local dt_u = now - st.pt
                                if dt_u >= 0.02 then
                                    local vx = (x - st.px) / dt_u
                                    local vy = (y - st.py) / dt_u
                                    local vz = (z - st.pz) / dt_u
                                    local spd2 = vx * vx + vy * vy + vz * vz
                                    local in_hand = player_pos ~= nil
                                        and ((x - player_pos[1]) ^ 2 + (y - player_pos[2]) ^ 2) < 0.7225
                                        and z > player_pos[3] + 0.65
                                    if not in_hand then
                                        if spd2 <= 4.0 then
                                            st.slow_n = st.slow_n + 1
                                        else
                                            st.slow_n = 0
                                        end
                                        if st.vz ~= nil and (now - st.born) >= 0.10 then
                                            local az = (vz - st.vz) / dt_u
                                            if math.abs(vz) < 4.0 and az > -4.5 then
                                                st.flat_n = st.flat_n + 1
                                            else
                                                st.flat_n = 0
                                            end
                                        end
                                        if st.slow_n >= 2 or st.flat_n >= 2 then
                                            st.stuck = true
                                        end
                                    end
                                    st.vz = vz
                                    st.px, st.py, st.pz, st.pt = x, y, z, now
                                end
                            else
                                st.px, st.py, st.pz, st.pt = x, y, z, now
                            end
                        end
                    end
                    for u in pairs(c4_track) do
                        if not seen[u] then c4_track[u] = nil end
                    end
                    tracked_any = (next(c4_track) ~= nil)
                end
            elseif tracked_any then
                for u, st in pairs(c4_track) do
                    local x, y, z = host.unit_position(u)
                    if finite(x) and finite(y) and finite(z) then
                        if not st.stuck then
                            local dt_u = now - st.pt
                            if dt_u >= 0.02 then
                                local vx = (x - st.px) / dt_u
                                local vy = (y - st.py) / dt_u
                                local vz = (z - st.pz) / dt_u
                                local spd2 = vx * vx + vy * vy + vz * vz
                                local in_hand = player_pos ~= nil
                                    and ((x - player_pos[1]) ^ 2 + (y - player_pos[2]) ^ 2) < 0.7225
                                    and z > player_pos[3] + 0.65
                                if not in_hand then
                                    if spd2 <= 4.0 then st.slow_n = st.slow_n + 1 else st.slow_n = 0 end
                                    if st.vz ~= nil and (now - st.born) >= 0.10 then
                                        local az = (vz - st.vz) / dt_u
                                        if math.abs(vz) < 4.0 and az > -4.5 then st.flat_n = st.flat_n + 1 else st.flat_n = 0 end
                                    end
                                    if st.slow_n >= 2 or st.flat_n >= 2 then st.stuck = true end
                                end
                                st.vz = vz
                                st.px, st.py, st.pz, st.pt = x, y, z, now
                            end
                        else
                            st.px, st.py, st.pz, st.pt = x, y, z, now
                        end
                    else
                        c4_track[u] = nil
                    end
                end
                tracked_any = (next(c4_track) ~= nil)
            end
            if tracked_any then
                for _, st in pairs(c4_track) do
                    if st.stuck then
                        local d2 = ref and ((st.px - ref[1]) ^ 2 + (st.py - ref[2]) ^ 2) or 0
                        if d2 <= 140 * 140 then
                            add_charge(st.id, st.px, st.py, st.pz, d2)
                        end
                    end
                end
            end
        end

        -- Source 2 (Backup): HD2Data c4_charge lifecycle (entity_spawned / entity_died)
        -- Uses schema-verified live position or predicted TH.c4 landing point (NEVER frozen spawn_pos at feet!).
        -- When Source 1 (World.units_by_resource) already sees live C4 units in the world, suppress predicted
        -- aim_pos ghosts so long throws / bounces never paint BOTH a predicted circle and the real stuck circle!
        local source1_live = (next(c4_track) ~= nil)
        local ent_list = tower_ranges and type(tower_ranges.c4_list) == 'function'
            and tower_ranges.c4_list(epoch, now, player_pos, session, scope.hosting and read_c4_live_pos or nil, last_c4_aim) or nil
        if type(ent_list) == 'table' then
            for i = 1, #ent_list do
                local c = ent_list[i]
                local p = c.pos
                if p and c.stuck and not (source1_live and c.predicted == true) then
                    local dup = false
                    for j = 1, #out do
                        local op = out[j].pos
                        if (p[1] - op[1]) ^ 2 + (p[2] - op[2]) ^ 2 <= 9.0 and math.abs(p[3] - op[3]) <= 4.0 then
                            dup = true; break
                        end
                    end
                    if not dup then
                        local d2 = ref and ((p[1] - ref[1]) ^ 2 + (p[2] - ref[2]) ^ 2) or 0
                        if d2 <= 140 * 140 then
                            add_charge('e' .. tostring(c.id), p[1], p[2], p[3], d2)
                        end
                    end
                end
            end
        end

        if #out == 0 then return nil end
        if #out > 1 then
            table.sort(out, nearer_charge)
            while #out > 24 do out[#out] = nil end
        end
        return out
    end

    local function check_silo_present(D, tower_ranges)
        if silo_present then return true end
        if tower_ranges and type(tower_ranges.has_silo) == 'function' and tower_ranges.has_silo(epoch) then
            silo_present = true
            return true
        end
        if now < silo_check_next then return false end
        silo_check_next = now + 0.5
        if type(D) == 'table' and type(D.stratagems) == 'function' then
            local all = call(D.stratagems)
            if type(all) == 'table' then
                for _, entry in ipairs(all) do
                    local sgs = type(entry) == 'table' and entry.stratagems or nil
                    if type(sgs) == 'table' then
                        for _, sg in ipairs(sgs) do
                            if type(sg) == 'table' and (sg.type == 98 or sg.name == 'MiniMissile' or sg.internal == 'MiniMissile') then
                                silo_present = true
                                return true
                            end
                        end
                    end
                end
            end
        end
        if live(world) and W.units_by_resource then
            for _, hx in ipairs({ SILO_HEX, SILO_RACK_HEX }) do
                local id = call(method(E.IdString64, 'from_hex'), hx)
                local list = id and checked('World.units_by_resource (solo silo)', W.units_by_resource, world, id)
                if type(list) == 'table' and next(list) ~= nil then
                    silo_present = true
                    return true
                end
            end
        end
        return false
    end

    local function battle_clear()
        if battle then call(battle.clear) end
    end

    local function battle_stop()
        if battle then call(battle.shutdown); battle = nil end
        battle_key, battle_time, battle_due = nil, nil, 0
    end

    local function read_stratagem_catalog()
        return D_ref and call(D_ref.stratagem_catalog)
    end

    host.stratagem_catalog = read_stratagem_catalog
    local battle_opts = { enemy_appearance = 2, stratagem_catalog = read_stratagem_catalog }
    local function battle_inner(elapsed, opts, tower_ranges, player_pos, camera_pos, c4_zones, silo_zones)
        if not battle then
            local bh = setmetatable({}, { __index = host })
            battle = require('mods/minimal_hud/blast_battle')(bh)
        end
        battle_opts.strat, battle_opts.hazards = opts.strat == true, opts.hazards == true
        battle_opts.ring_style, battle_opts.theme, battle_opts.glow = cur_ring_style, cur_theme, cur_glow
        battle_opts.towers = battle_opts.hazards and tower_ranges and tower_ranges.zones(epoch, player_pos or camera_pos) or nil
        battle_opts.tower_player, battle_opts.c4_player, battle_opts.silo_player = player_pos, player_pos, player_pos
        battle_opts.c4_zones, battle_opts.silo_zones = c4_zones, silo_zones
        battle_opts.c4_inner, battle_opts.silo_inner = opts.inner ~= false, opts.inner ~= false
        battle.update(elapsed, battle_opts)
    end

    local function battle_step(dt, opts, tower_ranges, player_pos, camera_pos, session)
        local c4_on = opts.nades == true and opts.nade_blast ~= false
        local silo_on = opts.strat == true or (opts.blast ~= false and gun_enabled('support', opts))
        if not (opts.strat == true or opts.hazards == true or c4_on or silo_on) then
            if next(c4_track) then c4_track = {} end
            battle_stop()
            return
        end
        if now < battle_retry then return end
        local key = (opts.strat == true and 1 or 0) + (opts.hazards == true and 2 or 0)
            + (c4_on and 4 or 0) + (silo_on and 8 or 0)
        if key ~= battle_key then
            battle_key = key
            battle_due = 0
        end
        if now + 1e-6 < battle_due then return end
        -- Enemy launch association needs a sample close to the barrel.
        battle_due = now + 1 / ((opts.load_level or 0) >= 1 and 15 or (opts.hazards == true and 30 or 25))
        local elapsed = battle_time and clamp(now - battle_time, dt, 0.001, 0.2) or dt
        battle_time = now
        local c4_zones = c4_on and c4_scan(session, player_pos, camera_pos, tower_ranges) or nil
        if not c4_on and next(c4_track) ~= nil then c4_track = {} end
        local silo_zones = silo_on and tower_ranges and type(tower_ranges.silo_list) == 'function'
            and tower_ranges.silo_list(epoch, now, player_pos, camera_pos) or nil
        if not (opts.strat == true or opts.hazards == true) and not c4_zones and not silo_zones then
            if battle then battle_clear() end
            return
        end
        local ok, err = pcall(battle_inner, elapsed, opts, tower_ranges, player_pos, camera_pos, c4_zones, silo_zones)
        if not ok then
            if not battle_error_logged then
                battle_error_logged = true
                print('[minimal_hud] blast battle error: ' .. tostring(err))
            end
            battle_clear()
            battle_retry = now + 3
        end
    end

    local last_opt_key, next_idle = nil, 0
    local is_hidden = true

    local function hide()
        if is_hidden and not dirty and queue_n == 0 then return end
        is_hidden = true
        if core then
            call(core.internals.park_all)
            call(core.internals.TOP.clear)
            core.internals.AIM.pts = nil
            core.internals.AIM.L = nil
        end
        if line and dirty and live(world) then
            call(L.reset, line)
            local z = vector(0, 0, 0)
            call(L.add_line, line, E.Color(0, 0, 0, 0), z, z)
            checked('LineObject.dispatch (clear trajectory)', L.dispatch, world, line)
        end
        dirty = false
        clear_queue()
        R.line_count = 0
    end

    local function abandon()
        frame_live_world = nil
        step_error_logged, battle_error_logged = false, false
        col_cache, shared.color_frame = {}, 0
        stats = nil
        -- The engine owns the old world and its resources during teardown.
        host.Glow = nil
        world, epoch, core, battle, line, dirty = nil, nil, nil, nil, nil, false
        clear_queue()
        queue, kinds, units, lines = {}, {}, {}, {}
        av_player, av_goid, av_next = nil, nil, 0
        lu_stamp, lu_world, lu_avatar, lu_unit, lu_units = nil, nil, nil, nil, {}
        c4_track, c4_next_id, c4_idle_next, last_c4_aim = {}, 0, 0, nil
        seen_charges = {}
        c4_pos_schema = {}
        silo_present, silo_check_next, silo_remote_ent = false, 0, nil
        support_ent, support_preview, previous_support_preview = nil, nil, nil
        unit_fb = { ent = nil, slot = nil, w = nil, next_t = 0 }
        current_camera, active_aim, last_opt_key, next_idle, is_hidden = nil, nil, nil, 0, true
        retry, battle_retry, battle_due, battle_time, battle_key, prev_t = 0, 0, 0, nil, nil, 0
        R.line_count, R.charge_from, R.weapon_key, R.session = 0, nil, nil, nil
    end

    local function release()
        frame_live_world = nil
        step_error_logged, battle_error_logged = false, false
        if not live(world) then abandon(); return end
        if host.Glow then call(host.Glow.quit, 'release') end
        host.Glow = nil
        battle_clear()
        battle = nil
        hide()
        local list = {}
        for u in pairs(units) do list[#list + 1] = u end
        for _, u in ipairs(list) do despawn(u) end
        for obj, w in pairs(lines) do
            if live(w) then checked('World.destroy_line_object (trajectory)', W.destroy_line_object, w, obj) end
        end
        abandon()
    end

    local function flush()
        if queue_n == 0 then
            if line and dirty and live(world) then
                call(L.reset, line)
                local z = vector(0, 0, 0)
                call(L.add_line, line, E.Color(0, 0, 0, 0), z, z)
                checked('LineObject.dispatch (clear trajectory)', L.dispatch, world, line)
            end
            dirty = false
            return
        end
        if not line then
            line = assert(checked('World.create_line_object (trajectory)', W.create_line_object, world, false), 'line creation failed')
            lines[line] = world
        end
        L.reset(line)
        for i = 1, queue_n do
            local s = queue[i]
            L.add_line(line, s[7], vector(s[1], s[2], s[3]), vector(s[4], s[5], s[6]))
            s[7] = nil
        end
        checked('LineObject.dispatch (trajectory)', L.dispatch, world, line)
        dirty = true
    end

    local function circle_3d(p, r, color)
        if not p or not finite(r) or r <= 0 then return end
        local cx, cy, cz = p[1], p[2], p[3] + 0.08
        local px, py = cx + r, cy
        for n = 1, CIRCLE_N do
            local nx, ny = cx + r * CIRCLE_COS[n], cy + r * CIRCLE_SIN[n]
            enqueue(px, py, cz, nx, ny, cz, color)
            px, py = nx, ny
        end
    end

    local SLOT_NUM = { primary = 1, secondary = 2, support = 3 }
    local SLOT_NAME = { [1] = 'primary', [2] = 'secondary', [3] = 'support' }

    local function held_binding(wm, held)
        if held and held.entity ~= nil and wm and wm.last_id == held.entity and wm.last_slot == held.slot then
            return wm.bound
        end
    end

    local function resolve_silo(I, held, binding, D, tower_ranges)
        if not held or held.slot ~= 'support' or held.ammo_type == 'heat'
           or (finite(held.capacity) and held.capacity > 1) or (finite(held.rounds) and held.rounds > 1) then
            return nil, false
        end
        local tid = binding and binding.t and binding.t.id
        if tid and wm_cat and ((wm_cat.SLOTS and wm_cat.SLOTS[tid]) or (wm_cat.RELOAD and wm_cat.RELOAD[tid])) then
            return nil, false
        end
        if not check_silo_present(D, tower_ranges) then return nil, false end
        if held.entity == nil or held.entity ~= silo_remote_ent then
            local pose = call(core.mdl.hand_pose, now)
            if pose ~= 1 and pose ~= 30 and pose ~= 36 then return nil, true end
            local hp = call(core.mdl.hand)
            if hp and I.GUN and I.GUN.nearest
               and (call(I.GUN.nearest, ARC_THROWER_HEX, hp, 0.85) or call(I.GUN.nearest, C4_DET_HEX, hp, 0.35)) then
                return nil, false
            end
            if held.entity ~= nil then silo_remote_ent = held.entity end
        end
        return { w = SOLO_SILO_W, b = SOLO_SILO_B, solid = SOLO_SILO_W.solid, faint = SOLO_SILO_W.faint, arc_only = true }
    end

    -- Safe dual-path weapon resolver: NEVER reads undeclared GameSession fields!
    -- Path 1: WM.bound -> core.mdl.hand_info (uses Network.object_info-gated wfield).
    -- Path 2: core.mdl.in_hand fallback (3D held unit + hand pose + WEAP.objs) —
    --         catches GP-20 Ultimatum, EAT-17, Grenadier Battlement, etc. even when WM doesn't bind!
    local bound_weapon = {}
    local function resolve_held_weapon(I, session, peer, w_hub, wm, c, seated, b, silo, excluded_id)
        local wslot = w_hub and w_hub.slot or nil
        local wslot_num = wslot and SLOT_NUM[wslot] or nil
        local reloading = w_hub and type(w_hub.reload) == 'table' and w_hub.reload.active == true
        local h = silo

        -- Path 1: Fast path via ds2_hud WM.bound (all field reads strictly via core.mdl.hand_info!)
        if not h and not seated and session and b and b.t then
            local tid = b.t.id
            local wdef = nil
            for _, cand in ipairs(I.WEAPONS) do
                if cand.id == tid then wdef = cand; break end
            end
            if wdef and not wdef.none and core.mdl.still(session, b.id, wdef) then
                bound_weapon.goid, bound_weapon.w = b.id, wdef
                h = core.mdl.hand_info(session, bound_weapon)
                -- Fallback mode override from WM.out if options field unavailable
                if h and wdef.modes and not h.mode and wm.out then
                    local mname = wm.out.ammo or wm.out.mode
                    if mname then
                        for _, md in pairs(wdef.modes) do
                            if md.name == mname then
                                h.mode = md.name
                                h.solid = md.solid or wdef.solid
                                h.faint = md.faint or wdef.faint
                                h.b = core.mdl.flight_of(wdef, md)
                                break
                            end
                        end
                    end
                end
            end
        end

        -- Path 2: BTM 1.2.6 native 3D-unit + hand-pose detector (handles GP-20 Ultimatum & all 23 weapons!)
        if not h and session and c then
            local h2 = call(core.mdl.in_hand, now, session, peer, c, seated)
            if h2 and h2.w and h2.w.id ~= excluded_id then
                if h2.w.seat or (not seated and (wslot == nil or h2.w.slot == wslot_num)) then
                    h = h2
                end
            end
        end

        if not h and not seated and w_hub and wslot_num and I.GUN and I.GUN.nearest then
            local ent = w_hub.entity
            local fb_w = nil
            local same_weapon = unit_fb.ent == ent and unit_fb.slot == wslot_num and unit_fb.excluded == excluded_id
            local use_cache = same_weapon
                and ((ent ~= nil and type(unit_fb.w) == 'table') or now < (unit_fb.next_t or 0))
            if use_cache then
                fb_w = unit_fb.w
            else
                local hp_fb = call(core.mdl.hand) or (finite(I.ME.x) and finite(I.ME.y) and finite(I.ME.z) and { I.ME.x, I.ME.y, I.ME.z + 1.35 } or nil)
                if hp_fb then
                    local pose = call(core.mdl.hand_pose, now)
                    local has_pose = (type(pose) == 'number' and pose ~= 0)
                    local rad = has_pose and 0.85 or 0.65
                    local best_w, best_d = nil, rad + 1
                    for _, cand in ipairs(I.WEAPONS) do
                        if cand.slot == wslot_num and cand.id ~= excluded_id and not cand.none and not cand.seat
                           and not cand.underbarrel and not cand.like and type(cand.unit) == 'string' then
                            local pose_ok = true
                            if has_pose and type(cand.poses) == 'table' then
                                pose_ok = false
                                for _, pv in ipairs(cand.poses) do
                                    if pv == pose then pose_ok = true; break end
                                end
                            end
                            if pose_ok then
                                local u_hit, d_hit = call(I.GUN.nearest, cand.unit, hp_fb, rad)
                                if u_hit and (d_hit or 0) < best_d then
                                    best_w, best_d = cand, d_hit or 0
                                end
                            end
                        end
                    end
                    fb_w = best_w or false
                    unit_fb.ent, unit_fb.slot, unit_fb.w, unit_fb.excluded = ent, wslot_num, fb_w, excluded_id
                    unit_fb.misses = best_w and 0 or math.min(3, (same_weapon and (unit_fb.misses or 0) or 0) + 1)
                    unit_fb.next_t = now + (best_w and 0.25 or 0.25 * 2 ^ (unit_fb.misses - 1))
                end
            end
            if type(fb_w) == 'table' then
                local md = fb_w.modes and fb_w.modes[0] or nil
                if fb_w.modes and b and b.t and b.t.id == fb_w.id and wm.out then
                    local mname = wm.out.ammo or wm.out.mode
                    if mname then
                        for _, mrow in pairs(fb_w.modes) do
                            if mrow.name == mname then md = mrow; break end
                        end
                    end
                end
                h = {
                    w = fb_w,
                    b = md and core.mdl.flight_of(fb_w, md) or fb_w,
                    solid = (md and md.solid) or fb_w.solid,
                    faint = (md and md.faint) or fb_w.faint,
                    mode = md and md.name or nil,
                    guided = fb_w.guided == true or nil,
                }
            end
        end

        if not h or not h.w then return nil end
        h.explosive = finite(h.solid) and finite(h.faint) and h.solid > 0 and h.faint > 0

        -- Safe Epoch charge radius interpolation (uses safe wfield via core.mdl.charge + Hub fallback)
        if h.w.charge then
            local hub_chg = nil
            if w_hub then
                if type(w_hub.charge) == 'number' then hub_chg = w_hub.charge
                elseif type(w_hub.charge) == 'table' then hub_chg = tonumber(w_hub.charge.value) end
            end
            if finite(hub_chg) and hub_chg > 0.01 then
                local ch = h.w.charge
                local f = clamp(hub_chg / 0.7, 0, 0, 1)
                h.solid = ch.min[1] + (ch.full[1] - ch.min[1]) * f
                h.faint = ch.min[2] + (ch.full[2] - ch.min[2]) * f
            else
                call(core.mdl.charge, h, session, now)
            end
        end

        if h.w.seat then return h, SLOT_NAME[h.w.slot] or 'support', false end
        local eff_slot = wslot or SLOT_NAME[h.w.slot] or 'support'
        return h, eff_slot, reloading
    end

    function R.ground_z(x, y)
        if not core or not core.internals or not core.internals.MAP then return nil end
        return call(core.internals.MAP.ground, x, y, now)
    end

    function R.clear()
        if not live(world) then abandon(); return end
        battle_clear()
        hide()
    end

    function R.set_live_world(w)
        frame_live_world = w
    end

    R.abandon = abandon
    R.shutdown = release

    local cam_buf = { fov = math.rad(60) }
    local tmp_cam, tmp_fwd, tmp_raw, tmp_imp = {}, {}, {}, {}
    local raw_spare, raw_reserve = {}, {}
    local function plausible(v, near, max_d, feet)
        if not v or not feet then return false end
        if v[3] < feet[3] - 0.25 or v[3] > feet[3] + 4 then return false end
        return not near or (v[1] - near[1]) ^ 2 + (v[2] - near[2]) ^ 2 + (v[3] - near[3]) ^ 2 <= max_d * max_d
    end

    local function step_inner(w, ep, me, wm, D, opts, idle_hz, seat_context, tower_ranges, session, peer)
        if not (W.create_line_object and W.destroy_line_object and L.add_line and L.reset and L.dispatch) then
            hide(); R.status = 'NO LINEOBJ'; return
        end
        if not core then
            world, epoch = w, ep
            core = require('mods/minimal_hud/blast_core')(host)
            core.mdl.new_world(ep or w, now)
        end

        local I = core.internals
        local cfg = I.cfg
        local dt = clamp(now - prev_t, 1 / 60, 0.001, 0.1)
        prev_t = now

        local aim = opts.aim or (type(D) == 'table' and call(D.aim) or nil)
        local player = me or (type(D) == 'table' and call(D.player)) or nil
        active_aim, current_camera = aim, nil
        local cam = type(aim) == 'table' and aim.frozen ~= true and point(aim.camera, tmp_cam)
        local f = cam and point(aim.forward, tmp_fwd)
        local fl = f and math.sqrt(f[1] * f[1] + f[2] * f[2] + f[3] * f[3])
        if fl and fl >= 0.001 then
            cam_buf.x, cam_buf.y, cam_buf.z = cam[1], cam[2], cam[3]
            cam_buf.fx, cam_buf.fy, cam_buf.fz = f[1] / fl, f[2] / fl, f[3] / fl
            current_camera = cam_buf
        end

        if type(aim) == 'table' and aim.frozen == true then
            if R.status ~= 'FROZEN' then battle_clear() end
            hide(); R.status = 'FROZEN'; return
        end
        local p = point(type(player) == 'table' and player.position or nil)
        if type(player) == 'table' and tower_ranges and type(tower_ranges.check_silo_rounds) == 'function' then
            local wh_now = type(player.weapon) == 'table' and player.weapon or nil
            local sup_ent = type(player.loadout) == 'table' and type(player.loadout.support) == 'table'
                and player.loadout.support.entity or nil
            tower_ranges.check_silo_rounds(epoch, now, wh_now and wh_now.entity or nil, wh_now and wh_now.rounds or nil, sup_ent)
        end
        battle_step(dt, opts, tower_ranges, p, cam, session)

        if type(player) ~= 'table' or player.alive == false then
            hide(); R.status = 'WAIT PLAYER'; return
        end

        I.S.frame = I.S.frame + 1
        cfg.len = clamp(opts.length, 350, 100, 500)
        cfg.arc_look = math.floor(clamp(opts.arc_style, 1, 1, 2))
        cfg.arc_alpha = clamp(opts.arc_alpha, 100, 5, 100)
        cfg.arc_width = clamp(opts.arc_width, 100, 25, 300)
        cfg.memory = opts.blast ~= false
        cfg.core = opts.inner ~= false
        cfg.ring = opts.landing == false and 4 or 1
        cfg.speed = 3
        cfg.arc = true
        cfg.show_arc = opts.arc ~= false
        cfg.backup = opts.blast ~= false
        cfg.style = shared.style
        local opt_key = (opts.landing ~= false and 1 or 0) + (opts.first_person ~= false and 2 or 0)
        if opt_key ~= last_opt_key then
            last_opt_key = opt_key
            core.mdl.apply_options({
                oval_mode = 1,
                landing = opts.landing ~= false,
                first_person = opts.first_person ~= false,
                aim_by = 2,
            })
        end

        if p then
            I.ME.x, I.ME.y, I.ME.z = p[1], p[2], p[3]
            I.ME.net = p
        end

        local B = battle and battle.internals
        local bg_active = B and (opts.strat == true or opts.hazards == true)
            and (next(B.Track.items) ~= nil or next(B.Enemy.items) ~= nil
                 or #B.Net.balls > 0 or #B.Net.hellbombs > 0 or #B.Mission.rigs > 0)

        local c = current_camera
        if not c then
            if bg_active then I.MAP.step(now) end
            hide(); R.status = 'WAIT CAM'; return
        end

        -- A machine gun or an exosuit cockpit cannot use a handheld weapon's preview.
        -- Battle's separate impact warnings have already updated above.
        if seat_context == 'blocked' then
            if bg_active then I.MAP.step(now) end
            hide()
            R.weapon_key, R.charge_from = nil, nil
            R.status = 'MOUNTED'
            return
        end

        core.mdl.vel_note(now)
        if tmp_raw == I.GM.last or tmp_raw == I.XH.last then
            if raw_spare == I.GM.last or raw_spare == I.XH.last then
                tmp_raw, raw_reserve = raw_reserve, tmp_raw
            else
                tmp_raw, raw_spare = raw_spare, tmp_raw
            end
        end
        local raw = aim.camera_hit == true and point(aim.camera_point, tmp_raw) or nil
        core.mdl.gm_sample(now, raw)
        I.LIP.note(now, raw)

        local held = type(player.weapon) == 'table' and player.weapon or nil
        local slot, held_ent = held and held.slot, held and held.entity
        if not seat_context and aim.aiming == true and slot == 'support' and held_ent ~= nil
           and aim.avatar == player.entity and aim.weapon ~= nil and aim.weapon ~= held_ent then
            if bg_active then I.MAP.step(now) end
            hide(); R.status = 'SWITCHING'; return
        end
        if idle_hz and not aim.aiming and slot ~= 'held_item' and slot ~= 'slot_0c'
           and slot ~= 'slot_1c' and slot ~= 'slot_20'
           and R.status == 'IDLE' and now < next_idle then
            if bg_active then I.MAP.step(now) end
            return
        end
        next_idle = idle_hz and now + 1 / idle_hz or 0
        local avatar = resolve_avatar(session)
        I.ME.unit = resolve_local_unit(session, avatar)
        if I.WEAP.avatar ~= avatar then I.GUN.u, I.GUN.at = nil, 0 end
        I.WEAP.avatar = avatar
        local binding = held_binding(wm, held)
        local want_allies = scope.hosting and aim.aiming == true and slot == 'support'
            and not binding and gun_enabled('support', opts)
        if avatar or opts.nades == true then core.mdl.scan_weapons(now, session, peer, want_allies) end
        clear_queue()

        local silo, pending_silo
        if not seat_context and aim.aiming == true and slot == 'support' then
            if held_ent ~= nil and support_ent ~= held_ent then
                previous_support_preview = support_preview or previous_support_preview
                support_ent, support_preview = held_ent, nil
            end
            silo, pending_silo = resolve_silo(I, held, binding, D, tower_ranges)
        end

        -- 1. Throwables (Grenades / Throwing Knives / C4 / Stratagem Balls)
        cfg.memory = opts.nade_blast ~= false
        cfg.backup = opts.nade_blast ~= false
        local holding_silo = silo ~= nil or (silo_remote_ent ~= nil and held_ent == silo_remote_ent)
        local thrown, hth = core.mdl.throw_step(
            now, c, raw, dt, avatar,
            opts.nades == true,
            opts.ball_arc == true,
            aim.aiming == true,
            holding_silo
        )
        if thrown then
            is_hidden = false
            R.weapon_key = 'THROW:' .. tostring(hth and hth.w and hth.w.name or '')
            I.MAP.step(now)
            local sh = I.SM
            local center = sh and sh.p
            -- Record latest C4 predicted landing spot for Tier-2 stuck-C4 fallback (used ONLY if GameSession has no live Vector3!)
            if hth and hth.w and hth.w.name == 'C4' then
                local lp = center or (I.AIM and I.AIM.L and I.AIM.L.p)
                if lp and finite(lp[1]) and finite(lp[2]) and finite(lp[3]) then
                    last_c4_aim = { pos = { lp[1], lp[2], lp[3] }, at = now, from = p and { p[1], p[2], p[3] } or nil, used = false }
                end
            end
            local rr = sh and (sh.faint or (hth and hth.faint))
            local actual = I.C.faint and I.C.faint.out == true
            if cfg.memory and center and finite(rr) and rr > 0 and (not actual or I.SM.far) then
                local pal = arc_palette(I.SM.red == true)
                circle_3d(center, rr, cached_color(I.SM.red and 225 or 195, pal.p[1], pal.p[2], pal.p[3]))
                if cfg.core and hth and hth.solid and hth.solid > 0 and hth.solid < 0.7 * rr then
                    circle_3d(center, hth.solid, cached_color(I.SM.red and 240 or 210, pal.s[1], pal.s[2], pal.s[3]))
                end
            end
            flush()
            R.line_count = queue_n
            R.status = 'THROW'
            return
        end

        -- 2. Handheld and positively identified seat weapons.
        cfg.memory = opts.blast ~= false
        cfg.backup = opts.blast ~= false
        if aim.aiming ~= true then
            if bg_active then I.MAP.step(now) end
            hide(); R.status = 'IDLE'; return
        end
        is_hidden = false

        -- A lingering hand pose or nearby model cannot bind the previous support weapon to the new entity.
        local excluded_id = pending_silo and previous_support_preview or nil
        local gun_cand, eff_slot, reloading = resolve_held_weapon(I, session, peer, held, wm, c,
            seat_context == 'grenadier' or seat_context == 'seat', binding, silo, excluded_id)
        local map_active = (gun_cand ~= nil and not gun_cand.guided and not gun_cand.w.silo_remote) or bg_active
        if map_active then I.MAP.step(now) end

        if not gun_cand or not gun_enabled(eff_slot, opts) then
            hide(); R.status = 'IDLE'; return
        end
        if eff_slot == 'support' and (tonumber(opts.support_mode) or 1) == 1 and not gun_cand.explosive then
            hide(); R.status = 'NON-EXPLOSIVE'; return
        end
        if gun_cand.guided then
            hide(); R.status = 'GUIDED'; return
        end
        if reloading and gun_cand.w.kneel then
            hide(); R.status = 'RELOADING'; return
        end

        local wkey = tostring(gun_cand.goid or '') .. '/' .. tostring(gun_cand.w.id) .. '/' .. tostring(gun_cand.mode or '')
        if not seat_context and slot == 'support' and held_ent ~= nil then support_preview = gun_cand.w.id end
        if R.weapon_key ~= wkey then
            call(I.park_all)
            R.weapon_key = wkey
            I.GUN.u, I.GUN.at = nil, 0
            R.charge_from = nil
        end

        local hp = core.mdl.hand()
        local feet = p
        if not plausible(hp, feet, 4, feet) then
            -- Fallback hand origin if bone unavailable in first-person transition
            if feet then hp = { feet[1], feet[2], feet[3] + 1.42 } else hide(); return end
        end
        if I.GUN.u ~= nil and call(U.alive, I.GUN.u) ~= true then
            I.GUN.u, I.GUN.at = nil, 0
        end
        local muzzle = call(I.GUN.muzzle, gun_cand.w, hp, now)
        if muzzle and not plausible(muzzle, hp, 2.5, feet) then
            muzzle = nil
            I.GUN.u, I.GUN.at = nil, 0
        end
        local from = muzzle or hp
        I.AIM.from, I.AIM.exact = from, muzzle ~= nil
        I.AIM.cam_d = math.sqrt((hp[1] - c.x) ^ 2 + (hp[2] - c.y) ^ 2 + (hp[3] - c.z) ^ 2)
        I.AIM.near_at = I.AIM.cam_d < I.GUN.first and (I.AIM.near_at or now) or nil
        I.AIM.first = I.AIM.near_at ~= nil and now - I.AIM.near_at >= I.GUN.first_hold

        local x = I.XH.aim(c, raw, not raw, now, true)
        I.XH.last = raw
        I.XC.wmode = false
        I.XC.raw = nil
        if session and avatar then call(I.crosshair, now, session, c) end
        local ax, lx, kept = x, x, I.XH.kept
        if not gun_cand.w.seat then
            local wa, wl, wk = I.XC.weapon(c, now)
            if wa then ax, lx, kept, I.XC.wmode = wa, wl, wk, true end
        end

        local pts, landing
        if gun_cand.w.silo_remote then
            local tp = nil
            if aim.avatar == player.entity and player.weapon
               and aim.weapon and aim.weapon == player.weapon.entity then
                local imp = point(aim.impact, tmp_imp)
                if imp and (imp[1] ~= 0 or imp[2] ~= 0 or imp[3] ~= 0) then
                    local idx, idy, idz = imp[1] - from[1], imp[2] - from[2], imp[3] - from[3]
                    local id2 = idx * idx + idy * idy + idz * idz
                    if id2 >= 0.25 and id2 <= 650 * 650 then tp = imp end
                end
            end
            if not tp then tp = raw end
            if not tp then
                hide(); R.status = 'SILO SKY'; return
            end
            local dx, dy, dz = tp[1] - from[1], tp[2] - from[2], tp[3] - from[3]
            local d_tp = math.sqrt(dx * dx + dy * dy + dz * dz)
            if not finite(d_tp) or d_tp > 650 then
                hide(); R.status = 'SILO FAR'; return
            end
            pts = { { from[1], from[2], from[3], 0, 0 }, { tp[1], tp[2], tp[3], d_tp / 500, d_tp } }
            landing = { p = { tp[1], tp[2], tp[3], d_tp / 500, d_tp }, how = 'impact', armed = true }
            if tower_ranges and type(tower_ranges.note_silo_aim) == 'function' then
                local wh = type(player) == 'table' and type(player.weapon) == 'table' and player.weapon or nil
                local trig = host.mouse_down and host.mouse_down('left') == true or false
                tower_ranges.note_silo_aim(epoch, now, tp, wh and wh.entity or nil, wh and wh.rounds or nil, trig)
            end
        else
            local ends
            pts, ends = I.arc(c, from, gun_cand.b, ax, cfg.len, core.mdl.my_velocity(), muzzle ~= nil)
            local impact
            if gun_cand.w.ring_only and aim.avatar == player.entity and player.weapon
               and aim.weapon and aim.weapon == player.weapon.entity then
                impact = point(aim.impact, tmp_imp)
            end
            landing = I.landing(pts, ends, lx, c, now, gun_cand, impact)
            landing.kept = kept
        end
        I.AIM.pts, I.AIM.L = pts, landing

        clear_queue()
        core.mdl.show(gun_cand, landing, pts, c, now, dt, false)

        -- Far-distance theme-colored 3D fallback ring beyond game decal LOD cutoff
        local sh = I.SM
        local center = sh and sh.p
        local rr = sh and (sh.faint or gun_cand.faint)
        local actual = I.C.faint and I.C.faint.out == true
        if cfg.memory and (not gun_cand.w.per or gun_cand.w.per.circle)
           and center and finite(rr) and rr > 0 and (not actual or I.SM.far) then
            local pal = arc_palette(I.SM.red == true)
            local col_o = cached_color(I.SM.red and 225 or 195, pal.p[1], pal.p[2], pal.p[3])
            circle_3d(center, rr, col_o)
            if cfg.core and gun_cand.solid and gun_cand.solid < 0.7 * rr then
                local col_i = cached_color(I.SM.red and 240 or 210, pal.s[1], pal.s[2], pal.s[3])
                circle_3d(center, gun_cand.solid, col_i)
            end
        end

        flush()
        R.line_count = queue_n
        R.status = 'DRAWING'
    end

    function R.step(t, mission, me, wm, D, opts, theme_id, idle_hz, trace, seat_context, tower_ranges)
        now, crash_call = t, trace
        opts = opts or EMPTY
        if type(D) == 'table' then D_ref = D end
        if not mission or mission.in_mission ~= true then
            abandon(); R.status = 'NO MISSION'; return
        end
        local w = call(A.main_world)
        if not live(w) then
            abandon(); R.status = 'WAIT WORLD'; return
        end
        local ep = mission.epoch
        if world ~= w or epoch ~= ep then
            local current_live = frame_live_world == w
            abandon()
            if current_live then frame_live_world = w end
        end
        shared.color_frame = shared.color_frame + 1
        local bc = math.floor(tonumber(opts.color) or tonumber(theme_id) or 1)
        cur_theme = math.max(1, math.min(5, bc))
        cur_ring_style = math.max(1, math.min(3, math.floor(tonumber(opts.ring_style) or 2)))
        cur_glow = math.max(1, math.min(5, math.floor(tonumber(opts.glow) or 3)))
        shared.theme = cur_theme
        shared.ring_style = cur_ring_style
        shared.style = (cur_ring_style == 3) and 2 or 1
        if host.Glow then
            if shared.glow ~= cur_glow then call(host.Glow.set, cur_glow) end
        else
            shared.glow = cur_glow
        end

        if opts.on == false then
            if R.status ~= 'DISABLED' then
                battle_stop()
                hide()
            end
            R.status = 'DISABLED'
            frame_live_world = nil
            return
        end
        if now < retry then hide(); frame_live_world = nil; return end

        local session = call(N.game_session)
        if not session or call(G.in_session, session) ~= true then
            abandon(); R.status = 'WAIT SESSION'; return
        end
        local peer = call(N.peer_id)
        local changed = Scope.update(scope, session, peer, call(host_id, session))
        if changed and R.session then
            if R.session ~= session then
                abandon()
            else
                battle_clear()
                av_player, av_goid, av_next = nil, nil, 0
                if core then
                    local state = core.internals
                    state.AIM.h, state.WEAP.avatar, state.WEAP.objs, state.WEAP.queue = nil, nil, {}, {}
                    state.WEAP.next = 0
                end
                hide()
            end
        end
        if not scope.peer then hide(); R.status = 'WAIT PEER'; frame_live_world = nil; return end
        R.session = session
        update_stats(opts.net_stats == true, changed)

        for key in pairs(col_cache) do col_cache[key] = nil end
        local ok, err = pcall(step_inner, w, ep, me, wm, D, opts, idle_hz, seat_context, tower_ranges, session, peer)
        for key in pairs(col_cache) do col_cache[key] = nil end
        frame_live_world = nil
        if not ok then
            local logged_step, logged_battle = step_error_logged, battle_error_logged
            call(release)
            step_error_logged, battle_error_logged = true, logged_battle
            if not logged_step then print('[minimal_hud] blast step error: ' .. tostring(err)) end
            world, epoch = w, ep
            retry = now + 2
            R.status = 'RECOVERING'
        end
    end

    return R
end

-- Track copied Hub positions. Only the shared blast painter owns and manipulates decal units.
function Module.new_towers()
    local tesla, spire, weapon = '74599e56f72f9d7e', '1448d494665d01a0', '0d382ae7ffea9d45'
    local defs = {
        [tesla] = 20, [spire] = 25, [weapon] = 25,
    }
    local R = {}
    local epoch, entries, calls = nil, {}, {}
    local c4_entries, silo_seen = {}, false
    local charge_entries, silo_rows, tower_candidates, tower_rows = {}, {}, {}, {}
    local silo_pods, silo_strikes, silo_next_id, silo_aim, silo_wall = {}, {}, 0, nil, nil
    local SILO_FLASH, SILO_OUTER, SILO_INNER = 0.6, 25.0, 10.0

    local function entity_id_ok(v)
        -- Stingray packs (generation << 22) | index into a uint32 (e.g. 4,195,873+).
        -- Do NOT use coordinate finite() (< 1e6), which drops every recycled slot after gen 0.
        return type(v) == 'number' and v == v and v >= 0 and v < 4294967296 and v == math.floor(v)
    end

    local function data_point(p)
        if type(p) == 'table' and finite(p.x) and finite(p.y) and finite(p.z)
           and (p.x ~= 0 or p.y ~= 0 or p.z ~= 0)
           and math.abs(p.x) < 10000 and math.abs(p.y) < 10000 and math.abs(p.z) < 10000 then
            return {p.x, p.y, p.z}
        end
    end

    local function entity_live_point(ent, fallback)
        if type(ent) == 'table' then
            if type(ent.position) == 'function' then
                local p = data_point(call(ent.position, ent))
                if p then return p end
            end
            local p = data_point(ent.pos)
            if p then return p end
        end
        return fallback
    end

    function R.reset()
        clear_list(charge_entries); clear_list(silo_rows)
        clear_list(tower_candidates); clear_list(tower_rows)
        epoch, entries, calls = nil, {}, {}
        c4_entries, silo_seen = {}, false
        silo_pods, silo_strikes, silo_next_id, silo_aim, silo_wall = {}, {}, 0, nil, nil
    end

    local function sync(mission)
        if not finite(mission) or (epoch and mission < epoch) then return false end
        if mission ~= epoch then
            R.reset()
            epoch = mission
        end
        return true
    end

    local function nearest_silo_pod(tp)
        local best_p, best_d2 = nil, math.huge
        for id, pod in pairs(silo_pods) do
            if pod.entity and type(pod.entity.is_valid) == 'function' and call(pod.entity.is_valid, pod.entity) == false then
                silo_pods[id] = nil
            elseif pod.pos then
                if tp then
                    local dx, dy, dz = pod.pos[1] - tp[1], pod.pos[2] - tp[2], pod.pos[3] - tp[3]
                    local d2 = dx * dx + dy * dy + dz * dz
                    if d2 < best_d2 then best_d2, best_p = d2, pod.pos end
                elseif not best_p then
                    best_p = pod.pos
                end
            end
        end
        return best_p
    end

    local function silo_eta(silo_pos, tp)
        if silo_pos and tp then
            local dx, dy, dz = tp[1] - silo_pos[1], tp[2] - silo_pos[2], tp[3] - silo_pos[3]
            local dist = math.sqrt(dx * dx + dy * dy + dz * dz)
            if finite(dist) then
                return math.max(2.2, math.min(10.0, 1.6 + dist / 75.0))
            end
        end
        return 3.8
    end

    local function spawn_silo_strike(at, tp, silo_pos, launch_confirmed, fired_confirmed)
        local count, oldest, oldest_id = 0, math.huge, nil
        for id, st in pairs(silo_strikes) do
            count = count + 1
            local b = st.born or 0
            if b < oldest then oldest, oldest_id = b, id end
        end
        if count >= 8 and oldest_id ~= nil then silo_strikes[oldest_id] = nil end
        silo_next_id = silo_next_id + 1
        local total = silo_eta(silo_pos, tp)
        silo_strikes[silo_next_id] = {
            id = silo_next_id,
            source = silo_aim and silo_aim.ent or nil,
            pos = { tp[1], tp[2], tp[3] },
            silo_pos = silo_pos and { silo_pos[1], silo_pos[2], silo_pos[3] } or nil,
            had_pod_pos = silo_pos ~= nil,
            r = SILO_OUTER,
            inner = SILO_INNER,
            born = at,
            total = total,
            ends = at and (at + total) or nil,
            launch_confirmed = launch_confirmed == true,
            fired_confirmed = fired_confirmed == true,
            detonated_at = nil,
        }
        return silo_strikes[silo_next_id]
    end

    function R.note_silo(e, dead)
        if type(e) ~= 'table' then return end
        if e.mission ~= nil and not sync(e.mission) then return end
        if dead then
            if entity_id_ok(e.entity_id) then silo_pods[e.entity_id] = nil end
            return
        end
        silo_seen = true
        if entity_id_ok(e.entity_id) then
            local ent = type(e.entity) == 'table' and e.entity or nil
            local p = data_point(e.position) or entity_live_point(ent, nil)
            if p or ent then
                local prior = silo_pods[e.entity_id]
                silo_pods[e.entity_id] = {
                    pos = p or (prior and prior.pos),
                    entity = ent or (prior and prior.entity),
                }
            end
        end
    end

    function R.has_silo(mission)
        if not sync(mission) then return false end
        return silo_seen == true
    end

    function R.note_silo_aim(mission, now_t, tp, ent, rounds, trigger_down)
        if not sync(mission) or not finite(now_t) or type(tp) ~= 'table' then return end
        if not (finite(tp[1]) and finite(tp[2]) and finite(tp[3])) then return end
        silo_wall = now_t
        local same_ent = silo_aim and silo_aim.ent == ent
        local keep_fired = same_ent and silo_aim.fired
        local trig_at = (trigger_down == true) and now_t or (same_ent and silo_aim.trigger_at or nil)
        silo_aim = {
            strike_id = same_ent and silo_aim.strike_id or nil,
            pos = { tp[1], tp[2], tp[3] },
            at = now_t,
            ent = ent,
            rounds = rounds,
            trigger_at = trig_at,
            fired = keep_fired == true,
        }
    end

    function R.check_silo_rounds(mission, now_t, ent, rounds, support_ent)
        if not sync(mission) or not finite(now_t) then return end
        silo_wall = now_t
        if not (silo_aim and silo_aim.pos and not silo_aim.fired) then return end
        local dropped_rounds = silo_aim.ent ~= nil and ent == silo_aim.ent
            and silo_aim.rounds == 1 and rounds == 0
            and (now_t - silo_aim.at) <= 2.0
        local consumed_after_trigger = silo_aim.trigger_at ~= nil
            and (now_t - silo_aim.trigger_at) <= 1.5
            and silo_aim.ent ~= nil and ent ~= silo_aim.ent and support_ent ~= silo_aim.ent
        if dropped_rounds or consumed_after_trigger then
            silo_aim.fired = true
            R.note_silo_fired({ mission = mission, local_player = true })
        end
    end

    function R.note_silo_fired(e)
        if type(e) ~= 'table' then return end
        if e.mission ~= nil and not sync(e.mission) then return end
        silo_seen = true
        if not (silo_aim and silo_aim.pos) then return end
        if silo_aim.strike_id then return end
        local now_t = silo_wall or silo_aim.at
        if silo_wall and (silo_wall - silo_aim.at) > 4.5 then return end
        local tp = silo_aim.pos
        for _, st in pairs(silo_strikes) do
            if not st.detonated_at then
                local age = (now_t and st.born) and math.abs(now_t - st.born) or 0
                local dx, dy = st.pos[1] - tp[1], st.pos[2] - tp[2]
                if age <= 2.0 and dx * dx + dy * dy <= 64.0 then
                    st.fired_confirmed = true
                    silo_aim.fired = true
                    silo_aim.strike_id = st.id
                    return
                end
            end
        end
        silo_aim.fired = true
        silo_aim.strike_id = spawn_silo_strike(now_t, tp, nearest_silo_pod(tp), false, true).id
    end

    function R.note_silo_launch(e)
        if type(e) ~= 'table' then return end
        if e.mission ~= nil and not sync(e.mission) then return end
        if e.local_player ~= true and e.creditor_peer ~= nil then return end
        silo_seen = true
        local lp = data_point(e.position)
        local now_t = silo_wall or (silo_aim and silo_aim.at) or nil
        -- Enrich an already-created strike from player_fired within 2.5s instead of duplicating
        local best_st, best_age = nil, 2.6
        for _, st in pairs(silo_strikes) do
            if not st.detonated_at and not st.launch_confirmed then
                local age = (now_t and st.born) and math.abs(now_t - st.born) or 0
                if age < best_age then best_age, best_st = age, st end
            end
        end
        if best_st then
            best_st.launch_confirmed = true
            if lp then
                best_st.silo_pos = lp
                if not best_st.had_pod_pos then
                    best_st.had_pod_pos = true
                    local new_total = silo_eta(lp, best_st.pos)
                    best_st.total = math.max(best_st.total, new_total)
                    if best_st.born then
                        best_st.ends = math.max((now_t or best_st.born) + 0.6, best_st.born + new_total)
                    end
                end
            end
            if silo_aim and silo_aim.ent == best_st.source then
                silo_aim.fired, silo_aim.strike_id = true, best_st.id
            end
            return
        end
        if not (silo_aim and silo_aim.pos) then return end
        if silo_aim.fired or silo_aim.strike_id then return end
        if silo_wall and (silo_wall - silo_aim.at) > 5.0 then return end
        if e.local_player ~= true and (not silo_aim.trigger_at or now_t - silo_aim.trigger_at > 1.5) then return end
        silo_aim.fired = true
        silo_aim.strike_id = spawn_silo_strike(now_t, silo_aim.pos, lp or nearest_silo_pod(silo_aim.pos), true, false).id
    end

    function R.note_silo_detonation(e)
        if type(e) ~= 'table' then return end
        if e.mission ~= nil and not sync(e.mission) then return end
        if e.local_player ~= true and e.creditor_peer ~= nil then return end
        local dp = data_point(e.position)
        local radius = e.local_player == true and 50 or 12
        local best_st, best_d2, candidates = nil, radius * radius, 0
        local oldest_st, oldest_born = nil, math.huge
        for _, st in pairs(silo_strikes) do
            if not st.detonated_at then
                local b = st.born or 0
                if b < oldest_born then oldest_born, oldest_st = b, st end
                if dp then
                    local dx, dy = st.pos[1] - dp[1], st.pos[2] - dp[2]
                    local d2 = dx * dx + dy * dy
                    if d2 <= radius * radius then candidates = candidates + 1 end
                    if d2 <= best_d2 then best_d2, best_st = d2, st end
                end
            end
        end
        if e.local_player ~= true and candidates ~= 1 then return end
        local hit = best_st or (e.local_player == true and oldest_st or nil)
        if hit then
            hit.detonated_at = silo_wall or true
            if dp and best_st then
                hit.pos = { dp[1], dp[2], dp[3] }
            end
        end
    end

    local function earlier_silo(first, second) return first.id < second.id end

    function R.silo_list(mission, now_t, player_pos, camera_pos)
        if not sync(mission) or not finite(now_t) then return nil end
        silo_wall = now_t
        local out = clear_list(silo_rows)
        if next(silo_strikes) == nil then return nil end
        local ref = camera_pos or player_pos
        for id, st in pairs(silo_strikes) do
            if st.born == nil then
                st.born = now_t
                st.ends = now_t + st.total
            end
            if st.detonated_at == true then st.detonated_at = now_t end
            if (st.detonated_at and now_t - st.detonated_at > SILO_FLASH)
               or (not st.detonated_at and now_t - st.born > math.max(st.total + 4.5, 12.0)) then
                silo_strikes[id] = nil
            else
                local d2 = ref and ((st.pos[1] - ref[1]) ^ 2 + (st.pos[2] - ref[2]) ^ 2) or 0
                local row = st.row
                if not row then row = { id = st.id }; st.row = row end
                row.pos, row.r, row.inner = st.pos, st.r, st.inner
                row.flash, row.far = not not st.detonated_at, d2 > 75 * 75
                row.left, row.total = row.flash and 0 or nil, row.flash and st.total or nil
                out[#out + 1] = row
            end
        end
        if #out == 0 then return nil end
        if #out > 1 then
            table.sort(out, earlier_silo)
        end
        return out
    end

    function R.note_c4(e, dead)
        if type(e) ~= 'table' or not entity_id_ok(e.entity_id) then return end
        if e.mission ~= nil and not sync(e.mission) then return end
        if dead then
            c4_entries[e.entity_id] = nil
            return
        end
        local ent = type(e.entity) == 'table' and e.entity or nil
        local p = data_point(e.position) or entity_live_point(ent, nil)
        local net_id = type(e.network_id) == 'number' and e.network_id > 0 and e.network_id < 32767 and e.network_id or nil
        if not net_id and ent and type(ent.network_id) == 'number' and ent.network_id > 0 and ent.network_id < 32767 then
            net_id = ent.network_id
        end
        local prior = c4_entries[e.entity_id]
        local at = finite(e.time) and e.time or (prior and prior.seen) or 0
        if not p and not ent and not net_id then return end
        if not prior then
            local count, oldest, oldest_at = 0, nil, math.huge
            for id, row in pairs(c4_entries) do
                count = count + 1
                if row.born < oldest_at then oldest, oldest_at = id, row.born end
            end
            if count >= 32 and oldest ~= nil then c4_entries[oldest] = nil end
            c4_entries[e.entity_id] = {
                id = e.entity_id, entity = ent, net = net_id,
                spawn_pos = p, pos = nil, aim_pos = nil,
                born = at, seen = at, pt = nil, px = nil, py = nil, pz = nil,
                stuck = false, slow_n = 0, flat_n = 0, vz = nil,
            }
        else
            prior.entity = ent or prior.entity
            if net_id then prior.net = net_id end
            if p and not prior.spawn_pos then prior.spawn_pos = p end
            prior.seen = at
        end
    end

    function R.c4_list(mission, now_t, player_pos, session, read_live_pos, last_aim)
        if not sync(mission) then return nil end
        local out = clear_list(charge_entries)
        if next(c4_entries) == nil then return nil end
        for id, st in pairs(c4_entries) do
            local ent = st.entity
            local gone = (ent and type(ent.is_valid) == 'function' and call(ent.is_valid, ent) == false)
            local live_p, net_gone = nil, false
            if not gone and st.net and session and read_live_pos then
                live_p, net_gone = read_live_pos(session, st.net, st.spawn_pos)
            end
            if gone or net_gone then
                c4_entries[id] = nil
            elseif live_p then
                -- Tier 1: Exact LIVE GameSession Vector3 position (follows flight, wall stick, AND moving enemies!)
                st.pos = live_p
                st.aim_pos = nil
                st.predicted = false
                local x, y, z = live_p[1], live_p[2], live_p[3]
                if not st.pt then
                    st.pt, st.px, st.py, st.pz = now_t, x, y, z
                    if not st.born or st.born <= 0 then st.born = now_t end
                elseif not st.stuck then
                    local dt_u = now_t - st.pt
                    if dt_u >= 0.02 then
                        local vx = (x - st.px) / dt_u
                        local vy = (y - st.py) / dt_u
                        local vz = (z - st.pz) / dt_u
                        local spd2 = vx * vx + vy * vy + vz * vz
                        local in_hand = player_pos ~= nil
                            and ((x - player_pos[1]) ^ 2 + (y - player_pos[2]) ^ 2) < 0.7225
                            and z > player_pos[3] + 0.65
                        local still_at_spawn = st.spawn_pos ~= nil
                            and ((x - st.spawn_pos[1]) ^ 2 + (y - st.spawn_pos[2]) ^ 2 + (z - st.spawn_pos[3]) ^ 2) < 0.64
                            and (now_t - st.born) < 0.45
                        if not in_hand and not still_at_spawn then
                            if spd2 <= 4.0 then
                                st.slow_n = st.slow_n + 1
                            else
                                st.slow_n = 0
                            end
                            if st.vz ~= nil and (now_t - st.born) >= 0.10 then
                                local az = (vz - st.vz) / dt_u
                                if math.abs(vz) < 4.0 and az > -4.5 then
                                    st.flat_n = st.flat_n + 1
                                else
                                    st.flat_n = 0
                                end
                            end
                            if st.slow_n >= 2 or st.flat_n >= 2 then
                                st.stuck = true
                            end
                        end
                        st.vz = vz
                        st.px, st.py, st.pz, st.pt = x, y, z, now_t
                    end
                else
                    st.px, st.py, st.pz, st.pt = x, y, z, now_t
                end
                if st.stuck then out[#out + 1] = st end
            else
                -- Tier 2 Fallback (ONLY when GameSession has no live Vector3 for c4_charge):
                -- Bind the local player's predicted TH.c4 landing point (NEVER frozen spawn_pos at feet!)
                if not st.born or st.born <= 0 then st.born = now_t end
                if not st.aim_pos and last_aim and not last_aim.used and last_aim.pos
                   and math.abs(now_t - last_aim.at) <= 1.8 then
                    local near_thrower = true
                    if st.spawn_pos and last_aim.from then
                        local dx, dy = st.spawn_pos[1] - last_aim.from[1], st.spawn_pos[2] - last_aim.from[2]
                        near_thrower = (dx * dx + dy * dy) <= 16.0
                    end
                    if near_thrower then
                        st.aim_pos = { last_aim.pos[1], last_aim.pos[2], last_aim.pos[3] }
                        last_aim.used = true
                    end
                end
                if st.aim_pos and (now_t - st.born) >= 0.35 then
                    st.pos = st.aim_pos
                    st.predicted = true
                    st.stuck = true
                    out[#out + 1] = st
                end
            end
        end
        return #out > 0 and out or nil
    end

    local function colocated(a, b)
        return (a[1]-b[1])^2 + (a[2]-b[2])^2 <= 1 and math.abs(a[3]-b[3]) <= 3
    end

    function R.note_call(e)
        if type(e) ~= 'table' then return end
        local is_tesla = (e.stratagem == 114 or e.name == 'TurretTesla' or e.internal == 'TurretTesla')
        if not is_tesla and type(e.stratagem) == 'number' and type(e.catalog_fn) == 'function' then
            local cat = e.catalog_fn(e.stratagem)
            if type(cat) == 'table' and cat.internal == 'TurretTesla' then is_tesla = true end
        end
        if not is_tesla then return end
        if e.mission ~= nil and not sync(e.mission) then return end
        local p = data_point(e.target) or data_point(e.beacon)
        if not p then return end
        local at = finite(e.time) and e.time or 0
        calls[#calls + 1] = { pos = p, at = at, used = false }
        while #calls > 16 do table.remove(calls, 1) end
    end

    local function match_call(p, at)
        local best_c, best_d2
        for i = #calls, 1, -1 do
            local c = calls[i]
            if at > 0 and c.at > 0 and math.abs(at - c.at) > 25 then
                table.remove(calls, i)
            elseif not c.used then
                if not p then
                    if not best_c then best_c = c end
                else
                    local d2 = (c.pos[1] - p[1])^2 + (c.pos[2] - p[2])^2
                    if d2 <= 16 and (not best_d2 or d2 < best_d2) then
                        best_c, best_d2 = c, d2
                    end
                end
            end
        end
        if best_c then
            best_c.used = true
            return best_c.pos
        end
    end

    function R.note(e, dead)
        if type(e) ~= 'table' or not entity_id_ok(e.entity_id) or type(e.type) ~= 'string' then return end
        local type_id = e.type:lower()
        local radius = defs[type_id]
        if not radius or not sync(e.mission) then return end
        local ent = type(e.entity) == 'table' and e.entity or nil
        local p = data_point(e.position) or data_point(ent and ent.pos)
        local prior = entries[e.entity_id]
        local at = finite(e.time) and e.time or (prior and prior.seen) or 0
        if prior and (at < prior.seen or (dead and prior.kind ~= type_id)) then return end
        if dead then
            entries[e.entity_id] = nil
            p = p or (prior and prior.pos)
            -- Only the Illuminate body owns the weapon alias. A Tesla at the same spot
            -- can be a new deployment, and the weapon can disappear while its body stays.
            if type_id == spire and p and prior then
                for id, other in pairs(entries) do
                    if other.kind == weapon and other.pos and math.abs(other.born-prior.born) <= 3
                       and colocated(other.pos, p) then
                        entries[id] = nil
                    end
                end
            end
        else
            local source = p and 'event' or nil
            if type_id == tesla and e.event == 'entity_spawned' then
                local cp = match_call(p, at)
                if cp then
                    if not p then
                        p, source = { cp[1], cp[2], cp[3] }, 'call'
                    elseif p[3] - cp[3] > 10 then
                        -- Spawn snapshot occurred while pod was still descending: anchor Z to beacon ground.
                        p = { p[1], p[2], cp[3] }
                        source = 'event+call_z'
                    end
                end
            end
            if not p and not ent then return end
            if not prior then
                local count, oldest, oldest_at = 0, nil, math.huge
                for id, row in pairs(entries) do
                    count = count + 1
                    if row.born < oldest_at then oldest, oldest_at = id, row.born end
                end
                if count >= 48 then entries[oldest] = nil end
            end
            if e.event == 'entity_spawned' or (prior and prior.kind ~= type_id) then prior = nil end
            entries[e.entity_id] = {id=e.entity_id, r=radius, kind=type_id,
                pos=p or (prior and prior.pos), entity=ent or (prior and prior.entity),
                born=(prior and prior.born) or at, seen=at}
            return p, source
        end
    end

    local function newer_tower(first, second)
        if first.born ~= second.born then return first.born > second.born end
        return first.id < second.id
    end

    function R.zones(mission, center)
        if not sync(mission) or not center then return nil end
        local candidates = clear_list(tower_candidates)
        for id, row in pairs(entries) do
            local p, ent = row.pos, row.entity
            if ent and call(ent.is_valid, ent) == false then
                entries[id] = nil
            elseif p and (p[1]-center[1])^2 + (p[2]-center[2])^2 <= 110^2 then
                candidates[#candidates+1] = row
            end
        end
        if #candidates > 1 then table.sort(candidates, newer_tower) end
        local out = clear_list(tower_rows)
        for _, row in ipairs(candidates) do
            local duplicate = false
            for i, old in ipairs(out) do
                if old.r == row.r and colocated(old.pos, row.pos) then
                    duplicate = true
                    if old.kind == weapon and row.kind == spire then out[i] = row end
                    break
                end
            end
            if not duplicate and #out < 8 then
                out[#out+1] = row
            end
        end
        return out
    end
    return R
end



function Module.create_controller(E)
    local inst = Module.new(E)
    local towers = Module.new_towers()
    local D = E.D
    local subs = {}
    local sub_on = false
    local grenadier_calls = {}
    local enemy_types = {
        mortar_emplacement = true, mortar_spire = true, rocket_tank = true,
        rocket_devastator = true, rocket_strider = true,
    }

    local function is_cover_gl(sg_id, sg_name)
        if sg_name == 'Cover_Grenade_Launcher' or sg_id == 65 then return true end
        if D and type(D.stratagem_catalog) == 'function' and type(sg_id) == 'number' then
            local ok, ent = pcall(D.stratagem_catalog, sg_id)
            if ok and type(ent) == 'table' and ent.internal == 'Cover_Grenade_Launcher' then return true end
        end
        return false
    end

    local function sync_subs(want)
        if not D or type(D.on) ~= 'function' or type(D.off) ~= 'function' then return end
        if want == sub_on then return end
        if not want then
            for i = 1, #subs do pcall(D.off, subs[i]) end
            subs = {}
            sub_on = false
            return
        end
        sub_on = true
        subs[#subs + 1] = D.on('entity_spawned', function(e)
            if type(e) ~= 'table' or type(e.type) ~= 'string' then return end
            local t = e.type:lower()
            if enemy_types[t] or t:find('tesla', 1, true) then
                towers.note(e, false)
            elseif t == 'c4_charge' then
                towers.note_c4(e, false)
            elseif t == 'silo_missile' then
                towers.note_silo_launch(e)
            elseif t == 'silo_pod' or t == 'solo_silo' then
                towers.note_silo(e, false)
            end
        end)
        subs[#subs + 1] = D.on('entity_died', function(e)
            if type(e) ~= 'table' or type(e.type) ~= 'string' then return end
            local t = e.type:lower()
            if enemy_types[t] or t:find('tesla', 1, true) then
                towers.note(e, true)
            elseif t == 'c4_charge' then
                towers.note_c4(e, true)
            elseif t == 'silo_pod' or t == 'solo_silo' then
                towers.note_silo(e, true)
            end
        end)
        subs[#subs + 1] = D.on('stratagem_called', function(e)
            if type(e) ~= 'table' then return end
            e.catalog_fn = D.stratagem_catalog
            towers.note_call(e)
            if is_cover_gl(e.stratagem, e.name or e.internal) and type(e.target) == 'table' then
                grenadier_calls[#grenadier_calls + 1] = {
                    x = e.target.x, y = e.target.y, at = tonumber(e.time) or os.clock()
                }
                while #grenadier_calls > 12 do table.remove(grenadier_calls, 1) end
            end
        end)
        subs[#subs + 1] = D.on('player_fired', function(e)
            if type(e) == 'table' and e.local_player == true then
                towers.note_silo_fired(e)
            end
        end)
        subs[#subs + 1] = D.on('explosion', function(e)
            if type(e) == 'table' then towers.note_silo_detonation(e) end
        end)
    end

    local function seat_mode(me, veh_ctrl)
        if not veh_ctrl or type(veh_ctrl.is_active) ~= 'function' or not veh_ctrl.is_active() then
            return nil
        end
        if type(veh_ctrl.active_slug) == 'function' and veh_ctrl.active_slug() == 'grenadier_battlement' then
            return 'grenadier'
        end
        -- Check proximity to recent Cover_Grenade_Launcher drop as extra safety
        local pos = type(me) == 'table' and me.position or nil
        if pos and #grenadier_calls > 0 then
            local px, py = pos.x, pos.y
            if px and py then
                for i = #grenadier_calls, 1, -1 do
                    local c = grenadier_calls[i]
                    if (px - c.x) ^ 2 + (py - c.y) ^ 2 <= 9.0 then return 'grenadier' end
                end
            end
        end
        return 'blocked'
    end

    local function frame(t, mission, me, wpn_ctrl, opts, veh_ctrl, live_world)
        inst.set_live_world(live_world)
        local active = mission and mission.in_mission == true and opts and opts.on ~= false
        sync_subs(active == true)
        local wm = wpn_ctrl and type(wpn_ctrl.get_wm) == 'function' and wpn_ctrl.get_wm() or nil
        local sctx = active and seat_mode(me, veh_ctrl) or nil
        local idle_hz = (opts and opts.load_level or 0) >= 1 and 6 or 12
        inst.step(t, mission, me, wm, D, opts, opts and opts.color or 1, idle_hz, nil, sctx, towers)
    end

    local function reset()
        grenadier_calls = {}
        inst.abandon()
        towers.reset()
    end

    local function shutdown()
        sync_subs(false)
        grenadier_calls = {}
        inst.shutdown()
        towers.reset()
    end

    return {
        frame = frame,
        clear = inst.clear,
        reset = reset,
        shutdown = shutdown,
        ground_z = inst.ground_z,
        status = function() return inst.status end,
    }
end

return Module
