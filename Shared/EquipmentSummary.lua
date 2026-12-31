local ADDON_NAME, ItemInfoOverlay = ...

local Module = ItemInfoOverlay:NewModule("equipmentSummary")
local Utils = ItemInfoOverlay:GetModule("utils")
local Compat = ItemInfoOverlay.Compat
local L = ItemInfoOverlay.Locale
local issecretvalue = issecretvalue or function() return false end

-- 角色名: 部分客户端(无限)的角色名带后缀(区服/账号), 需要完整显示
local function GetDisplayUnitName(unit)
    if Module.USE_FULL_UNIT_NAME then
        return GetUnitName(unit, true) or UnitName(unit)
    end

    return UnitNameUnmodified(unit)
end


local CONFIG_PLAYER_ENABLE = "player.enable"
local CONFIG_INSPECT_ENABLE = "inspect.enable"
local CONFIG_SLOT_NAME = "slotName.enable"
local CONFIG_STAT_ICON = "statIcon.enable"
local CONFIG_STAT_ICON_STYLE = "statIcon.style"
local CONFIG_STAT_ICON_TEXT_OFFSET_X = "statIcon.text.offsetX"
local CONFIG_STAT_ICON_TEXT_OFFSET_Y = "statIcon.text.offsetY"
local CONFIG_STYLE = "style"
local CONFIG_FONT = "font"
local CONFIG_FONT_SIZE = "fontSize"
local CONFIG_TITLE_FONT = "title.font"
local CONFIG_TITLE_FONT_SIZE = "title.fontSize"
local CONFIG_ITEM_SETS = "itemSets.enable"
local CONFIG_ITEM_SETS_UNIQUE = "itemSets.unique"
local CONFIG_ITEM_STATS = "itemStats.enable"
local CONFIG_ITEM_LEVEL_COLOR = "itemLevel.color"
local CONFIG_ITEM_LEVEL_STYLE = "itemLevel.style"
local CONFIG_ITEM_UPGRADE_TRACK = "itemUpgradeTrack.enable"
local CONFIG_ITEM_UPGRADE_TRACK_STYLE = "itemUpgradeTrack.style"
local CONFIG_ITEM_UPGRADE_TRACK_REMOVE_BRACKETS = "itemUpgradeTrack.removeBrackets"
local CONFIG_BACKDROP_ALPHA = "backdrop.alpha"
local CONFIG_ENCHANT_AND_SOCKETS = "enchantAndSockets.enable"

local ITEM_LEVEL_AND_SPEC_FORMAT = "|cffffd200"..ITEM_LEVEL:gsub("%%d", "%%.1f").."|r %s%s%s|r\n "
-- 怀旧服没有 PVP 装等这一行, 该全局字符串为 nil, 此时不生成双行格式
local ITEM_LEVEL_AND_SPEC_WITH_PVP_FORMAT = ITEM_UPGRADE_PVP_ITEM_LEVEL_STAT_FORMAT and
    "|cffffd200"..ITEM_LEVEL:gsub("%%d", "%%.1f").."|r %s%s%s|r\n|cffffd200"..ITEM_UPGRADE_PVP_ITEM_LEVEL_STAT_FORMAT:gsub("%%d", "%%.1f").."|r\n "
local ITEM_SET_BONUS_PATTERN = ITEM_SET_BONUS:gsub("%%s", "(.+)")
local ITEM_SET_BONUS_GRAY_PATTERN = ITEM_SET_BONUS_GRAY:gsub("%(%%d%)", "%%(%%d+%%)"):gsub("%%s", "(.+)")

-- 属性统计: 每个版本一套行定义, 由版本文件填 Module.STAT_DEF
-- percentColumn  是否需要百分比列
-- rows           行定义, 字段:
--   key      采集键, 与 C_Item.GetItemStats 返回的键名一致, 否则读到的恒为 0
--   primary  true 表示按当前专精显示单项主属性 (正式服、熊猫人)
--   color    数值颜色
--   optional true 表示数值为 0 时整行省略
--   showNegative 允许可选行显示负值
--   valueFormat 直接格式化数值列，返回 nil 时显示占位符
--   pctFormat 百分比格式化函数 (bonus, ctx)，同时决定提示中列出哪些转化率
--   pctColor  百分比颜色, 达到递减阈值时改为黄色
Module.STAT_DEF = { percentColumn = false, rows = {} }

-- 属性图标每一格支持多个属性: 每项是一个属性键数组, 按顺序取第一个有值的显示
-- 数组下标对应 StatIcon1..4, 由版本文件覆盖; 写成单个字符串表示这一格只认这个属性
-- 空表默认, 由 Standard/Forever 的补充文件填入本版本的四格定义
Module.STAT_ICON_DEFS = {}

-- 正式服独有的能力, 由 Flavors/Standard/EquipmentSummary.lua 打开
Module.HAS_ITEM_UPGRADE_TRACK = false      -- 物品升级轨道
Module.HAS_PVP_ITEM_LEVEL = false          -- 鼠标提示里的 PvP 物品等级

-- 正式服和熊猫人启用精通系数显示
Module.HAS_MASTERY_COEFFICIENT = false

-- 正式服、熊猫人和无限共用的单项百分比格式
function Module.FormatPercent(bonus)
    return format("%.1f%%", bonus)
end

-- 首项始终是装备贡献的精通，正式服已计算递减。括号内再展示专精效果和倍率。
function Module.FormatMasteryPercent(bonus, ctx)
    local coefficient = ctx.masteryCoefficient
    if not coefficient or coefficient == 1 then
        return Module.FormatPercent(bonus)
    end
    local color = ctx.masteryCoefficientStale and "ffffff00" or "ff9d9d9d"
    return format("%.1f%% |cffffffff(%.1f%%|r |c%s×%.2f|r|cffffffff)|r", bonus, bonus * coefficient, color, coefficient)
end

-- 无限独有的行为, 由 Flavors/Camelot/EquipmentSummary.lua 打开
Module.USE_FULL_UNIT_NAME = false          -- 角色名带区服/账号后缀, 需要完整显示
Module.ANCHOR_TO_SIDE_TABS = false         -- 面板右侧有竖排标签栏, 需要避开
Module.REFRESH_ON_INSPECT_READY = false    -- 观察对象的专精数据晚于装备到达, 需要收到 INSPECT_READY 后重算

-- 经典系法术属性: 法术强度同时计入法术伤害与法术治疗
-- 两者相等时合并显示为法术强度(取共同值), 不等时分别显示; 数值为 0 的行省略
local SPELL_POWER_KEY = "ITEM_MOD_SPELL_POWER_SHORT"
local SPELL_DAMAGE_KEY = "ITEM_MOD_SPELL_DAMAGE_DONE_SHORT"
local SPELL_HEALING_KEY = "ITEM_MOD_SPELL_HEALING_DONE_SHORT"

local function AppendSpellStatRows(rows, totalStats, color)
    local spellPower = totalStats[SPELL_POWER_KEY] or 0
    local spellDamage = (totalStats[SPELL_DAMAGE_KEY] or 0) + spellPower
    local spellHealing = (totalStats[SPELL_HEALING_KEY] or 0) + spellPower

    if spellDamage == spellHealing then
        if spellDamage > 0 then
            rows[#rows + 1] = {
                label = Utils.GetStatLabel(SPELL_POWER_KEY),
                value = spellDamage,
                color = color,
            }
        end
        return
    end

    if spellDamage > 0 then
        rows[#rows + 1] = {
            label = Utils.GetStatLabel(SPELL_DAMAGE_KEY),
            value = spellDamage,
            color = color,
        }
    end
    if spellHealing > 0 then
        rows[#rows + 1] = {
            label = Utils.GetStatLabel(SPELL_HEALING_KEY),
            value = spellHealing,
            color = color,
        }
    end
end

-- 三列(标签/数值/百分比)必须逐行同步生成: 三个 FontString 是底部对齐的,
-- 行数一致才能对得上, 所以没有百分比的行走空行
local function BuildStatTexts(def, totalStats, primaryStat, ctx)
    local labels = { format("|cffffd200%s:|r", L["equipmentSummary.equipmentStats"]) }
    local values = { "" }
    local percents = { "" }

    local function appendRow(label, row, value, percentText)
        labels[#labels + 1] = "    "..label..": "
        local pattern = "|c%s%d|r"
        if row.valueFormat and value then
            value = row.valueFormat(value)
            pattern = "|c%s%s|r"
        end
        values[#values + 1] = value and format(pattern, row.color or "ffffffff", value) or "--"
        -- 精通下面可能还有多行没有百分比，保留空行高度以免底部对齐时串行。
        percents[#percents + 1] = percentText or " "
    end

    for _, row in ipairs(def.rows) do
        if row.spellStats then
            local spellRows = {}
            AppendSpellStatRows(spellRows, totalStats, row.color)
            for _, spellRow in ipairs(spellRows) do
                if spellRow.label then
                    appendRow(spellRow.label, spellRow, spellRow.value)
                end
            end
        elseif row.primary then
            -- 未取得专精时显示占位符, 与已知专精但装备贡献为 0 的情况区分。
            local label = Utils.GetStatLabel(primaryStat) or row.fallback
            appendRow(label, row, primaryStat and (totalStats[primaryStat] or 0))
        else
            local key = row.key
            local label = Utils.GetStatLabel(key)
            if label then
                local value = totalStats[key] or 0
                if not row.optional or value > 0 or (row.showNegative and value < 0) then
                    local percentText
                    if row.pctFormat and def.percentColumn and Utils.CalculateStatsRatings then
                        -- 第二个返回值只在"已被递减"时给出(未递减时为 nil), 用于把百分比标黄
                        local bonus, bonus2 = Utils.CalculateStatsRatings(key, value, ctx.level)
                        if bonus and not issecretvalue(bonus) then
                            -- 标色优先级: 被递减 → 黄; 否则用该行指定色 (如三属性的蓝) → 绿
                            local color = (bonus2 and not issecretvalue(bonus2) and "ffffff00") or row.pctColor or "ff00ff00"
                            local pctText = row.pctFormat(bonus, ctx)
                            if pctText and not issecretvalue(pctText) then
                                percentText = format(" |c%s%s|r", color, pctText)
                            end
                        end
                    end
                    appendRow(label, row, value, percentText)
                end
            end
        end
    end

    return table.concat(labels, "\n"), table.concat(values, "\n"), table.concat(percents, "\n")
end

-- 升级轨道列用于测宽的文本 (神话 6/6 等), 正式服专有, 由 Flavors/Standard/EquipmentSummary.lua 填
Module.ITEM_UPGRADE_WIDTH_TEXT = {}

-- 属性图标样式: 每个样式是一张 属性键 -> 图标外观 的映射表
-- 哪一格显示哪个属性由 Module.STAT_ICON_DEFS 决定, 样式表只管"这个属性长什么样"
-- 字段: type = "texture" (用 texture) / "text" (用 text), r/g/b 染色, border 是否画边框
local STAT_ICONS_STYLE = {
    ["Armory"] = {
        ["ITEM_MOD_CRIT_RATING_SHORT"] = { type = "texture", r = 224/255, g =  28/255, b =  28/255, texture = "Interface\\AddOns\\ItemInfoOverlay\\Media\\icon\\stats_Armory\\ITEM_MOD_CRIT_RATING_SHORT.png", border = true },
        ["ITEM_MOD_HASTE_RATING_SHORT"] = { type = "texture", r =  14/255, g = 213/255, b = 155/255, texture = "Interface\\AddOns\\ItemInfoOverlay\\Media\\icon\\stats_Armory\\ITEM_MOD_HASTE_RATING_SHORT.png", border = true },
        ["ITEM_MOD_MASTERY_RATING_SHORT"] = { type = "texture", r = 146/255, g =  86/255, b = 255/255, texture = "Interface\\AddOns\\ItemInfoOverlay\\Media\\icon\\stats_Armory\\ITEM_MOD_MASTERY_RATING_SHORT.png", border = true },
        ["ITEM_MOD_VERSATILITY"] = { type = "texture", r = 191/255, g = 191/255, b = 191/255, texture = "Interface\\AddOns\\ItemInfoOverlay\\Media\\icon\\stats_Armory\\ITEM_MOD_VERSATILITY.png", border = true },
        ["ITEM_MOD_ATTACK_POWER_SHORT"] = { type = "texture", r = 243/255, g = 50/255, b = 50/255, texture = "Interface\\AddOns\\ItemInfoOverlay\\Media\\icon\\stats_Armory\\ITEM_MOD_STRENGTH_SHORT.png", border = true },
        ["ITEM_MOD_SPELL_POWER_SHORT"] = { type = "texture", r =  91/255, g = 228/255, b = 255/255, texture = "Interface\\AddOns\\ItemInfoOverlay\\Media\\icon\\stats_Armory\\ITEM_MOD_INTELLECT_SHORT.png", border = true },
        ["ITEM_MOD_SPELL_HEALING_DONE_SHORT"] = { type = "texture", r =  39/255, g = 204/255, b =  78/255, texture = "Interface\\AddOns\\ItemInfoOverlay\\Media\\icon\\stats_Armory\\ITEM_MOD_SPELL_HEALING_DONE_SHORT.png", border = true },
        ["ITEM_MOD_DEFENSE_SKILL_RATING"] = { type = "texture", r = 255/255, g = 139/255, b =  45/255, texture = "Interface\\AddOns\\ItemInfoOverlay\\Media\\icon\\stats_Armory\\ITEM_MOD_DEFENSE_SKILL_RATING.png", border = true },
        ["ITEM_MOD_STRENGTH_SHORT"] = { type = "texture", r = 243/255, g = 50/255, b = 50/255, texture = "Interface\\AddOns\\ItemInfoOverlay\\Media\\icon\\stats_Armory\\ITEM_MOD_STRENGTH_SHORT.png", border = true },
        ["ITEM_MOD_AGILITY_SHORT"] = { type = "texture", r =  255/255, g = 217/255, b =  85/255, texture = "Interface\\AddOns\\ItemInfoOverlay\\Media\\icon\\stats_Armory\\ITEM_MOD_AGILITY_SHORT.png", border = true },
        ["ITEM_MOD_INTELLECT_SHORT"] = { type = "texture", r = 210/255, g = 108/255, b = 209/255, texture = "Interface\\AddOns\\ItemInfoOverlay\\Media\\icon\\stats_Armory\\ITEM_MOD_INTELLECT_SHORT.png", border = true },
        ["ITEM_MOD_HIT_RATING_SHORT"] = { type = "texture", r = 255/255, g = 194/255, b =  71/255, texture = "Interface\\AddOns\\ItemInfoOverlay\\Media\\icon\\stats_Armory\\ITEM_MOD_HIT_RATING_SHORT.png", border = true },
        ["ITEM_MOD_MANA_REGENERATION"] = { type = "texture", r = 28/255, g = 138/255, b = 255/255, texture = "Interface\\AddOns\\ItemInfoOverlay\\Media\\icon\\stats_Armory\\ITEM_MOD_MANA_REGENERATION.png", border = true },
        ["ITEM_MOD_DODGE_RATING"] = { type = "texture", r = 182/255, g = 140/255, b = 255/255, texture = "Interface\\AddOns\\ItemInfoOverlay\\Media\\icon\\stats_Armory\\ITEM_MOD_ARMOR_PENETRATION_RATING_SHORT.png", border = true },
        ["ITEM_MOD_PARRY_RATING"] = { type = "texture", r = 201/255, g = 216/255, b = 232/255, texture = "Interface\\AddOns\\ItemInfoOverlay\\Media\\icon\\stats_Armory\\ITEM_MOD_VERSATILITY.png", border = true },
        ["ITEM_MOD_ARMOR_PENETRATION_RATING_SHORT"] = { type = "texture", r = 255/255, g = 128/255, b =  85/255, texture = "Interface\\AddOns\\ItemInfoOverlay\\Media\\icon\\stats_Armory\\ITEM_MOD_ARMOR_PENETRATION_RATING_SHORT.png", border = true },
        ["ITEM_MOD_SPIRIT_SHORT"] = { type = "texture", r = 138/255, g = 180/255, b = 240/255, texture = "Interface\\AddOns\\ItemInfoOverlay\\Media\\icon\\stats_Armory\\ITEM_MOD_SPIRIT_SHORT.png", border = true },
        ["ITEM_MOD_EXPERTISE_RATING_SHORT"] = { type = "texture", r = 255/255, g = 115/255, b = 173/255, texture = "Interface\\AddOns\\ItemInfoOverlay\\Media\\icon\\stats_Armory\\ITEM_MOD_EXPERTISE_RATING_SHORT.png", border = true },
    },
    ["GearStatSummary"] = {
        ["ITEM_MOD_CRIT_RATING_SHORT"] = { type = "text", r = 255/255, g = 104/255, b =  63/255, text = "爆", style = "", border = true },
        ["ITEM_MOD_HASTE_RATING_SHORT"] = { type = "text", r = 252/255, g = 255/255, b =  23/255, text = "急", style = "", border = true },
        ["ITEM_MOD_MASTERY_RATING_SHORT"] = { type = "text", r = 198/255, g =  23/255, b = 255/255, text = "精", style = "", border = true },
        ["ITEM_MOD_VERSATILITY"] = { type = "text", r =  23/255, g =  83/255, b = 191/255, text = "全", style = "", border = true },
        ["ITEM_MOD_ATTACK_POWER_SHORT"] = { type = "text", r = 255/255, g = 166/255, b =  38/255, text = "攻", style = "", border = true },
        ["ITEM_MOD_SPELL_POWER_SHORT"] = { type = "text", r = 156/255, g = 123/255, b = 255/255, text = "法", style = "", border = true },
        ["ITEM_MOD_DEFENSE_SKILL_RATING"] = { type = "text", r = 144/255, g = 164/255, b = 174/255, text = "防", style = "", border = true },
        ["ITEM_MOD_STRENGTH_SHORT"] = { type = "text", r = 255/255, g = 166/255, b =  38/255, text = "力", style = "", border = true },
        ["ITEM_MOD_AGILITY_SHORT"] = { type = "text", r = 139/255, g = 195/255, b =  74/255, text = "敏", style = "", border = true },
        ["ITEM_MOD_INTELLECT_SHORT"] = { type = "text", r = 156/255, g = 123/255, b = 255/255, text = "智", style = "", border = true },
        ["ITEM_MOD_HIT_RATING_SHORT"] = { type = "text", r = 255/255, g = 224/255, b = 102/255, text = "命", style = "", border = true },
        ["ITEM_MOD_MANA_REGENERATION"] = { type = "text", r =   0/255, g = 172/255, b = 193/255, text = "回", style = "", border = true },
        ["ITEM_MOD_DODGE_RATING"] = { type = "text", r = 127/255, g = 227/255, b = 196/255, text = "躲", style = "", border = true },
        ["ITEM_MOD_PARRY_RATING"] = { type = "text", r = 212/255, g = 180/255, b =  90/255, text = "招", style = "", border = true },
        ["ITEM_MOD_ARMOR_PENETRATION_RATING_SHORT"] = { type = "text", r = 161/255, g = 114/255, b =  60/255, text = "破", style = "", border = true },
        ["ITEM_MOD_SPIRIT_SHORT"] = { type = "text", r = 255/255, g = 255/255, b = 255/255, text = "精", style = "", border = true },
        ["ITEM_MOD_BLOCK_RATING"] = { type = "text", r = 142/255, g = 142/255, b = 168/255, text = "格", style = "", border = true },
    },
    ["GearStatSummaryNoBorder"] = {
        ["ITEM_MOD_CRIT_RATING_SHORT"] = { type = "text", r = 255/255, g = 104/255, b =  63/255, text = "爆", style = "OUTLINE", border = false },
        ["ITEM_MOD_HASTE_RATING_SHORT"] = { type = "text", r = 252/255, g = 255/255, b =  23/255, text = "急", style = "OUTLINE", border = false },
        ["ITEM_MOD_MASTERY_RATING_SHORT"] = { type = "text", r = 198/255, g =  23/255, b = 255/255, text = "精", style = "OUTLINE", border = false },
        ["ITEM_MOD_VERSATILITY"] = { type = "text", r =  23/255, g =  83/255, b = 191/255, text = "全", style = "OUTLINE", border = false },
        ["ITEM_MOD_ATTACK_POWER_SHORT"] = { type = "text", r = 255/255, g = 166/255, b =  38/255, text = "攻", style = "OUTLINE", border = false },
        ["ITEM_MOD_SPELL_POWER_SHORT"] = { type = "text", r = 156/255, g = 123/255, b = 255/255, text = "法", style = "OUTLINE", border = false },
        ["ITEM_MOD_DEFENSE_SKILL_RATING"] = { type = "text", r = 144/255, g = 164/255, b = 174/255, text = "防", style = "OUTLINE", border = false },
        ["ITEM_MOD_STRENGTH_SHORT"] = { type = "text", r = 255/255, g = 166/255, b =  38/255, text = "力", style = "OUTLINE", border = false },
        ["ITEM_MOD_AGILITY_SHORT"] = { type = "text", r = 139/255, g = 195/255, b =  74/255, text = "敏", style = "OUTLINE", border = false },
        ["ITEM_MOD_INTELLECT_SHORT"] = { type = "text", r = 156/255, g = 123/255, b = 255/255, text = "智", style = "OUTLINE", border = false },
        ["ITEM_MOD_HIT_RATING_SHORT"] = { type = "text", r = 255/255, g = 224/255, b = 102/255, text = "命", style = "OUTLINE", border = false },
        ["ITEM_MOD_MANA_REGENERATION"] = { type = "text", r =   0/255, g = 172/255, b = 193/255, text = "回", style = "OUTLINE", border = false },
        ["ITEM_MOD_DODGE_RATING"] = { type = "text", r = 127/255, g = 227/255, b = 196/255, text = "躲", style = "OUTLINE", border = false },
        ["ITEM_MOD_PARRY_RATING"] = { type = "text", r = 212/255, g = 180/255, b =  90/255, text = "招", style = "OUTLINE", border = false },
        ["ITEM_MOD_ARMOR_PENETRATION_RATING_SHORT"] = { type = "text", r = 161/255, g = 114/255, b =  60/255, text = "破", style = "OUTLINE", border = false },
        ["ITEM_MOD_SPIRIT_SHORT"] = { type = "text", r = 255/255, g = 255/255, b = 255/255, text = "精", style = "OUTLINE", border = false },
        ["ITEM_MOD_BLOCK_RATING"] = { type = "text", r = 142/255, g = 142/255, b = 168/255, text = "格", style = "OUTLINE", border = false },
    },
    ["GearStatSummaryEn"] = {
        ["ITEM_MOD_CRIT_RATING_SHORT"] = { type = "text", r = 255/255, g = 104/255, b =  63/255, text = "C", style = "", border = true },
        ["ITEM_MOD_HASTE_RATING_SHORT"] = { type = "text", r = 252/255, g = 255/255, b =  23/255, text = "H", style = "", border = true },
        ["ITEM_MOD_MASTERY_RATING_SHORT"] = { type = "text", r = 198/255, g =  23/255, b = 255/255, text = "M", style = "", border = true },
        ["ITEM_MOD_VERSATILITY"] = { type = "text", r =  23/255, g =  83/255, b = 191/255, text = "V", style = "", border = true },
        ["ITEM_MOD_ATTACK_POWER_SHORT"] = { type = "text", r = 255/255, g = 166/255, b =  38/255, text = "AP", style = "", border = true },
        ["ITEM_MOD_SPELL_POWER_SHORT"] = { type = "text", r = 156/255, g = 123/255, b = 255/255, text = "SP", style = "", border = true },
        ["ITEM_MOD_DEFENSE_SKILL_RATING"] = { type = "text", r = 144/255, g = 164/255, b = 174/255, text = "Def", style = "", border = true },
        ["ITEM_MOD_STRENGTH_SHORT"] = { type = "text", r = 255/255, g = 166/255, b =  38/255, text = "S", style = "", border = true },
        ["ITEM_MOD_AGILITY_SHORT"] = { type = "text", r = 139/255, g = 195/255, b =  74/255, text = "A", style = "", border = true },
        ["ITEM_MOD_INTELLECT_SHORT"] = { type = "text", r = 156/255, g = 123/255, b = 255/255, text = "I", style = "", border = true },
        ["ITEM_MOD_HIT_RATING_SHORT"] = { type = "text", r = 255/255, g = 224/255, b = 102/255, text = "Hit", style = "", border = true },
        ["ITEM_MOD_MANA_REGENERATION"] = { type = "text", r =   0/255, g = 172/255, b = 193/255, text = "Mp", style = "", border = true },
        ["ITEM_MOD_DODGE_RATING"] = { type = "text", r = 127/255, g = 227/255, b = 196/255, text = "D", style = "", border = true },
        ["ITEM_MOD_PARRY_RATING"] = { type = "text", r = 212/255, g = 180/255, b =  90/255, text = "P", style = "", border = true },
        ["ITEM_MOD_ARMOR_PENETRATION_RATING_SHORT"] = { type = "text", r = 161/255, g = 114/255, b =  60/255, text = "ArP", style = "", border = true },
        ["ITEM_MOD_SPIRIT_SHORT"] = { type = "text", r = 255/255, g = 255/255, b = 255/255, text = "Sp", style = "", border = true },
        ["ITEM_MOD_BLOCK_RATING"] = { type = "text", r = 142/255, g = 142/255, b = 168/255, text = "B", style = "", border = true },
    },
    ["GearStatSummaryEnNoBorder"] = {
        ["ITEM_MOD_CRIT_RATING_SHORT"] = { type = "text", r = 255/255, g = 104/255, b =  63/255, text = "C", style = "OUTLINE", border = false },
        ["ITEM_MOD_HASTE_RATING_SHORT"] = { type = "text", r = 252/255, g = 255/255, b =  23/255, text = "H", style = "OUTLINE", border = false },
        ["ITEM_MOD_MASTERY_RATING_SHORT"] = { type = "text", r = 198/255, g =  23/255, b = 255/255, text = "M", style = "OUTLINE", border = false },
        ["ITEM_MOD_VERSATILITY"] = { type = "text", r =  23/255, g =  83/255, b = 191/255, text = "V", style = "OUTLINE", border = false },
        ["ITEM_MOD_ATTACK_POWER_SHORT"] = { type = "text", r = 255/255, g = 166/255, b =  38/255, text = "AP", style = "OUTLINE", border = false },
        ["ITEM_MOD_SPELL_POWER_SHORT"] = { type = "text", r = 156/255, g = 123/255, b = 255/255, text = "SP", style = "OUTLINE", border = false },
        ["ITEM_MOD_DEFENSE_SKILL_RATING"] = { type = "text", r = 144/255, g = 164/255, b = 174/255, text = "Def", style = "OUTLINE", border = false },
        ["ITEM_MOD_STRENGTH_SHORT"] = { type = "text", r = 255/255, g = 166/255, b =  38/255, text = "S", style = "OUTLINE", border = false },
        ["ITEM_MOD_AGILITY_SHORT"] = { type = "text", r = 139/255, g = 195/255, b =  74/255, text = "A", style = "OUTLINE", border = false },
        ["ITEM_MOD_INTELLECT_SHORT"] = { type = "text", r = 156/255, g = 123/255, b = 255/255, text = "I", style = "OUTLINE", border = false },
        ["ITEM_MOD_HIT_RATING_SHORT"] = { type = "text", r = 255/255, g = 224/255, b = 102/255, text = "Hit", style = "OUTLINE", border = false },
        ["ITEM_MOD_MANA_REGENERATION"] = { type = "text", r =   0/255, g = 172/255, b = 193/255, text = "Mp", style = "OUTLINE", border = false },
        ["ITEM_MOD_DODGE_RATING"] = { type = "text", r = 127/255, g = 227/255, b = 196/255, text = "D", style = "OUTLINE", border = false },
        ["ITEM_MOD_PARRY_RATING"] = { type = "text", r = 212/255, g = 180/255, b =  90/255, text = "P", style = "OUTLINE", border = false },
        ["ITEM_MOD_ARMOR_PENETRATION_RATING_SHORT"] = { type = "text", r = 161/255, g = 114/255, b =  60/255, text = "ArP", style = "OUTLINE", border = false },
        ["ITEM_MOD_SPIRIT_SHORT"] = { type = "text", r = 255/255, g = 255/255, b = 255/255, text = "Sp", style = "OUTLINE", border = false },
        ["ITEM_MOD_BLOCK_RATING"] = { type = "text", r = 142/255, g = 142/255, b = 168/255, text = "B", style = "OUTLINE", border = false },
    },
}

-- 属性图标一共几格 (XML 里固定 4 个, 版本文件通过 Module.STAT_ICON_DEFS 决定每格的含义)
local MAX_STAT_ICONS = 4

-- 实际占位的格数: 版本可以只定义 2~3 项, 没用到的格子不参与排版
local function GetStatIconCount()
    return math.min(#Module.STAT_ICON_DEFS, MAX_STAT_ICONS)
end

-- 第 i 格能显示的属性, 按优先级排好; 允许版本直接写字符串
local function GetStatIconKeys(i)
    local def = Module.STAT_ICON_DEFS[i]
    if type(def) == "string" then
        return { def }
    end
    return def
end

-- 某个属性在当前样式下的外观; 样式里没有这个属性时返回 nil (该格留空)
local function GetStatIconInfo(key)
    local iconStyle = key and STAT_ICONS_STYLE[Module:GetConfig(CONFIG_STAT_ICON_STYLE)]
    return iconStyle and iconStyle[key]
end

-- 按样式表里的外观描述刷新一格属性图标; info 为空表示这一格没有对应属性
local function ApplyStatIconAppearance(iconFrame, info)
    local fontSize = Module:GetConfig(CONFIG_FONT_SIZE)
    iconFrame:SetSize(fontSize, fontSize)

    if not info then
        iconFrame.Icon:Hide()
        iconFrame.Text:Hide()
        iconFrame.Backdrop:Hide()
        return
    end

    iconFrame.Backdrop:SetVertexColor(info.r, info.g, info.b, 1)
    if info.border then
        iconFrame.Backdrop:Show()
        iconFrame.Text:SetPoint("CENTER", iconFrame, "CENTER", Module:GetConfig(CONFIG_STAT_ICON_TEXT_OFFSET_X), Module:GetConfig(CONFIG_STAT_ICON_TEXT_OFFSET_Y))
    else
        iconFrame.Backdrop:Hide()
        iconFrame.Text:SetPoint("CENTER", iconFrame, "CENTER", 0, 0)
    end

    if info.type == "texture" then
        iconFrame.Icon:SetTexture(info.texture)
        -- 图标素材是白色单色, 实际颜色由客户端按样式表里的 r/g/b 染色
        iconFrame.Icon:SetVertexColor(info.r, info.g, info.b, 1)
        iconFrame.Icon:Show()
        iconFrame.Text:Hide()
    else
        iconFrame.Icon:Hide()
        iconFrame.Text:SetFont(Module:GetConfig(CONFIG_FONT), fontSize - 1, info.style)
        iconFrame.Text:SetText(info.text)
        iconFrame.Text:SetTextColor(info.r, info.g, info.b)
        iconFrame.Text:Show()
    end
end

local STYLE = {
    ["Blizzard"] = {
        bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true,
        tileEdge = true,
        tileSize = 16,
        edgeSize = 16,
        insets = { left = 3, right = 3, top = 3, bottom = 3 }
    },
    ["NoBorder"] = {
        bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
        insets = { left = 0, right = 0, top = 0, bottom = 0 }
    },
    ["Transparent"] = {
        bgFile = "Interface\\Buttons\\UI-SliderBar-Background",
        edgeFile = "Interface\\Buttons\\WHITE8X8",
        tile = true,
        tileEdge = true,
        tileSize = 16,
        edgeSize = 1,
        insets = { left = 0, right = 0, top = 0, bottom = 0 }
    }
}

local PRESET_ITEMLINK_WIDTH_TEXT = {
    enUS = {"OOOOOOOOOOOOOOOOOO", "OOOOOOOOOOOOOOOO"},
    zhCN = {"啊啊啊啊啊啊啊啊啊啊啊啊", "啊啊啊啊啊啊啊啊啊"},
    zhTW = {"啊啊啊啊啊啊啊啊啊啊啊啊", "啊啊啊啊啊啊啊啊啊"},
}

local ITEMLINK_WIDTH_TEXT = PRESET_ITEMLINK_WIDTH_TEXT[GetLocale()] or PRESET_ITEMLINK_WIDTH_TEXT.enUS

local itemLevelWidth = 0
local itemLinkWidth = 0
local itemUpgradeWidth = 0

local EQUIPMENT_SLOTS = {
    {slotId = 1, name = HEADSLOT},
    {slotId = 2, name = NECKSLOT},
    {slotId = 3, name = SHOULDERSLOT},
    {slotId = 15, name = BACKSLOT},
    {slotId = 5, name = CHESTSLOT},
    {slotId = 9, name = WRISTSLOT},
    {slotId = 10, name = HANDSSLOT},
    {slotId = 6, name = WAISTSLOT},
    {slotId = 7, name = LEGSSLOT},
    {slotId = 8, name = FEETSLOT},
    {slotId = 11, name = FINGER0SLOT},
    {slotId = 12, name = FINGER1SLOT},
    {slotId = 13, name = TRINKET0SLOT},
    {slotId = 14, name = TRINKET1SLOT},
    {slotId = 16, name = MAINHANDSLOT},
    {slotId = 17, name = SECONDARYHANDSLOT}
}

-- 装备栏位列表: 版本差异 (如无限多出来的远程/圣物栏位) 由补充文件往里追加
Module.EQUIPMENT_SLOTS = EQUIPMENT_SLOTS

-- 远程/圣物栏位 (18号): 经典系客户端才有, 正式服没有.
-- 本文件在 EquipmentSummary.xml 顶部先于面板实例化执行, 所以这里补完栏位不必再重排
local rangedSlotID = Utils.GetRangedSlotID()
Module.HAS_RANGED_SLOT = rangedSlotID ~= nil
if rangedSlotID then
    EQUIPMENT_SLOTS[#EQUIPMENT_SLOTS + 1] = { slotId = rangedSlotID, name = rawget(_G, "RANGEDSLOT") or "Ranged", ranged = true }
end

-- 远程/圣物栏位在槽位表里的位置, 名称按职业区分
local RANGED_SLOT_ID = rangedSlotID

-- 使用圣物(圣契/图腾/神像)的职业由客户端判断
local function GetRangedSlotName(unit)
    -- 优先按栏位里的物品判断
    local link = GetInventoryItemLink(unit, RANGED_SLOT_ID)
    if link then
        local itemEquipLoc = select(9, Compat.API.GetItemInfo(link))
        if itemEquipLoc == "INVTYPE_RELIC" then
            return RELICSLOT
        elseif itemEquipLoc then
            return RANGEDSLOT
        end
    end

    -- 空栏位时按客户端给出的圣物栏信息判断 (如德鲁伊的神像)
    if UnitHasRelicSlot and UnitHasRelicSlot(unit) then
        return RELICSLOT
    end

    return RANGEDSLOT
end

local preview = false

--------------------
-- Mixin
--------------------
IIOEquipmentSummaryEntryMixin = {}

function IIOEquipmentSummaryEntryMixin:OnLoad()
    self.SlotName:SetBackdrop({
        bgFile   = "Interface\\Tooltips\\UI-Tooltip-Background",
        edgeFile = "Interface\\Buttons\\WHITE8X8",
        tile     = true,
        tileSize = 8,
        edgeSize = 1,
        insets   = {left = 1, right = 1, top = 1, bottom = 1}
    })
    self.SlotName:SetBackdropBorderColor(0, 0.9, 0.9, 0.2)
    self.SlotName:SetBackdropColor(0, 0.9, 0.9, 0.2)
end

function IIOEquipmentSummaryEntryMixin:UpdateAppearance()
    local _, _, style = GameTooltipText:GetFont()

    self.SlotName.Text:SetFont(Module:GetConfig(CONFIG_FONT), Module:GetConfig(CONFIG_FONT_SIZE), style)
    self.ItemLevel:SetFont(Module:GetConfig(CONFIG_FONT), Module:GetConfig(CONFIG_FONT_SIZE), style)
    self.ItemLink:SetFont(Module:GetConfig(CONFIG_FONT), Module:GetConfig(CONFIG_FONT_SIZE), style)
    self.ItemUpgrade:SetFont(Module:GetConfig(CONFIG_FONT), Module:GetConfig(CONFIG_FONT_SIZE), style)

    -- 每格按"当前实际显示的属性"取外观; 还没有匹配结果时用该格的第一个候选属性
    for i = 1, MAX_STAT_ICONS do
        local iconFrame = self["StatIcon"..i]
        local key = iconFrame.activeKey or (GetStatIconKeys(i) or {})[1]
        ApplyStatIconAppearance(iconFrame, GetStatIconInfo(key))
    end
    self:SetHeight(Module:GetConfig(CONFIG_FONT_SIZE))

    if Module:GetConfig(CONFIG_SLOT_NAME) then
        self.StatIcon1:SetPoint("LEFT", self.SlotName, "RIGHT", 2, 0)

        self.SlotName:SetSize(Module:GetConfig(CONFIG_FONT_SIZE) * 3, Module:GetConfig(CONFIG_FONT_SIZE))
        self.SlotName:Show()
    else
        self.StatIcon1:SetPoint("LEFT", self)
        self.SlotName:Hide()
    end

    if Module:GetConfig(CONFIG_STAT_ICON) then
        -- 物品等级接在最后一个"有效的"属性图标后面
        local lastIcon = math.max(GetStatIconCount(), 1)
        self.ItemLevel:SetPoint("LEFT", self["StatIcon"..lastIcon], "RIGHT", 8, 0)
    elseif Module:GetConfig(CONFIG_SLOT_NAME) then
        self.ItemLevel:SetPoint("LEFT", self.SlotName, "RIGHT", 8, 0)
        self:ToggleStats()
    else
        self.ItemLevel:SetPoint("LEFT", self, "LEFT", 0, 0)
        self:ToggleStats()
    end

    -- 重新计算宽度
    if itemLevelWidth == 0 then
        local temp = self.ItemLevel:GetText()
        self.ItemLevel:SetText("999")
        itemLevelWidth = self.ItemLevel:GetUnboundedStringWidth()
        self.ItemLevel:SetText(temp)
    end
    self.ItemLevel:SetWidth(itemLevelWidth + 8)

    if Module.HAS_ITEM_UPGRADE_TRACK and Module:GetConfig(CONFIG_ITEM_UPGRADE_TRACK) then
        if itemUpgradeWidth == 0 then
            local temp = self.ItemUpgrade:GetText()
            local upgradeWidthText = Module.ITEM_UPGRADE_WIDTH_TEXT[Module:GetConfig(CONFIG_ITEM_UPGRADE_TRACK_STYLE)] or ""
            if Module:GetConfig(CONFIG_ITEM_UPGRADE_TRACK_REMOVE_BRACKETS) then
                self.ItemUpgrade:SetText(upgradeWidthText)
            else
                self.ItemUpgrade:SetText("["..upgradeWidthText.."]")
            end
            itemUpgradeWidth = self.ItemUpgrade:GetUnboundedStringWidth()
            self.ItemUpgrade:SetText(temp)
        end

        if itemLinkWidth == 0 then
            local temp = self.ItemLink:GetText()
            self.ItemLink:SetText(ITEMLINK_WIDTH_TEXT[1])
            local itemLinkWidthLong = self.ItemLink:GetUnboundedStringWidth()
            self.ItemLink:SetText(ITEMLINK_WIDTH_TEXT[2])
            local itemLinkWidthShort = self.ItemLink:GetUnboundedStringWidth()

            itemLinkWidth = math.max(itemLinkWidthLong, itemLinkWidthShort + 8 + itemUpgradeWidth) - (8 + itemUpgradeWidth)

            self.ItemLink:SetText(temp)
        end
        self.ItemLink:SetWidth(itemLinkWidth)

    else
        if itemLinkWidth == 0 then
            local temp = self.ItemLink:GetText()
            self.ItemLink:SetText(ITEMLINK_WIDTH_TEXT[1])
            itemLinkWidth = self.ItemLink:GetUnboundedStringWidth()
            self.ItemLink:SetText(temp)
        end
        self.ItemLink:SetWidth(itemLinkWidth)
    end
end

function IIOEquipmentSummaryEntryMixin:SetItemFromUnitInventory(unit, slot, itemLink, itemLevel, iconStats, isPvP, tooltipInfo)
    self.unit = unit
    self.slot = slot
    itemLink = itemLink or GetInventoryItemLink(unit, slot)
    if itemLink then

        if not itemLevel and Compat.Caps.HAS_TOOLTIP_ITEM_LEVEL then
            local GetInventoryItemTooltipInfo = Compat.API.GetInventoryItemTooltipInfo
            tooltipInfo = tooltipInfo or (GetInventoryItemTooltipInfo and GetInventoryItemTooltipInfo(unit, slot))
            itemLevel = Utils.GetItemLevelFromTooltipInfo(tooltipInfo)
        end
        if not itemLevel then
            -- 无限服提示里没有装等行, 怀旧服没有 C_TooltipInfo, 一律走物品数据兜底
            itemLevel = Utils.GetItemLevelFallback(itemLink)
        end

        if itemLevel and Module:GetConfig(CONFIG_ITEM_LEVEL_COLOR) then
            itemLevel = Utils.GetColoredItemLevelText(itemLevel, itemLink, isPvP, tooltipInfo)
        end

        self:ToggleStats(iconStats)
        self.ItemLevel:SetText(itemLevel)

        if Module.HAS_ITEM_UPGRADE_TRACK and Module:GetConfig(CONFIG_ITEM_UPGRADE_TRACK) then
            local GetItemUpgradeInfo = Compat.API.GetItemUpgradeInfo
            local itemUpgradeInfo = GetItemUpgradeInfo and GetItemUpgradeInfo(itemLink)
            if itemUpgradeInfo and itemUpgradeInfo.trackString then
                self.ItemLink:SetWidth(itemLinkWidth)

                local level = itemUpgradeInfo.currentLevel.."/"..itemUpgradeInfo.maxLevel

                if itemUpgradeInfo.maxLevel == 0 then
                    -- 过时, 已无法再升级的物品
                    level = "-/-"
                end

                local itemUpgradeString = L["alias.itemUpgrade"][itemUpgradeInfo.trackString] or itemUpgradeInfo.trackString

                local itemUpgradeText = ""

                if Module:GetConfig(CONFIG_ITEM_UPGRADE_TRACK_STYLE) == 1 then
                    itemUpgradeText = itemUpgradeString.." "..level
                elseif Module:GetConfig(CONFIG_ITEM_UPGRADE_TRACK_STYLE) == 2 then
                    itemUpgradeText = itemUpgradeString
                elseif Module:GetConfig(CONFIG_ITEM_UPGRADE_TRACK_STYLE) == 3 then
                    itemUpgradeText = level
                end

                if not Module:GetConfig(CONFIG_ITEM_UPGRADE_TRACK_REMOVE_BRACKETS) then
                    itemUpgradeText = "["..itemUpgradeText.."]"
                end

                self.ItemUpgrade:SetText(Utils.GetColoredItemLevelText(itemUpgradeText, itemLink))
            elseif string.find(itemLink, "|A:") then
                -- 分离制造物品的品质图标
                self.ItemLink:SetWidth(itemLinkWidth)
                local level = string.match(itemLink, "|A:.+|a")
                itemLink = itemLink:gsub("|A:.+|a", "")
                self.ItemUpgrade:SetText(level)
            else
                self.ItemLink:SetWidth(itemLinkWidth + 8 + itemUpgradeWidth)
                self.ItemUpgrade:SetText()
            end
        else
            self.ItemUpgrade:SetText()
        end

        self.ItemLink:SetText(itemLink:gsub("[%[%]]", ""))
    else
        self:Clear()
    end
end

function IIOEquipmentSummaryEntryMixin:Clear()
    self:ToggleStats()
    self.ItemLevel:SetText("|cff7f7f7f-|r")
    self.ItemLink:SetText("|cff7f7f7f"..(self.slotName or "-").."|r")
    self.ItemUpgrade:SetText()
end


-- stats 为 C_Item.GetItemStats 的结果 (键为属性名, 值为数值); 传 nil 表示清空
function IIOEquipmentSummaryEntryMixin:ToggleStats(stats)
    for i = 1, MAX_STAT_ICONS do
        local iconFrame = self["StatIcon"..i]
        local key

        -- 一格可能有多个属性, 按定义顺序取第一个有值的
        for _, candidate in ipairs(GetStatIconKeys(i) or {}) do
            local value = stats and stats[candidate]
            if value and value > 0 then
                key = candidate
                break
            end
        end

        -- 记住这一格当前显示的是什么, 样式/字号变化时按它重画
        iconFrame.activeKey = key
        ApplyStatIconAppearance(iconFrame, GetStatIconInfo(key))

        if key then
            iconFrame:Show()
        else
            iconFrame:Hide()
        end
    end
end

function IIOEquipmentSummaryEntryMixin:OnEnter()
    if self.unit and self.slot then
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetInventoryItem(self.unit, self.slot)

        GameTooltip:Show()
    end
end

function IIOEquipmentSummaryEntryMixin:OnLeave()
    GameTooltip:Hide()
end

IIOEquipmentSummaryFrameMixin = {}

-- 槽位布局可以重跑: 面板由 XML 直接实例化, OnLoad 早于版本补充文件加载,
-- 版本文件往 Module.EQUIPMENT_SLOTS 里补完栏位后需要调用 Module:RelayoutEquipmentSlots()
local function LayoutSlots(frame)
    frame.slots = frame.slots or {}
    frame.slotNum = 0

    local lastRegion = frame.SubTitle
    for i, slot in ipairs(EQUIPMENT_SLOTS) do
        local slotId = slot.slotId

        if not frame.slots[slotId] then
            frame.slots[slotId] = CreateFrame("Frame", nil, frame, "IIOEquipmentSummaryEntryTemplate")
        end

        frame.slots[slotId]:ClearAllPoints()
        frame.slots[slotId]:SetPoint("TOPLEFT", lastRegion, "BOTTOMLEFT", 0, -2)
        frame.slots[slotId]:SetPoint("TOPRIGHT", lastRegion, "BOTTOMRIGHT", 0, -2)
        frame.slots[slotId]:Show()

        frame.slots[slotId].slotName = slot.name
        frame.slots[slotId].SlotName.Text:SetText(slot.name)

        frame.slotNum = frame.slotNum + 1
        lastRegion = frame.slots[slotId]
    end

    frame.InfoText:ClearAllPoints()
    frame.InfoText:SetPoint("TOPLEFT", lastRegion, "BOTTOMLEFT", 0, -10)
    frame.InfoText:SetPoint("TOPRIGHT", lastRegion, "BOTTOMRIGHT", 0, -10)
end

function Module:RelayoutEquipmentSlots()
    for _, frame in ipairs({ IIOEquipmentSummaryPlayerFrame, IIOEquipmentSummaryInspectFrame }) do
        if frame then
            LayoutSlots(frame)
        end
    end
end

-- 接口版本号 (如 120100) 转成可读的游戏版本 (12.1.0)
local function FormatGameVersion(tocVersion)
    if type(tocVersion) ~= "number" or tocVersion <= 0 then
        return L["equipmentSummary.itemStats.tips.unknown"]
    end
    return format("%d.%d.%d", math.floor(tocVersion / 10000), math.floor(tocVersion / 100) % 100, tocVersion % 100)
end

local function CancelInspectStatsRetry(frame)
    local retry = frame.inspectStatsRetry
    if retry and retry.timer then
        retry.timer:Cancel()
    end
    frame.inspectStatsRetry = nil
end

function IIOEquipmentSummaryFrameMixin:OnLoad()
    BackdropTemplateMixin.OnBackdropLoaded(self)

    LayoutSlots(self)
    self:HookScript("OnHide", CancelInspectStatsRetry)

    self.ItemStatsTips:SetScript("OnEnter", function (button)
        GameTooltip:SetOwner(button, "ANCHOR_RIGHT")
        GameTooltip:SetText(L["equipmentSummary.itemStats.tips.title"])
        GameTooltip:AddLine(L["equipmentSummary.itemStats.tips.line1"], 1, 1, 1)
        local showMastery = Module.HAS_MASTERY_COEFFICIENT and Utils.CanShowMastery(self.level)
        if Module.STAT_DEF.percentColumn and Utils.GetCombatStatsRatings
            and not issecretvalue(self.level) and self.level and self.level > 0 then
            GameTooltip:AddLine(" ")
            GameTooltip:AddDoubleLine(L["equipmentSummary.itemStats.tips.line2"], format(L["equipmentSummary.itemStats.tips.line2Level"], self.level))
            local changed, version = Utils.IsCombatStatsRatingsVersionChanged(self.level)
            if changed then
                GameTooltip:AddDoubleLine(L["equipmentSummary.itemStats.tips.dataSource"], FormatGameVersion(version), 1, 1, 0, 1, 1, 0)
            end
            -- 只列出本版本支持换算的属性，避免在熊猫人引用正式服的全能等文案。
            for _, row in ipairs(Module.STAT_DEF.rows) do
                if row.pctFormat and (row.key ~= "ITEM_MOD_MASTERY_RATING_SHORT" or showMastery) then
                    local label = Utils.GetStatLabel(row.key)
                    if label then
                        if row.key == "ITEM_MOD_CR_SPEED_SHORT" then
                            GameTooltip:AddLine(" ")
                        end
                        local rating = Utils.GetCombatStatsRatings(row.key, self.level)
                        local text = rating and format("%d", math.floor(rating + 0.5)) or L["equipmentSummary.itemStats.tips.unknown"]
                        GameTooltip:AddDoubleLine(label..": ", text, nil, nil, nil, 1, 1, 1)
                    end
                end
            end
        end

        if showMastery then
            local coefficient, stale, version = Utils.GetMasteryCoefficient(self.unit)
            GameTooltip:AddLine(L["equipmentSummary.itemStats.tips.masteryScaled"])
            if stale then
                GameTooltip:AddLine(format(L["equipmentSummary.itemStats.tips.masteryScaledStale"], FormatGameVersion(version)))
            elseif not coefficient then
                GameTooltip:AddLine(L["equipmentSummary.itemStats.tips.masteryMissing"])
            end
        end

        GameTooltip:Show()
    end)
    self.ItemStatsTips:SetScript("OnLeave", function (button)
        GameTooltip:Hide()
    end)

end

function IIOEquipmentSummaryFrameMixin:OnShow()
    self:Refresh()
end

function IIOEquipmentSummaryFrameMixin:UpdateAppearance()
    if Module:GetConfig(CONFIG_STYLE) == "Auto" then
        if ElvUI or NDui then
            self:SetBackdrop(STYLE["Transparent"])
        else
            self:SetBackdrop(STYLE["Blizzard"])
        end
    else
        self:SetBackdrop(STYLE[Module:GetConfig(CONFIG_STYLE)])
    end

    itemLevelWidth = 0
    itemLinkWidth = 0
    itemUpgradeWidth = 0

    for i, entry in pairs(self.slots) do
        entry:UpdateAppearance()
    end

    local _, _, style = GameTooltipText:GetFont()
    self.SubTitle:SetFont(Module:GetConfig(CONFIG_FONT), Module:GetConfig(CONFIG_FONT_SIZE), style)

    self.InfoText:SetFont(Module:GetConfig(CONFIG_FONT), Module:GetConfig(CONFIG_FONT_SIZE), style)
    self.ItemStatsText1:SetFont(Module:GetConfig(CONFIG_FONT), Module:GetConfig(CONFIG_FONT_SIZE), style)
    self.ItemStatsText2:SetFont(Module:GetConfig(CONFIG_FONT), Module:GetConfig(CONFIG_FONT_SIZE), style)
    self.ItemStatsText3:SetFont(Module:GetConfig(CONFIG_FONT), Module:GetConfig(CONFIG_FONT_SIZE), style)

    _, _, style = GameTooltipHeaderText:GetFont()
    self.Title:SetFont(Module:GetConfig(CONFIG_TITLE_FONT), Module:GetConfig(CONFIG_TITLE_FONT_SIZE), style)

    self:SetBackdropColor(0, 0, 0, Module:GetConfig(CONFIG_BACKDROP_ALPHA) * 0.01)

    local statIconCount = GetStatIconCount()
    local statIconWidth = Module:GetConfig(CONFIG_FONT_SIZE) * statIconCount + math.max(statIconCount - 1, 0)

    local width = 12                                                                                        -- 左侧边距
            + (Module:GetConfig(CONFIG_SLOT_NAME) and (Module:GetConfig(CONFIG_FONT_SIZE) * 3) or 0)        -- 槽位名称宽度
            + ((Module:GetConfig(CONFIG_SLOT_NAME) and Module:GetConfig(CONFIG_STAT_ICON)) and 2 or 0)      -- 槽位名称与属性图标间距
            + (Module:GetConfig(CONFIG_STAT_ICON) and statIconWidth or 0)                                   -- 属性图标宽度
            + ((Module:GetConfig(CONFIG_SLOT_NAME) or Module:GetConfig(CONFIG_STAT_ICON)) and 8 or 0)       -- 槽位名称/属性图标与物品等级间距
            + itemLevelWidth + 8 + itemLinkWidth                                                            -- 物品等级和物品名称宽度
            + (Module.HAS_ITEM_UPGRADE_TRACK and Module:GetConfig(CONFIG_ITEM_UPGRADE_TRACK) and itemUpgradeWidth + 8 or 0) -- 物品升级宽度
            + 12                                                                                            -- 右侧边距

    self.equipmentWidth = width
    self:SetWidth(width)

    self:Refresh()
end

function IIOEquipmentSummaryFrameMixin:SetUnit(unit)
    self.unit = unit
    self:Refresh()
end

-- 物品数据未缓存时(如刚观察到的玩家), 请求加载并在加载完成后刷新一次
local function RefreshOnItemLoad(frame, itemLink)
    local GetItemInfo = Compat.API.GetItemInfo
    local GetItemIDForItemInfo = Compat.API.GetItemIDForItemInfo
    local RequestLoadItemDataByID = Compat.API.RequestLoadItemDataByID
    if not (GetItemIDForItemInfo and RequestLoadItemDataByID) then
        return
    end

    local itemID = GetItemIDForItemInfo(itemLink)
    if not itemID or itemID <= 0 then
        return
    end

    frame.loadingLinks = frame.loadingLinks or {}
    if frame.loadingLinks[itemLink] then
        return
    end
    frame.loadingLinks[itemLink] = true

    RequestLoadItemDataByID(itemID)
    local item = Item:CreateFromItemLink(itemLink)
    item:ContinueOnItemLoad(function()
        frame.loadingLinks[itemLink] = nil
        if GetItemInfo and GetItemInfo(itemLink) then
            frame:ScheduleDelayedRefresh()
        end
    end)
end

-- 异步数据(如宝石)到位后合并刷新: 同一批回调只重算一次, 不必每个回调各刷一遍
function IIOEquipmentSummaryFrameMixin:ScheduleDelayedRefresh()
    if self.delayedRefreshTimer then
        return
    end
    self.delayedRefreshTimer = Compat.API.NewTimer(0.05, function()
        self.delayedRefreshTimer = nil
        self:Refresh()
    end)
end

-- 名称可能先于属性和提示行到达, 后两者补齐时不一定再有物品加载回调。
-- 同一目标的所有缺项只启动一组补查, 每次从当前装备重新汇总。
local INSPECT_STATS_RETRY_DELAYS = { 0.15, 0.35, 0.8, 1.6 }
local function UpdateInspectStatsRetry(frame, pending)
    if not pending or not InspectFrame then
        CancelInspectStatsRetry(frame)
        return
    end

    local unit = frame.unit
    local guid = UnitGUID(unit)
    if issecretvalue(guid) or not guid then
        CancelInspectStatsRetry(frame)
        return
    end

    local retry = frame.inspectStatsRetry
    if not retry or retry.unit ~= unit or retry.guid ~= guid then
        CancelInspectStatsRetry(frame)
        retry = { unit = unit, guid = guid, attempt = 0 }
        frame.inspectStatsRetry = retry
    end
    local delay = INSPECT_STATS_RETRY_DELAYS[retry.attempt + 1]
    if retry.timer or not delay then
        return
    end

    retry.attempt = retry.attempt + 1
    retry.timer = Compat.API.NewTimer(delay, function()
        if frame.inspectStatsRetry ~= retry then
            return
        end
        retry.timer = nil
        local currentGUID = UnitGUID(unit)
        if not frame:IsVisible() or not InspectFrame:IsVisible() or frame.unit ~= unit
            or issecretvalue(InspectFrame.unit) or InspectFrame.unit ~= unit
            or issecretvalue(currentGUID) or currentGUID ~= guid then
            CancelInspectStatsRetry(frame)
            return
        end
        if not frame.delayedRefreshTimer then
            frame:Refresh()
        end
    end)
end

local function ParseItemSetBonus(tooltipInfo)
    local numItemSetBonus, maxItemSetBonus = 0, 0
    if tooltipInfo and tooltipInfo.lines then
        for _, line in ipairs(tooltipInfo.lines) do
            if line.leftText and line.leftText:match(ITEM_SET_BONUS_GRAY_PATTERN) then
                maxItemSetBonus = maxItemSetBonus + 1
            elseif line.leftText and line.leftText:match(ITEM_SET_BONUS_PATTERN) then
                numItemSetBonus = numItemSetBonus + 1
                maxItemSetBonus = maxItemSetBonus + 1
            end
        end
    end
    -- 没读到任何效果时状态未知, 保留件数的默认颜色。
    if maxItemSetBonus > 0 then
        return { numItemSetBonus, maxItemSetBonus }
    end
end

local function EnsureGemItemLoaded(frame, gemID)
    local IsItemDataCachedByID = Compat.API.IsItemDataCachedByID
    if not IsItemDataCachedByID or IsItemDataCachedByID(gemID) or not (Item and Item.CreateFromItemID) then
        return
    end

    frame.loadingGems = frame.loadingGems or {}
    if frame.loadingGems[gemID] then
        return
    end
    frame.loadingGems[gemID] = true
    local gemItem = Item:CreateFromItemID(gemID)
    gemItem:ContinueOnItemLoad(function()
        frame.loadingGems[gemID] = nil
        if Module:GetConfig(CONFIG_ENCHANT_AND_SOCKETS) then
            frame:ScheduleDelayedRefresh()
        end
    end)
end

function IIOEquipmentSummaryFrameMixin:RefreshHeader()
    local unit = self.unit
    local name = GetDisplayUnitName(unit)
    self.level = UnitLevel(unit)

    local _, classFilename = UnitClass(unit)
    local GetClassColor = Compat.API.GetClassColor
    local classColor = GetClassColor and GetClassColor(classFilename)
    if classColor then
        self:SetBackdropBorderColor(classColor:GetRGBA())
        self.Title:SetTextColor(classColor:GetRGB())
    end
    self.Title:SetText(name)

    -- 远程/圣物栏的名称按角色区分, 空栏位时会作为占位文字显示在物品名称处
    -- (该栏位由 Module.HAS_RANGED_SLOT 决定, 正式服没有, 所以直接看有没有这一栏)
    if RANGED_SLOT_ID and self.slots[RANGED_SLOT_ID] then
        local rangedSlot = self.slots[RANGED_SLOT_ID]
        local rangedSlotName = GetRangedSlotName(unit)
        rangedSlot.slotName = rangedSlotName
        rangedSlot.SlotName.Text:SetText(rangedSlotName)
    end
end

function IIOEquipmentSummaryFrameMixin:CollectEquipmentData()
    local data = {
        slotInfo = {},
        totalStats = {},
        numItemSets = 0,
        itemSets = {},
        itemSetsBonus = {},
        itemUnique = {},
        hasEnchantNum = 0,
        maxEnchantNum = 0,
        gemNum = 0,
        socketNum = 0,
    }

    local showPvpStyle = Module.HAS_PVP_ITEM_LEVEL and Module:GetConfig(CONFIG_ITEM_LEVEL_STYLE)
    local includeEnhancements = Module:GetConfig(CONFIG_ENCHANT_AND_SOCKETS)
    local includeStats = Module:GetConfig(CONFIG_ITEM_STATS)
    local includeStatIcons = Module:GetConfig(CONFIG_STAT_ICON)
    local includeSets = Module:GetConfig(CONFIG_ITEM_SETS)
    local includeUnique = includeSets and Module:GetConfig(CONFIG_ITEM_SETS_UNIQUE)

    data.specName, data.specIcon, data.primaryStat = Utils.GetSpecNameAndIcon(self.unit, includeStats)
    local completeInspectStats = includeStats and self.unit ~= "player" and Module.CompleteInspectStats

    for i, entry in pairs(self.slots) do
        local link = GetInventoryItemLink(self.unit, i)
        if issecretvalue(link) then
            entry:Clear()
        elseif link then
            local itemName, _, _, _, _, _, _, _, itemEquipLoc, _, _, _, _, _, _, setID = Compat.API.GetItemInfo(link)
            if not itemName then
                RefreshOnItemLoad(self, link)
            end

            local GetInventoryItemTooltipInfo = Compat.API.GetInventoryItemTooltipInfo
            local tooltipInfo = GetInventoryItemTooltipInfo and GetInventoryItemTooltipInfo(self.unit, i)
            local itemLevel, currentItemLevel, pvpItemLevel = Utils.GetItemLevelFromTooltipInfo(tooltipInfo)
            if not itemLevel then
                itemLevel = Utils.GetItemLevelFallback(link)
            end
            if itemLevel then
                data.slotInfo[i] = {
                    itemLevel = itemLevel,
                    pvpItemLevel = pvpItemLevel or itemLevel,
                    isTwoHand = (i == 16 or i == 17) and Utils.IsTwoSlotWeapon(itemEquipLoc),
                }
            end

            -- 图标和总计共用本次读取的属性。Utils 会为 5.x 的属性键补上图标需要的 _SHORT 别名。
            local stats
            if includeStats or includeStatIcons then
                stats = Utils.GetItemStats(link)
            end
            if completeInspectStats then
                local pending
                stats, pending = completeInspectStats(i, stats, data.primaryStat, tooltipInfo)
                if pending or not itemName then
                    data.inspectStatsPending = true
                end
            end
            if includeStats and stats then
                for stat, value in pairs(stats) do
                    data.totalStats[stat] = (data.totalStats[stat] or 0) + value
                end
            end

            if includeEnhancements then
                local info = Utils.GetItemEnhancements(link, tooltipInfo, itemName ~= nil, true)
                if not itemName then
                    data.enchantsUnknown = true
                elseif Utils.ItemCanEnchant(itemLevel, itemEquipLoc) then
                    data.maxEnchantNum = data.maxEnchantNum + 1
                    if info.hasEnchant == nil then
                        data.enchantsUnknown = true
                    elseif info.hasEnchant then
                        data.hasEnchantNum = data.hasEnchantNum + 1
                    end
                end

                if Compat.Caps.HAS_ITEM_SOCKETS then
                    -- 任一件装备的孔数未知时, 整套装备的总孔数也未知
                    if data.socketNum and info.socketCount then
                        data.socketNum = data.socketNum + info.socketCount
                    else
                        data.socketNum = nil
                    end
                    data.gemNum = data.gemNum + (info.gemCount or 0)
                    if info.gemIDs then
                        for _, gemID in pairs(info.gemIDs) do
                            EnsureGemItemLoaded(self, gemID)
                        end
                    end
                end
            end

            if includeSets and setID then
                if data.itemSets[setID] then
                    data.itemSets[setID] = data.itemSets[setID] + 1
                else
                    data.itemSets[setID] = 1
                    data.numItemSets = data.numItemSets + 1
                end
                -- 同套装共用效果状态, 只在尚未读到有效结果时尝试下一件。
                if not data.itemSetsBonus[setID] then
                    data.itemSetsBonus[setID] = ParseItemSetBonus(tooltipInfo)
                end
            end

            if includeUnique then
                local isUnique, limitCategoryName, limitCategoryCount, limitCategoryID = Utils.GetItemUniquenessByID(link)
                if isUnique and limitCategoryID and limitCategoryCount > 1 then
                    if data.itemUnique[limitCategoryID] then
                        data.itemUnique[limitCategoryID][1] = data.itemUnique[limitCategoryID][1] + 1
                    else
                        data.itemUnique[limitCategoryID] = { 1, limitCategoryName, limitCategoryCount }
                        data.numItemSets = data.numItemSets + 1
                    end
                end
            end

            -- 只有实际显示 PvP 装等时才用 PvP 轨道色, 没有 PvP 装等的装备仍用普通色。
            local usePvPLevel = pvpItemLevel ~= nil
                and (showPvpStyle == 2 or (showPvpStyle == 1 and currentItemLevel == pvpItemLevel))
            local displayLevel = usePvPLevel and pvpItemLevel or itemLevel
            entry:SetItemFromUnitInventory(self.unit, i, link, displayLevel, includeStatIcons and stats or nil, usePvPLevel, tooltipInfo)
        else
            -- 有物品 ID 却还没有链接时无法挂加载回调。真正的空槽不触发补查。
            if completeInspectStats and GetInventoryItemID then
                local id = GetInventoryItemID(self.unit, i)
                if not issecretvalue(id) and id and id > 0 then
                    data.inspectStatsPending = true
                end
            end
            entry:Clear()
        end
    end

    return data
end

local function BuildEquipmentInfoText(data)
    local text = ""

    if Module:GetConfig(CONFIG_ENCHANT_AND_SOCKETS) then
        if not data.enchantsUnknown then
            text = string.format("|cffffd200%s: |r|c%s%d|r / %d",
                ENCHANTS, data.hasEnchantNum == data.maxEnchantNum and "ff00ff00" or "ffff0000", data.hasEnchantNum, data.maxEnchantNum)
        end

        if Compat.Caps.HAS_ITEM_SOCKETS then
            local GetItemClassInfo = Compat.API.GetItemClassInfo
            local color = "ffffffff"
            if data.socketNum then
                color = data.gemNum == data.socketNum and "ff00ff00" or "ffff0000"
            end
            text = text..(text ~= "" and "    " or "")..string.format("|cffffd200%s: |r|c%s%d|r / %s",
                GetItemClassInfo and GetItemClassInfo(3) or "", color, data.gemNum, data.socketNum or "?")
        end

        if text ~= "" then
            text = text.."\n\n"
        end
    end

    if data.numItemSets > 0 then
        text = text..format("|cffffd200%s:|r\n", LOOT_JOURNAL_ITEM_SETS)

        for id, num in pairs(data.itemSets) do
            local setName = Compat.API.GetItemSetInfo(id)
            -- 套装总件数只有正式服能查到 (C_LootJournal), 其余客户端只能显示已装备件数
            local maxNum = 0
            if Compat.Caps.HAS_ITEM_SET_TOTAL then
                maxNum = #Compat.API.GetItemSetItems(id)
            end
            local color = "ffffffff"
            local bonuses = data.itemSetsBonus[id]
            if bonuses then
                if bonuses[1] == 0 then
                    color = "ffff0000"
                elseif bonuses[1] == bonuses[2] then
                    color = "ff00ff00"
                else
                    color = "ffffff00"
                end
            end

            if setName then
                if maxNum > 0 then
                    text = text..format("    %s (|c%s%d|r/%d)\n", setName, color, num, maxNum)
                else
                    -- 怀旧服没有 C_LootJournal, 拿不到套装总件数, 只显示已装备件数
                    text = text..format("    %s (|c%s%d|r)\n", setName, color, num)
                end
            end
        end

        for id, unique in pairs(data.itemUnique) do
            local num = unique[1]
            local setName = unique[2]
            local maxNum = unique[3]
            if setName then
                text = text..format("    %s (%s)\n", setName, (maxNum and num.."/"..maxNum) or num)
            end
        end

        text = text.."\n"
    end

    return text
end

local function RefreshItemStats(frame, data)
    if Module:GetConfig(CONFIG_ITEM_STATS) then
        local def = Module.STAT_DEF
        -- 精通系数按专精取实时值或缓存(见 Shared/Utils/Stats.lua),
        -- 战斗中实时值为 secret 时改用缓存; 观察其他玩家时按目标专精查缓存
        local masteryCoefficient, masteryCoefficientStale
        if Module.HAS_MASTERY_COEFFICIENT and Utils.CanShowMastery(frame.level) then
            masteryCoefficient, masteryCoefficientStale = Utils.GetMasteryCoefficient(frame.unit)
        end
        local ctx = {
            level = frame.level,
            masteryCoefficient = masteryCoefficient,
            masteryCoefficientStale = masteryCoefficientStale,
        }
        local text1, text2, text3 = BuildStatTexts(def, data.totalStats, data.primaryStat, ctx)

        frame.ItemStatsText1:SetText(text1)
        frame.ItemStatsText2:SetText(text2)
        frame.ItemStatsText3:SetShown(def.percentColumn)
        frame.ItemStatsText3:SetText(def.percentColumn and text3 or "")
        frame.ItemStatsTips:Show()
    else
        frame.ItemStatsText1:SetText()
        frame.ItemStatsText2:SetText()
        frame.ItemStatsText3:SetText()
        frame.ItemStatsText3:SetShown(true)
        frame.ItemStatsTips:Hide()
    end

    -- 关闭图标或升级轨道时装备列表可能比含精通系数的三列更窄。
    if frame.equipmentWidth and Module.STAT_DEF.percentColumn then
        local statsWidth = frame.ItemStatsText1:GetUnboundedStringWidth()
            + frame.ItemStatsText2:GetUnboundedStringWidth() + frame.ItemStatsText3:GetUnboundedStringWidth()
        frame:SetWidth(math.max(frame.equipmentWidth, statsWidth + 24))
    end
end

local function RefreshHeight(frame)
    local height = 12
        + frame.Title:GetStringHeight()
        + 10
        + frame.SubTitle:GetStringHeight()
        + (frame.slotNum * (Module:GetConfig(CONFIG_FONT_SIZE) + 2))
        + 10
        + frame.InfoText:GetStringHeight()
        + frame.ItemStatsText1:GetStringHeight()
        + 12

    frame:SetHeight(height)
end

function IIOEquipmentSummaryFrameMixin:Refresh()
    if not self:IsShown() or not self.unit then return end

    self:RefreshHeader()
    local data = self:CollectEquipmentData()
    if data.inspectStatsPending or self.inspectStatsRetry then
        UpdateInspectStatsRetry(self, data.inspectStatsPending)
    end
    -- 普通与 PvP 平均装等由同一份槽位数据统一计算, 与鼠标提示/观察面板同一口径
    local averageItemLevel, pvpAverageItemLevel = Utils.CalculateAverageItemLevel(data.slotInfo, self.unit)
    self:RefreshItemLevelAndSpec(averageItemLevel, pvpAverageItemLevel, data.specName, data.specIcon)

    self.InfoText:SetText(BuildEquipmentInfoText(data))
    RefreshItemStats(self, data)
    RefreshHeight(self)
end

function IIOEquipmentSummaryFrameMixin:RefreshItemLevelAndSpec(itemLevel, pvpItemLevel, specName, specIcon)
    local className, classFilename = UnitClass(self.unit)
    local classColor = Compat.API.GetClassColor and Compat.API.GetClassColor(classFilename)
    local hexColorMarkup = "|cffffffff"

    if classColor then
        hexColorMarkup = classColor:GenerateHexColorMarkup()
    end

    if ITEM_LEVEL_AND_SPEC_WITH_PVP_FORMAT and pvpItemLevel and pvpItemLevel > itemLevel then
        self.SubTitle:SetFormattedText(ITEM_LEVEL_AND_SPEC_WITH_PVP_FORMAT, itemLevel, hexColorMarkup, specName or "", className, pvpItemLevel)
    else
        self.SubTitle:SetFormattedText(ITEM_LEVEL_AND_SPEC_FORMAT, itemLevel, hexColorMarkup, specName or "", className)
    end

    if specIcon then
        self.SpecIcon:SetTexture(specIcon)
        self.SpecIcon:Show()
    else
        self.SpecIcon:Hide()
    end
end

-- 无限等客户端把面板的标签页竖排在面板右侧 (例如 CharacterFrameModeTabs: 64x383),
-- 装备总览如果锚在面板右上角就会被这列标签挡住, 需要改锚到标签栏的右侧.
-- 命名可能是 "<面板名>ModeTabs", 也可能是多个面板复用同一个标签栏, 所以依次尝试.
local function GetSideTabs(frame)
    if not (frame and frame.GetName and frame:IsShown()) then
        return nil
    end

    -- 面板自己的标签栏
    local name = frame:GetName()
    local tabs = name and _G[name.."ModeTabs"]
    if tabs and tabs:IsShown() then
        return tabs
    end

    -- 复用同一列标签栏的面板: 标签栏与面板在横向上有重叠
    tabs = CharacterFrameModeTabs
    if tabs and tabs:IsShown() then
        local tabsLeft, tabsRight = tabs:GetLeft(), tabs:GetRight()
        local frameLeft, frameRight = frame:GetLeft(), frame:GetRight()
        if tabsLeft and tabsRight and frameLeft and frameRight
            and tabsLeft < frameRight and tabsRight > frameLeft then
            return tabs
        end
    end

    -- 标签栏作为面板子元素时的兜底: 名字带 Tab 且竖排
    if frame.GetChildren then
        for _, child in ipairs({ frame:GetChildren() }) do
            local childName = child.GetName and child:GetName()
            if childName and childName:find("Tab") and child:IsShown()
                and child:GetWidth() < child:GetHeight() then
                return child
            end
        end
    end

    return nil
end

-- 标签栏只是用来避开横向遮挡, 它的顶端通常和面板顶端不在一条线上:
-- 返回按面板顶部对齐所需的纵向补偿, 免得总览贴在标签栏顶端而不是窗口顶端
local function GetTopDelta(tabs, panel)
    local tabsTop = tabs.GetTop and tabs:GetTop()
    local panelTop = panel and panel.GetTop and panel:GetTop()
    if tabsTop and panelTop then
        return panelTop - tabsTop
    end
    return 0
end

local function UpdateSummaryPoints()
    local characterRelative = CharacterFrame
    if CCS_TOAST then
        characterRelative = CharacterFrameBg
    end

    local anchorFrame, anchorPoint = characterRelative, "TOPRIGHT"
    local anchorY = 0
    if Module.ANCHOR_TO_SIDE_TABS and not CCS_TOAST then
        local tabs = GetSideTabs(characterRelative)
        if tabs then
            anchorFrame, anchorPoint = tabs, "TOPRIGHT"
            anchorY = GetTopDelta(tabs, characterRelative)
        end
    end

    if preview then
        IIOEquipmentSummaryInspectFrame:Hide()
        IIOEquipmentSummaryPlayerFrame:Show()
        IIOEquipmentSummaryPlayerFrame:SetParent(SettingsPanel)
        IIOEquipmentSummaryPlayerFrame:SetPoint("TOPLEFT", SettingsPanel, "TOPRIGHT", 2, 0)
    elseif Module:GetConfig(CONFIG_INSPECT_ENABLE) and InspectFrame and InspectFrame:IsVisible() then
        IIOEquipmentSummaryInspectFrame:Show()

        if Module:GetConfig(CONFIG_PLAYER_ENABLE) then
            IIOEquipmentSummaryPlayerFrame:Show()
            IIOEquipmentSummaryPlayerFrame:SetParent(IIOEquipmentSummaryInspectFrame)
            IIOEquipmentSummaryPlayerFrame:SetPoint("TOPLEFT", IIOEquipmentSummaryInspectFrame, "TOPRIGHT", 2, 0)
        else
            IIOEquipmentSummaryPlayerFrame:Hide()
        end

        if PaperDollFrame:IsVisible() then
            IIOEquipmentSummaryInspectFrame:SetParent(PaperDollFrame)
            IIOEquipmentSummaryInspectFrame:SetPoint("TOPLEFT", anchorFrame, anchorPoint, 2, anchorY)
        else
            IIOEquipmentSummaryInspectFrame:SetParent(InspectFrame)

            -- 观察面板同样有竖排标签栏, 锚在面板右上角会被挡住
            local inspectTabs = Module.ANCHOR_TO_SIDE_TABS and GetSideTabs(InspectFrame)
            if inspectTabs then
                IIOEquipmentSummaryInspectFrame:SetPoint("TOPLEFT", inspectTabs, "TOPRIGHT", 2, GetTopDelta(inspectTabs, InspectFrame))
            else
                IIOEquipmentSummaryInspectFrame:SetPoint("TOPLEFT", InspectFrame, "TOPRIGHT", 2, 0)
            end
        end
    elseif Module:GetConfig(CONFIG_PLAYER_ENABLE) and PaperDollFrame:IsVisible() then
        IIOEquipmentSummaryInspectFrame:Hide()
        IIOEquipmentSummaryPlayerFrame:Show()

        IIOEquipmentSummaryPlayerFrame:SetParent(PaperDollFrame)
        IIOEquipmentSummaryPlayerFrame:SetPoint("TOPLEFT", anchorFrame, anchorPoint, 2, anchorY)
    else
        IIOEquipmentSummaryInspectFrame:Hide()
        IIOEquipmentSummaryPlayerFrame:Hide()
    end
end
Module.UpdateSummaryPoints = UpdateSummaryPoints

IIOEquipmentSummarySettingPreviewMixin = {}

function IIOEquipmentSummarySettingPreviewMixin:OnLoad()
end

function IIOEquipmentSummarySettingPreviewMixin:OnShow()
    preview = true
    UpdateSummaryPoints()
end

function IIOEquipmentSummarySettingPreviewMixin:OnHide()
    preview = false
    UpdateSummaryPoints()
end



PaperDollFrame:HookScript("OnShow", function(self)
    IIOEquipmentSummaryPlayerFrame:Refresh()
    UpdateSummaryPoints()
end)

PaperDollFrame:HookScript("OnHide", function(self)
    UpdateSummaryPoints()
end)

local inspectInitialized = false

local function UpdateInspectSummary()
    if not issecretvalue(InspectFrame.unit) and InspectFrame.unit then
        IIOEquipmentSummaryInspectFrame:SetUnit(InspectFrame.unit)
    end
    UpdateSummaryPoints()
end

local function InitializeInspectSummary()
    if inspectInitialized or not InspectFrame then
        return
    end
    if not Utils.HookInspectPaperDollUpdate(UpdateInspectSummary) then
        return
    end

    IIOEquipmentSummaryInspectFrame:UpdateAppearance()
    hooksecurefunc(InspectFrame, "Hide", UpdateSummaryPoints)
    inspectInitialized = true
end

function Module:AfterLogin()
    IIOEquipmentSummaryPlayerFrame:UpdateAppearance()
    IIOEquipmentSummaryPlayerFrame:SetUnit("player")

    if Compat.API.IsAddOnLoaded and Compat.API.IsAddOnLoaded("Blizzard_InspectUI") then
        InitializeInspectSummary()
        if inspectInitialized and InspectFrame:IsVisible() then
            UpdateInspectSummary()
        end
    end
end

function Module:ADDON_LOADED(AddOnName)
    if AddOnName == "Blizzard_InspectUI" then
        InitializeInspectSummary()
    end
end
Module:RegisterEvent("ADDON_LOADED")

-- 短时间内连续触发的事件(换装/物品栏更新等)合并为一次延迟刷新
local refreshTimer
local function ScheduleRefresh()
    if refreshTimer then
        return
    end
    refreshTimer = Compat.API.NewTimer(0.05, function()
        refreshTimer = nil
        IIOEquipmentSummaryPlayerFrame:Refresh()
    end)
end

-- 装备变更: 刷新总览
function Module:PLAYER_EQUIPMENT_CHANGED()
    ScheduleRefresh()
end
Module:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")

-- 升级后按新等级重新换算，即使面板已经打开、装备未变。
function Module:PLAYER_LEVEL_CHANGED()
    if Module.STAT_DEF.percentColumn then
        ScheduleRefresh()
    end
end
Module:RegisterEvent("PLAYER_LEVEL_CHANGED")

-- 首次得到该等级的转化率时，已打开的同级观察面板也可以补出百分比。
function Module:OnCombatStatsRatingsChanged(level)
    if not Module:GetConfig(CONFIG_ITEM_STATS) then return end
    if IIOEquipmentSummaryPlayerFrame:IsShown() then
        ScheduleRefresh()
    end
    local inspect = IIOEquipmentSummaryInspectFrame
    if inspect:IsShown() and inspect.level == level then
        inspect:ScheduleDelayedRefresh()
    end
end

function Module:SOCKET_INFO_UPDATE()
    ScheduleRefresh()
end
Module:RegisterEvent("SOCKET_INFO_UPDATE")

-- 玩家物品栏更新: 刷新总览
function Module:UNIT_INVENTORY_CHANGED(unit)
    if unit == "player" then
        ScheduleRefresh()
    end
end
Module:RegisterEvent("UNIT_INVENTORY_CHANGED")

-- 平均装等更新: 更新装等和专精
function Module:PLAYER_AVG_ITEM_LEVEL_UPDATE()
    ScheduleRefresh()
end
Module:RegisterEvent("PLAYER_AVG_ITEM_LEVEL_UPDATE")

-- 玩家总览已经随换装和平均装等事件刷新, 观察总览也使用玩家自己的低装等基准。
function Module:OnAverageItemLevelChanged()
    if Module:GetConfig(CONFIG_ITEM_LEVEL_COLOR) and IIOEquipmentSummaryInspectFrame:IsVisible() then
        IIOEquipmentSummaryInspectFrame:ScheduleDelayedRefresh()
    end
end

-- 玩家专精改变: 更新装等和专精
function Module:ACTIVE_PLAYER_SPECIALIZATION_CHANGED()
    ScheduleRefresh()
end
Module:RegisterEvent("ACTIVE_PLAYER_SPECIALIZATION_CHANGED")

-- 天赋点变化: 无限的专精是按天赋点数推出来的, 改天赋后要重算
local function RefreshPlayerSummary()
    if IIOEquipmentSummaryPlayerFrame and IIOEquipmentSummaryPlayerFrame:IsShown() then
        IIOEquipmentSummaryPlayerFrame:Refresh()
    end
end

function Module:CHARACTER_POINTS_CHANGED()
    RefreshPlayerSummary()
end
Module:RegisterEvent("CHARACTER_POINTS_CHANGED")

function Module:TRAIT_CONFIG_UPDATED()
    RefreshPlayerSummary()
end
Module:RegisterEvent("TRAIT_CONFIG_UPDATED")

-- 观察对象的专精或天赋点数可能晚于装备到达, 数据就绪时重算当前目标的总览。
function Module:INSPECT_READY(guid)
    local frame = Module.REFRESH_ON_INSPECT_READY and IIOEquipmentSummaryInspectFrame
    if not frame or not frame:IsShown() or not frame.unit then
        return
    end

    -- 正式服会用 secret 值包装 GUID, 比较前必须先过滤
    if issecretvalue(guid) then
        return
    end
    local unitGUID = UnitGUID(frame.unit)
    if issecretvalue(unitGUID) or not unitGUID then
        return
    end

    if unitGUID == guid then
        frame:Refresh()
    end
end
Module:RegisterEvent("INSPECT_READY")
