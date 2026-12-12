local ADDON_NAME, ItemInfoOverlay = ...

local Module = ItemInfoOverlay:GetModule("equipmentSummary")

Module.USE_FULL_UNIT_NAME = true
Module.ANCHOR_TO_SIDE_TABS = true
Module.REFRESH_ON_INSPECT_READY = true

-- 多一个远程/圣物栏位(18号), 名称按职业区分 (由 GetRangedSlotName 决定)
-- 面板已经在 EquipmentSummary.xml 里实例化过, 所以补完槽位后要让面板重排一次
if GetInventorySlotInfo("RANGEDSLOT") ~= nil then
    Module.EQUIPMENT_SLOTS[#Module.EQUIPMENT_SLOTS + 1] = { slotId = 18, name = RANGEDSLOT, ranged = true }
    Module:RelayoutEquipmentSlots()
end

-- 属性: 力量/敏捷/智力 + 耐力/精神 + 法术强度/攻击强度
--       + 命中/爆击/破甲 + 防御等级/躲闪/招架 + 每5秒回蓝 + 五系抗性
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

-- 属性图标: 四格按"同一职责的四种属性各占一格"来分配, 不是一个属性类别挤一格
-- 物理: 攻强(1) 命中(2) 爆击(3) 破甲(4)
-- 法系: 法强(1) 命中(2) 爆击(3) 精神(4)
-- 治疗: 法强(1) 回蓝(2) 爆击(3) 精神(4)
-- 坦克: 防等(1) 躲闪(2) 招架(3) 格挡(4)
-- 一件装备最多显示四格, 一眼能看出它符合哪个职责、哪一格缺了
Module.STAT_ICON_DEFS = {
    -- 力/敏/智 放这一格的最低优先级: 只有装备完全不带攻强/法强/防等时才用来兜底
    { "ITEM_MOD_ATTACK_POWER_SHORT", "ITEM_MOD_SPELL_POWER_SHORT", "ITEM_MOD_DEFENSE_SKILL_RATING",
      "ITEM_MOD_STRENGTH_SHORT", "ITEM_MOD_AGILITY_SHORT", "ITEM_MOD_INTELLECT_SHORT" },
    { "ITEM_MOD_HIT_RATING_SHORT", "ITEM_MOD_MANA_REGENERATION", "ITEM_MOD_DODGE_RATING" },
    { "ITEM_MOD_CRIT_RATING_SHORT", "ITEM_MOD_PARRY_RATING" },
    { "ITEM_MOD_ARMOR_PENETRATION_RATING_SHORT", "ITEM_MOD_SPIRIT_SHORT", "ITEM_MOD_BLOCK_RATING" },
}
