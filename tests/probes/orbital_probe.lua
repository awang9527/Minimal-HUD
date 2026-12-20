local samples = {
    {92,1560416221,'OrbitalShot','ddd','orbital_airburst_strike','轨道空爆攻击','Orbital Airburst'},
    {130,3523620028,'OrbitalShell','ddw','orbital_precision_strike','轨道精准打击','Orbital Precision'},
    {137,3108516875,'OrbitalBarrage','dswwass','orbital_380mm_he_barrage','轨道380MM火力网','Orbital 380MM'},
    {151,1063322614,'OrbitalStrike','ddsads','orbital_120mm_he_barrage','轨道120MM火力网','Orbital 120MM'},
    {4,2084654169,'OrbitalGatlingBarrage','dsaww','orbital_gatling_barrage','轨道加特林火力网','Orbital Gatling'},
    {5,1695682779,'OrbitalIlluminationFlare','ddaa','orbital_illumination_flare','轨道照明弹','Orbital Flare'},
    {23,3279813377,'OrbitalWalkingBarrage','dsdsds','orbital_walking_barrage','轨道游走火力网','Orbital Walking'},
    {37,1280711447,'OrbitalStun','ddas','orbital_ems_strike','轨道电磁冲击','Orbital EMS'},
    {44,3193297673,'OrbitalGas','ddsd','orbital_gas_strike','轨道毒气攻击','Orbital Gas'},
    {63,2744472229,'OrbitalRailcannon','dwssd','orbital_railcannon_strike','轨道磁轨炮打击','Orbital Railcannon'},
    {68,3796132384,'OrbitalWalkingBarrageSmoke','ddawds','orbital_walking_barrage_smoke','轨道游走烟雾火力网','Walking Smoke'},
    {83,3713568312,'OrbitalSmoke','ddsw','orbital_smoke_strike','轨道烟雾攻击','Orbital Smoke'},
    {117,2902516083,'OrbitalNapalmBarrage','ddsadw','orbital_napalm_barrage','轨道凝固汽油弹','Orbital Napalm'},
    {118,970450596,'OrbitalLaser','dswds','orbital_laser','轨道激光炮','Orbital Laser'},
    {159,4267557474,'OrbitalConfetti','dsswwssww','orbital_confetti','轨道彩纸秀','Orbital Confetti'},
    {31,2985177386,'SEAF_Gun','dwws','seaf_artillery','SEAF火炮','SEAF Artillery'},
    {6,2232989803,'LaserGuidedMissileLauncher','sawsd','commando','突击兵火箭筒','Commando'},
    {84,3923676543,'FafMissileLauncher','sswss','spear','飞矛','Spear'},
    {98,1337271929,'MiniMissile','swdss','solo_silo','单兵发射井','Solo Silo'},
    {73,623391597,'TurretMachinegun','swda','gatling_sentry','加特林哨戒炮','Gatling Sentry'},
    {133,4239785897,'TurretMachinegunGPMG','swddw','machine_gun_sentry','机枪哨戒炮','Machine Gun Sentry'},
    {81,1503060624,'DropoffBugPlug','awsdss','hive_breaker_drill','破巢钻机','Hive Breaker Drill'},
    {71,1426041086,'TCS03Thumper','wswsws','tectonic_drill','构造钻机','Tectonic Drill'},
    {85,3928947721,'CyborgCarryData','sssssww','sssd_delivery','运送超级固态硬盘','SSSD Delivery'},
    {88,2319566343,'CarryData','sssww','sssd_delivery','运送超级固态硬盘','SSSD Delivery'},
}
local directions = {w='up',s='down',a='left',d='right'}
local function arrows(sequence)
    local result = {}
    for key in sequence:gmatch('.') do result[#result+1] = directions[key] end
    return result
end
local catalog, loadout, keys, labels = {}, {}, {}, {}
HD2Data.stratagem_catalog = function() return catalog end
HD2Data.stratagems = function() return {{is_local=true,stratagems=loadout}} end
stingray.Keyboard = {button_index=function(key) return key end, button=function(key) return keys[key] end}
local tracker = require('mods/minimal_hud/stratagems').new()
local checks = 0
local function expect(value, label)
    assert(value, label)
    checks = checks + 1
end
local function mapped(kind, game_id, name, definition, expected)
    loadout = {{type=kind, id=game_id, name=name, loadout=true, ready=true}}
    catalog[kind] = definition
    local items, count = tracker.update(HD2Data, mission, mission.now, true, false)
    expect(count == 1 and items[1].slug == expected, tostring(name)..' '..tostring(kind)..' expected '..expected..' got '..tostring(items[1].slug))
end
for index, sample in ipairs(samples) do
    local kind, game_id, name, sequence, slug = unpack(sample)
    local shifted = 800 + index
    mapped(kind,nil,nil,nil,slug)
    mapped(shifted,nil,name,nil,slug)
    mapped(shifted,nil,nil,{name=name},slug)
    mapped(shifted,nil,nil,{code=arrows(sequence)},slug)
    mapped(shifted,game_id,'EagleAirstrike',{code=arrows('ddw')},slug)
    mapped(shifted,nil,nil,{id=tostring(game_id)},slug)
    if game_id > 2147483647 then mapped(shifted,game_id-4294967296,nil,nil,slug) end
end
mapped(92,nil,'OrbitalShell',{code=arrows('ddd')},'orbital_airburst_strike')
mapped(92,nil,'OrbitalShell',{code={'right',99,'right','right'}},'orbital_precision_strike')
mapped(922,nil,nil,{code={'right',99,'right','right'}},'_unknown')
mapped(923,nil,'TurretMachinegun',{code=arrows('swddw')},'machine_gun_sentry')
mapped(924,nil,'TurretLaserCannon',{code=arrows('ddsads')},'laser_sentry')
mapped(925,nil,'OrbitalShell',{code=arrows('wdd')},'orbital_precision_strike')
mapped(926,3108516875,'AmmoRack',{id=1063322614},'orbital_380mm_he_barrage')
mission.epoch = mission.epoch + 1
catalog = {}
mapped(926,nil,nil,nil,'_unknown')
mapped(926,nil,nil,{code=arrows('dswwass')},'orbital_380mm_he_barrage')
local function load(samples_start)
    loadout = {}
    for index=samples_start,math.min(samples_start+3,#samples) do
        local kind, game_id, name, sequence = unpack(samples[index])
        catalog[kind] = {id=game_id,name=name,code=arrows(sequence)}
        loadout[#loadout+1] = {type=kind,name=name,ready=true,uses=3,loadout=true}
    end
end
load(1)
require('mods/minimal_hud/main')
frames(1)
for _, option in ipairs({'bl_on','cmp_on','fld_on','veh_on','mech_on','tgt_on','pickup_on','tether_on'}) do set(option,false) end
frames(65)
local icons, numbers = layers[82], layers[70]
local clear = numbers.clear
function numbers:clear() clear(self); labels={} end
function numbers:text(label) labels[label]=true end
for start=1,#samples,4 do
    load(start)
    frames(2)
    for offset, item in ipairs(loadout) do
        local sample = samples[start + offset - 1]
        local slug = sample[5]
        expect(icons.images[slug], 'ready '..slug)
        item.ready,item.cooldown_base,item.cooldown_left = false,20,10
        frames(1)
        expect(icons.images[slug..'_s8'] and not icons.images[slug..'_s9'],'cooldown '..slug)
        item.ready,item.cooldown_left = true,0
        frames(1)
        expect(not icons.images[slug..'_s1'],'restored '..slug)
        for language=1,2 do
            set('lang', language)
            player.weapon=rifle
            keys['left ctrl']=true
            frames(1)
            for _, key in ipairs(catalog[item.type].code) do
                keys[key]=true; frames(1); keys[key]=false; frames(1)
            end
            keys['left ctrl']=false
            player.weapon={slot='held_item',entity=8000+item.type}
            frames(1)
            expect(layers[64].images[slug] and labels[sample[5+language]],'held '..sample[5+language])
        end
    end
end
mission.in_mission=false; frames(1); shutdown()
assert(#errors == 0 and remote == 0)
return checks..' checks: 15 orbitals + 10 adjacent, game ID/type/name/sequence + cooldown + held ZH/EN PASS'
