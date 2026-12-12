-- 无限 (Camelot) 专属的装备总览补充
-- 只由 ItemInfoOverlay_Camelot.toc 加载 (正式服走 Mainline/EquipmentSummary.lua), 无需再做版本判断

local ADDON_NAME, ItemInfoOverlay = ...

local Module = ItemInfoOverlay:GetModule("equipmentSummary")

Module.USE_FULL_UNIT_NAME = true
Module.ANCHOR_TO_SIDE_TABS = true
Module.REFRESH_ON_INSPECT_READY = true

-- 经典系客户端多一个远程/圣物栏位(18号), 名称按职业区分 (由 GetRangedSlotName 决定)
-- 面板已经在 EquipmentSummary.xml 里实例化过, 所以补完槽位后要让面板重排一次
if GetInventorySlotInfo("RANGEDSLOT") ~= nil then
    Module.EQUIPMENT_SLOTS[#Module.EQUIPMENT_SLOTS + 1] = { slotId = 18, name = RANGEDSLOT, ranged = true }
    Module:RelayoutEquipmentSlots()
end

-- 无限口径: 力/敏/智各司其职, 不合成"主属性"一行; 无精通/全能/装等百分比换算
Module.STAT_DEF = {
    percentColumn = false,
    rows = {
        { key = "ITEM_MOD_STRENGTH_SHORT", color = "ffffffff", optional = true },
        { key = "ITEM_MOD_AGILITY_SHORT", color = "ffffffff", optional = true },
        { key = "ITEM_MOD_INTELLECT_SHORT", color = "ffffffff", optional = true },
        { key = "ITEM_MOD_STAMINA_SHORT", color = "ffffffff" },
        { key = "ITEM_MOD_SPIRIT_SHORT", color = "ffffffff", optional = true },
        -- 法强 / 攻强: 鼠标提示里解析不到, 由 Utils.SupplementStatsFromApi 用 GetItemStats 补
        { key = "ITEM_MOD_SPELL_POWER_SHORT", color = "ffffffff", optional = true },
        { key = "ITEM_MOD_ATTACK_POWER_SHORT", color = "ffffffff", optional = true },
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
