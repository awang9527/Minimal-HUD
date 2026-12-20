local world, session = {}, {}
local owner, peer = 'ff', 'aa'
local own, other, fields, foreign, lists, probes, pins, team = 0,0,0,0,0,0,0,0
local logs = {}
local function clear()
    own, other, fields, foreign, lists, probes, pins, team = 0,0,0,0,0,0,0,0
end
local function noop() end
local function vec(xx,yy,zz) return {x=xx,y=yy,z=zz} end
local pos = vec(5,7,9)
local function report()
    return string.format('local=%d remote=%d fields=%d foreign=%d peers=%d probes=%d pins=%d squad=%d',own,other,fields,foreign,lists,probes,pins,team)
end
print=function(text)
    if text:find('error:') then error(text) end
    if text:find('blast scope=') then logs[#logs+1]=text end
end
if not baseline then
    local scope = require('mods/minimal_hud/net_scope')
    local state = {}
    scope.update(state,session,'aa','ff')
    assert(scope.allows(state,session,'aa') and not scope.allows(state,session,'ff'))
    scope.update(state,session,'aa',nil)
    assert(not scope.allows(state,session,'bb'))
    scope.update(state,session,'aa','aa')
    assert(scope.allows(state,session,'ff') and not scope.allows(state,{},'ff'))
    scope.update(state,session,'0000','0000')
    assert(not scope.allows(state,session,'ff'))
    local registered,callbacks = {},{}
    Gui={api=1,canvas=function() return {clear=noop,destroy=noop} end}
    HD2Data={mission=function() return {now=5,epoch=1,in_mission=false} end}
    ModOptionsMenu={api=1,
        register_option=function(key,spec) registered[key]=spec; return true end,
        on_change=function(key,fn) callbacks[key]=fn end,
        get=function(key) if key:find('bl_gsafe') then return false end end}
    require('mods/minimal_hud/main')
    update(0.016)
    local prefix = lite and 'minimal_hud_v25_lite.' or full and 'minimal_hud_v25_full.' or 'minimal_hud.'
    assert(registered[prefix..'bl_on'].default==not lite)
    assert(registered[prefix..'cmp_on'].default==not lite)
    assert(registered[prefix..'bl_sup'].default==(full and 2 or 1))
    assert(registered[prefix..'cmp_mates'].default==full)
    assert(registered[prefix..'cmp_team_pins'].default==true)
    assert(registered[prefix..'bl_net_stats'].default==false)
    assert(not registered[prefix..'bl_gsafe'] and not callbacks[prefix..'bl_gsafe'])
    callbacks[prefix..'bl_net_stats'](true)
    callbacks[prefix..'cmp_team_pins'](false)
    shutdown()
end
local fake = {
    Application={main_world=function() return world end,worlds=function() return {world} end},
    World={create_line_object=function() return {} end,destroy_line_object=noop, units_by_resource=function() return {} end},
    LineObject={add_line=noop,reset=noop,dispatch=noop},Vector3=vec, Color=function() return {} end,
    Network={game_session=function() return session end,peer_id=function() return peer end,
        object_info=function(kind)
            if kind=='vvhx8ga' then return {fields={{id='4b7fae39',name='pin'},{id='b463e168',name='flag'}}} end
            return {fields={{id='8bbeb160',name='position'}}}
        end},
    GameSession={in_session=function(key) return key==session end,game_session_host=function() return owner end,
        objects_owned_by=function(key,who)
            if who==peer then own=own+1; return {1,2,3} end
            other=other+1; return who=='ff' and {51,52} or {61,62}
        end,
        other_peers=function() lists=lists+1; if owner==peer then return {'bb','cc'} end; return {'ff','bb','cc'} end,
        game_object_exists=function(key,object) if object>=50 then probes=probes+1 end; return true end,
        game_object_is_type=function(key,object,kind)
            return (object%10==1 and kind=='un6y1d') or (object%10==2 and kind=='vvhx8ga')
        end,
        game_object_field=function(key,object,field)
            fields=fields+1
            if object>=50 then foreign=foreign+1 end
            if field=='u4d1h9a' then return object+1 end
            if field=='pin' then
                if object==2 then pins=pins+1 else team=team+1 end
                return pos
            end
            if field=='flag' then return 1 end
            if field=='position' then return pos end
            if field=='state' then return 0 end
        end}
}
local aim = {camera=pos,forward=vec(0,1,0),aiming=false}
local me = {slot=0,peer='aa',is_local=true,entity=2,position=pos,alive=true,weapon={slot='primary',entity=3}}
local players = {me,{slot=1,peer='ff',is_local=false,entity=52},{slot=2,peer='cc',is_local=false,entity=62}}
local mission = {in_mission=true,epoch=55}
local data = {aim=function() return aim end, player=function() return me end}
local options = {on=true,strat=true,hazards=true,guest_safe=false,net_stats=true,nades=true,nade_blast=true,support_mode=2,ball_arc=true,glow=1}
local compass_options={cv_sh={},cv_ui={},scene_ok=true,res_age=10,show_pins=true,show_mate_pins=true,host_gs=true}
local compass = require('mods/minimal_hud/compass').new(fake)
local adapter = require('mods/minimal_hud/blast_adapter').new(fake)
local towers = require('mods/minimal_hud/blast_adapter').new_towers()
towers.c4_list=function(epoch,now,position,key,read_live)
    if read_live then read_live(key,99) end
end
local previous_pcall = pcall
local unexpected = {}
pcall=function(fn,...)
    local function inspect(ok,...)
        if not ok then
            local reason=tostring((...))
            if not reason:find('missing host') and (not reason:find('index') or not reason:find('function value')) then unexpected[reason]=true end
        end
        return ok,...
    end
    return inspect(previous_pcall(fn,...))
end
local time = 0
local function run(count)
    for step=1,count do
        time=time+0.05
        adapter.step(time,mission,me,nil,data,options,nil,nil,nil,nil,towers)
        compass.step(time,mission,me,aim,players,compass_options)
        if adapter.status=='RECOVERING' or next(unexpected) then error(adapter.status..' '..tostring(next(unexpected))) end
    end
end
local function local_only()
    assert(other==0 and lists==0 and team==0 and foreign==0 and probes==0, report())
end
run(100)
local initial=report()
if baseline then assert(other>0 and team>0,initial);return 'v2.5 / 5s '..initial end
local_only()
assert(own>=12 and fields>100 and pins==100,initial)
clear()
owner=nil
run(100)
local_only()
assert(pins==100 and own>=12,report())
clear()
peer=nil
run(20)
assert(own==0 and other==0 and fields==0 and lists==0,report())
peer='aa';owner='aa'
run(100)
assert(other>0 and team>0 and lists>0 and probes>0,report())
local hosting=report()
clear()
owner='ff'
run(80)
local_only()
assert(pins==80 and own>0,report())
clear()
local function host_failure() error('missing host') end
local get_host = fake.GameSession.game_session_host
fake.GameSession.game_session_host=host_failure
local broken = require('mods/minimal_hud/blast_adapter').new(fake)
local before = adapter
local saved_compass=compass
compass=require('mods/minimal_hud/compass').new(fake)
adapter=broken
run(60)
local_only()
assert(own>0 and pins==60,report())
broken.shutdown()
adapter=before
compass=saved_compass
fake.GameSession.game_session_host=get_host
owner='aa'
run(1)
assert(lists>0,report())
clear()
owner='ff'
run(3)
local_only()
assert(own>0 and pins==3,report())
clear()
compass_options.show_pins=false
run(20)
assert(pins==0 and team==0,report())
compass_options.show_pins=true
options.strat,options.hazards=false,false
owner='aa'
compass_options.show_mate_pins=false
run(90)
assert(other==0 and lists==0 and team==0 and pins==90,report())
me.weapon.slot='support';aim.aiming=true
run(90)
assert(other>0 and lists>0,report())
clear()
owner=nil
run(100)
local_only()
options.strat=true
run(100)
local_only()
options.strat,options.hazards=false,true
run(100)
local_only()
clear()
options.on=false
run(40)
assert(own==0 and other==0 and lists==0,report())
options.on=true
session={};owner='cc'
run(70)
local_only()
clear()
me.weapon.slot='primary';aim.aiming=false
options.strat,options.hazards=true,true
compass_options.show_mate_pins=true
logs={}
run(30000)
local_only()
assert(own>3000 and pins==30000 and #logs>=24,report()..' log count '..#logs)
for _,line in ipairs(logs) do assert(line:find('scope=local') and line:find('remote=0') and line:find('blocked=0'),line) end
adapter.shutdown()
return '5s '..initial..' | host '..hosting..' | guest 1500s '..report()..' logs='..#logs
