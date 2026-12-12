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

-- 属性: 力量/敏捷/智力 + 耐力/精神 + 法术强度/攻击强度 + 命中/爆击/急速/精通 + 加速/吸血/闪避
Module.STAT_DEF = {
    percentColumn = false,
    rows = {
        { key = "ITEM_MOD_STRENGTH_SHORT", color = "ffffffff", optional = true },
        { key = "ITEM_MOD_AGILITY_SHORT", color = "ffffffff", optional = true },
        { key = "ITEM_MOD_INTELLECT_SHORT", color = "ffffffff", optional = true },
        { key = "ITEM_MOD_STAMINA_SHORT", color = "ffffffff" },
        { key = "ITEM_MOD_SPIRIT_SHORT", color = "ffffffff", optional = true },
        { key = "ITEM_MOD_SPELL_POWER_SHORT", color = "ff00ff00", optional = true },
        { key = "ITEM_MOD_ATTACK_POWER_SHORT", color = "ff00ff00", optional = true },
        { key = "ITEM_MOD_HIT_RATING_SHORT", color = "ff00ff00", optional = true },
        { key = "ITEM_MOD_CRIT_RATING_SHORT", color = "ff00ff00", optional = true },
        { key = "ITEM_MOD_HASTE_RATING_SHORT", color = "ff00ff00", optional = true },
        { key = "ITEM_MOD_ARMOR_PENETRATION_RATING_SHORT", color = "ff00ff00", optional = true },
        { key = "ITEM_MOD_EXPERTISE_RATING_SHORT", color = "ff00ff00", optional = true },
        { key = "ITEM_MOD_RESILIENCE_RATING_SHORT", color = "ff00ff00", optional = true },
        { key = "ITEM_MOD_CR_SPEED_SHORT", color = "ff007fff", optional = true },
        { key = "ITEM_MOD_CR_LIFESTEAL_SHORT", color = "ff007fff", optional = true },
        { key = "ITEM_MOD_CR_AVOIDANCE_SHORT", color = "ff007fff", optional = true },
    },
}
