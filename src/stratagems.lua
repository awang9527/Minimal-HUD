-- Minimal Tactical HUD — Mission Stratagems, Icon Resolution, Category Colors & Cooldown Tracker
local M = {}

local function clamp(v, lo, hi)
    if v ~= v then return lo end
    if v < lo then return lo elseif v > hi then return hi end
    return v
end

-- Verified Build 26926980 (Dec 8, Update 8.0.0) stratagem type ID -> icon slug fallback
local SG_ICON = {
    -- Vehicles / Exosuits / Emplacements
    [1] = 'bastion_mk_xvi', [9] = 'anti_tank_emplacement', [10] = 'emancipator_exosuit',
    [15] = 'fast_recon_vehicle', [28] = 'supply_frv', [29] = 'patriot_exosuit',
    [40] = 'patriot_exosuit', [55] = 'td_110_maelstrom', [65] = 'grenadier_battlement',
    [77] = 'supply_frv', [97] = 'breakthrough_exosuit', [100] = 'lumberer_exosuit',
    [116] = 'fast_recon_vehicle', [138] = 'incinerator_frv', [150] = 'incinerator_frv',
    [162] = 'hmg_emplacement',
    -- Eagle & Bomber
    [3] = 'eagle_500kg_bomb', [19] = 'eagle_airstrike', [20] = 'eagle_gas_strike',
    [33] = 'eagle_strafing_run', [38] = 'eagle_strafing_run', [41] = 'eagle_smoke_strike',
    [46] = 'eagle_napalm_airstrike', [53] = 'eagle_strafing_run', [54] = 'eagle_rearm',
    [72] = 'eagle_cluster_bomb', [79] = 'eagle_airstrike', [109] = 'eagle_strafing_run',
    [113] = 'eagle_airstrike', [115] = 'eagle_500kg_bomb', [125] = 'sta_x3_w_a_s_p_launcher',
    [139] = 'eagle_gas_strike', [140] = 'eagle_smoke_strike', [148] = 'eagle_napalm_airstrike',
    [155] = 'eagle_rearm', [156] = 'hellbomb', [157] = 'eagle_110mm_rocket_pods',
    [164] = 'eagle_110mm_rocket_pods',
    -- Orbital
    [4] = 'orbital_gatling_barrage', [5] = 'orbital_illumination_flare',
    [23] = 'orbital_walking_barrage', [37] = 'orbital_ems_strike', [44] = 'orbital_gas_strike',
    [63] = 'orbital_railcannon_strike', [68] = 'orbital_walking_barrage_smoke',
    [83] = 'orbital_smoke_strike', [92] = 'orbital_airburst_strike',
    [117] = 'orbital_napalm_barrage', [118] = 'orbital_laser', [130] = 'orbital_precision_strike',
    [137] = 'orbital_380mm_he_barrage', [151] = 'orbital_120mm_he_barrage',
    [159] = 'orbital_confetti',
    -- Sentries / Mortars / Tesla
    [8] = 'flame_sentry', [25] = 'laser_sentry', [48] = 'ems_mortar_sentry',
    [57] = 'gas_mortar_sentry', [58] = 'rocket_sentry', [73] = 'gatling_sentry',
    [76] = 'rocket_sentry', [114] = 'tesla_tower', [129] = 'mortar_sentry',
    [133] = 'machine_gun_sentry', [152] = 'autocannon_sentry',
    -- Mines
    [12] = 'anti_tank_mines', [50] = 'gas_mine', [131] = 'anti_personnel_minefield',
    [154] = 'incendiary_mines',
    -- Support Weapons (incl. Update 8.0.0 & Desert Legionnaires)
    [6] = 'commando', [13] = 'stalwart', [14] = 'c4_pack', [16] = 'expendable_anti_tank',
    [17] = 'eat_411', [27] = 'autocannon', [30] = 'anti_materiel_rifle', [35] = 'heavy_machine_gun',
    [42] = 'expendable_napalm', [49] = 'epoch', [56] = 'defoliation_tool',
    [59] = 'airburst_rocket_launcher', [61] = 'railgun', [64] = 'bom_30_stone_burner',
    [67] = 'sterilizer', [69] = 'laser_cannon', [70] = 'las_44_nova', [75] = 'arc_thrower',
    [84] = 'spear', [89] = 'grenade_launcher', [90] = '40_k_meltagun',
    [91] = 'machine_gun', [95] = 'c4_pack', [96] = 'cremator', [98] = 'solo_silo',
    [101] = 'machine_gun', [106] = 'sta_x3_w_a_s_p_launcher', [108] = 'bullet_storm',
    [110] = 'cqc_20', [121] = 'maxigun', [123] = 'flamethrower', [124] = 'speargun',
    [126] = 'one_true_flag', [141] = 'gl_28', [144] = 'di_2_shield_piercer', [145] = 'recoilless_rifle',
    [146] = 'gl_52_de_escalator', [158] = 'anti_materiel_rifle', [165] = 'expendable_anti_tank',
    [167] = 'quasar_cannon',
    -- Backpacks & Guard Dogs
    [2] = 'guard_dog_k_9', [22] = 'supply_pack', [24] = 'shield_generator_relay',
    [26] = 'warp_pack', [32] = 'dark_fluid_vessel', [47] = 'shield_generator_pack',
    [60] = 'hover_pack', [62] = 'guard_dog_hot_dog', [74] = 'directional_shield',
    [82] = 'guard_dog', [86] = 'supply_pack', [99] = 'supply_pack',
    [105] = 'ballistic_shield_backpack', [111] = 'supply_pack', [127] = 'guard_dog_rover',
    [149] = 'jump_pack', [160] = 'guard_dog_breath', [161] = 'jump_pack',
    -- Mission / Resupply / Reinforce
    [7] = 'sos_beacon', [11] = 'super_earth_flag', [21] = 'seismic_probe',
    [31] = 'seaf_artillery', [34] = 'hellbomb_portable', [36] = 'resupply',
    [39] = 'sos_beacon', [43] = 'sos_beacon', [45] = 'hellbomb',
    [52] = 'upload_data', [71] = 'tectonic_drill', [78] = 'prospecting_drill',
    [80] = 'cargo_container', [85] = 'sssd_delivery', [88] = 'sssd_delivery',
    [94] = 'super_earth_flag', [102] = 'reinforce', [103] = 'hive_breaker_drill',
    [107] = 'sos_beacon', [112] = 'upload_data', [120] = 'resupply',
    [122] = 'sos_beacon', [132] = 'hellbomb_portable', [135] = 'call_in_super_destroyer',
    [136] = 'reinforce', [142] = 'upload_data', [143] = 'prospecting_drill',
    [147] = 'hellbomb', [153] = 'cargo_container', [163] = 'sos_beacon', [166] = 'sos_beacon',
    -- Dec 15 / Build 27243501 mission & utility stratagems
    [18] = 'seismic_probe', [51] = 'bastion_mk_xvi', [66] = 'bastion_mk_xvi',
    [81] = 'hive_breaker_drill', [87] = 'shoulder_mounted_camera', [93] = 'scrambler',
    [104] = 'bastion_mk_xvi', [119] = 'scrambler', [128] = 'seaf_squad', [134] = 'sterilizer',
}

-- Patch-proof internal stratagem name -> icon slug map (immune to future Build ID shifts)
local SG_BY_NAME = {
    -- Vehicles / Exosuits / Boosters
    DropoffTank = 'bastion_mk_xvi', DropoffTankStorm = 'td_110_maelstrom',
    DropoffFrv = 'fast_recon_vehicle', DropoffFrv_Gunner_Booster = 'fast_recon_vehicle',
    DropoffFrv_Supply = 'supply_frv', DropoffFrv_Supply_Booster = 'supply_frv',
    DropoffFrv_Flamer = 'incinerator_frv', DropoffFrv_Flamer_Booster = 'incinerator_frv',
    DropoffCombatWalker = 'patriot_exosuit', DropoffCombatWalker_PresidentReward = 'patriot_exosuit',
    DropoffCombatWalker_Autocannon = 'emancipator_exosuit',
    DropoffCombatWalker_Breacher = 'breakthrough_exosuit',
    DropoffCombatWalkerLumberer = 'lumberer_exosuit',
    -- Eagle & Bomber
    EagleBomb = 'eagle_500kg_bomb', EagleAirstrike = 'eagle_airstrike', EagleCAS = 'eagle_strafing_run',
    EagleStrafe = 'eagle_strafing_run', EagleFlyBy = 'eagle_strafing_run',
    EagleAirstrikeSmoke = 'eagle_smoke_strike', EagleRearm = 'eagle_rearm',
    EagleClusterbombs = 'eagle_cluster_bomb', EagleAirstrikeGas = 'eagle_gas_strike',
    EagleAirstrikeNapalm = 'eagle_napalm_airstrike', EagleRocket = 'eagle_110mm_rocket_pods',
    EagleMissile = 'eagle_110mm_rocket_pods', CarpetBomb = 'eagle_airstrike',
    BomberCarpet500 = 'eagle_500kg_bomb', BomberCarpetBomb = 'eagle_airstrike',
    BomberCarpetNapalm = 'eagle_napalm_airstrike', BomberCarpetWasp = 'sta_x3_w_a_s_p_launcher',
    BomberGas = 'eagle_gas_strike', BomberGunpods = 'eagle_strafing_run',
    BomberNuke = 'hellbomb', BomberRearm = 'eagle_rearm', BomberSmoke = 'eagle_smoke_strike',
    -- Orbital
    OrbitalGatlingBarrage = 'orbital_gatling_barrage', OrbitalIlluminationFlare = 'orbital_illumination_flare',
    OrbitalConfetti = 'orbital_confetti', OrbitalWalkingBarrage = 'orbital_walking_barrage',
    OrbitalWalkingBarrageSmoke = 'orbital_walking_barrage_smoke', OrbitalStun = 'orbital_ems_strike',
    OrbitalGas = 'orbital_gas_strike', OrbitalRailcannon = 'orbital_railcannon_strike',
    OrbitalSmoke = 'orbital_smoke_strike', OrbitalShot = 'orbital_airburst_strike',
    OrbitalShell = 'orbital_precision_strike', OrbitalStrike = 'orbital_120mm_he_barrage',
    OrbitalNapalmBarrage = 'orbital_napalm_barrage', OrbitalLaser = 'orbital_laser',
    OrbitalBarrage = 'orbital_380mm_he_barrage',
    OrbitalPrecisionStrike = 'orbital_precision_strike', OrbitalAirBurst = 'orbital_airburst_strike',
    Orbital120mmHEBarrage = 'orbital_120mm_he_barrage', Orbital380mmHEBarrage = 'orbital_380mm_he_barrage',
    Orbital_EMS_Strike = 'orbital_ems_strike', WalkingBarrageSmoke = 'orbital_walking_barrage_smoke',
    -- Sentries / Emplacements / Mines
    TurretFlamethrower = 'flame_sentry', TurretLaserCannon = 'laser_sentry',
    TurretMortar_Staticfield = 'ems_mortar_sentry', TurretMortar_Gas = 'gas_mortar_sentry',
    TurretMortar = 'mortar_sentry', TurretRocket = 'rocket_sentry',
    TurretRocket_PresidentReward = 'rocket_sentry', TurretMachinegun = 'gatling_sentry',
    TurretMachinegunGPMG = 'machine_gun_sentry', TurretAutocannon = 'autocannon_sentry',
    TurretGatling = 'gatling_sentry',
    TurretTesla = 'tesla_tower', TurretManned = 'hmg_emplacement',
    TurretMannedAntiTank = 'anti_tank_emplacement', Cover_Grenade_Launcher = 'grenadier_battlement',
    MineDeployer = 'anti_personnel_minefield', MineDeployer_AntiTank = 'anti_tank_mines',
    MineDeployer_GasMines = 'gas_mine', MineDeployer_IncendiaryMines = 'incendiary_mines',
    -- Support Weapons (incl. Update 8.0.0 / Desert Legionnaires)
    LightMachinegun = 'stalwart', Machinegun = 'machine_gun', Machinegun_PresidentReward = 'machine_gun',
    Heavy_Mg = 'heavy_machine_gun', Expendable_Machinegun = 'bullet_storm', Minigun = 'maxigun',
    AutomaticCannon = 'autocannon', Sniper = 'anti_materiel_rifle', SniperRifleDuo = 'anti_materiel_rifle',
    Railgun = 'railgun', Recoilless = 'recoilless_rifle',
    LATOneshot = 'expendable_anti_tank', LATOneshot_Booster = 'expendable_anti_tank',
    ExpendableMassiveRocketLauncher = 'eat_411', ExpendableNapalmLauncher = 'expendable_napalm',
    MiniMissile = 'solo_silo', FafMissileLauncher = 'spear', LaserGuidedMissileLauncher = 'commando',
    SoloSilo = 'solo_silo', Commando = 'commando', Spear = 'spear',
    FafMissileLauncherHelghast = 'sta_x3_w_a_s_p_launcher', Air_Burst_Rocket_Launcher = 'airburst_rocket_launcher',
    GrenadeLauncher = 'grenade_launcher', BeltFedGrenadeLauncher = 'gl_28',
    GrenadeLauncherTactical = 'gl_52_de_escalator', Flamethrower = 'flamethrower',
    heavy_flamethrower = 'cremator', Chem_Gun = 'sterilizer', LaserCannon = 'laser_cannon',
    LaserPulseCannon = 'quasar_cannon', LaserRifleIon = 'las_44_nova', PlasmaBlaster = 'epoch',
    Energy_Weapon_Shark = '40_k_meltagun', ArcThrower = 'arc_thrower', harpoon_gun = 'speargun',
    C4 = 'c4_pack', RemoteExplosives = 'c4_pack', Melee_Chainsaw_Greatsword = 'defoliation_tool',
    Melee_Sledge_Hammer = 'cqc_20', Melee_Flag = 'one_true_flag',
    CarryableBombSting = 'bom_30_stone_burner', Piercer_Rifle_Sting = 'di_2_shield_piercer',
    -- Backpacks & Guard Dogs
    AmmoBackpack = 'supply_pack', HealthPackRack = 'supply_pack',
    HealthPackRack_PresidentReward = 'supply_pack', MedicBackpack_PresidentReward = 'supply_pack',
    EnergyShield = 'shield_generator_relay', EnergyShieldBackpack = 'shield_generator_pack',
    DirectionalEnergyShield = 'directional_shield', BallisticShield = 'ballistic_shield_backpack',
    JumppackBackpack = 'jump_pack', JumppackBackpack_PresidentReward = 'jump_pack',
    HoverpackBackpack = 'hover_pack', DisplacementBackpack = 'warp_pack',
    DarkFluidBackpack = 'dark_fluid_vessel',
    DroneMG = 'guard_dog', Drone_Laser_Rifle = 'guard_dog_rover',
    Drone_GASPROJECTOR = 'guard_dog_breath', Drone_FLAMETHROWER = 'guard_dog_hot_dog',
    Drone_Stun = 'guard_dog_k_9',
    -- Mission / Resupply / Reinforce
    AmmoRack = 'resupply', AmmoRack_PresidentReward = 'resupply',
    ReinforcementBeacon = 'reinforce', Tutorial_ReinforcementBeacon = 'reinforce',
    SOSBeacon = 'sos_beacon', ExtractionBeacon = 'sos_beacon', EmergencyExtractionBeacon = 'sos_beacon',
    ImmediateExtractionBeacon = 'sos_beacon', Tutorial_Extract = 'sos_beacon',
    Extract = 'sos_beacon', OilRigExtract = 'sos_beacon',
    CallInDestroyer = 'call_in_super_destroyer', RaiseFlag = 'super_earth_flag',
    RaiseFlag_no_clear_area = 'super_earth_flag', SeismicProbe = 'seismic_probe',
    TCS03Thumper = 'tectonic_drill', SEAF_Gun = 'seaf_artillery', SEAF_Artillery = 'seaf_artillery',
    ProspectingDrill = 'prospecting_drill', DrillingCharge = 'prospecting_drill',
    DropoffPoisonDrill = 'hive_breaker_drill', DropoffCargoContainer = 'cargo_container',
    DropoffSpecialCargoContainer = 'cargo_container', DropoffHellbomb = 'hellbomb',
    Nuke = 'hellbomb', HellbombBackpack = 'hellbomb_portable',
    MissionHellbombBackpack = 'hellbomb_portable',
    UploadDiscovery = 'upload_data', CarryData = 'sssd_delivery', CyborgCarryData = 'sssd_delivery',
    DataJack = 'upload_data', MobileCommsRelay = 'upload_data',
    -- Dec 15 / Build 27243501 additions
    BugThumper = 'seismic_probe', DropoffBugPlug = 'hive_breaker_drill',
    ShoulderMountedCamera = 'shoulder_mounted_camera', JammedPinata = 'scrambler',
    Scrambler = 'scrambler', DropoffSEAFSquad = 'seaf_squad', SpireSterilizer = 'sterilizer',
    TankReloadHE = 'bastion_mk_xvi', TankReloadCanister = 'bastion_mk_xvi', TankReloadAT = 'bastion_mk_xvi',
}

local SG_BY_ID = {}
for name, game_id in pairs({
    OrbitalGatlingBarrage = 2084654169, OrbitalIlluminationFlare = 1695682779,
    OrbitalWalkingBarrage = 3279813377, OrbitalWalkingBarrageSmoke = 3796132384,
    OrbitalStun = 1280711447, OrbitalGas = 3193297673, OrbitalRailcannon = 2744472229,
    OrbitalSmoke = 3713568312, OrbitalShot = 1560416221, OrbitalNapalmBarrage = 2902516083,
    OrbitalLaser = 970450596, OrbitalShell = 3523620028, OrbitalBarrage = 3108516875,
    OrbitalStrike = 1063322614, OrbitalConfetti = 4267557474, SEAF_Gun = 2985177386,
    EagleCAS = 2808191861, EagleStrafe = 929878807, EagleAirstrike = 1238358532,
    EagleRocket = 1979913877, EagleBomb = 4119049995, EagleAirstrikeSmoke = 1685231450,
    EagleAirstrikeGas = 4196275240, EagleAirstrikeNapalm = 2040137691,
    EagleClusterbombs = 3656370131, EagleRearm = 3837064536,
    TurretMachinegun = 623391597, TurretMachinegunGPMG = 4239785897,
    TurretMortar = 1582497738, TurretMortar_Staticfield = 3085503322, TurretMortar_Gas = 3183339606,
    TurretAutocannon = 854563507, TurretRocket = 717707279, TurretLaserCannon = 960389145,
    TurretFlamethrower = 474724029, MiniMissile = 1337271929, FafMissileLauncher = 3923676543,
    LaserGuidedMissileLauncher = 2232989803, FafMissileLauncherHelghast = 890972990,
    CarryData = 2319566343, CyborgCarryData = 3928947721, UploadDiscovery = 3300666223,
    DropoffBugPlug = 1503060624, TCS03Thumper = 1426041086, SeismicProbe = 650447969,
    ProspectingDrill = 685210453, AmmoRack = 867876502, AmmoRack_PresidentReward = 1295431756,
}) do
    SG_BY_ID[game_id] = SG_BY_NAME[name]
end

local SG_CODE = {
    adwww = 'upload_data', asaaswd = 'supply_frv', asdadsw = 'breakthrough_exosuit',
    asdasww = 'incinerator_frv', asdsaswad = 'td_110_maelstrom', asdsaswsw = 'bastion_mk_xvi',
    asdsdsw = 'fast_recon_vehicle', asdwass = 'patriot_exosuit', asdwasw = 'emancipator_exosuit',
    asdwdaw = 'lumberer_exosuit', awsdss = 'hive_breaker_drill',
    ddas = 'orbital_ems_strike', ddd = 'orbital_airburst_strike', dddaaa = 'orbital_illumination_flare',
    ddaa = 'orbital_illumination_flare', ddawds = 'orbital_walking_barrage_smoke', dsswwssww = 'orbital_confetti',
    ddsads = 'orbital_120mm_he_barrage', ddsadw = 'orbital_napalm_barrage', ddsd = 'orbital_gas_strike',
    ddsw = 'orbital_smoke_strike', ddw = 'orbital_precision_strike', dsaww = 'orbital_gatling_barrage',
    dsdsds = 'orbital_walking_barrage', dswds = 'orbital_laser', dswwass = 'orbital_380mm_he_barrage',
    dwssd = 'orbital_railcannon_strike', dwws = 'seaf_artillery',
    saad = 'gas_mine', saas = 'incendiary_mines', sadaw = 'cqc_20', sadda = 'recoilless_rifle',
    sadds = 'defoliation_tool', saddw = 'one_true_flag', sadsad = 'warp_pack', sadsww = 'maxigun',
    sadws = 'anti_materiel_rifle', sasdwa = 'bullet_storm', sasswa = 'ballistic_shield_backpack',
    saswa = 'laser_cannon', saswd = 'machine_gun', saswwa = 'stalwart', saswwd = 'autocannon',
    saswws = 'supply_pack', sawaas = '40_k_meltagun', sawad = 'epoch', sawas = 'grenade_launcher',
    sawaww = 'gl_28', sawd = 'anti_personnel_minefield', sawsa = 'sterilizer', sawsd = 'commando',
    sawss = 'heavy_machine_gun', sawsw = 'flamethrower', saww = 'anti_tank_mines',
    sdsad = 'grenadier_battlement', sdsawd = 'speargun', sdswaa = 'arc_thrower',
    sdswad = 'railgun', sdwad = 'gl_52_de_escalator', sdwwdw = 'c4_pack', sdwww = 'hellbomb_portable',
    ssadad = 'shield_generator_relay', ssadss = 'prospecting_drill', ssawa = 'expendable_napalm',
    ssawd = 'expendable_anti_tank', ssaws = 'eat_411', ssdsww = 'cremator', sssww = 'sssd_delivery',
    sssssww = 'sssd_delivery', wdasws = 'cargo_container', sadss = 'las_44_nova',
    sswad = 'quasar_cannon', sswd = 'resupply', sswsd = 'sta_x3_w_a_s_p_launcher', sswss = 'spear',
    swadad = 'shield_generator_pack', swadda = 'hmg_emplacement', swaddd = 'anti_tank_emplacement',
    swadww = 'directional_shield', swaswdsw = 'hellbomb',
    swawaa = 'guard_dog_hot_dog', swawda = 'guard_dog_k_9', swawdd = 'guard_dog_rover',
    swawds = 'guard_dog', swawdw = 'guard_dog_breath',
    swda = 'gatling_sentry', swdda = 'rocket_sentry', swdds = 'mortar_sentry',
    swddw = 'machine_gun_sentry', swdsa = 'gas_mortar_sentry', swdsd = 'ems_mortar_sentry',
    swdss = 'solo_silo', swdswd = 'laser_sentry', swdsww = 'flame_sentry',
    swdwad = 'tesla_tower', swdwaw = 'autocannon_sentry', swsw = 'super_earth_flag',
    swwad = 'airburst_rocket_launcher', swwsad = 'hover_pack', swwsw = 'jump_pack',
    wadsww = 'dark_fluid_vessel', wdad = 'eagle_gas_strike', wdd = 'eagle_strafing_run',
    wdsd = 'eagle_airstrike', wdssd = 'eagle_cluster_bomb', wdsss = 'eagle_500kg_bomb',
    wdsw = 'eagle_napalm_airstrike', wdwa = 'eagle_110mm_rocket_pods', wdws = 'eagle_smoke_strike',
    wsdaw = 'reinforce', wsdw = 'sos_beacon', wswsws = 'tectonic_drill',
    wwadss = 'seismic_probe', wwawd = 'eagle_rearm', wwssadad = 'call_in_super_destroyer',
    wwssds = 'cargo_container',
}

local DIR_KEY = { up = 'w', right = 'd', down = 's', left = 'a' }
local CODE_BUF = {}

local function code_key(code)
    if type(code) ~= 'table' or #code < 2 or #code > 12 then return nil end
    for index = 1, #code do
        local direction = DIR_KEY[code[index]]
        if not direction then return nil end
        CODE_BUF[index] = direction
    end
    return table.concat(CODE_BUF, '', 1, #code)
end

-- All stratagems default to crisp matte white.
local COL_WHITE = { 234, 238, 242 }

local function is_offensive(slug, it)
    if slug:sub(1, 6) == 'eagle_' or slug:sub(1, 8) == 'orbital_'
       or slug == 'solo_silo' or slug == 'seaf_artillery' or slug == 'call_in_super_destroyer' then
        return true
    end
    local nm = type(it.name) == 'string' and it.name:lower() or ''
    return nm:find('orbital', 1, true) ~= nil or nm:find('eagle', 1, true) ~= nil or nm:find('bomber', 1, true) ~= nil
end

local function has_limited_uses(slug, it)
    if type(it) ~= 'table' or it.unlimited == true then return false end
    if type(it.uses) ~= 'number' then return false end
    if slug == 'eagle_rearm' or slug == 'reinforce' or slug == 'resupply' or slug == 'sos_beacon' then
        return false
    end
    local nm = type(it.name) == 'string' and it.name:lower() or ''
    if nm:find('rearm', 1, true) then return false end
    if it.uses > 20 then return false end
    local ub = tonumber(it.uses_base)
    if ub ~= nil and ub <= 0 and slug:sub(1, 6) ~= 'eagle_' then return false end
    return true
end

local function fmt_timer(sec_left)
    local s = math.max(1, math.ceil(sec_left))
    if s >= 60 then
        local m = math.floor(s / 60)
        return string.format('%d:%02d', m, s - m * 60)
    end
    return string.format('%ds', s)
end

-- SG_NAMES_START
local SG_NAMES = {
    ['40_k_meltagun']            = { '热熔枪',           'Meltagun' },
    ['_unknown']                 = { '战略配备',         'Stratagem' },
    ['airburst_rocket_launcher'] = { '空爆火箭筒',       'Airburst Rocket' },
    ['anti_materiel_rifle']      = { '反器材步枪',       'Anti-Materiel Rifle' },
    ['anti_personnel_minefield'] = { '杀伤性地雷',       'Anti-Personnel Mines' },
    ['anti_tank_emplacement']    = { '反坦克炮台',       'Anti-Tank Emplacement' },
    ['anti_tank_mines']          = { '反坦克地雷',       'Anti-Tank Mines' },
    ['arc_thrower']              = { '电弧发射器',       'Arc Thrower' },
    ['autocannon']               = { '机炮',             'Autocannon' },
    ['autocannon_sentry']        = { '自动机炮哨戒炮',   'Autocannon Sentry' },
    ['ballistic_shield_backpack']= { '防弹护盾背包',     'Ballistic Shield' },
    ['bastion_mk_xvi']           = { '堡垒坦克',         'Bastion MK XVI' },
    ['bom_30_stone_burner']      = { 'BOM-30焚石器',     'BOM-30 Stone Burner' },
    ['breakthrough_exosuit']     = { '突破者机甲',       'Breakthrough Exosuit' },
    ['bullet_storm']             = { '弹雨机枪',         'Bullet Storm' },
    ['c4_pack']                  = { 'C4炸药包',         'C4 Pack' },
    ['call_in_super_destroyer']  = { '呼叫超级驱逐舰',   'Super Destroyer' },
    ['cargo_container']          = { '货运箱',           'Cargo Container' },
    ['commando']                 = { '突击兵火箭筒',     'Commando' },
    ['cqc_20']                   = { 'CQC-20近战武器',   'CQC-20' },
    ['cremator']                 = { '焚化炉',           'Cremator' },
    ['dark_fluid_vessel']        = { '暗流体容器',       'Dark Fluid Vessel' },
    ['defoliation_tool']         = { '除叶工具',         'Defoliation Tool' },
    ['di_2_shield_piercer']      = { 'DI-2破盾器',       'DI-2 Shield Piercer' },
    ['directional_shield']       = { '定向护盾',         'Directional Shield' },
    ['eagle_110mm_rocket_pods']  = { '飞鹰110MM火箭荚',  'Eagle 110MM Rockets' },
    ['eagle_500kg_bomb']         = { '飞鹰500KG炸弹',    'Eagle 500KG Bomb' },
    ['eagle_airstrike']          = { '飞鹰空袭',         'Eagle Airstrike' },
    ['eagle_cluster_bomb']       = { '飞鹰集束炸弹',     'Eagle Cluster Bomb' },
    ['eagle_gas_strike']         = { '飞鹰毒气打击',     'Eagle Gas Strike' },
    ['eagle_napalm_airstrike']   = { '飞鹰凝固汽油弹',   'Eagle Napalm Strike' },
    ['eagle_rearm']              = { '飞鹰重新武装',     'Eagle Rearm' },
    ['eagle_smoke_strike']       = { '飞鹰烟雾打击',     'Eagle Smoke Strike' },
    ['eagle_strafing_run']       = { '飞鹰机枪扫射',     'Eagle Strafing Run' },
    ['eat_411']                  = { 'EAT-411',          'EAT-411' },
    ['emancipator_exosuit']      = { '解放者机甲',       'Emancipator Exosuit' },
    ['ems_mortar_sentry']        = { '电磁迫击炮哨戒炮', 'EMS Mortar Sentry' },
    ['epoch']                    = { '纪元等离子炮',     'Epoch' },
    ['expendable_anti_tank']     = { '消耗性反坦克炮',   'EAT-17' },
    ['expendable_napalm']        = { '消耗性凝固汽油',   'Expendable Napalm' },
    ['fast_recon_vehicle']       = { '快速侦察车',       'FRV' },
    ['flame_sentry']             = { '火焰喷射哨戒炮',   'Flame Sentry' },
    ['flamethrower']             = { '火焰喷射器',       'Flamethrower' },
    ['gas_mine']                 = { '毒气地雷',         'Gas Mines' },
    ['gas_mortar_sentry']        = { '毒气迫击炮哨戒炮', 'Gas Mortar Sentry' },
    ['gatling_sentry']           = { '加特林哨戒炮',     'Gatling Sentry' },
    ['gl_28']                    = { 'GL-28榴弹发射器',  'GL-28' },
    ['gl_52_de_escalator']       = { 'GL-52电弧榴弹',    'GL-52 De-Escalator' },
    ['grenade_launcher']         = { '榴弹发射器',       'Grenade Launcher' },
    ['grenadier_battlement']     = { '掷弹兵掩体',       'Grenadier Battlement' },
    ['guard_dog']                = { '护卫犬',           'Guard Dog' },
    ['guard_dog_breath']         = { '毒气护卫犬',       'Guard Dog Breath' },
    ['guard_dog_hot_dog']        = { '热狗护卫犬',       'Guard Dog Hot Dog' },
    ['guard_dog_k_9']            = { 'K-9电弧护卫犬',    'Guard Dog K-9' },
    ['guard_dog_rover']          = { '激光护卫犬',       'Guard Dog Rover' },
    ['heavy_machine_gun']        = { '重机枪',           'Heavy Machine Gun' },
    ['hellbomb']                 = { '地狱火炸弹',       'Hellbomb' },
    ['hellbomb_portable']        = { '便携地狱火炸弹',   'Portable Hellbomb' },
    ['hive_breaker_drill']       = { '破巢钻机',         'Hive Breaker Drill' },
    ['hmg_emplacement']          = { '重机枪掩体',       'HMG Emplacement' },
    ['hover_pack']               = { '飞行背包',         'Hover Pack' },
    ['incendiary_mines']         = { '燃烧地雷',         'Incendiary Mines' },
    ['incinerator_frv']          = { '焚化侦察车',       'Incinerator FRV' },
    ['jump_pack']                = { '跳跃背包',         'Jump Pack' },
    ['las_44_nova']              = { 'LAS-44新星',       'LAS-44 Nova' },
    ['laser_cannon']             = { '激光大炮',         'Laser Cannon' },
    ['laser_sentry']             = { '激光哨戒炮',       'Laser Sentry' },
    ['lumberer_exosuit']         = { '伐木者机甲',       'Lumberer Exosuit' },
    ['machine_gun']              = { '机枪',             'Machine Gun' },
    ['machine_gun_sentry']       = { '机枪哨戒炮',       'Machine Gun Sentry' },
    ['maxigun']                  = { '转管重机枪',       'Maxigun' },
    ['mortar_sentry']            = { '迫击炮哨戒炮',     'Mortar Sentry' },
    ['one_true_flag']            = { '唯一真旗',         'One True Flag' },
    ['orbital_120mm_he_barrage'] = { '轨道120MM火力网',  'Orbital 120MM' },
    ['orbital_380mm_he_barrage'] = { '轨道380MM火力网',  'Orbital 380MM' },
    ['orbital_airburst_strike']  = { '轨道空爆攻击',     'Orbital Airburst' },
    ['orbital_confetti']         = { '轨道彩纸秀',       'Orbital Confetti' },
    ['orbital_ems_strike']       = { '轨道电磁冲击',     'Orbital EMS' },
    ['orbital_gas_strike']       = { '轨道毒气攻击',     'Orbital Gas' },
    ['orbital_gatling_barrage']  = { '轨道加特林火力网', 'Orbital Gatling' },
    ['orbital_illumination_flare']= { '轨道照明弹',      'Orbital Flare' },
    ['orbital_laser']            = { '轨道激光炮',       'Orbital Laser' },
    ['orbital_napalm_barrage']   = { '轨道凝固汽油弹',   'Orbital Napalm' },
    ['orbital_precision_strike'] = { '轨道精准打击',     'Orbital Precision' },
    ['orbital_railcannon_strike']= { '轨道磁轨炮打击',   'Orbital Railcannon' },
    ['orbital_smoke_strike']     = { '轨道烟雾攻击',     'Orbital Smoke' },
    ['orbital_walking_barrage']  = { '轨道游走火力网',   'Orbital Walking' },
    ['orbital_walking_barrage_smoke'] = { '轨道游走烟雾火力网', 'Walking Smoke' },
    ['patriot_exosuit']          = { '爱国者机甲',       'Patriot Exosuit' },
    ['prospecting_drill']        = { '勘探钻机',         'Prospecting Drill' },
    ['quasar_cannon']            = { '类星体加农炮',     'Quasar Cannon' },
    ['railgun']                  = { '磁轨炮',           'Railgun' },
    ['recoilless_rifle']         = { '无后坐力炮',       'Recoilless Rifle' },
    ['reinforce']                = { '增援',             'Reinforce' },
    ['resupply']                 = { '补给',             'Resupply' },
    ['rocket_sentry']            = { '火箭哨戒炮',       'Rocket Sentry' },
    ['scrambler']                = { '信号干扰器',       'Scrambler' },
    ['seaf_artillery']           = { 'SEAF火炮',         'SEAF Artillery' },
    ['seaf_squad']               = { 'SEAF小队',         'SEAF Squad' },
    ['seismic_probe']            = { '地震探测器',       'Seismic Probe' },
    ['shield_generator_pack']    = { '护盾生成背包',     'Shield Pack' },
    ['shield_generator_relay']   = { '护盾发生器阵列',   'Shield Relay' },
    ['shoulder_mounted_camera']  = { '肩挂摄像机',       'Shoulder Camera' },
    ['solo_silo']                = { '单兵发射井',       'Solo Silo' },
    ['sssd_delivery']            = { '运送超级固态硬盘', 'SSSD Delivery' },
    ['sos_beacon']               = { 'SOS信标',          'SOS Beacon' },
    ['spear']                    = { '飞矛',             'Spear' },
    ['speargun']                 = { '鱼叉枪',           'Speargun' },
    ['sta_x3_w_a_s_p_launcher']  = { 'W.A.S.P.发射器',   'W.A.S.P. Launcher' },
    ['stalwart']                 = { '盟友轻机枪',       'Stalwart' },
    ['sterilizer']               = { '消毒喷射器',       'Sterilizer' },
    ['super_earth_flag']         = { '超级地球旗帜',     'Super Earth Flag' },
    ['supply_frv']               = { '补给侦察车',       'Supply FRV' },
    ['supply_pack']              = { '补给背包',         'Supply Pack' },
    ['td_110_maelstrom']         = { 'TD-110漩涡',       'TD-110 Maelstrom' },
    ['tectonic_drill']           = { '构造钻机',         'Tectonic Drill' },
    ['tesla_tower']              = { '特斯拉塔',         'Tesla Tower' },
    ['upload_data']              = { '上传数据',         'Upload Data' },
    ['warp_pack']                = { '传送背包',         'Warp Pack' },
}

-- Exact localized overrides for newly added Dec 8 / Desert Legionnaires stratagems sharing base icons
local RAW_SG_NAMES = {
    DropoffFrv_Gunner_Booster = { 'M-102 侦察车支援',   'M-102 Gunner FRV' },
    DropoffFrv_Supply_Booster = { 'M-103 补给车支援',   'M-103 Supply FRV' },
    DropoffFrv_Flamer_Booster = { 'M-104 焚烧车支援',   'M-104 Incinerator FRV' },
    CarryableBombSting        = { 'BOM-30 焚石原子弹',  'BOM-30 Stone Burner' },
    Piercer_Rifle_Sting       = { 'DI-2 破盾发射器',    'DI-2 Shield Piercer' },
    DropoffSEAFSquad          = { 'SEAF 小队空投',      'SEAF Squad' },
    ShoulderMountedCamera     = { '肩挂摄像机',         'Shoulder Camera' },
    BugThumper                = { '虫巢震荡器',         'Bug Thumper' },
    Scrambler                 = { '信号干扰器',         'Scrambler' },
    JammedPinata              = { '干扰信号',           'Jammed Signal' },
    SpireSterilizer           = { '尖塔消毒器',         'Spire Sterilizer' },
    TankReloadHE              = { '坦克高爆弹装填',     'Tank Reload HE' },
    TankReloadCanister        = { '坦克霰弹装填',       'Tank Reload Canister' },
    TankReloadAT              = { '坦克穿甲弹装填',     'Tank Reload AT' },
    BomberCarpet500           = { '轰炸机500KG地毯式',  'Bomber 500KG Carpet' },
    BomberCarpetBomb          = { '轰炸机地毯轰炸',     'Bomber Carpet Bomb' },
    BomberCarpetNapalm        = { '轰炸机凝固汽油弹',   'Bomber Napalm Carpet' },
    BomberCarpetWasp          = { '轰炸机蜂群导弹',     'Bomber W.A.S.P. Strike' },
    BomberGas                 = { '轰炸机毒气打击',     'Bomber Gas Strike' },
    BomberGunpods             = { '轰炸机机炮扫射',     'Bomber Gunpods' },
    BomberNuke                = { '轰炸机核打击',       'Bomber Nuke' },
    BomberRearm               = { '轰炸机重新武装',     'Bomber Rearm' },
    BomberSmoke               = { '轰炸机烟雾掩护',     'Bomber Smoke' },
}

local function slug_label(slug, raw_name, lang)
    local rpair = type(raw_name) == 'string' and RAW_SG_NAMES[raw_name] or nil
    if rpair and SG_BY_NAME[raw_name] == slug then
        return rpair[(lang == 2) and 2 or 1] or rpair[1]
    end
    local pair = slug and SG_NAMES[slug]
    if pair then
        return pair[(lang == 2) and 2 or 1] or pair[1]
    end
    if type(raw_name) == 'string' and raw_name ~= '' then
        return raw_name
    end
    return (lang == 2) and 'STRATAGEM' or '战备球'
end

function M.new()
    local S = {
        cat_epoch = nil,
        cat = nil,
        resolved = {},
        cd_max = {},
        prev_cooling = {},
        ping_at = {},
        items = {},
        count = 0,
        all_codes = {},
        all_codes_n = 0,
        inp = {
            init = false, fn_idx = nil, fn_btn = nil,
            ids = {}, prev = {},
            buf = {}, buf_n = 0, last_t = -99, ctrl_at = -99, g_at = -99,
            cand = nil,
        },
        held = {
            active = false, slug = nil, name = '', at = -99, was_holding = false,
        },
    }
    for i = 1, 12 do
        S.inp.buf[i] = { dir = '', t = 0, arrow = false, ctrl = false }
    end
    for i = 1, 8 do
        S.items[i] = {
            slug = '_unknown',
            offensive = false,
            col = COL_WHITE,
            ready = true,
            cooling = false,
            cd_left = 0,
            cd_frac = 0,
            ready_frac = 1,
            timer_str = '',
            uses = nil,
            show_uses = false,
            exhausted = false,
            ping_alpha = 0,
        }
    end

    local function reset()
        S.cat, S.cat_epoch = nil, nil
        S.cd_max = {}
        S.prev_cooling = {}
        S.ping_at = {}
        S.count = 0
        S.all_codes_n = 0
        S.inp.buf_n = 0
        S.inp.cand = nil
        S.inp.last_t = -99
        S.inp.ctrl_at = -99
        S.inp.g_at = -99
        S.held.active = false
        S.held.slug = nil
        S.held.name = ''
        S.held.was_holding = false
    end

    local function ensure_catalog(D, epoch)
        if S.cat and S.cat_epoch == epoch then return end
        S.cat = nil
        local ok, cat = pcall(D.stratagem_catalog)
        if ok and type(cat) == 'table' and next(cat) ~= nil then
            S.cat = cat
            S.cat_epoch = epoch
        end
    end

    local function by_game_id(value)
        local game_id = tonumber(value)
        if game_id then return SG_BY_ID[game_id < 0 and game_id + 4294967296 or game_id] end
    end

    local function resolve_slug(item, definition, sequence)
        local known = by_game_id(item.id) or (definition and by_game_id(definition.id))
        if known then return known end
        local named = SG_BY_NAME[item.name] or (definition and SG_BY_NAME[definition.name])
        local coded = SG_CODE[sequence]
        if coded and named and coded ~= named then
            if (named == SG_CODE.wdd or named == SG_CODE.wdsd) and (coded == SG_CODE.wdd or coded == SG_CODE.wdsd) then return coded end
            if named:sub(1, 8) == 'orbital_' and coded:sub(1, 8) == 'orbital_' then return coded end
            if named == 'gatling_sentry' and coded == 'machine_gun_sentry' then return coded end
        end
        return named or coded or SG_ICON[item.type] or '_unknown'
    end

    local function is_resupply_item(it, slug)
        if slug == 'resupply' then return true end
        if slug ~= '_unknown' then return false end
        local nm = type(it) == 'table' and type(it.name) == 'string' and it.name:lower() or ''
        return nm == 'resupply' or nm == 'ammorack' or nm == 'ammorack_presidentreward'
            or nm:find('resupply', 1, true) ~= nil
    end

    local function update(D, m, now, only_loadout, show_resupply)
        ensure_catalog(D, m and m.epoch or 0)
        local ok_sg, sg = pcall(D.stratagems)
        local sg_list = nil
        if ok_sg and type(sg) == 'table' then
            for i = 1, #sg do
                if sg[i] and sg[i].is_local then
                    sg_list = sg[i].stratagems
                    break
                end
            end
        end
        if type(sg_list) ~= 'table' then
            S.count = 0
            S.all_codes_n = 0
            return S.items, 0
        end

        local cn = 0
        for i = 1, #sg_list do
            local it = sg_list[i]
            local ty = it and it.type
            local d = ty and S.cat and S.cat[ty]
            local sequence = d and code_key(d.code)
            local slug = it and resolve_slug(it, d, sequence)
            S.resolved[i] = slug
            if sequence then
                cn = cn + 1
                local rec = S.all_codes[cn]
                if not rec then rec = {}; S.all_codes[cn] = rec end
                rec.code = sequence
                rec.slug = slug
                rec.raw_name = it.name or d.name
                rec.ready = (it.ready == true)
            end
        end
        S.all_codes_n = cn

        local want_resup = (show_resupply ~= false)
        local max_show = only_loadout and 6 or 7
        local out_n = 0
        local resup_added = false
        -- Pass 1: equipped loadout stratagems; Pass 2: Resupply; Pass 3: other granted stratagems (when only_loadout=false)
        local max_pass = only_loadout and (want_resup and 2 or 1) or 3
        for pass = 1, max_pass do
            for i = 1, #sg_list do
                local it = sg_list[i]
                if it and it.type then
                    local is_lo = (it.loadout == true)
                    local slug = S.resolved[i]
                    local is_res = is_resupply_item(it, slug)
                    local take = false
                    if pass == 1 then
                        take = is_lo
                    elseif pass == 2 then
                        take = want_resup and (not is_lo) and is_res and (not resup_added)
                    else
                        take = (not is_lo) and (not is_res)
                    end
                    if take then
                        if is_res then
                            slug = 'resupply'
                            resup_added = true
                        end
                        out_n = out_n + 1
                        if out_n <= max_show then
                            local slot = S.items[out_n]
                            local key = tostring(it.type) .. ':' .. tostring(i)
                            local cd_left = math.max(0, tonumber(it.cooldown_left) or 0)
                            local cooling = (it.ready ~= true) and (cd_left > 0.05)

                            if cooling then
                                local known_tot = math.max(tonumber(it.last_cooldown) or 0, tonumber(it.cooldown_base) or 0)
                                local obs = S.cd_max[key] or 0
                                if cd_left > obs then obs = cd_left end
                                S.cd_max[key] = obs
                                local total = known_tot > 0.5 and math.max(known_tot, obs) or math.max(obs, 1)
                                slot.cd_frac = clamp(cd_left / total, 0.01, 1)
                                slot.ready_frac = 1 - slot.cd_frac
                                slot.timer_str = fmt_timer(cd_left)
                                S.prev_cooling[key] = true
                            else
                                if S.prev_cooling[key] then
                                    S.prev_cooling[key] = false
                                    S.ping_at[key] = now
                                end
                                S.cd_max[key] = nil
                                slot.cd_frac = 0
                                slot.ready_frac = 1
                                slot.timer_str = ''
                            end

                            local ping_age = S.ping_at[key] and (now - S.ping_at[key]) or 99
                            local uses_n = (type(it.uses) == 'number') and math.max(0, math.floor(it.uses + 0.5)) or nil
                            slot.ping_alpha = (ping_age >= 0 and ping_age < 0.45) and (1 - ping_age / 0.45) or 0
                            slot.slug = slug
                            slot.offensive = is_offensive(slug, it)
                            slot.col = COL_WHITE
                            slot.ready = (it.ready == true)
                            slot.cooling = cooling
                            slot.cd_left = cd_left
                            slot.uses = uses_n
                            slot.show_uses = has_limited_uses(slug, it)
                            slot.exhausted = (not cooling) and (it.ready ~= true) and (it.unlimited ~= true) and (uses_n == 0)
                        end
                    end
                end
            end
        end

        S.count = math.min(out_n, max_show)
        return S.items, S.count
    end

    local function kb_down(name)
        local inp = S.inp
        local id = inp.ids[name]
        if id == nil or not inp.fn_btn then return false end
        local ok, v = pcall(inp.fn_btn, id)
        return ok and (v == true or (type(v) == 'number' and v > 0.5)) or false
    end

    local KEY_DIRS = {
        { 'w', 'w', false }, { 'a', 'a', false }, { 's', 's', false }, { 'd', 'd', false },
        { 'up', 'w', true }, { 'left', 'a', true }, { 'down', 's', true }, { 'right', 'd', true },
    }
    local SEQ_TMP = {}

    local function step_held(me, now, lang)
        local inp = S.inp
        if not inp.init then
            inp.init = true
            local SR = rawget(_G, 'stingray')
            local K = type(SR) == 'table' and SR.Keyboard or nil
            if type(K) == 'table' then
                local fi = (type(K.button_index) == 'function' and K.button_index)
                        or (type(K.button_id) == 'function' and K.button_id)
                local fb = type(K.button) == 'function' and K.button or nil
                if fi and fb then
                    inp.fn_idx, inp.fn_btn = fi, fb
                    local kn = { 'w', 'a', 's', 'd', 'up', 'left', 'down', 'right',
                                 'left ctrl', 'right ctrl', 'tab', 'caps lock', 'g' }
                    for i = 1, #kn do
                        local ok, bid = pcall(fi, kn[i])
                        if ok and bid ~= nil then inp.ids[kn[i]] = bid end
                    end
                end
            end
        end

        if inp.fn_btn then
            local ctrl_down = kb_down('left ctrl') or kb_down('right ctrl') or kb_down('tab') or kb_down('caps lock')
            if ctrl_down then inp.ctrl_at = now end

            local g_now = kb_down('g')
            if g_now and not inp.prev['g'] then inp.g_at = now end
            inp.prev['g'] = g_now

            for i = 1, #KEY_DIRS do
                local kd = KEY_DIRS[i]
                local down = kb_down(kd[1])
                if down and not inp.prev[kd[1]] then
                    if now - inp.last_t > 2.2 then inp.buf_n = 0 end
                    local bn = inp.buf_n
                    if bn >= 12 then
                        local b0 = inp.buf[1]
                        for j = 1, 11 do inp.buf[j] = inp.buf[j + 1] end
                        inp.buf[12] = b0
                        bn = 11
                    end
                    bn = bn + 1
                    inp.buf_n = bn
                    local e = inp.buf[bn]
                    e.dir = kd[2]
                    e.t = now
                    e.arrow = kd[3]
                    e.ctrl = ctrl_down or ((now - inp.ctrl_at) <= 0.65)
                    inp.last_t = now

                    local best, best_len, best_ready = nil, 0, false
                    for c_i = 1, S.all_codes_n do
                        local rec = S.all_codes[c_i]
                        local clen = #rec.code
                        if clen >= 2 and clen <= bn then
                            local start = bn - clen + 1
                            local any_hint = false
                            for k = start, bn do
                                local bk = inp.buf[k]
                                SEQ_TMP[k - start + 1] = bk.dir
                                if bk.arrow or bk.ctrl then any_hint = true end
                            end
                            for k = clen + 1, #SEQ_TMP do SEQ_TMP[k] = nil end
                            if table.concat(SEQ_TMP) == rec.code then
                                local span = inp.buf[bn].t - inp.buf[start].t
                                if any_hint or span <= clen * 0.42 then
                                    if clen > best_len or (clen == best_len and rec.ready and not best_ready) then
                                        best, best_len, best_ready = rec, clen, rec.ready
                                    end
                                end
                            end
                        end
                    end
                    if best then
                        inp.cand = { slug = best.slug, raw_name = best.raw_name, at = now }
                    end
                end
                inp.prev[kd[1]] = down
            end
        end

        local w = type(me) == 'table' and me.weapon or nil
        local holding = (w ~= nil) and (w.slot == 'held_item' or w.slot == 'slot_0c')
        local held = S.held
        if holding then
            local cand = inp.cand
            if cand and (now - cand.at) <= 2.2 and (not held.active or cand.at > held.at) then
                held.active = true
                held.slug = cand.slug
                held.name = slug_label(cand.slug, cand.raw_name, lang)
                held.at = cand.at
                inp.cand = nil
                inp.buf_n = 0
            elseif not held.was_holding and not held.active then
                if (now - inp.ctrl_at) <= 3.0 and (now - inp.g_at) > 0.65 then
                    held.active = true
                    held.slug = nil
                    held.name = (lang == 2) and 'STRATAGEM' or '战备球'
                    held.at = now
                end
            end
        else
            held.active = false
            held.slug = nil
            held.name = ''
        end
        held.was_holding = holding
        return held
    end

    return {
        update = update,
        step_held = step_held,
        reset = reset,
    }
end

return M
