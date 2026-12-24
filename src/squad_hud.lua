local M = {
    colors = {{244,156,86}, {112,204,255}, {226,146,244}, {148,236,168}},
}
local danger, amber, track, clear = {236,78,72}, {255,188,75}, {120,137,153}, {0,0,0,0}

local function valid(value)
    return type(value) == 'number' and value >= 0 and value < math.huge
end

local function low_ammo(gun)
    if type(gun) ~= 'table' then return false end
    local heat = gun.heat
    if gun.ammo_type == 'heat' or heat ~= nil then
        return type(heat) == 'table' and heat.sinks == 0 and valid(heat.sinks_max) and heat.sinks_max > 0
    end
    if gun.ammo_type ~= 'rounds' and gun.ammo_type ~= 'magazine' then return false end
    if not valid(gun.rounds) or not valid(gun.capacity) or gun.capacity == 0 then return false end
    local fill = gun.rounds / gun.capacity
    if gun.mags_max == 0 then return fill <= 0.20 end
    if not valid(gun.mags) then return false end
    if gun.mags == 0 then return fill <= 0.25 end
    return valid(gun.mags_max) and gun.mags_max > 0 and gun.mags / gun.mags_max <= 0.20
end

local function normalize(row, player, slot, english)
    local down = player.life == 'downed'
    local dead = player.life == 'dead' or (not player.life and player.alive == false)
    local hp = player.health_frac
    if not valid(hp) and valid(player.health) and valid(player.health_max) and player.health_max > 0 then
        hp = player.health / player.health_max
    end
    row.hp = not dead and valid(hp) and math.min(hp, 1) or 0
    row.dead, row.color, row.tag = dead, M.colors[slot+1], 'P' .. (slot+1)
    row.fill = (down or row.hp <= 0.30) and danger or row.color
    row.status = down and (english and 'DOWN' or '倒地') or dead and (english and 'KIA' or '阵亡')
        or not valid(hp) and '—' or ''
    local load = player.loadout
    row.ammo = not dead and type(load) == 'table' and (low_ammo(load.primary) or low_ammo(load.support))
    row.stim = not dead and player.stims == 0
end

function M.new()
    local out = {rows={{},{},{}}}
    local slots = {}
    local detail, poll, good, last, language, labels

    local function reset()
        detail, poll, good, last, language, labels = nil, -math.huge, -math.huge, nil, nil, ''
        out.players, out.count, out.visible, out.text_key = nil, 0, false, ''
    end

    local function refresh(cfg)
        language, labels, out.count = cfg.lang, '', 0
        if not detail or not out.players then return end
        for index = 1, #out.players do
            local player = out.players[index]
            if type(player) == 'table' and player.is_local == false then
                local slot = player.slot
                if valid(slot) and slot <= 3 and slot % 1 == 0 and not slots[slot] then slots[slot] = player end
            end
        end
        for slot = 0, 3 do
            local player = slots[slot]
            slots[slot] = nil
            if player and out.count < 3 then
                out.count = out.count + 1
                local row = out.rows[out.count]
                normalize(row, player, slot, language == 2)
                labels = labels .. row.tag .. row.status
            end
        end
    end

    local function update(hub, now, cfg)
        if not cfg.squad_on and not cfg.cmp_on then
            if last then reset() end
            return
        end
        if detail ~= cfg.squad_on or (last and now < last) then reset() end
        detail, last = cfg.squad_on, now
        local changed = language ~= cfg.lang
        if now - poll >= 0.099999 and type(hub.players) == 'function' then
            poll = now
            local ok, players = pcall(hub.players, detail)
            if ok and type(players) == 'table' then
                good, out.players, changed = now, players, true
            end
        end
        if out.players and now - good >= 0.30 then out.players, changed = nil, true end
        if changed then refresh(cfg) end
    end

    local function overlaps(left, top, sc, px, py, half)
        return left < px + half and left + 166*sc > px - half and top < py + half and top + 42*sc > py - half
    end

    local function unsafe(left, top, sc, scr, aim, cfg)
        local cx, cy = scr.w * 0.5, scr.h * 0.5
        local point = type(aim) == 'table' and (aim.aiming or aim.frozen) and aim.screen
        local scale = valid(scr.scale) and scr.scale > 0 and scr.scale or 1
        local radius = (cfg.arc_radius + 36) * sc
        return left < 0 or top < 0 or left + 166*sc > scr.w or top + 42*sc > scr.h
            or overlaps(left, top, sc, cx, cy, 48 * sc)
            or overlaps(left, top, sc, cx, cy + (8 + cfg.arc_dy) * sc, radius)
            or (type(point) == 'table' and valid(point.x) and valid(point.y)
                and overlaps(left, top, sc, point.x / scale, point.y / scale, 48 * sc))
    end

    local function layout(scr, hx, hy, sc, aim, cfg)
        out.visible, out.text_key = false, ''
        if out.count == 0 then return end
        local left, top = hx, hy + 126 * sc
        if unsafe(left, top, sc, scr, aim, cfg) then
            left, top = 24 * sc, scr.h - 70 * sc
            if unsafe(left, top, sc, scr, aim, cfg) or (left < hx + 242 * sc and left + 166*sc > hx - 20 * sc
                and top < hy + 126 * sc and top + 42*sc > hy - 4 * sc) then return end
        end
        out.visible, out.left, out.top, out.sc = true, left, top, sc
        out.text_key = labels .. ':' .. left .. ':' .. top
    end

    local function draw_shapes(cv, rgba)
        for index = 1, 3 do
            if out.visible and index <= out.count then
                local row, sc = out.rows[index], out.sc
                local left, top = out.left, out.top + (index-1) * 15 * sc
                cv:rect(left, top+2*sc, 3*sc, 9*sc, rgba(row.color, row.dead and 95 or 230))
                cv:rect(left+28*sc, top+5*sc, 84*sc, 3*sc, rgba(track, row.dead and 55 or 110))
                cv:rect(left+28*sc, top+5*sc, 84*sc*row.hp, 3*sc, rgba(row.fill, 230))
                cv:rect(left+117*sc, top+4*sc, 4*sc, 5*sc, row.ammo and rgba(amber, 245) or clear)
                cv:rect(left+125*sc, top+4*sc, 4*sc, 5*sc, row.stim and rgba(danger, 245) or clear)
            else
                for unused = 1, 5 do cv:rect(0, 0, 0, 0, clear) end
            end
        end
    end

    local function draw_text(cv, rgba)
        if not out.visible then return end
        for index = 1, out.count do
            local row, sc = out.rows[index], out.sc
            local top = out.top + (index-1) * 15 * sc
            cv:text(row.tag, out.left+7*sc, top, {size=10*sc, max_width=18*sc, color=rgba(row.color, row.dead and 110 or 230)})
            if row.status ~= '' then
                cv:text(row.status, out.left+134*sc, top, {size=9*sc, max_width=32*sc, color=rgba(danger, 230)})
            end
        end
    end

    reset()
    return {out=out, reset=reset, update=update, layout=layout, draw_shapes=draw_shapes, draw_text=draw_text}
end

return M
