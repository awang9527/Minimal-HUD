-- Minimal Tactical HUD — HDR Eye-Care Brightness Adaptation (Zero-GC, Auto-Detect HDR)
local M = {}

local function clamp(v, lo, hi)
    if type(v) ~= 'number' or v ~= v then return lo end
    if v < lo then return lo elseif v > hi then return hi end
    return v
end

function M.new()
    local out = { active = false, detected = false, cap_255 = 255, sig = '0' }
    local next_read = -1

    local function reset()
        next_read = -1
        out.active, out.detected, out.cap_255, out.sig = false, false, 255, '0'
    end

    local function update(app, now, cfg)
        local t = type(now) == 'number' and now or 0
        if t < next_read - 1 or t >= next_read then
            next_read = t + 1.0
            local hdr = false
            if app and type(app.user_setting) == 'function' then
                local ok, val = pcall(app.user_setting, 'render_settings', 'hdr_enabled')
                if ok and val == true then hdr = true end
            end
            out.detected = hdr
        end
        local mode = (type(cfg) == 'table' and tonumber(cfg.hdr_mode)) or 1
        local cap_pct = clamp(type(cfg) == 'table' and tonumber(cfg.hdr_cap) or 88, 68, 100)
        local cap = math.floor(255 * cap_pct / 100 + 0.5)
        local active = (mode == 2) or (mode == 1 and out.detected)
        if not active or cap >= 255 then
            out.active, out.cap_255, out.sig = false, 255, '0'
        else
            out.active, out.cap_255, out.sig = true, cap, tostring(cap)
        end
    end

    local function apply(r, g, b)
        if not out.active then return r, g, b end
        local rr, gg, bb = r or 0, g or 0, b or 0
        local peak = rr
        if gg > peak then peak = gg end
        if bb > peak then peak = bb end
        local cap = out.cap_255
        if peak <= cap or peak <= 0 then return rr, gg, bb end
        local s = cap / peak
        return math.floor(rr * s + 0.5), math.floor(gg * s + 0.5), math.floor(bb * s + 0.5)
    end

    return { out = out, update = update, apply = apply, reset = reset }
end

return M
