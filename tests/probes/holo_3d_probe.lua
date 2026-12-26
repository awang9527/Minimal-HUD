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
local weapons = require('mods/minimal_hud/weapon_state')
local stages = require('mods/minimal_hud/reload_stages')
local new_weapon, stage, cooling, label = weapons.new
local marks = {0.3,0.72}
weapons.new = function()
    local reader = new_weapon()
    local evaluate = reader.evaluate
    reader.evaluate = function(...)
        local state = evaluate(...)
        if stage then
            state.arc_mode = stage == 'paused' and 'ballistic' or 'reload'
            state.arc_frac, state.stage_saved_frac, state.stage_marks = 0.5, 0.3, marks
            state.stage_active, state.stage_idx, state.stage_total, state.stage_rem_sec = stage, 1, 3, 1.5
            state.bg_heat_show, state.bg_heat2_show, state.bg_heat_count = cooling, cooling, cooling and 2 or 0
            state.bg_heat_slot, state.bg_heat2_slot = 'primary', 'secondary'
            state.bg_heat_frac, state.bg_heat2_frac = 0.5, 0.75
            label = stages.format_label(state)
        end
        return state
    end
    return reader
end
require('mods/minimal_hud/main')
frames(1)
local arc, nums = layers[22], layers[70]
local triangle, finish = arc.triangle, arc.finish
function arc:triangle(px, py, ...)
    if self.triangles == 0 then self.first_x, self.first_y, self.visible = px, py, 0 end
    if px ~= 0 then self.visible = self.visible + 1 end
    triangle(self, px, py, ...)
end
function arc:finish()
    assert(self.triangles == 480, 'arc triangle count '..self.triangles)
    finish(self)
end
function nums:text(value, px, py, style)
    if value == label then self.label, self.lx, self.ly, self.size = value, px, py, style.size end
end
local function close(actual, expected)
    assert(math.abs(actual-expected)<0.001, tostring(actual)..' ~= '..expected)
end
local function centered()
    local px, py, scale = plane.arc_pt(0,0)
    assert(not plane.arc_active and plane.arc_w3d == 0 and px == 960 and py == 548 and scale == 1)
    assert(arc.triangles == 480)
end
local function projected_arc()
    assert(plane.arc_active and plane.arc_w3d == 1 and arc.triangles == 480)
    local px, py, scale = plane.arc_pt(0,0)
    local ux, uy, us = plane.pt(plane.u_arc,plane.v_arc)
    close(px,ux); close(py,uy); close(scale,us)
    local function edge(angle)
        return select(3,plane.arc_pt(52*math.cos(math.rad(angle)),52*math.sin(math.rad(angle))))
    end
    assert(edge(129)>edge(51))
end
local function glide_in(cluster_active)
    assert(plane.arc_w3d == 1)
    local start_x, start_y = plane.arc_pt(0,0)
    local distance = (start_x-960)^2 + (start_y-548)^2
    for index=1,15 do
        frames(1)
        local px, py = plane.arc_pt(0,0)
        local remaining = (px-960)^2 + (py-548)^2
        assert(remaining <= distance and (distance == 0 or remaining < distance))
        distance = remaining
        if index == 1 then
            assert(plane.arc_w3d > 0 and plane.arc_w3d < 1)
            if not cluster_active then assert(plane.w3d > 0 and plane.w3d < 1) end
        end
        if cluster_active then assert(plane.w3d == 1) end
        if not aim.aiming then
            close(px,960+(start_x-960)*plane.arc_w3d)
            close(py,548+(start_y-548)*plane.arc_w3d)
        end
    end
    centered()
end
local function glide_out()
    frames(1)
    assert(plane.arc_w3d > 0 and plane.arc_w3d < 1)
    frames(24)
    projected_arc()
end
set('holo_3d', false)
frames(60)
local bars = layers[26]
local function flat()
    centered()
    local px, py, scale = plane.pt(0,0)
    local right, bottom = plane.pt(166,128)
    assert(not plane.active and plane.w3d == 0 and px == 1116 and py == 644 and scale == 1)
    assert(right == px+166 and bottom == py+128 and bars.triangles == 66)
end
flat()
local flat_x, flat_y = arc.first_x, arc.first_y
assert(flat_x > 0 and flat_y > 0)
set('holo_3d', true)
frames(40)
assert(plane.active and plane.w3d == 1 and projections >= 4, 'native projection')
projected_arc()
local first_x, first_y = plane.arc_pt(flat_x-960,flat_y-548)
close(arc.first_x,first_x); close(arc.first_y,first_y)
set('holo_arc_3d', false)
glide_in(true)
set('holo_arc_3d', true)
glide_out()
local before_freeze = nums.draws
aim.frozen = true
glide_in(true)
aim.frozen = false
glide_out()
assert(nums.draws == before_freeze, 'arc-only motion redrew numbers without label')
local arc_left, arc_top = plane.arc_pt(0,0)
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
assert(select(2,plane.arc_pt(0,0)) > arc_top)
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
assert(plane.arc_pt(0,0) > arc_left)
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
glide_in(true)
assert(plane.ads_t > 0.99)
aim.aiming = false
glide_out()
local function exit()
    glide_in(false)
    flat()
end
aim.camera.y = 3
exit()
aim.camera.y = 0
frames(25)
fov = 0.5
exit()
fov = math.rad(60)
frames(25)
aim.forward = {x=0,y=0,z=1}
exit()
aim.forward = {x=0,y=1,z=0}
frames(25)
set('holo_3d',false)
exit()
set('holo_3d',true)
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
set('hud_dx',-100); set('arc_radius',84)
aim.camera.x, aim.camera.z = 14, -1
frames(40)
assert(plane.arc_w3d == 1)
for angle=51,129 do
    for _, radius in ipairs({80,84,88}) do
        local px, py = plane.arc_pt(radius*math.cos(math.rad(angle)),radius*math.sin(math.rad(angle)))
        assert(px>=16 and px<=1904 and py>=16 and py<=1064)
    end
end
set('hud_dx',156); set('arc_radius',52)
aim.camera.x, aim.camera.z = 11, 1.8
frames(40)
local function static_frames()
    local draws = {}
    for _, layer in ipairs({64,70,78,82,86}) do draws[layer] = layers[layer].draws end
    for index=1,60 do
        frames(1)
        assert(bars.triangles == 66 and plane.w3d == 1 and plane.arc_w3d == 1 and arc.triangles == 480)
        for layer, count in pairs(draws) do assert(layers[layer].draws == count, 'redraw '..layer) end
    end
end
static_frames()
local function check_label()
    local px, py, scale = plane.arc_pt(0,cooling and 64 or 58)
    assert(nums.label == label and label ~= '')
    close(nums.lx,px); close(nums.ly,py); close(nums.size,10*scale)
end
for _, mode in ipairs({'reloading','paused'}) do
    stage, cooling = mode, false
    frames(40)
    check_label()
    aim.aiming = true
    glide_in(true)
    check_label()
    assert(nums.lx == 960 and nums.ly == 606 and nums.size == 10)
    aim.aiming = false
    glide_out()
    local visible = arc.visible
    cooling = true
    frames(40)
    check_label()
    assert(arc.triangles == 480 and arc.visible > visible + 56, 'dual cooling lanes')
    static_frames()
end
shutdown()
assert(not plane.arc_active and plane.arc_w3d == 0 and not plane.arc_ui_sig)
assert(remote == 0 and #errors == 0 and bad_vectors == 0)
return '2D/3D arc, aim return, motion, guards, bounds, stages, dual cooling, 480/66 triangles, zero static UI redraws PASS'
