local ADDON_NAME, ItemInfoOverlay = ...

local Module = ItemInfoOverlay:GetModule("equipmentSummary")
local Compat = ItemInfoOverlay.Compat
local issecretvalue = issecretvalue or function() return false end

Module.USE_FULL_UNIT_NAME = true
Module.ANCHOR_TO_SIDE_TABS = true
Module.REFRESH_ON_INSPECT_READY = true

-- 18 号远程/圣物栏位由基础文件按客户端是否登记该栏位来补, 这里不再追加

-- 无限 1～60 级的换算相同，自己和观察对象都直接用装备属性总值查询百分比。
local function RatingRow(key, index)
    local function FormatRating(value)
        local getBonus = Compat.API.GetCombatRatingBonusForCombatRatingValue
        if not getBonus or not index then return nil end
        local ok, bonus = pcall(getBonus, index, value)
        if not ok or issecretvalue(bonus) or type(bonus) ~= "number" then return nil end
        if not (math.abs(bonus) < math.huge) then return nil end
        return Module.FormatPercent(bonus)
    end
    -- 部分装备会降低招架几率，合计为负时也要显示。
    return { key = key, color = "ff00ff00", optional = true, showNegative = true, valueFormat = FormatRating }
end

-- 属性: 力量/敏捷/智力 + 耐力/精神 + 法术强度(或法术伤害/法术治疗) + 攻击强度
--       + 命中/爆击/急速/精准 + 防御技能/躲闪/招架/格挡 + 每5秒回蓝 + 五系抗性
Module.STAT_DEF = {
    percentColumn = false,
    rows = {
        -- 主属性与资源
        { key = "ITEM_MOD_STRENGTH_SHORT", color = "ffffffff", optional = true },
        { key = "ITEM_MOD_AGILITY_SHORT", color = "ffffffff", optional = true },
        { key = "ITEM_MOD_INTELLECT_SHORT", color = "ffffffff", optional = true },
        { key = "ITEM_MOD_STAMINA_SHORT", color = "ffffffff" },
        { key = "ITEM_MOD_SPIRIT_SHORT", color = "ffffffff", optional = true },
        -- 法强计入法伤/法疗: 两者相等合并为法术强度, 不等分别显示 (见 Shared/EquipmentSummary.lua)
        { spellStats = true, color = "ff00ff00" },
        { key = "ITEM_MOD_ATTACK_POWER_SHORT", color = "ff00ff00", optional = true },
        -- 近战、远程和法术共享命中、爆击和急速，汇总全身装备的属性后再换算。
        RatingRow("ITEM_MOD_HIT_RATING_SHORT", CR_HIT_MELEE or CR_HIT_SPELL),
        RatingRow("ITEM_MOD_CRIT_RATING_SHORT", CR_CRIT_MELEE or CR_CRIT_SPELL),
        RatingRow("ITEM_MOD_HASTE_RATING_SHORT", CR_HASTE_MELEE or CR_HASTE_SPELL),
        RatingRow("ITEM_MOD_EXPERTISE_RATING_SHORT", CR_EXPERTISE),
        -- 防御技能保留点数，格挡几率不包含格挡值。
        { key = "ITEM_MOD_DEFENSE_SKILL_RATING", color = "ff00ff00", optional = true },
        RatingRow("ITEM_MOD_DODGE_RATING", CR_DODGE),
        RatingRow("ITEM_MOD_PARRY_RATING", CR_PARRY),
        RatingRow("ITEM_MOD_BLOCK_RATING", CR_BLOCK),
        { key = "ITEM_MOD_MANA_REGENERATION", color = "ff00ff00", optional = true },
        -- 抗性: 只在对应抗性装出现
        { key = "ITEM_MOD_FIRE_RESISTANCE", color = "ff007fff", optional = true },
        { key = "ITEM_MOD_FROST_RESISTANCE", color = "ff007fff", optional = true },
        { key = "ITEM_MOD_SHADOW_RESISTANCE", color = "ff007fff", optional = true },
        { key = "ITEM_MOD_NATURE_RESISTANCE", color = "ff007fff", optional = true },
        { key = "ITEM_MOD_ARCANE_RESISTANCE", color = "ff007fff", optional = true },
    },
}

-- 属性图标: 四格按"同一职责的四种属性尽量各占一格"来分配, 不是一个属性类别挤一格
-- 坦克: 防等(1) 命中(2) 躲闪(3) 招架(4)
-- 近战: 攻强(1) 命中(2) 精准(3) 爆击(4)
-- 法系: 法强(1) 命中(2) 急速(3) 爆击(4)
-- 治疗: 法术治疗(1) 回蓝(2) 精神(3) 爆击(4)
-- 一件装备最多显示四格, 一眼能看出它符合哪个职责、哪一格缺了
Module.STAT_ICON_DEFS = {
    -- 第 1 格是职责标记: 防等=坦克, 法术治疗=治疗; 攻强/法强其后, 力敏智最后兜底
    { "ITEM_MOD_DEFENSE_SKILL_RATING", "ITEM_MOD_SPELL_HEALING_DONE_SHORT", "ITEM_MOD_ATTACK_POWER_SHORT",
      "ITEM_MOD_SPELL_POWER_SHORT", "ITEM_MOD_STRENGTH_SHORT", "ITEM_MOD_AGILITY_SHORT", "ITEM_MOD_INTELLECT_SHORT" },
    -- 命中是坦克与输出的共同需求, 单独一格
    { "ITEM_MOD_HIT_RATING_SHORT", "ITEM_MOD_MANA_REGENERATION" },
    -- 生存向: 躲闪(坦) / 精神(治疗) / 精准(近战) / 急速(法系), 四者互斥
    { "ITEM_MOD_DODGE_RATING", "ITEM_MOD_SPIRIT_SHORT", "ITEM_MOD_EXPERTISE_RATING_SHORT", "ITEM_MOD_HASTE_RATING_SHORT" },
    -- 招架(坦) / 爆击
    { "ITEM_MOD_PARRY_RATING", "ITEM_MOD_CRIT_RATING_SHORT" },
}
