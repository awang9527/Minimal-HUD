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
end
shown()
assert(panel.rects==4 and panel.images.ui_ret_ring.cx==960)
local count=panel.draws
frames(3);assert(panel.draws==count)
aim.aiming=true
frames(1);shown();assert(panel.images.ui_ret_ring.cx==984 and panel.images.ui_ret_ring.cy==560)
for style=1,4 do
    set('ret_sty',style);frames(1);shown()
    assert(panel.rects==(style<=2 and 4 or 0))
end
set('ret_sty',1);set('ret_out',2);frames(1);assert(layers[25].images.ui_ret_dot_bg)
set('ret_show',3);frames(1);hidden()
aim.aiming=false;frames(1);shown()
set('ret_show',2);frames(1);hidden()
aim.aiming=true;frames(1);shown()
set('ret_show',1);aim.camera.y=3;frames(3);hidden()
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
step();shown();fov=0.37;step();hidden();fov=1.15;step();step();step();shown()
for _,tid in ipairs({'a4eff4fa','30294946','6cc38f79'}) do
    reticle.reset();state.tid=tid;step();shown()
end
state.tid='be9b793e';step();hidden();options.include_marksman=true;step();shown()
return 'APW-1 frame + 4 styles + aim/hip + scope + switch + retry + other reticles PASS'
