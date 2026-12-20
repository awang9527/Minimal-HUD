local module = require('mods/minimal_hud/weapon_state')
local construct,reader,evaluating = module.new
module.new=function()
    reader=construct()
    local evaluate=reader.evaluate
    reader.evaluate=function(...)
        evaluating=true
        local state=evaluate(...)
        evaluating=false
        return state
    end
    return reader
end
local direct, field_reads, wrong, formats, diagnostics, probes = 0,0,0,{},{},0
local is_type=games.game_object_is_type
games.game_object_is_type=function(...)
    if evaluating then probes=probes+1 end
    return is_type(...)
end
local raw_print=print
print=function(message)
    if message:find('[minimal_hud] wm ',1,true) then diagnostics[#diagnostics+1]=message end
    raw_print(message)
end
local lookup={}
for tid,name in pairs(names) do lookup[name]=tid end
local function direct_type(_,id)
    if evaluating then direct=direct+1 end
    local tid=lookup[objects[id].name] or '803159b3'
    if formats[id]=='hash' then return '#ID['..tid:upper()..']' end
    if formats[id]=='name' then return objects[id].name end
    if formats[id]=='signed' then return tonumber(tid,16)-4294967296 end
    return tonumber(tid,16)
end
games.game_object_type=direct_type
local prior_field=games.game_object_field
games.game_object_field=function(session,id,key)
    if evaluating then
        field_reads=field_reads+1
        if not objects[id] or objects[id].name=='un6y1d' then wrong=wrong+1 end
    end
    return prior_field(session,id,key)
end
local function item(tid,rounds,mode)
    return {name=names[tid],g5g7b9d='0000AA',n5jmvf=0,dvpupm=32767,hhrfiqc=rounds,q6nx6da=false,
        if5_pz=mode,ozvglfc=0,x97c5fa=0,ip47m3=rounds,agg1dab=0,v7xdy8=600,jkcsuw=false}
end
local function hold(slot,entity,rounds,cap,ammo_type)
    player.weapon={slot=slot,entity=entity,rounds=rounds,capacity=cap,ammo_type=ammo_type or 'magazine',mags=3,chambered=false}
    for _,record in pairs(player.loadout) do record.held=false end
    player.loadout[slot]={slot=slot,entity=entity,held=true,rounds=rounds,capacity=cap,ammo_type=ammo_type or 'magazine'}
    player.weapons[slot]=entity
end
local function expect(label,icon,extra)
    check(label,icon,extra)
    local text={mode_auto='全自动',mode_burst='点射',mode_semi='半自动',mode_heat='破甲',mode_he='高爆',mode_unsafe='不安全'}
    if separate_ids and text[icon] and not drawn_labels[text[icon]] then failures[#failures+1]=label..' missing '..text[icon] end
    local binding=reader.get_wm().bound
    if not binding or objects[binding.id].name~=binding.t.name then failures[#failures+1]=label..' no identity' end
end
local function unresolved(label)
    checks=checks+1
    if separate_ids and not drawn_labels['—'] then failures[#failures+1]=label..' missing dash' end
    for key in pairs(layers[64].images) do
        if key:match('^mode_') then failures[#failures+1]=label..' guessed '..key end
    end
end
player.loadout,player.weapons={},{}
for id=1,583 do objects[id]={name='un6y1d'} end
local rifle=item('8583e435',45,1)
local pistol=item('3e51c09b',15,2)
local launcher=item('b2bfd847',0,2)
objects[47],objects[48],objects[49]=rifle,pistol,launcher
formats[47],formats[48],formats[49]='signed','hash','name'
hold('support',70003,0,1);hold('secondary',70002,15,15);hold('primary',70001,45,45)
require('mods/minimal_hud/main');frames(1)
for _,key in ipairs({'bl_on','cmp_on','fld_on','veh_on','mech_on','tgt_on','pickup_on','tether_on'}) do set(key,false) end
frames(69);expect('583 objects without firing','mode_auto')
rifle.if5_pz=3;frames(4);expect('burst','mode_burst')
hold('secondary',70002,15,15);frames(5);expect('pistol','mode_semi')
hold('support',70003,0,1);frames(5);expect('empty GR8','mode_heat')
launcher.ozvglfc=4;frames(4);expect('HE','mode_he')
hold('primary',70001,45,45);frames(5);expect('back to rifle','mode_burst')
for frame=1,80 do
    if frame%10==0 then objects[700+frame]={name='un6y1d'} end
    frames(1)
end
expect('churn','mode_burst')
local initial=direct
frames(40);assert(original or direct-initial<=8,'rescanning stable types '..(direct-initial))
objects={[47]=rifle,[321]={name='un6y1d'}};mission.epoch=mission.epoch+1
hold('primary',321,45,45);rifle.q6nx6da=true;frames(66);expect('entity id collides with unrelated object','mode_burst')
hold('primary',81001,45,45);player.weapons.secondary=47;player.loadout.secondary.entity=47;frames(9);expect('stored id collision','mode_burst')
hold('secondary',81002,15,15);hold('primary',81004,45,45);rifle.n5jmvf=1;frames(9);expect('held nonzero carry','mode_burst')
rifle.n5jmvf=0;rifle.q6nx6da=false;player.weapon.chambered=true;player.weapon.rounds=46;frames(6);expect('chamber +1','mode_burst')
objects={[58]=item('7bfb2e06',4,2)};objects[58].agg1dab=3;objects[58].ozvglfc=4
hold('support',81005,7,10,'rounds');player.weapon.shared_pool=true;frames(8)
if support_priority then
    expect('shared pool','mode_flak','mode_semi')
    assert(drawn_labels['高射炮弹'])
else
    expect('shared pool','mode_semi','mode_flak')
end
objects={[60]=item('26acc614',1,6)};hold('support',81006,1,1);frames(8);expect('rail unsafe','mode_unsafe')
objects[60].if5_pz=nil;frames(4);unresolved('stale safety')
objects={[61]=item('8583e435',45,1),[62]=item('8583e435',45,3)};hold('primary',81007,45,45);frames(12);unresolved('ambiguous')
objects[62].g5g7b9d='bb';frames(15);expect('other owner rejected','mode_auto')
objects[61].g5g7b9d='bb';frames(6);unresolved('lost ownership')
objects[61].g5g7b9d='aa';objects[61].q6nx6da=true
games.game_object_type=nil;mission.epoch=mission.epoch+1;frames(70);expect('no direct API','mode_auto')
local before=schemas[rifle.name]
local fields={}
for _,row in ipairs(before.fields) do fields[#fields+1]={id='#ID['..row.id..']'} end
schemas[rifle.name]={fields=fields};mission.epoch=mission.epoch+1;frames(65);expect('formatted field ids','mode_auto')
schemas[rifle.name]=before;games.game_object_type=direct_type
objects={[92]=item('b2bfd847',1,2)};objects[92].dvpupm=51;hold('support',81008,1,1);frames(60);unresolved('dropped launcher')
assert(original or #diagnostics>=1,'missing diagnostic')
local cost=0
if separate_ids then
    local function large(count)
        objects={}
        for id=1,count do objects[id]={name='un6y1d'} end
        objects[47],objects[48],objects[49]=rifle,pistol,launcher
        hold('primary',81001,45,45);hold('secondary',81002,15,15);hold('support',81003,0,1)
        mission.epoch=mission.epoch+1
    end
    large(1200);frames(75);expect('1200 objects','mode_he')
    local cached=direct
    player.weapon={slot='held_item',entity=69004};frames(4)
    hold('support',81003,0,1);frames(4);expect('return from grenade','mode_he')
    assert(direct-cached<=5,'lost type cache on grenade '..(direct-cached))
    games.game_object_type=nil
    large(583);frames(51)
    for frame=1,65 do
        if frame%10==0 then objects[1000+frame]={name='un6y1d'} end
        local start=probes
        frames(1)
        cost=math.max(cost,probes-start)
        if layers[64].images.mode_he then break end
    end
    expect('large legacy lookup','mode_he')
    assert(cost<=530,'fallback too costly '..cost)
    hold('primary',81001,45,45);frames(104);expect('legacy primary','mode_burst')
    player.weapon=nil;frames(3);hold('primary',81001,45,45);frames(5);expect('temporary empty hand','mode_burst')
    games.game_object_type=direct_type
    objects={[78]=item('8583e435',45,1)};objects[78].q6nx6da=true
    stingray.Application.main_world=function() return nil end
    hold('primary',81013,45,45);frames(8);expect('network without 3D world','mode_auto')
    mission.epoch=mission.epoch+1;frames(61);expect('no world at startup','mode_auto')
    stingray.Application.main_world=function() return world end
    objects[78].if5_pz=2;frames(5);expect('after world restored','mode_semi')
    objects[78].if5_pz=nil;frames(80);unresolved('missing fire selector')
    local diagnostic=false
    for _,line in ipairs(diagnostics) do if line:find('reason=selector',1,true) then diagnostic=true end end
    assert(diagnostic,'no selector diagnostic')
    objects[78].if5_pz=1;frames(6);expect('recover selector','mode_auto')
    set('lang',2);frames(1);check('English mode','mode_auto');assert(drawn_labels.AUTO)
    set('lang',1);set('scale',70);frames(1);expect('70 percent scale','mode_auto')
    set('scale',140);frames(1);expect('140 percent scale','mode_auto')
    player.weapons.primary=90000;frames(6);unresolved('slot transition')
    player.weapons.primary=81013;frames(7);expect('slot restored','mode_auto')
    local base=schemas[rifle.name]
    local partial={fields={}}
    for _,field in ipairs(base.fields) do if field.id~='49c250a6' then partial.fields[#partial.fields+1]=field end end
    schemas[rifle.name]=partial;mission.epoch=mission.epoch+1;frames(65);unresolved('no fire field in schema')
    schemas[rifle.name]=base;frames(9);expect('late selector schema','mode_auto')
    local oldsession=network.game_session
    network.game_session=function() return nil end;frames(6);unresolved('no session')
    network.game_session=oldsession;frames(9);expect('session restored','mode_auto')
    player.peer='bb';frames(8);unresolved('foreign inventory');player.peer='aa'
    objects={[79]=item('6b47e064',0,1)};objects[79].v7xdy8=240
    hold('support',81014,nil,nil);player.weapon.ammo_type=nil;player.weapon.backpack_fed=true
    frames(10);expect('belt GL-28','mode_rof_mid',not support_priority and 'mode_auto')
    assert(not support_priority or drawn_labels['240 RPM'])
    objects={[83]=item('e645b6ee',79,1)};objects[83].v7xdy8=900;objects[83].q6nx6da=0
    hold('support',81015,80,150);player.weapon.chambered=true;frames(9);expect('MG with chamber flag','mode_rof_high',not support_priority and 'mode_auto')
    assert(not support_priority or drawn_labels['900 RPM'])
    objects={[84]=item('603f3825',0,2)};hold('support',81016,0,1);frames(8);expect('EAT-17 empty','mode_semi')
    objects={[85]=item('b697955d',5,2)};hold('support',81017,5,7);frames(8);expect('APW1 separate IDs','mode_semi','mode_zero_low')
end
assert(wrong==0 and remote==0 and #errors==0,('unexpected=%d remote=%d errors=%d'):format(wrong,remote,#errors))
mission.in_mission=false;frames(1);shutdown()
local report=checks..' inventory checks; '..direct..' direct; '..field_reads..' fields; fallback peak='..cost..'; '..#failures..' failures: '..table.concat(failures,', ')
assert(original or #failures==0,report)
return report
