local fade = require('mods/minimal_hud/hud_fade').new()
local cfg = {fade_on=true, fade_idle=25, ads_dim_on=false, ads_dim=45, fade_hold_sg=false}
local state = {idle_ready=true, arc_mode='ballistic'}
local stamina = {active=true, raw=1, frac=1}
local pack, held, items = {}, {}, {}
player.health, player.health_frac = 100, 1
local function step(now, delta)
    fade.step(now, delta or 0.05, player, aim, state, stamina, pack, held, items, #items, cfg)
    return fade.out
end
local function idle()
    fade.reset()
    step(0)
    assert(step(2.49).arc == 1)
    assert(math.abs(step(2.9).arc - 0.625) < 0.0001)
    assert(step(3.31).arc_q == 25 and fade.out.right_q == 25)
end
for _,hz in ipairs({60,120}) do
    fade.reset()
    local changes, last = 0, 100
    for index = 0, 4*hz do
        local out = step(index/hz, 1/hz)
        if out.right_q ~= last then
            assert(out.right_q % 5 == 0 and out.arc_q == out.right_q)
            last, changes = out.right_q, changes+1
        end
    end
    assert(changes <= 9 and last == 25, changes)
end
local function wake(object, field, value)
    idle()
    local old = object[field]
    object[field] = value
    assert(step(3.32).right == 1 and fade.out.right_q == 100, field)
    object[field] = old
    step(3.34)
    assert(step(5.83).arc == 1, field)
end
wake(player,'health_frac',0.995)
assert(step(6.65).arc_q == 25, 'damage must not double the grace period')
rifle.heat = {frac=0}
wake(rifle.heat,'frac',0.01)
rifle.heat = nil
wake(player,'life','downed')
wake(aim,'aiming',true)
wake(aim,'frozen',true)
wake(rifle,'rounds',6)
wake(rifle,'reload',{active=true})
wake(stamina,'raw',0.99)
wake(stamina,'active',false)
wake(state,'stage_active','paused')
wake(state,'arc_mode','reload')
wake(state,'arc_mode','charge')
wake(state,'holding_item',true)
wake(held,'active',true)
state.bg_heat_count = 3
wake(state,'bg_heat_show',true)
wake(state,'bg_heat2_show',true)
for _,busy in ipairs({{kind='jump',cd_left=1,ready=true},{kind='hover',thrust=true,ready=true},
    {kind='warp',heat=1},{kind='shield',sh_recharging=true,ready=true},{kind='shield_hp',fill=0.5},
    {kind='guard_dog',in_use=true}}) do
    idle()
    pack = busy; pack.active = true
    assert(step(3.32).arc == 1, busy.kind)
    pack = {}
end
pack = {kind='deposit',active=true,dep_cnt=2,cd_left=2,heat=10}
wake(pack,'dep_cnt',1)
pack = {kind='guard_dog',active=true,dog_rounds=10}
wake(pack,'dog_rounds',9)
pack = {}
idle()
items[1] = {slug='test',cooling=true}
assert(step(3.32).arc == 1)
step(3.33)
assert(step(7).arc_q == 25)
cfg.fade_hold_sg = true
assert(step(7.1).arc == 1 and step(12).arc == 1)
items = {}
assert(step(0).arc == 1)
cfg.fade_on, cfg.ads_dim_on, aim.aiming = false, true, true
step(1,0.1); step(1.1,0.1)
assert(fade.out.arc == 1 and fade.out.right_q == 45)
state.stage_active = 'reloading'
assert(step(1.11).right_q == 100)
state.stage_active = nil
step(1.2,0.1); step(1.3,0.1)
assert(fade.out.right_q == 45)
player.health_frac = 0.9
assert(step(1.31).right == 1)
player.health_frac, aim.aiming = 1, false

local weapon = require('mods/minimal_hud/weapon_state').new()
local function ready()
    return weapon.evaluate(mission, player, 1, 0.05, false, {}, nil, false, false, false).idle_ready
end
assert(ready())
rifle.rounds = 6
assert(not ready())
rifle.heat, rifle.ammo_type = {value=2,max=100,overheat=100}, 'heat'
assert(ready())
rifle.heat.value = 2.1
assert(not ready())
rifle.heat.value, rifle.heat.locked = 0, true
assert(not ready())
rifle.heat, rifle.ammo_type, rifle.rounds = nil, 'magazine', 7

require('mods/minimal_hud/stamina').new = function() return {step=function() return stamina end,reset=noop} end
local strat = require('mods/minimal_hud/stratagems')
local construct = strat.new
strat.new = function()
    local reader = construct()
    local list = {{slug='guard_dog',show_uses=true,uses=2}}
    reader.update = function() return list,1 end
    return reader
end
HD2Data.backpacks = function() return {{is_local=true,backpack={type='guard_dog',drone={weapon={rounds=20,capacity=20,mags_max=4}}}}} end
player.stims, player.grenades = 3, 4
local watched = {[22]=true,[26]=true,[64]=true,[70]=true,[78]=true,[82]=true,[96]=true}
Gui.canvas = function(spec)
    local panel = canvas(spec)
    if watched[spec.layer] then
        local function record(color)
            panel.peak = math.max(panel.peak, color[4])
            panel.count = panel.count + 1
        end
        function panel:begin() self.peak, self.count = 0, 0 end
        function panel:triangle(_,_,_,_,_,_,color) record(color) end
        function panel:rect(_,_,_,_,color) record(color) end
        function panel:text(_,_,_,style) record(style.color) end
        function panel:image(_,_,_,_,_,style) record(style.color) end
    end
    return panel
end
require('mods/minimal_hud/main')
frames(65)
set('hud_mode',3)
set('fade_on',true); set('fade_idle',0)
frames(48)
local before = {}
for layer in pairs(watched) do
    assert((layers[layer].peak or 0)>0, 'empty layer '..layer)
    before[layer] = layers[layer].draws
end
frames(25)
assert(layers[22].count == 480 and layers[26].count == 66)
for layer in pairs(watched) do
    assert(layers[layer].peak == 0, 'residual alpha '..layer)
    if layer > 26 then assert(layers[layer].draws-before[layer] <= 9, layer) end
    before[layer] = layers[layer].draws
end
frames(200)
for layer in pairs(watched) do if layer>26 then assert(layers[layer].draws==before[layer], layer) end end
aim.aiming = true; frames(1)
for layer in pairs(watched) do assert(layers[layer].peak > 0, layer) end
local arc, bars = layers[22].peak, layers[26].peak
set('ads_dim_on',true); frames(5)
assert(layers[22].peak == arc and math.abs(layers[26].peak - bars*0.45)<1)
aim.aiming = false; frames(3)
assert(layers[26].peak == bars)
set('fade_idle',70); frames(70)
assert(math.abs(layers[26].peak - bars*0.70)<1)
mission.epoch = 2; frames(1)
assert(layers[26].peak == bars and remote == 0)
shutdown()
return 'grace, wake, ADS, heat, pack kinds, 60/120 Hz and seven canvas alpha paths PASS'
