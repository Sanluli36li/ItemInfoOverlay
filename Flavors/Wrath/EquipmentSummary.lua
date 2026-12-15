local ADDON_NAME, ItemInfoOverlay = ...

local Module = ItemInfoOverlay:GetModule("equipmentSummary")

-- 观察对象的装备先到、天赋数据后到, 收到 INSPECT_READY 后重算一次
Module.REFRESH_ON_INSPECT_READY = true

-- 属性行沿用无限服那一套: 力量/敏捷/智力 + 耐力/精神 + 法术强度/法术治疗/攻击强度
--                             + 命中/爆击/急速/精准/破甲 + 防御等级/躲闪/招架/韧性
--                             + 每5秒回蓝 + 五系抗性
-- 巫妖王之怒没有的属性值恒为 0, optional 行会自动省略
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
        { key = "ITEM_MOD_SPELL_HEALING_DONE_SHORT", color = "ff00ff00", optional = true },
        { key = "ITEM_MOD_ATTACK_POWER_SHORT", color = "ff00ff00", optional = true },
        -- 输出向副属性
        { key = "ITEM_MOD_HIT_RATING_SHORT", color = "ff00ff00", optional = true },
        { key = "ITEM_MOD_CRIT_RATING_SHORT", color = "ff00ff00", optional = true },
        { key = "ITEM_MOD_HASTE_RATING_SHORT", color = "ff00ff00", optional = true },
        { key = "ITEM_MOD_EXPERTISE_RATING_SHORT", color = "ff00ff00", optional = true },
        { key = "ITEM_MOD_ARMOR_PENETRATION_RATING_SHORT", color = "ff00ff00", optional = true },
        -- 生存向副属性
        { key = "ITEM_MOD_DEFENSE_SKILL_RATING", color = "ff00ff00", optional = true },
        { key = "ITEM_MOD_DODGE_RATING", color = "ff00ff00", optional = true },
        { key = "ITEM_MOD_PARRY_RATING", color = "ff00ff00", optional = true },
        { key = "ITEM_MOD_RESILIENCE_RATING_SHORT", color = "ff007fff", optional = true },
        { key = "ITEM_MOD_MANA_REGENERATION", color = "ff00ff00", optional = true },
        -- 抗性: 只在对应抗性装出现
        { key = "ITEM_MOD_FIRE_RESISTANCE", color = "ff007fff", optional = true },
        { key = "ITEM_MOD_FROST_RESISTANCE", color = "ff007fff", optional = true },
        { key = "ITEM_MOD_SHADOW_RESISTANCE", color = "ff007fff", optional = true },
        { key = "ITEM_MOD_NATURE_RESISTANCE", color = "ff007fff", optional = true },
        { key = "ITEM_MOD_ARCANE_RESISTANCE", color = "ff007fff", optional = true },
    },
}

-- 属性图标四格按"同一职责的四种属性尽量各占一格"来分配
-- 坦克: 防等(1) 命中(2) 躲闪(3) 招架(4)
-- 近战: 攻强(1) 命中(2) 精准(3) 爆击(4)
-- 法系: 法强(1) 命中(2) 急速(3) 爆击(4)
-- 治疗: 法术治疗(1) 回蓝(2) 精神(3) 爆击(4)
Module.STAT_ICON_DEFS = {
    -- 第 1 格是职责标记: 防等=坦克, 法术治疗=治疗; 攻强/法强其后, 力敏智最后兜底
    { "ITEM_MOD_DEFENSE_SKILL_RATING", "ITEM_MOD_SPELL_HEALING_DONE_SHORT", "ITEM_MOD_ATTACK_POWER_SHORT",
      "ITEM_MOD_SPELL_POWER_SHORT", "ITEM_MOD_STRENGTH_SHORT", "ITEM_MOD_AGILITY_SHORT", "ITEM_MOD_INTELLECT_SHORT" },
    -- 命中是坦克与输出的共同需求, 单独一格
    { "ITEM_MOD_HIT_RATING_SHORT", "ITEM_MOD_MANA_REGENERATION" },
    -- 生存向: 躲闪(坦) / 精神(治疗) / 精准(近战) / 急速(法系), 四者互斥
    { "ITEM_MOD_DODGE_RATING", "ITEM_MOD_SPIRIT_SHORT", "ITEM_MOD_EXPERTISE_RATING_SHORT", "ITEM_MOD_HASTE_RATING_SHORT" },
    -- 反击向: 招架(坦) / 爆击 / 破甲
    { "ITEM_MOD_PARRY_RATING", "ITEM_MOD_CRIT_RATING_SHORT", "ITEM_MOD_ARMOR_PENETRATION_RATING_SHORT" },
}

-- 设置面板预览用的装备: 巫妖王之怒数据库里存在的武器
Module.PREVIEW_ITEMS = {
    { id = 32837, link = "|cffff8000|Hitem:32837::::::::70:::::|h[埃辛诺斯战刃]|h|r" },
    { id = 22691, link = "|cffa335ee|Hitem:22691::::::::70:::::|h[堕落的灰烬使者]|h|r" },
    { id = 22630, link = "|cffff8000|Hitem:22630::::::::70:::::|h[埃提耶什，守护者的传说之杖]|h|r" },
}