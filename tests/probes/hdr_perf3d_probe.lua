-- Regression probe: P3 HDR Eye-Care Brightness Adaptation, P2 Zero-GC 3D Pipeline & Compass Player Poll (post squad_hud removal)
local Hdr = require('mods/minimal_hud/hdr_ink')
local hdr = Hdr.new()
local hdr_enabled = false
local reads = 0
local fake_app = {
    user_setting = function(section, key)
        reads = reads + 1
        assert(section == 'render_settings' and key == 'hdr_enabled')
        return hdr_enabled
    end,
}

-- 1. Auto-Detect HDR (mode = 1)
hdr.update(fake_app, 0, { hdr_mode = 1, hdr_cap = 88 })
assert(reads == 1 and not hdr.out.detected and not hdr.out.active and hdr.out.sig == '0')
local r, g, b = hdr.apply(255, 250, 240)
assert(r == 255 and g == 250 and b == 240)

-- Cached within 1.0s window
hdr_enabled = true
hdr.update(fake_app, 0.5, { hdr_mode = 1, hdr_cap = 88 })
assert(reads == 1 and not hdr.out.active)

-- Refreshes after 1.0s
hdr.update(fake_app, 1.05, { hdr_mode = 1, hdr_cap = 88 })
assert(reads == 2 and hdr.out.detected and hdr.out.active and hdr.out.cap_255 == 224 and hdr.out.sig == '224')
r, g, b = hdr.apply(255, 255, 255)
assert(r == 224 and g == 224 and b == 224)
-- Hue preserved proportionally when scaling
r, g, b = hdr.apply(255, 128, 64)
assert(r == 224 and math.abs(g - 112) <= 1 and math.abs(b - 56) <= 1)
-- Dark colors below cap untouched
r, g, b = hdr.apply(100, 150, 200)
assert(r == 100 and g == 150 and b == 200)

-- 2. Always On (mode = 2) works on SDR; Off (mode = 3) disables on HDR
hdr_enabled = false
hdr.update(fake_app, 2.1, { hdr_mode = 2, hdr_cap = 80 })
assert(not hdr.out.detected and hdr.out.active and hdr.out.cap_255 == 204 and hdr.out.sig == '204')
r, g, b = hdr.apply(255, 255, 255)
assert(r == 204 and g == 204 and b == 204)

hdr_enabled = true
hdr.update(fake_app, 3.2, { hdr_mode = 3, hdr_cap = 80 })
assert(hdr.out.detected and not hdr.out.active and hdr.out.sig == '0')
r, g, b = hdr.apply(255, 255, 255)
assert(r == 255 and g == 255 and b == 255)

-- 3. End-to-end integration with main.lua: HDR canvas guard + 66 bars_sh triangles + compass D.players(false) + waypoint_tether zero-GC
local peak_rgb = 0
local orig_canvas = Gui.canvas
Gui.canvas = function(spec)
    local panel = orig_canvas(spec)
    local function sample(c)
        if type(c) == 'table' and (c[4] or 0) > 0 then
            local m = math.max(c[1] or 0, c[2] or 0, c[3] or 0)
            if m > peak_rgb then peak_rgb = m end
        end
    end
    local o_rect, o_tri, o_text, o_image = panel.rect, panel.triangle, panel.text, panel.image
    panel.rect = function(self, x, y, w, h, c) sample(c); return o_rect(self, x, y, w, h, c) end
    panel.triangle = function(self, x1, y1, x2, y2, x3, y3, c) sample(c); return o_tri(self, x1, y1, x2, y2, x3, y3, c) end
    panel.text = function(self, s, x, y, o) if type(o) == 'table' then sample(o.color) end; return o_text(self, s, x, y, o) end
    panel.image = function(self, n, x, y, w, h, o) if type(o) == 'table' then sample(o.color) end; return o_image(self, n, x, y, w, h, o) end
    return panel
end

local player_calls, detail_seen = 0, nil
local roster = {{ is_local = false, slot = 1, life = 'alive', position = { x = 10, y = 20, z = 0 } }}
HD2Data.players = function(detail)
    player_calls = player_calls + 1
    detail_seen = detail
    return roster
end

local world_hdr = false
stingray.Application.user_setting = function(section, key)
    if section == 'render_settings' and key == 'hdr_enabled' then return world_hdr end
    return nil
end

require('mods/minimal_hud/main')
frames(1)
-- With cmp_mates=false & cmp_team_pins=false, D.players must NOT be polled
player_calls = 0
set('cmp_on', true); set('cmp_mates', false); set('cmp_team_pins', false)
frames(65)
assert(layers[26].triangles == 66, 'expected 66 bars_sh triangles, got ' .. tostring(layers[26].triangles))
assert(player_calls == 0, 'unexpected D.players poll when compass mates/pins off: ' .. player_calls)

-- Turning on cmp_mates polls D.players(false) (never detail=true!)
set('cmp_mates', true)
frames(10)
assert(player_calls > 0 and detail_seen == false, 'expected D.players(false) for compass')

-- HDR auto-detect clamps canvas RGB peak <= 224 (88% cap) across all canvases
peak_rgb = 0
world_hdr = true
set('hdr_mode', 1); set('hdr_cap', 88)
frames(35) -- > 1s in harness clock so hdr_ink polls user_setting
peak_rgb = 0
frames(4)
assert(peak_rgb > 0 and peak_rgb <= 224, 'HDR peak exceeded cap: ' .. peak_rgb)

-- Mode 3 (Off) restores full SDR brightness (> 224)
set('hdr_mode', 3)
peak_rgb = 0
frames(3)
assert(peak_rgb > 224, 'SDR brightness not restored: ' .. peak_rgb)

-- 4. Waypoint Tether P2 pooled zero-GC check
do
    local guard = require('mods/minimal_hud/hub_guard').new()
    local out = guard.out
    local diag = { step_failures = 0, hub = { aborted_steps = 0 } }
    local state, polls = 'ready', 0
    local data = {
        state = function() return state, 'hub: E_SERIALIZE' end,
        diagnostics = function() polls = polls + 1; return diag end,
    }
    local function check(at, level, marks, entities, supply, battle, enabled)
        guard.update(data, at, 0, enabled)
        assert(out.level == level and out.age == at, 'guard level at '..at)
        assert(guard.allow('marks') == marks and guard.allow('entities') == entities)
        assert(guard.allow('supply') == supply and guard.allow('battle') == battle)
        assert(guard.allow('bp_boost') == (level == 0))
        assert(out.hz_cap == (level == 0 and 2 or 1) and out.entities_dt == (level == 0 and 0.08 or 0.20))
    end
    check(0.2, 0, false, false, false, false)
    check(1.1, 0, true, false, false, false)
    check(1.6, 0, true, true, false, false)
    check(2.1, 0, true, true, true, false)
    check(2.6, 0, true, true, true, true)
    diag.step_failures = 1
    check(2.7, 0, true, true, true, true)
    assert(polls == 5)
    check(3, 1, true, true, true, true)
    diag.hub.aborted_steps = 1
    check(4, 2, false, false, false, true)
    state = 'failed'
    check(5, 3, false, false, false, false)
    check(44.9, 3, false, false, false, false)
    state = 'ready'
    check(45, 2, false, false, false, true)
    check(65, 1, true, true, true, true)
    check(85, 0, true, true, true, true)
    diag.aborted_steps = 2
    check(86, 1, true, true, true, true)
    check(0.2, 0, true, true, true, true, false)
    check(0.2, 0, false, false, false, false)
    check(0.3, 0, true, true, true, true, false)
    data.state, data.diagnostics = error, error
    check(3, 0, true, true, true, true)
end

local Tether = require('mods/minimal_hud/waypoint_tether')
local line_adds, dispatches = 0, 0
local color_calls, resets, pin_dist = 0, 0, 80
local fake_world = {}
local fake_line = {}
local mock_e = {
    Application = { main_world = function() return fake_world end, worlds = function() return { fake_world } end },
    World = {
        create_line_object = function() return fake_line end,
        destroy_line_object = function() end,
    },
    LineObject = {
        reset = function() resets = resets + 1 end,
        add_line = function() line_adds = line_adds + 1 end,
        dispatch = function() dispatches = dispatches + 1 end,
    },
    Network = {
        game_session = function() return 'sess' end,
        peer_id = function() return 'me' end,
        object_info = function(t)
            if t == 'vvhx8ga' then
                return { fields = { { id = '4b7fae39', name = 'wfxoobb' }, { id = 'b463e168', name = 'kv9qrhc' } } }
            elseif t == 'un6y1d' then
                return { fields = { { id = '00000001', name = 'u4d1h9a' } } }
            end
        end,
    },
    GameSession = {
        in_session = function() return true end,
        objects_owned_by = function() return { 101 } end,
        game_object_exists = function() return true end,
        game_object_is_type = function(_, id, t) return (id == 101 and t == 'un6y1d') or (id == 202 and t == 'vvhx8ga') end,
        game_object_field = function(_, id, f)
            if id == 101 then return 202 end
            if f == 'kv9qrhc' then return 1 end
            if f == 'wfxoobb' then return { x = pin_dist, y = 0, z = 2 } end
        end,
    },
    Vector3 = function(x, y, z) return { x = x, y = y, z = z } end,
    Color = function(alpha, red, green, blue)
        assert(alpha == 255 or (alpha >= 0 and alpha < 255 and alpha % 4 == 0))
        color_calls = color_calls + 1
        return { red, green, blue, alpha }
    end,
}
local tether = Tether.new(mock_e)
local mis = { in_mission = true, epoch = 1 }
local me_t = { life = 'alive', position = { x = 0, y = 0, z = 0 } }
local aim_t = { aiming = false, camera = { x = -3, y = -3, z = 2 }, forward = { x = 1, y = 0, z = 0 } }
for i = 1, 20 do
    tether.step(10 + i * 0.05, mis, me_t, aim_t, { on = true, style = 1, color = 1, xray = 2, alpha = 90 }, fake_world)
end
assert(tether.active and line_adds > 0 and dispatches > 0)
local colors, segments = color_calls, line_adds
assert(colors * 3 < segments, colors..' colors for '..segments..' lines')
local opts = { on = true, style = 2, color = 1, xray = 1, alpha = 90 }
local function draw(at)
    local before = line_adds
    tether.step(at, mis, me_t, aim_t, opts, fake_world)
    assert(tether.active and tether.dist == pin_dist)
    return line_adds - before
end
pin_dist = 20
draw(12)
local near = draw(13)
pin_dist = 180
draw(14)
local far = draw(15)
assert(near > 0 and near < far)
local dispatched, reset_count = dispatches, resets
opts.load_level = 3
assert(draw(15.01) == 0 and draw(15.049) == 0 and dispatches == dispatched and resets == reset_count)
assert(draw(15.051) > 0 and dispatches > dispatched)
opts.load_level = 2
assert(draw(15.08) == 0 and draw(15.085) > 0)
aim_t.aiming = true
assert(draw(15.2) < far)
tether.clear()
assert(not tether.active)

assert(remote == 0 and #errors == 0, 'guest isolation or errors failed')
shutdown()
return string.format('HDR, 66 bars_sh triangles, compass, guest isolation, guard, tether %d colors/%d lines, near/far %d/%d, throttle PASS', colors, segments, near, far)
