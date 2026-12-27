-- Minimal Tactical HUD v2.0 — World-Space 3D Field Entities HUD (HD2 Data Hub 0.7.0 D.entities())
-- Displays crisp minimalist 3D status bars for:
--   1) Friendly Sentries & Emplacements (HP + remaining ammo / laser heat)
--   2) Parked / Unboarded Friendly Vehicles & Mechs (HP + weapon ammo summary when on foot)
--   3) Hostile Turrets within alert radius (red diamond marker + distance + HP when damaged)
-- Shares the single static D.entities() fetch from main.lua and the cached Camera projector from supply_3d.lua.
local M = {}

local function finite(v)
    return type(v) == 'number' and v == v and math.abs(v) < 1e6
end

local function clamp(v, lo, hi)
    if not finite(v) then return lo end
    if v < lo then return lo elseif v > hi then return hi end
    return v
end

local function sort_items_cmp(a, b)
    if a.prio ~= b.prio then return a.prio < b.prio end
    return a.d < b.d
end

-- Vehicle-mounted sub-turrets tagged as 'sentry' in Data Hub field_kinds (skip standalone floating label)
local SKIP_HEX = {
    ['1FA1F596769225C2'] = true, -- Bastion MK XVI Heavy Cannon
    ['439F9E65C18567DA'] = true, -- Bastion MK XVI HMG
    ['9872EEB31A5F88FD'] = true, -- GATER Turret
    ['C25DC40EDE0E2D16'] = true, -- GATER HMG Turret
    ['96110F9D6B010E02'] = true, -- N/A enemy_turret placeholder
    ['EF570293245A17C2'] = true, -- War Strider (full enemy handled by target_hud)
    ['BC242702FB46B7E7'] = true, -- Vox Engine (full boss handled by target_hud)
}

-- Crisp localized labels by exact type hex (fallback to keyword matching)
local LABEL_BY_HEX = {
    -- Sentries
    ['37CDE43876BA26BB'] = { 'MG SENTRY',     '机枪炮台' },
    ['AA4564F90CDBF5F1'] = { 'MG SENTRY',     '机枪炮台' },
    ['EF85D6CF58E31D70'] = { 'GATLING',       '加特林炮台' },
    ['7FF0FD4572F5996F'] = { 'GATLING',       '加特林炮台' },
    ['04C99523A808EF90'] = { 'GATLING',       '加特林炮台' },
    ['87F46B6D12BB016A'] = { 'GATLING',       '加特林炮台' },
    ['57F27CBD5B71B0CB'] = { 'GATLING',       '加特林炮台' },
    ['68A34D32A1025F04'] = { 'GATLING',       '加特林炮台' },
    ['54D86057F5DACFB9'] = { 'AUTOCANNON',    '机炮炮台' },
    ['8633FF89EF4F6788'] = { 'PLASMA AC',     '等离子炮台' },
    ['37079568DC86E9C6'] = { 'ROCKET SENTRY', '火箭炮台' },
    ['51A0812E3BCE2D74'] = { 'MORTAR',        '迫击炮台' },
    ['B2053A1838092F8B'] = { 'EMS MORTAR',    '电磁迫击炮' },
    ['299C0D3DFD2F0994'] = { 'GAS MORTAR',    '毒气迫击炮' },
    ['820CC3BAFE962858'] = { 'FLAME SENTRY',  '火焰炮台' },
    ['56070F36CFFFA8A8'] = { 'LASER SENTRY',  '激光炮台' },
    ['73681FFD58FA1A90'] = { 'POD SENTRY',    '武装补给仓' },

    -- Emplacements
    ['0E977C49DB7604F9'] = { 'HMG EMP',       '重机枪阵地' },
    ['A970CBA66FBEAA11'] = { 'HMG EMP',       '重机枪阵地' },
    ['1980D92B619FF5FE'] = { 'LASER EMP',     '激光阵地' },
    ['24510E7B16B5F7A5'] = { 'RAILGUN EMP',   '磁轨阵地' },
    ['E0E257B37526DBE3'] = { 'FLAME EMP',     '火焰阵地' },
    ['EB91B90EEC279745'] = { 'ROCKET EMP',    '火箭阵地' },
    ['2B11C9E4980EC479'] = { 'AT EMP',        '反坦克阵地' },
    ['0C8257D1C0255593'] = { 'GL BATTLEMENT', '榴弹掩体' },

    -- Vehicles & Mechs
    ['79E4B3D2DA5E45E3'] = { 'EXO-45 PATRIOT',      '爱国者机甲' },
    ['C2D449ECF7FACAB1'] = { 'EXO-49 EMANCIPATOR',  '解放者机甲' },
    ['7B2326F6FD9C8069'] = { 'EXO-51 LUMBERER',     '伐木工机甲' },
    ['35DBF54F016F3624'] = { 'EXO-55 BREAKTHROUGH', '突破者机甲' },
    ['CC21C7FFD3EBEFB9'] = { 'M-102 FRV',           'M-102 侦察车' },
    ['E9CD1D0D118886AF'] = { 'M-102 FRV',           'M-102 侦察车' },
    ['9B2140378640432E'] = { 'M-103 SUPPLY FRV',    'M-103 补给车' },
    ['2D85BFE3D8717FE5'] = { 'M-104 INCINERATOR',   'M-104 焚烧车' },
    ['16474112801385B6'] = { 'TD-220 BASTION',      'TD-220 堡垒坦克' },

    -- Hostile Turrets
    ['2CF3488C4845F8BD'] = { 'CANNON TURRET',  '重型加农炮塔' },
    ['ABDB2E2A0479D8CA'] = { 'CANNON TURRET',  '重型加农炮塔' },
    ['9926876B2375A1BB'] = { 'BUNKER TURRET',  '地堡炮塔' },
    ['CD28A27A79BE53D5'] = { 'BUNKER HMG',     '地堡机枪塔' },
    ['0883366204E1CCC5'] = { 'GAZER',          '凝视塔' },
    ['1448D494665D01A0'] = { 'GAZER MK2',      '强化凝视塔' },
    ['262351741C53FF0C'] = { 'GAZER SPIRE',    '凝视尖塔' },
    ['843D18D4B5512B63'] = { 'STRIDER CANNON', '工厂顶炮' },
    ['611BA777783B08A2'] = { 'VOX CANNON',     '噪轰炮塔' },
    ['5D142C3A73EBC634'] = { 'BARRAGER POD',   '铁幕导弹架' },
}

local COL = {
    SHADOW  = { 10, 12, 16 },
    TRACK   = { 150, 158, 166 },
    WHITE   = { 234, 238, 242 },
    MUTED   = { 184, 192, 200 },
    SENTRY  = { 168, 224, 212 }, -- Mint tactical cyan for friendly sentries/emplacements
    VEH     = { 174, 212, 242 }, -- Cool steel blue for friendly parked vehicles/mechs
    AMMO    = { 236, 214, 150 }, -- Warm brass for ammo bar
    HEAT    = { 244, 156, 86 },  -- Amber for laser sentry heat
    WARN    = { 242, 178, 72 },
    DANGER  = { 238, 82, 76 },   -- Crisp red for enemy turrets & critical HP
}

local function norm_hex(tp)
    if type(tp) ~= 'string' or tp == '' then return nil end
    return tp:upper():gsub('%s+', '')
end

local function label_for(x, hx, is_en)
    local row = hx and LABEL_BY_HEX[hx] or nil
    if row then return is_en and row[1] or row[2] end
    local nm = type(x.name) == 'string' and x.name or ''
    local lo = nm:lower()
    if x.kind == 'sentry' then
        if lo:find('gatling', 1, true) then return is_en and 'GATLING' or '加特林炮台' end
        if lo:find('autocannon', 1, true) then return is_en and 'AUTOCANNON' or '机炮炮台' end
        if lo:find('rocket', 1, true) then return is_en and 'ROCKET SENTRY' or '火箭炮台' end
        if lo:find('ems', 1, true) then return is_en and 'EMS MORTAR' or '电磁迫击炮' end
        if lo:find('gas', 1, true) then return is_en and 'GAS MORTAR' or '毒气迫击炮' end
        if lo:find('mortar', 1, true) then return is_en and 'MORTAR' or '迫击炮台' end
        if lo:find('flame', 1, true) then return is_en and 'FLAME SENTRY' or '火焰炮台' end
        if lo:find('laser', 1, true) then return is_en and 'LASER SENTRY' or '激光炮台' end
        if lo:find('tesla', 1, true) then return is_en and 'TESLA TOWER' or '特斯拉电塔' end
        if lo:find('machine gun', 1, true) then return is_en and 'MG SENTRY' or '机枪炮台' end
        return is_en and 'SENTRY' or '哨戒炮'
    elseif x.kind == 'emplacement' then
        if lo:find('anti%-tank') or lo:find('e/at', 1, true) then return is_en and 'AT EMP' or '反坦克阵地' end
        if lo:find('grenad', 1, true) then return is_en and 'GL BATTLEMENT' or '榴弹掩体' end
        if lo:find('hmg', 1, true) then return is_en and 'HMG EMP' or '重机枪阵地' end
        return is_en and 'EMPLACEMENT' or '阵地'
    elseif x.kind == 'vehicle' then
        if lo:find('exo', 1, true) or lo:find('exosuit', 1, true) then return is_en and 'EXOSUIT' or '机甲' end
        if lo:find('bastion', 1, true) then return is_en and 'BASTION TANK' or '堡垒坦克' end
        if lo:find('supply', 1, true) then return is_en and 'SUPPLY FRV' or '补给车' end
        if lo:find('frv', 1, true) or lo:find('recon', 1, true) then return is_en and 'FRV' or '侦察车' end
        return is_en and 'VEHICLE' or '载具'
    elseif x.kind == 'enemy_turret' then
        if lo:find('cannon', 1, true) then return is_en and 'CANNON TURRET' or '加农炮塔' end
        if lo:find('bunker', 1, true) then return is_en and 'BUNKER TURRET' or '地堡炮塔' end
        if lo:find('gazer', 1, true) then return is_en and 'GAZER' or '凝视塔' end
        return is_en and 'HOSTILE TURRET' or '敌方炮塔'
    end
    return (nm ~= '' and #nm <= 18) and nm or 'UNIT'
end

local function set_ammo(it, heat, frac, first, second)
    if it.ammo_first ~= first or it.ammo_second ~= second or it.ammo_heat ~= heat then
        local label = tostring(first)
        if second then label = label .. '/' .. tostring(second) elseif heat then label = label .. '%' end
        it.ammo_label, it.ammo_first, it.ammo_second = label, first, second
    end
    it.has_ammo, it.ammo_heat, it.ammo_frac = true, heat, frac
end

local function extract_ammo_into(x, it)
    -- Direct ammo on sentry / emplacement
    local a = type(x.ammo) == 'table' and x.ammo or nil
    if a then
        if a.ammo_type == 'heat' and type(a.heat) == 'table' then
            local hv = tonumber(a.heat.value)
            local hm = tonumber(a.heat.max)
            if finite(hv) and finite(hm) and hm > 0 then
                local hf = clamp(hv / hm, 0, 1)
                return set_ammo(it, true, hf, math.floor(hf * 100 + 0.5))
            end
        end
        local rds = tonumber(a.rounds)
        local cap = tonumber(a.capacity)
        local mgs = tonumber(a.mags)
        if finite(rds) and finite(cap) and cap > 0 then
            local total = rds
            local total_max = cap
            if finite(mgs) and mgs > 0 and cap > 1 then
                total = rds + mgs * cap
                local mmx = tonumber(a.mags_max)
                if finite(mmx) and mmx > 0 then total_max = cap + mmx * cap else total_max = math.max(total, cap) end
            end
            return set_ammo(it, false, clamp(total / math.max(1, total_max), 0, 1), math.max(0, math.floor(total + 0.5)))
        end
    end
    -- Mounted weapons summary on parked vehicles / mechs
    if type(x.weapons) == 'table' and #x.weapons > 0 then
        local sum_r, sum_c = 0, 0
        local first, second
        for i = 1, math.min(2, #x.weapons) do
            local w = x.weapons[i]
            local wa = type(w) == 'table' and type(w.ammo) == 'table' and w.ammo or nil
            if wa and finite(wa.rounds) and finite(wa.capacity) and wa.capacity > 0 then
                local r = math.max(0, math.floor(wa.rounds + 0.5))
                local c = math.max(1, math.floor(wa.capacity + 0.5))
                if finite(wa.mags) and wa.mags > 0 and wa.capacity == 1 then
                    r = r + math.floor(wa.mags + 0.5)
                    c = c + math.max(r, tonumber(wa.mags_max) or 0)
                end
                sum_r = sum_r + r
                sum_c = sum_c + c
                if first then second = r else first = r end
            end
        end
        if first and sum_c > 0 then
            return set_ammo(it, false, clamp(sum_r / sum_c, 0, 1), first, second)
        end
    end
    return nil
end

local function fallback_pinhole(scr, aim, x, y, z)
    if type(aim) ~= 'table' or type(aim.camera) ~= 'table' or type(aim.forward) ~= 'table' then return nil end
    local camx, camy, camz = aim.camera.x, aim.camera.y, aim.camera.z
    local fx, fy, fz = aim.forward.x, aim.forward.y, aim.forward.z
    if not (finite(camx) and finite(camy) and finite(camz) and finite(fx) and finite(fy) and finite(fz)) then return nil end
    local hl = math.sqrt(fx * fx + fy * fy)
    if hl < 0.05 then return nil end
    local vx, vy, vz = x - camx, y - camy, z - camz
    local d = vx * fx + vy * fy + vz * fz
    if d < 0.8 then return nil end
    local rt = (vx * fy - vy * fx) / (hl * d)
    local ut = (-(vx * fx + vy * fy) * fz / hl + vz * hl) / d
    local sw, sh = scr.w, scr.h
    local scale = (scr.scale and scr.scale > 0) and scr.scale or 1
    local focal = (sw * 0.5) / math.tan(100 * math.pi / 360)
    local cx, cy = sw * 0.5, sh * 0.5
    if aim.screen and finite(aim.screen.x) and finite(aim.screen.y) then
        cx, cy = aim.screen.x / scale, aim.screen.y / scale
    end
    return cx + rt * focal, cy - ut * focal
end

function M.new()
    local ST = {
        cv_last = nil,
        gui_dirty = false,
        last_eval_at = -99, moving_until = -99,
        prev_t = 0,
        fade_cur = 1.0,
        items = {},
        item_pool = {},
        vis = {},
        vis_cache = {}, vis_cache_n = 0, vis_cache_sc = nil, vis_cache_en = nil,
        hex_cache = {}, hex_cache_n = 0,
        col_pool = {}, col_n = 0,
        txt_pool = {}, txt_n = 0,
    }

    local function alloc_col(r, g, b, a)
        local n = ST.col_n + 1
        ST.col_n = n
        local c = ST.col_pool[n]
        local ia = clamp(math.floor(a + 0.5), 0, 255)
        if not c then
            c = { r, g, b, ia }
            ST.col_pool[n] = c
        else
            c[1], c[2], c[3], c[4] = r, g, b, ia
        end
        return c
    end

    local function alloc_txt(sz, rgb, a, align)
        local c = alloc_col(rgb[1], rgb[2], rgb[3], a)
        local n = ST.txt_n + 1
        ST.txt_n = n
        local o = ST.txt_pool[n]
        if not o then
            o = { size = sz, align = align or 'center', color = c }
            ST.txt_pool[n] = o
        else
            o.size = sz
            o.align = align or 'center'
            o.color = c
        end
        return o
    end

    local function clear_gui(cv, evaluated_at)
        local target = cv or ST.cv_last
        if target and ST.gui_dirty then
            pcall(target.clear, target)
            ST.gui_dirty = false
        end
        ST.last_eval_at = evaluated_at or -99
        ST.moving_until = -99
        ST.vis_cache_n, ST.vis_cache_sc = 0, nil
        ST.vis_cache_en = nil
    end

    local function reset()
        clear_gui()
        ST.fade_cur = 1.0
    end

    local function step(now, mis, me, aim, ents, opts, sc)
        local cv = opts and opts.cv or nil
        if cv then ST.cv_last = cv end
        if not cv or not (opts and opts.enabled ~= false) or not (mis and mis.in_mission)
           or (type(me) == 'table' and me.life == 'dead') or type(ents) ~= 'table' or #ents == 0 then
            clear_gui(cv)
            return
        end
        if type(aim) ~= 'table' or type(aim.camera) ~= 'table' or type(aim.forward) ~= 'table' then
            clear_gui(cv)
            return
        end
        local camx, camy, camz = aim.camera.x, aim.camera.y, aim.camera.z
        local fx, fy, fz = aim.forward.x, aim.forward.y, aim.forward.z
        if not (finite(camx) and finite(camy) and finite(camz) and finite(fx) and finite(fy) and finite(fz)) then
            clear_gui(cv)
            return
        end
        local mex, mey, mez = camx, camy, camz
        if type(me) == 'table' and type(me.position) == 'table' and finite(me.position.x) and finite(me.position.y) and finite(me.position.z) then
            mex, mey, mez = me.position.x, me.position.y, me.position.z
        end

        local dt = (now > ST.prev_t and ST.prev_t > 0) and (now - ST.prev_t) or 0.016
        ST.prev_t = now
        local want_fade = (aim.frozen or aim.aiming) and 0.36 or 1.0
        ST.fade_cur = ST.fade_cur + (want_fade - ST.fade_cur) * clamp(dt * 10, 0, 1)

        local show_sentry = (opts.show_sentry ~= false)
        local show_veh = (opts.show_veh ~= false)
        local show_turret = (opts.show_turret ~= false)
        local riding = (opts.riding_veh == true)
        if not (show_sentry or show_veh or show_turret) then
            clear_gui(cv)
            return
        end

        local eval_t = (opts and finite(opts.render_t)) and opts.render_t or now
        local hz = tonumber(opts.hz)
        local min_dt = (hz == 0) and 0 or ((hz == 60) and 0.015 or 0.030)
        if eval_t < ST.last_eval_at then ST.moving_until, ST.last_eval_at = -99, -99 end
        if min_dt > 0 and eval_t - ST.last_eval_at < min_dt then return end
        ST.last_eval_at = eval_t

        local max_r_friendly = clamp(tonumber(opts.range_friendly) or 75, 20, 160)
        local max_r_turret = clamp(tonumber(opts.range_turret) or 80, 30, 160)
        local is_en = (opts.lang == 2)

        local items, item_pool = ST.items, ST.item_pool
        for k = 1, #items do items[k] = nil end
        local n_items = 0

        for i = 1, #ents do
            local x = ents[i]
            if type(x) == 'table' and type(x.position) == 'table' and finite(x.position.x) and finite(x.position.y) and finite(x.position.z) then
                local kind = x.kind
                local raw_t = x.type
                local hx = nil
                if type(raw_t) == 'string' then
                    local ch = ST.hex_cache[raw_t]
                    if ch ~= nil then
                        hx = ch or nil
                    else
                        hx = norm_hex(raw_t)
                        if ST.hex_cache_n >= 256 then ST.hex_cache, ST.hex_cache_n = {}, 0 end
                        ST.hex_cache[raw_t] = hx or false
                        ST.hex_cache_n = ST.hex_cache_n + 1
                    end
                end
                local alive = (x.life ~= 'dead') and (x.health == nil or x.health > 0)
                if alive and (not hx or not SKIP_HEX[hx]) then
                    local want = false
                    local max_r = max_r_friendly
                    local prio = 2
                    local z_off = 1.65
                    if (kind == 'sentry' or kind == 'emplacement') and show_sentry then
                        want = true
                        prio = 2
                        z_off = (kind == 'emplacement') and 1.95 or 1.85
                    elseif kind == 'vehicle' and show_veh then
                        want = true
                        prio = 3
                        z_off = 2.65
                    elseif kind == 'enemy_turret' and show_turret then
                        want = true
                        max_r = max_r_turret
                        prio = 1
                        z_off = 2.35
                    end

                    if want then
                        local px, py, pz = x.position.x, x.position.y, x.position.z
                        local dx, dy, dz = px - mex, py - mey, pz - mez
                        local d2 = dx * dx + dy * dy + dz * dz
                        -- Skip the vehicle the player is currently riding so it never overlaps the seated Vehicle HUD
                        local is_own_ride = (kind == 'vehicle') and riding and (d2 < 5.5 * 5.5)
                        if not is_own_ride and d2 >= 3.24 and d2 <= max_r * max_r
                           and (px-camx)*fx + (py-camy)*fy + (pz+z_off-camz)*fz > 0.45 then
                            local d = math.sqrt(d2)
                            local hf = nil
                            if finite(x.health_frac) then
                                hf = clamp(x.health_frac, 0, 1)
                            elseif finite(x.health) and finite(x.health_max) and x.health_max > 0 then
                                hf = clamp(x.health / x.health_max, 0, 1)
                            end
                            n_items = n_items + 1
                            local it = item_pool[n_items]
                            if not it then it = {}; item_pool[n_items] = it end
                            it.kind = kind
                            it.label = label_for(x, hx, is_en)
                            it.x, it.y, it.z = px, py, pz + z_off
                            it.d, it.max_r, it.prio = d, max_r, prio
                            it.hp_frac = hf
                            it.has_ammo = false
                            if kind ~= 'enemy_turret' then extract_ammo_into(x, it) end
                            items[n_items] = it
                        end
                    end
                end
            end
        end

        if n_items == 0 then clear_gui(cv, eval_t); return end
        if n_items > 1 then table.sort(items, sort_items_cmp) end

        local scr = opts.scr
        if type(scr) ~= 'table' or (scr.w or 0) <= 0 then
            local ok_s, s2 = pcall(cv.screen, cv)
            if not ok_s or type(s2) ~= 'table' or (s2.w or 0) <= 0 then return end
            scr = s2
        end
        local sw, sh = scr.w, scr.h
        local proj_fn = opts.project_world
        local world = opts.world
        local ep = mis.epoch or 0
        local max_show = math.min(n_items, clamp(math.floor(tonumber(opts.max_items) or 10), 2, 16))

        local vis = ST.vis
        for k = 1, #vis do vis[k] = nil end
        local n_vis = 0
        for i = 1, n_items do
            if n_vis >= max_show then break end
            local it = items[i]
            local gx, gy = nil, nil
            if type(proj_fn) == 'function' then
                gx, gy = proj_fn(now, ep, world, scr, aim, it.x, it.y, it.z)
            end
            if not (finite(gx) and finite(gy)) then
                gx, gy = fallback_pinhole(scr, aim, it.x, it.y, it.z)
            end
            if gx and gy and gx >= -50 and gx <= sw + 50 and gy >= -30 and gy <= sh + 30 then
                local f_fade = 1.0
                if it.d > it.max_r * 0.85 then
                    f_fade = clamp(1 - (it.d - it.max_r * 0.85) / (it.max_r * 0.15), 0.22, 1)
                end
                local cdx, cdy = gx - sw * 0.5, gy - sh * 0.5
                local cfade = ((cdx * cdx + cdy * cdy) < 54 * 54) and 0.24 or 1.0
                local a = math.floor(228 * ST.fade_cur * f_fade * cfade + 0.5)
                if a >= 20 then
                    n_vis = n_vis + 1
                    it.gx, it.gy = gx, gy
                    it.alpha = a
                    vis[n_vis] = it
                end
            end
        end

        if n_vis == 0 then clear_gui(cv, eval_t); return end

        local changed = not ST.gui_dirty or ST.vis_cache_n ~= n_vis or ST.vis_cache_sc ~= sc or ST.vis_cache_en ~= is_en
        local scale = (scr.scale and scr.scale > 0) and scr.scale or 1
        local delta = 0
        for index = 1, n_vis do
            local it, prev = vis[index], ST.vis_cache[index]
            it.dist_i, it.alpha_q = math.floor(it.d + 0.5), math.floor(it.alpha * 0.125 + 0.5)
            it.hp_q = it.hp_frac and math.floor(it.hp_frac * 20 + 0.5) or -1
            it.ammo_q = it.has_ammo and math.floor(it.ammo_frac * 20 + 0.5) or -1
            if not prev or prev.kind ~= it.kind or prev.dist_i ~= it.dist_i or prev.alpha_q ~= it.alpha_q
               or prev.label ~= it.label or prev.hp_q ~= it.hp_q or prev.has_ammo ~= it.has_ammo
               or (it.has_ammo and (prev.ammo_q ~= it.ammo_q or prev.ammo_label ~= it.ammo_label or prev.ammo_heat ~= it.ammo_heat)) then changed = true end
            if ST.vis_cache_n == n_vis then
                delta = math.max(delta, math.abs(it.gx - prev.gx), math.abs(it.gy - prev.gy))
            end
        end
        if delta >= 0.8 then ST.moving_until = eval_t + 0.18 end
        local moving = eval_t < ST.moving_until
        if not changed and delta < (moving and 0.12 / scale or 0.8) then return end
        ST.vis_cache_n, ST.vis_cache_sc = n_vis, sc
        ST.vis_cache_en = is_en
        for index = 1, n_vis do
            local it, prev = vis[index], ST.vis_cache[index]
            if not prev then prev = {}; ST.vis_cache[index] = prev end
            prev.kind, prev.gx, prev.gy = it.kind, it.gx, it.gy
            prev.dist_i, prev.alpha_q = it.dist_i, it.alpha_q
            prev.label, prev.hp_q, prev.has_ammo = it.label, it.hp_q, it.has_ammo
            prev.ammo_q, prev.ammo_label, prev.ammo_heat = it.ammo_q, it.ammo_label, it.ammo_heat
        end
        ST.col_n, ST.txt_n = 0, 0

        local s = sc or 1.0
        cv:begin()
        for i = 1, n_vis do
            local it = vis[i]
            local a = it.alpha
            local gx, gy = it.gx, it.gy
            if not moving then gx, gy = math.floor(gx * 2 + 0.5) * 0.5, math.floor(gy * 2 + 0.5) * 0.5 end
            local is_enemy = (it.kind == 'enemy_turret')
            local accent = is_enemy and COL.DANGER or ((it.kind == 'vehicle') and COL.VEH or COL.SENTRY)

            local bar_w = is_enemy and (46 * s) or (54 * s)
            local x0 = gx - bar_w * 0.5
            local lbl_sz = 9.5 * s
            local sub_sz = 8.5 * s
            local dist_str = tostring(it.dist_i) .. 'm'

            if is_enemy then
                -- Compact hostile turret warning pip + name + distance (+ HP bar only if damaged)
                local pip = 3.5 * s
                cv:rect(gx - pip + 1, gy - 14 * s + 1, pip * 2, pip * 2, alloc_col(10, 12, 16, a * 0.55))
                cv:rect(gx - pip, gy - 14 * s, pip * 2, pip * 2, alloc_col(COL.DANGER[1], COL.DANGER[2], COL.DANGER[3], a))

                local title = it.label .. ' ' .. dist_str
                local ty = gy - 4 * s
                cv:text(title, gx + 1, ty + 1, alloc_txt(lbl_sz, COL.SHADOW, a * 0.65, 'center'))
                cv:text(title, gx, ty, alloc_txt(lbl_sz, COL.DANGER, a, 'center'))

                if it.hp_frac and it.hp_frac < 0.995 then
                    local by = ty + 11 * s
                    local bh = 2.5 * s
                    cv:rect(x0 + 1, by + 1, bar_w, bh, alloc_col(10, 12, 16, a * 0.45))
                    cv:rect(x0, by, bar_w, bh, alloc_col(COL.TRACK[1], COL.TRACK[2], COL.TRACK[3], a * 0.38))
                    cv:rect(x0, by, bar_w * it.hp_frac, bh, alloc_col(COL.DANGER[1], COL.DANGER[2], COL.DANGER[3], a))
                end
            else
                -- Friendly Sentry / Emplacement / Parked Vehicle compact 3D telemetry
                local ty = gy - 15 * s
                local title = it.label .. ' ' .. dist_str
                cv:text(title, gx + 1, ty + 1, alloc_txt(lbl_sz, COL.SHADOW, a * 0.65, 'center'))
                cv:text(title, gx, ty, alloc_txt(lbl_sz, accent, a, 'center'))

                local cur_y = ty + 11.5 * s
                -- Mini HP bar
                if it.hp_frac ~= nil then
                    local bh = 2.6 * s
                    local hcol = (it.hp_frac <= 0.25) and COL.DANGER or ((it.hp_frac <= 0.50) and COL.WARN or COL.WHITE)
                    cv:rect(x0 + 1, cur_y + 1, bar_w, bh, alloc_col(10, 12, 16, a * 0.45))
                    cv:rect(x0, cur_y, bar_w, bh, alloc_col(COL.TRACK[1], COL.TRACK[2], COL.TRACK[3], a * 0.36))
                    cv:rect(x0, cur_y, bar_w * it.hp_frac, bh, alloc_col(hcol[1], hcol[2], hcol[3], a))
                    cur_y = cur_y + bh + 1.8 * s
                end

                -- Mini Ammo / Heat bar + compact count below
                if it.has_ammo then
                    local ah = 2.2 * s
                    local acol = it.ammo_heat
                        and ((it.ammo_frac >= 0.80) and COL.DANGER or COL.HEAT)
                        or ((it.ammo_frac <= 0.20) and COL.WARN or COL.AMMO)
                    cv:rect(x0 + 1, cur_y + 1, bar_w, ah, alloc_col(10, 12, 16, a * 0.45))
                    cv:rect(x0, cur_y, bar_w, ah, alloc_col(COL.TRACK[1], COL.TRACK[2], COL.TRACK[3], a * 0.34))
                    cv:rect(x0, cur_y, bar_w * it.ammo_frac, ah, alloc_col(acol[1], acol[2], acol[3], a))
                    cur_y = cur_y + ah + 1.6 * s
                    cv:text(it.ammo_label, gx + 1, cur_y + 1, alloc_txt(sub_sz, COL.SHADOW, a * 0.60, 'center'))
                    cv:text(it.ammo_label, gx, cur_y, alloc_txt(sub_sz, acol, a * 0.95, 'center'))
                end
            end
        end
        cv:finish()
        ST.gui_dirty = true
    end

    return {
        step = step,
        clear = clear_gui,
        reset = reset,
    }
end

return M
