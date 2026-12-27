local function noop() end
os.getenv = noop
io.open = noop
local world, session = {}, {}
local mission = { in_mission = true, epoch = 1, now = 0 }
local rifle = { slot = 'support', entity = 20, rounds = 7, capacity = 7, ammo_type = 'magazine', mags = 5 }
local player = { peer = 'aa', entity = 42, weapon = rifle, life = 'alive', position = {x=1,y=3,z=0} }
local aim = { aiming = false, camera = {x=1,y=0,z=1.5}, screen = {x=984,y=560,depth=5} }
local screen = { w=1920,h=1080,scale=1 }
local settings, layers, errors = {}, {}, {}
local prefix = lite and 'minimal_hud_v25_lite.' or full and 'minimal_hud_v25_full.' or 'minimal_hud.'
local function set(option, value) assert(settings[prefix..option],option)(value) end
local function canvas(spec)
    local panel = {draws=0,screen=function() return screen end,show=noop,destroy=noop,text=noop,circle=noop}
    function panel:clear() self.images, self.rects, self.triangles = {}, 0, 0 end
    function panel:triangle() self.triangles = self.triangles+1 end
    function panel:begin() self:clear() end
    function panel:finish() self.draws = self.draws+1 end
    function panel:rect() self.rects = self.rects+1 end
    function panel:image(name,left,top,width,height,options)
        if self.error_next then self.error_next=nil;error('test interrupted frame') end
        self.images[name:match('[^/]+$')]={cx=left+width/2,cy=top+height/2,alpha=options and options.color and options.color[4]}
    end
    panel:clear()
    layers[spec.layer] = panel
    return panel
end
local fields = {}
for _,id in ipairs({'31f86165','49c250a6','4cbcc2a2','788b9753','3ccffa7f','c3a3f66c','d7a5d63e','4a893e74','3132608f'}) do
    fields[#fields+1]={id=id}
end
local values={n5jmvf=0,g5g7b9d='aa',dvpupm=32767,hhrfiqc=7,q6nx6da=true,jkcsuw=true}
local remote = 0
stingray={
    Application={main_world=function() return world end,worlds=function() return {world} end},
    Network={game_session=function() return session end, peer_id=function() return 'aa' end,
        object_info=function(name) if name=='omhdnm' then return {fields=fields} end end},
    GameSession={in_session=function() return true end,game_session_host=function() return 'ff' end,
        objects_owned_by=function(_,peer) if peer~='aa' then remote=remote+1 end; return {77} end,
        game_object_exists=function(_,id) return id==77 end,
        game_object_is_type=function(_,id,name) return id==77 and name=='omhdnm' end,
        game_object_field=function(_,id,field) if id==77 then return values[field] end end}
}
Gui={api=1,canvas=canvas}
HD2Data={mission=function() return mission end,player_ammo=function() return player end,aim=function() return aim end}
ModOptionsMenu={api=1,register_option=function() return true end,on_change=function(key,fn) settings[key]=fn end,get=noop}
print=function(text) if text:find('error:') then errors[#errors+1]=text end end
local function frames(count)
    for index=1,count do
        mission.now=mission.now+0.05
        update(0.05)
        if errors[1] and not errors[1]:find('test interrupted frame') then error(errors[1]) end
    end
end
require('mods/minimal_hud/main')
frames(1)
for _,option in ipairs({'bl_on','cmp_on','fld_on','veh_on','mech_on','tgt_on','pickup_on','tether_on'}) do set(option,false) end
frames(60)
local panel=assert(layers[63])
local function shown()
    assert(panel.images.ui_ret_dot and panel.images.ui_ret_dot.cx==960 and panel.images.ui_ret_dot.cy==540,'no centered APW-1 reticle')
end
local function hidden()
    assert(not next(panel.images) and panel.rects==0 and not next(layers[25].images),'unexpected reticle')
    assert(panel.triangles==0 and layers[25].triangles==0 and layers[25].rects==0)
end
local function ring(px,py)
    local image=assert(panel.images.ui_ret_ring)
    assert(image.cx==px and image.cy==py,'ring at '..image.cx..','..image.cy)
end
hidden()
aim.aiming=true;frames(1)
shown()
assert(panel.rects==0 and panel.triangles==4)
ring(984,560)
assert(panel.images.ui_ret_ring.alpha==math.floor(panel.images.ui_ret_dot.alpha*0.58+0.5))
local count=panel.draws
frames(3);assert(panel.draws==count)
aim.frozen=true;frames(1);hidden()
aim.frozen=false;frames(1);shown()
local vertices={}
local triangle=panel.triangle
function panel:triangle(...)
    triangle(self,...)
    vertices[self.triangles]={...}
end
for _,canvas_layer in ipairs({panel,layers[25]}) do
    local image=canvas_layer.image
    function canvas_layer:image(name,left,top,width,height,style)
        image(self,name,left,top,width,height,style)
        self.images[name:match('[^/]+$')].width=width
    end
end
set('ret_pos',2);frames(1);shown();ring(960,540)
set('ret_pos',3);frames(1);ring(984,560)
assert(panel.images.ui_ret_dot.cx==984 and panel.images.ui_ret_dot.cy==560)
set('ret_pos',1);frames(1);shown();ring(984,560)
local function wings(base_gap,diameter)
    local gap=base_gap+math.sqrt(24^2+20^2)*0.14
    local left,right=960-gap,960+gap
    local expected={
        {left-16.9,538.8,left-0.9,538.8,left+0.9,541.2},
        {left-16.9,538.8,left+0.9,541.2,left-15.1,541.2},
        {right+0.9,538.8,right+16.9,538.8,right+15.1,541.2},
        {right+0.9,538.8,right+15.1,541.2,right-0.9,541.2},
    }
    for index,coords in ipairs(expected) do
        for slot,value in ipairs(coords) do assert(math.abs(vertices[index][slot]-value)<0.001) end
    end
    assert(panel.images.ui_ret_dot.width==13.8 and panel.images.ui_ret_ring.width==diameter)
end
wings(21,18.6)
set('ret_timing',2);aim.aiming=false;frames(1);shown();ring(984,560);wings(24,20.4)
aim.aiming=true;frames(1);shown();ring(984,560);wings(21,18.6)
for style=1,4 do
    set('ret_sty',style);frames(1);shown()
    assert(panel.rects==(style==2 and 4 or 0) and panel.triangles==(style==1 and 4 or 0))
    if style==4 then assert(not panel.images.ui_ret_ring) else ring(984,560) end
end
set('ret_sty',1);set('ret_out',2);frames(1)
assert(layers[25].triangles==4 and layers[25].rects==0)
assert(layers[25].images.ui_ret_dot_bg.width==13.8 and layers[25].images.ui_ret_ring_bg)
set('ret_timing',3);frames(1);hidden()
aim.aiming=false;frames(1);shown()
set('ret_timing',1);frames(1);hidden()
aim.aiming=true;frames(1);shown()
set('ret_timing',2);aim.camera.y=3;frames(3);hidden()
aim.camera.y=0;frames(4);shown()
player.weapon=nil;frames(1);hidden()
player.weapon={slot='primary',entity=21,rounds=7,ammo_type='magazine'};frames(3);hidden()
player.weapon=rifle;frames(5);shown()
set('ret_on',false);frames(1);hidden()
set('ret_on',true);frames(1);shown()
panel.error_next=true;aim.aiming=false;frames(1);hidden()
assert(#errors==1 and errors[1]:find('reticle error:'))
frames(1);shown()
mission.in_mission=false;frames(1);hidden();shutdown()
assert(#errors==1 and remote==0)
local reticle=require('mods/minimal_hud/sniper_reticle').new()
local fov=1.15
local options={enabled=true,cv_ui=panel,cv_sh=layers[25],scr=screen,get_fov=function() return fov end}
mission.in_mission=true
local state={tid='b697955d'}
local function step()
    mission.now=mission.now+0.05
    reticle.step(mission.now,mission,player,aim,state,nil,options)
end
aim.aiming=false;step();hidden()
aim.aiming=true;step();shown();fov=0.37;step();hidden();fov=1.15;step();step();step();shown()
for _,tid in ipairs({'b697955d','a4eff4fa','30294946'}) do
    reticle.reset();state.tid=tid;step();shown()
end
for _,enabled in ipairs({false,true}) do
    options.include_marksman=enabled
    state.tid='15ae0889';step();hidden()
    for _,tid in ipairs({'6cc38f79','be9b793e'}) do
        state.tid=tid;step()
        if enabled then shown() else hidden() end
    end
end
options.show_mode=1
aim.aiming=false
state.tid='b697955d'
options.include_marksman=false
options.world=world
local calls=0
options.project_world=function(now,epoch,scene,scr,view,px,py,pz)
    assert(now==mission.now and epoch==mission.epoch and scene==world and scr==screen and view==aim)
    calls=calls+1
    return px,py
end
aim.target={x=1000.3,y=510.9,z=15}
aim.screen=nil
step();ring(1000.5,511)
assert(calls==1)
aim.screen={x=960,y=540}
aim.impact,aim.target={x=935,y=550,z=10},nil
step();ring(935,550)
screen.scale=2
aim.screen={x=3100,y=1080,depth=1}
step();ring(1550,540)
assert(calls==2)
aim.screen.depth=-1
step();ring(935,550)
screen.scale=1
aim.impact,aim.screen=nil,nil
aim.forward={x=0,y=1,z=0}
step();ring(960,540)
aim.forward.x=0.1
step();assert(panel.images.ui_ret_ring.cx<960 and panel.images.ui_ret_ring.cy==540)
aim.forward.z=0.1
step();assert(panel.images.ui_ret_ring.cy>540)
for index=1,20 do step() end
ring(960,540)
count=panel.draws
for index=1,60 do step() end
assert(panel.draws==count)
aim.forward.x=0.3
step();assert(panel.images.ui_ret_ring.cx<960)
aim.screen={x=975,y=552}
step();ring(975,552)
aim.frozen=true
aim.forward.x=-0.8
step();ring(960,540)
aim.screen=nil
aim.target={x=985,y=518,z=50}
step();ring(960,540);assert(calls==3)
options.enabled=false;step();hidden()
options.enabled,aim.frozen,aim.target=true,false,nil
step();ring(960,540)
assert(remote==0 and #errors==1)
return 'native wings, 4 styles, hip/aim, scope, 3 sniper IDs, opt-in DMR, no Eruptor, 3 sway tiers and idle dedup PASS'
