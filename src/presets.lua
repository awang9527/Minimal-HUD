local M = {}
local applying = false

function M.choices(translate)
    return {
        translate('自定义 / 当前设置', 'Custom / Current'),
        translate('精简实用版 (低占用核心)', 'Lite — Essential Core'),
        translate('标准版 (均衡实用推荐)', 'Standard — Balanced Tactical'),
        translate('全功能版 (全部开启)', 'Full — Everything On'),
    }
end

local function values(preset)
    local balanced, full = preset ~= 2, preset == 4
    local options = {
        enabled=true, arc_show=true, stage_arc=true, bg_heat=true, only_lo_sg=not full,
        show_resup_sg=true, nade_auto=true, ret_on=true, ret_dmr=full, bp_boost=balanced,
        pickup_on=full, mech_on=balanced, mech_parts_on=balanced, veh_on=balanced,
        veh_fuel_on=balanced, veh_seats_on=balanced, veh_ammo_on=balanced,
        tether_on=balanced, tgt_on=balanced, fld_on=balanced, bl_on=full, cmp_on=balanced,
        bl_net_stats=false,
        fade_on=full, fade_hold_sg=false, ads_dim_on=full, squad_on=balanced,
    }
    if balanced then
        options.tgt_t1, options.tgt_direct = full, not full
        options.tgt_t2, options.tgt_t3, options.tgt_t4 = true, true, true
        options.tgt_marks, options.tgt_zones = true, true
        options.cmp_main, options.cmp_side, options.cmp_ext = true, true, full and 2 or 1
        options.cmp_bases, options.cmp_pins, options.cmp_team_pins, options.cmp_mates = true, true, true, full
        options.fld_sentry, options.fld_veh, options.fld_turret = true, true, true
    end
    if full then
        options.show_ammo, options.show_stim, options.show_gren, options.show_supply = true, true, true, true
        options.pickup_hz, options.bl_sup = 2, 2
        options.bl_arc, options.bl_land, options.bl_circ, options.bl_inner = true, true, true, true
        options.bl_nade, options.bl_nblast, options.bl_pri, options.bl_sec = true, true, true, true
        options.bl_ball, options.bl_strat, options.bl_haz, options.bl_fp = true, true, true, true
    end
    return options
end

function M.apply(preset_id, api, id_prefix, apply_local_fn)
    if applying or (preset_id ~= 2 and preset_id ~= 3 and preset_id ~= 4) then return false end
    applying = true
    local synced = true
    for key, value in pairs(values(preset_id)) do
        local applied = pcall(apply_local_fn, key, value)
        local ok, result = pcall(api and api.set, id_prefix .. key, value)
        if not applied or not ok or result == false then synced = false end
    end
    applying = false
    return synced
end

return M
