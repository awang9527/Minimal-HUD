-- Performance anti-regression probe for v2.9.4 optimizations.

-- 1. Compass time-paced unit scan: 120 frames in 1s must not scale World.units_by_resource linearly with FPS
do
    local ubr_calls = 0
    local world_obj = {}
    local fake_sr = {
        World = {
            units_by_resource = function()
                ubr_calls = ubr_calls + 1
                return {}
            end,
        },
        Unit = {
            alive = function() return true end,
            world_position = function() return { x = 0, y = 0, z = 0 } end,
        },
        Application = {
            worlds = function() return { world_obj } end,
            main_world = function() return world_obj end,
        },
        IdString64 = {
            from_hex = function(h) return h end,
        },
    }
    local cmp = require('mods/minimal_hud/compass').new(fake_sr)
    local cv = {
        begin = function() end,
        finish = function() end,
        clear = function() end,
        rect = function() end,
        triangle = function() end,
        text = function() end,
        image = function() end,
    }
    local opts = {
        cv_sh = cv, cv_ui = cv, scene_ok = true, res_age = 10,
        world = world_obj, scr = { w = 1920, h = 1080 }, sc = 1,
        show_pins = false, show_mate_pins = false, host_gs = false,
    }
    local mis = { in_mission = true, epoch = 1 }
    local me = { life = 'alive', position = { x = 0, y = 0, z = 0 } }
    local aim = { camera = { x = 0, y = 0, z = 1.6 }, forward = { x = 0, y = 1, z = 0 } }
    for i = 1, 120 do
        cmp.step(10.0 + i * (1 / 120), mis, me, aim, nil, opts)
    end
    -- 1 second at 40ms cadence = ~25 ticks * 8 hashes = ~200 calls (vs 960 calls uncapped at 120 FPS)
    assert(ubr_calls <= 240, 'expected compass scan time-paced <=240 calls/s at 120 FPS, got ' .. tostring(ubr_calls))
    assert(ubr_calls >= 160, 'expected compass scan active >=160 calls/s, got ' .. tostring(ubr_calls))
end

-- 2. Target HUD: D.marks() throttled & unchanged frames skip canvas:begin()
do
    local marks_calls, begin_calls = 0, 0
    local D = {
        on = function() return { active = function() return true end, unsubscribe = function() end } end,
        marks = function()
            marks_calls = marks_calls + 1
            return {
                { entity = 501, enemy = true, type = '9E2E17F2CCCCAFDD', age = 1, health = 3000, position = { x = 0, y = 30, z = 0 } }
            }
        end,
    }
    local tgt = require('mods/minimal_hud/target_hud').new()
    local cv = {
        begin = function() begin_calls = begin_calls + 1 end,
        finish = function() end,
        clear = function() end,
        rect = function() end,
        triangle = function() end,
        text = function() end,
        screen = function() return { w = 1920, h = 1080, scale = 1 } end,
    }
    local proj = function() return 960, 420 end
    local mis = { in_mission = true, epoch = 1 }
    local me = { life = 'alive', position = { x = 0, y = 0, z = 0 } }
    local aim = { camera = { x = 0, y = 0, z = 1.6 }, forward = { x = 0, y = 1, z = 0 } }
    local opts = {
        cv = cv, enabled = true, marks_on = true, zones_on = false,
        t1 = true, t2 = true, t3 = true, t4 = true,
        scr = { w = 1920, h = 1080 }, project_world = proj, lang = 1,
    }
    -- 60 frames over 1 second with static target
    for i = 1, 60 do
        tgt.step(20.0 + i * (1 / 60), 1 / 60, mis, me, aim, D, opts, 1.0)
    end
    assert(marks_calls <= 25, 'expected D.marks() throttled <=25/s at 60 FPS, got ' .. tostring(marks_calls))
    assert(begin_calls <= 3, 'expected static target HUD to skip unchanged redraws (<=3), got ' .. tostring(begin_calls))
end

-- 3. Field HUD: skipped frames under 30 Hz gate do zero projection
do
    local proj_calls, begin_calls = 0, 0
    local fh = require('mods/minimal_hud/field_hud').new()
    local cv = {
        begin = function() begin_calls = begin_calls + 1 end,
        finish = function() end,
        clear = function() end,
        rect = function() end,
        triangle = function() end,
        text = function() end,
        screen = function() return { w = 1920, h = 1080, scale = 1 } end,
    }
    local ents = {
        { kind = 'sentry', type = 'abcd', name = 'Gatling Sentry', position = { x = 0, y = 20, z = 0 }, health = 500, health_max = 500 },
    }
    local mis = { in_mission = true, epoch = 1 }
    local me = { life = 'alive', position = { x = 0, y = 0, z = 0 } }
    local aim = { camera = { x = 0, y = 0, z = 1.6 }, forward = { x = 0, y = 1, z = 0 } }
    local opts = {
        cv = cv, enabled = true, hz = 30, scr = { w = 1920, h = 1080 },
        project_world = function() proj_calls = proj_calls + 1; return 960, 500 end,
    }
    for i = 1, 60 do
        fh.step(30.0 + i * (1 / 120), mis, me, aim, ents, opts, 1.0)
    end
    -- 0.5 seconds at 120 FPS with 30 Hz gate -> ~16 projections instead of 60
    assert(proj_calls <= 20, 'expected field_hud early gate <=20 projections in 0.5s, got ' .. tostring(proj_calls))
    assert(begin_calls == 1, 'expected static field_hud 1 canvas build, got ' .. tostring(begin_calls))
end

print('perf_probe: OK')
