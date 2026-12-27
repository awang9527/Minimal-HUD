-- Minimal Tactical HUD — World-Space 3D Supply & Pickup Markers (Zero-GC, Toggleable & Range-Adjustable)
local M = {}
local CIRCLE_SEG16 = { segments = 16 }

local function finite(v)
    return type(v) == 'number' and v == v and math.abs(v) < 1e6
end

local function clamp(v, lo, hi)
    if not finite(v) then return lo end
    if v < lo then return lo elseif v > hi then return hi end
    return v
end

local function call(fn, ...)
    if type(fn) ~= 'function' then return nil end
    local ok, a, b, c = pcall(fn, ...)
    if ok then return a, b, c end
    return nil
end

local function read_field(api, name) return api and api[name] end
local function method(api, name)
    if api == nil then return nil end
    local ok, f = pcall(read_field, api, name)
    return (ok and type(f) == 'function') and f or nil
end

local function read_ud_xyz(p) return p.x, p.y, p.z end

local function sort_items_cmp(a, b)
    if a.prio ~= b.prio then return a.prio < b.prio end
    return a.d < b.d
end

local SUPPLY_KINDS = {
    { hex = '5052ec6a928ccf1a', kind = 'pod'  },
    { hex = 'a94913ca014f7579', kind = 'box'  },
    { hex = '49119612eb284a48', kind = 'box'  },
    { hex = '79ccffd281e3f3a9', kind = 'ammo' },
    { hex = 'cc102a849e8930ef', kind = 'ammo' },
    { hex = '97af34fbf093409c', kind = 'gren' },
    { hex = 'b4ca4c5b922f7965', kind = 'stim' },
}

local KIND_BY_HEX = {}
for i = 1, #SUPPLY_KINDS do KIND_BY_HEX[SUPPLY_KINDS[i].hex] = SUPPLY_KINDS[i].kind end

local ICON_SLUG = {
    pod   = 'mods/minimal_hud/img/resupply',
    loose = 'mods/minimal_hud/img/resupply',
    ammo  = 'mods/minimal_hud/img/mode_auto',
    gren  = 'mods/minimal_hud/img/nadev_g_frag',
    stim  = 'mods/minimal_hud/img/stim',
}

local TINT = {
    pod   = { 218, 228, 236 },
    loose = { 218, 228, 236 },
    ammo  = { 236, 214, 150 },
    gren  = { 232, 166, 128 },
    stim  = { 158, 228, 186 },
}

local POD_R2 = 2.5 * 2.5
local FULL_SLICE = 140
local CAM_SLICE = 500

function M.new(E)
    local W, U, C, Q, A = E.World or {}, E.Unit or {}, E.Camera or {}, E.Quaternion or {}, E.Application or {}
    local V3 = E.Vector3

    -- Immutable engine function refs ONLY (never cache temporary IdString64/Vector3/Camera objects)
    local FN = {
        v3_elems = method(V3, 'to_elements'),
        v3_x     = method(V3, 'x'),
        v3_y     = method(V3, 'y'),
        v3_z     = method(V3, 'z'),
        w_units  = method(W, 'units'),
        w_ubr    = method(W, 'units_by_resource'),
        u_alive  = method(U, 'alive'),
        u_nsgi   = method(U, 'num_scene_graph_items'),
        u_wpos   = method(U, 'world_position'),
        u_dname  = method(U, 'debug_name'),
        u_cam    = method(U, 'camera'),
        u_ncam   = method(U, 'num_cameras'),
        c_w2s    = method(C, 'world_to_screen'),
        c_pos    = method(C, 'world_position'),
        c_rot    = method(C, 'world_rotation'),
        c_fov    = method(C, 'vertical_fov'),
        q_fwd    = method(Q, 'forward'),
        a_worlds = method(A, 'worlds'),
        a_mainw  = method(A, 'main_world'),
        a_bbsize = method(A, 'back_buffer_size'),
        id_hex   = method(E.IdString64, 'from_hex'),
    }

    local ST = {
        world = nil, epoch = nil, live_world = nil,
        cv_last = nil, gui_dirty = false, last_eval_at = -99, moving_until = -99,
        bb_at = -99, scan_pods = {}, scan_boxes = {}, scan_discs = {}, rec_pool = {},
        vis_cache = {}, vis_cache_n = 0, vis_cache_sc = nil, items = {}, item_pool = {}, vis_slice = {},
        dbg_cache = {}, dbg_cache_n = 0,
        col_pool = {}, col_n = 0, opt_pool = {}, opt_n = 0, txt_pool = {}, txt_n = 0,
        next_scan = 0, prev_t = 0, fade_cur = 1.0,
        scan_mode = 'ubr', ubr_empty = 0, next_full_probe = 0, next_ubr_retry = 0, full_job = nil,
        pod_st = {}, loose_list = {}, disc_list = {},
        cam_unit = nil, cam_job = nil, cam_retry = 0, cam_wait = 0.5, cam_miss = 0,
        cam_ok = false, cam_pos = { 0, 0, 0 }, cam_fwd = { 0, 1, 0 }, cam_has_fwd = false, cam_obj = nil,
        cam_updated_at = -1e9, cam_updated_seq = -1, frame_seq = nil,
        arg_now = 0, arg_mis = nil, arg_me = nil, arg_aim = nil, arg_opts = nil, arg_sc = 1,
    }

    local function alloc_col(r, g, b, a)
        local n = ST.col_n + 1
        ST.col_n = n
        local c = ST.col_pool[n]
        if not c then
            c = { r, g, b, a }; ST.col_pool[n] = c
        else
            c[1], c[2], c[3], c[4] = r, g, b, a
        end
        return c
    end

    local function alloc_img_opt(r, g, b, a)
        local c = alloc_col(r, g, b, a)
        local n = ST.opt_n + 1
        ST.opt_n = n
        local o = ST.opt_pool[n]
        if not o then o = { color = c }; ST.opt_pool[n] = o else o.color = c end
        return o
    end

    local function alloc_txt_opt(sz, r, g, b, a)
        local c = alloc_col(r, g, b, a)
        local n = ST.txt_n + 1
        ST.txt_n = n
        local o = ST.txt_pool[n]
        if not o then
            o = { size = sz, align = 'center', color = c }
            ST.txt_pool[n] = o
        else
            o.size = sz
            o.color = c
        end
        return o
    end

    local function live(w)
        if w == nil then return false end
        if ST.live_world ~= nil and w == ST.live_world then return true end
        local ws = call(FN.a_worlds)
        if type(ws) ~= 'table' then return false end
        for _, v in pairs(ws) do if v == w then return true end end
        return false
    end

    -- Safe table-only point reader (NEVER pass Lua tables to native stingray.Vector3.* — native AV!)
    local function point3(p)
        if type(p) ~= 'table' then return nil end
        local x, y, z = p.x, p.y, p.z
        if finite(x) and finite(y) and finite(z) then return x, y, z end
        return nil
    end

    local function xyz(p)
        if p == nil then return nil end
        local tp = type(p)
        if tp == 'table' then return point3(p) end
        if tp ~= 'userdata' then return nil end
        local x, y, z
        if FN.v3_elems then x, y, z = call(FN.v3_elems, p) end
        if not finite(x) and FN.v3_x and FN.v3_y and FN.v3_z then
            x = call(FN.v3_x, p); y = call(FN.v3_y, p); z = call(FN.v3_z, p)
        end
        if not finite(x) then
            local ok, ux, uy, uz = pcall(read_ud_xyz, p)
            if ok then x, y, z = ux, uy, uz end
        end
        if finite(x) and finite(y) and finite(z) then return x, y, z end
        return nil
    end

    local function unit_pos(u)
        if not u then return nil end
        if FN.u_alive and call(FN.u_alive, u) ~= true then return nil end
        if FN.u_nsgi then
            local ns = call(FN.u_nsgi, u)
            if not (finite(ns) and ns >= 1) then return nil end
        end
        local p = call(FN.u_wpos, u, 1)
        local x, y, z = xyz(p)
        if not x then
            p = call(FN.u_wpos, u, 0)
            x, y, z = xyz(p)
        end
        if x and math.abs(x) < 4000 and math.abs(y) < 4000 then return x, y, z end
        return nil
    end

    local function clear_gui(cv, evaluated_at)
        local target = cv or ST.cv_last
        if target and ST.gui_dirty then
            pcall(target.clear, target)
            ST.gui_dirty = false
        end
        ST.last_eval_at = evaluated_at or -99
        ST.moving_until = -99
        ST.vis_cache_n, ST.vis_cache_sc = 0, nil
    end

    local function reset()
        clear_gui()
        ST.pod_st, ST.loose_list, ST.disc_list = {}, {}, {}
        ST.full_job, ST.next_scan = nil, 0
        ST.ubr_empty, ST.next_full_probe, ST.next_ubr_retry, ST.scan_mode = 0, 0, 0, 'ubr'
        ST.dbg_cache, ST.dbg_cache_n = {}, 0
        ST.cam_unit, ST.cam_job, ST.cam_retry, ST.cam_wait, ST.cam_miss = nil, nil, 0, 0.5, 0
        ST.cam_ok, ST.cam_has_fwd, ST.cam_obj = false, false, nil
        ST.cam_updated_at, ST.cam_updated_seq = -1e9, -1
        ST.bb_w, ST.bb_h, ST.bb_at = nil, nil, -99
        ST.bb_sw, ST.bb_sh, ST.bb_sc = nil, nil, nil
        for index = 1, #ST.rec_pool do ST.rec_pool[index].u = nil end
    end

    local function get_back_buffer(now, sw, sh, scale)
        if now < ST.bb_at or now - ST.bb_at >= 0.5 or ST.bb_sw ~= sw or ST.bb_sh ~= sh or ST.bb_sc ~= scale then
            local bw, bh = call(FN.a_bbsize)
            ST.bb_w = finite(bw) and bw > 0 and bw or sw * scale
            ST.bb_h = finite(bh) and bh > 0 and bh or sh * scale
            ST.bb_sw, ST.bb_sh, ST.bb_sc, ST.bb_at = sw, sh, scale, now
        end
        return ST.bb_w, ST.bb_h
    end

    local function read_cam_unit(u, aim_cx, aim_cy, aim_cz)
        if not u or (FN.u_alive and call(FN.u_alive, u) ~= true) then return nil end
        local c = call(FN.u_cam, u, 1)
        if not c then return nil end
        local cx, cy, cz = xyz(call(FN.c_pos, c))
        if not cx then return nil end
        local dx, dy, dz = cx - aim_cx, cy - aim_cy, cz - aim_cz
        local d2 = dx * dx + dy * dy + dz * dz
        if d2 > 36.0 then return nil end
        local fx, fy, fz
        if FN.c_rot and FN.q_fwd then
            local rot = call(FN.c_rot, c)
            if rot then fx, fy, fz = xyz(call(FN.q_fwd, rot)) end
        end
        return c, cx, cy, cz, fx, fy, fz, d2
    end

    local function update_camera(now, aim_cx, aim_cy, aim_cz)
        ST.cam_ok, ST.cam_obj = false, nil
        if not (FN.c_w2s and FN.c_pos and FN.u_cam and FN.u_ncam and V3) then return false end
        if ST.cam_unit then
            local c, cx, cy, cz, fx, fy, fz = read_cam_unit(ST.cam_unit, aim_cx, aim_cy, aim_cz)
            if c then
                ST.cam_miss = 0; ST.cam_ok = true; ST.cam_obj = c
                ST.cam_pos[1], ST.cam_pos[2], ST.cam_pos[3] = cx, cy, cz
                if fx then ST.cam_fwd[1], ST.cam_fwd[2], ST.cam_fwd[3] = fx, fy, fz; ST.cam_has_fwd = true
                else ST.cam_has_fwd = false end
                return true
            end
            if FN.u_alive and call(FN.u_alive, ST.cam_unit) ~= true then
                ST.cam_unit, ST.cam_miss = nil, 0
            else
                ST.cam_miss = ST.cam_miss + 1
                if ST.cam_miss < 4 then return false end
                ST.cam_unit, ST.cam_miss = nil, 0
            end
        end
        if not ST.cam_job then
            if now < ST.cam_retry or not FN.w_units then return false end
            local us = call(FN.w_units, ST.world)
            if type(us) ~= 'table' or #us == 0 then
                ST.cam_retry = now + ST.cam_wait
                ST.cam_wait = math.min(ST.cam_wait * 2, 6.0)
                return false
            end
            ST.cam_job = { units = us, n = #us, idx = 0, best_u = nil, best_d2 = 12.25 }
        end
        local j = ST.cam_job
        local last = math.min(j.n, j.idx + CAM_SLICE)
        for i = j.idx + 1, last do
            local u = j.units[i]
            if u and (not FN.u_alive or call(FN.u_alive, u) == true) then
                local nc = call(FN.u_ncam, u)
                if finite(nc) and nc > 0 then
                    local c, cx, cy, cz, fx, fy, fz, d2 = read_cam_unit(u, aim_cx, aim_cy, aim_cz)
                    if c and d2 < j.best_d2 then
                        j.best_u, j.best_d2 = u, d2
                        if d2 < 0.25 then
                            ST.cam_unit, ST.cam_job, ST.cam_wait, ST.cam_miss = u, nil, 0.5, 0
                            ST.cam_ok, ST.cam_obj = true, c
                            ST.cam_pos[1], ST.cam_pos[2], ST.cam_pos[3] = cx, cy, cz
                            if fx then ST.cam_fwd[1], ST.cam_fwd[2], ST.cam_fwd[3] = fx, fy, fz; ST.cam_has_fwd = true
                            else ST.cam_has_fwd = false end
                            return true
                        end
                    end
                end
            end
        end
        j.idx = last
        if last >= j.n then
            local bu = j.best_u
            ST.cam_job = nil
            if bu then
                ST.cam_unit, ST.cam_wait, ST.cam_miss = bu, 0.5, 0
                local c, cx, cy, cz, fx, fy, fz = read_cam_unit(bu, aim_cx, aim_cy, aim_cz)
                if c then
                    ST.cam_ok, ST.cam_obj = true, c
                    ST.cam_pos[1], ST.cam_pos[2], ST.cam_pos[3] = cx, cy, cz
                    if fx then ST.cam_fwd[1], ST.cam_fwd[2], ST.cam_fwd[3] = fx, fy, fz; ST.cam_has_fwd = true
                    else ST.cam_has_fwd = false end
                    return true
                end
            end
            ST.cam_retry = now + ST.cam_wait
            ST.cam_wait = math.min(ST.cam_wait * 2, 6.0)
        end
        return false
    end

    local function project_point(x, y, z, sw, sh, scale, bw, bh, camx, camy, camz, fx, fy, fz, aim_scr, fov_deg)
        if ST.cam_ok and ST.cam_obj then
            local cp = ST.cam_pos
            local ax, ay, az = x - cp[1], y - cp[2], z - cp[3]
            local fd = ST.cam_has_fwd and (ax * ST.cam_fwd[1] + ay * ST.cam_fwd[2] + az * ST.cam_fwd[3])
                                      or  (ax * fx + ay * fy + az * fz)
            if fd <= 0.45 then return nil end
            local sx_px, sy_px = xyz(call(FN.c_w2s, ST.cam_obj, V3(x, y, z)))
            if sx_px and sy_px then
                local gx, gy = (sx_px / bw) * sw, (1.0 - sy_px / bh) * sh
                if finite(gx) and finite(gy) and math.abs(gx) < 8000 and math.abs(gy) < 8000 then
                    return gx, gy
                end
            end
        end
        local hl = math.sqrt(fx * fx + fy * fy)
        if hl < 0.05 then return nil end
        local vx, vy, vz = x - camx, y - camy, z - camz
        local d = vx * fx + vy * fy + vz * fz
        if d < 0.8 then return nil end
        local rt = (vx * fy - vy * fx) / (hl * d)
        local ut = (-(vx * fx + vy * fy) * fz / hl + vz * hl) / d
        local focal = (sw * 0.5) / math.tan(clamp(fov_deg or 100, 35, 145) * math.pi / 360)
        local cx, cy = sw * 0.5, sh * 0.5
        if aim_scr and finite(aim_scr.x) and finite(aim_scr.y) then
            cx, cy = aim_scr.x / scale, aim_scr.y / scale
        end
        return cx + rt * focal, cy - ut * focal
    end

    local function classify_dbg(dn)
        local low = tostring(dn):lower()
        if low:find('ammo_rack', 1, true) and not low:find('box', 1, true) then return 'pod' end
        if low:find('supply_box', 1, true) or low:find('ammo_rack/ammo_box', 1, true) then return 'box' end
        if low:find('ammo_box_discoverable', 1, true) or low:find('ammo_support_discoverable', 1, true) then return 'ammo' end
        if low:find('grenade_box_discoverable', 1, true) then return 'gren' end
        if low:find('health_pack_discoverable', 1, true) then return 'stim' end
        return nil
    end

    local function finish_scan(pods, boxes, discs)
        local np, nb = #pods, #boxes
        for i = 1, np do pods[i].boxes = 0 end
        local loose = ST.loose_list
        for k = 1, #loose do loose[k] = nil end
        local nl = 0
        for b = 1, nb do
            local bx = boxes[b]
            local best_i, best_r2 = nil, POD_R2
            for p = 1, np do
                local pd = pods[p]
                local dx, dy, dz = bx.x - pd.x, bx.y - pd.y, bx.z - pd.z
                local r2 = dx * dx + dy * dy + dz * dz
                if r2 < best_r2 and math.abs(dz) < 3.0 then
                    best_r2 = r2; best_i = p
                end
            end
            if best_i then
                pods[best_i].boxes = pods[best_i].boxes + 1
            else
                nl = nl + 1; loose[nl] = bx
            end
        end
        for i = 1, np do ST.pod_st[i] = pods[i] end
        for i = np + 1, #ST.pod_st do ST.pod_st[i] = nil end
        for i = 1, #discs do ST.disc_list[i] = discs[i] end
        for i = #discs + 1, #ST.disc_list do ST.disc_list[i] = nil end
    end

    local function scan_ubr()
        if not (FN.w_ubr and FN.id_hex) then return false end
        local pods, boxes, discs = ST.scan_pods, ST.scan_boxes, ST.scan_discs
        for index = 1, #pods do pods[index] = nil end
        for index = 1, #boxes do boxes[index] = nil end
        for index = 1, #discs do discs[index] = nil end
        local count = 0
        for i = 1, #SUPPLY_KINDS do
            local sk = SUPPLY_KINDS[i]
            local id_obj = call(FN.id_hex, sk.hex)
            if id_obj ~= nil then
                local us = call(FN.w_ubr, ST.world, id_obj)
                if type(us) == 'table' then
                    for j = 1, #us do
                        local u = us[j]
                        local x, y, z = unit_pos(u)
                        if x then
                            count = count + 1
                            local rec = ST.rec_pool[count]
                            if not rec then rec = {}; ST.rec_pool[count] = rec end
                            rec.u, rec.x, rec.y, rec.z, rec.kind = u, x, y, z, sk.kind
                            if sk.kind == 'pod' then pods[#pods + 1] = rec
                            elseif sk.kind == 'box' then boxes[#boxes + 1] = rec
                            else discs[#discs + 1] = rec end
                        end
                    end
                end
            end
        end
        for index = count + 1, #ST.rec_pool do ST.rec_pool[index].u = nil end
        finish_scan(pods, boxes, discs)
        return count > 0
    end

    local function scan_full_step()
        if not (FN.w_units and FN.u_dname) then return true end
        if not ST.full_job then
            local us = call(FN.w_units, ST.world)
            if type(us) ~= 'table' then return true end
            ST.full_job = { units = us, n = #us, idx = 0, pods = {}, boxes = {}, discs = {} }
        end
        local j = ST.full_job
        local last = math.min(j.n, j.idx + FULL_SLICE)
        for i = j.idx + 1, last do
            local u = j.units[i]
            if u and (not FN.u_alive or call(FN.u_alive, u) == true) then
                local dn = call(FN.u_dname, u)
                local k = nil
                if dn ~= nil then
                    if type(dn) ~= 'string' then dn = tostring(dn) end
                    local cached = ST.dbg_cache[dn]
                    if cached ~= nil then
                        k = cached or nil
                    else
                        k = classify_dbg(dn)
                        if not k then
                            local lo = tostring(dn):lower()
                            for hex, k2 in pairs(KIND_BY_HEX) do
                                if lo:find(hex, 1, true) then k = k2; break end
                            end
                        end
                        if ST.dbg_cache_n >= 1024 then
                            ST.dbg_cache, ST.dbg_cache_n = {}, 0
                        end
                        ST.dbg_cache[dn] = k or false
                        ST.dbg_cache_n = ST.dbg_cache_n + 1
                    end
                end
                if k then
                    local x, y, z = unit_pos(u)
                    if x then
                        local rec = { u = u, x = x, y = y, z = z, kind = k }
                        if k == 'pod' then j.pods[#j.pods + 1] = rec
                        elseif k == 'box' then j.boxes[#j.boxes + 1] = rec
                        else j.discs[#j.discs + 1] = rec end
                    end
                end
            end
        end
        j.idx = last
        if last >= j.n then
            finish_scan(j.pods, j.boxes, j.discs)
            ST.full_job = nil
            return true
        end
        return false
    end

    local function kind_cfg(kind, opts)
        if kind == 'pod' or kind == 'loose' then
            return opts.show_supply ~= false, clamp(tonumber(opts.range_supply) or 90, 15, 220)
        elseif kind == 'ammo' then
            return opts.show_ammo ~= false, clamp(tonumber(opts.range_ammo) or 50, 10, 180)
        elseif kind == 'gren' then
            return opts.show_gren ~= false, clamp(tonumber(opts.range_gren) or 50, 10, 180)
        elseif kind == 'stim' then
            return opts.show_stim ~= false, clamp(tonumber(opts.range_stim) or 50, 10, 180)
        end
        return false, 0
    end

    local function consider(rec, kind, boxes, camx, camy, camz, fx, fy, fz)
        local show_k, max_r = kind_cfg(kind, ST.arg_opts)
        if not show_k or max_r <= 0 then return end
        local z_off = (kind == 'pod') and 1.15 or 0.35
        local cx, cy, cz = rec.x, rec.y, rec.z
        if cx and cy and cz then
            local cdx, cdy, cdz = cx - camx, cy - camy, cz - camz
            local pad = (kind == 'pod' or kind == 'loose') and 3.0 or 0.5
            local pre_r = max_r + pad
            if kind == 'pod' then
                if cdx * cdx + cdy * cdy > pre_r * pre_r then return end
                if cdz < 15.0 and (cdx * fx + cdy * fy + (cdz + z_off) * fz) <= -2.0 then return end
            else
                local cd2 = cdx * cdx + cdy * cdy + cdz * cdz
                if cd2 > pre_r * pre_r then return end
                if cdx * fx + cdy * fy + (cdz + z_off) * fz <= (kind == 'loose' and -2.0 or 0.45) then return end
            end
        end
        local x, y, z = unit_pos(rec.u)
        if not x then return end
        rec.x, rec.y, rec.z = x, y, z
        local dx, dy, dz = x - camx, y - camy, z - camz
        local d2 = dx * dx + dy * dy + dz * dz
        if d2 < 1.44 or d2 > max_r * max_r then return end
        local dz_top = dz + z_off
        if dx * fx + dy * fy + dz_top * fz <= 0.45 then return end
        local d = math.sqrt(d2)
        local items, item_pool = ST.items, ST.item_pool
        local n_items = #items + 1
        local it = item_pool[n_items]
        if not it then it = {}; item_pool[n_items] = it end
        it.x, it.y, it.z = x, y, z + z_off
        it.d, it.max_r, it.kind, it.boxes = d, max_r, kind, boxes or 0
        it.prio = (kind == 'pod' or kind == 'loose') and 1 or 2
        items[n_items] = it
    end

    local function refresh_camera(now, camx, camy, camz)
        local seq = ST.frame_seq
        if (seq ~= nil and ST.cam_updated_seq ~= seq) or (seq == nil and ST.cam_updated_at ~= now) then
            update_camera(now, camx, camy, camz)
            ST.cam_updated_at = now
            if seq ~= nil then ST.cam_updated_seq = seq end
        end
    end

    local function begin_frame(seq, render_t)
        ST.frame_seq, ST.render_t = seq, render_t
    end

    local function step_body()
        local now, mis, me, aim, opts, sc = ST.arg_now, ST.arg_mis, ST.arg_me, ST.arg_aim, ST.arg_opts, ST.arg_sc
        local cv = opts and opts.cv or nil
        if cv then ST.cv_last = cv end
        if not cv or not (opts and opts.enabled ~= false) or not (mis and mis.in_mission)
           or (type(me) == 'table' and me.life == 'dead') or not (opts and opts.scene_ok) then
            clear_gui(cv); return
        end
        if type(aim) ~= 'table' or not aim.camera or not aim.forward then
            clear_gui(cv); return
        end
        local camx, camy, camz = point3(aim.camera)
        local fx, fy, fz = point3(aim.forward)
        if not camx or not fx then clear_gui(cv); return end

        local dt = (now > ST.prev_t and ST.prev_t > 0) and (now - ST.prev_t) or 0.016
        ST.prev_t = now
        local want_fade = (aim.frozen or aim.aiming) and 0.35 or 1.0
        ST.fade_cur = ST.fade_cur + (want_fade - ST.fade_cur) * clamp(dt * 10, 0, 1)

        local w = opts.world or call(FN.a_mainw)
        if not live(w) then clear_gui(cv); return end
        local ep = mis.epoch or 0
        if w ~= ST.world or ep ~= ST.epoch then
            reset(); ST.world = w; ST.epoch = ep
        end

        refresh_camera(now, camx, camy, camz)
        if ST.full_job then
            if scan_full_step() then ST.next_scan = now + 1.0 end
        elseif now >= ST.next_scan then
            ST.next_scan = now + 0.90
            if ST.scan_mode == 'full' then
                if now >= ST.next_ubr_retry then
                    ST.next_ubr_retry = now + 15.0
                    if scan_ubr() then
                        ST.scan_mode = 'ubr'
                        ST.ubr_empty = 0
                    else
                        scan_full_step()
                    end
                else
                    scan_full_step()
                end
            else
                if scan_ubr() then
                    ST.ubr_empty = 0
                else
                    ST.ubr_empty = ST.ubr_empty + 1
                    if ST.ubr_empty >= 3 and now >= ST.next_full_probe then
                        ST.next_full_probe = now + 10.0
                        scan_full_step()
                        if (#ST.pod_st + #ST.loose_list + #ST.disc_list) > 0 then
                            ST.scan_mode = 'full'
                            ST.next_ubr_retry = now + 15.0
                        end
                    end
                end
            end
        end

        local eval_t = (opts and finite(opts.render_t)) and opts.render_t or now
        local hz = tonumber(opts.hz)
        local min_dt = (hz == 0) and 0 or ((hz == 60) and 0.015 or 0.030)
        if eval_t < ST.last_eval_at then ST.moving_until, ST.last_eval_at = -99, -99 end
        if min_dt > 0 and eval_t - ST.last_eval_at < min_dt then return end
        ST.last_eval_at = eval_t

        local ccx, ccy, ccz = camx, camy, camz
        local cfx, cfy, cfz = fx, fy, fz
        if ST.cam_ok then
            local cp = ST.cam_pos
            ccx, ccy, ccz = cp[1], cp[2], cp[3]
            if ST.cam_has_fwd then
                local cf = ST.cam_fwd
                cfx, cfy, cfz = cf[1], cf[2], cf[3]
            end
        end

        local items = ST.items
        for k = 1, #items do items[k] = nil end
        for i = 1, #ST.pod_st do
            local pd = ST.pod_st[i]
            if (pd.boxes or 0) > 0 then consider(pd, 'pod', pd.boxes, ccx, ccy, ccz, cfx, cfy, cfz) end
        end
        for i = 1, #ST.loose_list do consider(ST.loose_list[i], 'loose', 1, ccx, ccy, ccz, cfx, cfy, cfz) end
        for i = 1, #ST.disc_list do consider(ST.disc_list[i], ST.disc_list[i].kind, 1, ccx, ccy, ccz, cfx, cfy, cfz) end

        local n_items = #items
        if n_items == 0 then clear_gui(cv, eval_t); return end
        if n_items > 1 then table.sort(items, sort_items_cmp) end

        local ok_s, scr = pcall(cv.screen, cv)
        if not ok_s or type(scr) ~= 'table' or (scr.w or 0) <= 0 then return end
        local sw, sh, scale = scr.w, scr.h, (scr.scale and scr.scale > 0) and scr.scale or 1
        local bw, bh = get_back_buffer(eval_t, sw, sh, scale)

        local aim_scr = aim.screen
        local fov_deg = tonumber(opts.fov) or 100
        local max_show = math.min(n_items, clamp(math.floor(tonumber(opts.max_items) or 12), 4, 20))

        local vis = ST.vis_slice
        for k = 1, #vis do vis[k] = nil end
        local n_vis = 0
        for i = 1, n_items do
            if n_vis >= max_show then break end
            local it = items[i]
            local gx, gy = project_point(it.x, it.y, it.z, sw, sh, scale, bw, bh, ccx, ccy, ccz, cfx, cfy, cfz, aim_scr, fov_deg)
            if gx and gx >= -40 and gx <= sw + 40 and gy >= -40 and gy <= sh + 40 then
                local f_fade = 1.0
                if it.d > it.max_r * 0.85 then
                    f_fade = clamp(1 - (it.d - it.max_r * 0.85) / (it.max_r * 0.15), 0.15, 1)
                end
                local cdx, cdy = gx - sw * 0.5, gy - sh * 0.5
                local cfade = ((cdx * cdx + cdy * cdy) < 55 * 55) and 0.22 or 1.0
                local a = math.floor(225 * ST.fade_cur * f_fade * cfade + 0.5)
                if a >= 18 then
                    n_vis = n_vis + 1
                    it.gx, it.gy = gx, gy
                    it.alpha = a
                    vis[n_vis] = it
                end
            end
        end

        if n_vis == 0 then clear_gui(cv, eval_t); return end

        local changed = not ST.gui_dirty or ST.vis_cache_n ~= n_vis or ST.vis_cache_sc ~= sc
        local delta = 0
        for index = 1, n_vis do
            local it, prev = vis[index], ST.vis_cache[index]
            it.dist_i, it.alpha_q = math.floor(it.d + 0.5), math.floor(it.alpha * 0.125 + 0.5)
            if not prev or prev.kind ~= it.kind or prev.dist_i ~= it.dist_i or prev.alpha_q ~= it.alpha_q
               or prev.boxes ~= it.boxes then changed = true end
            if ST.vis_cache_n == n_vis then
                delta = math.max(delta, math.abs(it.gx - prev.gx), math.abs(it.gy - prev.gy))
            end
        end
        if delta >= 0.8 then ST.moving_until = eval_t + 0.18 end
        local moving = eval_t < ST.moving_until
        if not changed and delta < (moving and 0.12 / scale or 0.8) then return end
        ST.vis_cache_n, ST.vis_cache_sc = n_vis, sc
        for index = 1, n_vis do
            local it, prev = vis[index], ST.vis_cache[index]
            if not prev then prev = {}; ST.vis_cache[index] = prev end
            prev.kind, prev.gx, prev.gy = it.kind, it.gx, it.gy
            prev.dist_i, prev.alpha_q = it.dist_i, it.alpha_q
            prev.boxes = it.boxes
        end
        ST.col_n, ST.opt_n, ST.txt_n = 0, 0, 0

        cv:begin()
        for i = 1, n_vis do
            local it = vis[i]
            local a = it.alpha
            local tc = TINT[it.kind] or TINT.pod
            local k_dist = clamp(1 - it.d / 95, 0, 1)
            local icon_sz = math.floor((14 + 4 * k_dist) * sc + 0.5)
            local gx, gy = it.gx, it.gy
            if not moving then gx, gy = math.floor(gx * 2 + 0.5) * 0.5, math.floor(gy * 2 + 0.5) * 0.5 end

            -- Subtle dark halo circle so white/pastel silhouettes stay readable over snow/sky
            cv:circle(gx, gy, icon_sz * 0.62, alloc_col(10, 13, 17, math.floor(a * 0.42)), CIRCLE_SEG16)
            cv:image(ICON_SLUG[it.kind], gx - icon_sz * 0.5, gy - icon_sz * 0.5, icon_sz, icon_sz,
                     alloc_img_opt(tc[1], tc[2], tc[3], a))

            -- Distance tag cleanly below
            local dist_str = tostring(it.dist_i) .. 'm'
            local t_y = gy + icon_sz * 0.5 + 2 * sc
            local t_sz = 10 * sc
            cv:text(dist_str, gx + 1, t_y + 1, alloc_txt_opt(t_sz, 8, 10, 14, math.floor(a * 0.60)))
            cv:text(dist_str, gx, t_y, alloc_txt_opt(t_sz, tc[1], tc[2], tc[3], a))

            -- Compact 4-pip indicator inside resupply pod markers
            if it.kind == 'pod' then
                local pip_w = 2.5 * sc
                local gap = 1.5 * sc
                local total_w = 4 * pip_w + 3 * gap
                local px0 = gx - total_w * 0.5
                local py = t_y + 12 * sc
                local cnt = clamp(it.boxes or 0, 0, 4)
                for p = 1, 4 do
                    local col = (p <= cnt) and alloc_col(226, 234, 240, a) or alloc_col(120, 130, 140, math.floor(a * 0.30))
                    cv:rect(px0 + (p - 1) * (pip_w + gap), py, pip_w, pip_w, col)
                end
            end
        end
        cv:finish()
        ST.gui_dirty = true
    end

    local function step(now, mis, me, aim, opts, sc)
        ST.arg_now, ST.arg_mis, ST.arg_me, ST.arg_aim, ST.arg_opts, ST.arg_sc = now, mis, me, aim, opts, sc or 1
        ST.live_world = opts and opts.world or nil
        local ok, err = pcall(step_body)
        if not ok then
            clear_gui(opts and opts.cv)
            if not ST.err_logged then
                ST.err_logged = true
                print('[minimal_hud] supply_3d error: ' .. tostring(err))
            end
        end
    end

    local function clear(cv)
        clear_gui(cv)
    end

    -- Shared camera resolver reused by 3D world projection and first-person scope FOV detection
    local function sync_camera_ctx(now, ep, w, aim)
        if type(aim) ~= 'table' then return false end
        local camx, camy, camz = point3(aim.camera)
        if not camx then return false end
        ST.live_world = w
        if w and live(w) then
            if w ~= ST.world or (ep ~= nil and ep ~= ST.epoch) then
                reset()
                ST.world = w
                ST.epoch = ep or 0
            end
            if ST.cam_updated_at ~= now then
                update_camera(now, camx, camy, camz)
                ST.cam_updated_at = now
            end
        end
        return ST.cam_ok and ST.cam_obj ~= nil
    end

    -- Shared pixel-accurate 3D world -> 2D GUI coordinate projector (reuses cached active Camera)
    local function project_world(now, ep, w, scr, aim, x, y, z)
        if not (finite(x) and finite(y) and finite(z)) then return nil end
        if type(scr) ~= 'table' or (scr.w or 0) <= 0 or type(aim) ~= 'table' then return nil end
        local camx, camy, camz = point3(aim.camera)
        local fx, fy, fz = point3(aim.forward)
        if not camx or not fx then return nil end
        sync_camera_ctx(now, ep, w, aim)
        local sw, sh = scr.w, scr.h
        local scale = (scr.scale and scr.scale > 0) and scr.scale or 1
        local bw, bh = get_back_buffer(ST.render_t or now, sw, sh, scale)
        return project_point(x, y, z, sw, sh, scale, bw, bh, camx, camy, camz, fx, fy, fz, aim.screen, 100)
    end

    local function get_camera_fov(now, ep, w, aim)
        if not FN.c_fov then return nil end
        if not sync_camera_ctx(now, ep, w, aim) then return nil end
        local fov = call(FN.c_fov, ST.cam_obj)
        if finite(fov) and fov > 0.02 and fov < 3.1 then return fov end
        return nil
    end

    local function has_camera() return ST.cam_ok == true and ST.cam_obj ~= nil end

    return {
        has_camera = has_camera,
        begin_frame = begin_frame,
        step = step,
        clear = clear,
        reset = reset,
        project_world = project_world,
        get_camera_fov = get_camera_fov,
    }
end

return M
