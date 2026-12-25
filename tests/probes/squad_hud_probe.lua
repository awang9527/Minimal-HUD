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
        assert(out.rows[index].tag == 'P'..(slot+1) and module.colors[slot+1])
    end
end
local host = {slot=0,peer='ff',is_local=false,name='Gakki,',stims=2.5,grenades=0}
local mate = {slot=1,peer='bb',is_local=false,name='绝地潜兵',life='downed',alive=false,stims=2,grenades=1}
local dead = {slot=3,peer='cc',is_local=false,name='I jc364 I',life='dead',stims=0,grenades=0}
roster = {dead,mate,host,mate,{slot=2},{slot=4,is_local=false},{slot=-1,is_local=false},false}
poll(15)
local first, second, third = out.rows[1], out.rows[2], out.rows[3]
assert(out.count==3 and first.tag=='G1' and second.tag=='P2' and third.tag=='I4')
assert(first.stim_str=='3' and not first.stim_zero and first.gren_zero and first.gren_str=='0')
assert(second.down and not second.dead and second.status=='' and third.status=='KIA')
assert(not third.stim_zero and not third.gren_zero)
squad.layout(screen,cfg)
assert(out.left==224 and first.top==864 and second.top==798 and third.top==732)
local rects, images, texts = {}, {}, {}
local recorder = {
    rect=function(_,...) rects[#rects+1]={...} end,
    image=function(_,...) images[#images+1]={...} end,
    text=function(_,...) texts[#texts+1]={...} end,
}
local function rgba(color,alpha) return {color[1],color[2],color[3],alpha} end
squad.draw_shapes(recorder,rgba)
squad.draw_icons(recorder,rgba)
squad.draw_text(recorder,rgba)
assert(#rects==21 and rects[10][5][1]==236 and rects[10][5][4]==235 and rects[7][5][4]==38)
assert(#images==4 and images[1][2]==274 and images[4][3]==807.5)
assert(#texts==16 and texts[8][4].color[1]==236 and texts[16][1]=='KIA')
cfg.lang=1
squad.update(HD2Data,15.01,cfg,'cc',false)
assert(first.tag=='I1' and first.status=='阵亡' and second.tag=='G' and third.tag=='P')
mate.name='  george'
squad.update(HD2Data,15.1,cfg,'cc',false)
assert(first.tag=='I1' and second.tag=='G1' and third.tag=='G2')
for index,name in ipairs({'  ', '1abc', '', '#', '  g'}) do
    mate.name=name
    poll(15.1+index/10)
    assert(second.tag==(index==5 and 'G2' or 'P2'))
end
mate.name, mate.stims, mate.grenades = '绝地潜兵', nil, math.huge
poll(15.7)
assert(second.stim_str=='—' and second.gren_str=='—' and not second.stim_zero and not second.gren_zero)
mate.stims, mate.grenades = 0, -1
poll(15.8)
assert(second.stim_zero and second.gren_str=='—')
failed=true
poll(15.95); assert(out.count==3)
poll(16.11); assert(not out.players and out.count==0)
failed=false
roster={dead}; dead.life,dead.alive=nil,false
poll(0); squad.layout(screen,cfg)
images={}; squad.draw_icons(recorder,rgba)
assert(first.dead and #images==0)
for _,size in ipairs({{1280,720},{1920,1080},{2560,1440},{3440,1440}}) do
    cfg.squad_dx,cfg.squad_dy=12,-18
    squad.layout({w=size[1],h=size[2]},cfg)
    assert(out.visible and math.abs(out.left-236*size[2]/1080)<0.001 and math.abs(out.top-846*size[2]/1080)<0.001)
end
cfg.squad_dx,cfg.squad_dy=0,0
squad.layout({w=400,h=1080},cfg)
assert(not out.visible and out.icon_key=='' and out.text_key=='')
local held, hit, view, actor = {}, {}, {forward={x=1,y=0}}, {}
local input={key_down=function(key) return held[key] end,key_pressed=function(key) return hit[key] end}
local function step(now,expected,dt)
    squad.step_map(now,dt or 0.07,actor,view,cfg,input)
    squad.layout(screen,cfg)
    assert(out.map_open==expected,now)
end
held.tab=true; step(1,true); assert(out.exp_t==0.5 and out.left>224 and out.left<326)
held.tab=false; step(1.1,true); assert(out.left==326)
held.tab=true; step(1.2,false); assert(out.left>224 and out.left<326)
held.tab=false; step(1.3,false); assert(out.left==224)
held.tab=true; step(2,true); step(2.3,true)
held.tab=false; step(2.3,false)
cfg.squad_map_key=2
hit.tab=true; step(3,false); hit.tab=nil
hit.m=true; step(3.1,true); hit.m=nil
view.aiming=true; step(3.2,false); view.aiming=false
cfg.squad_map_key=3; step(4,false); assert(out.left==326 and out.exp_t==1)
cfg.squad_map_key=1
local function tap(now) hit.tab=true; step(now,true); hit.tab=nil end
tap(5); view.forward.y=0.1; step(5.1,true); view.forward.y=0.12; step(5.2,false)
for index,key in ipairs({'escape','esc','left ctrl','g'}) do
    tap(6+index); held[key]=true; step(6.1+index,false); held[key]=nil
end
tap(11); step(71,false)
tap(72); actor.life='dead'; step(72.1,false); actor.life=nil
tap(73); squad.reset_map(); step(73.1,false); assert(out.left==224)
held.tab=true; step(74,true); hit.escape=true; step(74.1,false); hit.escape=nil
held.tab=false; step(74.2,false)
tap(75); squad.reset(); assert(not out.map_open and out.exp_t==0 and not out.players)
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
stingray.Keyboard={button_id=function(key) return key end,button=input.key_down,pressed=input.key_pressed}
stingray.GameSession.host=function(current) assert(current==session); return 'cc' end
roster, calls = {mate,dead},0
frames(60)
assert(calls==30 and captured==roster, calls)
local panel, icons = layers[70], layers[64]
assert(panel.labels.P and panel.labels.I1 and layers[26].rects==54)
local draws, icon_draws = panel.draws, icons.draws
mate.health=80; frames(4)
assert(panel.draws==draws and icons.draws==icon_draws, 'steady redraw')
mate.stims=3; frames(4)
assert(panel.draws==draws+1 and icons.draws==icon_draws+1 and panel.labels['3'])
held.tab=true; frames(1); held.tab=false; frames(2)
assert(panel.draws==draws+4 and icons.draws==icon_draws+4 and icons.images.stim.cx==387)
frames(4); assert(panel.draws==draws+4 and icons.draws==icon_draws+4)
held.g=true; frames(3); held.g=false; assert(icons.images.stim.cx==285)
for _,pack in ipairs({{type='warp_pack',heat=20},{type='shield',shield={broken=true}},
    {type='health',health=20,health_max=100},{type='jump_pack',cooldown_left=2},
    {type='hover_pack',fuel=2,fuel_max=3},{type='guard_dog',drone={weapon={capacity=20,rounds=1,mags_max=2}}}}) do
    active_pack=pack; frames(2)
    assert(layers[26].rects==54,pack.type)
end
active_pack=nil
set('cmp_on',false); calls=0; frames(10); assert(calls==5)
roster={}; frames(3); assert(not panel.labels.P and not panel.labels.I1 and not icons.images.stim)
roster={mate}; frames(3); assert(panel.labels.P)
cfg.squad_on=false; set('squad_on',false); calls=0; frames(10)
assert(calls==0 and not panel.labels.P and layers[26].rects==54)
set('cmp_on',true); frames(10)
assert(calls==5 and captured==roster and remote==0 and #errors==0)
shutdown()
return '10 Hz shared snapshots, callsigns, consumables, map follow, 54 rects, dedup and guest isolation PASS'
