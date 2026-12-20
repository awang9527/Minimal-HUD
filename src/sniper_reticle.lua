-- Minimal Tactical HUD v2.5 - Native-Style In-Game Third-Person / Hipfire Sniper Reticle
local M = {}

local function finite(v)
    return type(v) == 'number' and v == v and math.abs(v) < 1e9
end

local function clamp(v, lo, hi)
    if not finite(v) then return lo end
    if v < lo then return lo elseif v > hi then return hi end
    return v
end

-- Dedicated sniper rifles that omit a native third-person / hipfire crosshair in Helldivers 2
local SNIPER_TIDS = {
    ['b697955d'] = 'APW-1 Anti-Materiel Rifle',
    ['a4eff4fa'] = 'AMW-20 Apex',
    ['30294946'] = 'R-40 Sightliner',
    ['6cc38f79'] = 'PLAS-39 Accelerator Rifle',
}

-- Optional extension: marksman & precision rifles lacking hipfire crosshairs under Dynamic visibility
local MARKSMAN_TIDS = {
    ['3b718900'] = 'R-72 Censor',
    ['a6445802'] = 'R/40-K Hot-Shot Marksman Rifle',
    ['9f16a5a2'] = 'R-4 Hyena',
    ['6c26a65d'] = 'R-63CS Diligence Counter Sniper',
    ['be9b793e'] = 'R-63 Diligence',
    ['c0e5aa7f'] = 'R-2 Amendment',
    ['fc1ece86'] = 'R-2124 Constitution',
    ['f18d75e5'] = 'R-6 Deadeye',
    ['15ae0889'] = 'R-36 Eruptor',
}

-- HD2 native user_settings.config reticle_color indices + Minimal HUD custom presets
local COLOR_PALETTE = {
    [2] = { 255, 255, 233 }, -- HD2 Vanilla Cream White
    [3] = { 244, 247, 251 }, -- Minimal HUD Ice White
    [4] = {  96, 238, 128 }, -- Tactical Green
    [5] = {  90, 224, 214 }, -- Ice Turquoise
    [6] = { 248, 214,  72 }, -- Amber Yellow
    [7] = { 255,  72,  78 }, -- Alert Red
}

local GAME_COLOR_MAP = {
    [0] = { 255, 255, 233 }, -- White / Cream
    [1] = { 248, 214,  72 }, -- Yellow
    [2] = {  96, 238, 128 }, -- Green
    [3] = { 255,  72,  78 }, -- Red
}

local HEAD_HORIZ_R = 0.42
local HEAD_DZ_MIN  = 0.22
local HEAD_DZ_MAX  = 1.95
local SCOPE_MAG_FOV = 0.90

local function parse_game_reticle_settings(peer)
    local app = os.getenv('APPDATA')
    if type(app) ~= 'string' or app == '' then return nil end
    local candidates = {}
    if type(peer) == 'string' and peer ~= '' then
        candidates[1] = app .. '/Arrowhead/Helldivers2/saves/' .. peer .. '_user_settings.config'
    end
    candidates[#candidates + 1] = app .. '/Arrowhead/Helldivers2/user_settings.config'
    for i = 1, #candidates do
        local f = io.open(candidates[i], 'r')
        if f then
            local ok, txt = pcall(f.read, f, '*a')
            pcall(f.close, f)
            if ok and type(txt) == 'string' then
                local col_idx = tonumber(txt:match('reticle_color%s*=%s*(%d+)'))
                local out_str = txt:match('reticle_outline%s*=%s*(%a+)')
                local out_bool = (out_str == 'true') and true or ((out_str == 'false') and false or nil)
                return col_idx, out_bool
            end
        end
    end
    return nil
end

function M.new()
    local ST = {
        epoch = nil,
        ent_tid = {},
        last_key = nil,
        dirty = false,
        cv_sh = nil,
        cv_ui = nil,
        -- First-person & scope detection state
        fp_on = false, fp_in = 0, fp_out = 0,
        mag_on = false, mag_in = 0, mag_out = 0,
        base_fov = nil, base_fov_t = 0,
        -- Cached HD2 user_settings.config values
        gs_next = 0,
        gs_col = nil,
        gs_outline = nil,
    }

    local function clear(cv_sh, cv_ui)
        local sh = cv_sh or ST.cv_sh
        local ui = cv_ui or ST.cv_ui
        if ST.dirty then
            if sh then pcall(sh.clear, sh) end
            if ui then pcall(ui.clear, ui) end
            ST.dirty = false
        end
        ST.last_key = nil
    end

    local function reset()
        clear()
        ST.epoch = nil
        ST.ent_tid = {}
        ST.fp_on, ST.fp_in, ST.fp_out = false, 0, 0
        ST.mag_on, ST.mag_in, ST.mag_out = false, 0, 0
        ST.base_fov, ST.base_fov_t = nil, 0
    end

    local function refresh_user_settings(now, peer)
        if now < (ST.gs_next or 0) then return end
        ST.gs_next = now + 10.0
        local ok, col_idx, out_bool = pcall(parse_game_reticle_settings, peer)
        if ok then
            if col_idx ~= nil then ST.gs_col = col_idx end
            if out_bool ~= nil then ST.gs_outline = out_bool end
        end
    end

    local function resolve_weapon_tid(me, ws)
        local w = type(me) == 'table' and me.weapon or nil
        local ent = type(w) == 'table' and w.entity or nil
        local tid = type(ws) == 'table' and ws.tid or nil
        if ent ~= nil and type(tid) == 'string' and tid ~= '' then
            ST.ent_tid[ent] = tid
        elseif tid == nil and ent ~= nil then
            tid = ST.ent_tid[ent]
        end
        return tid
    end

    local function is_target_weapon(tid, opts)
        if type(tid) ~= 'string' or tid == '' then return false end
        if SNIPER_TIDS[tid] ~= nil then return true end
        if opts and opts.include_marksman == true and MARKSMAN_TIDS[tid] ~= nil then return true end
        return false
    end

    local function update_scope_gate(now, me, aim, cam_fov)
        -- 1. Magnified scope gate (camera vertical FOV drops well below normal 3rd-person view)
        local dt = (ST.base_fov_t > 0 and now > ST.base_fov_t) and math.min(1.0, now - ST.base_fov_t) or 0
        ST.base_fov_t = now
        if finite(cam_fov) then
            ST.base_fov = math.max(cam_fov, (ST.base_fov or cam_fov) - 0.005 * dt)
            local is_mag = (cam_fov < SCOPE_MAG_FOV) and (cam_fov < (ST.base_fov or cam_fov) * 0.65)
            if is_mag then
                ST.mag_in = ST.mag_in + 1
                ST.mag_out = 0
            else
                ST.mag_out = ST.mag_out + 1
                ST.mag_in = 0
            end
            if not ST.mag_on and ST.mag_in >= 1 then
                ST.mag_on = true
            elseif ST.mag_on and ST.mag_out >= 3 then
                ST.mag_on = false
            end
        else
            ST.mag_in, ST.mag_out = 0, 0
            ST.mag_on = false
        end

        -- 2. First-person head-proximity gate (hides on 1x red-dot / iron-sights ADS as well)
        local cam = type(aim) == 'table' and type(aim.camera) == 'table' and aim.camera or nil
        local pos = type(me) == 'table' and type(me.position) == 'table' and me.position or nil
        local is_fp = false
        if cam and pos and finite(cam.x) and finite(cam.y) and finite(cam.z)
           and finite(pos.x) and finite(pos.y) and finite(pos.z) then
            local dx, dy, dz = cam.x - pos.x, cam.y - pos.y, cam.z - pos.z
            local df = math.sqrt(dx * dx + dy * dy)
            is_fp = (df < HEAD_HORIZ_R) and (dz > HEAD_DZ_MIN) and (dz < HEAD_DZ_MAX)
        end
        if is_fp then
            ST.fp_in = ST.fp_in + 1
            ST.fp_out = 0
        else
            ST.fp_out = ST.fp_out + 1
            ST.fp_in = 0
        end
        if not ST.fp_on and ST.fp_in >= 2 then
            ST.fp_on = true
        elseif ST.fp_on and ST.fp_out >= 4 then
            ST.fp_on = false
        end

        return ST.mag_on or ST.fp_on
    end

    local function resolve_colors(opts)
        local cmode = math.floor(tonumber(opts.color_mode) or 1)
        local rgb
        if cmode == 1 then
            rgb = GAME_COLOR_MAP[ST.gs_col or 0] or COLOR_PALETTE[2]
        else
            rgb = COLOR_PALETTE[cmode] or COLOR_PALETTE[2]
        end
        local omode = math.floor(tonumber(opts.outline_mode) or 1)
        local outline
        if omode == 1 then
            outline = (ST.gs_outline == true)
        elseif omode == 2 then
            outline = true
        else
            outline = false
        end
        return rgb[1], rgb[2], rgb[3], outline
    end

    local function snap(v)
        return math.floor(v * 2 + 0.5) * 0.5
    end

    local function draw_bar_pair(cv_sh, cv_ui, x1, y1, w, h, fg, bg, outline)
        if outline and cv_sh then
            cv_sh:rect(x1 - 1, y1 - 1, w + 2, h + 2, bg)
        end
        cv_ui:rect(x1, y1, w, h, fg)
    end

    local function draw_dot(cv_sh, cv_ui, x, y, sz, fg_opt, bg_opt, outline)
        if outline and cv_sh then
            local bsz = sz * 1.35
            cv_sh:image('mods/minimal_hud/img/ui_ret_dot_bg', x - bsz * 0.5, y - bsz * 0.5, bsz, bsz, bg_opt)
        end
        cv_ui:image('mods/minimal_hud/img/ui_ret_dot', x - sz * 0.5, y - sz * 0.5, sz, sz, fg_opt)
    end

    local function draw_ring(cv_sh, cv_ui, x, y, sz, fg_opt, bg_opt, outline)
        if outline and cv_sh then
            cv_sh:image('mods/minimal_hud/img/ui_ret_ring_bg', x - sz * 0.5, y - sz * 0.5, sz, sz, bg_opt)
        end
        cv_ui:image('mods/minimal_hud/img/ui_ret_ring', x - sz * 0.5, y - sz * 0.5, sz, sz, fg_opt)
    end

    local function draw_cross_arms(cv_sh, cv_ui, x, y, gap, len, th, fg, bg, outline)
        local hth = th * 0.5
        draw_bar_pair(cv_sh, cv_ui, x - gap - len, y - hth, len, th, fg, bg, outline)
        draw_bar_pair(cv_sh, cv_ui, x + gap,       y - hth, len, th, fg, bg, outline)
        draw_bar_pair(cv_sh, cv_ui, x - hth, y - gap - len, th, len, fg, bg, outline)
        draw_bar_pair(cv_sh, cv_ui, x - hth, y + gap,       th, len, fg, bg, outline)
    end

    local function step(now, m, me, aim, ws, held_sg, opts)
        if type(opts) ~= 'table' then return end
        local cv_sh, cv_ui = opts.cv_sh, opts.cv_ui
        ST.cv_sh, ST.cv_ui = cv_sh, cv_ui
        if not (cv_sh and cv_ui) or opts.enabled ~= true then
            clear(cv_sh, cv_ui); return
        end
        if not (m and m.in_mission and type(me) == 'table' and me.life ~= 'dead') then
            clear(cv_sh, cv_ui); return
        end
        if ST.epoch ~= m.epoch then
            reset()
            ST.epoch = m.epoch
        end
        ST.cv_sh, ST.cv_ui = cv_sh, cv_ui

        if opts.riding_veh == true or (type(held_sg) == 'table' and held_sg.active == true)
           or (type(ws) == 'table' and (ws.holding_item == true or ws.visible == false)) then
            clear(cv_sh, cv_ui); return
        end

        local tid = resolve_weapon_tid(me, ws)
        if not is_target_weapon(tid, opts) then
            clear(cv_sh, cv_ui); return
        end

        refresh_user_settings(now, me.peer)

        local cam_fov = type(opts.get_fov) == 'function' and opts.get_fov(now, m.epoch, opts.world, aim) or nil
        local in_fp_or_scope = update_scope_gate(now, me, aim, cam_fov)
        if opts.hide_in_scope ~= false and in_fp_or_scope then
            clear(cv_sh, cv_ui); return
        end

        local aiming = (type(aim) == 'table' and (aim.aiming == true or aim.frozen == true)) or false
        local show_mode = math.floor(tonumber(opts.show_mode) or 1)
        if (show_mode == 2 and not aiming) or (show_mode == 3 and aiming) then
            clear(cv_sh, cv_ui); return
        end

        local scr = opts.scr
        if type(scr) ~= 'table' or (scr.w or 0) <= 0 or (scr.h or 0) <= 0 then
            clear(cv_sh, cv_ui); return
        end

        local sw, sh = scr.w, scr.h
        local gscale = (scr.scale and scr.scale > 0) and scr.scale or 1
        local cx0, cy0 = snap(sw * 0.5), snap(sh * 0.5)

        -- Resolve live muzzle-sway coordinate from HD2Data aim.screen when shoulder-aiming
        local sway_x, sway_y = cx0, cy0
        local has_sway = false
        local ascr = type(aim) == 'table' and aim.screen or nil
        if aiming and type(ascr) == 'table' and finite(ascr.x) and finite(ascr.y)
           and (ascr.depth == nil or ascr.depth > 0) then
            local ax, ay = snap(ascr.x / gscale), snap(ascr.y / gscale)
            if math.abs(ax - cx0) <= sw * 0.28 and math.abs(ay - cy0) <= sh * 0.28 then
                sway_x, sway_y = ax, ay
                has_sway = true
            end
        end

        local pos_mode = math.floor(tonumber(opts.pos_mode) or 1)
        local main_x, main_y = cx0, cy0
        local ring_x, ring_y = cx0, cy0
        if pos_mode == 1 and has_sway then
            ring_x, ring_y = sway_x, sway_y
        elseif pos_mode == 3 and has_sway then
            main_x, main_y = sway_x, sway_y
            ring_x, ring_y = sway_x, sway_y
        end

        local rsc = (tonumber(opts.sc) or 1.0) * clamp((tonumber(opts.size_pct) or 100) * 0.01, 0.65, 1.80)
        local base_a = clamp(math.floor((tonumber(opts.alpha_pct) or 92) * 2.55 + 0.5), 40, 255)
        local reloading = (type(ws) == 'table' and ws.arc_mode == 'reload')
        local a = reloading and math.max(55, math.floor(base_a * 0.52 + 0.5))
               or ((not aiming) and math.max(60, math.floor(base_a * 0.88 + 0.5)) or base_a)

        local style = math.floor(tonumber(opts.style) or 1)
        local r, g, b, outline = resolve_colors(opts)
        local key = string.format('%.1f:%.1f|%.1f:%.1f|%.2f|%d|%d|%d|%d|%d|%d',
            main_x, main_y, ring_x, ring_y, rsc, style,
            aiming and 1 or 0, outline and 1 or 0, r * 65536 + g * 256 + b, a, pos_mode)
        if ST.last_key == key and ST.dirty then return end
        ST.dirty = true

        local fg = { r, g, b, a }
        local bg = { 6, 8, 12, math.floor(a * 0.68 + 0.5) }
        local fg_opt = { color = fg }
        local bg_opt = { color = bg }
        local fg_ring_opt = { color = { r, g, b, aiming and a or math.floor(a * 0.72 + 0.5) } }

        local dot_sz = math.max(4.5, 5.8 * rsc)
        local ring_sz = (aiming and 17.5 or 21.0) * rsc
        local cross_th = math.max(1.2, 1.55 * rsc)

        cv_sh:begin()
        cv_ui:begin()
        if style == 1 then
            draw_dot(cv_sh, cv_ui, main_x, main_y, dot_sz, fg_opt, bg_opt, outline)
            draw_ring(cv_sh, cv_ui, ring_x, ring_y, ring_sz, fg_ring_opt, bg_opt, outline)
            local gap = (aiming and 7.8 or 9.6) * rsc
            local len = (aiming and 5.4 or 4.8) * rsc
            draw_cross_arms(cv_sh, cv_ui, main_x, main_y, gap, len, cross_th, fg, bg, outline)
        elseif style == 2 then
            draw_dot(cv_sh, cv_ui, main_x, main_y, dot_sz * 0.92, fg_opt, bg_opt, outline)
            local gap = (aiming and 3.8 or 6.2) * rsc
            local len = (aiming and 6.8 or 6.0) * rsc
            draw_cross_arms(cv_sh, cv_ui, main_x, main_y, gap, len, cross_th, fg, bg, outline)
            if pos_mode == 1 and has_sway and (math.abs(ring_x - main_x) > 1.5 or math.abs(ring_y - main_y) > 1.5) then
                draw_ring(cv_sh, cv_ui, ring_x, ring_y, 13.5 * rsc, fg_ring_opt, bg_opt, outline)
            end
        elseif style == 3 then
            draw_dot(cv_sh, cv_ui, main_x, main_y, dot_sz, fg_opt, bg_opt, outline)
            draw_ring(cv_sh, cv_ui, ring_x, ring_y, ring_sz * 0.92, fg_ring_opt, bg_opt, outline)
        else
            draw_dot(cv_sh, cv_ui, main_x, main_y, dot_sz * 1.15, fg_opt, bg_opt, outline)
        end
        cv_sh:finish()
        cv_ui:finish()
        ST.last_key = key
    end

    return {
        step = step,
        clear = clear,
        reset = reset,
    }
end

return M
