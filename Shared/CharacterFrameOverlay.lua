local ADDON_NAME, ItemInfoOverlay = ...

local Module = ItemInfoOverlay:NewModule("characterFrame")
local Utils = ItemInfoOverlay:GetModule("utils")
local Compat = ItemInfoOverlay.Compat
local L = ItemInfoOverlay.Locale

local CONFIG_ITEM_LEVEL = "itemLevel.enable"
local CONFIG_ITEM_LEVEL_FONT = "itemLevel.font"
local CONFIG_ITEM_LEVEL_FONT_SIZE = "itemLevel.fontSize"
local CONFIG_ITEM_LEVEL_POINT = "itemLevel.point"
local CONFIG_ITEM_LEVEL_ANCHOR_TO_ICON = "itemLevel.anchorToIcon"
local CONFIG_PVP_ITEM_LEVEL = "pvpItemLevel.enable"
local CONFIG_PVP_ITEM_LEVEL_FONT = "pvpItemLevel.font"
local CONFIG_PVP_ITEM_LEVEL_FONT_SIZE = "pvpItemLevel.fontSize"
local CONFIG_PVP_ITEM_LEVEL_POINT = "pvpItemLevel.point"
local CONFIG_PVP_ITEM_LEVEL_ANCHOR_TO_ICON = "pvpItemLevel.customAnchor"
local CONFIG_SOCKET = "socket.enable"
local CONFIG_SOCKET_ICON_SIZE = "socket.iconSize"
local CONFIG_SOCKET_DISPLAY_MAX_SOCKETS = "socket.displayMaxSockets"
local CONFIG_ENCHANT = "enchant.enable"
local CONFIG_ENCHANT_DISPLAY_MISSING = "enchant.displayMissing"
local CONFIG_ENCHANT_FONT = "enchant.font"
local CONFIG_ENCHANT_FONT_SIZE = "enchant.fontSize"
local CONFIG_DURABILITY = "durability.enable"
local CONFIG_DURABILITY_POINT = "durability.point"
local CONFIG_DURABILITY_FONT = "durability.font"
local CONFIG_DURABILITY_FONT_SIZE = "durability.fontSize"

local CHARACTER_PREFIX = "Character"
local INSPECT_PREFIX = "Inspect"
local SLOT_SUFFIX = "Slot"

local ENCHANT_PATTERN = ENCHANTED_TOOLTIP_LINE:gsub("%%s", "(.*)")
local ENCHANT_QUALITY_PATTERN = "(.*)|A:([^:|]+):[%d:]+|a"

local EQUIPMENT_SLOTS = {
    [1] = {id = 1, side = "LEFT", name = "Head"},
    [2] = {id = 2, side = "LEFT", name = "Neck"},
    [3] = {id = 3, side = "LEFT", name = "Shoulder"},
    [4] = {id = 4, side = "LEFT", name = "Shirt"},
    [5] = {id = 5, side = "LEFT", name = "Chest"},
    [6] = {id = 6, side = "RIGHT", name = "Waist"},
    [7] = {id = 7, side = "RIGHT", name = "Legs"},
    [8] = {id = 8, side = "RIGHT", name = "Feet"},
    [9] = {id = 9, side = "LEFT", name = "Wrist"},
    [10] = {id = 10, side = "RIGHT", name = "Hands"},
    [11] = {id = 11, side = "RIGHT", name = "Finger0"},
    [12] = {id = 12, side = "RIGHT", name = "Finger1"},
    [13] = {id = 13, side = "RIGHT", name = "Trinket0"},
    [14] = {id = 14, side = "RIGHT", name = "Trinket1"},
    [15] = {id = 15, side = "LEFT", name = "Back"},
    [16] = {id = 16, side = "RIGHT", name = "MainHand", offsetY = -8},
    [17] = {id = 17, side = "LEFT", name = "SecondaryHand", offsetY = -8},
    [19] = {id = 19, side = "LEFT", name = "Tabard"}
}

-- 版本差异由 Flavors/Standard/CharacterFrameOverlay.lua 与 Flavors/Camelot/CharacterFrameOverlay.lua 覆盖:
-- 槽位表可以直接增改条目, 其余能力用下面的开关.
Module.EQUIPMENT_SLOTS = EQUIPMENT_SLOTS

-- 远程/圣物栏位 (18号): 经典系客户端才有, 正式服没有.
-- 有这一栏时主手留在右侧, 远程接过副手原本的左侧位置, 副手改到图标下方居中
local rangedSlotID = Utils.GetRangedSlotID()
Module.HAS_RANGED_SLOT = rangedSlotID ~= nil
if rangedSlotID then
    EQUIPMENT_SLOTS[rangedSlotID] = {id = rangedSlotID, side = "LEFT", name = "Ranged", offsetY = -8}
    EQUIPMENT_SLOTS[17].below = true
end

-- PvP 物品等级 (只有正式服有)
Module.HAS_PVP_ITEM_LEVEL = false

-- 设置面板预览用的物品, 由版本文件填写 { id = ..., link = ... }
Module.PREVIEW_ITEMS = nil

local POINTS = {
    "TOPLEFT",
    "TOP",
    "TOPRIGHT",
    "LEFT",
    "CENTER",
    "RIGHT",
    "BOTTOMLEFT",
    "BOTTOM",
    "BOTTOMRIGHT"
}

local POINTS_PVP_ITEM_LEVEL_ANCHOR_TO_ITEMLEVEL = {
    {"TOPLEFT", "BOTTOMLEFT", -1},
    {"TOP", "BOTTOM", -1},
    {"TOPRIGHT", "BOTTOMRIGHT", -1},
    {"TOPLEFT", "BOTTOMLEFT", -1},
    {"TOP", "BOTTOM", -1},
    {"TOPRIGHT", "BOTTOMRIGHT", -1},
    {"BOTTOMLEFT", "TOPLEFT", 1},
    {"BOTTOM", "TOP", -1},
    {"BOTTOMRIGHT", "TOPRIGHT", -1},
}

local itemInfoOverlayPool = {}

--------------------
-- Mixin
--------------------
IIOCharacterFrameItemInfoOverlayMixin = {}

function IIOCharacterFrameItemInfoOverlayMixin:SetSide(isLeft)
    self.side = isLeft and "LEFT" or "RIGHT"

    -- 附魔星级: 堆叠在图标下方时统一贴在附魔文本右侧
    local qualityLeft = isLeft and not self.below
    self.EnchantQuality:ClearAllPoints()
    self.EnchantQuality:SetPoint(
        qualityLeft and "LEFT" or "RIGHT",
        self.Enchant,
        qualityLeft and "RIGHT" or "LEFT",
        qualityLeft and -4 or 4,
        0
    )

    -- 宝石插槽2
    self.GemSocket2:ClearAllPoints()
    self.GemSocket2:SetPoint(
        isLeft and "LEFT" or "RIGHT",
        self.GemSocket1,
        isLeft and "RIGHT" or "LEFT",
        0,
        0
    )
    -- 宝石插槽3
    self.GemSocket3:ClearAllPoints()
    self.GemSocket3:SetPoint(
        isLeft and "LEFT" or "RIGHT",
        self.GemSocket2,
        isLeft and "RIGHT" or "LEFT",
        0,
        0
    )
end

function IIOCharacterFrameItemInfoOverlayMixin:UpdateAppearance()
    -- 物品等级字体
    self.ItemLevel:SetFont(Module:GetConfig(CONFIG_ITEM_LEVEL_FONT), Module:GetConfig(CONFIG_ITEM_LEVEL_FONT_SIZE), "OUTLINE")
    if self.below then
        -- 内容显示在图标下方时, 装等锁定为"锚定到物品图标", 未指定锚点则用 TOP
        local point = POINTS[Module:GetConfig(CONFIG_ITEM_LEVEL_POINT)] or "TOP"
        self.ItemLevel:SetJustifyH("CENTER")
        self.ItemLevel:SetWidth(0)
        self.ItemLevel:ClearAllPoints()
        self.ItemLevel:SetPoint(
            point,
            self,
            point,
            Module:GetConfig("itemLevel.offsetX"),
            Module:GetConfig("itemLevel.offsetY")
        )
    elseif Module:GetConfig(CONFIG_ITEM_LEVEL) and not Module:GetConfig(CONFIG_ITEM_LEVEL_ANCHOR_TO_ICON) then
        -- 默认位置
        self.ItemLevel:SetJustifyH(self.side == "LEFT" and "LEFT" or "RIGHT")
        self.ItemLevel:SetWidth(Module:GetConfig(CONFIG_ITEM_LEVEL_FONT_SIZE) * 3)
        self.ItemLevel:ClearAllPoints()
        self.ItemLevel:SetPoint(
            self.side == "LEFT" and "LEFT"or "RIGHT",
            self,
            self.side == "LEFT" and "RIGHT" or "LEFT",
            (self.side == "LEFT" and 1 or -1) * (8 + Module:GetConfig("itemLevel.offsetX")),
            Module:GetConfig("itemLevel.offsetY")
        )
    else
        -- 显示在图标上
        self.ItemLevel:SetWidth(0)
        self.ItemLevel:ClearAllPoints()
        self.ItemLevel:SetPoint(
            POINTS[Module:GetConfig(CONFIG_ITEM_LEVEL_POINT)],
            self,
            POINTS[Module:GetConfig(CONFIG_ITEM_LEVEL_POINT)],
            (self.side == "LEFT" and 1 or -1) * (Module:GetConfig("itemLevel.offsetX")),
            Module:GetConfig("itemLevel.offsetY")
        )
    end

    -- PvP物品等级 (仅正式服有)
    if Module.HAS_PVP_ITEM_LEVEL then
        self.PvPItemLevel:SetFont(Module:GetConfig(CONFIG_PVP_ITEM_LEVEL_FONT), Module:GetConfig(CONFIG_PVP_ITEM_LEVEL_FONT_SIZE), "OUTLINE")
        if Module:GetConfig(CONFIG_PVP_ITEM_LEVEL_ANCHOR_TO_ICON) then
            -- 自定义锚点
            self.PvPItemLevel:ClearAllPoints()
            self.PvPItemLevel:SetPoint(
                POINTS[Module:GetConfig(CONFIG_PVP_ITEM_LEVEL_POINT)],
                self,
                POINTS[Module:GetConfig(CONFIG_PVP_ITEM_LEVEL_POINT)],
                (self.side == "LEFT" and 1 or -1) * (Module:GetConfig("pvpItemLevel.offsetX")),
                Module:GetConfig("pvpItemLevel.offsetY")
            )
        elseif Module:GetConfig(CONFIG_ITEM_LEVEL) and Module:GetConfig(CONFIG_ITEM_LEVEL_ANCHOR_TO_ICON) then
            -- 有物品等级且显示在图标上
            self.PvPItemLevel:ClearAllPoints()
            self.PvPItemLevel:SetPoint(
                POINTS_PVP_ITEM_LEVEL_ANCHOR_TO_ITEMLEVEL[Module:GetConfig(CONFIG_PVP_ITEM_LEVEL_POINT)][1],
                self.ItemLevel,
                POINTS_PVP_ITEM_LEVEL_ANCHOR_TO_ITEMLEVEL[Module:GetConfig(CONFIG_PVP_ITEM_LEVEL_POINT)][2],
                (self.side == "LEFT" and 1 or -1) * (Module:GetConfig("pvpItemLevel.offsetX")),
                POINTS_PVP_ITEM_LEVEL_ANCHOR_TO_ITEMLEVEL[Module:GetConfig(CONFIG_PVP_ITEM_LEVEL_POINT)][3] + Module:GetConfig("pvpItemLevel.offsetY")
            )
        else
            -- 默认锚点
            self.PvPItemLevel:ClearAllPoints()
            self.PvPItemLevel:SetPoint(
                "TOP",
                self,
                "TOP",
                (self.side == "LEFT" and 1 or -1) * (Module:GetConfig("pvpItemLevel.offsetX")),
                Module:GetConfig("pvpItemLevel.offsetY")
            )
        end
    end

    -- 附魔
    self.Enchant:SetFont(Module:GetConfig(CONFIG_ENCHANT_FONT), Module:GetConfig(CONFIG_ENCHANT_FONT_SIZE), "OUTLINE")
    self.Enchant:ClearAllPoints()
    if self.below then
        -- 附魔等内容仍然显示在图标下方
        self.Enchant:SetPoint("TOP", self, "BOTTOM", 0, -2)
    else
        self.Enchant:SetPoint(
            self.side == "LEFT" and "LEFT" or "RIGHT",
            self,
            self.side == "LEFT" and "RIGHT" or "LEFT",
            (self.side == "LEFT" and 1 or -1) * (8 + Module:GetConfig("enchant.offsetX")),
            0
        )
    end
    self.EnchantQuality:SetFont(Module:GetConfig(CONFIG_ENCHANT_FONT), Module:GetConfig(CONFIG_ENCHANT_FONT_SIZE), "OUTLINE")

    -- 宝石 (无限没有插槽)
    if Compat.Caps.HAS_ITEM_SOCKETS then
        self.GemSocket1:SetSize(Module:GetConfig(CONFIG_SOCKET_ICON_SIZE), Module:GetConfig(CONFIG_SOCKET_ICON_SIZE))
        self.GemSocket1.Quality:SetFont(Module:GetConfig(CONFIG_ENCHANT_FONT), Module:GetConfig(CONFIG_SOCKET_ICON_SIZE) - 2, "OUTLINE")
        self.GemSocket2:SetSize(Module:GetConfig(CONFIG_SOCKET_ICON_SIZE), Module:GetConfig(CONFIG_SOCKET_ICON_SIZE))
        self.GemSocket2.Quality:SetFont(Module:GetConfig(CONFIG_ENCHANT_FONT), Module:GetConfig(CONFIG_SOCKET_ICON_SIZE) - 2, "OUTLINE")
        self.GemSocket3:SetSize(Module:GetConfig(CONFIG_SOCKET_ICON_SIZE), Module:GetConfig(CONFIG_SOCKET_ICON_SIZE))
        self.GemSocket3.Quality:SetFont(Module:GetConfig(CONFIG_ENCHANT_FONT), Module:GetConfig(CONFIG_SOCKET_ICON_SIZE) - 2, "OUTLINE")
        if Module:GetConfig(CONFIG_ITEM_LEVEL) and not Module:GetConfig(CONFIG_ITEM_LEVEL_ANCHOR_TO_ICON) then
            -- 显示物品等级且不在图标上 (插槽移动给装等让位置)
            self.GemSocket1:ClearAllPoints()
            self.GemSocket1:SetPoint(
                self.side == "LEFT" and "LEFT" or "RIGHT",
                self.ItemLevel,
                self.side == "LEFT" and "RIGHT" or "LEFT",
                (self.side == "LEFT" and 1 or -1) * (-2 + Module:GetConfig("socket.offsetX")),
                0
            )
        else
            -- 默认位置
            self.GemSocket1:ClearAllPoints()
            self.GemSocket1:SetPoint(
                (self.side == "LEFT" and "LEFT") or "RIGHT",
                self,
                (self.side == "LEFT" and "RIGHT") or "LEFT",
                (self.side == "LEFT" and 1 or -1) * (9 + Module:GetConfig("socket.offsetX")),
                0
            )
        end
    end

    -- 耐久度
    self.Durability:SetFont(Module:GetConfig(CONFIG_DURABILITY_FONT), Module:GetConfig(CONFIG_DURABILITY_FONT_SIZE), "OUTLINE")
    self.Durability:ClearAllPoints()
    if self.below then
        -- 位置在 UpdateLines 里按"附魔是否存在"决定, 这里只定对齐方式
        self.Durability:SetJustifyH("CENTER")
    else
        self.Durability:SetPoint(
            POINTS[Module:GetConfig(CONFIG_DURABILITY_POINT)],
            self,
            POINTS[Module:GetConfig(CONFIG_DURABILITY_POINT)],
            (self.side == "LEFT" and 1 or -1) * Module:GetConfig("durability.offsetX"),
            Module:GetConfig("durability.offsetY")
        )
    end
    self.Durability:SetShown(Module:GetConfig(CONFIG_DURABILITY))

    self:Refresh()
end

-- 第一行显示的内容: 物品等级或宝石插槽 (无限没有插槽, 两者都可能为空)
local function GetFirstLineRegion(self)
    if not Module:GetConfig(CONFIG_ITEM_LEVEL_ANCHOR_TO_ICON) and self.ItemLevel:IsShown() then
        return self.ItemLevel
    end
    if Compat.Caps.HAS_ITEM_SOCKETS and self.GemSocket1:IsShown() then
        return self.GemSocket1
    end
end

function IIOCharacterFrameItemInfoOverlayMixin:UpdateLines()
    local firstLine = GetFirstLineRegion(self)
    local hasEnchant = self.Enchant:IsShown()

    if self.below then
        -- 装等锁在图标上, 图标下方只剩附魔(和耐久度), 竖向堆叠, 不参与左右移动
        if hasEnchant then
            self.Enchant:ClearAllPoints()
            self.Enchant:SetPoint("TOP", self, "BOTTOM", 0, -2)
        end

        if self.Durability:IsShown() then
            self.Durability:ClearAllPoints()
            if hasEnchant then
                self.Durability:SetPoint("TOP", self.Enchant, "BOTTOM", 0, -1)
            else
                self.Durability:SetPoint("TOP", self, "BOTTOM", 0, -2)
            end
        end
        return
    end

    local point, relativeTo, relativePoint, offsetX, offsetY

    if firstLine then
        point, relativeTo, relativePoint, offsetX, offsetY = firstLine:GetPointByName(self.side)

        local halfHeight
        if firstLine == self.ItemLevel then
            halfHeight = Module:GetConfig(CONFIG_ITEM_LEVEL_FONT_SIZE) / 2
        else
            halfHeight = Module:GetConfig(CONFIG_SOCKET_ICON_SIZE) / 2
        end

        if hasEnchant then
            -- 两行: 第一行上移, 附魔挪到下方
            firstLine:SetPoint(point, relativeTo, relativePoint, offsetX, halfHeight + 1 + (self.offsetY or 0))
        else
            firstLine:SetPoint(point, relativeTo, relativePoint, offsetX, self.offsetY or 0)
        end
    end

    point, relativeTo, relativePoint, offsetX, offsetY = self.Enchant:GetPointByName(self.side)
    if firstLine and hasEnchant then
        self.Enchant:SetPoint(point, relativeTo, relativePoint, offsetX, - (Module:GetConfig(CONFIG_ITEM_LEVEL_FONT_SIZE) / 2) - 1 + (self.offsetY or 0))
    else
        self.Enchant:SetPoint(point, relativeTo, relativePoint, offsetX, self.offsetY or 0)
    end
end

-- 插槽图标的悬停提示: 三种状态(已插宝石 / 空插槽 / 可打孔)共用一个 OnEnter,
-- 状态由 SetItemData 写进图标字段, 脚本本身只在创建时挂一次,
-- 避免每次刷新(每个物品 3 个孔位)都新建一对闭包
local function SocketIconOnEnter(self)
    if self.socketMaxSockets then
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOMRIGHT")
        GameTooltip:SetText(L["characterFrame.socket.displayMaxSockets.message"])

        if self.addSocketItemLink then
            IIOTooltip:SetOwner(GameTooltip, "ANCHOR_NONE")
            IIOTooltip:SetPoint("TOPLEFT", GameTooltip, "BOTTOMLEFT", 0, -2)
            IIOTooltip:SetHyperlink(self.addSocketItemLink)

            if self.addSocketItemSource then
                IIOTooltip:AddLine(" ")
                IIOTooltip:AddLine(L["characterFrame.socket.displayMaxSockets.itemSource."..self.addSocketItemSource])
            end

            IIOTooltip:Show()
        end
        GameTooltip:Show()
    elseif self.gemLink then
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetHyperlink(self.gemLink)
        GameTooltip:Show()
    elseif self.socketText then
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(self.socketText)
        GameTooltip:Show()
    end
end

local function SocketIconOnLeave()
    GameTooltip:Hide()
    if GameTooltip.shoppingTooltips and GameTooltip.shoppingTooltips[1] then
        GameTooltip.shoppingTooltips[1]:Hide()
    end
    IIOTooltip:Hide()
end

-- 创建浮层时挂一次; 之后刷新只改字段, 不再重建闭包
local function SetSocketIconScripts(socketIcon)
    socketIcon:SetScript("OnEnter", SocketIconOnEnter)
    socketIcon:SetScript("OnLeave", SocketIconOnLeave)
end

-- 把宝石图标落到孔位上 (宝石数据已就绪时调用)
-- 拿不到宝石数据时 (如无限) 按空插槽样式处理
local function ApplyGemIcon(socketIcon, itemLink, socketIndex, gemID)
    local GetItemGem = Compat.API.GetItemGem
    local gemLink = GetItemGem and select(2, GetItemGem(itemLink, socketIndex))
    local GetItemInfo = Compat.API.GetItemInfo
    local gemIcon = gemLink and GetItemInfo and select(10, GetItemInfo(gemLink))

    if not gemIcon then
        -- 当前版本没有宝石数据 (如无限), 保持空插槽样式
        socketIcon.gemLink = nil
        socketIcon:SetNormalTexture("Interface\\ItemSocketingFrame\\UI-EmptySocket-Prismatic")
        socketIcon:GetNormalTexture():SetVertexColor(1, 1, 1)
        socketIcon:SetAlpha(1)
        socketIcon:Show()
        socketIcon.Quality:Hide()
        return
    end

    local professionQuality
    local GetItemReagentQualityInfo = Compat.API.GetItemReagentQualityInfo
    if GetItemReagentQualityInfo then
        professionQuality = GetItemReagentQualityInfo(gemID)
    end

    socketIcon:SetNormalTexture(gemIcon)
    socketIcon:GetNormalTexture():SetVertexColor(1, 1, 1)
    socketIcon:SetAlpha(1)

    -- 悬停提示由 SocketIconOnEnter 统一处理, 这里只更新状态
    socketIcon.gemLink = gemLink

    if professionQuality then
        socketIcon.Quality:SetText("|A:"..professionQuality.icon..":16:16|a")
        socketIcon.Quality:Show()
    else
        socketIcon.Quality:Hide()
    end

    socketIcon:Show()
end

function IIOCharacterFrameItemInfoOverlayMixin:SetItemData(itemLevel, itemLink, tooltipInfo, pvpItemLevel)
    self.currentItemLink = itemLink

    local itemName, _, itemQuality, _, itemMinLevel, itemType, itemSubType,
    itemStackCount, itemEquipLoc, itemTexture, sellPrice, classID, subclassID, bindType,
    expacID, setID, isCraftingReagent = Compat.API.GetItemInfo(itemLink)

    local itemEnchant, itemEnchantQuality
    local itemGemSocketCount = 0
    local itemGemSockets = {}
    local itemGemSocketsText = {}
    if tooltipInfo then
        for i, line in pairs(tooltipInfo.lines) do
            local text = line.leftText

            if line.type == Enum.TooltipDataLineType.ItemEnchantmentPermanent then
                -- 附魔
                local enchant = string.match(text, ENCHANT_PATTERN)
                if enchant then
                    if string.find(enchant, "|A:") then
                        local enchantName, enchantQuality = string.match(enchant, ENCHANT_QUALITY_PATTERN)
                        if enchantName then
                            itemEnchant, itemEnchantQuality = enchantName, enchantQuality
                        else
                            -- 图标格式无法识别时去掉图标转义, 至少显示附魔名称
                            itemEnchant = enchant:gsub("|A:[^|]*|a", "")
                        end
                    else
                        itemEnchant = enchant
                    end

                    itemEnchant = itemEnchant:gsub(".+ %- ", ""):gsub("[ \\+]", "") -- 移除附魔前缀、空格
                end
            elseif line.type == Enum.TooltipDataLineType.GemSocket then
                -- 宝石
                itemGemSocketCount = itemGemSocketCount + 1
                if line.socketType then
                    itemGemSockets[itemGemSocketCount] = string.format("Interface\\ItemSocketingFrame\\UI-EmptySocket-%s", line.socketType)
                    itemGemSocketsText[itemGemSocketCount] = line.leftText
                end
            end
        end
    end

    if Module:GetConfig(CONFIG_ITEM_LEVEL) and itemLevel and Utils.ShouldDisplayItemLevel(itemEquipLoc) then
        self.ItemLevel:SetText(Utils.GetColoredItemLevelText(itemLevel, itemLink))
        self.ItemLevel:Show()
    else
        self.ItemLevel:Hide()
    end

    if Module.HAS_PVP_ITEM_LEVEL and Module:GetConfig(CONFIG_PVP_ITEM_LEVEL) then
        if not Module:GetConfig(CONFIG_ITEM_LEVEL) then
            if pvpItemLevel then
                self.PvPItemLevel:SetText(Utils.GetColoredItemLevelText(pvpItemLevel, itemLink, true))
            else
                self.PvPItemLevel:SetText(Utils.GetColoredItemLevelText(itemLevel, itemLink))
            end
            self.PvPItemLevel:Show()
        elseif pvpItemLevel and pvpItemLevel > itemLevel then
            self.PvPItemLevel:SetText(Utils.GetColoredItemLevelText("("..pvpItemLevel..")", itemLink, true))
            self.PvPItemLevel:Show()
        else
            self.PvPItemLevel:Hide()
        end
    else
        self.PvPItemLevel:Hide()
    end

    if Module:GetConfig(CONFIG_ENCHANT) and itemEnchant then
        self.Enchant:SetTextToFit(itemEnchant, "")
        self.Enchant:Show()

        if self.Enchant:GetUnboundedStringWidth() >= 80 then
            self.Enchant:SetWidth(80)
        end

        if itemEnchantQuality then
            self.EnchantQuality:SetText("|A:"..itemEnchantQuality..":20:20|a")
            self.EnchantQuality:Show()
        else
            self.EnchantQuality:Hide()
        end
    elseif Module:GetConfig(CONFIG_ENCHANT) and Module:GetConfig(CONFIG_ENCHANT_DISPLAY_MISSING) and Utils.ItemCanEnchant(itemLevel, itemEquipLoc) then
        self.Enchant:SetTextToFit("|cffff0000"..L["characterFrame.enchant.displayMissing.noenchant"].."|r")
        self.Enchant:Show()

        if self.Enchant:GetUnboundedStringWidth() >= 80 then
            self.Enchant:SetWidth(80)
        end

        self.EnchantQuality:Hide()
    else
        self.EnchantQuality:Hide()
        self.Enchant:Hide()
    end

    if Compat.Caps.HAS_ITEM_SOCKETS and Utils.ItemMaxSockets and Module:GetConfig(CONFIG_SOCKET) then
        local maxSocketsNum, addSocketItemInfo = Utils.ItemMaxSockets(itemLevel, itemLink, pvpItemLevel)

        -- 固定扫 3 个: 物品链接里只有 gemID1~gemID3 有效 (gemID4 客户端不使用),
        -- 一件装备最多 3 个孔, 界面上的 GemSocket1~3 也是固定三个
        local gemIDs = Utils.GetItemGemIDs(itemLink)
        for i = 1, 3 do
            if self["GemSocket"..i] then
                local socketIcon = self["GemSocket"..i]
                local gemID = gemIDs[i]

                -- 每次刷新先清掉上一个物品留下的悬停数据, 下面的分支只填自己需要的那项
                socketIcon.gemLink, socketIcon.socketText, socketIcon.addSocketItemLink, socketIcon.socketMaxSockets = nil, nil, nil, nil

                if gemID then
                    local IsItemDataCachedByID = Compat.API.IsItemDataCachedByID
                    if IsItemDataCachedByID and IsItemDataCachedByID(gemID) then
                        -- 宝石数据已就绪: 直接落图标, 不必为每个孔位创建 Item 与加载回调
                        ApplyGemIcon(socketIcon, itemLink, i, gemID)
                    else
                        -- 未载入: 贴个棱彩插槽上去
                        socketIcon:SetNormalTexture("Interface\\ItemSocketingFrame\\UI-EmptySocket-Prismatic")
                        socketIcon:GetNormalTexture():SetVertexColor(1, 1, 1)
                        socketIcon:SetAlpha(1)

                        -- 等待到宝石物品载入
                        local gemItem = Item:CreateFromItemID(gemID)
                        gemItem:ContinueOnItemLoad(function()
                            -- 浮层已切换到其他物品时, 丢弃过期的加载回调
                            if self.currentItemLink ~= itemLink then
                                return
                            end
                            if not IsItemDataCachedByID or not IsItemDataCachedByID(gemID) then
                                return
                            end

                            ApplyGemIcon(socketIcon, itemLink, i, gemID)
                        end)
                    end
                else
                    -- 没有宝石
                    if i <= itemGemSocketCount then
                        if itemGemSockets[i] then
                            socketIcon:SetNormalTexture(itemGemSockets[i])
                            socketIcon:GetNormalTexture():SetVertexColor(1, 1, 1)
                            socketIcon:SetAlpha(1)

                            -- 空插槽: 悬停显示插槽类型名称
                            socketIcon.socketText = itemGemSocketsText[i]

                            socketIcon:Show()
                            socketIcon.Quality:Hide()
                        else
                            socketIcon:Hide()
                            socketIcon.Quality:Hide()
                        end
                    elseif Module:GetConfig(CONFIG_SOCKET_DISPLAY_MAX_SOCKETS) and i <= maxSocketsNum then
                        if addSocketItemInfo then
                            local addSocketItemID = addSocketItemInfo[1]
                            socketIcon.addSocketItemSource = addSocketItemInfo[2]
                            local GetItemInfo = Compat.API.GetItemInfo
                            socketIcon.addSocketItemLink = GetItemInfo and GetItemInfo(addSocketItemID) or "[...]"

                            -- 加孔物品数据未载入时等它到达再补链接, 已载入则不必创建 Item
                            local IsItemDataCachedByID = Compat.API.IsItemDataCachedByID
                            if not (IsItemDataCachedByID and IsItemDataCachedByID(addSocketItemID)) then
                                local addSocketItem = Item:CreateFromItemID(addSocketItemID)
                                addSocketItem:ContinueOnItemLoad(function()
                                    local info = GetItemInfo and GetItemInfo(addSocketItemID)
                                    socketIcon.addSocketItemLink = info and select(2, info) or socketIcon.addSocketItemLink
                                end)
                            end
                        else
                            socketIcon.addSocketItemLink = nil
                        end

                        socketIcon:SetNormalTexture("Interface\\ItemSocketingFrame\\UI-EmptySocket-Prismatic")
                        socketIcon:GetNormalTexture():SetVertexColor(1,0, 0)
                        socketIcon:SetAlpha(0.75)

                        -- 可打孔(红色棱彩): 悬停显示说明与加孔物品的提示
                        socketIcon.socketMaxSockets = true

                        socketIcon:Show()
                        socketIcon.Quality:Hide()
                    else
                        socketIcon:Hide()
                        socketIcon.Quality:Hide()
                    end
                end
            end
        end
    else
        self.GemSocket1:Hide()
        self.GemSocket2:Hide()
        self.GemSocket3:Hide()
    end

    self:Show()
    self:UpdateLines()
end

function IIOCharacterFrameItemInfoOverlayMixin:SetItemFromLocation(itemLocation)
    self.itemLocation = itemLocation
    self.itemLink = nil
    self.unit = nil

    if itemLocation and itemLocation:IsValid() then
        local GetItemLink = Compat.API.GetItemLink
        local itemLink = GetItemLink and GetItemLink(itemLocation)

        -- 怀旧服没有 C_TooltipInfo, 拿不到提示数据时由下面走装等兜底
        local tooltipInfo
        local GetBagItemTooltipInfo = Compat.API.GetBagItemTooltipInfo
        local GetInventoryItemTooltipInfo = Compat.API.GetInventoryItemTooltipInfo
        local GetHyperlinkTooltipInfo = Compat.API.GetHyperlinkTooltipInfo
        if itemLocation:IsBagAndSlot() and GetBagItemTooltipInfo then
            tooltipInfo = GetBagItemTooltipInfo(itemLocation:GetBagAndSlot())
        elseif itemLocation:IsEquipmentSlot() and GetInventoryItemTooltipInfo then
            tooltipInfo = GetInventoryItemTooltipInfo("player", itemLocation:GetEquipmentSlot())
        elseif GetHyperlinkTooltipInfo and itemLink then
            tooltipInfo = GetHyperlinkTooltipInfo(itemLink)
        end

        local itemLevel, _, pvpItemLevel = Utils.GetItemLevelFromTooltipInfo(tooltipInfo)

        if not itemLevel then
            -- 提示里取不到装等时, 由物品数据兜底 (GetCurrentItemLevel 不可用会回落到 GetItemInfo)
            itemLevel = Utils.GetItemLevelFallback(itemLink, itemLocation)
        end

        self:SetItemData(itemLevel, itemLink, tooltipInfo, pvpItemLevel)
        Module:RefreshOnItemLoad(self, itemLink)

        return itemLevel, itemLink, tooltipInfo
    else
        self:Hide()
    end
end

function IIOCharacterFrameItemInfoOverlayMixin:SetItemFromLink(itemLink)
    if itemLink then
        self.itemLocation = nil
        self.itemLink = itemLink
        self.unit = nil

        local GetHyperlinkTooltipInfo = Compat.API.GetHyperlinkTooltipInfo
        local tooltipInfo = GetHyperlinkTooltipInfo and GetHyperlinkTooltipInfo(itemLink)

        local itemLevel, _, pvpItemLevel = Utils.GetItemLevelFromTooltipInfo(tooltipInfo)

        if not itemLevel then
            itemLevel = Utils.GetItemLevelFallback(itemLink)
        end

        self:SetItemData(itemLevel, itemLink, tooltipInfo, pvpItemLevel)
        Module:RefreshOnItemLoad(self, itemLink)

        return itemLevel, itemLink, tooltipInfo
    else
        self:Hide()
    end
end

function IIOCharacterFrameItemInfoOverlayMixin:SetItemFromUnitInventory(unit, slotID)
    self.itemLocation = nil
    self.itemLink = nil
    self.unit = unit
    self.slot = slotID

    local itemLink = GetInventoryItemLink(unit, slotID)

    if itemLink then
        local GetInventoryItemTooltipInfo = Compat.API.GetInventoryItemTooltipInfo
        local tooltipInfo = GetInventoryItemTooltipInfo and GetInventoryItemTooltipInfo(unit, slotID)

        local itemLevel, _, pvpItemLevel = Utils.GetItemLevelFromTooltipInfo(tooltipInfo)

        if not itemLevel then
            local GetDetailedItemLevelInfo = Compat.API.GetDetailedItemLevelInfo
            itemLevel = GetDetailedItemLevelInfo and GetDetailedItemLevelInfo(itemLink)
        end

        self:SetItemData(itemLevel, itemLink, tooltipInfo, pvpItemLevel)
        Module:RefreshOnItemLoad(self, itemLink)

        return itemLevel, itemLink, tooltipInfo
    else
        self:Hide()
    end
end

function IIOCharacterFrameItemInfoOverlayMixin:UpdateDurability()
    if self.itemLocation and self.itemLocation:IsEquipmentSlot() then
        local current, maximum = GetInventoryItemDurability(self.itemLocation:GetEquipmentSlot())
        if current and maximum then
            local percent = current / maximum * 100
            if percent > 50 then
                self.Durability:SetText(format("|cff00ff00%d%%|r", current / maximum * 100))
            elseif percent > 20 then
                self.Durability:SetText(format("|cffffff00%d%%|r", current / maximum * 100))
            else
                self.Durability:SetText(format("|cffff0000%d%%|r", current / maximum * 100))
            end
        else
            self.Durability:SetText()
        end
    end
end

function IIOCharacterFrameItemInfoOverlayMixin:Clear()
    self.itemLocation = nil
    self.itemLink = nil
    self.unit = nil
    self.loadingLink = nil
    self.currentItemLink = nil
    self:Hide()
end

function IIOCharacterFrameItemInfoOverlayMixin:Refresh()
    if self.itemLocation then
        self:SetItemFromLocation(self.itemLocation)
    elseif self.itemLink then
        self:SetItemFromLink(self.itemLink)
    elseif self.unit and self.slot then
        self:SetItemFromUnitInventory(self.unit, self.slot)
    else
        self:Hide()
    end
end

IIOCharacterFrameItemInfoOverlaySettingPreviewMixin = {}

-- 预览物品: 由版本文件提供 (正式服的示例装备 / 无限的经典装备), 图标与品质都由物品数据决定
function IIOCharacterFrameItemInfoOverlaySettingPreviewMixin:OnLoad()
    local preview = Module.PREVIEW_ITEMS
    if not preview then
        return
    end

    local buttons = { self.itemButton1, self.itemButton2 }
    local slots = { 1, 6 }

    for i, button in ipairs(buttons) do
        local overlay = Module:CreateItemInfoOverlay(button, slots[i])
        overlay.Durability:SetText("|cff00ff00100%|r")
        Utils.SetPreviewItemFromLink(overlay, button, preview.link, preview.id)
    end
end

--------------------
-- 创建浮层
--------------------

function Module:CreateItemInfoOverlay(frame, slot)
    if not frame then
        return nil
    end

    frame.ItemInfoOverlay = CreateFrame("Frame", nil, frame, "IIOCharacterFrameItemInfoOverlayTemplate")

    local overlay = frame.ItemInfoOverlay

    tinsert(itemInfoOverlayPool, overlay)

    if slot then
        overlay.slot = slot
        overlay.side = EQUIPMENT_SLOTS[slot].side
        overlay.offsetY = EQUIPMENT_SLOTS[slot].offsetY
        overlay.below = EQUIPMENT_SLOTS[slot].below
        overlay:SetAllPoints(frame)
        if overlay.below then
            -- 图标下方的内容会伸到面板边框范围内, 面板边缘的装饰层级比栏位按钮高,
            -- 这里抬高一层, 避免文字被边框压住 (若某些客户端仍被遮, 调大这个偏移)
            overlay:SetFrameLevel(frame:GetFrameLevel() + 6)
        end

        overlay:SetSide(EQUIPMENT_SLOTS[slot].side == "LEFT")
        overlay:UpdateAppearance()

        -- 插槽图标的悬停脚本只挂一次, 之后刷新只改 gemLink / socketText / addSocketItemLink
        for i = 1, 3 do
            local socketIcon = overlay["GemSocket"..i]
            if socketIcon then
                SetSocketIconScripts(socketIcon)
            end
        end
    end

    return overlay
end

-- 物品数据未缓存时(如刚观察到的玩家), 请求加载并在加载完成后刷新一次
function Module:RefreshOnItemLoad(overlay, itemLink)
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
    if not itemID or itemID <= 0 or overlay.loadingLink == itemLink then
        return
    end
    overlay.loadingLink = itemLink

    RequestLoadItemDataByID(itemID)
    local item = Item:CreateFromItemLink(itemLink)
    item:ContinueOnItemLoad(function()
        if overlay.loadingLink ~= itemLink then
            return
        end
        overlay.loadingLink = nil
        if GetItemInfo and GetItemInfo(itemLink) then
            overlay:Refresh()
        end
    end)
end

local function GetItemInfoOverlayFromSlotID(slotID, isInspect)
    if slotID and EQUIPMENT_SLOTS[slotID] then
        local button
        if isInspect then
            if InspectFrame then
                button = _G[INSPECT_PREFIX..EQUIPMENT_SLOTS[slotID].name..SLOT_SUFFIX]
            end
        else
            button = _G[CHARACTER_PREFIX..EQUIPMENT_SLOTS[slotID].name..SLOT_SUFFIX]
        end

        -- 部分客户端缺少某些栏位按钮(例如无限的观察界面没有远程栏)
        return button and button.ItemInfoOverlay
    end
end

function Module:UpdateAllAppearance()
    Utils.InvalidateItemCaches()    -- 颜色设置变化后, 使装等文本缓存失效
    for _, overlay in ipairs(itemInfoOverlayPool) do
        overlay:UpdateAppearance()
    end
end

function Module:UpdateAllInspectSlot ()
    if InspectFrame and InspectFrame.unit then
        for slotID, _ in pairs(EQUIPMENT_SLOTS) do
            local overlay = GetItemInfoOverlayFromSlotID(slotID, true)
            if overlay then
                overlay:SetItemFromUnitInventory(InspectFrame.unit, slotID)
            end
        end
    end
end

function Module:UpdateAllCharacterSlot()
    for slotID, _ in pairs(EQUIPMENT_SLOTS) do
        local overlay = GetItemInfoOverlayFromSlotID(slotID)
        if overlay then
            overlay:SetItemFromLocation(ItemLocation:CreateFromEquipmentSlot(slotID))
        end
    end
end

function Module:UpdateAllCharacterSlotDurability()
    for slotID, _ in pairs(EQUIPMENT_SLOTS) do
        local overlay = GetItemInfoOverlayFromSlotID(slotID)
        if overlay then
            overlay:UpdateDurability()
        end
    end
end

function Module:UpdateItemLocation(itemLocation)
    if itemLocation and itemLocation:IsValid() and itemLocation:IsEquipmentSlot() then
        local slotID = itemLocation:GetEquipmentSlot()
        local overlay = GetItemInfoOverlayFromSlotID(slotID)
        if overlay then
            overlay:SetItemFromLocation(itemLocation)
        end
    end
end

--------------------
-- 暴雪函数安全钩子
--------------------

hooksecurefunc(CharacterFrame, "Show", function(self)
    Module:UpdateAllCharacterSlot()
    Module:UpdateAllCharacterSlotDurability()
end)

--------------------
-- 事件处理
--------------------

local isLoaded = false

function Module:AfterLogin()
    for slotID, _ in pairs(EQUIPMENT_SLOTS) do
        Module:CreateItemInfoOverlay(_G[CHARACTER_PREFIX..EQUIPMENT_SLOTS[slotID].name..SLOT_SUFFIX], slotID)
    end
    isLoaded = true
end

function Module:ADDON_LOADED(AddOnName)
    if AddOnName == "Blizzard_InspectUI" then
        -- 观察界面载入
        for slotID, _ in pairs(EQUIPMENT_SLOTS) do
            local overlay = Module:CreateItemInfoOverlay(_G[INSPECT_PREFIX..EQUIPMENT_SLOTS[slotID].name..SLOT_SUFFIX], slotID)
            if overlay then
                function overlay:GetUnit()
                    return InspectFrame.unit
                end
            end
        end

        InspectModelFrame.ItemLevelOverlay = InspectModelFrame:CreateFontString(nil, "OVERLAY", "GameTooltipText")

        InspectModelFrame.ItemLevelOverlay:SetFont(Module:GetConfig(CONFIG_ITEM_LEVEL_FONT), Module:GetConfig(CONFIG_ITEM_LEVEL_FONT_SIZE), "OUTLINE")
        InspectModelFrame.ItemLevelOverlay:SetShadowOffset(1, -1)

        InspectModelFrame.ItemLevelOverlay:SetPoint("BOTTOM", InspectModelFrame, "BOTTOM", 0, 20)

        Utils.HookInspectPaperDollUpdate(function ()
            if not InspectFrame.unit then
                return
            end

            local itemLevel = Utils.GetUnitAverageItemLevel(InspectFrame.unit)
            if itemLevel then
                InspectModelFrame.ItemLevelOverlay:SetText(STAT_AVERAGE_ITEM_LEVEL..": "..math.floor(itemLevel))
            end
            Module:UpdateAllInspectSlot()
        end)
    end
end
Module:RegisterEvent("ADDON_LOADED")

-- 短时间内连续触发的事件(换装/物品栏/插槽)合并为一次延迟刷新,
-- 避免每次事件都同步全量计算18个栏位造成卡顿
local characterUpdateTimer
local function ScheduleCharacterSlotUpdate()
    if characterUpdateTimer then
        return
    end
    characterUpdateTimer = Compat.API.NewTimer(0.05, function()
        characterUpdateTimer = nil
        if isLoaded and CharacterFrame:IsShown() then
            Module:UpdateAllCharacterSlot()
        end
    end)
end

-- 插槽更新: 更新所有栏位
function Module:SOCKET_INFO_UPDATE()
    ScheduleCharacterSlotUpdate()
end
Module:RegisterEvent("SOCKET_INFO_UPDATE")

-- 耐久度更新
function Module:UPDATE_INVENTORY_DURABILITY()
    if isLoaded and CharacterFrame:IsShown() then
        self:UpdateAllCharacterSlotDurability()
    end
end
Module:RegisterEvent("UPDATE_INVENTORY_DURABILITY")

-- 装备变更: 更新所有栏位
function Module:PLAYER_EQUIPMENT_CHANGED()
    ScheduleCharacterSlotUpdate()
end
Module:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")

-- 玩家物品栏更新: 更新所有栏位
function Module:UNIT_INVENTORY_CHANGED(unit)
    if unit == "player" then
        ScheduleCharacterSlotUpdate()
    end
end
Module:RegisterEvent("UNIT_INVENTORY_CHANGED")
