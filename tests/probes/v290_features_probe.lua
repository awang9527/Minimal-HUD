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
        function panel:begin() self.count, self.visible = 0, 0 end
        function panel:triangle(left)
            self.count = self.count + 1
            if left ~= 0 then self.visible = self.visible + 1 end
        end
    elseif spec.layer == 70 then
        function panel:begin() self.labels = {} end
        function panel:text(value) self.labels[value] = true end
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
assert(presets.apply(4, {set=function() return not presets.apply(2, {}, prefix, assign) end}, prefix, assign))
assert(local_values.pickup_on)
for _, choice in ipairs({3,4,2}) do
    set('preset', choice)
    assert(selected[prefix..'pickup_on'] == (choice == 4) and selected[prefix..'cmp_on'] == (choice ~= 2))
end
frames(65)
local function tick(count)
    for index = 1, count or 1 do
        frames(1)
        assert(layers[22].count == 232, 'triangle count '..tostring(layers[22].count))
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
delayed_id.reload.active, delayed_id.reload.phase = false, 1
tick(); assert(last.stage_active == 'paused')
delayed_id.tid = '6b47e064'
tick(); assert(not last.stage_active)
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
ac.reload.active, ac.rounds, ac.reload.phase = false, 10, 0
tick()
assert(not last.stage_active)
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
rifle_reload.reload.active, rifle_reload.reload.phase = false, 2
tick()
assert(last.stage_idx == 2 and last.stage_active == 'paused')
rifle_reload.reload.phase, rifle_reload.rounds = 0, 45
tick(); assert(not last.stage_active)
for _, kind in ipairs({'death','epoch'}) do
    local unseen = gun('b2bfd847',0,1)
    unseen.reload.active, unseen.reload.phase = false, 1
    tick(); assert(last.stage_active == 'paused')
    unseen.reload.phase = 0
    if kind == 'death' then player.life = 'dead'; frames(1); player.life = 'alive'
    else mission.epoch = mission.epoch + 1 end
    frames(65); assert(not last.stage_active, kind)
end
local shotgun = gun(nil,1,9,'primary','rounds')
tick(); assert(#last.stage_marks == 6 and last.stage_marks[1] == .125)
shotgun.rounds, shotgun.reload.active, shotgun.reload.phase = 2, false, 1
tick(3); assert(not last.stage_active and last.arc_mode == 'ballistic')
shotgun.reload.active = true
tick(); assert(last.stage_saved_frac == .125 and last.arc_frac == .125)
shotgun.rounds, shotgun.reload.active, shotgun.reload.phase = 9, false, 0
tick(); assert(not last.stage_active)
local laser = gun('42a6b5ba',0,1,'primary','heat')
laser.heat = {frac=.88,locked=false,warn=.7}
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
tick(); assert(last.bg_heat_flash > .99 and layers[22].visible == 48)
tick(20); assert(not last.bg_heat_show and remote == 0)
shutdown()
return 'reload profiles, resume, thermal cycles, presets, 116 quads and local-only PASS'
