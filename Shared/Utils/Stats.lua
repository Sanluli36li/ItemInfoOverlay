local ADDON_NAME, ItemInfoOverlay = ...

local Utils = ItemInfoOverlay:GetModule("utils")
local Compat = ItemInfoOverlay.Compat
if not (Compat.Caps.IS_STANDARD or Compat.Caps.IS_MISTS) then
    return
end

local issecretvalue = issecretvalue or function() return false end

local function IsPositiveNumber(value)
    return not issecretvalue(value) and type(value) == "number" and value > 0 and value < math.huge
end

function Utils.CanShowMastery(level)
    return IsPositiveNumber(level) and (not Utils.MASTERY_MIN_LEVEL or level >= Utils.MASTERY_MIN_LEVEL)
end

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

-- 转化率取自本人的客户端，只能用于相同等级的角色。版本文件提供采样方法。
function Utils.StoreCombatStatsRatings(level, ratings)
    if not IsPositiveNumber(level) then return end
    local statsRatings = ItemInfoOverlay:GetConfig("statsRatings")
    if type(statsRatings) ~= "table" then
        statsRatings = {}
        ItemInfoOverlay:SetConfig("statsRatings", statsRatings)
    end
    ratings.version = GetGameVersionKey()
    statsRatings[level] = ratings
end

function Utils.GetCombatStatsRatings(stat, level)
    if not IsPositiveNumber(level) then return end

    local statsRatings = ItemInfoOverlay:GetConfig("statsRatings")
    local ratings = type(statsRatings) == "table" and statsRatings[level]
    local rate = type(ratings) == "table" and ratings[stat]
    if IsPositiveNumber(rate) then
        return rate
    end
end

function Utils.CalculateStatsRatings(stat, value, level)
    if not IsPositiveNumber(value) then return end
    local rate = Utils.GetCombatStatsRatings(stat, level)
    if not rate then return end

    local bonus = value / rate
    if Utils.ApplyRatingDiminishingReturns then
        return Utils.ApplyRatingDiminishingReturns(stat, bonus)
    end
    return bonus
end

-- 某等级转化率缓存的数据来源版本及其是否与当前主版本不一致:
-- 返回 (是否不一致, 缓存的完整版本号); 旧存档没有记录版本号时第二个返回值为 nil
function Utils.IsCombatStatsRatingsVersionChanged(level)
    local statsRatings = ItemInfoOverlay:GetConfig("statsRatings")
    local levelRatings = type(statsRatings) == "table" and statsRatings[level]
    if type(levelRatings) ~= "table" then
        return false
    end

    local cachedVersion = levelRatings.version
    return GetExpansionVersion(cachedVersion) ~= GetExpansionVersion(GetGameVersionKey()), cachedVersion
end

-- 按专精缓存 GetMasteryEffect 的第二个返回值。观察他人或战斗中无法读取实时值时使用。
local MASTERY_EFFECT_KEY = "masteryEffect"

local function ReadMasteryCoefficient(specID)
    local getEffect = Compat.API.GetMasteryEffect
    if not getEffect or not specID then return end
    if not Utils.CanShowMastery(UnitLevel("player")) then return end

    local ok, _, coefficient = pcall(getEffect)
    if not ok or not IsPositiveNumber(coefficient) then return end

    local cache = ItemInfoOverlay:GetConfig(MASTERY_EFFECT_KEY)
    if type(cache) ~= "table" then
        cache = {}
        ItemInfoOverlay:SetConfig(MASTERY_EFFECT_KEY, cache)
    end
    cache[specID] = { coefficient, GetGameVersionKey() }
    return coefficient
end

function Utils.UpdateMasteryCoefficient()
    ReadMasteryCoefficient(Utils.GetSpecID("player"))
end

function Utils.GetMasteryCoefficient(unit)
    local specID = Utils.GetSpecID(unit)
    if not specID then return nil, false end

    if unit == "player" then
        local coefficient = ReadMasteryCoefficient(specID)
        if coefficient then return coefficient, false end
    end

    local cache = ItemInfoOverlay:GetConfig(MASTERY_EFFECT_KEY)
    local entry = type(cache) == "table" and cache[specID]
    if type(entry) == "table" and IsPositiveNumber(entry[1]) then
        return entry[1], entry[2] ~= GetGameVersionKey(), entry[2]
    end
    return nil, false
end

function Utils:ACTIVE_PLAYER_SPECIALIZATION_CHANGED()
    Utils.UpdateMasteryCoefficient()
end
Utils:RegisterEvent("ACTIVE_PLAYER_SPECIALIZATION_CHANGED")
