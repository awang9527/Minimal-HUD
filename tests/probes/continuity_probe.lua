local module = require('mods/minimal_hud/weapon_state')
local make, last, weapon, evaluating = module.new
module.new = function()
    weapon=make()
    local evaluate=weapon.evaluate
    weapon.evaluate=function(...)
        evaluating=true
        last=evaluate(...)
        evaluating=false
        return last
    end
    return weapon
end
local list, unavailable, calls = games.objects_owned_by, false, 0
games.objects_owned_by=function(...)
    if evaluating then
        calls=calls+1
        if unavailable then return nil end
    end
    return list(...)
end
local active=equip('8583e435','primary',31,1)
active.jkcsuw=false
player.loadout.primary.held=true
require('mods/minimal_hud/main')
frames(1)
for _,option in ipairs({'bl_on','cmp_on','fld_on','veh_on','mech_on','tgt_on','pickup_on','tether_on'}) do set(option,false) end
local function expect(label,count,icon,extra)
    for frame=1,count do
        frames(1);check(label,icon,extra)
    end
end
frames(62);expect('idle',30,'mode_auto')
active.if5_pz=3;frames(4);expect('switch without shot',5,'mode_burst')
active.if5_pz=nil;expect('missing fire field',6,'mode_burst')
active.if5_pz=2;frames(4);expect('new mode',4,'mode_semi')
active.n5jmvf=nil;expect('missing carry',5,'mode_semi');active.n5jmvf=0
frames(7);active.g5g7b9d=nil;expect('missing owner',5,'mode_semi');active.g5g7b9d='aa'
frames(7);active.n5jmvf=1;expect('confirmed held',18,'mode_semi');active.n5jmvf=0
frames(8);player.backpack={entity=72,count=3,max=4};frames(12)
local initial=calls
for frame=1,300 do
    local phase=frame%60
    local reload=phase>=40
    player.weapon.rounds=15-math.floor(math.min(phase,39)/3)
    active.hhrfiqc=player.weapon.rounds
    active.jkcsuw=not reload
    player.weapon.reload={active=reload,elapsed=reload and (phase-40)*0.05 or 0,speed=1,phase=0}
    active.if5_pz=2
    if phase%9>=6 then active.if5_pz=nil end
    active.n5jmvf=0
    if phase==39 or phase==40 then active.n5jmvf=nil end
    if phase==20 then player.backpack.entity=player.backpack.entity+1 end
    expect('combat',1,'mode_semi')
    if last.tid~='8583e435' or (reload and last.arc_mode~='reload') then failures[#failures+1]='reload identity' end
end
local enumerations=calls-initial
assert(original or enumerations<=35,'unexpected enumeration rate '..enumerations)
player.backpack=nil;active.if5_pz=1;frames(9)
while mission.now+0.051 < weapon.get_wm().refresh do frames(1) end
unavailable=true;expect('list gap',5,'mode_auto');unavailable=false;frames(12)
active.if5_pz=nil;frames(22);check('expired','ui_bullet')
active.if5_pz=3;frames(6);check('recovered','mode_burst')
active.g5g7b9d='bb';frames(4);check('foreign owner','ui_bullet')
active.g5g7b9d='aa';frames(8);check('local again','mode_burst')
active=equip('8583e435','primary',33,nil);expect('switch entity',5,'ui_bullet')
active.if5_pz=1;frames(5);check('same type new weapon','mode_auto')
active.if5_pz=nil;mission.epoch=mission.epoch+1;frames(62);check('new epoch','ui_bullet')
active=equip('7bfb2e06','support',88,2);frames(6);active.ozvglfc=nil;active.if5_pz=1;frames(4)
expect('independent ammo',2,'mode_auto','mode_aphet')
active.ozvglfc=4;frames(5);check('ammo changed','mode_auto','mode_flak')
active=equip('26acc614','support',89,5);frames(5);active.if5_pz=nil;frames(4);check('no stale rail safety','ui_bullet')
assert(remote==0 and #errors==0)
mission.in_mission=false;frames(1);shutdown()
local categories,summary={},{}
for _,failure in ipairs(failures) do
    local key=failure:match('^(.-) expected') or failure
    categories[key]=(categories[key] or 0)+1
end
for label,count in pairs(categories) do summary[#summary+1]=label..'='..count end
local report=checks..' continuity checks; '..enumerations..' lists; '..#failures..' failures '..table.concat(summary,', ')
assert(original or #failures==0,report)
return report
