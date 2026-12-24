local module = require('mods/minimal_hud/squad_hud')
local squad = module.new()
local out = squad.out
local cfg = {squad_on=false,cmp_on=false,lang=2,arc_radius=52,arc_dy=0}
local calls, failed, roster = 0, false, {}
HD2Data.players = function(detail)
    calls = calls+1
    assert(detail == cfg.squad_on)
    if failed then error('unavailable') end
    return roster
end
local function poll(now) squad.update(HD2Data,now,cfg) end
poll(0)
assert(calls == 0)
cfg.cmp_on = true
poll(0.01)
assert(calls == 1 and out.players == roster)
cfg.squad_on = true
for index = 0,1200 do poll(0.02+index/120) end
assert(calls == 102 and out.players == roster, calls)
cfg.cmp_on = false
for local_slot = 0,3 do
    roster = {}
    for slot = 3,0,-1 do
        roster[#roster+1] = {is_local=slot==local_slot,slot=slot,health_frac=1,life='alive'}
    end
    poll(11+local_slot)
    assert(out.count == 3 and roster[1].slot == 3)
    for index = 1,3 do
        local slot = index <= local_slot and index-1 or index
        assert(out.rows[index].tag == 'P'..(slot+1) and out.rows[index].color == module.colors[slot+1])
    end
end
local laser = {ammo_type='heat',rounds=0,capacity=100,heat={sinks=1,sinks_max=2}}
local gun = {ammo_type='magazine',rounds=5,capacity=20,mags=0,mags_max=5}
local mate = {is_local=false,slot=1,health=25,health_max=100,life='downed',alive=true,loadout={support=laser}}
local dead = {is_local=false,slot=3,life='dead',alive=true,health_frac=1,stims=0}
roster = {dead,mate,mate,{slot=2},{slot=4,is_local=false},{slot=-1,is_local=false},false}
poll(15)
local first, second = out.rows[1], out.rows[2]
assert(out.count == 2 and first.status=='DOWN' and second.status=='KIA')
assert(first.hp == 0.25 and not first.stim and not first.ammo and second.hp==0 and not second.stim)
cfg.lang = 1
poll(15.01)
assert(first.status=='倒地' and second.status=='阵亡')
mate.stims, laser.heat.sinks = 0, 0
poll(15.1)
assert(first.stim and first.ammo)
laser.heat.sinks_max = 0
poll(15.2); assert(not first.ammo)
mate.loadout.primary = gun
poll(15.3); assert(first.ammo)
gun.rounds = 20
poll(15.4); assert(not first.ammo)
gun.mags = 1
poll(15.5); assert(first.ammo)
gun.mags, gun.rounds = nil, nil
poll(15.6); assert(not first.ammo)
mate.loadout.support = {ammo_type='rounds',capacity=10,rounds=2,mags_max=0}
poll(15.7); assert(first.ammo)
failed = true
poll(15.85); assert(out.count==2)
poll(16.01); assert(not out.players and out.count==0)
failed = false
poll(0); assert(out.count==2)
for _,size in ipairs({{1280,720},{1920,1080},{2560,1440},{3440,1440}}) do
    local scr = {w=size[1],h=size[2],scale=1}
    for _,scale in ipairs({0.5,1,2}) do
        local hx = math.min(scr.w/2+156*scale,scr.w-242*scale)
        local hy = math.min(scr.h/2+104*scale,scr.h-172*scale-16)
        squad.layout(scr,hx,hy,scale,nil,cfg)
        assert(out.visible and out.left==hx and out.top==hy+126*scale)
        assert(out.top>hy+117.5*scale+1 and out.top+42*scale<=scr.h and out.left+166*scale<=scr.w)
    end
end
squad.layout(screen,950,414,1,aim,cfg)
assert(out.visible and out.left==24 and out.top==1010)
squad.layout({w=100,h=90},0,0,1,nil,cfg)
assert(not out.visible)
roster = {}; poll(1); assert(out.count==0)

local active_pack
HD2Data.backpacks = function() return {{is_local=true,backpack=active_pack}} end
local captured
local compass = require('mods/minimal_hud/compass')
local construct = compass.new
compass.new = function(...)
    local instance = construct(...)
    instance.step = function(_,_,_,_,players) captured = players end
    return instance
end
local original = Gui.canvas
Gui.canvas = function(spec)
    local panel = original(spec)
    if spec.layer==70 then
        function panel:clear() self.labels={} end
        function panel:text(value) self.labels[value]=true end
    end
    return panel
end
cfg.squad_on = false
require('mods/minimal_hud/main')
frames(1)
cfg.squad_on = true
set('squad_on',true); set('cmp_on',true)
player.weapon, player.stims, player.grenades = nil,nil,nil
roster, calls = {mate,dead},0
frames(60)
assert(calls==30 and captured==roster, calls)
local panel = layers[70]
assert(panel.labels.P2 and panel.labels.P4 and layers[26].rects==48)
local draws = panel.draws
mate.health=80; frames(4)
assert(panel.draws==draws, 'HP-only text redraw')
mate.life='alive'; frames(4)
assert(panel.draws==draws+1 and panel.labels.P2)
for _,pack in ipairs({{type='warp_pack',heat=20},{type='shield',shield={broken=true}},
    {type='health',health=20,health_max=100},{type='jump_pack',cooldown_left=2},
    {type='hover_pack',fuel=2,fuel_max=3},{type='guard_dog',drone={weapon={capacity=20,rounds=1,mags_max=2}}}}) do
    active_pack=pack; frames(2)
    assert(layers[26].rects==48,pack.type)
end
active_pack=nil
set('cmp_on',false); calls=0; frames(10); assert(calls==5)
roster={}; frames(3); assert(not panel.labels.P2 and not panel.labels.P4)
roster={mate}; frames(3); assert(panel.labels.P2)
cfg.squad_on=false; set('squad_on',false); calls=0; frames(10)
assert(calls==0 and not panel.labels.P2 and layers[26].rects==48)
set('cmp_on',true); frames(10)
assert(calls==5 and captured==roster and remote==0 and #errors==0)
shutdown()
return '10 Hz shared snapshots, all slots, alerts, fallback, 48 rects, text dedup and guest isolation PASS'
