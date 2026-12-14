local ADDON_NAME, ItemInfoOverlay = ...

local Module = ItemInfoOverlay:GetModule("equipmentSummary")

-- 观察对象的装备先到、天赋数据后到, 收到 INSPECT_READY 后重算一次
Module.REFRESH_ON_INSPECT_READY = true

-- 属性行沿用无限服那一套: 力量/敏捷/智力 + 耐力/精神 + 法术强度/攻击强度
--                             + 命中/爆击/破甲 + 防御等级/躲闪/招架 + 每5秒回蓝 + 五系抗性
-- 经典旧世没有的属性值恒为 0, optional 行会自动省略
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
        { key = "ITEM_MOD_ARMOR_PENETRATION_RATING_SHORT", color = "ff00ff00", optional = true },
        -- 生存向副属性
        { key = "ITEM_MOD_DEFENSE_SKILL_RATING", color = "ff00ff00", optional = true },
        { key = "ITEM_MOD_DODGE_RATING", color = "ff00ff00", optional = true },
        { key = "ITEM_MOD_PARRY_RATING", color = "ff00ff00", optional = true },
        { key = "ITEM_MOD_MANA_REGENERATION", color = "ff00ff00", optional = true },
        -- 抗性: 只在对应抗性装出现
        { key = "ITEM_MOD_FIRE_RESISTANCE", color = "ff007fff", optional = true },
        { key = "ITEM_MOD_FROST_RESISTANCE", color = "ff007fff", optional = true },
        { key = "ITEM_MOD_SHADOW_RESISTANCE", color = "ff007fff", optional = true },
        { key = "ITEM_MOD_NATURE_RESISTANCE", color = "ff007fff", optional = true },
        { key = "ITEM_MOD_ARCANE_RESISTANCE", color = "ff007fff", optional = true },
    },
}

-- 属性图标四格沿用无限服的分配: 攻强/法强/防等, 命中/回蓝/躲闪, 爆击/招架, 破甲/精神/格挡
Module.STAT_ICON_DEFS = {
    { "ITEM_MOD_ATTACK_POWER_SHORT", "ITEM_MOD_SPELL_POWER_SHORT", "ITEM_MOD_DEFENSE_SKILL_RATING",
      "ITEM_MOD_STRENGTH_SHORT", "ITEM_MOD_AGILITY_SHORT", "ITEM_MOD_INTELLECT_SHORT" },
    { "ITEM_MOD_HIT_RATING_SHORT", "ITEM_MOD_MANA_REGENERATION", "ITEM_MOD_DODGE_RATING" },
    { "ITEM_MOD_CRIT_RATING_SHORT", "ITEM_MOD_PARRY_RATING" },
    { "ITEM_MOD_ARMOR_PENETRATION_RATING_SHORT", "ITEM_MOD_SPIRIT_SHORT", "ITEM_MOD_BLOCK_RATING" },
}

-- 设置面板预览用的装备: 经典旧世数据库里存在的传说武器
Module.PREVIEW_ITEMS = {
    { id = 17182, link = "|cffff8000|Hitem:17182::::::::60:::::|h[萨弗拉斯，炎魔拉格纳罗斯之手]|h|r" },
    { id = 19019, link = "|cffff8000|Hitem:19019::::::::60:::::|h[雷霆之怒，逐风者的祝福之剑]|h|r" },
    { id = 22630, link = "|cffff8000|Hitem:22630::::::::60:::::|h[埃提耶什，守护者的传说之杖]|h|r" },
}