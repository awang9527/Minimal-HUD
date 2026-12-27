-- Performance anti-regression probe for v2.9.4 optimizations.

-- 1. Compass time-paced unit scan: 120 frames in 1s must not scale World.units_by_resource linearly with FPS
do
    local ubr_calls = 0
    local world_obj = {}
    local fake_sr = {
        World = {
            units_by_resource = function()
                ubr_calls = ubr_calls + 1
                return {}
            end,
        },
        Unit = {
            alive = function() return true end,
            world_position = function() return { x = 0, y = 0, z = 0 } end,
        },
        Application = {
            worlds = function() return { world_obj } end,
            main_world = function() return world_obj end,
        },
        IdString64 = {
            from_hex = function(h) return h end,
        },
    }
    local cmp = require('mods/minimal_hud/compass').new(fake_sr)
    local cv = {
        begin = function() end,
        finish = function() end,
        clear = function() end,
        rect = function() end,
        triangle = function() end,
        text = function() end,
        image = function() end,
    }
    local opts = {
        cv_sh = cv, cv_ui = cv, scene_ok = true, res_age = 10,
        world = world_obj, scr = { w = 1920, h = 1080 }, sc = 1,
        show_pins = false, show_mate_pins = false, host_gs = false,
    }
    local mis = { in_mission = true, epoch = 1 }
    local me = { life = 'alive', position = { x = 0, y = 0, z = 0 } }
    local aim = { camera = { x = 0, y = 0, z = 1.6 }, forward = { x = 0, y = 1, z = 0 } }
    for i = 1, 120 do
        cmp.step(10.0 + i * (1 / 120), mis, me, aim, nil, opts)
    end
    -- 1 second at 40ms cadence = ~25 ticks * 8 hashes = ~200 calls (vs 960 calls uncapped at 120 FPS)
    assert(ubr_calls <= 240, 'expected compass scan time-paced <=240 calls/s at 120 FPS, got ' .. tostring(ubr_calls))
    assert(ubr_calls >= 160, 'expected compass scan active >=160 calls/s, got ' .. tostring(ubr_calls))
end

-- 2. Target HUD: D.marks() throttled & unchanged frames skip canvas:begin()
do
    local marks_calls, begin_calls = 0, 0
    local D = {
        on = function() return { active = function() return true end, unsubscribe = function() end } end,
        marks = function()
            marks_calls = marks_calls + 1
            return {
                { entity = 501, enemy = true, type = '9E2E17F2CCCCAFDD', age = 1, health = 3000, position = { x = 0, y = 30, z = 0 } }
            }
        end,
    }
    local tgt = require('mods/minimal_hud/target_hud').new()
    local cv = {
        begin = function() begin_calls = begin_calls + 1 end,
        finish = function() end,
        clear = function() end,
        rect = function() end,
        triangle = function() end,
        text = function() end,
        screen = function() return { w = 1920, h = 1080, scale = 1 } end,
    }
    local proj = function() return 960, 420 end
    local mis = { in_mission = true, epoch = 1 }
    local me = { life = 'alive', position = { x = 0, y = 0, z = 0 } }
    local aim = { camera = { x = 0, y = 0, z = 1.6 }, forward = { x = 0, y = 1, z = 0 } }
    local opts = {
        canvas = cv, on = true, aim = aim, marks_on = true, zones_on = false,
        t1 = true, t2 = true, t3 = true, t4 = true,
        scr = { w = 1920, h = 1080 }, project_world = proj, lang = 1,
    }
    -- 60 frames over 1 second with static target
    HD2Data = D
    for i = 1, 60 do
        tgt.step(20.0 + i * (1 / 60), 1 / 60, mis, me, opts)
    end
    HD2Data = nil
    assert(marks_calls > 0 and begin_calls > 0, 'target probe did not run')
    assert(marks_calls <= 25, 'expected D.marks() throttled <=25/s at 60 FPS, got ' .. tostring(marks_calls))
    assert(begin_calls <= 3, 'expected static target HUD to skip unchanged redraws (<=3), got ' .. tostring(begin_calls))
end

-- 3. Field HUD: skipped frames under 30 Hz gate do zero projection
do
    local proj_calls, begin_calls = 0, 0
    local fh = require('mods/minimal_hud/field_hud').new()
    local cv = {
        begin = function() begin_calls = begin_calls + 1 end,
        finish = function() end,
        clear = function() end,
        rect = function() end,
        triangle = function() end,
        text = function() end,
        screen = function() return { w = 1920, h = 1080, scale = 1 } end,
    }
    local ents = {
        { kind = 'sentry', type = 'abcd', name = 'Gatling Sentry', position = { x = 0, y = 20, z = 0 }, health = 500, health_max = 500 },
    }
    local mis = { in_mission = true, epoch = 1 }
    local me = { life = 'alive', position = { x = 0, y = 0, z = 0 } }
    local aim = { camera = { x = 0, y = 0, z = 1.6 }, forward = { x = 0, y = 1, z = 0 } }
    local opts = {
        cv = cv, enabled = true, hz = 30, scr = { w = 1920, h = 1080 },
        project_world = function() proj_calls = proj_calls + 1; return 960, 500 end,
    }
    for i = 1, 60 do
        fh.step(30.0 + i * (1 / 120), mis, me, aim, ents, opts, 1.0)
    end
    -- 0.5 seconds at 120 FPS with 30 Hz gate -> ~16 projections instead of 60
    assert(proj_calls <= 20, 'expected field_hud early gate <=20 projections in 0.5s, got ' .. tostring(proj_calls))
    assert(begin_calls == 1, 'expected static field_hud 1 canvas build, got ' .. tostring(begin_calls))
end

local function noop() end
local function vec(px, py, pz) return {x=px, y=py, z=pz} end
local world, mission = {}, {in_mission=true, epoch=1}
local screen = {w=1920, h=1080, scale=1}
local me = {life='alive', position=vec(0,0,0), peer='aa'}
local view = {camera=vec(0,0,1.6), forward=vec(0,1,0)}
local function canvas()
    return {
        draws=0, clears=0, begin=function(self) self.draws=self.draws+1 end,
        finish=noop, clear=function(self) self.clears=self.clears+1 end,
        image=noop, text=noop, rect=noop, circle=noop, triangle=noop,
        screen=function() return screen end,
    }
end

do
    local buffers, projections, rear, offset = 0, 0, 0, 0
    local front, behind, far, camera = vec(0,20,0), vec(0,-20,0), vec(0,120,0), {}
    local front_alive, pos_front, pos_behind, pos_far = true, 0, 0, 0
    local engine = {
        Application={worlds=function() return {world} end, back_buffer_size=function()
            buffers=buffers+1; return 1920,1080
        end},
        World={units=function() return {camera} end, units_by_resource=function(_, resource)
            if resource=='cc102a849e8930ef' then return {front,behind,far} end
        end},
        Unit={alive=function(unit) return unit~=front or front_alive end, world_position=function(unit)
            if unit==front then pos_front=pos_front+1
            elseif unit==behind then pos_behind=pos_behind+1
            elseif unit==far then pos_far=pos_far+1 end
            return unit
        end,
            num_cameras=function() return 1 end, camera=function() return camera end},
        Camera={world_position=function() return view.camera end, world_to_screen=function(_, point)
            projections=projections+1
            if point.y<0 then rear=rear+1 end
            return vec(800+offset,500,1)
        end},
        IdString64={from_hex=function(hex) return hex end}, Vector3=vec,
    }
    local supply = require('mods/minimal_hud/supply_3d').new(engine)
    local opts = {cv=canvas(), world=world, scene_ok=true, hz=60}
    for index=1,20 do
        assert(supply.project_world(40,1,world,screen,view,0,20,1)==800)
    end
    assert(buffers==1 and projections==20, 'shared back buffer')
    for index=1,30 do
        offset=index%2==0 and 0.38 or -0.38
        supply.step(40+index/120,mission,me,view,opts,1)
    end
    assert(buffers==1 and rear==0 and projections==35 and opts.cv.draws==1, 'supply culling, pacing or jitter')
    assert(pos_behind==1 and pos_far==1 and pos_front==16,
        'supply pre-cull failed: front='..pos_front..' behind='..pos_behind..' far='..pos_far)
    offset=2
    supply.step(40.30,mission,me,view,opts,1)
    assert(opts.cv.draws==2, 'pickup movement')
    front_alive=false
    supply.step(40.35,mission,me,view,opts,1)
    assert(opts.cv.clears==1, 'picked-up item did not clear canvas')
    supply.project_world(40.51,1,world,screen,view,0,20,1)
    assert(buffers==2, 'back buffer expiration')
    supply.project_world(40.52,1,world,{w=960,h=540,scale=2},view,0,20,1)
    assert(buffers==3, 'back buffer resize')

    -- Native Full FPS (hz=0) with repeated Hub mission.now + advancing render_t/frame_seq
    front_alive = true
    pos_front, pos_behind, pos_far, projections = 0, 0, 0, 0
    local opts_nat = {cv=canvas(), world=world, scene_ok=true, hz=0, render_t=50}
    local cam_reads = 0
    local orig_cpos = engine.Camera.world_position
    engine.Camera.world_position = function() cam_reads = cam_reads + 1; return view.camera end
    local nat_sup = require('mods/minimal_hud/supply_3d').new(engine)
    for index = 1, 30 do
        nat_sup.begin_frame(index)
        opts_nat.render_t = 50 + index / 120
        offset = index % 2 == 0 and 0.38 or -0.38
        nat_sup.step(50.0, mission, me, view, opts_nat, 1)
    end
    assert(projections == 30 and pos_behind == 1 and pos_far == 1 and pos_front == 31 and cam_reads == 30 and opts_nat.cv.draws == 1,
        'native supply fps failed: proj='..projections..' cam='..cam_reads..' draws='..opts_nat.cv.draws..' f='..pos_front..' b='..pos_behind..' far='..pos_far)
    for index = 31, 35 do
        nat_sup.begin_frame(index)
        opts_nat.render_t = 50 + index / 120
        offset = offset + 2
        nat_sup.step(50.0, mission, me, view, opts_nat, 1)
    end
    assert(projections == 35 and opts_nat.cv.draws == 6, 'native supply moving redraw failed: '..opts_nat.cv.draws)
    engine.Camera.world_position = orig_cpos
    engine.Application.back_buffer_size = function() return 3840,2160 end
    local smooth = require('mods/minimal_hud/supply_3d').new(engine)
    local high = {cv=canvas(), world=world, scene_ok=true, hz=0}
    high.cv.screen = function() return {w=1920,h=1080,scale=2} end
    high.cv.image = function(self, slug, left, top, width) self.center = left + width / 2 end
    local function track(frame, shift)
        offset = 800 + 2 * shift
        high.render_t = 60 + frame / 120
        smooth.begin_frame(frame, high.render_t)
        smooth.step(60, mission, me, view, high, 1)
    end
    track(1, 0)
    track(2, 1)
    for index = 1, 12 do
        local shift = 1 + index * 0.3
        track(index + 2, shift)
        assert(high.cv.draws == index + 2 and math.abs(high.cv.center - 800 - shift) < 0.00001, '4K supply freeze or snapping')
    end
    track(15, 4.68)
    assert(high.cv.draws == 15, '4K physical pixel threshold')
    for frame = 16, 40 do track(frame, 4.68) end
    for frame = 41, 70 do track(frame, 4.68 + (frame % 2 == 0 and 0.38 or -0.38)) end
    assert(high.cv.draws == 15, '4K supply jitter after motion')
end

do
    local field = require('mods/minimal_hud/field_hud').new()
    local calls, rear, jitter = 0, 0, 0
    local entities = {
        {kind='sentry',position=vec(0,20,0),health=500,health_max=500,ammo={rounds=5,capacity=10}},
        {kind='sentry',position=vec(0,-20,0),health=500,health_max=500},
    }
    local opts = {cv=canvas(),scr=screen,hz=60,project_world=function(_,_,_,_,_,px,py)
        calls=calls+1
        if py<0 then rear=rear+1 end
        return 820+jitter,500-jitter
    end}
    for index=1,30 do
        jitter=index%2==0 and 0.38 or -0.38
        field.step(50+index/120,mission,me,view,entities,opts,1)
    end
    assert(rear==0 and calls==15 and opts.cv.draws==1, 'field culling, pacing or jitter')
    entities[1].health=400
    field.step(50+31/120,mission,me,view,entities,opts,1)
    assert(opts.cv.draws==2, 'field HP feedback')
    entities[1].ammo=nil
    field.step(50+33/120,mission,me,view,entities,opts,1)
    assert(opts.cv.draws==3, 'stale pooled ammo')
end

do
    local target = require('mods/minimal_hud/target_hud').new()
    local jitter, damage = 0, nil
    local mark={entity=501,type='1A7FCDFF98C664B0',enemy=true,health=2400,position=vec(0,30,0)}
    HD2Data={marks=function() return {mark} end, on=function(event,handler)
        if event=='entity_damaged' then damage=handler end
        return {active=function() return true end,unsubscribe=noop}
    end}
    local opts={canvas=canvas(),scr=screen,aim=view,on=true,t3=true,load_level=1,
        project_world=function() return 960+jitter,420 end}
    for index=1,120 do target.step(60+index/60,1/60,mission,me,opts) end
    assert(opts.canvas.draws==1, 'static target redraws: '..opts.canvas.draws)
    for index=1,30 do
        jitter=index%2==0 and 0.38 or -0.38
        target.step(62+index/120,1/120,mission,me,opts)
    end
    assert(opts.canvas.draws==1, 'subpixel target jitter')
    jitter=10
    target.step(62.26,0.01,mission,me,opts)
    target.step(62.27,0.01,mission,me,opts)
    assert(opts.canvas.draws==2, 'position-only rate gate')
    damage({entity_id=501,entity={pos=mark.position},type=mark.type,local_attacker=true,enemy=true,
        damage=300,health=2100,max_health=2400,time=62.27})
    target.step(62.275,0.005,mission,me,opts)
    assert(opts.canvas.draws==3, 'combat feedback delayed by position gate')
    HD2Data=nil
end

do
    local compass = require('mods/minimal_hud/compass').new({})
    local opts={cv_sh=canvas(),cv_ui=canvas(),scr=screen,sc=1,scene_ok=false}
    for index=1,60 do
        view.forward.x=math.tan(math.rad(index%2==0 and 0.1 or -0.1))
        compass.step(70+index/120,mission,me,view,nil,opts)
    end
    assert(opts.cv_sh.draws==1 and opts.cv_ui.draws==1, 'compass jitter across north')
    view.forward.x=math.tan(math.rad(2))
    compass.step(70.53,mission,me,view,nil,opts)
    assert(opts.cv_sh.draws==2 and opts.cv_ui.draws==2, 'compass rotation')
    view.forward.x=0
end

do
    local scans, reads, aim_calls = 0, 0, 0
    local session, gun = {}, {}
    local resource = '8dc91f277c6096ee'
    local engine = {
        Application={main_world=function() return world end,worlds=function() return {world} end},
        World={create_line_object=function() return {} end,destroy_line_object=noop,
            units_by_resource=function(_,hash)
                if hash==resource then scans=scans+1; return {gun} end
                return {}
            end},
        Unit={alive=function(unit) return unit==gun end,debug_name=function() return '#ID['..resource..']' end,
            num_scene_graph_items=function() return 3 end,has_node=function() return true end,node=function() return 2 end,
            world_position=function(_,node)
                if node==2 then reads=reads+1 end
                return vec(0,0.2,1.42)
            end},
        IdString64={from_hex=function(hex) return hex end}, Vector3=vec, Color=function() return {} end,
        LineObject={add_line=noop,reset=noop,dispatch=noop},
        Network={game_session=function() return session end,peer_id=function() return 'aa' end},
        GameSession={in_session=function() return true end,game_session_host=function() return 'ff' end,
            objects_owned_by=function() return {3} end,game_object_exists=function(_,id) return id==3 end,
            game_object_is_type=function(_,id,kind) return id==3 and kind=='zoaemkb' end},
    }
    local blast=require('mods/minimal_hud/blast_adapter').new(engine)
    local weapon={last_id=3,last_slot='primary',bound={id=3,t={id='15ae0889'}}}
    me.weapon={entity=3,slot='primary'}
    view.aiming=true
    local opts={aim=view,on=true,primary=true,blast=false,landing=false,arc=false,support_mode=3}
    local hub={aim=function() aim_calls=aim_calls+1; return view end}
    local function frame(index)
        blast.step(80+index/60,mission,me,weapon,hub,opts,1,12)
        assert(blast.status=='DRAWING','blast status '..blast.status)
    end
    for index=1,20 do frame(index) end
    assert(aim_calls==0 and scans==1 and reads>=20,'muzzle cache scans='..scans..' reads='..reads)
    gun={}
    frame(21); frame(22)
    assert(scans==2 and reads>=22,'dead muzzle rescan')
    blast.shutdown()
end

do
    local field_polls, dispatches, line_adds = 0, 0, 0
    local pin_active = 0
    local t_world, t_line = {}, {}
    local engine = {
        Application={main_world=function() return t_world end, worlds=function() return {t_world} end},
        World={create_line_object=function() return t_line end, destroy_line_object=noop},
        LineObject={
            reset=noop,
            add_line=function() line_adds=line_adds+1 end,
            dispatch=function() dispatches=dispatches+1 end,
        },
        Network={
            game_session=function() return 'sess' end,
            peer_id=function() return 'me' end,
            object_info=function(kind)
                if kind=='vvhx8ga' then
                    return {fields={{id='4b7fae39',name='wfxoobb'},{id='b463e168',name='kv9qrhc'}}}
                elseif kind=='un6y1d' then
                    return {fields={{id='00000001',name='u4d1h9a'}}}
                end
            end,
        },
        GameSession={
            in_session=function() return true end,
            objects_owned_by=function() return {101} end,
            game_object_exists=function() return true end,
            game_object_is_type=function(_,id,kind) return (id==101 and kind=='un6y1d') or (id==202 and kind=='vvhx8ga') end,
            game_object_field=function(_,id,field)
                if id==101 then return 202 end
                if field=='kv9qrhc' then field_polls=field_polls+1; return pin_active end
                if field=='wfxoobb' then return vec(80,0,2) end
            end,
        },
        Vector3=vec,
        Color=function(a,r,g,b) return {r,g,b,a} end,
    }
    local tether = require('mods/minimal_hud/waypoint_tether').new(engine)
    local t_aim = {aiming=false, camera=vec(-3,-3,2), forward=vec(1,0,0)}
    local t_opts = {on=true, style=1, color=1, xray=2, alpha=90, load_level=0}
    for i=1,60 do
        tether.step(90+i/120, mission, me, t_aim, t_opts, t_world)
    end
    assert(not tether.active and dispatches==0 and field_polls<=10,
        'idle pin poll throttle failed: polls='..field_polls..' dispatches='..dispatches)
    pin_active, field_polls, dispatches = 1, 0, 0
    for i=1,60 do
        tether.step(91+i/120, mission, me, t_aim, t_opts, t_world)
    end
    -- xray=2 dispatches both depth-tested and x-ray LineObjects (30 ticks * 2 = ~60 dispatches)
    assert(tether.active and field_polls<=10 and dispatches>=50 and dispatches<=70,
        'tether 60Hz cap/poll failed: polls='..field_polls..' dispatches='..dispatches)
    local before = line_adds
    tether.step(92.0, mission, me, t_aim, t_opts, t_world)
    local fwd_lines = line_adds - before
    t_aim.forward = vec(-1,0,0)
    before = line_adds
    tether.step(92.1, mission, me, t_aim, t_opts, t_world)
    local away_lines = line_adds - before
    assert(tether.active and away_lines <= fwd_lines - 25,
        'beacon rear cull failed: fwd='..fwd_lines..' away='..away_lines)
    tether.shutdown()
end

return '9 perf checks: supply pre-cull/field culling, target combat, compass jitter, muzzle reuse, tether cap/poll/cull PASS'
