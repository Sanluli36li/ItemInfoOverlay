-- 正式服专属的 Utils 补充
-- 只由 ItemInfoOverlay.toc 加载 (无限服走 Forever/Utils.lua), 无需再做版本判断

local ADDON_NAME, ItemInfoOverlay = ...

local Utils = ItemInfoOverlay:GetModule("utils")

-- 可附魔的装备类型 (true / false, 或 { 最低装等, 最高装等 })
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

-- 专精: 正式服直接查专精信息 (玩家查当前专精, 他人查观察到的专精)
local issecretvalue = issecretvalue or function() return false end

function Utils.GetSpecNameAndIcon(unit)
    if unit == "player" then
        local specIndex = C_SpecializationInfo.GetSpecialization()
        if specIndex then
            local _, specName, _, specIcon = C_SpecializationInfo.GetSpecializationInfo(specIndex)
            return specName, specIcon
        end
    else
        local specID = C_SpecializationInfo.GetInspectSpecialization(unit)
        if specID and not issecretvalue(specID) and specID ~= 0 then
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
local itemUpgradeInfoCache = {}

function Utils.InvalidateItemUpgradeCache()
    wipe(itemUpgradeInfoCache)
end

local function IsLegacyTrackIgnored(itemUpgradeInfo)
    return ItemInfoOverlay:GetConfig("color.itemLevel.itemUpgrade.ignoreLegacy") and itemUpgradeInfo.maxLevel == 0
end

local function IsLegacyBonusIgnored(bonusInfo)
    return ItemInfoOverlay:GetConfig("color.itemLevel.itemUpgrade.ignoreLegacy")
        and bonusInfo.season
        and bonusInfo.season < C_SeasonInfo.GetCurrentDisplaySeasonID()
end

-- 装备: 优先问客户端, 拿不到再按 BonusID 判断
local function GetEquippableTrackStringID(itemLink)
    local itemUpgradeInfo = itemUpgradeInfoCache[itemLink]
    if itemUpgradeInfo == nil then
        itemUpgradeInfo = C_Item.GetItemUpgradeInfo(itemLink)
        itemUpgradeInfoCache[itemLink] = itemUpgradeInfo or false
    end

    if itemUpgradeInfo and itemUpgradeInfo.trackStringID then
        if not IsLegacyTrackIgnored(itemUpgradeInfo) then
            return itemUpgradeInfo.trackStringID
        end
        return nil
    end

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

-- 珍玩 / 套装兑换物: 按鼠标提示里的难度行推断
local function GetTokenTrackStringID(itemLink)
    local tooltipInfo = C_TooltipInfo.GetHyperlink(itemLink)
    local line = tooltipInfo and tooltipInfo.lines and tooltipInfo.lines[2]
    if not line then
        return nil
    end

    if line.leftText:find(PLAYER_DIFFICULTY6) then
        return TRACK_STRING_ID_MYTH       -- 史诗难度 对应神话
    elseif line.leftText:find(PLAYER_DIFFICULTY2) then
        return TRACK_STRING_ID_HERO       -- 英雄难度 对应英雄
    elseif line.leftText:find(PLAYER_DIFFICULTY3) then
        return TRACK_STRING_ID_VETERAN    -- 随机团队 对应老兵
    elseif line.type == Enum.TooltipDataLineType.ItemLevel then
        return TRACK_STRING_ID_CHAMPION   -- 没有难度行, 直接进入物品等级: 普通难度 对应勇士
    end

    return nil
end

-- 装等染色的升级轨道覆盖: 由 Utils.GetColoredItemLevelText 调用, 返回覆盖后的 r, g, b
function Utils.GetItemUpgradeTrackColor(info, r, g, b)
    if not ItemInfoOverlay:GetConfig("color.itemLevel.itemUpgrade") then
        return r, g, b
    end

    local trackStringID
    if C_Item.IsEquippableItem(info.itemLink) then
        trackStringID = GetEquippableTrackStringID(info.itemLink)
    elseif (info.classID == Enum.ItemClass.Reagent and info.subclassID == Enum.ItemReagentSubclass.ContextToken)
        or (info.classID == Enum.ItemClass.Miscellaneous and info.subclassID == Enum.ItemMiscellaneousSubclass.Junk and info.itemQuality >= Enum.ItemQuality.Epic) then
        trackStringID = GetTokenTrackStringID(info.itemLink)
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
        r, g, b = C_Item.GetItemQualityColor(info.itemQuality)
    end

    return r, g, b
end

