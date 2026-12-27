-- Minimal Tactical HUD v1.8 — 3D Map-Pin Waypoint Tether
-- Reads local avatar's native map-pin coordinates (wfxoobb / 4b7fae39) and active flag (kv9qrhc / b463e168),
-- strictly verified against Network.object_info('vvhx8ga').fields + game_object_exists + game_object_is_type.
-- Pure 3D LineObject rendering: ZERO MDL3.gui canvas cost, minimalist tactical palettes.
local M = {}

local function finite(v)
    return type(v) == 'number' and v == v and math.abs(v) < 1e6
end

local function clamp(v, lo, hi)
    if not finite(v) then return lo end
    if v < lo then return lo elseif v > hi then return hi end
    return v
end

local function call(fn, a, b, c, d)
    if type(fn) ~= 'function' then return nil end
    local ok, r1, r2, r3
    if d ~= nil then
        ok, r1, r2, r3 = pcall(fn, a, b, c, d)
    elseif c ~= nil then
        ok, r1, r2, r3 = pcall(fn, a, b, c)
    elseif b ~= nil then
        ok, r1, r2, r3 = pcall(fn, a, b)
    elseif a ~= nil then
        ok, r1, r2, r3 = pcall(fn, a)
    else
        ok, r1, r2, r3 = pcall(fn)
    end
    if ok then return r1, r2, r3 end
    return nil
end

local function method(api, name)
    if type(api) ~= 'table' and type(api) ~= 'userdata' then return nil end
    local ok, f = pcall(function() return api[name] end)
    if ok and type(f) == 'function' then return f end
    return nil
end

local function norm_id(v)
    if type(v) == 'number' then v = string.format('%x', v % 4294967296) end
    if type(v) ~= 'string' then return nil end
    return v:lower():gsub('^0x', ''):gsub('^0+', '')
end

local function read_ud_xyz(p)
    return p.x, p.y, p.z
end

local function point3(p)
    local t = type(p)
    if t == 'table' then
        local x, y, z = p.x, p.y, p.z
        if finite(x) and finite(y) and finite(z) then return x, y, z end
    elseif t == 'userdata' then
        local ok, x, y, z = pcall(read_ud_xyz, p)
        if ok and finite(x) and finite(y) and finite(z) then return x, y, z end
    end
    return nil
end

-- Precomputed 16-segment unit circle for ground pin ring (zero per-frame trig)
local RING_N = 16
local RING_COS, RING_SIN = {}, {}
for i = 1, RING_N do
    local a = (i / RING_N) * math.pi * 2
    RING_COS[i], RING_SIN[i] = math.cos(a), math.sin(a)
end

-- Minimalist muted tactical palettes harmonized with Minimal Tactical HUD
local PALETTES = {
    [1] = { p = { 196, 232, 248 }, s = { 214, 236, 248 }, w = { 246, 250, 255 } }, -- 极简冷白 / Minimal Ice White
    [2] = { p = { 112, 203, 255 }, s = { 180, 224, 255 }, w = { 245, 250, 255 } }, -- 战术天蓝 / Tactical Cyan
    [3] = { p = { 242, 198, 92 },  s = { 250, 218, 138 }, w = { 255, 252, 242 } }, -- 战术暖金 / Tactical Amber
    [4] = { p = { 148, 238, 206 }, s = { 190, 246, 226 }, w = { 242, 255, 248 } }, -- 夜视薄荷 / Tactical Mint
}

function M.new(E)
    local R = { status = 'IDLE', active = false, dist = 0 }
    local W = type(E) == 'table' and E.World or {}
    local L = type(E) == 'table' and E.LineObject or {}
    local A = type(E) == 'table' and E.Application or {}
    local G = type(E) == 'table' and E.GameSession or {}
    local N = type(E) == 'table' and E.Network or {}
    local V3 = type(E) == 'table' and E.Vector3 or nil
    local COL = type(E) == 'table' and E.Color or nil
    local v3_elems = method(V3, 'to_elements')

    local world, epoch = nil, nil
    local line_d, line_x = nil, nil
    local dirty_d, dirty_x = false, false
    local lines_owned = {}

    local schema_checked, schema_ok = false, false
    local av_player, av_goid, av_next = nil, nil, 0
    local pin_next, pin_cached_active = 0, false
    local pin_cached_x, pin_cached_y, pin_cached_z = 0, 0, 0
    local pin_cached_ready = false

    local prev_t = 0
    local col_cache, color_frame = {}, 0
    local fade_cur = 1.0
    local last_px, last_py = nil, nil
    local pin_z_hint, smooth_gz = nil, nil
    local deploy_t0 = 0
    local retry_until = 0
    local phase_s1, phase_s2, phase_s3 = 0, 0, 0

    local cx_buf, cy_buf, cz_buf = {}, {}, {}
    local qd_buf, qx_buf = {}, {}
    local qd_n, qx_n = 0, 0
    local ex_buf, ey_buf = { 0, 0, 0, 0 }, { 0, 0, 0, 0 }
    local frame_live_world = nil
    local frame_fx, frame_fy, frame_fz = 0, 1, 0

    local function push_line(is_xray, x0, y0, z0, x1, y1, z1, col)
        local buf, n
        if is_xray then
            n = qx_n + 1
            qx_n = n
            buf = qx_buf
        else
            n = qd_n + 1
            qd_n = n
            buf = qd_buf
        end
        local s = buf[n]
        if not s then
            buf[n] = { x0, y0, z0, x1, y1, z1, col }
        else
            s[1], s[2], s[3], s[4], s[5], s[6], s[7] = x0, y0, z0, x1, y1, z1, col
        end
    end

    local function live(w)
        if w == nil then return false end
        if frame_live_world ~= nil and w == frame_live_world then return true end
        local ws = call(A.worlds)
        if type(ws) ~= 'table' then return false end
        for _, v in pairs(ws) do
            if v == w then return true end
        end
        return false
    end

    local function vec(x, y, z)
        return V3(x, y, z)
    end

    local function rgba(rgb, alpha)
        local key = rgb[1] * 65536 + rgb[2] * 256 + rgb[3]
        local palette = col_cache[key]
        if not palette then
            palette = { frames = {} }
            col_cache[key] = palette
        end
        local quant = math.floor(clamp(alpha, 0, 255) / 4 + 0.5)
        if palette.frames[quant] ~= color_frame then
            palette[quant] = COL(math.min(255, quant * 4), rgb[1], rgb[2], rgb[3])
            palette.frames[quant] = color_frame
        end
        return palette[quant]
    end

    local function verify_schema()
        if schema_checked then return schema_ok end
        schema_checked = true
        schema_ok = false
        if not N.object_info then return false end
        local info = call(N.object_info, 'vvhx8ga')
        if type(info) ~= 'table' or type(info.fields) ~= 'table' then return false end
        local has_pos, has_flag = false, false
        for _, r in pairs(info.fields) do
            if type(r) == 'table' then
                local id = norm_id(r.id)
                local tp = tonumber(r.type)
                if id == '4b7fae39' and (tp == nil or tp == 3) then has_pos = true end
                if id == 'b463e168' and (tp == nil or tp == 1) then has_flag = true end
            end
        end
        local pinfo = call(N.object_info, 'un6y1d')
        local has_player = type(pinfo) == 'table' and type(pinfo.fields) == 'table'
        schema_ok = has_pos and has_flag and has_player
        return schema_ok
    end

    local function resolve_avatar(session, now)
        if not session or call(G.in_session, session) ~= true then
            av_player, av_goid = nil, nil
            return nil
        end
        if av_player and call(G.game_object_exists, session, av_player) == true
           and call(G.game_object_is_type, session, av_player, 'un6y1d') == true then
            local av = call(G.game_object_field, session, av_player, 'u4d1h9a')
            if av and call(G.game_object_exists, session, av) == true
               and call(G.game_object_is_type, session, av, 'vvhx8ga') == true then
                av_goid = av
                return av
            end
        end
        if now < av_next then return nil end
        av_next = now + 0.25
        local peer = call(N.peer_id)
        if peer == nil then return nil end
        local owned = call(G.objects_owned_by, session, peer)
        if type(owned) ~= 'table' then return nil end
        for _, id in pairs(owned) do
            if call(G.game_object_exists, session, id) == true
               and call(G.game_object_is_type, session, id, 'un6y1d') == true then
                local av = call(G.game_object_field, session, id, 'u4d1h9a')
                if av and call(G.game_object_exists, session, av) == true
                   and call(G.game_object_is_type, session, av, 'vvhx8ga') == true then
                    av_player, av_goid = id, av
                    return av
                end
            end
        end
        av_goid = nil
        return nil
    end

    local function read_map_pin(session, now)
        if not verify_schema() then return false end
        local av = resolve_avatar(session, now)
        if not av then return false end
        if call(G.game_object_exists, session, av) ~= true
           or call(G.game_object_is_type, session, av, 'vvhx8ga') ~= true then
            av_goid = nil
            return false
        end
        local flag = call(G.game_object_field, session, av, 'kv9qrhc')
        if (tonumber(flag) or 0) == 0 then return false end
        local raw = call(G.game_object_field, session, av, 'wfxoobb')
        if not raw then return false end
        local px, py, pz
        if v3_elems then
            px, py, pz = call(v3_elems, raw)
        end
        if not finite(px) then
            px, py, pz = point3(raw)
        end
        if not (finite(px) and finite(py) and finite(pz)) then return false end
        if math.abs(px) > 4000 or math.abs(py) > 4000 then return false end
        return true, px, py, pz
    end

    local function poll_map_pin(now)
        if not pin_cached_ready or now < pin_next - 1.0 or now >= pin_next then
            pin_cached_ready = true
            pin_next = now + 0.07
            local session = call(N.game_session)
            local active, px, py, pz = read_map_pin(session, now)
            if active then
                pin_cached_active = true
                pin_cached_x, pin_cached_y, pin_cached_z = px, py, pz
            else
                pin_cached_active = false
            end
        end
        if not pin_cached_active then return false end
        return true, pin_cached_x, pin_cached_y, pin_cached_z
    end

    local function flush_blank(obj, is_dirty)
        if obj and is_dirty and live(world) then
            call(L.reset, obj)
            local z = vec(0, 0, 0)
            call(L.add_line, obj, COL(0, 0, 0, 0), z, z)
            call(L.dispatch, world, obj)
        end
        return false
    end

    local function hide()
        dirty_d = flush_blank(line_d, dirty_d)
        dirty_x = flush_blank(line_x, dirty_x)
        R.active = false
        R.dist = 0
    end

    local function release()
        hide()
        for obj, w in pairs(lines_owned) do
            if live(w) then call(W.destroy_line_object, w, obj) end
        end
        lines_owned, line_d, line_x = {}, nil, nil
        col_cache, color_frame, prev_t = {}, 0, 0
        dirty_d, dirty_x = false, false
        schema_checked, schema_ok = false, false
        av_player, av_goid, av_next = nil, nil, 0
        pin_next, pin_cached_active, pin_cached_ready = 0, false, false
        pin_cached_x, pin_cached_y, pin_cached_z = 0, 0, 0
        last_px, last_py, pin_z_hint, smooth_gz = nil, nil, nil, nil
        phase_s1, phase_s2, phase_s3 = 0, 0, 0
    end

    local function ensure_line(is_xray)
        if is_xray then
            if not line_x then
                line_x = call(W.create_line_object, world, true)
                if line_x then lines_owned[line_x] = world end
            end
            return line_x
        else
            if not line_d then
                line_d = call(W.create_line_object, world, false)
                if line_d then lines_owned[line_d] = world end
            end
            return line_d
        end
    end

    local function view_perp(px, py, pz, tx, ty, tz, camx, camy, camz)
        local vx, vy, vz = px - camx, py - camy, pz - camz
        local d = math.sqrt(vx * vx + vy * vy + vz * vz)
        if d < 0.05 then return 0, 0, 1, 0.05 end
        local sx = ty * vz - tz * vy
        local sy = tz * vx - tx * vz
        local sz = tx * vy - ty * vx
        local sl = math.sqrt(sx * sx + sy * sy + sz * sz)
        if sl < 1e-5 then return 0, 0, 1, d end
        return sx / sl, sy / sl, sz / sl, d
    end

    local function add_star(is_xray, px, py, pz, camx, camy, camz, radius_px, col_w, col_p)
        local vx, vy, vz = px - camx, py - camy, pz - camz
        if vx * frame_fx + vy * frame_fy + vz * frame_fz < -1.0 then return end
        local d = math.sqrt(vx * vx + vy * vy + vz * vz)
        if d < 0.2 then return end
        local r = d * radius_px
        local rx, ry = -vy, vx
        local rl = math.sqrt(rx * rx + ry * ry)
        if rl < 1e-4 then rx, ry = 1, 0 else rx, ry = rx / rl, ry / rl end
        local ux = (ry * vz) / d
        local uy = (-rx * vz) / d
        local uz = (rx * vy - ry * vx) / d
        local ul = math.sqrt(ux * ux + uy * uy + uz * uz)
        if ul > 1e-4 then ux, uy, uz = ux / ul, uy / ul, uz / ul else ux, uy, uz = 0, 0, 1 end

        local r1 = r * 1.15
        push_line(is_xray, px - rx * r1, py - ry * r1, pz, px + rx * r1, py + ry * r1, pz, col_w)
        push_line(is_xray, px - ux * r1, py - uy * r1, pz - uz * r1, px + ux * r1, py + uy * r1, pz + uz * r1, col_w)
        local r2 = r * 0.85
        local p1x, p1y, p1z = px + rx * r2, py + ry * r2, pz
        local p2x, p2y, p2z = px + ux * r2, py + uy * r2, pz + uz * r2
        local p3x, p3y, p3z = px - rx * r2, py - ry * r2, pz
        local p4x, p4y, p4z = px - ux * r2, py - uy * r2, pz - uz * r2
        push_line(is_xray, p1x, p1y, p1z, p2x, p2y, p2z, col_p)
        push_line(is_xray, p2x, p2y, p2z, p3x, p3y, p3z, col_p)
        push_line(is_xray, p3x, p3y, p3z, p4x, p4y, p4z, col_p)
        push_line(is_xray, p4x, p4y, p4z, p1x, p1y, p1z, col_p)
    end

    -- Minimalist floating 3D diamond beacon + vertical needle + subtle ground ring
    local function add_pin_beacon(bx, by, gz, camx, camy, camz, now, pal, master_a, xray_mode)
        local vx, vy, vz = bx - camx, by - camy, (gz + 3.0) - camz
        local d_cam = math.sqrt(vx * vx + vy * vy + vz * vz)
        local bob = math.sin(now * 3.1) * 0.22
        local top_z = gz + 3.1 + bob
        local r = clamp(d_cam * 0.0095, 0.28, 3.0)
        local rh = r * 1.45
        local ang = now * 1.25
        local ca, sa = math.cos(ang) * r, math.sin(ang) * r
        ex_buf[1], ey_buf[1] = bx + ca, by + sa
        ex_buf[2], ey_buf[2] = bx - sa, by + ca
        ex_buf[3], ey_buf[3] = bx - ca, by - sa
        ex_buf[4], ey_buf[4] = bx + sa, by - ca

        for pass = 1, (xray_mode == 2 and 2 or 1) do
            local is_xray = xray_mode == 3 or pass == 2
            local a_mul = xray_mode == 3 and 0.95 or (is_xray and 0.62 or 1.0)
            local cw = rgba(pal.w, 240 * master_a * a_mul)
            local cp = rgba(pal.p, 210 * master_a * a_mul)
            local cs = rgba(pal.s, 175 * master_a * a_mul)
            push_line(is_xray, bx, by, gz + 0.10, bx, by, top_z - rh, cp)
            for k = 1, 4 do
                local nk = (k % 4) + 1
                push_line(is_xray, bx, by, top_z + rh, ex_buf[k], ey_buf[k], top_z, cw)
                push_line(is_xray, bx, by, top_z - rh, ex_buf[k], ey_buf[k], top_z, cp)
                push_line(is_xray, ex_buf[k], ey_buf[k], top_z, ex_buf[nk], ey_buf[nk], top_z, cs)
            end
        end

        local gr = clamp(d_cam * 0.012, 1.1, 2.8)
        local ring_xray = (xray_mode == 3)
        local cr = rgba(pal.p, 155 * master_a)
        local prev_x, prev_y = bx + gr, by
        for i = 1, RING_N do
            local nx, ny = bx + RING_COS[i] * gr, by + RING_SIN[i] * gr
            push_line(ring_xray, prev_x, prev_y, gz + 0.14, nx, ny, gz + 0.14, cr)
            prev_x, prev_y = nx, ny
        end
    end

    local function dispatch_queue(is_xray)
        local buf = is_xray and qx_buf or qd_buf
        local n = is_xray and qx_n or qd_n
        if n == 0 then
            if is_xray then dirty_x = flush_blank(line_x, dirty_x)
            else dirty_d = flush_blank(line_d, dirty_d) end
            return
        end
        local obj = ensure_line(is_xray)
        if not obj then
            for i = 1, n do buf[i][7] = nil end
            return
        end
        L.reset(obj)
        for i = 1, n do
            local s = buf[i]
            L.add_line(obj, s[7], vec(s[1], s[2], s[3]), vec(s[4], s[5], s[6]))
            s[7] = nil
        end
        L.dispatch(world, obj)
        if is_xray then dirty_x = true else dirty_d = true end
    end

    local function push_seg(index, camx, camy, camz, xray_mode, master_a, progress, col_core, col_halo, halo_px, ghost_col)
        local x0, y0, z0 = cx_buf[index - 1], cy_buf[index - 1], cz_buf[index - 1]
        local x1, y1, z1 = cx_buf[index], cy_buf[index], cz_buf[index]
        local primary_xray = (xray_mode == 3 and progress >= 0.04)
        if col_core then
            push_line(primary_xray, x0, y0, z0, x1, y1, z1, col_core)
        end
        if master_a >= 0.25 and col_halo and halo_px and halo_px > 0 then
            local mx_s, my_s, mz_s = (x0 + x1) * 0.5, (y0 + y1) * 0.5, (z0 + z1) * 0.5
            local sx, sy, sz, d_cam = view_perp(mx_s, my_s, mz_s, x1 - x0, y1 - y0, z1 - z0, camx, camy, camz)
            local off = d_cam * halo_px
            local ox, oy, oz = sx * off, sy * off, sz * off
            push_line(primary_xray, x0 + ox, y0 + oy, z0 + oz, x1 + ox, y1 + oy, z1 + oz, col_halo)
            push_line(primary_xray, x0 - ox, y0 - oy, z0 - oz, x1 - ox, y1 - oy, z1 - oz, col_halo)
        end
        if xray_mode == 2 and ghost_col and progress >= 0.05 then
            push_line(true, x0, y0, z0, x1, y1, z1, ghost_col)
        end
    end

    local function step_body(now, mission, me, aim, opts, live_world)
        if not (W.create_line_object and W.destroy_line_object and L.add_line and L.reset and L.dispatch and V3 and COL) then
            hide(); R.status = 'NO API'; return
        end
        if not mission or mission.in_mission == false then
            pin_next, pin_cached_active, pin_cached_ready = 0, false, false
            hide(); R.status = 'NO MISSION'; return
        end
        local w = live_world or call(A.main_world)
        if not live(w) then
            pin_next, pin_cached_active, pin_cached_ready = 0, false, false
            hide(); R.status = 'WAIT WORLD'; return
        end
        local ep = mission.epoch
        if world ~= w or epoch ~= ep then
            release()
            world, epoch = w, ep
        end

        if type(me) ~= 'table' or me.life == 'dead' then
            pin_next, pin_cached_active, pin_cached_ready = 0, false, false
            hide(); R.status = 'WAIT PLAYER'; return
        end
        local mx, my, mz = point3(me.position)
        if not mx then
            hide(); R.status = 'NO POS'; return
        end
        local camx, camy, camz = point3(aim and aim.camera)
        local fx, fy, fz = point3(aim and aim.forward)
        if not camx or not fx then
            hide(); R.status = 'NO CAM'; return
        end
        frame_fx, frame_fy, frame_fz = fx, fy, fz

        local active, px, py, pz = poll_map_pin(now)
        if not active then
            last_px, last_py, pin_z_hint, smooth_gz = nil, nil, nil, nil
            hide(); R.status = 'NO PIN'; return
        end

        local pin_moved = false
        if not last_px or math.abs(px - last_px) > 0.5 or math.abs(py - last_py) > 0.5 then
            pin_moved = true
            last_px, last_py = px, py
            pin_z_hint, smooth_gz = nil, nil
            deploy_t0 = now
            phase_s1, phase_s2, phase_s3 = 0, 0, 0
        end

        local dx, dy = px - mx, py - my
        local dist = math.sqrt(dx * dx + dy * dy)
        R.dist = dist
        if dist < 2.2 then
            hide(); R.status = 'ARRIVED'; return
        end

        local level = opts.load_level or 0
        local min_dt = (level >= 3) and 0.050 or ((level >= 2) and 0.033 or 0.015)
        local elapsed = now - prev_t
        if not pin_moved and (dirty_d or dirty_x) and elapsed >= 0 and elapsed < min_dt then
            return
        end
        local dt = clamp(elapsed, 0.001, 0.1)
        prev_t = now
        color_frame = color_frame + 1
        local target_gz = nil
        if math.abs(pz) > 0.05 and math.abs(pz) < 400 then
            target_gz = pz
        else
            if aim and aim.camera_hit == true then
                local hx, hy, hz = point3(aim.camera_point)
                if hx and ((hx - px) ^ 2 + (hy - py) ^ 2) <= 324 and math.abs(hz - mz) < 140 then
                    pin_z_hint = hz
                end
            end
            target_gz = pin_z_hint or mz
        end
        if not smooth_gz then
            smooth_gz = target_gz
        else
            smooth_gz = smooth_gz + (target_gz - smooth_gz) * clamp(dt * 4.5, 0, 1)
        end

        local want_fade = (opts.ads_fade ~= false and aim and aim.aiming == true) and 0.16 or 1.0
        local f_spd = (want_fade < fade_cur) and 9.5 or 5.0
        fade_cur = fade_cur + (want_fade - fade_cur) * clamp(dt * f_spd, 0, 1)
        local arrive_fade = clamp((dist - 2.2) / 3.8, 0, 1)
        local user_alpha = clamp((tonumber(opts.alpha) or 80) / 100, 0.25, 1.0)
        local master_a = fade_cur * arrive_fade * user_alpha
        if master_a < 0.02 then hide(); return end

        -- style: 1 = Minimal Filament+Comet (default), 2 = Hologram Silk+Pearls, 3 = Sky High Arc
        local style = math.floor(clamp(tonumber(opts.style) or 1, 1, 3))
        local xray_mode = math.floor(clamp(tonumber(opts.xray) or 1, 1, 3))
        local pal = PALETTES[math.floor(clamp(tonumber(opts.color) or 1, 1, 4))] or PALETTES[1]

        local tx, ty = dx / dist, dy / dist
        local cam_h = math.sqrt((camx - mx) ^ 2 + (camy - my) ^ 2)
        local first_person = cam_h < 0.95
        local rlen = math.sqrt(fx * fx + fy * fy)
        local rx, ry = 0, 0
        if rlen > 1e-4 then rx, ry = fy / rlen, -fx / rlen end

        local ax, ay, az
        if first_person then
            ax = mx + tx * 0.55 + rx * 0.18
            ay = my + ty * 0.55 + ry * 0.18
            az = mz + 1.02
        else
            ax = mx + rx * 0.24 + tx * 0.14
            ay = my + ry * 0.24 + ty * 0.14
            az = mz + 1.38
        end

        local bx, by = px, py
        local bz = smooth_gz + (style == 3 and 3.05 or 0.90)
        local px_perp, py_perp = -ty, tx

        local N_SEG = (dist < 35) and 24 or ((dist < 120) and 36 or 48)
        local deploy_u = clamp((now - deploy_t0) / 0.42, 0.04, 1.0)
        deploy_u = 1 - (1 - deploy_u) * (1 - deploy_u)
        local max_i = math.max(2, math.floor(N_SEG * deploy_u + 0.5))

        local sky_peak = clamp(dist * 0.23, 6.5, 46.0)
        local ds_arch = clamp(dist * 0.042, 0.45, 9.5)
        local ds_dip = (not first_person) and math.min(0.62, dist * 0.022) or 0
        local ds_sway_v = clamp(dist * 0.0038, 0.04, 0.32)
        local ds_sway_h = clamp(dist * 0.0028, 0.03, 0.22)
        local whisp_arch = clamp(dist * 0.030, 0.35, 6.5)

        for i = 0, max_i do
            local u = i / N_SEG
            local lx = ax + (bx - ax) * u
            local ly = ay + (by - ay) * u
            local lz = az + (bz - az) * u
            local sin_u = math.sin(u * math.pi)
            if style == 1 then
                lz = lz + whisp_arch * sin_u
            elseif style == 2 then
                local dip = -ds_dip * sin_u * (1 - u) * (1 - u)
                local arch = ds_arch * sin_u * (0.32 + 0.68 * u)
                local wv = math.sin(u * 9.5 - now * 2.15) * ds_sway_v * sin_u
                local wh = math.cos(u * 6.5 - now * 1.55) * ds_sway_h * sin_u
                lx = lx + px_perp * wh
                ly = ly + py_perp * wh
                lz = lz + dip + arch + wv
            else
                lz = lz + 4.0 * sky_peak * u * (1 - u)
            end
            cx_buf[i], cy_buf[i], cz_buf[i] = lx, ly, lz
        end

        qd_n, qx_n = 0, 0

        if style == 1 then
            local c_rate = clamp(32.0 / math.max(dist, 30.0), 0.36, 0.68)
            phase_s2 = (phase_s2 + dt * c_rate) % 1.32
            local head = phase_s2
            local tail_len = 0.24
            for i = 1, max_i do
                local u = (i - 0.5) / N_SEG
                local end_f = clamp(u * 12, 0.25, 1.0)
                local d_head = head - u
                if d_head >= 0 and d_head <= tail_len then
                    local k = 1 - d_head / tail_len
                    local c_w = rgba(pal.w, 250 * k * master_a)
                    local c_p = rgba(pal.p, 175 * k * master_a)
                    local c_g = rgba(pal.w, 115 * k * master_a)
                    push_seg(i, camx, camy, camz, xray_mode, master_a,
                        u, c_w, c_p, 0.0005 + 0.0010 * k, c_g)
                else
                    local c_base = rgba(pal.p, 95 * master_a * end_f)
                    local c_g = rgba(pal.p, 48 * master_a * end_f)
                    push_seg(i, camx, camy, camz, xray_mode, master_a,
                        u, c_base, nil, 0, c_g)
                end
            end
            if head > 0.03 and head < deploy_u * 0.99 then
                local fidx = head * N_SEG
                local i0 = math.max(0, math.min(max_i - 1, math.floor(fidx)))
                local fr = clamp(fidx - i0, 0, 1)
                local sx = cx_buf[i0] + (cx_buf[i0 + 1] - cx_buf[i0]) * fr
                local sy = cy_buf[i0] + (cy_buf[i0 + 1] - cy_buf[i0]) * fr
                local sz = cz_buf[i0] + (cz_buf[i0 + 1] - cz_buf[i0]) * fr
                local px_ray = (xray_mode == 3)
                add_star(px_ray, sx, sy, sz, camx, camy, camz, 0.0042,
                    rgba(pal.w, 255 * master_a), rgba(pal.p, 220 * master_a))
                if xray_mode == 2 then
                    add_star(true, sx, sy, sz, camx, camy, camz, 0.0036,
                        rgba(pal.w, 150 * master_a), rgba(pal.p, 120 * master_a))
                end
            end
        elseif style == 2 then
            for i = 1, max_i do
                local u = (i - 0.5) / N_SEG
                local end_f = clamp(u * 14, 0.25, 1.0) * clamp((1 - u) * 14, 0.35, 1.0)
                local c_w = rgba(pal.w, 228 * master_a * end_f)
                local c_p = rgba(pal.p, 128 * master_a * end_f)
                local c_g = rgba(pal.p, 68 * master_a * end_f)
                push_seg(i, camx, camy, camz, xray_mode, master_a,
                    u, c_w, c_p, 0.00095, c_g)
            end
            local p_rate = clamp(18.0 / math.max(dist, 22.0), 0.14, 0.45)
            phase_s1 = (phase_s1 + dt * p_rate) % 1.0
            for k = 0, 2 do
                local pu = (phase_s1 + k / 3.0) % 1.0
                if pu > 0.04 and pu < deploy_u * 0.98 then
                    local fidx = pu * N_SEG
                    local i0 = math.max(0, math.min(max_i - 1, math.floor(fidx)))
                    local fr = clamp(fidx - i0, 0, 1)
                    local sx = cx_buf[i0] + (cx_buf[i0 + 1] - cx_buf[i0]) * fr
                    local sy = cy_buf[i0] + (cy_buf[i0 + 1] - cy_buf[i0]) * fr
                    local sz = cz_buf[i0] + (cz_buf[i0 + 1] - cz_buf[i0]) * fr
                    local px_ray = (xray_mode == 3)
                    add_star(px_ray, sx, sy, sz, camx, camy, camz, 0.0036,
                        rgba(pal.w, 245 * master_a), rgba(pal.p, 200 * master_a))
                    if xray_mode == 2 then
                        add_star(true, sx, sy, sz, camx, camy, camz, 0.0032,
                            rgba(pal.w, 120 * master_a), rgba(pal.p, 95 * master_a))
                    end
                end
            end
        else
            local s_rate = clamp(24.0 / math.max(dist, 28.0), 0.20, 0.52)
            phase_s3 = (phase_s3 + dt * s_rate) % 1.0
            local su = phase_s3
            for i = 1, max_i do
                local u = (i - 0.5) / N_SEG
                local env = 0.28 + 0.72 * math.sin(u * math.pi)
                local d_sp = su - u
                local boost = (d_sp >= 0 and d_sp <= 0.14) and (1 - d_sp / 0.14) or 0
                local c_w = rgba(pal.w, math.min(255, (215 * env + 70 * boost) * master_a))
                local c_p = rgba(pal.p, math.min(230, (125 * env + 75 * boost) * master_a))
                local c_g = rgba(pal.p, math.min(135, (72 * env + 45 * boost) * master_a))
                push_seg(i, camx, camy, camz, xray_mode, master_a,
                    u, c_w, c_p, 0.00095 + 0.00055 * boost, c_g)
            end
            if su > 0.03 and su < deploy_u * 0.99 then
                local fidx = su * N_SEG
                local i0 = math.max(0, math.min(max_i - 1, math.floor(fidx)))
                local fr = clamp(fidx - i0, 0, 1)
                local sx = cx_buf[i0] + (cx_buf[i0 + 1] - cx_buf[i0]) * fr
                local sy = cy_buf[i0] + (cy_buf[i0 + 1] - cy_buf[i0]) * fr
                local sz = cz_buf[i0] + (cz_buf[i0 + 1] - cz_buf[i0]) * fr
                local px_ray = (xray_mode == 3)
                add_star(px_ray, sx, sy, sz, camx, camy, camz, 0.0044,
                    rgba(pal.w, 255 * master_a), rgba(pal.p, 215 * master_a))
                if xray_mode == 2 then
                    add_star(true, sx, sy, sz, camx, camy, camz, 0.0038,
                        rgba(pal.w, 160 * master_a), rgba(pal.p, 125 * master_a))
                end
            end
        end

        if not first_person and deploy_u > 0.05 then
            add_star(false, ax, ay, az, camx, camy, camz, 0.0024,
                rgba(pal.w, 200 * master_a), rgba(pal.p, 165 * master_a))
        end

        if deploy_u >= 0.85 then
            local vbx, vby, vbz = bx - camx, by - camy, (smooth_gz + 2.0) - camz
            if (vbx * fx + vby * fy + vbz * fz) > -6.5 then
                local b_alpha = master_a * clamp((deploy_u - 0.85) / 0.15, 0, 1)
                add_pin_beacon(bx, by, smooth_gz, camx, camy, camz, now, pal, b_alpha, xray_mode)
            end
        end

        dispatch_queue(false)
        dispatch_queue(true)
        R.active = true
        R.status = 'ACTIVE'
    end

    function R.clear()
        hide()
    end

    function R.reset()
        release()
        world, epoch = nil, nil
    end

    function R.shutdown()
        release()
        world, epoch = nil, nil
    end

    function R.step(now, mission, me, aim, opts, live_world)
        frame_live_world = live_world
        opts = opts or {}
        if opts.on == false then
            pin_next, pin_cached_active, pin_cached_ready = 0, false, false
            if R.status ~= 'DISABLED' then hide() end
            R.status = 'DISABLED'
            return
        end
        if now < retry_until then hide(); return end

        local ok, step_err = pcall(step_body, now, mission, me, aim, opts, live_world)
        if not ok then
            call(release)
            retry_until = now + 2.0
            R.status = 'RECOVERING'
            print('[minimal_hud] waypoint tether recovered: ' .. tostring(step_err))
        end
    end

    return R
end

return M
