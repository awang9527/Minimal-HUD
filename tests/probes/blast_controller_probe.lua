local function noop() end
local function vec(px, py, pz) return {x=px, y=py, z=pz} end
io.open = noop
local errors, callbacks, textures, decals = {}, {}, {}, {}
print = function(message)
    if message:find('error:', 1, true) then errors[#errors+1] = message end
end

local world, session, gun = {}, {}, {}
local mission = {in_mission=true, epoch=1}
local me = {alive=true, entity=1, position=vec(0,0,0), weapon={entity=3, slot='primary'}}
local aim = {camera=vec(0,0,1.6), forward=vec(0,1,0), aiming=true, avatar=1, weapon=3,
    camera_hit=true, camera_point=vec(0,30,1.6), impact=vec(0,30,1.42)}
local opts = {on=true, blast=true, landing=true, arc=true, inner=true, primary=true,
    strat=true, hazards=true, nades=true, nade_blast=true, support_mode=2, glow=3, ring_style=2}
local binding = {last_id=3, last_slot='primary', bound={id=3, t={id='15ae0889'}}}
local weapon = {get_wm=function() return binding end}
local resource = '8dc91f277c6096ee'
local catalog_calls, world_scans, remote, spawned, lines, dispatches = 0, 0, 0, 0, 0, 0
local engine = {
    D = {
        aim=function() return aim end,
        on=function(event, fn) callbacks[event]=fn; return event end,
        off=function(event) callbacks[event]=nil end,
        stratagem_catalog=function()
            catalog_calls = catalog_calls + 1
            return {{type=98, internal='MiniMissile'}}
        end,
    },
    Application = {
        main_world=function() return world end,
        worlds=function() world_scans=world_scans+1; return {world} end,
        can_get=function(kind) return kind=='texture' end,
    },
    World = {
        create_line_object=function() return {} end, destroy_line_object=noop,
        units_by_resource=function(_, hash) return hash==resource and {gun} or {} end,
        spawn_unit=function(_, hash)
            local unit = {}
            decals[unit] = hash
            spawned = spawned + 1
            return unit
        end,
        destroy_unit=function(_, unit) decals[unit]=nil end,
    },
    Unit = {
        alive=function(unit) return unit==gun or decals[unit]~=nil end,
        debug_name=function() return '#ID['..resource..']' end,
        num_scene_graph_items=function() return 3 end, has_node=function() return true end,
        node=function() return 2 end, world_position=function() return vec(0,0.2,1.42) end,
        num_meshes=function() return 1 end, mesh=function(unit) return unit end,
        set_local_position=noop, set_local_scale=noop, set_local_rotation=noop,
    },
    Mesh={material=function(mesh) return mesh end, refresh_instance_hash=noop},
    Material={set_scalar=noop, set_texture=function(unit, key, hash)
        if decals[unit] and key=='color_map' then textures[hash]=unit end
    end},
    IdString64={from_hex=function(hex) return hex end}, Vector3=vec,
    Quaternion={from_elements=function() return {} end}, Color=function(alpha) return alpha end,
    LineObject={reset=noop, dispatch=function() dispatches=dispatches+1 end,
        add_line=function(_, alpha, first, last)
            if alpha>0 and (first.x~=last.x or first.y~=last.y or first.z~=last.z) then lines=lines+1 end
        end},
    Network={game_session=function() return session end, peer_id=function() return 'aa' end},
    GameSession={
        in_session=function(key) return key==session end, game_session_host=function() return 'ff' end,
        objects_owned_by=function(_, peer)
            if peer~='aa' then remote=remote+1; return {} end
            return {3}
        end,
        game_object_exists=function(_, id) return id==3 end,
        game_object_is_type=function(_, id, kind) return id==3 and kind=='zoaemkb' end,
    },
}

local core_name = 'mods/minimal_hud/blast_core'
local make_core = require(core_name)
local seat_only
package.loaded[core_name] = function(host)
    local core = make_core(host)
    local in_hand = core.mdl.in_hand
    core.mdl.in_hand = function(now, key, peer, camera, seated)
        seat_only = seated
        return in_hand(now, key, peer, camera, seated)
    end
    return core
end
local controller = require('mods/minimal_hud/blast_adapter').create_controller(engine)
local time = 80
local function frame(expected, vehicle)
    time = time + 0.05
    controller.frame(time, mission, me, weapon, opts, vehicle, world)
    assert(not errors[1], errors[1])
    assert(rawget(_G, 'frame_live_world')==nil, 'world cache leaked into globals')
    assert(controller.status()==expected, 'expected '..expected..', got '..controller.status())
end

for index=1,20 do
    aim.impact.y = 30 + index/100
    frame('DRAWING')
end
assert(world_scans==0, 'live world not cached by the adapter')
assert(lines>0 and dispatches>0, 'no visible lines dispatched')
local tex = require('mods/minimal_hud/blast_assets').tex
local outer, inner = textures[tex.s3_outer[1]], textures[tex.s3_fill[1]]
assert(spawned>=2 and outer and inner and outer~=inner, 'missing textured blast decals')
assert(catalog_calls==1, 'battle did not synchronize the Hub catalog')
for _, kind in ipairs({'silo_pod','solo_silo'}) do
    local event = {type=kind, entity_id=4195873, mission=mission.epoch, position=vec(1,2,3)}
    callbacks.entity_spawned(event)
    callbacks.entity_died(event)
end
local camera = aim.camera
aim.camera = setmetatable({}, {__index=function() error('unreadable camera') end})
frame('WAIT CAM')
aim.camera = camera
frame('DRAWING')
seat_only = nil
frame('IDLE', {is_active=function() return true end, active_slug=function() return 'grenadier_battlement' end})
assert(seat_only==true, 'grenadier must use seat-only weapon lookup')
frame('DRAWING')
opts.on = false
frame('DISABLED')
assert(next(callbacks)==nil and remote==0, 'active subscriptions or remote guest scans')
controller.shutdown()
assert(next(decals)==nil and not errors[1], errors[1] or 'leaked decals')
return 'production blast controller: lines, decals, catalog, Silo, camera, seat, disable, remote=0 PASS'
