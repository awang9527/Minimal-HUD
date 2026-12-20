local strafe, strike = 'eagle_strafing_run', 'eagle_airstrike'
local gun_code = {'up','right','right'}
local bomb_code = {'up','right','down','right'}
local catalog, loadout, keys, labels = {}, {}, {}, {}
local checks, failed = 0, {}
local function expect(condition, name)
    checks = checks + 1
    if not condition then failed[#failed+1] = name end
end
HD2Data.stratagem_catalog = function() return catalog end
HD2Data.stratagems = function() return {{is_local=true,stratagems=loadout}} end
stingray.Keyboard = {button_index=function(key) return key end, button=function(key) return keys[key] end}
local function slot(kind, name)
    return {type=kind, name=name, ready=true, uses=3, loadout=true}
end
local tracker = require('mods/minimal_hud/stratagems').new()
local function mapped(kind, name, definition, wanted, label)
    loadout = {slot(kind, name)}
    catalog[kind] = definition
    local items, count = tracker.update(HD2Data, mission, mission.now, true, false)
    expect(count==1 and items[1].slug==wanted, label)
end
for _,kind in ipairs({33,38,53,109}) do mapped(kind,nil,nil,strafe,'type '..kind) end
for _,kind in ipairs({19,79,113}) do mapped(kind,nil,nil,strike,'type '..kind) end
mapped(900,'EagleCAS',nil,strafe,'name only')
mapped(901,nil,{name='EagleCAS'},strafe,'catalog only')
mapped(902,'EagleStrafe',nil,strafe,'strafe alias')
mapped(903,'EagleFlyBy',nil,strafe,'flyby alias')
mapped(904,'EagleAirstrike',nil,strike,'airstrike alias')
mapped(905,nil,{code=gun_code},strafe,'gun code')
mapped(906,nil,{code=bomb_code},strike,'bomb code')
mapped(907,'EagleAirstrike',{code=gun_code},strafe,'conflicting gun code')
mapped(908,'EagleCAS',{code=bomb_code},strike,'conflicting bomb code')
mapped(909,'EagleAirstrike',{code={'up','right',99,'right'}},strike,'malformed code')
mapped(910,'EagleAirstrikeNapalm',nil,'eagle_napalm_airstrike','napalm')
mapped(911,'EagleAirstrikeSmoke',nil,'eagle_smoke_strike','smoke')
mapped(912,'EagleClusterbombs',nil,'eagle_cluster_bomb','cluster')
mapped(913,'EagleBomb',nil,'eagle_500kg_bomb','500kg')
local gun, bomb = slot(33,'EagleCAS'), slot(19,'EagleAirstrike')
catalog = {[33]={name=gun.name,code=gun_code},[19]={name=bomb.name,code=bomb_code}}
loadout = {gun,bomb}
require('mods/minimal_hud/main')
frames(1)
for _,option in ipairs({'bl_on','cmp_on','fld_on','veh_on','mech_on','tgt_on','pickup_on','tether_on'}) do set(option,false) end
frames(60)
local icons = layers[82]
expect(icons.images[strafe] and icons.images[strike] and icons.images[strafe].cx < icons.images[strike].cx,'both equipped')
gun.ready,gun.cooldown_base,gun.cooldown_left=false,20,10
frames(1)
expect(icons.images[strafe..'_s8'] and not icons.images[strafe..'_s9'] and not icons.images[strike..'_s1'],'cooldown slices')
gun.cooldown_left,gun.uses=0,0
frames(1)
expect(icons.images[strafe] and icons.images[strafe].alpha < icons.images[strike].alpha,'exhausted')
gun.ready,gun.uses=true,3
local numbers = layers[70]
local clear = numbers.clear
function numbers:clear() clear(self); labels={} end
function numbers:text(label) labels[label]=true end
local function dial(code, expected, title)
    player.weapon=rifle
    keys['left ctrl']=true
    frames(1)
    for _,key in ipairs(code) do
        keys[key]=true; frames(1); keys[key]=false; frames(1)
    end
    keys['left ctrl']=false
    player.weapon={slot='held_item',entity=102}
    frames(1)
    expect(layers[64].images[expected] and labels[title],title)
end
dial(gun_code,strafe,'飞鹰机枪扫射')
dial(bomb_code,strike,'飞鹰空袭')
set('lang',2)
dial(gun_code,strafe,'Eagle Strafing Run')
dial(bomb_code,strike,'Eagle Airstrike')
mission.in_mission=false; frames(1); shutdown()
assert(#errors==0 and remote==0)
local report=checks..' Eagle checks; '..#failed..' failures: '..table.concat(failed,', ')
assert(original or #failed==0,report)
return report
