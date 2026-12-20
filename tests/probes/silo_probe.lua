local module = require('mods/minimal_hud/weapon_state')
local construct, reader, last = module.new
module.new = function()
    reader = construct()
    local evaluate = reader.evaluate
    reader.evaluate = function(...)
        last = evaluate(...)
        return last
    end
    return reader
end
local base_canvas = Gui.canvas
Gui.canvas = function(spec)
    local panel = base_canvas(spec)
    if spec.layer == 70 or spec.layer == 22 then
        local clear = panel.clear
        function panel:clear()
            clear(self)
            self.numbers, self.visible, self.total = {}, 0, 0
        end
        function panel:text(value) self.numbers[value] = true end
        function panel:triangle(left)
            self.total = self.total + 1
            if left ~= 0 then self.visible = self.visible + 1 end
        end
        panel:clear()
    end
    return panel
end
games.game_object_type = function(_, object_id) return objects[object_id].name end
local silo = {name=assert(names['913cc553']), g5g7b9d='aa', n5jmvf=0, dvpupm=32767}
local detonator = {name=assert(names['6b2c3bed']), g5g7b9d='aa', n5jmvf=0, dvpupm=32767, ozvglfc=80}
local eat = {name=assert(names['603f3825']), g5g7b9d='aa', n5jmvf=0, dvpupm=32767, hhrfiqc=0, q6nx6da=true}
local function hold(slot, entity, rounds, capacity)
    player.weapon = {slot=slot, entity=entity, rounds=rounds, capacity=capacity}
    player.loadout, player.weapons = {}, {}
end
local function expect_silo(label, english, hidden)
    local rounds, capacity = player.weapon.rounds, player.weapon.capacity
    frames(1)
    assert(last.tid == '913cc553', label..' '..tostring(reader.get_wm().reason or last.tid))
    assert(last.visible and not last.holding_item and not last.show_mags and last.alert == 'normal', label)
    assert(last.arc_mode == 'ballistic' and last.arc_frac == 1 and last.cells_total == 1 and last.cells_filled == 1, label)
    assert(layers[22].total == 172 and layers[22].visible == (hidden and 0 or 128), label..' arc')
    assert(last.rounds_str == '1' and layers[70].numbers['1'] and not layers[70].numbers['0'], label..' count')
    assert(layers[64].images.solo_silo and not drawn_labels['—'], label..' icon')
    assert(drawn_labels[english and 'Solo Silo Launcher' or '导弹井发射器'], label..' caption')
    assert(player.weapon.rounds == rounds and player.weapon.capacity == capacity, label..' modified inputs')
    checks = checks + 1
end
local function reject_silo(label)
    frames(5)
    assert(last.tid ~= '913cc553' and not layers[64].images.solo_silo and not drawn_labels['导弹井发射器'], label)
    checks = checks + 1
end
objects = {[32]=silo}
hold('support', 81007, 0, 1)
require('mods/minimal_hud/main')
frames(1)
for _, key in ipairs({'bl_on','cmp_on','fld_on','veh_on','mech_on','tgt_on','pickup_on','tether_on'}) do set(key,false) end
frames(65)
expect_silo('support')
hold('slot_20', 81007, 0, 6)
expect_silo('belt 20 zero')
hold('slot_1c', 81007)
expect_silo('belt 1c missing ammo')
set('scale', 70); set('lang', 2)
expect_silo('small English', true)
set('arc_show', false)
expect_silo('arc disabled', true, true)
set('arc_show', true); set('scale', 140); set('lang', 1)
expect_silo('large Chinese')
set('scale', 100)
objects[33] = eat
hold('support', 81008, 0, 1)
reject_silo('stowed remote with empty launcher')
assert(last.rounds_str == '0' and layers[70].numbers['0'], 'empty launcher counter')
hold('slot_20', 81007, 0, 6)
expect_silo('back from launcher')
objects = {[32]=detonator}
hold('slot_1c', 81009)
frames(1)
assert(layers[64].images.mode_deploy and drawn_labels['部署'] and not layers[64].images.solo_silo, 'C4 deploy')
detonator.ozvglfc = 336
frames(4)
assert(layers[64].images.mode_detonate and drawn_labels['引爆'], 'C4 detonate')
objects = {[32]=silo}
hold('slot_20', 81007, 0, 6)
expect_silo('back from C4')
silo.g5g7b9d = 'ff'; reject_silo('another owner')
silo.g5g7b9d, silo.dvpupm = 'aa', 2; reject_silo('dropped')
silo.dvpupm = nil; reject_silo('unknown floor')
silo.dvpupm, silo.n5jmvf = 32767, 1; reject_silo('not carried')
silo.n5jmvf = 0
hold('support', 81011, 0, 8); reject_silo('empty multi-round weapon')
hold('slot_20', 81007, 0, 6); player.weapon.ammo_type = 'heat'; reject_silo('heat weapon')
hold('primary', 81012, 0, 1); reject_silo('empty primary')
games.game_object_type = nil
mission.epoch = mission.epoch + 1
frames(65)
hold('slot_1c', 81007, 0, 6)
expect_silo('legacy belt after primary')
hold('support', 81007, 0, 1)
expect_silo('legacy support')
objects[44] = detonator
hold('slot_1c', 81007)
reject_silo('ambiguous remotes without hand match')
local hand = {x=1, y=3, z=1}
local avatar, model = {}, {position=hand}
stingray.IdString64 = {from_hex=function(value) return value end}
stingray.World = {units_by_resource=function(_, resource)
    if resource == '4d1c334d294dfa97' then return {avatar} end
    if resource == '2df871f15eaf91d9' then return {model} end
    return {}
end}
stingray.Unit = {
    alive=function() return true end,
    num_scene_graph_items=function() return 3 end,
    has_node=function(unit, node) return unit == avatar and node == 'attach_hand_r' end,
    node=function() return 2 end,
    world_position=function(unit, node)
        if unit == avatar then return node == 2 and hand or player.position end
        return unit.position
    end
}
frames(8)
expect_silo('ambiguous remotes with hand match')
model.position = {x=2, y=3, z=1}
reject_silo('remote leaves hand')
assert(remote == 0 and #errors == 0)
shutdown()
return 'Solo Silo '..checks..' HUD checks + C4 switch + local-only PASS'
