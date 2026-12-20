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
    if key == prefix..'open_modules' then obsolete = obsolete + 1; return true end
    if key == prefix..'ret_on' then return false end
    return options[key] and options[key].default
end
api.set = function() writes = writes + 1; return true end
mission.in_mission = false
require('mods/minimal_hud/main')
frames(5)
assert(total == 104, 'option count '..total)
for _, name in ipairs(expected) do
    assert(pages[prefix..name], name)
    pages[prefix..name] = nil
end
assert(not next(pages))
for key in pairs(options) do assert(type(settings[key]) == 'function', key) end
for _, key in ipairs({'ret_on','cmp_on','bl_on','tether_on','tgt_on','pickup_on','fld_on','veh_on','mech_on','enabled'}) do
    set(key, false); set(key, true)
end
MDL.panel.visible = false
mission.in_mission = true
frames(65)
assert(layers[63].images.ui_ret_dot, 'native reticle switch on')
set('ret_on', false); frames(2)
assert(not layers[63].images.ui_ret_dot, 'native reticle switch off')
MDL.panel.visible = true
frames(6)
assert(total == 104 and writes == 0 and obsolete == 0 and #errors == 0)
shutdown()
return '9 native pages / 104 settings; 10 toggles; no launcher, stale key reads or writes'
