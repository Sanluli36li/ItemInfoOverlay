local ADDON_NAME, ItemInfoOverlay = ...

local Utils = ItemInfoOverlay:GetModule("utils")
local Compat = ItemInfoOverlay.Compat

-- 附魔: MoP 仍是"附魔卷轴"时代, 与 WLK 基本一致 (戒指靠附魔专业, 盾牌/副手不能附)
Utils.EquipLocCanEnchant = {
    INVTYPE_HEAD = true,            -- 头部
    INVTYPE_NECK = false,           -- 颈部
    INVTYPE_SHOULDER = true,        -- 肩部
    INVTYPE_CLOAK = true,           -- 背部
    INVTYPE_CHEST = true,           -- 胸部
    INVTYPE_ROBE = true,            -- 胸部 (长袍)
    INVTYPE_WRIST = true,           -- 手腕
    INVTYPE_HAND = true,            -- 手部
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
    INVTYPE_SHIELD = false,         -- 盾牌
    INVTYPE_HOLDABLE = false,       -- 副手
}

Utils.GetSpecNameAndIcon = Utils.GetSpecializationDetails
Utils.MASTERY_MIN_LEVEL = SHOW_MASTERY_LEVEL

-- 用近战命中采样，装备上的命中和精准分别统计，不把其他来源的法术命中算入命中行。
local COMBAT_RATINGS = {
    ITEM_MOD_CRIT_RATING_SHORT = CR_CRIT_SPELL,
    ITEM_MOD_HASTE_RATING_SHORT = CR_HASTE_SPELL,
    ITEM_MOD_MASTERY_RATING_SHORT = CR_MASTERY,
    ITEM_MOD_HIT_RATING_SHORT = CR_HIT_MELEE,
    ITEM_MOD_EXPERTISE_RATING_SHORT = CR_EXPERTISE,
}

-- 熊猫人的等级加成线性增长，精通的加成也尚未乘专精系数。
local function SampleRatingPerPercent(api, index)
    local rating = api.GetCombatRating(index)
    if type(rating) ~= "number" or rating <= 0 then return end
    local bonus = api.GetCombatRatingBonus(index)
    if type(bonus) ~= "number" or bonus <= 0 then return end
    local rate = rating / bonus
    if rate > 0 and rate < math.huge then
        return rate
    end
end

function Utils.UpdateCombatStatsRatings(onlyMissing)
    local level = UnitLevel("player")
    local api = Compat.API
    if not level or level <= 0 or not api.GetCombatRating or not api.GetCombatRatingBonus then return end

    local ratings, updated = {}, false
    for key, index in pairs(COMBAT_RATINGS) do
        if key ~= "ITEM_MOD_MASTERY_RATING_SHORT" or Utils.CanShowMastery(level) then
            -- 换装后某项可能归零，同级的有效样本应保留，不能被其他属性的更新清掉。
            local cached = Utils.GetCombatStatsRatings(key, level)
            local rate = (not onlyMissing or not cached) and SampleRatingPerPercent(api, index)
            ratings[key] = rate or cached
            if rate then updated = true end
        end
    end
    if updated then
        Utils.StoreCombatStatsRatings(level, ratings)
        return level
    end
end

-- 登录或升级时采集全部属性，之后只补采该等级还缺少的项。
function Utils:COMBAT_RATING_UPDATE()
    local level = Utils.UpdateCombatStatsRatings(true)
    if level then
        ItemInfoOverlay:ForAllModules("OnCombatStatsRatingsChanged", level)
    end
end
Utils:RegisterEvent("COMBAT_RATING_UPDATE")
