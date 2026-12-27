local M = {}
local RIG_NODE = 'attach_headlight'
local BACK_BONES = { 'spine3', 'spine2', 'attach_backpack', 'backpack' }
local BODY_SLICE, PACK_EASE, AIM_EASE = 400, 0.15, 0.12
local RAD = math.pi / 180
local abs, sqrt, exp, sin, cos = math.abs, math.sqrt, math.exp, math.sin, math.cos
local function clamp(value, low, high) return math.max(low, math.min(value, high)) end
local function finite(value) return type(value) == 'number' and abs(value) < math.huge end
local function hypot(dx, dy) return sqrt(dx * dx + dy * dy) end
local function lerp(first, last, weight) return first + (last - first) * weight end
local function damp(value, target, dt, tau) return lerp(value, target, 1 - exp(-dt / tau)) end
local function field(api, key) return api[key] end
local function method(api, key)
    if not api then return nil end
    local ok, fn = pcall(field, api, key)
    if ok and type(fn) == 'function' then return fn end
end
local function call(fn, ...)
    if fn then
        local ok, first, second, third = pcall(fn, ...)
        if ok then return first, second, third end
    end
end
local function components(point) return point.x, point.y, point.z end

function M.new(E)
    local units = method(E.World, 'units')
    local alive, has_node = method(E.Unit, 'alive'), method(E.Unit, 'has_node')
    local node, position = method(E.Unit, 'node'), method(E.Unit, 'world_position')
    local pose, axis = method(E.Unit, 'world_pose'), method(E.Matrix4x4, 'y')
    local elements = method(E.Vector3, 'to_elements')
    local get_x, get_y, get_z = method(E.Vector3, 'x'), method(E.Vector3, 'y'), method(E.Vector3, 'z')
    local function xyz(point)
        local px, py, pz
        if type(point) == 'table' then
            px, py, pz = point.x or point[1], point.y or point[2], point.z or point[3]
        elseif type(point) == 'userdata' then
            px, py, pz = call(elements, point)
            if not finite(px) then px, py, pz = call(get_x, point), call(get_y, point), call(get_z, point) end
            if not finite(px) then px, py, pz = call(components, point) end
        end
        if finite(px) and finite(py) and finite(pz) then return px, py, pz end
    end

    local plane = {}
    local body_unit, body_world, bone_node, body_job, next_scan, cursor, nearest
    local dx, dy, dz, side, ads, yaw, pitch, sway_r, sway_u, dynamic, base_fov
    local projected, candidate, corners, ui = {}, {}, {}, {}
    local next_ui, width, height, scale, left, top, depth_scale
    local arc_ui, next_arc_ui = {}, 0
    local moving_until, arc_moving_until
    local cx2d, cy2d, u_arc, v_arc, arc_shift_x, arc_shift_y, proj_depth_scale
    local function reset()
        moving_until, arc_moving_until = -1e9, -1e9
        body_unit, body_world, bone_node, body_job, next_scan = nil, nil, nil, nil, 0
        dx, dy, dz, side, ads, yaw, pitch = 0, 0, 1.32, 0, 0, nil, nil
        sway_r, sway_u, dynamic, base_fov, next_ui = 0, 0, 0, nil, 0
        plane.active, plane.w3d, plane.ui_sig, ui[1] = false, 0, nil, nil
        plane.arc_active, plane.arc_w3d, plane.arc_ui_sig = false, 0, nil
        plane.u_arc, plane.v_arc, projected[1] = 0, 0, nil
        cx2d, cy2d, u_arc, v_arc = 0, 0, 0, 0
        arc_shift_x, arc_shift_y, proj_depth_scale = 0, 0, 1
        arc_ui.x, arc_ui.y, arc_ui.scale, next_arc_ui = nil, nil, nil, 0
    end
    reset()

    local function distance_sq(unit, rx, ry, rz)
        if call(alive, unit) ~= true then return math.huge end
        local px, py, pz = xyz(call(position, unit, 1))
        if not px then return math.huge end
        return (px-rx)^2 + (py-ry)^2 + (pz-rz)^2
    end

    local function scan(now, world, rx, ry, rz)
        if body_world ~= world then
            body_world, body_unit, bone_node, body_job, next_scan = world, nil, nil, nil, 0
        end
        if not world or not units then return end
        if body_unit and distance_sq(body_unit, rx, ry, rz) > 3.5^2 then
            body_unit, bone_node, nearest = nil, nil, 3.5^2
        end
        if not body_job then
            if body_unit or now < next_scan then return end
            body_job, cursor, nearest = call(units, world), 1, 3.5^2
            if type(body_job) ~= 'table' then body_job, next_scan = nil, now + 2; return end
        end
        local last = math.min(#body_job, cursor + BODY_SLICE - 1)
        for index = cursor, last do
            local unit = body_job[index]
            if call(alive, unit) == true and call(has_node, unit, RIG_NODE) then
                local dist = distance_sq(unit, rx, ry, rz)
                if dist <= nearest then
                    for slot = 1, #BACK_BONES do
                        local name = BACK_BONES[slot]
                        local bone = call(has_node, unit, name) and call(node, unit, name)
                        if bone then
                            body_unit, bone_node, nearest = unit, bone, dist
                            break
                        end
                    end
                end
            end
        end
        cursor = last + 1
        if cursor > #body_job then body_job, next_scan = nil, now + 2 end
    end

    local function sway(value, delta, limit, dt)
        local wrapped = (delta + math.pi) % (2 * math.pi) - math.pi
        value = clamp(value * exp(-dt / 0.10) + wrapped * limit * 3, -limit, limit)
        return abs(value) < 0.0001 and 0 or value
    end

    local function project(now, dt, ep, me, aim, opts, scr)
        if not opts.enabled or not me or me.life ~= 'alive' or not aim or opts.riding_veh or not scr then return false end
        local rx, ry, rz = xyz(me.position)
        local cx, cy, cz = xyz(aim.camera)
        local fx, fy, fz = xyz(aim.forward)
        if not rx or not cx or not fx then return false end
        local hl = hypot(fx, fy)
        if hl < 0.05 then return false end
        local hx, hy = fx / hl, fy / hl
        local length = hypot(hl, fz)
        fx, fy, fz, hl = fx / length, fy / length, fz / length, hl / length
        scan(now, opts.world, rx, ry, rz)
        local bx, by, bz, rel
        if body_unit then
            bx, by, bz = xyz(call(position, body_unit, bone_node))
            local matrix = call(pose, body_unit, 1)
            if matrix then
                local ax, ay = xyz(call(axis, matrix))
                if ax and hypot(ax, ay) > 0.001 then rel = math.atan2(ax*hy - ay*hx, ax*hx + ay*hy) end
            end
        end
        dx = damp(dx, bx and clamp(bx-rx, -0.25, 0.25) or 0, dt, 0.12)
        dy = damp(dy, by and clamp(by-ry, -0.25, 0.25) or 0, dt, 0.12)
        dz = damp(dz, bz and clamp(bz-rz, 0.25, 1.75) or 1.32, dt, 0.14)
        local sx, sy, sz = rx + dx, ry + dy, rz + dz
        local fov = call(opts.get_fov, now, ep, opts.world, aim)
        if finite(fov) then
            if aim.aiming ~= true then
                base_fov = base_fov and math.max(fov, base_fov - 0.005 * dt) or fov
            else
                base_fov = base_fov and math.max(base_fov, fov) or fov
            end
        end
        local head_d2 = (cx-sx)^2 + (cy-sy)^2 + (cz-sz-0.26)^2
        local scope_fov = fov and (not finite(fov) or fov < 0.45 or (fov < 0.55 and (not base_fov or fov < base_fov * 0.62)))
        if head_d2 < 0.45^2 or scope_fov then
            ads = damp(ads, 0, dt, AIM_EASE)
            return false
        end
        side = damp(side, opts.has_pack and 0.11 or 0, dt, PACK_EASE)
        ads = damp(ads, aim.aiming == true and 1 or 0, dt, AIM_EASE)
        local follow = clamp((opts.follow_pct or 60) / 100, 0, 1)
        local turn, elevation = math.atan2(fx, fy), math.atan2(fz, hl)
        sway_r = sway(sway_r, (yaw or turn) - turn, 0.065 * follow, dt)
        sway_u = sway(sway_u, (pitch or elevation) - elevation, 0.035 * follow, dt)
        yaw, pitch = turn, elevation
        rel = rel or 0
        local fade = 0.5 + 0.5 * cos(clamp(abs(rel)*3 - math.pi, 0, math.pi))
        dynamic = damp(dynamic, clamp(rel * 0.28 * follow * fade, -0.20, 0.20), dt, 0.18)
        local phi = clamp(math.rad(opts.tilt_deg or 18) + dynamic, -0.56, 0.56)
        plane.phi, plane.sway_r, plane.sway_u = phi, sway_r, sway_u
        local ux, uy = cos(phi)*hy + sin(phi)*hx, -cos(phi)*hx + sin(phi)*hy
        local vx, vy, vz = 0.55*hx*fz, 0.55*hy*fz, -0.45 - 0.55*hl
        local dot = vx*ux + vy*uy
        vx, vy = vx - dot*ux, vy - dot*uy
        local vertical = height * 0.00268 / sqrt(vx*vx + vy*vy + vz*vz)
        local horizontal = width * 0.00268
        local right = 0.56 + side + ads*0.08 + ((opts.hud_dx or 156)-156)*0.0028 + sway_r
        local up = 0.14 - ((opts.hud_dy or 104)-104)*0.0028 + sway_u
        local ox, oy, oz = sx + right*hy - 0.18*hx, sy - right*hx - 0.18*hy, sz + up
        local native = opts.project_world and call(opts.has_camera)
        local focal = scr.h * 0.5 / math.tan((fov or math.rad(60))*0.5)
        local mid_x, mid_y = 0, 0
        for index = 1, 10, 3 do
            local across = (index == 4 or index == 10) and horizontal or 0
            local down = index >= 7 and vertical or 0
            local px, py, pz = ox + across*ux + down*vx, oy + across*uy + down*vy, oz + down*vz
            local ex, ey, ez = px-cx, py-cy, pz-cz
            local depth = ex*fx + ey*fy + ez*fz
            if not finite(depth) or depth <= 0.25 then return false end
            local gx, gy
            if native then
                gx, gy = call(opts.project_world, now, ep, opts.world, scr, aim, px, py, pz)
            else
                gx = scr.w*0.5 + focal*(ex*hy - ey*hx)/depth
                gy = scr.h*0.5 + focal*((ex*hx + ey*hy)*fz - ez*hl)/depth
            end
            if not finite(gx) or not finite(gy) then return false end
            candidate[index], candidate[index+1], candidate[index+2] = gx, gy, depth
            mid_x, mid_y = mid_x + gx*0.25, mid_y + gy*0.25
        end
        local raw = candidate
        local wr = hypot(raw[4]-raw[1], raw[5]-raw[2]) / width
        local hr = hypot(raw[7]-raw[1], raw[8]-raw[2]) / height
        if wr < 0.3 or wr > 5.5 or hr < 0.3 or hr > 5.5 or raw[4] <= raw[1]+8 or raw[8] <= raw[2]+8 then return false end
        local zoom = clamp(hr, 0.78, 1.18) / hr
        local min_x, max_x = math.huge, -math.huge
        local min_y, max_y = math.huge, -math.huge
        for index = 1, 10, 3 do
            local px, py = lerp(mid_x, raw[index], zoom), lerp(mid_y, raw[index+1], zoom)
            min_x, max_x = math.min(min_x, px), math.max(max_x, px)
            min_y, max_y = math.min(min_y, py), math.max(max_y, py)
            raw[index], raw[index+1] = px, py
        end
        local margin = 16*scale
        local keep = (opts.hud_dx or 156) >= 60 and scr.w*0.5 + ((opts.arc_radius or 52)+26)*scale or margin
        local move_x = math.max(0, keep - math.min(raw[1], raw[7]), margin - min_x)
        local move_y = math.max(0, margin - min_y)
        move_x = math.min(move_x, scr.w - 64*scale - max_x)
        move_y = math.min(move_y, scr.h - margin - max_y)
        if min_x + move_x < margin-0.001 or min_y + move_y < margin-0.001 then return false end
        for index = 1, 10, 3 do
            projected[index], projected[index+1] = raw[index]+move_x, raw[index+1]+move_y
            projected[index+2] = raw[3] / raw[index+2]
        end
        return true
    end

    local function homography(points, depth, lu, lv)
        local across, down = lu / width, lv / height
        local first = (1-across)*(1-down) / points[3]
        local second = across*(1-down) / points[6]
        local third = (1-across)*down / points[9]
        local fourth = across*down / points[12]
        local denom = first + second + third + fourth
        if denom < 0.15 then denom = 0.15 end
        local inv = 1 / denom
        return (first*points[1]+second*points[4]+third*points[7]+fourth*points[10])*inv,
               (first*points[2]+second*points[5]+third*points[8]+fourth*points[11])*inv,
               scale * clamp(depth * inv, 0.72, 1.25)
    end

    function plane.pt(lu, lv)
        if not plane.active then return left + lu, top + lv, scale end
        return homography(corners, depth_scale, lu, lv)
    end

    local function raw_pt(lu, lv)
        return homography(projected, proj_depth_scale, lu, lv)
    end

    function plane.arc_pt(ox, oy)
        if not plane.arc_active then return cx2d + ox, cy2d + oy, scale end
        local px, py, local_sc = raw_pt(u_arc + ox, v_arc + oy)
        local weight = plane.arc_w3d
        return lerp(cx2d + ox, px + arc_shift_x, weight),
               lerp(cy2d + oy, py + arc_shift_y, weight), lerp(scale, local_sc, weight)
    end

    function plane.arc_quad(cv, r_in, r_out, a0_deg, a1_deg, color)
        local a0, a1 = a0_deg * RAD, a1_deg * RAD
        plane.arc_quad_cs(cv, r_in, r_out, cos(a0), sin(a0), cos(a1), sin(a1), color)
    end

    function plane.arc_quad_cs(cv, r_in, r_out, c0, s0, c1, s1, color)
        local x0i, y0i, x0o, y0o, x1i, y1i, x1o, y1o
        if plane.arc_active then
            x0i, y0i = plane.arc_pt(c0 * r_in, s0 * r_in)
            x0o, y0o = plane.arc_pt(c0 * r_out, s0 * r_out)
            x1i, y1i = plane.arc_pt(c1 * r_in, s1 * r_in)
            x1o, y1o = plane.arc_pt(c1 * r_out, s1 * r_out)
        else
            x0i, y0i = cx2d + c0 * r_in, cy2d + s0 * r_in
            x0o, y0o = cx2d + c0 * r_out, cy2d + s0 * r_out
            x1i, y1i = cx2d + c1 * r_in, cy2d + s1 * r_in
            x1o, y1o = cx2d + c1 * r_out, cy2d + s1 * r_out
        end
        cv:triangle(x0i, y0i, x0o, y0o, x1o, y1o, color)
        cv:triangle(x0i, y0i, x1o, y1o, x1i, y1i, color)
    end

    local function fit_arc(scr, radius)
        proj_depth_scale = hypot(projected[7]-projected[1], projected[8]-projected[2]) / height
        local span = (radius + 12 * scale) * 0.65
        local upper = v_arc + (radius - 4 * scale) * 0.77
        local x1, y1 = raw_pt(u_arc - span, upper)
        local x2, y2 = raw_pt(u_arc + span, upper)
        local x3, y3 = raw_pt(u_arc, upper)
        local x4, y4 = raw_pt(u_arc, v_arc + radius + 24 * scale)
        local margin = 16 * scale
        arc_shift_x = clamp(0, margin - math.min(x1,x2,x3,x4), scr.w - margin - math.max(x1,x2,x3,x4))
        arc_shift_y = clamp(0, margin - math.min(y1,y2,y3,y4), scr.h - margin - math.max(y1,y2,y3,y4))
    end

    local function ui_interval(level, mode)
        if mode == 3 then return 1/30 end
        if mode == 2 then return level == 0 and 1/60 or level == 1 and 1/45 or 1/30 end
        return level == 0 and 0 or level == 1 and 1/60 or 1/30
    end

    local function quantize(value)
        return math.floor(value * 8 + 0.5)
    end

    local function arc_signature(now, level, mode, radius)
        if not plane.arc_active then
            if arc_ui.x or arc_ui.cx ~= cx2d or arc_ui.cy ~= cy2d or arc_ui.scale ~= scale then
                plane.arc_ui_sig = string.format('%d:%d:%.2f', cx2d, cy2d, scale)
                arc_ui.x, arc_ui.cx, arc_ui.cy, arc_ui.scale = nil, cx2d, cy2d, scale
            end
            return
        end
        local interval = ui_interval(level, mode)
        if interval > 0 and arc_ui.x and now >= next_arc_ui - 1.0 and now + 1e-9 < next_arc_ui then return end
        local ax, ay, asc = plane.arc_pt(0, radius + 12 * scale)
        if arc_ui.x then
            local delta = math.max(abs(ax-arc_ui.x), abs(ay-arc_ui.y))
            if delta >= 0.75 or arc_ui.scale ~= scale or abs(asc-arc_ui.projected_scale) >= 0.01 then
                arc_moving_until = now + 0.18
            elseif now >= arc_moving_until or delta < 0.15 / math.max(1, scale) then
                return
            end
        end
        if interval > 0 then next_arc_ui = now + interval end
        arc_ui.x, arc_ui.y, arc_ui.scale, arc_ui.projected_scale = ax, ay, scale, asc
        plane.arc_ui_sig = string.format('A3D:%d:%d:%.2f', quantize(ax), quantize(ay), asc)
    end

    local function blend_weight(value, wanted, dt, enter, leave)
        if not projected[1] then return 0 end
        local weight = damp(value, wanted and 1 or 0, dt, wanted and enter or leave)
        return weight < 0.004 and 0 or weight > 0.996 and 1 or weight
    end

    local function step_arc(now, dt, valid, aim, opts, scr)
        if scr then
            cx2d = scr.w * 0.5
            cy2d = scr.h * 0.5 + (8 + (opts.arc_dy or 0)) * scale
        end
        local radius = (opts.arc_radius or 52) * scale
        u_arc, v_arc = -(radius * 0.63 + 12 * scale), 38 * scale - radius
        if valid then fit_arc(scr, radius) end
        local aiming = type(aim) == 'table' and (aim.aiming == true or aim.frozen == true)
        local want_arc = valid and opts.arc_3d ~= false and not aiming
        local weight = blend_weight(plane.arc_w3d, want_arc, dt, 0.13, 0.075)
        plane.arc_w3d, plane.arc_active, plane.u_arc, plane.v_arc = weight, weight > 0, u_arc, v_arc
        arc_signature(now, opts.load_level or 0, opts.ui_hz_mode, radius)
    end

    function plane.quad(cv, lu, lv, wide, tall, col, shx, shy)
        if wide <= 0 or tall <= 0 or col[4] == 0 then
            cv:triangle(0,0,0,0,0,0,col)
            cv:triangle(0,0,0,0,0,0,col)
            return
        end
        local x00, y00 = plane.pt(lu, lv)
        local x10, y10 = plane.pt(lu+wide, lv)
        local x01, y01 = plane.pt(lu, lv+tall)
        local x11, y11 = plane.pt(lu+wide, lv+tall)
        shx, shy = shx or 0, shy or 0
        cv:triangle(x00+shx,y00+shy,x10+shx,y10+shy,x11+shx,y11+shy,col)
        cv:triangle(x00+shx,y00+shy,x11+shx,y11+shy,x01+shx,y01+shy,col)
    end

    local function signature(now, level, mode)
        local interval = ui_interval(level, mode)
        if interval > 0 and ui[1] and now >= next_ui - 1.0 and now + 1e-9 < next_ui then return end
        if ui[1] then
            local delta = 0
            for index = 1, 10, 3 do
                delta = math.max(delta, abs(corners[index]-ui[index]), abs(corners[index+1]-ui[index+1]))
                if delta >= 0.75 then break end
            end
            if delta >= 0.75 or ui.scale ~= scale then
                moving_until = now + 0.18
            elseif now >= moving_until or delta < 0.15 / math.max(1, scale) then
                return
            end
        end
        if interval > 0 then next_ui = now + interval end
        ui.scale = scale
        for index = 1, 12 do ui[index] = corners[index] end
        plane.ui_sig = string.format('3D:%d:%d:%d:%d:%d:%d:%d:%d:%.2f',
            quantize(ui[1]), quantize(ui[2]), quantize(ui[4]), quantize(ui[5]),
            quantize(ui[7]), quantize(ui[8]), quantize(ui[10]), quantize(ui[11]), scale)
    end

    local function step(now, dt, mission, me, aim, opts)
        local flat_changed = left ~= opts.hx or top ~= opts.hy or scale ~= opts.sc
        left, top, scale, width, height = opts.hx, opts.hy, opts.sc, opts.w2d, opts.h2d
        dt = math.max(0, dt or 0)
        local scr = opts.scr or mission.screen
        local valid = project(now, dt, mission.epoch, me, aim, opts, scr)
        local eval_t = finite(opts.render_t) and opts.render_t or now
        step_arc(eval_t, dt, valid, aim, opts, scr)
        local blend = blend_weight(plane.w3d, valid, dt, 0.14, 0.08)
        plane.w3d, plane.active, plane.side, plane.dz, plane.ads_t = blend, blend > 0, side, dz, ads
        if not valid then yaw, pitch = nil, nil end
        if blend == 0 then
            if flat_changed or ui[1] or not plane.ui_sig then plane.ui_sig = string.format('%d:%d:%.2f', left, top, scale) end
            ui[1] = nil
        else
            for index = 1, 10, 3 do
                local px = left + ((index == 4 or index == 10) and width or 0)
                local py = top + (index >= 7 and height or 0)
                corners[index] = lerp(px, projected[index], blend)
                corners[index+1] = lerp(py, projected[index+1], blend)
                corners[index+2] = lerp(1, projected[index+2], blend)
            end
            depth_scale = hypot(corners[7]-corners[1], corners[8]-corners[2]) / height
            signature(eval_t, opts.load_level or 0, opts.ui_hz_mode)
        end
        return plane
    end
    return { step = step, reset = reset, plane = plane }
end

return M
