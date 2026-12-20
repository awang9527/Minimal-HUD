local rigs = require('mods/minimal_hud/reload_rigs')
local schemas, names = {}, {}
for tid, name, row in dump:gmatch('(%x%x%x%x%x%x%x%x) ([%w_]+) [^\n:]+: ([^\n]+)') do
    local columns = {}
    for id in row:gmatch('(%x%x%x%x%x%x%x%x)') do columns[#columns+1] = {id=id} end
    schemas[name], names[tid] = {fields=columns}, name
end
local objects, delayed, failures, checks = {}, false, {}, 0
local network, games = stingray.Network, stingray.GameSession
network.object_info = function(name) if not delayed then return schemas[name] end end
games.objects_owned_by = function(_,peer)
    if peer ~= 'aa' then remote=remote+1; return {} end
    local owned = {}
    for id in pairs(objects) do owned[#owned+1]=id end
    return owned
end
games.game_object_exists = function(_,id) return objects[id] ~= nil end
games.game_object_is_type = function(_,id,name) return objects[id] and objects[id].name == name end
games.game_object_field = function(_,id,field)
    if objects[id] then return objects[id][field] end
end
local function equip(tid, slot, id, mode)
    local name = assert(names[tid],tid)
    local held = {name=name, g5g7b9d='aa',n5jmvf=0,dvpupm=32767,hhrfiqc=7,q6nx6da=true,jkcsuw=true,
                  if5_pz=mode,ozvglfc=0,x97c5fa=0,ip47m3=7,agg1dab=0,v7xdy8=600}
    objects = {[id]=held}
    player.weapon={slot=slot,entity=id,rounds=7,capacity=15,mags=3,ammo_type='magazine'}
    player.loadout={[slot]=player.weapon}
    return held
end
local drawn_labels={}
local make_canvas=Gui.canvas
Gui.canvas=function(spec)
    local panel=make_canvas(spec)
    if spec.layer==64 then
        local clear=panel.clear
        function panel:clear() clear(self);drawn_labels={} end
        function panel:text(value) drawn_labels[value]=true end
    end
    return panel
end
local function check(label, expected, second)
    local images = layers[64].images
    local keys = {}
    for key in pairs(images) do
        if key:match('^mode_') or key=='ui_bullet' or key=='ui_energy' then keys[#keys+1]=key end
    end
    checks=checks+1
    if separate_ids and expected=='ui_bullet' then
        if #keys~=0 or not drawn_labels['—'] then failures[#failures+1]=label..' expected unavailable got '..table.concat(keys,'+') end
    elseif not images[expected] or (second and not images[second]) or #keys~=(second and 2 or 1) then
        failures[#failures+1]=label..' expected '..expected..' got '..table.concat(keys,'+')
    end
end
local active = equip('8583e435','primary',31,1)
require('mods/minimal_hud/main')
frames(1)
for _,option in ipairs({'bl_on','cmp_on','fld_on','veh_on','mech_on','tgt_on','pickup_on','tether_on'}) do set(option,false) end
frames(65);check('AR23','mode_auto')
active.if5_pz=2;frames(4);check('AR23 same ammo','mode_semi')
active.if5_pz=3;frames(4);check('AR23 burst','mode_burst')
layers[64].error_next=true;active.if5_pz=1;frames(5);check('draw retry','mode_auto')
active.if5_pz='2';frames(5);check('numeric field','mode_semi')
active.if5_pz=nil;frames(20);check('missing mode after timeout','ui_bullet')
active.if5_pz=1;frames(5);check('restore','mode_auto')
objects={};frames(15);check('removed while bound','ui_bullet')
active=equip('8583e435','primary',29,1);player.weapon.entity=2900;frames(10);check('separate id spaces','mode_auto')
player.loadout.secondary={entity=2900};frames(8);check('stored weapon','ui_bullet')
active=equip('8583e435','primary',30,1);player.weapon.entity=3000
objects[89]={name=active.name,n5jmvf=0,g5g7b9d='aa',hhrfiqc=7,if5_pz=2}
frames(10);check('ambiguous','ui_bullet')
objects[3000]={name='unknown'};objects[89]=nil;objects[30]=nil;frames(14);check('unknown current type','ui_bullet')
active=equip('8583e435','primary',42,1);active.n5jmvf=nil;frames(10);check('missing required carry','ui_bullet')
active=equip('8583e435','primary',43,2);active.g5g7b9d='bb';frames(10);check('other player','ui_bullet')
active=equip('8583e435','primary',44,2);active.jkcsuw=false;frames(10);check('trigger released','mode_semi')
active=equip('3e51c09b','secondary',32,1);active.n5jmvf=nil;frames(12);check('P19','mode_auto')
active.if5_pz=2;frames(4);check('P19 switch','mode_semi')
active=equip('30b55bbc','primary',33,3);active.q6nx6da=false;frames(12);check('chamber discrepancy','mode_burst')
active=equip('11d8c98b','primary',34,1);delayed=true;frames(3);delayed=false;frames(22);check('late schema','mode_auto')
active=equip('8583e435','primary',35,3);objects[86]={name=active.name,n5jmvf=0,g5g7b9d='aa',jkcsuw=false,hhrfiqc=7,if5_pz=1}
frames(13);check('two equal magazines',separate_ids and 'ui_bullet' or 'mode_burst')
objects[86]=nil;frames(14);check('unique local magazine','mode_burst')
active.g5g7b9d='bb';frames(12);check('lost ownership','ui_bullet')
objects={};frames(16);check('despawn','ui_bullet')
active=equip('7dce85e3','primary',36,1);player.weapon.ammo_type='heat';player.weapon.heat={value=10,max=100};active.v0zaf3=10
frames(8);check('fixed fire','mode_auto')
active=equip('3244dc49','primary',37,1);frames(8);check('rifle','mode_auto','mode_h8mm')
active.if5_pz=9;frames(5);check('launcher','mode_h40mm')
active.if5_pz=nil;frames(20);check('unknown barrel after timeout','ui_bullet')
active.if5_pz=3;frames(5);check('back to rifle','mode_burst','mode_h8mm')
active=equip('26acc614','support',38,5);frames(8);check('rail safe','mode_safe')
active.if5_pz=6;frames(5);check('rail unsafe','mode_unsafe')
active=equip('7bfb2e06','support',39,2);frames(8);check('AC8','mode_semi','mode_aphet')
active.ozvglfc=4;frames(5);check('AC8 flak','mode_semi','mode_flak')
active=equip('c920c2d3','secondary',40,2);frames(8);check('guided','mode_guided')
active.ozvglfc=4;frames(5);check('unguided','mode_unguided')
active=equip('e645b6ee','support',41,1);active.v7xdy8=630;frames(8);check('MG43','mode_rof_low',not support_priority and 'mode_auto')
active.v7xdy8=900;frames(5);check('MG43 high','mode_rof_high',not support_priority and 'mode_auto')
active=equip('b697955d','support',45,2);frames(9);check('APW1 zero','mode_semi','mode_zero_low')
active.ozvglfc=32;frames(5);check('APW1 zero high','mode_semi','mode_zero_high')
active=equip('6b2c3bed','slot_1c',46,2);frames(9);check('C4 deploy','mode_deploy')
active.ozvglfc=256;frames(5);check('C4 detonate','mode_detonate')
active=equip('362577f7','secondary',47,2);frames(9);check('GP31 semi','mode_semi')
active=equip('c7dfd9eb','secondary',48,2);frames(9);check('P113 semi','mode_semi')
local labels={'mode_auto','mode_semi','mode_burst','mode_volley','mode_safe','mode_unsafe','mode_total'}
local extras={['3244dc49']='mode_h8mm',['8fcdd35c']='mode_h4mm',['7bfb2e06']='mode_aphet'}
local serial=100
for tid,modes in pairs(rigs.FM_VALUES) do
    serial=serial+1
    local slot=({'primary','secondary','support'})[rigs.SLOTS[tid] or (tid=='56e55184' and 2 or 1)]
    active=equip(tid,slot,serial,1)
    if rigs.RPM_LEVELS[tid] then active.v7xdy8=rigs.RPM_LEVELS[tid][1] end
    for digit in modes:gmatch('%d') do
        active.if5_pz=tonumber(digit);frames(5)
        check(tid..'/'..digit,labels[active.if5_pz],extras[tid] or (rigs.RPM_LEVELS[tid] and 'mode_rof_low'))
    end
end
assert(remote==0 and #errors==0)
mission.in_mission=false;frames(1);shutdown()
local report=checks..' HUD checks, '..#failures..' failed: '..table.concat(failures,'; ')
assert(original or #failures==0,report)
return report
