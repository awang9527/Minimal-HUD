local RoverHeat = require('mods/minimal_hud/rover_heat')

local function near(a, b, eps)
    return math.abs(a - b) <= (eps or 0.005)
end

-- 1. Direct Data Hub heat.frac takes effect even when heat.value == 0 placeholder
do
    local rh = RoverHeat.new({})
    local b = { entity = 101, fill = 1.0 }
    local dr = { entity = 201, docked = false }
    local wp = { ammo_type = 'heat', heat = { value = 0, max = 100, frac = 0.68, locked = false } }
    local hf, lk = rh.update({}, b, dr, wp, 10.0, true)
    assert(near(hf, 0.68), 'expected heat.frac 0.68 to override placeholder value=0, got ' .. tostring(hf))
    assert(lk == false, 'expected unlocked at 0.68')
end

-- 2. Data Hub 1 - b.fill overrides placeholder heat.value == 0
do
    local rh = RoverHeat.new({})
    local b = { entity = 102, fill = 0.35 }
    local dr = { entity = 202, docked = false }
    local wp = { ammo_type = 'heat', heat = { value = 0, max = 100, locked = false } }
    local hf, lk = rh.update({}, b, dr, wp, 10.0, true)
    assert(near(hf, 0.65), 'expected 1 - b.fill = 0.65, got ' .. tostring(hf))
    assert(lk == false, 'expected unlocked at 0.65')
end

-- 3. Data Hub heat.temperature and wp.rounds heat support
do
    local rh = RoverHeat.new({})
    local b = { entity = 103, fill = 1.0 }
    local dr = { entity = 203, docked = false }
    local wp_temp = { ammo_type = 'heat', heat = { value = 0, max = 100, temperature = 42 } }
    local hf1 = rh.update({}, b, dr, wp_temp, 10.0, true)
    assert(near(hf1, 0.42), 'expected temperature 42/100 = 0.42, got ' .. tostring(hf1))

    local rh2 = RoverHeat.new({})
    local wp_rds = { ammo_type = 'heat', rounds = 55, capacity = 100, heat = { value = 0, max = 100 } }
    local hf2 = rh2.update({}, { entity = 104, fill = 1.0 }, { entity = 204 }, wp_rds, 10.0, true)
    assert(near(hf2, 0.55), 'expected wp.rounds 55/100 = 0.55, got ' .. tostring(hf2))
end

-- 4. D.entities({kinds={'drone'}}) fallback when D.backpacks() heat is stuck at 0, including cooling back to 0
do
    local rh = RoverHeat.new({})
    local cur_ent_heat = 74
    local D = {
        entities = function(filt)
            assert(type(filt) == 'table' and filt.kinds and filt.kinds[1] == 'drone', 'expected drone filter')
            return {
                { entity = 999, kind = 'drone', ammo = { ammo_type = 'heat', heat = { value = 10, max = 100 } } },
                { entity = 205, kind = 'drone', ammo = { ammo_type = 'heat', heat = { value = cur_ent_heat, max = 100 } } },
            }
        end
    }
    local b = { entity = 105, fill = 1.0 }
    local dr = { entity = 205, docked = false }
    local wp = { ammo_type = 'heat', heat = { value = 0, max = 100 } }
    local hf1, lk1 = rh.update(D, b, dr, wp, 10.0, true)
    assert(near(hf1, 0.74), 'expected D.entities matched drone heat 0.74, got ' .. tostring(hf1))
    assert(lk1 == false)

    -- Cooling back down to 0% smoothly on the authoritative entity source
    cur_ent_heat = 0
    local hf2, lk2 = rh.update(D, b, dr, wp, 10.5, true)
    assert(near(hf2, 0.0), 'expected smooth cooling back to 0.0, got ' .. tostring(hf2))
    assert(lk2 == false)
end

-- 5. Guest-safe local-owned GameSession drone_laser_rifle_mount (oafcf7 / 5ada6b71) v0zaf3 fallback
do
    local sess = {}
    local peer = '000000000000cafe'
    local heat_raw = 62
    local lock_flag = false
    local owned_calls = 0
    local SR = {
        Network = {
            game_session = function() return sess end,
            peer_id = function() return peer end,
        },
        GameSession = {
            objects_owned_by = function(s, p)
                owned_calls = owned_calls + 1
                assert(s == sess and p == peer, 'must query only local peer owned objects')
                return { 11, 42, 77 }
            end,
            game_object_exists = function(s, id) return s == sess and id == 42 end,
            game_object_is_type = function(s, id, tname)
                return s == sess and id == 42 and tname == 'oafcf7'
            end,
            game_object_field = function(s, id, fname)
                if s ~= sess or id ~= 42 then return nil end
                if fname == 'g5g7b9d' then return peer end
                if fname == 'v0zaf3' then return heat_raw end
                if fname == 'bybgjfa' then return lock_flag end
                return nil
            end,
        },
    }
    local rh = RoverHeat.new(SR)
    local D = { entities = function() return {} end }
    local b = { entity = 106, fill = 1.0 }
    local dr = { entity = 206, docked = false }
    local wp = { ammo_type = 'heat', heat = { value = 0, max = 100 } }

    local hf1, lk1 = rh.update(D, b, dr, wp, 20.0, true)
    assert(near(hf1, 0.62), 'expected GameSession v0zaf3 62/100 = 0.62, got ' .. tostring(hf1))
    assert(lk1 == false)
    assert(owned_calls == 1, 'expected 1 local owned scan')

    -- Bound steady state: heats to overheat lock, no re-scan
    heat_raw = 99
    lock_flag = true
    local hf2, lk2 = rh.update(D, b, dr, wp, 20.2, true)
    assert(near(hf2, 0.99), 'expected 0.99 on overheat, got ' .. tostring(hf2))
    assert(lk2 == true, 'expected overheat locked')
    assert(owned_calls == 1, 'expected cached mount id without re-scanning owned list')

    -- Cools back down to 0% smoothly
    heat_raw = 0
    lock_flag = false
    local hf3, lk3 = rh.update(D, b, dr, wp, 22.0, true)
    assert(near(hf3, 0.0), 'expected cooling back to 0.0, got ' .. tostring(hf3))
    assert(lk3 == false)
end

-- 6. Ambiguous multiple local mounts fail closed (never guess wrong drone)
do
    local sess = {}
    local peer = '000000000000beef'
    local SR = {
        Network = {
            game_session = function() return sess end,
            peer_id = function() return peer end,
        },
        GameSession = {
            objects_owned_by = function() return { 10, 20 } end,
            game_object_exists = function() return true end,
            game_object_is_type = function(_, id, tn) return tn == 'oafcf7' and (id == 10 or id == 20) end,
            game_object_field = function(_, _, fn)
                if fn == 'g5g7b9d' then return peer end
                if fn == 'v0zaf3' then return 80 end
                return nil
            end,
        },
    }
    local rh = RoverHeat.new(SR)
    local hf, lk = rh.update({}, { entity = 107, fill = 1.0 }, { entity = 207 }, { ammo_type = 'heat', heat = { value = 0, max = 100 } }, 30.0, true)
    assert(near(hf, 0.0), 'expected ambiguous mounts to fail closed to 0.0, got ' .. tostring(hf))
    assert(lk == false)
end

-- 7. Explicit locked == true with zero numeric heat shows full 1.0 overheat bar
do
    local rh = RoverHeat.new({})
    local hf, lk = rh.update({}, { entity = 108, fill = 1.0 }, { entity = 208 }, { ammo_type = 'heat', heat = { value = 0, max = 100, locked = true } }, 40.0, true)
    assert(near(hf, 1.0), 'expected locked=true with 0 heat to show 1.0, got ' .. tostring(hf))
    assert(lk == true)
end

-- 8. Entity swap resets source affinity cleanly
do
    local rh = RoverHeat.new({})
    local hf1 = rh.update({}, { entity = 109, fill = 0.2 }, { entity = 209 }, { ammo_type = 'heat', heat = { value = 0, max = 100 } }, 50.0, true)
    assert(near(hf1, 0.8), 'expected 0.8 before swap')
    local hf2 = rh.update({}, { entity = 110, fill = 1.0 }, { entity = 210 }, { ammo_type = 'heat', heat = { value = 25, max = 100 } }, 50.1, true)
    assert(near(hf2, 0.25), 'expected 0.25 after entity swap, got ' .. tostring(hf2))
end

print('rover_heat_probe: OK')
