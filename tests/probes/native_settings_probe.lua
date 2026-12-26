local expected = {'main','pickup','vehicle','tether','target','field','blast','compass','reticle'}
local pages, options, total, writes, obsolete = {}, {}, 0, 0, 0
local api = ModOptionsMenu
MDL = {panel={visible=true, page='settings', group_id=prefix..'modules'}, gui=Gui, mod_options=api}
ModOptionsMenu = nil
api.register_option = function(key, spec)
    assert(not options[key] and key ~= prefix..'open_modules', key)
    assert(spec.mod_id ~= prefix..'modules', spec.mod_id)
    options[key], pages[spec.mod_id] = spec, true
    total = total + 1
    return true
end
api.get = function(key)
    if key == prefix..'preset' then return 4 end
    if key == prefix..'open_modules' then obsolete = obsolete + 1; return true end
    if key == prefix..'ret_on' then return false end
    return options[key] and options[key].default
end
local written, duplicate = {}, false
api.set = function(key, value)
    writes = writes + 1
    if written[key] ~= nil then duplicate = true end
    written[key] = value
    settings[key](value)
    set('preset', 4)
    return true
end
mission.in_mission = false
require('mods/minimal_hud/main')
frames(5)
assert(total == 119 and writes == 0, 'option count '..total)
for _,key in ipairs({'holo_3d','holo_arc_3d'}) do
    local holo = options[prefix..key]
    assert(holo.mod_id == 'minimal_hud.main' and holo.type == 'toggle' and holo.default == true, key)
    set(key, false); set(key, true)
end
for key,range in pairs({holo_tilt={0,30,2,18}, holo_follow={0,100,10,60}}) do
    local spec = options[prefix..key]
    assert(spec.mod_id == 'minimal_hud.main' and spec.type == 'slider', key)
    assert(spec.min == range[1] and spec.max == range[2] and spec.step == range[3] and spec.default == range[4], key)
    set(key, range[2]); set(key, range[4])
end
local guard_spec = options[prefix..'hub_guard']
assert(guard_spec.mod_id == 'minimal_hud.main' and guard_spec.type == 'toggle' and guard_spec.default == true)
for _,key in ipairs({'fade_on','fade_hold_sg','ads_dim_on'}) do
    local spec = options[prefix..key]
    assert(spec.mod_id == prefix..'main' and spec.type == 'toggle' and spec.default == false, key)
    set(key, true); set(key, false)
end
for key,range in pairs({fade_idle={0,70,25}, ads_dim={15,100,45}}) do
    local spec = options[prefix..key]
    assert(spec.mod_id == prefix..'main' and spec.type == 'slider' and spec.step == 5, key)
    assert(spec.min == range[1] and spec.max == range[2] and spec.default == range[3], key)
    set(key, range[2])
end
local preset = options[prefix..'preset']
assert(preset.default == 1 and preset.type == 'choice' and #preset.choices == 4 and preset.mod_id == prefix..'main')
for _, name in ipairs(expected) do
    assert(pages[prefix..name], name)
    pages[prefix..name] = nil
end
assert(not next(pages))
for key in pairs(options) do assert(type(settings[key]) == 'function', key) end
for _, key in ipairs({'ret_on','cmp_on','bl_on','tether_on','tgt_on','pickup_on','fld_on','veh_on','mech_on','enabled'}) do
    set(key, false); set(key, true)
end
assert(options[prefix..'ret_show'].default == 2)
MDL.panel.visible = false
mission.in_mission = true
frames(65)
assert(not layers[63].images.ui_ret_dot, 'native reticle hidden in hipfire by default')
aim.aiming = true; frames(2)
assert(layers[63].images.ui_ret_dot, 'native reticle switch on')
set('ret_on', false); frames(2)
assert(not layers[63].images.ui_ret_dot, 'native reticle switch off')
aim.aiming = false
MDL.panel.visible = true
frames(6)
assert(total == 119 and writes == 0 and obsolete == 0 and #errors == 0)
for choice = 2, 4 do
    written, writes = {}, 0
    set('preset', choice)
    local function expect(keys, value)
        for key in keys:gmatch('%S+') do
            assert(written[prefix..key] == value, choice..' '..key)
            written[prefix..key] = nil
        end
    end
    expect('enabled arc_show stage_arc bg_heat show_resup_sg nade_auto ret_on', true)
    expect('bl_net_stats', false)
    expect('fade_on ads_dim_on', choice == 4)
    expect('fade_hold_sg', false)
    expect('only_lo_sg', choice ~= 4)
    expect('ret_dmr', false)
    expect('pickup_on bl_on', choice == 4)
    expect('bp_boost mech_on mech_parts_on veh_on veh_fuel_on veh_seats_on veh_ammo_on tether_on tgt_on fld_on cmp_on', choice ~= 2)
    if choice ~= 2 then
        expect('tgt_t2 tgt_t3 tgt_t4 tgt_marks tgt_zones cmp_main cmp_side cmp_bases cmp_pins cmp_team_pins fld_sentry fld_veh fld_turret', true)
        expect('tgt_direct', choice == 3)
        expect('cmp_mates tgt_t1', choice == 4)
        expect('cmp_ext', choice - 2)
    end
    if choice == 4 then
        expect('show_ammo show_stim show_gren show_supply bl_arc bl_land bl_circ bl_inner bl_nade bl_nblast bl_pri bl_sec bl_ball bl_strat bl_haz bl_fp', true)
        expect('pickup_hz bl_sup', 2)
    end
    assert(not duplicate and not next(written))
    local before = writes
    set('preset', 1)
    assert(writes == before)
end
shutdown()
return '9 native pages / 119 settings; saved preset zero writes, all preset values and callback guards PASS'
