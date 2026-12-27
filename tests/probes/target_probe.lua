local marks, handlers, failures, checked = {}, {}, {}, 0
local position={x=1,y=26,z=0}
local charger='1A7FCDFF98C664B0'
local titan='9E2E17F2CCCCAFDD'
aim.forward={x=0,y=1,z=0}
local function check(label,condition)
    checked=checked+1
    if not condition then failures[#failures+1]=label end
end
local function on(name,handler,options)
    local sub={enabled=true,callback=handler}
    function sub:disable() self.enabled=false end
    function sub:enable() self.enabled=true end
    function sub:active() return self.enabled end
    function sub:unsubscribe() handlers[name]=nil end
    handlers[name]=sub
    return sub
end
HD2Data.on=on
HD2Data.marks=function() return marks end
local function emit(name,info)
    local sub=handlers[name]
    if sub and sub.enabled then sub.callback(info) end
    frames(1)
end
local function hit(id,kind)
    return {entity_id=id,entity={pos=position},enemy=true,type=kind,local_attacker=true,health=2100,max_health=2400,damage=300,time=mission.now}
end
local function mark(id,kind)
    return {entity=id,enemy=true,type=kind,age=1,health=2100,position=position}
end
require('mods/minimal_hud/main')
frames(1)
for _,key in ipairs({'bl_on','cmp_on','fld_on','veh_on','mech_on','pickup_on','tether_on','tgt_t1','tgt_t2'}) do set(key,false) end
for _,key in ipairs({'tgt_on','tgt_t3','tgt_t4','tgt_marks','tgt_zones','tgt_direct'}) do set(key,true) end
frames(62)
local shapes,ui=assert(layers[90]),assert(layers[90])
local clear=ui.clear
function ui:clear() clear(self); self.labels={} end
function ui:text(value,left,top)
    if self.interrupt then self.interrupt=nil;error('test interrupted frame') end
    self.labels[value]={left,top}
end
ui:clear()
local function contains(text)
    for label in pairs(ui.labels) do if label:find(text,1,true) then return true end end
end
local function shown(label,text) check(label,shapes.rects==10 and contains(text)) end
local function hidden(label) check(label,shapes.rects==0 and next(ui.labels)==nil) end
local function reset_target()
    marks={};set('tgt_on',false);frames(1);set('tgt_on',true);frames(2)
end
hidden('idle')
emit('entity_damaged',hit(1,'8FF0A839830A7692'));hidden('light blocked')
emit('entity_damaged',hit(2,'BE39E313A1E46BB9'));hidden('medium blocked')
local event=hit(3,charger);event.local_attacker=false;emit('entity_damaged',event);hidden('foreign hit')
event.local_attacker=true;emit('entity_damaged',event);shown('standard hit','2100/2400')
event.health=1900;event.local_attacker=false;emit('entity_damaged',event);shown('team refresh','1900/2400')
set('tgt_t3',false);frames(1);hidden('live tier disabled');set('tgt_t3',true);frames(1)
marks={mark(4,titan)};frames(2);shown('boss mark','[Q]');shown('boss hp','2100/6000')
marks={};frames(2);hidden('unmark')
local zone=hit(5,charger);zone.damage=0;zone.zones={{index=1,name='head',before=500,after=400,max=500,damage=100}}
emit('entity_zone_damaged',zone);shown('armor only','400/500');shown('armor main','2100/2400')
set('tgt_zones',false);frames(1);check('armor toggle',not contains('400/500'));set('tgt_zones',true);frames(1)
reset_target();event=hit(6,charger);event.entity=6;event.position=position;emit('entity_damaged',event);shown('numeric entity','2100/2400')
reset_target();event=hit(7,charger);event.entity={position=position};emit('entity_damaged',event);shown('position table','2100/2400')
reset_target();marks={mark(8,charger)};marks[1].life='alive';frames(2);shown('alive mark','[Q]')
reset_target();marks={mark(9,charger)};marks[1].type='0x'..charger;frames(2);shown('prefixed type','[Q]')
reset_target();marks={mark(10,charger)};frames(2);shown('marked before hit','[Q]')
event=hit(10,charger);event.health=1670;emit('entity_damaged',event);shown('hit vs stale mark','1670/2400')
frames(75);shown('combat to mark','1670/2400')
emit('entity_died',event);check('death vs stale mark',ui.labels['0/2400']);frames(40);hidden('death timeout')
marks={};frames(1);hidden('unmark after death')
reset_target();ui.interrupt=true;emit('entity_damaged',hit(11,charger));frames(2);shown('retry text','2100/2400')
check('draw diagnostics',#errors==1 and errors[1]:find('target HUD error:'));errors={}
reset_target();HD2Data.on=function(...) return on(...) end;handlers={};frames(25);emit('entity_damaged',hit(12,charger));shown('hub reloaded','2100/2400')
reset_target();event=hit(13,charger);event.entity={position=function() return position end};event.time=-100;emit('entity_damaged',event);shown('position function and clock','2100/2400')
reset_target();marks={mark(14,charger)};frames(1);marks=nil;frames(2);shown('short mark gap','[Q]');marks={mark(14,charger)};frames(1)
set('tgt_marks',false);frames(1);hidden('Q toggle');set('tgt_marks',true);frames(1);shown('Q restored','[Q]')
event=hit(14,charger);emit('entity_damaged',event);set('tgt_marks',false);frames(1);check('Q badge cleared',not contains('[Q]'));shown('combat retained','2100/2400');set('tgt_marks',true)
reset_target();zone.damage=100;zone.zones[1].destroyed=true;zone.zones[1].after=0;emit('entity_zone_damaged',zone)
check('armor broken',contains('已破甲') or contains('BROKEN'));frames(34);check('broken timeout',not contains('已破甲') and not contains('BROKEN'));shown('main after armor','2100/2400')
reset_target();HD2Data.strikes=function() return {{source='stratagem',contains=function() return true end}} end
emit('entity_damaged',hit(15,charger));hidden('strike excluded');set('tgt_direct',false);frames(1);emit('entity_damaged',hit(15,charger));shown('strike allowed','2100/2400');HD2Data.strikes=nil;set('tgt_direct',true)
reset_target();local attempts={};HD2Data.on=function(name,...)
    attempts[name]=(attempts[name] or 0)+1
    if name=='entity_damaged' and attempts[name]==1 then return nil end
    return on(name,...)
end
frames(30);emit('entity_damaged',hit(16,charger));shown('missing subscription retried','2100/2400');check('no duplicate subscriptions',attempts.entity_damaged==2 and attempts.entity_died==1)
if handlers.entity_damaged then handlers.entity_damaged:disable() end
frames(25);event=hit(16,charger);event.health=1300;emit('entity_damaged',event);shown('inactive recovered','1300/2400')
mission.epoch=mission.epoch+1;frames(2);hidden('mission clear');emit('entity_damaged',hit(17,charger));shown('new mission','2100/2400')
reset_target();event=hit(18,charger);event.local_attacker=nil;event.killer_peer=player.peer;emit('entity_killed',event);check('killer peer',ui.labels['0/2400'])
reset_target();event=hit(19,charger);event.entity=nil;emit('entity_damaged',event);hidden('no position');emit('entity_damaged',hit(19,charger));shown('valid position restored','2100/2400')
reset_target()
emit('entity_damaged',hit(20,'2E454BD4D24EB04A'));hidden('bughole hash blocked')
emit('entity_killed',hit(20,'2E454BD4D24EB04A'));hidden('bughole kill blocked')
local nest_ev=hit(21,'1111222233334444');nest_ev.display_name='巢穴拆除';emit('entity_damaged',nest_ev);hidden('zh nest demo blocked')
nest_ev=hit(22,'1111222233334445');nest_ev.name='bug_hole_base';emit('entity_damaged',nest_ev);hidden('en bughole name blocked')
nest_ev=hit(23,'1111222233334446');nest_ev.kind='bughole';emit('entity_damaged',nest_ev);hidden('bughole kind blocked')
marks={mark(24,'1111222233334447')};marks[1].name='Terminid Spawner';frames(2);hidden('spawner mark blocked');marks={}
set('tgt_t2',true);frames(1);emit('entity_damaged',hit(25,'A1F37BF2A40FBDE4'));shown('hive guard allowed','2100/2400');set('tgt_t2',false);frames(1)
reset_target();emit('entity_damaged',hit(26,'D37E8D120D2836E3'));shown('factory strider allowed','2100/2400')
set('tgt_on',false);frames(1);hidden('master off');mission.in_mission=false;frames(1);shutdown()
check('released subscriptions',next(handlers)==nil)
check('guest',remote==0)
local report=checked..' target checks, '..#failures..' failed: '..table.concat(failures,', ')
assert(original or #failures==0,report)
return report
