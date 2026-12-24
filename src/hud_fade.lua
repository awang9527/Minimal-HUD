local M = {}

local function smooth(progress)
    progress = math.max(0, math.min(1, progress))
    return progress * progress * (3 - 2 * progress)
end

local function bucket(alpha)
    return math.floor(alpha * 20 + 0.5) * 5
end

local function dropped(value, previous)
    return value and previous and value < previous - 0.0001
end

local function pack_busy(pack, previous)
    local kind = pack.active and pack.kind
    if kind == 'jump' or kind == 'hover' then
        return pack.in_use or pack.thrust or not pack.ready or (pack.cd_left or 0) > 0
            or (pack.fill or 1) < 0.995
    elseif kind == 'warp' then
        return (pack.heat or 0) > 0 or (pack.cool_time or 0) > 0
    elseif kind == 'shield' or kind == 'shield_hp' then
        return not pack.ready or (pack.fill or 1) < 0.995 or (kind == 'shield' and
            (pack.sh_broken or pack.sh_recharging or (pack.sh_delay or 0) > 0))
    elseif kind == 'guard_dog' then
        return pack.in_use or dropped(pack.dog_rounds, previous)
    elseif kind == 'deposit' then
        return dropped(pack.dep_cnt, previous)
    end
    return false
end

function M.new()
    local out = {}
    local last, quiet, urgent_until, sampled
    local hp_prev, stamina_prev, weapon_prev, rounds_prev, heat_prev, kind_prev, pack_prev
    local ads, from, elapsed, duration
    local cooling = {}

    local function reset()
        last, quiet, urgent_until, sampled = nil, nil, -math.huge, -math.huge
        hp_prev, stamina_prev, weapon_prev, rounds_prev, heat_prev = nil, nil, nil, nil, nil
        kind_prev, pack_prev = nil, nil
        ads, from, elapsed, duration = false, 1, 0, 0
        out.arc, out.right, out.arc_q, out.right_q, out.idle = 1, 1, 100, 100, false
        for slug in pairs(cooling) do cooling[slug] = nil end
    end

    local function strat_busy(items, count, hold)
        local busy = false
        for index = 1, count do
            local item = items[index]
            if item.cooling then
                local key = item.slug or index
                if hold or cooling[key] == nil then busy = true end
                cooling[key] = true
            end
        end
        for key, active in pairs(cooling) do
            if active then cooling[key] = false else cooling[key] = nil end
        end
        return busy
    end

    local function step(now, dt, me, aim, ws, stamina, pack, held, items, count, cfg)
        if not cfg.fade_on and not cfg.ads_dim_on then
            if last then reset() end
            return
        end
        if last and now < last then reset() end
        last = now
        local hp = type(me) == 'table' and tonumber(me.health_frac) or nil
        local alive = hp and hp > 0 and me.life == 'alive'
        local raw = stamina and stamina.active and tonumber(stamina.raw) or nil
        local weapon = alive and type(me.weapon) == 'table' and me.weapon or nil
        local rounds = weapon and weapon.ammo_type ~= 'heat' and tonumber(weapon.rounds)
        local heat = weapon and type(weapon.heat) == 'table' and (tonumber(weapon.heat.frac) or tonumber(weapon.heat.value))
        local aiming = type(aim) == 'table' and aim.aiming == true and not aim.frozen
        local reload = ws.arc_mode == 'reload' or ws.stage_active ~= nil
            or (weapon and type(weapon.reload) == 'table' and weapon.reload.active)
        local kind = pack.active and pack.kind
        local amount = kind == 'deposit' and pack.dep_cnt or (kind == 'guard_dog' and pack.dog_rounds)
        if kind == 'shield' or kind == 'shield_hp' then amount = pack.fill end
        local damage = dropped(hp, hp_prev) or ((kind == 'shield' or kind == 'shield_hp') and kind == kind_prev
            and dropped(amount, pack_prev))
        if damage then urgent_until = now + 2.5 end
        local urgent = not alive or hp <= 0.30 or reload or now < urgent_until
        local busy = strat_busy(items, count, cfg.fade_hold_sg)
            or pack_busy(pack, kind == kind_prev and pack_prev)
            or dropped(raw, stamina_prev) or (weapon and weapon.entity == weapon_prev
                and (dropped(rounds, rounds_prev) or dropped(heat_prev, heat)))
        hp_prev, stamina_prev, weapon_prev, rounds_prev, heat_prev = hp, raw, weapon and weapon.entity, rounds, heat
        kind_prev, pack_prev = kind, amount

        local ready = cfg.fade_on and alive and not damage and not reload and not busy and hp >= 0.99
            and raw and raw >= 0.98 and not stamina.exhausted
            and type(aim) == 'table' and aim.aiming == false and not aim.frozen
            and weapon and ws.idle_ready and not ws.holding_item and not held.active
            and not ws.bg_heat_show and not ws.bg_heat2_show and ws.arc_mode ~= 'charge'
            and not (ws.arc_mode == 'explode' and (ws.arc_frac or 0) > 0.02)
        quiet = ready and (quiet or now) or nil
        local progress = quiet and (now - quiet - 2.5) / 0.8 or 0
        out.idle = progress >= 1
        out.arc = 1 - (1 - cfg.fade_idle / 100) * smooth(progress)

        local dim = cfg.ads_dim_on and aiming and not urgent
        if dim ~= ads then
            ads, from, elapsed, duration = dim, out.right, 0, dim and 0.18 or 0.12
        end
        local target = dim and cfg.ads_dim / 100 or out.arc
        if urgent or not cfg.ads_dim_on or (not dim and busy) then duration = 0 end
        local transitioning = elapsed < duration
        if transitioning then
            elapsed = math.min(duration, elapsed + math.max(0, math.min(dt or 0, 0.1)))
            out.right = from + (target - from) * smooth(elapsed / duration)
        else
            out.right = target
        end
        local arc_q, right_q = bucket(out.arc), bucket(out.right)
        if arc_q ~= out.arc_q or right_q ~= out.right_q then
            if now - sampled >= 0.099999 or urgent or not ready and not dim and not transitioning
                or out.idle or (transitioning and elapsed >= duration) or (out.arc == 1 and out.arc_q < 100) then
                out.arc_q, out.right_q, sampled = arc_q, right_q, now
            end
        end
    end

    reset()
    return {out=out, step=step, reset=reset}
end

return M
