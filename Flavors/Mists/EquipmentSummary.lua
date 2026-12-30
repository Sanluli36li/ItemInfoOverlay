local ADDON_NAME, ItemInfoOverlay = ...

local Module = ItemInfoOverlay:GetModule("equipmentSummary")
local L = ItemInfoOverlay.Locale

-- MoP 没有物品升级轨道和 PvP 装等
Module.HAS_ITEM_UPGRADE_TRACK = false
Module.HAS_PVP_ITEM_LEVEL = false
Module.HAS_MASTERY_COEFFICIENT = true
Module.REFRESH_ON_INSPECT_READY = true

-- 命中、精准多留一位小数，便于区分接近上限的数值。
local function FormatHitOrExpertise(bonus)
    return format("%.2f%%", bonus)
end

-- 属性: 主属性(力量/敏捷/智力 之一) + 耐力
--       + 爆击/急速/精通 + 命中/精准 + 精神 + PvP 强度/韧性
-- 命中/精准/精神/PvP 走 optional, 客户端没有对应全局文案时该行自动不显示
-- 按角色等级使用各属性实测的转化率，不套用正式服的递减曲线。
Module.STAT_DEF = {
    percentColumn = true,
    rows = {
        { primary = true, color = "ffffffff", fallback = L["equipmentSummary.mainStat"] },
        { key = "ITEM_MOD_STAMINA_SHORT", color = "ffffffff" },
        { key = "ITEM_MOD_CRIT_RATING_SHORT", color = "ff00ff00", pctFormat = Module.FormatPercent },
        { key = "ITEM_MOD_HASTE_RATING_SHORT", color = "ff00ff00", pctFormat = Module.FormatPercent },
        { key = "ITEM_MOD_MASTERY_RATING_SHORT", color = "ff00ff00", pctFormat = Module.FormatMasteryPercent },
        { key = "ITEM_MOD_HIT_RATING_SHORT", color = "ff007fff", optional = true, pctFormat = FormatHitOrExpertise, pctColor = "ff007fff" },
        { key = "ITEM_MOD_EXPERTISE_RATING_SHORT", color = "ff007fff", optional = true, pctFormat = FormatHitOrExpertise, pctColor = "ff007fff" },
        { key = "ITEM_MOD_SPIRIT_SHORT", color = "ff007fff", optional = true },
        { key = "ITEM_MOD_PVP_POWER", color = "ff007fff", optional = true },
        { key = "ITEM_MOD_RESILIENCE_RATING_SHORT", color = "ff007fff", optional = true },
    },
}

-- 属性图标四格: 爆击/急速/精通, 第四格优先精神 (治疗装), 其次命中
Module.STAT_ICON_DEFS = {
    { "ITEM_MOD_CRIT_RATING_SHORT" },
    { "ITEM_MOD_HASTE_RATING_SHORT" },
    { "ITEM_MOD_MASTERY_RATING_SHORT" },
    { "ITEM_MOD_HIT_RATING_SHORT", "ITEM_MOD_EXPERTISE_RATING_SHORT", "ITEM_MOD_SPIRIT_SHORT" },
}

-- 设置面板预览用的装备 (MoP 客户端数据库里存在的旧版本物品即可)
Module.PREVIEW_ITEMS = {
    { id = 40467, link = "|cffa335ee|Hitem:40467::::::::90:::::|h[勇猛的梦游者罩帽]|h|r" },
    { id = 40466, link = "|cffa335ee|Hitem:40466::::::::90:::::|h[勇猛的梦游者护手]|h|r" },
    { id = 40465, link = "|cffa335ee|Hitem:40465::::::::90:::::|h[勇猛的梦游者护腿]|h|r" },
}
