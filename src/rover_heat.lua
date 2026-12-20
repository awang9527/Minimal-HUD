-- AX/LAS-5 "Guard Dog" Rover live heat telemetry resolver.
-- Pure Lua 5.1 / LuaJIT; guest-safe (local-owned GameSession objects only).
-- Resolves Data Hub drone.weapon.heat / rounds / 1-b.fill, D.entities({kinds={'drone'}}),
-- and local-owned GameSession drone_laser_rifle_mount (5ada6b71 / oafcf7) v0zaf3 heat.

local M = {}

local DRONE_ENT_FILTER = { kinds = { 'drone' }, max = 16 }
local MOUNT_TYPE_NAMES = { 'oafcf7', '5ada6b71', 'drone_laser_rifle_mount' }
local MOUNT_TYPE_SET   = { oafcf7 = true, ['5ada6b71'] = true, drone_laser_rifle_mount = true }
local HEAT_FIELDS      = { 'v0zaf3', 'a5023836' }
local OWNER_FIELDS     = { 'g5g7b9d', '3ccffa7f' }
local LOCK_FIELDS      = { 'bybgjfa', 'f6275c53' }

local function finite(v)
    return type(v) == 'number' and v == v and v ~= math.huge and v ~= -math.huge
end

local function num(v)
    local n = tonumber(v)
    return finite(n) and n or nil
end

local function clamp(v, lo, hi)
    if v < lo then return lo end
    if v > hi then return hi end
    return v
end

local function norm_peer(v)
    if v == nil or type(v) == 'boolean' then return nil end
    local s = tostring(v):lower()
    if s == '' or s:match('^0+$') or s:match('^0x0+$') then return nil end
    return s
end

local function safe_call(fn, ...)
    if type(fn) ~= 'function' then return nil end
    local ok, res = pcall(fn, ...)
    if ok then return res end
    return nil
end

-- Extract normalized 0..1 heat fraction, ceiling denominator, and lock flag from a weapon/ammo table.
-- Never lets a placeholder 0 in heat.value shadow a live non-zero frac / temperature / rounds reading.
local function extract_weapon_heat(wp)
    if type(wp) ~= 'table' then return nil, nil, false end
    local wh = type(wp.heat) == 'table' and wp.heat or nil
    local denom = nil
    if wh then
        local mx = num(wh.max)
        local ov = num(wh.overheat)
        if mx and mx > 0 then
            denom = mx
        elseif ov and ov > 0 then
            denom = ov
        end
    end
    if not denom then
        local cap = num(wp.capacity)
        if cap and cap > 0 then denom = cap end
    end

    local locked = false
    if wh and (wh.locked == true or wh.locked == 1) then
        locked = true
    end

    local best_live = nil
    local saw_zero = false

    local function consider(f)
        if not finite(f) then return end
        local c = clamp(f, 0, 1)
        if c > 0.005 then
            if not best_live or c > best_live then best_live = c end
        else
            saw_zero = true
        end
    end

    if wh then
        local fr = num(wh.frac)
        if fr ~= nil then consider(fr) end

        local val = num(wh.value)
        if val ~= nil then
            if denom and denom > 0 then
                consider(val / denom)
            elseif val >= 0 and val <= 1 then
                consider(val)
            end
        end

        local temp = num(wh.temperature)
        if temp ~= nil then
            if denom and denom > 0 then
                consider(temp / denom)
            elseif temp >= 0 and temp <= 1 then
                consider(temp)
            end
        end
    end

    if wp.ammo_type == 'heat' then
        local rds = num(wp.rounds)
        if rds ~= nil and denom and denom > 0 then
            consider(rds / denom)
        end
    end

    if best_live ~= nil then
        return best_live, denom, locked or (best_live >= 0.98)
    end
    if saw_zero then
        return 0, denom, locked
    end
    return nil, denom, locked
end

local function is_mount_object(G, sess, id)
    if type(G.game_object_is_type) == 'function' then
        for i = 1, #MOUNT_TYPE_NAMES do
            if safe_call(G.game_object_is_type, sess, id, MOUNT_TYPE_NAMES[i]) == true then
                return true
            end
        end
    end
    if type(G.game_object_type) == 'function' then
        local tn = safe_call(G.game_object_type, sess, id)
        if tn ~= nil and MOUNT_TYPE_SET[tostring(tn)] then
            return true
        end
    end
    return false
end

local function read_first_field(G, sess, id, names)
    if type(G.game_object_field) ~= 'function' then return nil end
    for i = 1, #names do
        local v = safe_call(G.game_object_field, sess, id, names[i])
        if v ~= nil then return v, names[i] end
    end
    return nil, nil
end

function M.new(sr_override)
    local ST = {
        sr = sr_override,
        ent = nil,
        hub_live = false,
        ent_live = false,
        gs_live = false,
        ent_next_t = 0,
        ent_last_hf = nil,
        ent_last_locked = false,
        gs_sess = nil,
        gs_peer = nil,
        gs_id = nil,
        gs_heat_field = nil,
        gs_scan_next = 0,
        gs_max = nil,
        last_hf = 0,
        last_t = -99,
    }

    local function reset_binding()
        ST.hub_live = false
        ST.ent_live = false
        ST.gs_live = false
        ST.ent_next_t = 0
        ST.ent_last_hf = nil
        ST.ent_last_locked = false
        ST.gs_id = nil
        ST.gs_heat_field = nil
        ST.gs_scan_next = 0
        ST.gs_max = nil
        ST.last_hf = 0
        ST.last_t = -99
    end

    local function read_entities_drone(D, drone_ent, now)
        if not D or type(D.entities) ~= 'function' or drone_ent == nil then
            return nil, nil, false
        end
        if now < ST.ent_next_t then
            return ST.ent_last_hf, nil, ST.ent_last_locked
        end
        ST.ent_next_t = now + 0.18
        local list = safe_call(D.entities, DRONE_ENT_FILTER)
        if type(list) ~= 'table' then
            return ST.ent_last_hf, nil, ST.ent_last_locked
        end
        for i = 1, #list do
            local x = list[i]
            if type(x) == 'table' and x.entity == drone_ent and type(x.ammo) == 'table' then
                local hf, dn, lk = extract_weapon_heat(x.ammo)
                ST.ent_last_hf = hf
                ST.ent_last_locked = lk
                return hf, dn, lk
            end
        end
        return nil, nil, false
    end

    local function read_gamesession_mount(now, denom_hint)
        local SR = ST.sr or rawget(_G, 'stingray')
        if type(SR) ~= 'table' then return nil, false end
        local G, N = SR.GameSession, SR.Network
        if type(G) ~= 'table' or type(N) ~= 'table' then return nil, false end
        if type(N.game_session) ~= 'function' or type(N.peer_id) ~= 'function'
           or type(G.objects_owned_by) ~= 'function' or type(G.game_object_field) ~= 'function' then
            return nil, false
        end

        local sess = safe_call(N.game_session)
        local peer_raw = safe_call(N.peer_id)
        local peer = norm_peer(peer_raw)
        if not sess or not peer then return nil, false end

        if ST.gs_sess ~= sess or ST.gs_peer ~= peer then
            ST.gs_sess = sess
            ST.gs_peer = peer
            ST.gs_id = nil
            ST.gs_heat_field = nil
            ST.gs_scan_next = 0
        end

        -- Validate existing bound mount object
        if ST.gs_id ~= nil then
            local alive = (type(G.game_object_exists) ~= 'function')
                or (safe_call(G.game_object_exists, sess, ST.gs_id) == true)
            if not alive or not is_mount_object(G, sess, ST.gs_id) then
                ST.gs_id = nil
                ST.gs_heat_field = nil
            end
        end

        -- Scan only locally owned objects when unbound (strictly guest-safe)
        if ST.gs_id == nil and now >= ST.gs_scan_next then
            ST.gs_scan_next = now + 0.50
            local owned = safe_call(G.objects_owned_by, sess, peer_raw)
            if type(owned) == 'table' then
                local found_id, found_n = nil, 0
                for _, id in pairs(owned) do
                    if finite(id) and id >= 0 and id < 32767 and id == math.floor(id) then
                        if is_mount_object(G, sess, id) then
                            local ov = read_first_field(G, sess, id, OWNER_FIELDS)
                            local op = norm_peer(ov)
                            if op == nil or op == peer then
                                found_id = id
                                found_n = found_n + 1
                                if found_n > 1 then break end
                            end
                        end
                    end
                end
                -- Fail closed if ambiguous (multiple local laser drone mounts)
                if found_n == 1 then
                    ST.gs_id = found_id
                    ST.gs_heat_field = nil
                end
            end
        end

        if ST.gs_id == nil then return nil, false end

        local raw = nil
        if ST.gs_heat_field then
            raw = safe_call(G.game_object_field, sess, ST.gs_id, ST.gs_heat_field)
        else
            local v, fname = read_first_field(G, sess, ST.gs_id, HEAT_FIELDS)
            raw = v
            if fname then ST.gs_heat_field = fname end
        end
        local rv = num(raw)
        if rv == nil or rv < 0 then return nil, false end

        local lock_v = read_first_field(G, sess, ST.gs_id, LOCK_FIELDS)
        local locked = (lock_v == true)

        local denom = (denom_hint and denom_hint > 0) and denom_hint or nil
        if not denom then
            if rv > 100 then
                ST.gs_max = math.max(ST.gs_max or 100, rv)
                denom = ST.gs_max
            else
                denom = ST.gs_max or 100
            end
        end

        local hf = clamp(rv / denom, 0, 1)
        return hf, locked or (hf >= 0.98)
    end

    local api = {}

    function api.reset()
        ST.ent = nil
        ST.gs_sess = nil
        ST.gs_peer = nil
        reset_binding()
    end

    -- Resolve Rover heat fraction (0..1) and overheat lock state.
    -- Returns: hf (number 0..1), locked (boolean)
    function api.update(D, b, dr, wp, now, eng_ok)
        local ent = b and b.entity or nil
        if ent ~= ST.ent then
            ST.ent = ent
            reset_binding()
        end

        -- 1. Primary: Data Hub D.backpacks() drone.weapon.heat / rounds + b.fill
        local hub_hf, denom, hub_locked = extract_weapon_heat(wp)
        local fill_num = b and num(b.fill) or nil
        local fill_hf = (fill_num ~= nil) and clamp(1 - fill_num, 0, 1) or nil

        -- If weapon.heat gave nil or placeholder 0 while 1 - b.fill is clearly non-zero, use 1 - b.fill
        if fill_hf ~= nil and (hub_hf == nil or (hub_hf <= 0.005 and fill_hf > 0.005)) then
            hub_hf = fill_hf
        end
        if hub_hf ~= nil and hub_hf > 0.005 then
            ST.hub_live = true
        end

        -- 2. Fallback A: Data Hub D.entities({kinds={'drone'}}) matching exact drone entity
        local ent_hf, ent_denom, ent_locked = nil, nil, false
        if (not ST.hub_live) and (ST.ent_live or hub_hf == nil or hub_hf <= 0.005) then
            local drone_ent = dr and dr.entity or nil
            ent_hf, ent_denom, ent_locked = read_entities_drone(D, drone_ent, now)
            if not denom and ent_denom then denom = ent_denom end
            if ent_hf ~= nil and ent_hf > 0.005 then
                ST.ent_live = true
            end
        end

        -- 3. Fallback B: Local-owned GameSession drone_laser_rifle_mount (5ada6b71 / oafcf7) v0zaf3
        local gs_hf, gs_locked = nil, false
        if eng_ok and (not ST.hub_live) and (not ST.ent_live)
           and (ST.gs_live or hub_hf == nil or hub_hf <= 0.005) then
            gs_hf, gs_locked = read_gamesession_mount(now, denom)
            if gs_hf ~= nil and gs_hf > 0.005 then
                ST.gs_live = true
            end
        end

        -- Source selection: once a fallback proves live while Data Hub stayed 0, stay on it
        -- so cooling back down to 0% is tracked smoothly without fighting a stale 0.
        local hf = nil
        local locked = hub_locked or ent_locked or gs_locked
        if ST.hub_live and hub_hf ~= nil then
            hf = hub_hf
        elseif ST.ent_live and ent_hf ~= nil then
            hf = ent_hf
        elseif ST.gs_live and gs_hf ~= nil then
            hf = gs_hf
        elseif hub_hf ~= nil then
            hf = hub_hf
        elseif ent_hf ~= nil then
            hf = ent_hf
        elseif gs_hf ~= nil then
            hf = gs_hf
        end

        -- Brief continuity grace (0.35s) across transient nil frames on the same backpack
        if hf ~= nil then
            ST.last_hf = hf
            ST.last_t = now
        elseif now - ST.last_t <= 0.35 then
            hf = ST.last_hf
        else
            hf = 0
        end

        -- If locked is explicitly true while numeric heat is missing/zero, show full overheat bar
        if locked and hf < 0.05 then
            hf = 1.0
        end

        return clamp(hf, 0, 1), locked or (hf >= 0.98)
    end

    return api
end

return M
