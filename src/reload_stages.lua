local M = {}
local EXCLUDED_TIDS = {}
for tid in ([[
    b3246bb7 6b47e064 15f1a9f0 6b2c3bed 6ec2a850 d724a2f9 c0ff5282 603f3825 3d538455
    913cc553 366d3622 17783758 33a9a66c 903649ec 0b9762b2 2b651283 2f027b59 48643cfd
    57079738 5c813e43 6f536276 8696c4f0 a6e06a41 b4a17af7 c7448f32 cbb5137e dd7fc64f
]]):gmatch('%x+') do EXCLUDED_TIDS[tid] = true end

local PROFILES = {
    ['b2bfd847']={{0.30,0.72}}, ['83d1036e']={{0.32,0.70}}, ['8a3c6fee']={{0.30,0.72}},
    ['656d507b']={{0.32,0.70}}, ['314a1bf5']={{0.34,0.72}}, ['a88284b9']={{0.42},{0.32,0.74}},
    ['7bfb2e06']={{0.45},{0.36,0.74}}, ['e645b6ee']={{0.36},{0.28,0.76}},
    ['9e18f0cf']={{0.34},{0.26,0.74}}, ['521229d8']={{0.36},{0.28,0.76}},
    ['8c0aee6e']={{0.38},{0.30,0.76}}, ['b697955d']={{0.40},{0.30,0.72}},
    ['a4eff4fa']={{0.40},{0.30,0.72}}, ['f2c595ea']={{0.42},{0.32,0.76}},
    ['2ddd091d']={{0.42}}, ['26acc614']={{0.45}}, ['2df95dfe']={{0.44}},
    ['362577f7']={{0.45}}, ['36fcbd00']={{0.45}}, ['3b60cae4']={{0.44}},
}

function M.resolve(tid, empty, shell_mode, heat, ammo_type, cap, rounds, tactical, duration)
    if EXCLUDED_TIDS[tid] then return nil end
    local profile = PROFILES[tid]
    if profile and (tid ~= '3b60cae4' or empty) then return (empty and profile[2]) or profile[1] end
    if shell_mode or tid == '3b60cae4' then
        local needed, marks = (cap or 0) - rounds, {}
        for index = 1, math.min(needed - 1, 6) do marks[index] = index / needed end
        return marks, true
    end
    if heat then return {0.44} end
    if ammo_type == 'magazine' or (cap or 0) > 1 then
        if empty and duration > tactical + 0.15 then
            local second = math.min(0.82, math.max(0.62, tactical / duration))
            return {math.max(0.25, math.min(0.40, second * 0.44)), second}
        end
        return {0.42}
    end
end

function M.stage_from_frac(marks, frac)
    for index, mark in ipairs(marks) do
        if frac < mark then return index end
    end
    return #marks + 1
end

function M.clear(out)
    out.stage_active, out.stage_marks, out.stage_idx, out.stage_total = nil, nil, nil, nil
    out.stage_saved_frac, out.stage_rem_sec = nil, nil
end

function M.publish(out, stage, paused, speed, live_rem)
    if stage.is_shell then return end
    local frac = paused and stage.saved or stage.progress
    out.stage_marks, out.stage_total = stage.marks, #stage.marks + 1
    out.stage_active = paused and 'paused' or 'reloading'
    out.stage_saved_frac = stage.saved
    out.stage_idx = M.stage_from_frac(stage.marks, frac) - (paused and 1 or 0)
    out.stage_rem_sec = paused and math.max(0.2, stage.duration * (1 - stage.saved) / math.max(0.4, speed)) or live_rem
end

function M.format_label(out)
    if not out.stage_active then return '' end
    if out.stage_active == 'paused' then
        return string.format('R %d/%d · %.1fs', out.stage_idx, out.stage_total, out.stage_rem_sec)
    end
    return string.format('%.1fs · %d/%d', out.stage_rem_sec, out.stage_idx, out.stage_total)
end

return M
