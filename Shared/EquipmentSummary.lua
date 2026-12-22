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

-- 属性统计: 每个版本一套行定义, 由 Standard/Forever 的补充文件填 Module.STAT_DEF
-- percentColumn  是否需要百分比列
-- rows           行定义, 字段:
--   key      采集键, 与 C_Item.GetItemStats 返回的键名一致, 否则读到的恒为 0
--   primary  true 表示动态取 primaryStat (正式服单主属性)
--   color    数值颜色
--   optional true 表示数值为 0 时整行省略
--   pctFormat 百分比格式化函数 (bonus, ctx); 无限没有装等换算曲线, 不提供
--   pctColor  百分比颜色, 达到递减阈值时改为黄色
Module.STAT_DEF = { percentColumn = false, rows = {} }

-- 属性图标每一格支持多个属性: 每项是一个属性键数组, 按顺序取第一个有值的显示
-- 数组下标对应 StatIcon1..4, 由版本文件覆盖; 写成单个字符串表示这一格只认这个属性
-- 空表默认, 由 Standard/Forever 的补充文件填入本版本的四格定义
Module.STAT_ICON_DEFS = {}

-- 正式服独有的能力, 由 Flavors/Standard/EquipmentSummary.lua 打开
Module.HAS_ITEM_UPGRADE_TRACK = false      -- 物品升级轨道
Module.HAS_PVP_ITEM_LEVEL = false          -- 鼠标提示里的 PvP 物品等级
Module.HAS_MASTERY_COEFFICIENT = false     -- 精通按专精系数显示 (GetMasteryEffect)

-- 无限独有的行为, 由 Flavors/Camelot/EquipmentSummary.lua 打开
Module.USE_FULL_UNIT_NAME = false          -- 角色名带区服/账号后缀, 需要完整显示
Module.ANCHOR_TO_SIDE_TABS = false         -- 面板右侧有竖排标签栏, 需要避开
Module.REFRESH_ON_INSPECT_READY = false    -- 观察对象的专精数据晚于装备到达, 需要收到 INSPECT_READY 后重算

-- 三列(标签/数值/百分比)必须逐行同步生成: 三个 FontString 是底部对齐的,
-- 行数一致才能对得上, 所以没有百分比的行走空行
local function BuildStatTexts(def, totalStats, primaryStat, ctx)
    local labels = { format("|cffffd200%s:|r", L["equipmentSummary.equipmentStats"]) }
    local values = { "" }
    local percents = { "" }

    for _, row in ipairs(def.rows) do
        local key = row.primary and primaryStat or row.key
        local label = row.primary and (primaryStat and _G[primaryStat] or row.fallback) or (key and Utils.GetStatLabel(key))
        if label then
            local value = totalStats[key] or 0
            if not row.optional or value > 0 then
                labels[#labels + 1] = "    "..label..": "
                values[#values + 1] = format("|c%s%d|r", row.color or "ffffffff", value)

                -- 百分比列依赖正式服的属性-百分比换算与递减曲线 (无限服没有, 见 Flavors/Standard/Utils.lua)
                local percentText = ""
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
                percents[#percents + 1] = percentText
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
        ["ITEM_MOD_SPELL_POWER_SHORT"] = { type = "texture", r = 210/255, g = 108/255, b = 209/255, texture = "Interface\\AddOns\\ItemInfoOverlay\\Media\\icon\\stats_Armory\\ITEM_MOD_INTELLECT_SHORT.png", border = true },
        ["ITEM_MOD_SPELL_HEALING_DONE_SHORT"] = { type = "texture", r =  39/255, g = 204/255, b =  78/255, texture = "Interface\\AddOns\\ItemInfoOverlay\\Media\\icon\\stats_Armory\\ITEM_MOD_SPELL_HEALING_DONE_SHORT.png", border = true },
        ["ITEM_MOD_DEFENSE_SKILL_RATING"] = { type = "texture", r = 255/255, g = 139/255, b =  45/255, texture = "Interface\\AddOns\\ItemInfoOverlay\\Media\\icon\\stats_Armory\\ITEM_MOD_DEFENSE_SKILL_RATING.png", border = true },
        ["ITEM_MOD_STRENGTH_SHORT"] = { type = "texture", r = 243/255, g = 50/255, b = 50/255, texture = "Interface\\AddOns\\ItemInfoOverlay\\Media\\icon\\stats_Armory\\ITEM_MOD_STRENGTH_SHORT.png", border = true },
        ["ITEM_MOD_AGILITY_SHORT"] = { type = "texture", r =  255/255, g = 217/255, b =  85/255, texture = "Interface\\AddOns\\ItemInfoOverlay\\Media\\icon\\stats_Armory\\ITEM_MOD_AGILITY_SHORT.png", border = true },
        ["ITEM_MOD_INTELLECT_SHORT"] = { type = "texture", r = 210/255, g = 108/255, b = 209/255, texture = "Interface\\AddOns\\ItemInfoOverlay\\Media\\icon\\stats_Armory\\ITEM_MOD_INTELLECT_SHORT.png", border = true },
        ["ITEM_MOD_HIT_RATING_SHORT"] = { type = "texture", r = 203/255, g = 149/255, b =   1/255, texture = "Interface\\AddOns\\ItemInfoOverlay\\Media\\icon\\stats_Armory\\ITEM_MOD_HIT_RATING_SHORT.png", border = true },
        ["ITEM_MOD_MANA_REGENERATION"] = { type = "texture", r = 28/255, g = 138/255, b = 255/255, texture = "Interface\\AddOns\\ItemInfoOverlay\\Media\\icon\\stats_Armory\\ITEM_MOD_MANA_REGENERATION.png", border = true },
        ["ITEM_MOD_DODGE_RATING"] = { type = "texture", r = 132/255, g =   0/255, b = 255/255, texture = "Interface\\AddOns\\ItemInfoOverlay\\Media\\icon\\stats_Armory\\ITEM_MOD_ARMOR_PENETRATION_RATING_SHORT.png", border = true },
        ["ITEM_MOD_PARRY_RATING"] = { type = "texture", r = 212/255, g = 180/255, b =  90/255, texture = "Interface\\AddOns\\ItemInfoOverlay\\Media\\icon\\stats_Armory\\ITEM_MOD_VERSATILITY.png", border = true },
        ["ITEM_MOD_ARMOR_PENETRATION_RATING_SHORT"] = { type = "texture", r = 171/255, g =   0/255, b =   0/255, texture = "Interface\\AddOns\\ItemInfoOverlay\\Media\\icon\\stats_Armory\\ITEM_MOD_ARMOR_PENETRATION_RATING_SHORT.png", border = true },
        ["ITEM_MOD_SPIRIT_SHORT"] = { type = "texture", r = 138/255, g = 180/255, b = 240/255, texture = "Interface\\AddOns\\ItemInfoOverlay\\Media\\icon\\stats_Armory\\ITEM_MOD_SPIRIT_SHORT.png", border = true },
        ["ITEM_MOD_EXPERTISE_RATING_SHORT"] = { type = "texture", r =   0/255, g = 188/255, b = 222/255, texture = "Interface\\AddOns\\ItemInfoOverlay\\Media\\icon\\stats_Armory\\ITEM_MOD_EXPERTISE_RATING_SHORT.png", border = true },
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

function IIOEquipmentSummaryEntryMixin:SetItemFromUnitInventory(unit, slot, itemLink, itemLevel)
    self.unit = unit
    self.slot = slot
    itemLink = itemLink or GetInventoryItemLink(unit, slot)
    if itemLink then

        local GetInventoryItemTooltipInfo = Compat.API.GetInventoryItemTooltipInfo
        itemLevel = itemLevel or Utils.GetItemLevelFromTooltipInfo(GetInventoryItemTooltipInfo and GetInventoryItemTooltipInfo(unit, slot))
        if not itemLevel then
            -- 怀旧服没有 C_TooltipInfo, 装等走物品数据兜底
            itemLevel = Utils.GetItemLevelFallback(itemLink)
        end

        if itemLevel and Module:GetConfig(CONFIG_ITEM_LEVEL_COLOR) then
            itemLevel = Utils.GetColoredItemLevelText(itemLevel, itemLink)
        end

        -- 属性图标只判断"有没有这项属性", 用 API 的装备自身数值即可, 不受附魔/宝石绿字影响
        -- 必须走 Utils.GetItemStats: 它会补上 _SHORT 别名, 而图标定义按 _SHORT 键取值;
        -- 5.x 的 GetItemStats 对爆击/急速/精通返回的键不带后缀, 直连会全部匹配失败
        local stats = Utils.GetItemStats(itemLink)
        if Module:GetConfig(CONFIG_STAT_ICON) then
            self:ToggleStats(stats)
        else
            self:ToggleStats()
        end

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

function IIOEquipmentSummaryFrameMixin:OnLoad()
    BackdropTemplateMixin.OnBackdropLoaded(self)

    LayoutSlots(self)

    self.ItemStatsTips:SetScript("OnEnter", function (button)
        GameTooltip:SetOwner(button, "ANCHOR_RIGHT")
        GameTooltip:SetText(L["equipmentSummary.itemStats.tips.title"])
        GameTooltip:AddLine(L["equipmentSummary.itemStats.tips.line1"], 1, 1, 1)
        if self.level and Utils.GetCombatStatsRatings then
            GameTooltip:AddLine(" ")
            local critRating = Utils.GetCombatStatsRatings("ITEM_MOD_CRIT_RATING_SHORT", self.level)
            local hasteRating = Utils.GetCombatStatsRatings("ITEM_MOD_HASTE_RATING_SHORT", self.level)
            local masteryRating = Utils.GetCombatStatsRatings("ITEM_MOD_MASTERY_RATING_SHORT", self.level)
            local versRating = Utils.GetCombatStatsRatings("ITEM_MOD_VERSATILITY", self.level)

            local speedRating = Utils.GetCombatStatsRatings("ITEM_MOD_CR_SPEED_SHORT", self.level)
            local lifestealRating = Utils.GetCombatStatsRatings("ITEM_MOD_CR_LIFESTEAL_SHORT", self.level)
            local avoidRating = Utils.GetCombatStatsRatings("ITEM_MOD_CR_AVOIDANCE_SHORT", self.level)

            GameTooltip:AddDoubleLine(L["equipmentSummary.itemStats.tips.line2"], format(L["equipmentSummary.itemStats.tips.line2Level"], self.level), nil, nil, nil, nil, nil, nil)
            -- 等级转化率缓存来自旧版本(按资料片主版本判断)时, 标出数据来源版本; 旧存档无版本号显示未知
            if Utils.IsCombatStatsRatingsVersionChanged then
                local ratingsVersionChanged, ratingsVersion = Utils.IsCombatStatsRatingsVersionChanged(self.level)
                if ratingsVersionChanged then
                    GameTooltip:AddDoubleLine(L["equipmentSummary.itemStats.tips.dataSource"], FormatGameVersion(ratingsVersion), 1, 1, 0, 1, 1, 0)
                end
            end
            GameTooltip:AddDoubleLine(ITEM_MOD_CRIT_RATING_SHORT..": ", (critRating and format("%d", critRating + 0.5)) or L["equipmentSummary.itemStats.tips.unknown"], nil, nil, nil, 1, 1, 1)
            GameTooltip:AddDoubleLine(ITEM_MOD_HASTE_RATING_SHORT..": ", (hasteRating and format("%d", hasteRating + 0.5)) or L["equipmentSummary.itemStats.tips.unknown"], nil, nil, nil, 1, 1, 1)
            GameTooltip:AddDoubleLine(ITEM_MOD_MASTERY_RATING_SHORT..": ", (masteryRating and format("%d", masteryRating + 0.5)) or L["equipmentSummary.itemStats.tips.unknown"], nil, nil, nil, 1, 1, 1)
            GameTooltip:AddDoubleLine(ITEM_MOD_VERSATILITY..": ", (versRating and format("%d", versRating + 0.5)) or L["equipmentSummary.itemStats.tips.unknown"], nil, nil, nil, 1, 1, 1)
            GameTooltip:AddLine(" ")
            GameTooltip:AddDoubleLine(ITEM_MOD_CR_SPEED_SHORT..": ", (speedRating and format("%d", speedRating + 0.5)) or L["equipmentSummary.itemStats.tips.unknown"], nil, nil, nil, 1, 1, 1)
            GameTooltip:AddDoubleLine(ITEM_MOD_CR_LIFESTEAL_SHORT..": ", (lifestealRating and format("%d", lifestealRating + 0.5)) or L["equipmentSummary.itemStats.tips.unknown"], nil, nil, nil, 1, 1, 1)
            GameTooltip:AddDoubleLine(ITEM_MOD_CR_AVOIDANCE_SHORT..": ", (avoidRating and format("%d", avoidRating + 0.5)) or L["equipmentSummary.itemStats.tips.unknown"], nil, nil, nil, 1, 1, 1)
        end

        -- 精通等级按专精精通系数缩放: 实时值正常显示; 旧版本缓存标出来源版本并提醒仅供参考; 缺失时提示登录对应专精保存系数
        if Module.HAS_MASTERY_COEFFICIENT and Utils.GetMasteryCoefficient then
            local masteryCoefficient, stale, sourceVersion = Utils.GetMasteryCoefficient(self.unit)
            if masteryCoefficient then
                if stale then
                    GameTooltip:AddLine(format(L["equipmentSummary.itemStats.tips.masteryScaledStale"], FormatGameVersion(sourceVersion)))
                else
                    GameTooltip:AddLine(L["equipmentSummary.itemStats.tips.masteryScaled"])
                end
            else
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
    if not itemLink or (GetItemInfo and GetItemInfo(itemLink)) then
        return
    end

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
            frame:Refresh()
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

function IIOEquipmentSummaryFrameMixin:Refresh()
    if not self:IsShown() then return end
    if self.unit then
        local name = GetDisplayUnitName(self.unit)
        local level = UnitLevel(self.unit)
        self.level = level
        local className, classFilename = UnitClass(self.unit)
        local GetClassColor = Compat.API.GetClassColor
        local classColor = GetClassColor and GetClassColor(classFilename)

        if classColor then
            self:SetBackdropBorderColor(classColor:GetRGBA())
            self.Title:SetTextColor(classColor:GetRGB())
        end

        self.Title:SetText(name)

        -- 远程/圣物栏的名称按角色区分, 空栏位时会作为占位文字显示在物品名称处
        -- (该栏位由 Module.HAS_RANGED_SLOT 决定, 正式服没有, 所以直接看有没有这一栏)
        if self.slots[RANGED_SLOT_ID] then
            local rangedSlot = self.slots[RANGED_SLOT_ID]
            local rangedSlotName = GetRangedSlotName(self.unit)
            rangedSlot.slotName = rangedSlotName
            rangedSlot.SlotName.Text:SetText(rangedSlotName)
        end

        local primaryStat
        local totalStats = {}

        local numItemSets = 0
        local itemSets = {}
        local itemSetsBonus = {}
        local itemUnique = {}

        -- 装等合计: 分子按"栏位"累加, 分母固定为栏位总数 (见函数末尾的除法)。
        -- 暴雪平均装等规则: 空栏位按 0 计入, 不会因为少穿一件就把平均值抬上去;
        -- 双手武器占两个栏位, 因此它的装等要算两份 (由下面 16/17 空槽的补位逻辑补第二份)
        local totalItemLevel, totalPvpItemLevel = 0, 0
        local hasEnchantNum, maxEnchantNum = 0, 0
        local gemNum, socketNum = 0, 0

        for i, entry in pairs(self.slots) do
            local link = GetInventoryItemLink(self.unit, i)

            if link then
                RefreshOnItemLoad(self, link)

                local itemName, _, itemQuality, _, itemMinLevel, itemType, itemSubType, 
                itemStackCount, itemEquipLoc, itemTexture, sellPrice, classID, subclassID, bindType,
                expacID, setID, isCraftingReagent = Compat.API.GetItemInfo(link)

                local GetInventoryItemTooltipInfo = Compat.API.GetInventoryItemTooltipInfo
                local tooltipInfo = GetInventoryItemTooltipInfo and GetInventoryItemTooltipInfo(self.unit, i)
                local itemLevel, currentItemLevel, pvpItemLevel = Utils.GetItemLevelFromTooltipInfo(tooltipInfo)

                if not itemLevel then
                    itemLevel = Utils.GetItemLevelFallback(link)
                end

                if itemLevel then
                    -- 每件装备在自己的栏位里只累加一次, 双手武器的第二份交给下面的补位逻辑
                    totalItemLevel = totalItemLevel + itemLevel
                    totalPvpItemLevel = totalPvpItemLevel + (pvpItemLevel or itemLevel)
                end

                -- 物品属性: 全部取 C_Item.GetItemStats (提示里的数值描述两端都不统一, 不解析)
                local stats, pstat = Utils.GetItemStats(link)

                if stats then
                    for stat, value in pairs(stats) do
                        totalStats[stat] = (totalStats[stat] or 0) + value
                    end
                end
                -- 主要属性
                if not primaryStat and pstat then
                    primaryStat = pstat
                end

                -- 附魔和插槽数量检查
                local canEnchant = Utils.ItemCanEnchant(itemLevel, itemEquipLoc)
                local hasEnchant
                local numItemSetBonus, maxItemSetBonus = 0, 0
                if tooltipInfo then
                    for i, line in pairs(tooltipInfo.lines) do
                        if line.type == Enum.TooltipDataLineType.ItemEnchantmentPermanent then
                            hasEnchant = true
                        elseif line.type == Enum.TooltipDataLineType.GemSocket then
                            socketNum = socketNum + 1
                        elseif line.leftText:match(ITEM_SET_BONUS_PATTERN) then
                            if not line.leftText:match(ITEM_SET_BONUS_GRAY_PATTERN) then
                                numItemSetBonus = numItemSetBonus + 1
                            end
                            maxItemSetBonus = maxItemSetBonus + 1
                        end
                    end
                end

                if canEnchant then
                    maxEnchantNum = maxEnchantNum + 1
                    if hasEnchant then
                        hasEnchantNum = hasEnchantNum + 1
                    end
                end

                -- 宝石检查: 宝石 ID 按链接缓存, 不再逐孔位调用 C_Item.GetItemGemID
                local gemIDs = Utils.GetItemGemIDs(link)
                for j = 1, 3 do
                    local gemID = gemIDs[j]

                    if gemID then
                        gemNum = gemNum + 1

                        -- 宝石数据未载入时等它到达再刷新, 同一帧内同一颗宝石只挂一个回调
                        local IsItemDataCachedByID = Compat.API.IsItemDataCachedByID
                        if IsItemDataCachedByID and not IsItemDataCachedByID(gemID) then
                            self.loadingGems = self.loadingGems or {}
                            if not self.loadingGems[gemID] then
                                self.loadingGems[gemID] = true
                                local gemItem = Item:CreateFromItemID(gemID)
                                gemItem:ContinueOnItemLoad(function()
                                    self.loadingGems[gemID] = nil
                                    self:ScheduleDelayedRefresh()
                                end)
                            end
                        end
                    end
                end

                -- 套装物品
                if Module:GetConfig(CONFIG_ITEM_SETS) then
                    -- 套装物品
                    if setID then
                        if itemSets[setID] then
                            itemSets[setID] = itemSets[setID] + 1
                            itemSetsBonus[setID] = {numItemSetBonus, maxItemSetBonus}
                        else
                            itemSets[setID] = 1
                            itemSetsBonus[setID] = {numItemSetBonus, maxItemSetBonus}
                            numItemSets = numItemSets + 1
                        end
                    end
                    -- 装备唯一物品
                    local isUnique, limitCategoryName, limitCategoryCount, limitCategoryID = Utils.GetItemUniquenessByID(link)
                    if Module:GetConfig(CONFIG_ITEM_SETS_UNIQUE) and isUnique and limitCategoryID then
                        if limitCategoryCount > 1 then  -- 忽略仅能装备一件的装备唯一分类
                            if itemUnique[limitCategoryID] then
                                itemUnique[limitCategoryID][1] = itemUnique[limitCategoryID][1] + 1
                            else
                                itemUnique[limitCategoryID] = { 1, limitCategoryName, limitCategoryCount}
                                numItemSets = numItemSets + 1
                            end
                        end
                    end
                end

                if Module.HAS_PVP_ITEM_LEVEL and Module:GetConfig(CONFIG_ITEM_LEVEL_STYLE) == 2 then
                    -- 使用PvP物品等级
                    entry:SetItemFromUnitInventory(self.unit, i, link, pvpItemLevel or itemLevel)
                elseif Module.HAS_PVP_ITEM_LEVEL and Module:GetConfig(CONFIG_ITEM_LEVEL_STYLE) == 1 and currentItemLevel == pvpItemLevel then
                    -- 随PvP状态动态调整
                    entry:SetItemFromUnitInventory(self.unit, i, link, pvpItemLevel or itemLevel)
                else
                    entry:SetItemFromUnitInventory(self.unit, i, link, itemLevel)
                end

            else
                -- 主手/副手栏位 (16/17) 为空时: 双手武器和远程武器会独占这两个栏位,
                -- 于是另一栏必定是空的, 去对侧栏位确认拿到的是一件"占两栏"的武器,
                -- 再把它的装等补记一次 —— 暴雪的平均装等同样把双手武器按主手+副手两件计算,
                -- 分母保持"栏位数"不变才能和游戏内的平均值对上
                if i == 16 or i == 17 then
                    link = GetInventoryItemLink(self.unit, i== 17 and 16 or 17)   -- 当前是副手就看主手, 反之亦然
                    if link then
                        RefreshOnItemLoad(self, link)

                        local loc = select(9, Compat.API.GetItemInfo(link))
                        if loc == "INVTYPE_2HWEAPON" or loc == "INVTYPE_RANGED" or loc == "INVTYPE_RANGEDRIGHT" then
                            -- 装等取主手栏位(16)的提示数据: 当前槽是空的, 提示里没有可用数值
                            local GetInventoryItemTooltipInfo = Compat.API.GetInventoryItemTooltipInfo
                            local itemLevel, _, pvpItemLevel = Utils.GetItemLevelFromTooltipInfo(GetInventoryItemTooltipInfo and GetInventoryItemTooltipInfo(self.unit, i == 17 and 16 or 17))

                            -- 没有 C_TooltipInfo 的客户端(如熊猫人)从物品数据兜底
                            itemLevel = itemLevel or Utils.GetItemLevelFallback(link)
                            if itemLevel then
                                -- 补上"另一只手"那一份
                                totalItemLevel = totalItemLevel + itemLevel
                                totalPvpItemLevel = totalPvpItemLevel + (pvpItemLevel or itemLevel)
                            end
                        end
                    end
                end
                entry:Clear()
            end
        end

        -- 分母是栏位总数 (含空栏位, Forever 多一个圣物/远程栏就多一格):
        -- 空栏位按 0 计入, 所以缺件会拉低平均值, 与暴雪的平均装等一致;
        -- 双手武器在上面已补成两份, 分子正好对应"每栏一件"
        -- 平均值统一走 Utils.GetUnitAverageItemLevel, 与鼠标提示/观察面板同一口径, 避免两处算法各算各的
        local averageItemLevel = Utils.GetUnitAverageItemLevel(self.unit)
        if not averageItemLevel then
            averageItemLevel = totalItemLevel / #EQUIPMENT_SLOTS
        end
        self:RefreshItemLevelAndSpec(averageItemLevel, totalPvpItemLevel / #EQUIPMENT_SLOTS)

        local text = ""

        if Module:GetConfig(CONFIG_ENCHANT_AND_SOCKETS) then
            text = text..string.format("|cffffd200%s: |r|c%s%d|r / %d",
            ENCHANTS, hasEnchantNum == maxEnchantNum and "ff00ff00" or "ffff0000", hasEnchantNum, maxEnchantNum)

            if Compat.Caps.HAS_ITEM_SOCKETS then
                local GetItemClassInfo = Compat.API.GetItemClassInfo
                text = text..string.format("    |cffffd200%s: |r|c%s%d|r / %d",
                GetItemClassInfo and GetItemClassInfo(3) or "", gemNum == socketNum and "ff00ff00" or "ffff0000", gemNum, socketNum)
            end

            text = text.."\n\n"
        end

        if numItemSets > 0 then
            text = text..format("|cffffd200%s:|r\n", LOOT_JOURNAL_ITEM_SETS)

            for id, num in pairs(itemSets) do
                local setName = Compat.API.GetItemSetInfo(id)
                -- 套装总件数只有正式服能查到 (C_LootJournal), 其余客户端只能显示已装备件数
                local maxNum = 0
                if Compat.Caps.HAS_ITEM_SET_TOTAL then
                    maxNum = #Compat.API.GetItemSetItems(id)
                end
                local color = "ffffffff"
                if itemSetsBonus[id] then
                    if itemSetsBonus[id][1] == 0 then
                        color = "ffff0000"
                    elseif itemSetsBonus[id][1] == itemSetsBonus[id][2] then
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

            for id, data in pairs(itemUnique) do
                local num = data[1]
                local setName = data[2]
                local maxNum = data[3]
                if setName then
                    text = text..format("    %s (%s)\n", setName, (maxNum and num.."/"..maxNum) or num)
                end
            end

            text = text.."\n"
        end

        self.InfoText:SetText(text)

        if Module:GetConfig(CONFIG_ITEM_STATS) then
            local def = Module.STAT_DEF
            -- 精通系数按专精取实时值或缓存(见 Flavors/Standard/Utils.lua),
            -- 战斗中实时值为 secret 时改用缓存; 观察其他玩家时按目标专精查缓存
            local masteryCoefficient, masteryCoefficientStale
            if Module.HAS_MASTERY_COEFFICIENT and Utils.GetMasteryCoefficient then
                masteryCoefficient, masteryCoefficientStale = Utils.GetMasteryCoefficient(self.unit)
            end
            local ctx = {
                level = level,
                masteryCoefficient = masteryCoefficient,
                masteryCoefficientStale = masteryCoefficientStale,
            }
            local text1, text2, text3 = BuildStatTexts(def, totalStats, primaryStat, ctx)

            self.ItemStatsText1:SetText(text1)
            self.ItemStatsText2:SetText(text2)
            -- 无限没有装等-属性换算曲线, 百分比整列隐藏
            self.ItemStatsText3:SetShown(def.percentColumn)
            self.ItemStatsText3:SetText(def.percentColumn and text3 or "")
            self.ItemStatsTips:Show()
        else
            self.ItemStatsText1:SetText()
            self.ItemStatsText2:SetText()
            self.ItemStatsText3:SetText()
            self.ItemStatsText3:SetShown(true)
            self.ItemStatsTips:Hide()
        end

        local height = 12
            + self.Title:GetStringHeight()
            + 10
            + self.SubTitle:GetStringHeight()
            + (self.slotNum * (Module:GetConfig(CONFIG_FONT_SIZE) + 2))
            + 10
            + self.InfoText:GetStringHeight()
            + self.ItemStatsText1:GetStringHeight()
            + 12

        self:SetHeight(height)
    end
end

function IIOEquipmentSummaryFrameMixin:RefreshItemLevelAndSpec(itemLevel, pvpItemLevel)
    local className, classFilename = UnitClass(self.unit)
    local classColor = Compat.API.GetClassColor and Compat.API.GetClassColor(classFilename)
    local hexColorMarkup = "|cffffffff"

    if classColor then
        hexColorMarkup = classColor:GenerateHexColorMarkup()
    end

    -- 专精: 各版本的取法不同, 分别在 Flavors/Standard/Utils.lua 与 Flavors/Camelot/Utils.lua 里实现
    local specName, specIcon
    if Utils.GetSpecNameAndIcon then
        specName, specIcon = Utils.GetSpecNameAndIcon(self.unit)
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
        IIOEquipmentSummaryPlayerFrame:Show()
        IIOEquipmentSummaryPlayerFrame:SetParent(SettingsPanel)
        IIOEquipmentSummaryPlayerFrame:SetPoint("TOPLEFT", SettingsPanel, "TOPRIGHT", 2, 0)
    elseif Module:GetConfig(CONFIG_INSPECT_ENABLE) and InspectFrame and InspectFrame:IsVisible() then
        IIOEquipmentSummaryInspectFrame:Show()

        if Module:GetConfig(CONFIG_PLAYER_ENABLE) then
            IIOEquipmentSummaryPlayerFrame:Show()
            IIOEquipmentSummaryPlayerFrame:SetParent(IIOEquipmentSummaryInspectFrame)
            IIOEquipmentSummaryPlayerFrame:SetPoint("TOPLEFT", IIOEquipmentSummaryInspectFrame, "TOPRIGHT", 2, 0)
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

function Module:AfterLogin()
    IIOEquipmentSummaryPlayerFrame:UpdateAppearance()
    IIOEquipmentSummaryPlayerFrame:SetUnit("player")
end

function Module:ADDON_LOADED(AddOnName)
    if AddOnName == "Blizzard_InspectUI" then
        IIOEquipmentSummaryInspectFrame:UpdateAppearance()

        Utils.HookInspectPaperDollUpdate(function ()
            if InspectFrame.unit then
                IIOEquipmentSummaryInspectFrame:SetUnit(InspectFrame.unit)
            end

            UpdateSummaryPoints()
        end)

        hooksecurefunc(InspectFrame, "Hide", function ()
            UpdateSummaryPoints()
        end)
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

-- 观察对象的天赋数据到达: 重算装备总览(专精靠天赋点数, 数据晚于装备到达)
function Module:INSPECT_READY(guid)
    local frame = Module.REFRESH_ON_INSPECT_READY and IIOEquipmentSummaryInspectFrame
    if frame and frame:IsShown() and frame.unit and UnitGUID(frame.unit) == guid then
        frame:Refresh()
    end
end
Module:RegisterEvent("INSPECT_READY")
