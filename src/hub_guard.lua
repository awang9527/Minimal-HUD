local M = {}

function M.new()
    local out = {}
    local last_diag, until_at, prev_fail, prev_abort, was_failed

    local function reset()
        last_diag, until_at, prev_fail, prev_abort, was_failed = -99, 0, nil, nil, false
        out.level, out.age, out.entities_dt, out.hz_cap = 0, 0, 0.08, 2
        out.allow_marks, out.allow_entities, out.allow_supply = true, true, true
        out.allow_battle, out.allow_bp_boost = true, true
    end

    local function poll(data)
        local fault = false
        if data and type(data.state) == 'function' then
            local ok, state, why = pcall(data.state)
            if ok and state == 'ready' then
                was_failed = false
            elseif ok and state == 'failed' and not was_failed and type(why) == 'string'
                and why:find('E_SERIALIZE', 1, true) then
                was_failed, fault = true, true
            end
        end
        if data and type(data.diagnostics) == 'function' then
            local ok, diag = pcall(data.diagnostics)
            if ok and type(diag) == 'table' then
                local failures = tonumber(diag.step_failures)
                local aborted = tonumber(diag.aborted_steps)
                if not aborted and type(diag.hub) == 'table' then aborted = tonumber(diag.hub.aborted_steps) end
                if (prev_fail and failures and failures > prev_fail) or (prev_abort and aborted and aborted > prev_abort) then
                    fault = true
                end
                prev_fail, prev_abort = failures, aborted
            end
        end
        return fault
    end

    local function update(data, now, mission_at, enabled)
        now = now or 0
        if enabled == false and (out.level ~= 0 or not out.allow_battle) then reset() end
        out.age = math.max(0, now - (mission_at or 0))
        if enabled == false then return out end
        if now < last_diag then last_diag, until_at, prev_fail, prev_abort = -99, 0, nil, nil end
        local fault = false
        if now - last_diag >= 0.25 then
            last_diag = now
            fault = poll(data)
        end
        if fault then
            out.level = math.min(3, out.level + 1)
            until_at = now + (out.level == 1 and 15 or out.level == 2 and 25 or 40)
        elseif out.level > 0 and now >= until_at then
            out.level = out.level - 1
            until_at = out.level > 0 and now + 20 or 0
        end
        out.allow_marks = out.age >= 1 and out.level < 2
        out.allow_entities = out.age >= 1.5 and out.level < 2
        out.allow_supply = out.age >= 2 and out.level < 2
        out.allow_battle = out.age >= 2.5 and out.level < 3
        out.allow_bp_boost = out.level == 0
        out.entities_dt = out.level >= 1 and 0.20 or 0.08
        out.hz_cap = out.level >= 1 and 1 or 2
        return out
    end

    local function allow(feature)
        if feature == 'marks' then return out.allow_marks end
        if feature == 'entities' then return out.allow_entities end
        if feature == 'supply' then return out.allow_supply end
        if feature == 'battle' then return out.allow_battle end
        return feature == 'bp_boost' and out.allow_bp_boost
    end

    reset()
    return { out = out, update = update, reset = reset, allow = allow }
end

return M
