local M = {
    colors = {{244,156,86}, {112,204,255}, {226,146,244}, {148,236,168}},
}
local danger, white, muted = {236,78,72}, {234,238,242}, {192,200,208}
local glass, shine, shadow, clear = {16,21,28}, {238,244,250}, {0,0,0}, {0,0,0,0}
local close_keys = {'escape', 'esc', 'left ctrl', 'g'}
local turn_limit = math.cos(math.rad(6))

local function valid(value)
    return type(value) == 'number' and value >= 0 and value < math.huge
end

local function callsign_initial(name)
    local initial = type(name) == 'string' and name:match('^%s*([A-Za-z])')
    return initial and initial:upper() or 'P'
end

local function consumable(value, dead)
    if not valid(value) then return '—', false end
    local count = math.floor(value + 0.5)
    return tostring(count), not dead and count == 0
end

local function normalize(row, player, english)
    row.dead = player.life == 'dead' or (not player.life and player.alive == false)
    row.down = player.life == 'downed'
    row.stim_str, row.stim_zero = consumable(player.stims, row.dead)
    row.gren_str, row.gren_zero = consumable(player.grenades, row.dead)
    row.status = row.dead and (english and 'KIA' or '阵亡') or ''
end

local function read(fn, key)
    if type(fn) ~= 'function' then return nil end
    local ok, value = pcall(fn, key)
    if ok then return value end
end

local function key_state(input, key)
    local down, pressed
    if input then
        down, pressed = read(input.key_down, key), read(input.key_pressed, key)
    else
        local engine = rawget(_G, 'stingray')
        local keyboard = engine and engine.Keyboard
        if not keyboard then return false, false end
        local id = read(keyboard.button_index, key) or read(keyboard.button_id, key)
        if id == nil then return false, false end
        down, pressed = read(keyboard.button, id), read(keyboard.pressed, id)
    end
    return down == true or down == 1, pressed == true or pressed == 1
end

local function heading(aim)
    local forward = aim and aim.forward
    if not forward or type(forward.x) ~= 'number' or type(forward.y) ~= 'number' then return end
    local length = math.sqrt(forward.x^2 + forward.y^2)
    if length > 0 then return forward.x / length, forward.y / length end
end

local function label(cv, rgba, value, pos_x, pos_y, size, width, color, alpha)
    cv:text(value, pos_x+1, pos_y+1, {size=size, align='center', max_width=width, color=rgba(shadow, 180)})
    cv:text(value, pos_x, pos_y, {size=size, align='center', max_width=width, color=rgba(color, alpha)})
end

function M.new()
    local out = {rows={{},{},{}}}
    local slots, initials = {}, {}
    local detail, poll, good, last, language, labels, owner, is_host
    local mode, was_down, opened, view_x, view_y

    local function reset_map()
        mode, was_down, opened, view_x, view_y = nil, false, nil, nil, nil
        out.map_open, out.exp_t = false, 0
    end

    local function reset()
        reset_map()
        detail, poll, good, last, language, labels = nil, -math.huge, -math.huge, nil, nil, ''
        out.players, out.count, out.visible, out.text_key, out.icon_key = nil, 0, false, '', ''
    end

    local function refresh(cfg, host_peer, hosting)
        owner, is_host = host_peer, hosting
        language, labels, out.count = cfg.lang, '', 0
        if not detail or not out.players then return end
        local host_slot
        for index = 1, #out.players do
            local player = out.players[index]
            if type(player) == 'table' and player.is_local == false then
                local slot = player.slot
                if valid(slot) and slot <= 3 and slot % 1 == 0 and not slots[slot] then
                    slots[slot] = player
                    if not hosting and host_peer ~= nil and player.peer == host_peer then host_slot = slot end
                end
            end
        end
        for slot = 0, 3 do
            if slots[slot] and slot ~= host_slot then
                local initial = callsign_initial(slots[slot].name)
                initials[initial] = (initials[initial] or 0) + 1
            end
        end
        for order = -1, 3 do
            local slot = order == -1 and host_slot or order
            local player = slots[slot]
            slots[slot] = nil
            if player and out.count < 3 then
                out.count = out.count + 1
                local row = out.rows[out.count]
                local initial = callsign_initial(player.name)
                local suffix = slot == host_slot and '1' or (hosting or initials[initial] > 1) and tostring(slot+1) or ''
                row.tag = initial .. suffix
                normalize(row, player, language == 2)
                labels = labels .. '|' .. row.tag .. (row.dead and row.status or
                    (row.down and '!' or ':') .. row.stim_str .. ':' .. row.gren_str)
            end
        end
        for initial in pairs(initials) do initials[initial] = nil end
    end

    local function update(hub, now, cfg, host_peer, hosting)
        if not cfg.squad_on and not cfg.cmp_on then
            if last then reset() end
            return
        end
        if detail ~= cfg.squad_on or (last and now < last) then reset() end
        detail, last, hosting = cfg.squad_on, now, hosting ~= false
        local changed = language ~= cfg.lang or owner ~= host_peer or is_host ~= hosting
        if now - poll >= 0.099999 and type(hub.players) == 'function' then
            poll = now
            local ok, players = pcall(hub.players, detail)
            if ok and type(players) == 'table' then
                good, out.players, changed = now, players, true
            end
        end
        if out.players and now - good >= 0.30 then out.players, changed = nil, true end
        if changed then refresh(cfg, host_peer, hosting) end
    end

    local function step_map(now, dt, me, aim, cfg, input)
        if cfg.squad_on == false then return end
        local selected = cfg.squad_map_key or 1
        if mode ~= selected then reset_map(); mode = selected end
        if mode == 3 then out.exp_t = 1; return end
        local down, pressed = key_state(input, mode == 2 and 'm' or 'tab')
        local dir_x, dir_y = heading(aim)
        if not was_down and (down or pressed) then
            out.map_open = not out.map_open
            opened, view_x, view_y = now, dir_x, dir_y
        elseif was_down and not down and now - opened >= 0.30 - 1e-9 then
            out.map_open = false
        end
        was_down = down
        if out.map_open then
            if not view_x then view_x, view_y = dir_x, dir_y end
            if (me and me.life == 'dead') or (aim and aim.aiming == true) or now - opened >= 60
                or (dir_x and view_x * dir_x + view_y * dir_y < turn_limit) then
                out.map_open = false
            else
                for index = 1, #close_keys do
                    local held, hit = key_state(input, close_keys[index])
                    if held or hit then out.map_open = false; break end
                end
            end
        end
        local step = math.max(0, dt or 0) / 0.14
        out.exp_t = out.map_open and math.min(1, out.exp_t + step) or math.max(0, out.exp_t - step)
    end

    local function layout(scr, cfg)
        local scale = scr.h / 1080
        if out.count == 0 or scr.w < 480*scale or scr.h < 360*scale then
            out.visible, out.text_key, out.icon_key = false, '', ''
            return
        end
        local eased = 1 - (1 - out.exp_t)^3
        out.visible, out.sc = true, scale
        out.left = (224 + (cfg.squad_dx or 0) + 102*eased) * scale
        out.top = scr.h - 216*scale + (cfg.squad_dy or 0)*scale
        for index = 1, out.count do out.rows[index].top = out.top - (index-1)*66*scale end
        local key = labels .. ':' .. math.floor(out.left+0.5) .. ':' .. math.floor(out.top+0.5)
            .. ':' .. math.floor(scale*100+0.5)
        out.text_key, out.icon_key = key, key
    end

    local function draw_shapes(cv, rgba)
        for index = 1, 3 do
            if out.visible and index <= out.count then
                local row, scale, left = out.rows[index], out.sc, out.left
                local top, dead = row.top, row.dead
                local alert = row.down or row.stim_zero or row.gren_zero
                cv:rect(left, top, 152*scale, 36*scale, rgba(glass, dead and 110 or 152))
                cv:rect(left, top, 152*scale, scale, rgba(shine, dead and 22 or 42))
                cv:rect(left, top, 2*scale, 36*scale, rgba(dead and muted or alert and danger or white, dead and 95 or alert and 235 or 215))
                cv:rect(left+41*scale, top+7*scale, scale, 22*scale, rgba(white, dead and 40 or 72))
                cv:rect(left+98*scale, top+9*scale, scale, 18*scale, not dead and rgba(white, 52) or clear)
                cv:rect(left+43*scale, top+scale, 54*scale, 34*scale, row.stim_zero and rgba(danger, 38) or clear)
                cv:rect(left+99*scale, top+scale, 52*scale, 34*scale, row.gren_zero and rgba(danger, 38) or clear)
            else
                for unused = 1, 7 do cv:rect(0, 0, 0, 0, clear) end
            end
        end
    end

    local function draw_icons(cv, rgba)
        if not out.visible then return end
        local left, scale = out.left, out.sc
        for index = 1, out.count do
            local row = out.rows[index]
            if not row.dead then
                cv:image('mods/minimal_hud/img/stim', left+50*scale, row.top+10.5*scale, 22*scale, 15*scale,
                    {color=rgba(row.stim_zero and danger or white, 240)})
                cv:image('mods/minimal_hud/img/nadev_g_frag', left+107*scale, row.top+9.5*scale, 14*scale, 17*scale,
                    {color=rgba(row.gren_zero and danger or white, 236)})
            end
        end
    end

    local function draw_text(cv, rgba)
        if not out.visible then return end
        local left, scale = out.left, out.sc
        for index = 1, out.count do
            local row = out.rows[index]
            local top = row.top
            label(cv, rgba, row.tag, left+21.5*scale, top+9*scale, 14*scale, 36*scale,
                row.down and danger or row.dead and muted or white, row.dead and 120 or 242)
            if row.dead then
                label(cv, rgba, row.status, left+96*scale, top+10*scale, 13*scale, 96*scale, danger, 225)
            else
                label(cv, rgba, row.stim_str, left+84*scale, top+8.5*scale, 16*scale, nil, row.stim_zero and danger or white, 245)
                label(cv, rgba, row.gren_str, left+132*scale, top+8.5*scale, 16*scale, nil, row.gren_zero and danger or white, 245)
            end
        end
    end

    reset()
    return {out=out, reset=reset, reset_map=reset_map, update=update, step_map=step_map, layout=layout,
        draw_shapes=draw_shapes, draw_icons=draw_icons, draw_text=draw_text}
end

return M
