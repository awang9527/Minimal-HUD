-- Minimal Tactical HUD — Safe 4-Gate Stamina Reader (vvhx8ga.stamina / 7870bb31)
local M = {}

local function finite(v)
    return type(v) == 'number' and v == v and math.abs(v) < 1e9
end

local function clamp(v, lo, hi)
    if not finite(v) then return lo end
    if v < lo then return lo elseif v > hi then return hi end
    return v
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

-- Dedicated safe pcall wrapper: never use `cond and pcall(...)` in Lua 5.1 (truncates multi-returns).
local function safe_call(fn, a, b, c)
    if type(fn) ~= 'function' then return nil end
    local ok, v
    if c ~= nil then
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

function M.new()
    local S = {
        schema_ep = nil, schema_ok = false, schema_next = 0,
        av_player = nil, av_goid = nil, av_next = 0,
        val = nil, disp = nil, exhausted = false,
        out = { active = false, frac = 1, raw = 1, exhausted = false },
    }

    local function reset()
        S.av_player = nil
        S.av_goid = nil
        S.av_next = 0
        S.val = nil
        S.disp = nil
        S.exhausted = false
        S.out.active = false
        S.out.frac = 1
        S.out.raw = 1
        S.out.exhausted = false
    end

    local function read_raw(now, scene_ok, scene_live, in_mission, epoch, me)
        if not scene_ok or not scene_live or not in_mission then return nil end
        if type(me) ~= 'table' or me.life == 'dead' then
            S.av_goid = nil
            return nil
        end
        local E = rawget(_G, 'stingray')
        if type(E) ~= 'table' then return nil end
        local N, G = E.Network, E.GameSession
        if not (N and G and type(N.game_session) == 'function'
                and type(G.in_session) == 'function'
                and type(G.game_object_exists) == 'function'
                and type(G.game_object_is_type) == 'function'
                and type(G.game_object_field) == 'function') then
            return nil
        end

        local ep = epoch or 0
        -- Gate 1: Verify Network.object_info('vvhx8ga') declares stamina (7870bb31) and 'un6y1d' exists.
        if S.schema_ep ~= ep or (not S.schema_ok and now >= S.schema_next) then
            if S.schema_ep ~= ep then
                S.schema_ep = ep
                S.schema_ok = false
                S.av_player, S.av_goid, S.av_next = nil, nil, 0
            end
            S.schema_next = now + 2.0
            local info = safe_call(N.object_info, 'vvhx8ga')
            local pinfo = safe_call(N.object_info, 'un6y1d')
            if type(info) == 'table' and type(info.fields) == 'table'
               and type(pinfo) == 'table' and type(pinfo.fields) == 'table' then
                for _, r in pairs(info.fields) do
                    if type(r) == 'table' and (norm_fid(r.id) == '7870bb31' or r.name == 'stamina') then
                        S.schema_ok = true
                        break
                    end
                end
            end
        end
        if not S.schema_ok then return nil end

        -- Gate 2: Active session check.
        local sess = safe_call(N.game_session)
        if not sess or safe_call(G.in_session, sess) ~= true then
            S.av_player, S.av_goid = nil, nil
            return nil
        end

        -- Gate 3: Resolve local un6y1d -> avatar u4d1h9a -> vvhx8ga with double exists+is_type guards.
        local av = nil
        if S.av_player then
            if safe_call(G.game_object_exists, sess, S.av_player) == true
               and safe_call(G.game_object_is_type, sess, S.av_player, 'un6y1d') == true then
                local a_id = safe_call(G.game_object_field, sess, S.av_player, 'u4d1h9a')
                if a_id and safe_call(G.game_object_exists, sess, a_id) == true
                   and safe_call(G.game_object_is_type, sess, a_id, 'vvhx8ga') == true then
                    av = a_id
                    S.av_goid = a_id
                end
            end
        end
        if not av and now >= S.av_next then
            S.av_next = now + 0.25
            local peer = safe_call(N.peer_id)
            local owned = (peer ~= nil) and safe_call(G.objects_owned_by, sess, peer) or nil
            if type(owned) == 'table' then
                for _, id in pairs(owned) do
                    if safe_call(G.game_object_exists, sess, id) == true
                       and safe_call(G.game_object_is_type, sess, id, 'un6y1d') == true then
                        local a_id = safe_call(G.game_object_field, sess, id, 'u4d1h9a')
                        if a_id and safe_call(G.game_object_exists, sess, a_id) == true
                           and safe_call(G.game_object_is_type, sess, a_id, 'vvhx8ga') == true then
                            S.av_player, S.av_goid, av = id, a_id, a_id
                            break
                        end
                    end
                end
            end
        end
        if not av then return nil end

        -- Gate 4: Validate finite range.
        local raw = safe_call(G.game_object_field, sess, av, 'stamina')
        if finite(raw) and raw >= -0.05 and raw <= 1.5 then
            if raw >= 0.992 then raw = 1.0 elseif raw < 0 then raw = 0 end
            S.val = clamp(raw, 0, 1)
            return S.val
        end
        return nil
    end

    local function step(now, dt, scene_ok, scene_live, in_mission, epoch, me)
        local raw = read_raw(now or 0, scene_ok, scene_live, in_mission, epoch, me)
        local o = S.out
        if raw == nil then
            o.active = false
            return o
        end
        local sdt = clamp(tonumber(dt) or 0.016, 0.001, 0.1)
        if S.disp == nil then
            S.disp = raw
        else
            S.disp = S.disp + (raw - S.disp) * clamp(sdt * 16, 0, 1)
            if math.abs(raw - S.disp) < 0.002 then S.disp = raw end
        end
        if S.disp <= 0.03 then
            S.exhausted = true
        elseif S.disp >= 0.30 then
            S.exhausted = false
        end
        o.active = true
        o.frac = clamp(S.disp, 0, 1)
        o.raw = raw
        o.exhausted = S.exhausted
        return o
    end

    return {
        step = step,
        reset = reset,
    }
end

return M
