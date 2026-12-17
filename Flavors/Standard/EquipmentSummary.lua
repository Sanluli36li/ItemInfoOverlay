local ADDON_NAME, ItemInfoOverlay = ...

local Module = ItemInfoOverlay:GetModule("equipmentSummary")
local L = ItemInfoOverlay.Locale
local Compat = ItemInfoOverlay.Compat

Module.HAS_ITEM_UPGRADE_TRACK = Compat.Caps.IS_STANDARD
Module.HAS_PVP_ITEM_LEVEL = Compat.Caps.IS_STANDARD
Module.HAS_MASTERY_COEFFICIENT = true
Module.REFRESH_ON_INSPECT_READY = true

-- 百分比列格式
local function FormatPercent(bonus)
    return format("%.1f%%", bonus)
end

-- 精通按专精系数显示:
-- 有系数时显示“递减后百分比 × 系数”的实际效果; 系数来自旧版本存档时把系数标黄提醒
-- 没有该专精的缓存时退回只显示未乘系数的百分比
local function FormatMasteryPercent(bonus, ctx)
    local coefficient = ctx.masteryCoefficient
    if coefficient then
        local coefficientText = format("x%.2f", coefficient)
        if ctx.masteryCoefficientStale then
            coefficientText = "|cffffff00"..coefficientText.."|r"
        end
        return format("%.1f%% (%s)", bonus * coefficient, coefficientText)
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

-- 属性图标: 正式服的单件装备最多带 爆击/急速/精通/全能 中的四种, 一格一种, 不合并
Module.STAT_ICON_DEFS = {
    { "ITEM_MOD_CRIT_RATING_SHORT" },
    { "ITEM_MOD_HASTE_RATING_SHORT" },
    { "ITEM_MOD_MASTERY_RATING_SHORT" },
    { "ITEM_MOD_VERSATILITY" },
}

-- 升级轨道列测宽用的文本, 按 CONFIG_ITEM_UPGRADE_TRACK_STYLE 的三种样式排列 (神话 6/6)
Module.ITEM_UPGRADE_WIDTH_TEXT = {
    [1] = L["color.itemLevel.itemUpgrade.myth"].." 6/6",
    [2] = L["color.itemLevel.itemUpgrade.myth"],
    [3] = "6/6",
}
