local ADDON_NAME, ItemInfoOverlay = ...

local Module = ItemInfoOverlay:GetModule("equipmentSummary")

-- 属性: 力量/敏捷/智力 + 耐力/精神 + 法术强度/攻击强度
--       + 命中/爆击/精准/韧性 + 防御等级/躲闪/招架 + 每5秒回蓝 + 五系抗性
-- 客户端没有对应文案的行会自动省略
Module.STAT_DEF = {
    percentColumn = false,
    rows = {
        -- 主属性与资源
        { key = "ITEM_MOD_STRENGTH_SHORT", color = "ffffffff", optional = true },
        { key = "ITEM_MOD_AGILITY_SHORT", color = "ffffffff", optional = true },
        { key = "ITEM_MOD_INTELLECT_SHORT", color = "ffffffff", optional = true },
        { key = "ITEM_MOD_STAMINA_SHORT", color = "ffffffff" },
        { key = "ITEM_MOD_SPIRIT_SHORT", color = "ffffffff", optional = true },
        { key = "ITEM_MOD_SPELL_POWER_SHORT", color = "ff00ff00", optional = true },
        { key = "ITEM_MOD_ATTACK_POWER_SHORT", color = "ff00ff00", optional = true },
        -- 输出向副属性
        { key = "ITEM_MOD_HIT_RATING_SHORT", color = "ff00ff00", optional = true },
        { key = "ITEM_MOD_CRIT_RATING_SHORT", color = "ff00ff00", optional = true },
        { key = "ITEM_MOD_EXPERTISE_RATING_SHORT", color = "ff00ff00", optional = true },
        -- 生存向副属性
        { key = "ITEM_MOD_DEFENSE_SKILL_RATING", color = "ff00ff00", optional = true },
        { key = "ITEM_MOD_DODGE_RATING", color = "ff00ff00", optional = true },
        { key = "ITEM_MOD_PARRY_RATING", color = "ff00ff00", optional = true },
        { key = "ITEM_MOD_MANA_REGENERATION", color = "ff00ff00", optional = true },
        -- PvP
        { key = "ITEM_MOD_RESILIENCE_RATING_SHORT", color = "ff007fff", optional = true },
        -- 抗性: 只在对应抗性装出现
        { key = "ITEM_MOD_FIRE_RESISTANCE", color = "ff007fff", optional = true },
        { key = "ITEM_MOD_FROST_RESISTANCE", color = "ff007fff", optional = true },
        { key = "ITEM_MOD_SHADOW_RESISTANCE", color = "ff007fff", optional = true },
        { key = "ITEM_MOD_NATURE_RESISTANCE", color = "ff007fff", optional = true },
        { key = "ITEM_MOD_ARCANE_RESISTANCE", color = "ff007fff", optional = true },
    },
}

-- 属性图标: 四格按"同一职责的四种属性各占一格"来分配
-- 物理: 攻强 命中 爆击 精准; 法系: 法强 回蓝 爆击 智力; 坦克: 防等 躲闪 招架 耐力
Module.STAT_ICON_DEFS = {
    { "ITEM_MOD_ATTACK_POWER_SHORT", "ITEM_MOD_SPELL_POWER_SHORT", "ITEM_MOD_DEFENSE_SKILL_RATING",
      "ITEM_MOD_STRENGTH_SHORT", "ITEM_MOD_AGILITY_SHORT", "ITEM_MOD_INTELLECT_SHORT" },
    { "ITEM_MOD_HIT_RATING_SHORT", "ITEM_MOD_MANA_REGENERATION", "ITEM_MOD_DODGE_RATING" },
    { "ITEM_MOD_CRIT_RATING_SHORT", "ITEM_MOD_PARRY_RATING" },
    { "ITEM_MOD_EXPERTISE_RATING_SHORT", "ITEM_MOD_SPIRIT_SHORT", "ITEM_MOD_STAMINA_SHORT" },
}

-- 设置面板预览用的装备: 燃烧的远征数据库里存在的武器
Module.PREVIEW_ITEMS = {
    { id = 32837, link = "|cffff8000|Hitem:32837::::::::70:::::|h[埃辛诺斯战刃]|h|r" },
    { id = 22691, link = "|cffa335ee|Hitem:22691::::::::70:::::|h[堕落的灰烬使者]|h|r" },
    { id = 22630, link = "|cffff8000|Hitem:22630::::::::70:::::|h[埃提耶什，守护者的传说之杖]|h|r" },
}