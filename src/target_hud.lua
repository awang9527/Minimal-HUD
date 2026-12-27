-- Minimal Tactical HUD v2.0 — World-Space Minimalist Tiered Enemy Target Health Bar
-- Supports HD2 Data Hub 0.7.0:
--   1) Event-driven combat tracking (entity_damaged / entity_zone_damaged / entity_killed / entity_died)
--   2) Q-marked enemy tracking via D.marks() (shows 3D HP bar on marked enemies before firing)
--   3) Live armor / limb damage zone sub-bar via e.zones & entity_zone_damaged (0 extra polling)
-- Tracks target live in 3D via UnitSynchronizer + projects health bar cleanly above/near the monster.
-- Per-tier toggleable switches: Tier 1 Light/Chaff, Tier 2 Medium/Specialist, Tier 3 Heavy/Elite, Tier 4 Boss/Massive.
local M = {}

local function finite(v)
    return type(v) == 'number' and v == v and v > -1e9 and v < 1e9
end

local function clamp(v, lo, hi)
    if not finite(v) then return lo end
    if v < lo then return lo elseif v > hi then return hi end
    return v
end

local function safe_call(fn, a, b, c)
    if type(fn) ~= 'function' then return nil end
    local ok, v
    if c ~= nil then
        ok, v = pcall(fn, a, b, c)
    elseif b ~= nil then
        ok, v = pcall(fn, a, b)
    elseif a ~= nil then
        ok, v = pcall(fn, a)
    else
        ok, v = pcall(fn)
    end
    if ok then return v end
    return nil
end

-- Official 3-faction enemy catalog: { en, zh, tier (1=Light, 2=Medium, 3=Heavy, 4=Boss) }
local ENEMY_BY_HEX = {
    -- Terminids / 终结族
    ['8FF0A839830A7692'] = { 'Scavenger',               '食腐虫',           1 },
    ['9A8A3AAE287B230C'] = { 'Scavenger',               '食腐虫',           1 },
    ['DFBACBD977A948DC'] = { 'Scavenger',               '食腐虫',           1 },
    ['51EEA86BF6997E4E'] = { 'Scavenger',               '食腐虫',           1 },
    ['DB964631BE1CF501'] = { 'Spore Burst Scavenger',   '孢子食腐虫',       1 },
    ['8AB62629DB3D6AC8'] = { 'Noxious Scavenger',       '毒瘴食腐虫',       1 },
    ['AAB438596F5E8FD9'] = { 'Pouncer',                 '猛扑虫',           1 },
    ['D9511E9F6BD62E3F'] = { 'Hunter',                  '追猎虫',           1 },
    ['3D0E03E2D574E1CA'] = { 'Hunter',                  '追猎虫',           1 },
    ['5CA832447445C0BA'] = { 'Hunter',                  '追猎虫',           1 },
    ['1F0A91729C0004E0'] = { 'Spore Burst Hunter',      '孢子追猎虫',       1 },
    ['883401AF2A98A5F6'] = { 'Predator Hunter',         '掠食追猎虫',       1 },
    ['72A83E49CED6DB3D'] = { 'Bile Spitter',            '腐蚀吐沫虫',       1 },
    ['F0B26FA925812D00'] = { 'Shrieker',                '尖啸虫',           1 },
    ['64090088502435DD'] = { 'Shrieker',                '尖啸虫',           1 },

    ['BE39E313A1E46BB9'] = { 'Warrior',                 '武斗虫',           2 },
    ['EACEE39FA017B495'] = { 'Warrior',                 '武斗虫',           2 },
    ['32541FC4EC7C9CDC'] = { 'Warrior',                 '武斗虫',           2 },
    ['4E97FB073BDC7A4B'] = { 'Warrior',                 '武斗虫',           2 },
    ['B2A6FA1E4284C7E6'] = { 'Alpha Warrior',           '狂暴武斗虫',       2 },
    ['10081ACEF6163EF6'] = { 'Bile Warrior',            '腐蚀武斗虫',       2 },
    ['A35207C6F2150806'] = { 'Rupture Warrior',         '钻地武斗虫',       2 },
    ['728421351D440EBC'] = { 'Spore Burst Warrior',     '孢子武斗虫',       2 },
    ['A1F37BF2A40FBDE4'] = { 'Hive Guard',              '虫巢守卫',         2 },
    ['D522FD4748D443A5'] = { 'Brood Commander',         '虫族指挥官',       2 },
    ['F79CD8BB654397DF'] = { 'Alpha Commander',         '阿尔法指挥官',     2 },
    ['CC7022FDD172089B'] = { 'Nursing Spewer',          '抚育喷涌虫',       2 },
    ['6021E22338333D88'] = { 'Nursing Spewer',          '抚育喷涌虫',       2 },
    ['CCAE5264ACD591B7'] = { 'Bile Spewer',             '腐蚀喷涌虫',       2 },
    ['36AA99CCE5E60146'] = { 'Bile Spewer',             '腐蚀喷涌虫',       2 },
    ['A381A11C07D3EB94'] = { 'Rupture Spewer',          '钻地喷涌虫',       2 },
    ['662A7907531B45E5'] = { 'Noxious Spewer',          '毒瘴喷涌虫',       2 },
    ['F540CA9D9D4A422E'] = { 'Stalker',                 '追踪虫',           2 },
    ['D1E990BAF22D5A52'] = { 'Predator Stalker',        '掠食追踪虫',       2 },

    ['1A7FCDFF98C664B0'] = { 'Charger',                 '强袭虫',           3 },
    ['A05BD1EC67B3AC4C'] = { 'Charger Behemoth',        '巨兽级强袭虫',     3 },
    ['3AFF5FD7D5450B99'] = { 'Charger Behemoth',        '巨兽级强袭虫',     3 },
    ['6B202392F4AB605E'] = { 'Spore Charger',           '腐蚀强袭虫',       3 },
    ['0AB7B92B131C228C'] = { 'Rupture Charger',         '钻地强袭虫',       3 },
    ['DCF8E74212FBEE3B'] = { 'Impaler',                 '穿刺虫',           3 },
    ['960B48A421A3FAAA'] = { 'Dragonroach',             '蟑龙',             3 },

    ['9E2E17F2CCCCAFDD'] = { 'Bile Titan',              '吐酸泰坦',         4 },
    ['EF04CB84D097A497'] = { 'Spore Burst Bile Titan',  '孢子泰坦',         4 },
    ['D465D9C7F77A07CB'] = { 'Hive Lord',               '霸王虫',           4 },

    -- Automatons / 机器人
    ['AE57FCDB49F74E98'] = { 'Trooper',                 '装甲兵',           1 },
    ['FB9937035D652C43'] = { 'Trooper',                 '装甲兵',           1 },
    ['4019623142351CB6'] = { 'Trooper',                 '装甲兵',           1 },
    ['7B48CACDBACB3881'] = { 'Trooper',                 '装甲兵',           1 },
    ['7ECE5304F868F6B3'] = { 'Trooper',                 '装甲兵',           1 },
    ['9F57782F00E6ED20'] = { 'Incendiary Trooper',      '燃烧装甲兵',       1 },
    ['AF0F9B3A163787A5'] = { 'Jet Brigade Trooper',     '喷气装甲兵',       1 },
    ['B056F8FC74AB9D94'] = { 'Rocket Trooper',          '火箭筒奇袭者',     1 },
    ['257D805CAA7E0FC4'] = { 'Shotgun Trooper',         '霰弹枪步兵',       1 },
    ['257D805CAA7E10C0'] = { 'Shotgun Trooper',         '霰弹枪步兵',       1 },
    ['82A87AD8D595B2BA'] = { 'Pyro Trooper',            '炙焰装甲兵',       1 },
    ['64BA5F030B114EC1'] = { 'Raider',                  '奇袭者',           1 },
    ['B4ED319B39F5457B'] = { 'MG Raider',               '机枪奇袭者',       1 },
    ['A4552F97033392F4'] = { 'Jet Brigade MG Raider',   '喷气机枪奇袭者',   1 },
    ['089833D2880D9E06'] = { 'Incendiary MG Raider',    '燃烧机枪奇袭者',   1 },
    ['E683D2CA5618D74A'] = { 'Incendiary Raider',       '燃烧奇袭者',       1 },
    ['2A12104F2853AE16'] = { 'Rocket Raider',           '火箭奇袭者',       1 },
    ['09DFB04B2E578BC3'] = { 'Incendiary Rocket Raider','燃烧火箭奇袭者',   1 },
    ['30CF04B2EC8C9BD4'] = { 'Scout Raider',            '侦察奇袭者',       1 },
    ['856E9710E45E760F'] = { 'Jet Brigade Raider',      '特攻奇袭者',       1 },
    ['A71AAFD82C6EBC92'] = { 'Commissar',               '机械统帅',         1 },
    ['1B5B9AC4F96B36E5'] = { 'Incendiary Commissar',    '燃烧机械统帅',     1 },
    ['215CE160A17BE4CD'] = { 'Jet Brigade Commissar',   '喷气机械统帅',     1 },
    ['0002BA767DF856F3'] = { 'Marauder',                '劫掠者',           1 },
    ['D8CBC4A807A6D035'] = { 'Brawler',                 '乱斗者',           1 },

    ['F8131632AA867107'] = { 'Scout Strider',           '侦察纵步者',       2 },
    ['9076EEED17FCEE35'] = { 'Reinforced Scout Strider','强化侦察纵步者',   2 },
    ['A6A68D8AF177F3A1'] = { 'Berserker',               '狂暴者',           2 },
    ['54E107DACF6929CB'] = { 'Berserker',               '狂暴者',           2 },
    ['D5792F6856B06BA4'] = { 'Jet Brigade Berserker',   '喷气狂暴者',       2 },
    ['B5DBC0C240C921AD'] = { 'Incendiary Berserker',    '燃烧狂暴者',       2 },
    ['AE63E525853D7044'] = { 'Devastator',              '蹂躏者',           2 },
    ['C626D2BB495A202D'] = { 'Devastator',              '蹂躏者',           2 },
    ['FC8DEC78BE8AB47D'] = { 'Devastator',              '蹂躏者',           2 },
    ['91EBD77931110AFC'] = { 'Heavy Devastator',        '重型蹂躏者',       2 },
    ['B92435FBF60F0748'] = { 'Heavy Devastator',        '重型蹂躏者',       2 },
    ['F8B5A81A86D5D4EB'] = { 'Heavy Devastator',        '重型蹂躏者',       2 },
    ['9647B00CC3A9D36F'] = { 'Rocket Devastator',       '火箭蹂躏者',       2 },
    ['F66D0BAD8693779A'] = { 'Rocket Devastator',       '火箭蹂躏者',       2 },
    ['C9BCCCB0A54A82A4'] = { 'Incendiary Rocket Devastator', '燃烧火箭蹂躏者', 2 },
    ['BE743B2FAA3A6E26'] = { 'Jet Brigade Devastator',  '喷气蹂躏者',       2 },
    ['E0353177F1329573'] = { 'Conflagration Devastator','烈火蹂躏者',       2 },
    ['57EED0EAC346CD9D'] = { 'Incendiary Devastator',   '燃烧蹂躏者',       2 },
    ['58B2B86C11369241'] = { 'Incendiary MG Devastator','燃烧机枪蹂躏者',   2 },

    ['96BA14C9EBB49CE1'] = { 'Hulk',                    '巨型者',           3 },
    ['137988CEA16458E2'] = { 'Hulk Bruiser',            '巨型碾压者',       3 },
    ['137988CEA16458F7'] = { 'Hulk Bruiser',            '巨型碾压者',       3 },
    ['32CDEADA234FB8DF'] = { 'Jet Brigade Hulk Bruiser','喷气巨型碾压者',   3 },
    ['1897BDD32105D2DC'] = { 'Hulk Scorcher',           '巨型炙焰者',       3 },
    ['3E0537D606438FEA'] = { 'Hulk Scorcher',           '巨型炙焰者',       3 },
    ['E44EC9F9B3FE1D2A'] = { 'Jet Brigade Hulk Scorcher','喷气巨型炙焰者',  3 },
    ['1E66EE1F6F7FD00E'] = { 'Hulk Obliterator',        '巨型抹煞者',       3 },
    ['6DAB2EADF5D8B692'] = { 'Hulk Firebomber',         '巨型烈焰轰炸者',   3 },
    ['31BAE74D2F064D8D'] = { 'Annihilator Tank',        '湮灭坦克',         3 },
    ['53D8919D7B8ABD67'] = { 'Annihilator Tank',        '湮灭坦克',         3 },
    ['C6449FFD9EA3779C'] = { 'Shredder Tank',           '碎裂坦克',         3 },
    ['63DF3D07B7424588'] = { 'Barrager Tank',           '铁幕坦克',         3 },
    ['EF570293245A17C2'] = { 'War Strider',             '战争纵步者',       3 },
    ['282EB766C1FFA600'] = { 'Gunship',                 '炮舰',             3 },
    ['282EB766C1FFA6A1'] = { 'Gunship',                 '炮舰',             3 },
    ['98152772A72F7838'] = { 'Dropship',                '运输船',           3 },
    ['DB90077E76FA48AC'] = { 'Dropship',                '运输船',           3 },

    ['D37E8D120D2836E3'] = { 'Factory Strider',         '移动工厂',         4 },
    ['30F2DEE2333F227A'] = { 'Factory Strider',         '移动工厂',         4 },
    ['BC242702FB46B7E7'] = { 'Vox Engine',              '噪轰引擎',         4 },
    ['BC242702FB46BD78'] = { 'Vox Engine',              '噪轰引擎',         4 },

    -- Illuminate / 光能族
    ['44458A2C52B002FB'] = { 'Voteless',                '无票者',           1 },
    ['0ADC9F9173AD8E1D'] = { 'Voteless',                '无票者',           1 },
    ['78E1497571012C47'] = { 'Voteless',                '无票者',           1 },
    ['AC60E78435098C9D'] = { 'Watcher',                 '守望者',           1 },
    ['AC60E784350990BE'] = { 'Watcher',                 '守望者',           1 },
    ['CC188F0C80505C6C'] = { 'Wretch',                  '悲怜体',           1 },

    ['DA40BB347C7447F2'] = { 'Overseer',                '监视者',           2 },
    ['08E6FFC2474287BD'] = { 'Overseer',                '监视者',           2 },
    ['604A794EC45BB820'] = { 'Elevated Overseer',       '崇高监视者',       2 },
    ['E8F19A0AA958E46D'] = { 'Crescent Overseer',       '新月监视者',       2 },
    ['9D8827FED763650E'] = { 'Agitator',                '惑乱者',           2 },
    ['9D8827FED7636904'] = { 'Agitator',                '惑乱者',           2 },
    ['09FE0BE51A23396C'] = { 'Agitator',                '惑乱者',           2 },
    ['09FE0BE51A2339F8'] = { 'Agitator',                '惑乱者',           2 },
    ['CBB1BA3366009C3A'] = { 'Radical',                 '激进先锋',         2 },
    ['CBB1BA336600A118'] = { 'Radical',                 '激进先锋',         2 },
    ['746A7F3BEDA32699'] = { 'Radical',                 '激进先锋',         2 },
    ['746A7F3BEDA32B98'] = { 'Radical',                 '激进先锋',         2 },
    ['34DFD23365472DD8'] = { 'Obtruder',                '突入者',           2 },
    ['34DFD23365472E9E'] = { 'Obtruder',                '突入者',           2 },
    ['20B9C7734DAEAD65'] = { 'Veracitor',               '证真者',           2 },

    ['67DC32DCA4F02D33'] = { 'Fleshmob',                '肉瘤体',           3 },
    ['965EAE5A51ACDD4A'] = { 'Harvester',               '猎杀器',           3 },
    ['D63FCBFF0851B7AF'] = { 'Harvester',               '猎杀器',           3 },
    ['19E18B46EC55D94A'] = { 'Stingray',                '刺魟',             3 },
    ['19E18B46EC55D988'] = { 'Stingray',                '刺魟',             3 },
    ['74E2285C01DA4F71'] = { 'Warp Ship',               '增援穿梭舰',       3 },
    ['74E2285C01DA58AC'] = { 'Warp Ship',               '穿梭舰',           3 },
    ['905809A4C28D8A45'] = { 'Crusher',                 '粉碎者',           3 },
    ['453FE22C634EB30F'] = { 'Gatekeeper',              '御门者',           3 },

    ['F22D027B37BEEBAA'] = { 'Leviathan',               '利维坦',           4 },
    ['F22D027B37BEF107'] = { 'Leviathan',               '利维坦',           4 },
}

local ENEMY_ALIAS = {
    femaleagiator = 'agitator',
    femaleagitator = 'agitator',
    femaleradical = 'radical',
    hivelord = 'hivelord',
    incendiaryrockettrooper = 'incendiaryrocketraider',
    jammerfactorystrider = 'factorystrider',
    maleagitator = 'agitator',
    maleradical = 'radical',
    votelessheavy = 'voteless',
    votelesslight = 'voteless',
    votelessmedium = 'voteless',
}

local ENEMY_BY_LABEL = {}
for _, row in pairs(ENEMY_BY_HEX) do
    local k = row[1]:lower():gsub('[^a-z0-9]', '')
    if k ~= '' and not ENEMY_BY_LABEL[k] then
        ENEMY_BY_LABEL[k] = row
    end
end
ENEMY_BY_LABEL.warrior = { 'Warrior', '武斗虫', 2 }
-- Update 8.0.0 ("Wings of Annihilation", Dec 8) new Automaton units
ENEMY_BY_LABEL.cyborghound       = { 'Cyborg Hound',       '机械猎犬',   1 }
ENEMY_BY_LABEL.hound             = { 'Cyborg Hound',       '机械猎犬',   1 }
ENEMY_BY_LABEL.autonomousstrafer = { 'Autonomous Strafer', '自动扫射机', 3 }
ENEMY_BY_LABEL.strafer           = { 'Autonomous Strafer', '自动扫射机', 3 }
ENEMY_BY_LABEL.siegecruiser      = { 'Siege Cruiser',      '攻城巡洋舰', 4 }
ENEMY_BY_LABEL.fleetcarrier      = { 'Fleet Carrier',      '舰队航母',   4 }

local KW_BOSS = { 'titan', 'hive lord', 'hivelord', 'factory strider', 'factorystrider', 'vox engine', 'leviathan', 'siege cruiser', 'fleet carrier' }
local KW_HEAVY = {
    'charger', 'impaler', 'dragonroach', 'hulk', 'tank', 'war strider', 'warstrider',
    'gunship', 'dropship', 'harvester', 'fleshmob', 'stingray', 'warp ship', 'warpship',
    'crusher', 'gatekeeper', 'strafer',
}
local KW_MEDIUM = {
    'devastator', 'berserker', 'strider', 'spewer', 'commander', 'stalker', 'guard',
    'warrior', 'overseer', 'agitator', 'radical', 'obtruder', 'veracitor',
}

-- Non-creature destructible spawners, bug holes, nests & structures (never display enemy health bar)
local SKIP_HEX = {
    ['2E454BD4D24EB04A'] = true, -- bug_nest_hole
    ['3B3327050E8C2C23'] = true, -- bug_nest_hole
    ['4CAA534EDAB20521'] = true, -- bug_nest_hole
    ['A83587CBFF25C79E'] = true, -- bug_nest_hole
    ['D6A27ADB179AD4FF'] = true, -- bug_nest_hole
    ['095686275A113614'] = true, -- shrieker_nest
    ['20C0A84619A68F1D'] = true, -- stalker_lair
    ['4776A1CF3F19A13B'] = true, -- stalker_lair
    ['06D3C4720E642FC1'] = true, -- purge_hatchery
    ['A2A86454F67FBC47'] = true, -- fabricator_building
    ['A57AE2A703C02899'] = true, -- fabricator_building
}

local KW_IGNORE = {
    'bughole', 'bug hole', 'bug nest', 'spawner', 'demolish', 'demolition',
    'fabricator', 'outpost', 'hatchery', 'stalker lair', 'shrieker nest',
    'spore spewer', 'spore tower', 'monolith', 'broadcast', 'detector tower',
    'jammer', 'structure', 'building', 'destructible', 'objective', 'nest',
    '巢穴', '虫巢', '虫洞', '拆除', '据点', '孵化', '孢子塔', '菌塔', '干扰塔', '探测塔', '广播塔',
}

local TIER_LBL_ZH = { '轻型', '中型', '重甲', '巨兽' }
local TIER_LBL_EN = { 'LIGHT', 'MEDIUM', 'HEAVY', 'BOSS' }

local COL = {
    INVIS  = { 0, 0, 0, 0 },
    SHADOW = { 10, 12, 16, 120 },
    WHITE  = { 234, 238, 242 },
    MUTED  = { 184, 192, 200 },
    TRACK  = { 150, 158, 166 },
    WARN   = { 242, 178, 72 },
    DANGER = { 236, 78, 72 },
    GHOST  = { 248, 172, 156 },
    DIMRED = { 172, 58, 56 },
    ARMOR  = { 138, 204, 236 },
    MARK   = { 246, 212, 98 },
}

-- Canonical base max_health fallback for freshly Q-marked Heavy/Boss enemies before first damage event
local CANON_MAX_HP = {
    ['Charger'] = 2400, ['Charger Behemoth'] = 3000, ['Spore Charger'] = 2400, ['Rupture Charger'] = 2400,
    ['Impaler'] = 1700, ['Dragonroach'] = 2400,
    ['Bile Titan'] = 6000, ['Spore Burst Bile Titan'] = 6000, ['Hive Lord'] = 15000,
    ['Hulk'] = 1800, ['Hulk Bruiser'] = 1800, ['Jet Brigade Hulk Bruiser'] = 1800,
    ['Hulk Scorcher'] = 1800, ['Jet Brigade Hulk Scorcher'] = 1800,
    ['Hulk Obliterator'] = 1800, ['Hulk Firebomber'] = 1800,
    ['Annihilator Tank'] = 3000, ['Shredder Tank'] = 3000, ['Barrager Tank'] = 2100,
    ['War Strider'] = 3500, ['Gunship'] = 700, ['Dropship'] = 2500,
    ['Factory Strider'] = 10000, ['Vox Engine'] = 10000,
    ['Fleshmob'] = 6000, ['Harvester'] = 3000, ['Stingray'] = 800,
    ['Warp Ship'] = 2500, ['Crusher'] = 3000, ['Gatekeeper'] = 3000,
    ['Leviathan'] = 15000,
    ['Autonomous Strafer'] = 900, ['Siege Cruiser'] = 12000, ['Fleet Carrier'] = 15000,
}

-- Localized armor / limb zone names (matches HD2 Data Hub 0.7.0 zone_names)
local ZONE_LABEL = {
    head = { 'HEAD', '头部' },
    head_armor = { 'HEAD ARMOR', '头甲' },
    helmet = { 'HELMET', '头盔' },
    face = { 'FACE', '面部' },
    eye = { 'EYE', '眼部' },
    front_armor = { 'FRONT ARMOR', '前甲' },
    front_top_armor = { 'TOP ARMOR', '顶甲' },
    hull_front = { 'FRONT HULL', '前车体' },
    back_armor = { 'BACK ARMOR', '背甲' },
    left_armor = { 'L.ARMOR', '左侧甲' },
    right_armor = { 'R.ARMOR', '右侧甲' },
    hips_armor = { 'HIP ARMOR', '胯甲' },
    left_arm_armor = { 'L.ARM ARMOR', '左臂甲' },
    right_arm_armor = { 'R.ARM ARMOR', '右臂甲' },
    left_leg_armor_upper = { 'L.LEG ARMOR', '左腿甲' },
    left_leg_armor_lower = { 'L.LEG ARMOR', '左腿甲' },
    right_leg_armor_upper = { 'R.LEG ARMOR', '右腿甲' },
    right_leg_armor_lower = { 'R.LEG ARMOR', '右腿甲' },
    back_leg_armor_lower = { 'REAR LEG ARMOR', '后腿甲' },
    left_gun = { 'L.GUN', '左炮' },
    right_gun = { 'R.GUN', '右炮' },
    left_gun_weakspot = { 'L.GUN WEAK', '左炮弱点' },
    right_gun_weakspot = { 'R.GUN WEAK', '右炮弱点' },
    gun = { 'TURRET', '主炮' },
    left_rocket = { 'L.ROCKET', '左火箭巢' },
    right_rocket = { 'R.ROCKET', '右火箭巢' },
    rocket_lower = { 'ROCKET POD', '火箭巢' },
    vents = { 'VENTS', '散热口' },
    weakspot = { 'WEAKSPOT', '弱点' },
    left_arm_weakspot = { 'L.ARM WEAK', '左臂弱点' },
    right_arm_weakspot = { 'R.ARM WEAK', '右臂弱点' },
    shield = { 'SHIELD', '护盾' },
    jetpack = { 'JETPACK', '喷气包' },
    backpack = { 'BACKPACK', '背包' },
    battery = { 'BATTERY', '电池' },
    engine_rear = { 'ENGINE', '引擎' },
    l_engine = { 'L.ENGINE', '左引擎' },
    r_engine = { 'R.ENGINE', '右引擎' },
    canopy = { 'CANOPY', '驾驶舱' },
    left_track = { 'L.TRACK', '左履带' },
    right_track = { 'R.TRACK', '右履带' },
    tracks = { 'TRACKS', '履带' },
    left_arm = { 'L.ARM', '左臂' },
    right_arm = { 'R.ARM', '右臂' },
    arm_l = { 'L.ARM', '左臂' },
    arm_r = { 'R.ARM', '右臂' },
    arm_left = { 'L.ARM', '左臂' },
    arm_right = { 'R.ARM', '右臂' },
    left_lower_arm = { 'L.ARM', '左前臂' },
    right_lower_arm = { 'R.ARM', '右前臂' },
    left_leg = { 'L.LEG', '左腿' },
    right_leg = { 'R.LEG', '右腿' },
    leg_l = { 'L.LEG', '左腿' },
    leg_r = { 'R.LEG', '右腿' },
    leg_left = { 'L.LEG', '左腿' },
    leg_right = { 'R.LEG', '右腿' },
    left_upper_leg = { 'L.LEG', '左腿' },
    left_lower_leg = { 'L.LEG', '左腿' },
    right_upper_leg = { 'R.LEG', '右腿' },
    right_lower_leg = { 'R.LEG', '右腿' },
    back_leg = { 'REAR LEG', '后腿' },
    back_upper_leg = { 'REAR LEG', '后腿' },
    back_lower_leg = { 'REAR LEG', '后腿' },
    left_wing = { 'L.WING', '左翼' },
    right_wing = { 'R.WING', '右翼' },
    l_wing = { 'L.WING', '左翼' },
    r_wing = { 'R.WING', '右翼' },
    top_wing = { 'TOP WING', '上翼' },
    bottom_wing = { 'LOW WING', '下翼' },
    wings = { 'WINGS', '翼部' },
    l_claw = { 'L.CLAW', '左爪' },
    r_claw = { 'R.CLAW', '右爪' },
    l_pincer = { 'L.PINCER', '左螯' },
    r_pincer = { 'R.PINCER', '右螯' },
    pods = { 'PODS', '荚舱' },
    torso = { 'TORSO', '躯干' },
    inner_torso = { 'CORE', '核心' },
    chest_left = { 'L.CHEST', '左胸' },
    chest_right = { 'R.CHEST', '右胸' },
    torso_left = { 'L.TORSO', '左躯干' },
    torso_right = { 'R.TORSO', '右躯干' },
    front_body = { 'FRONT', '前体' },
    back_body = { 'REAR', '尾部' },
    body_rear = { 'REAR', '尾部' },
    pelvis = { 'PELVIS', '骨盆' },
    hips = { 'HIPS', '胯部' },
}

local ZONE_GENERIC = { all = true, body = true, damageable = true, boss = true }

local function zone_labels(raw_name)
    if type(raw_name) ~= 'string' or raw_name == '' then
        return 'PART', '部位'
    end
    local lo = raw_name:lower()
    local row = ZONE_LABEL[lo]
    if row then return row[1], row[2] end
    if lo:sub(1, 5) == 'zone_' then
        return 'ARMOR', '部位护甲'
    end
    if lo:find('armor', 1, true) then return 'ARMOR', '护甲' end
    if lo:find('weak', 1, true) then return 'WEAKSPOT', '弱点' end
    if lo:find('gun', 1, true) or lo:find('turret', 1, true) then return 'TURRET', '炮塔' end
    if lo:find('leg', 1, true) then return 'LEG', '腿部' end
    if lo:find('arm', 1, true) then return 'ARM', '臂部' end
    if lo:find('head', 1, true) then return 'HEAD', '头部' end
    if lo:find('wing', 1, true) then return 'WING', '翼部' end
    if lo:find('engine', 1, true) then return 'ENGINE', '引擎' end
    if lo:find('shield', 1, true) then return 'SHIELD', '护盾' end
    if lo:find('vent', 1, true) then return 'VENTS', '散热口' end
    local clean = lo:gsub('_', ' '):upper()
    if #clean > 14 then clean = clean:sub(1, 14) end
    return clean, '部位'
end

local function pick_best_zone(zones)
    if type(zones) ~= 'table' or #zones == 0 then return nil end
    local best, best_score = nil, -1
    for i = 1, #zones do
        local z = zones[i]
        if type(z) == 'table' then
            local dmg = tonumber(z.damage) or 0
            local dest = (z.destroyed == true)
            local aft = tonumber(z.after)
            local mx = tonumber(z.max)
            if (dmg > 0 or dest) and (aft ~= nil) and (mx == nil or mx > 0) then
                local nm = type(z.name) == 'string' and z.name:lower() or ''
                local spec = (nm ~= '' and not ZONE_GENERIC[nm] and nm:sub(1, 5) ~= 'zone_') and 10000 or 0
                local score = spec + (dest and 5000 or 0) + dmg
                if score > best_score then
                    best_score = score
                    best = z
                end
            end
        end
    end
    return best
end

local TIER_COL = {
    [1] = COL.MUTED,
    [2] = COL.WHITE,
    [3] = COL.WARN,
    [4] = COL.DANGER,
}

local function match_kw(s, list)
    for i = 1, #list do
        if s:find(list[i], 1, true) then return true end
    end
    return false
end

local function valid_label(v)
    if type(v) ~= 'string' then return nil end
    local s = v:match('^%s*(.-)%s*$')
    if not s or #s < 2 or #s > 80 or s:find('/', 1, true) or s:find([[\]], 1, true)
       or s:match('^0[xX]%x+$') ~= nil or s:match('^%d+$') ~= nil then
        return nil
    end
    local lo = s:lower()
    if lo == 'enemy' or lo == 'unknown' or lo == 'unresolved'
       or s == '敌人' or s == '敵人' or s == '未知' then
        return nil
    end
    return s
end

local function norm_hex(value)
    if type(value) ~= 'string' or value == '' then return nil end
    local key = value:upper():gsub('%s+', ''):gsub('^0X', '')
    if #key < 16 and key:match('^%x+$') then key = string.rep('0', 16 - #key) .. key end
    return key
end

local function lookup_enemy(e)
    if e.hole ~= nil then return nil end
    local row = nil
    if type(e.type) == 'string' and e.type ~= '' then
        local hx = norm_hex(e.type)
        if hx and SKIP_HEX[hx] then return nil end
        row = ENEMY_BY_HEX[hx]
    end
    local sem = type(e.semantic_id) == 'string' and e.semantic_id:lower() or nil
    if not row then
        local leaf = sem and sem:match('([^/]+)$') or nil
        local cands = { leaf, e.name, e.display_name }
        for i = 1, 3 do
            local c = cands[i]
            if type(c) == 'string' and c ~= '' then
                local k = c:lower():gsub('[^a-z0-9]', '')
                k = ENEMY_ALIAS[k] or k
                if k ~= '' and ENEMY_BY_LABEL[k] then
                    row = ENEMY_BY_LABEL[k]
                    break
                end
            end
        end
    end
    if row then
        return row[1], row[2], row[3]
    end
    -- Skip non-enemy kinds and destructible spawners/nests/structures
    if type(e.kind) == 'string' and e.kind ~= '' and e.kind ~= 'enemy' then
        return nil
    end
    local cands = { e.display_name, e.name, sem }
    for i = 1, 3 do
        local c = cands[i]
        if type(c) == 'string' and c ~= '' then
            local lo = c:lower():gsub('[_%-]+', ' ')
            if match_kw(lo, KW_IGNORE) then return nil end
        end
    end
    if type(e.zones) == 'table' then
        for i = 1, #e.zones do
            local zn = type(e.zones[i]) == 'table' and e.zones[i].name
            if type(zn) == 'string' and zn ~= '' then
                local lo = zn:lower():gsub('[_%-]+', ' ')
                if match_kw(lo, KW_IGNORE) then return nil end
            end
        end
    end
    -- Unknown / newly added enemy fallback: keywords then max_health bands
    local tier = nil
    for i = 1, 3 do
        local c = cands[i]
        if type(c) == 'string' and c ~= '' then
            local lo = c:lower():gsub('[_%-]+', ' ')
            if match_kw(lo, KW_BOSS) then tier = 4; break
            elseif match_kw(lo, KW_HEAVY) then tier = 3; break
            elseif match_kw(lo, KW_MEDIUM) then tier = 2; break end
        end
    end
    if not tier then
        local mh = tonumber(e.max_health) or tonumber(e.health_max) or tonumber(e.health) or 0
        if mh >= 5500 then tier = 4
        elseif mh >= 1500 then tier = 3
        elseif mh >= 400 then tier = 2
        else tier = 1 end
    end
    local fallback = valid_label(e.display_name) or valid_label(e.name)
    if not fallback and sem then
        local lf = sem:match('([^/]+)$')
        if lf and #lf >= 2 then fallback = lf:gsub('_', ' ') end
    end
    return fallback or 'HOSTILE', fallback or '敌方单位', tier
end

local function safe_call3(fn, a)
    if type(fn) ~= 'function' then return nil end
    local ok, x, y, z = pcall(fn, a)
    if ok then return x, y, z end
    return nil
end

local function fn_of(api, name)
    if type(api) ~= 'table' and type(api) ~= 'userdata' then return nil end
    local ok, fn = pcall(function() return api[name] end)
    if ok and type(fn) == 'function' then return fn end
    return nil
end

local function read_ud_xyz(p)
    return p.x, p.y, p.z
end

local function read_strike_id(s)
    return s.id or s.entity_id
end

local function read_strike_src(s)
    return s.source
end

local function strike_contains(s, vpos)
    return s:contains(vpos, 2)
end

-- Approximate vertical anchor height (meters above entity root) so bar floats cleanly above each enemy's body/head
local ENEMY_Z_OFF = {
    ['Scavenger'] = 1.05, ['Spore Burst Scavenger'] = 1.05, ['Noxious Scavenger'] = 1.05,
    ['Pouncer'] = 1.15, ['Bile Spitter'] = 1.10, ['Hunter'] = 1.50, ['Spore Burst Hunter'] = 1.50, ['Predator Hunter'] = 1.50,
    ['Shrieker'] = 1.35, ['Watcher'] = 1.35, ['Gunship'] = 1.80, ['Stingray'] = 1.80,
    ['Warrior'] = 1.70, ['Alpha Warrior'] = 1.75, ['Bile Warrior'] = 1.70, ['Rupture Warrior'] = 1.70, ['Spore Burst Warrior'] = 1.70,
    ['Hive Guard'] = 1.70, ['Nursing Spewer'] = 1.95, ['Bile Spewer'] = 1.95, ['Rupture Spewer'] = 1.95, ['Noxious Spewer'] = 1.95,
    ['Brood Commander'] = 2.25, ['Alpha Commander'] = 2.35, ['Stalker'] = 2.25, ['Predator Stalker'] = 2.30,
    ['Scout Strider'] = 2.85, ['Reinforced Scout Strider'] = 2.95,
    ['Charger'] = 2.35, ['Charger Behemoth'] = 2.45, ['Spore Charger'] = 2.45, ['Rupture Charger'] = 2.35,
    ['Impaler'] = 2.65, ['Dragonroach'] = 2.80, ['Fleshmob'] = 2.75,
    ['Annihilator Tank'] = 2.65, ['Shredder Tank'] = 2.65, ['Barrager Tank'] = 2.80,
    ['Dropship'] = 3.20, ['Warp Ship'] = 3.20,
    ['Hulk'] = 3.10, ['Hulk Bruiser'] = 3.10, ['Jet Brigade Hulk Bruiser'] = 3.10,
    ['Hulk Scorcher'] = 3.10, ['Jet Brigade Hulk Scorcher'] = 3.10,
    ['Hulk Obliterator'] = 3.10, ['Hulk Firebomber'] = 3.10,
    ['Crusher'] = 3.10, ['Gatekeeper'] = 3.10,
    ['War Strider'] = 3.90, ['Harvester'] = 4.70,
    ['Bile Titan'] = 5.80, ['Spore Burst Bile Titan'] = 5.80,
    ['Vox Engine'] = 5.20, ['Leviathan'] = 5.50,
    ['Factory Strider'] = 6.60, ['Hive Lord'] = 7.00,
    ['Cyborg Hound'] = 1.25, ['Autonomous Strafer'] = 2.00,
    ['Siege Cruiser'] = 6.50, ['Fleet Carrier'] = 7.50,
}

local TIER_Z_FALLBACK = { [1] = 1.80, [2] = 2.15, [3] = 2.85, [4] = 5.50 }

local function enemy_z_offset(en, tier)
    if type(en) == 'string' and ENEMY_Z_OFF[en] then
        return ENEMY_Z_OFF[en]
    end
    return TIER_Z_FALLBACK[tier] or 2.15
end

function M.new(E)
    local N  = type(E) == 'table' and E.Network or nil
    local G  = type(E) == 'table' and E.GameSession or nil
    local US = type(E) == 'table' and E.UnitSynchronizer or nil
    local U  = type(E) == 'table' and E.Unit or nil
    local V3 = type(E) == 'table' and E.Vector3 or nil

    local fn_sess   = fn_of(N, 'game_session')
    local fn_insess = fn_of(G, 'in_session')
    local fn_sync   = fn_of(G, 'unit_synchronizer')
    local fn_id2u   = fn_of(US, 'game_object_id_to_unit')
    local fn_ualive = fn_of(U, 'alive')
    local fn_unsgi  = fn_of(U, 'num_scene_graph_items')
    local fn_uwpos  = fn_of(U, 'world_position')
    local fn_v3el   = fn_of(V3, 'to_elements')
    local fn_v3x    = fn_of(V3, 'x')
    local fn_v3y    = fn_of(V3, 'y')
    local fn_v3z    = fn_of(V3, 'z')

    local st = {
        epoch = nil,
        subs = {},
        mark_hp = {},
        local_peer = nil,
        me_x = nil, me_y = nil, me_z = nil,
        aim_x = nil, aim_y = nil, aim_z = nil,
        last_now = 0,
        direct_only = true,
        marks_on = true,
        zones_on = true,
        tiers = { false, true, true, true },
        is_nade_hex = nil,
        is_nade_name = nil,
        boom = {},
        boom_i = 0,
        strike_tail = {},
        strike_next = 0,
        max_by_id = {},
        max_by_hex = {},
        -- Current target snapshot + smoothed screen anchor
        tgt = nil,
        sx = nil,
        sy = nil,
        disp_hp = -1,
        ghost_hp = -1,
        ghost_hold = 0,
        shown = false,
        prev_draw = {},
        draw_at = -99,
        marks_poll_at = -99,
        marks_prev_on = nil,
    }

    local col_pool, col_n = {}, 0
    local opt_txt = { size = 12, color = { 234, 238, 242, 238 }, align = 'left' }

    local function rgba(rgb, a)
        col_n = col_n + 1
        local c = col_pool[col_n]
        if not c then c = { 0, 0, 0, 0 }; col_pool[col_n] = c end
        c[1], c[2], c[3], c[4] = rgb[1], rgb[2], rgb[3], clamp(math.floor(a + 0.5), 0, 255)
        return c
    end

    local function set_txt_opt(sz, rgb, a, align, max_w)
        opt_txt.size = sz
        opt_txt.align = align or 'left'
        opt_txt.max_width = max_w
        local c = opt_txt.color
        c[1], c[2], c[3], c[4] = rgb[1], rgb[2], rgb[3], clamp(math.floor(a + 0.5), 0, 255)
        return opt_txt
    end

    local function xyz_of(p)
        if p == nil then return nil end
        local tp = type(p)
        if tp == 'table' then
            local x, y, z = p.x, p.y, p.z
            if finite(x) and finite(y) and finite(z) then return x, y, z end
            return nil
        end
        if tp ~= 'userdata' then return nil end
        if fn_v3el then
            local x, y, z = safe_call3(fn_v3el, p)
            if finite(x) and finite(y) and finite(z) then return x, y, z end
        end
        if fn_v3x and fn_v3y and fn_v3z then
            local x = safe_call(fn_v3x, p)
            local y = safe_call(fn_v3y, p)
            local z = safe_call(fn_v3z, p)
            if finite(x) and finite(y) and finite(z) then return x, y, z end
        end
        local ok, ux, uy, uz = pcall(read_ud_xyz, p)
        if ok and finite(ux) and finite(uy) and finite(uz) then return ux, uy, uz end
        return nil
    end

    local function event_id(event)
        if event.entity_id ~= nil then return event.entity_id end
        local entity = event.entity
        if type(entity) == 'table' then return entity.id or entity.entity_id end
        if type(entity) == 'number' or type(entity) == 'string' then return entity end
    end

    local function event_position(event)
        local pos = event.position or event.pos
        local left, depth, height = xyz_of(pos)
        if not left and type(event.entity) == 'table' then
            local entity = event.entity
            pos = entity.pos
            left, depth, height = xyz_of(pos)
            if not left then
                pos = entity.position
                if type(pos) == 'function' then pos = safe_call(pos, entity) end
                left, depth, height = xyz_of(pos)
            end
        end
        if not left then return nil end
        if type(pos) == 'table' then return pos end
        return { x = left, y = depth, z = height }
    end

    -- O(1) live 3D position update for the active damaged enemy (1 single unit lookup, 0 world scan)
    local function refresh_target_pos(t, eng_ok)
        if not (eng_ok and t and t.net_id ~= nil and fn_sess and fn_insess and fn_sync and fn_id2u and fn_uwpos) then
            return
        end
        local sess = safe_call(fn_sess)
        if not sess or safe_call(fn_insess, sess) ~= true then return end
        local sync = safe_call(fn_sync, sess)
        if not sync then return end
        local u = safe_call(fn_id2u, sync, t.net_id)
        if not u then return end
        if fn_ualive and safe_call(fn_ualive, u) ~= true then return end
        if fn_unsgi then
            local ns = safe_call(fn_unsgi, u)
            if not (finite(ns) and ns >= 1) then return end
        end
        local ux, uy, uz = xyz_of(safe_call(fn_uwpos, u, 1))
        if not ux then ux, uy, uz = xyz_of(safe_call(fn_uwpos, u, 0)) end
        if not ux then return end
        if math.abs(ux) > 4000 or math.abs(uy) > 4000 then return end
        if math.abs(ux) < 0.01 and math.abs(uy) < 0.01 and math.abs(uz) < 0.01 then return end
        -- Reject implausible single-frame despawn teleports
        if t.px then
            local dx, dy, dz = ux - t.px, uy - t.py, uz - t.pz
            if (dx * dx + dy * dy + dz * dz) > 625 then return end
        end
        t.px, t.py, t.pz = ux, uy, uz
        if st.me_x then
            local dx, dy, dz = ux - st.me_x, uy - st.me_y, uz - st.me_z
            t.dist = math.sqrt(dx * dx + dy * dy + dz * dz)
        end
    end

    local function fallback_pinhole(scr, aim, x, y, z)
        if type(aim) ~= 'table' or not aim.camera or not aim.forward then return nil end
        local camx, camy, camz = xyz_of(aim.camera)
        local fx, fy, fz = xyz_of(aim.forward)
        if not camx or not fx then return nil end
        local hl = math.sqrt(fx * fx + fy * fy)
        if hl < 0.05 then return nil end
        local vx, vy, vz = x - camx, y - camy, z - camz
        local d = vx * fx + vy * fy + vz * fz
        if d < 0.6 then return nil end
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

    local function project_pt(proj_fn, now, ep, world, scr, aim, wx, wy, wz)
        if type(proj_fn) == 'function' then
            local gx, gy = proj_fn(now, ep, world, scr, aim, wx, wy, wz)
            if finite(gx) and finite(gy) then return gx, gy end
        end
        return fallback_pinhole(scr, aim, wx, wy, wz)
    end

    local function tier_allowed(tier)
        return st.tiers[tier] == true
    end

    local function is_local_hit(e)
        if e.local_attacker == true or e.local_killer == true then return true end
        local ap = e.attacker_peer or e.killer_peer
        if ap ~= nil and st.local_peer ~= nil and tostring(ap) == tostring(st.local_peer) then
            return true
        end
        return false
    end

    local function is_throwable_attacker(e)
        if not st.direct_only then return false end
        local fn_hex = st.is_nade_hex
        if type(fn_hex) == 'function' then
            local at = e.attacker_type or e.killer_type
            if type(at) == 'string' and at ~= '' and fn_hex(norm_hex(at)) then return true end
        end
        local name = e.attacker_name or e.killer_name
        return type(name) == 'string' and type(st.is_nade_name) == 'function' and st.is_nade_name(name)
    end

    local function strike_hit(D, vpos)
        if not st.direct_only then return false end
        if not vpos then return false end
        if type(D) == 'table' and type(D.strikes) == 'function' then
            local list = safe_call(D.strikes)
            if type(list) == 'table' then
                for i = 1, #list do
                    local s = list[i]
                    local ok_s, src = pcall(read_strike_src, s)
                    if ok_s and src == 'stratagem' then
                        local ok_c, hit = pcall(strike_contains, s, vpos)
                        if ok_c and hit then return true end
                    end
                end
            end
        end
        local now = st.last_now
        for id, row in pairs(st.strike_tail) do
            if now >= row.due then
                st.strike_tail[id] = nil
            else
                local ok_s, src = pcall(read_strike_src, row.st)
                if ok_s and src == 'stratagem' then
                    local ok_c, hit = pcall(strike_contains, row.st, vpos)
                    if ok_c and hit then return true end
                end
            end
        end
        return false
    end

    local function boom_hit(vpos)
        if not st.direct_only then return false end
        if not (vpos and finite(vpos.x) and finite(vpos.y) and finite(vpos.z)) then return false end
        local now = st.last_now
        for i = 1, 16 do
            local b = st.boom[i]
            if b then
                if now - b.at > 1.2 then
                    st.boom[i] = nil
                else
                    local dx, dy, dz = vpos.x - b.x, vpos.y - b.y, vpos.z - b.z
                    if dx * dx + dy * dy + dz * dz <= 100 then return true end
                end
            end
        end
        return false
    end

    local function cache_max_hp(id, tp, mx)
        if not (finite(mx) and mx >= 1) then return end
        if id ~= nil then st.max_by_id[id] = mx end
        local hx = norm_hex(tp)
        if hx then
            local prev = st.max_by_hex[hx]
            if not prev or mx > prev then st.max_by_hex[hx] = mx end
        end
    end

    local function resolve_max_hp(id, tp, en, raw_mx, raw_hp, ent)
        if finite(raw_mx) and raw_mx >= 1 then return raw_mx end
        if type(ent) == 'table' and type(ent.max_health) == 'function' then
            local emx = safe_call(ent.max_health, ent)
            if finite(emx) and emx >= 1 then return emx end
        end
        if id ~= nil and st.max_by_id[id] then return st.max_by_id[id] end
        local hx = norm_hex(tp)
        if hx and st.max_by_hex[hx] then return st.max_by_hex[hx] end
        if type(en) == 'string' and CANON_MAX_HP[en] then
            local c = CANON_MAX_HP[en]
            if finite(raw_hp) and raw_hp > c then return raw_hp end
            return c
        end
        if finite(raw_hp) and raw_hp >= 1 then return raw_hp end
        return nil
    end

    local function record_zone(t, zones, now)
        if not (t and st.zones_on and type(zones) == 'table') then return end
        local z = pick_best_zone(zones)
        if not z then return end
        local zen, zzh = zone_labels(z.name)
        local zmx = tonumber(z.max)
        if not (finite(zmx) and zmx >= 1) then
            zmx = math.max(1, tonumber(z.before) or 1)
        end
        local zhp = clamp(tonumber(z.after) or 0, 0, zmx)
        local dest = (z.destroyed == true) or (zhp <= 0)
        t.zone = {
            index = z.index,
            en = zen,
            zh = zzh,
            hp = dest and 0 or zhp,
            max = zmx,
            destroyed = dest,
            seen = now,
        }
    end

    local function record_target(e, id, pos, is_kill, is_zone_only)
        local en, zh, tier = lookup_enemy(e)
        if not tier then return end
        local raw_mx = e.max_health or e.health_max
        if raw_mx then cache_max_hp(id, e.type, raw_mx) end
        if not tier_allowed(tier) then return end
        local now = st.last_now
        local t = st.tgt
        local is_new = (not t or t.id ~= id)
        if not is_new and t.dead_at then return end
        if is_new then
            t = { id = id }
            st.tgt = t
            st.sx, st.sy = nil, nil
            st.disp_hp = -1
            st.ghost_hp = -1
            st.ghost_hold = 0
        end
        t.en = en
        t.zh = zh
        t.tier = tier
        t.from_mark = false
        local nid = e.network_id
        if nid == nil and type(e.entity) == 'table' then nid = e.entity.network_id end
        if finite(nid) and nid > 0 and nid < 65536 then t.net_id = nid end

        local raw_hp = finite(e.health) and e.health or nil
        local mx = resolve_max_hp(id, e.type, en, raw_mx, raw_hp, e.entity) or t.max or 1
        if mx < 1 then mx = 1 end
        if raw_hp and raw_hp > mx then mx = raw_hp end
        t.max = mx
        cache_max_hp(id, e.type, mx)

        if is_kill then
            t.hp = 0
            t.dead_at = now
        elseif is_zone_only or raw_hp == nil then
            if raw_hp ~= nil then
                t.hp = clamp(raw_hp, 0, mx)
            elseif is_new or t.hp == nil then
                t.hp = mx
            end
            t.dead_at = (t.hp <= 0) and now or nil
        else
            t.hp = clamp(tonumber(e.health) or 0, 0, mx)
            t.dead_at = (t.hp <= 0) and now or nil
        end
        t.seen = now
        t.combat_at = now
        if e.zones then record_zone(t, e.zones, now) end

        -- Record 3D world position (event snapshot, fallback to live aim impact)
        local px, py, pz = nil, nil, nil
        if pos then px, py, pz = pos.x, pos.y, pos.z end
        if not px and not t.px and st.aim_x then
            px, py, pz = st.aim_x, st.aim_y, st.aim_z
        end
        if px then
            t.px, t.py, t.pz = px, py, pz
            if st.me_x then
                local dx, dy, dz = px - st.me_x, py - st.me_y, pz - st.me_z
                t.dist = math.sqrt(dx * dx + dy * dy + dz * dz)
            end
        end
    end

    local function sync_marks(D, now)
        local cur = st.tgt
        local enabled = st.marks_on and type(D) == 'table' and type(D.marks) == 'function'
        local toggled = (st.marks_prev_on ~= enabled)
        st.marks_prev_on = enabled
        if enabled and not toggled and (not cur or not cur.dead_at)
           and st.marks_poll_at and (now - st.marks_poll_at) < 0.048 then
            return
        end
        st.marks_poll_at = now
        local list = enabled and safe_call(D.marks) or nil
        if type(list) == 'table' then
            st.marks_at = now
        elseif enabled and st.marks_at and now - st.marks_at < 0.2 then
            return
        end
        if cur then cur.marked = false end
        local best
        for index = 1, type(list) == 'table' and #list or 0 do
            local mark = list[index]
            local id = type(mark) == 'table' and mark.enemy == true and event_id(mark)
            if id and (not finite(mark.age) or mark.age <= 22) then
                local same = cur and cur.id == id
                local sample = st.mark_hp[id]
                if same and (cur.dead_at or cur.combat_at) then
                    sample = sample or {}
                    sample.hp = cur.dead_at and 0 or cur.hp
                    st.mark_hp[id] = sample
                end
                local hp = finite(mark.health) and mark.health or nil
                if sample then
                    sample.seen = now
                    hp = math.min(sample.hp, hp or sample.hp)
                    sample.hp = hp
                end
                local life = mark.life
                if (life == nil or life == 0 or life == 1 or life == 'alive' or life == true) and (not hp or hp > 0) then
                    local pos = event_position(mark)
                    local dist
                    if pos and st.me_x then
                        local dx, dy, dz = pos.x - st.me_x, pos.y - st.me_y, pos.z - st.me_z
                        dist = math.sqrt(dx * dx + dy * dy + dz * dz)
                    end
                    if same and not cur.dead_at then
                        cur.marked = true
                        if hp then
                            cur.max = math.max(cur.max, hp)
                            cur.hp = hp
                        end
                        if pos then cur.px, cur.py, cur.pz, cur.dist = pos.x, pos.y, pos.z, dist end
                        if cur.from_mark then cur.seen = now end
                    end
                    if not best and pos and (not dist or dist <= 200) then
                        if same and tier_allowed(cur.tier) then
                            best = cur
                        else
                            local en, zh, tier = lookup_enemy(mark)
                            if tier and tier_allowed(tier) then
                                best = {id = id, en = en, zh = zh, tier = tier, hp = hp, dist = dist,
                                    px = pos.x, py = pos.y, pz = pos.z, seen = now, marked = true, from_mark = true}
                                best.max = resolve_max_hp(id, mark.type, en, mark.max_health or mark.health_max, hp, mark.entity) or 1
                            end
                        end
                    end
                end
            end
        end
        for id, sample in pairs(st.mark_hp) do
            if sample.seen ~= now then st.mark_hp[id] = nil end
        end
        if cur and cur.from_mark and not cur.marked then st.tgt, cur = nil, nil end
        if not best then return end
        if cur and not cur.from_mark then
            if cur.dead_at and now - cur.dead_at <= 1.8 then return end
            if not cur.dead_at and now - cur.seen <= 3.5 then return end
        end
        if cur and cur.id == best.id then
            cur.from_mark, cur.seen = true, now
            return
        end
        best.max = math.max(best.max, best.hp or 1)
        best.hp = best.hp or best.max
        st.tgt = best
        st.sx, st.sy = nil, nil
        st.disp_hp, st.ghost_hp, st.ghost_hold = -1, -1, 0
    end

    local function handle_combat(event, kind)
        if type(event) ~= 'table' then return end
        local id = event_id(event)
        if id == nil then return end
        local target = st.tgt
        local same = target and target.id == id
        if kind == 'die' then
            if same then
                target.hp, target.dead_at = 0, target.dead_at or st.last_now
                target.from_mark, target.seen = false, target.dead_at
            end
            if st.mark_hp[id] then st.mark_hp[id].hp = 0 end
            return
        end
        if not event.enemy or event.hole ~= nil then return end
        local zone_only = kind == 'zone'
        if zone_only and (not st.zones_on or not pick_best_zone(event.zones)) then return end
        if not is_local_hit(event) then
            if not same or target.dead_at or kind == 'kill' then return end
            local maximum = event.max_health or event.health_max
            if finite(maximum) and maximum >= 1 then target.max = maximum end
            if finite(event.health) then
                target.hp = clamp(event.health, 0, target.max)
                target.combat_at = st.last_now
                if target.hp <= 0 then
                    target.dead_at, target.seen, target.from_mark = st.last_now, st.last_now, false
                end
            end
            if event.zones then record_zone(target, event.zones, st.last_now) end
            return
        end
        if is_throwable_attacker(event) then return end
        local pos = event_position(event)
        if strike_hit(st.hub, pos) or boom_hit(pos) then return end
        record_target(event, id, pos, kind == 'kill', zone_only)
    end

    local function handle_explosion(event)
        if type(event) ~= 'table' or event.local_player ~= true or not st.direct_only then return end
        local pos = event_position(event)
        if not pos then return end
        local hex = norm_hex(event.source_type)
        local name = event.source_name or event.name
        local grenade = (hex and st.is_nade_hex and st.is_nade_hex(hex))
            or (type(name) == 'string' and st.is_nade_name and st.is_nade_name(name))
        if not grenade then return end
        st.boom_i = (st.boom_i % 16) + 1
        st.boom[st.boom_i] = { x = pos.x, y = pos.y, z = pos.z, at = st.last_now }
        local target = st.tgt
        if target and not target.from_mark and not target.dead_at and target.px and st.last_now - target.seen < 0.4 then
            local dx, dy, dz = target.px - pos.x, target.py - pos.y, target.pz - pos.z
            if dx * dx + dy * dy + dz * dz <= 100 then st.tgt = nil end
        end
    end

    local events = {dmg = 'entity_damaged', kill = 'entity_killed', die = 'entity_died',
        boom = 'explosion', zone = 'entity_zone_damaged'}

    local function subscribe(kind, name)
        local function receive(event)
            if not st.subs[kind] then return end
            local handler = kind == 'boom' and handle_explosion or handle_combat
            local ok, reason = pcall(handler, event, kind)
            if not ok and not st.event_error then
                st.event_error = true
                print('[minimal_hud] ' .. name .. ' error: ' .. tostring(reason))
            end
        end
        return safe_call(st.hub_on, name, receive, {owner = 'mods/minimal_hud/target_hud', id = 'minimal_hud_tgt_' .. kind})
    end

    local function unsubscribe(kind)
        local sub = st.subs[kind]
        st.subs[kind] = nil
        if sub then safe_call(sub.unsubscribe, sub) end
    end

    local function sync_subs(hub, want_on, want_zones)
        local register = want_on and type(hub) == 'table' and hub.on or nil
        if type(register) ~= 'function' then hub, register = nil, nil end
        if st.hub ~= hub or st.hub_on ~= register then
            for kind in pairs(st.subs) do unsubscribe(kind) end
            st.hub, st.hub_on, st.next_check = hub, register, nil
        end
        if not register then return end
        if st.next_check and st.last_now < st.next_check and st.want_zones == want_zones then return end
        st.next_check, st.want_zones = st.last_now + 1, want_zones
        for kind, name in pairs(events) do
            local sub = st.subs[kind]
            if kind == 'zone' and not want_zones then
                unsubscribe(kind)
            else
                if sub and type(sub.active) == 'function' and safe_call(sub.active, sub) ~= true then
                    unsubscribe(kind)
                end
                if not st.subs[kind] then st.subs[kind] = subscribe(kind, name) end
            end
        end
    end

    local function clear(canvas)
        if st.shown and canvas then safe_call(canvas.clear, canvas) end
        st.shown = false
        st.prev_draw.id, st.prev_draw.px = nil, nil
        st.draw_at = -99
        st.sx, st.sy = nil, nil
    end

    local function reset_mission(ep)
        st.epoch = ep
        st.tgt = nil
        st.sx, st.sy = nil, nil
        st.prev_draw.id, st.prev_draw.px = nil, nil
        st.draw_at = -99
        st.marks_poll_at = -99
        st.marks_prev_on = nil
        st.disp_hp, st.ghost_hp, st.ghost_hold = -1, -1, 0
        st.boom = {}
        st.boom_i = 0
        st.strike_tail = {}
        st.strike_next = 0
        st.max_by_id = {}
        st.mark_hp, st.marks_at, st.next_check = {}, nil, nil
        st.local_peer = nil
        st.me_x, st.me_y, st.me_z = nil, nil, nil
        st.aim_x, st.aim_y, st.aim_z = nil, nil, nil
    end

    local function reset()
        sync_subs(nil, false, false)
        reset_mission(nil)
    end

    local function shutdown()
        reset()
    end

    local function step(now, dt, m, me, opts)
        col_n = 0
        st.last_now = now
        local canvas = opts and opts.canvas or nil
        if not canvas then return end
        local scr = opts and opts.scr or nil

        st.tiers[1] = (opts and opts.t1 == true)
        st.tiers[2] = (opts and opts.t2 ~= false)
        st.tiers[3] = (opts and opts.t3 ~= false)
        st.tiers[4] = (opts and opts.t4 ~= false)
        st.direct_only = (opts and opts.direct_only ~= false)
        st.marks_on = (opts and opts.marks_on ~= false)
        st.zones_on = (opts and opts.zones_on ~= false)
        st.is_nade_hex = opts and opts.is_nade_hex or nil
        st.is_nade_name = opts and opts.is_nade_name or nil

        local any_tier = st.tiers[1] or st.tiers[2] or st.tiers[3] or st.tiers[4]
        local enabled = (opts and opts.on ~= false) and any_tier
        if not enabled or not (m and m.in_mission) or type(scr) ~= 'table' or (scr.w or 0) <= 0 then
            sync_subs(nil, false, false)
            st.tgt = nil
            clear(canvas)
            return
        end

        if st.epoch ~= m.epoch then
            reset_mission(m.epoch)
        end

        local D = rawget(_G, 'HD2Data')
        sync_subs(D, true, st.zones_on)

        if type(me) == 'table' then
            if me.peer ~= nil then
                st.local_peer = me.peer
            elseif st.local_peer == nil then
                local SR = rawget(_G, 'stingray')
                local N2 = type(SR) == 'table' and SR.Network or nil
                if type(N2) == 'table' and type(N2.peer_id) == 'function' then
                    st.local_peer = safe_call(N2.peer_id)
                end
            end
            local p = me.position
            if type(p) == 'table' and finite(p.x) and finite(p.y) and finite(p.z) then
                st.me_x, st.me_y, st.me_z = p.x, p.y, p.z
            end
        end
        local aim = opts and opts.aim or nil
        st.aim_x, st.aim_y, st.aim_z = nil, nil, nil
        if type(aim) == 'table' then
            local ax, ay, az = xyz_of(aim.impact)
            if not ax and aim.camera_hit == true then ax, ay, az = xyz_of(aim.camera_point) end
            if ax then st.aim_x, st.aim_y, st.aim_z = ax, ay, az end
        end

        -- Track active stratagem strikes at ~6 Hz so late-arriving AoE deaths stay filtered with near-0 CPU
        if st.direct_only and now >= st.strike_next and type(D) == 'table' and type(D.strikes) == 'function' then
            st.strike_next = now + 0.15
            local slist = safe_call(D.strikes)
            if type(slist) == 'table' then
                for i = 1, #slist do
                    local s = slist[i]
                    local ok_id, sid = pcall(read_strike_id, s)
                    if ok_id and sid ~= nil then
                        local tail = st.strike_tail[sid]
                        if not tail then tail = {}; st.strike_tail[sid] = tail end
                        tail.st, tail.due = s, now + 1.5
                    end
                end
            end
        end

        -- Sync Q-marked enemies (HD2 Data Hub 0.7.0+: D.marks())
        sync_marks(D, now)

        local t = st.tgt
        if not t then
            clear(canvas)
            return
        end

        -- Immediately hide if user disabled this target's tier live in Mod Options
        if not tier_allowed(t.tier) then
            st.tgt = nil
            clear(canvas)
            return
        end

        local age_seen = now - (t.seen or now)
        local dead = (t.dead_at ~= nil) or (t.hp <= 0)
        local age_dead = dead and (now - (t.dead_at or t.seen or now)) or 0
        if (not t.from_mark and age_seen > 3.5) or (dead and age_dead > 1.8) then
            st.tgt = nil
            clear(canvas)
            return
        end

        -- Check active armor / limb zone sub-bar expiry
        local zinfo = (st.zones_on and not dead and type(t.zone) == 'table') and t.zone or nil
        if zinfo then
            local z_age = now - (zinfo.seen or now)
            local z_ttl = zinfo.destroyed and 1.6 or 3.0
            if z_age > z_ttl then
                t.zone = nil
                zinfo = nil
            end
        end

        local sc = opts.sc or 1.0
        local is_en = (opts.lang == 2)
        local tier = clamp(t.tier or 2, 1, 4)
        local t_col = TIER_COL[tier] or COL.WHITE
        local bar_w = (tier == 4) and (172 * sc) or ((tier == 3) and (152 * sc) or (136 * sc))
        local bar_h = 4.5 * sc
        local z_bar_h = 2.5 * sc
        local z_bar_y = nil

        -- Update enemy's live 3D world position from Stingray unit (tracks moving monsters at 60 FPS)
        refresh_target_pos(t, opts and opts.scene_ok)
        if not (t.px and t.py and t.pz) then
            clear(canvas)
            return
        end

        -- Project world point cleanly above the monster's body/head
        local z_off = enemy_z_offset(t.en, tier)
        local proj_fn = opts and opts.project_world or nil
        local world = opts and opts.world or nil
        local gx, gy = project_pt(proj_fn, now, m.epoch, world, scr, aim, t.px, t.py, t.pz + z_off)
        local sw, sh = scr.w, scr.h
        local visible = false
        if gx and gy then
            if gx >= -bar_w * 0.55 and gx <= sw + bar_w * 0.55 and gy >= 22 * sc and gy <= sh + 24 * sc then
                visible = true
            elseif gx >= -bar_w * 0.55 and gx <= sw + bar_w * 0.55 and gy < 22 * sc then
                -- Close-up tall monster (e.g. Bile Titan overhead): keep bar pinned cleanly at top if torso is visible
                local tx_s, ty_s = project_pt(proj_fn, now, m.epoch, world, scr, aim, t.px, t.py, t.pz + z_off * 0.45)
                if tx_s and ty_s and tx_s >= -40 and tx_s <= sw + 40 and ty_s >= 0 and ty_s <= sh + 40 then
                    gx, gy = tx_s, 36 * sc
                    visible = true
                end
            end
        else
            -- Top point clipped behind camera plane while right next to a tall monster: check torso anchor
            local tx_s, ty_s = project_pt(proj_fn, now, m.epoch, world, scr, aim, t.px, t.py, t.pz + z_off * 0.45)
            if tx_s and ty_s and tx_s >= -40 and tx_s <= sw + 40 and ty_s >= 0 and ty_s <= sh + 20 then
                gx, gy = tx_s, math.max(36 * sc, ty_s - 46 * sc)
                visible = true
            end
        end

        if not visible then
            clear(canvas)
            return
        end

        local sdt = clamp(dt or 0.016, 0.001, 0.1)
        if not st.sx or not st.sy then
            st.sx, st.sy = gx, gy
        else
            local k = clamp(sdt * 30, 0, 1)
            st.sx = st.sx + (gx - st.sx) * k
            st.sy = st.sy + (gy - st.sy) * k
        end

        local anchor_x = clamp(st.sx - bar_w * 0.5 + (opts.dx or 0) * sc, 16, math.max(16, sw - bar_w - 16))
        local anchor_y = clamp(st.sy - 30 * sc + (opts.dy or 0) * sc, 14, math.max(14, sh - 50 * sc))
        local px, py = math.floor(anchor_x + 0.5), math.floor(anchor_y + 0.5)
        local bar_y = py + 15.5 * sc
        z_bar_y = bar_y + bar_h + 2.2 * sc

        local hp_frac = clamp((t.hp or 0) / math.max(1, t.max or 1), 0, 1)
        if st.disp_hp < 0 then
            st.disp_hp, st.ghost_hp = hp_frac, hp_frac
        end
        if hp_frac < st.disp_hp - 0.005 then
            st.ghost_hp = math.max(st.ghost_hp, st.disp_hp)
            st.ghost_hold = 0.22
        elseif hp_frac > st.disp_hp + 0.005 then
            st.ghost_hp = math.max(st.ghost_hp, hp_frac)
        end
        st.disp_hp = st.disp_hp + (hp_frac - st.disp_hp) * clamp(sdt * 20, 0, 1)
        if math.abs(hp_frac - st.disp_hp) < 0.002 then st.disp_hp = hp_frac end
        if st.ghost_hold > 0 then
            st.ghost_hold = math.max(0, st.ghost_hold - sdt)
        elseif st.ghost_hp > st.disp_hp then
            st.ghost_hp = math.max(st.disp_hp, st.ghost_hp - sdt * 0.85)
        else
            st.ghost_hp = st.disp_hp
        end

        local df = clamp(st.disp_hp, 0, 1)
        local gf = clamp(st.ghost_hp, 0, 1)
        local dist_r = (t.dist and t.dist >= 1 and t.dist < 999) and math.floor(t.dist + 0.5) or 0
        local prev = st.prev_draw
        local bar_w_i, sc_q = math.floor(bar_w + 0.5), math.floor(sc * 100 + 0.5)
        local df_q, gf_q = math.floor(df * 400 + 0.5), math.floor(gf * 400 + 0.5)
        local hp_i, max_i = math.floor((t.hp or 0) + 0.5), math.floor((t.max or 1) + 0.5)
        local has_z = zinfo ~= nil
        local z_lbl = zinfo and (is_en and zinfo.en or zinfo.zh)
        local z_dest = zinfo and zinfo.destroyed
        local z_hp = zinfo and math.floor((zinfo.hp or 0) + 0.5)
        local z_max = zinfo and math.floor((zinfo.max or 1) + 0.5)
        if st.shown and prev.px and prev.id == t.id and prev.bar_w_i == bar_w_i and prev.sc_q == sc_q
           and prev.dead == dead and prev.tier == tier and prev.marked == t.marked
           and prev.df_q == df_q and prev.gf_q == gf_q and prev.hp_i == hp_i and prev.max_i == max_i
           and prev.dist_r == dist_r and prev.is_en == is_en and prev.has_z == has_z
           and prev.z_lbl == z_lbl and prev.z_dest == z_dest and prev.z_hp == z_hp and prev.z_max == z_max then
            local pos_min_dt = (opts.load_level or 0) >= 1 and 0.032 or 0.015
            if now - st.draw_at < pos_min_dt or (math.abs(anchor_x - prev.px) < 1 and math.abs(anchor_y - prev.py) < 1) then return end
        end

        st.shown = true
        canvas:begin()
        do
            local fw = bar_w * df
            local gw = bar_w * gf
            local fill_rgb = dead and COL.DIMRED or COL.DANGER
            local fill_a = dead and 140 or 236
            local pip_h = zinfo and (23.5 * sc) or (18.5 * sc)
            local pip_rgb = (t.marked and not dead) and COL.MARK or t_col

            -- Rect 1: Left vertical tier / Q-mark indicator pip
            canvas:rect(px - 5.2 * sc, py + 2.0 * sc, 2.2 * sc, pip_h, rgba(pip_rgb, dead and 115 or 232))
            -- Rects 2..5: Main HP bar shadow, track, ghost trail, live fill
            canvas:rect(px + 1, bar_y + 1, bar_w, bar_h, rgba(COL.SHADOW, 88))
            canvas:rect(px, bar_y, bar_w, bar_h, rgba(COL.TRACK, 86))
            if gw > fw + 0.5 then
                canvas:rect(px + fw, bar_y, gw - fw, bar_h, rgba(COL.GHOST, 165))
            else
                canvas:rect(0, 0, 0, 0, COL.INVIS)
            end
            canvas:rect(px, bar_y, fw, bar_h, rgba(fill_rgb, fill_a))
            -- Rect 6: Subtle 50% midpoint notch on Heavy / Boss bars
            if not dead and tier >= 3 then
                canvas:rect(px + bar_w * 0.5 - 0.5 * sc, bar_y, 1.0 * sc, bar_h, rgba(COL.SHADOW, 130))
            else
                canvas:rect(0, 0, 0, 0, COL.INVIS)
            end
            -- Rects 7..10: Armor / Limb Damage Zone sub-bar (shadow, track, fill, end pip)
            if zinfo then
                local zf = zinfo.destroyed and 0 or clamp((zinfo.hp or 0) / math.max(1, zinfo.max or 1), 0, 1)
                local z_col = zinfo.destroyed and COL.DANGER or ((zf <= 0.30) and COL.WARN or COL.ARMOR)
                canvas:rect(px + 1, z_bar_y + 1, bar_w, z_bar_h, rgba(COL.SHADOW, 76))
                canvas:rect(px, z_bar_y, bar_w, z_bar_h, rgba(COL.TRACK, 78))
                if zinfo.destroyed then
                    canvas:rect(px, z_bar_y, bar_w, z_bar_h, rgba(COL.DANGER, 110))
                else
                    canvas:rect(px, z_bar_y, bar_w * zf, z_bar_h, rgba(z_col, 230))
                end
                canvas:rect(px + bar_w + 2.5 * sc, z_bar_y, 2.0 * sc, z_bar_h, rgba(z_col, 224))
            else
                canvas:rect(0, 0, 0, 0, COL.INVIS)
                canvas:rect(0, 0, 0, 0, COL.INVIS)
                canvas:rect(0, 0, 0, 0, COL.INVIS)
                canvas:rect(0, 0, 0, 0, COL.INVIS)
            end
        end

        local name_s = is_en and (t.en or 'HOSTILE') or (t.zh or t.en or '敌方单位')
        local pct_s = dead and (is_en and 'KIA' or '已击杀') or (tostring(math.floor(hp_frac * 100 + 0.5)) .. '%')
        local hp_s = string.format('%d/%d', hp_i, max_i)
        local dist_s = (t.dist and t.dist >= 1 and t.dist < 999) and (tostring(math.floor(t.dist + 0.5)) .. 'm') or ''
        local tier_s = is_en and (TIER_LBL_EN[tier] or 'HOSTILE') or (TIER_LBL_ZH[tier] or '敌方')

        local left_sub, left_col
        if zinfo then
            local znm = is_en and zinfo.en or zinfo.zh
            if zinfo.destroyed then
                left_sub = znm .. (is_en and ' BROKEN' or ' 已破甲')
                left_col = COL.DANGER
            else
                left_sub = string.format('%s %d/%d', znm, math.floor((zinfo.hp or 0) + 0.5), math.floor((zinfo.max or 1) + 0.5))
                local zf = clamp((zinfo.hp or 0) / math.max(1, zinfo.max or 1), 0, 1)
                left_col = (zf <= 0.30) and COL.WARN or COL.ARMOR
            end
        else
            local tag = (t.marked and not dead) and ((is_en and '[Q] ' or '[Q] ') .. tier_s) or tier_s
            left_sub = (dist_s ~= '') and (tag .. '  ' .. dist_s) or tag
            left_col = (t.marked and not dead) and COL.MARK or t_col
        end

        local nm_sz = 11.5 * sc
        local sub_sz = 9.5 * sc
        local sub_y = zinfo and (z_bar_y + z_bar_h + 2.0 * sc) or (bar_y + bar_h + 2.2 * sc)
        local nm_col = dead and COL.MUTED or COL.WHITE
        local pct_col = dead and COL.DIMRED or ((hp_frac <= 0.25) and COL.DANGER or COL.WHITE)
        local nm_max_w = math.max(40 * sc, bar_w - 36 * sc)

        -- Top-left: Enemy Name
        canvas:text(name_s, px + 1, py + 1, set_txt_opt(nm_sz, COL.SHADOW, 120, 'left', nm_max_w))
        canvas:text(name_s, px, py, set_txt_opt(nm_sz, nm_col, dead and 175 or 240, 'left', nm_max_w))
        -- Top-right: HP % (or KIA)
        canvas:text(pct_s, px + bar_w + 1, py + 1, set_txt_opt(nm_sz, COL.SHADOW, 120, 'right', nil))
        canvas:text(pct_s, px + bar_w, py, set_txt_opt(nm_sz, pct_col, dead and 210 or 240, 'right', nil))
        -- Bottom-left: Zone armor status OR Tier / [Q] Mark + distance
        canvas:text(left_sub, px + 1, sub_y + 1, set_txt_opt(sub_sz, COL.SHADOW, 120, 'left', nil))
        canvas:text(left_sub, px, sub_y, set_txt_opt(sub_sz, left_col, dead and 140 or 224, 'left', nil))
        -- Bottom-right: Exact HP readout
        canvas:text(hp_s, px + bar_w + 1, sub_y + 1, set_txt_opt(sub_sz, COL.SHADOW, 120, 'right', nil))
        canvas:text(hp_s, px + bar_w, sub_y, set_txt_opt(sub_sz, COL.MUTED, dead and 145 or 220, 'right', nil))
        canvas:finish()
        prev.id, prev.px, prev.py, prev.bar_w_i, prev.sc_q = t.id, anchor_x, anchor_y, bar_w_i, sc_q
        prev.dead, prev.tier, prev.marked = dead, tier, t.marked
        prev.df_q, prev.gf_q, prev.hp_i, prev.max_i = df_q, gf_q, hp_i, max_i
        prev.dist_r, prev.is_en, prev.has_z = dist_r, is_en, has_z
        prev.z_lbl, prev.z_dest, prev.z_hp, prev.z_max = z_lbl, z_dest, z_hp, z_max
        st.draw_at = now
    end

    return {
        step = step,
        clear = clear,
        reset = reset,
        shutdown = shutdown,
    }
end

return M
