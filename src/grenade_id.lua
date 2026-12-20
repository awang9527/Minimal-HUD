-- Minimal Tactical HUD v1.8 — Auto Grenade / Throwable Icon Detector
-- Combines event-driven entity_spawned fast-path + low-cost staggered World unit probe on mission drop.
-- Stops scanning once locked (0 us/frame for the rest of the mission) and exposes learned throwable hashes.
local M = {}

local NADE_BY_NAME = {
    ['G-6 Frag']                = 'nadev_g_frag',
    ['G-7 Pineapple']           = 'nadev_g_pineapple',
    ['G-12 High Explosive']     = 'nadev_g_he',
    ['G-16 Impact']             = 'nadev_g_impact',
    ['G-48 Giga Grenade']       = 'nadev_g_giga',
    ['G-50 Seeker']             = 'nadev_g_seeker',
    ['G-60 Anti-Tank Seeker']   = 'nadev_g_at_seeker',
    ['G-10 Incendiary']         = 'nadev_g_incendiary',
    ['G-13 Incendiary Impact']  = 'nadev_g_incendiary_impact',
    ['G-8 Immolation']          = 'nadev_g_immolation',
    ['G-123 Thermite']          = 'nadev_g_thermite',
    ['G-142 Pyrotech']          = 'nadev_g_pyrotech',
    ['TED-63 Dynamite']         = 'nadev_g_dynamite',
    ['G/40-K Melta Mine']       = 'nadev_g_melta',
    ['G-4 Gas']                 = 'nadev_g_gas',
    ['G-3 Smoke']               = 'nadev_g_smoke',
    ['G-89 Smokescreen']        = 'nadev_g_smokescreen',
    ['G-23 Stun']               = 'nadev_g_stun',
    ['G-109 Urchin']            = 'nadev_g_urchin',
    ['G-31 Arc']                = 'nadev_g_arc',
    ['G/SH-39 Shield']          = 'nadev_g_shield',
    ['K-2 Throwing Knife']      = 'nadev_g_knife',
    ['TM-1 Lure Mine']          = 'nadev_g_lure',
    ['G-11 Caltrops']           = 'nadev_g_caltrops',
    -- Helldrivers Warbond (Dec 8, Update 8.0.0)
    ['BE-3 Hive']               = 'nadev_be_3_hive',
    ['BE-3 Hive Grenade']       = 'nadev_be_3_hive',
    ['Hive Grenade']            = 'nadev_be_3_hive',
}

local TH_BY_HEX = {
    ['6b11fc757618c57e'] = 'G-12 High Explosive',
    ['4ce9eab785a79b7b'] = 'G-6 Frag',
    ['075b19b068fb1045'] = 'G-7 Pineapple',
    ['14368dc8784220b0'] = 'TED-63 Dynamite',
    ['7686544f539bb9b7'] = 'G-16 Impact',
    ['46333fc9e3d4bd34'] = 'G-48 Giga Grenade',
    ['0416984f4922757b'] = 'G-4 Gas',
    ['5de8fd02a05b4b0a'] = 'G-3 Smoke',
    ['dab81b0d80b511c7'] = 'G-89 Smokescreen',
    ['04653ab33f3ffb44'] = 'G-10 Incendiary',
    ['eb725c39fc38b87c'] = 'G-13 Incendiary Impact',
    ['5c14f27759dd3be0'] = 'G-8 Immolation',
    ['c5c05fcb5747c799'] = 'G-123 Thermite',
    ['03f31caf3a7d8f4e'] = 'G-142 Pyrotech',
    ['2d398d1ec35e0838'] = 'G-50 Seeker',
    ['8e325c933e55bf62'] = 'G-60 Anti-Tank Seeker',
    ['a20683199dfc19e8'] = 'TM-1 Lure Mine',
    ['ee4c107b941ab7f4'] = 'G/40-K Melta Mine',
    ['db922a7afc42894b'] = 'G-31 Arc',
    ['2968deba6d6c2f09'] = 'G-11 Caltrops',
    ['0080869506299773'] = 'G-23 Stun',
    ['3fa94f58f596bc0b'] = 'G-109 Urchin',
    ['f7b35a9c5ae340b6'] = 'K-2 Throwing Knife',
    ['1b9ac59697006337'] = 'G/SH-39 Shield',
}

local TH_KEYS = {}
for k in pairs(TH_BY_HEX) do TH_KEYS[#TH_KEYS + 1] = k end
table.sort(TH_KEYS)

local function finite(v)
    return type(v) == 'number' and v == v and v > -1e9 and v < 1e9
end

local function fn_of(api, name)
    if type(api) ~= 'table' and type(api) ~= 'userdata' then return nil end
    local ok, fn = pcall(function() return api[name] end)
    if ok and type(fn) == 'function' then return fn end
    return nil
end

local function safe_call(fn, a, b)
    if type(fn) ~= 'function' then return nil end
    local ok, v
    if b ~= nil then
        ok, v = pcall(fn, a, b)
    elseif a ~= nil then
        ok, v = pcall(fn, a)
    else
        ok, v = pcall(fn)
    end
    if ok then return v end
    return nil
end

local function safe_call3(fn, a)
    if type(fn) ~= 'function' then return nil end
    local ok, x, y, z = pcall(fn, a)
    if ok then return x, y, z end
    return nil
end

local function match_nade_name(name)
    if type(name) ~= 'string' or name == '' then return nil end
    local exact = NADE_BY_NAME[name]
    if exact then return exact end
    local lo = name:lower()
    if lo:find('be-3', 1, true) or lo:find('be_3', 1, true)
       or (lo:find('hive', 1, true) and (lo:find('grenade', 1, true) or lo:find('missile', 1, true) or lo:find('swarm', 1, true))) then
        return 'nadev_be_3_hive'
    end
    return nil
end

function M.is_known_name(name)
    return match_nade_name(name) ~= nil
end

function M.new(E)
    local W    = type(E) == 'table' and E.World or nil
    local U    = type(E) == 'table' and E.Unit or nil
    local V3   = type(E) == 'table' and E.Vector3 or nil
    local ID64 = type(E) == 'table' and E.IdString64 or nil

    local fn_ubr   = fn_of(W, 'units_by_resource')
    local fn_idhex = fn_of(ID64, 'from_hex')
    local fn_alive = fn_of(U, 'alive')
    local fn_wpos  = fn_of(U, 'world_position')
    local fn_v3el  = fn_of(V3, 'to_elements')
    local fn_v3x   = fn_of(V3, 'x')
    local fn_v3y   = fn_of(V3, 'y')
    local fn_v3z   = fn_of(V3, 'z')

    local st = {
        epoch = nil,
        file = nil,
        name = nil,
        locked = false,
        auth = false,
        prev_grens = nil,
        throw_until = 0,
        pending_nm = nil,
        pending_at = -1e9,
        scan_i = 0,
        scan_at = 0,
        open_left = 48,
        me_x = nil, me_y = nil, me_z = nil,
        last_now = 0,
        nade_hex = {},
        sub = nil,
        sub_on = false,
    }

    local function v3_xyz(p)
        if p == nil then return nil end
        if type(p) == 'table' then
            local x, y, z = p.x, p.y, p.z
            if finite(x) and finite(y) and finite(z) then return x, y, z end
            return nil
        end
        if fn_v3el then
            local x, y, z = safe_call3(fn_v3el, p)
            if finite(x) and finite(y) and finite(z) then return x, y, z end
        end
        if fn_v3x and fn_v3y and fn_v3z then
            local x = safe_call(fn_v3x, p)
            local y = safe_call(fn_v3y, p)
            local z = safe_call(fn_v3z, p)
            if finite(x) and finite(y) and finite(z) then return x, y, z end
        end
        return nil
    end

    local function apply_name(nm, authoritative)
        local f = match_nade_name(nm)
        if not f then return false end
        st.file = f
        st.name = nm
        st.locked = true
        if authoritative then st.auth = true end
        return true
    end

    local function sync_sub(D, want_on)
        if want_on == st.sub_on then return end
        if want_on then
            if not st.sub then
                if type(D) ~= 'table' or type(D.on) ~= 'function' then return end
                local ok, sub = pcall(D.on, 'entity_spawned', function(e)
                    pcall(function()
                        if type(e) ~= 'table' then return end
                        if e.kind ~= 'throwable' or e.enemy then return end
                        if type(e.type) == 'string' and e.type ~= '' then
                            st.nade_hex[e.type:upper():gsub('%s+', '')] = true
                        end
                        local nm = (type(e.display_name) == 'string' and NADE_BY_NAME[e.display_name] and e.display_name)
                                or (type(e.name) == 'string' and NADE_BY_NAME[e.name] and e.name)
                        if not nm then return end
                        local et = finite(e.time) and e.time or st.last_now
                        local near = false
                        local ep = e.entity and e.entity.pos
                        if ep and st.me_x and finite(ep.x) and finite(ep.y) then
                            local dx, dy = ep.x - st.me_x, ep.y - st.me_y
                            near = (dx * dx + dy * dy <= 36)
                        end
                        if near then
                            st.pending_nm = nm
                            st.pending_at = et
                        end
                        if st.throw_until > 0 and et <= st.throw_until and (near or not st.me_x) then
                            st.throw_until = 0
                            st.pending_nm = nil
                            apply_name(nm, true)
                        end
                    end)
                end, { owner = 'mods/minimal_hud/grenade_id', id = 'minimal_hud_nade_spawn', max_failures = 0 })
                if ok and sub then
                    st.sub = sub
                else
                    return
                end
            elseif type(st.sub.enable) == 'function' then
                pcall(st.sub.enable, st.sub)
            end
            st.sub_on = true
        else
            if st.sub and type(st.sub.disable) == 'function' then
                pcall(st.sub.disable, st.sub)
            end
            st.sub_on = false
        end
    end

    local function reset_mission(ep)
        st.epoch = ep
        st.file = nil
        st.name = nil
        st.locked = false
        st.auth = false
        st.prev_grens = nil
        st.throw_until = 0
        st.pending_nm = nil
        st.pending_at = -1e9
        st.scan_i = 0
        st.scan_at = 0
        st.open_left = 48
        st.me_x, st.me_y, st.me_z = nil, nil, nil
        st.nade_hex = {}
    end

    local function reset()
        sync_sub(nil, false)
        reset_mission(nil)
    end

    local function shutdown()
        if st.sub and type(st.sub.unsubscribe) == 'function' then
            pcall(st.sub.unsubscribe, st.sub)
        end
        st.sub = nil
        st.sub_on = false
        reset_mission(nil)
    end

    local function is_nade_hex(hex)
        if type(hex) ~= 'string' or hex == '' then return false end
        return st.nade_hex[hex:upper():gsub('%s+', '')] == true
    end

    local function step(now, m, me, grens, eng_ok, world, enabled, track_hex)
        st.last_now = now
        if not (m and m.in_mission) then
            sync_sub(nil, false)
            return 'nadev_g_frag'
        end
        if st.epoch ~= m.epoch then
            reset_mission(m.epoch)
        end

        local want_sub = (enabled ~= false) or (track_hex == true)
        local D = rawget(_G, 'HD2Data')
        sync_sub(D, want_sub)

        local mep = type(me) == 'table' and me.position or nil
        if type(mep) == 'table' and finite(mep.x) and finite(mep.y) and finite(mep.z) then
            st.me_x, st.me_y, st.me_z = mep.x, mep.y, mep.z
        end

        if enabled == false then
            return 'nadev_g_frag'
        end

        -- Detect throw via grenade count decrement
        if finite(grens) then
            if st.prev_grens ~= nil and grens < st.prev_grens then
                st.throw_until = now + 1.2
                if st.pending_nm and (now - st.pending_at) <= 0.9 then
                    apply_name(st.pending_nm, true)
                    st.pending_nm = nil
                    st.throw_until = 0
                end
            end
            st.prev_grens = grens
        end

        -- Already authoritatively locked for this mission -> 0 us/frame
        if st.auth and st.file then
            return st.file
        end

        local in_throw = (st.throw_until > 0 and now <= st.throw_until)
        local holding = (type(me) == 'table' and type(me.weapon) == 'table' and me.weapon.slot == 'held_item')
        if st.locked and not in_throw and not holding then
            return st.file or 'nadev_g_frag'
        end

        if not (eng_ok and world and fn_ubr and fn_idhex and fn_wpos and st.me_x) then
            return st.file or 'nadev_g_frag'
        end
        if now < st.scan_at then
            return st.file or 'nadev_g_frag'
        end
        st.scan_at = now + 0.1

        local batch
        if in_throw then
            batch = 8
        elseif st.open_left > 0 then
            batch = 4
            st.open_left = math.max(0, st.open_left - batch)
        else
            batch = 1
        end

        local n_keys = #TH_KEYS
        for _ = 1, batch do
            st.scan_i = (st.scan_i % n_keys) + 1
            local hex = TH_KEYS[st.scan_i]
            local id64 = safe_call(fn_idhex, hex)
            if id64 ~= nil then
                local list = safe_call(fn_ubr, world, id64)
                if type(list) == 'table' then
                    for _, u in pairs(list) do
                        local ok_a = (not fn_alive) or (safe_call(fn_alive, u) == true)
                        if ok_a then
                            local pv = safe_call(fn_wpos, u, 1)
                            local ux, uy, uz = v3_xyz(pv)
                            if ux then
                                local dx, dy = ux - st.me_x, uy - st.me_y
                                local dh = math.sqrt(dx * dx + dy * dy)
                                local dz = uz - st.me_z
                                local near_me = (dh < 1.8 and dz > -0.3 and dz < 2.8)
                                if near_me or (in_throw and dh < 8.0) then
                                    apply_name(TH_BY_HEX[hex], in_throw)
                                    if in_throw then st.throw_until = 0 end
                                    return st.file or 'nadev_g_frag'
                                end
                            end
                        end
                    end
                end
            end
        end

        return st.file or 'nadev_g_frag'
    end

    return {
        step = step,
        reset = reset,
        shutdown = shutdown,
        is_nade_hex = is_nade_hex,
    }
end

return M
