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

-- 熊猫人没有副属性递减。角色面板的等级加成尚未乘以专精系数，
-- 用同一时刻的精通等级 / 等级加成即可得到当前角色等级的转化率。
function Utils.UpdateCombatStatsRatings()
    local level = UnitLevel("player")
    if not Utils.CanShowMastery(level) then return end

    local api = Compat.API
    if not CR_MASTERY or not api.GetCombatRating or not api.GetCombatRatingBonus then return end

    local rating = api.GetCombatRating(CR_MASTERY)
    local bonus = api.GetCombatRatingBonus(CR_MASTERY)
    -- 还没有精通装备或角色属性尚未就绪时，保留该等级之前的有效样本。
    if type(rating) == "number" and rating > 0 and type(bonus) == "number" and bonus > 0 then
        Utils.StoreCombatStatsRatings(level, { ITEM_MOD_MASTERY_RATING_SHORT = rating / bonus })
        return true
    end
end

-- 登录时精通可能为零，首次获得精通后补采，避免每次战斗属性变化都写入存档。
function Utils:COMBAT_RATING_UPDATE()
    local level = UnitLevel("player")
    if not Utils.GetCombatStatsRatings("ITEM_MOD_MASTERY_RATING_SHORT", level) and Utils.UpdateCombatStatsRatings() then
        ItemInfoOverlay:ForAllModules("OnCombatStatsRatingsChanged", level)
    end
end
Utils:RegisterEvent("COMBAT_RATING_UPDATE")
