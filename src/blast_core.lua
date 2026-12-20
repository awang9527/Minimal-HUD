-- Based on Blast & Trajectory Markers 1.2.6 by mctimel.
-- Extracted weapon prediction, terrain memory/map, rendering and original data.
-- Original README and NarrowHUD credit/license are preserved in third_party.
-- No original addon bootstrap, artillery scanner, Chef loader or update hook.
return function(chef)
local cfg=chef.cfg
local U = (function()
  local U = {}
  local floor, abs, sqrt = math.floor, math.abs, math.sqrt
  local fmt = string.format
  local lines, LOG_LINES = 0, 20000
  function U.log(...)
    if lines >= LOG_LINES then return end
    lines = lines + 1
    if lines == LOG_LINES then
      chef.log('log line limit reached: nothing more this launch')
      return
    end
    chef.log(...)
  end
  function U.debug(f, ...) if cfg.debug then U.log('debug: ' .. f, ...) end end
  -- a row of the enemy flight log, in its own file: with Debug log on, and the file ours
  function U.flight(f, ...) if cfg.debug and flight_log then flight_log(f, ...) end end
  local said = {}
  function U.once(key, ...)
    if not said[key] then
      said[key] = true
      U.log(...)
    end
  end
  -- A notice on screen (1.2.4), by chef.notify where Chef has it: a Chef without it, or a call that fails, shows
  -- nothing and stops nothing. Chef shows it in capitals, cut at 80 bytes, at most three of a mod's at a time.
  -- U.notice_once: once a launch for each event (a part that switches itself off), orange as Glow's notice, 10 s
  function U.notice(text, seconds, r, g, b)
    if type(chef.notify) ~= 'function' then return false end
    local ok, shown = pcall(chef.notify, text, seconds, r, g, b)
    return ok and shown ~= false
  end
  local noticed = {}
  function U.notice_once(key, text)
    if noticed[key] then return false end
    noticed[key] = true
    return U.notice(text, 10, 255, 180, 80)
  end
  function U.call(kind, name, ...) return chef.call_kind(name, kind, ...) end
  function U.hex32(n)
    n = n % 4294967296
    local s = ''
    for _ = 1, 8 do
      local d = n % 16
      s = string.sub('0123456789abcdef', d + 1, d + 1) .. s
      n = (n - d) / 16
    end
    return s
  end
  -- (%d is a 32-bit long on Windows: a whole number over 2^16 goes through %.0f)
  function U.num(v)
    if type(v) ~= 'number' then return tostring(v) end
    if v == floor(v) and abs(v) < 65536 then return fmt('%d', v) end
    if v == floor(v) and abs(v) < 1e15 then return fmt('%.0f', v) end
    return fmt('%.2f', v)
  end
  -- a Vector3 from the engine as x, y, z: only a position field, or a value whose text says Vector3
  function U.vec(v, is_pos)
    if type(v) ~= 'userdata' then return nil end
    if not is_pos and not string.find(tostring(v), 'Vector3', 1, true) then return nil end
    local x, y, z = U.call('v3', 'Vector3.to_elements', v)
    if type(x) == 'number' and type(y) == 'number' and type(z) == 'number' then return x, y, z end
    return nil
  end
  -- a number the engine can use: not NaN, not an infinity, not absurdly far
  function U.finite(v) return type(v) == 'number' and v - v == 0 and abs(v) < 1e6 end
  function U.flat(a, b) return sqrt((a[1] - b[1]) ^ 2 + (a[2] - b[2]) ^ 2) end
  function U.zero(p) return p == nil or abs(p[1]) + abs(p[2]) + abs(p[3]) < 0.01 end
  return U
end)()
local DS2_AT = chef.assets and chef.assets.tex
local DECAL = { enemy_disc = DS2_AT and DS2_AT.enemy_disc or '7fd7a46c466f1542',
                enemy_ring = DS2_AT and DS2_AT.enemy_ring or '7a3323cc52b61bd2',
                dash_red = DS2_AT and DS2_AT.enemy_dash_red or '119f9942ea5d1ea0',
                enemy_disc_red = DS2_AT and DS2_AT.enemy_disc_red or 'd839dbb658fa9910',
                unit = '1b798f4f99a0b8c8', white = '9c5191fb9eea4bf7', color = 'color_map', alpha = 'alpha_multiplier',
                ring_white = DS2_AT and DS2_AT.s4_outer[1] or 'b17abde66dcc5e49',
                ring_red = DS2_AT and DS2_AT.s4_outer.red or 'd410997b8f1b7c77',
                disc_white = DS2_AT and DS2_AT.s1_outer[1] or '0f09233410280807',
                disc_red = DS2_AT and DS2_AT.s1_outer.red or '8909abc29b0862bd',
                area_white = DS2_AT and DS2_AT.area_smoke or '36ea92f5ba7fc7eb',
                area_red = DS2_AT and DS2_AT.area_smoke or '165a5c47b0e74d88',
                fill_white = DS2_AT and DS2_AT.fill[1] or '825a896e0b5a529c',
                fill_red = DS2_AT and DS2_AT.fill.red or '1f60aabb3d841d0d' }

local Glow = chef.Glow or (function()
  local Glow = {}
  local ID, HUDS, NEED, NEAR, GONE = 'd75fc8097940714b', '927f068f06c591fe', 2, 85, 1
  local INTENSITY = { [2] = 1.5, [3] = 3, [4] = 6, [5] = 12 }  -- (emissive_intensity, by the row)
  Glow.reds = {}                                     -- (the pictures that glow red; the weapons add their plain ring)
  for name, hex in pairs(DECAL) do
    if type(hex) == 'string' and (name:find('_red$') or name:find('^enemy_')) then Glow.reds[hex] = true end
  end
  -- what's asked of a mission once: loaded: this material, huds: HUD+'s; failed: given up on it for this mission
  local G = { started = false, state = nil, trial = nil, shown = 0, seen = 0, passed = false, world = nil, loaded = nil,
              huds = nil, failed = false }

  local function save(state)
    local ok, err = false, 'no chef.save_table'
    if chef.save_table then ok, err = chef.save_table('glowtest', { state = state }) end
    if ok == true then return true end
    U.log('paint: glow paint: saving %s was refused (%s)', tostring(state), tostring(err))
    return false
  end

  -- What the last launch left. First in the start, as nothing may stop it.
  function Glow.start()
    G.started = true
    local t = chef.load_table and chef.load_table('glowtest') or nil
    local st = type(t) == 'table' and t.state or nil
    if cfg.glow == 1 and (st == 'trying' or st == 'crashed') then
      save(nil)
    elseif st == 'trying' then
      save('crashed')
      G.state = 'crashed'
      U.log('paint: glow paint: the game ended while it was on trial: the standard paint until F9\'s Circle paint '
        .. 'goes back to Standard')
      if type(chef.notify) == 'function' then
        chef.notify('glow paint ended the game last time: it stays off', 6, 255, 180, 80)
      end
    elseif st == 'ok' or st == 'crashed' then
      G.state = st
    end
  end

  -- F9's row. At 1, a crash on record clears, and so does a trial: nothing's on trial with the row at 1.
  function Glow.set(v)
    local n = tonumber(v)
    n = (n == 2 or n == 3 or n == 4 or n == 5) and n or 1
    if G.started and n ~= cfg.glow then U.log('paint: glow paint: F9\'s row is now %d', n) end
    cfg.glow = n
    if n == 1 and (G.state == 'trying' or G.state == 'crashed') then
      G.state, G.trial, G.passed, G.shown = nil, nil, false, 0
      save(nil)
    end
  end

  -- a trial's end, the game having got through it: what's on disk now
  local function settle()
    G.state, G.trial, G.passed, G.shown = G.passed and 'ok' or nil, nil, false, 0
    save(G.state)
  end

  -- the mission's over or the game's closing
  function Glow.quit(why)
    if G.state ~= 'trying' then return end
    local passed = G.passed
    settle()
    U.log('paint: glow paint: %s: %s', why, passed and 'it passed'
      or 'no crash, not finished: the next circle tries again')
  end

  -- each world, from whichever part sees it first
  function Glow.world(wid)
    if wid == G.world then return end
    G.world, G.loaded, G.huds, G.failed = wid, nil, nil, false
    Glow.quit('a new world')
  end

  local function can_get(hex)
    local id = chef.call('IdString64.from_hex', hex)
    return id ~= nil and chef.call('Application.can_get', 'material', id) == true
  end

  -- is HUD+'s paint loaded on this mission? (not every mission loads it)
  function Glow.huds_ok()
    if G.huds == nil then
      G.huds = can_get(HUDS)
      if not G.huds then U.once('huds', 'paint: the standard paint is not loaded on this mission: the plain paint') end
    end
    return G.huds
  end

  -- Another material on a decal, in the slot HUD+ put its own: its mesh and material as they are now, as what was
  -- fetched before the swap is stale (Chef's rule for a material's handle: this frame's, and since the last swap).
  -- False: nothing was swapped. Nil, or no material: it was, and they can't be had.
  local function swap(u, m, hex)
    local slot = chef.call('Mesh.material_slot_id', m, 1)
    local id = chef.call('IdString64.from_hex', hex)
    if slot == nil or id == nil then return false end
    chef.call('Unit.set_material', u, slot, id)
    local m2 = chef.call('Unit.mesh', u, 1)
    return m2, m2 ~= nil and chef.call('Mesh.material', m2, 1) or nil
  end

  -- HUD+'s paint on a decal whose mesh is m (the user's tests, 2026-11-01: no crash, ground red and the Helldiver
  -- clean): the decal's own material paints whatever's in its box, you and enemies too, and overlaps stack; 927f is
  -- masked to terrain and static props by the shader. Its whole recipe, as HUD+ 0.2.8 had it: the slot, the picture
  -- (the caller's), normal_opacity and use_forward_axis at 0. Unlike the decal's own, it honours alpha_multiplier, so
  -- it stays at 1: the look is in the pictures. Its mesh and material, or what swap gives.
  function Glow.huds(u, m)
    local m2, mat = swap(u, m, HUDS)
    if not m2 or mat == nil then return m2 end
    chef.call('Material.set_scalar', mat, DECAL.alpha, 1)
    chef.call('Material.set_scalar', mat, 'normal_opacity', 0)
    chef.call('Material.set_scalar', mat, 'use_forward_axis', 0)
    return m2, mat
  end

  local function idle(d) return not chef.unit_alive(d.u) or chef.time() - G.seen > GONE end

  -- the glow a new circle gets now, its row; nil: none, HUD+'s paint
  function Glow.want()
    local v = cfg.glow
    if v == 1 or not G.started or G.failed or G.state == 'crashed' then return nil end
    if G.loaded == nil then
      G.loaded = can_get(ID)
      if not G.loaded then U.log('paint: glow paint is not loaded on this mission: the standard paint') end
    end
    if not G.loaded then return nil end
    if G.trial and not idle(G.trial) then return nil end               -- (one decal first)
    return v
  end

  -- Does a decal coming out of its pool wear what a new circle would? (d.glow: the row it was dressed at.) What the row
  -- was then doesn't matter on the decal on trial.
  function Glow.fits(d) return d == G.trial or d.glow == Glow.want() end

  -- May this new decal have it? The first one's breadcrumb goes on disk here, before any swap.
  function Glow.claim(d)
    if not Glow.want() then return false end
    if G.state == 'ok' or G.passed then return true end
    if G.state ~= 'trying' then
      if not save('trying') then
        U.log('paint: glow paint: no breadcrumb, so no try on this mission')
        G.failed = true
        return false
      end
      G.state, G.shown = 'trying', 0
      U.log('paint: glow paint: trying it on one circle (if the game dies now, the next start keeps it off)')
    end
    G.trial, G.seen = d, chef.time()
    return true
  end

  local function give_up(u, swapped, why)
    U.log('paint: glow paint failed (%s): the standard paint for this mission', why)
    G.failed = true
    if G.state == 'trying' and not G.passed then settle() end
    -- (left as it stands the swapped decal is the material's own: a black circle with a blinding blue glow)
    if swapped then chef.despawn(u) end
  end

  -- The glow's colour on a material fetched this frame, for its picture: nil, or what went wrong.
  function Glow.tint(mat, tex)
    local gt = chef.assets and chef.assets.glow_tints and chef.assets.glow_tints[tex]
    local v
    if gt then
      v = chef.call('Vector3', gt[1], gt[2], gt[3])
    else
      local other = Glow.reds[tex] and 0 or 1
      v = chef.call('Vector3', 1, other, other)
    end
    if v == nil then return 'no vector' end
    local _, why = chef.call('Material.set_vector3', mat, 'emissive_color', v)
    return why
  end

  -- The recipe, whole, on a decal Glow.claim gave: picture tex, the row's glow. In one frame, on the material fetched
  -- after the swap. Albedo is the picture x base_color, so it goes white; the angle fade reads the surface's up, not
  -- its y, with use_forward_axis 0, full to about 66 degrees of slope and none by 84, the numbers 927f carries for
  -- "stay off walls"; depth_fade fades the last of the box: 1 divides by zero, and 0 fades the paint away from the
  -- box's middle. Its mesh, or nil: it failed, and if the swap was made the decal is gone.
  function Glow.dress(u, tex)
    local nm = chef.call('Unit.num_meshes', u)
    local m = type(nm) == 'number' and nm >= 1 and chef.call('Unit.mesh', u, 1) or nil
    local m2, mat = false, nil
    if m ~= nil then m2, mat = swap(u, m, ID) end
    if not m2 then
      give_up(u, m2 == nil, 'no mesh or slot')
      return nil
    end
    if mat == nil then
      give_up(u, true, 'no material')
      return nil
    end
    local white, id = chef.call('Vector3', 1, 1, 1), chef.call('IdString64.from_hex', tex)
    if white == nil or id == nil then
      give_up(u, true, 'no vector or picture id')
      return nil
    end
    local _, e = chef.call('Material.set_texture', mat, DECAL.color, id)
    local _, e2 = chef.call('Material.set_vector3', mat, 'base_color', white)
    local bad = e or e2 or Glow.tint(mat, tex)
    local function scalar(name, v)
      local _, why = chef.call('Material.set_scalar', mat, name, v)
      bad = bad or why
    end
    scalar('emissive_intensity', INTENSITY[cfg.glow] or 0)
    scalar('use_angle_fade', 1)
    scalar('angle_fade_start', 1.4)
    scalar('angle_fade_end', 1.1)
    scalar('decal_fade_exp', 1)
    scalar('depth_fade', 0.95)
    scalar('use_forward_axis', 0)
    if bad then
      give_up(u, true, tostring(bad))
      return nil
    end
    chef.call('Mesh.refresh_instance_hash', m2)
    return m2
  end

  -- A frame decal d is shown, dist m from the camera. (Only asked of a decal that's out: parked, it counts for
  -- nothing; nor does one the game has taken, under a zone that hasn't changed.)
  function Glow.seen(d, dist, dt, now)
    if d == nil or d ~= G.trial or not chef.unit_alive(d.u) then return end
    G.seen = now
    if dist > NEAR then return end
    G.shown = G.shown + math.min(dt, 0.1)
    if G.shown >= NEED then
      G.trial, G.passed = nil, true
      settle()
      U.log('paint: glow paint held on one circle for %d s: every circle from now on', NEED)
    end
  end

  function Glow.trial() return G.trial end

  return Glow
end)()
chef.Glow = Glow

chef.pictures=DECAL
chef.Glow=Glow
local weapon_part = function(...) local chef, CLOG, VERSION = ...
local M = { version = VERSION }
-- (the map census gets a log of its own, or it would fill this one: each own_log points chef.log at its file, so CLOG
-- keeps the first one's)
-- (prelude.lua makes the own_log calls, as each one rebinds chef.log and blast_radius has to come last; CLOG comes in
-- as an argument. chef here is prelude.lua's weapon_chef: its log is land_probe's, its option and on_change put w_ on
-- an id, and it carries what the two parts share: cfg, F9's rows that drive both, and Glow. Every other call goes
-- straight through to Chef. Findings written before the merge's fixes number their lines by probe.lua, which this file
-- no longer keeps to: go by the names.)

local floor, min, max, sqrt, abs = math.floor, math.min, math.max, math.sqrt, math.abs
local pi, atan2 = math.pi, math.atan2
local fmt = string.format

local PLAYER = '4d1c334d294dfa97'      -- the third-person Helldiver unit
local ROUND = 'a6cd8a90185b6567'  -- a grenade launcher's round (the pistol's, every launcher's, the mortar sentry's)
-- the game's decal unit, as the stratagem half paints with it: it paints along its local Y onto whatever lies in its
-- box, its picture's u along its local X and v along its local Z, 1 m a unit of scale. Its pictures: the stratagem
-- half's filled circle, HUD+'s picture, a see-through filled circle with a solid rim, on both circles, so the inner
-- zone reads heavier as HUD+'s did, and on the paint along the arc; its red one while you stand inside the blast; and
-- two of this part's own (murmur64 of mods/landprobe/rim and rim_red): a plain ring, no fill, F9's outline look
local DECAL = { unit = '1b798f4f99a0b8c8', color = 'color_map', alpha = 'alpha_multiplier', park = -5000,
                chain_near_r = 8, chain_sin = math.sin(math.rad(10)) }
-- (one table: Lua 5.1 lets a function keep at most 200 locals; the two lines inside stay as they are, since the build
-- checks each against murmur64 of its picture's name)
local PIC
do
  local T = chef.assets and chef.assets.tex
  local RIM_WHITE = T and T.s4_outer[1] or '6b989a09aa5cdcad'
  local RIM_RED = T and T.s4_outer.red or '80e9ca15739a7b7e'
  PIC = { disc = T and T.s1_outer[1] or chef.pictures.disc_white,
          disc_red = T and T.s1_outer.red or chef.pictures.disc_red,
          rim = RIM_WHITE, rim_red = RIM_RED }
  if T then
    chef.Glow.reds[T.fill.red] = true
    chef.Glow.reds[T.dash.red] = true
    chef.Glow.reds[T.enemy_disc_red] = true
    chef.Glow.reds[T.enemy_dash_red] = true
    chef.Glow.reds[T.s1_outer.red] = true
    chef.Glow.reds[T.s1_inner.red] = true
    chef.Glow.reds[T.s3_outer.red] = true
    chef.Glow.reds[T.s3_fill.red] = true
    chef.Glow.reds[T.s4_outer.red] = true
    chef.Glow.reds[T.s4_inner.red] = true
  else
    chef.Glow.reds[RIM_RED] = true
  end
end
-- your Helldiver's network type and its crosshair-point field (a stand-in name with the same hash)
local AV = { name = 'vvhx8ga', aim = 'npqf7xc', aim_id = 'bdc1cb8a', twin = 'look_at_position', twin_id = 'af97ede7',
             pos = 'position', pos_id = '8bbeb160' }
-- The game's own word on your aim (1.2.3): your Helldiver's flags field 6ff0e58a (stand-in gz3n3yj), three 64-bit words
-- as 16-digit hex (at rest 000400000000000a 0080000000000000 0000000000000000: our probe's log, 2026-10-27). Word 2's
-- bit 18 (0x40000) is set while you aim, held or toggled, any device, first person too, and clears when the aim ends;
-- its bit 22 (0x400000) while the weapon settings wheel is open. NarrowHUD by luka189 found both (its 2.0.1 and 2.1.1
-- notes). Till 1.2.2 right mouse was this part's only aim, so a controller, toggle aim or an aim key moved off the
-- mouse had no weapon arcs (two Nexus reports, 2026-11-03), nor had an aim held with F9 open (Chef gives a mod no
-- mouse then). ads, wheel: this frame's (nil: not read, or not three hex words). What's done with it: AIMF.aim, below
-- ZOOM. Word 1 says when you throw (1.2.4's second build; the user's 1.2.4 logs, 2026-11-03): its 2nd digit's 4 (bit
-- 58) is up from the moment a throw starts (an equipped grenade's at the press, a quick throw's ~0.1 s after its throw
-- pose reads, any key, any device) till a moment past the release, which its 3rd digit's 4 (bit 54) marks: 040400...
-- a throw, 044400... its release, 004400... after it, then clear. Never up while a grenade's only carried. throw,
-- release: this frame's (nil: not read). What's done with them: TH.cook_of. Word 2's 4th digit's 4 (bit 50): you're
-- seated in a vehicle (the user's vehicle test of 1.2.4, 2026-11-03: set in 8 of 8 samples in a tank's and an FRV's
-- seats, none of 403 on foot), seat; raw: the aim bit whatever F9's row and the drop say, for AIMF.revive. Both read
-- whatever that row says
local AIMF = { id = '6ff0e58a', name = 'gz3n3yj', kind = '5d9752f9.6ff0e58a', wait = 0.5, calm = 0.15, rise = 0.25,
               settle = 0.6, far_max = 5, wheel_max = 3, cap = 40, said = 0, far = 0, near = 0, wheel_t = 0, ads = nil,
               wheel = nil, throw = nil, release = nil, seat = nil, raw = nil, proven = false, mouse_off = false,
               miss_max = 0.6, revive_after = 0.5, revive_max = 2, revived = 0, back_t = 0, seat_said = 0,
               seat_cap = 40, first = 1.0, mouse_back = 0, mouse_back_max = 10 }
-- bit 2 (value 4) of the i-th hex digit from the left: the aim is digit 12's (bit 18), the wheel digit 11's (bit 22)
function AIMF.bit(w, i)
  local n = tonumber(string.sub(w, i, i), 16)
  if not n then return nil end
  return floor(n / 4) % 2 == 1
end
function AIMF.hex16(w) return type(w) == 'string' and #w == 16 and string.find(w, '^%x+$') ~= nil end
-- this frame's flags, off your Helldiver's object (s, goid: there this frame and of its type, which declares the field:
-- crosshair() checks both). A crash key of its own: a read the game died on would be refused alone. aim: the aim and
-- the wheel are read too (F9's "Controller and toggle aim" on and the flag not dropped, AIMF.check: crosshair() says);
-- the throw whatever that row says, as it's about aiming (TH has checks of its own on it)
function AIMF.read(s, goid, aim)
  local v = chef.call_kind('GameSession.game_object_field', AIMF.kind, s, goid, AIMF.name)
  if type(v) ~= 'table' then return end
  local w1, w = v[1], v[2]
  local ok1, ok2 = AIMF.hex16(w1), AIMF.hex16(w)
  if ok2 and aim then AIMF.ads, AIMF.wheel = AIMF.bit(w, 12), AIMF.bit(w, 11) end
  if ok2 then AIMF.raw, AIMF.seat = AIMF.bit(w, 12), AIMF.bit(w, 4) end
  if ok1 then AIMF.throw, AIMF.release = AIMF.bit(w1, 2), AIMF.bit(w1, 3) end
  if ok1 or ok2 then
    AIMF.words = tostring(w1) .. ' ' .. tostring(w) .. ' ' .. tostring(v[3])   -- (all three, for TH.flag_note's log)
  end
end
-- the weapon objects' fields (NarrowHUD's roles): whose it is (a peer id), its options (the ammo type in the bits at
-- 4), the Commando's laser guidance, its trigger held, the carry field, only logged (what its values mean for a
-- weapon isn't known yet), its fire mode (the One-Two's underbarrel in the bits at 8), its position (logged: does it
-- tell the weapon in your hands from the ones on your back?) and its reload stage (1.2.4, RLD: the kneeling reload;
-- the network config's role reload_stage, on every weapon here that reloads, none of the throwaway launchers)
local WF = { owner = { id = '3ccffa7f', name = 'g5g7b9d' }, options = { id = '31f86165', name = 'ozvglfc' },
             guide = { id = 'f8d23bd2', name = 'vnbwh6a' }, held = { id = '3132608f', name = 'jkcsuw' },
             carry = { id = '788b9753', name = 'n5jmvf' }, fire_mode = { id = '49c250a6', name = 'if5_pz' },
             pos = { id = '8bbeb160', name = 'yapgpda' }, reload = { id = 'cd889dbc', name = 'r290mha' } }

-- The weapons (HUD+'s were the explosive rounds; the Autocannon and the Spear are left out): id and sn its network type
-- and a stand-in name (like: a second network type of the weapon named, every other number taken from it); unit its
-- unit in your hands (muzzle_unit: where the muzzle's on a unit of its own: the One-Two's launcher); slot 1 primary, 2
-- secondary, 3 support; poses its hand poses (NarrowHUD's seed); none: no arc or circle is drawn for it (flat shots an
-- arc adds nothing to, and the Missile Pistol's guided one), but it keeps the row, so the pose it shares isn't handed
-- to whatever else fits it; m grams, v m/s, drag and g (gravity) factors, d mm, or k the drag as a = k v^2.
-- The circles (the game's numbers, hd2-datamined build 26088801 with the wiki's names), HUD+'s rule: solid is the
-- game's inner radius, faint its outer, or the footprint of what the weapon scatters for the Airburst (the spread of
-- its cluster, 20 m), the De-Escalator (the reach of its arcs, 10 m) and the EAT-700 (its fire, 14.5 m). Neither is
-- where a blast kills you: that goes by your armour and your health.
-- modes: by the options field's bits at 4, a name and what changes; arm: metres before it arms
-- (closer, a grenade launcher's round bounces off); life: seconds before it goes off by itself (expire) or is gone;
-- inherit: your own velocity is added to the shot; charge: the Epoch's circles are min until the trigger's been held
-- `from` s, full from `to` s; round: fires the grenade launcher round; guided: flies where the crosshair is while its
-- laser is on: its circles sit there, with no arc; underbarrel: the
-- rifle's grenade launcher, only while the fire mode field has that bit; kind: its projectile's unit (the datamine's
-- projectile units, the way to follow its shots; a kind 0.2 found and saved goes first); guess: its launch speed isn't
-- measured yet (said on its shots); kneel: it reloads kneeling, and its arc isn't drawn while it does (RLD)
local WEAPONS = {
  { id = '8c0aee6e', sn = 'pcdv3w', unit = '02eecd0b1fa49630', name = 'GL-21 Grenade Launcher', slot = 3,
    poses = { 51 },
    m = 50, v = 100, drag = 1.2, g = 1, d = 40, solid = 3.5, faint = 7.5, arm = 7, round = true },
  { id = '6b47e064', sn = 'yl2gysa', unit = '88c2d09ad85a7c9f', name = 'GL-28 Belt-Fed Grenade Launcher', slot = 3,
    poses = { 50 },
    m = 50, v = 100, drag = 1.2, g = 1, d = 40, solid = 2, faint = 4, arm = 5, round = true },
  { id = '362577f7', sn = 'vqjgpra', unit = '52e4334e6a128caf', name = 'GP-31 Grenade Pistol', slot = 2,
    poses = { 1, 30, 36 },
    m = 50, v = 100, drag = 1.2, g = 1, d = 40, solid = 2.25, faint = 6.5, arm = 4, round = true },
  { id = '17b02218', sn = 'pyo51wa', unit = '006e44327bb953fe', name = 'GL-15 Evictor', slot = 1, poses = { 80 },
    m = 50, v = 100, drag = 1.2, g = 1, d = 40, solid = 2.25, faint = 5.5, arm = 7, round = true },
  { id = 'e1f10066', sn = 'x4eez5', unit = 'fe3b29b2cfa63f9b', name = 'GL-52 De-Escalator', slot = 3, poses = { 51 },
    m = 50, v = 100, drag = 1.2, g = 1, d = 40, solid = 1, faint = 10, arm = 4, round = true },
  { id = '15ae0889', sn = 'zoaemkb', unit = '8dc91f277c6096ee', name = 'R-36 Eruptor', slot = 1, poses = { 10 },
    m = 100, v = 180, drag = 0, g = 0, d = 20, solid = 4, faint = 7, life = 1.0, expire = true,
    ring_only = true },
  -- (it takes your velocity: 16 of 22 moving shots in 0.5.1's log were closer with it added)
  { id = 'eb38d34e', sn = 'zshdarb', unit = 'f49227a0630a3f7f', name = 'CB-9 Exploding Crossbow', slot = 1,
    poses = { 70, 36, 30 },
    m = 100, v = 100, drag = 1, g = 0.5, d = 15, solid = 3, faint = 6, inherit = true },
  { id = '36fcbd00', sn = 'rl1ken', unit = '9eb160830321bfd6', name = 'GP-20 Ultimatum', slot = 2,
    poses = { 70, 30, 36 },
    m = 500, v = 20, drag = 0.5, g = 1, d = 80, solid = 2, faint = 12, inherit = true },
  { id = '303d2220', sn = 'cltj79b', unit = '05d8d8c073b9d502', name = 'SG-8P Punisher Plasma', slot = 1,
    poses = { 80 },
    m = 100, v = 90, drag = 4, g = 3, d = 20, solid = 2.3, faint = 3, arm = 1 },
  { id = '314a1bf5', sn = 'hg8xdoa', unit = 'e8d5f49ad7780e54', name = 'PLAS-45 Epoch', slot = 3, poses = { 20 },
    m = 100, v = 250, drag = 0.1, g = 2, d = 20, solid = 2.3, faint = 3, life = 0.6, expire = true, kneel = true,
    charge = { from = 2.4, to = 2.5, min = { 2.3, 3 }, full = { 3, 4 } } },
  { id = 'b2bfd847', sn = 'mxfr0g', unit = '9f80d67a12a7e40f', name = 'GR-8 Recoilless Rifle', slot = 3, poses = { 20 },
    m = 3300, v = 250, drag = 0.3, g = 1, d = 85, solid = 3, faint = 7.5, kind = '4fd8795ed60f5579', kneel = true,
    modes = { [0] = { name = 'HEAT', solid = 1.5, faint = 3 },
      [1] = { name = 'HE', solid = 3, faint = 7.5, drag = 0 } } },
  { id = '6ec2a850', sn = 'lh9psp', unit = '80932fa0ed6901d3', name = 'EAT-17', slot = 3, poses = { 21 },
    m = 2500, v = 200, drag = 0, g = 1, d = 75, solid = 1.5, faint = 3, kind = '92b70eddfa065a49' },
  { id = '603f3825', sn = 'xwyv6va', like = '6ec2a850' },
  { id = 'd724a2f9', sn = 'v9tes', unit = 'b2b5e0d185605f9e', name = 'EAT-700 Expendable Napalm', slot = 3,
    poses = { 20 },
    m = 2500, v = 200, drag = 0, g = 1, d = 75, solid = 1.6, faint = 14.5, kind = '92b70eddfa065a49' },
  { id = 'c0ff5282', sn = 'xbn9pc', unit = '7617642765ac38c7', name = 'EAT-411 Leveller', slot = 3, poses = { 20 },
    m = 500, v = 50, drag = 0.5, g = 1, d = 80, solid = 10, faint = 25, kind = '0511db0bca94fa78' },
  -- (3 and 20: the game's inner radius, and the user's footprint of the cluster, as for the De-Escalator and the
  -- napalm. By the game's numbers a low burst's bomblets land 3 m out at the median, none past 16 m. CLUSTER's outer
  -- grows on an air burst; FLAK's own spread isn't measured yet: bomblets are logged, BOMB)
  { id = '8a3c6fee', sn = 'atz1va', unit = '26e40437ea275296', name = 'RL-77 Airburst Rocket Launcher', slot = 3,
    poses = { 20 },
    m = 3300, v = 250, drag = 0.3, g = 1, d = 85, solid = 3, faint = 20, kind = '36ab9a3dcae3d562', kneel = true,
    modes = { [0] = { name = 'FLAK', life = 1.5, expire = true },
              [1] = { name = 'CLUSTER', life = 0.25, expire = true, cluster = true } } },
  { id = '3d538455', sn = 'nu2o21a', unit = '5990123d142b16cb', name = 'MLS-4X Commando', slot = 3, poses = { 20 },
    m = 350, v = 70, drag = 0, g = 0, d = 66, solid = 1, faint = 2, guided = true },
  -- (1.2.6, a Nexus ask. A 10 mm spear with no blast where it hits: its gas is its expiry explosion, where it stops or,
  -- hitting nothing, in the air once its 1.7 s are up (projectile row 324, build 26088801: 300 m/s, 100 g, drag 4,
  -- gravity 1, life 1.7; explosion type 97, s11_speargun/expiry: inner 2, outer 5, a 10 s gas field of radius 5;
  -- HD2Runtime's catalogue names it). Its speed is the data's, never measured in play (guess). Under its launch line
  -- 0.6 m at 100 m, 2.9 at 200. It passes through light and medium enemies, so the cloud can form behind one. Pose 15:
  -- NarrowHUD's seed and the user's own log (2026-10-31 14:22:25: pose 15 with 2df95dfe in hand); no other row has it.
  -- inherit: its row's flags share the Crossbow's bit (unproven: the shot lines' "with your velocity" says). One
  -- spear a magazine: hidden while it reloads, as the Recoilless is (kneel; agreed with the user, 2026-11-04). kind:
  -- the row's unit, a real one in its package (the research of 2026-11-04)
  { id = '2df95dfe', sn = 'jq39fx', unit = '3828e2051aa9e897', name = 'S-11 Speargun', slot = 3, poses = { 15 },
    m = 100, v = 300, drag = 4, g = 1, d = 10, solid = 2, faint = 5, life = 1.7, expire = true, inherit = true,
    kind = 'f21e8dd5e27fef7c', guess = true, kneel = true, ground = true },
  -- (a thrown sticky thermite charge, hornet_pistol_grenade: plain gravity, no drag, no life; the data's 150 m/s row is
  -- never fired. Its kind is the charge's unit: 87a8a187b6fd68fd is only its entity's id, and no unit has that. 100 m/s
  -- and full gravity as measured: 8 of 10 charges in the 0.5.2 log read 99.6-100.1 m/s, g 9.5-9.9, the arc 0.2-1.1 m
  -- off at 30-239 m)
  { id = 'f94a73b3', sn = 'iw3a4hj', unit = 'e91f569c2ad8af01', name = 'P-34 Breacher', slot = 2, poses = { 1, 30, 36 },
    v = 100, k = 0, g = 1, solid = 1.5, faint = 2.5, kind = 'ccf18b6315a3d67f' },
  { id = '1220e497', sn = 'fy1w9ra', unit = 'dbb6c961c59fadc1', name = 'P/40-K Bolt Pistol', slot = 2,
    poses = { 1, 36, 30 }, none = true },
  { id = 'fd585726', sn = 'e5j54r', unit = '14d5d4506056c7a4', name = 'P-33 Missile Pistol', slot = 2,
    poses = { 1, 30, 36 }, none = true },
  -- (its launcher is an object and a unit of its own, 0.433 m from the rifle's root, with a muzzle of its own; the
  -- rifle's fire mode says which is up. In rifle mode nothing's shown)
  { id = '3244dc49', sn = 'na3ik9', unit = 'a955c4ea6f6d4203', name = 'AR/GL-21 One-Two (underbarrel)', slot = 1,
    poses = { 10 },
    m = 50, v = 100, drag = 1.2, g = 1, d = 40, solid = 2.25, faint = 6.5, arm = 4, round = true,
    underbarrel = { bit = 8 }, muzzle_unit = '02cd7321cd8445f5' },
  -- (the Grenadier Battlement: you sit at its gun, the GL-21's very unit, so the GL-21's flight and rings. seat: only
  -- with that unit within that many m of your hand, whatever the rest says: its carry field stays "on you" after you've
  -- left, it has no owner field, and the HMG and the WASP share pose 51. Never logged: that its object's listed as
  -- yours, how far your hand sits from the gun, that its shell is the round kind. Any of those wrong: no arc, and
  -- nobody else is touched)
  { id = '17db8107', sn = 'eqxvds', unit = '02eecd0b1fa49630', name = 'Grenadier Battlement', slot = 3, poses = { 51 },
    m = 50, v = 100, drag = 1.2, g = 1, d = 40, solid = 3.5, faint = 7.5, arm = 7, round = true, seat = 1.2 },
  -- (C4's detonator: here for its object, its pose and its unit alone: what's drawn for it is TH.c4's)
  { id = '6b2c3bed', sn = 'kbv6zx', unit = '51f50d6321f52f3d', name = 'C4', slot = 3, poses = { 42 }, none = true },
}
local BY_ID = {}
for _, w in ipairs(WEAPONS) do BY_ID[w.id] = w end
for _, w in ipairs(WEAPONS) do
  if w.like then
    for k, v in pairs(BY_ID[w.like]) do if w[k] == nil then w[k] = v end end
  end
end

-- the settings (F9), this part's: ring the end ring (MARK.over); backup the circle painted along the arc
-- on a steep shot (chain); arc_on the arc drawn on past the landing, for the ground to cut where the shot really goes
-- in (off: it stops at the mark); arc_first the arc in first person too; map the ground map (MAP); census the map
-- census (CS), on in a test build so whatever planet gets played can be replayed, off in a release, and a row for the
-- new planets; nades: the arc and circle of a grenade in your hand; strat: the arc and ring of a stratagem ball in your
-- hand; calm: the circle a quarter second behind on far ground (SMOOTH.calm). What's not here is the stratagem half's,
-- as F9 has one row for both: debug, style (1 filled; its rings and dashes are both this part's plain rings) and
-- huds_paint. map_key: F9's Map key (a key name; 'off' none): right mouse with the map up isn't an aim. aim_flag: the
-- game's own aim counts too (AIMF), F9's "Controller and toggle aim". aim_by: F9's "Arc follows" (1.2.6), 1 your view
-- (as till then), 2 your weapon (XC.weapon; the default since 1.2.6 build 2). Since 1.2.0 backup, arc_on, len, calm
-- and map have no row: each stays as here.
local cfg = setmetatable({ arc = true, arc_look = 1, memory = true, backup = true, core = true, len = 500,
                           ring = 1, arc_on = true, arc_first = true, map = true, speed = 1, nades = true,
                           strat = true, calm = true, census = string.find(VERSION, '-test', 1, true) ~= nil,
                           map_key = 'tab', aim_flag = true, aim_by = 2 },
                         { __index = chef.cfg })

local G = 9.81
local POINT_EVERY = 3             -- m of path between the arc's points (and so the backup painting's pieces)
local MUZZLE = 0.25               -- m from the hand to the muzzle, along the shot
local DEEPEST = 60                -- m under your feet (or the crosshair point, the lower) the arc is followed at most
local CHAIN_NEAR = 8              -- m (or 1.5 of its radius): the backup paints nothing closer to you, measured flat
                                  -- (0.4's 4 m painted the rocks under you, aimed down off a cliff)
local SMIN = 0.1                  -- the flattest piece the backup painting squashes for (sin of about 6 degrees)
local CHAIN_MAX = 60              -- decals the backup painting may use
local HAND_EVERY = 0.1            -- s between the in-hand checks while aiming
local HELD_WATCH = 0.5            -- s after a click the weapons' trigger fields are watched
local AIM_LOG_EVERY = 0.5         -- s between the debug lines while you aim
local PERF_EVERY = 30             -- s between the cost lines
local NEAR_PATH = 3               -- m: a projectile is first seen this close to its arc
local WAIT = 1.5                  -- s after the click a projectile is looked for
local STOPPED = 0.3               -- s without moving: a projectile that stays (stuck) has landed there
-- the ground memory: 1 m cells; a cell's height is the lowest ground seen in it within KEEP s (what stood on it gone;
-- 0.4 also kept the highest point seen in the last 6 s, and those enemies, pods and rock tops made false hills); a
-- point's height is the cells round it (3x3, else 5x5) weighed by closeness
local CELL, KEEP, SWEEP_EVERY = 1, 120, 20
local MEMORY_REACH = 650          -- m from you: crosshair points farther than any arc goes aren't remembered

local LOGC = { n = 0, max = 20000 }
local function log(f, ...)
  if LOGC.n >= LOGC.max then return end
  LOGC.n = LOGC.n + 1
  if LOGC.n == LOGC.max then
    chef.log('log line limit reached: nothing more this launch (but the shutdown line)')
    return
  end
  chef.log(f, ...)
end
local function debug(f, ...) if cfg.debug then log('debug: ' .. f, ...) end end
-- (a line for the next analysis, in its own words, as the tools that read the log know it: with Debug log on, like
-- debug's)
function LOGC.note(f, ...) if cfg.debug then log(f, ...) end end
local function notify(s)
  if type(chef.notify) ~= 'function' then return end
  if #s > 110 then s = string.sub(s, 1, 107) .. '...' end
  chef.notify(s, 4, 120, 220, 255)
end

local S = { world = nil, t0 = 0, frame = 0, said = {}, was_left = false, drawn = false, aim_log = 0,
            perf = { at = 0, idle = { n = 0, ms = 0, max = 0 }, aim = { n = 0, ms = 0, max = 0 } } }
local function T(now) return now - S.t0 end
local function once(key, f, ...) if not S.said[key] then S.said[key] = true log(f, ...) end end
local function vec(x, y, z) return chef.call('Vector3', x, y, z) end
local function xyz(v)
  if v == nil then return nil end
  local x, y, z = chef.call('Vector3.to_elements', v)
  if type(x) == 'number' and type(y) == 'number' and type(z) == 'number' then return x, y, z end
end
-- an engine Vector3 as { x, y, z }, only for a value that says it's one
local function pos_of(v)
  if type(v) ~= 'userdata' or not string.find(tostring(v), 'Vector3', 1, true) then return nil end
  local x, y, z = xyz(v)
  if x then return { x, y, z } end
end
local function norm_id(id)
  if type(id) == 'number' then
    local n, s = id % 4294967296, ''
    for _ = 1, 8 do local q = n % 16 s = string.sub('0123456789abcdef', q + 1, q + 1) .. s n = (n - q) / 16 end
    id = s
  end
  if type(id) ~= 'string' then return nil end
  return (string.gsub(string.lower(id), '^0+', ''))
end
local function peer_text(v)
  if v == nil then return nil end
  return (string.gsub(string.lower(tostring(v)), '^0+', ''))
end
local function dist(a, b) return sqrt((a[1] - b[1]) ^ 2 + (a[2] - b[2]) ^ 2 + (a[3] - b[3]) ^ 2) end
local function flat(a, b) return sqrt((a[1] - b[1]) ^ 2 + (a[2] - b[2]) ^ 2) end
local function p3(p) return p and fmt('(%.1f %.1f %.1f)', p[1], p[2], p[3]) or 'none' end
local function has(list, v) for _, x in ipairs(list) do if x == v then return true end end return false end
-- the camera's line as a unit vector
local function view(c)
  local l = sqrt(c.fx * c.fx + c.fy * c.fy + c.fz * c.fz)
  if l < 1e-9 then return 0, 1, 0 end
  return c.fx / l, c.fy / l, c.fz / l
end

------------------------------------------------------------------------------------------------ you
-- Your Helldiver's unit: the one where your own network object says you are (ME.net, read with the crosshair point, so
-- a frame old), or until that's read, the one nearest the camera within 6 m across, kept while it stays within 15 m
-- (the way Stratagem and C4 Trajectory finds it). A dead Helldiver stays a live unit, so 0.6 stayed on the corpse after
-- a death, its pose 0, no arc or circle for any weapon, till the camera was 15 m from it (19 s of a mission, 16 m away
-- in the log). Your object can't be a corpse or a teammate. Where it and the unit you have part ways and no Helldiver
-- stands where it says (a vehicle's seat, perhaps: never logged), the unit stays as it would have: this can only ever
-- add to the old way. Its right hand by its attach_hand_r node; its hand pose.
local players = chef.watch and chef.watch({ [PLAYER] = true }, 2) or nil
-- arc_up: m over your hand the arc starts, the shot's way worked out from there (all four weapons in 0.5.1's log first
-- showed their rounds 0.15-0.19 m over the hand's line: ARC_UP, in here as the main chunk is short of locals)
local ME = { unit = nil, x = nil, y = nil, z = nil, node_u = nil, node = nil, arc_up = 0.17,
             pose_frame = -1, net = nil, off2 = 4, on2 = 0.25 }
local function find_me(c)
  ME.x, ME.y, ME.z = nil, nil, nil
  if not players then return end
  local u, net = ME.unit, ME.net
  local kx, ky, kz
  if u and chef.unit_alive(u) then
    local x, y, z = chef.unit_position(u)
    -- (right on your object, no need to ask the others; further off one may be nearer: you, 1.5 m from your corpse)
    if x and net and (x - net[1]) ^ 2 + (y - net[2]) ^ 2 <= ME.on2 then
      ME.x, ME.y, ME.z = x, y, z
      return
    end
    if x and (x - c.x) ^ 2 + (y - c.y) ^ 2 < 225 then
      if not net then
        ME.x, ME.y, ME.z = x, y, z
        return
      end
      kx, ky, kz = x, y, z
    end
  end
  local best, by_net, pick
  for _, it in ipairs(players.items) do
    if chef.unit_alive(it.unit) then
      local x, y, z = chef.unit_position(it.unit)
      if x then
        local off, d = net and (x - net[1]) ^ 2 + (y - net[2]) ^ 2, (x - c.x) ^ 2 + (y - c.y) ^ 2
        if off and off <= ME.off2 then
          if not by_net or off < by_net then by_net, pick = off, { it.unit, x, y, z } end
        elseif not by_net and d < 36 and (not best or d < best) then
          best, pick = d, { it.unit, x, y, z }
        end
      end
    end
  end
  if not by_net and kx then pick = { u, kx, ky, kz } end
  ME.unit = nil
  if pick then
    ME.unit, ME.x, ME.y, ME.z = pick[1], pick[2], pick[3], pick[4]
    if u and pick[1] ~= u then chef.log('[%.1f] you: your Helldiver is a new unit', chef.time() - ME.t0) end
  end
end
local function hand()
  local u = ME.unit
  if not (u and chef.unit_node and chef.unit_alive(u)) then return nil end
  if ME.node_u ~= u then ME.node_u, ME.node = u, chef.unit_node(u, 'attach_hand_r') end
  if not ME.node then return nil end
  local x, y, z = chef.unit_position(u, ME.node)
  if x then return { x, y, z } end
end
-- Cache only a sampled pose for this frame. A seat can replace an animation table without replacing the unit.
local function hand_pose(now)
  local u = ME.unit
  if not u then return nil end
  if ME.pose_frame == S.frame and ME.pose_unit == u then return ME.pose_value end
  ME.pose_frame, ME.pose_unit, ME.pose_value = S.frame, u, nil
  local value
  if chef.read_hand_pose then
    value = chef.read_hand_pose(u)
  elseif chef.unit_alive(u)
     and chef.call_kind('Unit.has_animation_state_machine', PLAYER, u) == true
     and chef.call_kind('Unit.animation_has_variable', PLAYER, u, 'weapon_selected') == true then
    local index = chef.call_kind('Unit.animation_find_variable', PLAYER, u, 'weapon_selected')
    if type(index) == 'number' and index >= 0 and index == floor(index) and index < math.huge then
      value = chef.call_kind('Unit.animation_get_variable', PLAYER, u, index)
    end
  end
  if type(value) == 'number' and value == value and math.abs(value) < 1e6 then ME.pose_value = floor(value + 0.5) end
  return ME.pose_value
end

------------------------------------------------------------------------------------------------ your weapons
-- Your network objects, listed every 2 s, each new one tested against the weapons' types (and last your Helldiver's)
-- SORT_BUDGET type tests a frame (as the host every enemy is your object too); the one in your hands picked every
-- HAND_EVERY s while aiming: yours (its owner field, when it has one), carried (its carry field, when it has one: the
-- low two bits are 0 carried, 1 in a pod, 2 lying on the ground, and backpack weapons add 4; in the 0.5.2 log it named
-- the launcher in your hands all 3 times 'last fired' had it wrong, the napalm wearing the Leveller's 25 m circle until
-- the shot), with the hand pose now (its type's poses, or one learned for it). Of those the hand rule has the first
-- word (WEAP.held, with the gun below); two of yours that it can't tell apart: the number key you pressed last (1
-- primary, 2 secondary, 3 support), else the last one fired with that pose, else the newest. Fields are read only when
-- the type declares them, on an object checked this frame to exist and be that type. WEAP.mask: a thing this probe
-- doesn't know is in your hands (WEAP.masked). keys: when each number key was last pressed.
local WEAP = { objs = {}, next = 0, key = nil, cur = nil, at = 0, said_pose = {}, queue = {}, avatar = nil, swap = nil,
               pose_at = 0, last_pose = nil, mask = nil, keys = {}, swap_in = 1.2, keys_in = 1 }
local SORT_BUDGET = 400
-- the poses learned from your trigger: poses[pose] = { weapon id, ... }, the last fired first (saved as 'poses')
local LEARN = { poses = {}, watch = nil }
-- The Breacher's tracker (what it does is with the shots; it's here for scan_weapons, which tells it what's new).
-- kinds, the charge's first; pistol: the Breacher's own unit; net: the charge's network type and its two fields,
-- stand-ins with the same hashes (ids as norm_id leaves them: Network.object_info's come without leading zeros); ok:
-- does the type declare both, asked once a session at the first click (nil: not asked yet); the rest, its numbers.
local BR = { kinds = { 'ccf18b6315a3d67f', '87a8a187b6fd68fd', 'a00481bb8eade28c', '6b9572ac0f687394' }, active = nil,
             pistol = 'e91f569c2ad8af01', ok = nil, window = 3, near = 0.05, still = 0.3, least = 1.5, slow = 0.1,
             till = 8, max_pts = 300, max_units = 4, fit_t = 0.4, shown = 30,
             net = { id = 'a5ab72b6', sn = '0llwqc1', pos = { id = norm_id('0d0b8ee1'), name = 'zma5kmb' },
                     rot = { id = norm_id('5caae5e0'), name = 'nw7rgoc' } } }
local function fields_of(w)
  if w.fields == nil then
    w.fields = {}
    local info = chef.call('Network.object_info', w.sn)
    if type(info) == 'table' and type(info.fields) == 'table' then
      for _, f in ipairs(info.fields) do
        local id = type(f) == 'table' and norm_id(f.id)
        if id then w.fields[id] = true end
      end
    end
  end
  return w.fields
end
local function still(s, goid, w)
  return chef.call('GameSession.game_object_exists', s, goid) == true
     and chef.call_kind('GameSession.game_object_is_type', w.id, s, goid, w.sn) == true
end
local function wfield(s, goid, w, f)
  if not fields_of(w)[f.id] then return nil end
  return chef.call_kind('GameSession.game_object_field', w.id .. '.' .. f.id, s, goid, f.name)
end
-- Your player object: your armour and your ship, said once a mission, for the grenades (Servo-Assisted and Desert
-- Stormer throw further) and Blast Radius Markers (the six numbers read 5 4 3 5 5 4, the user's Ship Management tiers
-- top to bottom: Patriotic Administration, Orbital Cannons, Hangar, Bridge, Engineering Bay, Robotics Workshop).
WEAP.me = { id = '803159b3', sn = 'un6y1d', armor = { id = norm_id('b7d3a2ec'), name = 'armor_set' },
            tiers = { id = norm_id('7f863207'), name = 'm9l7yi' } }
function WEAP.you(now, s, goid)
  local me = WEAP.me
  if not still(s, goid, me) then return end
  local a, t = wfield(s, goid, me, me.armor), wfield(s, goid, me, me.tiers)
  local tiers = {}
  if type(t) == 'table' then
    for i = 1, #t do tiers[i] = tostring(t[i]) end
  end
  WEAP.armour = type(a) == 'number' and fmt('%08x', a % 4294967296) or nil
  LOGC.note('[%.1f] you: armour %s, ship tiers %s', T(now),
    type(a) == 'number' and fmt('%08x', a % 4294967296) or tostring(a),
    #tiers > 0 and table.concat(tiers, ' ') or 'none')
end
local function scan_weapons(now, s, me, want_allies)
  local allies = want_allies == true and chef.scope.hosting == true
  if WEAP.revision ~= chef.scope.revision then
    WEAP.objs, WEAP.queue, WEAP.next, WEAP.revision = {}, {}, 0, chef.scope.revision
  end
  if WEAP.allies and not allies then
    for goid, obj in pairs(WEAP.objs) do
      if obj.foreign then WEAP.objs[goid] = nil end
    end
  end
  WEAP.allies = allies
  if now >= WEAP.next then
    WEAP.next = now + 2
    local seen = {}
    local function collect(ids, foreign, limit)
      if type(ids) ~= 'table' then return 0 end
      local list, added = {}, 0
      for _, goid in pairs(ids) do
        if type(goid) == 'number' and not seen[goid] then
          list[#list + 1] = goid
        end
      end
      if foreign then
        table.sort(list)
        -- Interleave newest (highest goid, mid-match called-in ally support weapons like EAT-411)
        -- with oldest (lowest goid, start-of-match primary/secondary) at 3:1 high-first ratio!
        local ordered, lo, hi = {}, 1, #list
        local cap = limit or #list
        while lo <= hi and #ordered < cap do
          for _ = 1, 3 do
            if lo > hi or #ordered >= cap then break end
            ordered[#ordered + 1] = list[hi]; hi = hi - 1
          end
          if lo <= hi and #ordered < cap then
            ordered[#ordered + 1] = list[lo]; lo = lo + 1
          end
        end
        list = ordered
      end
      for _, goid in ipairs(list) do
        if limit and added >= limit then break end
        seen[goid] = true
        added = added + 1
        local prev = WEAP.objs[goid]
        if prev == nil then
          WEAP.objs[goid] = { goid = goid, i = 1, foreign = foreign or nil }
          WEAP.queue[#WEAP.queue + 1] = goid
          if not foreign and BR.active then BR.object(now, s, goid) end
        elseif not foreign and prev.foreign then
          prev.foreign = nil
        end
      end
      return added
    end
    local own_ids = chef.call('GameSession.objects_owned_by', s, me)
    if type(own_ids) == 'table' then
      collect(own_ids, false)
      -- Also include teammate-owned weapon objects so picked-up ally support weapons get trajectories & blast rings.
      local me_txt = peer_text(me)
      if allies then
        local peers, seen_p = {}, {}
        if me_txt then seen_p[me_txt] = true end
        local function add_peer(p)
          if p == nil then return end
          local pt = peer_text(p)
          if not pt or seen_p[pt] then return end
          seen_p[pt] = true
          peers[#peers + 1] = p
        end
        local others = chef.call('GameSession.other_peers', s)
        if type(others) ~= 'table' then others = chef.call('GameSession.peers', s) end
        if type(others) == 'table' then
          for _, p in ipairs(others) do
            if #peers >= 3 then break end
            add_peer(p)
          end
        end
        local total_rem = 1536
        for pi = 1, #peers do
          if total_rem <= 0 then break end
          local p = peers[pi]
          local peers_left = #peers - pi + 1
          local share = math.max(384, math.floor(total_rem / peers_left))
          local pids = chef.call('GameSession.objects_owned_by', s, p)
          total_rem = total_rem - collect(pids, true, math.min(total_rem, share))
        end
      end
      for goid in pairs(WEAP.objs) do if not seen[goid] then WEAP.objs[goid] = nil end end
    end
  end
  -- the new ones sorted, SORT_BUDGET type tests a frame: o.w its weapon, false none of them
  local budget = SORT_BUDGET
  while budget > 0 and #WEAP.queue > 0 do
    local goid = WEAP.queue[#WEAP.queue]
    local o = WEAP.objs[goid]
    if not o or o.w ~= nil then
      WEAP.queue[#WEAP.queue] = nil
    else
      if o.i == 1 then
        budget = budget - 1
        if chef.call('GameSession.game_object_exists', s, goid) ~= true then o.w = false end
      end
      local max_i = o.foreign and #WEAPONS or (#WEAPONS + 2)
      while o.w == nil and o.i <= max_i and budget > 0 do
        budget = budget - 1
        local w = WEAPONS[o.i]
        if w then
          if chef.call_kind('GameSession.game_object_is_type', w.id, s, goid, w.sn) == true then
            o.w = w
            log('[%.1f] weapon: you have the %s (object %s%s)', T(now), w.name, tostring(goid),
              o.foreign and ', ally' or '')
          end
        elseif o.i == #WEAPONS + 1 then
          if chef.call('GameSession.game_object_is_type', s, goid, AV.name) == true then
            -- (your Helldiver, whose field is the crosshair point)
            o.w, WEAP.avatar = false, goid
          end
        elseif chef.call('GameSession.game_object_is_type', s, goid, WEAP.me.sn) == true then
          o.w = false
          if not WEAP.said_you then
            WEAP.said_you = true
            WEAP.you(now, s, goid)
          end
        end
        o.i = o.i + 1
      end
      if o.w == nil and o.i > max_i then o.w = false end
      if o.w ~= nil then WEAP.queue[#WEAP.queue] = nil end
    end
  end
end
-- a mode's flight: the weapon's numbers with the mode's own over them (made once a mode)
local function flight_of(w, md)
  w.flights = w.flights or {}
  local b = w.flights[md]
  if not b then
    b = setmetatable({}, { __index = w })
    for k, v in pairs(md) do if k ~= 'name' and k ~= 'solid' and k ~= 'faint' then b[k] = v end end
    w.flights[md] = b
  end
  return b
end
-- what's shown for a weapon object in your hands: { w, goid, mode name, solid, faint, b (its flight), guided on }; nil
-- for a rifle whose underbarrel isn't the one selected, and for a weapon nothing's drawn for
local function hand_info(s, o)
  local w = o.w
  if w.none then return nil end
  local h = { w = w, goid = o.goid, solid = w.solid, faint = w.faint, b = w }
  if w.underbarrel then
    local fm = tonumber(wfield(s, o.goid, w, WF.fire_mode))
    if not (fm and floor(fm / w.underbarrel.bit) % 2 == 1) then return nil end
  end
  if w.modes then
    local v = tonumber(wfield(s, o.goid, w, WF.options))
    local md = w.modes[floor((v or 0) / 4) % 4]
    if md then h.mode, h.solid, h.faint, h.b = md.name, md.solid or w.solid, md.faint or w.faint, flight_of(w, md) end
  end
  if w.guided then
    local gv = wfield(s, o.goid, w, WF.guide)
    h.guided = gv == nil or gv == true or (type(gv) == 'number' and gv ~= 0)
  end
  return h
end
-- The Epoch's charge: its trigger field read each frame while you aim it; held past charge.from s its circles go from
-- min to full by charge.to s. The game has those two sizes and no others: a shot fires charged at 2.5 s, and the last
-- tenth of a second is only there so the step isn't a jump.
local CH = { from = nil }
local function charge(h, s, now)
  local w, ch = h.w, h.w.charge
  local v = s and h.goid and still(s, h.goid, w) and wfield(s, h.goid, w, WF.held) or nil
  if v == true or (type(v) == 'number' and v ~= 0) then CH.from = CH.from or now else CH.from = nil end
  local f = CH.from and min(1, max(0, (now - CH.from - ch.from) / (ch.to - ch.from))) or 0
  h.solid = ch.min[1] + (ch.full[1] - ch.min[1]) * f
  h.faint = ch.min[2] + (ch.full[2] - ch.min[2]) * f
end
-- your weapons' carry fields and how far their position fields are from your hand, for the log (does either tell the
-- weapon in your hands from the ones on your back?)
local function carry_line(s, hp)
  local parts = {}
  for goid, o in pairs(WEAP.objs) do
    if o.w and still(s, goid, o.w) then
      local at = fields_of(o.w)[WF.pos.id] and pos_of(wfield(s, goid, o.w, WF.pos)) or nil
      parts[#parts + 1] = fmt('%s %s%s', o.w.name, tostring(wfield(s, goid, o.w, WF.carry)),
        at and hp and fmt(' (%.1f m from your hand)', dist(at, hp)) or '')
    end
  end
  table.sort(parts)
  return #parts > 0 and table.concat(parts, ', ') or 'none'
end
-- is this weapon object carried, not in a pod or on the ground? (yes when its type has no such field)
local function carried(s, o)
  local v = wfield(s, o.goid, o.w, WF.carry)
  return type(v) ~= 'number' or v % 4 == 0
end
-- The weapon your trigger told, read anew (its ammo mode changes with no change of pose), while it's still in your
-- hands and the pose hasn't moved: nil once it isn't, or once the hand rule reads it off yours (a swap on a shared pose
-- moves no pose: WEAP.held). Shots 37-39 were Cluster under a FLAK frozen since a shot 60 s before.
function WEAP.told(s, h, hp, c, now)
  local o = h and h.goid and WEAP.objs[h.goid]
  if not (s and o and o.w == h.w and still(s, h.goid, h.w) and carried(s, o)) then return nil end
  if WEAP.held(h.w, hp, c, now) == false then return nil end
  return hand_info(s, o)
end
-- The Solo Silo's targeting remote and the like: held in a pose of one of your weapons, on another key, and not a
-- weapon this probe knows, so the Breacher's arc would be drawn on it (NarrowHUD's way, narrowhud.lua 2094). A number
-- key's own swap (the first pose change after it, WEAP.swap_in s at most, from a real pose) brought up a pose of a
-- weapon on another key: nothing shows, until the pose changes, a key or the wheel, or a trigger reads held. A key that
-- doesn't change the pose never masks. Not a support weapon's pose (it comes from a pod with no key), nor from pose 0
-- (a dive, a reload's end), nor where that weapon's own key was pressed a moment ago (keys pressed together). 0.5.4's
-- rule was any pose within 3 s of any key: 8 false masks in two missions and no remote in either: the user's "picking
-- up any weapon shows nothing".
function WEAP.masked(now, pz, from)
  if WEAP.mask and pz ~= WEAP.mask.pose then WEAP.mask = nil end
  local sw, k = WEAP.swap, WEAP.key
  if not (sw and not sw.wheel and not sw.seen and k) then return end
  sw.seen = true
  if now - sw.at > WEAP.swap_in or not from or from == 0 then return end
  local learned, named = LEARN.poses[pz] or {}, nil
  for _, o in pairs(WEAP.objs) do
    if o.w and (has(o.w.poses, pz) or has(learned, o.w.id)) then
      local at = WEAP.keys[o.w.slot]
      if o.w.slot == k or o.w.slot == 3 or (at and now - at <= WEAP.keys_in) then return end
      named = named or o.w
    end
  end
  if named then
    WEAP.mask = { pose = pz, key = k }
    LOGC.note('[%.1f] in your hands: something this probe doesn\'t know (key %d brought up hand pose %s, '
      .. 'the %s\'s on key %s)',
      T(now), k, tostring(pz), named.name, tostring(named.slot))
  end
end
-- the weapon in your hands, or nil; and the pose and how it was told. c: the camera. The hand rule (WEAP.held, by
-- WEAP.sift) has the first word: a weapon it reads on your hand is the one, a weapon it reads off isn't; only what it
-- can't tell goes on to the tie-break
local function in_hand(now, s, me, c, seat_only)
  local pose = hand_pose(now)
  WEAP.reads = nil
  if not pose or pose == 0 or not s then return nil, pose, 'no pose' end
  local masked = WEAP.mask and WEAP.mask.pose == pose
  local learned = LEARN.poses[pose] or {}
  local found = {}
  for goid, o in pairs(WEAP.objs) do
    if o.w and (not seat_only or o.w.seat) and (has(o.w.poses, pose) or has(learned, o.w.id))
       and still(s, goid, o.w) and carried(s, o) then
      local own = wfield(s, goid, o.w, WF.owner)
      local own_ok = (own == nil and (not o.foreign or o.w.seat))
                  or (own ~= nil and (me == nil or peer_text(own) == peer_text(me)))
      if own_ok then found[#found + 1] = o end
    end
  end
  if #found == 0 then
    if masked then return nil, pose, 'masked' end
    if not WEAP.said_pose[pose] then
      WEAP.said_pose[pose] = true
      debug('[%.1f] hand pose %d: none of your weapons in this probe has it', T(now), pose)
    end
    return nil, pose, 'none'
  end
  table.sort(found, function(a, b) return a.goid > b.goid end)        -- (the newest first)
  local sure
  found, sure = WEAP.sift(found, c, now)
  -- (1.2.4: the mask holds only where the hand rule reads no weapon of yours on your hand. A player who moved the 1, 2
  -- and 3 keys brings a weapon up on a key this probe takes for another's, and till 1.2.3 its arc was masked till it
  -- fired (the 1.2.3 audit). That weapon reads on your hand all the same. The Solo Silo's remote leaves the Breacher
  -- holstered, read off your hand; where nothing can be told, the mask. It isn't lifted by a reading on: one wrong
  -- reading of the holstered Breacher mustn't give the remote its arc from then on (the review's), so each look asks)
  if masked then
    if not sure then return nil, pose, 'masked' end
    if not WEAP.mask.said then
      WEAP.mask.said = true
      LOGC.note('[%.1f] in your hands: the %s, read on your hand, though key %s brought up its pose: drawn while it '
        .. 'reads so', T(now), found[1].w.name, tostring(WEAP.mask.key))
    end
  end
  if #found == 0 then return nil, pose, 'not in hand' end
  local pick, how = found[1], sure and 'hand' or 'pose'
  local kinds = {}
  for _, o in ipairs(found) do kinds[o.w] = true end
  if next(kinds, next(kinds)) then                                    -- (two kinds of weapon: not just two EATs)
    how = 'newest'
    for _, id in ipairs(learned) do
      local hit
      for _, o in ipairs(found) do if o.w.id == id then hit = o break end end
      if hit then pick, how = hit, 'last fired' break end
    end
    if WEAP.key then
      for _, o in ipairs(found) do if o.w.slot == WEAP.key then pick, how = o, 'key' break end end
    end
    -- (a turn of the wheel with the pose as it was: not the weapon you had)
    local sw = WEAP.swap
    if how ~= 'key' and sw and sw.wheel and sw.from and pose == sw.pose and pick.w == sw.from then
      for _, o in ipairs(found) do if o.w ~= sw.from then pick, how = o, 'swapped' break end end
    end
    local names = {}
    for w in pairs(kinds) do names[#names + 1] = w.name end
    table.sort(names)
    if cfg.debug then
      once('amb' .. pose .. table.concat(names), '[%.1f] hand pose %d fits %s: the key you press (1, 2, 3) or the last '
        .. 'one fired tells them apart', T(now), pose, table.concat(names, ' and '))
    end
  end
  return hand_info(s, pick), pose, how
end
-- a learned pose: kept first for its weapon, saved
local function learn(now, pose, w)
  local l = LEARN.poses[pose] or {}
  if l[1] == w.id then return end
  local new = { w.id }
  for _, id in ipairs(l) do if id ~= w.id then new[#new + 1] = id end end
  LEARN.poses[pose] = new
  local out = {}
  for p, list in pairs(LEARN.poses) do out[tostring(p)] = table.concat(list, ' ') end
  if chef.save_table then chef.save_table('poses', out) end
  LOGC.note('[%.1f] learned: hand pose %d is the %s%s', T(now), pose, w.name,
    has(w.poses, pose) and '' or ' (a pose this probe didn\'t know for it)')
end
-- (from, exact: where this frame's arc starts and is it the muzzle; first: first person)
local AIM = { h = nil, pose = nil, how = nil, from = nil, exact = false, first = false }
-- after a click: the weapon whose trigger field reads held is the one in your hands (its slot becomes the last key).
-- One the hand rule reads off, its trigger held all the same, may be the rule wrong, or nothing: a trigger reads held
-- on a click that fires nothing too (the Evictor's 20 of 89, the Crossbow's 9 of 31, the Breacher's 8 of 14). So
-- w.no_hand isn't a switch: till the rule next reads it on your hand, or the mission ends, its "off" isn't believed
-- (WEAP.held). A weapon wrongly hidden is back from its first shot, and one click in a bad moment can't bring the
-- Stoker's arc back for good. The Battlement's gate is no such guess: it stays.
local function watch_held(now, s, c)
  local wch = LEARN.watch
  if not wch then return end
  if now > wch.till then
    debug('[%.1f] shot %d: no weapon of yours read its trigger held', T(now), wch.n)
    LEARN.watch = nil
    return
  end
  if not s then return end
  for goid, o in pairs(WEAP.objs) do
    if o.w and fields_of(o.w)[WF.held.id] and still(s, goid, o.w) then
      local v = wfield(s, goid, o.w, WF.held)
      if v == true or (type(v) == 'number' and v ~= 0) then
        LEARN.watch, WEAP.swap, WEAP.mask = nil, nil, nil
        local was = AIM.h and AIM.h.w or nil
        LOGC.note('[%.1f] shot %d: the trigger read held on the %s%s', T(now), wch.n, o.w.name,
          was and was ~= o.w and (' (the probe had the ' .. was.name .. ')') or '')
        if wch.pose and wch.pose ~= 0 then learn(now, wch.pose, o.w) end
        if o.w.slot then WEAP.key = o.w.slot end
        if not o.w.seat and WEAP.held(o.w, hand(), c, now) == false then
          o.w.no_hand = true
          log('[%.1f] shot %d: the %s trigger read held with the hand rule reading it off (%.2f m from your hand): '
            .. 'that "off" isn\'t believed till it reads on', T(now), wch.n, o.w.name, WEAP.d or -1)
        end
        -- (this object: two of a kind can be yours. Nothing's drawn for a none row: not the last weapon's arc either)
        if o.w.none then AIM.h = nil else AIM.h = hand_info(s, o) or AIM.h end
        AIM.how = 'trigger'
        return
      end
    end
  end
end

------------------------------------------------------------------------------------------------ the arc
-- The shot's path from h toward aim (the crosshair point) or, without one, the point CONVERGE_SKY m along the camera's
-- line: h the muzzle itself where it's known (exact), else your hand, and then from a little on from it, raised
-- ME.arc_up; without either, from the camera along its line. Your
-- own velocity is added for a weapon that inherits it (vel). Points { x, y, z, t (s of flight), s (m of path) } every
-- POINT_EVERY m, POINT_FAR m past FAR_AT, until len m of path ('length'), the round's life ('life'), or DEEPEST m under
-- your feet or the crosshair point, the lower ('deep': 0.4 stopped 30 m under your feet, short of a valley seen from a
-- cliff). The flight is stepped by its midpoint (gravity times the round's factor, drag a = k v^2, and b.damp's a =
-- damp v for the stratagem ball), 1/60 s apart for the first NEAR_T s, then 1/20 s; MAX_STEPS at most. (CONVERGE_SKY:
-- HUDdle by rosensterner aims its arc there.)
local CONVERGE_SKY, NEAR_T, STEP_NEAR, STEP_FAR, MAX_STEPS = 300, 2, 1 / 60, 1 / 20, 800
local POINT_FAR, FAR_AT, NO_LIFE = 6, 150, 30
local function arc(c, h, b, aim, len, vel, exact)
  local fx, fy, fz = view(c)
  local tx, ty, tz
  if aim then tx, ty, tz = aim[1], aim[2], aim[3]
  else tx, ty, tz = c.x + fx * CONVERGE_SKY, c.y + fy * CONVERGE_SKY, c.z + fz * CONVERGE_SKY end
  local x0, y0, z0 = c.x, c.y, c.z
  local dx, dy, dz = fx, fy, fz
  if h then
    local hz, on = h[3] + (exact and 0 or ME.arc_up), exact and 0 or MUZZLE
    local ex, ey, ez = tx - h[1], ty - h[2], tz - hz
    local l = sqrt(ex * ex + ey * ey + ez * ez)
    if l > 1 then
      dx, dy, dz = ex / l, ey / l, ez / l
      x0, y0, z0 = h[1] + dx * on, h[2] + dy * on, hz + dz * on
    end
  end
  local kk = b.k                                                      -- (the drag as a = kk v^2)
  if not kk then
    local r = b.d * 0.0005
    kk = pi / 2 * r * r * 1.2 * b.drag / (b.m * 0.001)
  end
  local cd = b.damp or 0  -- (linear damping, a = cd v: the stratagem ball's)
  local g = G * b.g
  local vx, vy, vz = dx * b.v, dy * b.v, dz * b.v
  if b.inherit and vel then vx, vy, vz = vx + vel[1], vy + vel[2], vz + vel[3] end
  local x, y, z, t, s = x0, y0, z0, 0, 0
  if not ME._arc_pool then ME._arc_pool, ME._arc_nodes, ME._arc_idx = { {}, {} }, { {}, {} }, 0 end
  ME._arc_idx = (ME._arc_idx % 2) + 1
  local pts = ME._arc_pool[ME._arc_idx]
  local nodes = ME._arc_nodes[ME._arc_idx]
  local old_n = #pts
  local n = 1
  local p1 = nodes[1]
  if p1 then p1[1], p1[2], p1[3], p1[4], p1[5] = x, y, z, 0, 0
  else p1 = { x, y, z, 0, 0 }; nodes[1] = p1 end
  pts[1] = p1
  local next_pt = POINT_EVERY
  local life = b.life or NO_LIFE
  local bottom = min(ME.z or c.z - 1.7, aim and aim[3] or math.huge) - DEEPEST
  local ends, steps = 'length', 0
  while true do
    if s >= len or steps >= MAX_STEPS then ends = 'length' break end
    if t >= life - 1e-9 then ends = 'life' break end
    if z <= bottom then ends = 'deep' break end
    steps = steps + 1
    local dt = min(t < NEAR_T and STEP_NEAR or STEP_FAR, life - t)
    local sp = sqrt(vx * vx + vy * vy + vz * vz)
    local dr = kk * sp + cd
    local mx, my, mz = vx - dr * vx * dt / 2, vy - dr * vy * dt / 2, vz - (dr * vz + g) * dt / 2
    local ms = sqrt(mx * mx + my * my + mz * mz)
    local nx, ny, nz = x + mx * dt, y + my * dt, z + mz * dt
    dr = kk * ms + cd
    vx, vy, vz = vx - dr * mx * dt, vy - dr * my * dt, vz - (dr * mz + g) * dt
    s = s + sqrt((nx - x) ^ 2 + (ny - y) ^ 2 + (nz - z) ^ 2)
    x, y, z, t = nx, ny, nz, t + dt
    if s >= next_pt then
      n = n + 1
      local pn = nodes[n]
      if pn then pn[1], pn[2], pn[3], pn[4], pn[5] = x, y, z, t, s
      else pn = { x, y, z, t, s }; nodes[n] = pn end
      pts[n] = pn
      next_pt = s + (s < FAR_AT and POINT_EVERY or POINT_FAR)
    end
  end
  if pts[n][4] < t then
    n = n + 1
    local pn = nodes[n]
    if pn then pn[1], pn[2], pn[3], pn[4], pn[5] = x, y, z, t, s
    else pn = { x, y, z, t, s }; nodes[n] = pn end
    pts[n] = pn
  end
  for i = n + 1, old_n do pts[i] = nil end
  return pts, ends
end
-- your velocity, from where your Helldiver was over the last 0.25 s (nil until known)
local VEL = { hist = {}, long = {} }
local function vel_note(now)
  if not ME.x then VEL.hist, VEL.long = {}, {} return end
  local hst, lg = VEL.hist, VEL.long
  hst[#hst + 1] = { now, ME.x, ME.y, ME.z }
  while #hst > 2 and now - hst[2][1] >= 0.25 do table.remove(hst, 1) end
  lg[#lg + 1] = { now, ME.x, ME.y }
  while #lg > 2 and now - lg[2][1] >= 0.75 do table.remove(lg, 1) end
end
-- your speed over the land over the 0.1 s up to t, or nil (a throw's step, its log line)
function VEL.speed_at(t)
  local lg, a, b = VEL.long, nil, nil
  for i = #lg, 1, -1 do
    local q = lg[i]
    if not b and q[1] <= t then b = q end
    if b and q[1] <= b[1] - 0.1 then a = q break end
  end
  if not a then return nil end
  return sqrt((b[2] - a[2]) ^ 2 + (b[3] - a[3]) ^ 2) / (b[1] - a[1])
end
local function my_velocity()
  local hst = VEL.hist
  local a, b = hst[1], hst[#hst]
  if not a or b[1] - a[1] < 0.1 then return nil end
  local dt = b[1] - a[1]
  return { (b[2] - a[2]) / dt, (b[3] - a[3]) / dt, (b[4] - a[4]) / dt }
end
-- a point f of the way from a to b, its flight time and path too
local function between(a, b, f)
  return { a[1] + (b[1] - a[1]) * f, a[2] + (b[2] - a[2]) * f, a[3] + (b[3] - a[3]) * f, a[4] + (b[4] - a[4]) * f,
           a[5] + (b[5] - a[5]) * f }
end
-- the arc's point at s m of path, clamped to its ends
local function point_at(pts, s)
  if s <= pts[1][5] then return pts[1] end
  for i = 2, #pts do
    local a, b = pts[i - 1], pts[i]
    if b[5] >= s then return between(a, b, b[5] > a[5] and (s - a[5]) / (b[5] - a[5]) or 0) end
  end
  return pts[#pts]
end
-- how far the arc passes from p: the nearest point of its polyline (up to `upto` m of path), that point's flight time
-- and path
local function miss(pts, p, upto)
  local best, bq
  for i = 2, #pts do
    local a, b = pts[i - 1], pts[i]
    if upto and a[5] > upto then break end
    local ex, ey, ez = b[1] - a[1], b[2] - a[2], b[3] - a[3]
    local l2 = ex * ex + ey * ey + ez * ez
    local f = 0
    if l2 > 1e-9 then f = max(0, min(1, ((p[1] - a[1]) * ex + (p[2] - a[2]) * ey + (p[3] - a[3]) * ez) / l2)) end
    local q = between(a, b, f)
    local d = dist(q, p)
    if not best or d < best then best, bq = d, q end
  end
  if not best then return nil end
  return best, bq[4], bq[5]
end

------------------------------------------------------------------------------------------------ the crosshair point
-- your Helldiver's network object (found by the weapons' sorting: WEAP.avatar) and its crosshair-point field, read only
-- when the type declares it (asked once). The game's raycast reads about 998 m along the view when it hits nothing (and
-- 0.4's log had one at about 960 m): SKY m or more is the sky. The point lags while you turn, so what's used is its
-- distance on the camera's line as it is now (aim_point), and only while it lies within AIM_CONE degrees of that line;
-- past it or on the sky, that line at the last trusted distance a moment longer (XH.aim, with the circle's smoothing).
-- XH: last, the last surface point; good the last trusted distance { d, at }; kept 'sky' or 'lag' while the aim point
-- is a kept one; unsaid the keeps not logged yet (kd, kwhy: the latest one's distance and why), and said when the next
-- kept line may be written.
local SKY, AIM_CONE = 900, 8
local COS_CONE = math.cos(math.rad(AIM_CONE))
local D = { ok = nil }
local XH = { last = nil, good = nil, kept = nil, unsaid = 0, kd = 0, kwhy = nil, said = 0, idle_at = 0 }
-- the game's point read each frame: how many frames, in how many it had changed (the cost line: does it update every
-- frame?), its distance from the camera now (the jump lines), how many frames in a row it's read the sky, this one the
-- last (0: not the sky now; the shot line), and in how many frames you aimed with it over the cone (the cost line);
-- raw: the crosshair field this frame (the aim line). What's read is XC.pick's.
local XC = { frames = 0, changed = 0, last = nil, d = nil, sky = 0, lag = 0, raw = nil }
local function crosshair(now, s, c)
  local goid, on_sky = WEAP.avatar, XC.sky
  XC.d, XC.sky, XC.raw, ME.net = nil, 0, nil, nil
  AIMF.ads, AIMF.wheel, AIMF.throw, AIMF.release, AIMF.raw, AIMF.seat = nil, nil, nil, nil, nil, nil
  if not (goid and s) then return nil end
  if D.ok == nil then
    D.ok = false
    local info = chef.call('Network.object_info', AV.name)
    if type(info) == 'table' and type(info.fields) == 'table' then
      for _, f in ipairs(info.fields) do
        if type(f) == 'table' and norm_id(f.id) == AV.aim_id then D.ok = true end
        if type(f) == 'table' and norm_id(f.id) == AV.twin_id then D.twin = true end
        if type(f) == 'table' and norm_id(f.id) == AV.pos_id then D.pos = true end
        if type(f) == 'table' and norm_id(f.id) == AIMF.id then D.flags = true end
      end
    end
    log('[%.1f] crosshair point: your Helldiver\'s type %s it; its aim flag: %s', T(now),
      D.ok and 'declares' or 'does NOT declare',
      D.ok and D.flags and 'declared' or 'NOT declared (weapon arcs go by right mouse alone)')
  end
  if not D.ok then return nil end
  if not (chef.call('GameSession.game_object_exists', s, goid) == true
          and chef.call('GameSession.game_object_is_type', s, goid, AV.name) == true) then
    -- (gone or another type now: forgotten, so the next listing sorts that object again)
    WEAP.avatar, WEAP.objs[goid] = nil, nil
    return nil
  end
  -- (neither aim bit read with F9's "Controller and toggle aim" off, nor once AIMF.check has dropped them: right mouse
  -- alone, as till 1.2.2, the wheel by R as ever. The throw bits are read either way: TH.cook_of)
  if D.flags then AIMF.read(s, goid, cfg.aim_flag ~= false and not AIMF.off) end
  if D.pos then ME.net = pos_of(chef.call('GameSession.game_object_field', s, goid, AV.pos)) end
  if ME.net and abs(ME.net[1]) + abs(ME.net[2]) + abs(ME.net[3]) < 0.01 then ME.net = nil end
  local p = pos_of(chef.call('GameSession.game_object_field', s, goid, AV.aim))
  if p and abs(p[1]) + abs(p[2]) + abs(p[3]) < 0.01 then return nil end
  XC.raw = p
  p = XC.pick(s, goid, c, p)
  local sky = p and c and (p[1] - c.x) ^ 2 + (p[2] - c.y) ^ 2 + (p[3] - c.z) ^ 2 >= SKY * SKY or false
  XC.frames = XC.frames + 1
  if p and (not XC.last or dist(p, XC.last) > 0.01) then XC.changed = XC.changed + 1 end
  XC.last = p
  if sky then XC.sky = on_sky + 1 end
  if p and c and not sky then XC.d = sqrt((p[1] - c.x) ^ 2 + (p[2] - c.y) ^ 2 + (p[3] - c.z) ^ 2) end
  return p, sky
end
-- the crosshair point on the camera's line now, at the distance the game reported, or nil (the sky, none, or too far
-- off the line to trust)
local function aim_point(c, raw, sky)
  if not raw or sky then return nil end
  local ex, ey, ez = raw[1] - c.x, raw[2] - c.y, raw[3] - c.z
  local d = sqrt(ex * ex + ey * ey + ez * ez)
  if d < 0.5 then return nil end
  local fx, fy, fz = view(c)
  if (ex * fx + ey * fy + ez * fz) / d < COS_CONE then return nil end
  return { c.x + fx * d, c.y + fy * d, c.z + fz * d }
end
-- The crosshair field is smoothed: on launchers about 0.25 s behind the view, off the surface while it catches up
-- (0.6-1 m over three missions) and out past the cone at about 32 deg/s, where the distance is held and let go: the
-- commonest big jump of the circle, 28 of the worst 103. look_at_position, its twin, stays on the view: 15 of 15 logged
-- moments of turning, 0.37 deg off to the field's 2.17, at rest 0.17 m from it; on the sky it reads the same 998 m, on
-- the view. So it's the point read, where it's on the view (AIM_CONE). 0.6 read it only while you aimed, as it had
-- never been logged out of aim; 2,013 lines since say it stays on the surface there too (median 0.00 m from the field,
-- 90 % within 0.57 m), so grenades, held with no right mouse, get it too. Not proved in first person or as a client,
-- where it may do something else, and then this is the field as before. Rounds still fly to the field's point: it's the
-- view that leads.
function XC.pick(s, goid, c, p)
  if not (D.twin and c) then return p end
  local q = pos_of(chef.call('GameSession.game_object_field', s, goid, AV.twin))
  if not q or abs(q[1]) + abs(q[2]) + abs(q[3]) < 0.01 then return p end
  return aim_point(c, q, false) and q or p
end

------------------------------------------------------------------------------------------------ the ground memory
-- Cells of CELL m keyed by their x and y; each keeps the lowest point of the ground seen in it (lo, and when). A
-- crosshair point counts as ground unless it stands more than BUMP m over the ground remembered in the cells round it
-- (a bug's back, a rock's top: not kept at all); your feet count as ground while you aren't jumping or falling (STEADY
-- m/s up or down at most). GM.round: the cells within GM.reach of a new sample, each with how far a height may stand
-- over that sample there (BUMP, plus GM.rise a metre): what stands further over ground just seen wasn't ground, and
-- goes (0.5.3 kept a reading 4.5 m up for 2 minutes, only lowered by a sample in its own cell: the user's terrainbug,
-- the ring in the air 13 m short of the shots), and a new reading that far over ground known isn't kept, your feet
-- apart.
local BUMP, STEADY = 1.2, 1.5
local GM = { cells = {}, n = 0, samples = 0, sweep_at = 0, last = nil, feet = nil, feet_t = nil, reach = 3, rise = 0.5,
             round = {} }
for dx = -GM.reach, GM.reach do
  for dy = -GM.reach, GM.reach do
    if dx ~= 0 or dy ~= 0 then GM.round[#GM.round + 1] = { dx, dy, BUMP + GM.rise * sqrt(dx * dx + dy * dy) * CELL } end
  end
end
local function cell_key(ix, iy) return (ix + 32768) * 65536 + (iy + 32768) end
-- the lowest ground remembered in the 8 cells round a cell, or nil
local function ground_round(ix, iy, now)
  local low
  for dx = -1, 1 do
    for dy = -1, 1 do
      if dx ~= 0 or dy ~= 0 then
        local c = GM.cells[cell_key(ix + dx, iy + dy)]
        if c and c.lo and now - c.lo_t <= KEEP and (not low or c.lo < low) then low = c.lo end
      end
    end
  end
  return low
end
local function gm_add(x, y, z, now, feet)
  local ix, iy = floor(x / CELL), floor(y / CELL)
  local k = cell_key(ix, iy)
  local c = GM.cells[k]
  local ground = true
  for i = 1, #GM.round do
    local r = GM.round[i]
    local o = GM.cells[cell_key(ix + r[1], iy + r[2])]
    if o and o.lo and now - o.lo_t <= KEEP then
      if o.lo > z + r[3] then o.lo = nil
      elseif not feet and z > o.lo + r[3] then ground = false end
    end
  end
  if not feet then
    local low = ground_round(ix, iy, now)
    if low and z > low + BUMP then ground = false end
  end
  if not c then
    GM.n = GM.n + 1
    c = { t = now }
    GM.cells[k] = c
  end
  c.t = now
  if ground and (not c.lo or z <= c.lo or now - c.lo_t > KEEP) then c.lo, c.lo_t = z, now end
  GM.samples = GM.samples + 1
end
local function gm_sample(now, point)
  if point and (not GM.last or dist(point, GM.last) > 0.05) then
    gm_add(point[1], point[2], point[3], now, false)
    GM.last = point
  end
  if ME.x then
    local f = { ME.x, ME.y, ME.z }
    local steady = GM.feet and GM.feet_t and now > GM.feet_t
                   and abs(f[3] - GM.feet[3]) / (now - GM.feet_t) <= STEADY
    if not GM.feet or flat(f, GM.feet) > 0.3 or abs(f[3] - GM.feet[3]) > 0.3 then
      if steady then gm_add(f[1], f[2], f[3], now, true) end
      GM.feet, GM.feet_t = f, now
    end
  end
  if now >= GM.sweep_at then
    GM.sweep_at = now + SWEEP_EVERY
    for k, c in pairs(GM.cells) do
      if now - c.t > KEEP then GM.cells[k] = nil GM.n = GM.n - 1 end
    end
  end
end
-- the ground's height at x, y: the cells round it (3x3, else 5x5; tight: the 3x3 only) weighed by closeness; and how
-- far the nearest is
local function gm_height(x, y, now, tight)
  local ix, iy = floor(x / CELL), floor(y / CELL)
  for ring = 1, tight and 1 or 2 do
    local sw, sh, near = 0, 0, nil
    for dx = -ring, ring do
      for dy = -ring, ring do
        local c = GM.cells[cell_key(ix + dx, iy + dy)]
        local h = c and c.lo and now - c.lo_t <= KEEP and c.lo or nil
        if h then
          local cx, cy = (ix + dx + 0.5) * CELL, (iy + dy + 0.5) * CELL
          local d2 = (cx - x) ^ 2 + (cy - y) ^ 2
          local w = 1 / (d2 + 0.25)
          sw, sh = sw + w, sh + w * h
          if not near or d2 < near then near = d2 end
        end
      end
    end
    if sw > 0 then return sh / sw, sqrt(near) end
  end
  return nil
end
-- The arc's first crossing with the remembered ground: the point, and 'crossed' (the ground known on both sides) or
-- 'entered' (it came down out of ground not looked at). It's searched from opts.from_s m of path on (half the crosshair
-- point's, for an arc that comes near that point: what lies well short of what you're aiming at isn't where it lands,
-- 0.5.2's shots 29 and 30 were 15-17 m off that way). A crossing that would be used ('crossed') is refused where
-- 0.5.1's false memory was, and the search goes on once the arc is back over the ground: within MEMG.near m flat of you
-- (opts.near_xy: its circles stuck by your feet, shots 58-93 m off), still rising before opts.floor_s m of path (half
-- the crosshair point's: a rising arc grazing a crest by centimetres), or with no cell of its own 3x3 ever seen (a
-- height blended from cells 2 away). Also why the first one was refused, and its length of path.
local MEMG = { near = 12, floor = 0.5 }
local function land_memory(pts, now, opts)
  local o = opts or {}
  local prev, prev_known, under, why, why_s
  local from = max(0.5, o.from_s or 0)
  for i = 1, #pts do
    local p = pts[i]
    if p[5] >= from then
      local h = gm_height(p[1], p[2], now)
      if not (h and p[3] <= h) then
        under = false
      elseif not under then
        if not prev then return { p[1], p[2], h, p[4], p[5] }, 'entered', why, why_s end
        local a, b = prev, p
        for _ = 1, 8 do
          local mid = between(a, b, 0.5)
          local hm = gm_height(mid[1], mid[2], now)
          if hm and mid[3] <= hm then b = mid else a = mid end
        end
        local q = { b[1], b[2], gm_height(b[1], b[2], now) or b[3], b[4], b[5] }
        if not prev_known then return q, 'entered', why, why_s end
        local no
        if o.near_xy and flat(q, o.near_xy) < MEMG.near then no = 'near you'
        elseif o.floor_s and q[5] < o.floor_s and p[3] > prev[3] then no = 'rising before half the crosshair'
        elseif not gm_height(q[1], q[2], now, true) then no = 'blended cells only' end
        if not no then return q, 'crossed', why, why_s end
        if not why then why, why_s = no, q[5] end
        under = true
      end
      prev, prev_known = p, h ~= nil
    end
  end
  return nil, nil, why, why_s
end
-- What an aim line says of a memory landing p on the arc pts, for the next analysis (0.5.1's false ones were rising
-- grazes of 0.1-0.3 m on old cells, smooth-visual finding 2): the arc rising or falling there, how far under the
-- remembered height it is at its first point past p (what the search saw there), and how old the nearest cell is, of
-- the 5x5 gm_height reads. Twice a second at most, so the arc and the cells are walked again rather than land_memory
-- made to keep any of this each frame.
function MEMG.note(pts, p, now)
  local a, b = pts[1], pts[#pts]
  for i = 2, #pts do
    if pts[i][5] >= p[5] then a, b = pts[i - 1], pts[i] break end
  end
  local ix, iy = floor(p[1] / CELL), floor(p[2] / CELL)
  local near, age
  for dx = -2, 2 do
    for dy = -2, 2 do
      local c = GM.cells[cell_key(ix + dx, iy + dy)]
      if c and c.lo and now - c.lo_t <= KEEP then
        local d2 = ((ix + dx + 0.5) * CELL - p[1]) ^ 2 + ((iy + dy + 0.5) * CELL - p[2]) ^ 2
        if not near or d2 < near then near, age = d2, now - c.lo_t end
      end
    end
  end
  return fmt('; %s %.2f m under, cell %.1f s', b[3] > a[3] and 'rising' or 'falling',
    (gm_height(b[1], b[2], now) or b[3]) - b[3], age or -1)
end

------------------------------------------------------------------------------------------------ the ground map
-- The memory knows only ground your crosshair or feet touched, so every mission starts blind: over half the aim of the
-- user's first 3 minutes had no ground to go on. But everything in a level stands on the ground, and where each unit
-- stands can be read from the first seconds. Tried on two missions, with no list of what's what and nothing learned, a
-- median of every unit's root (MAP.near: within 15 m; MAP.far, 25 m, where that's under MAP.least units; + MAP.lift,
-- the roots sitting that far under the ground): 0.6 m and 0.45 m from where the user stood, over ground the walk found
-- at the mission's first seconds. Rough ground fools it by a couple of metres (the second map's raised spot read 2.5 m
-- low), so it never judges the memory's readings: 0.5.4's first try, a filter of rock tops by it, threw away real
-- ground. It's the last word before a guess, and nothing more.
-- A walk: World.units, MAP.ms of it a frame, as the census has asked those three things of every unit in the field. The
-- map streams in as a mission goes, so it walks again at MAP.times, then each MAP.every s; a new walk's bins take over
-- when it's done. Our own decals sit on the arc, not the ground, so that kind's left out, and so is whatever's parked
-- or far out of the level (MAP.z_max, MAP.xy_max). A cell's height is worked out the first time it's asked for,
-- MAP.per_frame cells a frame at most, the last walk's standing until then; between cell centres it's bilinear, as a
-- crossing on a stepped height would jump metres with a tiny aim. bins: z lists by 5 m cell; units: how many they hold;
-- walks: walks begun; at: when the next one starts; list, i, fill, n: the walk going; cache: heights by cell (false:
-- none); old: the last walk's.
local MAP = { size = 5, near = {}, far = {}, least = 3, lift = 0.5, z_max = 500, xy_max = 1500, ms = 1, per_frame = 24,
              down = math.tan(math.rad(3)), times = { 3, 12, 30, 90, 240 }, every = 300, from = 3, bins = nil,
              units = 0, walks = 0, at = 3, list = nil, i = 0, fill = nil, n = 0, cache = {}, old = {}, spent = 0,
              frame = -1 }
for dx = -5, 5 do
  for dy = -5, 5 do
    local d2 = dx * dx + dy * dy
    if d2 <= 9 then MAP.near[#MAP.near + 1] = { dx, dy } end
    if d2 <= 25 then MAP.far[#MAP.far + 1] = { dx, dy } end
  end
end
-- a new world: nothing of the last one's
function MAP.reset()
  MAP.bins, MAP.units, MAP.walks, MAP.at, MAP.list, MAP.i, MAP.fill, MAP.n = nil, 0, 0, MAP.times[1], nil, 0, nil, 0
  MAP.cache, MAP.old = {}, {}
end
function MAP.walk()
  local list, fill, t0, n, i = MAP.list, MAP.fill, os.clock(), #MAP.list, MAP.i
  while i < n do
    i = i + 1
    local u = list[i]
    if chef.unit_alive(u) then
      local k = chef.unit_kind(u)
      if k and k ~= DECAL.unit then
        local x, y, z = chef.unit_position(u)
        if x and abs(z) < MAP.z_max and abs(x) < MAP.xy_max and abs(y) < MAP.xy_max then
          local key = cell_key(floor(x / MAP.size), floor(y / MAP.size))
          local b = fill[key]
          if b then b[#b + 1] = z else fill[key] = { z } end
          MAP.n = MAP.n + 1
        end
      end
    end
    if i % 16 == 0 and (os.clock() - t0) * 1000 >= MAP.ms then break end
  end
  MAP.i = i
  if i >= n then
    MAP.bins, MAP.old, MAP.cache, MAP.units, MAP.list, MAP.fill = fill, MAP.cache, {}, MAP.n, nil, nil
    LOGC.note('[%.1f] map: walk %d: %d units of %d', T(chef.time()), MAP.walks, MAP.n, n)
  end
end
-- each frame in a mission
function MAP.step(now)
  if not cfg.map then return end
  if MAP.list then MAP.walk() return end
  if T(now) >= MAP.at then
    MAP.walks = MAP.walks + 1
    MAP.at = MAP.times[MAP.walks + 1] or T(now) + MAP.every
    local w = chef.world()
    local list = w and chef.call('World.units', w) or nil
    if type(list) == 'table' then MAP.list, MAP.i, MAP.fill, MAP.n = list, 0, {}, 0 end
  end
end
function MAP.gather(ring, ix, iy, out)
  for i = 1, #ring do
    local b = MAP.bins[cell_key(ix + ring[i][1], iy + ring[i][2])]
    if b then
      for j = 1, #b do out[#out + 1] = b[j] end
    end
  end
end
-- the height at a cell's centre, or nil
function MAP.cell(ix, iy)
  local k = cell_key(ix, iy)
  local v = MAP.cache[k]
  if v ~= nil then return v or nil end
  if not MAP.bins then return nil end
  if MAP.frame ~= S.frame then MAP.frame, MAP.spent = S.frame, 0 end
  if MAP.spent >= MAP.per_frame then return MAP.old[k] or nil end
  MAP.spent = MAP.spent + 1
  local zs = {}
  MAP.gather(MAP.near, ix, iy, zs)
  if #zs < MAP.least then
    zs = {}
    MAP.gather(MAP.far, ix, iy, zs)
  end
  local n = #zs
  v = false
  if n >= MAP.least then
    table.sort(zs)
    local mid = floor(n / 2)
    v = (n % 2 == 1 and zs[mid + 1] or (zs[mid] + zs[mid + 1]) / 2) + MAP.lift
  end
  MAP.cache[k] = v
  return v or nil
end
-- the ground's height at x, y by the map, or nil
function MAP.height(x, y)
  if not MAP.bins then return nil end
  local fx, fy = x / MAP.size - 0.5, y / MAP.size - 0.5
  local ix, iy = floor(fx), floor(fy)
  local tx, ty = fx - ix, fy - iy
  local a, b, c, d = MAP.cell(ix, iy), MAP.cell(ix + 1, iy), MAP.cell(ix, iy + 1), MAP.cell(ix + 1, iy + 1)
  if a and b and c and d then
    return a * (1 - tx) * (1 - ty) + b * tx * (1 - ty) + c * (1 - tx) * ty + d * tx * ty
  end
  local sum, n = 0, 0
  if a then sum, n = sum + a, n + 1 end
  if b then sum, n = sum + b, n + 1 end
  if c then sum, n = sum + c, n + 1 end
  if d then sum, n = sum + d, n + 1 end
  return n > 0 and sum / n or nil
end
-- The ground as best known: the memory where it has seen it, else the map.
function MAP.ground(x, y, now)
  return gm_height(x, y, now) or MAP.height(x, y)
end
-- (the same for enemy artillery's landings, in the other half: nil before the map's first walk)
function chef.ground_at(x, y) return MAP.ground(x, y, chef.time()) end
-- Where the arc first comes down through that ground, from above (a crossing the arc never made from above is a hollow
-- you stand in, not a landing), from_s m of path on and MEMG.near m or more from you, and coming down MAP.down (a
-- slope) or steeper, or the search goes on: a height's error is that error / tan(the angle it meets the ground at), so
-- a level arc's 2 m is 20 m of range, and a dune's rise smeared by the median stops it short. On the user's three shots
-- of this, 143 in all, map landings under 8 deg were 10-12 m off where steeper ones were 3, and all 11 of the worst
-- were level or climbing at the spot: the rubber band, 57 m by memory and 44 by map, every half second. Tried on 32 map
-- shots: median 10.3 -> 5.0 m, under 6 m 9 -> 18, the forest's 52 unchanged. A point on the arc, or nil.
function MAP.cross(pts, now, from_s, near_xy)
  local prev, over
  for i = 1, #pts do
    local p = pts[i]
    local h = MAP.ground(p[1], p[2], now)
    if h and p[3] <= h then
      if over and p[5] >= from_s then
        local a, b = prev, p
        for _ = 1, 7 do
          local mid = between(a, b, 0.5)
          local hm = MAP.ground(mid[1], mid[2], now)
          if hm and mid[3] <= hm then b = mid else a = mid end
        end
        if prev[3] - p[3] >= MAP.down * flat(p, prev) and (not near_xy or flat(b, near_xy) >= MEMG.near) then
          return b
        end
      end
      over = false
    else
      over = h ~= nil  -- (ground not known just before it is no crossing)
    end
    prev = p
  end
  return nil
end

------------------------------------------------------------------------------------------------ the edges in the way
-- The camera stands higher than the gun, so it sees over an edge the shot can't clear: the crosshair runs on to ground
-- 30 m off while the round goes into the rock at 15 m (the forest mission's worst misses, 30, 25 and 16 m; a degree of
-- aim at a mound flipped the crosshair 16 <-> 32 m and the circle with it). What's left of the camera's sweep says so:
-- a crosshair point of the last LIP.keep s that the arc passes UNDER (by LIP.over m at most: not a tree's crown),
-- within LIP.side m of its track, LIP.near m or more from the muzzle and inside LIP.far of the way to the crosshair
-- (the ground the shot lands on is under the arc's last stretch by nature). 0.5.2's Blocked took points beside the arc
-- as well, for 6 s: wrong 5 of 7. This one on real shots: 8 of 14 stopped shots caught, wrong on 2 of 36 good ones (one
-- of those already 5 m off), and on the desert log, where Blocked failed, wrong on 0 of 76. A point in use is kept
-- while it's in the way, or a crest you hold your aim over would let go after LIP.keep s, LIP.hold s at most, as what
-- stood there may be gone. list: { x, y, z, last in use, born }. It's a slow list: a sample LIP.every s and LIP.apart m
-- at most. It takes over a landing LIP.short m or more further on: nearer than that it's the same landing. 0.5.4's
-- clips: a sample also has to lie where the view passes OVER it (LIP.over_it): the crosshair brushed a pillar's edge,
-- samples within LIP.side of the arc stopped the circle 19 m out on the user, and rockets flew past to the crosshair
-- (circleissue, 32-37 m off). Tried on the forest's 52 shots with their real cameras: 7 lips, 6 right -> 5, 5 right, no
-- new big miss. And a round that went on past a place clears it (LIP.clear_path) for LIP.clear_s s: a low bump in the
-- swamp held the circle 16 m out while 5 rounds in a row landed 28 m out at the crosshair (beltfed: over the water,
-- rounds fly where the crosshair reads a surface). clear: until when, by 1 m cell.
local LIP = { list = {}, every = 0.05, apart = 0.5, keep = 3, hold = 10, side = 0.75, over = 5, near = 4, far = 0.8,
              at = 0, last = nil, wide = 1.25, max = 120, short = 2, k = 0.8, clear = {}, clear_z = {}, clear_over = 1,
              clear_s = 60, clear_w = 1, clear_end = 2, clear_from = 3 }
-- is a point at x, y, z cleared? Only near or over the lowest a round flew there: one 6 m over a crest says nothing of
-- the crest
function LIP.cleared(x, y, now, z)
  local k = cell_key(floor(x), floor(y))
  local at = LIP.clear[k]
  if at == nil or now >= at then return false end
  return z >= LIP.clear_z[k] - LIP.clear_over
end
-- A round's track, oldest first: every 1 m cell within LIP.clear_w m of it, from clear_from m out to short of where it
-- stopped by clear_end and the band itself (it stopped on something: that's no proof), as the crow flies, for one
-- thrown back off a wall.
function LIP.clear_path(track, now)
  local n = #track
  if n < 2 then return end
  local l = flat(track[1], track[n]) - LIP.clear_end - LIP.clear_w - 1
  local run, w = 0, LIP.clear_w
  for i = 2, n do
    local p, q = track[i - 1], track[i]
    local d = flat(p, q)
    local steps = max(1, math.ceil(d))
    for k = 1, steps do
      local gone = run + d * k / steps
      if gone >= LIP.clear_from and gone <= l then
        local f = k / steps
        local x, y, z = p[1] + (q[1] - p[1]) * f, p[2] + (q[2] - p[2]) * f, p[3] + (q[3] - p[3]) * f
        for dx = -w, w do
          for dy = -w, w do
            local key = cell_key(floor(x) + dx, floor(y) + dy)
            local at, low = LIP.clear[key], LIP.clear_z[key]
            LIP.clear[key], LIP.clear_z[key] = now + LIP.clear_s, (at and now < at and low < z) and low or z
          end
        end
      end
    end
    run = run + d
  end
end
function LIP.note(now, p)
  if not p or now < LIP.at then return end
  if LIP.last and dist(p, LIP.last) < LIP.apart then return end
  LIP.at = now + LIP.every
  LIP.last = { p[1], p[2], p[3], now, now }
  LIP.list[#LIP.list + 1] = LIP.last
  if #LIP.list > LIP.max then table.remove(LIP.list, 1) end
end
-- does the view (c) pass over q, or the arc on q's far side from the view? Beside q the rock stands on q's far side
-- from the view, and an arc on the near side is clear of it; over the view, a crown or an overhang, the view and the
-- arc pass under it
function LIP.over_it(q, on, c)
  local fx, fy, fz = view(c)
  local rl = sqrt(fx * fx + fy * fy)
  if rl < 1e-6 then return true end
  local t = (q[1] - c.x) * fx + (q[2] - c.y) * fy + (q[3] - c.z) * fz
  local vx, vy, vz = q[1] - c.x - fx * t, q[2] - c.y - fy * t, q[3] - c.z - fz * t
  local rx, ry = fy / rl, -fx / rl
  local right = vx * rx + vy * ry
  local up = vx * ry * fz - vy * rx * fz + vz * (rx * fy - ry * fx)
  if up > 0 then return false end
  return up <= -LIP.k * abs(right) or ((on[1] - q[1]) * rx + (on[2] - q[2]) * ry) * right >= 0
end
-- the arc's point at q's place along it, if it passes under q there
function LIP.under(pts, q, r, c)
  local a0 = pts[1]
  for i = 2, #pts do
    local a, b = pts[i - 1], pts[i]
    if flat(b, a0) >= r then
      local ex, ey = b[1] - a[1], b[2] - a[2]
      local l2 = ex * ex + ey * ey
      local f = l2 > 0 and max(0, min(1, ((q[1] - a[1]) * ex + (q[2] - a[2]) * ey) / l2)) or 0
      local on = between(a, b, f)
      local up = q[3] - on[3]
      if up >= 0 and up <= LIP.over and flat(q, on) <= LIP.side and LIP.over_it(q, on, c) then return on end
      return nil
    end
  end
  return nil
end
-- The first place along the arc pts it passes under a point; old points go. x: the crosshair point, or nil; c: the
-- camera.
function LIP.find(pts, x, now, c)
  local list, a, e = LIP.list, pts[1], pts[#pts]
  local ux, uy = e[1] - a[1], e[2] - a[2]
  local l = sqrt(ux * ux + uy * uy)
  if l < 1 then return nil end
  ux, uy = ux / l, uy / l
  local reach = x and LIP.far * flat(x, a) or math.huge
  local best, kept = nil, 0
  for i = 1, #list do
    local q = list[i]
    if now - q[4] <= LIP.keep then
      kept = kept + 1
      list[kept] = q
      local dx, dy = q[1] - a[1], q[2] - a[2]
      local r = sqrt(dx * dx + dy * dy)
      if r >= LIP.near and r <= reach and abs(dx * uy - dy * ux) <= LIP.wide
         and not LIP.cleared(q[1], q[2], now, q[3]) then
        local on = LIP.under(pts, q, r, c)
        if on then
          if not best or on[5] < best[5] then best = on end
          if now - q[5] <= LIP.hold then q[4] = now end
        end
      end
    end
  end
  for i = #list, kept + 1, -1 do list[i] = nil end
  return best
end

------------------------------------------------------------------------------------------------ the landing
-- How far along the arc the shot comes down: one number, p[5] of the landing, so the mark and the circles can't leave
-- the arc. The game can't be asked (HUD+ called its raycast; that went with the EAC update), so it's the best of what's
-- known, the first that applies. Each was tried on the user's real shots (0.5.2's log, 2026-11-01: of 100, circles
-- shown 82 -> 94, within 6 m of the real landing 59 -> 78, over 15 m off 8 -> 8):
-- - 'crosshair': the arc passes within LAND.tight m (or LAND.tight_frac of its distance) of the crosshair point, the
--   surface the game's own raycast found (1.2 m off at the median);
-- - 'memory': the remembered ground, met where it was known on both sides, from LAND.floor of the crosshair's length of
--   path on where the arc comes within LAND.reach of its distance of the point, else anywhere it's on its way down
--   ('entered', met only from under it, was ground far past where the shot came down). 3.5 m; 0.5.2 ranked it
--   under its guessed surfaces, which were 8.9 m off where this was 3.9, and flipping between the two was the 15-20 m
--   jump on a hill;
-- - 'near crosshair': the arc passes within LAND.band of its distance of the crosshair point (a charge sticks to the
--   wall just under the point: 1.2 m). This and 'crosshair' take the arc's nearest point to x, or short of it, by
--   LAND.short_of, where the arc goes under x on its way down;
-- - 'map': where it comes down through the ground as best known (MAP.cross), from LAND.floor of the crosshair's path on
--   where it comes near the point: on real shots 5.0 -> 2.4 m where the slope below was all there was, with a landing
--   where there was none. Steep shots too, where it's at its best: 0.5.3's rule left them to the paint along the arc,
--   and the Ultimatum, always steep, with no landing on 63 % of its aim and no ring (the second map: circles 14 -> 17
--   of 17, under 3 m 9 -> 12);
-- - 'slope', only where the map has nothing there: LAND.guess: where it comes down through a plane through the
--   crosshair point rising LAND.slope away from you: the crosshair's ground stands on some slope, and this one's about
--   the likeliest (a wall, 0.5.2's guess, 7.6 m; level, 21.8 and often no crossing at all; 15 degrees, 4.1; on the
--   dunes' level arcs, the map's 11-24 m -> 1.3-7.7), or sooner through the plane from your feet (LAND.guess says why).
--   The first not over LAND.far m (or LAND.far_frac of its distance) from the point: past that a crosshair says
--   nothing of the ground the shot gets to. Nor where the arc comes down steeper than LAND.steep_on
--   there (LAND.steep_off once it has, so it can't flicker on the line): a steep shot's circle is painted along the arc
--   (chain), which is no guess: the ground the arc goes into takes the paint, wherever it is. That's the user's
--   Punisher, where the old blue circle moved and felt like the white one. A flat shot can't have it, as its paint
--   smears into ovals, nor a blast over LAND.paint_r m: slivers on a ridge;
-- - 'burst': the round goes off by itself in the air (its life);
-- - 'none': no circle: an honest arc beats a sketchy circle, and the ground cuts the arc where the shot goes in.
-- Whichever it is, 'lip' where the arc passes under an edge first (LIP.find).
-- armed: false when the round meets it closer than its arming distance (a grenade launcher's round bounces off).
local LAND = { tight = 0.75, tight_frac = 0.02, band = 0.04, slope = math.rad(15), far = 60, far_frac = 0.2,
               floor = 0.5, reach = 0.15, steep_on = math.sin(math.rad(15)), steep_off = math.sin(math.rad(12)),
               painted = false, under = 12, paint_r = 8, fall = math.tan(math.rad(3)), feet_sky = 16 }
local UP = { 0, 0, 1 }
-- where the arc first passes from above to under the plane through x (normal n)
local function plane_cross(pts, x, n)
  local pp, pd
  for i = 1, #pts do
    local p = pts[i]
    local d = (p[1] - x[1]) * n[1] + (p[2] - x[2]) * n[2] + (p[3] - x[3]) * n[3]
    if pd and pd > 0 and d <= 0 then return between(pp, p, pd / (pd - d)) end
    pp, pd = p, d
  end
end
-- the Airburst's bomblets bursting h m over the ground: the radius they reach (fitted to their flight, the research;
-- the faint circle's 20 m at the ground)
local function cluster_r(p, now)
  local hh = MAP.ground(p[1], p[2], now)
  local up = hh and max(0, p[3] - hh) or 0
  return 0.59 * sqrt(625 + 78.5 * up) + 5.25
end
-- where the arc comes down through the plane through x rising LAND.slope away from you
function LAND.cross(pts, x, c)
  local ux, uy = c.x - x[1], c.y - x[2]
  local l = sqrt(ux * ux + uy * uy)
  if l < 0.1 then return nil end
  local sa, ca = math.sin(LAND.slope), math.cos(LAND.slope)
  return plane_cross(pts, x, { ux / l * sa, uy / l * sa, ca })
end
-- Where the arc comes down with no ground known there: the first of two planes, so one bent surface and no step between
-- them. LAND.cross's is right at landings near x, but a lob comes down well short of x and went on through the real
-- ground to reach it: 15 degrees lies 4 m under level ground 15 m short of x. The Ultimatum, its map and memory let go
-- inside MEMG.near, went 12 m out -> 17-27 m out and under the ground, and back, with a degree of aim: the user's
-- bounce, and why it was worse at spots with no landing past 12 m. So the plane from your feet, a point of the ground
-- nothing can get wrong: through your feet and x, tipped LAND.fall down away from you, as the ground runs under the
-- straight line to a far x (what stands up is what a crosshair lands on). 151 real shots passing clear of x, map or
-- memory left out, off by (median, under 6 m): x's plane alone 6.0, 73; flat from your feet to x 16.7, 12; tipped 3
-- degrees 5.4, 82, landing under 20 m out 8.5 -> 4.3. The Ultimatum's mission: 1.5 m+ under the ground 104 of 400 aim
-- lines -> 5. Out to LAND.far m from you. With no x (the view over a flat horizon, a lob landing 11 m out), level
-- by your feet, only inside LAND.feet_sky m: further, with no x, it's worse than nothing on real hills. MEMG.near
-- stands: letting the map and memory in on a falling arc put circles 2-4 m from your feet for shots going 10-90 m.
-- Second: the point the paint along the arc is judged at (LAND.steep): x's plane's, as ever: what it paints stays its.
function LAND.guess(pts, x, c, d)
  local q = x and LAND.cross(pts, x, c) or nil
  if q and flat(q, x) > max(LAND.far, LAND.far_frac * d) then q = nil end
  local me, e = { ME.x or c.x, ME.y or c.y, ME.z or c.z - 1.7 }, x or pts[#pts]
  local l = flat(e, me)
  if l < 1 then return q, q end
  local k = LAND.fall - (x and (x[3] - me[3]) / l or 0)
  local f = plane_cross(pts, me, { (e[1] - me[1]) / l * k, (e[2] - me[2]) / l * k, 1 })
  if f and (not q or f[5] < q[5]) and flat(f, me) <= (x and LAND.far or LAND.feet_sky) then return f, q or f end
  return q, q
end
-- Where a round that passes under the crosshair point really comes down: the point on the arc at s m of path, or short
-- of it. That's nearest the point, which for a fast flat round is 2-3 m underground: the Breacher, no drag, 100 m/s,
-- drops 1.2 m at 50 m, 3.1 at 80. The decal's box (+-3 m) paints the real ground over it, so the disc sat on the
-- reticle with the arc's end and mark 40 px under it, shown 5-13 m long on open grass, and hopping twice a second with
-- the memory's surface crossing. So where the arc passes under x and is still coming down there (still rising, it's a
-- wall or a hillside, and the charge sticks right under the point: three real wall shots), the landing slides back
-- along the arc to where it crosses LAND.cross's plane through x, the 15 degrees that have no bias on the Breacher's
-- lines (level -7.8 m, 10 deg -2.1, 20 +0.9). It ramps in over the first 3 degrees of descent, so nothing steps. On all
-- 292 real shots with a crosshair point: median 1.20 -> 0.99 m off, under 6 m 251 -> 270. It reaches every arc passing
-- under x and coming down inside the band: the Breacher, the grenade launchers, the Crossbow at range, a little of the
-- Punisher, rarely a throw. Not a rising arc, nor a flat rocket (the gap's too small), nor the Ultimatum and Leveller
-- (bands of 20 m or less). LAND.gap: how far under x the arc passed, for the aim line.
function LAND.short_of(pts, x, s, c)
  local p = point_at(pts, s)
  LAND.gap = x[3] - p[3]
  if LAND.gap <= 0 then return p end
  local back = point_at(pts, s - 3)
  local fall = (back[3] - p[3]) / max(flat(back, p), 1e-6)
  if fall <= 0 then return p end
  local q = LAND.cross(pts, x, c)
  if not q or q[5] >= s then return p end
  return point_at(pts, s - min(1, fall / MAP.down) * (s - q[5]))
end
-- does the arc come down steeply at s m of path? (remembered, for the slack)
function LAND.steep(pts, s)
  local lim = LAND.painted and LAND.steep_off or LAND.steep_on
  LAND.painted = false
  for i = 2, #pts do
    local a, b = pts[i - 1], pts[i]
    if b[5] >= s then
      LAND.painted = a[3] - b[3] >= lim * max(b[5] - a[5], 1e-6)
      break
    end
  end
  return LAND.painted
end
-- { p = { x, y, z, t, s } or nil, how, armed, faint (only where it isn't the weapon's), entered (a point, logged),
-- refused (the memory's) }
local function landing(pts, ends, x, c, now, h, impact)
  local b, L = h.b, nil
  -- Prefer the current weapon's game-reported impact when it fits the shot's
  -- direction and lifetime. Open sky and stale readings use the normal solver.
  if h.w and h.w.ring_only and impact then
    local miss_dist, flight, along = miss(pts, impact)
    if along and along > 0 and dist(pts[1], impact) <= pts[#pts][5]
       and miss_dist <= max(0.8, 0.05 * along) then
      return { p = {impact[1], impact[2], impact[3], flight, along}, how = 'impact', armed = true }
    end
  end
  local m, t, s, d
  -- (the Commando on its laser goes to the crosshair point, whatever's on the way: its circles sit there, nothing to
  -- work out. With no point, nothing: its straight arc would run on to wherever its length stops it)
  if h.guided then
    if x then m, t, s = miss(pts, x) end
    return s and { p = point_at(pts, s), how = 'crosshair', armed = true } or { how = 'none' }
  end
  if x then
    m, t, s = miss(pts, x)
    d = dist(x, { c.x, c.y, c.z })
    -- (a shot that takes your velocity drifts off x as you run, 0.8 m at 40 m at 2 m/s: judged against the bare x it
    -- flipped method with your footsteps. So x moved by that drift is what it's judged against)
    if b.inherit and t then
      local v = my_velocity()
      if v then m, t, s = miss(pts, { x[1] + v[1] * t, x[2] + v[2] * t, x[3] + v[3] * t }) end
    end
  end
  -- (no memory crossing by your feet, the camera's while yours aren't known)
  local me = { ME.x or c.x, ME.y or c.y }
  local from = m and m <= LAND.reach * d and LAND.floor * s or nil
  local mem, mem_how, why, why_s = land_memory(pts, now,
    { near_xy = me, from_s = from, floor_s = s and LAND.floor * s })
  if m and m <= max(LAND.tight, LAND.tight_frac * d) then
    L = { p = LAND.short_of(pts, x, s, c), how = 'crosshair', slid = true }
  elseif mem and mem_how == 'crossed' then
    L = { p = mem, how = 'memory' }
  elseif m and m <= max(LAND.tight, LAND.band * d) then
    L = { p = LAND.short_of(pts, x, s, c), how = 'near crosshair', slid = true }
  else
    local paints = cfg.backup and (h.faint or 0) <= LAND.paint_r and not b.close
    local q = cfg.map and MAP.cross(pts, now, from or MAP.from, me) or nil
    if q then
      L = { p = q, how = 'map' }
    else
      local at
      q, at = LAND.guess(pts, x, c, d)
      if q and not (paints and LAND.steep(pts, at[5])) then L = { p = q, how = 'slope' } end
    end
  end
  if not L and ends == 'life' and b.expire then
    local p = pts[#pts]
    L = { p = p, how = 'burst', faint = b.cluster and cluster_r(p, now) or nil }
  end
  if not L then
    -- (floor: the painting along the arc stops LAND.under m under your feet or the crosshair point, the lower)
    L = { how = 'none', entered = mem_how == 'entered' and mem or nil,
          floor = min(ME.z or c.z - 1.7, x and x[3] or math.huge) - LAND.under }
  end
  if L.slid then L.slid, L.gap = s - L.p[5], LAND.gap end  -- (m the landing moved back from x; MARK.face wants it)
  local edge = LIP.find(pts, x, now, c)
  if edge and (not L.p or edge[5] < L.p[5] - LIP.short) then L = { p = edge, how = 'lip' } end
  if L.p then L.armed = not b.arm or L.p[5] >= b.arm end
  if why then L.refused = { why, why_s } end
  return L
end

local function cross(a, b)
  return { a[2] * b[3] - a[3] * b[2], a[3] * b[1] - a[1] * b[3], a[1] * b[2] - a[2] * b[1] }
end
local function unit(v)
  local l = sqrt(v[1] * v[1] + v[2] * v[2] + v[3] * v[3])
  if l < 1e-9 then return nil end
  return { v[1] / l, v[2] / l, v[3] / l }
end

------------------------------------------------------------------------------------------------ the paint
-- The circles: two decals at the landing, painting straight down through a box DEPTH.min..DEPTH.max m deep (twice the
-- faint radius: it reaches the ground under a bot's body and covers rough ground; 0.4 turned them into the surface,
-- which stood them up in front of bots), the faint one the blast's outer radius, the solid one its inner: the row's two
-- numbers (WEAPONS); red while you stand inside the faint one. The painting along the arc (no landing known): one
-- white decal a piece of the arc's way down (CHAIN_NEAR m or more from you), painting along its piece (its local Y),
-- the circle across it (its X level, its Z up and ahead), faint wide, its Z squashed by the piece's slope so the circle
-- is round on level ground. So each spot of ground is painted by the one piece that passes through it: the circle
-- appears where the arc really goes in, with no landing known, and needs no ring. It stretches by 1 / (1 - tan slope /
-- tan descent) on ground falling away, so only pieces coming down DECAL.chain_sin or steeper are painted (0.5.2 painted
-- any, and blue: the user's giant ovals came from flat shots), no piece past where the game would draw it, and none
-- under the landing's floor; at most spawn_cap new pieces a frame (the first painting spawned them all at once: 18 cost
-- a 50 ms frame in the field), so a long one fills in over a few frames.
local C = { pool = {}, n = 0, pics = nil, faint = nil, solid = nil, spawn_cap = 3, Glow = chef.Glow, no_huds = false,
            inner_most = 0.7 }
-- a turn from where its local X, Y and Z point (as x, y, z, w; the engine's order)
local function quat_axes(Xx, Xy, Xz, Yx, Yy, Yz, Zx, Zy, Zz)
  local tr = Xx + Yy + Zz
  if tr > 0 then
    local s = sqrt(tr + 1) * 2
    return (Yz - Zy) / s, (Zx - Xz) / s, (Xy - Yx) / s, 0.25 * s
  elseif Xx > Yy and Xx > Zz then
    local s = sqrt(1 + Xx - Yy - Zz) * 2
    return 0.25 * s, (Yx + Xy) / s, (Zx + Xz) / s, (Yz - Zy) / s
  elseif Yy > Zz then
    local s = sqrt(1 + Yy - Xx - Zz) * 2
    return (Yx + Xy) / s, 0.25 * s, (Zy + Yz) / s, (Zx - Xz) / s
  end
  local s = sqrt(1 + Zz - Xx - Yy) * 2
  return (Zx + Xz) / s, (Zy + Yz) / s, 0.25 * s, (Xy - Yx) / s
end
local function pics()
  if C.pics == nil then
    C.pics = true
    for _, tex in ipairs({ PIC.disc, PIC.disc_red, PIC.rim, PIC.rim_red }) do
      local id = chef.call('IdString64.from_hex', tex)
      local ok = id ~= nil and chef.call('Application.can_get', 'texture', id) == true
      if ok then
        LOGC.note('paint: the picture %s is loaded', tex)
      else
        log('paint: the picture %s is NOT loaded: nothing is painted', tex)
      end
      C.pics = C.pics and ok
    end
  end
  return C.pics
end
-- the mesh and the material a decal's picture goes on
local function decal_material(u)
  local nm = chef.call('Unit.num_meshes', u)
  local m = type(nm) == 'number' and nm >= 1 and chef.call('Unit.mesh', u, 1) or nil
  local mat = m ~= nil and chef.call('Mesh.material', m, 1) or nil
  return m, mat
end
local function new_decal(x, y, z, tex)
  local u, err = chef.spawn(DECAL.unit, x, y, z)
  if not u then once('spawn', 'paint: the decal unit %s did not spawn: %s', DECAL.unit, tostring(err)) return nil end
  local m, mat = decal_material(u)
  if mat ~= nil then
    local id = chef.call('IdString64.from_hex', tex)
    if id ~= nil then chef.call('Material.set_texture', mat, DECAL.color, id) end
    chef.call('Material.set_scalar', mat, DECAL.alpha, 1)
    chef.call('Mesh.refresh_instance_hash', m)
  end
  return { u = u, out = true, tex = tex }
end
-- another picture on a decal of ours (white to red and back)
local function set_tex(d, tex)
  if d.tex == tex then return end
  d.tex = tex
  local m, mat = decal_material(d.u)
  if mat == nil then return end
  local id = chef.call('IdString64.from_hex', tex)
  if id ~= nil then chef.call('Material.set_texture', mat, DECAL.color, id) end
  if d.glow then C.Glow.tint(mat, tex) end
  chef.call('Mesh.refresh_instance_hash', m)
end
local function place(d, x, y, z, qx, qy, qz, qw, sx, sy, sz)
  local p = vec(x, y, z)
  if p ~= nil then chef.call('Unit.set_local_position', d.u, 1, p) end
  local q = chef.call('Quaternion.from_elements', qx, qy, qz, qw)
  if q ~= nil then chef.call('Unit.set_local_rotation', d.u, 1, q) end
  local sc = vec(sx, sy, sz)
  if sc ~= nil then chef.call('Unit.set_local_scale', d.u, 1, sc) end
  d.out = true
end
local function park(d)
  if not d or not d.out or not chef.unit_alive(d.u) then return end
  local p = vec(0, 0, DECAL.park)
  if p ~= nil then chef.call('Unit.set_local_position', d.u, 1, p) end
  d.out = false
end
-- A new decal of the white circles gets its paint here, once: the glow row's where Glow gives it, else HUD+'s (F9's
-- huds_paint: on by default since the user's test: "yeah it's better"; ground red and the Helldiver clean, in their
-- clip), which with no paint on you lets a box as deep as HUD+'s (2 r) reach all of a hill. Only the two white circles,
-- never the paint along the arc: it paints along its own axis. Glow has what they are and how they go on. C.no_huds: a
-- call failed, the normal paint for this world.
function C.huds_on() return cfg.huds_paint and not C.no_huds and C.Glow.huds_ok() end
function C.huds(slot, d)
  if not C.huds_on() then return end
  local m = decal_material(d.u)
  local m2, mat = false, nil
  if m ~= nil then m2, mat = C.Glow.huds(d.u, m) end
  local tex = mat ~= nil and chef.call('IdString64.from_hex', d.tex) or nil
  if tex ~= nil then
    chef.call('Material.set_texture', mat, DECAL.color, tex)
    chef.call('Mesh.refresh_instance_hash', m2)
    return
  end
  log('paint: the standard paint failed: the plain paint for this world')
  C.no_huds = true
  if m2 ~= false then  -- (swapped and no way to dress it: this decal goes)
    chef.despawn(d.u)
    C[slot] = nil
  end
end
function C.dress(slot, d)
  if C.Glow.claim(d) then
    if C.Glow.dress(d.u, d.tex) then
      d.glow = cfg.glow
      return
    end
    if not chef.unit_alive(d.u) then
      C[slot] = nil
      return
    end
  end
  C.huds(slot, d)
end
-- The game stops drawing a decal RIM.cut m x your object detail's lod_selection_multiplier from the camera, RIM.far (82
-- m at 1, Medium; 123 m at 1.5, High: the user's Striders, 2026-10-31). m: the multiplier, read once a world
-- (RIM.first); fov_said, aim_at, aim_frame: RIM.say_fov's.
local RIM = { cut = 82, far = 82, m = nil, slack = 3, settle = 0.5, fov_said = false, aim_at = 0, aim_frame = 0 }
local function chain(pts, r, floor_z, c)
  local used, made = 0, 0
  if pts and cfg.backup and pics() then
    local near, cut2 = max(CHAIN_NEAR, 1.5 * min(r, DECAL.chain_near_r)), RIM.far ^ 2
    for i = 1, #pts - 1 do
      local a, e = pts[i], pts[i + 1]
      local dx, dy, dz = e[1] - a[1], e[2] - a[2], e[3] - a[3]
      local L = sqrt(dx * dx + dy * dy + dz * dz)
      if L > 0.05 then
        dx, dy, dz = dx / L, dy / L, dz / L
        local hl = sqrt(dx * dx + dy * dy)
        local mx, my, mz = (a[1] + e[1]) / 2, (a[2] + e[2]) / 2, (a[3] + e[3]) / 2
        local far = not ME.x or (mx - ME.x) ^ 2 + (my - ME.y) ^ 2 >= near * near
        local seen = (mx - c.x) ^ 2 + (my - c.y) ^ 2 + (mz - c.z) ^ 2 <= cut2
        if -dz >= DECAL.chain_sin and hl > 1e-4 and far and seen and mz >= floor_z then
          local d = C.pool[used + 1]
          if not (d and chef.unit_alive(d.u)) then
            if C.n >= CHAIN_MAX or made >= C.spawn_cap then break end
            local ctex = chef.decal_tex and chef.decal_tex('chain', false) or PIC.disc
            d = new_decal(mx, my, mz, ctex)
            if not d then break end
            C.n, C.pool[used + 1], made = C.n + 1, d, made + 1
          else
            local ctex = chef.decal_tex and chef.decal_tex('chain', false) or PIC.disc
            set_tex(d, ctex)
          end
          used = used + 1
          local hx, hy = dy / hl, -dx / hl                              -- right of the shot, level
          local zx, zy, zz = hy * dz, -hx * dz, hx * dy - hy * dx       -- right x the shot: up and ahead
          local qx, qy, qz, qw = quat_axes(hx, hy, 0, dx, dy, dz, zx, zy, zz)
          local s = max(-dz, SMIN)
          place(d, mx, my, mz, qx, qy, qz, qw, 2 * r, L, 2 * r * s)
        end
      end
    end
  end
  for i = used + 1, #C.pool do park(C.pool[i]) end
  return used
end
-- a turn whose local Y points along -n (it paints into the surface), its X and Z across it
local function turn_to(n)
  local x = unit(cross(abs(n[3]) > 0.9 and { 1, 0, 0 } or UP, n))
  local y = { -n[1], -n[2], -n[3] }
  local z = cross(x, y)
  return { quat_axes(x[1], x[2], x[3], y[1], y[2], y[3], z[1], z[2], z[3]) }
end
local Q_DOWN = turn_to(UP)                                           -- (the circles' turn: painting straight down)
local function q_down_yaw(a)
  local s, ca = math.sin(a * 0.5), math.cos(a * 0.5)
  local k = 0.70710678118654752
  return { -ca * k, -s * k, s * k, ca * k }
end
-- (the circles' box, m deep: k times its radius from min to max, or to big for a blast over big_r, as 12 m under a 50 m
-- circle cut it on hills. Test2 tried 3 x, 12 to 24, for the user's steep dune tops: no change in play (a ring still
-- stops where the dune's top surface starts: that surface refuses the paint), and a deeper box reaches ledges under you
-- and overhangs above, so 1.2.0 is back at 2 x, 6 to 12)
local DEPTH = { k = 2, min = 6, max = 12, big_r = 10, big = 24 }
-- one of the circles (C.faint, C.solid) at p, r wide, turned by q, its box depth m deep; parked when p is nil. Coming
-- back from parked in a paint a new circle wouldn't wear (Glow.fits), it goes and a new one takes its place
local function turned_at(slot, tex, p, r, q, depth)
  if not (p and r and r > 0 and pics()) then park(C[slot]) return end
  local d = C[slot]
  local alive = d and chef.unit_alive(d.u)
  if alive and not d.out and (not C.Glow.fits(d) or (d.r and math.abs(d.r - r) > 0.5)) then
    chef.despawn(d.u)
    alive = false
  end
  if not alive then
    d = new_decal(p[1], p[2], p[3], tex)
    C[slot] = d
    if not d then return end
    C.dress(slot, d)
    d = C[slot]
    if not d then return end
  end
  d.r = r
  set_tex(d, tex)
  place(d, p[1], p[2], p[3], q[1], q[2], q[3], q[4], 2 * r, depth, 2 * r)
end
-- The landing shown: how far along the arc (s), eased; the mark and the circles sit on the arc there, each frame, so
-- they move with the arc however fast you turn, and a change of landing slides along it (HUD+ needed no easing: it had
-- the game's answer). 0.5.2 eased the circle by itself through the air, so it trailed the arc on a quick aim, and
-- raised the mark off the arc to the crosshair: three things in three places. Where the landing itself moves past
-- SMOOTH.glide m (or SMOOTH.glide_frac of its distance from the camera) from one frame to the next, it eases over
-- SMOOTH.ease_far s for 2 ease_far s, else over SMOOTH.ease s. With no landing found it stays SMOOTH.hold s at that
-- length of path (0.5.1's 0.15 s blinked out and back). last: the landing's s a frame ago; glide: when the glide ends;
-- kept: XH.aim's (below), for the jump lines. The speeds, F9's: ease and ease_far of each. 0.5.3's 0.08 and 0.2 took
-- the user's clip 0.3-0.4 s to slide, on the crosshair point's own 0.1 s behind: "take a second". Instant is what HUD+
-- had, with the game's answer to go on. F9's calm: a landing by the map or the slope is a reading of ground nobody's
-- looking at, and on far ground it flips: the Breacher's mission had 94 jump lines. Those two ease over SMOOTH.calm s,
-- the circle a quarter second behind, unless F9 says Instant: inside a method and on a step onto one from another
-- alike, as that step is where most of the jumps were (3 m+ lines, every weapon, 2026-11-02: 81, 66 easing inside a
-- method alone, 40 with the step too). The crosshair's own landings never do: a step back onto it goes at the speeds it
-- always had.
local SM = { p = nil, s = nil, at = 0, red = false, held = false, last = nil, glide = 0, kept = nil }
local SMOOTH = { glide = 6, glide_frac = 0.1, speeds = { { 0.05, 0.1 }, { 0.08, 0.2 }, { 0, 0 } }, hold = 0.3,
                 red_slack = 0.5, keep = 0.3, red_guess = 0.12, calm = 0.25, calm_far = 30 }
-- (1.2.6 build 5, tried in build 4: past SMOOTH.calm_far m the memory's and a lip's landings ease as the map's and the
-- slope's do: far out they're readings of ground the shot gets to and the crosshair doesn't, and they step as the aim
-- crosses near and far surfaces. The far-range analysis (11 launches, 69 min of aim; small-blast lobs: the grenade
-- launchers, Punisher, Crossbow, Breacher, Epoch): circle jumps a minute of aim 30-60 m 58, 60-100 m 94, 100 m+ 79;
-- with near the crosshair's too, replayed on the jump lines as a bound: 46-54, 71-80, 52-62. But not in a glide (a
-- big step, SM.glide): the review found a ledge's 44 m landing flipping with the real 82-86 m one, and eased, the oval
-- hung in the air between them ~0.75 s for build 3's ~0.25 ("the oval climbs up the arc"). The crosshair's own
-- landings, near it included, never ease more: the circle stays with your aim there)
function SMOOTH.calm_how(how, d, gliding)
  return how == 'map' or how == 'slope'
    or (d > SMOOTH.calm_far and not gliding and (how == 'memory' or how == 'lip'))
end
local function smooth(L, pts, now, dt, c)
  if L and L.p then
    local p, s = L.p, L.p[5]
    if not SM.s then
      SM.s = s
    else
      local d = sqrt((p[1] - c.x) ^ 2 + (p[2] - c.y) ^ 2 + (p[3] - c.z) ^ 2)
      local sp = SMOOTH.speeds[cfg.speed] or SMOOTH.speeds[1]
      if abs(s - (SM.last or s)) > max(SMOOTH.glide, SMOOTH.glide_frac * d) then SM.glide = now + 2 * sp[2] end
      local tau = now < SM.glide and sp[2] or sp[1]
      if cfg.calm and tau > 0 and SMOOTH.calm_how(L.how, d, now < SM.glide) then tau = max(tau, SMOOTH.calm) end
      SM.s = SM.s + (s - SM.s) * (tau > 0 and min(1, dt / tau) or 1)
    end
    SM.at, SM.how, SM.faint, SM.held, SM.last, SM.kept, SM.slid, SM.gap =
      now, L.how, L.faint, false, s, L.kept, L.slid, L.gap
  elseif SM.s and now - SM.at <= SMOOTH.hold then
    SM.held, SM.last = true, nil
  else
    SM.p, SM.s, SM.red, SM.held, SM.last = nil, nil, false, false, nil
    return nil
  end
  SM.p = L and L.how == 'impact' and L.p or point_at(pts, SM.s)
  return SM
end
local function park_all()
  chain(nil)
  park(C.faint)
  park(C.solid)
  SM.p, SM.s, SM.red, SM.held, SM.last, SM.faint = nil, nil, false, false, nil, nil
end
-- The point the arc aims at: the crosshair point on the camera's line (aim_point), its distance kept as XH.good; while
-- you aim, where the point is the sky or lags past AIM_CONE (it trails the view by about 0.1 s while you turn), the
-- camera's line now at that distance, while it's under SMOOTH.keep s old (0.5.1 aimed the arc 300 m out then: the
-- landing fell to memory, a burst or the backup and the circle jumped, smooth-visual fix X; and the shots-aim
-- finding: hold the last surface point about 0.3 s when the crosshair slips to the sky); not for a point missing or
-- within 0.5 m of the camera. XH.kept says so for the frame: its landing is filed apart, ' (kept)'. Each keep is
-- said, one line an aim line at most: one that has to wait is said once the 0.5 s are up, with how many keeps since
-- the last line (the first 0.5.2 build dropped it).
function XH.aim(c, raw, sky, now, aiming)
  local was, x, gd = XH.kept, aim_point(c, raw, sky), XH.good
  XH.kept = nil
  -- (turned down, a point there that's neither the sky nor at the camera: over the cone, for the cost line)
  if aiming and raw and not (x or sky) and (raw[1] - c.x) ^ 2 + (raw[2] - c.y) ^ 2 + (raw[3] - c.z) ^ 2 >= 0.25 then
    XC.lag = XC.lag + 1
  end
  if x then
    local d = sqrt((x[1] - c.x) ^ 2 + (x[2] - c.y) ^ 2 + (x[3] - c.z) ^ 2)
    if gd then gd.d, gd.at = d, now else XH.good = { d = d, at = now } end
  elseif aiming and raw and gd and now - gd.at < SMOOTH.keep
         and (sky or (raw[1] - c.x) ^ 2 + (raw[2] - c.y) ^ 2 + (raw[3] - c.z) ^ 2 >= 0.25) then
    local fx, fy, fz = view(c)
    x, XH.kept = { c.x + fx * gd.d, c.y + fy * gd.d, c.z + fz * gd.d }, sky and 'sky' or 'lag'
    if not was then XH.unsaid, XH.kd, XH.kwhy = XH.unsaid + 1, gd.d, XH.kept end
  end
  if XH.unsaid > 0 and now >= XH.said then
    debug('[%.1f] crosshair kept at %.1f m (%s)%s', T(now), XH.kd, XH.kwhy,
      XH.unsaid > 1 and fmt('; %d keeps since the last such line', XH.unsaid) or '')
    XH.unsaid, XH.said = 0, now + AIM_LOG_EVERY
  end
  return x
end

-- (1.2.6) F9's "Arc follows", Your weapon (cfg.aim_by 2): the arc aimed where the weapon points, the crosshair field
-- itself (XC.raw: the game's hollow aim circle, the "tether", which trails your view by the weapon's Ergonomics), not
-- that point's distance on your view's line (aim_point). Rounds leave toward it: the 0.5.x logs printed the field on
-- each shot, and of 170 shots fired while turning the round's heading was a median 1.85 deg (p90 5.1) off the view's
-- line and 0.61 (p90 2.3) off the field's, the field the nearer in 133; at rest the same
-- (analysis\tbm-1.2.6-2026-11-04, heading_replay.py). Gives the point the arc aims at, the point its landing is
-- judged against (none on the sky: no "crosshair" landing up there) and 'sky' when that one's a kept distance;
-- nothing for no field, one within 0.5 m of the camera or one over XC.wcone off the view (a respawn, a teleport: the
-- view's point, as ever). On the sky: along the field's line at the distance it read within SMOOTH.keep s (kept, as
-- XH.aim keeps the view's), else CONVERGE_SKY m.
-- Only the weapons' arcs: a throw has no aim circle and leaves along the view (TH.show). Past the cone it's still
-- believed for XC.whold s (the review's: a flick faster than the aim catches up took the arc to the view and back, two
-- jumps of about 45 deg, while the shot went the field's way); off longer, it's the view's. wmode: this frame's arc
-- follows the field (M.update); wlast: the field's last surface point, for MARK.face's height
XC.wcone, XC.wgood, XC.whold, XC.woff, XC.wmode, XC.wlast = math.cos(math.rad(45)), nil, 0.5, nil, false, nil
function XC.weapon(c, now)
  local raw = XC.raw
  if not raw then return nil end
  local ex, ey, ez = raw[1] - c.x, raw[2] - c.y, raw[3] - c.z
  local d = sqrt(ex * ex + ey * ey + ez * ez)
  if d < 0.5 then return nil end
  local fx, fy, fz = view(c)
  if (ex * fx + ey * fy + ez * fz) / d < XC.wcone then
    XC.woff = XC.woff or now
    if now - XC.woff > XC.whold then return nil end
  else
    XC.woff = nil
  end
  if d < SKY then
    XC.wgood, XC.wlast = { d = d, at = now }, raw
    return raw, raw, nil
  end
  local gd = XC.wgood
  if gd and now - gd.at < SMOOTH.keep then
    local p = { c.x + ex / d * gd.d, c.y + ey / d * gd.d, c.z + ez / d * gd.d }
    return p, p, 'sky'
  end
  return { c.x + ex / d * CONVERGE_SKY, c.y + ey / d * CONVERGE_SKY, c.z + ez / d * CONVERGE_SKY }, nil, nil
end

-- The avatar's other point (look_at_position), said on every aim line, beside the crosshair field: XC.pick reads it.
function XC.field(c)
  local raw = XC.raw
  if raw and (raw[1] - c.x) ^ 2 + (raw[2] - c.y) ^ 2 + (raw[3] - c.z) ^ 2 >= SKY * SKY then return nil end
  return raw
end
-- Once a second while you don't aim, both points, for what XC.pick doesn't know yet: what the look point does out of
-- aim
function XH.idle(now, c)
  if not cfg.debug or now < XH.idle_at then return end
  XH.idle_at = now + 1
  debug('[%.1f] not aiming: view pitch %.1f deg%s; crosshair %s', T(now),
    math.deg(atan2(c.fz, sqrt(c.fx * c.fx + c.fy * c.fy))), XH.twin(), p3(XC.field(c)))
end
function XH.twin()
  local s, goid = chef.call('Network.game_session'), WEAP.avatar
  if not (D.twin and s ~= nil and goid and chef.call('GameSession.game_object_exists', s, goid) == true
          and chef.call('GameSession.game_object_is_type', s, goid, AV.name) == true) then
    return ''
  end
  return fmt('; twin %s', p3(pos_of(chef.call('GameSession.game_object_field', s, goid, AV.twin))))
end

------------------------------------------------------------------------------------------------ drawing
-- World lines are one pixel wide. Use view-aligned offsets to make thicker strokes.
local DASH = { period = 2.5, angle = 0.1, on = 0.6, flow = 1.6, max_lines = 150, mark_lines = 20 }
local function arc_controls()
  local alpha = max(0.05, min(1, (tonumber(cfg.arc_alpha) or 100) / 100))
  local width = max(0.25, min(3, (tonumber(cfg.arc_width) or 100) / 100))
  return alpha ^ 1.4, width
end
local function pixel(c)
  local _, sh = chef.screen()
  return (tonumber(c.fov) or 0.96) / max(1, tonumber(sh) or 1080)
end
local function strands(p, q, c, px, width, body, side, outer)
  chef.line(p[1], p[2], p[3], q[1], q[2], q[3], body)
  local mx, my, mz = (p[1] + q[1]) / 2 - c.x, (p[2] + q[2]) / 2 - c.y, (p[3] + q[3]) / 2 - c.z
  local across = unit(cross({ q[1] - p[1], q[2] - p[2], q[3] - p[3] }, { mx, my, mz }))
  if not across then return end
  local k = sqrt(mx * mx + my * my + mz * mz) * px * (0.28 + 0.48 * width)
  for o = -1, 1, 2 do
    local ox, oy, oz = across[1] * k * o, across[2] * k * o, across[3] * k * o
    chef.line(p[1] + ox, p[2] + oy, p[3] + oz, q[1] + ox, q[2] + oy, q[3] + oz, side)
    if outer then
      chef.line(p[1] + ox * 2, p[2] + oy * 2, p[3] + oz * 2,
        q[1] + ox * 2, q[2] + oy * 2, q[3] + oz * 2, outer)
    end
  end
end
local function draw_arc(pts, upto, c, now)
  -- A continuation with no collision/landing must not become an underground tail.
  -- This clips presentation only; it never fabricates a landing or explosion circle.
  if AIM.L and not AIM.L.p then
    for i=2,#pts do
      local a,b=pts[i-1],pts[i]
      local ground=gm_height(b[1],b[2],now)
      if not ground then ground=ME.z end
      if ground and b[3]<ground and b[3]<a[3]then
        local dz=a[3]-b[3]
        local f=dz>0 and max(0,min(1,(a[3]-ground)/dz))or 0
        upto=min(upto,a[5]+(b[5]-a[5])*f)
        break
      end
    end
  end
  local pal = chef.arc_palette and chef.arc_palette(SM.red == true)
  local pr, pg, pb = pal and pal.p[1] or 255, pal and pal.p[2] or 96, pal and pal.p[3] or 176
  local wr, wg, wb = pal and pal.w[1] or 255, pal and pal.w[2] or 240, pal and pal.w[3] or 248
  -- (the arc up to the landing, and u: how many periods along it each point is)
  local P, U, u = { pts[1] }, { 0 }, 0
  for i = 2, #pts do
    local a, b = pts[i - 1], pts[i]
    if a[5] >= upto then break end
    if b[5] > upto then b = between(a, b, (upto - a[5]) / (b[5] - a[5])) end
    local away = sqrt(((a[1] + b[1]) / 2 - c.x) ^ 2 + ((a[2] + b[2]) / 2 - c.y) ^ 2 + ((a[3] + b[3]) / 2 - c.z) ^ 2)
    u = u + max(0, b[5] - a[5]) / max(DASH.period, DASH.angle * away)
    P[#P + 1], U[#U + 1] = b, u
  end
  if #P < 2 then return end
  local px = pixel(c)
  local am, wm = arc_controls()
  local edge_weight = min(1, 0.14 + 0.64 * wm)
  local outer_weight = max(0, min(0.60, (wm - 1.35) * 0.38))
  local highlight = 0.37
  local hr = floor(pr + (wr - pr) * highlight + 0.5)
  local hg = floor(pg + (wg - pg) * highlight + 0.5)
  local hb = floor(pb + (wb - pb) * highlight + 0.5)
  local function ink(body_alpha, side_alpha, pulse)
    local body = chef.color(pulse and hr or pr, pulse and hg or pg, pulse and hb or pb, floor(body_alpha * am + 0.5))
    local side = chef.color(pr, pg, pb, floor(side_alpha * edge_weight * am + 0.5))
    local outer = outer_weight > 0 and chef.color(pr, pg, pb, floor(side_alpha * outer_weight * am + 0.5))
    return body, side, outer
  end
  local tracks = outer_weight > 0 and 5 or 3
  if cfg.arc_look == 2 then
    local rail, rail_side, rail_outer = ink(172, 124, false)
    local budget = floor((DASH.max_lines - 30) / tracks)
    local step = max(1, math.ceil((#P - 1) / budget))
    local i = 1
    while i < #P do
      local j = min(#P, i + step)
      strands(P[i], P[j], c, px * 0.70, wm, rail, rail_side, rail_outer)
      i = j
    end
    -- Traveling energy comet pulse racing smoothly from hand/muzzle to impact
    local total_s = P[#P][5]
    if total_s > 0.5 then
      local head_u = (now * 0.68) % 1.12
      local tail_span = 0.22
      local segs = 10
      local function pt_at_s(target_s)
        local lo, hi = 1, #P
        while hi - lo > 1 do
          local mid = floor((lo + hi) * 0.5)
          if P[mid][5] < target_s then lo = mid else hi = mid end
        end
        local a, b = P[lo], P[hi]
        local ds = b[5] - a[5]
        return between(a, b, ds > 1e-6 and min(1, max(0, (target_s - a[5]) / ds)) or 0)
      end
      for k = 0, segs - 1 do
        local u0 = head_u - tail_span * (1 - k / segs)
        local u1 = head_u - tail_span * (1 - (k + 1) / segs)
        if u1 > 0 and u0 < 1 then
          local c0, c1 = max(0, u0), min(1, u1)
          if c1 > c0 + 1e-4 then
            local f = (k + 1) / segs
            local qa = pt_at_s(c0 * total_s)
            local qb = pt_at_s(c1 * total_s)
            local pulse, side, outer = ink(100 + 155 * f, 65 + 165 * f * f, true)
            strands(qa, qb, c, px * 0.70, wm, pulse, side, outer)
          end
        end
      end
    end
    return
  end
  local body, side, outer = ink(245, 192, true)
  local dash_count = floor((DASH.max_lines - DASH.mark_lines) / tracks) - 1
  local scale = max(1, u / dash_count)
  local vend, j = u / scale, 2
  local function at_v(v)                                             -- (the point v scaled periods along; j only grows)
    while j < #P and U[j] / scale < v do j = j + 1 end
    local va, vb = U[j - 1] / scale, U[j] / scale
    return between(P[j - 1], P[j], vb > va and min(1, max(0, (v - va) / (vb - va))) or 0)
  end
  local phase = (now * DASH.flow) % 1
  for k = 0, math.ceil(vend) + 1 do
    local v0, v1 = max(0, k + phase - 1), min(vend, k + phase - 1 + DASH.on)
    if v1 > v0 then strands(at_v(v0), at_v(v1), c, px, wm, body, side, outer) end
  end
end
-- A line object of our own (TOP), its depth test off: what's drawn on it shows over the ground and rocks, never sunk
-- into them (Chef's lines are depth-tested: 0.5.1's end ring was a 4 px sliver that sank, smooth-visual finding 6).
-- Made once a world, at its first use (wid: that world; new_world() drops it, and an old world's object is never
-- called again); a frame draws on it between begin (a reset) and finish (a dispatch). What's dispatched stays on the
-- screen until the next dispatch, so after a frame that drew on it (used), the next one that draws nothing sends it
-- once more empty (clear), as does Chef stopping this mod. Blast Radius Probe 0.2 and 0.3 made these same calls, seen
-- working in game (blast_probe.log, 2026-10-27). begin: false without the camera c, the world or the line object
-- (then Chef's lines draw what they can); col: a colour made this frame.
local TOP = { wid = nil, obj = nil, used = false }
function TOP.begin(c)
  local w, wid = chef.world(), chef.world_id()
  if not (c and w) then return false end
  if TOP.wid ~= wid then
    TOP.wid, TOP.used = wid, false
    local o, err = chef.call('World.create_line_object', w, true)        -- (true: no depth test)
    TOP.obj = o
    if o ~= nil then LOGC.note('[%.1f] lines: a line object of our own, depth test off', T(chef.time()))
    else log('[%.1f] lines: chef.line (no line object): %s', T(chef.time()), tostring(err)) end
  end
  if TOP.obj == nil then return false end
  chef.call('LineObject.reset', TOP.obj)
  return true
end
-- A NaN or an infinity handed to the engine's drawing can end the game, past any pcall: Chef's lines refuse them (and
-- 0.5.1's ring went through those), ours are checked here, and a piece or circle with one is left out. TOP.ok: x is a
-- finite number (x - x is 0 only for one, Chef's own test; a nil can't be subtracted); TOP.vec: p = { x, y, z } as a
-- Vector3, or nil unless all three are.
function TOP.ok(x) return type(x) == 'number' and x - x == 0 end
function TOP.vec(p)
  if p and TOP.ok(p[1]) and TOP.ok(p[2]) and TOP.ok(p[3]) then return vec(p[1], p[2], p[3]) end
  return nil
end
-- a circle round p, r wide, in the plane whose normal is n, in segs pieces (the engine's own circle: one call)
function TOP.circle(p, r, n, col, segs)
  local cv, nv = TOP.vec(p), TOP.vec(n)
  if TOP.obj ~= nil and cv ~= nil and nv ~= nil and col ~= nil and TOP.ok(r) then
    chef.call('LineObject.add_circle', TOP.obj, col, cv, r, nv, segs or 24)
  end
end
function TOP.line(a, b, col)
  local va, vb = TOP.vec(a), TOP.vec(b)
  if TOP.obj ~= nil and va ~= nil and vb ~= nil and col ~= nil then
    chef.call('LineObject.add_line', TOP.obj, col, va, vb)
  end
end
function TOP.finish()
  local w = chef.world()
  if TOP.obj ~= nil and w then chef.call('LineObject.dispatch', w, TOP.obj) TOP.used = true end
end
function TOP.clear()
  if not TOP.used then return end
  TOP.used = false
  local w = chef.world()
  if TOP.obj ~= nil and w and TOP.wid == chef.world_id() then
    chef.call('LineObject.reset', TOP.obj)
    chef.call('LineObject.dispatch', w, TOP.obj)
  end
end
-- The mark where it lands, as big on the screen near and far (MARK.size of the distance, HUD+'s one degree), HUD+'s
-- ring and dot, each a few close circles with a dark edge; 'dud' (it would bounce, not go off) grey with an X through
-- the ring. It lies on the ground like HUD+'s, which knew the surface: this one leans MARK.lean toward you, about the
-- slope the landing rules take, so it reads as lying on the ground and can't flip. On our own line object (top:
-- MARK.over) it shows over the ground, one engine circle each; on Chef's lines (or with no line object) 16
-- pieces, lifted MARK.lift of the distance toward the camera (lying exactly on the ground, bumps hid parts of it).
-- Looking up at it, it leans that much more, or from under it a ring is a flat line (the user's 31:18). Where the
-- crosshair is on something that stands MARK.up_at m or more over the ground, an enemy or a rock (it lets go under
-- MARK.down_at), it turns to face you, the enemy as the wall, as HUD+'s took the surface it hit; MARK.turn s to do so.
-- f: how far it's turned, up: it's standing; top, g: what it was last judged on, for the aim line.
local MARK = { size = 0.01745, lean = math.rad(20), lift = 0.012, dot = { 0.06, 0.12 }, up_at = 1.5, down_at = 1, turn = 0.1,
               f = 0, up = false, map_slack = 6, near = 1.5, top = nil, g = nil, alpha = 191 }
-- the mark's line colour at alpha a, chosen here only: grey for a dud, red while you stand inside (the decals' red), a
-- dark edge, else the theme color; made anew each time (an engine colour lasts one frame: kept, an earlier probe's lines turned
-- black). MARK.alpha: HUD+'s 75 %: at 90 % it overpowered a small circle at range, the Plasma Punisher's (the user, on
-- Omicron)
function MARK.col(a, kind)
  if kind == 'dud' then return chef.color(158, 168, 182, a) end
  if kind == 'red' then return chef.color(255, 58, 76, a) end
  if kind == 'edge' then return chef.color(16, 16, 22, a) end
  local pal = chef.arc_palette and chef.arc_palette(false)
  if pal then
    local r = floor(pal.w[1] * 0.65 + pal.p[1] * 0.35 + 0.5)
    local g = floor(pal.w[2] * 0.65 + pal.p[2] * 0.35 + 0.5)
    local b = floor(pal.w[3] * 0.65 + pal.p[3] * 0.35 + 0.5)
    return chef.color(r, g, b, a)
  end
  return chef.color(255, 255, 255, a)
end
-- Is the mark over the ground, or in it, where the ground can hide it? F9's Landing oval (its End ring till 1.2.5): 1
-- Smart, 2 Always on top, 3 In
-- the terrain (4 Off: no mark). Smart is the user's: a throw onto a wall or a ledge: the arc is right, cut by what it
-- really hits, and the map knows no ledge: an oval drawn over everything sat "at the bottom of nothing". On 31 real
-- ball throws a landing the crosshair set was a median 0.9 m from where the ball stopped, one by the map 4.2 m, one of
-- them 6 m under it. So a thrown thing's mark that's only the map's or the slope's guess goes in the terrain: a ledge
-- hides it and the arc's cut end is the mark. Weapons kept it on top ("i like the end ring for aiming stuff like
-- weapons") till 1.2.6 build 5 (tried in build 4: "an improvement"): the user's clip `vids\ovalissue.mp4`, a GL-21
-- lobbed over a rock they couldn't see past: the map's guess there 16 m under the real ground, the oval over everything
-- sat "at the bottom of the rock" and bounced up and down as the guess flipped between cells; 3 of the 4 shots over it
-- landed 15-24 m from it, the arc 0.3-1.9 m. "if the oval can just not be visible it would be fine". So a weapon's
-- guess goes in the terrain too past MARK.side.far m from you (back on top under MARK.side.near). Build 4 did it for
-- every weapon and the Ultimatum lost its oval behind buildings (80 % of its landings are the map's, most within 30 m
-- of it); build 5's first try gated it by a shallow fall instead, and the review found the clip's guesses falling at
-- 49-56 deg (the GL-21's drag): still on top. By distance, on the 1.2.6 aims: the grenade launchers' guesses in the
-- terrain 46 % of their aim (build 4: 49), the Ultimatum's 5 % (build 4: 81), the clip's hidden. And a throw's burst,
-- where a cooked fuse runs out in the air, goes in the terrain: it showed through the rock the throw was lobbed over
-- (the user, build 4). The answer changes only once it has held MARK.side.hold s, either way (a guess flipping with
-- the memory's and the crosshair's landings blinked it out and back 26 times a minute on the grenade launchers' aim);
-- a new aim starts from what it sees. In the terrain, a right guess on open ground often shows nothing at all (the
-- ring leans into the ground; the map reads under it): the arc's cut end and the circles show the spot. at: the
-- landing's distance from the camera; now: the clock (none: this frame's answer alone, for the tests).
MARK.side = { hold = 0.25, far = 30, near = 26, top = nil, since = nil, frame = -1 }
function MARK.over_now(h, sh, at)
  if not sh then return true end
  if h.thrown then return not (sh.how == 'map' or sh.how == 'slope' or sh.how == 'burst') end
  if sh.how == 'map' or sh.how == 'slope' then
    return not (at and at > (MARK.side.top == false and MARK.side.near or MARK.side.far))
  end
  return true
end
function MARK.over(h, sh, at, now)
  if cfg.ring == 2 then return true end
  if cfg.ring ~= 1 then return false end
  local G, raw = MARK.side, MARK.over_now(h, sh, at)
  if not now then return raw end
  if G.frame ~= S.frame - 1 or G.top == nil then
    G.top, G.since = raw, nil
  elseif raw == G.top then
    G.since = nil
  elseif not G.since then
    G.since = now
  elseif now - G.since >= G.hold then
    G.top, G.since = raw, nil
  end
  G.frame = S.frame
  return G.top
end
-- this frame's turn of the mark toward you, for the landing sh
function MARK.face(sh, now, dt)
  local on = false
  MARK.top, MARK.g = nil, nil
  if sh and (sh.how == 'crosshair' or sh.how == 'near crosshair' or sh.how == 'lip') then
    -- (the crosshair's height, not the arc's: a lob runs 0.6-1.1 m under it, so a bot's chest read as its knees. A
    -- waist gets into the memory as ground, as anything within BUMP of known ground does, so the cells round it have a
    -- say, and the map by what it can be out by, a lot on a hill: on 774 aim lines with those three, the ring stands on
    -- upright things 19 -> 31 of 49 and on bare ground 8 -> 3 of 220. A landing that slid short of x (LAND.short_of)
    -- has that much more to go to it, or past about 35-45 m the ring would stop standing on what you aim at)
    -- (1.2.6: with the arc on the field, XC.wmode, the field's own last surface point: the view's lies elsewhere in a
    -- turn)
    local p, x, top = sh.p, XC.wmode and XC.wlast or XH.last, sh.p[3]
    if sh.how ~= 'lip' and x and flat(x, p) <= MARK.near + (sh.slid or 0) then top = x[3] end
    local g, g2 = gm_height(p[1], p[2], now), MAP.height(p[1], p[2])
    local g3 = ground_round(floor(p[1] / CELL), floor(p[2] / CELL), now)
    if g2 then g2 = g2 + MARK.map_slack end
    if g2 and (not g or g2 < g) then g = g2 end
    if g3 and (not g or g3 < g) then g = g3 end
    MARK.top, MARK.g = top, g
    on = g ~= nil and top - g >= (MARK.up and MARK.down_at or MARK.up_at)
  end
  MARK.up = on
  MARK.f = MARK.f + ((on and 1 or 0) - MARK.f) * min(1, dt / MARK.turn)
  return MARK.f
end
-- 1.2.6 build 3: the Speargun's and the knife's oval (ground: on the ground only) changes only once what it's on has
-- held MARK.gnd.hold s, both ways. On a Bile Titan the crosshair runs over its head, its legs and the ground between,
-- and build 2's oval blinked with it (the user: it "flickers" on big enemies, "seems random" on tall rocks, structures
-- and bug holes): 69 of the Speargun's 149 crosshair readings in their test stood 1-3 m over the ground, about
-- MARK.up_at either way. A spear's gas in the sky (burst) is no ground either. A new aim (no frame of it the frame
-- before) starts from what it sees. off: hidden; since: when a reading other than off began; frame: the last frame
-- it was asked. Is it hidden this frame, for the landing sh (MARK.face asked first)?
MARK.gnd = { hold = 0.25, off = nil, since = nil, frame = -1 }
function MARK.ground(sh, now)
  local G, off = MARK.gnd, MARK.up or sh.how == 'burst'
  if G.frame ~= S.frame - 1 or G.off == nil then
    G.off, G.since = off, nil
  elseif off == G.off then
    G.since = nil
  elseif not G.since then
    G.since = now
  elseif now - G.since >= G.hold then
    G.off, G.since = off, nil
  end
  G.frame = S.frame
  return G.off
end
local function draw_mark(p, c, kind, top, face)
  local ux, uy = c.x - p[1], c.y - p[2]
  local l = sqrt(ux * ux + uy * uy)
  local n = UP
  if l > 0.1 then
    local lean = min(pi / 2, MARK.lean + max(0, atan2(p[3] - c.z, l)))
    local sn = math.sin(lean)
    n = unit({ ux / l * sn, uy / l * sn, math.cos(lean) })
  end
  if face and face > 0 then
    local to = unit({ c.x - p[1], c.y - p[2], c.z - p[3] })
    if to then
      n = unit({ n[1] + (to[1] - n[1]) * face, n[2] + (to[2] - n[2]) * face, n[3] + (to[3] - n[3]) * face }) or to
    end
  end
  if not top then
    p = { p[1] + (c.x - p[1]) * MARK.lift, p[2] + (c.y - p[2]) * MARK.lift, p[3] + (c.z - p[3]) * MARK.lift }
  end
  local r = MARK.size * sqrt((p[1] - c.x) ^ 2 + (p[2] - c.y) ^ 2 + (p[3] - c.z) ^ 2)
  local t1 = unit(cross(abs(n[3]) > 0.9 and { 1, 0, 0 } or UP, n))
  local t2 = cross(n, t1)
  local function at(a, rr)
    local ca, sa = math.cos(a) * rr, math.sin(a) * rr
    return { p[1] + t1[1] * ca + t2[1] * sa, p[2] + t1[2] * ca + t2[2] * sa, p[3] + t1[3] * ca + t2[3] * sa }
  end
  local am, wm = arc_controls()
  local col = MARK.col(floor(MARK.alpha * am + 0.5), kind)
  local side_col = MARK.col(floor(MARK.alpha * am * min(0.85, 0.18 + 0.48 * wm) + 0.5), kind)
  local edge_col = MARK.col(floor(175 * am * min(1, 0.35 + 0.60 * wm) + 0.5), 'edge')
  local function piece(a1, a2, rr, color)
    local u, v = at(a1, rr), at(a2, rr)
    if top then TOP.line(u, v, color) else chef.line(u[1], u[2], u[3], v[1], v[2], v[3], color) end
  end
  local function circle(rr, color, count)
    if top then TOP.circle(p, rr, n, color, count); return end
    local step = 2 * pi / count
    for i = 0, count - 1 do piece(i * step, (i + 1) * step, rr, color) end
  end
  for i = -1, 1, 2 do
    if top then circle((1 + i * 0.13 * wm) * r, edge_col, 24) end
    circle((1 + i * 0.075 * wm) * r, side_col, top and 24 or 16)
  end
  circle(r, col, top and 24 or 16)
  if kind == 'dud' then
    piece(pi / 4, 5 * pi / 4, r, col)
    piece(3 * pi / 4, 7 * pi / 4, r, col)
  else
    local dot_width = 0.45 + 0.55 * wm
    if top then circle(0.17 * dot_width * r, edge_col, 10) end
    for _, k in ipairs(MARK.dot) do circle(k * dot_width * r, col, top and 10 or 8) end
  end
end
-- The multiplier (Chef caches the file and reads it again on a world change): a number the game could be running at,
-- else 1.
function RIM.read(now)
  local v = 'no chef.setting'
  if type(chef.setting) == 'function' then v = chef.setting('render_settings.lod_selection_multiplier') end
  if type(v) == 'number' and v >= 0.25 and v <= 4 then
    RIM.m = v
  else
    RIM.m = 1
    log('[%.1f] paint: object detail: no lod_selection_multiplier to use (%s): taken as 1', T(now), tostring(v))
  end
  RIM.far = RIM.cut * RIM.m
end
-- The camera's field of view while aiming, once a world, so the next analysis can read how zoom moves the cut:
-- RIM.settle s into an aim, as its first frames still read the view before the zoom; an aim let go sooner starts
-- afresh.
function RIM.say_fov(c, now)
  if RIM.fov_said then return end
  if RIM.aim_frame ~= S.frame - 1 then RIM.aim_at = now end
  RIM.aim_frame = S.frame
  if now - RIM.aim_at < RIM.settle then return end
  RIM.fov_said = true
  LOGC.note('[%.1f] paint: camera field of view while aiming: %.1f deg', T(now), math.deg(tonumber(c.fov) or 0))
end
-- Once a mission world, on its first frame with a camera, whatever F9 says.
function RIM.first(now)
  RIM.read(now)
  LOGC.note('[%.1f] paint: object detail: lod_selection_multiplier %g: circles stop at about %.0f m', T(now),
    RIM.m, RIM.far)
end
-- (Chef's line object keeps the last lines until a frame draws some: one see-through line clears them; ours is sent
-- once more empty)
local function wipe_lines(c)
  if c and S.drawn then chef.line(c.x, c.y, c.z, c.x, c.y, c.z, chef.color(0, 0, 0, 0)) end
  S.drawn = false
end
local function clear_lines(c)
  wipe_lines(c)
  TOP.clear()
end

------------------------------------------------------------------------------------------------ the shots
-- A click while aiming keeps the arc, the weapon, the memory's landing and the crosshair point as they were. Its
-- projectile, when its kind is known (a grenade launcher's round; a kind found for the weapon by 0.2, kept in the
-- saved 'kinds'; else the weapon's datamined kind): a new one within WAIT s, close to the arc. It is followed each
-- frame; where it was last before it went (or stopped STOPPED s) is where it landed. Fired while you move (MOVING m/s
-- or more), the arc the other way (your velocity added, or for a weapon that takes it, not) is kept to compare: the
-- data says every weapon but the Airburst takes it, untested in game. foot: SH.foot_ground's. A followed round's last
-- step is the last it moved by, more than the 5 cm that are no move: one stuck has stood still STOPPED s by its line.
local SH = { n = 0, landed = 0, pending = {}, follow = {}, seen = {}, kinds = {}, stats = {}, moving = 1, strays = 25,
             foot = 0.3, last_step = 2 }
-- The Airburst's bomblets, for the log: its circles are sized by a simulation and one clip, and FLAK's by nothing.
-- They're the grenade launcher's unit, so each new one in the BOMB.window s after a click of it is kept until it goes;
-- the shot's line then says how far from the burst they went. cur: the shot's { n, mode, till, units, done, count,
-- burst }.
local BOMB = { cur = nil, window = 3, max = 40 }
function BOMB.open(s, now)
  BOMB.finish(now)
  BOMB.cur = { n = s.n, mode = s.mode or '?', till = now + BOMB.window, units = {}, done = {}, count = 0 }
end
function BOMB.add(u, x, y, z, now)
  local b = BOMB.cur
  if b and now <= b.till and b.count < BOMB.max then
    b.count = b.count + 1
    b.units[u] = { x, y, z }
  end
end
function BOMB.step(now, here)
  local b = BOMB.cur
  if not b then return end
  for u, p in pairs(b.units) do
    local x, y, z
    if here[u] and chef.unit_alive(u) then x, y, z = chef.unit_position(u) end
    if x then
      p[1], p[2], p[3] = x, y, z
    else
      b.done[#b.done + 1] = p
      b.units[u] = nil
    end
  end
  if now >= b.till and next(b.units) == nil then BOMB.finish(now) end
end
-- its line: nothing asked of a unit here (a new world ends it too)
function BOMB.finish(now)
  local b = BOMB.cur
  BOMB.cur = nil
  if not b then return end
  for _, p in pairs(b.units) do b.done[#b.done + 1] = p end
  local n = #b.done
  if n == 0 then
    log('[%.1f] shot %d (%s): no bomblets seen', T(now), b.n, b.mode)
    return
  end
  local c = b.burst
  if not c then
    local sx, sy, sz = 0, 0, 0
    for _, p in ipairs(b.done) do sx, sy, sz = sx + p[1], sy + p[2], sz + p[3] end
    c = { sx / n, sy / n, sz / n }
  end
  local ds, parts = {}, {}
  for i, p in ipairs(b.done) do ds[i] = flat(p, c) end
  table.sort(ds)
  for i, d in ipairs(ds) do parts[i] = fmt('%.1f', d) end
  log('[%.1f] shot %d (%s): bomblets: %d, from the burst at %s: median %.1f m, 80 %% %.1f m, farthest %.1f m: %s',
    T(now), b.n, b.mode, n, p3(c), ds[floor((n + 1) / 2)], ds[math.ceil(n * 0.8)], ds[n], table.concat(parts, ' '))
end
local function kind_of(w) return w.round and ROUND or SH.kinds[w.id] or w.kind end
local function units_of(kind)
  local w = chef.world()
  local id = w and chef.call('IdString64.from_hex', kind) or nil
  local list = id ~= nil and chef.call('World.units_by_resource', w, id) or nil
  return type(list) == 'table' and list or nil
end
local function stat(name, k, v)
  local st = SH.stats[name]
  if not st then st = {} SH.stats[name] = st end
  local l = st[k]
  if not l then l = {} st[k] = l end
  l[#l + 1] = v
end
local function landed(f, now)
  local s, at = f.shot, f.last
  local d_arc, t_arc = miss(s.pts, at)
  -- (where a slow round really stopped is ground: it's the one point the memory can have right on the arc. A fast one's
  -- last sample is a frame short of it, up to 3 m in the air)
  if f.step and f.step <= SH.last_step then gm_add(at[1], at[2], at[3], now, false) end
  LIP.clear_path(f.track, now)
  -- (how far it strayed on the way, only for the line below, from SH.strays samples spread over the track, the last
  -- among them: miss walks the whole arc, and asked of every sample this was the worst frame of a shot, 9 ms at 224
  -- samples, in a frame that draws the aim)
  local worst, n = 0, #f.track
  local k = min(n, SH.strays)
  for i = 1, k do
    local d = miss(s.pts, f.track[math.ceil(i * n / k)])
    if d and d > worst then worst = d end
  end
  local circle
  if s.land then
    circle = fmt('the circle (by %s) was %.1f m off across the ground (%.1f in all)', s.how, flat(s.land, at),
      dist(s.land, at))
    stat(s.weapon, s.how, flat(s.land, at))
  else
    circle = fmt('no circle (%s)', s.how)
    stat(s.weapon, 'no circle', 1)
  end
  local ring = s.ring and fmt('; the crosshair point was %.1f m off', flat(s.ring, at)) or ''
  local d_alt = s.alt and miss(s.alt, at) or nil
  local mapz = MAP.height(at[1], at[2])
  if BOMB.cur and BOMB.cur.n == s.n then BOMB.cur.burst = at end
  SH.landed = SH.landed + 1
  stat(s.weapon, 'arc', d_arc or 99)
  if d_alt then
    stat(s.weapon, 'arc moving', d_arc or 99)
    stat(s.weapon, 'arc other', d_alt)
  end
  LOGC.note('[%.1f] shot %d (%s%s): landed at %s, %.2f s after the click, %.1f m from where it left (projectile %s, '
    .. 'followed %d frames%s); %s; the arc passes %.2f m from there (at %.2f s of its flight; %.2f m at worst along '
    .. 'the way)%s%s'
    .. '; last step %.2f m; the map reads %s here',
    T(now), s.n, s.weapon, s.mode and (', ' .. s.mode) or '', p3(at), f.t_last - s.at, dist(s.pts[1], at), f.kind,
    #f.track, f.stuck and ', it stopped there' or '', circle, d_arc or -1, t_arc or -1, worst,
    d_alt and fmt('; you moved %.1f m/s: the arc with%s your velocity added passes %.2f m from there', s.speed,
      s.takes and 'out' or '', d_alt) or '', ring, f.step or 0, mapz and fmt('%.1f', mapz) or 'nothing')
end
local function follow(u, kind, s, p, now)
  SH.follow[u] = { shot = s, kind = kind, first = p, last = p, t_last = now, moved_at = now, track = { p } }
  s.found = true
  debug('[%.1f] shot %d: its projectile (%s) first seen at %s, %.1f m from the arc\'s start', T(now), s.n, kind, p3(p),
    dist(p, s.pts[1]))
end
-- The round's first LAUNCH_T s against the arc's same stretch of flight (from the arc's point nearest where the round
-- was first seen, as long on): how fast it went, and by how many degrees it went above (+) or below the arc's way, and
-- to its right (+) or left. (Measures the aim and the numbers, the arc's drag and drop cancelling out.)
local LAUNCH_T = 0.12
local function at_time(pts, t)
  for i = 2, #pts do
    local a, b = pts[i - 1], pts[i]
    if b[4] >= t then return between(a, b, b[4] > a[4] and (t - a[4]) / (b[4] - a[4]) or 0) end
  end
  return pts[#pts]
end
local function launch_line(f, now)
  f.launched = true
  local s, a, b = f.shot, f.track[1], f.track[#f.track]
  local dt = b[4] - a[4]
  local _, ta = miss(s.pts, a)
  if dt <= 0 or not ta then return end
  local pa, pb = at_time(s.pts, ta), at_time(s.pts, ta + dt)
  local rx, ry, rz = b[1] - a[1], b[2] - a[2], b[3] - a[3]
  local px, py, pz = pb[1] - pa[1], pb[2] - pa[2], pb[3] - pa[3]
  local up = math.deg(atan2(rz, sqrt(rx * rx + ry * ry)) - atan2(pz, sqrt(px * px + py * py)))
  local right = -math.deg(atan2(px * ry - py * rx, px * rx + py * ry))
  LOGC.note('[%.1f] shot %d (%s): launch: %.1f m/s over its first %.2f s, %.2f deg above the arc, %.2f deg to its '
    .. 'right (the arc: %.1f m/s)', T(now), s.n, s.weapon, sqrt(rx * rx + ry * ry + rz * rz) / dt, dt, up, right,
    sqrt(px * px + py * py + pz * pz) / dt)
end
-- The Breacher's charge, measured. None of its shots was ever followed, the kind looked for being its entity's id,
-- which no unit has, and its speed is a guess, so each click of it (BR.press, from shot) starts a look with none of the
-- follower's rules on where or when a round may show. What exists of BR.kinds at the click is old (a stuck charge lives
-- 4-5 s). For BR.window s each kind is listed once a frame and whatever is new is followed, however far from the arc:
-- the charge's unit, then the controls, which should show nothing (its entity's id, hornet_missile's), and the pistol's
-- casing, which would mark the frame it fired; BR.max_units at once. A unit's samples { x, y, z, s after the click }
-- come every frame until it has moved under BR.near m for BR.still s, after BR.least s at least (at 100 m/s a tenth of
-- a second is 10 m), then every BR.slow s, BR.max_pts kept, to BR.till s after the click or until it's gone. Then it
-- gets its one line (BR.finish), as do those still going at the next click, or when their world goes, nothing asked of
-- them by then: one look at a time (0.5.1's ten real clicks were 8 s or more apart). Nothing new in BR.window s: one
-- line, and it's over. A new object of yours of the charge's network type, meanwhile, is read once (BR.object).
-- With no shot live it costs a nil check a frame and asks the engine nothing.
-- A fitted v0 and g compare with the weapon table as they stand. In 0.5.1's log the time after the click follows the
-- arc's own flight time with a slope of 1.01 (GL-15, n 32) and 0.99 (CB-9, n 44), plus a fixed 19-26 ms, so Chef's
-- seconds are the table's; the 9 % a launch line reads low is no clock but the frame at rest within it (BR.fit).
-- BR.active: at (the click), c and x (the camera and the crosshair point then), vel, units (followed now), old (units
-- not new), node (the missile bone then), pts (the arc then), seen (a unit was followed), full (more were left out).
-- A unit followed: u, kind, pts, last, rest (a sample: it's moved when it's BR.near m from this one), moved and born
-- (when it last moved, when it was first seen), stopped, next (when it's next asked, once it's stopped).
function BR.cm(p) return p and fmt('(%.2f %.2f %.2f)', p[1], p[2], p[3]) or 'none' end
-- where the pistol's missile bone is (the loaded charge sits on it; the arc starts at the attach_muzzle 0.36 m on from
-- it), on the pistol nearest your hand; nil with no hand, no pistol or no such bone
function BR.missile()
  local h, best, near = hand(), nil, nil
  if not h then return nil end
  for _, u in ipairs(units_of(BR.pistol) or {}) do
    if chef.unit_alive(u) then
      local x, y, z = chef.unit_position(u)
      local d = x and dist({ x, y, z }, h)
      if d and (not near or d < near) then best, near = u, d end
    end
  end
  local node = best and chef.unit_node(best, 'missile')
  if not (node and chef.unit_alive(best)) then return nil end
  local x, y, z = chef.unit_position(best, node)
  if x then return { x, y, z } end
end
-- the look that's going ends here, each unit with its line, nothing asked of them (a new click, a new world)
function BR.close(now)
  local a = BR.active
  if not a then return end
  BR.active = nil
  for _, f in ipairs(a.units) do BR.finish(a, f, now) end
end
-- A click: the last look ends, what exists now is old, and what the click saw is logged, with how many of each kind
-- were there already: a charge thrown so fast it's there in the click's own frame is old for good, and the look's 'no
-- charge unit seen' is then wrong, which only that count can show
function BR.press(now, c, x, vel)
  BR.close(now)
  local old, there = {}, {}
  for i, kind in ipairs(BR.kinds) do
    local list = units_of(kind) or {}
    for _, u in ipairs(list) do old[u] = true end
    there[i] = fmt('%s %d', kind, #list)
  end
  local node = BR.missile()
  BR.active = { at = now, c = c, x = x, vel = vel, units = {}, old = old, node = node, pts = AIM.pts }
  if BR.ok == nil then
    local net, f = BR.net, fields_of(BR.net)
    BR.ok = f[net.pos.id] == true and f[net.rot.id] == true
    log('[%.1f] breacher: its network type %s spawn_position and spawn_rotation', T(now),
      BR.ok and 'declares' or 'does NOT declare')
  end
  log('[%.1f] breacher: click: camera %s looking %s, crosshair %s, your velocity %s, missile node %s; there already: '
    .. '%s', T(now), BR.cm({ c.x, c.y, c.z }), fmt('(%.4f %.4f %.4f)', view(c)), BR.cm(x), BR.cm(vel), BR.cm(node),
    table.concat(there, ', '))
end
-- a rotation's elements, of a value that says it's one; anything else as it stands
function BR.quat(q)
  if type(q) == 'userdata' and string.find(tostring(q), 'Quaternion', 1, true) then
    local x, y, z, w = chef.call('Quaternion.to_elements', q)
    if w then return fmt('(%.4f %.4f %.4f %.4f)', x, y, z, w) end
  end
  return tostring(q)
end
-- A new object of yours, from the weapons' own listing, while a look is going: if it's of the charge's type and within
-- BR.window s, its spawn fields, once. That listing comes every 2 s, so this is when it was listed, not made: up to 2 s
-- earlier, which can be the shot before (its spawn position tells).
function BR.object(now, s, goid)
  local a, net = BR.active, BR.net
  if not BR.ok or now - a.at > BR.window or not still(s, goid, net) then return end
  log('[%.1f] breacher: charge object %s listed %.2f s after the press (the listing comes every 2 s): spawn position '
    .. '%s, rotation %s', T(now), tostring(goid), now - a.at, BR.cm(pos_of(wfield(s, goid, net, net.pos))),
    BR.quat(wfield(s, goid, net, net.rot)))
end
-- a new unit's first sample; false when there's none to be had this frame (it's tried again while it's listed)
function BR.follow(a, u, kind, now)
  local x, y, z
  if chef.unit_alive(u) then x, y, z = chef.unit_position(u) end
  if not x then return false end
  local p = { x, y, z, now - a.at }
  a.units[#a.units + 1] = { u = u, kind = kind, pts = { p }, last = p, rest = p, moved = now, born = now, next = 0 }
  a.seen = true
  return true
end
function BR.look(a, now)
  for _, kind in ipairs(BR.kinds) do
    for _, u in ipairs(units_of(kind) or {}) do
      if not a.old[u] then
        if #a.units < BR.max_units then
          if BR.follow(a, u, kind, now) then a.old[u] = true end
        elseif not a.full then
          a.full = true
          log('[%.1f] breacher: more than %d new units at once: the rest wait for a place', T(now), BR.max_units)
        end
      end
    end
  end
end
-- this frame's sample of a followed unit; true when it has ended
function BR.sample(a, f, now)
  if now < f.next then return false end
  local x, y, z
  if chef.unit_alive(f.u) then x, y, z = chef.unit_position(f.u) end
  if not x then return true end
  local p = { x, y, z, now - a.at }
  if dist(p, f.rest) >= BR.near then f.rest, f.moved = p, now end
  f.last = p
  if #f.pts < BR.max_pts then f.pts[#f.pts + 1] = p end
  if f.stopped or (now - f.moved >= BR.still and now - f.born >= BR.least) then
    f.stopped, f.next = true, now + BR.slow
  end
  return p[4] >= BR.till
end
-- Its first BR.fit_t s from the first sample, as a quadratic per axis by least squares, only while it was moving: a
-- charge stuck 0.2 s out has no flight in its later samples, nor in the one it stuck in, taken up to a frame after it
-- got there, nearly 2 m out of place. Nor has the first sample, which keeps t = 0 and gives no point: a round is first
-- seen where it spawned (in 0.5.1's log 200-250 m/s rockets, 0.2 m from the arc's start, where a frame's flight is
-- 3 m). With that point in, a true 100 m/s read 95 at 60 fps, 97 at 80, and g changed with the pitch, so it couldn't be
-- divided out. Its velocity at the first sample, g, and how many samples; nil under 3 of them.
function BR.fit(a, f)
  local first, stop = f.pts[1], f.moved - a.at
  local n, s1, s2, s3, s4 = 0, 0, 0, 0, 0
  local r = { { 0, 0, 0 }, { 0, 0, 0 }, { 0, 0, 0 } }                  -- (per axis: its sums, weighed by 1, t, t^2)
  for i = 2, #f.pts do
    local p = f.pts[i]
    local t = p[4] - first[4]
    if t > BR.fit_t or p[4] >= stop then break end
    local t2 = t * t
    n, s1, s2, s3, s4 = n + 1, s1 + t, s2 + t2, s3 + t * t2, s4 + t2 * t2
    for k = 1, 3 do
      local e, q = p[k] - first[k], r[k]
      q[1], q[2], q[3] = q[1] + e, q[2] + e * t, q[3] + e * t2
    end
  end
  if n < 3 then return nil, nil, n end
  -- (the three unknowns from the normal equations' inverse, by its cofactors)
  local c0, c1, c2 = s2 * s4 - s3 * s3, s2 * s3 - s1 * s4, s1 * s3 - s2 * s2
  local c3, c4, c5 = n * s4 - s2 * s2, s1 * s2 - n * s3, n * s2 - s1 * s1
  local det = n * c0 + s1 * c1 + s2 * c2
  local function speed(q) return (c1 * q[1] + c3 * q[2] + c4 * q[3]) / det end
  local z = r[3]
  return { speed(r[1]), speed(r[2]), speed(z) }, -2 * (c2 * z[1] + c4 * z[2] + c5 * z[3]) / det, n
end
-- the fit against the click: above is by elevation, right by heading, as in launch_line; the crosshair line runs from
-- where it was first seen to the crosshair point
function BR.launch(a, v, g, n, first)
  local up, fx, fy, fz = atan2(v[3], sqrt(v[1] * v[1] + v[2] * v[2])), view(a.c)
  local over = 'no crosshair point'
  if a.x then
    local ex, ey, ez = a.x[1] - first[1], a.x[2] - first[2], a.x[3] - first[3]
    over = fmt('%.2f above the crosshair line', math.deg(up - atan2(ez, sqrt(ex * ex + ey * ey))))
  end
  return fmt('v0 %.1f m/s, %.2f deg above the view (%s), %.2f deg right, g %.2f, %d samples',
    sqrt(v[1] * v[1] + v[2] * v[2] + v[3] * v[3]), math.deg(up - atan2(fz, sqrt(fx * fx + fy * fy))), over,
    -math.deg(atan2(fx * v[2] - fy * v[1], fx * v[1] + fy * v[2])), g, n)
end
-- its one line, and the debug line of its first samples
function BR.finish(a, f, now)
  local first, last, stop = f.pts[1], f.last, f.moved - a.at
  local stuck = last[4] - stop >= BR.still
  local v, g, n = BR.fit(a, f)
  log('[%.1f] breacher: %s first seen %.2f s after the press, %s, %.2f m from the arc; %s; %s %s after %.2f s', T(now),
    f.kind, first[4], a.node and fmt('%.2f m from the missile node', dist(first, a.node)) or 'no missile node',
    miss(a.pts, first) or -1, v and BR.launch(a, v, g, n, first) or fmt('no fit (%d samples moving)', n),
    stuck and 'stuck at' or 'last seen at', BR.cm(last), stuck and stop or last[4])
  if cfg.debug then
    local parts = {}
    for i = 1, min(BR.shown, #f.pts) do
      local p = f.pts[i]
      parts[i] = fmt('%.3f %.2f %.2f %.2f', p[4], p[1], p[2], p[3])
    end
    debug('[%.1f] breacher: %s samples (s after the press, x y z), the first %d of %d, the last at %.2f s: %s', T(now),
      f.kind, #parts, #f.pts, last[4], table.concat(parts, ', '))
  end
end
-- each frame: the units followed, then for BR.window s what's new (the click's own frame has just listed them)
function BR.step(now)
  local a = BR.active
  if not a or now <= a.at then return end
  for i = #a.units, 1, -1 do
    local f = a.units[i]
    if BR.sample(a, f, now) then
      table.remove(a.units, i)
      BR.finish(a, f, now)
    end
  end
  if now - a.at <= BR.window then
    BR.look(a, now)
  elseif #a.units == 0 then
    BR.active = nil
    if not a.seen then
      log('[%.1f] breacher: no charge unit seen in %d s (kinds watched: %s)', T(now), BR.window,
        table.concat(BR.kinds, ', '))
    end
  end
end
-- the units of the kinds in use: new ones are matched to a waiting shot; every one is marked seen
local function watch_kinds(now)
  local kinds = { [ROUND] = true }
  for _, s in ipairs(SH.pending) do local k = kind_of(s.w) if k then kinds[k] = true end end
  for _, f in pairs(SH.follow) do kinds[f.kind] = true end
  local here = {}
  for kind in pairs(kinds) do
    local seen = SH.seen[kind]
    if not seen then seen = setmetatable({}, { __mode = 'k' }) SH.seen[kind] = seen end
    local list = units_of(kind) or {}
    for i = 1, #list do
      local u = list[i]
      here[u] = true
      if not seen[u] then
        seen[u] = true
        local x, y, z = chef.unit_position(u)
        if x then
          -- (the newest click first: of rapid clicks, a round just fired belongs to the last)
          for i = #SH.pending, 1, -1 do
            local s = SH.pending[i]
            if not s.found and kind_of(s.w) == kind and now - s.at <= WAIT then
              local d = miss(s.pts, { x, y, z }, 60)
              if d and d < NEAR_PATH then follow(u, kind, s, { x, y, z, now }, now) break end
            end
          end
          if kind == ROUND then BOMB.add(u, x, y, z, now) end
        end
      end
    end
  end
  return here
end
local function track(now)
  local here = watch_kinds(now)
  for u, f in pairs(SH.follow) do
    local x, y, z
    if here[u] and chef.unit_alive(u) then x, y, z = chef.unit_position(u) end
    if x then
      local p = { x, y, z, now }
      local step = dist(p, f.last)
      if step > 0.05 then f.moved_at, f.step = now, step end
      f.last, f.t_last = p, now
      if #f.track < 600 then f.track[#f.track + 1] = p end
      if not f.launched and #f.track >= 4 and now - f.track[1][4] >= LAUNCH_T then launch_line(f, now) end
      if now - f.moved_at >= STOPPED and #f.track > 3 then
        f.stuck = true
        landed(f, now)
        SH.follow[u] = nil
      end
    else
      landed(f, now)
      SH.follow[u] = nil
    end
  end
  for i = #SH.pending, 1, -1 do
    local s = SH.pending[i]
    if s.found then
      table.remove(SH.pending, i)
    elseif now - s.at > WAIT then
      debug('[%.1f] shot %d (%s): %s', T(now), s.n, s.weapon, kind_of(s.w) and 'no projectile seen (not fired?)'
        or 'its projectile kind isn\'t known: not followed')
      table.remove(SH.pending, i)
    end
  end
  BOMB.step(now, here)
  BR.step(now)
end
-- Your throws, measured, for the grenades: their numbers per grenade are the game's, the speed and lift all of them
-- share only a throw can tell, and nobody should have to reload 20 missions for that. So it runs in normal play. Log
-- only. A throw is coming while your hand pose is one of TH.poses or G is down, and TH.linger s after (a quick tap
-- shows no pose until it's gone): then the grenade kinds are listed, TH.per_frame a frame, until one in your hand
-- (TH.hand m) says which one this mission's is, and only that kind after. Listing them all the time would be 24 engine
-- calls a frame for nothing. A new unit within TH.near m of you is followed: every frame for TH.fast s from its leaving
-- the hand (TH.release m/s), each TH.every s after, TH.till s at most, until it's gone. Its line: BR.fit's speed and
-- gravity from its first 0.4 s, where it left and how long it lasted; the samples go on a debug line, as drag and first
-- contact are worked out offline. Nothing's asked of a unit when a new world ends it. live: the units followed; seen:
-- units of these kinds already looked at; mine: the kind. The grenade in your hand gets the arc, ring and circle, right
-- mouse or not, from the frame the mod sees it, all 77 throws before they left, the mission's first too. kinds: the
-- unit's id and name (the wiki's), then d, the game's throw distance for its class, fuse s (none: it goes off when it
-- hits, or sticks), cook false (armed on the throw: your hold is no part of its fuse), solid and faint m: the game's
-- inner and outer radius, as WEAPONS's (the cloud's and the fire's too, HUD+'s two rings; Smoke and Smokescreen one, as
-- its second adds only a heavier fill). Nothing for the seekers (they steer themselves) and what no blast has. The
-- Urchin (1.2.4 b3, the user's ask): no damage, but it stuns within the wiki's inner 2 m and outer 4 m
-- (helldivers.wiki.gg/wiki/G-109_Urchin); it sticks where it lands and its 2.9 s fuse starts on the throw, then 4
-- pulses, so no fuse here: the arc runs to where it sticks, no countdown. Its 6 clean throws on 2026-11-03 (pose 42)
-- fly as d 20 at TH.lift: the arc from where each left the hand misses a median 0.23 m at its last sample in flight
-- (analysis/tbm-1.2.3-2026-11-03/tools/urchin_replay.py; 5.3 deg, a free fit's, sat 0.1-0.3 m high on all six). The
-- Stun and the throwing knife (1.2.4, the user's ask). 21 Stun throws on 2026-11-03 flew as d 20 (22.4 m/s
-- bare, lift 4.5-4.8 deg) and it cooks: hold plus flight a constant 2.88 s, less the ~1.05 s any grenade's unit sits
-- after its burst, so fuse 1.8; its circles the wiki's reach, inner 1 m and outer 10 m, and its fuse 1.8 s too
-- (helldivers.wiki.gg/wiki/Stun_Grenade; 1.2.4's first build drew none "for lack of data", the user: look it up). The
-- knife as HUDdle and NarrowHUD throw it, a standard grenade's d 20, an arc and a ring; never logged here.
-- arc: an arc and a ring, as a ball's, no circle: the things players lob, the mines and the shield (the user: "no
-- radius"). Test2 threw them as grenades from the grenade's hand at 6.5 deg: the Melta landed a median 2.4 m short of
-- its arc (3.8 at worst, 14 Servo throws), the Shield 1.9 m (3.7, 7 bare throws). They leave the hand lower and
-- flatter, so each has its own: d (the Melta's speed is d 4 to the cm, 10.0 m/s bare), lift over the view, and hand,
-- where it leaves the hand as TH.start's numbers (a cos - b sin ahead, c - d sin right, e + f sin + g cos over your
-- feet), fitted on the logged throws (analysis/tbm-1.2.0-test2-2026-11-02/tools/lob_*.py): replayed from your feet,
-- Melta median 0.30 m, worst 1.5; Shield 0.24, worst 1.0. Caltrops: 9 throws with no aim line (thin, test1's), on the
-- Shield's lift and d, from where it left: a median 0.4 m long, 3.0 at worst; the Lure Mine was never logged and goes
-- as the Melta.
-- Speed: sqrt(18 x (0.1 + (d - 0.1) x p)), the game's, p 1.4, a step: 1.8 moving along the throw, 1.2 against it (39
-- HE: 22.45, 25.39, 20.76 m/s; Giga 16.6, 15.4; your velocity itself isn't added: 4 strafes flew 0-1 deg off the view).
-- The step is the game's own rule (HUD+'s source, and HD2Runtime agrees): moving at all, the sign of your velocity .
-- the throw's way, both 3-D: no cone, no keys, so a strafe steps by the slope you're on (TH.step_of). Moving: over
-- step_v for step_wait s, till under step_off (TH.pace), on your speed of the last 0.1 s: a quarter second's mean read
-- a stop late. It needs about 1.4 m/s (none under 1.26; walking backward is 1.5). Over the land, not 3-D as the game's
-- is: that's your mover's velocity, which your feet aren't, and with their z in it the 45 throws lose T 504.5 (a ball
-- coming off a rock, no step) for nothing: T 600.0 (p 1.8) moved 0.14 m in its last 0.25 s, under any floor. 0.6
-- stepped at 1 m/s from a quarter second of your feet: every tap of a key threw the oval 5-9 m out and back, a third of
-- the half-seconds you held one: so the wait, and the arc eases over TH.ease s. Right on 41-42 of those 45 at 65-80 fps
-- (34 by the cone this replaced). A throw in the first or last third of a second of a walk is still off: the ease. x
-- armour (armour: Servo-Assisted 1.3, measured 21.6 and 20.0 on the Giga; Desert Stormer 1.2, game data). It flies
-- along the view, lift over it (4.6 deg on 22 HE, 5 on 17 Giga), no drag, plain gravity (four flights of 41-68 m within
-- 4 cm), from where TH.start says. Replayed on 21 + 9 flights from the arc's own start: median miss 0.33 and 0.49 m.
-- Its clock starts with the throw: a quick throw's goes off 3.6 s after the pose first reads for HE's 3.5, so a cooked
-- one shows a shorter arc, fuse - early s, ending as HUD+'s did at the end of the flight, in the air too. (1.2.6
-- build 5: early 0.05 -> 0. The fuse analysis of 2026-11-05, 221 fused throws from all the logs: the burst (the grenade
-- stops dead, then its unit goes 1.009 s later) comes the wiki fuse + 0.006 s after the game's throw flag rises, every
-- kind, cook and device; so 0.05 put the burst ring ~1.1 m short of it in the air: replayed, 1.10 -> 0.07 m. The
-- user's "flies past the oval" is mostly the roll after touchdown with fuse left, 2-4 m: not drawn, a later look.)
-- A grenade equipped and only carried burns nothing (1.2.4: the user's clip "fuse issue" and its log, 2026-11-03: Gas
-- carried 11, 17, 23 s each went 3.5 s after it left, as a tap does; the fuse starts at the press that starts the
-- throw, ~0.4 s before it leaves; cooked, 1.9-2.4). Till 1.2.3 the clock ran from the pose, so a carried one's arc
-- shrank into your hand. Now each unit's own cook (TH.cook_of): from the game's own throw flag rising (any key, any
-- device: 1.2.4's
-- first build went by G and the left button, and saw no cook of a quick throw on middle mouse or a pad), or, where
-- that flag can't be read, G going down (a quick throw: TH.tap s before it showed or after, held or a tap) or the left
-- button after it showed (equipped: its throw). None seen: no countdown, the whole fuse. A bounce isn't known: they
-- stop a median 2.5 m from first contact, 12 m at worst downhill. since: when the pose first read (the throw line's
-- "held"); g, l: G and the left button down last frame, g_at, l_at: when each last went down; th, th_at, th_out,
-- th_took: the throw flag (TH.keys, TH.cook_of); p: the eased step; b, h: this frame's flight and what's shown. flags:
-- the Helldiver's flags words last logged while a grenade's in hand or the map's up (Debug, flag_cap lines a mission).
-- The stratagem ball (TH.ball, F9's strat): pose 40 and its unit
-- (it's there 2-10 s before the throw) in a box round your feet, as pose 40 alone flashes on any key tap (49 of 161
-- windows, no ball). How far from the hand it sits isn't known: said on its line. Thrown as any grenade of d 20 (the
-- lift, the step, armour), with linear damping, damp per s, the only thrown thing that has any (rms 1.2 cm against 59
-- cm with none, 15 Servo-Assisted throws; every other kind fits 0.00-0.01). 13 flights over 8 m land a median 0.12 m
-- off, 0.39 at worst, from where the flight started, 0.18 and 0.90 from TH.start. 0.6.1's 20.9 m/s at 8 deg (1.69 and
-- 9.0) only looked right on Servo walking forward. Thin: no bare or Desert Stormer ball yet; the old bare clock, 20.0
-- +- 0.8, about fits. An arc and a ring, no circle: the game's objects don't say which stratagem it is till it's landed
-- (the user's own typed keys would). C4 (TH.c4, F9's nades): unproven: nobody here has it, so no throw of it was ever
-- logged. An arc alone, no ring, no circle. The speed, the armour's 1.3 and 1.2 and the arm's swing are what Stratagem
-- and C4 Trajectory measured (test.26-28), its mode read as that mod and NarrowHUD by luka189 read it; the lift, the
-- start and the run step are grenades' own, no damping, and it sticks. Kept apart from TH.kinds, like the ball, so it
-- never sets TH.mine, and never followed: the charge is no unit till it flies and the detonator never leaves your hand.
-- The pose can't tell it from a Giga or Thermite, so each gate has to hold, every frame (TH.c4_on): pose 42, right
-- mouse held (left alone throws at once), a detonator's unit within reach m of your hand (an estimate), no grenade in
-- your hand and no Giga's unit by it, the C4 you carry in deploy mode, and rearm s since a throw (the arc came back
-- from the arm still swinging). at: when left last went down in its pose; f: this aim's stand-in for a grenade.
local TH_MINE = { lift = math.rad(3.5), hand = { 1.45, 0.25, 0.74, 0, 1.07, 1.55, 0 } }    -- (Melta, Lure Mine)
local TH_TOSS = { lift = math.rad(5.8), hand = { 0.76, 0.97, 0.45, 0.30, 0.86, 0.91, 0 } }  -- (Shield, Caltrops)
local TH = { kinds = { { '6b11fc757618c57e', 'HE', d = 20, fuse = 3.5, solid = 2.5, faint = 7 },
                       { '4ce9eab785a79b7b', 'Frag', d = 20, fuse = 2.4, solid = 4, faint = 10 },
                       { '075b19b068fb1045', 'Pineapple', d = 20, fuse = 2.4, solid = 4, faint = 10 },
                       { '14368dc8784220b0', 'Dynamite', d = 20, fuse = 5, fuse_set = true, solid = 6, faint = 12 },
                       { '7686544f539bb9b7', 'Impact', d = 20, solid = 2.5, faint = 7 },
                       { '46333fc9e3d4bd34', 'Giga', d = 11, solid = 2, faint = 12 },
                       { '0416984f4922757b', 'Gas', d = 20, fuse = 2.9, solid = 2, faint = 7 },
                       { '5de8fd02a05b4b0a', 'Smoke', d = 20, fuse = 2.4, faint = 8 },
                       { 'dab81b0d80b511c7', 'Smokescreen', d = 20, faint = 5 },
                       { '04653ab33f3ffb44', 'Incendiary', d = 20, fuse = 2.9, solid = 1, faint = 7 },
                       { 'eb725c39fc38b87c', 'Incendiary Impact', d = 20, solid = 1, faint = 7 },
                       { '5c14f27759dd3be0', 'Immolation', d = 20, solid = 4, faint = 10 },
                       { 'c5c05fcb5747c799', 'Thermite', d = 20, solid = 1.5, faint = 2.5 },
                       { '03f31caf3a7d8f4e', 'Pyrotech', d = 20, fuse = 2.9, cook = false, solid = 2.5, faint = 5 },
                       { '2d398d1ec35e0838', 'Seeker' }, { '8e325c933e55bf62', 'AT Seeker' },
                       { 'a20683199dfc19e8', 'Lure Mine', d = 4, arc = true, lift = TH_MINE.lift,
                         hand = TH_MINE.hand },
                       { 'ee4c107b941ab7f4', 'Melta', d = 4, arc = true, lift = TH_MINE.lift, hand = TH_MINE.hand },
                       { 'db922a7afc42894b', 'Arc', d = 20, fuse = 3, cook = false, solid = 1, faint = 10 },
                       { '2968deba6d6c2f09', 'Caltrops', d = 3.7, arc = true, lift = TH_TOSS.lift,
                         hand = { 0.76, 0.97, 0.45, 0.30, 0.85, 0.97, 0 } },
                       { '0080869506299773', 'Stun', d = 20, fuse = 1.8, solid = 1, faint = 10 },
                       { '3fa94f58f596bc0b', 'Urchin', d = 20, solid = 2, faint = 4 },
                       { 'f7b35a9c5ae340b6', 'Knife', d = 20, arc = true, ground = true },
                       { '1b9ac59697006337', 'Shield', d = 3.7, arc = true, lift = TH_TOSS.lift,
                         hand = TH_TOSS.hand } },
             i = 0, per_frame = 3, poses = { [40] = true, [41] = true, [42] = true }, linger = 1.5, wait = 0, hand = 1,
             near = 8, release = 8, gone = 1.5, fast = 3.5, every = 0.1, till = 8, max_pts = 300, shown = 36, live = {},
             jump = 0.5, jump_in = 0.4, seen = setmetatable({}, { __mode = 'k' }), mine = nil, since = nil, p = 1.4,
             ease = 0.3, step_v = 1.4, step_off = 1.3, step_wait = 0.1, step_hold = 0.02, moving = false, move_at = nil,
             want = 1.4, shown_f = nil, tap = 0.6, g = false, l = false, g_at = nil, l_at = nil, flags = nil,
             flag_n = 0, flag_cap = 600, cooks = {}, cook_by = {}, th = nil, th_at = nil, th_out = false,
             th_took = nil, th_lead = 0.5, th_late = 2, no_bit = 0, no_bit_max = 3, bit_off = false, flew_min = 0.5,
             lift = math.rad(4.7), early = 0, range = 100, b = nil, h = nil, pitch_max = math.rad(50),
             ball = { '16f397ca5f51f271', 'Stratagem ball', ball = true, pose = 40, d = 20, damp = 0.15 },
             c4 = { '51f50d6321f52f3d', 'C4', c4 = true, pose = 42, d = 20, id = '6b2c3bed', reach = 0.3, rearm = 0.8,
                    giga = '46333fc9e3d4bd34', solid = 3, faint = 7, at = nil, f = nil },
             box = { 1.5, -0.5, 2.5 }, backs = { 0.5, 0.25, 0.1, 0 },
             armour = { dae4a744 = 1.3, f2b7d3f5 = 1.3, ['3c3ebaf0'] = 1.3, ['537e8e45'] = 1.3, ['14209e3a'] = 1.3,
                        ['7346edc6'] = 1.3, ['0b5cd386'] = 1.3, c60c706d = 1.2, ['4a545f06'] = 1.2,
                        ['0ade6719'] = 1.2 } }
function TH.speed(d, p) return sqrt(18 * (0.1 + (d - 0.1) * p)) end

-- Each weapon's and throwable's own switches (1.2.5, the user's per-weapon menu): its arc, its landing oval and its
-- blast circles (and the paint along its arc with them), each on till a player turns it off. F9 shows them as two of
-- Chef 1.5.1's folds at its very bottom, Weapon options and Grenade options (M.menu_items): each item under its name as
-- the wiki has it (helldivers.wiki.gg, 2026-11-04), in order of that name, its numbers as numbers. F9's rows for all of
-- them (Weapon arcs, Landing oval, Weapon blast circles, Grenade and mine arcs) still rule: what's drawn needs both.
-- Each item: its key (its rows' ids: per.<key>.arc, .oval, .circle), its name; a weapon's network type (id: a second
-- type of it, like, shares its switches), a throwable's unit (kind). C4's arc is TH.c4's, under its weapon's name, and
-- it has nothing else; a throwable has a circle only if it has a blast. A stratagem ball has F9's own row and none of
-- these (show(): all on). parts: how many of PER.parts it has, set below; per: its switches, on its WEAPONS entry and
-- its TH.kinds one too, where show() finds them.
local PER = {}
PER.parts = { { 'arc', 'Arc', 'Its flight line, for this one alone.' },
              { 'oval', 'Landing oval', 'The oval where it lands, for this one alone.' },
              { 'circle', 'Blast circle', 'Its blast circles where it lands, for this one alone.' } }
PER.weapons = {
  { 'onetwo', 'AR/GL-21 One-Two', id = '3244dc49' },
  { 'c4', 'B/MD C4 Pack', id = '6b2c3bed', c4 = true },
  { 'cb9', 'CB-9 Exploding Crossbow', id = 'eb38d34e' },
  { 'r36', 'R-36 Eruptor', id = '15ae0889' },
  { 'battlement', 'E/GL-21 Grenadier Battlement', id = '17db8107' },
  { 'eat17', 'EAT-17 Expendable Anti-Tank', id = '6ec2a850' },
  { 'eat411', 'EAT-411 Leveller', id = 'c0ff5282' },
  { 'eat700', 'EAT-700 Expendable Napalm', id = 'd724a2f9' },
  { 'gl15', 'GL-15 Evictor', id = '17b02218' },
  { 'gl21', 'GL-21 Grenade Launcher', id = '8c0aee6e' },
  { 'gl28', 'GL-28 Belt-Fed Grenade Launcher', id = '6b47e064' },
  { 'gl52', 'GL-52 De-Escalator', id = 'e1f10066' },
  { 'gp20', 'GP-20 Ultimatum', id = '36fcbd00' },
  { 'gp31', 'GP-31 Grenade Pistol', id = '362577f7' },
  { 'gr8', 'GR-8 Recoilless Rifle', id = 'b2bfd847' },
  { 'mls4x', 'MLS-4X Commando', id = '3d538455' },
  { 'p34', 'P-34 Breacher', id = 'f94a73b3' },
  { 'plas45', 'PLAS-45 Epoch', id = '314a1bf5' },
  { 'rl77', 'RL-77 Airburst Rocket Launcher', id = '8a3c6fee' },
  { 's11', 'S-11 Speargun', id = '2df95dfe' },
  { 'sg8p', 'SG-8P Punisher Plasma', id = '303d2220' } }
PER.nades = {
  { 'g3', 'G-3 Smoke', kind = '5de8fd02a05b4b0a' },
  { 'g4', 'G-4 Gas', kind = '0416984f4922757b' },
  { 'g6', 'G-6 Frag', kind = '4ce9eab785a79b7b' },
  { 'g7', 'G-7 Pineapple', kind = '075b19b068fb1045' },
  { 'g8', 'G-8 Immolation', kind = '5c14f27759dd3be0' },
  { 'g10', 'G-10 Incendiary', kind = '04653ab33f3ffb44' },
  { 'g11', 'G-11 Caltrops', kind = '2968deba6d6c2f09' },
  { 'g12', 'G-12 High Explosive', kind = '6b11fc757618c57e' },
  { 'g13', 'G-13 Incendiary Impact', kind = 'eb725c39fc38b87c' },
  { 'g16', 'G-16 Impact', kind = '7686544f539bb9b7' },
  { 'g23', 'G-23 Stun', kind = '0080869506299773' },
  { 'g31', 'G-31 Arc', kind = 'db922a7afc42894b' },
  { 'g48', 'G-48 Giga Grenade', kind = '46333fc9e3d4bd34' },
  { 'g89', 'G-89 Smokescreen', kind = 'dab81b0d80b511c7' },
  { 'g109', 'G-109 Urchin', kind = '3fa94f58f596bc0b' },
  { 'g123', 'G-123 Thermite', kind = 'c5c05fcb5747c799' },
  { 'g142', 'G-142 Pyrotech', kind = '03f31caf3a7d8f4e' },
  { 'g40k', 'G/40-K Melta Mine', kind = 'ee4c107b941ab7f4' },
  { 'gsh39', 'G/SH-39 Shield', kind = '1b9ac59697006337' },
  { 'k2', 'K-2 Throwing Knife', kind = 'f7b35a9c5ae340b6' },
  { 'ted63', 'TED-63 Dynamite', kind = '14368dc8784220b0' },
  { 'tm1', 'TM-1 Lure Mine', kind = 'a20683199dfc19e8' } }
function PER.none() end
do
  local kinds = {}
  for _, k in ipairs(TH.kinds) do kinds[k[1]] = k end
  for _, it in ipairs(PER.weapons) do
    it.per, it.parts = { arc = true, oval = true, circle = true }, it.c4 and 1 or 3
    for _, w in ipairs(WEAPONS) do
      if (w.like or w.id) == it.id then w.per = it.per end
    end
    if it.id == TH.c4.id then TH.c4.per = it.per end
  end
  for _, it in ipairs(PER.nades) do
    local k = kinds[it.kind]
    it.per = { arc = true, oval = true, circle = true }
    it.parts = k and (k.faint and 3 or 2) or 0
    if k then k.per = it.per end
  end
end
-- each frame: are you moving, as far as a throw goes?
function TH.pace(now)
  local sp = VEL.speed_at(now) or 0
  if TH.moving then
    if sp < TH.step_off then TH.moving, TH.move_at = false, nil end
  elseif sp < TH.step_v then
    TH.move_at = nil
  else
    TH.move_at = TH.move_at or now
    if now - TH.move_at >= TH.step_wait then TH.moving = true end
  end
end
-- p of a throw along dx, dy, dz (a unit vector), moving at velocity v (nil: not known): the sign of v . d, the game's
-- rule. Dead square (under TH.step_hold of your speed) the sign is your feet's noise, so a side you have stays, and
-- with none yet it's the sign
function TH.step_of(v, dx, dy, dz)
  local sp = v and sqrt(v[1] * v[1] + v[2] * v[2] + v[3] * v[3]) or 0
  if not TH.moving or sp < 1e-6 then
    TH.want = 1.4
    return 1.4
  end
  local dot = v[1] * dx + v[2] * dy + v[3] * dz
  if TH.want == 1.4 or abs(dot) >= TH.step_hold * sp then TH.want = dot > 0 and 1.8 or dot < 0 and 1.2 or 1.4 end
  return TH.want
end
-- Where it leaves your hand, at the view's pitch: ahead m along the view, right m aside, over m over your feet.
-- Measured on 12 throws at rest, pitch -11 to 15, and it held on 14 older ones to pitch 49 (a median 7 cm), not at 70:
-- 0.6's guess, a metre ahead, was 0.32 m out at the arc's start, and its landings 0.33 m out to these 0.16. Past
-- pitch_max: as at pitch_max. A lobbed thing's own hand (its kind's `hand`, the same seven numbers) where it has one.
-- (1.2.6 build 7) Crouched or lying down, the start comes down with your hand: by how far your hand, as you hold it, is
-- under TH.crouch m over your feet. A Nexus report (the arc drawn high lying down or crouched); the user's session of
-- 2026-11-05 (medians, your hand as you hold it / where it really left / where the arc started): standing 1.42 / 2.17 /
-- 2.20, crouched 0.74 / 1.74 / 2.25, lying down 0.15-0.30 / 1.06-1.20 / 2.1-2.3; with this, HE's within ~0.1 m. A
-- stratagem ball lying down still starts ~0.5 m high (-0.01 / 0.48), against 1.7 before. Standing holds read 1.28-1.42.
TH.crouch = 1.17
function TH.start(pitch, hand)
  local p = max(-TH.pitch_max, min(TH.pitch_max, pitch))
  local sp, cp = math.sin(p), math.cos(p)
  if hand then
    return hand[1] * cp - hand[2] * sp, hand[3] - hand[4] * sp, hand[5] + hand[6] * sp + hand[7] * cp
  end
  return 0.76 * cp - 0.97 * sp, 0.45 - 0.30 * sp, 1.16 + 0.76 * sp + 0.97 * cp
end
-- the grenade or the ball in your hand, not thrown yet, that this mod draws for
function TH.held()
  if not (TH.poses[WEAP.last_pose] and ME.x) then return nil end
  for i = #TH.live, 1, -1 do
    local f = TH.live[i]
    if f.hand and not f.out then
      if f.k.ball then
        if cfg.strat then return f end
      elseif cfg.nades and (f.k.faint or f.k.arc) then
        return f
      end
    end
  end
  return nil
end
-- What a release turned on, for the next analysis, as the feet track can't say why 2 forward throws at 2 m/s didn't
-- step, and 4 at a standstill did, which smells of keys: your speed just before, the keys down, where you looked, your
-- feet then (the line's other feet are the flight's end)
function TH.note(now, c)
  local sp, keys = {}, {}
  for i, back in ipairs(TH.backs) do
    local v = VEL.speed_at(now - back)
    sp[i] = v and fmt('%.1f', v) or '?'
  end
  if chef.key_down then
    for _, k in ipairs({ 'w', 'a', 's', 'd' }) do
      if chef.key_down(k) == true then keys[#keys + 1] = k end
    end
  end
  if chef.mouse_down('right') == true then keys[#keys + 1] = 'aiming' end
  return fmt('; your speed %s m/s (0.5, 0.25, 0.1 s before and at it), keys %s, view heading %.1f deg, feet %s',
    table.concat(sp, ' '), #keys > 0 and table.concat(keys, ' ') or 'none', math.deg(atan2(c.fy, c.fx)),
    ME.z and fmt('%.2f', ME.z) or 'none')
end
function TH.coming(now)
  if TH.poses[WEAP.last_pose] or (chef.key_down and chef.key_down('g') == true) then TH.wait = now + TH.linger end
  return now < TH.wait
end
-- each frame: G and the left button down, and when each last went down; the game's throw flag (AIMF.throw), when it
-- last rose from clear (th_at) and whether that throw's release digit has shown since (th_out). A frame it isn't read
-- changes neither: th is the last read, nil till the first (a cook's start: TH.cook_of)
function TH.keys(now, left)
  local g = chef.key_down ~= nil and chef.key_down('g') == true
  if g and not TH.g then TH.g_at = now end
  if left and not TH.l then TH.l_at = now end
  TH.g, TH.l = g, left == true
  local th = AIMF.throw
  if th == nil then return end
  if th and TH.th ~= true then TH.th_at, TH.th_out = now, false end
  if th and AIMF.release then TH.th_out = true end
  TH.th = th
end
-- The game's throw flag believed: read this mission, and neither check below has dropped it
function TH.by_game() return TH.th ~= nil and not TH.bit_off end
-- (said once: the flag dropped for the rest of the mission)
function TH.drop_bit(now, why)
  TH.bit_off = true
  log('[%.1f] throw: %s: not the game\'s throw flag in this game version, so grenade fuses go by G and the left '
    .. 'button for the rest of this mission', T(now), why)
end
-- when the throw of the grenade in your hand (f) started, the fuse burning since; nil: no throw started that this mod
-- can see, so no countdown. Called each frame it's drawn, and only then. Kept by unit (TH.cooks) till it's gone:
-- letting go doesn't put the fuse back, and a grenade listed anew (held past TH.till, a pose dip) keeps its cook.
-- f.drawn: the last frame it was drawn; f.l_was: the left button then.
-- By the game (TH.by_game): from when its throw flag rose, any key, any device (1.2.4's first build went by keys, and
-- saw no cook of the user's quick throws on middle mouse and the pad's RB). The rise has to be this grenade's: the flag
-- up now, no release digit seen since it rose (the last throw's tail: the next equipped grenade is in your hand before
-- it clears), not taken by another grenade, and rising no more than TH.th_lead s before this one was listed (the
-- mission's first throw: its kind is looked for 3 kinds a frame, so the flag can rise first). Replayed on the user's
-- logs, the cook from the flag's rise put 49 of 52 bursts within 0.05 s (the 3 others two grenades' lines mixed up).
-- Two checks of it, each dropping it for the mission (a game update can move the bit): a cook still in your hand
-- TH.th_late s past its fuse (it would have gone off), here; TH.no_bit_max throws in a row drawn with the flags read
-- and the flag never up, TH.finish. f.read, f.bit: the flags read, the flag up, on a frame it was drawn.
-- Else, keys, as 1.2.4's first build: G (a quick throw): held, or a tap let go within TH.tap s (so at most that long
-- before the grenade showed); its fuse starts with the wind-up, a moment after the key, about when the throw pose first
-- reads (0.5.4: 39 HE went off 3.60 s after it; 1.2.3's clock), so from there, or from G for a grenade already up when
-- G went down. The left button (an equipped grenade's throw): a press seen on a frame this grenade was drawn, not one
-- held into its first drawn frame (a rifle's burst, a click on the map: the review's)
function TH.cook_of(f, now)
  if f.drawn ~= S.frame - 1 then f.l_was = TH.l end
  f.drawn = S.frame
  local l_edge = TH.l and not f.l_was
  f.l_was = TH.l
  -- (seated in a vehicle, whether the game raises the throw flag isn't known: the first build stopped reading the
  -- flags once its aim check had dropped them, so the tank's "unchanged" words were frozen ones (the review's). There,
  -- the flag if it rises, G and the left button too, and those throws never count toward dropping it. Not with the map
  -- up (TH.map): a click or G there is the map's, no throw; since 1.2.4 b3 a grenade draws there, so it's asked there)
  local game, seated = TH.by_game(), AIMF.seat == true
  local keys = (not game or seated) and not TH.map
  if game and AIMF.throw ~= nil and not seated then
    f.read = true
    if AIMF.throw then f.bit = true end
  end
  -- (not for a fuse the player sets: Dynamite's 5, 15 or 60 s, drawn at 5. Held 7 s on a longer one, it's still a real
  -- cook: the review's find, the user's world 13 T 456.5-463.6)
  if f.cook ~= nil and f.cook_by == 'the game\'s throw flag' and game and not f.k.fuse_set
     and now - f.cook > f.k.fuse + TH.th_late then
    TH.drop_bit(now, fmt('the game\'s throw flag read set %.1f s ago, and the %s is still in your hand', now - f.cook,
      f.k[2]))
    f.cook, f.cook_by, TH.cooks[f.u], TH.cook_by[f.u] = nil, nil, nil, nil
    game = false
  end
  if f.cook == nil then
    if game and AIMF.throw and not TH.th_out and TH.th_at and TH.th_took ~= TH.th_at
       and TH.th_at >= f.born - TH.th_lead then
      f.cook, f.cook_by, TH.th_took = TH.th_at, 'the game\'s throw flag', TH.th_at
    elseif keys and TH.g_at and (TH.g or now - TH.g_at <= TH.tap) then
      local since = TH.since or (TH.poses[WEAP.last_pose] and now) or TH.g_at
      f.cook, f.cook_by = max(TH.g_at, since), 'G'
    elseif keys and l_edge then
      f.cook, f.cook_by = now, 'the left button'
    end
    if f.cook then
      TH.cooks[f.u], TH.cook_by[f.u] = f.cook, f.cook_by
      debug('[%.1f] throw: the %s cooking since %s, %.2f s ago', T(now), f.k[2],
        f.cook_by == 'the game\'s throw flag' and 'the game\'s throw flag rose' or (f.cook_by .. ' went down'),
        now - f.cook)
    end
  end
  return f.cook
end
-- (Debug) your Helldiver's flags words as they change while a grenade's in your hand, the map's up, you're seated in a
-- vehicle or right mouse is held, and a second after: the game's word on a throw was found so (word 1, AIMF), and on a
-- vehicle's seat; one on the map would let the Map key row go, and the seats' (the driver's, gunners', passengers')
-- are the next test's. held: a grenade's in your hand this frame; map: the map's up (MAPK); seated, right: as named
function TH.flag_note(now, held, map, seated, right)
  if not cfg.debug or TH.flag_n >= TH.flag_cap then return end
  if held or map or seated or right then
    TH.flag_until = now + 1
    TH.flag_why = map and 'the map up' or held and 'a grenade in hand' or seated and 'seated' or 'right mouse held'
  end
  if now > (TH.flag_until or 0) then return end
  local w = AIMF.words
  if not w or w == TH.flags then return end
  TH.flags, TH.flag_n = w, TH.flag_n + 1
  debug('[%.1f] flags, %s: %s; G %s, left button %s', T(now), TH.flag_why, w, TH.g and 'down' or 'up',
    TH.l and 'down' or 'up')
end
-- is x, y, z in the box round your feet a ball in your hand sits in?
function TH.in_box(x, y, z)
  if not ME.x then return false end
  local b, up = TH.box, z - ME.z
  return (x - ME.x) ^ 2 + (y - ME.y) ^ 2 <= b[1] * b[1] and up >= b[2] and up <= b[3]
end
function TH.list(k, now)
  local at = hand() or (ME.x and { ME.x, ME.y, ME.z }) or nil
  for _, u in ipairs(units_of(k[1]) or {}) do
    if not TH.seen[u] then
      TH.seen[u] = true
      local x, y, z
      if chef.unit_alive(u) then x, y, z = chef.unit_position(u) end
      local d = x and at and dist({ x, y, z }, at)
      if k.ball then
        -- (one that isn't by you yet may be: a teammate's, or yours on its way to your hand: asked again)
        if x and TH.in_box(x, y, z) then
          TH.live[#TH.live + 1] = { u = u, k = k, born = now, last = { x, y, z, now }, pts = nil,
                                    pose = WEAP.last_pose, next = 0, hand = true, hand_d = d }
        else
          TH.seen[u] = nil
        end
      elseif d and d <= TH.near then
        if d <= TH.hand then TH.mine = k end
        TH.live[#TH.live + 1] = { u = u, k = k, born = now, last = { x, y, z, now }, pts = nil,
                                  pose = WEAP.last_pose, next = 0, hand = d <= TH.hand, cook = TH.cooks[u],
                                  cook_by = TH.cook_by[u] }
      end
    end
  end
end
-- this frame's sample; true when it has ended
function TH.sample(f, now, c)
  local x, y, z
  if chef.unit_alive(f.u) then x, y, z = chef.unit_position(f.u) end
  if not x then return true end
  local p, l = { x, y, z, now }, f.last
  if not f.pts and now > l[4] and dist(p, l) / (now - l[4]) >= TH.release then
    f.pts, f.left, f.c, f.vel = { l }, now, c, my_velocity()
  end
  -- (the wind-up's 8 m/s comes 0.13 s before it really goes, and on the move your arm reads that with the grenade still
  -- in it, on 30 of 77 real throws, up to 2.8 s early: so the jump, about a metre in a frame, is the release, whenever
  -- it comes, and it's still in your hand till it's TH.gone m from it. f.out: it has left. The fit starts at the jump)
  if f.pts and not f.jump and (now - f.left <= TH.jump_in or (f.hand and not f.out)) and dist(p, l) >= TH.jump then
    -- (1.2.6 build 6, a test: your hand's height over your feet at the release, for throws lying down or crouched: a
    -- Nexus report, the arc drawn too high there, as TH.start's height is a standing throw's)
    local hp = hand()
    f.jump, f.held, f.up = #f.pts + 1, now - (TH.since or now),
      (c and fmt(', view pitch %.1f, camera %.2f over your feet',
      math.deg(atan2(c.fz, sqrt(c.fx * c.fx + c.fy * c.fy))), ME.z and c.z - ME.z or 0) or '')
      .. (hp and ME.z and fmt(', your hand %.2f over your feet', hp[3] - ME.z) or '')
    f.note = c and TH.note(now, c) or ''
    f.cooked = f.cook and now - f.cook or false
    -- (its clock too: from a twitch 9 s before, the samples had run out and the line said "no fit": on 2 of 8 real
    -- tracks a ball still in hand read 10 m/s. What came before isn't the flight)
    f.pts, f.jump, f.left, f.c, f.vel, f.next = { l }, 2, now, c, my_velocity(), 0
  end
  f.last = p
  if f.hand and not f.out then
    local h = hand()
    if h and dist(p, h) > TH.gone then f.out = true end
  end
  -- (a Giga can be held for ever)
  if not f.pts then return now - f.born >= TH.till and not TH.poses[WEAP.last_pose] end
  if (now - f.left < TH.fast or now >= f.next) and #f.pts < TH.max_pts then
    f.pts[#f.pts + 1] = p
    f.next = now + TH.every
  end
  return now - f.left >= TH.till and (f.out or not f.hand)
end
function TH.finish(f, now)
  if not f.pts then return end                                        -- (never left the hand: thrown as another unit)
  local j = f.jump and min(f.jump, #f.pts) or 1
  local t0, q = f.pts[j][4], {}
  for i = j, #f.pts do
    local p = f.pts[i]
    q[#q + 1] = { p[1], p[2], p[3], p[4] - t0 }
  end
  local a = { at = t0, c = f.c }
  local v, g, n = BR.fit(a, { pts = q, moved = f.last[4] })
  -- (cooked: from the press that started it to the release (the jump; with none, when it first went fast), its fuse's
  -- share before it flew, and what said so. Only for one that was drawn: the cook is looked for only then, F9's grenade
  -- row on)
  local cooked = ''
  if f.k.fuse and f.k.cook ~= false and f.drawn then
    local ck = f.cooked or (f.cook and f.left and f.left - f.cook) or nil
    cooked = ck and fmt('; cooked %.2f s (%s)', ck, f.cook_by or 'kept') or '; no cook seen'
    -- (the game's throw flag never up while it was drawn and read, TH.no_bit_max throws in a row: not that flag, as
    -- TH.cook_of says. Only what flew as a fused throw counts, its line's "gone" TH.flew_min s or more and under
    -- TH.till: a grenade put away is moved and deleted in under 0.1 s, yet gets a throw line (the review's find: 4 in
    -- the user's logs, "gone 0.06-0.07 s"), and one dropped unlit sits TH.till s)
    local flew = f.last[4] - t0
    if f.read and not TH.bit_off and flew >= TH.flew_min and flew < TH.till then
      TH.no_bit = f.bit and 0 or TH.no_bit + 1
      if TH.no_bit >= TH.no_bit_max then
        TH.drop_bit(now, fmt('the game\'s throw flag never showed on %d throws in a row', TH.no_bit))
      end
    end
  end
  log('[%.1f] throw: %s (%s), hand pose %s: %s; left at %s, gone or stopped %.2f s on at %s; your velocity %s; '
    .. 'held %.2f s%s%s; at your feet %s%s%s', T(now), f.k[2], f.k[1], tostring(f.pose),
    v and BR.launch(a, v, g, n, q[1]) or fmt('no fit (%d samples)', n), BR.cm(q[1]), f.last[4] - t0, BR.cm(f.last),
    BR.cm(f.vel), f.held or 0, f.up or '', cooked, ME.z and fmt('%.2f', ME.z) or 'none', f.note or '',
    f.hand_d and fmt('; first seen %.2f m from your hand', f.hand_d) or '')
  if cfg.debug then
    -- (the whole flight, thinned: where it first hits, how it rolls)
    local parts, step = {}, math.ceil(#q / TH.shown)
    for i = 1, #q, step do parts[#parts + 1] = fmt('%.3f %.2f %.2f %.2f', q[i][4], q[i][1], q[i][2], q[i][3]) end
    if #q > 1 and (#q - 1) % step ~= 0 then
      parts[#parts + 1] = fmt('%.3f %.2f %.2f %.2f', q[#q][4], q[#q][1], q[#q][2], q[#q][3])
    end
    debug('[%.1f] throw: samples (s after it left, x y z), the whole flight, every %d of %d: %s', T(now), step, #q,
      table.concat(parts, ', '))
  end
end
function TH.step(now, c)
  TH.since = TH.poses[WEAP.last_pose] and (TH.since or now) or nil
  for i = #TH.live, 1, -1 do
    local f = TH.live[i]
    if TH.sample(f, now, c) then
      table.remove(TH.live, i)
      TH.finish(f, now)
      if not f.pts then TH.seen[f.u] = nil end  -- (held for ages, a pose dip: still in your hand, if it's there)
    end
  end
  if not TH.coming(now) then return end
  if cfg.strat and WEAP.last_pose == TH.ball.pose then TH.list(TH.ball, now) end
  if not cfg.nades then return end
  if TH.mine then
    TH.list(TH.mine, now)
  else
    for _ = 1, TH.per_frame do
      TH.i = TH.i % #TH.kinds + 1
      TH.list(TH.kinds[TH.i], now)
    end
  end
end
-- a new world: what's followed gets its line, nothing asked of it
function TH.world(now)
  for _, f in ipairs(TH.live) do TH.finish(f, now) end
  TH.live, TH.seen, TH.mine, TH.wait, TH.since = {}, setmetatable({}, { __mode = 'k' }), nil, 0, nil
  TH.moving, TH.move_at, TH.want, TH.shown_f = false, nil, 1.4, nil
  TH.g_at, TH.l_at, TH.flags, TH.flag_n, TH.flag_until, TH.cooks, TH.cook_by = nil, nil, nil, 0, nil, {}, {}
  TH.th, TH.th_at, TH.th_out, TH.th_took, TH.no_bit, TH.bit_off = nil, nil, false, nil, 0, false
  TH.c4.at, TH.c4.f = nil, nil
end
-- What the shot line says for the next analysis; nothing drawn reads it. On the click's frame, so it's Lua only: no
-- engine call, each walking the arc once, and only with the debug log on (the line's a debug line).
-- 'shadow' (shots-aim recommendation 2, a rule to try on paper before it's used, as 0.4's "memory first" was wrong 174
-- times in 186): the memory's first crossing searched only from MEMG.floor of the crosshair's length of path on. It's
-- land_memory on that stretch, as window_memory.py tried it offline: arrived at under the ground already it's
-- 'entered', no landing, and with no crosshair point there's nothing to take half of.
function SH.window(pts, now, c, x)
  if not x then return nil end
  local _, _, s = miss(pts, x)
  if not s then return nil end
  local from, stretch = MEMG.floor * s, {}
  for i = 1, #pts do
    if pts[i][5] >= from then stretch[#stretch + 1] = pts[i] end
  end
  local q, how = land_memory(stretch, now, { near_xy = { ME.x or c.x, ME.y or c.y } })
  return how == 'crossed' and q or nil
end
-- T6, to measure a warning for a blocked shot before drawing one (the crossbow's shots 32-34 and 45-47 stopped 5-8 m
-- out at about your feet's height): the first point of the arc under the remembered height, that height within SH.foot
-- m of your feet's; its length of path. A point over your feet by more than that can't be one, so it's not looked up.
function SH.foot_ground(pts, now)
  local z = ME.z
  for i = 2, z and #pts or 0 do
    local p = pts[i]
    if p[3] <= z + SH.foot then
      local hg = gm_height(p[1], p[2], now)
      if hg and p[3] <= hg and abs(hg - z) <= SH.foot then return p[5] end
    end
  end
  return nil
end
-- With T7 (the Airburst's shot 92: a rock face under the crosshair 0.6 s before the click, the sky at it, its circle
-- 353 m out): only with the sky at the click and a surface seen before it, k the frames since (0: the click's own).
function SH.shadow(now, pts, c, x)
  local q, at, k, last = SH.window(pts, now, c, x), SH.foot_ground(pts, now), XC.sky - 1, XH.last
  return fmt('; shadow: windowed memory %s; the arc meets foot-level remembered ground%s%s',
    q and fmt('at %s (%.1f m)', p3(q), q[5]) or 'none', at and fmt(' at %.1f m', at) or ': no',
    k >= 0 and last and fmt('; x was the sky %d frames before the click; last surface point %s, %.1f m', k, p3(last),
      dist(last, { c.x, c.y, c.z })) or '')
end
local function shot(now, pts, h, ring, L, c, x, ax)
  SH.n = SH.n + 1
  local land = L and L.p and L.armed and L.p or nil
  local vel = my_velocity()
  local speed = vel and sqrt(vel[1] * vel[1] + vel[2] * vel[2] + vel[3] * vel[3]) or 0
  local fx, fy, fz = view(c)
  local s = { n = SH.n, at = now, pts = pts, w = h.w, weapon = h.w.name, mode = h.mode, ring = ring, land = land,
              how = L and (L.how .. (L.kept and ' (kept)' or '')) or 'none', speed = speed,
              takes = h.b.inherit and true or false, x = x, fwd = { fx, fy, fz }, cam = { c.x, c.y, c.z } }
  if speed >= SH.moving and cfg.debug then
    s.alt = arc(c, AIM.from, setmetatable({ inherit = not s.takes }, { __index = h.b }), ax or x, cfg.len, vel,
      AIM.exact)                                    -- (ax: the drawn arc's aim, the field's with XC.wmode)
  end
  SH.pending[#SH.pending + 1] = s
  if h.w.id == '8a3c6fee' and cfg.debug then BOMB.open(s, now) end
  LEARN.watch = { n = s.n, pose = AIM.pose, till = now + HELD_WATCH }
  -- (field: the crosshair field itself, where the weapon aimed (1.2.6), whichever point the arc used, so either can be
  -- replayed: from 0.6 to 1.2.5 the line said only the one used, look_at_position)
  debug('[%.1f] shot %d (%s%s): arc from %s; the landing %s (%s); crosshair at %s%s; feet %s; camera %s; field %s%s',
    T(now), s.n, s.weapon, s.mode and (', ' .. s.mode) or '', p3(pts[1]), p3(land), s.how, p3(ring),
    cfg.debug and SH.shadow(now, pts, c, x) or '', ME.x and p3({ ME.x, ME.y, ME.z }) or 'none', p3({ c.x, c.y, c.z }),
    p3(XC.field(c)), XC.wmode and '; the arc follows your weapon' or '')
  if h.w.id == 'f94a73b3' and cfg.debug then BR.press(now, c, x, vel) end
end

------------------------------------------------------------------------------------------------ the gun
-- The weapon unit in your hands and its muzzle node, where the shot really starts (HUD+ drew from there; 0.5.2's arc
-- started at your hand, so in first person it came in from the side). The nearest unit of the weapon's kind within
-- GUN.reach m of your hand (its root's on your hand in third person, a little off it in first: WEAP.held), looked for
-- again each GUN.every s while you aim (a new pod, a swap); only the node's position is used, as its rotation isn't the
-- shot's way (aim-source findings). nil: no such unit or node, and the arc starts at your hand. A row's muzzle_unit is
-- tried first, then its unit: the One-Two's launcher has its own. first: under this far from the camera your hand means
-- first
-- person (1.9-2.0 m in third, over 11 Breacher clicks in the 0.5.2 log), for first_hold s: a wall can push the
-- third-person camera in. Unmeasured: the aim line says the distance.
-- on, seen, hold, ahead, line, was, nodes: the hand rule's, WEAP.held's.
local GUN = { w = nil, u = nil, node = nil, at = 0, every = 1, reach = 1.2, first = 1, first_hold = 0.25,
              names = { 'attach_muzzle', 'muzzle', 'muzzle_01' }, said = {}, on = 0.1, seen = 2.5, hold = 0.5,
              ahead = { 0.1, 1.2 }, line = 0.4, was = {}, nodes = setmetatable({}, { __mode = 'k' }) }
-- the nearest live unit of a kind within reach m of p, and how far
function GUN.nearest(kind, p, reach)
  local best, near = nil, reach
  for _, u in ipairs(units_of(kind) or {}) do
    if chef.unit_alive(u) then
      local x, y, z = chef.unit_position(u)
      local d = x and dist({ x, y, z }, p)
      if d and d <= near then best, near = u, d end
    end
  end
  return best, near
end
function GUN.find(w, hp, now)
  GUN.w, GUN.at, GUN.u, GUN.node = w, now + GUN.every, nil, nil
  local best, near, got
  for _, kind in ipairs(w.muzzle_unit and { w.muzzle_unit, w.unit } or { w.unit }) do
    local u, d = GUN.nearest(kind, hp, GUN.reach)
    if u then
      best, near = u, d
      for _, name in ipairs(GUN.names) do
        local n = chef.unit_node(u, name)
        if n then GUN.u, GUN.node, got = u, n, name break end
      end
    end
    if got then break end
  end
  if not GUN.said[w] then
    GUN.said[w] = true
    LOGC.note('[%.1f] gun: the %s: %s', T(now), w.name,
      got and fmt('muzzle node %s, its unit %.2f m from your hand', got, near)
      or best and 'no muzzle node: the arc starts at your hand'
        or 'no unit near your hand: the arc starts at your hand')
  end
end
-- where the muzzle of the weapon w is, or nil; hp your hand
function GUN.muzzle(w, hp, now)
  if w ~= GUN.w or now >= GUN.at then GUN.find(w, hp, now) end
  local u = GUN.u
  if not (u and chef.unit_alive(u)) then return nil end
  local x, y, z = chef.unit_position(u, GUN.node)
  if x then return { x, y, z } end
end
-- Is the muzzle of u on the view line, a little ahead of the camera? nil: it has no muzzle node to ask. Its node is
-- kept by unit (GUN.nodes[u] = { the kind, the node or false }: a unit's handle could come round again as another kind)
function GUN.on_view(u, kind, c)
  local e = GUN.nodes[u]
  if not (e and e[1] == kind) then
    e = { kind, false }
    for _, name in ipairs(GUN.names) do
      local n = chef.unit_node(u, name)
      if n then e[2] = n break end
    end
    GUN.nodes[u] = e
  end
  if not e[2] or not chef.unit_alive(u) then return nil end
  local x, y, z = chef.unit_position(u, e[2])
  if not x then return nil end
  local fx, fy, fz = view(c)
  local ex, ey, ez = x - c.x, y - c.y, z - c.z
  local along = ex * fx + ey * fy + ez * fz
  return along >= GUN.ahead[1] and along <= GUN.ahead[2]
         and ex * ex + ey * ey + ez * ez - along * along <= GUN.line * GUN.line
end
-- Is this weapon in your hands? A pose can't say: the Stoker, in no row, shares the Ultimatum's, and world 24 drew 85
-- lines of Ultimatum arc from the thigh; and a list of every weapon that shares a pose would need about 100 rows and
-- still come down to which key came last. So its unit says: the nearest of its kind to your hand, within GUN.seen m.
-- True, it's in your hand: its root GUN.on m or less from your hand (29 of 37 gun lines read 0.00, the other 6 with a
-- unit all on the tick the pose changed; a weapon not in hand never read under 0.16, holstered 0.24-0.67), or, as
-- that's third person only, its muzzle GUN.ahead m ahead of the camera and within GUN.line m of the view line (first
-- person's root is 0.2-0.3 m off your hand; the muzzle's line read true on 63 of 63 first-person shots, 0 of 540
-- third-person, 0 of 14 holstered). Moving between the two neither reads for a moment, so a last "on" under GUN.hold s
-- old holds (GUN.was, by weapon; a new pose or a new world ends it, and so does a key or the wheel, for as long as a
-- swap can take, WEAP.swap_in: the gun's still at your hand as the key goes down, and would hold on after it had left).
-- False: it isn't. Nil: it can't be told, and the tie-break goes on as it ever did: no hand, no unit in its row, an
-- "off" not believed (w.no_hand, watch_held: a reading of on ends that), no unit of it within reach, or no muzzle to go
-- by with the camera at your hand. WEAP.d, WEAP.why: how far its unit was and the word for it, for the aim line;
-- WEAP.kept: true only by that hold. Aiming only, 10 looks a second at most. A seat (the Battlement) is no guess but a
-- gate: its unit by your hand or nothing, and it can't be left to the tie-break, nor turned off by a shot.
function WEAP.reads_on(w, now, why)
  GUN.was[w], WEAP.why = now, why
  if w.no_hand then
    w.no_hand = nil
    log('[%.1f] the %s reads on your hand again: the hand rule is back on it', T(now), w.name)
  end
  return true
end
function WEAP.held(w, hp, c, now)
  WEAP.d, WEAP.why, WEAP.kept = nil, 'can\'t tell', false
  if w.seat then
    local u, near
    if hp then u, near = GUN.nearest(w.unit, hp, w.seat) end
    WEAP.d, WEAP.why = u and near or nil, u and 'on' or 'off'
    return u ~= nil
  end
  if not (hp and w.unit) then return nil end
  local u, near = GUN.nearest(w.unit, hp, GUN.seen)
  if not u then return nil end
  WEAP.d = near
  if near <= GUN.on then return WEAP.reads_on(w, now, 'on') end
  local seen = nil
  if c then seen = GUN.on_view(u, w.unit, c) end
  if seen then return WEAP.reads_on(w, now, 'on (the view)') end
  local was, sw = GUN.was[w], WEAP.swap
  if was and now - was < GUN.hold and not (sw and now - sw.at <= WEAP.swap_in) then
    WEAP.why, WEAP.kept = 'on (a moment ago)', true
    return true
  end
  if seen == nil and c and (hp[1] - c.x) ^ 2 + (hp[2] - c.y) ^ 2 + (hp[3] - c.z) ^ 2 < GUN.first * GUN.first then
    return nil
  end
  if w.no_hand then
    WEAP.why = 'off, not believed'
    return nil
  end
  WEAP.why = 'off'
  return false
end
-- found, the weapon objects a pose fits, by WEAP.held: those it reads on your hand, and true, one really there before
-- one that was a moment ago; or, with none, those it can't tell, and false (none of those either: no weapon of yours is
-- in your hand). Two of a kind read as one. WEAP.reads: each kind's reading, for the aim line.
function WEAP.sift(found, c, now)
  local hp, read, on, kept, left, reads = hand(), {}, {}, {}, {}, {}
  for _, o in ipairs(found) do
    local v = read[o.w]
    if v == nil then
      v = WEAP.held(o.w, hp, c, now)
      if v == nil then v = 'left' elseif v and WEAP.kept then v = 'kept' end
      read[o.w] = v
      reads[#reads + 1] = WEAP.d and fmt('%s %.2f m %s', o.w.name, WEAP.d, WEAP.why) or fmt('%s %s', o.w.name, WEAP.why)
    end
    if v == true then
      on[#on + 1] = o
    elseif v == 'kept' then
      kept[#kept + 1] = o
    elseif v == 'left' then
      left[#left + 1] = o
    end
  end
  WEAP.reads = reads
  if #on > 0 then return on, true end
  if #kept > 0 then return kept, true end
  return left, false
end

------------------------------------------------------------------------------------------------ the map census
-- For tests (F9's census: on in a test build, off in a release, a row for the new planets), nothing drawn or decided by
-- it. HUD+ asked the game where a shot lands; nothing here can, and the crosshair only touches ground you've looked at.
-- But the level is full of things standing on the ground: rocks, trees, props, the game's own decals. If where they
-- stand gives the ground's height, the ground under an arc can be known with no raycast, and their boxes may even give
-- the rocks in the way. This logs what it takes to find out, offline:
-- - once a launch, every function of every engine table (a list that has only ever been read for a dozen of them);
-- - once a mission, CS.after s in, every unit in the world by kind, where it stands, and the box of the first CS.boxes
--   of each kind (Unit.box isn't guarded by Chef: a breadcrumb stops it for good if it ends the game);
-- - while you play, the crosshair's ground points, thinned, with your feet, to check those heights against. The walk
--   takes CS.ms ms a frame at most and the log lines CS.lines a frame, so it's a few seconds of background work. It all
--   goes to land_census.log (CLOG; 640 KB a mission or so would crowd out the shots in land_probe.log). A breadcrumb,
--   'boxing' or 'walking' while it walks, stays on disk if the game dies there: the next start reads it as the walk's
--   fault and it's kept off for good, the boxes first (the state they rest in, 'no boxes'), then the whole census ('no
--   census'). Chef can't: it only blames a kind's first call, and its three strikes need launches in a row. Delete the
--   file chef_data_blastradius_2fhud__census.lua to undo that.
local CS = { ms = 1.5, lines = 3, per_line = 60, boxes = 2, after = 5, x_every = 0.1, x_move = 1, x_per_line = 12,
             api_done = false, no_box = false, off = false, rest = 'done', state = nil, list = nil, i = 0, by = nil,
             order = nil, k = 0, out = nil, next = nil, x = {}, x_at = 0, x_last = nil }
function CS.say(f, ...)
  if CLOG then CLOG(f, ...) else log(f, ...) end
end
function CS.save(state)
  if chef.save_table then return chef.save_table('census', { state = state }) end
  return false
end
-- what a new world, or the census turned off, leaves: nothing of the last one's walk, and its breadcrumb gone
function CS.world()
  if CS.state == 'walk' then CS.save(CS.rest) end
  CS.state, CS.list, CS.by, CS.order, CS.out, CS.next, CS.x, CS.x_last = nil, nil, nil, nil, nil, nil, {}, nil
end
-- the game got through whatever ended this, so a walk in hand wasn't the crash
function CS.quit()
  if CS.state == 'walk' then CS.save(CS.rest) end
end
-- what the last launch left
function CS.start()
  local t = chef.load_table and chef.load_table('census') or nil
  local st = type(t) == 'table' and t.state or nil
  if st == 'boxing' or st == 'no boxes' then
    CS.no_box, CS.rest = true, 'no boxes'
  elseif st == 'walking' or st == 'no census' then
    CS.no_box, CS.off, CS.rest = true, true, 'no census'
  end
  if st == 'boxing' or st == 'walking' then
    log('census: the last walk never finished: %s from now on', CS.rest)
    CS.save(CS.rest)
  end
end
-- every engine table's functions, as lines for the log
function CS.api(out)
  local env = type(_G) == 'table' and _G or {}
  local st = rawget(env, 'stingray')
  local src = type(st) == 'table' and st or env
  local names = {}
  for k, v in pairs(src) do if type(k) == 'string' and type(v) == 'table' then names[#names + 1] = k end end
  table.sort(names)
  for _, k in ipairs(names) do
    local fns = {}
    for f in pairs(src[k]) do if type(f) == 'string' then fns[#fns + 1] = f end end
    table.sort(fns)
    out[#out + 1] = fmt('census api %s: %d: %s', k, #fns, table.concat(fns, ' '))
  end
end
function CS.box(k, u, x, y, z, out)
  if CS.no_box then return end
  local pose, rad = chef.call_kind('Unit.box', k, u)
  local rx, ry, rz, cx, cy, cz
  if pose ~= nil then
    rx, ry, rz = xyz(rad)
    cx, cy, cz = xyz(chef.call('Matrix4x4.translation', pose))
  end
  out[#out + 1] = fmt('census box %s: root %.2f,%.2f,%.2f%s', k, x, y, z, rx and cz
    and fmt(' centre %.2f,%.2f,%.2f half %.2f,%.2f,%.2f', cx, cy, cz, rx, ry, rz) or ' none')
end
-- the walk, CS.ms ms of it
function CS.walk()
  local list, by, t0, n, i = CS.list, CS.by, os.clock(), #CS.list, CS.i
  while i < n do
    i = i + 1
    local u = list[i]
    if chef.unit_alive(u) then
      local k = chef.unit_kind(u)
      local x, y, z
      if k then x, y, z = chef.unit_position(u) end
      if x then
        local b = by[k]
        if not b then
          b = { n = 0, pts = {} }
          by[k] = b
          CS.order[#CS.order + 1] = k
        end
        b.n = b.n + 1
        b.pts[b.n] = fmt('%.1f,%.1f,%.1f', x, y, z)
        if b.n <= CS.boxes then CS.box(k, u, x, y, z, CS.out) end
      end
    end
    if i % 16 == 0 and (os.clock() - t0) * 1000 >= CS.ms then break end
  end
  CS.i = i
  if i < n then return end
  CS.list, CS.state, CS.k = nil, 'write', 0
  CS.save(CS.rest)
  table.sort(CS.order, function(a, b) return by[a].n > by[b].n end)
  CS.out[#CS.out + 1] = fmt('census units: %d in the world, %d kinds', n, #CS.order)
end
-- the next kind's lines, or false: one a frame or so, not all in the walk's last frame (5-9 ms of plain Lua at 13-20k
-- units)
function CS.kind()
  CS.k = CS.k + 1
  local k = CS.order[CS.k]
  if not k then return false end
  local b, out = CS.by[k], CS.out
  out[#out + 1] = fmt('census kind %s: %d', k, b.n)
  for j = 1, b.n, CS.per_line do
    out[#out + 1] = fmt('census at %s: %s', k, table.concat(b.pts, ' ', j, min(b.n, j + CS.per_line - 1)))
  end
  return true
end
-- the crosshair's ground points, one each CS.x_every s at most and CS.x_move m apart, a line of them with your feet
function CS.stream(now, p)
  if not (p and now >= CS.x_at and (not CS.x_last or flat(p, CS.x_last) >= CS.x_move)) then return end
  CS.x_at, CS.x_last = now + CS.x_every, p
  CS.x[#CS.x + 1] = fmt('%.1f,%.1f,%.1f', p[1], p[2], p[3])
  if #CS.x >= CS.x_per_line then
    CS.say('[%.1f] census x: %s; feet %s', T(now), table.concat(CS.x, ' '), ME.x and p3({ ME.x, ME.y, ME.z }) or 'none')
    CS.x = {}
  end
end
-- it begins: the engine tables once a launch, the breadcrumb, the unit list
function CS.begin()
  CS.state, CS.out, CS.next, CS.by, CS.order, CS.k = 'write', {}, nil, {}, {}, 0
  if not CS.api_done then
    CS.api_done = true
    local ok, err = pcall(CS.api, CS.out)
    if not ok then CS.out[#CS.out + 1] = 'census api: ' .. tostring(err) end
  end
  local w = chef.world()
  local list = w and chef.call('World.units', w) or nil
  if type(list) == 'table' and type(chef.unit_kind) == 'function' then
    -- (a refused save: no breadcrumb, so no boxes; the positions have been asked of every unit before, in 0.2)
    if not CS.save(CS.no_box and 'walking' or 'boxing') then CS.no_box = true end
    CS.list, CS.i, CS.state = list, 0, 'walk'
  end
end
-- each frame in a mission
function CS.step(now, ground)
  if not cfg.census or CS.off then return end
  CS.stream(now, ground)
  if CS.state == nil and T(now) >= CS.after then CS.begin() end
  if CS.state == 'walk' then CS.walk() end
  if CS.state == 'write' then
    while #CS.out - (CS.next or 1) + 1 < CS.lines and CS.kind() do end
  end
  local out, first = CS.out, CS.next or 1
  if not out then return end
  if first <= #out and (CS.state == 'write' or #out - first + 1 >= CS.lines) then
    local last = min(#out, first + CS.lines - 1)
    for i = first, last do CS.say('%s', out[i]) end
    if last >= #out then CS.out, CS.next = {}, nil else CS.next = last + 1 end
  elseif CS.state == 'write' and first > #out then
    CS.state, CS.out, CS.next, CS.by, CS.order = 'done', nil, nil, nil, nil
  end
end

------------------------------------------------------------------------------------------------ the F9 menu, keys
-- (1.2.6 build 2: F9 in sections, the user's ask: "for the weapon and grenade settings i think it should be at the
-- top of the menu right? instead of tucked down hidden". Chef shows a mod's rows in the order they're made, and a fold
-- holds every row from its heading to the next heading; so this part's rows are made in three groups (PER.menu:
-- weapons, nades, controls), each on its own guard in last.lua, between the folds and the stratagem rows: Weapons and
-- its Weapon options fold, Grenades and stratagem balls and its Grenade options fold, the stratagem rows, then the
-- controls. A section's heading rides on its first row, with fold = false so it stays open (Chef: a heading whose first
-- row says fold = false is no fold); only on a Chef with headings (1.5), fold only on one with folds (1.5.1))
if chef.has and chef.has('menu') then
  -- (1.2.4: a line on each row, shown while it's selected: Chef 1.5's hint, checked by Chef with its headings. Its
  -- compact panel shows two lines of about 39 characters and cuts the rest, so each fits that (the review's). An older
  -- Chef gets the very spec it always had)
  local caps = type(chef.capabilities) == 'table' and chef.capabilities or {}
  local hints = caps.option_headings == true
  local function opt(id, spec, set, hint, title)
    if hints and hint then spec.hint = hint end
    if hints and title then
      spec.heading = title
      if caps.option_folds == true then spec.fold = false end
    end
    set(chef.option(id, spec))
    -- (every change in the log, to read against what the build did; the value kept from the last launch isn't one)
    if chef.on_change then
      chef.on_change(id, function(v)
        log('[%.1f] F9: %s = %s', T(chef.time()), id, tostring(v))
        set(v)
      end)
    end
  end
  local function toggle(id, label, field, hint, title)
    opt(id, { type = 'toggle', label = label, default = true },
      function(v) if v == nil then v = true end cfg[field] = v == true end, hint, title)
  end
  PER.menu = {}
  -- (short labels, as the menu cuts a long one; the README says what each does. Gone in 1.2.0, each fixed as it was:
  -- the steep shots' painting along the arc (on), the arc running on till the ground hides it (on), the arc's length
  -- (500 m), the steadier far circle (on), the ground map (on). The map census has its row in a test build only)
  function PER.menu.weapons()
    toggle('arc', 'Weapon arcs', 'arc', 'Where an explosive weapon\'s shot will fly while you aim.', 'Weapons')
    opt('arc_look', { type = 'choice', label = 'Arc look', choices = { 'Thick and dashed', 'Thin line' }, default = 1 },
      function(v) cfg.arc_look = tonumber(v) or 1 end, 'Thick and dashed, or a thin line.')
    -- (1.2.6: the Nexus ask for the "physical crosshair", the game's aim circle: XC.weapon. Build 2: Your weapon by
    -- default, the user's call after playing both: "i think its better ... it should be default"; HUD+ 0.2.8 aimed its
    -- arc from the muzzle at the game's own weapon aim point, read from memory, much the same)
    opt('aim_by', { type = 'choice', label = 'Arc follows', choices = { 'Your view', 'Your weapon' }, default = 2 },
      function(v) cfg.aim_by = tonumber(v) or 2 end,
      'Your weapon: trails like the game\'s aim circle, where a shot really goes.')
    opt('ring', { type = 'choice', label = 'Landing oval',
                  choices = { 'Smart', 'Always on top', 'In the terrain', 'Off' }, default = 1 },
      function(v) cfg.ring = tonumber(v) or 1 end,
      'The oval where it lands. Smart lets the ground hide it when it\'s a guess.')
    toggle('memory', 'Weapon blast circles', 'memory',
      'The blast\'s size where the shot lands. Red while you stand inside.')
    toggle('core', 'Inner blast circle', 'core', 'The smaller circle inside, where the blast hits hardest.')
    toggle('arc_first', 'Arcs in first person', 'arc_first', 'Weapon arcs in first person as well.')
    opt('speed', { type = 'choice', label = 'How fast the circle follows', choices = { 'Fast', 'Slower', 'Instant' },
                   default = 1 },
      function(v) cfg.speed = tonumber(v) or 1 end,
      'How quickly the circle follows your aim. Instant can jump about.')
  end
  function PER.menu.nades()
    toggle('nades', 'Grenade and mine arcs', 'nades', 'Grenades, mines, the Shield and knives while you hold one.',
      'Grenades and stratagem balls')
    toggle('strat', 'Stratagem ball arcs', 'strat', 'The arc and landing oval of a stratagem ball in your hand.')
  end
  function PER.menu.controls()
    -- (the map's key: right mouse while it's held places map markers, not an aim. Tab is the game's, as far as is
    -- known; a player who moved the map sets theirs, as bindings can't be read)
    opt('map_key', { type = 'key', label = 'Map key (no arcs on the map)', default = 'tab' },
      function(v) cfg.map_key = type(v) == 'string' and v or 'off' end,
      'Your map key, if it isn\'t Tab. Not needed on a controller.', 'Controls and logs')
    -- (the game's own aim, AIMF: arcs with a controller, toggle aim or an aim key off the mouse, and with F9 open. Off:
    -- right mouse alone, as till 1.2.2, for a flag a game update made wrong before AIMF.check sees it)
    toggle('aim_flag', 'Controller and toggle aim', 'aim_flag',
      'Controllers and toggle aim. Turn it off if arcs show when you don\'t aim.')
    if cfg.census then
      opt('census', { type = 'toggle',
                      label = 'FOR TESTS: map census (logs each new map at a mission\'s start, for offline work)',
                      default = true },
        function(v)
          cfg.census = v == true
          if not cfg.census then CS.world() end
        end)
    end
  end
  PER.opt = opt                                        -- (for M.menu_items, later: F9's own switches of each weapon)
end
-- (1.2.6 build 2) a group of this part's F9 rows, as last.lua calls them: 'weapons', 'nades' or 'controls' (PER.menu)
function M.menu_rows(group)
  local f = PER.menu and PER.menu[group]
  if f then f() end
  return f ~= nil
end
-- (1.2.5) The rows of each weapon's and throwable's own switches (PER): a fold holds every row from its heading to the
-- next heading, so each list comes right before a section heading of its own (1.2.6 build 2: last.lua calls this for
-- 'weapons' after the weapon rows, for 'nades' after the grenade rows; with no section named, both, as 1.2.5 did). Each
-- list a fold opened by two buttons, all on and all off (its heading rides on the first: a heading is a row's), then
-- each item's name over the switches it has. Only with Chef's folds and its chef.set (1.5.1): without them these 120
-- rows would lie loose in F9, so there are none, and everything draws as ever.
function M.menu_items(only)
  local caps = type(chef.capabilities) == 'table' and chef.capabilities or {}
  if not (PER.opt and caps.option_folds == true and type(chef.set) == 'function') then return end
  for _, sec in ipairs({ { 'weapons', 'Weapon options', PER.weapons }, { 'nades', 'Grenade options', PER.nades } }) do
    if only == nil or only == sec[1] then PER.section(sec) end
  end
end
-- one list's fold: its two buttons, then each item's switches
function PER.section(sec)
  do
    local items = sec[3]
    local function all(v)
      for _, it in ipairs(items) do
        for i = 1, it.parts do chef.set('per.' .. it[1] .. '.' .. PER.parts[i][1], v) end
      end
    end
    PER.opt('per.' .. sec[1] .. '.on', { type = 'button', label = 'Turn them all on', heading = sec[2],
                                         run = function() all(true) end },
      PER.none, 'Every switch in this list back on.')
    PER.opt('per.' .. sec[1] .. '.off', { type = 'button', label = 'Turn them all off',
                                          run = function() all(false) end },
      PER.none, 'Every switch in this list off, to turn on just the few you want.')
    for _, it in ipairs(items) do
      for i = 1, it.parts do
        local part, per = PER.parts[i], it.per
        local spec = { type = 'toggle', label = part[2], default = true }
        if i == 1 then spec.heading, spec.sub = it[2], true end
        PER.opt('per.' .. it[1] .. '.' .. part[1], spec, function(v)
          if v == nil then v = true end
          per[part[1]] = v == true
        end, part[3])
      end
    end
  end
end
-- A weapon swap (a number key, a turn of the mouse wheel): what was in your hands is kept (WEAP.swap), a weapon your
-- trigger told stops holding, and the hands are looked at again now.
local function swapped(now, wheel)
  -- (the pose your hands have now, read every HAND_EVERY s aiming or not: AIM.pose is only the last aimed one)
  WEAP.swap = { at = now, from = AIM.h and AIM.h.w or nil, pose = WEAP.last_pose or AIM.pose, wheel = wheel }
  WEAP.mask = nil
  if AIM.how == 'trigger' then AIM.how = 'swap' end
  WEAP.at, GUN.was = 0, {}
  debug('[%.1f] swap: %s (you had the %s)', T(now), wheel and 'the mouse wheel' or ('key ' .. tostring(WEAP.key)),
    AIM.h and AIM.h.w.name or 'nothing')
end
local function read_keys(now)
  if chef.key_pressed then
    for k = 1, 3 do
      if chef.key_pressed(tostring(k)) == true then WEAP.key, WEAP.keys[k] = k, now swapped(now, false) end
    end
  end
  local wv = chef.wheel and tonumber(chef.wheel()) or 0
  if wv and wv ~= 0 then WEAP.key = nil swapped(now, true) end
end

------------------------------------------------------------------------------------------------ the frame loop
local function perf_note(now, ms, aiming)
  local p = S.perf
  local b = aiming and p.aim or p.idle
  b.n, b.ms, b.max = b.n + 1, b.ms + ms, max(b.max, ms)
  if now < p.at then return end
  if p.at > 0 then
    LOGC.note('[%.1f] cost: aiming %d frames, average %.3f ms, slowest %.1f ms; idle %d frames, average %.3f ms, '
      .. 'slowest %.1f ms; ground memory %d cells (%d points taken); the crosshair point changed in %d of %d frames; '
      .. 'the raw point over the %d deg cone in %d aiming frames', T(now), p.aim.n,
      p.aim.n > 0 and p.aim.ms / p.aim.n or 0, p.aim.max, p.idle.n, p.idle.n > 0 and p.idle.ms / p.idle.n or 0,
      p.idle.max, GM.n, GM.samples, XC.changed, XC.frames, AIM_CONE, XC.lag)
  end
  p.at = now + PERF_EVERY
  p.aim, p.idle = { n = 0, ms = 0, max = 0 }, { n = 0, ms = 0, max = 0 }
  XC.changed, XC.frames, XC.lag = 0, 0, 0
end
-- The shown circle moving JMP.min m or more in one frame, for the debug log (at most one line every JMP.every s): how
-- it was found before and now ('(held)': no landing this frame, the circle kept on the arc), and how far the crosshair
-- point was and is (did the method change, or the point step?). A frame without aiming before this one starts afresh
-- (a new aim is no jump from the last one).
local JMP = { p = nil, how = nil, d = nil, at = 0, min = 1.5, every = 0.25, frame = 0 }
local function note_jump(sh, now)
  if JMP.frame ~= S.frame - 1 then JMP.p = nil end
  JMP.frame = S.frame
  local how = sh and (tostring(sh.how) .. (sh.kept and ' (kept)' or '') .. (sh.held and ' (held)' or '')) or nil
  if sh and JMP.p and now >= JMP.at then
    local moved = dist(sh.p, JMP.p)
    if moved >= JMP.min then
      JMP.at = now + JMP.every
      debug('[%.1f] jump: %.1f m (%s -> %s; the crosshair %s -> %s away)', T(now), moved, tostring(JMP.how), how,
        JMP.d and fmt('%.1f m', JMP.d) or 'none', XC.d and fmt('%.1f m', XC.d) or 'none')
    end
  end
  JMP.p, JMP.how, JMP.d = sh and { sh.p[1], sh.p[2], sh.p[3] } or nil, how, XC.d
end

local function aim_log(now, c, h, pts, L, used, point)
  if not cfg.debug or now < S.aim_log then return end
  S.aim_log = now + AIM_LOG_EVERY
  local last = pts and pts[#pts]
  local where
  if L and L.p then
    where = fmt('landing by %s%s at %s, %.1f m of path%s', L.how, L.kept and ' (kept)' or '', p3(L.p), L.p[5],
      L.armed and '' or ' (closer than it arms: no circle)')
  else
    where = fmt('no landing%s: %d blue pieces%s', L and L.kept and ' (kept)' or '', used, L and L.entered
      and fmt('; the remembered ground was met only from under it (entered) at %s: not used', p3(L.entered)) or '')
  end
  if L and L.how == 'memory' then where = where .. MEMG.note(pts, L.p, now) end
  where = where .. XH.twin()
  if MARK.top and MARK.g then where = where .. fmt('; ring on %.1f over %.1f', MARK.top, MARK.g) end
  if L and L.refused then where = where .. fmt('; memory refused (%s) at %.1f m', L.refused[1], L.refused[2]) end
  if L and L.gap then where = where .. fmt('; gap %.1f m, slid %.1f m', L.gap, L.slid) end
  if WEAP.reads and AIM.how ~= 'throw' then where = where .. '; hand: ' .. table.concat(WEAP.reads, ', ') end
  if XC.wmode then where = where .. '; the arc follows your weapon' end
  -- (1.2.6 build 6, a test: a throw's hand height over your feet as you hold it, standing, crouched or lying down)
  if AIM.how == 'throw' then
    local hp = hand()
    if hp and ME.z then where = where .. fmt('; your hand %.2f over your feet', hp[3] - ME.z) end
  end
  debug('[%.1f] aiming: hand pose %s, %s (%s%s, solid %.1f m, faint %.1f m); view pitch %.1f deg; arc %s; %s; '
    .. 'feet %s, from the %s%s, camera %s m; crosshair %s', T(now), tostring(AIM.pose),
    h and h.w.name or 'nothing in this probe',
    tostring(AIM.how), h and h.mode and (', ' .. h.mode) or '', h and h.solid or 0, L and L.faint or h and h.faint or 0,
    math.deg(atan2(c.fz, sqrt(c.fx * c.fx + c.fy * c.fy))),
    last and fmt('from %s, %d points, ends %s after %.2f s', p3(pts[1]), #pts, p3(last), last[4]) or 'none',
    where, ME.z and fmt('%.1f', ME.z) or 'none', AIM.exact and 'muzzle' or 'hand', AIM.first and ', first person' or '',
    AIM.cam_d and fmt('%.1f', AIM.cam_d) or 'none', p3(XC.field(c)))     -- (the field itself, the twin's beside it)
end

-- (the frame loop's two halves while you aim, apart: Lua 5.1 lets a function see at most 60 outside locals) What's
-- drawn and painted for it: the arc, on past the landing for the ground to cut (F9's arc_on; hidden in first person
-- unless F9's arc_first says; none, and no mark, for a guided shot), with its mark on it at the landing (a dud's grey
-- one), the circles there (red once you're
-- inside, white again only SMOOTH.red_slack m out: no flicker on the edge), else the backup painting if F9 asks; the
-- backup's pieces used. Past where the game draws a decal a guess has no circle to show, so no mark either: the arc
-- says it better. On our own line object: the mark (MARK.over), not in first person: there it goes on the
-- depth-tested lines so the gun in front of you hides it: the user: it "clips through the gun", but "usable" on a
-- sight, and HUD+ drew it. A frame without one clears it.
-- Are you in it, d m from a landing in a blast rf wide, was: you were a frame ago. Where the landing's a reading of the
-- ground and not the crosshair's own, it comes SMOOTH.red_guess of the radius early: a false red costs nothing, a false
-- white kills you (shot 86: 27 m by the map, white; 23.6 m in fact, inside 25. The one false white on 34 big shots, and
-- no new false red)
function LAND.red_at(d, rf, how, was)
  local guess = how == 'map' or how == 'memory' or how == 'slope' or how == 'near crosshair'
  return d <= rf * (guess and 1 + SMOOTH.red_guess or 1) + (was and SMOOTH.red_slack or 0)
end
-- The arc on past the landing is for the ground to cut where the shot really goes in. Not for a throw, nor for a
-- shot landing within TAIL.close m of path, where the landing's nearly always the crosshair's own: there the tail on
-- into the ground lined up with the rising half, a "C" (the user, 2026-11-02: mines, the Shield, the Punisher Plasma up
-- close). Back on only TAIL.slack m further out, so it doesn't flicker at the edge. With no mark drawn (C4's arc, F9's
-- Landing oval off, for all or for this weapon alone) the line's end is the only sign of the landing: it runs on, as
-- before. TAIL.stop: true when the arc
-- ends at sh.
local TAIL = { close = 15, slack = 2, cut = false }
function TAIL.stop(h, sh, mark)
  if not cfg.arc_on then return true end
  if not mark then return false end
  if h.thrown then return true end
  TAIL.cut = sh.s <= TAIL.close + (TAIL.cut and TAIL.slack or 0)
  return TAIL.cut
end
local function show(h, L, pts, c, now, dt, guided)
  local r = h.faint
  -- (this weapon's or throwable's own switches, F9's Weapon and Grenade options, PER: a stratagem ball has none, so all
  -- on. Each under F9's row for all of them)
  local per = h.per or h.w.per
  local own_arc = not h.w.ring_only and (not per or per.arc)
  local own_oval, own_circle = not per or per.oval, not per or per.circle
  -- (another weapon: its own landing at once. The old one's length of path on this arc, eased down from there, flew the
  -- ring over)
  if SM.who ~= h.w.name then
    SM.who, SM.s, SM.p, SM.last, SM.red, SM.faint, JMP.p, TAIL.cut = h.w.name, nil, nil, nil, false, nil, nil, false
  end
  local dud = L.p and not L.armed
  local sh = not dud and smooth(L, pts, now, dt, c) or nil
  if dud then SM.p, SM.s, SM.red, SM.held, SM.last = nil, nil, false, false, nil end
  note_jump(sh, now)
  RIM.say_fov(c, now)
  local at = sh and dist(sh.p, { c.x, c.y, c.z }) or nil
  SM.far = at ~= nil and at > RIM.far - (SM.far and RIM.slack or 0)
  -- (red is the circle's own: with none drawn, by F9, the oval isn't red, even with them turned off mid-aim)
  if not (cfg.memory and own_circle) then SM.red = false end
  -- (would: a mark but for its own switch, which only hides it: the arc's length goes by this, TAIL.stop, so a throw or
  -- a close shot with its oval off still stops at the landing, with no "C" past it: the review's)
  local would = sh ~= nil and not ((sh.how == 'slope' or sh.how == 'map') and SM.far) and not h.arc_only
    and cfg.ring ~= 4
  local mark = would and own_oval
  MARK.top, MARK.g = nil, nil
  -- (1.2.6 build 2: an oval only on the ground, for what's aimed straight at what it hits, the Speargun and the knife
  -- (ground). The user: its oval "gets kinda obstructive" on direct hits, "it would be whatever if oval only appears on
  -- the ground". Where it would stand up to face you (MARK.face: the crosshair on something 1.5 m or more over the
  -- ground), it isn't drawn; the arc still ends there and its blast circle stays. Build 3: only once that's held a
  -- quarter second, either way (MARK.ground). face: lying flat, always: shown, or for when it's back)
  local face = nil
  if mark and (h.ground or h.w.ground) and not guided and cfg.arc then
    MARK.face(sh, now, dt)
    if MARK.ground(sh, now) then mark = false end
    face, MARK.f = 0, 0
  end
  local on_top = MARK.over(h, sh, at, now) and not guided and cfg.arc and (mark or (dud == true and own_oval))
    and not AIM.first
  local top = on_top and TOP.begin(c)
  if not guided and cfg.arc then
    -- (its own arc off: wiped as in first person, so a mark drawn on our own line object leaves no arc behind)
    if cfg.show_arc == false or (AIM.first and not cfg.arc_first) or not own_arc then
      wipe_lines(c)
    else
      draw_arc(pts, dud and L.p[5] or (sh and TAIL.stop(h, sh, would)) and sh.s or pts[#pts][5], c, now)
      S.drawn = true
    end
    if mark then
      draw_mark(sh.p, c, SM.red and 'red' or 'target', top, face or MARK.face(sh, now, dt))
      if not top then S.drawn = true end
    elseif dud and cfg.ring ~= 4 and own_oval then
      draw_mark(L.p, c, 'dud', top)
      if not top then S.drawn = true end
    end
  end
  local used = 0
  -- (nothing for a guided Commando: the rocket flies to the laser, which nothing readable places, and the circle could
  -- only sit on the crosshair, far from it on a quick turn: the user's screenshot: "misleading". HUD+ drew none)
  if sh and cfg.memory and r > 0 and not guided and own_circle then
    local rf = sh.faint or r
    local red = ME.x ~= nil and LAND.red_at(dist(sh.p, { ME.x, ME.y, ME.z }), rf, sh.how, SM.red)
    SM.red = red
    local depth = sh.how == 'burst' and 2 * rf or rf > DEPTH.big_r and min(DEPTH.big, 2 * rf)
                  or min(DEPTH.max, max(DEPTH.min, DEPTH.k * rf))
    if C.huds_on() then depth = max(depth, 2 * rf) end
    local tex_out = chef.decal_tex and chef.decal_tex('outer', red)
                    or (cfg.style ~= 1 and (red and PIC.rim_red or PIC.rim) or (red and PIC.disc_red or PIC.disc))
    local tex_in  = chef.decal_tex and chef.decal_tex('inner', red) or tex_out
    local rs = (chef.cfg and chef.cfg.ring_style) or 1
    local q_out = (rs == 1) and q_down_yaw(now * 0.45) or (rs == 3 and q_down_yaw(-now * 0.38) or Q_DOWN)
    local q_in  = (rs == 3) and q_down_yaw(now * 0.55) or Q_DOWN
    turned_at('faint', tex_out, sh.p, rf, q_out, depth)
    if C.faint and C.faint.out then C.Glow.seen(C.faint, at, dt, now) end
    turned_at('solid', tex_in, cfg.core and (h.solid or 0) < C.inner_most * rf and sh.p or nil, h.solid, q_in, depth)
    if C.solid and C.solid.out then C.Glow.seen(C.solid, at, dt, now) end
    chain(nil)
  else
    park(C.faint)
    park(C.solid)
    -- (the paint along the arc stands in for the circles: off with them, F9's row for all or this one's own)
    if h.w.ring_only or guided or dud or sh or L.p or r <= 0 or r > LAND.paint_r or not (cfg.memory and own_circle) then
      used = chain(nil)
    else
      used = chain(pts, r, L.floor, c)
    end
  end
  if top then TOP.finish() else TOP.clear() end
  return used
end

-- The grenade or ball in your hand: this frame's throw, drawn as any shot is. x: the point aimed at; it says where the
-- ground is, not where the throw goes. A new one starts on your step as it stands, not the last throw's on its way
-- back.
function TH.show(f, c, x, now, dt, point)
  if not ME.x then return end
  local k = f.k
  local fx, fy, fz = view(c)
  local l = sqrt(fx * fx + fy * fy)
  if l < 1e-6 then return end
  local hx, hy = fx / l, fy / l
  local pitch = atan2(fz, l)
  local up = pitch + (k.lift or TH.lift)
  local cu, su = math.cos(up), math.sin(up)
  local want = TH.step_of(my_velocity(), hx * cu, hy * cu, su)
  if TH.shown_f ~= f then TH.shown_f, TH.p = f, want end
  TH.p = TH.p + (want - TH.p) * min(1, dt / TH.ease)
  local ahead, right, over = TH.start(pitch, k.hand)
  local hp = hand()
  if hp then over = over + min(0, hp[3] - ME.z - TH.crouch) end
  local from = { ME.x + hx * ahead + hy * right, ME.y + hy * ahead - hx * right, ME.z + over }
  local aim = { from[1] + hx * cu * TH.range, from[2] + hy * cu * TH.range, from[3] + su * TH.range }
  local cook = k.fuse and k.cook ~= false and TH.cook_of(f, now) or nil
  local life = k.fuse and k.fuse - TH.early - (cook and now - cook or 0) or nil
  TH.b = { v = TH.speed(k.d, TH.p) * (TH.armour[WEAP.armour or ''] or 1), k = 0, g = 1, damp = k.damp, life = life,
           expire = k.fuse ~= nil, close = k.ball or k.c4 or k.d < 10 }
  TH.h = { w = { name = (k.ball or k.c4) and k[2] or 'Grenade: ' .. k[2] }, b = TH.b, solid = k.solid or 0,
           faint = k.faint or 0, arc_only = k.c4, thrown = true, per = k.per, ground = k.ground }
  local pts, ends = arc(c, from, TH.b, aim, cfg.len, nil, true)
  -- (its fuse ends under your feet and the point you see: it hit the ground first, whatever the ground's not known to
  -- say)
  if ends == 'life' and pts[#pts][3] < min(ME.z, x and x[3] or ME.z) then TH.b.expire = false end
  local L = landing(pts, ends, x, c, now, TH.h)
  L.kept = XH.kept
  AIM.pts, AIM.L, AIM.first, AIM.exact, AIM.how, AIM.cam_d, AIM.pose = pts, L, false, true, 'throw', nil, WEAP.last_pose
  local used = show(TH.h, L, pts, c, now, dt, false)
  aim_log(now, c, TH.h, pts, L, used, point)
end
-- which of C4's gates (above, at TH) is shut, in words; nil: none. Fields only through the checked way: on an object
-- that's there and still of that type, and only those its type declares
function TH.c4_shut(s, me)
  local k = TH.c4
  for _, f in ipairs(TH.live) do
    if f.hand and not f.out then return 'a grenade in your hand' end
  end
  local hp = hand()
  if not hp then return 'no hand to measure from' end
  if not GUN.nearest(k[1], hp, k.reach) then return 'no detonator at your hand' end
  if GUN.nearest(k.giga, hp, TH.hand) then return 'a Giga at your hand' end
  local why = 'no C4 of yours carried'
  for goid, o in pairs(WEAP.objs) do
    -- (hosting, a teammate's is listed as yours: its owner field says whose, as in_hand asks)
    local own = o.w and o.w.id == k.id and still(s, goid, o.w) and { wfield(s, goid, o.w, WF.owner) }
    if own and (own[1] == nil or me == nil or peer_text(own[1]) == peer_text(me)) then
      local v = wfield(s, goid, o.w, WF.carry)
      if type(v) == 'number' and v % 4 == 0 then
        local m = tonumber(wfield(s, goid, o.w, WF.options))
        if m and floor(m / 256) % 4 == 0 then return nil end
        why = 'not in deploy mode'
      end
    end
  end
  return why
end
-- each frame: C4 up, aimed and every gate open: what TH.show draws, else nil. It costs a table read unless your hand
-- pose is C4's
function TH.c4_on(now, s, aiming, left, me)
  local k = TH.c4
  if WEAP.last_pose ~= k.pose then k.f = nil return nil end
  if left then k.f, k.at = nil, now return nil end
  if not (aiming and cfg.nades and s and ME.x) or (k.at and now - k.at <= k.rearm) then k.f = nil return nil end
  local why = TH.c4_shut(s, me)
  if why then
    once('c4 ' .. why, '[%.1f] C4: no arc: %s', T(now), why)
    k.f = nil
    return nil
  end
  k.f = k.f or { k = k, born = now }
  return k.f
end

local started = false
local function start()
  started = true
  CS.start()
  local k = chef.load_table and chef.load_table('kinds') or nil
  local known = {}
  if type(k) == 'table' then
    for id, kind in pairs(k) do
      if type(id) == 'string' and type(kind) == 'string' then
        SH.kinds[id] = kind
        known[#known + 1] = id .. '=' .. kind
      end
    end
  end
  local p = chef.load_table and chef.load_table('poses') or nil
  local poses = {}
  if type(p) == 'table' then
    for pose, list in pairs(p) do
      local n = tonumber(pose)
      if n and type(list) == 'string' then
        local l = {}
        for id in string.gmatch(list, '%x+') do if BY_ID[id] then l[#l + 1] = id end end
        if #l > 0 then LEARN.poses[n] = l poses[#poses + 1] = pose .. '=' .. table.concat(l, ' ') end
      end
    end
  end
  -- (build: 1.2.4 was rebuilt under its own number, never uploaded in between: this tells the logs of the two apart)
  log('Landing Probe %s (test build) on %s %s, game %s; %d weapons; projectile kinds known: %s; poses learned: %s; '
    .. 'build %s', M.version, tostring(chef.loader), tostring(chef.loader_version),
    tostring(chef.call('Application.build_identifier')),
    #WEAPONS, #known > 0 and table.concat(known, ' ') or 'none', #poses > 0 and table.concat(poses, ' ') or 'none',
    '7 of 2026-11-05 (the release: build 5 plus a throw\'s start crouched or lying down at your hand\'s height, and '
    .. 'that height in the throw lines)')
end

-- Your camera's distance from your hand tells a real aim: an aim brings the camera in to your shoulder, right mouse
-- on the map doesn't. The user's logs (1080 aim lines, 2026-11-02): past 0.6 s of an aim, 93 % within 2.6 m (median
-- 1.4-2.0 m by weapon), hardly any between 2.6 and 3.5 m; with right mouse on the map, 3.7-4.5 m. (Logged each second
-- while F9 is open, with Debug log on: the lead for an aim there, where the mouse can't be read.)
local ZOOM = { near = 2.6, far = 3.5 }
function ZOOM.d(c)
  local hp = c and hand()
  return hp and dist(hp, { c.x, c.y, c.z }) or nil
end

-- The weapon wheel open, as far as its bit's believed (AIMF.wheel_check)
function AIMF.wheel_open() return AIMF.wheel == true and not AIMF.wheel_off end
-- The game's aim (AIMF, above) this frame, while right mouse is up: down, it's right mouse's say, as ever. menu: F9 is
-- open, where Chef reads the mouse as up, so no let-go is seen there. A let-go of right mouse ends a mouse aim on that
-- frame, and the flag trails the button either way (set a frame late on a quick tap, clear a frame or more late after
-- a hold): from the let-go (let) the flag counts again only once it has read clear AIMF.calm s after being seen set,
-- or with AIMF.rise s gone by and it never set; or once it has lasted AIMF.wait s with the wheel shut (toggle aim: the
-- game keeps the aim with the button up; learned for the mission, AIMF.toggle, so later let-goes keep the arc at once).
-- Never with F9's "Controller and toggle aim" off, or once AIMF.check has dropped the flag: then it isn't read at all
-- (crosshair()), and ads is nil
function AIMF.aim(now, right, menu)
  local f = AIMF.ads == true
  if not menu then
    local was = AIMF.was == true
    if was ~= right then AIMF.r_at = now end
    AIMF.was = right
    if right then
      AIMF.let = nil
      return AIMF.alone(now, false)
    end
    if was then AIMF.let, AIMF.seen, AIMF.clear = now, false, nil end
  end
  local out = f
  if AIMF.let then
    out = false
    if f then
      AIMF.seen, AIMF.clear = true, nil
      if AIMF.wheel_open() then
        AIMF.let = now                                        -- (the wheel's time is no toggle's)
      elseif AIMF.toggle or now - AIMF.let >= AIMF.wait then
        if not AIMF.toggle then
          AIMF.toggle = true
          log('[%.1f] aim: the game kept your aim %.2f s after right mouse was let go: toggle aim, so the arc '
            .. 'stays with the game\'s word', T(now), now - AIMF.let)
        end
        AIMF.let, out = nil, true
      end
    else
      AIMF.clear = AIMF.clear or now
      if now - AIMF.clear >= AIMF.calm and (AIMF.seen or now - AIMF.let >= AIMF.rise) then AIMF.let = nil end
    end
  end
  return AIMF.alone(now, out)
end
-- an aim by the game alone: since, when it began (said); drawn, its first frame with an arc (AIMF.check)
function AIMF.alone(now, out)
  if not out then
    AIMF.since, AIMF.drawn = nil, nil
  elseif not AIMF.since then
    AIMF.since = now
    if AIMF.said < AIMF.cap then
      AIMF.said = AIMF.said + 1
      debug('[%.1f] aim by the game alone (no right mouse: a controller, toggle aim, another aim key or F9 open)',
        T(now))
    end
  end
  return out
end
-- The wheel's bit, believed only as the aim's is: read set with right mouse held and the camera in to your shoulder (a
-- real aim) for AIMF.wheel_max s in all, it isn't the wheel in this game version (an update moved the bits), and goes
-- unused for the mission, said: so it can never hide every arc. c: the camera
function AIMF.wheel_check(now, dt, right, c)
  if AIMF.wheel_off or not (AIMF.wheel and right) then return end
  local d = ZOOM.d(c)
  if not (d and d < ZOOM.near) then return end
  AIMF.wheel_t = AIMF.wheel_t + dt
  if AIMF.wheel_t >= AIMF.wheel_max then
    AIMF.wheel_off = true
    log('[%.1f] aim: the game\'s weapon wheel flag read set %.1f s while you aimed: not the wheel in this game '
      .. 'version, so it isn\'t used for the rest of this mission', T(now), AIMF.wheel_t)
  end
end
-- each change of the flag, with the mouse's (how far the game's word trails the button: for the next log), and the
-- weapon wheel opening; Debug log, AIMF.cap lines a mission
function AIMF.note(now, right, menu)
  if not cfg.debug then return end
  local a, w = AIMF.ads, AIMF.wheel_open()
  if w and not AIMF.wheel_was and AIMF.said < AIMF.cap then
    AIMF.said = AIMF.said + 1
    debug('[%.1f] the weapon wheel is open: no arc', T(now))
  end
  AIMF.wheel_was = w
  if a == AIMF.last then return end
  local was = AIMF.last
  AIMF.last = a
  if was == nil or a == nil or AIMF.said >= AIMF.cap then return end
  AIMF.said = AIMF.said + 1
  debug('[%.1f] aim flag %s; %s', T(now), a and 'on' or 'off', menu and 'F9 open (no mouse)'
    or fmt('right mouse %s, %s %.2f s ago', right and 'down' or 'up', right and 'pressed' or 'let go',
      now - (AIMF.r_at or now)))
end
-- Each frame of an aim by the game alone with a weapon in your hands (h): read set with the camera out at hip distance
-- (over ZOOM.far from your hand, the map's and never an aim's past AIMF.settle s from the aim's first arc; first person
-- is always in), not seated (the Battlement's camera is its own), it isn't your aim. Past AIMF.far_max s of that, and
-- over twice the time it read with the camera in, it's dropped for the mission (a game update that moved the bit), and
-- said: right mouse alone, as till 1.2.2. A wrong drop (a vehicle's camera?) costs one mission. cam_d: the camera from
-- your hand
-- (1.2.4's second build: seated in a vehicle, a seat's camera sits 4-7 m from your hand while you aim from it, so
-- nothing counts there; the user's pad lost every weapon arc for the rest of a mission after 5 s of a passenger seat's
-- aim)
function AIMF.check(now, dt, h, cam_d)
  if AIMF.off or not (AIMF.since and cam_d) or h.w.seat or AIMF.seat then return end
  AIMF.drawn = AIMF.drawn or now
  if now - AIMF.drawn < AIMF.settle then return end
  if cam_d > ZOOM.far then AIMF.far = AIMF.far + dt elseif cam_d < ZOOM.near then AIMF.near = AIMF.near + dt end
  if AIMF.far >= AIMF.far_max and AIMF.far > 2 * AIMF.near then
    AIMF.off = true
    log('[%.1f] aim: the game\'s aim flag read set %.1f s with the camera out at hip distance (%.1f s with it in): '
      .. 'not your aim in this game version, so weapon arcs go by right mouse alone for the rest of this mission',
      T(now), AIMF.far, AIMF.near)
  end
end
-- A flag AIMF.check dropped, believed again (1.2.4's second build): read set with no right mouse and the camera in at
-- your shoulder (ZOOM) AIMF.revive_after s in a row, a real aim by the game, at most AIMF.revive_max times a mission.
-- The drop came from vehicles' seats in play, which no longer count toward it; a seat that doesn't say so would still
-- have cost the pad its arcs for the rest of the mission, dead and back again too, without this. raw: the aim bit as
-- read
function AIMF.revive(now, dt, right, c)
  if not AIMF.off or AIMF.revived >= AIMF.revive_max or cfg.aim_flag == false then AIMF.back_t = 0 return end
  local d = AIMF.raw == true and not right and ZOOM.d(c)
  if not (d and d < ZOOM.near) then AIMF.back_t = 0 return end
  AIMF.back_t = AIMF.back_t + dt
  if AIMF.back_t < AIMF.revive_after then return end
  AIMF.off, AIMF.far, AIMF.near, AIMF.back_t, AIMF.revived = nil, 0, 0, 0, AIMF.revived + 1
  log('[%.1f] aim: the game\'s aim flag believed again: up %.1f s with the camera in at your shoulder and no right '
    .. 'mouse, a real aim', T(now), AIMF.revive_after)
end
-- Right mouse held (right): an aim? (1.2.4's second build) Once the game's aim flag has followed right mouse (proven,
-- kept for the game's run since build 3), a hold it doesn't follow isn't one: in the FRV's driver's seat right mouse
-- drew the weapon's arc
-- and circles with the flag clear all along (the user's vehicle test, 2026-11-03, marks 17-20), and a passenger seat's
-- aim raised it with the press. Before that, with the flag not read or not believed, or once it hasn't followed a real
-- aim (mouse_off), right mouse alone, as ever. That check: right mouse held with the camera in at your shoulder (a real
-- aim, ZOOM) and the flag clear AIMF.miss_max s in a row: it isn't following your aim (a game update?), said. A
-- knockdown with aim held reads the same (the user's world 19, 20:46:08, mid-reload: build 2 kept right mouse alone
-- for the rest of the mission, and the driver's seat and a tapped map drew again), so the flag up with right mouse
-- held, the next real aim (1.0 s later there), believes it again, said, AIMF.mouse_back_max times a mission; past
-- that, right mouse alone till the mission ends. The press itself: the flag rose 0.01 s after it on every logged mouse
-- aim but one (0.15 s, with a weapon swap), so the arc waits for it, a frame
function AIMF.mouse(now, right, c)
  if not right then AIMF.miss_since = nil return false end
  local a = AIMF.ads
  if a == true then
    if AIMF.mouse_off and AIMF.mouse_back < AIMF.mouse_back_max then
      AIMF.mouse_off, AIMF.mouse_back = false, AIMF.mouse_back + 1
      log('[%.1f] aim: the game\'s aim flag follows right mouse again: believed again (%d of %d times a mission)',
        T(now), AIMF.mouse_back, AIMF.mouse_back_max)
    end
    AIMF.proven, AIMF.miss_since = true, nil
    return true
  end
  if a == nil or not AIMF.proven or AIMF.mouse_off then AIMF.miss_since = nil return true end
  -- (in first person the camera's always within AIMF.first m of your hand, aiming or not: no word on an aim there, the
  -- review's: right mouse held through a sprint or a swap would have dropped the flag)
  local d = ZOOM.d(c)
  if not (d and d > AIMF.first and d < ZOOM.near) then AIMF.miss_since = nil return false end
  AIMF.miss_since = AIMF.miss_since or now
  if now - AIMF.miss_since < AIMF.miss_max then return false end
  AIMF.mouse_off = true
  log('[%.1f] aim: right mouse held %.1f s with the camera at your shoulder and the game\'s aim flag clear: it isn\'t '
    .. 'following your aim in this game version, so right mouse alone counts %s', T(now), now - AIMF.miss_since,
    AIMF.mouse_back < AIMF.mouse_back_max and 'till the flag follows an aim again' or 'for the rest of this mission')
  return true
end
-- (Debug) seated in a vehicle or not, as the flag says, each change, with what this mod sees then: to read the seat in
-- every vehicle's seats in the next test (AIMF.seat_cap lines a mission)
function AIMF.seat_note(now, c)
  local s = AIMF.seat
  if s == nil or s == AIMF.seat_was then return end
  AIMF.seat_was = s
  if not cfg.debug or AIMF.seat_said >= AIMF.seat_cap then return end
  AIMF.seat_said = AIMF.seat_said + 1
  local d = ZOOM.d(c)
  debug('[%.1f] seated: %s (the game\'s flags word 2, 4th digit); camera %s m from your hand, hand pose %s, aim flag '
    .. '%s', T(now), s and 'yes' or 'no', d and fmt('%.1f', d) or '?', tostring(WEAP.last_pose), tostring(AIMF.raw))
end
-- the trigger field of the weapon in your hands (h) reads held: it fired, by whatever fires it, a controller's trigger
-- as well as the left button. Only on its object, there and of its type, when its type declares the field
function AIMF.trig(s, h)
  local o = h and h.goid and WEAP.objs[h.goid]
  if not (s and o and o.w == h.w and fields_of(h.w)[WF.held.id] and still(s, h.goid, h.w)) then return false end
  local v = wfield(s, h.goid, h.w, WF.held)
  return v == true or (type(v) == 'number' and v ~= 0)
end

-- The reload (1.2.4; the user, 2026-11-03: the Recoilless, the Airburst and the Epoch, and no other weapon): no arc
-- while it reloads, and with the aim still held it's back the moment the reload's done, with no new press. The game's
-- aim flag stays set right through it, so the weapon's own reload stage (WF.reload) says, as the user's 1.2.4 test read
-- it (2026-11-03 16:22-16:53, 21 reloads): 0 ready; 4 as a reload begins (standing) and again as it ends (still
-- kneeling), 5 loading (kneeling). The Recoilless and the Epoch 0 -> 4 -> 5 -> 4 -> 0, back to 0 as you stand up
-- (now and then 0 -> 5 or 5 -> 0); the Airburst reloads standing, 0 -> 4 for about 4.5 s -> 0. 1.2.4's first build also
-- wanted the muzzle down at your feet, which the Airburst's never is ("airburst isnt fixed at all"), learned the value
-- it fired at, which a click mid-reload taught wrong (the Epoch back while still kneeling), and settled 0.1 s at each
-- aim's start (aim spammed mid-reload flashed the arc). Build 2 took any value but 0 for a reload; the user's test of
-- it (2026-11-03 19:27-20:50, 75 reloads, 14 cut short) read 1 too: a reload cut short once loading's begun (a dive, a
-- melee, a swap, a knockdown) sits at 1, paused, till the next reload goes on from there (1 -> 5, now and then
-- 1 -> 4), whatever happens meanwhile (dead and picked up again too). Build 2 hid all that time ("vanish fully ...
-- until i finish the reload"). So (build 3): RLD.moving's values, 4 and 5, a reload in motion, the trigger not held
-- (the Epoch's charge), hide from an aim's first frame; 1, 0 and any value never logged draw, as before 1.2.4 if it
-- ever goes wrong. A teammate's reload of your weapon reads the same and hides it too. Two checks, logged: RLD.max s
-- hidden while you aim (no reload took over 7.6 s) is no reload, and the arc's back for the rest of that one (RLD.gave,
-- till the value changes: build 2 turned the rule off for the mission there, and one paused reload did that in the
-- user's world 7);
-- over RLD.flips changes of the value inside a second (a reload changes it at most about every 0.3 s) would strobe the
-- arc, and turns the rule off for that weapon for the mission (off). v: this frame's read; last: the last value said,
-- by object; t: s hidden this reload, aimed; hiding, w: hidden now, and whose; flips: by weapon row, the times its
-- value last changed; n: lines said.
local RLD = { off = {}, v = nil, last = {}, t = 0, hiding = false, w = nil, max = 12, flips = 6, ch = {}, n = 0,
              cap = 200, moving = { [4] = true, [5] = true }, gave = {} }
function RLD.world()
  RLD.off, RLD.v, RLD.last, RLD.t, RLD.hiding, RLD.w, RLD.ch, RLD.n = {}, nil, {}, 0, false, nil, {}, 0
  RLD.gave = {}
end
-- (Debug, RLD.cap lines a mission at most: a field never read in play before, flickering, can't flood the log)
function RLD.say(f, ...)
  if RLD.n >= RLD.cap then return end
  RLD.n = RLD.n + 1
  debug(f, ...)
end
-- the arc's start, the muzzle where it's known, this frame: how far over your feet; nil: not known
function RLD.dz()
  local p = AIM.from
  return p and ME.z and p[3] - ME.z or nil
end
-- not hidden this frame (a hiding that ends is said: the weapon reloaded, or another in your hands now). w: the weapon
-- in your hands, if any
function RLD.shown(now, w)
  if RLD.hiding then
    if RLD.w == w then
      local v = RLD.v
      RLD.say('[%.1f] the %s: %s (reload stage %s): its arc is back', T(now), w and w.name or '?',
        v == 0 and 'reloaded' or v == 1 and 'its reload paused' or v == nil and 'no reload stage read'
          or RLD.moving[v] and 'shown mid-reload' or 'a value no reload reads', tostring(v))
    else
      RLD.say('[%.1f] the %s: no longer hidden for its reload: it isn\'t the weapon in your hands now', T(now),
        RLD.w and RLD.w.name or '?')
    end
  end
  RLD.hiding, RLD.t = false, 0
  return false
end
-- each change of a weapon's value, and the second's count of them: past RLD.flips it isn't a reload (RLD, above)
function RLD.flip(w, now)
  local ch = RLD.ch[w] or {}
  RLD.ch[w] = ch
  ch[#ch + 1] = now
  while ch[1] and now - ch[1] > 1 do table.remove(ch, 1) end
  if #ch <= RLD.flips then return false end
  RLD.off[w] = true
  log('[%.1f] the %s changed its reload stage %d times inside a second: no reload does, so its arc no longer hides '
    .. 'for one this mission', T(now), w.name, #ch)
  return true
end
-- this frame, aimed: is the weapon in your hands (h) reloading, so nothing's drawn? dt: this frame's; trig: its
-- trigger reads held
function RLD.on(s, h, now, dt, trig)
  local w = h.w
  RLD.v = nil
  if not (w.kneel and s and h.goid) or RLD.off[w] or not fields_of(w)[WF.reload.id] then return RLD.shown(now, w) end
  local o = WEAP.objs[h.goid]
  if not (o and o.w == w and still(s, h.goid, w)) then return RLD.shown(now, w) end
  local v = wfield(s, h.goid, w, WF.reload)
  if v == true then v = 1 elseif v == false then v = 0 end
  v = tonumber(v)
  RLD.v = v
  local dz = RLD.dz()
  local last = RLD.last[h.goid]
  if v ~= last then
    RLD.say('[%.1f] the %s: reload stage %s -> %s (trigger %s, muzzle %s m over your feet)', T(now), w.name,
      tostring(last), tostring(v), trig and 'held' or 'not held', dz and fmt('%.1f', dz) or '?')
    RLD.last[h.goid] = v
    RLD.gave[w] = nil
    if last ~= nil and RLD.flip(w, now) then return RLD.shown(now, w) end
  end
  if v == nil or not RLD.moving[v] or trig or RLD.gave[w] then return RLD.shown(now, w) end
  RLD.t = RLD.t + dt
  if RLD.t > RLD.max then
    RLD.gave[w] = true
    log('[%.1f] the %s: hidden %d s while you aimed it, its reload stage at %s: no reload takes that long, so its '
      .. 'arc shows for the rest of this one', T(now), w.name, RLD.max, tostring(v))
    RLD.hiding = false
    return RLD.shown(now, w)
  end
  if not (RLD.hiding and RLD.w == w) then
    RLD.hiding, RLD.w = true, w
    RLD.say('[%.1f] the %s reloads (reload stage %s; muzzle %s m over your feet): no arc till it\'s done', T(now),
      w.name, tostring(v), dz and fmt('%.1f', dz) or '?')
  end
  return true
end

-- The map (F9's Map key, Tab by default) is up while its key's held, and right mouse there moves its cursor and
-- places markers: no aim. A quick tap leaves it up (the user opens it both ways) until the key's pressed again, or
-- Esc, or what the game closes it for (the user, 2026-11-03: diving, sprinting, firing, being shot at or staggered):
-- the left button; the default keys of sprint, dive, vault, the stratagem menu and a grenade (bindings can't be
-- read); a real aim (right mouse with the camera come in: ZOOM, as the map doesn't zoom it); and the view's heading
-- turning past MAPK.turn deg, as with the map up the mouse moves its cursor, not the view (the heading alone: the map
-- coming up tilts the view down at it). Since 1.2.4's second build a mouse aim also needs the game's aim flag, which
-- the map never raises, so this matters most with that flag off (AIMF). Past MAPK.most s with no word of it,
-- it's taken as down. Each way out errs toward down: a map taken as down too soon only shows the arc under it, as
-- 1.2.0 did; one taken as up too long would hide the arc.
local MAPK = { tap = 0.3, turn = 5, most = 60, keys = { 'left shift', 'left alt', 'space', 'left ctrl', 'g' },
               out = { 'escape', 'esc' } }
function MAPK.reset() MAPK.open, MAPK.was, MAPK.closing, MAPK.at, MAPK.blind = nil, nil, nil, nil, nil end
function MAPK.leave(now, c, held)
  local fx, fy, fz = view(c)
  MAPK.open, MAPK.since, MAPK.view = true, now, { fx, fy, fz }
  debug('[%.1f] map: left up by a tap (%s)', T(now), held and fmt('held %.2f s', held) or 'within a frame')
end
-- F9 was open: the game saw every key meanwhile (its Esc closes the game's map too), this mod none of them. A map left
-- up is taken as down, and the key as it is now: held through F9, it's no new press, and reads as down till let go.
function MAPK.after_menu()
  MAPK.blind, MAPK.open = nil, nil
  local k = cfg.map_key
  local d = k ~= 'off' and chef.key_down ~= nil and chef.key_down(k) == true
  MAPK.was, MAPK.closing = d, d or nil
end
-- why a map left up is down now, or nil (left, right: the buttons down this frame; game: the game says you aim, AIMF).
-- The game's aim flag itself counts too (game is false while right mouse is down): a tap of the key while you aim from
-- a passenger seat, the camera 4-7 m out, was left up till you turned (1.2.4 b3's review); on the map it stays clear
function MAPK.shut(now, c, left, right, game)
  if left then return 'you fired' end
  if game or AIMF.ads == true then return 'you aimed (the game says so)' end
  if now - MAPK.since > MAPK.most then return fmt('%d s on', MAPK.most) end
  if chef.key_pressed then
    for _, k in ipairs(MAPK.out) do
      if chef.key_pressed(k) == true then return k end
    end
  end
  for _, k in ipairs(MAPK.keys) do
    if chef.key_down(k) == true then return k end
  end
  if right then
    local d = ZOOM.d(c)
    if d and d < ZOOM.near then return fmt('you aimed (the camera in to %.1f m)', d) end
  end
  -- (the heading only, 1.2.4's second build: the map coming up tilts the view 5-9 deg down at it, and that took every
  -- tapped map as down within a second, the user's log of 2026-11-03 18:41-18:44: 11 taps, 11 "the view turned")
  local fx, fy = view(c)
  local v = MAPK.view
  local la, lb = sqrt(fx * fx + fy * fy), sqrt(v[1] * v[1] + v[2] * v[2])
  if la < 1e-3 or lb < 1e-3 then return nil end
  local cos = (fx * v[1] + fy * v[2]) / (la * lb)
  if cos < math.cos(math.rad(MAPK.turn)) then
    return fmt('the view turned %.0f deg', math.deg(math.acos(max(-1, min(1, cos)))))
  end
  return nil
end
-- is the map up?
function MAPK.up(now, c, left, right, game)
  local k = cfg.map_key
  if k == 'off' or not chef.key_down then MAPK.reset() return false end
  local down = chef.key_down(k) == true
  local hit = not down and chef.key_pressed ~= nil and chef.key_pressed(k) == true
  local was = MAPK.was
  MAPK.was = down
  if down and not was then
    -- (pressed: a map left up goes down, and holding on doesn't bring it back; else it's up)
    if MAPK.open then
      MAPK.open, MAPK.closing = nil, true
      debug('[%.1f] map: down (%s again)', T(now), k)
    else
      MAPK.at, MAPK.closing = now, nil
    end
  elseif was and not down then
    local held = now - (MAPK.at or now)
    if not MAPK.closing and held < MAPK.tap then MAPK.leave(now, c, held)
    elseif not MAPK.closing then debug('[%.1f] map: held %.2f s', T(now), held) end
    MAPK.closing = nil
  elseif hit and not was then
    -- (a tap inside one frame: pressed, never seen down)
    if MAPK.open then
      MAPK.open = nil
      debug('[%.1f] map: down (%s again)', T(now), k)
    else
      MAPK.leave(now, c, nil)
    end
  end
  -- (held while the game's aim flag is up, it's no map: the game doesn't bring the map up during an aim, and Tab hid
  -- the arc while it was held, the user's find on build 2: "since aiming doesnt show map". The flag itself, as `game`
  -- is false while right mouse is down; on the map it stays clear, right mouse or not)
  if down then return not MAPK.closing and not (game or AIMF.ads == true) end
  if MAPK.open then
    local why = MAPK.shut(now, c, left, right, game)
    if why then
      MAPK.open = nil
      debug('[%.1f] map: taken as down: %s', T(now), why)
    end
  end
  return MAPK.open == true
end

-- The hellpod's drop: your Helldiver rides it down far faster than any jump or ledge (a 20 m fall lands at 20 m/s), and
-- right mouse there is no aim, nor for FALL.hold s after: nothing to shoot or throw yet. Only a fall that lasts
-- FALL.need s: a jump in where you are (a Warp Pack blink down a ledge, found again elsewhere) fills the 0.25 s speed
-- window for no longer than that. Drops logged: 200-350 m/s for 2-3 s.
-- And the pod's view (1.2.4's second build): the pod sits a second or two after you spawn in it, and falls for
-- FALL.need s before FALL says so, and in that gap the arc and its ring were drawn from 130-330 m up, on each aim press
-- (the user's clip "hellpod", 2026-11-03, the Grenade Pistol; 5 such aim lines in their logs; mouse only, as a
-- controller's aim waits for the game's flag, which a pod never sets). Its camera rides 13-38 m from your hand; on foot
-- no aim had it past 7.1 m in 17,867 logged (the Recoilless; every other weapon 5.1). So past FALL.cam m nothing in
-- your hand is drawn: a view you don't aim from. A seat (the Grenadier Battlement) keeps its own camera, never logged:
-- not asked
local FALL = { fast = 25, need = 0.4, hold = 1.5, till = 0, cam = 10 }
-- is the camera (c) over FALL.cam m from your hand this frame? (each stretch of it said, Debug)
function FALL.far(c, now)
  local d = ZOOM.d(c)
  local far = d ~= nil and d > FALL.cam
  if far and not FALL.far_was then
    debug('[%.1f] no arcs: the camera is %.1f m from your hand (a hellpod\'s view?)', T(now), d)
  end
  FALL.far_was = far
  return far
end
function FALL.on(now)
  local v = my_velocity()
  if v and v[3] < -FALL.fast then
    FALL.since = FALL.since or now
    FALL.peak = min(FALL.peak or 0, v[3])
    if now - FALL.since >= FALL.need then
      FALL.from = FALL.from or FALL.since
      FALL.till = now + FALL.hold
    end
  else
    FALL.since = nil
    if FALL.from and now >= FALL.till then
      debug('[%.1f] a drop: down at up to %.0f m/s for %.1f s, no arcs meanwhile', T(now), -FALL.peak,
        FALL.till - FALL.hold - FALL.from)
      FALL.from = nil
    end
    if not FALL.from then FALL.peak = nil end
  end
  return now < FALL.till
end

local function new_world(wid, now)
  -- the old world's units and objects went with it (nothing of them is touched); Chef removed this addon's decals and
  -- our light; our line object went with its world (never called again: the next frame that draws on top makes this
  -- world's)
  BR.close(now)                                                       -- (first: its lines are on the old world's clock)
  TH.world(now)
  RLD.world()
  BOMB.finish(now)
  S.world, S.t0, S.drawn = wid, now, false
  ME.t0, ME.net = now, nil
  ME.unit, ME.node_u, ME.node = nil, nil, nil
  ME.pose_frame, ME.pose_unit, ME.pose_value = -1, nil, nil
  TOP.wid, TOP.obj, TOP.used = nil, nil, false
  C.pool, C.n, C.pics, C.faint, C.solid, C.no_huds = {}, 0, nil, nil, nil, false
  C.Glow.world(wid)
  RIM.m, RIM.fov_said = nil, false
  SM.p, SM.s, SM.held, SM.last = nil, nil, false, nil
  GUN.w, GUN.u, GUN.node, WEAP.mask, WEAP.said_you = nil, nil, nil, nil, nil
  GUN.was, GUN.nodes, WEAP.reads = {}, setmetatable({}, { __mode = 'k' }), nil
  for _, w in ipairs(WEAPONS) do w.no_hand = nil end
  CS.world()
  JMP.p = nil
  SH.pending, SH.follow, SH.seen = {}, {}, {}
  WEAP.objs, WEAP.next, WEAP.cur, WEAP.queue, WEAP.avatar, WEAP.swap = {}, 0, nil, {}, nil, nil
  LEARN.watch = nil
  GM.cells, GM.n, GM.last, GM.feet, GM.sweep_at = {}, 0, nil, nil, 0
  MAP.reset()
  LIP.list, LIP.last, LIP.at, LIP.clear, LIP.clear_z = {}, nil, 0, {}, {}
  XH.last, XH.good, XH.said = nil, nil, 0
  XH.kept, XH.unsaid = nil, 0
  AIM.h, AIM.pose, AIM.how = nil, nil, nil
  AIM.map = nil
  MAPK.reset()
  FALL.till, FALL.peak, FALL.since, FALL.from = 0, nil, nil, nil
  -- (the game's aim, AIMF: all of it a mission's, what it learned too: toggle aim, a flag dropped)
  AIMF.let, AIMF.seen, AIMF.clear, AIMF.since, AIMF.drawn, AIMF.last, AIMF.wheel_was = nil, nil, nil, nil, nil, nil, nil
  AIMF.said, AIMF.toggle, AIMF.off, AIMF.far, AIMF.near, AIMF.wheel_off, AIMF.wheel_t = 0, nil, nil, 0, 0, nil, 0
  -- (AIMF.proven is kept for the game's run (1.2.4 b3): the flag's word is the game version's, and a new mission's
  -- first right mouse in the FRV's driver's seat or on a tapped map would draw till that mission's first aim proved it
  -- again)
  AIMF.mouse_off, AIMF.miss_since, AIMF.revived, AIMF.back_t, AIMF.mouse_back = false, nil, 0, 0, 0
  AIMF.seat_was, AIMF.seat_said = nil, 0
  S.aimed, S.was_trig = false, false
  log('[0.0] world %s%s', tostring(wid), chef.in_mission() and ' (a mission)' or '')
end

function M.update(dt)
  if not started then start() end
  if not (type(dt) == 'number' and dt > 0 and dt < 10) then dt = 1 / 60 end   -- (as Chef takes the game's dt itself)
  local now = chef.time()
  S.frame = S.frame + 1
  local wid = chef.world_id()
  if wid ~= S.world then new_world(wid, now) end
  -- (these two stops draw nothing, so they clear our own line object like any such frame: kept past Chef's "maybe the
  -- mission is over" turning into a new id for the same engine world, it'd be dropped still drawn, there for good)
  if not chef.in_mission() then TOP.clear() return end
  local c0 = os.clock()
  local c = chef.camera()
  if not c then TOP.clear() return end
  if RIM.m == nil then RIM.first(now) end
  read_keys(now)
  find_me(c)
  vel_note(now)
  TH.pace(now)  -- (before the arc: at the end of the frame it was a frame late)
  -- your hand pose, aiming or not: every change logged (does a swap pass through another pose?)
  if now >= WEAP.pose_at then
    WEAP.pose_at = now + HAND_EVERY
    local pz = hand_pose(now)
    if pz ~= WEAP.last_pose then
      debug('[%.1f] hand pose %s -> %s', T(now), tostring(WEAP.last_pose), tostring(pz))
      local from = WEAP.last_pose
      WEAP.last_pose, GUN.was = pz, {}
      WEAP.masked(now, pz, from)
      if AIM.how == 'trigger' and pz ~= AIM.pose then AIM.how = 'swap' end
    end
  end
  local s = chef.call('Network.game_session')
  local me = chef.call('Network.peer_id')
  if s ~= nil and me ~= nil then scan_weapons(now, s, me) end
  -- the ground memory: your crosshair point (not the sky, nor beyond MEMORY_REACH) and your feet, every frame
  local point, sky = crosshair(now, s, c)
  local ground = nil
  if point and not sky then
    XH.last = point
    if not ME.x or flat(point, { ME.x, ME.y, ME.z }) <= MEMORY_REACH then ground = point end
  end
  gm_sample(now, ground)
  LIP.note(now, ground)
  MAP.step(now)
  CS.step(now, ground)
  -- (right click with R already down is the fire-mode wheel's, not an aim: the Belt-Fed's arc flashed on each click.
  -- Aiming first and then reloading isn't: R has to come first. A rebound reload just keeps the flash: bindings can't
  -- be read)
  -- (Chef 1.5's F9 menu has the mouse and the keys while it's open, and the game still gets them all: right mouse reads
  -- up there whatever you do. 1.2.1 kept the aim F9 opened on, and with the button let go the arc stayed, run about
  -- with (the user, 2026-11-03). Since 1.2.3 the game's own aim (AIMF) says: drawn while you aim, gone when you stop)
  local menu = chef.menu_open ~= nil and chef.menu_open() == true
  local right = chef.mouse_down('right') == true
  if menu and cfg.debug and now >= (ZOOM.said or 0) then
    ZOOM.said = now + 1
    local d = ZOOM.d(c)
    debug('[%.1f] F9 open: the camera %s m from your hand', T(now), d and fmt('%.1f', d) or '?')
  end
  local r_key = chef.key_down and chef.key_down('r') == true
  AIM.wheel = right and r_key and (AIM.wheel or not AIM.right)
  AIM.right = right
  local left = chef.mouse_down('left') == true
  if left then S.left_at = now end
  TH.keys(now, left)
  -- (the game's own aim, AIMF: a controller's, toggle aim's, an aim key's off the mouse, one held with F9 open. Right
  -- mouse down is still the word on a mouse aim. The game's weapon wheel open: no aim either way)
  if not menu then AIMF.wheel_check(now, dt, right, c) end
  local game = AIMF.aim(now, right, menu)
  AIMF.note(now, right, menu)
  AIMF.revive(now, dt, right, c)
  AIMF.seat_note(now, c)
  -- (the map up (MAPK): nothing in your hand is being thrown, so nothing's drawn, as with no aim. While F9's open its
  -- keys can't be read: the map stays as it was, unless the game says you aim; once F9 closes, MAPK.after_menu. Your
  -- hellpod coming down (FALL): the same)
  local map
  if menu then
    map, MAPK.blind = AIM.map == true and not game, true
  else
    if MAPK.blind then MAPK.after_menu() end
    map = MAPK.up(now, c, left, right, game)
  end
  AIM.map, TH.map = map, map
  local falling = FALL.on(now)
  -- (right mouse is an aim if the game's flag follows it, once that flag's shown it does: AIMF.mouse)
  local mouse = AIMF.mouse(now, right and not AIM.wheel, c)
  local aiming = (mouse or game) and not AIMF.wheel_open() and not map and not falling
  -- (the camera far from your hand, a hellpod's view before FALL knows it's a drop: nothing in your hand drawn, but a
  -- seat's; asked only when something could be, FALL.far)
  local far = (aiming or TH.poses[WEAP.last_pose] ~= nil) and FALL.far(c, now)
  local had = false
  -- (seated in a vehicle, a grenade or a ball only while you aim, leaning out to throw, or while a throw's under way
  -- (the throw flag up, G down): tucked inside, its arc showed wherever you looked, the user's test. HUD+ drew arcs
  -- only while you aimed. The map up hides none of it (1.2.4 b3): what's in your hand draws, as it always did on a
  -- controller, whose map this mod can't see, and the user wants it kept; C4 still needs an aim, which the map isn't)
  local seated = AIMF.seat == true
  local held = not (falling or far) and (aiming or not seated or AIMF.throw == true or TH.g)
               and (TH.held() or TH.c4_on(now, s, aiming, left, me)) or nil
  TH.flag_note(now, held ~= nil, map, seated, right)
  local x = XH.aim(c, point, sky, now, aiming or held ~= nil)
  if sky then point = nil end
  XC.wmode = false                                    -- (the weapon branch says so when its arc follows the field)
  if held then
    TH.show(held, c, x, now, dt, point)
  elseif aiming then
    if now >= WEAP.at then
      WEAP.at = now + HAND_EVERY
      local h, pose, how = in_hand(now, s, me, c)
      -- (a weapon your trigger just told stays until the pose changes or it leaves your hands, read anew. Another kind
      -- at your hand ends it at once; the same kind keeps it, as the trigger names the very object and a unit can't, of
      -- two of a kind)
      local told = AIM.how == 'trigger' and pose == AIM.pose and (how ~= 'hand' or (h and AIM.h and h.w == AIM.h.w))
                   and WEAP.told(s, AIM.h, hand(), c, now) or nil
      if told then AIM.h = told else AIM.h, AIM.how = h, how end
      AIM.pose = pose
      local name = AIM.h and AIM.h.w.name or nil
      -- (read off your hand a moment and back, as a reload may: the same weapon, not a new note. Not from a hellpod's
      -- view, where nothing's drawn, so its note comes when the arc does: the review's)
      if name ~= WEAP.cur and (name or AIM.how ~= 'not in hand') and not (far and not (AIM.h and AIM.h.w.seat)) then
        WEAP.cur = name
        if name then
          if cfg.debug then
            notify('arc: ' .. name .. (AIM.h.mode and (' (' .. AIM.h.mode .. ')') or ''))
            log('[%.1f] in your hands: %s (hand pose %s, told by %s); carry fields: %s', T(now), name, tostring(pose),
              tostring(AIM.how), s and carry_line(s, hand()) or '?')
          end
        end
      end
    end
    local h = AIM.h
    if h and far and not h.w.seat then h = nil end
    if h and h.w.charge then charge(h, s, now) end
    if h then
      local w = h.w
      local guided = w.guided and h.guided
      local hp = hand()
      local from = hp and GUN.muzzle(w, hp, now)
      AIM.from, AIM.exact = from or hp, from ~= nil
      AIM.cam_d = hp and dist(hp, { c.x, c.y, c.z }) or nil
      AIM.near_at = AIM.cam_d and AIM.cam_d < GUN.first and (AIM.near_at or now) or nil
      AIM.first = AIM.near_at ~= nil and now - AIM.near_at >= GUN.first_hold
      AIMF.check(now, dt, h, AIM.cam_d)
      -- (F9's Arc follows, Your weapon: the arc, and with it its oval and circles, where the weapon aims: XC.weapon.
      -- Not at the Grenadier Battlement's gun: what your aim field does there was never logged)
      local ax, lx, kept = x, x, XH.kept
      if cfg.aim_by == 2 and not h.w.seat then
        local wa, wl, wk = XC.weapon(c, now)
        if wa then ax, lx, kept, XC.wmode = wa, wl, wk, true end
      end
      local pts, ends = arc(c, AIM.from, h.b, ax, cfg.len, my_velocity(), AIM.exact)
      local L = landing(pts, ends, lx, c, now, h)
      L.kept = kept
      if guided and S.drawn then clear_lines(c) end
      AIM.pts, AIM.L = pts, L
      local trig = AIMF.trig(s, h)
      -- (kneeling to reload, RLD: nothing drawn, the aim kept, so all of it's back the frame the reload ends)
      local used = 0
      if RLD.on(s, h, now, dt, trig) then
        park_all()
        clear_lines(c)
      else
        used = show(h, L, pts, c, now, dt, guided)
      end
      -- (a shot: the left button's click, or the weapon's own trigger field going held, for a controller's trigger:
      -- not while the button's down or a moment after it, nor for a trigger held into the aim)
      if not S.aimed then S.was_trig = trig end
      if (left and not S.was_left) or (trig and not S.was_trig and now - (S.left_at or -1) > 0.25) then
        shot(now, pts, h, point, L, c, lx, ax)
      end
      S.was_trig, had = trig, true
      aim_log(now, c, h, pts, L, used, point)
    else
      park_all()
      clear_lines(c)
      -- (masked, or read off your hand, and it fires after all: its trigger ends the mask, and the hand rule's say over
      -- it)
      local blanked = AIM.how == 'not in hand'
      if left and not S.was_left and (WEAP.mask or blanked) and not LEARN.watch then
        LEARN.watch = { n = 0, pose = AIM.pose, till = now + HELD_WATCH }
      end
      if blanked then aim_log(now, c, nil, nil, nil, 0, point) end
    end
  else
    park_all()
    clear_lines(c)
    WEAP.at = 0
    XH.idle(now, c)
  end
  watch_held(now, s, c)
  -- (after the click: a projectile the game spawned this frame is matched to it)
  track(now)
  TH.step(now, c)
  S.was_left, S.aimed = left, had
  perf_note(now, (os.clock() - c0) * 1000, aiming)
end

-- Chef stops this mod (after 20 errors in a hook, in a dev reload): Chef removes this addon's decals; our own line
-- object is sent once more empty, if it's still this world's (its lines would stay on the screen); the game goes on
-- and, after errors, no shutdown follows, so the census's walk ends here
function M.on_stop()
  CS.quit()
  TOP.clear()
  log('stopped')
end

function M.shutdown()
  CS.quit()                                                            -- (first: nothing below may keep it from going)
  local function median(l)
    if not l or #l == 0 then return nil end
    local c = {}
    for i, v in ipairs(l) do c[i] = v end
    table.sort(c)
    return c[floor((#c + 1) / 2)]
  end
  local parts = {}
  for name, st in pairs(SH.stats) do
    local by = {}
    for _, how in ipairs({ 'crosshair', 'crosshair (kept)', 'memory', 'memory (kept)', 'near crosshair',
                           'near crosshair (kept)', 'lip', 'lip (kept)', 'map', 'map (kept)', 'slope', 'slope (kept)',
                           'burst', 'burst (kept)' }) do
      if st[how] then by[#by + 1] = fmt('by %s %.1f m off (median, %d shots)', how, median(st[how]), #st[how]) end
    end
    parts[#parts + 1] = fmt('%s: %d shots, the arc %.1f m off (median)%s%s%s', name,
      st.arc and #st.arc or 0, median(st.arc) or -1,
      st['arc other'] and fmt('; moving shots: the arc %.1f m off, the other way %.1f m (%d shots)',
        median(st['arc moving']), median(st['arc other']), #st['arc other']) or '',
      #by > 0 and ('; the circle ' .. table.concat(by, ', ')) or '',
      st['no circle'] and fmt('; %d with no circle', #st['no circle']) or '')
  end
  -- (past the log's line limit too: it's the summary)
  chef.log('shutdown: %d clicks while aiming, %d projectiles followed to where they landed; %s', SH.n, SH.landed,
    #parts > 0 and table.concat(parts, '; ') or 'no landings')
end

M.internals = { S = S, cfg = cfg, ME = ME, WEAP = WEAP, C = C, D = D, SH = SH, AIM = AIM, GM = GM, LEARN = LEARN,
                WEAPONS = WEAPONS, arc = arc, quat_axes = quat_axes, miss = miss, gm_height = gm_height,
                land_memory = land_memory, crosshair = crosshair, aim_point = aim_point, XH = XH, LAND = LAND,
                GUN = GUN, LOGC = LOGC, smooth = smooth, SM = SM, point_at = point_at, TOP = TOP, RIM = RIM, CS = CS,
                BR = BR, landing = landing, gm_add = gm_add, MAP = MAP, LIP = LIP, TH = TH, BOMB = BOMB, XC = XC,
                MARK = MARK, park_all = park_all, MAPK = MAPK, FALL = FALL, TAIL = TAIL, ZOOM = ZOOM, AIMF = AIMF,
                RLD = RLD, PER = PER, SMOOTH = SMOOTH }

M.mdl={flight_of=flight_of,gm_sample=gm_sample,vel_note=vel_note,my_velocity=my_velocity,
 new_world=new_world,draw_arc=draw_arc,draw_mark=draw_mark,show=show,hand=hand,charge=charge,
 gm_add=gm_add,aim_point=aim_point,
 scan_weapons=scan_weapons,in_hand=in_hand,hand_info=hand_info,still=still,wfield=wfield,hand_pose=hand_pose,
 apply_options=function(options)
  cfg.aim_by=options.aim_by==1 and 1 or 2
  cfg.ring=options.landing==false and 4 or math.max(1,math.min(3,tonumber(options.oval_mode)or 1))
  cfg.arc_first=options.first_person~=false
  -- Individual switches removed: upstream PER defaults stay enabled once at construction.
 end,
 throw_step=function(now,c,raw,dt,avatar,nades,strat,aiming,no_c4)
  -- The ball can turn off independently while a grenade is being cooked.
  if cfg.nades~=nades then TH.world(now);park_all()end
  cfg.nades,cfg.strat=nades,strat
  if not(nades or strat)then return false end
  WEAP.avatar=avatar
  WEAP.last_pose=hand_pose(now)
  local s=chef.call('Network.game_session')
  local me=chef.call('Network.peer_id')
  if avatar then crosshair(now,s,c)end
  TH.pace(now);TH.keys(now,chef.mouse_down('left')==true)
  TH.step(now,c)
  local held=TH.held()or(nades and not no_c4 and TH.c4_on(now,s,aiming,chef.mouse_down('left')==true,me))
  if not held or(AIMF.seat==true and not(aiming or AIMF.throw==true or TH.g))then return false end
  local x=XH.aim(c,raw,not raw,now,true)
  TH.show(held,c,x,now,dt,raw)
  return true,TH.h,AIM.L,AIM.pts
 end}
return M
end

local module=weapon_part(chef,chef.log,'1.2.6-mdl')
Glow.start()
return module
end
