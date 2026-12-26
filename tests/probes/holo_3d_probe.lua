local avatar, camera = {}, {}
local spine = {x=1,y=3,z=1.32}
local facing = {x=0,y=1,z=0}
local fov, projections, bad_vectors = math.rad(60), 0, 0
aim.forward = {x=0,y=1,z=0}
aim.camera.z = 1.8
stingray.World = {units=function() return {avatar} end}
stingray.Unit = {
    alive=function(unit) return unit == avatar end,
    has_node=function(_, name) return name == 'attach_headlight' or name == 'spine3' end,
    node=function(_, name) if name == 'spine3' then return 3 end end,
    world_position=function(_, bone) return bone == 3 and spine or player.position end,
    world_pose=function() return facing end,
    num_cameras=function() return 1 end,
    camera=function() return camera end,
}
stingray.Matrix4x4 = {y=function(matrix) return matrix end}
stingray.Vector3 = setmetatable({to_elements=function() bad_vectors=bad_vectors+1 end},
    {__call=function(_, px, py, pz) return {x=px,y=py,z=pz} end})
local function pinhole(point)
    local focal = screen.h * 0.5 / math.tan(fov * 0.5)
    local factor = focal / (point.y - aim.camera.y)
    return {x=960+(point.x-aim.camera.x)*factor, y=540+(point.z-aim.camera.z)*factor, z=1}
end
stingray.Camera = {
    world_position=function() return aim.camera end,
    vertical_fov=function() return fov end,
    world_to_screen=function(_, point)
        projections = projections + 1
        return pinhole(point)
    end,
}
local module = require('mods/minimal_hud/holo_anchor')
local create = module.new
local plane, pack, riding
module.new = function(engine)
    local instance = create(engine)
    local step = instance.step
    instance.step = function(now, dt, state, me, view, opts)
        if pack ~= nil then opts.has_pack = pack end
        if riding ~= nil then opts.riding_veh = riding end
        plane = step(now, dt, state, me, view, opts)
        return plane
    end
    return instance
end
require('mods/minimal_hud/main')
frames(1)
set('holo_3d', false)
frames(60)
local bars = layers[26]
local function flat()
    local px, py, scale = plane.pt(0,0)
    local right, bottom = plane.pt(166,128)
    assert(not plane.active and plane.w3d == 0 and px == 1116 and py == 644 and scale == 1)
    assert(right == px+166 and bottom == py+128 and bars.triangles == 66)
end
flat()
set('holo_3d', true)
frames(40)
assert(plane.active and plane.w3d == 1 and projections >= 4, 'native projection')
local left, top, near = plane.pt(0,28)
local right, upper, far = plane.pt(166,28)
local _, lower_left = plane.pt(0,33.5)
local _, lower_right = plane.pt(166,33.5)
assert(right > left and top > upper and near > far and lower_left-top > lower_right-upper)
local middle = pinhole({x=1.56+83*0.00268*math.cos(math.rad(18)),
    y=2.82+83*0.00268*math.sin(math.rad(18)),z=1.46-64*0.00268})
local mx, my = plane.pt(83,64)
assert(math.abs(mx-middle.x)<0.001 and math.abs(my-(1080-middle.y))<0.001, 'exact homography')
spine.z = 0.48
frames(1)
local _, crouch = plane.pt(0,28)
assert(crouch > top and plane.dz > 0.48)
frames(40)
assert(select(2,plane.pt(0,28)) > crouch and plane.dz < 0.481)
spine.z = 1.32
frames(40)
player.position.x, spine.x, aim.camera.x = 11, 11, 11
frames(1)
assert(math.abs(plane.pt(0,28)-left)<0.001, 'root trails sprint')
pack = true
frames(1)
local gliding = plane.pt(0,28)
assert(gliding > left and plane.side > 0 and plane.side < 0.11)
frames(40)
assert(plane.pt(0,28)>gliding and plane.side>0.109)
pack = false
aim.forward = {x=0.15,y=0.98,z=0.1}
frames(1)
assert(math.abs(plane.sway_r)>0 and math.abs(plane.sway_r)<=0.039 and math.abs(plane.sway_u)>0)
aim.forward = {x=0,y=1,z=0}
facing.x, facing.y = 1, 1
frames(40)
assert(plane.phi > math.rad(18) and plane.sway_r == 0)
set('holo_follow',0)
frames(40)
assert(math.abs(plane.phi-math.rad(18))<0.001)
set('holo_follow',60)
facing.x, facing.y = 0,-1
frames(40)
assert(math.abs(plane.phi-math.rad(18))<0.001 and plane.pt(166,0)>plane.pt(0,0))
set('holo_tilt',0)
frames(1)
assert(math.abs(plane.phi) < 0.000001)
set('holo_tilt',18)
aim.aiming = true
frames(25)
assert(plane.ads_t > 0.99)
local function exit()
    frames(1)
    assert(plane.w3d > 0 and plane.w3d < 1, 'smooth exit')
    frames(15)
    flat()
end
aim.camera.y = 3
exit()
aim.camera.y = 0
frames(25)
fov = 0.5
exit()
fov = math.rad(60)
aim.aiming = false
frames(25)
riding = true
exit()
riding = false
frames(25)
player.life = 'dead'
exit()
player.life = 'alive'
aim.camera.x = 12
frames(40)
assert(plane.w3d == 1 and math.abs(plane.pt(0,0)-1038)<0.001)
aim.camera.x, aim.camera.z = 8, 3
frames(30)
assert(plane.w3d == 1)
for _, lu in ipairs({0,166}) do
    for _, lv in ipairs({0,128}) do
        local px, py = plane.pt(lu,lv)
        assert(px>=1038 and px<=1856.001 and py>=16 and py<=1064.001)
    end
end
aim.camera.x, aim.camera.z = 11, 1.8
frames(40)
local draws = {}
for _, layer in ipairs({64,70,78,82,86}) do draws[layer] = layers[layer].draws end
for index=1,60 do
    frames(1)
    assert(bars.triangles == 66 and plane.w3d == 1)
    for layer, count in pairs(draws) do assert(layers[layer].draws == count, 'redraw '..layer) end
end
shutdown()
assert(remote == 0 and #errors == 0 and bad_vectors == 0)
return '2D parity, projection, motion, guards, bounds, 60 static frames / zero UI redraws PASS'
