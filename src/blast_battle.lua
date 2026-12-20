return function(chef)
-- Minimal Tactical HUD v2.2 — Stratagem / Mortar / Hellbomb / Enemy Blast Module (Update 8.0.0)
-- ======== prelude.lua
-- Blast & Trajectory Markers: stratagem circles and weapon arcs, one mod. A Chef Shared Loader 1.3 addon in plain Lua
-- 5.1, read only: it reads the game's network objects and units, and paints on the user's screen only.
-- The stratagem circles (Blast Radius Markers) paint blast-radius circles on the ground, with the game's own decal
-- unit, for red stratagems (the user's and teammates'), firing mortar sentries, armed hellbombs and enemy artillery,
-- the way HD2 HUD+ did before the EAC update took its memory reads away. The weapon arcs (Landing Probe) draw the path
-- and the blast of the weapon in your hands. The addon id and GUID stay Blast Radius Markers' (named Blast Radius HUD
-- until 1.0.0: id, GUID and log kept that name), so its users' settings carry over; the three logs keep their names.
-- The parts, in the order tools/build_tbm.py joins them:
--   prelude.lua     this: the start of the addon, the logs, the settings (cfg), the helpers every part shares (U)
--   data_net.lua    the game's network types the addon reads (made by tools/make_blast_data.py)
--   data_strat.lua  what each stratagem is and what to mark for it
--   seaf.lua        Seaf: each SEAF Artillery beacon's shell, from the gun's rack, for its circle
--   net.lua         Net: stratagem balls, Eagles, mortar sentries, Helldivers and hellbombs, from the network objects
--   track.lua       Track: the falling things, shells, mortar rounds and bombs, by their unit kind
--   mission.lua     Mission: the world's damaged hellbombs, and the Debug log's mission record (1.2.6)
--   enemy.lua       Enemy: enemy mortar rounds and Barrager rockets: where each lands
--   zones.lua       Zones: what to mark this frame
--   glow.lua        Glow: the paints a circle can wear, and the trial of the glow one, for both painters
--   paint.lua       Paint: the zones as decals on the ground
--   markers.lua     Markers: beacons and striped outlines, in world lines
--   main.lua        the F9 menu, the log (Report), the stratagem half's frame loop
--   weapons.lua     the weapon arcs: Landing Probe's body, a function of its own (a main chunk holds 200 locals)
--   last.lua        the seam: each half on a guard of its own, so one half's errors can't stop the other; M.update
-- Each frame: Net -> Track -> Enemy -> Zones -> Paint -> Markers -> Report (main.lua), then the weapons.
-- Design: _workbench/docs/2026-10-27-blast-radius-hud-design.md, then docs/2026-10-28-blast-radius-hud-0.9.1-plan.md
-- and -0.9.2-plan.md, docs/2026-11-02-trajectory-blast-markers-plan.md. Logs, in %APPDATA%\Arrowhead\Helldivers2:
-- blast_radius.log (the details with F9's Debug log), blast_radius_flights.log (enemy rounds' flights, Debug log only),
-- land_probe.log, land_census.log (a test build's map census only).
-- MDL-owned host
local M = { version = '1.2.6' }
-- The logs, in this order: each own_log points chef.log at its file, so the flights, the census and the weapons keep
-- theirs as they go, and blast_radius comes last, which leaves every chef.log of these parts right. A false return:
-- those lines stay in whatever chef.log is, as they always did, but for the flight rows, which then go nowhere: 800
-- rows a mission in the main log would push it past the 1 MB Chef wipes at the next launch.
local flight_log, census_log, weapon_log
if type(chef.own_log) == 'function' then
  if chef.own_log('blast_radius_flights') then flight_log = chef.log end
  if chef.own_log('land_census') then census_log = chef.log end
  if chef.own_log('land_probe') then weapon_log = chef.log end
  chef.own_log('blast_radius')
end
if type(chef.budget) == 'function' then chef.budget(5) end
-- The chef weapons.lua gets, the real one but for these: its lines go to land_probe.log; its F9 rows keep ids of their
-- own (w_) and come after these parts' rows; and it carries what the two parts share (cfg below, the pictures in
-- data_strat.lua, Glow). Every other call goes straight through. set: Chef 1.5.1's, a row of its own turned by the
-- weapons part (its Weapon options' buttons), only where that Chef has one.
local weapon_chef = setmetatable({
  log = weapon_log,
  option = function(id, spec) return chef.option('w_' .. id, spec) end,
  on_change = function(id, fn) return chef.on_change('w_' .. id, fn) end,
  set = type(chef.set) == 'function' and function(id, v) return chef.set('w_' .. id, v) end or nil,
}, { __index = chef })

-- Steam build 26251122, the build 1.1.0 was played on
local KNOWN_BUILD = 'stingray:46805 437a3d445f9df7662b60086ac8ae3c65b5c95da6'
local BALL_NAME = 'aczkqtg'           -- the thrown ball's network type (089913db), by a stand-in with its hash

-- the settings (F9), shared by every part; style 1 = filled circles, 2 = outline rings, 3 = dashes. glow: F9's Circle
-- paint, 1 the standard paint (circles skip characters), 2-5 the glow paint, faint to strong (Glow). Fixed, with no
-- drills: F9's Mission blasts (1.2.6, HELLBOMB's `counted`, and build 2's oil rig), a row of its own so they can go
-- alone. (Build 1's duds, the damaged hellbombs' faint circle, went in build 2: nothing on one says it's spent)
local cfg = { huds_paint = true, glow = 1, on = true, barrages = true, shells = true, eagles = true, mortars = true,
              hellbombs = true, drills = true, inside = true, style = 1, debug = false, numbers = false,
              beams = false, enemy = true,
              beam_color = 1, beam_style = 5, enemy_appearance = 1, beam_height = 10, fill = true, p500_core = true }
weapon_chef.cfg = cfg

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
-- ======== data_net.lua
-- Blast Radius Probe data: the network types it watches (game build 26088801), each field as
-- 'hash=name:label:pos' (name: the real name or a stand-in with the same 32-bit hash, '-' when none is known;
-- pos 1 for a position field). Made by tools/make_blast_data.py.
local DATA = {
  build = '26088801',
  types = {
    { id = '089913db', name = 'aczkqtg', group = 'ball', label = 'stratagem ball',
      f = '6109f766=life_time:life_time:0 248ff28e=spawn_time:spawn_time:0 b2073d4d=b7hizao:#b2073d4d:0 c2eb5c15=stratagem_type:stratagem_type:0 776786ce=stratagem_position:stratagem_position:1 d5077fc6=ryw3ge:#d5077fc6:0 b9ff53aa=stratagem_index:stratagem_index:0 ee84f257=spawn_count:spawn_count:0 cdf35786=owner_position:owner_position:1 44f85b36=acs7hw3:#44f85b36:0' },
    { id = '228e0659', name = 'onx7x2f', group = 'eagle', label = 'eagle_napalm',
      f = '98b4aaf0=hpinuxg:#98b4aaf0:0 3132608f=jkcsuw:#3132608f:0 95c46304=ww3bwxa:#95c46304:0 c336a25c=key:key:0 e9bb563f=imagqpa:#e9bb563f:0 09c56a96=mokabp:#09c56a96:0 49c250a6=fire_mode:fire_mode:0 31f86165=ozvglfc:#31f86165:0 09d8bef4=ewxe2e:#09d8bef4:0 ec64918b=magazines_remaining:magazines_remaining:0 d7a5d63e=rounds_remaining:rounds_remaining:0 4a893e74=q6nx6da:#4a893e74:0 cb0453ea=health:health:0 9d550ad3=zone_health:zone_health:0 bbecde19=owrhyme:#bbecde19:0 8fd2d63e=xqavqoa:#8fd2d63e:0 dab52fe8=death_damage_type:death_damage_type:0 0565f571=r37v08:#0565f571:0 169d5ed7=pxtdanc:#169d5ed7:0 82830aed=state:state:0 cad5b537=n64_1le:#cad5b537:0 9ddf0683=max_health:max_health:0 95417727=z53yqx:#95417727:0 8bbeb160=position:position:1 7a4bdbbe=target_position:target_position:1 c2eb5c15=stratagem_type:stratagem_type:0 e144c5e3=mm9hm0:#e144c5e3:0 d7082cbf=faction_mask:faction_mask:0 6f3ab277=h_maw9a:#6f3ab277:0 4cbcc2a2=v7xdy8:#4cbcc2a2:0 7030c54e=q1mik:#7030c54e:0 3ccffa7f=g5g7b9d:#3ccffa7f:0 d22b948c=owner:owner:0 c20428c6=k33u4bc:#c20428c6:0 6d1d5cfb=wm8p6fa:#6d1d5cfb:0' },
    { id = '2d552a28', name = 'fs2owp', group = 'eagle', label = 'eagle_airstrike_smoke',
      f = '98b4aaf0=hpinuxg:#98b4aaf0:0 3132608f=jkcsuw:#3132608f:0 95c46304=ww3bwxa:#95c46304:0 c336a25c=key:key:0 e9bb563f=imagqpa:#e9bb563f:0 09c56a96=mokabp:#09c56a96:0 49c250a6=fire_mode:fire_mode:0 31f86165=ozvglfc:#31f86165:0 09d8bef4=ewxe2e:#09d8bef4:0 ec64918b=magazines_remaining:magazines_remaining:0 d7a5d63e=rounds_remaining:rounds_remaining:0 4a893e74=q6nx6da:#4a893e74:0 cb0453ea=health:health:0 9d550ad3=zone_health:zone_health:0 bbecde19=owrhyme:#bbecde19:0 8fd2d63e=xqavqoa:#8fd2d63e:0 dab52fe8=death_damage_type:death_damage_type:0 0565f571=r37v08:#0565f571:0 169d5ed7=pxtdanc:#169d5ed7:0 82830aed=state:state:0 cad5b537=n64_1le:#cad5b537:0 9ddf0683=max_health:max_health:0 95417727=z53yqx:#95417727:0 8bbeb160=position:position:1 7a4bdbbe=target_position:target_position:1 c2eb5c15=stratagem_type:stratagem_type:0 e144c5e3=mm9hm0:#e144c5e3:0 d7082cbf=faction_mask:faction_mask:0 6f3ab277=h_maw9a:#6f3ab277:0 4cbcc2a2=v7xdy8:#4cbcc2a2:0 7030c54e=q1mik:#7030c54e:0 3ccffa7f=g5g7b9d:#3ccffa7f:0 d22b948c=owner:owner:0 c20428c6=k33u4bc:#c20428c6:0 6d1d5cfb=wm8p6fa:#6d1d5cfb:0' },
    { id = '396381a9', name = 'pjwb87a', group = 'eagle', label = 'eagle_gunpods',
      f = '98b4aaf0=hpinuxg:#98b4aaf0:0 3132608f=jkcsuw:#3132608f:0 95c46304=ww3bwxa:#95c46304:0 c336a25c=key:key:0 e9bb563f=imagqpa:#e9bb563f:0 09c56a96=mokabp:#09c56a96:0 49c250a6=fire_mode:fire_mode:0 31f86165=ozvglfc:#31f86165:0 09d8bef4=ewxe2e:#09d8bef4:0 ec64918b=magazines_remaining:magazines_remaining:0 d7a5d63e=rounds_remaining:rounds_remaining:0 4a893e74=q6nx6da:#4a893e74:0 cb0453ea=health:health:0 9d550ad3=zone_health:zone_health:0 bbecde19=owrhyme:#bbecde19:0 8fd2d63e=xqavqoa:#8fd2d63e:0 dab52fe8=death_damage_type:death_damage_type:0 0565f571=r37v08:#0565f571:0 169d5ed7=pxtdanc:#169d5ed7:0 82830aed=state:state:0 cad5b537=n64_1le:#cad5b537:0 9ddf0683=max_health:max_health:0 95417727=z53yqx:#95417727:0 8bbeb160=position:position:1 7a4bdbbe=target_position:target_position:1 c2eb5c15=stratagem_type:stratagem_type:0 e144c5e3=mm9hm0:#e144c5e3:0 d7082cbf=faction_mask:faction_mask:0 6f3ab277=h_maw9a:#6f3ab277:0 4cbcc2a2=v7xdy8:#4cbcc2a2:0 7030c54e=q1mik:#7030c54e:0 3ccffa7f=g5g7b9d:#3ccffa7f:0 d22b948c=owner:owner:0 c20428c6=k33u4bc:#c20428c6:0 6d1d5cfb=wm8p6fa:#6d1d5cfb:0' },
    { id = '41de83ec', name = 'z0s4rn', group = 'eagle', label = 'eagle_empty',
      f = '98b4aaf0=hpinuxg:#98b4aaf0:0 3132608f=jkcsuw:#3132608f:0 95c46304=ww3bwxa:#95c46304:0 c336a25c=key:key:0 e9bb563f=imagqpa:#e9bb563f:0 09c56a96=mokabp:#09c56a96:0 49c250a6=fire_mode:fire_mode:0 31f86165=ozvglfc:#31f86165:0 09d8bef4=ewxe2e:#09d8bef4:0 ec64918b=magazines_remaining:magazines_remaining:0 d7a5d63e=rounds_remaining:rounds_remaining:0 4a893e74=q6nx6da:#4a893e74:0 cb0453ea=health:health:0 9d550ad3=zone_health:zone_health:0 bbecde19=owrhyme:#bbecde19:0 8fd2d63e=xqavqoa:#8fd2d63e:0 dab52fe8=death_damage_type:death_damage_type:0 0565f571=r37v08:#0565f571:0 169d5ed7=pxtdanc:#169d5ed7:0 82830aed=state:state:0 cad5b537=n64_1le:#cad5b537:0 9ddf0683=max_health:max_health:0 95417727=z53yqx:#95417727:0 8bbeb160=position:position:1 7a4bdbbe=target_position:target_position:1 c2eb5c15=stratagem_type:stratagem_type:0 e144c5e3=mm9hm0:#e144c5e3:0 d7082cbf=faction_mask:faction_mask:0 6f3ab277=h_maw9a:#6f3ab277:0 4cbcc2a2=v7xdy8:#4cbcc2a2:0 7030c54e=q1mik:#7030c54e:0 3ccffa7f=g5g7b9d:#3ccffa7f:0 d22b948c=owner:owner:0 c20428c6=k33u4bc:#c20428c6:0 6d1d5cfb=wm8p6fa:#6d1d5cfb:0' },
    { id = '7559f271', name = 'wz3jut', group = 'eagle', label = 'eagle_base',
      f = '98b4aaf0=hpinuxg:#98b4aaf0:0 3132608f=jkcsuw:#3132608f:0 95c46304=ww3bwxa:#95c46304:0 c336a25c=key:key:0 e9bb563f=imagqpa:#e9bb563f:0 09c56a96=mokabp:#09c56a96:0 49c250a6=fire_mode:fire_mode:0 31f86165=ozvglfc:#31f86165:0 09d8bef4=ewxe2e:#09d8bef4:0 ec64918b=magazines_remaining:magazines_remaining:0 d7a5d63e=rounds_remaining:rounds_remaining:0 4a893e74=q6nx6da:#4a893e74:0 cb0453ea=health:health:0 9d550ad3=zone_health:zone_health:0 bbecde19=owrhyme:#bbecde19:0 8fd2d63e=xqavqoa:#8fd2d63e:0 dab52fe8=death_damage_type:death_damage_type:0 0565f571=r37v08:#0565f571:0 169d5ed7=pxtdanc:#169d5ed7:0 82830aed=state:state:0 cad5b537=n64_1le:#cad5b537:0 9ddf0683=max_health:max_health:0 95417727=z53yqx:#95417727:0 8bbeb160=position:position:1 7a4bdbbe=target_position:target_position:1 c2eb5c15=stratagem_type:stratagem_type:0 e144c5e3=mm9hm0:#e144c5e3:0 d7082cbf=faction_mask:faction_mask:0 6f3ab277=h_maw9a:#6f3ab277:0 4cbcc2a2=v7xdy8:#4cbcc2a2:0 7030c54e=q1mik:#7030c54e:0 3ccffa7f=g5g7b9d:#3ccffa7f:0 d22b948c=owner:owner:0 c20428c6=k33u4bc:#c20428c6:0 6d1d5cfb=wm8p6fa:#6d1d5cfb:0' },
    { id = '95c5dc52', name = 'g_lw6nb', group = 'eagle', label = 'eagle_bomb',
      f = '98b4aaf0=hpinuxg:#98b4aaf0:0 3132608f=jkcsuw:#3132608f:0 95c46304=ww3bwxa:#95c46304:0 c336a25c=key:key:0 e9bb563f=imagqpa:#e9bb563f:0 09c56a96=mokabp:#09c56a96:0 49c250a6=fire_mode:fire_mode:0 31f86165=ozvglfc:#31f86165:0 09d8bef4=ewxe2e:#09d8bef4:0 ec64918b=magazines_remaining:magazines_remaining:0 d7a5d63e=rounds_remaining:rounds_remaining:0 4a893e74=q6nx6da:#4a893e74:0 cb0453ea=health:health:0 9d550ad3=zone_health:zone_health:0 bbecde19=owrhyme:#bbecde19:0 8fd2d63e=xqavqoa:#8fd2d63e:0 dab52fe8=death_damage_type:death_damage_type:0 0565f571=r37v08:#0565f571:0 169d5ed7=pxtdanc:#169d5ed7:0 82830aed=state:state:0 cad5b537=n64_1le:#cad5b537:0 9ddf0683=max_health:max_health:0 95417727=z53yqx:#95417727:0 8bbeb160=position:position:1 7a4bdbbe=target_position:target_position:1 c2eb5c15=stratagem_type:stratagem_type:0 e144c5e3=mm9hm0:#e144c5e3:0 d7082cbf=faction_mask:faction_mask:0 6f3ab277=h_maw9a:#6f3ab277:0 4cbcc2a2=v7xdy8:#4cbcc2a2:0 7030c54e=q1mik:#7030c54e:0 3ccffa7f=g5g7b9d:#3ccffa7f:0 d22b948c=owner:owner:0 c20428c6=k33u4bc:#c20428c6:0 6d1d5cfb=wm8p6fa:#6d1d5cfb:0' },
    { id = '986600d1', name = 'kxp2yo', group = 'eagle', label = 'eagle_clusterbombs',
      f = '98b4aaf0=hpinuxg:#98b4aaf0:0 3132608f=jkcsuw:#3132608f:0 95c46304=ww3bwxa:#95c46304:0 c336a25c=key:key:0 e9bb563f=imagqpa:#e9bb563f:0 09c56a96=mokabp:#09c56a96:0 49c250a6=fire_mode:fire_mode:0 31f86165=ozvglfc:#31f86165:0 09d8bef4=ewxe2e:#09d8bef4:0 ec64918b=magazines_remaining:magazines_remaining:0 d7a5d63e=rounds_remaining:rounds_remaining:0 4a893e74=q6nx6da:#4a893e74:0 cb0453ea=health:health:0 9d550ad3=zone_health:zone_health:0 bbecde19=owrhyme:#bbecde19:0 8fd2d63e=xqavqoa:#8fd2d63e:0 dab52fe8=death_damage_type:death_damage_type:0 0565f571=r37v08:#0565f571:0 169d5ed7=pxtdanc:#169d5ed7:0 82830aed=state:state:0 cad5b537=n64_1le:#cad5b537:0 9ddf0683=max_health:max_health:0 95417727=z53yqx:#95417727:0 8bbeb160=position:position:1 7a4bdbbe=target_position:target_position:1 c2eb5c15=stratagem_type:stratagem_type:0 e144c5e3=mm9hm0:#e144c5e3:0 d7082cbf=faction_mask:faction_mask:0 6f3ab277=h_maw9a:#6f3ab277:0 4cbcc2a2=v7xdy8:#4cbcc2a2:0 7030c54e=q1mik:#7030c54e:0 3ccffa7f=g5g7b9d:#3ccffa7f:0 d22b948c=owner:owner:0 c20428c6=k33u4bc:#c20428c6:0 6d1d5cfb=wm8p6fa:#6d1d5cfb:0' },
    { id = '9ca7fac8', name = 'jc8o2bb', group = 'eagle', label = 'eagle_rocket',
      f = '98b4aaf0=hpinuxg:#98b4aaf0:0 3132608f=jkcsuw:#3132608f:0 95c46304=ww3bwxa:#95c46304:0 c336a25c=key:key:0 e9bb563f=imagqpa:#e9bb563f:0 09c56a96=mokabp:#09c56a96:0 49c250a6=fire_mode:fire_mode:0 31f86165=ozvglfc:#31f86165:0 09d8bef4=ewxe2e:#09d8bef4:0 ec64918b=magazines_remaining:magazines_remaining:0 d7a5d63e=rounds_remaining:rounds_remaining:0 4a893e74=q6nx6da:#4a893e74:0 cb0453ea=health:health:0 9d550ad3=zone_health:zone_health:0 bbecde19=owrhyme:#bbecde19:0 8fd2d63e=xqavqoa:#8fd2d63e:0 dab52fe8=death_damage_type:death_damage_type:0 0565f571=r37v08:#0565f571:0 169d5ed7=pxtdanc:#169d5ed7:0 82830aed=state:state:0 cad5b537=n64_1le:#cad5b537:0 9ddf0683=max_health:max_health:0 95417727=z53yqx:#95417727:0 8bbeb160=position:position:1 7a4bdbbe=target_position:target_position:1 c2eb5c15=stratagem_type:stratagem_type:0 e144c5e3=mm9hm0:#e144c5e3:0 d7082cbf=faction_mask:faction_mask:0 6f3ab277=h_maw9a:#6f3ab277:0 4cbcc2a2=v7xdy8:#4cbcc2a2:0 7030c54e=q1mik:#7030c54e:0 3ccffa7f=g5g7b9d:#3ccffa7f:0 d22b948c=owner:owner:0 c20428c6=k33u4bc:#c20428c6:0 6d1d5cfb=wm8p6fa:#6d1d5cfb:0' },
    { id = 'd372022f', name = 'e8y8yka', group = 'eagle', label = 'eagle_airstrike',
      f = '98b4aaf0=hpinuxg:#98b4aaf0:0 3132608f=jkcsuw:#3132608f:0 95c46304=ww3bwxa:#95c46304:0 c336a25c=key:key:0 e9bb563f=imagqpa:#e9bb563f:0 09c56a96=mokabp:#09c56a96:0 49c250a6=fire_mode:fire_mode:0 31f86165=ozvglfc:#31f86165:0 09d8bef4=ewxe2e:#09d8bef4:0 ec64918b=magazines_remaining:magazines_remaining:0 d7a5d63e=rounds_remaining:rounds_remaining:0 4a893e74=q6nx6da:#4a893e74:0 cb0453ea=health:health:0 9d550ad3=zone_health:zone_health:0 bbecde19=owrhyme:#bbecde19:0 8fd2d63e=xqavqoa:#8fd2d63e:0 dab52fe8=death_damage_type:death_damage_type:0 0565f571=r37v08:#0565f571:0 169d5ed7=pxtdanc:#169d5ed7:0 82830aed=state:state:0 cad5b537=n64_1le:#cad5b537:0 9ddf0683=max_health:max_health:0 95417727=z53yqx:#95417727:0 8bbeb160=position:position:1 7a4bdbbe=target_position:target_position:1 c2eb5c15=stratagem_type:stratagem_type:0 e144c5e3=mm9hm0:#e144c5e3:0 d7082cbf=faction_mask:faction_mask:0 6f3ab277=h_maw9a:#6f3ab277:0 4cbcc2a2=v7xdy8:#4cbcc2a2:0 7030c54e=q1mik:#7030c54e:0 3ccffa7f=g5g7b9d:#3ccffa7f:0 d22b948c=owner:owner:0 c20428c6=k33u4bc:#c20428c6:0 6d1d5cfb=wm8p6fa:#6d1d5cfb:0' },
    { id = 'dd9f1091', name = 'x3_zfz', group = 'eagle', label = 'eagle_gas',
      f = '98b4aaf0=hpinuxg:#98b4aaf0:0 3132608f=jkcsuw:#3132608f:0 95c46304=ww3bwxa:#95c46304:0 c336a25c=key:key:0 e9bb563f=imagqpa:#e9bb563f:0 09c56a96=mokabp:#09c56a96:0 49c250a6=fire_mode:fire_mode:0 31f86165=ozvglfc:#31f86165:0 09d8bef4=ewxe2e:#09d8bef4:0 ec64918b=magazines_remaining:magazines_remaining:0 d7a5d63e=rounds_remaining:rounds_remaining:0 4a893e74=q6nx6da:#4a893e74:0 cb0453ea=health:health:0 9d550ad3=zone_health:zone_health:0 bbecde19=owrhyme:#bbecde19:0 8fd2d63e=xqavqoa:#8fd2d63e:0 dab52fe8=death_damage_type:death_damage_type:0 0565f571=r37v08:#0565f571:0 169d5ed7=pxtdanc:#169d5ed7:0 82830aed=state:state:0 cad5b537=n64_1le:#cad5b537:0 9ddf0683=max_health:max_health:0 95417727=z53yqx:#95417727:0 8bbeb160=position:position:1 7a4bdbbe=target_position:target_position:1 c2eb5c15=stratagem_type:stratagem_type:0 e144c5e3=mm9hm0:#e144c5e3:0 d7082cbf=faction_mask:faction_mask:0 6f3ab277=h_maw9a:#6f3ab277:0 4cbcc2a2=v7xdy8:#4cbcc2a2:0 7030c54e=q1mik:#7030c54e:0 3ccffa7f=g5g7b9d:#3ccffa7f:0 d22b948c=owner:owner:0 c20428c6=k33u4bc:#c20428c6:0 6d1d5cfb=wm8p6fa:#6d1d5cfb:0' },
    { id = 'fbd58864', name = 'ekpktpa', group = 'eagle', label = 'eagle_missile_plane',
      f = '98b4aaf0=hpinuxg:#98b4aaf0:0 3132608f=jkcsuw:#3132608f:0 95c46304=ww3bwxa:#95c46304:0 c336a25c=key:key:0 e9bb563f=imagqpa:#e9bb563f:0 09c56a96=mokabp:#09c56a96:0 49c250a6=fire_mode:fire_mode:0 31f86165=ozvglfc:#31f86165:0 09d8bef4=ewxe2e:#09d8bef4:0 ec64918b=magazines_remaining:magazines_remaining:0 d7a5d63e=rounds_remaining:rounds_remaining:0 4a893e74=q6nx6da:#4a893e74:0 cb0453ea=health:health:0 9d550ad3=zone_health:zone_health:0 bbecde19=owrhyme:#bbecde19:0 8fd2d63e=xqavqoa:#8fd2d63e:0 dab52fe8=death_damage_type:death_damage_type:0 0565f571=r37v08:#0565f571:0 169d5ed7=pxtdanc:#169d5ed7:0 82830aed=state:state:0 cad5b537=n64_1le:#cad5b537:0 9ddf0683=max_health:max_health:0 95417727=z53yqx:#95417727:0 8bbeb160=position:position:1 7a4bdbbe=target_position:target_position:1 c2eb5c15=stratagem_type:stratagem_type:0 e144c5e3=mm9hm0:#e144c5e3:0 d7082cbf=faction_mask:faction_mask:0 6f3ab277=h_maw9a:#6f3ab277:0 4cbcc2a2=v7xdy8:#4cbcc2a2:0 7030c54e=q1mik:#7030c54e:0 3ccffa7f=g5g7b9d:#3ccffa7f:0 d22b948c=owner:owner:0 c20428c6=k33u4bc:#c20428c6:0 6d1d5cfb=wm8p6fa:#6d1d5cfb:0' },
    { id = '2363e364', name = 'vchepva', group = 'mortar', label = 'mortar_turret',
      f = '50ac6619=of_bfv:#50ac6619:0 dab52fe8=death_damage_type:death_damage_type:0 0565f571=r37v08:#0565f571:0 169d5ed7=pxtdanc:#169d5ed7:0 82830aed=state:state:0 cad5b537=n64_1le:#cad5b537:0 9ddf0683=max_health:max_health:0 95417727=z53yqx:#95417727:0 98b4aaf0=hpinuxg:#98b4aaf0:0 9a9b14c4=khxx8ka:#9a9b14c4:0 c336a25c=key:key:0 3ccffa7f=g5g7b9d:#3ccffa7f:0 d22b948c=owner:owner:0 c20428c6=k33u4bc:#c20428c6:0 6d1d5cfb=wm8p6fa:#6d1d5cfb:0 a4c332a8=nkjr1ra:#a4c332a8:1 9bbb856e=job:#9bbb856e:0 b897e2d8=o_u75zc:#b897e2d8:0 a1659a75=mxsqcpb:#a1659a75:0 d5a66654=wb72fy:#d5a66654:0 c4c9b9ef=destruction_state:destruction_state:0 d7082cbf=faction_mask:faction_mask:0 ac08fe53=ak4h2w:#ac08fe53:0 7a4bdbbe=target_position:target_position:1 5dd8181b=enabled_state:enabled_state:0 b6347304=kdu0mfc:#b6347304:0 078c5d3b=i4u5ut:#078c5d3b:0 60e13e87=did05ga:#60e13e87:0 e0a79052=ouo7_o:#e0a79052:0 9611c029=aff_tl:#9611c029:0 cc0b45e5=qpjmo4:#cc0b45e5:0 9d5d6cc7=qoi7xi:#9d5d6cc7:0 49c250a6=fire_mode:fire_mode:0 31f86165=ozvglfc:#31f86165:0 09d8bef4=ewxe2e:#09d8bef4:0 3132608f=jkcsuw:#3132608f:0 95c46304=ww3bwxa:#95c46304:0 ec64918b=magazines_remaining:magazines_remaining:0 d7a5d63e=rounds_remaining:rounds_remaining:0 4a893e74=q6nx6da:#4a893e74:0 67526982=te9ea3:#67526982:0 31182caf=rg3owia:#31182caf:0 6f3ab277=h_maw9a:#6f3ab277:0 4cbcc2a2=v7xdy8:#4cbcc2a2:0 7030c54e=q1mik:#7030c54e:0' },
    { id = 'ec516bbd', name = 'jwajvc', group = 'mortar', label = 'mortar_turret_gas',
      f = '50ac6619=of_bfv:#50ac6619:0 dab52fe8=death_damage_type:death_damage_type:0 0565f571=r37v08:#0565f571:0 169d5ed7=pxtdanc:#169d5ed7:0 82830aed=state:state:0 cad5b537=n64_1le:#cad5b537:0 9ddf0683=max_health:max_health:0 95417727=z53yqx:#95417727:0 98b4aaf0=hpinuxg:#98b4aaf0:0 9a9b14c4=khxx8ka:#9a9b14c4:0 c336a25c=key:key:0 3ccffa7f=g5g7b9d:#3ccffa7f:0 d22b948c=owner:owner:0 c20428c6=k33u4bc:#c20428c6:0 6d1d5cfb=wm8p6fa:#6d1d5cfb:0 a4c332a8=nkjr1ra:#a4c332a8:1 9bbb856e=job:#9bbb856e:0 b897e2d8=o_u75zc:#b897e2d8:0 a1659a75=mxsqcpb:#a1659a75:0 d5a66654=wb72fy:#d5a66654:0 c4c9b9ef=destruction_state:destruction_state:0 d7082cbf=faction_mask:faction_mask:0 ac08fe53=ak4h2w:#ac08fe53:0 7a4bdbbe=target_position:target_position:1 5dd8181b=enabled_state:enabled_state:0 b6347304=kdu0mfc:#b6347304:0 078c5d3b=i4u5ut:#078c5d3b:0 60e13e87=did05ga:#60e13e87:0 e0a79052=ouo7_o:#e0a79052:0 9611c029=aff_tl:#9611c029:0 cc0b45e5=qpjmo4:#cc0b45e5:0 9d5d6cc7=qoi7xi:#9d5d6cc7:0 49c250a6=fire_mode:fire_mode:0 31f86165=ozvglfc:#31f86165:0 09d8bef4=ewxe2e:#09d8bef4:0 3132608f=jkcsuw:#3132608f:0 95c46304=ww3bwxa:#95c46304:0 ec64918b=magazines_remaining:magazines_remaining:0 d7a5d63e=rounds_remaining:rounds_remaining:0 4a893e74=q6nx6da:#4a893e74:0 67526982=te9ea3:#67526982:0 31182caf=rg3owia:#31182caf:0 6f3ab277=h_maw9a:#6f3ab277:0 4cbcc2a2=v7xdy8:#4cbcc2a2:0 7030c54e=q1mik:#7030c54e:0' },
    { id = '3416fff4', name = 'lczg51c', group = 'mortar', label = 'mortar_turret_staticfield',
      f = '50ac6619=of_bfv:#50ac6619:0 dab52fe8=death_damage_type:death_damage_type:0 0565f571=r37v08:#0565f571:0 169d5ed7=pxtdanc:#169d5ed7:0 82830aed=state:state:0 cad5b537=n64_1le:#cad5b537:0 9ddf0683=max_health:max_health:0 95417727=z53yqx:#95417727:0 98b4aaf0=hpinuxg:#98b4aaf0:0 9a9b14c4=khxx8ka:#9a9b14c4:0 c336a25c=key:key:0 3ccffa7f=g5g7b9d:#3ccffa7f:0 d22b948c=owner:owner:0 c20428c6=k33u4bc:#c20428c6:0 6d1d5cfb=wm8p6fa:#6d1d5cfb:0 a4c332a8=nkjr1ra:#a4c332a8:1 9bbb856e=job:#9bbb856e:0 b897e2d8=o_u75zc:#b897e2d8:0 a1659a75=mxsqcpb:#a1659a75:0 d5a66654=wb72fy:#d5a66654:0 c4c9b9ef=destruction_state:destruction_state:0 d7082cbf=faction_mask:faction_mask:0 ac08fe53=ak4h2w:#ac08fe53:0 7a4bdbbe=target_position:target_position:1 5dd8181b=enabled_state:enabled_state:0 b6347304=kdu0mfc:#b6347304:0 078c5d3b=i4u5ut:#078c5d3b:0 60e13e87=did05ga:#60e13e87:0 e0a79052=ouo7_o:#e0a79052:0 9611c029=aff_tl:#9611c029:0 cc0b45e5=qpjmo4:#cc0b45e5:0 9d5d6cc7=qoi7xi:#9d5d6cc7:0 49c250a6=fire_mode:fire_mode:0 31f86165=ozvglfc:#31f86165:0 09d8bef4=ewxe2e:#09d8bef4:0 3132608f=jkcsuw:#3132608f:0 95c46304=ww3bwxa:#95c46304:0 ec64918b=magazines_remaining:magazines_remaining:0 d7a5d63e=rounds_remaining:rounds_remaining:0 4a893e74=q6nx6da:#4a893e74:0 67526982=te9ea3:#67526982:0 31182caf=rg3owia:#31182caf:0 6f3ab277=h_maw9a:#6f3ab277:0 4cbcc2a2=v7xdy8:#4cbcc2a2:0 7030c54e=q1mik:#7030c54e:0' },
    { id = 'f32cebf7', name = 'nyat8jc', group = 'bomb', label = 'hellbomb',
      f = '50ac6619=of_bfv:#50ac6619:0 dab52fe8=death_damage_type:death_damage_type:0 0565f571=r37v08:#0565f571:0 169d5ed7=pxtdanc:#169d5ed7:0 82830aed=state:state:0 cad5b537=n64_1le:#cad5b537:0 9ddf0683=max_health:max_health:0 95417727=z53yqx:#95417727:0 98b4aaf0=hpinuxg:#98b4aaf0:0 9a9b14c4=khxx8ka:#9a9b14c4:0 c336a25c=key:key:0 3ccffa7f=g5g7b9d:#3ccffa7f:0 d22b948c=owner:owner:0 c20428c6=k33u4bc:#c20428c6:0 6d1d5cfb=wm8p6fa:#6d1d5cfb:0 d7082cbf=faction_mask:faction_mask:0 b2587fbd=seed:seed:0 b6973fda=b5nwp2:#b6973fda:0 2504c72e=esxkb_d:#2504c72e:0 c780ed5e=failed:#c780ed5e:0 02cd2acc=tkf9otg:#02cd2acc:0 ba4551c7=mbtsw5h:#ba4551c7:0 d9085a49=p2peppa:#d9085a49:0 0d402cf0=l1_kbja:#0d402cf0:0 026539c7=kt2xzf:#026539c7:0 3711fc62=o3gpgla:#3711fc62:0 7f0acb18=jfqwh3:#7f0acb18:0 d7ffd7d1=aksdnb:#d7ffd7d1:0 ccd4ed7c=uzik3k:#ccd4ed7c:0 2279921a=rqt6n8:#2279921a:0 4be24c7a=x48rzvc:#4be24c7a:0 81ab86e7=sync_state:sync_state:0 788b9753=enabled_mask:enabled_mask:0 99901914=tkuebta:#99901914:0 1dd07f05=rv5vsb:#1dd07f05:0 39d141d6=gzsi_0d:#39d141d6:0 c4c9b9ef=destruction_state:destruction_state:0' },
    { id = 'e866a492', name = 'ku9copa', group = 'bomb', label = 'portable hellbomb',
      f = '50ac6619=of_bfv:#50ac6619:0 788b9753=enabled_mask:enabled_mask:0 99901914=tkuebta:#99901914:0 1dd07f05=rv5vsb:#1dd07f05:0 39d141d6=gzsi_0d:#39d141d6:0 8bbeb160=position:position:1 20605662=rotation:rotation:0 2d27198c=si4jg3:#2d27198c:0 98b4aaf0=hpinuxg:#98b4aaf0:0 c336a25c=key:key:0 3ccffa7f=g5g7b9d:#3ccffa7f:0 69889752=remaining:remaining:0 a5ae4500=drone:#a5ae4500:0 b2587fbd=seed:seed:0 b6973fda=b5nwp2:#b6973fda:0 2504c72e=esxkb_d:#2504c72e:0 c780ed5e=failed:#c780ed5e:0 02cd2acc=tkf9otg:#02cd2acc:0 ba4551c7=mbtsw5h:#ba4551c7:0 d9085a49=p2peppa:#d9085a49:0 0d402cf0=l1_kbja:#0d402cf0:0 026539c7=kt2xzf:#026539c7:0 3711fc62=o3gpgla:#3711fc62:0 7f0acb18=jfqwh3:#7f0acb18:0 d7ffd7d1=aksdnb:#d7ffd7d1:0 ccd4ed7c=uzik3k:#ccd4ed7c:0 2279921a=rqt6n8:#2279921a:0 4be24c7a=x48rzvc:#4be24c7a:0 81ab86e7=sync_state:sync_state:0' },
    { id = '5d9752f9', name = 'vvhx8ga', group = 'me', label = 'avatar_helldiver',
      f = '98b4aaf0=hpinuxg:#98b4aaf0:0 cd889dbc=r290mha:#cd889dbc:0 6ff0e58a=gz3n3yj:#6ff0e58a:0 5faee212=yekfpij:#5faee212:0 7870bb31=stamina:stamina:0 e3186939=enjo5k:#e3186939:0 af97ede7=burning_visible_percent:burning_visible_percent:0 bdc1cb8a=npqf7xc:#bdc1cb8a:0 4b7fae39=wfxoobb:#4b7fae39:0 b463e168=kv9qrhc:#b463e168:0 27c07e3e=u_tuw4a:#27c07e3e:0 248ff28e=spawn_time:spawn_time:0 913af9a2=awh5q9:#913af9a2:0 0c09236b=caj8s4a:#0c09236b:0 eef04e89=rvanyac:#eef04e89:0 cf55c86e=xllcyj:#cf55c86e:0 a5f83fa0=ragdoll_position:ragdoll_position:1 9256767e=network_mask:network_mask:0 7f6b358d=kd9p3bb:#7f6b358d:0 a09ccd0a=lhixsu:#a09ccd0a:0 b19ad128=active:active:0 50ac6619=of_bfv:#50ac6619:0 8bbeb160=position:position:1 3c01f356=nayfrv:#3c01f356:0 20efbed4=pgqdzdb:#20efbed4:0 d6a4a959=motion_mode:motion_mode:0 d49efb40=motion_enabled:motion_enabled:0 1aaa6ff0=mf2a3ma:#1aaa6ff0:0 aea15b36=s3s364a:#aea15b36:0 8df7fe03=nce2ueg:#8df7fe03:0 b3b69c52=atu93n:#b3b69c52:0 1510fa6a=is_falling:is_falling:0 75536352=dcd5rae:#75536352:0 268ac291=ittyy7c:#268ac291:0 dab52fe8=death_damage_type:death_damage_type:0 0565f571=r37v08:#0565f571:0 169d5ed7=pxtdanc:#169d5ed7:0 82830aed=state:state:0 cad5b537=n64_1le:#cad5b537:0 9ddf0683=max_health:max_health:0 95417727=z53yqx:#95417727:0 cb0453ea=health:health:0 9d550ad3=zone_health:zone_health:0 bbecde19=owrhyme:#bbecde19:0 8fd2d63e=xqavqoa:#8fd2d63e:0 2bbcabe5=input:#2bbcabe5:0 d1930672=a164bed:#d1930672:0 95c46304=ww3bwxa:#95c46304:0 788b9753=enabled_mask:enabled_mask:0 99901914=tkuebta:#99901914:0 1dd07f05=rv5vsb:#1dd07f05:0 39d141d6=gzsi_0d:#39d141d6:0 c336a25c=key:key:0 d7082cbf=faction_mask:faction_mask:0 be76ee23=vmi2e_i:#be76ee23:0 d92082f9=du7kbt:#d92082f9:0 5f8eb478=num_stims:num_stims:0 8d874f55=stance:#8d874f55:0 edbf0131=e326lmb:#edbf0131:0 2932144a=qig0n8b:#2932144a:0 4441caf8=rotation_enabled:rotation_enabled:0 c58881d5=gde9xi:#c58881d5:0 3a2b4f15=zuedkaa:#3a2b4f15:0 b2205a6e=isxcmda:#b2205a6e:0 1023782c=mak9ktd:#1023782c:0 ce125651=fydbu0b:#ce125651:0 e4d00fe1=u96o1lc:#e4d00fe1:0 dae681f4=v9v2iha:#dae681f4:0 6d976352=iqa_l2:#6d976352:0 a33df340=ggammg:#a33df340:0 c20428c6=k33u4bc:#c20428c6:0 6d1d5cfb=wm8p6fa:#6d1d5cfb:0' },
    { id = '803159b3', name = 'un6y1d', group = 'ship', label = 'player',
      f = 'a3df1643=dmvs3eu:#a3df1643:0 0f27c68e=baegche:#0f27c68e:0 cd889dbc=r290mha:#cd889dbc:0 086c3722=af8ict4:#086c3722:0 b03b8bce=index:index:0 7ed6949c=bcvzwsy:#7ed6949c:0 ebee098f=bhu3htf:#ebee098f:0 bd74fb92=aatorqx:#bd74fb92:0 83c8f804=aq3i_wa:#83c8f804:0 e0a22d09=body_type:body_type:0 e46a6928=aemtko7:#e46a6928:0 ff071a32=bcx1fhn:#ff071a32:0 b7d3a2ec=fyozq8d:#b7d3a2ec:0 3b12bd49=booster:#3b12bd49:0 4d905842=az99axl:#4d905842:0 9a54379a=bjb_zzn:#9a54379a:0 b90bf2ba=d3q3j_4:#b90bf2ba:0 964fcfe5=clqkgp0:#964fcfe5:0 31ea730a=cytqv1a:#31ea730a:0 bc362ac5=bzr_x28:#bc362ac5:0 1d7272d6=aly7go0:#1d7272d6:0 dfe49c6f=av_a06o:#dfe49c6f:0 64e318ce=aby__ac:#64e318ce:0 ae5166e8=bm979pl:#ae5166e8:0 aa7e1b9e=dcw5vvu:#aa7e1b9e:0 1733b7a0=a7cfqid:#1733b7a0:0 7f863207=a5asmd4:#7f863207:0 dba62235=s2ihyg:#dba62235:0 da68ae40=cf8u65d:#da68ae40:0 42f493f9=uwc7xcb:#42f493f9:0 69a28ffa=mw4zqmb:#69a28ffa:0 93699a9f=ng8t2h:#93699a9f:0 f4b46247=uto54dc:#f4b46247:0 f299681b=romjh2:#f299681b:0 6ed6cc5a=r00zbtd:#6ed6cc5a:0 bd5b4583=avatar_flags:avatar_flags:0' },
    { id = 'fe5119bc', name = 'c0sti5t', group = 'seaf', label = 'seaf_gun',
      f = 'c336a25c=key:key:0 50ac6619=of_bfv:#50ac6619:0 e0a79052=ouo7_o:#e0a79052:0 9611c029=aff_tl:#9611c029:0 cc0b45e5=qpjmo4:#cc0b45e5:0 9d5d6cc7=qoi7xi:#9d5d6cc7:0 3132608f=jkcsuw:#3132608f:0 49c250a6=fire_mode:fire_mode:0 31f86165=ozvglfc:#31f86165:0 09d8bef4=ewxe2e:#09d8bef4:0 95c46304=ww3bwxa:#95c46304:0 6f3ab277=h_maw9a:#6f3ab277:0 4cbcc2a2=v7xdy8:#4cbcc2a2:0 7030c54e=q1mik:#7030c54e:0 ac08fe53=ak4h2w:#ac08fe53:0 7a4bdbbe=target_position:target_position:1 5dd8181b=enabled_state:enabled_state:0 b6347304=kdu0mfc:#b6347304:0' },
    { id = '3575f70d', name = 'bdfj4ao', group = 'seaf', label = 'gen_seaf_gun',
      f = 'c336a25c=key:key:0 8bbeb160=position:position:1 ecf239ad=azvp4kg:#ecf239ad:1 0f922148=stage:stage:0 9d7cce7b=time_remaining:time_remaining:0 0b7b56cc=objective_state:objective_state:0 1c5443ad=ado7jm9:#1c5443ad:0 9f14f621=a3f4y9z:#9f14f621:0 9276521f=objective_index:objective_index:0 2cbc16a4=hidden:hidden:0 3c10a007=k316jut:#3c10a007:0 9b92f6a5=bdqbjc8:#9b92f6a5:0 7df7dce8=bjjj51p:#7df7dce8:0 d36aecc6=al0y8bp:#d36aecc6:0 276f81dd=amlphbl:#276f81dd:0 7cd7f8c9=cjf2qiw:#7cd7f8c9:0 7bd8de82=etfugjb:#7bd8de82:0 7c5f98b2=ae39nd3:#7c5f98b2:0 1264c583=dzost_a:#1264c583:0 a19fb26b=dpghn60:#a19fb26b:0 61855627=brncuqf:#61855627:0 d5635c2c=ahf667y:#d5635c2c:0' },
    { id = '250845e3', name = 'ah3cltc', group = 'seaf', label = 'seaf_drop_off',
      f = 'c336a25c=key:key:0 788b9753=enabled_mask:enabled_mask:0 99901914=tkuebta:#99901914:0 1dd07f05=rv5vsb:#1dd07f05:0 39d141d6=gzsi_0d:#39d141d6:0 403d474a=ncjuaxa:#403d474a:0 6e4f5b19=projectiles:projectiles:0 ca0ae4bd=dkmpepb:#ca0ae4bd:0 010ed77a=opicez:#010ed77a:0' },
    { id = '2f13298f', name = 'kxdhu6', group = 'seaf', label = 'seaf_shell',
      f = '0178a1ae=eb6iz2:#0178a1ae:0 c5d4c75c=o4x763a:#c5d4c75c:0 811754f0=mbyoxae:#811754f0:0 e875b703=bhc1yzc:#e875b703:0 9e7e0524=jo1523b:#9e7e0524:0 788b9753=enabled_mask:enabled_mask:0 99901914=tkuebta:#99901914:0 1dd07f05=rv5vsb:#1dd07f05:0 39d141d6=gzsi_0d:#39d141d6:0 c336a25c=key:key:0 8bbeb160=position:position:1 20605662=rotation:rotation:0 2d27198c=si4jg3:#2d27198c:0' },
    { id = '3ccba54a', name = 'b3ljjna', group = 'seaf', label = 'seaf_gun_ammo',
      f = '0178a1ae=eb6iz2:#0178a1ae:0 c5d4c75c=o4x763a:#c5d4c75c:0 811754f0=mbyoxae:#811754f0:0 e875b703=bhc1yzc:#e875b703:0 9e7e0524=jo1523b:#9e7e0524:0 788b9753=enabled_mask:enabled_mask:0 99901914=tkuebta:#99901914:0 1dd07f05=rv5vsb:#1dd07f05:0 39d141d6=gzsi_0d:#39d141d6:0 c336a25c=key:key:0 8bbeb160=position:position:1 20605662=rotation:rotation:0 2d27198c=si4jg3:#2d27198c:0 3ccffa7f=g5g7b9d:#3ccffa7f:0' },
    { id = '22454df5', name = 'rmzoopa', group = 'seaf', label = 'shell 22454df5',
      f = '0178a1ae=eb6iz2:#0178a1ae:0 c5d4c75c=o4x763a:#c5d4c75c:0 811754f0=mbyoxae:#811754f0:0 e875b703=bhc1yzc:#e875b703:0 9e7e0524=jo1523b:#9e7e0524:0 788b9753=enabled_mask:enabled_mask:0 99901914=tkuebta:#99901914:0 1dd07f05=rv5vsb:#1dd07f05:0 39d141d6=gzsi_0d:#39d141d6:0 c336a25c=key:key:0 8bbeb160=position:position:1 20605662=rotation:rotation:0 2d27198c=si4jg3:#2d27198c:0 3ccffa7f=g5g7b9d:#3ccffa7f:0' },
    { id = '58a6b551', name = 'adlqlz', group = 'seaf', label = 'shell 58a6b551',
      f = '0178a1ae=eb6iz2:#0178a1ae:0 c5d4c75c=o4x763a:#c5d4c75c:0 811754f0=mbyoxae:#811754f0:0 e875b703=bhc1yzc:#e875b703:0 9e7e0524=jo1523b:#9e7e0524:0 788b9753=enabled_mask:enabled_mask:0 99901914=tkuebta:#99901914:0 1dd07f05=rv5vsb:#1dd07f05:0 39d141d6=gzsi_0d:#39d141d6:0 c336a25c=key:key:0 8bbeb160=position:position:1 20605662=rotation:rotation:0 2d27198c=si4jg3:#2d27198c:0 3ccffa7f=g5g7b9d:#3ccffa7f:0' },
    { id = '5e48caee', name = 'n3w73e', group = 'seaf', label = 'shell 5e48caee',
      f = '0178a1ae=eb6iz2:#0178a1ae:0 c5d4c75c=o4x763a:#c5d4c75c:0 811754f0=mbyoxae:#811754f0:0 e875b703=bhc1yzc:#e875b703:0 9e7e0524=jo1523b:#9e7e0524:0 788b9753=enabled_mask:enabled_mask:0 99901914=tkuebta:#99901914:0 1dd07f05=rv5vsb:#1dd07f05:0 39d141d6=gzsi_0d:#39d141d6:0 c336a25c=key:key:0 8bbeb160=position:position:1 20605662=rotation:rotation:0 2d27198c=si4jg3:#2d27198c:0 3ccffa7f=g5g7b9d:#3ccffa7f:0' },
    { id = '76121bca', name = 'uv0f2y', group = 'seaf', label = 'shell 76121bca',
      f = '0178a1ae=eb6iz2:#0178a1ae:0 c5d4c75c=o4x763a:#c5d4c75c:0 811754f0=mbyoxae:#811754f0:0 e875b703=bhc1yzc:#e875b703:0 9e7e0524=jo1523b:#9e7e0524:0 788b9753=enabled_mask:enabled_mask:0 99901914=tkuebta:#99901914:0 1dd07f05=rv5vsb:#1dd07f05:0 39d141d6=gzsi_0d:#39d141d6:0 c336a25c=key:key:0 8bbeb160=position:position:1 20605662=rotation:rotation:0 2d27198c=si4jg3:#2d27198c:0 3ccffa7f=g5g7b9d:#3ccffa7f:0' },
    { id = 'baff629d', name = 'qlag98a', group = 'seaf', label = 'shell baff629d',
      f = '0178a1ae=eb6iz2:#0178a1ae:0 c5d4c75c=o4x763a:#c5d4c75c:0 811754f0=mbyoxae:#811754f0:0 e875b703=bhc1yzc:#e875b703:0 9e7e0524=jo1523b:#9e7e0524:0 788b9753=enabled_mask:enabled_mask:0 99901914=tkuebta:#99901914:0 1dd07f05=rv5vsb:#1dd07f05:0 39d141d6=gzsi_0d:#39d141d6:0 c336a25c=key:key:0 8bbeb160=position:position:1 20605662=rotation:rotation:0 2d27198c=si4jg3:#2d27198c:0 3ccffa7f=g5g7b9d:#3ccffa7f:0' },
    { id = 'f9b833b2', name = 'ogrbcdd', group = 'seaf', label = 'shell f9b833b2',
      f = '0178a1ae=eb6iz2:#0178a1ae:0 c5d4c75c=o4x763a:#c5d4c75c:0 811754f0=mbyoxae:#811754f0:0 e875b703=bhc1yzc:#e875b703:0 9e7e0524=jo1523b:#9e7e0524:0 788b9753=enabled_mask:enabled_mask:0 99901914=tkuebta:#99901914:0 1dd07f05=rv5vsb:#1dd07f05:0 39d141d6=gzsi_0d:#39d141d6:0 c336a25c=key:key:0 8bbeb160=position:position:1 20605662=rotation:rotation:0 2d27198c=si4jg3:#2d27198c:0 3ccffa7f=g5g7b9d:#3ccffa7f:0' },
    { id = '5f4c079d', name = 'tet0x7a', group = 'bomb', label = 'hive breaker drill',
      f = '50ac6619=of_bfv:#50ac6619:0 788b9753=enabled_mask:enabled_mask:0 99901914=tkuebta:#99901914:0 1dd07f05=rv5vsb:#1dd07f05:0 39d141d6=gzsi_0d:#39d141d6:0 2279921a=rqt6n8:#2279921a:0 4be24c7a=x48rzvc:#4be24c7a:0 81ab86e7=sync_state:sync_state:0 c336a25c=key:key:0 dab52fe8=death_damage_type:death_damage_type:0 0565f571=r37v08:#0565f571:0 169d5ed7=pxtdanc:#169d5ed7:0 82830aed=state:state:0 cad5b537=n64_1le:#cad5b537:0 9ddf0683=max_health:max_health:0 95417727=z53yqx:#95417727:0 cb0453ea=health:health:0 9d550ad3=zone_health:zone_health:0 bbecde19=owrhyme:#bbecde19:0 8fd2d63e=xqavqoa:#8fd2d63e:0 d7082cbf=faction_mask:faction_mask:0 b2587fbd=seed:seed:0 b6973fda=b5nwp2:#b6973fda:0 2504c72e=esxkb_d:#2504c72e:0 c780ed5e=failed:#c780ed5e:0 02cd2acc=tkf9otg:#02cd2acc:0 ba4551c7=mbtsw5h:#ba4551c7:0 d9085a49=p2peppa:#d9085a49:0 0d402cf0=l1_kbja:#0d402cf0:0 026539c7=kt2xzf:#026539c7:0 3711fc62=o3gpgla:#3711fc62:0 7f0acb18=jfqwh3:#7f0acb18:0 d7ffd7d1=aksdnb:#d7ffd7d1:0 ccd4ed7c=uzik3k:#ccd4ed7c:0 7a4bdbbe=target_position:target_position:1 f298010f=enabled:enabled:0 0d3e7714=y6ghu9:#0d3e7714:1 f1d8b86f=p2hfkg:#f1d8b86f:0 54c63742=y5t4snb:#54c63742:0 b538a8fd=bzdgzaa:#b538a8fd:0 6e6a5976=h75vmta:#6e6a5976:0 b19ad128=active:active:0 3ccffa7f=g5g7b9d:#3ccffa7f:0 8bbeb160=position:position:1 20605662=rotation:rotation:0 2d27198c=si4jg3:#2d27198c:0 e9bb563f=imagqpa:#e9bb563f:0 09c56a96=mokabp:#09c56a96:0' },
    { id = '12f13143', name = 'wg4ozib', group = 'bomb', label = 'hive breaker drill b',
      f = '50ac6619=of_bfv:#50ac6619:0 788b9753=enabled_mask:enabled_mask:0 99901914=tkuebta:#99901914:0 1dd07f05=rv5vsb:#1dd07f05:0 39d141d6=gzsi_0d:#39d141d6:0 2279921a=rqt6n8:#2279921a:0 4be24c7a=x48rzvc:#4be24c7a:0 81ab86e7=sync_state:sync_state:0 c336a25c=key:key:0 dab52fe8=death_damage_type:death_damage_type:0 0565f571=r37v08:#0565f571:0 169d5ed7=pxtdanc:#169d5ed7:0 82830aed=state:state:0 cad5b537=n64_1le:#cad5b537:0 9ddf0683=max_health:max_health:0 95417727=z53yqx:#95417727:0 cb0453ea=health:health:0 9d550ad3=zone_health:zone_health:0 bbecde19=owrhyme:#bbecde19:0 8fd2d63e=xqavqoa:#8fd2d63e:0 d7082cbf=faction_mask:faction_mask:0 b2587fbd=seed:seed:0 b6973fda=b5nwp2:#b6973fda:0 2504c72e=esxkb_d:#2504c72e:0 c780ed5e=failed:#c780ed5e:0 02cd2acc=tkf9otg:#02cd2acc:0 ba4551c7=mbtsw5h:#ba4551c7:0 d9085a49=p2peppa:#d9085a49:0 0d402cf0=l1_kbja:#0d402cf0:0 026539c7=kt2xzf:#026539c7:0 3711fc62=o3gpgla:#3711fc62:0 7f0acb18=jfqwh3:#7f0acb18:0 d7ffd7d1=aksdnb:#d7ffd7d1:0 ccd4ed7c=uzik3k:#ccd4ed7c:0 7a4bdbbe=target_position:target_position:1 f298010f=enabled:enabled:0 0d3e7714=y6ghu9:#0d3e7714:1 f1d8b86f=p2hfkg:#f1d8b86f:0 54c63742=y5t4snb:#54c63742:0 b538a8fd=bzdgzaa:#b538a8fd:0 6e6a5976=h75vmta:#6e6a5976:0 b19ad128=active:active:0 3ccffa7f=g5g7b9d:#3ccffa7f:0 8bbeb160=position:position:1 20605662=rotation:rotation:0 2d27198c=si4jg3:#2d27198c:0 e9bb563f=imagqpa:#e9bb563f:0 09c56a96=mokabp:#09c56a96:0' },
    { id = '294f0f56', name = 'lk2b1pb', group = 'bomb', label = 'aquifer drill',
      f = '50ac6619=of_bfv:#50ac6619:0 788b9753=enabled_mask:enabled_mask:0 99901914=tkuebta:#99901914:0 1dd07f05=rv5vsb:#1dd07f05:0 39d141d6=gzsi_0d:#39d141d6:0 2279921a=rqt6n8:#2279921a:0 4be24c7a=x48rzvc:#4be24c7a:0 81ab86e7=sync_state:sync_state:0 c336a25c=key:key:0 dab52fe8=death_damage_type:death_damage_type:0 0565f571=r37v08:#0565f571:0 169d5ed7=pxtdanc:#169d5ed7:0 82830aed=state:state:0 cad5b537=n64_1le:#cad5b537:0 9ddf0683=max_health:max_health:0 95417727=z53yqx:#95417727:0 cb0453ea=health:health:0 9d550ad3=zone_health:zone_health:0 bbecde19=owrhyme:#bbecde19:0 8fd2d63e=xqavqoa:#8fd2d63e:0 d7082cbf=faction_mask:faction_mask:0 b2587fbd=seed:seed:0 b6973fda=b5nwp2:#b6973fda:0 2504c72e=esxkb_d:#2504c72e:0 c780ed5e=failed:#c780ed5e:0 02cd2acc=tkf9otg:#02cd2acc:0 ba4551c7=mbtsw5h:#ba4551c7:0 d9085a49=p2peppa:#d9085a49:0 0d402cf0=l1_kbja:#0d402cf0:0 026539c7=kt2xzf:#026539c7:0 3711fc62=o3gpgla:#3711fc62:0 7f0acb18=jfqwh3:#7f0acb18:0 d7ffd7d1=aksdnb:#d7ffd7d1:0 ccd4ed7c=uzik3k:#ccd4ed7c:0 7a4bdbbe=target_position:target_position:1 f298010f=enabled:enabled:0 0d3e7714=y6ghu9:#0d3e7714:1 f1d8b86f=p2hfkg:#f1d8b86f:0 54c63742=y5t4snb:#54c63742:0 b538a8fd=bzdgzaa:#b538a8fd:0 6e6a5976=h75vmta:#6e6a5976:0 b19ad128=active:active:0 3ccffa7f=g5g7b9d:#3ccffa7f:0 8bbeb160=position:position:1 20605662=rotation:rotation:0 2d27198c=si4jg3:#2d27198c:0 e9bb563f=imagqpa:#e9bb563f:0 09c56a96=mokabp:#09c56a96:0' },
    { id = 'd55e91c6', name = 'onmf43b', group = 'probe', label = 'hellbomb d55e91c6',
      f = '50ac6619=of_bfv:#50ac6619:0 dab52fe8=death_damage_type:death_damage_type:0 0565f571=r37v08:#0565f571:0 169d5ed7=pxtdanc:#169d5ed7:0 82830aed=state:state:0 cad5b537=n64_1le:#cad5b537:0 9ddf0683=max_health:max_health:0 95417727=z53yqx:#95417727:0 98b4aaf0=hpinuxg:#98b4aaf0:0 9a9b14c4=khxx8ka:#9a9b14c4:0 c336a25c=key:key:0 3ccffa7f=g5g7b9d:#3ccffa7f:0 d22b948c=owner:owner:0 c20428c6=k33u4bc:#c20428c6:0 6d1d5cfb=wm8p6fa:#6d1d5cfb:0 0d3e7714=y6ghu9:#0d3e7714:1 f1d8b86f=p2hfkg:#f1d8b86f:0 d7082cbf=faction_mask:faction_mask:0 b2587fbd=seed:seed:0 b6973fda=b5nwp2:#b6973fda:0 2504c72e=esxkb_d:#2504c72e:0 c780ed5e=failed:#c780ed5e:0 02cd2acc=tkf9otg:#02cd2acc:0 ba4551c7=mbtsw5h:#ba4551c7:0 d9085a49=p2peppa:#d9085a49:0 0d402cf0=l1_kbja:#0d402cf0:0 026539c7=kt2xzf:#026539c7:0 3711fc62=o3gpgla:#3711fc62:0 7f0acb18=jfqwh3:#7f0acb18:0 d7ffd7d1=aksdnb:#d7ffd7d1:0 ccd4ed7c=uzik3k:#ccd4ed7c:0 2279921a=rqt6n8:#2279921a:0 4be24c7a=x48rzvc:#4be24c7a:0 81ab86e7=sync_state:sync_state:0 788b9753=enabled_mask:enabled_mask:0 99901914=tkuebta:#99901914:0 1dd07f05=rv5vsb:#1dd07f05:0 39d141d6=gzsi_0d:#39d141d6:0 c4c9b9ef=destruction_state:destruction_state:0' },
    { id = '2199ab14', name = 'ifjg6', group = 'probe', label = 'hellbomb-like 2199ab14',
      f = '50ac6619=of_bfv:#50ac6619:0 dab52fe8=death_damage_type:death_damage_type:0 0565f571=r37v08:#0565f571:0 169d5ed7=pxtdanc:#169d5ed7:0 82830aed=state:state:0 cad5b537=n64_1le:#cad5b537:0 9ddf0683=max_health:max_health:0 95417727=z53yqx:#95417727:0 98b4aaf0=hpinuxg:#98b4aaf0:0 9a9b14c4=khxx8ka:#9a9b14c4:0 c336a25c=key:key:0 3ccffa7f=g5g7b9d:#3ccffa7f:0 c20428c6=k33u4bc:#c20428c6:0 6d1d5cfb=wm8p6fa:#6d1d5cfb:0 0d3e7714=y6ghu9:#0d3e7714:1 f1d8b86f=p2hfkg:#f1d8b86f:0 d7082cbf=faction_mask:faction_mask:0 788b9753=enabled_mask:enabled_mask:0 99901914=tkuebta:#99901914:0 1dd07f05=rv5vsb:#1dd07f05:0 39d141d6=gzsi_0d:#39d141d6:0 2279921a=rqt6n8:#2279921a:0 4be24c7a=x48rzvc:#4be24c7a:0 81ab86e7=sync_state:sync_state:0 54c63742=y5t4snb:#54c63742:0 b538a8fd=bzdgzaa:#b538a8fd:0 6e6a5976=h75vmta:#6e6a5976:0 b19ad128=active:active:0 b2587fbd=seed:seed:0 b6973fda=b5nwp2:#b6973fda:0 2504c72e=esxkb_d:#2504c72e:0 c780ed5e=failed:#c780ed5e:0 02cd2acc=tkf9otg:#02cd2acc:0 ba4551c7=mbtsw5h:#ba4551c7:0 d9085a49=p2peppa:#d9085a49:0 0d402cf0=l1_kbja:#0d402cf0:0 026539c7=kt2xzf:#026539c7:0 3711fc62=o3gpgla:#3711fc62:0 7f0acb18=jfqwh3:#7f0acb18:0 d7ffd7d1=aksdnb:#d7ffd7d1:0 ccd4ed7c=uzik3k:#ccd4ed7c:0' },
    { id = 'f439bdce', name = 'uo1re8c', group = 'probe', label = 'gater rig',
      f = '50ac6619=of_bfv:#50ac6619:0 0d3e7714=y6ghu9:#0d3e7714:1 f1d8b86f=p2hfkg:#f1d8b86f:0 a09ccd0a=lhixsu:#a09ccd0a:0 b19ad128=active:active:0 69889752=remaining:remaining:0 a5ae4500=drone:#a5ae4500:0 d7082cbf=faction_mask:faction_mask:0 dab52fe8=death_damage_type:death_damage_type:0 0565f571=r37v08:#0565f571:0 169d5ed7=pxtdanc:#169d5ed7:0 82830aed=state:state:0 cad5b537=n64_1le:#cad5b537:0 9ddf0683=max_health:max_health:0 95417727=z53yqx:#95417727:0 a5f83fa0=ragdoll_position:ragdoll_position:1 9256767e=network_mask:network_mask:0 7f6b358d=kd9p3bb:#7f6b358d:0 788b9753=enabled_mask:enabled_mask:0 99901914=tkuebta:#99901914:0 1dd07f05=rv5vsb:#1dd07f05:0 39d141d6=gzsi_0d:#39d141d6:0 98b4aaf0=hpinuxg:#98b4aaf0:0 6d2d83f8=ewc85we:#6d2d83f8:0 7d9563dd=urk5h7a:#7d9563dd:0 d8819b3e=locked:#d8819b3e:0 cb0453ea=health:health:0 9d550ad3=zone_health:zone_health:0 bbecde19=owrhyme:#bbecde19:0 8fd2d63e=xqavqoa:#8fd2d63e:0 c336a25c=key:key:0 0c0bd772=qk3df8:#0c0bd772:0 d9810f60=fuel:#d9810f60:0 da1ad977=ujwrsce:#da1ad977:0 256605bd=qqo9f7a:#256605bd:0 791943f0=nb2icya:#791943f0:0 91f98cec=timestamp:timestamp:0 7615f45d=jupdjna:#7615f45d:0 eeb1225e=a00wd5d:#eeb1225e:0 cca43d10=gc8ab:#cca43d10:0 5a8871e3=yd7j5ra:#5a8871e3:0 e00857ad=wn4bd5g:#e00857ad:0 d648e3a3=brake:#d648e3a3:0 4828beb2=rpm:rpm:0 8db8f9a4=gear:#8db8f9a4:0 13daabe6=nbzay1:#13daabe6:0 b23ad39c=yxmfqgb:#b23ad39c:0 ad7ddda8=f4hx_6:#ad7ddda8:0 fafc1456=cmd561c:#fafc1456:0 b8ba2a04=wiksuti:#b8ba2a04:0 5b7d5691=ep67bq:#5b7d5691:0 e144c5e3=mm9hm0:#e144c5e3:0 3b5a954f=y1lw6wb:#3b5a954f:0 6396946a=g6k330b:#6396946a:0 3ccffa7f=g5g7b9d:#3ccffa7f:0' },
  },
}
-- ======== data_strat.lua
-- What each stratagem is and what to mark for it. Sizes (m) began as probe 0.3's, which the user found accurate in play
-- (2026-10-27); the barrages, the 120's shell and the Eagles' bombs are the research's of 2026-11-01
-- (analysis/brm-research-2026-11-01): "area" = the circle round the whole barrage, "shell_r" = one shell's circle.
-- Kinds: 'barrage' (its area, and a circle per shell; `shells = false`: its shells followed but drawn none), 'walking',
-- 'area' (one circle, nothing followed), 'single' (one shell at the beacon), 'eagle', 'mortar', 'none'. Provisional
-- entries are guesses (the wiki's sizes, the shapes the user described) for the user to correct from play.
local DEFS = {
  -- (barrages land in a map-aligned square, 442 logged landings: the circle reaches its corners: half-width 30.6, 22.95
  -- and 25 x 1.414, rounded up. `area` is with Atmospheric Monitoring, -15 %, `area_bare` without it; `dense`: High-
  -- Density Explosives adds 10 % to its blast. Which applies goes by the thrower's ship: Zones.ship)
  ['Orbital 380mm HE Barrage'] = { kind = 'barrage', area = 44, area_bare = 51, shell_r = 15, dense = true },
  ['Orbital 120mm HE Barrage'] = { kind = 'barrage', area = 33, area_bare = 39, shell_r = 10, dense = true },
  -- salvos march about 100 m the way the ball was thrown
  ['Orbital Walking Barrage'] = { kind = 'walking', length = 100, area = 30, shell_r = 15, dense = true },
  -- 4 shells, each followed, bursting in the air ("safe at about 30 m")
  ['Orbital Airburst Strike'] = { kind = 'barrage', area = 25, shell_r = 15, provisional = true },
  -- Orbital Napalm Barrage: outer barrage area (36m) + individual falling shell blast rings (10m)
  ['Orbital Gatling Barrage'] = { kind = 'area', area = 20, provisional = true },
  ['Orbital Napalm Barrage'] = { kind = 'barrage', area = 36, shell_r = 10, dense = true, provisional = true },
  -- (1.2.4's second build, the user: "orbital confetti somehow gets blast markers and circles ... it shouldnt have
  -- anything". Its ball, #145, was "unknown, nothing drawn", but its 3-4 orbital units each (the strikes' own unit,
  -- bursting ~20 m up) were drawn as shells of no strike, with filling circles, their rings 3-12 m from its beacon (16
  -- logged, 2026-11-03 18:44-18:46). Nothing drawn, and it claims the shells landing within `claim` m of it, so they
  -- draw nothing either. A barrage drawing shell circles still wins any shell inside its own area: Track.owner_of)
  ['Orbital Confetti'] = { kind = 'barrage', area = 0, claim = 25, shells = false },
  -- one shell at the beacon: its circle from the beacon until the shell is down
  ['Orbital Precision Strike'] = { kind = 'single', r = 12, dense = true, provisional = true },
  ['Orbital Gas Strike'] = { kind = 'single', r = 15, provisional = true },
  -- (two shells in 3 s, each its own circle; it doesn't hurt: faint, never red, as the Eagle's. No area: no circle
  -- round them)
  ['Orbital Smoke Strike'] = { kind = 'barrage', area = 0, shell_r = 12, smoke = true, provisional = true },
  ['Orbital EMS Strike'] = { kind = 'single', r = 13, provisional = true },
  -- the SEAF gun's beacon: the circle of the shell it will be fired (Seaf: the next in the gun's rack), `seaf` by its
  -- ProjectileType id, the game's mid blast radius as for the strikes (the game's data, 2026-10-31: High-Yield told by
  -- elimination, Mini-Nuke never fired in a log; Smoke faint and never red, as the other smokes). It fills up to its
  -- landing, `eta` s after the beacon's (8.0-8.2 in the 5 shots of 2026-11-02). Its 9 logged shells came down 0.4-6.4
  -- m from the beacon. A shell that can't be read (the rack is the host's) or isn't in `seaf`: one faint circle, never
  -- red, at the largest shell's size (`area`, `smoke`)
  ['SEAF Artillery'] = { kind = 'area', area = 25, smoke = true, eta = 8.0, provisional = true,
                         seaf = { [73] = { name = 'Explosive', r = 12 }, [344] = { name = 'High-Yield', r = 20 },
                                  [101] = { name = 'Mini-Nuke', r = 25 }, [147] = { name = 'Napalm', r = 13 },
                                  [94] = { name = 'Static', r = 13 },
                                  [11] = { name = 'Smoke', r = 13, smoke = true } } },
  -- Eagles: the footprint goes by the Eagle's own network type or number (EAGLE, EAGLE_NUM below)
  ['Eagle 500kg Bomb'] = { kind = 'eagle' },
  ['Eagle Airstrike'] = { kind = 'eagle' },
  ['Eagle Gas Strike'] = { kind = 'eagle' },
  ['Eagle Napalm Airstrike'] = { kind = 'eagle' },
  ['Eagle Cluster Bomb'] = { kind = 'eagle' },
  ['Eagle 110mm Rocket Pods'] = { kind = 'eagle' },
  ['Eagle Strafing Run'] = { kind = 'eagle' },
  -- it doesn't explode, but the user asked for it (2026-10-29): drawn faint, never red (PATTERN.smoke)
  ['Eagle Smoke Strike'] = { kind = 'eagle' },
  ['Mortar Sentry'] = { kind = 'mortar' },
  ['Gas Mortar Sentry'] = { kind = 'mortar' },
  ['EMS Mortar Sentry'] = { kind = 'mortar' },
  -- nothing to mark
  ['Resupply'] = { kind = 'none' },
  ['Reinforce'] = { kind = 'none' },
  -- drawn from their own objects once armed (HELLBOMB below), not from the beacon
  ['Hellbomb'] = { kind = 'none' },
  ['Portable Hellbomb'] = { kind = 'none' },
}
-- the ball's stratagem_type number -> its name (probe logs; the user's screenshots of 2026-10-28 with F9 "Show
-- stratagem numbers" on)
-- Build 26926980 (Update 8.0.0) fallback type IDs + internal-name map for dynamic Data Hub sync
local NUMBER = {
  [3]   = 'Eagle 500kg Bomb',       [4]   = 'Orbital Gatling Barrage',
  [19]  = 'Eagle Airstrike',        [20]  = 'Eagle Gas Strike',
  [23]  = 'Orbital Walking Barrage',[31]  = 'SEAF Artillery',
  [33]  = 'Eagle Strafing Run',     [34]  = 'Portable Hellbomb',
  [36]  = 'Resupply',               [37]  = 'Orbital EMS Strike',
  [38]  = 'Eagle Strafing Run',     [41]  = 'Eagle Smoke Strike',
  [44]  = 'Orbital Gas Strike',     [45]  = 'Hellbomb',
  [46]  = 'Eagle Napalm Airstrike', [48]  = 'EMS Mortar Sentry',
  [53]  = 'Eagle Strafing Run',     [57]  = 'Gas Mortar Sentry',
  [64]  = 'Portable Hellbomb',      [68]  = 'Orbital Walking Barrage',
  [72]  = 'Eagle Cluster Bomb',     [79]  = 'Eagle Airstrike',
  [83]  = 'Orbital Smoke Strike',   [92]  = 'Orbital Airburst Strike',
  [109] = 'Eagle Strafing Run',     [113] = 'Eagle Airstrike',
  [115] = 'Eagle 500kg Bomb',       [117] = 'Orbital Napalm Barrage',
  [120] = 'Resupply',               [129] = 'Mortar Sentry',
  [130] = 'Orbital Precision Strike',[132] = 'Portable Hellbomb',
  [136] = 'Reinforce',              [137] = 'Orbital 380mm HE Barrage',
  [139] = 'Eagle Gas Strike',       [140] = 'Eagle Smoke Strike',
  [147] = 'Hellbomb',               [148] = 'Eagle Napalm Airstrike',
  [151] = 'Orbital 120mm HE Barrage',[156] = 'Hellbomb',
  [157] = 'Eagle 110mm Rocket Pods',[159] = 'Orbital Confetti',
  [164] = 'Eagle 110mm Rocket Pods',
}
local INTERNAL_TO_DEF = {
  EagleBomb = 'Eagle 500kg Bomb', BomberCarpet500 = 'Eagle 500kg Bomb',
  EagleAirstrike = 'Eagle Airstrike', BomberCarpetBomb = 'Eagle Airstrike', CarpetBomb = 'Eagle Airstrike',
  EagleStrafe = 'Eagle Strafing Run', EagleCAS = 'Eagle Strafing Run',
  EagleFlyBy = 'Eagle Strafing Run', BomberGunpods = 'Eagle Strafing Run',
  EagleAirstrikeSmoke = 'Eagle Smoke Strike', BomberSmoke = 'Eagle Smoke Strike',
  EagleAirstrikeGas = 'Eagle Gas Strike', BomberGas = 'Eagle Gas Strike',
  EagleAirstrikeNapalm = 'Eagle Napalm Airstrike', BomberCarpetNapalm = 'Eagle Napalm Airstrike',
  EagleClusterbombs = 'Eagle Cluster Bomb',
  EagleRocket = 'Eagle 110mm Rocket Pods', EagleMissile = 'Eagle 110mm Rocket Pods',
  OrbitalBarrage = 'Orbital 380mm HE Barrage',
  OrbitalStrike = 'Orbital 120mm HE Barrage',
  OrbitalWalkingBarrage = 'Orbital Walking Barrage',
  OrbitalWalkingBarrageSmoke = 'Orbital Walking Barrage',
  OrbitalShot = 'Orbital Airburst Strike',
  OrbitalGatlingBarrage = 'Orbital Gatling Barrage',
  OrbitalNapalmBarrage = 'Orbital Napalm Barrage',
  OrbitalConfetti = 'Orbital Confetti',
  OrbitalShell = 'Orbital Precision Strike',
  OrbitalGas = 'Orbital Gas Strike',
  OrbitalSmoke = 'Orbital Smoke Strike',
  OrbitalStun = 'Orbital EMS Strike',
  SEAF_Gun = 'SEAF Artillery',
  TurretMortar = 'Mortar Sentry',
  TurretMortar_Gas = 'Gas Mortar Sentry',
  TurretMortar_Staticfield = 'EMS Mortar Sentry',
  AmmoRack = 'Resupply', AmmoRack_PresidentReward = 'Resupply',
  ReinforcementBeacon = 'Reinforce', Tutorial_ReinforcementBeacon = 'Reinforce',
  DropoffHellbomb = 'Hellbomb', Nuke = 'Hellbomb', BomberNuke = 'Hellbomb',
  HellbombBackpack = 'Portable Hellbomb', MissionHellbombBackpack = 'Portable Hellbomb',
  CarryableBombSting = 'Portable Hellbomb',
}
local STRAT = {}
local function make_strat_entry(name)
  local d = DEFS[name]
  if not d then return nil end
  local e = { name = name }
  for k, v in pairs(d) do e[k] = v end
  return e
end
for n, name in pairs(NUMBER) do
  local e = make_strat_entry(name)
  if e then STRAT[n] = e end
end

-- Eagles by their network type: a measured pattern, a provisional strip, or false (nothing: the user's decision for
-- the 110mm rocket pods; fly-by and the plain plane don't explode). A strip is { ahead, behind, half } in
-- metres from the beacon along the flight, `after` = how long it stays once its ball has gone (it has no bombs to wait
-- for); the gun pods' is guessed from the wiki: HE rounds outer 5 m, a line from the beacon about 50 m on.
local EAGLE = {
  eagle_bomb = 'p500', eagle_airstrike = 'airstrike', eagle_gas = 'gas', eagle_napalm = 'napalm',
  eagle_clusterbombs = { ahead = 37, behind = 55, half = 17, after = 2.5, provisional = true },
  eagle_airstrike_smoke = 'smoke',
  eagle_gunpods = { ahead = 50, behind = 5, half = 6, provisional = true },
  eagle_rocket = 'rocket', eagle_empty = false, eagle_base = false, eagle_missile_plane = false,
}
-- ... and by its number, before its type: the Strafing Run (#31) flies the plain Eagle (eagle_base), its gun along the
-- flight (a guess, like the gun pods')
local STRAFE_STRIP = { ahead = 50, behind = 5, half = 5, after = 1.5, provisional = true }
local EAGLE_NUM = { [33] = STRAFE_STRIP, [38] = STRAFE_STRIP, [53] = STRAFE_STRIP, [109] = STRAFE_STRIP }
local STRAFE_INTERNAL = { EagleStrafe = true, EagleCAS = true, EagleFlyBy = true, BomberGunpods = true }
local EARLY_CLUSTER_STRIP = { ahead = 46, behind = 46, half = 17, after = 2.5 }
local EARLY_EAGLE_DEFS = {
  p500      = { pat = 'p500', perp = false, fallback_center = true },
  airstrike = { pat = 'airstrike', perp = true },
  smoke     = { pat = 'smoke', perp = true },
  cluster   = { strip = EARLY_CLUSTER_STRIP, perp = true },
  gas       = { pat = 'gas', perp = true },
  napalm    = { pat = 'napalm', perp = true },
}
local EARLY_EAGLE_INTERNAL = {
  EagleBomb = 'p500', BomberCarpet500 = 'p500',
  EagleAirstrike = 'airstrike', BomberCarpetBomb = 'airstrike', CarpetBomb = 'airstrike',
  EagleAirstrikeSmoke = 'smoke', BomberSmoke = 'smoke',
  EagleClusterbombs = 'cluster',
  EagleAirstrikeGas = 'gas', BomberGas = 'gas',
  EagleAirstrikeNapalm = 'napalm', BomberCarpetNapalm = 'napalm',
}
local EARLY_EAGLE = {
  [3]   = EARLY_EAGLE_DEFS.p500,      [115] = EARLY_EAGLE_DEFS.p500,
  [19]  = EARLY_EAGLE_DEFS.airstrike, [79]  = EARLY_EAGLE_DEFS.airstrike, [113] = EARLY_EAGLE_DEFS.airstrike,
  [41]  = EARLY_EAGLE_DEFS.smoke,     [140] = EARLY_EAGLE_DEFS.smoke,
  [72]  = EARLY_EAGLE_DEFS.cluster,
  [20]  = EARLY_EAGLE_DEFS.gas,       [139] = EARLY_EAGLE_DEFS.gas,
  [46]  = EARLY_EAGLE_DEFS.napalm,    [148] = EARLY_EAGLE_DEFS.napalm,
}
local catalog_synced = false
local function sync_strat_catalog()
  if catalog_synced or type(chef.stratagem_catalog) ~= 'function' then return end
  local ok, cat = pcall(chef.stratagem_catalog)
  if not ok or type(cat) ~= 'table' then return end
  local n_items = 0
  for _, entry in pairs(cat) do
    if type(entry) == 'table' and type(entry.type) == 'number' and type(entry.internal) == 'string' then
      n_items = n_items + 1
      local def_name = INTERNAL_TO_DEF[entry.internal]
      if def_name then
        local e = make_strat_entry(def_name)
        if e then STRAT[entry.type] = e end
      end
      if STRAFE_INTERNAL[entry.internal] then
        EAGLE_NUM[entry.type] = STRAFE_STRIP
      end
      local early_key = EARLY_EAGLE_INTERNAL[entry.internal]
      if early_key then
        EARLY_EAGLE[entry.type] = EARLY_EAGLE_DEFS[early_key]
      end
    end
  end
  if n_items > 0 then catalog_synced = true end
end
-- measured bomb patterns: { along, cross } from the beacon; along = with the flight, cross = positive to the LEFT of
-- the flight (the normal (-d.y, d.x)); r = one bomb's circle (probe 0.3's 8 m until the research of 2026-11-01).
--   * airstrike: probe log of 2026-10-27 (one run, the bombs' last seen points); re-measure;
--   * 500kg: 15 runs, 4.1-6.2 m short and never to the side, the average. Its bomb sits `fuse` s where it lands before
--     it goes off (the user's screenshots of 2026-10-28) and kills out to about 25 m (the user died 15-24 m out; the
--     wiki: 25 m): one 25 m circle (0.9.2-0.9.4 drew 15 m with an `outer` ring at 25 m, and the gap between was as
--     deadly, the user found); `arrow = 'back'`: its arrowhead behind the circle, pointing back the way the Eagle came
--     (the user's sketch);
--     `core`: HUD+ drew a blast twice, the same picture at its inner and outer radius, so the middle read stronger (the
--     user: "more like HUD+"): the 25 m fill runs under it, so there's no empty gap to die in, and it goes red with the
--     25 m;
--   * gas: 0.9.0's logs (each landing carried down to the ground), two runs;
--   * napalm (#136): three runs, the average; cluster (#68): two runs 6-10 m apart, the average, a wider circle;
--   * smoke (#39): the user's two runs of 2026-10-29 (1.0.1's log of an Eagle drawn nothing), the average: 8 bombs in
--     two rows 4.9 m either side of the flight, 3-5 m apart run to run; r a guess; `smoke`: drawn faint (the area
--     picture) and never red, since smoke doesn't hurt.
local PATTERN = {
  p500 = { r = 25, core = 15, fuse = 1.5, arrow = 'back', { -5.2, 0 } },
  rocket = { r = 12, core = 6, arrow = 'back', after = 2.0, { 0, 0 } },
  airstrike = { r = 10, { -18.4, 7.0 }, { -11.4, -7.0 }, { -5.3, 7.0 }, { 3.1, -7.0 }, { 7.0, 7.0 }, { 16.2, -7.0 } },
  gas = { r = 12, { -13.8, -4 }, { -1.3, 0 }, { 11.5, -4 } },
  napalm = { r = 10, provisional = true, { -22.1, 1 }, { -7.8, -1 }, { 6.1, 1 }, { 20.6, -1 } },
  cluster = { r = 12, provisional = true, { -43.0, 2.4 }, { -15.4, -3.4 }, { 10.7, 4.4 }, { 25.2, -5.0 } },
  smoke = { r = 12, provisional = true, smoke = true, { -21.2, 4.8 }, { -13.2, -4.9 }, { -6.9, 4.9 }, { 0.9, -4.9 },
            { 5.9, 4.9 }, { 12.5, -4.9 }, { 16.9, 5.0 }, { 21.6, -4.9 } },
}
-- the falling things' unit kinds (probe logs)
local KINDS = { orbital = '2f394d3f3119a005', mortar = 'a6cd8a90185b6567', bomb = '71e52f800636b336' }
-- The pictures this addon's patch carries (murmur64 of mods/blastradius/<name>) and what it paints them with, by
-- group: enemy circles: the hazard rim, filled and outline, and a red dash and a red inside for standing in one; the
-- game's decal unit, its always-loaded 1x1 white texture (probe 0.3: the decal's own material shows it) and the names
-- of the material's two settings; each of the others white and red (red: you stand inside): outline rings, filled
-- circles (disc: a blast or a barrage; area: fainter, the smokes') and a strip's plain fill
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
weapon_chef.pictures = DECAL
-- mortar sentries by network type: a round's circle (probe 0.3: 7 m; the gas mortar's cloud 7 m and the EMS mortar's
-- stun field 10 m are provisional)
local MORTAR = { mortar_turret = { r = 7 }, mortar_turret_gas = { r = 7, provisional = true },
                 mortar_turret_staticfield = { r = 10, provisional = true } }
-- hellbombs by their network type's label (the user's Portable Hellbomb tests, 0.9.2 and 0.9.2.1 logs of 2026-10-28;
-- the wiki: both kill within 17 m, very likely out to 25 m, and knock you down to 45 m): `r` its one filled circle (the
-- user, 0.9.3: a 17 m circle in a 25 m ring left a gap that killed anyway; `outer` would add a reach ring), `at` the
-- field holding where it is; `worn`: it can be carried, and while it is the game leaves `at` where it was picked up, so
-- its wearer is where it is. Each has the same fields (HB_FIELD): `state` 0 sitting, 1 armed, 2 gone off; `arm` the
-- 2 s of arming counting down, then `fuse` its 10 s (HB_FUSE); `peer` the player it's with
-- (1.2.6) The mission drills carry the same fields (data_net: Nuke Nursery's Hive Breaker Drill and its twin
-- type, the Illuminate lair's Aquifer Drill). Their blast isn't published: the hellbomb's 25 m, as every
-- hellbomb-class row of the data is (17 / 25 / 45). `counted`: drawn only while one of its counts falls, 15 s or
-- less to go (HB_COUNT: Net's count_at, Zones), filling to that count's end, whatever its state says: what that says
-- through minutes of drilling isn't known (the same fields sit on 76 terminal types). The user's Nuke Nursery with
-- Debug log on will say
local HELLBOMB = {
  hellbomb = { r = 25, at = '#9a9b14c4' },
  ['portable hellbomb'] = { r = 25, at = 'position', worn = true },
  ['hive breaker drill'] = { r = 25, at = 'position', counted = true },
  ['hive breaker drill b'] = { r = 25, at = 'position', counted = true },
  ['aquifer drill'] = { r = 25, at = 'position', counted = true },
}
local HB_FIELD = { state = '#b6973fda', arm = '#02cd2acc', fuse = '#0d402cf0', peer = '#3ccffa7f' }
local HB_FUSE, HB_ARM = 10, 2
-- (a count's most, s; how long since it last fell it's still running, s)
local HB_COUNT = { most = 15, fresh = 0.5 }
local MORTAR_R, DEFAULT_SHELL_R = 7, 10
local MORTAR_G = -62               -- m/s^2: a mortar round's pull (probe 0.1 tracks)
-- m/s^2: an orbital shell's: about 400 m/s down at first, plain gravity on it, never sideways. Probe 0.3's 28 tracks
-- said 10.5; 239 logged shells say 10.0 +- 0.1, and 10.5's half a metre more pull is the ring's whole miss: the time
-- left comes out short by 0.5 x 0.69 x t^2 / 405, so a ring falls short by the shell's sideways speed times that: 2.1 m
-- on a 380 (t 3.06 s, 267 m/s sideways, 2.3 m measured), 0.36 m on a 120 (t 2.43 s, 72 m/s, 0.35 measured). A straight
-- line from its first frames lands 2-4 m long, the way it flies
local SHELL_G = -9.81
-- ======== seaf.lua
-- Seaf: the shell each SEAF Artillery beacon will be fired, for its circle (DEFS' `seaf`). The gun's rack
-- (seaf_drop_off) lists the shells loaded by their ProjectileType id, in order, as `projectiles`: the first is the next
-- to fire, and each shot takes it off (2026-11-02: loaded {94} .. {94 11 147 73 73}, then {11 147 73 73} .. {} shot by
-- shot; Static went first). So the beacons waiting for their shots stand in line: the first waiting the first shell,
-- the next the second, and a shot (the list one shorter) is the longest waiting one's, its shell the one taken off. A
-- gun's shell coming down (Track) within REACH of a beacon is that beacon's: its circle is down (one debug line).
-- On a beacon's record (Net's): `seaf_id` its shell, `seaf_shot` when its shot went, `seaf_down` when its shell landed.
local Seaf = (function()
  local Seaf = {}
  local sqrt, fmt = math.sqrt, string.format
  local STALE = 1        -- s: a list not read for this long is no longer the rack's (it went, or isn't listed now)
  local REACH = 10       -- m: a gun's shell down this near a beacon is its (its 9 logged shells: 0.4-6.4 m)
  local queue, queue_at, shots, t0, rack_id, two = nil, 0, {}, 0, nil, false

  local function seaf_def(b)
    local d = b.num ~= nil and STRAT[b.num]
    return d and d.seaf and d or nil
  end
  local function fresh(now)
    if queue and now - queue_at > STALE then queue, shots = nil, {} end
  end

  -- the rack's `projectiles` as read (goid: its object): its shells up to the first slot that holds none (0, or
  -- nothing). Shots: the fewest shells off the front of the last list read that leave the rest starting the new one,
  -- as shells are fired from the front and loaded at the back (a shot and a load in one read still show: {73} then
  -- {94}). Two racks on one map (never seen): one line of shells can't be told from the other's, so from then on this
  -- mission no beacon gets a shell, and they keep the faint circle
  function Seaf.rack(v, now, goid)
    if type(v) ~= 'table' or two then return end
    fresh(now)
    if queue and goid ~= nil and rack_id ~= nil and goid ~= rack_id then
      two, queue, shots = true, nil, {}
      U.debug('[%.1f] SEAF: two guns\' racks read: no shell sizes this mission', now - t0)
      return
    end
    rack_id = goid
    local list = {}
    for i = 1, 16 do
      local id = tonumber(v[i])
      if not id or id <= 0 then break end
      list[i] = id
    end
    if queue then
      local n = #queue
      for k = 0, #queue do
        local same = true
        for i = 1, #queue - k do
          if list[i] ~= queue[k + i] then
            same = false
            break
          end
        end
        if same then
          n = k
          break
        end
      end
      for i = 1, n do shots[#shots + 1] = queue[i] end
    end
    queue, queue_at = list, now
  end

  -- after each of Net's reads: each shot goes to the beacon waiting longest; each beacon still waiting gets the shell
  -- at its place in line (none past the end of the list). With the list unread, they keep what they had
  function Seaf.balls(balls, now)
    fresh(now)
    local waiting = {}
    for _, b in ipairs(balls) do
      if b.landed and not b.gone and not b.seaf_shot and seaf_def(b) then waiting[#waiting + 1] = b end
    end
    table.sort(waiting, function(a, c)
      if a.landed_at ~= c.landed_at then return a.landed_at < c.landed_at end
      return a.id < c.id
    end)
    local k = 0
    for _, id in ipairs(shots) do
      local b = waiting[k + 1]
      if not b then break end
      k = k + 1
      b.seaf_id, b.seaf_shot = id, now
    end
    shots = {}
    if queue then
      for i = k + 1, #waiting do waiting[i].seaf_id = queue[i - k] end
    end
  end

  -- a gun's shell came down at p (Track): the beacon within REACH it was for, nearest first, is down. Its beacon's
  -- record, or nil
  function Seaf.down(p, now, balls)
    local best, bd = nil, REACH
    for _, b in ipairs(balls) do
      if b.landed and b.at and not b.seaf_down and seaf_def(b) then
        local dist = sqrt((b.at[1] - p[1]) ^ 2 + (b.at[2] - p[2]) ^ 2)
        if dist < bd then best, bd = b, dist end
      end
    end
    if not best then return nil end
    best.seaf_down = now
    local d = seaf_def(best)
    local id = best.seaf_id
    local s = id and d.seaf[id]
    U.debug('[%.1f] SEAF shot: %s, a %s m circle%s; its shell landed %.1f s after its beacon (%.1f %.1f %.1f), %.1f m '
      .. 'from it', now - t0, s and fmt('%s (%s)', s.name, U.num(id)) or (id and 'shell ' .. U.num(id) .. ', not known')
      or 'its shell not read', U.num(s and s.r or d.area), (not s or s.smoke) and ', faint' or '',
      now - (best.landed_at or now), best.at[1], best.at[2], best.at[3], bd)
    return best
  end

  -- (each frame, from main.lua: nothing to do between Net's reads)
  function Seaf.step() end

  function Seaf.reset(now) queue, queue_at, shots, t0, rack_id, two = nil, 0, {}, now, nil, false end
  return Seaf
end)()
-- ======== net.lua
-- Net: every player's stratagem balls, Eagles, mortar sentries (where each stands), Helldivers (`avatars`: where each
-- player is) and hellbombs (armed or not, their counts, where they are, whose: HELLBOMB), from the game's network
-- objects. The probes' rules:
-- only fields a type declares (Network.object_info), only on an object checked this frame to exist and be that type,
-- never a write. Lists are rebuilt every read (0.1 s); a ball that went stays 6 s with `gone` set (an Eagle's
-- footprint waits on it).
local Net = (function()
  local Net = { me = nil, balls = {}, eagles = {}, mortars = {}, hellbombs = {}, avatars = {}, unknown = {}, ships = {},
                build_known = true, records = {}, my_health = nil }
  local sqrt, abs = math.sqrt, math.abs
  local SCAN_EVERY, READ_EVERY, GONE_KEEP = 0.40, 0.05, 6
  local LIST_ITEMS_PER_STEP, TYPE_CHECKS_PER_STEP = 2048, 384

  local function norm(id)
    if type(id) == 'number' then id = U.hex32(id) end
    if type(id) ~= 'string' then return nil end
    return (string.gsub(string.lower(id), '^0+', ''))
  end
  local TYPES, BY_NAME, BY_ID, ME_TYPE = {}, {}, {}, nil
  for _, t in ipairs(DATA.types) do
    local e = { id = t.id, name = t.name, group = t.group, label = t.label, by = {}, live = nil }
    for fid, nm, lab, pos in string.gmatch(t.f, '(%x+)=([^:]+):([^:]+):(%d)') do
      e.by[lab] = { id = fid, norm = norm(fid), name = nm ~= '-' and nm or nil, pos = pos == '1' }
    end
    TYPES[#TYPES + 1] = e
    BY_NAME[e.name], BY_ID[norm(e.id)] = e, e
    if t.group == 'me' then ME_TYPE = e end
  end

  local objs, known, queue, early_queue, retry_queue, checked, frame = {}, {}, {}, {}, {}, {}, 0
  local avatar_ids = {}      -- goid -> its object: the Helldivers, whose positions are read every frame
  local gone_balls = {}
  local next_scan, next_read, sweep = 0, 0, nil
  local verified_type_format = {}

  local function direct_type(s, goid)
    local raw = U.call('type', 'GameSession.game_object_type', s, goid)
    local kind = type(raw)
    if kind == 'number' and raw ~= 0 and raw == math.floor(raw) and math.abs(raw) < 4294967296 then
      return BY_ID[norm(raw)], kind
    end
    if kind ~= 'string' and kind ~= 'userdata' then return nil end
    local text = tostring(raw)
    local hash = text:match('^#ID%[(%x+)%]$') or text:match('^(%x%x%x%x%x%x%x%x)$')
    if hash and #hash == 8 and hash ~= '00000000' then
      return BY_ID[norm(hash)], kind .. '_hash'
    end
    if kind == 'string' and text:match('^[%w_%-]+$') then return BY_NAME[text], 'name' end
  end

  local function prepare(t)
    if t.live ~= nil then return t.live end
    local info = U.call('objinfo', 'Network.object_info', t.name)
    if type(info) == 'table' and type(info.fields) == 'table' then
      local set = {}
      for _, f in ipairs(info.fields) do
        local id = type(f) == 'table' and norm(f.id)
        if id then set[id] = true end
      end
      t.live = set
    else
      t.live = Net.build_known and true or false
      U.once('noinfo' .. t.id, 'type %s %s: Network.object_info gave %s', t.id, t.label, type(info))
    end
    return t.live
  end
  local function alive(s, goid, t)
    local c = checked[goid]
    if c and c.frame == frame and c.t == t then return c.ok end
    local ok = U.call('exists', 'GameSession.game_object_exists', s, goid) == true
    if ok and t then ok = U.call(t.id, 'GameSession.game_object_is_type', s, goid, t.name) == true end
    if c then c.frame, c.t, c.ok = frame, t, ok else checked[goid] = { frame = frame, t = t, ok = ok } end
    return ok
  end
  local function field(s, goid, t, label)
    local f = t.by[label]
    if not f or not f.name then return nil end
    local live = t.live
    if live == nil then live = prepare(t) end
    if live == false or (live ~= true and not live[f.norm]) then return nil end
    return U.call(t.id .. '.' .. f.id, 'GameSession.game_object_field', s, goid, f.name)
  end
  local function pos(s, goid, t, label)
    local x, y, z = U.vec(field(s, goid, t, label), true)
    if x then return { x, y, z } end
    return nil
  end

  local function gone(goid, o, now)
    if o.rec and o.t.group == 'ball' then
      o.rec.gone = now
      gone_balls[#gone_balls + 1] = o.rec
    elseif o.rec and o.rec.gone == nil then
      o.rec.gone = now
    end
  end

  local function start_sweep(s, me)
    local owners, seen = {}, {}
    local function add(p) if p ~= nil and not seen[tostring(p)] then seen[tostring(p)] = true owners[#owners + 1] = p end end
    add(me)
    if chef.scope.hosting then
      local others = U.call('others', 'GameSession.other_peers', s)
      if type(others) == 'table' then
        for _, peer in pairs(others) do add(peer) end
      end
    end
    return {owners=owners, index=1, present={}, read_owners={}}
  end

  local function scan(s, me, now)
    if not sweep then
      if now < next_scan then return end
      sweep = start_sweep(s, me)
      next_scan = now + SCAN_EVERY
    end
    local peer = sweep.owners[sweep.index]
    local peer_text = tostring(peer)
    if not sweep.ids then
      local ids = U.call('owned', 'GameSession.objects_owned_by', s, peer)
      sweep.read_owners[peer_text] = type(ids) == 'table'
      sweep.ids = type(ids) == 'table' and ids or {}
      sweep.sampled = 0
    end
    -- At most one owner-list fetch per update. Keep the cursor on the same
    -- Lua snapshot until it has been read, then advance to the next owner.
    for _ = 1, LIST_ITEMS_PER_STEP do
      local key, goid = next(sweep.ids, sweep.key)
      sweep.key = key
      if key == nil then
        sweep.ids = nil
        sweep.index = sweep.index + 1
        break
      end
      if type(goid) == 'number' and not sweep.present[goid] then
        sweep.present[goid] = true
        sweep.sampled = sweep.sampled + 1
        local o = objs[goid]
        if not o or (o.t == false and now >= o.retry_at) then
          -- The earliest objects commonly include the player and avatar. Keep
          -- a few ahead of the large new-object backlog to validate type lookup.
          local pending = o and retry_queue or (sweep.sampled <= 8 and early_queue or queue)
          objs[goid] = {next=1, mine=peer == me, peer=peer_text}
          pending[#pending + 1] = goid
        end
      end
    end
    if sweep.index <= #sweep.owners then return end
    for goid, o in pairs(objs) do
      if not sweep.present[goid] and sweep.read_owners[o.peer] ~= false then
        if o.t then gone(goid, o, now) end
        objs[goid], known[goid], checked[goid], avatar_ids[goid] = nil, nil, nil, nil
      end
    end
    sweep = nil
  end

  local function classify(s, now)
    local budget = TYPE_CHECKS_PER_STEP
    while budget > 0 and (#early_queue > 0 or #queue > 0 or #retry_queue > 0) do
      local pending = #early_queue > 0 and early_queue or (#queue > 0 and queue or retry_queue)
      local goid = pending[#pending]
      local o = objs[goid]
      if o == nil or o.t ~= nil then
        pending[#pending] = nil
      else
        if o.next == 1 then
          if budget < 3 then break end
          budget = budget - 1
          if U.call('exists', 'GameSession.game_object_exists', s, goid) ~= true then o.t = false o.next = #TYPES + 1 end
          if o.t == nil then
            budget = budget - 1
            local direct, format = direct_type(s, goid)
            if direct then
              budget = budget - 1
              if U.call(direct.id, 'GameSession.game_object_is_type', s, goid, direct.name) == true then
                o.t, verified_type_format[format] = direct, true
              else
                verified_type_format[format] = nil
              end
            elseif format and verified_type_format[format] then
              o.t = false
            end
          end
        end
        while o.t == nil and o.next <= #TYPES and budget > 0 do
          local t = TYPES[o.next]
          budget = budget - 1
          if U.call(t.id, 'GameSession.game_object_is_type', s, goid, t.name) == true then
            o.t = t
            break
          end
          o.next = o.next + 1
        end
        if o.t == nil and o.next > #TYPES then o.t = false end
        if o.t ~= nil then
          pending[#pending] = nil
          if o.t then
            o.born = now
            known[goid] = o
            prepare(o.t)
          else
            -- Spread rechecks for recycled IDs and let newly seen objects go first.
            o.retry_at = now + 10 + goid % 97 * 0.037
          end
        end
      end
    end
  end

  -- A player's ship: the six module tiers on their player object, once a mission (they can't change in one), named by
  -- their Helldiver, whose owner they are (who owns a player object isn't known: all the logs are hosted). Only an
  -- object already listed: in someone else's game the host's stay unread.
  local function ship_of(s, goid, t, o)
    local id = field(s, goid, t, '#cf55c86e')
    local po = type(id) == 'number' and objs[id] or nil
    if po and po.t and po.t.group == 'ship' and alive(s, id, po.t) then
      local v = field(s, id, po.t, '#7f863207')
      if type(v) == 'table' and tonumber(v[3]) then
        Net.ships[o.peer] = { tonumber(v[1]), tonumber(v[2]), tonumber(v[3]) }
        U.debug('ship of %s: Orbital Cannons %s, Hangar %s', o.peer, U.num(v[2]), U.num(v[3]))
      end
    end
  end

  -- (1.2.6, Debug log only) a mission object's every declared field as text, for the mission record (Mission): the
  -- probes' types, the hellbombs (a placed one's, to find a damaged one's object) and the drills; every REC_EVERY s.
  -- A position to the metre, so a thing standing still says nothing more; a table (a list, the flags' words) as its
  -- items
  local REC_EVERY = 0.25
  local function text_of(v, is_pos)
    if is_pos then
      local x, y, z = U.vec(v, true)
      return x and string.format('(%.0f %.0f %.0f)', x, y, z) or tostring(v)
    end
    if type(v) == 'number' then return string.format('%.1f', v) end
    if type(v) == 'table' then
      local items = {}
      for i, x in ipairs(v) do items[i] = tostring(x) end
      return '{' .. table.concat(items, ' ') .. '}'
    end
    local x, y, z = U.vec(v)
    if x then return string.format('(%.1f %.1f %.1f)', x, y, z) end
    return tostring(v)
  end
  -- (only hosting, Net.client false: as a non-host these are the host's objects, and every field of them four times a
  -- second is just what another mod's dropped connections were traced to (the review's))
  local function record(s, goid, t, r, o, now)
    if not cfg.debug or Net.client or not (t.group == 'probe' or t.group == 'bomb') then return end
    if not r.vals_at or now - r.vals_at >= REC_EVERY then
      r.vals_at = now
      local vals = {}
      for lab, f in pairs(t.by) do
        if f.name then
          local v = field(s, goid, t, lab)
          if v ~= nil then vals[lab] = text_of(v, f.pos) end
        end
      end
      r.vals, r.label, r.peer = vals, t.label, o.peer
    end
    if r.vals then Net.records[#Net.records + 1] = r end
  end

  -- one object's record, read now
  local function read_one(s, goid, o, now)
    local t = o.t
    local g = t.group
    if g == 'me' then
      -- (a Helldiver: anyone's position, by its player; yours is also Net.me; read every frame too: read_avatars. Your
      -- health for the mission record, Debug log only)
      avatar_ids[goid] = o
      local p = pos(s, goid, t, 'position')
      if p then Net.avatars[o.peer] = p end
      if p and o.mine then Net.me = p end
      if o.mine and cfg.debug then Net.my_health = tonumber(field(s, goid, t, 'health')) end
      if not Net.ships[o.peer] then ship_of(s, goid, t, o) end
      return
    end
    local r = o.rec
    if not r then r = { id = goid } o.rec = r end
    record(s, goid, t, r, o, now)
    if g == 'probe' then return end
    if g == 'ship' then
      return                                                 -- (read from its Helldiver: ship_of)
    elseif g == 'seaf' then
      if t.label == 'seaf_drop_off' and o.mine and not Net.client then
        Seaf.rack(field(s, goid, t, 'projectiles'), now, goid)
      end
      return
    end
    if g == 'ball' then
      local n = tonumber(field(s, goid, t, 'stratagem_type'))
      local p = pos(s, goid, t, 'stratagem_position')
      if U.zero(p) then p = nil end
      r.num, r.life, r.from = n, tonumber(field(s, goid, t, 'life_time')), pos(s, goid, t, 'owner_position')
      r.peer = o.peer                                        -- (whose ship sizes its strike: Zones.ship)
      if n and not STRAT[n] then Net.unknown[n] = true end
      if p and r.p and (abs(p[1] - r.p[1]) + abs(p[2] - r.p[2]) + abs(p[3] - r.p[3])) < 0.08 then
        if not r.landed and now - r.still >= 0.04 then r.landed, r.landed_at = true, now end
      else
        r.p, r.still = p, now
      end
      if p then r.at = p end
      if r.at then Net.balls[#Net.balls + 1] = r end
    elseif g == 'eagle' then
      local p, tp = pos(s, goid, t, 'position'), pos(s, goid, t, 'target_position')
      r.label, r.num, r.born = t.label, tonumber(field(s, goid, t, '#09d8bef4')), r.born or o.born
      if not U.zero(p) and not U.zero(tp) then
        r.start, r.target = p, tp
        if not r.dir then
          local dx, dy = tp[1] - p[1], tp[2] - p[2]
          local l = sqrt(dx * dx + dy * dy)
          if l > 1 then r.dir = { dx / l, dy / l } end
        end
      end
      if r.dir then Net.eagles[#Net.eagles + 1] = r end
    elseif g == 'mortar' then
      -- only where it stands (which mortar a round came from, and the ground its rounds land on): its target_position
      -- isn't where it fires (55-175 m from where its rounds fell in play), so its rounds' own arcs say where they land
      r.label = t.label
      local mp = pos(s, goid, t, '#9a9b14c4')                -- (the mortar's own position: unnamed, a Vector3)
      if not U.zero(mp) then r.pos = mp end
      if r.pos then Net.mortars[#Net.mortars + 1] = r end
    elseif g == 'bomb' then
      -- a hellbomb (HELLBOMB): armed or not, its counts, where it is (and when that last changed), whose it is
      local hb = HELLBOMB[t.label]
      if hb then
        local p = pos(s, goid, t, hb.at)
        if U.zero(p) then p = nil end
        if p and r.at and abs(p[1] - r.at[1]) + abs(p[2] - r.at[2]) + abs(p[3] - r.at[3]) > 0.05 then r.moved_at = now end
        if p then r.at = p end
        local state = tonumber(field(s, goid, t, HB_FIELD.state))
        if state == 1 and r.state ~= 1 then r.armed_at = now end
        if state == 2 and r.state ~= 2 then r.went = now end
        local peer = field(s, goid, t, HB_FIELD.peer)
        r.label, r.hb, r.state = t.label, hb, state
        r.arm, r.fuse = tonumber(field(s, goid, t, HB_FIELD.arm)), tonumber(field(s, goid, t, HB_FIELD.fuse))
        if hb.counted then
          -- (a drill, 1.2.6: its counts as one, a hellbomb's way: while it arms, the arming's count and the fuse's
          -- HB_FUSE s to follow (the game reads the fuse 0 then: portable 1166's log, arm 1.92 0.98 then fuse 9.93), so
          -- the arming's end isn't a blast's (the review's: it flashed red 10 s early). When it last fell, with
          -- HB_COUNT.most s or less to go, and what it fell from; a count that jumps up is a new one; a read of
          -- neither, the hand-over from arm to fuse, keeps the last while it's fresh)
          local c = (r.fuse and r.fuse > 0 and r.fuse) or (r.arm and r.arm > 0 and r.arm + HB_FUSE) or nil
          local was = r.last_count
          if c and was and c < was and c <= HB_COUNT.most then
            if not r.count_from or not r.count_at or now - r.count_at > 2 then r.count_from, r.ends = was, nil end
            r.count_at = now
          elseif c and was and c > was + 0.5 then
            r.count_from, r.ends = nil, nil
          end
          -- (count_read_at: when last_count was read, as a held one ages: read_at moves on every read)
          if c or not (r.count_at and now - r.count_at <= HB_COUNT.fresh) then
            r.last_count, r.count_read_at = c, now
          end
        end
        -- (read 10 times a second: Zones runs the time left down between reads, or the filling circle moves in steps)
        r.read_at = now
        r.peer = peer ~= nil and tostring(peer) or nil
        Net.hellbombs[#Net.hellbombs + 1] = r
      end
    end
  end

  -- the Helldivers' positions, between reads (a worn hellbomb's circle rides on its wearer: 10 reads a second trailed
  -- the user by up to a metre at a run)
  local function read_avatars(s)
    for goid, o in pairs(avatar_ids) do
      if objs[goid] == o and alive(s, goid, o.t) then
        local p = pos(s, goid, o.t, 'position')
        if p then
          Net.avatars[o.peer] = p
          if o.mine then Net.me = p end
        end
      end
    end
  end

  local function read_all(s, now)
    Net.balls, Net.eagles, Net.mortars, Net.hellbombs, Net.avatars, Net.records = {}, {}, {}, {}, {}, {}
    avatar_ids = {}
    for goid, o in pairs(known) do
      local t = o.t
      -- (a probe type, there only for the Debug log's record (hosting): not even looked at otherwise)
      if t and t.live ~= false and not (t.group == 'probe' and (Net.client or not cfg.debug)) then
        if not alive(s, goid, t) then
          gone(goid, o, now)
          objs[goid], known[goid], checked[goid] = nil, nil, nil
        else
          read_one(s, goid, o, now)
        end
      end
    end
    for i = #gone_balls, 1, -1 do
      if now - gone_balls[i].gone > GONE_KEEP then table.remove(gone_balls, i) end
    end
    for _, r in ipairs(gone_balls) do Net.balls[#Net.balls + 1] = r end
    Seaf.balls(Net.balls, now)                               -- (each SEAF beacon's shell, from the rack just read)
  end

  function Net.reset()
    objs, known, queue, early_queue, retry_queue, checked, gone_balls, avatar_ids = {}, {}, {}, {}, {}, {}, {}, {}
    Net.me, Net.balls, Net.eagles, Net.mortars, Net.hellbombs, Net.avatars, Net.unknown = nil, {}, {}, {}, {}, {}, {}
    Net.ships, Net.records, Net.my_health = {}, {}, nil
    next_scan, next_read, sweep = 0, 0, nil
    verified_type_format = {}
  end

  local last_revision
  function Net.step(now, s, me)
    if last_revision ~= chef.scope.revision then
      -- Discard previous owners before classifying or reading cached network objects.
      Net.reset()
      last_revision = chef.scope.revision
    end
    frame = frame + 1
    Net.me_peer = me
    Net.client = not chef.scope.hosting
    scan(s, me, now)
    classify(s, now)
    if now >= next_read then next_read = now + READ_EVERY read_all(s, now) else read_avatars(s) end
  end

  return Net
end)()
-- ======== track.lua
-- Track: the falling things, found each frame by their unit kind (World.units_by_resource), followed until they go.
-- A thing's ring is placed once and never moves (rings that slide read as "flying in"); only its time left runs down.
--   * orbital shells fly a straight line, falling faster as they go (SHELL_G): their landing is where that path meets
--     the ground, taken as the height of the strike they belong to (no raycast for mods): first the strike ball nearest
--     the shell, then the strike its landing belongs to (owner_of: shells drift 70-100 m sideways on the way down).
--     Shown from 4 s before the landing. A shell the SEAF gun fired (`gun`) has none: its beacon's circle is the one;
--   * a mortar round flies an arc under the game's pull (MORTAR_G): fitted to its points with that pull, it lands where
--     the arc comes down to its ground: where its mortar's last round landed, if it lands near there (mortars fire in
--     bursts), else its mortar's height (rounds come in steeply: 10 m of height is 2-3 m on the ground). Shown once
--     two fits 0.1 s apart agree within 1.5 m, about 0.35 s after the shot. A mortar's target_position isn't used:
--     in play it was 55-175 m from where its rounds fell. Only a round first seen at a Mortar Sentry gets a ring:
--     weapons fire the same round (the user, 2026-10-29: the grenade pistol, both grenade launchers, the Evictor and the
--     De-Escalator; 1.0.0 drew a circle 6-30 m short of their high, long shots);
--   * Eagle bombs are only counted (to end an Eagle's footprint when its bombs are down): a bomb is falling while it
--     dives (down faster than 20 m/s, under 250 m above its Eagle's target); once it has, where it goes counts as a
--     landing (`landed`). Bombs still on the plane only dip by the target and climb away, so they never stay falling.
-- A thing that is gone stays 0.6 s with `done` set (the landing's flash), then is dropped.
local Track = (function()
  local Track = { items = {}, landed = {} }   -- landed: the fallen bombs of the last 30 s, { t, x, y, z }
  local sqrt, abs, max, min = math.sqrt, math.abs, math.max, math.min
  local SHOW_ETA, FLASH, FIND, SINGLE_REACH, SINGLE_ON = 6, 0.6, 400, 10, 3
  local CLOCK_FROM = 0.2     -- s of flight before a shell's own clock is trusted over its first fit
  local ROUND_FIRST, ROUND_SETTLE, ROUND_AGREE, BURST = 0.25, 0.1, 1.5, 20   -- s, s, m, m
  local ROUND_FROM = 10      -- m: a Mortar Sentry's round is first seen at its barrel (probe 0.3, which looked less
                             -- often: 1-10 m off its beacon, already 10-55 m up)
  local GUN_ABOVE = 150      -- m: SEAF gun shells spawn on the rack & climb; never drop orbital shells at 150-500m
  local serial = 0           -- each item's own number (`id`): a unit's name says only its kind, never which one

  local function nearest(list, key, x, y, limit, ok)
    local best, bd = nil, limit
    for _, o in ipairs(list) do
      local p = o[key]
      if p and (not ok or ok(o)) then
        local d = sqrt((p[1] - x) ^ 2 + (p[2] - y) ^ 2)
        if d < bd then best, bd = o, d end
      end
    end
    return best
  end
  -- a ball whose height can stand for the ground a shell lands on: any orbital strike's
  local function strike(b)
    local d = STRAT[b.num]
    if not d then return false end
    if b.gone and d.kind ~= 'walking' then return false end
    return d.kind == 'barrage' or d.kind == 'walking' or d.kind == 'single' or d.kind == 'area'
  end
  -- whether a barrage's area (a walking barrage's whole path; `claim`, where it has one, for a strike that draws no
  -- area but owns the shells round it: the Orbital Confetti's) holds x, y
  local function holds(b, d, x, y)
    local dx, dy = x - b.at[1], y - b.at[2]
    if d.kind == 'walking' then
      local reach = (d.length or 100) + (d.area or 30) + 45
      return dx * dx + dy * dy <= reach * reach
    end
    local r = d.claim or d.area
    return dx * dx + dy * dy <= r * r
  end
  -- the strike a shell landing at x, y belongs to (its circle's radius, whether it gets one, its ground). In order:
  -- 1 a barrage drawing shell circles whose area holds it (the nearest); 2 a one-shell strike whose beacon it lands
  -- within SINGLE_REACH of (its own shell); 3 a barrage drawing one circle (shells = false) whose area holds it; 4 the
  -- nearest barrage drawing shell circles, within FIND. So where strikes overlap a shell keeps its circle: only 2 and 3
  -- hide it, and an 'area' strike (the Gatling: its rounds aren't these shells) never claims one.
  local function owner_of(Net, x, y)
    local best, rank, bd = nil, 5, math.huge
    for _, b in ipairs(Net.balls) do
      local d = b.at and STRAT[b.num]
      if d and (not b.gone or d.kind == 'walking') then
        local dist, k = sqrt((b.at[1] - x) ^ 2 + (b.at[2] - y) ^ 2), nil
        if d.kind == 'barrage' or d.kind == 'walking' then
          if d.shells ~= false then
            k = holds(b, d, x, y) and 1 or (dist <= FIND and 4 or nil)
          elseif holds(b, d, x, y) then
            k = 3
          end
        elseif d.kind == 'single' and dist <= SINGLE_REACH then
          -- (right on its own beacon it's that strike's, whatever barrage's circle it's inside: the circles reach
          -- further now)
          k = dist <= SINGLE_ON and 0 or 2
        end
        if k and (k < rank or (k == rank and dist < bd)) then best, rank, bd = b, k, dist end
      end
    end
    return best
  end

  -- a shell's line through the last two points at least 0.05 s apart, falling faster under SHELL_G, down to the height
  -- gz: { x, y, z, eta }
  local function line_hit(pts, gz)
    local n = #pts
    if n < 2 or not gz then return nil end
    local b, k = pts[n], n - 1
    while k > 1 and b[1] - pts[k][1] < 0.05 do k = k - 1 end
    local a = pts[k]
    local dt = b[1] - a[1]
    if dt <= 0 then return nil end
    local vx, vy = (b[2] - a[2]) / dt, (b[3] - a[3]) / dt
    local vz = (b[4] - a[4]) / dt + SHELL_G * dt / 2         -- (the two points' speed is their midpoint's)
    if vz > -0.5 then return nil end
    -- b.z + vz t + SHELL_G t^2 / 2 = gz, the later root
    local c = SHELL_G / 2
    local disc = vz * vz - 4 * c * (b[4] - gz)
    if disc < 0 then return nil end
    local r = sqrt(disc)
    local t = max((-vz + r) / (2 * c), (-vz - r) / (2 * c))
    if t < 0 or t > 15 then return nil end
    return { b[2] + vx * t, b[3] + vy * t, gz, t }
  end

  -- a mortar round's arc, least squares over every point: x and y straight in time, z under the pull (z - g t^2 / 2
  -- straight); where it comes down to the height gz after its last point: { x, y, z, eta }
  local function arc_hit(pts, gz)
    local n = #pts
    if n < 3 or not gz then return nil end
    local t0, c = pts[1][1], MORTAR_G / 2
    local s0, s1, s2, sx, sy, sz, sxt, syt, szt = 0, 0, 0, 0, 0, 0, 0, 0, 0
    for i = 1, n do
      local p = pts[i]
      local t = p[1] - t0
      local zt = p[4] - c * t * t
      s0, s1, s2 = s0 + 1, s1 + t, s2 + t * t
      sx, sy, sz, sxt, syt, szt = sx + p[2], sy + p[3], sz + zt, sxt + p[2] * t, syt + p[3] * t, szt + zt * t
    end
    local d = s0 * s2 - s1 * s1
    if abs(d) < 1e-12 then return nil end
    local function fit(a, at)
      local b = (s0 * at - s1 * a) / d
      return (a - b * s1) / s0, b
    end
    local ax, bx = fit(sx, sxt)
    local ay, by = fit(sy, syt)
    local az, bz = fit(sz, szt)
    -- c t^2 + bz t + (az - gz) = 0, the later root (c < 0: up, then down)
    local disc = bz * bz - 4 * c * (az - gz)
    if disc < 0 then return nil end
    local r = sqrt(disc)
    local t = max((-bz + r) / (2 * c), (-bz - r) / (2 * c))
    local now = pts[n][1] - t0
    if t < now or t - now > 15 then return nil end
    return { ax + bx * t, ay + by * t, gz, t - now }
  end

  local function new_item(kind, u, x, y, z, now, Net)
    serial = serial + 1
    local it = { id = serial, kind = kind, t0 = now, z0 = z, pts = { { now, x, y, z } }, last = { x, y, z } }
    if kind == 'mortar' then
      -- the Mortar Sentry it came from (its radius, its last round, its height for the ground): the one it was first
      -- seen at. A round first seen anywhere else isn't a sentry's (grenade launchers fire the same round): no ring
      local m = nearest(Net.mortars, 'pos', x, y, ROUND_FROM)
      it.mortar, it.gz = m, m and m.pos[3]
    end
    return it
  end

  -- a mortar round's landing, and whether its ground is known: on its mortar's last landing's ground if it comes down
  -- near there, else (only guessed) on its mortar's height
  local function round_hit(it)
    local fit = arc_hit(it.pts, it.gz)
    local l = it.mortar and it.mortar.landed
    if fit and l and sqrt((fit[1] - l[1]) ^ 2 + (fit[2] - l[2]) ^ 2) <= BURST then
      local on = arc_hit(it.pts, l[3])
      if on then return on, true end
    end
    return fit, false
  end

  local function show(it, hit, now) it.hit, it.shown, it.eta0 = hit, now, hit[4] end

  -- A shell's time left, read anew each frame from where it is now and its speed over all its flight so far. eta0, one
  -- fit of its first two frames, was never corrected, and the falling cap ran on it: shells beat their caps. Under
  -- CLOCK_FROM s of flight, as that fit said. 0 once it's down to the height its ring is on.
  local function clock(it, now)
    local pts, gz = it.pts, it.hit[3]
    local a, b = pts[1], pts[#pts]
    local dt = b[1] - a[1]
    if dt < CLOCK_FROM then return max(0, it.eta0 - (now - it.shown)) end
    if b[4] <= gz then return 0 end
    local vz = (b[4] - a[4]) / dt + SHELL_G * dt / 2
    local c = SHELL_G / 2
    local disc = vz * vz - 4 * c * (b[4] - gz)
    if disc < 0 then return 0 end
    local r = sqrt(disc)
    return max(0, (-vz + r) / (2 * c), (-vz - r) / (2 * c))
  end

  local function follow(it, x, y, z, now, Net)
    local pts = it.pts
    if now > pts[#pts][1] then pts[#pts + 1] = { now, x, y, z } end
    if #pts > 240 then table.remove(pts, 1) end
    it.last = { x, y, z }
    if it.hit then
      -- (placed once: only its time left runs down)
      it.hit[4] = it.kind == 'orbital' and clock(it, now) or max(0, it.eta0 - (now - it.shown))
      return
    end
    if it.kind == 'orbital' then
      -- (`gun`: a shell that left a gun, the SEAF artillery's, the same unit. It's first seen on the gun's rack, on the
      -- ground, and climbs to 340-440 m before it falls under about 96 m/s^2: this line's maths put its circle 84-134 m
      -- past the beacon (4 shots) or on the rack, as it sat there a moment falling slowly (2 of 5 shots, 2026-11-02).
      -- A strike's shells are first seen 897 m or more over their ground and only fall (1249 logged, of every kind
      -- but the EMS Strike's; logged grounds -4 to 67 m). So a shell first seen under GUN_ABOVE over its ground, or
      -- that climbs, gets no ring: its beacon's circle is the one that's right, and the shell's landing ends it)
      local n = #pts
      if n >= 2 and pts[n][4] > pts[n - 1][4] then it.gun = true end
      -- its strike (owner_of), kept once its ring is shown, even when the ball goes first
      local g = nearest(Net.balls, 'at', x, y, FIND, strike)
      local gz = (g and g.at[3]) or (Net.me and Net.me[3])
      if gz and it.z0 - gz < GUN_ABOVE then it.gun = true end
      if it.gun then return end
      local hit = line_hit(pts, gz)
      local o = hit and owner_of(Net, hit[1], hit[2]) or nil
      if o and o ~= g then hit = line_hit(pts, o.at[3]) end
      it.ball = o
      if hit and hit[4] <= SHOW_ETA then show(it, hit, now) end
    elseif it.kind == 'mortar' then
      local fit, known = nil, false
      if it.mortar and now - it.t0 >= ROUND_FIRST then fit, known = round_hit(it) end
      if fit then
        local p = it.fit
        if not p then
          it.fit, it.fit_t = fit, now
        elseif now - it.fit_t >= ROUND_SETTLE then
          if sqrt((fit[1] - p[1]) ^ 2 + (fit[2] - p[2]) ^ 2) <= ROUND_AGREE then
            show(it, fit, now)
            it.ground_known = known
          else
            it.fit, it.fit_t = fit, now
          end
        end
      end
    else
      -- a bomb: has it fallen? (down faster than 20 m/s, under 250 m above its Eagle's target)
      -- (`falling` is this frame's dive only: bombs the Eagle carries off dip by the target, then climb away)
      local e = nearest(Net.eagles, 'target', x, y, 300)
      local n = #pts
      it.falling = false
      if n >= 2 then
        local dt = pts[n][1] - pts[n - 1][1]
        local vz = dt > 0 and (pts[n][4] - pts[n - 1][4]) / dt or 0
        if e then
          it.falling = vz < -20 and z - e.target[3] < 250
          if it.falling then it.fell, it.gz = true, e.target[3] end
        end
        if it.fell and not it.falling and dt > 0 then
          local vx = (pts[n][2] - pts[n - 1][2]) / dt
          local vy = (pts[n][3] - pts[n - 1][3]) / dt
          if vx * vx + vy * vy + vz * vz < 4.0 then
            it.stuck_at = it.stuck_at or now
            it.stuck_pos = { x, y, z }
          end
        end
      end
    end
  end

  -- where a thing that went hit (x, y, z): its last line (bombs and shells move 4-8 m a frame) carried down to the
  -- height gz when that's about a frame away (it fell onto ground that high); when it's farther, something stopped it
  -- during the next frame (a rise, a tree, a cliff): half a frame on. Else its last point
  function Track.landing(it, gz)
    local pts = it.pts
    local n = #pts
    local b = pts[n]
    if n >= 2 and gz then
      local a = pts[n - 1]
      local dt = b[1] - a[1]
      local vz = dt > 0 and (b[4] - a[4]) / dt or 0
      if vz < -1 then
        local s = (b[4] - gz) / -vz
        if s > 1.5 * dt then s = dt / 2 end
        s = max(0, s)
        return b[2] + (b[2] - a[2]) / dt * s, b[3] + (b[3] - a[3]) / dt * s, b[4] + vz * s
      end
    end
    return b[2], b[3], b[4]
  end

  function Track.bombs_falling_near(x, y, r)
    local n = 0
    for _, it in pairs(Track.items) do
      if it.kind == 'bomb' and it.falling and not it.done and sqrt((it.last[1] - x) ^ 2 + (it.last[2] - y) ^ 2) <= r then
        n = n + 1
      end
    end
    return n
  end

  function Track.reset()
    Track.items, Track.landed = {}, {}
  end

  local KIND_OF = { orbital = 'orbital', mortar = 'mortar', bomb = 'bomb' }
  function Track.step(now, Net)
    local w = chef.world()
    if not w then return end
    local seen = {}
    for name, kind in pairs(KINDS) do
      local id = chef.call('IdString64.from_hex', kind)       -- (made every frame: engine values are temporaries)
      local list = id ~= nil and chef.call('World.units_by_resource', w, id) or nil
      if type(list) == 'table' then
        for i = 1, #list do
          local u = list[i]
          local it = Track.items[u]
          if it and it.done then it = nil end                -- (a handle listed again after it went: a new one)
          local x, y, z = chef.unit_position(u)
          if x then
            if not it then it = new_item(KIND_OF[name], u, x, y, z, now, Net) Track.items[u] = it end
            follow(it, x, y, z, now, Net)
            seen[u] = true
          end
        end
      else
        U.once('ubr' .. kind, 'track: World.units_by_resource for %s gave %s', kind, type(list))
      end
    end
    for u, it in pairs(Track.items) do
      if not it.done and not seen[u] then
        it.done = now
        if it.kind == 'bomb' and it.fell then
          local bx, by, bz = Track.landing(it, it.gz)
          Track.landed[#Track.landed + 1] = { t = now, x = bx, y = by, z = bz, was_stuck = it.stuck_at ~= nil }
        elseif it.kind == 'mortar' and it.mortar then
          it.mortar.landed = { it.last[1], it.last[2], it.last[3] }     -- (the ground its next rounds may land on)
        elseif it.gun then
          it.ball = Seaf.down(it.last, now, Net.balls)                   -- (its SEAF beacon's circle is down)
        end
      elseif it.done and now - it.done > FLASH then
        Track.items[u] = nil
      end
    end
    local landed = Track.landed
    while landed[1] and now - landed[1].t > 30 do table.remove(landed, 1) end
  end

  return Track
end)()
-- ======== mission.lua
-- Mission (1.2.6): the GATER oil rig's blast and, with F9's Debug log on, the mission record.
--   * (Build 1 drew a faint 25 m circle round each damaged hellbomb (hellbomb_defunct, 861e970f512b7bed) near you,
--     for a red one to come when one was shot. Build 2 drops it: nothing on one changes when it's shot or spent. The
--     user's two clips (2026-11-04): one rifle round, the blast ~3 s on, its unit still there after, the circle on the
--     crater; the research of its files: no light, no flow, no animation, no parts that break off, no entity, its
--     "destroyed" group empty. The user: "if not i dont mind scrapping this overall". The record still notes it)
--   * The mission record (Debug log only, hosting for its objects, to blast_radius_flights.log, never a write, no
--     engine call on anything but these units' kinds and positions): `mission unit` rows, each unit of a WATCH kind
--     first seen, moved over MOVED m and gone, with where you were; `mission object` rows, each mission object's every
--     declared field when first read and each change after, at most once a second an object (Net reads them:
--     Net.records); `mission you` rows, your health and position while one of them is within LOG_NEAR m, when your
--     health changes or every YOU_EVERY s. Each kind its own most a mission (CAP: the review's, "you" rows ate the
--     whole budget 7 minutes into standing by a damaged hellbomb, before the countdown it's for).
--     For the circles a later build may draw: the Hive Breaker Drill's nuke (Nuke Nursery), the GATER rig's
--     self-destruct (Conduct Mobile E-711 Extraction), a damaged hellbomb shot (what changes, and on what).
--     Build 2: a driven rig ate the caps by [348]-[719] (its every-second fields, its unit's moves): QUIET fields
--     make no row, a unit's moves one at most every MOVED_EVERY s (unless it rose or fell MOVED m: a lift, a drop); a
--     unit just gone counts as near for GONE_NEAR s more (the rig's blast killed the user at 25 m and no "you" row
--     came: its unit, the only one near, went with it); "you" rows every YOU_EVERY s, not 5 (a driven rig is near you
--     all mission: 150 rows ran out at [719] of world 4, its blast at [1063.7]: the review's), health changes at once.
--   * (1.2.6 build 2) The GATER oil rig's self-destruct (Conduct Mobile E-711 Extraction, F9's Mission blasts row):
--     its tank rides 7.45-7.5 m from the rig's root all mission, driving or not; the shuttle lifts it at about 9 m/s,
--     and the rig blew 10.1 s (world 4: its unit gone that tick) and 10.6 s (world 7, from MISSION COMPLETED) later,
--     killing the user at 22 m and 25 m (the user's runs, 2026-11-04). So: a tank RIG.off m or more from the rig it sat
--     on (within RIG.on m) is lifted, and the rig's blast is due RIG.after s on (seen 0.6-1.1 s into the lift: the
--     review's replay of world 4 had it seen [1054.5]-[1055.0] and the blast [1063.2]-[1063.7], so 8.5, its fill full
--     by the blast; a later one still drawn RIG.linger s more);
--     Mission.rigs: { x, y, z, id, ends, total, r }, while the rig's unit is there, RIG.linger s past due at most.
--     Units only, so as a non-host too. RIG.r: 30 m, as 25 m killed (the wiki: "akin to a Hellbomb", 25 m).
local Mission = (function()
  local Mission = { rigs = {} }
  local sqrt = math.sqrt
  local fmt = string.format
  local EVERY, LOG_NEAR, MOVED, OBJ_EVERY, YOU_EVERY = 0.5, 150, 2, 1, 15
  local CAP = { unit = 200, object = 450, you = 300 }
  local MOVED_EVERY, GONE_NEAR = 5, 3
  local QUIET = { timestamp = true, rpm = true, ['#7615f45d'] = true, ['#cca43d10'] = true, ['#eeb1225e'] = true,
                  ['#5a8871e3'] = true, ['#e00857ad'] = true, ['#8db8f9a4'] = true, ['#d648e3a3'] = true }
  local DUD = '861e970f512b7bed'
  local RIG = { unit = '423ff97d57ab04f5', tank = '130574e0fffe0058', on = 9, off = 10.5, after = 8.5, linger = 2.5,
                r = 30 }
  -- (pathmap.json's names: the drill's five models and the roof that falls in after its nuke, the GATER rig, its tank
  -- and the tanker that takes the tanks away, the hellbomb's own unit and its prop, the damaged one)
  local WATCH = {
    { DUD, 'damaged hellbomb' },
    { 'abeb1030cf083a33', 'central_core_drill_00' }, { 'df3c4f91e298bfa4', 'central_core_drill_01' },
    { '8a65c43a13fa871c', 'central_core_drill_02' }, { '6b6339ed3e968b88', 'central_core_drill_03' },
    { 'c3361b7139e5f850', 'central_core_drill_04' }, { '4304ec9e57151fd3', 'central_core_drill_roof' },
    { '423ff97d57ab04f5', 'oil_rig' }, { '130574e0fffe0058', 'oilrig_tank' }, { '3f70e3503a3293f9', 'tanker shuttle' },
    { 'c6a87c428fd3c7a3', 'hellbomb' }, { 'f195ffb780ee43b7', 'hellbomb_prop' },
  }
  local next_at, serial, t0, you_at, you_hp = 0, 0, 0, -1e9, nil
  local rows = { unit = 0, object = 0, you = 0 }
  local known = {}            -- unit -> { id, name, x, y, z (its last row's), at (that row's time), p (now) }
  local recent = {}           -- units just gone: { e, at }, for the "you" rows
  local lifts = {}            -- a tank unit -> { rig = the rig unit it sat on, at = when it was seen lifted }
  local said = {}             -- object id -> { [label] = text } (what the last row said), at (when)

  local function T(now) return now - t0 end
  local function row(kind, f, ...)
    local n = rows[kind]
    if n >= CAP[kind] then return end
    rows[kind] = n + 1
    if n + 1 == CAP[kind] then
      U.flight('mission: %d %s rows, the most a mission: no more of them this mission', CAP[kind], kind)
      return
    end
    U.flight(f, ...)
  end
  local function dist(a, x, y, z)
    if not a then return nil end
    return sqrt((a[1] - x) ^ 2 + (a[2] - y) ^ 2 + (a[3] - z) ^ 2)
  end
  local function d_text(d) return d and fmt('%.0f m from you', d) or 'you not known' end

  function Mission.reset(now)
    Mission.rigs, known, said, next_at, t0, you_at, you_hp = {}, {}, {}, 0, now or 0, -1e9, nil
    recent, lifts = {}, {}
    rows = { unit = 0, object = 0, you = 0 }
  end

  -- (1.2.6 build 2) the oil rigs whose tank the shuttle has lifted, from this pass's rigs and tanks ({ x, y, z, u,
  -- e }): a tank within RIG.on m of a rig sits on it; one RIG.off m or more from the rig it sat on is lifted
  local function rigs_due(now, rigs, tanks, log, me)
    local by = {}
    for _, r in ipairs(rigs) do by[r.u] = r end
    for _, t in ipairs(tanks) do
      local s = lifts[t.u]
      local r = s and not s.at and by[s.rig]
      if r and dist(r, t[1], t[2], t[3]) >= RIG.off then
        s.at = now
        if log then
          row('unit', 'mission unit [%.1f] %s %d lifted off %s %d: %.1f m from it, %s', T(now), t.e.name, t.e.id,
            r.e.name, r.e.id, dist(r, t[1], t[2], t[3]), d_text(dist(me, r[1], r[2], r[3])))
        end
      elseif not (s and s.at) then
        local best, bd = nil, RIG.on
        for _, q in ipairs(rigs) do
          local d = dist(q, t[1], t[2], t[3])
          if d <= bd then best, bd = q, d end
        end
        if best then lifts[t.u] = { rig = best.u } end
      end
    end
    local out, drawn = {}, {}
    for _, s in pairs(lifts) do
      local r = s.at and by[s.rig]
      if r and not drawn[s.rig] and now <= s.at + RIG.after + RIG.linger then
        drawn[s.rig] = true
        out[#out + 1] = { r[1], r[2], r[3], id = r.e.id, ends = s.at + RIG.after, total = RIG.after, r = RIG.r }
      end
    end
    Mission.rigs = out
  end

  -- each kind's units now: the rigs due to blow into Mission.rigs (F9's Mission blasts); with Debug log on, the unit
  -- rows
  local function units(now, Net)
    local w = chef.world()
    if not w then return end
    local seen, rigs, tanks = {}, {}, {}
    local log = cfg.debug
    for _, k in ipairs(WATCH) do
      local rig = (k[1] == RIG.unit or k[1] == RIG.tank) and cfg.drills
      if rig or log then
        local id = chef.call('IdString64.from_hex', k[1])           -- (made each time: engine values are temporaries)
        local list = id ~= nil and chef.call('World.units_by_resource', w, id) or nil
        if type(list) == 'table' then
          for i = 1, #list do
            local u = list[i]
            local x, y, z = chef.unit_position(u)
            if x then
              seen[u] = true
              local e = known[u]
              if not e then
                serial = serial + 1
                e = { id = serial, name = k[2], x = x, y = y, z = z, at = now }
                known[u] = e
                if log then
                  row('unit', 'mission unit [%.1f] %s %d first seen at (%.1f %.1f %.1f), %s', T(now), k[2], e.id,
                    x, y, z, d_text(dist(Net.me, x, y, z)))
                end
              elseif log and dist({ e.x, e.y, e.z }, x, y, z) > MOVED
                and (now - e.at >= MOVED_EVERY or math.abs(z - e.z) > MOVED) then
                row('unit', 'mission unit [%.1f] %s %d moved to (%.1f %.1f %.1f), %s', T(now), k[2], e.id, x, y, z,
                  d_text(dist(Net.me, x, y, z)))
                e.x, e.y, e.z, e.at = x, y, z, now
              end
              e.p = { x, y, z }
              if rig and k[1] == RIG.unit then rigs[#rigs + 1] = { x, y, z, u = u, e = e } end
              if rig and k[1] == RIG.tank then tanks[#tanks + 1] = { x, y, z, u = u, e = e } end
            end
          end
        end
      end
    end
    for u, e in pairs(known) do
      if not seen[u] then
        local p = e.p or { e.x, e.y, e.z }
        if log then
          row('unit', 'mission unit [%.1f] %s %d gone from (%.1f %.1f %.1f), %s', T(now), e.name, e.id, p[1], p[2],
            p[3], d_text(dist(Net.me, p[1], p[2], p[3])))
        end
        known[u] = nil
        if log then recent[#recent + 1] = { e = e, at = now } end
      end
    end
    rigs_due(now, rigs, tanks, log, Net.me)
  end

  -- an object's fields as Net read them (Net.records: { id, label, peer, vals = { [label] = text } }): every one the
  -- first time, then what changed, at most once every OBJ_EVERY s an object; a QUIET field's change is never written
  local function objects(now, Net)
    for _, r in ipairs(Net.records or {}) do
      local was = said[r.id]
      if not was then
        local parts = {}
        for lab, v in pairs(r.vals) do parts[#parts + 1] = lab .. ' ' .. v end
        table.sort(parts)
        row('object', 'mission object [%.1f] %s %s (owner %s): %s', T(now), r.label, tostring(r.id),
          tostring(r.peer), table.concat(parts, '; '))
        said[r.id] = { vals = r.vals, at = now }
      elseif now - was.at >= OBJ_EVERY then
        local parts = {}
        for lab, v in pairs(r.vals) do
          if was.vals[lab] ~= v and not QUIET[lab] then
            parts[#parts + 1] = lab .. ' ' .. tostring(was.vals[lab]) .. ' -> ' .. v
          end
        end
        for lab, v in pairs(was.vals) do
          if r.vals[lab] == nil and not QUIET[lab] then parts[#parts + 1] = lab .. ' ' .. v .. ' -> none' end
        end
        if #parts > 0 then
          table.sort(parts)
          row('object', 'mission object [%.1f] %s %s: %s', T(now), r.label, tostring(r.id),
            table.concat(parts, '; '))
          said[r.id] = { vals = r.vals, at = now }
        end
      end
    end
  end

  -- your health and where you are, while one of the watched units is within LOG_NEAR m of you (or was, gone up to
  -- GONE_NEAR s ago: a blast takes its unit with it): when your health changes, else every YOU_EVERY s
  local function near_you(me)
    for _, e in pairs(known) do
      local p = e.p or { e.x, e.y, e.z }
      local d = dist(me, p[1], p[2], p[3])
      if d and d <= LOG_NEAR then return e, d end
    end
    for _, g in ipairs(recent) do
      local p = g.e.p or { g.e.x, g.e.y, g.e.z }
      local d = dist(me, p[1], p[2], p[3])
      if d and d <= LOG_NEAR then return g.e, d end
    end
  end
  local function you(now, Net)
    local keep = {}
    for _, g in ipairs(recent) do
      if now - g.at <= GONE_NEAR then keep[#keep + 1] = g end
    end
    recent = keep
    local me = Net.me
    if not me or (Net.my_health == you_hp and now - you_at < YOU_EVERY) then return end
    local e, d = near_you(me)
    if e then
      you_at, you_hp = now, Net.my_health
      row('you', 'mission you [%.1f] health %s at (%.1f %.1f %.1f), %s %d %.0f m away', T(now),
        U.num(Net.my_health), me[1], me[2], me[3], e.name, e.id, d)
    end
  end

  function Mission.step(now, Net)
    if now < next_at then
      if cfg.debug then objects(now, Net) end
      return
    end
    next_at = now + EVERY
    units(now, Net)
    if cfg.debug then
      objects(now, Net)
      you(now, Net)
    end
  end

  return Mission
end)()
-- ======== enemy.lua
-- Enemy: where enemy artillery lands. Enemy mortar rounds and the Barrager's high-angle rockets (its direct fire isn't
-- marked) are found each frame by their unit kind, tied to the barrel they left, followed until they go, and given a
-- circle with its filling circle (Enemy.append, which Zones calls first). Units: metres, seconds, m/s, m/s^2; z is up.
-- Verified unit resources only: no guessed network fields, no world census.
--   * Which rounds: first seen near a barrel of their kind and leaving it (`follow`). The Barrager's rocket is the
--     Eagle rockets' too, so a matching enemy barrel and outgoing motion are required, and a launch of 60 degrees or
--     steeper.
--   * The physics is known, from whole-flight fits of 152 logged rounds (analysis/catchup-2026-10-31/
--     enemy-artillery-audit.md): mortar, 88 flights: g -9.8208, drag k 0.000302 (the datamine's 0.0003016; quadratic,
--     -k |v| v, as HD2Runtime's research documents); Barrager, 64 flights: g -19.641, twice the mortar's, drag about 0.
--     So a round's fit measures only where it is and how fast it goes. Measuring gravity afresh on every round was what
--     moved the circles.
--   * The radii, 6 m and 10 m: the game's own resources and datamined projectile rows 69 (mortar) and 66 (Barrager),
--     cross-checked with HD2Runtime by SkyeShade.
--   * The one rule for a circle (Enemy.judge): none before SHOW_AGE, then two fits that agree; a shown circle keeps
--     still unless a later fit stays well away from it.
--   * The watchdog (`motion`) catches a patch or a modifier that changes the pull.
--   * The ground is a guess, as a mod can't ask the terrain: the height of the Helldiver nearest the landing, or the
--     weapons' ground as best known there (ground_under), fixed when the circle is first shown. Each metre it's off
--     moves a mortar's landing about 0.34 m (at most 0.69: the audit).
-- Replay proof: tools/replay_brm.py, tools/test_bh_flights.py. Field validation remains necessary.
local Enemy = (function()
  local Enemy = { items = {}, specs = {
    { label = 'mortar', kind = 'ec5caf6df3d77d11', launcher = '6293d7ab6e681855', r = 6, g = -9.82, drag = 0.000302 },
    { label = 'barrager', kind = '9a030a53a7bd6c0a', launcher = '5d142c3a73ebc634', r = 10, g = -19.64, drag = 0,
      from = 8 }
  } }
  local abs, sqrt, min, max = math.abs, math.sqrt, math.min, math.max
  -- FROM: how far from a barrel a round may first be seen (`from` for a kind of its own; logged: mortars 3.1-3.7 m,
  -- Barragers 2.7-7.1). A long frame first shows a round LATE m/s further out for its extra time (0.1 s late, and 6 m
  -- would lose every mortar's round).
  local CAP, FROM, SAMPLE, WINDOW, FLASH, HORIZON, LATE = 128, 6, 0.05, 2, 0.6, 8, 90
  -- A fit: samples younger than SETTLE s sit off the path. Its RMS miss over RESID m means a bent flight, not noise.
  local SETTLE, RESID = 0.12, 0.2
  -- A co-op client: every one of the 98 logged missions was hosted, so this is reasoned, not measured. It sees rounds
  -- late and may see them move in steps, so its gates are wider, and a position that hasn't changed isn't a new reading
  -- (`follow`). If circles go missing for a client, raise CLIENT_FROM first, then CLIENT_RESID.
  local CLIENT_FROM, CLIENT_RESID = 18, 1
  -- A circle: none before SHOW_AGE s, then two fits AGREE_M m and AGREE_S s apart; moved only by fits over MOVE_M m
  -- away for MOVE_S s.
  local SHOW_AGE, AGREE_M, AGREE_S, MOVE_M, MOVE_S = 0.5, 1, 0.1, 1.5, 0.3
  -- The watchdog: a pull beyond BAND of the known one isn't this round; from WATCH_AGE s on, one that stays WATCH_DG
  -- off for WATCH_S s is the new pull for this mission. Its window is 2 s: over 1 s gravity reads wrong by up to 0.38.
  local BAND, WATCH_AGE, WATCH_DG, WATCH_S = 0.6, 2.5, 0.3, 0.3
  local sources, next_sources, next_census, serial = {}, 0, 0, 0
  local counts = { seen = 0, associated = 0, warned = 0, frame_integrations = 0, max_integrations = 0,
                   direct_excluded = 0 }
  local banked = { seen = 0, associated = 0, warned = 0, direct_excluded = 0 }  -- (Enemy.reset's, for Enemy.totals)
  local PATHS_PER_FRAME, paths_left = 8, 8
  local trace_lines, TRACE_WORLD = 0, 800
  local SAMPLE_ROUNDS, last_step, frame_dt, usual_dt, client = 5, 0, 0, 1 / 60, false
  local finite = U.finite
  local function position(u)
    if not chef.unit_alive(u) then return nil end
    local x, y, z = chef.unit_position(u)
    if finite(x) and finite(y) and finite(z) then return { x, y, z } end
  end
  local function units(w, kind)
    local id = chef.call('IdString64.from_hex', kind)
    local list = id and chef.call('World.units_by_resource', w, id)
    return type(list) == 'table' and list or {}
  end
  local function refresh(w, spec)
    local out = {}
    for _, u in ipairs(units(w, spec.launcher)) do
      if #out >= 64 then break end
      local p = position(u)
      if p then out[#out + 1] = p end
    end
    sources[spec.label] = out
  end
  local function origin(spec, p)
    local best, d2 = nil, math.huge
    for _, q in ipairs(sources[spec.label] or {}) do
      local d = (p[1] - q[1]) ^ 2 + (p[2] - q[2]) ^ 2 + (p[3] - q[3]) ^ 2
      if d <= d2 then best, d2 = q, d end
    end
    local reach = client and CLIENT_FROM or (spec.from or FROM) + LATE * max(0, frame_dt - usual_dt)
    return d2 <= reach * reach and best or nil, sqrt(d2)
  end
  local function reject(it, reason)
    it.reason = reason
    return nil
  end
  local function number(v) return finite(v) and string.format('%.3f', v) or '-' end
  local function point(p)
    return p and ('(' .. number(p[1]) .. ' ' .. number(p[2]) .. ' ' .. number(p[3]) .. ')') or 'none'
  end
  -- The flight log, blast_radius_flights.log, with F9's Debug log on (U.flight): rows of each round tied to a barrel,
  -- rounds refused before any prediction too, as text only: 40 a round and TRACE_WORLD a mission, each round's last row
  -- on top of its 40. A row is about 330 bytes, so 800 is 264 KB, and Chef wipes a log past 1 MB at the next launch:
  -- three full missions in that file, with the main log, which holds none of it, safe whatever happens to it. g: the
  -- pull in use; dg: the curvature the fit leaves on top of it; residual: the RMS miss once that's out.
  local function trace(it, now, Net, ended)
    if not cfg.debug or not it.source or trace_lines >= TRACE_WORLD then return end
    if not ended and ((it.trace_count or 0) >= 40 or now < (it.next_trace or 0)) then return end
    local age = now - it.t0
    if not ended then
      it.trace_count = (it.trace_count or 0) + 1
      it.next_trace = now + (age < 1.5 and 0.1 or 0.25)
    end
    trace_lines = trace_lines + 1
    local m, d = it.measure or {}, it.launch_diag or {}
    U.flight('%s %s #%d age=%.3f pos=%s source=%s origin=%s player=%s state=%s reason=%s n=%d span=%.3f '
      .. 'v=(%s %s %s) g=%s residual=%s dg=%s away=%s tangent=%s steep_override=%s attack=%s pitch=%s visible=%s '
      .. 'target=%s',
      it.spec.label, ended and 'end' or 'flight', it.id, age, point(it.last), point(it.source), point(it.origin),
      point(Net.me), it.launched and 'qualified' or it.inbound and 'rejected' or 'pending',
      it.reason or 'waiting for samples', #it.pts, it.pts[#it.pts][1] - it.pts[1][1], number(m.vx), number(m.vy),
      number(m.vz), number(m.g), number(m.err), number(m.dg), number(d.away), tostring(d.tangent), tostring(d.override),
      it.attack or (it.spec.label == 'mortar' and 'mortar' or 'pending'), number(it.launch_pitch),
      tostring(it.hit ~= nil), point(it.target))
  end
  -- One stored sample as a row of its own, for the first SAMPLE_ROUNDS rounds of each kind a launch: real timing, and
  -- dt, this frame's, which settles what frame rate the game ran at (tools/brm_flight_log.py).
  local function sample_row(it, now, p)
    if it.sampled then
      U.flight('sample %s #%d age=%.4f pos=(%.3f %.3f %.3f) dt=%.4f', it.spec.label, it.id, now - it.t0, p[1], p[2],
        p[3], frame_dt)
    end
  end
  -- What a round's flight says, under the known pull: its velocity at the frame's position (it.last_t), and the pull to
  -- predict with. Position minus the pull is a straight line; fitted twice, so the drag follows the fitted speed. It
  -- also says how far the path bends from the pull: dg, the curvature left in z, and err, the RMS miss once that's
  -- taken out, so a changed pull isn't called a bent flight. it.unsafe: this refusal counts against a shown circle.
  local function motion(it)
    local spec, ps, n = it.spec, {}, 0
    for _, p in ipairs(it.pts) do
      if p[1] - it.t0 >= SETTLE then
        n = n + 1
        ps[n] = p
      end
    end
    it.unsafe = false
    if n < 3 or ps[n][1] - ps[1][1] < 0.25 then return reject(it, 'need separated flight samples') end
    local mid, k, g = (ps[1][1] + ps[n][1]) / 2, spec.drag, it.g or spec.g_now or spec.g
    local s1, s2, s3, s4 = 0, 0, 0, 0
    for _, p in ipairs(ps) do
      local t = p[1] - mid
      local tt = t * t
      s1, s2, s3, s4 = s1 + t, s2 + tt, s3 + tt * t, s4 + tt * tt
    end
    local d = n * s2 - s1 * s1
    if abs(d) < 1e-10 then return reject(it, 'sample times too close') end
    local vm, c, acc = { 0, 0, 0 }, { 0, 0, 0 }, { 0, 0, g }
    for _ = 1, 2 do
      for axis = 1, 3 do
        local sy, sty = 0, 0
        for _, p in ipairs(ps) do
          local t = p[1] - mid
          local y = p[axis + 1] - acc[axis] * t * t / 2
          sy, sty = sy + y, sty + t * y
        end
        vm[axis] = (n * sty - s1 * sy) / d
        c[axis] = (sy - vm[axis] * s1) / n
      end
      local sp = sqrt(vm[1] ^ 2 + vm[2] ^ 2 + vm[3] ^ 2)
      acc = { -k * sp * vm[1], -k * sp * vm[2], g - k * sp * vm[3] }
    end
    local e2, rq = 0, 0
    for _, p in ipairs(ps) do
      local t = p[1] - mid
      for axis = 1, 3 do
        local r = p[axis + 1] - c[axis] - vm[axis] * t - acc[axis] * t * t / 2
        e2 = e2 + r * r
        if axis == 3 then rq = rq + r * t * t end
      end
    end
    -- t^2 less its own line through the samples is what a change of pull looks like: q2 is that shape's size
    local a0, b0 = (s2 * s2 - s1 * s3) / d, (n * s3 - s1 * s2) / d
    local q2 = s4 - a0 * s2 - b0 * s3
    local dg = q2 > 1e-6 and 2 * rq / q2 or 0
    local err, latest, v = sqrt(max(0, e2 - dg * dg * q2 / 4) / n), it.last_t - mid, {}
    local speed = sqrt(vm[1] ^ 2 + vm[2] ^ 2 + vm[3] ^ 2)
    for axis = 1, 3 do v[axis] = vm[axis] + acc[axis] * latest end
    if cfg.debug then
      local m = it.measure or {}
      m.vx, m.vy, m.vz, m.g, m.err, m.dg = v[1], v[2], v[3], g, err, dg
      it.measure = m
    end
    local refused
    if not (finite(v[1]) and finite(v[2]) and finite(v[3]) and finite(dg)) then refused = 'nonfinite measured motion'
    elseif speed > 500 then refused = 'measured speed outside model'
    elseif err > (client and CLIENT_RESID or RESID) then refused = 'fit residual outside ballistic model'
    elseif abs(g + dg - spec.g) > BAND * abs(spec.g) then refused = 'measured gravity outside model' end
    if refused then
      it.unsafe, it.drift_t = true, nil                                 -- (the watchdog wants clean fits in a row)
      return reject(it, refused)
    end
    if it.last_t - it.t0 >= WATCH_AGE then
      if abs(dg) <= WATCH_DG then
        it.drift_t = nil
      else
        it.drift_t = it.drift_t or it.last_t
        if it.last_t - it.drift_t >= WATCH_S - 1e-6 then
          v[3], g = v[3] + dg * latest, g + dg
          it.g, it.drift_t = g, nil
          -- (this round, at once; the mission only once a second round agrees: a steady slip of the clock reads as a
          -- change of pull on one round, and the next one's first circle would pay, 2.6 m off and up to 5.6)
          local seen = spec.g_seen
          local agreed = seen ~= nil and seen.id ~= it.id and abs(seen.g - g) <= WATCH_DG
          U.log('enemy %s: gravity watchdog: measured %.2f, known %.2f: using it for %s', spec.label, g, g - dg,
            agreed and 'the rest of this mission' or 'this round')
          if agreed then spec.g_now = g end
          spec.g_seen = { id = it.id, g = g }
        end
      end
    end
    it.reason = 'ballistic motion accepted'
    return v, g
  end
  local function integrate(p, v, g, k, gz)
    counts.frame_integrations = counts.frame_integrations + 1
    local x, y, z, vx, vy, vz = p[1], p[2], p[3], v[1], v[2], v[3]
    if z < gz and vz <= 0 then return nil end
    local dt = 0.05
    for i = 1, math.floor(HORIZON / dt + 0.5) do
      local sp = sqrt(vx * vx + vy * vy + vz * vz)
      local mx, my, mz = vx - k * sp * vx * dt / 2, vy - k * sp * vy * dt / 2, vz + (g - k * sp * vz) * dt / 2
      local ms = sqrt(mx * mx + my * my + mz * mz)
      local nx, ny, nz = x + mx * dt, y + my * dt, z + mz * dt
      if z >= gz and nz <= gz and mz < 0 then
        local f = (z - gz) / (z - nz)
        local hit = { x + (nx - x) * f, y + (ny - y) * f, gz, (i - 1 + f) * dt }
        for j = 1, 4 do if not finite(hit[j]) then return nil end end
        return hit
      end
      vx, vy, vz = vx - k * ms * mx * dt, vy - k * ms * my * dt, vz + (g - k * ms * mz) * dt
      x, y, z = nx, ny, nz
    end
  end
  -- The ground under a landing, where it's well off the Helldiver's height the landing was found on: the memory where
  -- your crosshair's been, else the map (weapons.lua). All 14 rounds 3 m or more off of 110 on 2 missions came down far
  -- from that height: on the map's height 8 got better and 1 worse, with GROUND_MAX keeping out 2 readings 30-47 m out
  -- that were no ground at all. 6 of the 14 hit something tall: no ground helps those. nil: stay with the Helldiver's.
  local GROUND_MIN, GROUND_MAX = 3, 30
  local function ground_under(hit)
    local find = weapon_chef.ground_at
    if not find then return nil end
    local ok, h = pcall(find, hit[1], hit[2])
    if not ok or not finite(h) then return nil end
    local off = abs(h - hit[3])
    return off >= GROUND_MIN and off <= GROUND_MAX and h or nil
  end
  local function predict(it, Net)
    if it.spec.label == 'barrager' and it.attack ~= 'bombardment' then
      return reject(it, 'not a high-angle bombardment')
    end
    local v, g = motion(it)
    if not v then return nil end
    -- Refine kinetics against the first accepted plane for either artillery type.
    -- A moving player must not drag an already-fired round's target up/down a hill.
    if it.ground_z ~= nil then
      if paths_left < 1 then
        it.reason = 'fit deferred by frame allowance'
        return nil, nil, true
      end
      paths_left = paths_left - 1
      local hit = integrate(it.last, v, g, it.spec.drag, it.ground_z)
      if not hit then it.reason = 'no descending intersection with accepted ground plane' end
      return hit, g
    end
    -- Reserve all distinct player-height integrations before doing work. A deferred fit preserves its warning.
    local players, planes, order, n = {}, {}, {}, 0
    local function add(p)
      if not p or not (finite(p[1]) and finite(p[2]) and finite(p[3])) or n >= 8 then return end
      n = n + 1
      local key = math.floor(p[3] * 10 + 0.5)
      if planes[key] == nil then
        planes[key] = p[3]
        order[#order + 1] = key
      end
      players[#players + 1] = { p = p, key = key }
    end
    add(Net.me)
    for _, p in pairs(Net.avatars or {}) do add(p) end
    if #order == 0 then return reject(it, 'no player elevation available') end
    if #order > paths_left then
      it.reason = 'fit deferred by frame allowance'
      return nil, nil, true
    end
    paths_left = paths_left - #order
    local hits = {}
    for _, key in ipairs(order) do hits[key] = integrate(it.last, v, g, it.spec.drag, planes[key]) or false end
    local best, dist, any = nil, 80 * 80, false
    for _, o in ipairs(players) do
      local hit, p = hits[o.key], o.p
      if hit then
        any = true
        local d = (p[1] - hit[1]) ^ 2 + (p[2] - hit[2]) ^ 2
        if d <= dist then best, dist = hit, d end
      end
    end
    if not best then
      it.reason = any and 'landing outside player-height coverage' or 'no descending intersection within 8 s'
      return nil, g
    end
    local gz = ground_under(best)
    if gz and paths_left > 0 then
      paths_left = paths_left - 1
      best = integrate(it.last, v, g, it.spec.drag, gz) or best
    end
    return best, g
  end
  local function smooth_warning(it, now)
    if not it.hit then return end
    local dt = max(0, min(0.1, now - (it.smooth_t or now)))
    local target = it.target
    if target and dt > 0 then
      local dx, dy = target[1] - it.hit[1], target[2] - it.hit[2]
      local d = sqrt(dx * dx + dy * dy)
      -- Ease a correction; shorten the response as impact approaches, so a late one doesn't leave the centre behind.
      local remaining = max(0, it.eta0 - (now - it.shown))
      local a = 1 - math.exp(-dt / min(0.5, max(0.08, remaining / 4)))
      if d > 0 then a = min(a, 20 * dt / d) end
      it.hit[1], it.hit[2] = it.hit[1] + dx * a, it.hit[2] + dy * a
    end
    it.smooth_t = now
    it.hit[4] = max(0, it.eta0 - (now - it.shown))
  end
  local function follow(it, p, now, Net)
    local ps = it.pts
    local was = it.last
    -- (a client's position that hasn't changed is the last one's, however late it's read)
    if client and was and was[1] == p[1] and was[2] == p[2] and was[3] == p[3] then
      smooth_warning(it, now)
      return
    end
    it.last, it.last_t = p, now
    smooth_warning(it, now)
    if now - ps[#ps][1] < SAMPLE - 1e-6 then return end
    -- A long frame's position is the frame before's, its clock this one's (real rows: 11 behind by over 3 ms, none
    -- ahead), so it'd sit metres off its time, stay 2 s in the window, and refuse every fit: a 0.2 s hitch left every
    -- circle dark for 2 s. Not kept.
    if frame_dt > max(0.04, 1.75 * usual_dt) then return end
    ps[#ps + 1] = { now, p[1], p[2], p[3] }
    sample_row(it, now, p)
    while #ps > 3 and now - ps[2][1] >= WINDOW do table.remove(ps, 1) end
    if not it.source then return end
    if not it.launched and not it.inbound and now - it.t0 >= 0.08 then
      local a = it.origin
      local dx, dy, dz = p[1] - a[1], p[2] - a[2], p[3] - a[3]
      if sqrt(dx * dx + dy * dy + dz * dz) >= 0.5 then
        if it.spec.label == 'barrager' then
          -- Lock attack from the first meaningful departure, before any impact prediction.
          -- The observed true bombardments are 73-78 degrees; direct fire is near horizontal.
          local horizontal = sqrt(dx * dx + dy * dy)
          it.launch_pitch = math.deg(math.atan2(dz, horizontal))
          it.attack = it.launch_pitch >= 60 and 'bombardment' or 'direct'
          if it.attack ~= 'bombardment' then
            it.inbound = true
            it.reason = 'direct or low-angle Barrager attack excluded'
            counts.direct_excluded = counts.direct_excluded + 1
            return
          end
        end
        local away = dx * (a[1] - it.source[1]) + dy * (a[2] - it.source[2]) + dz * (a[3] - it.source[3])
        local ox, oy = a[1] - it.source[1], a[2] - it.source[2]
        local oh, dh = sqrt(ox * ox + oy * oy), sqrt(dx * dx + dy * dy)
        local tangent = oh > 1 and dh > 0.3 and dx * ox + dy * oy < 0.5 * oh * dh
        -- Root-to-missile horizontal offset is not the launch direction on a raised/canted rocket box.
        local oz = a[3] - it.source[3]
        local steep = it.spec.label == 'barrager' and oz > oh and dz > dh and dz / (now - it.t0) >= 5 and away > 0
        it.launch_diag = { away = away, tangent = tangent, override = tangent and steep or false }
        if away < -0.5 or (tangent and not steep) then
          it.inbound = true
          it.reason = away < -0.5 and 'departure moves toward barrel' or 'horizontal tangent departure rejected'
        else
          it.launched = true
          it.reason = tangent and steep and 'raised steep departure accepted' or 'outgoing departure accepted'
        end
      end
    end
  end
  local function show(it, fit, g, now)
    it.hit, it.target, it.smooth_t = { fit[1], fit[2], fit[3], fit[4] }, fit, now
    it.shown, it.eta0, it.ground_z, it.first, it.first_t, it.away_t = now, fit[4], fit[3], nil, nil, nil
    it.eta_shown = fit[4]     -- (the filling circle's whole time: eta0 starts over with each fit a shown circle takes)
    if not it.ever_warned then
      counts.warned = counts.warned + 1
      it.ever_warned = true
    end
    it.reason = 'warning active'
    U.debug('enemy %s #%d: warning (%.1f %.1f %.1f), radius %.1f m, %.2f s ahead, gravity %.2f',
      it.spec.label, it.id, fit[1], fit[2], fit[3], it.spec.r, fit[4], g)
  end
  -- One fit's verdict on a round's circle (fit: x, y, z, eta). No circle before SHOW_AGE, then only on two fits that
  -- agree. A shown circle takes the fit's time left, and moves only for a fit that stays MOVE_M away for MOVE_S.
  function Enemy.judge(it, fit, g, now)
    if not it.hit then
      if now - it.t0 < SHOW_AGE then
        it.reason = 'waiting for settled samples'
        return
      end
      if not it.first or U.flat(it.first, fit) > AGREE_M then
        it.first, it.first_t, it.reason = fit, now, 'waiting for a second fit'
        return
      end
      if now - it.first_t < AGREE_S - 1e-6 then return end
      show(it, fit, g, now)
      return
    end
    if U.flat(it.target, fit) <= MOVE_M then
      it.away_t = nil
    else
      it.away_t = it.away_t or now
      if now - it.away_t >= MOVE_S - 1e-6 then
        it.target, it.away_t = fit, nil
        U.debug('enemy %s #%d: refined warning to (%.1f %.1f %.1f), %.2f s ahead (kept visible)',
          it.spec.label, it.id, fit[1], fit[2], fit[3], fit[4])
      end
    end
    it.shown, it.eta0, it.hit[4] = now, fit[4], fit[4]
    it.reason = 'warning active'
  end
  local function fit_warning(it, now, Net)
    local fit, g, deferred = predict(it, Net)
    if deferred then return end
    it.next_fit = now + 0.1
    if fit then
      it.bad_since = nil
      Enemy.judge(it, fit, g, now)
      return
    end
    it.first = nil
    -- A temporary ground-coverage failure is NOT evidence that a flying round's shown warning ended.
    if it.hit and it.unsafe then
      it.bad_since = it.bad_since or now
      if now - it.bad_since >= 0.3 then
        it.hit, it.target, it.ground_z, it.away_t = nil, nil, nil, nil
        it.reason = 'persistent incompatible motion; warning suspended'
        U.debug('enemy %s #%d: warning suspended after persistent incompatible motion', it.spec.label, it.id)
      end
    else
      it.bad_since = nil
    end
  end
  function Enemy.reset()
    for k, v in pairs(banked) do banked[k] = v + counts[k] end
    Enemy.items = {}
    for _, spec in ipairs(Enemy.specs) do spec.g_now, spec.g_seen = nil, nil end     -- (a new mission: the constants)
    sources, next_sources, next_census = {}, 0, 0
    counts = { seen = 0, associated = 0, warned = 0, frame_integrations = 0, max_integrations = 0,
               direct_excluded = 0 }
    paths_left = PATHS_PER_FRAME
    trace_lines = 0
  end
  -- what's been counted since the last reset (a new mission, the master switch, F9's enemy row)
  function Enemy.stats() return counts end
  -- and in this launch, for the shutdown line
  function Enemy.totals()
    local t = {}
    for k, v in pairs(banked) do t[k] = v + counts[k] end
    return t
  end
  function Enemy.step(now, Net)
    if not cfg.enemy then
      if next_sources ~= 0 then Enemy.reset() end
      return
    end
    local w = chef.world()
    if not w or not finite(now) then return end
    paths_left = PATHS_PER_FRAME
    counts.frame_integrations = 0
    frame_dt, last_step = now - last_step, now
    usual_dt = usual_dt + (min(frame_dt, 2 * usual_dt) - usual_dt) * 0.1
    client = Net.client == true
    if now >= next_sources then
      for _, spec in ipairs(Enemy.specs) do refresh(w, spec) end
      next_sources = now + 0.2
    end
    local seen, n = {}, 0
    for _ in pairs(Enemy.items) do n = n + 1 end
    local live = {}
    for _, spec in ipairs(Enemy.specs) do
      local list = units(w, spec.kind)
      live[spec.label] = #list
      local refreshed = false
      for _, u in ipairs(list) do
        local p = position(u)
        if p then
          local it = Enemy.items[u]
          if it and it.done then it = nil end
          if not it then
            local from, dist = origin(spec, p)
            if not from and not refreshed then
              refresh(w, spec)
              refreshed = true
              from, dist = origin(spec, p)
            end
            -- Qualified enemy launches take priority over unrelated shared-resource units at the cap.
            if n >= CAP and from then
              for old, r in pairs(Enemy.items) do
                if not r.source or r.inbound then
                  Enemy.items[old] = nil
                  n = n - 1
                  break
                end
              end
            end
            if n < CAP then
              serial = serial + 1
              it = { id = serial, spec = spec, t0 = now, pts = { { now, p[1], p[2], p[3] } }, last = p, origin = p,
                     source = from }
              Enemy.items[u] = it
              n = n + 1
              counts.seen = counts.seen + 1
              if from then counts.associated = counts.associated + 1 end
              if from and cfg.debug and (spec.sampled or 0) < SAMPLE_ROUNDS then
                spec.sampled = (spec.sampled or 0) + 1
                it.sampled = true
                sample_row(it, now, p)
              end
              U.debug('enemy %s #%d: first seen (%.1f %.1f %.1f), %s', spec.label, it.id, p[1], p[2], p[3],
                from and string.format('%.1f m from enemy barrel', dist)
                  or string.format('no matching enemy barrel (nearest %.1f m): not drawn', dist))
            end
          end
          if it then
            follow(it, p, now, Net)
            seen[u] = true
          end
        end
      end
    end
    -- Oldest due fit first: fixed unit enumeration must not starve later rounds under load.
    local due = {}
    for u, it in pairs(Enemy.items) do
      if seen[u] and not it.done and it.launched and now >= (it.next_fit or 0) and now - it.t0 <= 20 then
        due[#due + 1] = it
      end
    end
    table.sort(due, function(a, b)
      local x, y = a.next_fit or a.t0, b.next_fit or b.t0
      return x < y or (x == y and a.id < b.id)
    end)
    for _, it in ipairs(due) do
      if paths_left <= 0 then break end
      fit_warning(it, now, Net)
    end
    counts.max_integrations = max(counts.max_integrations, counts.frame_integrations)
    for u, it in pairs(Enemy.items) do
      if not it.done and not seen[u] then
        it.done = now
        trace(it, now, Net, true)
        if it.hit then
          U.debug('enemy %s #%d: gone, last seen (%.1f %.1f %.1f), warning (%.1f %.1f %.1f), last-seen offset %.2f m',
            it.spec.label, it.id, it.last[1], it.last[2], it.last[3], it.hit[1], it.hit[2], it.hit[3],
            U.flat(it.last, it.hit))
        elseif it.source and (it.spec.label ~= 'barrager' or it.attack == 'bombardment') then
          -- (a round of ours that got no circle: where it ended and why, as each one has to be accounted for: the
          -- user: circles showing up matter more than their accuracy. No flight rows: they run out in a busy mission)
          U.debug('enemy %s #%d: gone with no circle after %.1f s, last seen (%.1f %.1f %.1f), %s from you: %s',
            it.spec.label, it.id, now - it.t0, it.last[1], it.last[2], it.last[3],
            Net.me and string.format('%.0f m', U.flat(it.last, Net.me)) or 'not known', it.reason or 'no reason kept')
        end
      end
      if not it.done then trace(it, now, Net, false) end
      if (it.done and now - it.done > FLASH) or now - it.t0 > 20 then Enemy.items[u] = nil end
    end
    if now >= next_census then
      next_census = now + 20
      U.debug('enemy census: mortar barrels %d, Barrager barrels %d; projectile units %d / %d; seen %d, associated %d, '
        .. 'warnings %d; integrations last/peak %d/%d; direct_excluded %d',
        #(sources.mortar or {}), #(sources.barrager or {}), live.mortar or 0, live.barrager or 0, counts.seen,
        counts.associated, counts.warned, counts.frame_integrations, counts.max_integrations, counts.direct_excluded)
    end
  end
  function Enemy.append(out, Net)
    if not cfg.enemy then return end
    local n = 0
    for _, it in pairs(Enemy.items) do
      local p = it.hit
      if p and n < 64 and (it.spec.label ~= 'barrager' or it.attack == 'bombardment') then
        local inside, moving, flash = Net.me ~= nil and U.flat(Net.me, p) <= it.spec.r, it.target ~= nil, it.done ~= nil
        out[#out + 1] = { key = 'enemy:' .. it.id, shape = 'ring', x = p[1], y = p[2], z = p[3], r = it.spec.r,
                          depth = 40, enemy = true, moving = moving, look = 'blast', inside = inside, flash = flash }
        n = n + 1
        -- the filling circle: as friendly shells' (Zones), white or red over the hazard rim, here where the time left
        -- is known
        if cfg.fill and cfg.style ~= 3 and it.eta_shown and it.eta_shown > 0 then
          local f = max(0, min(1, 1 - (it.done and 0 or p[4]) / it.eta_shown))
          local r = it.spec.r * f
          if r >= 0.25 then
            out[#out + 1] = { key = 'enemygrow:' .. it.id, shape = 'ring', x = p[1], y = p[2], z = p[3], r = r,
                              depth = 40, enemy = true, moving = moving, look = 'blast', inside = inside, flash = flash, grow = true }
          end
        end
      end
    end
  end
  return Enemy
end)()
-- ======== zones.lua
-- Zones: what to mark this frame. Each zone keeps its key for as long as its thing exists (Paint leaves a zone that
-- hasn't changed alone). Shapes:
--   'ring' (x, y, z, r; `look` 'blast' for one explosion and a whole barrage, 'area' for the fainter picture, the
--   smokes'; `style` 'disc' or 'dash' to force one whatever the F9 style; `outline`: drawn as a ring even with filled
--   circles, round another circle); 'strip' (an outline: `ahead` on and `behind` back along dir, `half` to each side)
--   and 'box' (the same, filled); 'capsule' (the outline of everything within `half` of the line from x, y on along dir
--   for `ahead`); 'head' (an arrowhead along dir, its tip `ahead` on from x, y).
-- `inside`: you stand in it; `flash`: it's landing now; `moving`: it rides on something, or may be eased along (Paint
-- follows it closely); `grow`: a filling circle; `enemy`: an enemy round's; `beam`: a shell with a beacon (Markers).
--   * an enemy round's circle (`enemy:`) and its filling circle (`enemygrow:`): Enemy.append's, first in the list;
--   * a barrage or area strike's ball (landed, not gone): its area circle; a walking barrage: a capsule from the ball
--     the way it was thrown (fixed when it lands); a one-shell strike ('single'): its circle until its shell is down
--     (the ball may go first), then the flash; a SEAF beacon the same, its circle the shell it will be fired (Seaf),
--     or, while that isn't known, its faint area circle;
--   * an orbital shell with its ring: a circle of its strike's shell radius, unless the strike it belongs to (Track's
--     owner_of) is a one-shell one or draws none per shell (`shells = false`: the Orbital Napalm); `smoke`: faint,
--     never red; `beam`: a 120, 380 or Walking Barrage shell, the beacons' (the cap stays at the top: Test8's falling
--     cap, its `fall` field, is gone, as it ran on the ball's height, not the ground); and (F9's fill, the user's idea:
--     no pole, no ground height, sleeker, "true to HUD+") a filling circle, `grow:`: a second circle of the same
--     picture inside it, growing to its rim as the time left runs out, as HUD+ drew a blast's two radii;
--   * a mortar sentry's round: the same filling circle (`growm:`; enemy artillery's is Enemy.append's), a one-shell
--     strike's (`grow:`), a SEAF beacon's (`seafgrow:`) and a hellbomb's (`hbgrow:`) too. Everything with a clock of
--     its own has one: not a strike's area, not an Eagle's row;
--   * an Eagle: its bombs' circles (a measured pattern, each going 0.6 s after the bomb that lands nearest it) or a
--     strip, and an arrowhead past its front, from its first read until its own bombs are down (+ the flash): every
--     spot has its bomb, or one has landed and none is still falling (a circle no bomb came down on flashes and goes
--     with the last: the cluster's canisters burst in the air, 50 m short of their spots); with none down, 3 s after
--     its ball went (a strip's own `after`); never past 12 s. Each landed bomb belongs to one footprint
--     (share_bombs), so two Eagles on one spot each wait for their own. A pattern bomb that sits before it
--     goes off (`fuse`: the 500kg) keeps its circle that much longer, on the bomb itself if it came down more than SNAP
--     from its spot (a tree, a cliff); `outer`: an outline ring round its circle, which counts for being inside;
--     `core:` (the 500kg, F9's row, filled circles only): the same picture at a smaller radius over its circle, so the
--     middle reads stronger; red with the whole circle; `arrow = 'back'`: the arrowhead behind the circles, pointing
--     back the way the Eagle came; `smoke`: its circles faint (the area picture) and never red (the Smoke Strike: smoke
--     doesn't hurt);
--   * a mortar round with its ring (Track places it once, from the round's arc): a circle of its mortar type's radius,
--     its box 40 m deep while its ground is only guessed;
--   * an armed hellbomb (Net.hellbombs): its circle (and reach ring, if it has one) from arming until it has gone off
--     (+ the flash), flashing its last FLASH s; a worn one that hasn't moved since it was armed (the game leaves it
--     where it was picked up) on its wearer's Helldiver, `moving` (Paint follows it closely), else where it lies.
-- State lives on Net's and Track's records, so it goes with them: an Eagle's `ball`, `got`, `hit_at`, `last_bomb`,
-- `ends` and `over`; a ball's `eagle`, `walk` and `struck`; a landed bomb's `owner`.
local Zones = (function()
  local Zones = { last = {} }
  local sqrt, min, max, abs = math.sqrt, math.min, math.max, math.abs
  local FLASH, EAGLE_MAX, AFTER_BALL, OWN_REACH, FALL_NEAR, BALL_NEAR = 0.6, 12, 3, 30, 300, 30
  local HEAD_PAST, SNAP = 5, 3
  local SHELL_DEPTH = 40     -- m: a shell's ground is its barrage ball's height (probe 0.3: up to 17 m off)
  -- (HUD+'s barrage: one circle, the same picture as a blast's. 'area' is the fainter one, the smokes')
  local BARRAGE_LOOK = 'blast'
  local FILL_FROM = 0.25     -- m: a filling circle smaller than this isn't drawn
  local HB_RESYNC = 0.3      -- s: a hellbomb's counts this far from the time kept move it
  local out, me

  -- where you stand against a line through x, y along d: how far along it, how far to its left
  local function along_cross(x, y, d)
    local dx, dy = me[1] - x, me[2] - y
    return dx * d[1] + dy * d[2], dy * d[1] - dx * d[2]
  end
  -- (warn: how far out you count as inside, if not r)
  local function ring(key, x, y, z, r, flash, look, depth, style, warn)
    warn = warn or r
    local zone = { key = key, shape = 'ring', x = x, y = y, z = z, r = r, flash = flash or false,
                   look = look or 'blast', depth = depth, style = style,
                   inside = me ~= nil and (me[1] - x) ^ 2 + (me[2] - y) ^ 2 <= warn * warn }
    out[#out + 1] = zone
    return zone
  end
  local function strip(key, x, y, z, d, ahead, behind, half, flash, shape)
    local inside = false
    if me then
      local a, c = along_cross(x, y, d)
      inside = a >= -behind and a <= ahead and abs(c) <= half
    end
    out[#out + 1] = { key = key, shape = shape or 'strip', x = x, y = y, z = z, dir = d, ahead = ahead,
                      behind = behind, half = half, flash = flash or false, inside = inside }
  end
  local function capsule(key, x, y, z, d, ahead, half, flash)
    local inside = false
    if me then
      local a, c = along_cross(x, y, d)
      local k = max(0, min(ahead, a))
      inside = (a - k) ^ 2 + c * c <= half * half
    end
    out[#out + 1] = { key = key, shape = 'capsule', x = x, y = y, z = z, dir = d, ahead = ahead, behind = 0,
                      half = half, flash = flash or false, inside = inside }
  end
  local function head(key, x, y, z, d, ahead, flash)
    out[#out + 1] = { key = key, shape = 'head', x = x, y = y, z = z, dir = d, ahead = ahead, behind = 0,
                      flash = flash or false, inside = false }
  end

  -- A strike by its thrower's ship (Net.ships; the numbers: analysis/brm-research-2026-11-01, section 2). Orbital
  -- Cannons 4, Atmospheric Monitoring, tightens the 120 and 380 by 15 %: `area`; without it, or with a ship that can't
  -- be read (a guest may read only their own), the larger `area_bare`. 5, High-Density Explosives, adds 10 % to a
  -- `dense` strike's blast. Hangar 4's XXL bay adds a bomb to some Eagles, in a spot nobody has logged: not drawn.
  -- Exploding Shrapnel widens an inner radius these circles don't draw.
  local function orbital(b, Net)
    local ship = b and b.peer ~= nil and Net.ships and Net.ships[b.peer]
    return ship and ship[2] or nil
  end
  local function area_of(b, d, Net)
    if not d.area_bare then return d.area end
    local tier = orbital(b, Net)
    return tier and tier >= 4 and d.area or d.area_bare
  end
  local function blast_of(b, d, r, Net)
    local tier = d.dense and orbital(b, Net)
    return tier and tier >= 5 and r * 1.1 or r
  end

  -- the circle c's filling one, for a thing with its time left and the time it was first shown for: nothing at first,
  -- its rim at the landing; the zone, or nil. Red with c, as it's c you're inside (a filling circle not yet up to you
  -- would flip it otherwise). Everything with a clock of its own has one (a strike's area and an Eagle's row have none)
  local function filling(key, c, left, first)
    if not cfg.fill or cfg.style == 3 then return nil end             -- (dashes: dozens of pieces a frame for nothing)
    local f = first and first > 0 and max(0, min(1, 1 - (left or 0) / first)) or 1
    local r = c.r * f
    if r < FILL_FROM then return nil end
    local z = ring(key, c.x, c.y, c.z, r, c.flash, c.look, c.depth)
    z.inside, z.grow = c.inside, true
    return z
  end

  -- when a one-shell strike is down: its shell's landing (nil while one of its shells is in the air), or, with none
  -- followed, its ball going
  local function struck(b, Track)
    if b.struck then return b.struck end
    local flying, landed = false, nil
    for _, it in pairs(Track.items) do
      if it.kind == 'orbital' and it.ball == b then
        if it.done then landed = max(landed or 0, it.done) else flying = true end
      end
    end
    if not flying and (landed or b.gone) then b.struck = landed or b.gone end
    return b.struck
  end

  -- A SEAF beacon (Seaf): the circle of the shell it will be fired, filling up to its landing (`eta` s after the
  -- beacon's), or with no shell known the faint circle of before (d.area, never red, no fill); either until its shell
  -- is down (Seaf.down), then the flash. A smoke shell's is faint, never red and doesn't fill, as the other smokes'.
  -- The ball may go first: the user's second gun (2026-11-02) took each ball away 6.6-6.9 s after it landed, its
  -- shells down 8.1-8.4 s after (the first gun's balls lasted 10 s, its shells 8.0-8.2): with the ball gone and no
  -- shell down yet, the circle waits for it until eta + SEAF_LATE s after the beacon landed (Net keeps a gone ball 6 s:
  -- the circle and its flash end inside that). 1.0 until 1.2.2: a non-host's shell came down 9.5 s after its beacon
  -- (_logs/2026-11-02_2355, world 13; the rest 7.9-8.4), and its circle flashed half a second before it
  local SEAF_LATE = 2.5
  local function seaf_end(b, d)
    if b.seaf_down then return b.seaf_down end
    if b.gone then return max(b.gone, (b.landed_at or b.gone) + d.eta + SEAF_LATE) end
    return nil
  end
  local function seaf(now, b, d, key)
    local s = b.seaf_id and d.seaf[b.seaf_id]
    local t = seaf_end(b, d)
    local down = t ~= nil and now >= t
    if down and now - t > FLASH then return true end
    if not s then
      local c = ring(key, b.at[1], b.at[2], b.at[3], d.area, down, 'area')
      c.inside = false                                             -- (faint, never red: a SEAF shell not known)
      return true
    end
    local c = ring(key, b.at[1], b.at[2], b.at[3], s.r, down, s.smoke and 'area' or 'blast')
    if s.smoke then
      c.inside = false
    else
      filling('seafgrow:' .. tostring(b.id), c, down and 0 or max(0, (b.landed_at or now) + d.eta - now), d.eta)
    end
    return true
  end

  local function balls(now, Net, Track)
    for _, b in ipairs(Net.balls) do
      local d = STRAT[b.num]
      if d and b.landed and b.at then
        local x, y, z = b.at[1], b.at[2], b.at[3]
        local key = 'area:' .. tostring(b.id)
        if d.seaf and seaf(now, b, d, key) then
          -- (drawn: its shell's circle)
        elseif d.kind == 'single' then
          local t = struck(b, Track)
          if not t or now - t <= FLASH then
            local c = ring(key, x, y, z, blast_of(b, d, d.r, Net), t ~= nil, 'blast')
            for _, it in pairs(Track.items) do                 -- (from when its shell is seen coming)
              if it.kind == 'orbital' and it.ball == b and it.hit then
                filling('grow:' .. it.id, c, it.done and 0 or it.hit[4], it.eta0)
              end
            end
          end
        elseif not b.gone then
          if d.kind == 'barrage' or d.kind == 'area' then
            if d.area > 0 then
              local c = ring(key, x, y, z, area_of(b, d, Net), false, d.smoke and 'area' or BARRAGE_LOOK)
              if d.smoke then c.inside = false end                -- (faint, never red: a SEAF shell not known)
            end
          elseif d.kind == 'walking' then
            -- Walking Barrage marches erratically; omit giant misleading area outline and show ONLY individual falling 380mm shell rings!
          end
        end
      end
    end
  end

  local function shells(Track, Net)
    for _, it in pairs(Track.items) do
      if it.kind == 'orbital' and it.hit then
        local d = it.ball and STRAT[it.ball.num]
        if not (d and (d.kind == 'single' or d.shells == false)) then
          local smoke = d and d.smoke
          local z = ring('shell:' .. it.id, it.hit[1], it.hit[2], it.hit[3],
            d and blast_of(it.ball, d, d.shell_r, Net) or DEFAULT_SHELL_R, it.done ~= nil, smoke and 'area' or 'blast',
            SHELL_DEPTH)
          if smoke then
            z.inside = false
          else
            filling('grow:' .. it.id, z, it.done and 0 or it.hit[4], it.eta0)
          end
          z.beam = it.ball ~= nil and (it.ball.num == 128 or it.ball.num == 139 or it.ball.num == 21 or it.ball.num == 64 or it.ball.num == 109)
        end
      end
    end
  end

  -- an Eagle's footprint: by its number first (the Strafing Run flies the plain Eagle), else by its network type
  function Zones.shape_of(e)
    local s = e.num ~= nil and EAGLE_NUM[e.num]
    if s then return s end
    return EAGLE[e.label]
  end
  local shape_of = Zones.shape_of

  -- an Eagle's ball: the one of its number nearest its target, still there and not another Eagle's
  local function eagle_ball(Net, e)
    local best, bd = nil, BALL_NEAR
    for _, b in ipairs(Net.balls) do
      if b.at and not b.gone and (b.eagle == nil or b.eagle == e) and (e.num == nil or b.num == e.num) then
        local d = sqrt((b.at[1] - e.target[1]) ^ 2 + (b.at[2] - e.target[2]) ^ 2)
        if d < bd then best, bd = b, d end
      end
    end
    if best then best.eagle = e end
    return best
  end

  -- a landing at x, y against an Eagle's flight: how far along it from the beacon, how far to its left
  local function along_cross_of(e, x, y)
    local d, dx, dy = e.dir, x - e.target[1], y - e.target[2]
    return dx * d[1] + dy * d[2], dy * d[1] - dx * d[2]
  end
  -- how far a landing at x, y lies from an Eagle's footprint: from its nearest bomb spot, or from its strip (0 inside)
  local function off_footprint(e, shape, x, y)
    local a, c = along_cross_of(e, x, y)
    if type(shape) == 'string' then
      local best = math.huge
      for _, b in ipairs(PATTERN[shape]) do best = min(best, sqrt((a - b[1]) ^ 2 + (c - b[2]) ^ 2)) end
      return best
    end
    local da = a > shape.ahead and a - shape.ahead or (a < -shape.behind and -shape.behind - a or 0)
    local dc = max(0, abs(c) - shape.half)
    return sqrt(da * da + dc * dc)
  end
  -- the pattern spot a landing at x, y is for: the nearest one no bomb has landed on yet
  local function spot_of(e, p, x, y)
    local a, c = along_cross_of(e, x, y)
    local best, bd = nil, math.huge
    for i, b in ipairs(p) do
      if not (e.hit_at and e.hit_at[i]) then
        local d = (a - b[1]) ^ 2 + (c - b[2]) ^ 2
        if d < bd then best, bd = i, d end
      end
    end
    return best
  end
  -- each bomb that lands goes to one footprint: the live one still waiting for bombs that it lies nearest (within 1 m
  -- of each other: the older), within OWN_REACH. So a second Eagle on the same spot keeps its footprint until its own
  -- bombs are down. A footprint counts its bombs in `got`, the last one's time in `last_bomb`, and with a pattern,
  -- when and where each spot's bomb landed in `hit_at` and `hit_pos`.
  local function share_bombs(Net, Track)
    for _, b in ipairs(Track.landed) do
      if b.owner == nil then
        local best, bd = nil, OWN_REACH
        for _, e in ipairs(Net.eagles) do
          local shape = shape_of(e)
          if shape and not e.over and e.target and e.dir and b.t >= (e.born or 0)
            and (type(shape) ~= 'string' or (e.got or 0) < #PATTERN[shape]) then
            local d = off_footprint(e, shape, b.x, b.y)
            if d <= OWN_REACH and (best == nil or d < bd - 1 or (d <= bd + 1 and (e.born or 0) < (best.born or 0))) then
              best, bd = e, d
            end
          end
        end
        b.owner = best or false
        if best then
          best.got, best.last_bomb = (best.got or 0) + 1, b.t
          local shape = shape_of(best)
          local i = type(shape) == 'string' and spot_of(best, PATTERN[shape], b.x, b.y)
          if i then
            best.hit_at, best.hit_pos, best.hit_stuck = best.hit_at or {}, best.hit_pos or {}, best.hit_stuck or {}
            best.hit_at[i], best.hit_pos[i], best.hit_stuck[i] = b.t, { b.x, b.y, b.z }, b.was_stuck == true
          end
        end
      end
    end
  end

  -- (1.2.6) An Eagle's strip from its ball, before the Eagle itself is read (about 0.6 s after the ball lands: the
  -- user's Strafing Runs, beacon [110.0], Eagle [110.6]; the roadmap's "appear slightly earlier"): along the way it was
  -- thrown, from the thrower to the ball (its owner_position, taken once, as the Walking Barrage's capsule is), the way
  -- the Eagle flies it: all 6 of the user's own Strafing Runs with a logged throw flew within 0.4 deg of the throw's
  -- heading (analysis/tbm-1.2.6-2026-11-04, strafe_dir.py). Keyed by the ball (b.early); the Eagle takes those keys
  -- over once it's read, so the strip stays and only turns to the Eagle's own way. Only a strip by its number
  -- (EAGLE_NUM: the Strafing Run); never past EAGLE_MAX s from its landing, nor its `after` past the ball's going.
  local function early(now, Net)
    for _, b in ipairs(Net.balls) do
      local s = b.num ~= nil and EAGLE_NUM[b.num]
      local ee = (not s) and b.num ~= nil and EARLY_EAGLE[b.num] or nil
      if (s or ee) and b.landed and b.at and not b.eagle then
        if b.early == nil then
          local f = b.from
          local dx, dy, l = 0, 0, 0
          if f and not U.zero(f) then
            dx, dy = b.at[1] - f[1], b.at[2] - f[2]
            l = sqrt(dx * dx + dy * dy)
          end
          if l > 1 then
            local ux, uy = dx / l, dy / l
            b.early = (ee and ee.perp) and { -uy, ux } or { ux, uy }
            b.early_centered = false
          elseif ee and ee.fallback_center then
            b.early = { 1, 0 }
            b.early_centered = true
          else
            b.early = false
          end
        end
        local last = (b.landed_at or now) + EAGLE_MAX
        local aft = (s and s.after) or (ee and ee.strip and ee.strip.after) or AFTER_BALL
        if b.gone then last = min(last, b.gone + aft) end
        if b.early and now < last then
          local id, d, x, y, z = 'b' .. tostring(b.id), b.early, b.at[1], b.at[2], b.at[3]
          local st = s or (ee and ee.strip)
          if st then
            strip('fill:' .. id, x, y, z, d, st.ahead, st.behind, st.half, false, 'box')
            strip('strip:' .. id, x, y, z, d, st.ahead, st.behind, st.half, false)
            if s then head('head:' .. id, x, y, z, d, st.ahead + HEAD_PAST, false) end
          elseif ee and ee.pat then
            local p = PATTERN[ee.pat]
            if p then
              for i, pt in ipairs(p) do
                local along = b.early_centered and 0 or pt[1]
                local cross = b.early_centered and 0 or pt[2]
                local bx, by = x + along * d[1] - cross * d[2], y + along * d[2] + cross * d[1]
                local tag = id .. ':' .. i
                local c = ring('eagle:' .. tag, bx, by, z, p.r, false, p.smoke and 'area' or 'blast', nil, nil, p.outer)
                if p.smoke then c.inside = false end
                if p.core and cfg.p500_core then
                  local kc = ring('core:' .. tag, bx, by, z, p.core, false, 'blast', nil, nil, p.r)
                  kc.is_core = true
                end
              end
            end
          end
        end
      end
    end
  end

  local function eagles(now, Net, Track)
    share_bombs(Net, Track)
    for _, e in ipairs(Net.eagles) do
      local shape = shape_of(e)
      if shape and not e.over and e.target and e.dir then
        local tx, ty, tz = e.target[1], e.target[2], e.target[3]
        local born = e.born or now
        if not e.ball then e.ball = eagle_ball(Net, e) end
        local pat = type(shape) == 'string' and PATTERN[shape]
        if pat and (e.got or 0) >= #pat then
          -- If we already tracked the 500kg sitting stuck in the dirt until detonation, end right after FLASH!
          local already_fused = pat.fuse and e.hit_stuck and e.hit_stuck[1] == true
          e.ends = e.ends or e.last_bomb + FLASH + (already_fused and 0 or (pat.fuse or 0))
        elseif (e.got or 0) >= 1 and Track.bombs_falling_near(tx, ty, FALL_NEAR) == 0 then
          -- else once one of its bombs has landed and none is still falling: a guessed strip (its bomb count unknown),
          -- or a pattern whose other bombs never came down on their spots (the cluster's canisters burst in the air)
          e.ends = e.ends or now + FLASH
        else
          e.ends = nil
        end
        local last = born + EAGLE_MAX
        if e.ends then
          last = min(last, e.ends)
        elseif e.ball and e.ball.gone then
          local aft = type(shape) == 'table' and shape.after or (pat and pat.after) or AFTER_BALL
          last = min(last, e.ball.gone + aft)
        end
        if now >= last then
          e.over = true
        else
          -- (its ball's keys, where the ball drew its strip first: early)
          local d, flash = e.dir, e.ends ~= nil
          local id = e.ball and e.ball.early and 'b' .. tostring(e.ball.id) or tostring(e.id)
          local reach, back
          if type(shape) == 'string' then
            local p = PATTERN[shape]
            local was_stuck_all = p.fuse and e.hit_stuck and e.hit_stuck[1] == true
            local hold = FLASH + (was_stuck_all and 0 or (p.fuse or 0))
            reach, back = -math.huge, -math.huge
            for i, b in ipairs(p) do
              local along, cross, h = b[1], b[2], e.hit_at and e.hit_at[i]
              local stuck_done = p.fuse and e.hit_stuck and e.hit_stuck[i] == true
              local spot_hold = stuck_done and FLASH or hold
              if not h or now - h <= spot_hold then
                local x, y, z = tx + along * d[1] - cross * d[2], ty + along * d[2] + cross * d[1], tz
                -- Live stuck 500kg bomb sitting in the dirt: snap position & start real-time 1.5s fuse countdown!
                local stuck = nil
                if p.fuse and not h then
                  local best_d2 = OWN_REACH * OWN_REACH
                  for _, it in pairs(Track.items) do
                    if it.kind == 'bomb' and not it.done and it.stuck_at and it.stuck_pos then
                      local dx2, dy2 = it.stuck_pos[1] - x, it.stuck_pos[2] - y
                      local d2 = dx2 * dx2 + dy2 * dy2
                      if d2 <= best_d2 then best_d2, stuck = d2, it end
                    end
                  end
                end
                local at = (stuck and stuck.stuck_pos) or (p.fuse and e.hit_pos and e.hit_pos[i])
                if at and (at[1] - x) ^ 2 + (at[2] - y) ^ 2 > SNAP * SNAP then x, y, z = at[1], at[2], at[3] end
                local tag = id .. ':' .. i
                local c = ring('eagle:' .. tag, x, y, z, p.r, h ~= nil or flash, p.smoke and 'area' or 'blast', nil,
                  nil, p.outer)
                if p.smoke then c.inside = false end
                if p.outer then ring('outer:' .. tag, x, y, z, p.outer, h ~= nil or flash, 'blast').outline = true end
                if p.core and cfg.p500_core then
                  local kc = ring('core:' .. tag, x, y, z, p.core, h ~= nil or flash, 'blast', nil, nil, p.r)
                  kc.is_core = true
                end
                if p.fuse and not p.smoke then
                  if stuck then
                    filling('p500fuse:' .. tag, c, max(0, p.fuse - (now - stuck.stuck_at)), p.fuse)
                  elseif h ~= nil then
                    filling('p500fuse:' .. tag, c, stuck_done and 0 or max(0, p.fuse - (now - h)), p.fuse)
                  end
                end
              end
              reach, back = max(reach, along + p.r), max(back, p.r - along)
            end
          else
            strip('fill:' .. id, tx, ty, tz, d, shape.ahead, shape.behind, shape.half, flash, 'box')
            strip('strip:' .. id, tx, ty, tz, d, shape.ahead, shape.behind, shape.half, flash)
            reach = shape.ahead
          end
          if type(shape) == 'string' and PATTERN[shape].arrow == 'back' then
            head('head:' .. id, tx, ty, tz, { -d[1], -d[2] }, back + HEAD_PAST, flash)
          else
            head('head:' .. id, tx, ty, tz, d, reach + HEAD_PAST, flash)
          end
        end
      end
    end
  end

  local function mortar_r(m)
    local e = m and MORTAR[m.label]
    return e and e.r or MORTAR_R
  end
  local function mortars(Track)
    for _, it in pairs(Track.items) do
      if it.kind == 'mortar' and it.hit then
        -- (a burst's first round has only its mortar's height for ground: a box as deep as a shell's)
        local z = ring('mortar:' .. it.id, it.hit[1], it.hit[2], it.hit[3], mortar_r(it.mortar), it.done ~= nil,
          'blast', not it.ground_known and SHELL_DEPTH or nil)
        filling('growm:' .. it.id, z, it.done and 0 or it.hit[4], it.eta0)
      end
    end
  end

  -- where an armed hellbomb is (and whether that's its wearer)
  function Zones.hellbomb_at(r, Net)
    if r.hb.worn and r.armed_at and not (r.moved_at and r.moved_at > r.armed_at) then
      local w = r.peer and Net.avatars[r.peer]
      if w then return w, true end
    end
    return r.at, false
  end

  -- (1.2.6) a drill (HELLBOMB's `counted`): its circle only while a count of its falls (Net's count_at), filling to
  -- that count's end, with the flash in its last FLASH s
  local function counted(now, r, hb)
    if not (r.count_at and now - r.count_at <= HB_COUNT.fresh and r.last_count and r.at) then return end
    local ends = (r.count_read_at or now) + r.last_count
    if not r.ends or abs(ends - r.ends) > HB_RESYNC then r.ends = ends end
    local left = max(0, r.ends - now)
    local id, p = tostring(r.id), r.at
    local c = ring('hellbomb:' .. id, p[1], p[2], p[3], hb.r, left <= FLASH, 'blast')
    filling('hbgrow:' .. id, c, left, r.count_from or r.last_count)
  end

  local function hellbombs(now, Net)
    for _, r in ipairs(Net.hellbombs) do
      local hb = r.hb
      if hb.counted then
        if cfg.drills then counted(now, r, hb) end
      elseif cfg.hellbombs and (r.state == 1 or (r.state == 2 and r.went and now - r.went <= FLASH)) then
        local p, worn = Zones.hellbomb_at(r, Net)
        if p then
          -- (the game's counts tick about every 0.107 s and are read every 0.1 s: as they came, the filling circle
          -- moved 20 cm at a time. So when they say it goes off is kept from the first reading and moved only for a
          -- reading over HB_RESYNC s from it, and the fill never backs up. A count of 0 while it's armed says nothing,
          -- as arming hands over to the fuse. The fill's whole time is the first reading: a portable's 12 s, a mission
          -- hellbomb's 15 s went off with a fill made for 12)
          local counts = (r.arm or 0) > 0 and r.arm + HB_FUSE or (r.fuse or HB_FUSE)
          if r.fill_at ~= r.armed_at then r.fill_at, r.ends, r.left, r.first = r.armed_at, nil, nil, nil end
          if counts > 0 then
            local ends = (r.read_at or now) + counts
            if not r.ends or abs(ends - r.ends) > HB_RESYNC then r.ends = ends end
            r.first = r.first or max(counts, HB_ARM + HB_FUSE)
          end
          local left = r.ends and max(0, r.ends - now) or HB_ARM + HB_FUSE
          if r.ends then r.left = min(r.left or left, left) end
          local flash = r.state == 2 or (left <= FLASH and now - (r.armed_at or now) > 1)
          local id = tostring(r.id)
          local c = ring('hellbomb:' .. id, p[1], p[2], p[3], hb.r, flash, 'blast', nil, nil, hb.outer)
          c.moving = worn
          local g = filling('hbgrow:' .. id, c, r.state == 2 and 0 or r.left or left, r.first or left)
          if g then g.moving = worn end
          if hb.outer then
            local o = ring('hbreach:' .. id, p[1], p[2], p[3], hb.outer, flash, 'blast')
            o.outline, o.moving = true, worn
          end
        end
      end
    end
  end

  -- (1.2.6 build 2) the GATER oil rig's self-destruct (Mission.rigs: once the shuttle has lifted its tank): its 30 m
  -- circle filling to the blast, due about 10 s after the lift, flashing in its last FLASH s; gone with the rig
  local function rigs(now)
    for _, r in ipairs(Mission.rigs) do
      local left = max(0, r.ends - now)
      local id = tostring(r.id)
      local c = ring('rig:' .. id, r[1], r[2], r[3], r.r, left <= FLASH, 'blast')
      filling('riggrow:' .. id, c, left, r.total)
    end
  end

  function Zones.reset()
    Zones.last = {}
  end

  function Zones.build(now, Net, Track, cfg, towers_only)
    out, me = {}, Net.me
    if not towers_only then
      -- (enemy rounds first, then the soonest landings: Paint draws in this order and runs out of units, if ever, at the
      -- end, so what's aimed at you is the last to go)
      Enemy.append(out, Net)
      if cfg.hellbombs or cfg.drills then hellbombs(now, Net) end   -- (a drill's row is its own: Mission blasts)
      if cfg.drills then rigs(now) end
      if cfg.shells then shells(Track, Net) end
      if cfg.mortars then mortars(Track) end
      if cfg.eagles then
        eagles(now, Net, Track)
        early(now, Net)                       -- (after: a ball its Eagle has just claimed draws none of its own)
      end
      if cfg.barrages then balls(now, Net, Track) end
    end
    if cfg.towers then
      -- The blast texture and decal pool are shared with the existing ground-radius warnings.
      -- Hub position covers sessions where the BTM network scan has no local player sample.
      me = cfg.tower_player or me
      for _, tower in ipairs(cfg.towers) do
        local p = tower.pos
        local zone = ring('tower:' .. tower.id, p[1], p[2], p[3], tower.r, false, 'blast')
        zone.outline, zone.tower, zone.depth = true, true, max(36, 1.6 * tower.r)
      end
    end
    if cfg.c4_zones then
      me = cfg.c4_player or cfg.tower_player or me
      for _, c4 in ipairs(cfg.c4_zones) do
        local p = c4.pos
        local outer = ring('c4:' .. c4.id, p[1], p[2], p[3], c4.r, false, 'blast', 24)
        outer.moving = true
        if cfg.c4_inner and c4.inner and c4.inner > 0 and c4.inner < 0.7 * c4.r then
          local inner = ring('c4core:' .. c4.id, p[1], p[2], p[3], c4.inner, false, 'blast', 24, nil, c4.r)
          inner.inside, inner.is_core, inner.moving = outer.inside, true, true
        end
      end
    end
    if cfg.silo_zones then
      me = cfg.silo_player or cfg.c4_player or cfg.tower_player or me
      for _, s in ipairs(cfg.silo_zones) do
        local p = s.pos
        local outer = ring('silo:' .. s.id, p[1], p[2], p[3], s.r, s.flash == true, 'blast', 32)
        if s.far then outer.silo_lines = true end
        if cfg.silo_inner and s.inner and s.inner > 0 and s.inner < 0.7 * s.r then
          local inner = ring('silocore:' .. s.id, p[1], p[2], p[3], s.inner, s.flash == true, 'blast', 32, nil, s.r)
          inner.inside, inner.is_core = outer.inside, true
          if s.far then inner.silo_lines = true end
        end
      end
    end
    Zones.last = out
    return out
  end

  return Zones
end)()
-- ======== glow.lua
-- Glow: the paints a circle can wear beyond the decal's own, for both painters (Paint here, the weapons' two circles in
-- weapons.lua, which get this table as chef.Glow). HUD+'s paint first, Glow.huds: passed on the user's game, no trial.
-- Then F9's Circle paint (row `paint`, cfg.glow), Standard by default: material d75fc8097940714b, whose shader (read
-- from its disassembly: the merge's ledger, "Glow research") fades on surfaces that aren't facing up, so a tree trunk
-- stays clean, and can glow; on the user's game it never painted a Helldiver or an enemy:
--   1 Standard, HUD+'s paint (927f), as ever; 2-5 the glow paint, faint, soft, medium and strong (INTENSITY). 1.2.0
--   dropped the old 2, this paint with no glow, and made the soft and strong of the test builds 3 and 5.
-- Its whole recipe is in Glow.dress: every value, as the material's own are a black base and a blue glow at 100. The
-- glow's the picture's red x emissive_color, and red's r is white's, so it has to go with the picture (Glow.tint): one
-- white glow would keep a red circle reading white. The enemy pictures' rim, separator and fill can't be split in
-- there, and they're a warning: red, all of them.
-- A new shader on a decal could end the game after the frame, past any pcall, so it goes by a trial, the table
-- 'glowtest' on disk (state: nil, 'trying', 'ok', 'crashed'):
--   * 'trying' is on disk before the first swap: no breadcrumb, no swap;
--   * one decal first (G.trial), until it's been shown NEED s within NEAR m, where the game draws one (Glow.seen); then
--     every new circle (G.passed);
--   * the breadcrumb stays until the mission that dressed the first circle ends cleanly (a new world, a clean quit,
--     Chef stopping the mod): then 'ok', and every circle from then on, each launch. A trial not finished by then
--     clears, as it's no crash, and the next circle tries again;
--   * a launch that finds 'trying' never came back from it: 'crashed', HUD+'s paint, one line, one note;
--   * the row back at 1 clears 'crashed' and a trial: what ended the game may have been something else, and a later
--     pick starts afresh. 'ok' stays.
-- The decal on trial may go, or sit parked under others: GONE s unseen, the next circle takes its place, the clock
-- going on. Not loaded on a mission: HUD+'s paint, one line. A call that fails: HUD+'s paint for that mission.
-- A row's change reaches the next circle drawn. A decal's paint can't be taken off again with any call that's been
-- tried, so one that no longer fits (Glow.fits) goes, and a new one takes its place: both painters, when they bring a
-- decal out of its pool. Never the paint along the arc: it keeps the decal's own, as it does from HUD+'s.
local Glow = chef.Glow or (function()
  local Glow = {}
  local ID, HUDS, NEED, NEAR, GONE = 'd75fc8097940714b', '927f068f06c591fe', 2, 85, 1
  local INTENSITY = { [2] = 1.5, [3] = 3, [4] = 6, [5] = 12 }  -- (emissive_intensity, by the row)
  Glow.reds = {}                                     -- (the pictures that glow red; the weapons add their plain ring)
  for name, hex in pairs(DECAL) do
    if type(hex) == 'string' and (name:find('_red$') or name:find('^enemy_')) then Glow.reds[hex] = true end
  end
  if DS2_AT then
    for _, k in ipairs({ 's1_outer', 's1_inner', 's3_outer', 's3_fill', 's4_outer', 's4_inner', 'fill', 'dash' }) do
      if DS2_AT[k] and DS2_AT[k].red then Glow.reds[DS2_AT[k].red] = true end
    end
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
      U.log('paint: glow paint held on one circle for %d s: every circle from now on', NEED)
    end
  end

  function Glow.trial() return G.trial end

  return Glow
end)()
weapon_chef.Glow = Glow
-- ======== paint.lua
-- Paint: the zones drawn on the ground with the game's decal unit. The decal paints along its local Y axis onto
-- whatever lies in its box, so every decal is turned the way HUD+ 0.2.8 and the game's own copies are: Y straight down
-- (-90 degrees about X), then its yaw about the vertical; and scaled (length, depth, width), 1 m a unit. (0.9.0 left it
-- unturned: it painted sideways along world Y, and each ring picture smeared into two long stripes.)
-- F9's Circle style:
--   1 filled circles: a ring zone is one decal (2r, depth, 2r) with a see-through filled circle and a solid rim (`look`
--     'blast': HUD+'s picture, the explosions' and barrages'; 'area': a fainter one, the smokes'), red while you stand
--     inside it ("bolder"); a 'box' is one decal with a see-through fill; an `outline` ring (a reach ring) keeps the
--     ring picture;
--   2 outline rings: rings with the ring pictures (red inside); no fills;
--   3 dashes (probe 0.3's look): a ring is 12-48 dashes about 2.2 m apart, each 0.6 of its share long,
--     max(0.35, 0.035 r) wide, twice that while you stand inside; no fills.
-- Strips, capsules and arrowheads are always dashes: every 2.2 m round a strip's four edges; a capsule's two sides and
-- two half rings; a head's two strokes. A zone's own `style` ('disc' or 'dash') wins over F9's (the size check).
-- Enemy circles (`enemy`) with F9's hazard rim have pictures of their own: enemy_disc with filled circles, enemy_ring
-- in the other styles, enemy_disc_red while you stand inside; a zone whose pictures aren't loaded is left to Markers'
-- striped line outline (`enemy_lines`), never a friendly picture. With 'Regular white' they paint as any circle, a dash
-- you stand in with dash_red. A filling circle (`grow`) is a picture or nothing.
-- This addon's pictures and the turn are checked once a world: without either, everything is dashes (and unturned
-- ones, without the turn: scaled (length, width, depth)).
-- Depth: the box is centred on the zone's height: max(24, 1.2 r) for a ring (24 m reaches ground 12 m above or below),
-- max(24, 0.4 x its longest reach) for the rest; a zone can ask for more (`depth`: a shell's ground is a guess).
-- Paints: Glow's, by F9's row, from the next circle; HUD+'s (F9's row, from the next mission) where the mission has it
-- loaded, else the decal's own material (Glow has the details). Alpha: ALPHA at rest, 1 while landing, on the decal's
-- own material only, which ignores it: what shows is in the pictures. It's why F9's Ring opacity went: it did nothing
-- on any.
-- Units are pooled, at most 400 in all: a zone that goes parks its decals 5 km down, a new one takes parked ones first,
-- and one wearing what a new circle wouldn't is replaced (Glow.fits). A zone that hasn't changed (same key, within
-- 0.4 m, or 5 cm for one riding on someone: `moving`; same size, look, flash and alpha) gets no calls. Chef removes
-- spawned units at a world change, so Paint.reset() forgets them all without touching one.
-- Dashes in a busy fight (1.2.4; the 1.2.3 audit's item 5): a 380 barrage alone is about 174 dashes, and at the cap a
-- new circle got some of its dashes or none. So with BUSY of the 400 in use, a circle not up yet is an outline ring
-- instead, one decal, for as long as it lasts (rec.busy); circles already up as dashes stay dashes, and strips,
-- capsules and arrowheads, which have no picture, keep the room that's left. Said once a mission. Without the pictures
-- there's no outline to turn to: dashes as far as the cap goes, as before.
local Paint = (function()
  local Paint = {}
  local sqrt, floor, max, min, abs = math.sqrt, math.floor, math.max, math.min, math.abs
  local pi, cos, sin, atan2 = math.pi, math.cos, math.sin, math.atan2
  local CAP, PARK_Z, STEP, SAME, MOVING, HEAD = 400, -5000, 2.2, 0.4, 0.05, 4
  local BUSY = 300                         -- (decals in use from which a new circle in Dashes is an outline ring)
  local ALPHA = 0.85                       -- (at rest: the header's Alpha)
  local K = 0.70710678118654752            -- (-K, 0, 0, K): the turn over, -90 degrees about X
  local PICTURES = { 'ring_white', 'ring_red', 'disc_white', 'disc_red', 'area_white', 'area_red', 'fill_white',
                     'fill_red' }
  -- tilt: how the turn over is made ('elements', 'multiply'), false if it can't be, nil not tried yet
  local drawn, parked, owned, white, pics, tilt = {}, {}, 0, nil, nil, nil
  local dash_red
  local hazard_red
  local hazards
  local last_draw = 0
  local busy_said = false

  -- (engine values are made where they're used: they last one frame)
  local function vec(x, y, z) return chef.call('Vector3', x, y, z) end
  local function yaw_only(a)
    local up = vec(0, 0, 1)
    if up == nil then return nil end
    local q = chef.call('Quaternion.axis_angle', up, a)
    if q == nil then q = chef.call('Quaternion', up, a) end
    return q
  end
  -- turned over, then by a about the vertical: q_yaw * q_over (HUD+'s formula), from its elements or by multiplying
  local function turn(a)
    if tilt == false then return yaw_only(a) end
    local s, c = sin(a / 2), cos(a / 2)
    if tilt ~= 'multiply' then
      local q = chef.call('Quaternion.from_elements', -c * K, -s * K, s * K, c * K)
      if q ~= nil then
        if tilt == nil then
          tilt = 'elements'
          U.once('tilt', 'paint: decals turned over with Quaternion.from_elements')
        end
        return q
      end
    end
    local up, xa = vec(0, 0, 1), vec(1, 0, 0)
    local qy = up ~= nil and chef.call('Quaternion.axis_angle', up, a) or nil
    local qo = xa ~= nil and chef.call('Quaternion.axis_angle', xa, -pi / 2) or nil
    local q = qy ~= nil and qo ~= nil and chef.call('Quaternion.multiply', qy, qo) or nil
    if q ~= nil then
      if tilt == nil then
        tilt = 'multiply'
        U.once('tilt', 'paint: decals turned over with Quaternion.multiply')
      end
      return q
    end
    tilt = false
    U.once('notilt', 'paint: no way to turn the decals over: everything is dashes, unturned')
    return yaw_only(a)
  end

  -- A new decal's paint, once, the first time it's dressed: the glow row's where Glow gives it (not unturned: its fade
  -- reads which way the box faces), else HUD+'s where the mission has it, else the decal's own. d.huds: it wears one of
  -- the first two, which go by their pictures alone; d.glow: the row it was dressed at; d.dead: Glow took it away.
  local function huds(d, m, tex)
    d.huds = false
    if tilt and Glow.claim(d) then
      local m2 = Glow.dress(d.u, tex)
      if m2 then
        d.huds, d.tex, d.glow = true, tex, Glow.want()
        return m2
      end
      if not chef.unit_alive(d.u) then
        d.dead = true
        return nil
      end
    end
    if not (cfg.huds_paint and tilt and Glow.huds_ok()) then return m end
    local m2, mat = Glow.huds(d.u, m)
    if m2 == false then return m end
    if mat == nil then return nil end
    d.huds, d.tex = true, nil
    return m2
  end

  -- a unit's look: picture tex at alpha a (each unit has its own material)
  local function dress(d, tex, a)
    local nm = chef.call('Unit.num_meshes', d.u)
    local m = type(nm) == 'number' and nm >= 1 and chef.call('Unit.mesh', d.u, 1) or nil
    if m ~= nil and d.huds == nil then m = huds(d, m, tex) end
    local mat = m ~= nil and chef.call('Mesh.material', m, 1) or nil
    if mat == nil then return end
    if d.tex ~= tex then
      local id = chef.call('IdString64.from_hex', tex)
      if id ~= nil then
        chef.call('Material.set_texture', mat, DECAL.color, id)
        if d.glow then Glow.tint(mat, tex) end
        d.tex = tex
      end
    end
    if d.a ~= a then
      if not d.huds then chef.call('Material.set_scalar', mat, DECAL.alpha, a) end
      d.a = a
    end
    chef.call('Mesh.refresh_instance_hash', m)
  end

  local function park(d)
    -- (gone with its world or the game's clean-up: forgotten, or the 400 cap slowly shrinks)
    if not chef.unit_alive(d.u) then
      owned = owned - 1
      return
    end
    local p = vec(0, 0, PARK_Z)
    if p ~= nil then chef.call('Unit.set_local_position', d.u, 1, p) end
    d.x = nil
    parked[#parked + 1] = d
  end
  local function take(x, y, z, want_w)
    while #parked > 0 do
      local d = table.remove(parked)
      local alive = chef.unit_alive(d.u)
      if alive and Glow.fits(d) and (not want_w or not d.last_w or math.abs(d.last_w - want_w) <= 2) then return d end
      owned = owned - 1
      if alive then
        chef.despawn(d.u)                                    -- (one a frame: a new decal, dressed as it should be)
        break
      end
    end
    if owned >= CAP then return nil end
    local u, err = chef.spawn(DECAL.unit, x, y, z)
    if not u then
      U.once('spawn', 'paint: the decal unit %s did not spawn: %s', DECAL.unit, tostring(err))
      return nil
    end
    owned = owned + 1
    return { u = u }
  end

  -- how a zone is drawn in this style: 'disc', 'ring' or 'fill' (one picture), 'dash', or nil (not at all)
  local function look_of(z, cfg)
    if z.enemy then z.enemy_lines = nil end
    if z.enemy and cfg.enemy_appearance ~= 2 and not z.grow then
      z.enemy_lines = not (hazards and tilt)
      if z.enemy_lines then
        U.once('hazards', 'paint: enemy hazard pictures unavailable: line outlines')
        return nil
      end
      return cfg.style == 1 and 'disc' or 'ring'
    end
    local style = z.style or (cfg.style == 2 and 'ring' or cfg.style == 3 and 'dash' or 'disc')
    local can = pics and tilt
    if z.enemy and not can then z.enemy_lines = true; return nil end
    if z.grow and not can then return nil end    -- (dashes in a filling circle: dozens of pieces a frame for nothing)
    if z.shape == 'box' then return can and 'fill' or nil end
    if z.shape ~= 'ring' or not can then return 'dash' end
    if z.outline and style == 'disc' then return 'ring' end   -- (a reach ring round another circle)
    return style
  end
  -- A ring that would be dashes: an outline ring instead? (the header's busy fight; rec: what's drawn of it, if
  -- anything)
  local function busy_ring(rec)
    if rec and rec.look == 'dash' then return false end
    if rec and rec.busy then return true end
    local live = owned - #parked
    if live < BUSY then return false end
    if not busy_said then
      busy_said = true
      U.log('paint: %d of the %d decals in use: new circles in Dashes are drawn as outlines while it stays this busy',
        live, CAP)
    end
    return true
  end
  local function texture(look, z, bold, cfg)
    local T = chef.assets and chef.assets.tex
    local rs = cfg.ring_style or 1
    local th = cfg.theme or 1
    local pk = bold and 'red' or th
    if z.enemy and cfg.enemy_appearance ~= 2 then
      if bold and hazard_red then return DECAL.enemy_disc_red end
      if rs == 3 then return DECAL.enemy_ring end
      return look == 'disc' and DECAL.enemy_disc or DECAL.enemy_ring
    end
    if look == 'dash' then
      if z.enemy and cfg.enemy_appearance == 2 and bold then return dash_red and DECAL.dash_red or DECAL.fill_red end
      if T and T.dash and T.dash[pk] then return T.dash[pk] end
      return bold and (T and T.enemy_dash_red or DECAL.dash_red) or DECAL.white
    end
    if T then
      if z.look == 'area' then return T.area_smoke end
      if look == 'fill' then return T.fill[pk] end
      if z.grow then
        return (rs == 3) and T.s4_inner[pk] or T.s3_fill[pk]
      end
      if z.is_core then
        if rs == 1 then return T.s1_inner[pk]
        else return T.s4_inner[pk] end
      end
      if rs == 1 then return T.s1_outer[pk]
      elseif rs == 2 then return T.s3_outer[pk]
      else return T.s4_outer[pk] end
    end
    local name = look == 'disc' and (z.look == 'area' and 'area' or 'disc') or look
    return DECAL[name .. (bold and '_red' or '_white')]
  end

  -- a zone's decals: { x, y, yaw, length, width } each, and their depth
  local function decals(z, bold, pic)
    local x, y = z.x, z.y
    if pic then
      if z.shape == 'box' then
        local dx, dy, mid = z.dir[1], z.dir[2], (z.ahead - z.behind) / 2
        return { { x + mid * dx, y + mid * dy, atan2(dy, dx), z.ahead + z.behind, 2 * z.half } },
               z.depth or max(24, 0.4 * max(z.ahead, z.behind, z.half))
      end
      return { { x, y, 0, 2 * z.r, 2 * z.r } }, z.depth or max(24, 1.2 * z.r)
    end
    local out, wide = {}, bold and 2 or 1
    local w = 0.45
    local function add(px, py, yaw, len) out[#out + 1] = { px, py, yaw, len, w } end
    local function line(x1, y1, x2, y2)
      local dx, dy = x2 - x1, y2 - y1
      local l = sqrt(dx * dx + dy * dy)
      if l < 0.01 then return end
      local n, yaw = max(1, floor(l / STEP + 0.5)), atan2(dy, dx)
      for k = 1, n do
        local f = (k - 0.5) / n
        add(x1 + dx * f, y1 + dy * f, yaw, 0.6 * l / n)
      end
    end
    local function half_ring(cx, cy, r, from)
      local n = max(6, min(24, floor(pi * r / STEP)))
      for k = 1, n do
        local a = from + (k - 0.5) / n * pi
        add(cx + r * cos(a), cy + r * sin(a), a + pi / 2, 0.6 * pi * r / n)
      end
    end
    if z.shape == 'ring' then
      local r = z.r
      local n = max(12, min(48, floor(2 * pi * r / STEP)))
      w = max(0.35, 0.035 * r) * wide
      for k = 1, n do
        local a = (k - 1) / n * 2 * pi
        add(x + r * cos(a), y + r * sin(a), a + pi / 2, 0.6 * 2 * pi * r / n)
      end
      return out, z.depth or max(24, 1.2 * r)
    end
    local dx, dy = z.dir[1], z.dir[2]
    local function at(along, cross) return x + along * dx - cross * dy, y + along * dy + cross * dx end
    local ahead, behind, half = z.ahead or 0, z.behind or 0, z.half or 0
    local depth = z.depth or max(24, 0.4 * max(ahead, behind, half))
    if z.shape == 'strip' then
      w = max(0.35, 0.035 * half) * wide
      local ax, ay = at(-behind, -half)
      local bx, by = at(ahead, -half)
      local cx, cy = at(ahead, half)
      local ex, ey = at(-behind, half)
      line(ax, ay, bx, by)
      line(bx, by, cx, cy)
      line(cx, cy, ex, ey)
      line(ex, ey, ax, ay)
    elseif z.shape == 'capsule' then
      w = max(0.35, 0.035 * half) * wide
      local ax, ay = at(0, -half)
      local bx, by = at(ahead, -half)
      local cx, cy = at(ahead, half)
      local ex, ey = at(0, half)
      line(ax, ay, bx, by)
      line(ex, ey, cx, cy)
      local base = atan2(dy, dx)
      local tx, ty = at(ahead, 0)
      half_ring(x, y, half, base + pi / 2)                  -- round the back of the ball
      half_ring(tx, ty, half, base - pi / 2)                -- round the far end
    elseif z.shape == 'head' then
      local tx, ty = at(ahead, 0)
      local back = atan2(-dy, -dx)
      for _, side in ipairs({ 1, -1 }) do
        local a = back + side * pi / 6
        add(tx + HEAD / 2 * cos(a), ty + HEAD / 2 * sin(a), a, HEAD)
      end
    end
    return out, depth
  end

  local function place(z, rec, a, bold, look, tex)
    local list, depth = decals(z, bold, look ~= 'dash')
    local over, units = tilt ~= false, rec.units
    for i = 1, #list do
      local s, d = list[i], units[i]
      while d and not chef.unit_alive(d.u) do                -- (gone: forgotten, as park does; never moved)
        owned = owned - 1
        table.remove(units, i)
        d = units[i]
      end
      if not d then
        d = take(s[1], s[2], z.z, s[4])
        if not d then break end                              -- (at the cap: the rest of this zone waits for units)
        units[i] = d
      end
      d.last_w = s[4]
      local p, q = vec(s[1], s[2], z.z), turn(s[3])
      local sc = over and vec(s[4], depth, s[5]) or vec(s[4], s[5], depth)
      if p ~= nil then chef.call('Unit.set_local_position', d.u, 1, p) end
      if q ~= nil then chef.call('Unit.set_local_rotation', d.u, 1, q) end
      if sc ~= nil then chef.call('Unit.set_local_scale', d.u, 1, sc) end
      if d.tex ~= tex or d.a ~= a then dress(d, tex, a) end
      d.x, d.y, d.z = s[1], s[2], z.z                        -- (where it is, for Glow.seen; nil: parked)
      if d.dead then
        owned = owned - 1
        table.remove(units, i)
      end
    end
    for i = #units, #list + 1, -1 do park(table.remove(units)) end
    rec.partial = #units < #list
    rec.shape, rec.x, rec.y, rec.z, rec.r = z.shape, z.x, z.y, z.z, z.r
    rec.ahead, rec.behind, rec.half, rec.flash, rec.a = z.ahead, z.behind, z.half, z.flash, a
    rec.bold, rec.tex, rec.depth, rec.look = bold, tex, z.depth, look
    rec.dir = z.dir and { z.dir[1], z.dir[2] } or nil
  end

  local function near(p, q, within) return abs((p or 0) - (q or 0)) < (within or 0.05) end
  local function same(rec, z, a, bold, look, tex)
    if rec.shape ~= z.shape or rec.bold ~= bold or rec.tex ~= tex or rec.look ~= look or rec.flash ~= z.flash
      or rec.a ~= a then
      return false
    end
    if rec.partial and (#parked > 0 or owned < CAP) then return false end
    if z.tower then
      for _, d in ipairs(rec.units) do
        if not chef.unit_alive(d.u) then return false end
      end
    end
    if abs(rec.x - z.x) + abs(rec.y - z.y) + abs(rec.z - z.z) >= (z.moving and MOVING or SAME) then return false end
    -- (a filling circle every frame: 5 cm at a time, an enemy mortar's 7 s fill showed as 16 steps a second)
    if not (near(rec.r, z.r, z.grow and 0.005) and near(rec.ahead, z.ahead) and near(rec.behind, z.behind)
      and near(rec.half, z.half)
      and near(rec.depth, z.depth)) then
      return false
    end
    local p, q = rec.dir, z.dir
    if q and (not p or abs(p[1] - q[1]) + abs(p[2] - q[2]) > 0.002) then return false end
    return true
  end

  local function drop(key)
    local rec = drawn[key]
    if rec then
      for _, d in ipairs(rec.units) do park(d) end
      drawn[key] = nil
    end
  end

  function Paint.reset()
    drawn, parked, owned, white, pics, tilt = {}, {}, 0, nil, nil, nil
    hazards, hazard_red, dash_red, busy_said = nil, nil, nil, false
  end

  function Paint.stats()
    return { live = owned - #parked, pooled = #parked }
  end

  function Paint.draw(now, zones, cfg)
    if white == nil then
      local tex = chef.call('IdString64.from_hex', DECAL.white)
      white = tex ~= nil and chef.call('Application.can_get', 'texture', tex) == true
      if not white then
        U.once('white', 'paint: the white picture %s is not loaded: plain dashes unavailable', DECAL.white)
      end
    end
    if pics == nil then
      pics = true
      for _, name in ipairs(PICTURES) do
        local id = chef.call('IdString64.from_hex', DECAL[name])
        if not (id ~= nil and chef.call('Application.can_get', 'texture', id) == true) then pics = false end
      end
      U.once('pics', "paint: this addon's pictures are %s", pics and 'loaded' or 'not loaded: everything is dashes')
    end
    if hazards == nil then
      hazards = true
      for _, name in ipairs({ 'enemy_disc', 'enemy_ring' }) do
        local id = chef.call('IdString64.from_hex', DECAL[name])
        if not (id and chef.call('Application.can_get', 'texture', id) == true) then hazards = false end
      end
    end
    if dash_red == nil then
      local id = chef.call('IdString64.from_hex', DECAL.dash_red)
      dash_red = id ~= nil and chef.call('Application.can_get', 'texture', id) == true
    end
    if hazard_red == nil then
      local id = chef.call('IdString64.from_hex', DECAL.enemy_disc_red)
      hazard_red = id ~= nil and chef.call('Application.can_get', 'texture', id) == true
    end
    if tilt == nil then turn(0) end
    local want = {}
    for i = 1, #zones do want[zones[i].key] = true end
    for key in pairs(drawn) do if not want[key] then drop(key) end end
    for i = 1, #zones do
      local z = zones[i]
      local look = look_of(z, cfg)
      if look == 'dash' and not white then look = nil end
      local rec = drawn[z.key]
      local busy = look == 'dash' and z.shape == 'ring' and pics and tilt and busy_ring(rec) or false
      if busy then look = 'ring' end
      if look then
        local a, bold = z.flash and 1 or ALPHA, z.inside and cfg.inside or false
        local tex = texture(look, z, bold, cfg)
        if not rec then
          rec = { units = {} }
          drawn[z.key] = rec
        end
        rec.busy = busy
        if rec.shape == nil or not same(rec, z, a, bold, look, tex) then place(z, rec, a, bold, look, tex) end
        if z.enemy and (#rec.units == 0 or rec.partial) then z.enemy_lines = true end
        -- Gentle orbital rotation on circular decals for Style 1 (① 全息双环) & Style 3 (④ 锐角双棱)
        if z.shape == 'ring' and look ~= 'dash' and not z.enemy and z.look ~= 'area' and tilt ~= false then
          local rs = cfg.ring_style or 1
          local d0 = rec.units and rec.units[1]
          if d0 and chef.unit_alive(d0.u) then
            local yaw
            if rs == 1 and not z.grow and not z.is_core then yaw = now * 0.45
            elseif rs == 3 then yaw = (z.grow or z.is_core) and (now * 0.55) or (-now * 0.38) end
            if yaw then
              local q = turn(yaw)
              if q ~= nil then chef.call('Unit.set_local_rotation', d0.u, 1, q) end
            end
          end
        end
      else
        drop(z.key)                                          -- (not drawn in this style)
      end
    end
    -- (the decal on trial, if it's one of these and out)
    local t = Glow.trial()
    if t and t.x then
      local c = chef.camera()
      if c then Glow.seen(t, sqrt((t.x - c.x) ^ 2 + (t.y - c.y) ^ 2 + (t.z - c.z) ^ 2), now - last_draw, now) end
    end
    last_draw = now
  end

  return Paint
end)()
-- ======== markers.lua
-- Markers: what's drawn in world lines, not paint: the beacons of F9's Beacon rows, on the zones marked `beam`, and the
-- striped outline of an enemy circle whose hazard pictures aren't loaded (`enemy_lines`, which Paint sets). All of it
-- is depth-tested, and every engine value is made in the frame that draws it.
-- The budget: at most 64 markers a frame, enemy outlines first, as beacons are decoration. Lines a marker: an outline
-- 24; a beacon by its style: Plain 1, Column 9, Capped 17, Slim 5, Slim capped 13.
-- What the engine shows of a mod's lines with nothing dispatched isn't known, so every way out (nothing to draw,
-- switched off, out of a mission) sends one see-through line of no length: a harmless precaution.
-- Beacons are off by default since Test9: every pole stands on the beacon's height, not the ground under its shell, so
-- uphill it's buried and downhill it hangs; the filling circle (Zones) needs neither. F9 keeps them, the cap at the
-- top: it fell on that height too.
local Markers = (function()
  local Markers = {}
  local drawn = false
  local finite = U.finite
  local function valid(z)
    return finite(z.x) and finite(z.y) and finite(z.z) and finite(z.r) and z.r > 0 and z.r <= 100
  end
  local function height(cfg)
    local h = cfg.beam_height
    if not finite(h) then h = 10 end
    return math.max(6, math.min(24, h))
  end
  local function beacon(z, h, col, cfg)
    local bottom, top = z.z - 20, z.z + h + 0.15
    -- The centre stem and its grounding tail, in every style. Opaque terrain hides the tail: it's no exact ground.
    chef.line(z.x, z.y, bottom, z.x, z.y, top, col)
    local style = cfg.beam_style
    local slim = style == 4 or style == 5
    if style ~= 2 and style ~= 3 and not slim then return end
    -- Column and Capped: eight stems round the centre; the slim ones: four, much closer.
    local stems, radius = slim and 4 or 8, slim and 0.025 or 0.12
    for i = 0, stems - 1 do
      local a = i * math.pi / (slim and 2 or 4)
      local x, y = z.x + radius * math.cos(a), z.y + radius * math.sin(a)
      chef.line(x, y, bottom, x, y, top, col)
    end
    if style == 3 or style == 5 then
      local cap_radius = slim and 0.25 or 0.45
      for i = 0, 7 do
        local a, b = i * math.pi / 4, (i + 1) * math.pi / 4
        chef.line(z.x + cap_radius * math.cos(a), z.y + cap_radius * math.sin(a), top,
          z.x + cap_radius * math.cos(b), z.y + cap_radius * math.sin(b), top, col)
      end
    end
  end
  function Markers.clear()
    if drawn and type(chef.line) == 'function' then
      local c = chef.color(0, 0, 0, 0)
      if c then chef.line(0, 0, 0, 0, 0, 0, c) end
    end
    drawn = false
  end
  function Markers.draw(zones, cfg)
    if type(chef.line) ~= 'function' then
      Markers.clear()
      return
    end
    local white, red, amber, beam_red, silo_col, silo_grow
    local count = 0
    -- Enemy fallback warnings take the shared slots before decorative beacon geometry.
    for _, z in ipairs(zones) do
      if count >= 64 then break end
      if valid(z) and z.enemy_lines and cfg.enemy then
        red = red or chef.color(255, 48, 36, 255)
        amber = amber or chef.color(255, 184, 68, 220)
        local col = (z.inside or z.flash or not z.grow) and red or amber
        for i = 0, 23 do
          local a, b = i * math.pi / 12, (i + 1) * math.pi / 12
          chef.line(z.x + z.r * math.cos(a), z.y + z.r * math.sin(a), z.z + 0.12,
            z.x + z.r * math.cos(b), z.y + z.r * math.sin(b), z.z + 0.12, col)
        end
        count = count + 1
      elseif valid(z) and z.silo_lines then
        red = red or chef.color(255, 48, 36, 255)
        if not silo_col or silo_th ~= (cfg.theme or 1) then
          silo_th = (cfg.theme or 1)
          local th = cfg.theme or 1
          local pal = chef.assets and chef.assets.palettes and chef.assets.palettes[th]
          local r, g, b = 234, 240, 248
          if pal and pal.p then
            r, g, b = pal.p[1], pal.p[2], pal.p[3]
          elseif th == 2 then r, g, b = 88, 214, 255
          elseif th == 3 then r, g, b = 248, 202, 72
          elseif th == 4 then r, g, b = 82, 250, 138
          elseif th == 5 then r, g, b = 255, 96, 176 end
          silo_col = chef.color(210, r, g, b)
          silo_grow = chef.color(235, r, g, b)
        end
        local col = (z.inside or z.flash) and red or (z.grow and silo_grow or silo_col)
        if col then
          for i = 0, 31 do
            local a, b = i * math.pi / 16, (i + 1) * math.pi / 16
            chef.line(z.x + z.r * math.cos(a), z.y + z.r * math.sin(a), z.z + 0.12,
              z.x + z.r * math.cos(b), z.y + z.r * math.sin(b), z.z + 0.12, col)
          end
          count = count + 1
        end
      end
    end
    for _, z in ipairs(zones) do
      if count >= 64 then break end
      if valid(z) and z.beam and cfg.beams and cfg.shells then
        local col
        if cfg.beam_color == 2 then
          beam_red = beam_red or chef.color(255, 45, 30, 240)
          col = beam_red
        else
          white = white or chef.color(255, 255, 255, 240)
          col = white
        end
        if col then
          local h = height(cfg)
          beacon(z, h, col, cfg)
          count = count + 1
        end
      end
    end
    if count == 0 then Markers.clear() else drawn = true end
  end
  return Markers
end)()
-- ======== main.lua
-- main: the F9 menu, the log (Report) and the stratagem half's frame loop: the build check once, the guards, then the
-- parts in order. last.lua calls blast_update and blast_shutdown, each on its own guard.

------------------------------------------------------------------------------------------------ the F9 menu
-- Labels are short, as the menu cuts a long one; the README says what each row does. Gone in 1.2.0, each fixed as it
-- was: the standard paint's own toggle (on), the 500kg's stronger middle (on), the stratagem numbers (off).
-- Since 1.2.4 each row has a hint, the line Chef 1.5.1 shows under the row picked (Menu.HINT): only where Chef has
-- option_headings, as it checks a hint with a heading, so an older Chef gets the rows as they always were. Its compact
-- panel shows two lines of one, about 39 characters each, so they're short; the README has the rest.
-- (one local for all of it: the main chunk's locals are counted)
local Menu = { on = chef.has and chef.has('menu'), mark = { key = 'off', n = 0 },
               caps = type(chef.capabilities) == 'table' and chef.capabilities or {} }
Menu.HINT = {
  on = 'All stratagem, Hellbomb and enemy artillery circles at once.',
  barrages = "The beacon's circle for barrages, Precision, Gas, EMS and SEAF strikes.",
  shells = 'A circle where each barrage shell will hit, about 2 seconds before it lands.',
  eagles = "Where an Eagle's bombs will land, with an arrowhead for its direction.",
  mortars = "Where each Mortar Sentry round will land while it's firing.",
  hellbombs = 'A 25 m circle from arming to the blast. A worn one follows its wearer.',
  drills = 'A circle while a mission drill or an oil rig counts down to its blast.',
  enemy = 'Where each enemy mortar round and Barrager rocket will land.',
  enemy_appearance = 'Red and black reads as a warning. White looks like the other circles.',
  fill = 'A second circle grows to the edge as the impact nears. Not with Dashes.',
  inside = 'For stratagem and enemy circles. Weapon circles always turn red.',
  beams = 'A marker on 120mm, 380mm and Walking Barrage shells. Needs Orbital shells.',
  beam_style = 'How the impact beacons look, from a plain line to a capped column.',
  beam_color = 'The colour of the impact beacons.',
  beam_height = 'How tall the impact beacons stand, in metres.',
  paint = 'Standard never paints you or enemies. Glows show better in fog and at night.',
  style = 'Weapon circles, and any new circle in a big fight, stay outlines with Dashes.',
  debug = 'Writes far more to the logs. Turn it on only to report a problem.',
  mark = 'Press it when something looks wrong, then tell me the number it shows.',
}
if Menu.on and chef.title then
  chef.title('Blast & Trajectory Markers')
end
-- (1.2.6 build 2: F9 in sections, the user's ask; title: a section's heading over this row, open (fold = false), with
-- Chef's headings only (1.5; fold with its folds, 1.5.1). The order: weapons.lua's (PER.menu) and last.lua's)
function Menu.opt(id, spec, set, title)
  if Menu.caps.option_headings == true then
    spec.hint = Menu.HINT[id]
    if title then
      spec.heading = title
      if Menu.caps.option_folds == true then spec.fold = false end
    end
  end
  set(chef.option(id, spec))
  if chef.on_change then chef.on_change(id, set) end
end
function Menu.toggle(id, label, default, title)
  local d = default ~= false
  Menu.opt(id, { type = 'toggle', label = label, default = d }, function(v)
    if v == nil then v = d end
    cfg[id] = v == true
  end, title)
end
function Menu.strat()
  if not Menu.on then return end
  local opt, toggle = Menu.opt, Menu.toggle
  toggle('on', 'Stratagem and artillery circles', nil, 'Stratagems and artillery')
  toggle('barrages', 'Orbital strike areas')
  toggle('shells', 'Orbital shells: where each lands')
  toggle('eagles', 'Eagle strikes')
  toggle('mortars', 'Mortar sentries')
  toggle('hellbombs', 'Armed Hellbombs')
  toggle('drills', 'Mission blasts')
  toggle('enemy', 'Enemy mortars and Barragers')
  opt('enemy_appearance', { type = 'choice', label = 'Enemy circle look', choices = { 'Red and black', 'White' },
                            default = 1 },
    function(v) cfg.enemy_appearance = tonumber(v) == 2 and 2 or 1 end)
  toggle('beams', 'Impact beacons (120mm, 380mm, Walking Barrage)', false)
  opt('beam_style', { type = 'choice', label = 'Beacon style',
                      choices = { 'Plain', 'Column', 'Capped column', 'Slim column', 'Slim capped column' },
                      default = 5 },
    function(v)
      local n = tonumber(v)
      cfg.beam_style = (n == 2 or n == 3 or n == 4 or n == 5) and n or 1
    end)
  opt('beam_color', { type = 'choice', label = 'Beacon colour', choices = { 'White', 'Red' }, default = 1 },
    function(v) cfg.beam_color = tonumber(v) == 2 and 2 or 1 end)
  opt('beam_height', { type = 'slider', label = 'Beacon height (m)', min = 6, max = 24, step = 2, default = 10 },
    function(v)
      local h = tonumber(v)
      if not U.finite(h) then h = 10 end
      cfg.beam_height = math.max(6, math.min(24, h))
    end)
end
-- (Circle paint has an id of its own since 1.2.0, 'paint', as its choices changed: a test build's 'glow' value would
-- mean another strength now. Everyone starts at Standard)
function Menu.look()
  if not Menu.on then return end
  local opt, toggle = Menu.opt, Menu.toggle
  toggle('fill', 'Circles fill up as the impact nears', nil, 'Circle look')
  toggle('inside', "Circles turn red when you're inside")
  opt('paint', { type = 'choice', label = 'Circle paint',
                 choices = { 'Standard', 'Faint glow', 'Soft glow', 'Medium glow', 'Strong glow' }, default = 1 },
    Glow.set)
  opt('style', { type = 'choice', label = 'Circle style', choices = { 'Filled', 'Outline', 'Dashes' }, default = 1 },
    function(v) cfg.style = tonumber(v) or 1 end)
end
-- (controls: whether the weapons part made its Controls and logs rows, with that heading; if not, it goes here)
function Menu.tail(controls)
  if not Menu.on then return end
  Menu.toggle('debug', 'Debug log (for bug reports)', false, not controls and 'Controls and logs' or nil)
  -- (on a guard of its own: F9's rows are made as the mod loads, outside any part's guard, and what a Chef older than
  -- the one read here makes of this row isn't known. Without it the mod still loads, with no marker key)
  if not pcall(Menu.marker) then U.log('F9: the Log marker key could not be made on this Chef Shared Loader') end
end
-- The Log marker key (1.2.4), no key until the player picks one; each press: Menu.mark_step. With Chef 1.5's chef.bind
-- (bind_combos) it takes a combo or a controller button too: the row is made here first, as F9 shows it, with its hint,
-- and chef.bind reads that row, as Chef keeps a row as it was first made. Any other Chef: one plain key, key_pressed
-- (an older chef.bind isn't asked: what it does with a row made first isn't known)
function Menu.marker()
  local m = Menu.mark
  local spec = { type = 'key', label = 'Log marker key', default = 'off' }
  local bind = Menu.caps.bind_combos == true and type(chef.bind) == 'function'
  if bind then spec.combos, spec.pads = true, true end
  Menu.opt('mark', spec, function(v) m.key = type(v) == 'string' and v ~= '' and v or 'off' end)
  if bind then
    local ok, b = pcall(chef.bind, 'mark', 'off', 'Log marker key')
    if ok and type(b) == 'table' and type(b.pressed) == 'function' then m.bind = b end
  end
end

------------------------------------------------------------------------------------------------ the log
-- Always: the start (version, each mission, how it paints), a stratagem it doesn't know (its number, to report it) and
-- a summary at shutdown. With F9's Debug log on, the details (`debug:` lines): each beacon (its number, what it is,
-- where), and when an orbital one goes, how many orbital shells landed by it and how far off their rings were; each
-- orbital shell, the first SHELL_LINES a mission (its path, its ring and the height it was put on, how far off along
-- and across its flight); each Eagle's run and where its bombs landed against its beacon and flight (what the
-- footprint patterns are measured from; the Smoke Strike's too, drawn nothing yet); each mortar round (how early its
-- ring showed, how far from where it landed; a round from no Mortar Sentry is only noted); each hellbomb (armed,
-- dropped, gone off); every zone as it comes and goes. Enemy rounds log themselves (Enemy): in this file each one first
-- seen, its warning and where it ended and a census every 20 s; a gravity watchdog line is always written, and so is
-- the enemy line at shutdown, which counts every mission of the launch. Their flights, the `<kind> flight` and `<kind>
-- end` rows and the `sample` rows of the first rounds of each kind, go to blast_radius_flights.log, with Debug log on,
-- and never here: 800 rows a mission would push this file past the 1 MB Chef wipes at the next launch.
local Report = (function()
  local Report = {}
  local fmt, sqrt, atan2, deg, abs = string.format, math.sqrt, math.atan2, math.deg, math.abs
  local SHELL_LINES, STRAY_LINES = 60, 40
  local UNDRAWN_AFTER, UNDRAWN_NEAR = 8, 80   -- s (an Eagle's bombs are down 4-5 s after it's first read), m
  local t0, zone_seen, shell_lines, stray_lines = 0, {}, 0, 0
  local counts = { beacons = 0, eagles = 0, shells = 0, rounds = 0, by_num = {} }
  local function T(now) return now - t0 end
  local function name_of(n)
    local d = n ~= nil and STRAT[n]
    return d and d.name or 'unknown, nothing drawn'
  end
  -- (a known stratagem's line is a detail; an unknown one's is always written)
  local function said(known, f, ...) if known then U.debug(f, ...) else U.log(f, ...) end end

  local function beacons(now, Net)
    for _, b in ipairs(Net.balls) do
      if b.landed and b.at and not b.said then
        b.said = true
        local k = U.num(b.num)
        counts.beacons = counts.beacons + 1
        counts.by_num[k] = (counts.by_num[k] or 0) + 1
        said(b.num ~= nil and STRAT[b.num] ~= nil, '[%.1f] beacon #%s (%s) landed at (%.1f %.1f %.1f)', T(now), k,
          name_of(b.num), b.at[1], b.at[2], b.at[3])
      end
      if b.gone and b.said and not b.said_gone then
        b.said_gone = true
        local d = b.num ~= nil and STRAT[b.num]
        if not d or d.kind == 'barrage' or d.kind == 'walking' or d.kind == 'single' or d.kind == 'area' then
          local n, k = b.shells or 0, b.rings or 0
          said(d ~= nil and d ~= false, '[%.1f] beacon #%s (%s) gone after %.1f s, %d orbital shell%s landed by it%s',
            T(now), U.num(b.num), name_of(b.num), now - (b.landed_at or now), n, n == 1 and '' or 's',
            k > 0 and fmt(', rings on average %.1f m off and %.1f s ahead (worst %.1f m)', b.ring_off / k,
              b.ring_ahead / k, b.ring_worst) or '')
        end
      end
    end
  end

  -- one shell's line: its first, middle and last points, its ring, how far off along its flight (+: long) and across
  -- from where it landed (p: Track.landing)
  local function shell_line(now, it, off, p)
    local pts, h = it.pts, it.hit
    local a, z = pts[1], pts[#pts]
    local mid = a
    for _, q in ipairs(pts) do
      if abs(q[1] - (a[1] + z[1]) / 2) < abs(mid[1] - (a[1] + z[1]) / 2) then mid = q end
    end
    local dx, dy = p[1] - a[2], p[2] - a[3]
    local l = sqrt(dx * dx + dy * dy)
    if l < 1 then dx, dy, l = 1, 0, 1 end
    dx, dy = dx / l, dy / l
    local ex, ey = h[1] - p[1], h[2] - p[2]
    U.debug('[%.1f] shell of #%s: path (%.1f %.1f %.1f) at 0.00 s, (%.1f %.1f %.1f) at %.2f s, (%.1f %.1f %.1f) at '
      .. '%.2f s; ring (%.1f %.1f) on height %.1f, shown %.1f s ahead: %.1f m off (%.1f along its flight, %.1f '
      .. 'across); it landed %.2f s after it was shown, the clock had %.2f s left then', T(now),
      it.ball and U.num(it.ball.num) or '?', a[2], a[3], a[4], mid[2], mid[3], mid[4], mid[1] - a[1], z[2], z[3], z[4],
      z[1] - a[1], h[1], h[2], h[3], it.eta0, off, ex * dx + ey * dy, ey * dx - ex * dy, (it.done or now) - it.shown,
      h[4])
  end

  local function shells(now, Net, Track)
    for _, it in pairs(Track.items) do
      if it.kind == 'orbital' and it.done and not it.said then
        it.said = true
        counts.shells = counts.shells + 1
        local p = it.last
        local best, bd = nil, 40
        for _, b in ipairs(Net.balls) do
          if b.at then
            local d = sqrt((b.at[1] - p[1]) ^ 2 + (b.at[2] - p[2]) ^ 2)
            if d < bd then best, bd = b, d end
          end
        end
        if best then best.shells = (best.shells or 0) + 1 end
        if not it.ball and stray_lines < STRAY_LINES then
          stray_lines = stray_lines + 1
          local a, z = it.pts[1], it.pts[#it.pts]
          U.debug('[%.1f] orbital unit of no strike: (%.1f %.1f %.1f) to (%.1f %.1f %.1f) in %.2f s, %d points%s',
            T(now), a[2], a[3], a[4], z[2], z[3], z[4], z[1] - a[1], #it.pts,
            it.hit and fmt(', ring (%.1f %.1f %.1f)', it.hit[1], it.hit[2], it.hit[3]) or ', no ring')
        end
        if it.hit then
          local lx, ly, lz = Track.landing(it, it.hit[3])
          local off = sqrt((it.hit[1] - lx) ^ 2 + (it.hit[2] - ly) ^ 2)
          if best then
            best.rings, best.ring_off = (best.rings or 0) + 1, (best.ring_off or 0) + off
            best.ring_ahead, best.ring_worst = (best.ring_ahead or 0) + it.eta0, math.max(best.ring_worst or 0, off)
          end
          if cfg.debug and shell_lines < SHELL_LINES then
            shell_lines = shell_lines + 1
            shell_line(now, it, off, { lx, ly, lz })
            if shell_lines == SHELL_LINES then
              U.debug('[%.1f] %d shells logged: no more shell lines this mission', T(now), SHELL_LINES)
            end
          end
        end
      end
    end
  end

  local function eagles(now, Net, Track)
    for _, e in ipairs(Net.eagles) do
      if not e.said then
        e.said = true
        counts.eagles = counts.eagles + 1
        local known = Zones.shape_of(e) ~= nil
        said(known, '[%.1f] eagle %s #%s for (%.1f %.1f %.1f), flying %.0f deg%s', T(now), e.label, U.num(e.num),
          e.target[1], e.target[2], e.target[3], deg(atan2(e.dir[2], e.dir[1])),
          known and '' or ' (a type not in the data: nothing drawn)')
      end
      -- its bombs, once they're down: a drawn Eagle's own (when its footprint ends); one drawn nothing (the Smoke
      -- Strike, no footprint measured yet), UNDRAWN_AFTER s on, those landed within UNDRAWN_NEAR of its beacon that no
      -- other Eagle's footprint took
      local undrawn = Zones.shape_of(e) == false and now - (e.born or now) >= UNDRAWN_AFTER
      if (e.over or undrawn) and not e.said_end then
        e.said_end = true
        local d, parts = e.dir, {}
        for _, b in ipairs(Track.landed) do
          local dx, dy = b.x - e.target[1], b.y - e.target[2]
          if b.owner == e
            or (undrawn and not b.owner and b.t >= (e.born or 0) and dx * dx + dy * dy <= UNDRAWN_NEAR ^ 2) then
            parts[#parts + 1] = { dx * d[1] + dy * d[2], dy * d[1] - dx * d[2] }
          end
        end
        table.sort(parts, function(p, q) return p[1] < q[1] end)
        local txt = {}
        for i, p in ipairs(parts) do txt[i] = fmt('%.1f/%.1f', p[1], p[2]) end
        U.debug('[%.1f] eagle %s #%s%s: %d bomb%s landed, along/cross from the beacon (cross + = left): %s', T(now),
          e.label, U.num(e.num), undrawn and ' (nothing drawn)' or '', #parts, #parts == 1 and '' or 's',
          #txt > 0 and table.concat(txt, ' ') or 'none followed')
      end
    end
  end

  local function mortars(now, Track)
    for _, it in pairs(Track.items) do
      if it.kind == 'mortar' and it.done and not it.said then
        it.said = true
        local p, h = it.last, it.hit
        if not it.mortar then
          -- (first seen at no Mortar Sentry: a weapon's, as grenade launchers fire the same round)
          U.debug('[%.1f] a round from no Mortar Sentry landed at (%.1f %.1f %.1f): not drawn', T(now), p[1], p[2],
            p[3])
        else
          counts.rounds = counts.rounds + 1
          if h then
            U.debug('[%.1f] %s round: ring shown %.1f s ahead, %.1f m from where it landed (%.1f %.1f %.1f)', T(now),
              it.mortar.label, it.eta0, sqrt((h[1] - p[1]) ^ 2 + (h[2] - p[2]) ^ 2), p[1], p[2], p[3])
          else
            U.debug('[%.1f] %s round landed at (%.1f %.1f %.1f): no ring (its arc never settled)', T(now),
              it.mortar.label, p[1], p[2], p[3])
          end
        end
      end
    end
  end

  -- each hellbomb: armed (where, and on whom if worn), a worn one dropped, gone off (where, how long after arming). Not
  -- a drill (HELLBOMB's `counted`): what its state means isn't known, and the mission record (Mission) says its fields
  local function hellbomb(now, Net, r)
    local name = r.label .. ' ' .. tostring(r.id)
    local p, worn = Zones.hellbomb_at(r, Net)
    p = p or { 0, 0, 0 }
    if r.armed_at and not r.said_armed then
      r.said_armed = true
      U.debug('[%.1f] %s armed at (%.1f %.1f %.1f)%s', T(now), name, p[1], p[2], p[3],
        worn and fmt(', on %s: its circle follows them', r.peer == tostring(Net.me_peer) and 'you' or r.peer) or '')
    end
    if r.state == 1 and now >= (r.said_counts or 0) then
      r.said_counts = now + 1
      U.debug('[%.1f] %s counts: arm %s, fuse %s', T(now), name, U.num(r.arm), U.num(r.fuse))
    end
    if r.hb.worn and r.armed_at and r.moved_at and r.moved_at > r.armed_at and not r.said_moved then
      r.said_moved = true
      U.debug('[%.1f] %s dropped: its circle is where it lies, (%.1f %.1f %.1f)', T(now), name, p[1], p[2], p[3])
    end
    if r.went and not r.said_went then
      r.said_went = true
      U.debug('[%.1f] %s went off at (%.1f %.1f %.1f), %.1f s after it was armed', T(now), name, p[1], p[2], p[3],
        r.went - (r.armed_at or r.went))
    end
  end
  local function hellbombs(now, Net)
    for _, r in ipairs(Net.hellbombs) do
      if not r.hb.counted then hellbomb(now, Net, r) end
    end
  end

  local function zones_debug(now, zones)
    if not cfg.debug then
      zone_seen = {}
      return
    end
    local seen = {}
    for _, z in ipairs(zones) do
      seen[z.key] = true
      if not zone_seen[z.key] then
        U.debug('[%.1f] zone %s: %s at (%.1f %.1f %.1f), size %s', T(now), z.key, z.shape, z.x, z.y, z.z,
          U.num(z.r or z.half or z.ahead))
      end
    end
    for k in pairs(zone_seen) do if not seen[k] then U.debug('[%.1f] zone %s ended', T(now), k) end end
    zone_seen = seen
  end

  function Report.reset(now) t0, zone_seen, shell_lines, stray_lines = now, {}, 0, 0 end
  -- (the mission's time, as this log's lines give it: the Log marker key's line)
  function Report.T(now) return T(now) end

  function Report.step(now, Net, Track, zones)
    beacons(now, Net)
    shells(now, Net, Track)
    eagles(now, Net, Track)
    mortars(now, Track)
    hellbombs(now, Net)
    zones_debug(now, zones)
  end

  function Report.summary()
    local nums = {}
    for k, n in pairs(counts.by_num) do nums[#nums + 1] = '#' .. k .. ' x' .. n end
    table.sort(nums)
    local s = Paint.stats()
    U.log('shutdown: beacons %d (%s), Eagle runs %d, orbital shells %d, mortar rounds %d; decal units %d',
      counts.beacons, #nums > 0 and table.concat(nums, ', ') or 'none', counts.eagles, counts.shells, counts.rounds,
      s.live + s.pooled)
  end

  return Report
end)()

------------------------------------------------------------------------------------------------ the frame loop
-- "#N" over every landed beacon, while the F9 switch is on (the only text it shows)
local function numbers(Net)
  local c = chef.color(255, 255, 255, 255)                -- (an engine color lasts one frame)
  if not c then return end
  for _, b in ipairs(Net.balls) do
    if b.landed and not b.gone and b.at and b.num then
      local sx, sy = chef.world_to_screen(b.at[1], b.at[2], b.at[3] + 2)
      if sx then
        local s = '#' .. U.num(b.num)
        local w = chef.text_width and chef.text_width(s, 1.6) or 24
        chef.text(sx - w / 2, sy, s, 1.6, c)
      end
    end
  end
end

local started, active = false, false
-- (another build, its fields not listed at the first frame, the title screen, before any mission: asked again in a
-- mission, each ASK.every s, ASK.most times, before this half stays off for the launch. 1.2.2 asked once, at that first
-- frame. build: the other build's name; nil on the build the data is from)
local ASK = { n = 0, at = 0, every = 5, most = 6, build = nil }
local function listed()
  local info = chef.call('Network.object_info', BALL_NAME)
  return type(info) == 'table' and type(info.fields) == 'table'
end
local function start()
  started = true
  if Glow ~= chef.Glow then Glow.start() end
  local build = chef.call('Application.build_identifier')
  Net.build_known = build == KNOWN_BUILD
  if build == KNOWN_BUILD then
    active = true
    U.log('Blast & Trajectory Markers %s: game %s: the build its data is from', M.version, tostring(build))
    return
  end
  -- another build: only if the game still lists the ball's fields (each type is checked again before it is read)
  ASK.build = tostring(build)
  active = listed()
  if active then
    U.log('Blast & Trajectory Markers %s: game %s is not the build its data is from: '
      .. 'only fields the game lists are read', M.version, ASK.build)
  else
    U.log('Blast & Trajectory Markers %s: game %s is not the build its data is from and lists no fields yet: '
      .. 'asked again in a mission', M.version, ASK.build)
  end
end
local function ask_again()
  local now = chef.time()
  if ASK.n >= ASK.most or now < ASK.at then return end
  ASK.n, ASK.at = ASK.n + 1, now + ASK.every
  active = listed()
  if active then
    U.log('game %s lists its fields in a mission: only fields the game lists are read', ASK.build)
  elseif ASK.n >= ASK.most then
    U.log('Blast & Trajectory Markers %s: game %s is not the build its data is from and the game lists no fields: '
      .. 'stays off', M.version, ASK.build)
    U.notice_once('build', 'Blast & Trajectory Markers: stratagem circles are off on this game version')
  end
end

local world_seen, shown, NOTHING = nil, false, {}
local function hide()
  Markers.clear()
  if shown then
    if chef.world_id() == world_seen then Paint.draw(chef.time(), NOTHING, cfg) else Paint.reset() end
    shown = false
  end
end
local function blast_update(dt)
  if not started then start() end
  if not active and ASK.build and chef.in_mission() then ask_again() end
  if not chef.in_mission() then
    hide()
    return
  end
  local s = active and U.call('session', 'Network.game_session')
  local me = active and U.call('peer', 'Network.peer_id')
  local network = s and me
  local has_extra = (cfg.towers and #cfg.towers > 0) or (cfg.c4_zones and #cfg.c4_zones > 0) or (cfg.silo_zones and #cfg.silo_zones > 0)
  if not network and not has_extra then
    hide()
    return
  end
  local now = chef.time()
  local wid = chef.world_id()
  if wid ~= world_seen then
    -- a new world: everything from the old one is dropped (Chef removed the spawned units already)
    Markers.clear()
    world_seen = wid
    if Glow ~= chef.Glow then Glow.world(wid) end
    Net.reset()
    Track.reset()
    Mission.reset(now)
    Enemy.reset()
    Seaf.reset(now)
    Zones.reset()
    Paint.reset()
    Report.reset(now)
    U.log('mission world %s: you %s, host %s', tostring(wid), tostring(me), tostring(host))
  end
  if not cfg.on then
    -- switched off in F9: what's painted is parked, once, and nothing else runs. What was falling is forgotten then,
    -- once, or it would flash where it was on switching back on; Net's balls stay, so a strike still running comes back
    if shown then
      Enemy.reset()
      Track.reset()
    end
    hide()
    return
  end
  shown = true
  local run_net = network and (cfg.strat_enabled or cfg.enemy)
  if run_net then
    Net.step(now, s, me)
    if cfg.strat_enabled then Track.step(now, Net) end
    if cfg.drills then Mission.step(now, Net) end
    Enemy.step(now, Net)
    if cfg.strat_enabled then Seaf.step(now) end
  end
  local zones = Zones.build(now, Net, Track, cfg, not run_net)
  Paint.draw(now, zones, cfg)
  Markers.draw(zones, cfg)
  if run_net then
    Report.step(now, Net, Track, zones)
    if cfg.numbers then numbers(Net) end
  end
end

-- (nothing of the engine is touched here: the game's closing its worlds, Chef:4129)
local function blast_shutdown()
  Glow.quit('a clean quit')                              -- (first: nothing below may keep it from going)
  Report.summary()
  local e = Enemy.totals()
  U.log('enemy shutdown: projectile units %d, enemy launch associations %d, warnings %d, direct attacks excluded %d',
    e.seen, e.associated, e.warned, e.direct_excluded)
end

------------------------------------------------------------------------------------------------ the Log marker key
-- A press of F9's Log marker key (Menu.marker): MARK n in both logs, with the time (Chef's own, as every line's start
-- gives it, and the mission's, as this log's lines do, while this half is in one), so a report can point at a moment;
-- and "Marked n" on screen for a second, all it ever shows. last.lua runs it each frame on a guard of its own, so it
-- marks with either half off. (Chef's key reads answer false while F9 is open)
function Menu.mark_step()
  local m = Menu.mark
  local hit
  if m.bind then
    hit = m.bind.pressed() == true
  else
    hit = m.key ~= 'off' and type(chef.key_pressed) == 'function' and chef.key_pressed(m.key) == true
  end
  if not hit then return end
  m.n = m.n + 1
  local now = chef.time()
  local mission = active and chef.in_mission() and world_seen ~= nil and world_seen == chef.world_id()
  local line = string.format('MARK %d at %.1f s%s', m.n, now,
    mission and string.format(', [%.1f] in this mission', Report.T(now)) or '')
  U.log('%s', line)
  if weapon_log then weapon_log('%s', line) end
  U.notice('Marked ' .. m.n, 1, 235, 235, 235)
end
local pending,pending_n={},0
local line,used=nil,false
local function clear_pending()
 for i=1,pending_n do
  local p=pending[i]
  if p then p[7]=nil end
 end
 pending_n=0
end
chef.line=function(x,y,z,a,b,c,color)
 if pending_n>=4096 then return end
 pending_n=pending_n+1
 local p=pending[pending_n]
 if p then p[1],p[2],p[3],p[4],p[5],p[6],p[7]=x,y,z,a,b,c,color
 else pending[pending_n]={x,y,z,a,b,c,color} end
end
local function flush()
 if pending_n==0 and not used then return end
 local w=chef.world()
 if not line then line=chef.call('World.create_line_object',w,false)end
 if not line then return end
 chef.call('LineObject.reset',line)
 for i=1,pending_n do
  local p=pending[i]
  chef.call('LineObject.add_line',line,p[7],chef.call('Vector3',p[1],p[2],p[3]),chef.call('Vector3',p[4],p[5],p[6]))
  p[7]=nil
 end
 if pending_n==0 then
  local z=chef.call('Vector3',0,0,0)
  chef.call('LineObject.add_line',line,chef.color(0,0,0,0),z,z)
 end
 chef.call('LineObject.dispatch',w,line)
 used=pending_n>0
end
function M.clear()
 cfg.towers, cfg.tower_player = nil, nil
 cfg.c4_zones, cfg.c4_player, cfg.c4_inner = nil, nil, true
 cfg.silo_zones, cfg.silo_player, cfg.silo_inner = nil, nil, true
 clear_pending();hide();clear_pending();flush()
 Enemy.reset();Track.reset();Net.reset();Zones.reset();Mission.reset()
end
function M.update(dt,options)
 options=options or{}
 sync_strat_catalog()
 local strat,enemy=options.strat==true,options.hazards==true
 if cfg.strat_enabled~=strat or cfg.enemy~=enemy then
  M.clear();Enemy.reset();Track.reset();Net.reset();Zones.reset();Mission.reset()
 end
 local has_c4 = type(options.c4_zones) == 'table' and #options.c4_zones > 0
 local has_silo = type(options.silo_zones) == 'table' and #options.silo_zones > 0
 cfg.strat_enabled=strat;cfg.on=strat or enemy or has_c4 or has_silo
 cfg.barrages=strat;cfg.shells=strat;cfg.eagles=strat
 cfg.mortars=strat;cfg.hellbombs=enemy;cfg.beams=false
 cfg.drills=enemy;cfg.fill=true;cfg.inside=true;cfg.p500_core=true
 cfg.enemy=enemy
 cfg.towers = enemy and options.towers or nil
 cfg.tower_player = enemy and options.tower_player or nil
 cfg.c4_zones = has_c4 and options.c4_zones or nil
 cfg.c4_player = has_c4 and options.c4_player or nil
 cfg.c4_inner = options.c4_inner ~= false
 cfg.silo_zones = has_silo and options.silo_zones or nil
 cfg.silo_player = has_silo and options.silo_player or nil
 cfg.silo_inner = options.silo_inner ~= false
 cfg.enemy_appearance=options.enemy_appearance or 1
 cfg.ring_style=options.ring_style or 1
 cfg.theme=options.theme or 1
 cfg.glow=options.glow or 3
 cfg.style=(cfg.ring_style == 3) and 2 or 1
 clear_pending()
 blast_update(dt)
 flush()
end
function M.shutdown()M.clear();blast_shutdown()end
M.internals={Net=Net,Track=Track,Enemy=Enemy,Zones=Zones,Paint=Paint,Markers=Markers,cfg=cfg,STRAT=STRAT,DATA=DATA,Mission=Mission,HELLBOMB=HELLBOMB,EAGLE=EAGLE,EAGLE_NUM=EAGLE_NUM}
return M
end
