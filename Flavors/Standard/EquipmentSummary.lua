local ADDON_NAME, ItemInfoOverlay = ...

local Module = ItemInfoOverlay:GetModule("equipmentSummary")
local L = ItemInfoOverlay.Locale
local Compat = ItemInfoOverlay.Compat
local issecretvalue = issecretvalue or function() return false end

Module.HAS_ITEM_UPGRADE_TRACK = Compat.Caps.IS_STANDARD
Module.HAS_PVP_ITEM_LEVEL = Compat.Caps.IS_STANDARD
Module.HAS_MASTERY_COEFFICIENT = true
Module.REFRESH_ON_INSPECT_READY = true

-- 自适应装备的 GetItemStats 可能只返回观察者的主属性。对方的主属性仍在同一件
-- 装备的提示中, 但可能是灰色的 DisabledLine。只匹配独立属性行, 不计附魔、宝石和特效。
function Module.GetInspectPrimaryStatValue(tooltipInfo, key)
    if not (tooltipInfo and tooltipInfo.lines) then
        return
    end

    local label = _G[key]
    local aliases = L["equipmentSummary.primaryStatTooltip"]
    local lineTypes = Enum.TooltipDataLineType
    for _, line in ipairs(tooltipInfo.lines) do
        local text = line.leftText
        if not issecretvalue(line.type) and (line.type == lineTypes.None or line.type == lineTypes.DisabledLine)
            and not issecretvalue(text) and type(text) == "string" and text:find("+", 1, true) then
            text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
            text = text:gsub("\194\160", " "):gsub("\226\128\175", " ")
            local number, stat = text:match("^%s*%+(%d[%d,%s.]*)(.-)%s*$")
            if number and (stat == label or (aliases and stat == aliases[key])) then
                local value = tonumber((number:gsub("[,%s.]", "")))
                if value and value > 0 then
                    return value
                end
            end
        end
    end
end

-- 返回补齐后的单件属性和是否需要补查。提示能补回主属性, 但不能替代尚未加载的整张属性表。
function Module.CompleteInspectStats(slot, stats, primaryStat, tooltipInfo)
    if not primaryStat then
        return stats, true
    end
    if stats and (stats[primaryStat] or 0) > 0 then
        return stats, false
    end

    local value = Module.GetInspectPrimaryStatValue(tooltipInfo, primaryStat)
    if value then
        local missingStats = not stats
        stats = stats or {}
        stats[primaryStat] = value
        return stats, missingStats
    end

    -- 项链、戒指和饰品通常没有主属性。读到其他主属性时才需等目标的灰色行。
    if stats and (slot == 2 or (slot >= 11 and slot <= 14)) then
        return stats, (stats.ITEM_MOD_STRENGTH_SHORT or 0) > 0
            or (stats.ITEM_MOD_AGILITY_SHORT or 0) > 0 or (stats.ITEM_MOD_INTELLECT_SHORT or 0) > 0
    end
    return stats, true
end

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
