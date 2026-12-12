local ADDON_NAME, ItemInfoOverlay = ...

local Module = ItemInfoOverlay:GetModule("equipmentSummary")
local L = ItemInfoOverlay.Locale

Module.HAS_ITEM_UPGRADE_TRACK = true
Module.HAS_PVP_ITEM_LEVEL = true
Module.HAS_MASTERY_COEFFICIENT = true

-- 百分比列的三种口径
local function FormatPercent(bonus)
    return format("%.1f%%", bonus)
end

-- 精通按专精系数显示
local function FormatMasteryPercent(bonus, ctx)
    if ctx.masteryCoefficient then
        return format("%.1f%% (x%.2f)", bonus, ctx.masteryCoefficient)
    end
    return format("%.1f%%", bonus)
end

-- 全能分成增伤/减伤两半
local function FormatVersatilityPercent(bonus)
    return format("%.1f%%|cff7f7f7f/|r%.1f%%", bonus, bonus / 2)
end

-- 属性: 主属性(力量/敏捷/智力 之一) + 耐力 + 爆击/急速/精通/全能 + 加速/吸血/闪避
Module.STAT_DEF = {
    percentColumn = true,
    rows = {
        { primary = true, color = "ffffffff", fallback = L["equipmentSummary.mainStat"] },
        { key = "ITEM_MOD_STAMINA_SHORT", color = "ffffffff" },
        { key = "ITEM_MOD_CRIT_RATING_SHORT", color = "ff00ff00", pctFormat = FormatPercent },
        { key = "ITEM_MOD_HASTE_RATING_SHORT", color = "ff00ff00", pctFormat = FormatPercent },
        { key = "ITEM_MOD_MASTERY_RATING_SHORT", color = "ff00ff00", pctFormat = FormatMasteryPercent },
        { key = "ITEM_MOD_VERSATILITY", color = "ff00ff00", pctFormat = FormatVersatilityPercent },
        { key = "ITEM_MOD_CR_SPEED_SHORT", color = "ff007fff", optional = true, pctFormat = FormatPercent, pctColor = "ff007fff" },
        { key = "ITEM_MOD_CR_LIFESTEAL_SHORT", color = "ff007fff", optional = true, pctFormat = FormatPercent, pctColor = "ff007fff" },
        { key = "ITEM_MOD_CR_AVOIDANCE_SHORT", color = "ff007fff", optional = true, pctFormat = FormatPercent, pctColor = "ff007fff" },
    },
}
