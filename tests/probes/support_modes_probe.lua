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
games.game_object_type = function(_, object_id) return objects[object_id].name end
local serial = 300
local function draw(tid, mode, rounds, capacity, fed)
    serial = serial + 1
    local record = equip(tid, 'support', serial, mode)
    player.weapon.entity = 90000 + serial
    player.weapon.held, player.weapon.backpack_fed = true, fed
    player.weapon.rounds, player.weapon.capacity = rounds, capacity
    record.hhrfiqc, record.ip47m3 = rounds, rounds
    return record
end
local function expect(label, icon, text, extra, ticks)
    frames(ticks or 4)
    checks = checks + 1
    local context = label..' got '..tostring(last.mode_icon1)..' '..tostring(last.rpm_text or reader.get_wm().reason)
    assert(last.mode_icon1 == icon and last.mode_icon2 == extra, context)
    assert(drawn_labels[text], context..' missing '..text)
    if icon then assert(layers[64].images[icon], context) end
    if extra then assert(layers[64].images[extra].cx < layers[64].images[icon].cx, context) end
    if text:find('RPM') then
        assert(last.rpm_text == text and not drawn_labels['全自动'] and not drawn_labels.AUTO, context)
    else
        assert(last.rpm_text == nil, context)
    end
end
local initial = draw('e645b6ee', 1, 175, 175)
initial.v7xdy8 = 760
require('mods/minimal_hud/main')
frames(1)
for _, option in ipairs({'bl_on','cmp_on','fld_on','veh_on','mech_on','tgt_on','pickup_on','tether_on'}) do set(option,false) end
expect('first MG without firing','mode_rof_mid','760 RPM',nil,65)
local tiers = {'mode_rof_low','mode_rof_mid','mode_rof_high'}
for _, row in ipairs({{'e645b6ee',175}, {'521229d8',250}, {'9e18f0cf',100}, {'6b47e064',120,true}}) do
    local gun = draw(row[1], 1, row[2], row[2], row[3])
    if row[3] then gun.hhrfiqc, gun.ip47m3 = nil, nil end
    for index, rate in ipairs(rigs.RPM_LEVELS[row[1]]) do
        gun.v7xdy8 = rate
        expect(row[1],tiers[index],rate..' RPM',nil,index == 1 and 1 or 4)
        gun.v7xdy8 = rate * 0.9
        expect('reduced '..row[1],tiers[index],math.floor(rate * 0.9 + 0.5)..' RPM')
        assert(player.weapon.rounds == row[2] and gun.if5_pz == 1)
    end
end
local gun = draw('521229d8',nil,250,250)
gun.v7xdy8 = '1150'
set('scale',70); set('lang',2)
expect('no trigger','mode_rof_high','1150 RPM',nil,1)
local redraws = layers[64].draws
frames(20)
assert(layers[64].draws == redraws, 'stable speed redrew icons')
gun.v7xdy8 = 1148.6
expect('same tier','mode_rof_high','1149 RPM')
gun.v7xdy8 = nil
expect('brief gap','mode_rof_high','1149 RPM')
expect('timeout',nil,'—',nil,18)
gun.v7xdy8 = 0
expect('zero not a setting',nil,'—')
gun.v7xdy8 = 850
expect('restored','mode_rof_mid','850 RPM')
gun.g5g7b9d = 'bb'
expect('other owner',nil,'—')
set('lang',1); set('scale',140)
for _, entry in ipairs({{'b3246bb7',750,true},{'9c2e7f43',300,false}}) do
    local heavy = draw(entry[1],1,entry[2],entry[2],entry[3])
    heavy.v7xdy8 = 2123
    expect('reported rate only','mode_auto','2123 RPM',nil,1)
end
local cannon = draw('7bfb2e06',2,10,10,true)
player.weapon.shared_pool = true
cannon.ip47m3, cannon.agg1dab = 6,4
cannon.ozvglfc = 80
expect('AC-8 APHET','mode_aphet','穿甲高爆曳光弹','mode_semi',1)
assert(not drawn_labels['半自动'])
cannon.if5_pz, cannon.ozvglfc = 1,4176
expect('right trigger only','mode_aphet','穿甲高爆曳光弹','mode_auto')
cannon.ozvglfc = 4180
expect('left ammo only','mode_flak','高射炮弹','mode_auto')
set('lang',2); set('scale',100)
expect('FLAK English','mode_flak','FLAK','mode_auto')
cannon.if5_pz, cannon.ozvglfc = 2,80
expect('APHET English','mode_aphet','APHET','mode_semi')
cannon.ozvglfc = nil
expect('ammo brief gap','mode_aphet','APHET','mode_semi')
expect('ammo timeout',nil,'—',nil,18)
cannon.ozvglfc = 84
expect('ammo restored','mode_flak','FLAK','mode_semi')
set('lang',1)
for _, row in ipairs({{'b2bfd847','mode_heat','破甲','mode_he','高爆'},
                      {'8a3c6fee','mode_flak','高射炮弹','mode_cluster','集束弹'},
                      {'656d507b','mode_burst','点射','mode_artillery','炮击'}}) do
    local launcher = draw(row[1],1,1,1,true)
    launcher.ozvglfc = 80
    expect(row[1],row[2],row[3],nil,1)
    launcher.ozvglfc = 84
    expect(row[1],row[4],row[5])
end
local function add_remote(tid, rounds, held)
    local record = {name=assert(names[tid]),g5g7b9d='aa',n5jmvf=0,dvpupm=32767,
                    jkcsuw=held,ip47m3=rounds,q6nx6da=0,ozvglfc=80}
    objects[serial+1] = record
    return record
end
if not names['a88284b9'] then
    names['a88284b9'] = 'kajsf1e'
    schemas.kajsf1e = {fields={
        {id='3132608f'}, {id='49c250a6'}, {id='31f86165'}, {id='3ccffa7f'},
        {id='788b9753'}, {id='c3a3f66c'}, {id='a74ef0d5'}, {id='04ec5b95'},
        {id='e525fa9c'}, {id='4a893e74'}, {id='4cbcc2a2'}
    }}
end
local function shield()
    local gun = draw('a88284b9',1,3,3)
    player.weapon.mags, player.weapon.mags_max = 7, 12
    gun.ozvglfc = 80
    return gun
end
local function belt_draw(slot, entity)
    player.weapon = {slot=slot,entity=entity,rounds=1,capacity=1,held=true}
    player.loadout = {[slot]=player.weapon}
end
for _, rounds in ipairs({3,2}) do
    local gun = shield()
    add_remote('6b2c3bed',rounds,true)
    expect('DI-2 before C4 '..rounds,'mode_guided','制导',nil,1)
    assert(not reader.get_wm().belt_remote and reader.get_wm().bound.selector == 'options')
    gun.ozvglfc = 84
    expect('DI-2 live switch','mode_unguided','无制导')
end
for _, row in ipairs({{'b2bfd847','mode_heat','破甲'},{'8a3c6fee','mode_flak','高射炮弹'}}) do
    local gun = draw(row[1],1,1,1,true)
    gun.ozvglfc = 80
    add_remote('6b2c3bed',1,false)
    expect(row[1]..' stowed C4',row[2],row[3],nil,1)
    assert(not reader.get_wm().belt_remote)
    gun = draw(row[1],1,1,1,true)
    gun.ozvglfc, gun.jkcsuw = 80, nil
    add_remote('6b2c3bed',1,nil)
    expect(row[1]..' unknown held flags',row[2],row[3],nil,1)
    gun = draw(row[1],1,1,1,true)
    gun.ozvglfc = 80
    add_remote('6b2c3bed',1,nil)
    expect(row[1]..' held after unknown C4',row[2],row[3],nil,1)
end
for _, tid in ipairs({'6b2c3bed','913cc553'}) do
    draw('a88284b9',1,1,nil)
    player.weapon.mags_max = 12
    objects = {}
    add_remote(tid,1,true)
    expect('partial magazine cannot bind '..tid,nil,'—',nil,16)
end
draw('b2bfd847',1,1,1,true)
objects = {}
add_remote('6b2c3bed',1,false)
expect('stowed C4 cannot bind before launcher arrives',nil,'—',nil,16)
local gun = shield()
local support = player.weapon
local detonator = add_remote('6b2c3bed',3,false)
expect('DI-2 before belt','mode_guided','制导',nil,1)
for _, slot in ipairs({'slot_1c','slot_20'}) do
    gun.jkcsuw, detonator.jkcsuw, detonator.ozvglfc = false, true, 80
    belt_draw(slot,81004)
    expect(slot..' deploy','mode_deploy','部署',nil,1)
    local learned = reader.get_wm().belt_remote
    assert(learned.id == serial+1 and learned.entity == 81004 and learned.tid == '6b2c3bed')
    detonator.ozvglfc = 336
    expect(slot..' detonate','mode_detonate','引爆')
    gun.jkcsuw, detonator.jkcsuw, gun.ozvglfc = true, false, 84
    player.weapon, player.loadout = support, {support=support}
    expect(slot..' back to DI-2','mode_unguided','无制导',nil,1)
end
gun = shield()
local silo = add_remote('913cc553',1,false)
expect('DI-2 with Silo','mode_guided','制导',nil,1)
assert(not reader.get_wm().belt_remote)
gun.ozvglfc = 84
expect('DI-2 switch with Silo','mode_unguided','无制导')
gun.jkcsuw, silo.jkcsuw = false, true
belt_draw('slot_20',81005)
expect('draw Silo','solo_silo','导弹井发射器',nil,1)
assert(reader.get_wm().belt_remote.tid == '913cc553')
objects = {}
objects[serial] = add_remote('6b2c3bed',1,nil)
add_remote('6b2c3bed',1,nil)
belt_draw('slot_1c',81006)
expect('two C4 without held flags',nil,'—',nil,16)
assert(reader.get_wm().reason == 'ambiguous' and not reader.get_wm().belt_remote)
local function pair(first_held, second_held)
    local first = draw('8a3c6fee',1,1,1,true)
    local second = draw('8a3c6fee',1,1,1,true)
    objects[serial-1] = first
    first.jkcsuw, first.ozvglfc = first_held, 80
    second.jkcsuw, second.ozvglfc = second_held, 84
    return first, second
end
for _, held in ipairs({false,true}) do
    pair(held,held)
    expect('ambiguous launchers',nil,'—',nil,16)
    assert(reader.get_wm().reason == 'ambiguous')
end
pair(true,false)
add_remote('6b2c3bed',1,nil)
expect('unique held launcher after C4','mode_flak','高射炮弹',nil,1)
pair(nil,nil)
expect('identical launchers without held flags',nil,'—',nil,16)
assert(reader.get_wm().reason == 'ambiguous')
local first, second = pair(false,true)
second.g5g7b9d = 'bb'
expect('foreign held candidate rejected','mode_flak','高射炮弹',nil,16)
second.g5g7b9d, second.dvpupm = 'aa', 42
expect('dropped held candidate rejected','mode_flak','高射炮弹',nil,16)
first, second = pair(true,false)
expect('held lower ID','mode_flak','高射炮弹',nil,1)
first.jkcsuw, second.jkcsuw = false, true
expect('held replacement with old selector intact','mode_cluster','集束弹',nil,16)
second.jkcsuw, second.ozvglfc, first.jkcsuw = false, nil, true
expect('lost selector and held flag','mode_flak','高射炮弹',nil,22)
first.jkcsuw, first.ozvglfc, second.ozvglfc, second.jkcsuw = nil, nil, 84, true
expect('selector watchdog without held data','mode_cluster','集束弹',nil,30)
local launcher = draw('8a3c6fee',1,1,1,true)
local full_schema = schemas[launcher.name]
local partial = {fields={}}
for _, field in ipairs(full_schema.fields) do
    if field.id ~= '31f86165' then table.insert(partial.fields,field) end
end
schemas[launcher.name] = partial
mission.epoch = mission.epoch + 1
expect('partial RL-77 schema',nil,'—',nil,65)
assert(reader.get_wm().reason == 'schema')
schemas[launcher.name] = full_schema
expect('restored RL-77 schema','mode_flak','高射炮弹',nil,15)
local dropped = draw('b2bfd847',1,1,1,true)
dropped.dvpupm = 42
objects[serial+1] = {name='un6y1d'}
expect('dropped launcher and placeholder',nil,'—',nil,16)
assert(reader.get_wm().reason == 'owner-or-carry')
objects[serial+1] = launcher
expect('placeholder becomes RL-77','mode_flak','高射炮弹',nil,120)
for _, chamber in ipairs({false,0,1}) do
    launcher = draw('8a3c6fee',1,1,1,true)
    launcher.q6nx6da, player.weapon.chambered = chamber, true
    expect('single-shot chamber '..tostring(chamber),'mode_flak','高射炮弹',nil,1)
end
local commando = draw('3d538455',2,4,4)
commando.vnbwh6a = true
expect('laser','mode_laser','激光制导',nil,1)
commando.vnbwh6a = false
expect('laser off','mode_nolaser','关闭制导')
equip('8583e435','primary',533,1)
expect('rifle restored','mode_auto','全自动')
games.game_object_type = nil
mission.epoch = mission.epoch + 1
frames(65)
local legacy = draw('9e18f0cf',1,100,100)
legacy.v7xdy8 = 450
expect('legacy heavy MG','mode_rof_low','450 RPM',nil,1)
assert(remote == 0 and #errors == 0)
mission.in_mission=false;frames(1);shutdown()
return checks..' support mode checks: RPM + AC-8 ammo + launcher binding and recovery + DI-2/C4/Silo coexistence PASS'
