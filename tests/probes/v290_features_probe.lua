local module = require('mods/minimal_hud/weapon_state')
local stages = require('mods/minimal_hud/reload_stages')
local construct, last = module.new
module.new = function()
    local reader = construct()
    local evaluate = reader.evaluate
    reader.evaluate = function(...)
        last = evaluate(...)
        return last
    end
    return reader
end
local base = Gui.canvas
Gui.canvas = function(spec)
    local panel = base(spec)
    if spec.layer == 22 then
        function panel:begin() self.count, self.visible, self.rail, self.colors = 0, 0, 0, {} end
        function panel:triangle(left, top, second, bottom, third, right, color)
            if color[4] == 195 and color[1] == 214 then self.rail = self.rail + 1 end
            self.count = self.count + 1
            if left ~= 0 then
                self.visible = self.visible + 1
                self.colors[string.format('%d,%d,%d', color[1], color[2], color[3])] = true
            end
        end
    elseif spec.layer == 70 then
        function panel:begin() self.labels = {} end
        function panel:text(value, left, top, style) self.labels[value] = {left, top, style.size} end
    end
    return panel
end
local writes, selected = 0, {}
ModOptionsMenu.get = function(key) if key == prefix..'preset' then return 3 end end
ModOptionsMenu.set = function(key, value)
    writes = writes + 1
    selected[key] = value
    settings[key](value)
end
require('mods/minimal_hud/main')
frames(1)
assert(writes == 0)
local presets = require('mods/minimal_hud/presets')
local local_values = {}
local function assign(key, value) local_values[key] = value end
assert(not presets.apply(2, {}, prefix, assign) and local_values.stage_arc)
assert(not presets.apply(3, {set=function() error('write unavailable') end}, prefix, assign) and local_values.cmp_on)
assert(presets.apply(5, {set=function() return not presets.apply(2, {}, prefix, assign) end}, prefix, assign))
assert(local_values.pickup_on)
for _, choice in ipairs({3,4,5,2}) do
    local full = choice == 5
    set('preset', choice)
    assert(selected[prefix..'hud_mode'] == ((choice == 4 or choice == 5) and 1 or 3))
    assert(selected[prefix..'fade_on'] == full and selected[prefix..'ads_dim_on'] == full)
    assert(selected[prefix..'fade_hold_sg'] == false)
    assert(selected[prefix..'pickup_on'] == full and selected[prefix..'cmp_on'] == (choice ~= 2))
end
frames(65)
local function tick(count)
    for index = 1, count or 1 do
        frames(1)
        assert(layers[22].count == 480, 'triangle count '..tostring(layers[22].count))
    end
end
local serial = 600
local function gun(tid, rounds, cap, slot, ammo)
    serial = serial + 1
    player.weapon = {entity=serial, tid=tid, slot=slot or 'support', rounds=rounds, capacity=cap,
        ammo_type=ammo or 'magazine', reload={active=true, phase=0, elapsed=0, speed=1}}
    player.loadout = {[player.weapon.slot]=player.weapon}
    return player.weapon
end
for _, row in ipairs({{'b2bfd847',.30,.72},{'83d1036e',.32,.70},{'8a3c6fee',.30,.72},
        {'656d507b',.32,.70},{'314a1bf5',.34,.72},{'e645b6ee',.28,.76},{'9e18f0cf',.26,.74},
        {'521229d8',.28,.76},{'a88284b9',.32,.74},{'8c0aee6e',.30,.76},{'b697955d',.30,.72},
        {'a4eff4fa',.30,.72},{'f2c595ea',.32,.76}}) do
    gun(row[1],0,1)
    tick()
    assert(last.stage_total == 3 and last.stage_marks[1] == row[2] and last.stage_marks[2] == row[3],row[1])
end
for _, tid in ipairs({'b3246bb7','6b47e064','15f1a9f0','6b2c3bed','366d3622','17783758','6ec2a850','913cc553','3d538455'}) do
    gun(tid,0,20)
    tick()
    assert(not last.stage_active,tid)
end
local delayed_id = gun(nil,0,40)
delayed_id.reload.elapsed = 1.4
tick()
delayed_id.reload.active, delayed_id.reload.phase = false, 1
tick(); assert(last.stage_active == 'paused')
delayed_id.tid = '6b47e064'
tick(); assert(not last.stage_active)
local function near(actual, expected)
    assert(math.abs(actual - expected) < .001, tostring(actual)..' expected '..expected)
end
local function no_pause()
    assert(not last.stage_active and stages.format_label(last) == '' and layers[22].rail == 0)
end
local eruptor = gun('15ae0889',5,5,'primary')
eruptor.reload.active, eruptor.reload.phase = false, 2
for remaining = 5, 1, -1 do
    eruptor.rounds = remaining
    tick(3); no_pause()
end
eruptor.rounds, eruptor.reload.active, eruptor.reload.speed = 0, true, 1.25
tick(); near(last.stage_rem_sec,4.45/1.25)
assert(last.arc_frac < .02 and last.stage_idx == 1)
eruptor.reload.active = false
tick(); no_pause()

local body, model = {}, {}
local clip, elapsed, layer, state
stingray.IdString64 = {from_hex=function(value) return value end}
stingray.World = {units_by_resource=function(_, resource)
    if resource == '4d1c334d294dfa97' then return {body} end
    if resource == rigs.RELOAD[player.weapon.tid].model then return {model} end
end}
stingray.Unit = {
    alive=function() return true end, num_scene_graph_items=function() return 2 end,
    has_node=function() return true end, node=function() return 1 end,
    world_position=function() return player.position end,
    has_animation_state_machine=function() return true end,
    animation_get_state=function(unit)
        if unit == body then return 0,0,0,0,0,0,0,0,0,0,0,12 end
        if layer == 0 then return state end
        if layer == 1 then return 0,state end
        return 0,0,0,0,state
    end,
    animation_layer_info=function(unit, index)
        assert(unit == body and index == 11)
        return elapsed, clip[1]
    end,
}
local function animate(index, id, fraction, phase)
    layer, state = index, id
    clip = rigs.RELOAD[player.weapon.tid].layers[layer][state]
    elapsed = (clip[1] - clip[2]) * fraction
    player.weapon.reload.phase = phase
    tick()
end
screen.w, screen.h = 3840, 2160
eruptor.reload.active = true
for _, fraction in ipairs({0,.15,.35,.55,.75,.92,.99}) do
    animate(0,5,fraction,2)
    near(last.arc_frac,math.max(.01,fraction))
    near(last.stage_rem_sec,4.4667 * (1-fraction) / 1.25)
    assert(last.stage_total == 3 and last.stage_idx == (fraction < .2728 and 1 or fraction < .62 and 2 or 3))
end
eruptor.reload.active = false
tick(); near(last.stage_rem_sec,4.4667 * .38 / 1.25)
assert(last.stage_active == 'paused' and layers[22].rail == 32)
local paused_label = stages.format_label(last)
local coords = layers[70].labels[paused_label]
assert(coords[1] == 1920 and coords[2] == 1146 and coords[3] == 10)
player.loadout.secondary = {entity=502,tid='feae4480',heat={frac=.3,locked=false}}
tick(); assert(layers[70].labels[paused_label][2] == 1152)
player.loadout.secondary = {entity=503}
tick(); assert(layers[70].labels[paused_label][2] == 1146)
eruptor.rounds = 5
tick(); no_pause()
eruptor.rounds, eruptor.reload.active = 0, true
animate(0,5,.1,4)
eruptor.rounds = 5
animate(0,5,.2,4); near(last.arc_frac,.62)
eruptor.reload.active = false
tick(); assert(last.stage_idx == 2 and last.stage_active == 'paused')
eruptor.rounds = 4
tick(); no_pause()
screen.w, screen.h = 1920, 1080

local launcher = gun('b2bfd847',0,1)
animate(1,1,0,4); assert(last.arc_frac < .02 and last.stage_idx == 1)
animate(1,1,.15 * (5.5 / 7.8),5); near(last.arc_frac,.15)
launcher.reload.active = false
tick(2); no_pause()
launcher.reload.active = true
for index = 0, 9 do
    local fraction = index / 20
    animate(1,1,fraction * (5.5 / 7.8),index % 2 == 0 and 4 or 5)
    near(last.arc_frac,math.max(.01,fraction))
end
launcher.reload.active = false
tick(2); assert(last.stage_active == 'paused' and last.stage_idx == 1 and last.stage_total == 3)
near(last.stage_saved_frac,.30); near(last.stage_rem_sec,5.5 * .70)
launcher.reload.active = true
for index = 0, 10 do
    animate(1,1,index / 10,4)
    near(last.arc_frac,.30 + .70 * math.min(.99,math.max(.01,index / 10)))
end
launcher.rounds, launcher.reload.active, launcher.reload.phase = 1, false, 0
tick(); no_pause(); near(last.arc_frac,1)
launcher.rounds, launcher.reload.active = 0, true
animate(1,1,.40,4)
launcher.rounds, launcher.reload.active = 1, false
tick(); assert(last.stage_active == 'paused')
launcher.rounds = 0
tick(); no_pause()
launcher.rounds, launcher.reload.active = 0, true
animate(1,1,.68,4)
launcher.rounds, launcher.reload.active, launcher.reload.phase = 1, false, 4
tick(); no_pause(); near(last.arc_frac,1)

local senator = gun('3b60cae4',1,6,'secondary','rounds')
local function shell_frame(fraction, expected)
    animate(4,1,fraction,2)
    no_pause(); near(last.arc_frac,expected)
end
for loaded = 0, 4 do
    senator.rounds = loaded + 1
    if loaded > 0 then
        shell_frame(.96,loaded/5)
        shell_frame(.98,loaded/5)
    end
    for _, fraction in ipairs({.04,.42,.95}) do
        shell_frame(fraction,math.min(.96,(loaded + fraction * .96)/5))
    end
end
senator.rounds = 6
shell_frame(.98,.96); shell_frame(.1,.963); shell_frame(.9,.987)
senator.reload.active, senator.reload.phase = false, 0
tick(); no_pause(); near(last.arc_frac,1)
senator.rounds, senator.reload.active = 1, true
shell_frame(.8,.1536)
senator.rounds = 2
shell_frame(.95,.2)
senator.rounds, senator.reload.active = 3, false
tick(3); no_pause(); assert(last.arc_mode == 'ballistic')
senator.reload.active = true
animate(4,1,.02,2); no_pause(); assert(last.arc_frac < .02)
senator.reload.active = false
tick(); no_pause()
senator.rounds, senator.reload.active, senator.reload.elapsed = 0, true, 1.25
animate(0,2,.95,2)
assert(last.stage_total == 2 and last.stage_marks[1] == .44 and last.stage_idx == 2)
near(last.arc_frac, .50)
near(last.stage_rem_sec, 1.25)
senator.rounds, senator.reload.active, senator.reload.phase = 6, false, 0
tick(); no_pause(); near(last.arc_frac,1)
stingray.World, stingray.Unit, stingray.IdString64 = nil, nil, nil
gun('7bfb2e06',5,10)
tick()
assert(last.stage_total == 2 and last.stage_marks[1] == .45)
local ac = gun('7bfb2e06',0,10)
tick()
assert(last.stage_total == 3)
ac.rounds, ac.reload.phase, ac.reload.active = 5, 1, false
tick(3)
assert(last.stage_active == 'paused' and last.stage_saved_frac == .36 and last.stage_total == 3)
ac.reload.active, ac.reload.elapsed = true, 1.7
tick()
assert(last.arc_frac >= .36 and last.arc_frac < .38)
ac.reload.elapsed = .25
tick(); assert(last.arc_frac > .4 and last.arc_frac < .45)
ac.rounds = 10
tick(); assert(last.arc_frac >= .74)
ac.reload.active = false
tick(2); assert(last.stage_saved_frac == .74 and last.stage_idx == 2)
ac.reload.active, ac.reload.elapsed = true, 0
tick(); assert(last.arc_frac >= .74 and last.arc_frac < .75)
ac.reload.elapsed = 1.15
tick(); assert(last.arc_frac > .98)
ac.reload.active, ac.rounds, ac.reload.phase = false, 10, 0
tick()
assert(not last.stage_active and last.arc_frac == 1)
gun('8583e435',5,45,'primary')
tick()
assert(last.stage_total == 2)
local rifle_reload = gun('8583e435',0,45,'primary')
tick()
assert(last.stage_total == 3 and layers[70].labels[stages.format_label(last)])
local first = last.stage_rem_sec
rifle_reload.reload.elapsed = 1.3
tick()
assert(last.stage_rem_sec < first and layers[70].labels[stages.format_label(last)])
local ball = {slot='held_item',entity=29}
player.weapon = ball
tick()
player.weapon, rifle_reload.reload.active = rifle_reload, false
tick()
assert(last.stage_active == 'paused' and last.stage_idx == 1 and last.stage_rem_sec > 0)
local saved, label = last.stage_saved_frac, stages.format_label(last)
assert(layers[70].labels[label])
set('stage_arc',false); tick(); assert(not layers[70].labels[label]); set('stage_arc',true)
rifle_reload.reload.active = true
tick()
assert(last.arc_frac >= saved and last.arc_frac < saved + .02)
rifle_reload.rounds, rifle_reload.reload.phase = 45, 2
tick(); assert(last.arc_frac >= last.stage_marks[2])
rifle_reload.reload.active = false
tick()
assert(last.stage_idx == 2 and last.stage_active == 'paused')
rifle_reload.reload.phase, rifle_reload.rounds = 0, 45
tick(); assert(not last.stage_active)
for _, kind in ipairs({'death','epoch'}) do
    local unseen = gun('b2bfd847',0,1)
    unseen.reload.elapsed = 2.5
    tick()
    unseen.reload.active, unseen.reload.phase = false, 1
    tick(); assert(last.stage_active == 'paused')
    unseen.reload.phase = 0
    if kind == 'death' then player.life = 'dead'; frames(1); player.life = 'alive'
    else mission.epoch = mission.epoch + 1 end
    frames(65); assert(not last.stage_active, kind)
end
for _, tid in ipairs({'fc1ece86','f18d75e5','e1f10066'}) do
    local single = gun(tid,0,6,tid == 'e1f10066' and 'support' or 'primary')
    tick(); no_pause(); assert(last.reload_kind == 'shell')
    single.rounds, single.reload.active, single.reload.phase = 1, false, 4
    tick(); no_pause()
end
local shotgun = gun(nil,1,9,'primary','rounds')
tick(); assert(not last.stage_active and stages.format_label(last) == '')
shotgun.rounds, shotgun.reload.active, shotgun.reload.phase = 2, false, 1
tick(3); assert(not last.stage_active and last.arc_mode == 'ballistic')
shotgun.reload.active = true
tick(); assert(not last.stage_active and last.arc_frac < .02)
shotgun.rounds, shotgun.reload.active, shotgun.reload.phase = 9, false, 0
tick(); assert(not last.stage_active)
local laser = gun('42a6b5ba',0,1,'primary','heat')
laser.heat = {frac=.88,locked=false,warn=.7}
laser.reload.elapsed = 1.9
tick(); assert(last.stage_marks[1] == .44)
laser.heat.frac, laser.reload.active, laser.reload.phase = .30, false, 1
tick(2); assert(last.stage_active == 'paused')
laser.reload.phase, laser.heat.frac = 0, 0
tick(); assert(not last.stage_active)
for _, row in ipairs({{'primary','42a6b5ba'},{'secondary','feae4480'},{'support','d100e0c8'}}) do
    local hot = gun(row[2],0,1,row[1],'heat')
    hot.reload.active, hot.heat = false, {frac=.6, locked=false}
    tick(); assert(not last.bg_heat_show)
    player.weapon = ball
    tick(3); assert(last.bg_heat_slot == row[1] and last.bg_heat_frac < .6 and layers[22].visible > 0)
    set('bg_heat',false); tick(); assert(layers[22].visible == 0); set('bg_heat',true)
    hot.heat.frac = .01
    tick(); assert(last.bg_heat_flash > .99)
    tick(15); assert(not last.bg_heat_show)
    hot.heat.frac = .2
    tick(); player.loadout = nil
    tick(35); assert(last.bg_heat_flash > 0)
    tick(18); assert(not last.bg_heat_show)
end
for _, tid in ipairs({'def25ee4','104184f7','0fe87029','2166c7a1','15f1a9f0','f8508b98','66f5d393','2ddd091d'}) do
    local fuel = gun(tid,0,1,'support','heat')
    fuel.heat, fuel.reload.active = {frac=.9,locked=false,warn=.6}, false
    tick(); player.weapon = ball
    tick(); assert(not last.bg_heat_show,tid)
end
local quasar = gun('366d3622',0,1,'support','heat')
quasar.reload.active, quasar.heat = false, {frac=1,locked=true}
tick(); player.weapon = {slot='support',entity=79,tid='913cc553',rounds=0,capacity=1}
tick(10); assert(last.bg_heat_slot == 'support' and last.bg_heat_frac < 1)
player.loadout.support = player.weapon
tick(10); assert(last.bg_heat_slot == 'support' and last.bg_heat_frac < .95)
player.loadout.support = quasar
player.weapon = ball
tick(301); assert(last.bg_heat_locked and last.bg_heat_flash == 0)
quasar.heat.frac, quasar.heat.locked = 0, false
tick(); assert(last.bg_heat_flash > .99 and layers[22].visible == 56)
tick(20); assert(not last.bg_heat_show and remote == 0)

-- Dual & Triple Laser Weapons: extra cooling strip, distinct slot colors, stable canonical lane order
local pri_las = {entity=901, tid='3622f8dc', slot='primary', rounds=0, capacity=1, mags=3, ammo_type='heat',
    heat={frac=0.40, locked=false}, reload={active=false, phase=0, elapsed=0, speed=1}}
local sec_las = {entity=902, tid='4e87d68d', slot='secondary', rounds=0, capacity=1, mags=4, ammo_type='heat',
    heat={frac=0.75, locked=false}, reload={active=false, phase=0, elapsed=0, speed=1}}
local sup_las = {entity=903, tid='d100e0c8', slot='support', rounds=0, capacity=1, mags=2, ammo_type='heat',
    heat={frac=0.85, locked=false}, reload={active=false, phase=0, elapsed=0, speed=1}}
local bal_sup = {entity=904, tid='8583e435', slot='support', rounds=30, capacity=30, mags=4, ammo_type='magazine',
    reload={active=false, phase=0, elapsed=0, speed=1}}

-- 2-laser loadout (LAS-12 Sai + LAS-58 Talon with spare sinks): holding primary -> secondary on inner strip in Emerald
player.loadout = {primary=pri_las, secondary=sec_las, support=bal_sup}
player.weapon = pri_las
tick()
assert(last.bg_heat_count == 2 and last.bg_heat_show and last.bg_heat_slot == 'secondary' and not last.bg_heat2_show)
assert(layers[22].colors['122,236,174'], 'expected secondary emerald color')

-- Holding grenade/ball with 2 hot lasers -> both strips active in canonical slot order (primary inner Cyan, secondary outer Emerald)
player.weapon = ball
tick()
assert(last.bg_heat_count == 2 and last.bg_heat_show and last.bg_heat_slot == 'primary')
assert(last.bg_heat2_show and last.bg_heat2_slot == 'secondary')
assert(layers[22].colors['126,218,252'] and layers[22].colors['122,236,174'], 'expected cyan + emerald dual colors')

-- Crossing heat levels must NOT swap inner/outer lanes
pri_las.heat.frac, sec_las.heat.frac = 0.85, 0.35
tick()
assert(last.bg_heat_slot == 'primary' and last.bg_heat2_slot == 'secondary', 'lanes must stay in canonical slot order')

-- bg_heat=false hides BOTH cooling strips cleanly
set('bg_heat', false); tick(); assert(layers[22].visible == 0); set('bg_heat', true)

-- 3-laser loadout (Primary + Secondary + Support): holding Primary shows Secondary (Emerald) + Support (Violet)
player.loadout = {primary=pri_las, secondary=sec_las, support=sup_las}
player.weapon = pri_las
pri_las.heat.frac, sec_las.heat.frac, sup_las.heat.frac = 0.30, 0.55, 0.85
tick()
assert(last.bg_heat_count == 3 and last.bg_heat_slot == 'secondary' and last.bg_heat2_slot == 'support')
assert(layers[22].colors['122,236,174'] and layers[22].colors['196,146,252'], 'expected emerald + violet')

-- Holding Support shows Primary (Cyan) + Secondary (Emerald)
player.weapon = sup_las
tick()
assert(last.bg_heat_slot == 'primary' and last.bg_heat2_slot == 'secondary')
assert(layers[22].colors['126,218,252'] and layers[22].colors['122,236,174'], 'expected cyan + emerald')

-- Holding ball with all 3 stowed: top 2 by urgency (secondary 0.55 + locked support 0.90), canonical order + red danger pulse
player.weapon = ball
sup_las.heat.frac, sup_las.heat.locked = 0.90, true
tick()
assert(last.bg_heat_slot == 'secondary' and last.bg_heat2_slot == 'support' and last.bg_heat2_locked)
assert(layers[22].colors['236,78,72'] and layers[22].colors['196,146,252'], 'expected danger fill + violet slot track')

-- Support finishes cooling -> outer strip flashes white while inner strip keeps cooling
sup_las.heat.frac, sup_las.heat.locked = 0.0, false
tick()
assert(last.bg_heat_slot == 'secondary' and last.bg_heat2_slot == 'support' and last.bg_heat2_flash > 0.99)
assert(layers[22].colors['250,252,255'], 'expected white ready flash on lane 2')

-- Swapping back to single laser weapon drops back to 1-bar classic mode
local bal_sec = {entity=905, tid='3b60cae4', slot='secondary', rounds=6, capacity=6, mags=4, ammo_type='rounds',
    reload={active=false, phase=0, elapsed=0, speed=1}}
player.loadout = {primary=pri_las, secondary=bal_sec, support=bal_sup}
player.weapon = bal_sec
pri_las.heat.frac = 0.50
tick()
assert(last.bg_heat_count == 1 and last.bg_heat_show and last.bg_heat_slot == 'primary' and not last.bg_heat2_show)
assert(layers[22].colors['196,232,248'], 'expected classic thrust color in single-laser mode')

shutdown()
return 'reload profiles, resume, dual/triple thermal cycles, presets, 240 AA quads and local-only PASS'
