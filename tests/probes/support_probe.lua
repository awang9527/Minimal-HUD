local module = require('mods/minimal_hud/weapon_state')
local construct, reader, last, probing = module.new
module.new = function()
    reader = construct()
    local evaluate = reader.evaluate
    reader.evaluate = function(...)
        probing = true
        last = evaluate(...)
        probing = false
        return last
    end
    return reader
end
local list, is_type = games.objects_owned_by, games.game_object_is_type
local lists, probes, peak, reads = 0, 0, 0, 0
games.objects_owned_by = function(...)
    if probing then lists = lists + 1 end
    return list(...)
end
games.game_object_is_type = function(...)
    if probing then probes = probes + 1 end
    return is_type(...)
end
local field = games.game_object_field
games.game_object_field = function(session_id, object_id, key)
    if probing and key == 'ozvglfc' then reads = reads + 1 end
    return field(session_id, object_id, key)
end
local function direct(_, object_id) return objects[object_id].name end
games.game_object_type = direct
local function item(tid, rounds, options)
    return {name=assert(names[tid]),g5g7b9d='aa',n5jmvf=0,dvpupm=32767,jkcsuw=false,
            if5_pz=2,ozvglfc=options,hhrfiqc=rounds,q6nx6da=true}
end
local primary = item('8583e435', 45, 0)
primary.if5_pz = 1
local secondary = item('3e51c09b', 15, 0)
local launcher = item('b2bfd847', 1, 4)
local remote_unit = item('6b2c3bed', nil, 80)
local pack = {name='g5hky2c',g5g7b9d='aa',n5jmvf=0}
local function hold(slot, entity, rounds, capacity, ammo_type)
    player.weapon = {slot=slot,entity=entity,rounds=rounds,capacity=capacity,ammo_type=ammo_type}
    for _, entry in pairs(player.loadout) do entry.held=false end
    if slot == 'primary' or slot == 'secondary' or slot == 'support' then
        player.loadout[slot] = {slot=slot,entity=entity,held=true,rounds=rounds,capacity=capacity,ammo_type=ammo_type}
        player.weapons[slot] = entity
    end
end
local function tick()
    local start = probes
    frames(1)
    peak = math.max(peak, probes - start)
end
local function expect(label, icon, text)
    tick()
    local before = #failures
    check(label,icon)
    if #failures > before then
        failures[#failures] = failures[#failures]..' ('..tostring(reader.get_wm().reason or last.tid)..')'
    elseif text and not drawn_labels[text] then
        failures[#failures+1] = label..' missing '..text
    end
end
local function no_mode(label)
    tick()
    checks = checks+1
    for slug in pairs(layers[64].images) do
        if slug:match('^mode_') then failures[#failures+1] = label..' guessed '..slug end
    end
end
local function belt(slot) hold(slot or 'slot_1c',81004) end
local function rifle_up() hold('primary',81001,45,45,'magazine') end
local function launcher_up() hold('support',81003,1,1,'rounds') end
objects = {[31]=primary,[32]=secondary,[33]=launcher,[45]=remote_unit,[46]=pack}
player.loadout, player.weapons = {}, {}
player.backpack = {entity=81005,count=6,max=6}
launcher_up(); hold('secondary',81002,15,15,'magazine'); rifle_up()
require('mods/minimal_hud/main'); frames(1)
for _, key in ipairs({'bl_on','cmp_on','fld_on','veh_on','mech_on','tgt_on','pickup_on','tether_on'}) do set(key,false) end
frames(65); expect('primary','mode_auto','全自动')
belt(); expect('belt 1c full inventory','mode_deploy','部署')
frames(14); expect('belt idle no shot','mode_deploy','部署')
rifle_up(); expect('stow C4','mode_auto','全自动')
remote_unit.ozvglfc=336
belt(); expect('return in detonate','mode_detonate','引爆')
hold('held_item',81007); no_mode('grenade')
player.backpack.count=0
belt('slot_20'); expect('belt 20 empty pack','mode_detonate','引爆')
remote_unit.ozvglfc=80; frames(3); expect('switch without shot','mode_deploy','部署')
hold('secondary',81002,15,15,'magazine'); expect('sidearm','mode_semi','半自动')
hold('slot_20',81004,1,1,'rounds'); expect('equal rounds on launcher','mode_deploy','部署')
remote_unit.ip47m3=1; remote_unit.x97c5fa=0
launcher_up(); expect('GR8 with stored C4','mode_he','高爆')
launcher.ozvglfc=0; belt(); expect('belt to support setup','mode_deploy','部署')
launcher_up(); expect('GR8 fresh sample','mode_heat','破甲')
remote_unit.ip47m3=nil
hold('held_item',81007); tick(); hold('support',81003,nil,1,'rounds')
expect('GR8 before ammo arrives','mode_heat','破甲')
player.loadout.support.held=false; belt('slot_20'); expect('C4 after partial ammo','mode_deploy','部署')
player.backpack=nil; objects[33],objects[46]=nil,nil
hold('support',81010,1,1,'rounds'); no_mode('do not use stowed C4 during pickup')
objects[33]=launcher; expect('GR8 pickup','mode_heat','破甲')
objects[33],objects[45],objects[77]=nil,nil,remote_unit
remote_unit.jkcsuw=true
hold('support',81006,nil,nil,'rounds'); expect('support without magazine','mode_deploy','部署')
rifle_up(); tick(); remote_unit.ozvglfc=336
hold('support',81006,1,1,'rounds'); expect('support single charge','mode_detonate','引爆')
remote_unit.jkcsuw=false
player.backpack={entity=81005,count=4,max=6}; objects[46]=pack
hold('slot_1c',81004,4,6,'rounds'); player.weapon.backpack_fed=true
expect('pack-fed count independent from mode','mode_detonate','引爆')
player.backpack=nil
objects={[45]=remote_unit}
hold('held_item',81007); tick(); belt(); expect('only C4','mode_detonate','引爆')
set('lang',2); set('scale',70); expect('small English','mode_detonate','DETONATE')
remote_unit.ozvglfc=80; set('scale',140); frames(3); expect('large English','mode_deploy','DEPLOY')
set('lang',1); set('scale',100)
hold('held_item',81007); tick(); remote_unit.ozvglfc=nil
belt(); no_mode('missing selector on re-equip')
remote_unit.ozvglfc=336; expect('selector arrives next frame','mode_detonate','引爆')
remote_unit.ozvglfc=nil; frames(3); no_mode('selector lost while held')
remote_unit.ozvglfc=80; frames(2); expect('selector restored','mode_deploy','部署')
remote_unit.ozvglfc=592; frames(3); no_mode('invalid option is not deploy')
remote_unit.ozvglfc=336
hold('support',81004,1,1,'rounds'); tick(); belt(); player.loadout.support.held=true
expect('verified support alias on belt','mode_detonate','引爆')
player.loadout.support.held=false; no_mode('conflicting support alias')
player.weapons.support=nil; player.loadout.support=nil
hold('held_item',81007); tick(); remote_unit.n5jmvf=nil; belt(); no_mode('missing carry')
remote_unit.n5jmvf=0; expect('carry arrives next frame','mode_detonate','引爆')
hold('held_item',81007); tick(); remote_unit.g5g7b9d='bb'; belt(); no_mode('foreign detonator')
remote_unit.g5g7b9d='aa'; remote_unit.dvpupm=19; hold('slot_20',81008); no_mode('dropped detonator')
remote_unit.dvpupm=32767; objects[54]=item('6b2c3bed',nil,80); belt(); no_mode('two local C4')
objects[54].g5g7b9d='bb'; expect('one local C4','mode_detonate','引爆')
objects[54],objects[45]=nil,nil; objects[31]=primary
hold('slot_20',81008); no_mode('no C4 cannot steal primary')
objects[78]=remote_unit; expect('newly received C4','mode_detonate','引爆')
objects[78]=primary; objects[31]=nil; rifle_up(); expect('reused object id','mode_auto','全自动')
objects[78]=remote_unit; belt(); expect('reused for C4','mode_detonate','引爆')
hold('held_item',81007); tick(); objects[78]=nil; objects[91]={name='un6y1d'}
belt(); no_mode('placeholder while equipping')
objects[91]=remote_unit; expect('placeholder becomes C4','mode_detonate','引爆')
objects[91]=nil
objects[31]=primary
objects[78]=nil; objects[33]=launcher
hold('support',81003,1,1,'rounds'); player.loadout.support.held=false; no_mode('loadout during draw')
player.loadout.support.held=true; expect('support loadout ready','mode_heat','破甲')
hold('support',81009,1,1,'rounds'); launcher.ozvglfc=nil; no_mode('GR8 missing selector')
launcher.ozvglfc=4; expect('GR8 selector ready','mode_he','高爆')
objects[33]=nil; objects[45]=remote_unit; remote_unit.ozvglfc=80
local schema = schemas[remote_unit.name]
local partial = {fields={}}
for _, row in pairs(schema.fields) do
    if row.id~='31f86165' then partial.fields[#partial.fields+1]=row end
end
schemas[remote_unit.name]=partial; mission.epoch=mission.epoch+1
rifle_up(); frames(65); belt(); no_mode('partial schema')
schemas[remote_unit.name]=schema; expect('schema restored','mode_deploy','部署')
hold('held_item',81007); tick(); remote_unit.if5_pz=nil; remote_unit.ozvglfc=336
belt('slot_20'); expect('independent of trigger and fire selector','mode_detonate','引爆')
remote_unit.ozvglfc=80
games.game_object_type=nil
mission.epoch=mission.epoch+1
for index=100,490 do objects[index]={name='un6y1d'} end
rifle_up(); frames(125)
belt(); expect('legacy first draw','mode_deploy','部署')
for frame=1,100 do
    if layers[64].images.mode_deploy then break end
    tick()
end
expect('legacy idle','mode_deploy','部署')
local start_lists, start_reads=lists, reads
for frame=1,100 do tick() end
local stable_lists, stable_reads=lists-start_lists, reads-start_reads
hold('held_item',81007); tick(); remote_unit.ozvglfc=nil; belt('slot_20')
local function high_fps()
    mission.now=mission.now+1/144
    update(1/144)
end
high_fps()
if layers[64].images.mode_deploy or layers[64].images.mode_detonate then failures[#failures+1]='stale 144Hz' end
remote_unit.ozvglfc=336; high_fps(); check('second frame at 144Hz','mode_detonate')
hold('held_item',81007); high_fps(); remote_unit.ozvglfc=80; belt(); high_fps()
check('first frame at 144Hz','mode_deploy')
assert(original or drawn_labels['部署'])
assert(peak<=530 and remote==0 and #errors==0, 'budget or owner violation: '..peak)
assert(original or (stable_lists<=11 and stable_reads<=55), 'unexpected steady reads')
mission.in_mission=false; frames(1); shutdown()
local report=checks..' support checks; peak='..peak..', steady lists='..stable_lists..', selectors='..stable_reads..'; '..#failures..' failures: '..table.concat(failures,'; ')
assert(original or #failures==0,report)
return report
