local ADDON_NAME, ItemInfoOverlay = ...

local Module = ItemInfoOverlay:NewModule("equipmentSummary")
local Utils = ItemInfoOverlay:GetModule("utils")
local L = ItemInfoOverlay.Locale

-- 角色名: 无限的角色名带后缀(区服/账号), 需要完整显示; 正式服保持原有名称
local function GetDisplayUnitName(unit)
    if ItemInfoOverlay.IsForever then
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
local ITEM_LEVEL_AND_SPEC_WITH_PVP_FORMAT = "|cffffd200"..ITEM_LEVEL:gsub("%%d", "%%.1f").."|r %s%s%s|r\n|cffffd200"..ITEM_UPGRADE_PVP_ITEM_LEVEL_STAT_FORMAT:gsub("%%d", "%%.1f").."|r\n "
local ITEM_SET_BONUS_PATTERN = ITEM_SET_BONUS:gsub("%%s", "(.+)")
local ITEM_SET_BONUS_GRAY_PATTERN = ITEM_SET_BONUS_GRAY:gsub("%(%%d%)", "%%(%%d+%%)"):gsub("%%s", "(.+)")

-- 属性统计的显示口径: 每个版本一套行定义, 值从 totalStats(采集自鼠标提示) 里取
-- key       采集键 (Utils 的 COLLECT_KEYS 里必须有它, 否则读到的恒为 0)
-- primary   true 表示动态取 primaryStat (正式服单主属性)
-- color     数值颜色
-- optional  true 表示数值为 0 时整行省略
-- pct       百分比列的格式 (仅 mainline 用; 无限没有装等换算曲线, 整列隐藏)
-- pctColor  百分比颜色, 达到递减阈值时改为黄色
local STAT_PERCENT_FORMAT = {
    default = function(bonus)
        return format("%.1f%%", bonus)
    end,
    -- 精通按专精系数显示
    mastery = function(bonus, ctx)
        if ctx.masteryCoefficient then
            return format("%.1f%% (x%.2f)", bonus, ctx.masteryCoefficient)
        end
        return format("%.1f%%", bonus)
    end,
    -- 全能分成增伤/减伤两半
    versatility = function(bonus)
        return format("%.1f%%|cff7f7f7f/|r%.1f%%", bonus, bonus / 2)
    end,
}

local STAT_ROW_DEFS = {
    mainline = {
        percentColumn = true,
        rows = {
            { primary = true, color = "ffffffff", fallback = L["equipmentSummary.mainStat"] },
            { key = "ITEM_MOD_STAMINA_SHORT", color = "ffffffff" },
            { key = "ITEM_MOD_CRIT_RATING_SHORT", color = "ff00ff00", pct = "default" },
            { key = "ITEM_MOD_HASTE_RATING_SHORT", color = "ff00ff00", pct = "default" },
            { key = "ITEM_MOD_MASTERY_RATING_SHORT", color = "ff00ff00", pct = "mastery" },
            { key = "ITEM_MOD_VERSATILITY", color = "ff00ff00", pct = "versatility" },
            { key = "ITEM_MOD_CR_SPEED_SHORT", color = "ff007fff", optional = true, pct = "default", pctColor = "ff007fff" },
            { key = "ITEM_MOD_CR_LIFESTEAL_SHORT", color = "ff007fff", optional = true, pct = "default", pctColor = "ff007fff" },
            { key = "ITEM_MOD_CR_AVOIDANCE_SHORT", color = "ff007fff", optional = true, pct = "default", pctColor = "ff007fff" },
        },
    },
    -- 无限: 力/敏/智各司其职, 不合成"主属性"一行; 无精通/全能/装等百分比换算
    forever = {
        percentColumn = false,
        rows = {
            { key = "ITEM_MOD_STRENGTH_SHORT", color = "ffffffff", optional = true },
            { key = "ITEM_MOD_AGILITY_SHORT", color = "ffffffff", optional = true },
            { key = "ITEM_MOD_INTELLECT_SHORT", color = "ffffffff", optional = true },
            { key = "ITEM_MOD_STAMINA_SHORT", color = "ffffffff" },
            { key = "ITEM_MOD_SPIRIT_SHORT", color = "ffffffff", optional = true },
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
    },
}

local function GetStatRowDef()
    return ItemInfoOverlay.IsForever and STAT_ROW_DEFS.forever or STAT_ROW_DEFS.mainline
end

-- 三列(标签/数值/百分比)必须逐行同步生成: 三个 FontString 是底部对齐的,
-- 行数一致才能对得上, 所以没有百分比的行走空行
local function BuildStatTexts(def, totalStats, primaryStat, ctx)
    local labels = { format("|cffffd200%s:|r", L["equipmentSummary.equipmentStats"]) }
    local values = { "" }
    local percents = { "" }

    for _, row in ipairs(def.rows) do
        local key = row.primary and primaryStat or row.key
        local label = row.primary and (primaryStat and _G[primaryStat] or row.fallback) or (key and _G[key])
        if label then
            local value = totalStats[key] or 0
            if not row.optional or value > 0 then
                labels[#labels + 1] = "    "..label..": "
                values[#values + 1] = format("|c%s%d|r", row.color or "ffffffff", value)

                local percentText = ""
                if row.pct and def.percentColumn then
                    local bonus, bonus2 = Utils.CalculateStatsRatings(key, value, ctx.level)
                    if bonus then
                        local color = (bonus2 and "ffffff00") or row.pctColor or "ff00ff00"
                        percentText = format(" |c%s%s|r", color, STAT_PERCENT_FORMAT[row.pct](bonus, ctx))
                    end
                end
                percents[#percents + 1] = percentText
            end
        end
    end

    return table.concat(labels, "\n"), table.concat(values, "\n"), table.concat(percents, "\n")
end

local ITEM_UPGRADE_WIDTH_TEXT = {
    [1] = L["color.itemLevel.itemUpgrade.myth"].." 6/6",
    [2] = L["color.itemLevel.itemUpgrade.myth"],
    [3] = "6/6",
}

local STAT_ICONS_STYLE = {
    ["Armory"] = {
        { type = "texture", r = 224/255, g =  28/255, b =  28/255, texture = "Interface\\AddOns\\ItemInfoOverlay\\Media\\icon\\stats_Armory\\crit.png", border = true },
        { type = "texture", r =  14/255, g = 213/255, b = 155/255, texture = "Interface\\AddOns\\ItemInfoOverlay\\Media\\icon\\stats_Armory\\haste.png", border = true },
        { type = "texture", r = 146/255, g =  86/255, b = 255/255, texture = "Interface\\AddOns\\ItemInfoOverlay\\Media\\icon\\stats_Armory\\mastery.png", border = true },
        { type = "texture", r = 191/255, g = 191/255, b = 191/255, texture = "Interface\\AddOns\\ItemInfoOverlay\\Media\\icon\\stats_Armory\\versatility.png", border = true }
    },
    ["GearStatSummary"] = {
        { type = "text", r = 255/255, g = 104/255, b =  63/255, text = "爆", style = "", border = true },
        { type = "text", r = 252/255, g = 255/255, b =  23/255, text = "急", style = "", border = true },
        { type = "text", r = 198/255, g =  23/255, b = 255/255, text = "精", style = "", border = true },
        { type = "text", r =  23/255, g =  83/255, b = 191/255, text = "全", style = "", border = true }
    },
    ["GearStatSummaryNoBorder"] = {
        { type = "text", r = 255/255, g = 104/255, b =  63/255, text = "爆", style = "OUTLINE", border = false },
        { type = "text", r = 252/255, g = 255/255, b =  23/255, text = "急", style = "OUTLINE", border = false },
        { type = "text", r = 198/255, g =  23/255, b = 255/255, text = "精", style = "OUTLINE", border = false },
        { type = "text", r =  23/255, g =  83/255, b = 191/255, text = "全", style = "OUTLINE", border = false }
    },
    ["GearStatSummaryEn"] = {
        { type = "text", r = 255/255, g = 104/255, b =  63/255, text = "C", style = "", border = true },
        { type = "text", r = 252/255, g = 255/255, b =  23/255, text = "H", style = "", border = true },
        { type = "text", r = 198/255, g =  23/255, b = 255/255, text = "M", style = "", border = true },
        { type = "text", r =  23/255, g =  83/255, b = 191/255, text = "V", style = "", border = true }
    },
    ["GearStatSummaryEnNoBorder"] = {
        { type = "text", r = 255/255, g = 104/255, b =  63/255, text = "C", style = "OUTLINE", border = false },
        { type = "text", r = 252/255, g = 255/255, b =  23/255, text = "H", style = "OUTLINE", border = false },
        { type = "text", r = 198/255, g =  23/255, b = 255/255, text = "M", style = "OUTLINE", border = false },
        { type = "text", r =  23/255, g =  83/255, b = 191/255, text = "V", style = "OUTLINE", border = false }
    },
}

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

-- 经典系客户端(如无限)有远程/圣物栏位(18号), 名称按职业区分
local RANGED_SLOT_ID = 18
local HAS_RANGED_SLOT = not ItemInfoOverlay.IsMainlineClient and GetInventorySlotInfo("RANGEDSLOT") ~= nil
if HAS_RANGED_SLOT then
    EQUIPMENT_SLOTS[#EQUIPMENT_SLOTS + 1] = { slotId = RANGED_SLOT_ID, name = RANGEDSLOT, ranged = true }
end

-- 使用圣物(圣契/图腾/神像)的职业由客户端判断
local function GetRangedSlotName(unit)
    -- 优先按栏位里的物品判断
    local link = GetInventoryItemLink(unit, RANGED_SLOT_ID)
    if link then
        local itemEquipLoc = select(9, C_Item.GetItemInfo(link))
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

    local iconStyle = STAT_ICONS_STYLE[Module:GetConfig(CONFIG_STAT_ICON_STYLE)]

    self.CritIcon:SetSize(Module:GetConfig(CONFIG_FONT_SIZE), Module:GetConfig(CONFIG_FONT_SIZE))
    self.CritIcon.Backdrop:SetVertexColor(iconStyle[1].r, iconStyle[1].g, iconStyle[1].b, 1)
    if iconStyle[1].border then
        self.CritIcon.Backdrop:Show()
        self.CritIcon.Text:SetPoint("CENTER", self.CritIcon, "CENTER", Module:GetConfig(CONFIG_STAT_ICON_TEXT_OFFSET_X), Module:GetConfig(CONFIG_STAT_ICON_TEXT_OFFSET_Y))
    else
        self.CritIcon.Backdrop:Hide()
        self.CritIcon.Text:SetPoint("CENTER", self.CritIcon, "CENTER", 0, 0)
    end
    if iconStyle[1].type == "texture" then
        self.CritIcon.Icon:SetTexture(iconStyle[1].texture)
        self.CritIcon.Icon:Show()
        self.CritIcon.Text:Hide()
    elseif iconStyle[1].type == "text" then
        self.CritIcon.Icon:Hide()
        self.CritIcon.Text:SetFont(Module:GetConfig(CONFIG_FONT), Module:GetConfig(CONFIG_FONT_SIZE) - 1, iconStyle[1].style)
        self.CritIcon.Text:SetText(iconStyle[1].text)
        self.CritIcon.Text:SetTextColor(iconStyle[1].r, iconStyle[1].g, iconStyle[1].b)
        self.CritIcon.Text:Show()
    end

    self.HasteIcon:SetSize(Module:GetConfig(CONFIG_FONT_SIZE), Module:GetConfig(CONFIG_FONT_SIZE))
    self.HasteIcon.Backdrop:SetVertexColor(iconStyle[2].r, iconStyle[2].g, iconStyle[2].b, 1)
    if iconStyle[2].border then
        self.HasteIcon.Backdrop:Show()
        self.HasteIcon.Text:SetPoint("CENTER", self.HasteIcon, "CENTER", Module:GetConfig(CONFIG_STAT_ICON_TEXT_OFFSET_X), Module:GetConfig(CONFIG_STAT_ICON_TEXT_OFFSET_Y))
    else
        self.HasteIcon.Backdrop:Hide()
        self.HasteIcon.Text:SetPoint("CENTER", self.HasteIcon, "CENTER", 0, 0)
    end
    if iconStyle[2].type == "texture" then
        self.HasteIcon.Icon:SetTexture(iconStyle[2].texture)
        self.HasteIcon.Icon:Show()
        self.HasteIcon.Text:Hide()
    elseif iconStyle[2].type == "text" then
        self.HasteIcon.Icon:Hide()
        self.HasteIcon.Text:SetFont(Module:GetConfig(CONFIG_FONT), Module:GetConfig(CONFIG_FONT_SIZE) - 1, iconStyle[2].style)
        self.HasteIcon.Text:SetText(iconStyle[2].text)
        self.HasteIcon.Text:SetTextColor(iconStyle[2].r, iconStyle[2].g, iconStyle[2].b)
        self.HasteIcon.Text:Show()
    end

    self.MasteryIcon:SetSize(Module:GetConfig(CONFIG_FONT_SIZE), Module:GetConfig(CONFIG_FONT_SIZE))
    self.MasteryIcon.Backdrop:SetVertexColor(iconStyle[3].r, iconStyle[3].g, iconStyle[3].b, 1)
    if iconStyle[3].border then
        self.MasteryIcon.Backdrop:Show()
        self.MasteryIcon.Text:SetPoint("CENTER", self.MasteryIcon, "CENTER", Module:GetConfig(CONFIG_STAT_ICON_TEXT_OFFSET_X), Module:GetConfig(CONFIG_STAT_ICON_TEXT_OFFSET_Y))
    else
        self.MasteryIcon.Backdrop:Hide()
        self.MasteryIcon.Text:SetPoint("CENTER", self.MasteryIcon, "CENTER", 0, 0)
    end
    if iconStyle[3].type == "texture" then
        self.MasteryIcon.Icon:SetTexture(iconStyle[3].texture)
        self.MasteryIcon.Icon:Show()
        self.MasteryIcon.Text:Hide()
    elseif iconStyle[3].type == "text" then
        self.MasteryIcon.Icon:Hide()
        self.MasteryIcon.Text:SetFont(Module:GetConfig(CONFIG_FONT), Module:GetConfig(CONFIG_FONT_SIZE) - 1, iconStyle[3].style)
        self.MasteryIcon.Text:SetText(iconStyle[3].text)
        self.MasteryIcon.Text:SetTextColor(iconStyle[3].r, iconStyle[3].g, iconStyle[3].b)
        self.MasteryIcon.Text:Show()
    end

    self.VersatilityIcon:SetSize(Module:GetConfig(CONFIG_FONT_SIZE), Module:GetConfig(CONFIG_FONT_SIZE))
    self.VersatilityIcon.Backdrop:SetVertexColor(iconStyle[4].r, iconStyle[4].g, iconStyle[4].b, 1)
    if iconStyle[4].border then
        self.VersatilityIcon.Backdrop:Show()
        self.VersatilityIcon.Text:SetPoint("CENTER", self.VersatilityIcon, "CENTER", Module:GetConfig(CONFIG_STAT_ICON_TEXT_OFFSET_X), Module:GetConfig(CONFIG_STAT_ICON_TEXT_OFFSET_Y))
    else
        self.VersatilityIcon.Backdrop:Hide()
        self.VersatilityIcon.Text:SetPoint("CENTER", self.VersatilityIcon, "CENTER", 0, 0)
    end
    if iconStyle[4].type == "texture" then
        self.VersatilityIcon.Icon:SetTexture(iconStyle[4].texture)
        self.VersatilityIcon.Icon:Show()
        self.VersatilityIcon.Text:Hide()
    elseif iconStyle[4].type == "text" then
        self.VersatilityIcon.Icon:Hide()
        self.VersatilityIcon.Text:SetFont(Module:GetConfig(CONFIG_FONT), Module:GetConfig(CONFIG_FONT_SIZE) - 1, iconStyle[4].style)
        self.VersatilityIcon.Text:SetText(iconStyle[4].text)
        self.VersatilityIcon.Text:SetTextColor(iconStyle[4].r, iconStyle[4].g, iconStyle[4].b)
        self.VersatilityIcon.Text:Show()
    end

    self:SetHeight(Module:GetConfig(CONFIG_FONT_SIZE))

    if Module:GetConfig(CONFIG_SLOT_NAME) then
        self.CritIcon:SetPoint("LEFT", self.SlotName, "RIGHT", 2, 0)

        self.SlotName:SetSize(Module:GetConfig(CONFIG_FONT_SIZE) * 3, Module:GetConfig(CONFIG_FONT_SIZE))
        self.SlotName:Show()
    else
        self.CritIcon:SetPoint("LEFT", self)
        self.SlotName:Hide()
    end

    if Module:GetConfig(CONFIG_STAT_ICON) then
        self.ItemLevel:SetPoint("LEFT", self.VersatilityIcon, "RIGHT", 8, 0)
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

    if ItemInfoOverlay.IsMainlineClient and Module:GetConfig(CONFIG_ITEM_UPGRADE_TRACK) then
        if itemUpgradeWidth == 0 then
            local temp = self.ItemUpgrade:GetText()
            if Module:GetConfig(CONFIG_ITEM_UPGRADE_TRACK_REMOVE_BRACKETS) then
                self.ItemUpgrade:SetText(ITEM_UPGRADE_WIDTH_TEXT[Module:GetConfig(CONFIG_ITEM_UPGRADE_TRACK_STYLE)])
            else
                self.ItemUpgrade:SetText("["..ITEM_UPGRADE_WIDTH_TEXT[Module:GetConfig(CONFIG_ITEM_UPGRADE_TRACK_STYLE)].."]")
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

        itemLevel = itemLevel or Utils.GetItemLevelFromTooltipInfo(C_TooltipInfo.GetInventoryItem(unit, slot))

        if itemLevel and Module:GetConfig(CONFIG_ITEM_LEVEL_COLOR) then
            itemLevel = Utils.GetColoredItemLevelText(itemLevel, itemLink)
        end

        -- 从API获取属性, 而非鼠标提示, 避免绿字分布被附魔/宝石污染
        local stats = C_Item.GetItemStats(itemLink)
        if Module:GetConfig(CONFIG_STAT_ICON) and stats then
            self:ToggleStats(
                stats.ITEM_MOD_CRIT_RATING_SHORT and stats.ITEM_MOD_CRIT_RATING_SHORT > 0,
                stats.ITEM_MOD_HASTE_RATING_SHORT and stats.ITEM_MOD_HASTE_RATING_SHORT > 0,
                stats.ITEM_MOD_MASTERY_RATING_SHORT and stats.ITEM_MOD_MASTERY_RATING_SHORT > 0,
                stats.ITEM_MOD_VERSATILITY and stats.ITEM_MOD_VERSATILITY > 0
            )
        else
            self:ToggleStats()
        end

        self.ItemLevel:SetText(itemLevel)

        if ItemInfoOverlay.IsMainlineClient and Module:GetConfig(CONFIG_ITEM_UPGRADE_TRACK) then
            local itemUpgradeInfo = C_Item.GetItemUpgradeInfo(itemLink)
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


function IIOEquipmentSummaryEntryMixin:ToggleStats(crit, haste, mastery, versatility)
    if crit then
        self.CritIcon:Show()
    else
        self.CritIcon:Hide()
    end

    if haste then
        self.HasteIcon:Show()
    else
        self.HasteIcon:Hide()
    end

    if mastery then
        self.MasteryIcon:Show()
    else
        self.MasteryIcon:Hide()
    end

    if versatility then
        self.VersatilityIcon:Show()
    else
        self.VersatilityIcon:Hide()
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

function IIOEquipmentSummaryFrameMixin:OnLoad()
    BackdropTemplateMixin.OnBackdropLoaded(self)

    self.slots = {}
    self.slotNum = 0

    local lastRegion = self.SubTitle
    for i, slot in ipairs(EQUIPMENT_SLOTS) do
        local slotId = slot.slotId

        if not self.slots[slotId] then
            self.slots[slotId] = CreateFrame("Frame", nil, self, "IIOEquipmentSummaryEntryTemplate")
        end

        self.slots[slotId]:SetPoint("TOPLEFT", lastRegion, "BOTTOMLEFT", 0, -2)
        self.slots[slotId]:SetPoint("TOPRIGHT", lastRegion, "BOTTOMRIGHT", 0, -2)
        self.slots[slotId]:Show()

        self.slots[slotId].slotName = slot.name
        self.slots[slotId].SlotName.Text:SetText(slot.name)

        self.slotNum = self.slotNum + 1
        lastRegion = self.slots[slotId]
    end

    self.InfoText:SetPoint("TOPLEFT", lastRegion, "BOTTOMLEFT", 0, -10)
    self.InfoText:SetPoint("TOPRIGHT", lastRegion, "BOTTOMRIGHT", 0, -10)

    self.ItemStatsTips:SetScript("OnEnter", function (button)
        GameTooltip:SetOwner(button, "ANCHOR_RIGHT")
        GameTooltip:SetText(L["equipmentSummary.itemStats.tips.title"])
        GameTooltip:AddLine(L["equipmentSummary.itemStats.tips.line1"], 1, 1, 1)
        if self.level then
            GameTooltip:AddLine(" ")
            local critRating = Utils.GetCombatStatsRatings("ITEM_MOD_CRIT_RATING_SHORT", self.level)
            local hasteRating = Utils.GetCombatStatsRatings("ITEM_MOD_HASTE_RATING_SHORT", self.level)
            local masteryRating = Utils.GetCombatStatsRatings("ITEM_MOD_MASTERY_RATING_SHORT", self.level)
            local versRating = Utils.GetCombatStatsRatings("ITEM_MOD_VERSATILITY", self.level)

            local speedRating = Utils.GetCombatStatsRatings("ITEM_MOD_CR_SPEED_SHORT", self.level)
            local lifestealRating = Utils.GetCombatStatsRatings("ITEM_MOD_CR_LIFESTEAL_SHORT", self.level)
            local avoidRating = Utils.GetCombatStatsRatings("ITEM_MOD_CR_AVOIDANCE_SHORT", self.level)

            GameTooltip:AddLine(format(L["equipmentSummary.itemStats.tips.line2"], self.level))
            GameTooltip:AddDoubleLine(ITEM_MOD_CRIT_RATING_SHORT..": ", (critRating and format("%d", critRating + 0.5)) or L["equipmentSummary.itemStats.tips.unknown"], nil, nil, nil, 1, 1, 1)
            GameTooltip:AddDoubleLine(ITEM_MOD_HASTE_RATING_SHORT..": ", (hasteRating and format("%d", hasteRating + 0.5)) or L["equipmentSummary.itemStats.tips.unknown"], nil, nil, nil, 1, 1, 1)
            GameTooltip:AddDoubleLine(ITEM_MOD_MASTERY_RATING_SHORT..": ", (masteryRating and format("%d", masteryRating + 0.5)) or L["equipmentSummary.itemStats.tips.unknown"], nil, nil, nil, 1, 1, 1)
            GameTooltip:AddDoubleLine(ITEM_MOD_VERSATILITY..": ", (versRating and format("%d", versRating + 0.5)) or L["equipmentSummary.itemStats.tips.unknown"], nil, nil, nil, 1, 1, 1)
            GameTooltip:AddLine(" ")
            GameTooltip:AddDoubleLine(ITEM_MOD_CR_SPEED_SHORT..": ", (speedRating and format("%d", speedRating + 0.5)) or L["equipmentSummary.itemStats.tips.unknown"], nil, nil, nil, 1, 1, 1)
            GameTooltip:AddDoubleLine(ITEM_MOD_CR_LIFESTEAL_SHORT..": ", (lifestealRating and format("%d", lifestealRating + 0.5)) or L["equipmentSummary.itemStats.tips.unknown"], nil, nil, nil, 1, 1, 1)
            GameTooltip:AddDoubleLine(ITEM_MOD_CR_AVOIDANCE_SHORT..": ", (avoidRating and format("%d", avoidRating + 0.5)) or L["equipmentSummary.itemStats.tips.unknown"], nil, nil, nil, 1, 1, 1)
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

    local width = 12                                                                                        -- 左侧边距
            + (Module:GetConfig(CONFIG_SLOT_NAME) and (Module:GetConfig(CONFIG_FONT_SIZE) * 3) or 0)        -- 槽位名称宽度
            + ((Module:GetConfig(CONFIG_SLOT_NAME) and Module:GetConfig(CONFIG_STAT_ICON)) and 2 or 0)      -- 槽位名称与属性图标间距
            + (Module:GetConfig(CONFIG_STAT_ICON) and (Module:GetConfig(CONFIG_FONT_SIZE) * 4 + 3) or 0)    -- 属性图标宽度
            + ((Module:GetConfig(CONFIG_SLOT_NAME) or Module:GetConfig(CONFIG_STAT_ICON)) and 8 or 0)       -- 槽位名称/属性图标与物品等级间距
            + itemLevelWidth + 8 + itemLinkWidth                                                            -- 物品等级和物品名称宽度
            + (ItemInfoOverlay.IsMainlineClient and Module:GetConfig(CONFIG_ITEM_UPGRADE_TRACK) and itemUpgradeWidth + 8 or 0) -- 物品升级宽度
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
    if not itemLink or C_Item.GetItemInfo(itemLink) then
        return
    end

    local itemID = C_Item.GetItemIDForItemInfo(itemLink)
    if not itemID or itemID <= 0 then
        return
    end

    frame.loadingLinks = frame.loadingLinks or {}
    if frame.loadingLinks[itemLink] then
        return
    end
    frame.loadingLinks[itemLink] = true

    C_Item.RequestLoadItemDataByID(itemID)
    local item = Item:CreateFromItemLink(itemLink)
    item:ContinueOnItemLoad(function()
        frame.loadingLinks[itemLink] = nil
        if C_Item.GetItemInfo(itemLink) then
            frame:Refresh()
        end
    end)
end

function IIOEquipmentSummaryFrameMixin:Refresh()
    if not self:IsShown() then return end
    if self.unit then
        local name = GetDisplayUnitName(self.unit)
        local level = UnitLevel(self.unit)
        self.level = level
        local className, classFilename = UnitClass(self.unit)
        local classColor = C_ClassColor.GetClassColor(classFilename)

        if classColor then
            self:SetBackdropBorderColor(classColor:GetRGBA())
            self.Title:SetTextColor(classColor:GetRGB())
        end

        self.Title:SetText(name)

        -- 远程/圣物栏的名称按角色区分, 空栏位时会作为占位文字显示在物品名称处
        if HAS_RANGED_SLOT and self.slots[RANGED_SLOT_ID] then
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

        local totalItemLevel, totalPvpItemLevel = 0, 0
        local hasEnchantNum, maxEnchantNum = 0, 0
        local gemNum, socketNum = 0, 0

        for i, entry in pairs(self.slots) do
            local link = GetInventoryItemLink(self.unit, i)

            if link then
                RefreshOnItemLoad(self, link)

                local itemName, _, itemQuality, _, itemMinLevel, itemType, itemSubType, 
                itemStackCount, itemEquipLoc, itemTexture, sellPrice, classID, subclassID, bindType,
                expacID, setID, isCraftingReagent = C_Item.GetItemInfo(link)

                local tooltipInfo = C_TooltipInfo.GetInventoryItem(self.unit, i)
                local itemLevel, currentItemLevel, pvpItemLevel = Utils.GetItemLevelFromTooltipInfo(tooltipInfo)

                if not itemLevel then
                    itemLevel = C_Item.GetDetailedItemLevelInfo(link)
                end

                if itemLevel then
                    totalItemLevel = totalItemLevel + itemLevel
                    totalPvpItemLevel = totalPvpItemLevel + (pvpItemLevel or itemLevel)
                end

                -- 从鼠标提示中获取物品属性, 以获得正确的主属性及附魔、宝石提供的属性
                -- C_Item.GetItemStats(link)
                local stats, pstat = Utils.GetItemStatsFromTooltipInfo(tooltipInfo)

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

                -- 宝石检查
                for j = 1, 3 do
                    local gemID = C_Item.GetItemGemID(link, j)

                    if gemID then
                        gemNum = gemNum + 1

                        -- 如果有未加载的宝石，则在加载后刷新
                        local gemItem = Item:CreateFromItemID(gemID)

                        if not gemItem:IsItemDataCached() then
                            gemItem:ContinueOnItemLoad(function()
                                self:Refresh()
                            end)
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

                if ItemInfoOverlay.IsMainlineClient and Module:GetConfig(CONFIG_ITEM_LEVEL_STYLE) == 2 then
                    -- 使用PvP物品等级
                    entry:SetItemFromUnitInventory(self.unit, i, link, pvpItemLevel or itemLevel)
                elseif ItemInfoOverlay.IsMainlineClient and Module:GetConfig(CONFIG_ITEM_LEVEL_STYLE) == 1 and currentItemLevel == pvpItemLevel then
                    -- 随PvP状态动态调整
                    entry:SetItemFromUnitInventory(self.unit, i, link, pvpItemLevel or itemLevel)
                else
                    entry:SetItemFromUnitInventory(self.unit, i, link, itemLevel)
                end

            else
                if i == 16 or i == 17 then
                    link = GetInventoryItemLink(self.unit, i== 17 and 16 or 17)
                    if link then
                        RefreshOnItemLoad(self, link)

                        local loc = select(9, C_Item.GetItemInfo(link))
                        if loc == "INVTYPE_2HWEAPON" or loc == "INVTYPE_RANGED" or loc == "INVTYPE_RANGEDRIGHT" then
                            local itemLevel, _, pvpItemLevel = Utils.GetItemLevelFromTooltipInfo(C_TooltipInfo.GetInventoryItem(self.unit, i == 17 and 16 or 17))

                            if itemLevel then
                                totalItemLevel = totalItemLevel + itemLevel
                                totalPvpItemLevel = totalPvpItemLevel + (pvpItemLevel or itemLevel)
                            end
                        end
                    end
                end
                entry:Clear()
            end
        end

        self:RefreshItemLevelAndSpec(totalItemLevel / #EQUIPMENT_SLOTS, totalPvpItemLevel / #EQUIPMENT_SLOTS)

        local text = ""

        if Module:GetConfig(CONFIG_ENCHANT_AND_SOCKETS) then
            text = text..string.format("|cffffd200%s: |r|c%s%d|r / %d",
            -- 附魔: 物品类别 8 的名称在无限客户端是 "Generic (OBSOLETE)", 改用全局字符串 ENCHANTS
            ENCHANTS, hasEnchantNum == maxEnchantNum and "ff00ff00" or "ffff0000", hasEnchantNum, maxEnchantNum)

            if ItemInfoOverlay.HasItemSockets then
                text = text..string.format("    |cffffd200%s: |r|c%s%d|r / %d",
                C_Item.GetItemClassInfo(3), gemNum == socketNum and "ff00ff00" or "ffff0000", gemNum, socketNum)
            end

            text = text.."\n\n"
        end

        if numItemSets > 0 then
            text = text..format("|cffffd200%s:|r\n", LOOT_JOURNAL_ITEM_SETS)

            for id, num in pairs(itemSets) do
                local setName = C_Item.GetItemSetInfo(id)
                local maxNum = #C_LootJournal.GetItemSetItems(id)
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
                    text = text..format("    %s (|c%s%d|r/%d)\n", setName, color, num, maxNum)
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
            local def = GetStatRowDef()
            local ctx = {
                level = level,
                masteryCoefficient = (ItemInfoOverlay.IsMainlineClient and self.unit == "player" and select(2, GetMasteryEffect())) or nil,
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
    else

    end
end

function IIOEquipmentSummaryFrameMixin:RefreshItemLevelAndSpec(itemLevel, pvpItemLevel)
    local className, classFilename = UnitClass(self.unit)
    local classColor = C_ClassColor.GetClassColor(classFilename)
    local hexColorMarkup = "|cfffffff"

    if classColor then
        hexColorMarkup = classColor:GenerateHexColorMarkup()
    end

    -- 专精: 各版本的取法不同, 分别在 Mainline/Utils.lua 与 Forever/Utils.lua 里实现
    local specName, specIcon
    if Utils.GetSpecNameAndIcon then
        specName, specIcon = Utils.GetSpecNameAndIcon(self.unit)
    end

    if pvpItemLevel and pvpItemLevel > itemLevel then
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

local function UpdateSummaryPoints()
    local characterRelative = CharacterFrame
    if CCS_TOAST then
        characterRelative = CharacterFrameBg
    end

    local anchorFrame, anchorPoint = characterRelative, "TOPRIGHT"
    if ItemInfoOverlay.IsForever and not CCS_TOAST then
        local tabs = GetSideTabs(characterRelative)
        if tabs then
            anchorFrame, anchorPoint = tabs, "TOPRIGHT"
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
            IIOEquipmentSummaryInspectFrame:SetPoint("TOPLEFT", anchorFrame, anchorPoint, 2, 0)
        else
            IIOEquipmentSummaryInspectFrame:SetParent(InspectFrame)

            -- 观察面板同样有竖排标签栏, 锚在面板右上角会被挡住
            local inspectTabs = ItemInfoOverlay.IsForever and GetSideTabs(InspectFrame)
            if inspectTabs then
                IIOEquipmentSummaryInspectFrame:SetPoint("TOPLEFT", inspectTabs, "TOPRIGHT", 2, 0)
            else
                IIOEquipmentSummaryInspectFrame:SetPoint("TOPLEFT", InspectFrame, "TOPRIGHT", 2, 0)
            end
        end
    elseif Module:GetConfig(CONFIG_PLAYER_ENABLE) and PaperDollFrame:IsVisible() then
        IIOEquipmentSummaryInspectFrame:Hide()
        IIOEquipmentSummaryPlayerFrame:Show()

        IIOEquipmentSummaryPlayerFrame:SetParent(PaperDollFrame)
        IIOEquipmentSummaryPlayerFrame:SetPoint("TOPLEFT", anchorFrame, anchorPoint, 2, 0)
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
    refreshTimer = C_Timer.NewTimer(0.05, function()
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
    local frame = ItemInfoOverlay.IsForever and IIOEquipmentSummaryInspectFrame
    if frame and frame:IsShown() and frame.unit and UnitGUID(frame.unit) == guid then
        frame:Refresh()
    end
end
Module:RegisterEvent("INSPECT_READY")
