local ADDON_NAME, ItemInfoOverlay = ...

local Utils = ItemInfoOverlay:GetModule("utils")
local Compat = ItemInfoOverlay.Compat

Utils.EquipLocCanEnchant = {
    INVTYPE_HEAD = {120, 999},      -- 头部 (至暗之夜 120+)
    INVTYPE_NECK = {0, 120},        -- 颈部
    INVTYPE_SHOULDER = true,        -- 肩部 (至暗之夜 120+)
    INVTYPE_CLOAK = {0, 170},       -- 背部
    INVTYPE_CHEST = true,           -- 胸部
    INVTYPE_ROBE = true,            -- 胸部 (长袍)
    INVTYPE_WRIST = {0, 170},       -- 手腕
    INVTYPE_HAND = {0, 120},        -- 手部
    INVTYPE_WAIST = false,          -- 腰部
    INVTYPE_LEGS = true,            -- 腿部
    INVTYPE_FEET = true,            -- 脚部
    INVTYPE_FINGER = true,          -- 手指
    INVTYPE_WEAPON = true,          -- 武器
    INVTYPE_RANGED = true,          -- 远程武器
    INVTYPE_2HWEAPON = true,        -- 双手武器
    INVTYPE_WEAPONMAINHAND = true,  -- 主手武器
    INVTYPE_WEAPONOFFHAND = true,   -- 副手武器
    INVTYPE_RANGEDRIGHT = true,     -- 远程武器
    INVTYPE_SHIELD = {0, 120},      -- 盾牌
    INVTYPE_HOLDABLE = {0, 120},    -- 副手
}

-- 专精: 直接查专精信息 (玩家查当前专精, 他人查观察到的专精)
local issecretvalue = issecretvalue or function() return false end

function Utils.GetSpecID(unit)
    if unit == "player" then
        local GetSpecialization = Compat.API.GetSpecialization
        local GetSpecializationInfo = Compat.API.GetSpecializationInfo
        local specIndex = GetSpecialization and GetSpecialization()
        if specIndex and not issecretvalue(specIndex) and GetSpecializationInfo then
            local specID = GetSpecializationInfo(specIndex)
            if specID and not issecretvalue(specID) and specID ~= 0 then
                return specID
            end
        end
        return nil
    end

    local GetInspectSpecialization = Compat.API.GetInspectSpecialization
    if not GetInspectSpecialization or not unit then
        return nil
    end
    local ok, specID = pcall(GetInspectSpecialization, unit)
    if ok and specID and not issecretvalue(specID) and specID ~= 0 then
        return specID
    end
end

function Utils.GetSpecNameAndIcon(unit)
    local GetSpecialization = Compat.API.GetSpecialization
    local GetSpecializationInfo = Compat.API.GetSpecializationInfo
    local GetSpecializationInfoByID = Compat.API.GetSpecializationInfoByID

    if unit == "player" then
        local specIndex = GetSpecialization and GetSpecialization()
        if specIndex and not issecretvalue(specIndex) and GetSpecializationInfo then
            local _, specName, _, specIcon = GetSpecializationInfo(specIndex)
            return specName, specIcon
        end
    else
        local specID = Utils.GetSpecID(unit)
        if specID and GetSpecializationInfoByID then
            local _, specName, _, specIcon = GetSpecializationInfoByID(specID)
            return specName, specIcon
        end
    end
end

--------------------
--- 物品升级轨道 (装等染色用)
--------------------

local TRACK_STRING_ID_EXPLORER = 970
local TRACK_STRING_ID_ADVENTURER = 971
local TRACK_STRING_ID_VETERAN = 972
local TRACK_STRING_ID_CHAMPION = 973
local TRACK_STRING_ID_HERO = 974
local TRACK_STRING_ID_MYTH = 978

-- 一些物品用 BonusID 区分升级路线 (常量必须先于本表声明, 否则表里拿到的是 nil)
local BONUS_ID_DATABASE = {
    -- 至暗之夜第一赛季
    [13653] = { trackStringID = TRACK_STRING_ID_HERO, season = 34 },    -- 晋升虚空锻造: 英雄
    [13654] = { trackStringID = TRACK_STRING_ID_MYTH, season = 34 },    -- 晋升虚空锻造: 史诗
}

-- 升级轨道信息按链接缓存 (该 API 开销较大)
local itemUpgradeInfoCache = Utils.CreateItemLinkCache()
local UPGRADE_MISS_TTL = 1

function Utils.InvalidateItemUpgradeCache()
    itemUpgradeInfoCache:Clear()
end

function Utils.GetItemUpgradeRetryTime(itemLink)
    local cached = itemUpgradeInfoCache:Get(itemLink)
    return cached and cached.retryAt
end

local function IsLegacyTrackIgnored(itemUpgradeInfo)
    return ItemInfoOverlay:GetConfig("color.itemLevel.itemUpgrade.ignoreLegacy") and itemUpgradeInfo.maxLevel == 0
end

local function IsLegacyBonusIgnored(bonusInfo)
    local GetCurrentDisplaySeasonID = Compat.API.GetCurrentDisplaySeasonID
    return ItemInfoOverlay:GetConfig("color.itemLevel.itemUpgrade.ignoreLegacy")
        and bonusInfo.season
        and GetCurrentDisplaySeasonID
        and bonusInfo.season < GetCurrentDisplaySeasonID()
end

local function GetBonusTrackStringID(itemLink)
    local itemLinkData = Utils.GetItemLinkDataTable(itemLink)
    if itemLinkData and itemLinkData.bonusIDs then
        for _, bonusID in pairs(itemLinkData.bonusIDs) do
            local bonusInfo = BONUS_ID_DATABASE[bonusID]
            if bonusInfo and bonusInfo.trackStringID and not IsLegacyBonusIgnored(bonusInfo) then
                return bonusInfo.trackStringID
            end
        end
    end

    return nil
end

-- 装备和兑换物的轨道都可能晚于基础数据就绪。解析函数的第二个返回值表示需要重查。
local function GetCachedTrackStringID(itemLink, itemReady, resolve)
    local cached = itemUpgradeInfoCache:Get(itemLink)
    if cached and (not cached.retryAt or GetTime() < cached.retryAt) then
        return cached.trackStringID
    end

    local trackStringID, retry = resolve(itemLink)
    if retry and not itemReady then
        return trackStringID
    end
    local retryAt = retry and (GetTime() + UPGRADE_MISS_TTL) or nil
    itemUpgradeInfoCache:Store(itemLink, { trackStringID = trackStringID, retryAt = retryAt })
    return trackStringID
end

-- 装备: 优先问客户端, 拿不到再按 BonusID 判断。
local function GetEquippableTrackStringID(itemLink)
    local GetItemUpgradeInfo = Compat.API.GetItemUpgradeInfo
    local info = GetItemUpgradeInfo and GetItemUpgradeInfo(itemLink)
    if info and info.trackStringID then
        if not IsLegacyTrackIgnored(info) then
            return info.trackStringID
        end
        return nil
    end
    return GetBonusTrackStringID(itemLink), GetItemUpgradeInfo ~= nil
end

-- 珍玩 / 套装兑换物: 按鼠标提示里的难度行推断
local function GetTokenTrackStringID(itemLink)
    local GetHyperlinkTooltipInfo = Compat.API.GetHyperlinkTooltipInfo
    local tooltipInfo = GetHyperlinkTooltipInfo and GetHyperlinkTooltipInfo(itemLink)
    local line = tooltipInfo and tooltipInfo.lines and tooltipInfo.lines[2]
    if not line then
        return nil, GetHyperlinkTooltipInfo ~= nil
    end

    local text = line.leftText
    if not issecretvalue(text) and type(text) == "string" then
        if PLAYER_DIFFICULTY6 and text:find(PLAYER_DIFFICULTY6, 1, true) then
            return TRACK_STRING_ID_MYTH       -- 史诗难度 对应神话
        elseif PLAYER_DIFFICULTY2 and text:find(PLAYER_DIFFICULTY2, 1, true) then
            return TRACK_STRING_ID_HERO       -- 英雄难度 对应英雄
        elseif PLAYER_DIFFICULTY3 and text:find(PLAYER_DIFFICULTY3, 1, true) then
            return TRACK_STRING_ID_VETERAN    -- 随机团队 对应老兵
        end
    end
    if not issecretvalue(line.type) and line.type == Enum.TooltipDataLineType.ItemLevel then
        return TRACK_STRING_ID_CHAMPION   -- 没有难度行, 直接进入物品等级: 普通难度 对应勇士
    end

    return nil, true
end

-- 装等染色的升级轨道覆盖: 由 Utils.GetColoredItemLevelText 调用, 返回覆盖后的 r, g, b
function Utils.GetItemUpgradeTrackColor(info, r, g, b)
    if not ItemInfoOverlay:GetConfig("color.itemLevel.itemUpgrade") then
        return r, g, b
    end

    local trackStringID
    local IsEquippableItem = Compat.API.IsEquippableItem
    if IsEquippableItem and IsEquippableItem(info.itemLink) then
        trackStringID = GetCachedTrackStringID(info.itemLink, info.itemReady, GetEquippableTrackStringID)
    elseif (Enum.ItemReagentSubclass and info.classID == Enum.ItemClass.Reagent and info.subclassID == Enum.ItemReagentSubclass.ContextToken)
        or (Enum.ItemMiscellaneousSubclass and info.classID == Enum.ItemClass.Miscellaneous and info.subclassID == Enum.ItemMiscellaneousSubclass.Junk and info.itemQuality >= Enum.ItemQuality.Epic) then
        trackStringID = GetCachedTrackStringID(info.itemLink, info.itemReady, GetTokenTrackStringID)
    end

    local isPvP = info.isPvP
    if trackStringID == TRACK_STRING_ID_MYTH or (isPvP and trackStringID == TRACK_STRING_ID_CHAMPION) then
        r, g, b = Utils.GetRGBAFromHexColor(ItemInfoOverlay:GetConfig("color.itemLevel.itemUpgrade.myth"))
    elseif trackStringID == TRACK_STRING_ID_HERO or (isPvP and trackStringID == TRACK_STRING_ID_VETERAN) then
        r, g, b = Utils.GetRGBAFromHexColor(ItemInfoOverlay:GetConfig("color.itemLevel.itemUpgrade.hero"))
    elseif trackStringID == TRACK_STRING_ID_CHAMPION or (isPvP and trackStringID == TRACK_STRING_ID_EXPLORER) then
        r, g, b = Utils.GetRGBAFromHexColor(ItemInfoOverlay:GetConfig("color.itemLevel.itemUpgrade.champion"))
    elseif trackStringID == TRACK_STRING_ID_VETERAN then
        r, g, b = Utils.GetRGBAFromHexColor(ItemInfoOverlay:GetConfig("color.itemLevel.itemUpgrade.veteran"))
    elseif trackStringID == TRACK_STRING_ID_ADVENTURER or trackStringID == TRACK_STRING_ID_EXPLORER then
        r, g, b = Utils.GetRGBAFromHexColor(ItemInfoOverlay:GetConfig("color.itemLevel.itemUpgrade.explorer"))
    end

    -- 传家宝/神器/传说物品 通常拥有其特殊的升级方式
    -- 当默认使用固定颜色时, 这些物品以品质染色以凸显其特殊的升级模式
    if ItemInfoOverlay:GetConfig("color.itemLevel") == 1 and info.itemQuality and info.itemQuality >= 5 then
        local GetItemQualityColor = Compat.API.GetItemQualityColor
        if GetItemQualityColor then
            r, g, b = GetItemQualityColor(info.itemQuality)
        end
    end

    return r, g, b
end

--------------------
--- 属性递减计算
--------------------

-- 正式服的副属性递减: 装备上给出的属性值按等级先线性换算成"理论百分比", 再按下列分段打折,
-- 面板/鼠标提示显示的是打折后的百分比。每行是 { 阈值, 该阈值处的实际百分比, 该段斜率 }:
--   实际% = 该阈值实际% + (理论% - 阈值) × 斜率
-- 表从高阈值往低阈值排, 查表时命中第一个"理论% > 阈值"的行就是它所在的段。
-- 爆击 / 急速 / 精通 / 全能 共用这一套: <30% 不打折, 30~40% 打9折, 40~50% 8折,
-- 50~60% 7折, 60~80% 6折, 80~200% 5折, 超过 200% 不再增长(斜率 0, 封顶 126%)
local COMBAT_RATING_DECREASING = {
    { 200, 126, 0 },
    { 80, 66, 0.5 },
    { 60, 54, 0.6 },
    { 50, 47, 0.7 },
    { 40, 39, 0.8 },
    { 30, 30, 0.9 },
}

-- 第三属性(加速 / 吸血 / 闪避)的递减曲线: 阈值更低、打折更早,
-- <10% 不打折, 10~15% 8折, 15~20% 6折, 20~100% 4折, 超过 100% 不再增长(封顶 49%)
local COMBAT_RATING_DECREASING2 = {
    {100, 49, 0},
    {20, 17, 0.4},
    {15, 14, 0.6},
    {10, 10, 0.8},
}

-- 属性键 -> { 客户端换算用的属性常量, 所用递减曲线 }; 没有递减曲线的属性按理论值直接显示
local COMBAT_RATINGS = {
    ITEM_MOD_CRIT_RATING_SHORT = { CR_CRIT_SPELL, COMBAT_RATING_DECREASING },
    ITEM_MOD_HASTE_RATING_SHORT = { CR_HASTE_SPELL, COMBAT_RATING_DECREASING },
    ITEM_MOD_MASTERY_RATING_SHORT = { CR_MASTERY, COMBAT_RATING_DECREASING },
    ITEM_MOD_VERSATILITY = { CR_VERSATILITY_DAMAGE_DONE, COMBAT_RATING_DECREASING },
    ITEM_MOD_CR_SPEED_SHORT = { CR_SPEED, COMBAT_RATING_DECREASING2 },
    ITEM_MOD_CR_LIFESTEAL_SHORT = { CR_LIFESTEAL, COMBAT_RATING_DECREASING2 },
    ITEM_MOD_CR_AVOIDANCE_SHORT = { CR_AVOIDANCE, COMBAT_RATING_DECREASING2 }
}

-- 游戏版本号 (tocVersion, 如 120100 = 12.1.0)
local function GetGameVersionKey()
    local GetBuildInfo = Compat.API.GetBuildInfo
    if not GetBuildInfo then
        return 0
    end
    local _, _, _, tocVersion = GetBuildInfo()
    return tocVersion or 0
end

-- 跟随等级的副属性转化率一般不会随小版本变化,
-- 比较缓存版本时只看资料片主版本号 (如 120100 -> 12), 忽略小版本号
local function GetExpansionVersion(tocVersion)
    if type(tocVersion) ~= "number" or tocVersion <= 0 then
        return nil
    end
    return math.floor(tocVersion / 10000)
end

function Utils.UpdateCombatStatsRatings()
    -- 怀旧服没有 GetCombatRatingBonusForCombatRatingValue, 百分比列取不到数据, 直接跳过
    local GetCombatRatingBonusForCombatRatingValue = Compat.API.GetCombatRatingBonusForCombatRatingValue
    if not GetCombatRatingBonusForCombatRatingValue then
        return
    end

    local statsRatings = ItemInfoOverlay:GetConfig("statsRatings")

    if not statsRatings then
        statsRatings = {}
        ItemInfoOverlay:SetConfig("statsRatings", statsRatings)
    end

    local level = UnitLevel("player")
    -- version 记录这份等级转化率获取时的完整版本号; 旧存档只有单一数值, 没有这个字段
    local levelRatings = { version = GetGameVersionKey() }
    statsRatings[level] = levelRatings

    for i, stat in pairs(COMBAT_RATINGS) do
        -- 1 点属性能换多少百分比, 取倒数即 1% 所需的属性点数
        levelRatings[i] = 1 / GetCombatRatingBonusForCombatRatingValue(stat[1], 1)
    end
end

function Utils.GetCombatStatsRatings(stat, level)
    local statsRatings = ItemInfoOverlay:GetConfig("statsRatings")
    if not level then
        level = UnitLevel("player")
    end

    if statsRatings and statsRatings[level] then
        return statsRatings[level][stat]
    end
end

-- 精通系数(GetMasteryEffect 的第二个返回值)不是每版本都会变,
-- masteryEffect[specID] = { 倍率, 缓存时的游戏版本号 }
-- 战斗中被 secret 保护的实时值取不到时用它兜底, 观察其他玩家时也按目标专精查这张表
local MASTERY_EFFECT_KEY = "masteryEffect"

-- 某等级转化率缓存的数据来源版本及其是否与当前主版本不一致:
-- 返回 (是否不一致, 缓存的完整版本号); 旧存档没有记录版本号时第二个返回值为 nil
function Utils.IsCombatStatsRatingsVersionChanged(level)
    local statsRatings = ItemInfoOverlay:GetConfig("statsRatings")
    if not level then
        level = UnitLevel("player")
    end

    local levelRatings = statsRatings and statsRatings[level]
    if type(levelRatings) ~= "table" then
        return false
    end

    local cachedVersion = levelRatings.version
    return GetExpansionVersion(cachedVersion) ~= GetExpansionVersion(GetGameVersionKey()), cachedVersion
end

local function GetMasteryEffectCache(create)
    local cache = ItemInfoOverlay:GetConfig(MASTERY_EFFECT_KEY)
    if type(cache) ~= "table" then
        if not create then
            return nil
        end
        cache = {}
        ItemInfoOverlay:SetConfig(MASTERY_EFFECT_KEY, cache)
    end
    return cache
end

local function StoreMasteryCoefficient(specID, coefficient)
    if not specID or issecretvalue(specID) or not coefficient or issecretvalue(coefficient)
        or type(coefficient) ~= "number" then
        return
    end
    local cache = GetMasteryEffectCache(true)
    cache[specID] = { coefficient, GetGameVersionKey() }
end

-- 登录/切换专精时刷新当前专精的缓存
function Utils.UpdateMasteryCoefficient()
    local GetMasteryEffect = Compat.API.GetMasteryEffect
    if not GetMasteryEffect then
        return
    end
    local specID = Utils.GetSpecID("player")
    if not specID then
        return
    end
    local ok, _, coefficient = pcall(GetMasteryEffect)
    if ok then
        StoreMasteryCoefficient(specID, coefficient)
    end
end

-- 返回某单位的精通系数、“是否来自旧版本缓存”以及缓存时的游戏版本号:
-- 玩家优先读实时值并刷新缓存; 实时值取不到(战斗中为 secret)或观察其他玩家时按专精查存档
function Utils.GetMasteryCoefficient(unit)
    local specID = Utils.GetSpecID(unit)
    if not specID then
        return nil, false
    end

    local GetMasteryEffect = Compat.API.GetMasteryEffect
    if unit == "player" and GetMasteryEffect then
        local ok, _, coefficient = pcall(GetMasteryEffect)
        if ok and coefficient and not issecretvalue(coefficient) and type(coefficient) == "number" then
            StoreMasteryCoefficient(specID, coefficient)
            return coefficient, false
        end
    end

    local cache = GetMasteryEffectCache(false)
    local entry = cache and cache[specID]
    if type(entry) == "table" then
        local coefficient = entry[1]
        if coefficient and not issecretvalue(coefficient) and type(coefficient) == "number" then
            return coefficient, entry[2] ~= GetGameVersionKey(), entry[2]
        end
    end
    return nil, false
end

function Utils:ACTIVE_PLAYER_SPECIALIZATION_CHANGED()
    Utils.UpdateMasteryCoefficient()
end
Utils:RegisterEvent("ACTIVE_PLAYER_SPECIALIZATION_CHANGED")

function Utils.CalculateStatsRatings(stat, statNum, level)
    local statsRatings = ItemInfoOverlay:GetConfig("statsRatings")
    if not level then
        level = UnitLevel("player")
    end

    if statNum and statNum > 0 and statsRatings and statsRatings[level] and statsRatings[level][stat] then
        -- 属性值 -> 理论百分比 (1 点属性换多少百分比, 其倒数就是 1% 需要的点数)
        local bonus = statNum / statsRatings[level][stat]
        -- 再按递减曲线折算成面板上的实际百分比
        local decreasing = COMBAT_RATINGS[stat] and COMBAT_RATINGS[stat][2]
        if decreasing then
            -- 从最高阈值往下找第一个跨过的段, 该段内按固定斜率线性折算
            for i, data in ipairs(decreasing) do
                if bonus > data[1] then
                    -- 返回两个值: 递减后的实际百分比, 以及未递减的理论百分比
                    -- (第二个值只在这一段返回, 调用方拿它判断"是否已被递减", 用来把百分比标黄)
                    return (bonus - data[1]) * data[3] + data[2], bonus
                end
            end
        end

        -- 没跨过任何阈值: 全额生效
        return bonus
    end
end

--------------------
--- 插槽数量
--------------------

-- 添加插槽用的物品
local SOCKET_SETTING_ITEMS = {
    [213777] = {213777, "professions"},  -- 卓越珠宝师的底座(珠宝加工)
    -- 至暗之夜 S2
    [275707] = {275707, "greatVault"},  -- 毒瘴珠宝镶嵌器(宏伟宝库)
    [276187] = {276187, "pvp"},         -- 烈毒珠宝师的底座(PvP)
    -- 至暗之夜 S1
    [263897] = {263897, "greatVault"},  -- 光耀珠宝镶嵌器(宏伟宝库)
    [257535] = {257535, "pvp"},         -- 星河珠宝师的底座(PvP)
}

-- 物品插槽最大数量, 每行: { 最大孔数, 普通装备的加孔物品, PvP 装备的加孔物品 }
-- 普通加孔物品写明"无法对PvP装备使用", 所以 PvP 装备只能用第三位的 PvP 版;
-- 第三位为 false 表示该部位没有 PvP 版可用, 即 PvP 装备加不了孔
local EQUIP_LOC_MAX_SOCKETS = {
    expansion = {   -- 资料片中添加插槽的物品
        [LE_EXPANSION_DRAGONFLIGHT] = {
            -- 多层勋章镶嵌底座 已被移除
            -- INVTYPE_NECK = { 3, 192994 }
        },
        [LE_EXPANSION_WAR_WITHIN] = {
            INVTYPE_NECK = { 2, SOCKET_SETTING_ITEMS[213777], false },
            INVTYPE_FINGER = { 2, SOCKET_SETTING_ITEMS[213777], false }
        },
    },
    season = {      -- 赛季内有效的添加插槽的物品
        [37] = {
            minItemLevel = 266,
            -- 至暗之夜S2
            INVTYPE_HEAD = { 1, SOCKET_SETTING_ITEMS[275707], SOCKET_SETTING_ITEMS[276187] },
            INVTYPE_WAIST = { 1, SOCKET_SETTING_ITEMS[275707], SOCKET_SETTING_ITEMS[276187] },
            INVTYPE_WRIST = { 1, SOCKET_SETTING_ITEMS[275707], SOCKET_SETTING_ITEMS[276187] },
        },
        [34] = {
            minItemLevel = 220,
            -- 至暗之夜S1 /星河珠宝师的底座(PvP)
            INVTYPE_HEAD = { 1, SOCKET_SETTING_ITEMS[263897], SOCKET_SETTING_ITEMS[257535] },
            INVTYPE_WAIST = { 1, SOCKET_SETTING_ITEMS[263897], SOCKET_SETTING_ITEMS[257535] },
            INVTYPE_WRIST = { 1, SOCKET_SETTING_ITEMS[263897], SOCKET_SETTING_ITEMS[257535] },
        }
    }
}

local function isPvpItem(itemLink, pvpItemLevel)
    if not pvpItemLevel then
        -- 没有PvP物品等级
        return false
    end
    if not itemLink then
        return false
    end

    local GetItemInfo = Compat.API.GetItemInfo
    if not GetItemInfo then
        return false
    end

    local itemEquipLoc, _, _, _, _, _, _, setID = select(9, GetItemInfo(itemLink))

    if setID and (itemEquipLoc == "INVTYPE_HEAD"
    or itemEquipLoc == "INVTYPE_SHOULDER"
    or itemEquipLoc == "INVTYPE_CHEST" or itemEquipLoc == "INVTYPE_ROBE"
    or itemEquipLoc == "INVTYPE_HAND"
    or itemEquipLoc == "INVTYPE_LEGS") then
        -- 是套装部位 且拥有套装ID
        return false
    end

    return true
end

-- 自暗影国度起, 打孔变成"用打孔器给某个部位加孔", 一件装备还能加几个孔既没有 API 可查,
-- 也不体现在物品链接里 (链接只记录已经插上的宝石), 所以只能靠上面这张内建数据库,
-- 按 资料片/赛季 + 部位 匹配。返回值: 能加的孔数, 以及这些孔要用哪个打孔物品;
-- 装备自带的插槽不在这里统计。
function Utils.ItemMaxSockets(itemLevel, itemLink, pvpItemLevel)
    if not itemLink or not itemLevel or issecretvalue(itemLevel) or type(itemLevel) ~= "number" then
        return 0
    end

    local GetItemInfo = Compat.API.GetItemInfo
    if not GetItemInfo then
        return 0
    end

    local itemEquipLoc, _, _, _, _, _, expansionID = select(9, GetItemInfo(itemLink))
    if not itemEquipLoc then
        return 0
    end

    local GetCurrentDisplaySeasonID = Compat.API.GetCurrentDisplaySeasonID
    local seasonID = GetCurrentDisplaySeasonID and GetCurrentDisplaySeasonID()
    local seasonInfo = seasonID and EQUIP_LOC_MAX_SOCKETS.season[seasonID]
    local seasonSocketInfo = seasonInfo and seasonInfo[itemEquipLoc]
    local maxSocketInfo

    if seasonSocketInfo and seasonInfo.minItemLevel and itemLevel >= seasonInfo.minItemLevel then
        maxSocketInfo = seasonSocketInfo
    else
        local expansionInfo = expansionID and EQUIP_LOC_MAX_SOCKETS.expansion[expansionID]
        maxSocketInfo = expansionInfo and expansionInfo[itemEquipLoc]
    end

    if maxSocketInfo then
        if isPvpItem(itemLink, pvpItemLevel) then
            if maxSocketInfo[3] == false then
                -- 没有 PvP 版加孔物品, PvP 装备不能加孔
                return 0
            else
                -- 第二返回值: 这个孔要用哪个物品来打
                return maxSocketInfo[1], maxSocketInfo[3] or maxSocketInfo[2]
            end
        else
            return maxSocketInfo[1], maxSocketInfo[2]
        end
    else
        return 0
    end
end
