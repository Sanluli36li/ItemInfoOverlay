local ADDON_NAME, ItemInfoOverlay = ...

local Module = ItemInfoOverlay:NewModule("itemInfoOverlay")
local Compat = ItemInfoOverlay.Compat
local Utils = ItemInfoOverlay:GetModule("utils")
local L = ItemInfoOverlay.Locale
local SharedMedia = LibStub("LibSharedMedia-3.0")
local issecretvalue = issecretvalue or function() return false end

local CONFIG_ITEM_LEVEL = "itemLevel.enable"
local CONFIG_ITEM_LEVEL_POINT = "itemLevel.point"
local CONFIG_ITEM_LEVEL_FONT = "itemLevel.font"
local CONFIG_ITEM_LEVEL_FONT_SIZE = "itemLevel.fontSize"
local CONFIG_ITEM_LEVEL_OFFSET_X = "itemLevel.offsetX"
local CONFIG_ITEM_LEVEL_OFFSET_Y = "itemLevel.offsetY"
local CONFIG_ITEM_TYPE = "itemType.enable"
local CONFIG_ITEM_TYPE_POINT = "itemType.point"
local CONFIG_ITEM_TYPE_FONT = "itemType.font"
local CONFIG_ITEM_TYPE_FONT_SIZE = "itemType.fontSize"
local CONFIG_ITEM_TYPE_OFFSET_X = "itemType.offsetX"
local CONFIG_ITEM_TYPE_OFFSET_Y = "itemType.offsetY"
local CONFIG_EXTRA_INFO = "extraInfo.enable"
local CONFIG_EXTRA_INFO_ANCHOR_TO_ICON = "extraInfo.customAnchor"
local CONFIG_EXTRA_INFO_POINT = "extraInfo.point"
local CONFIG_EXTRA_INFO_FONT = "extraInfo.font"
local CONFIG_EXTRA_INFO_FONT_SIZE = "extraInfo.fontSize"
local CONFIG_EXTRA_INFO_BONDING_TYPE = "extraInfo.bondingType"
local CONFIG_EXTRA_INFO_PVP_ITEM_LEVEL = "extraInfo.pvpItemLevel"
local CONFIG_EXTRA_INFO_OFFSET_X = "extraInfo.offsetX"
local CONFIG_EXTRA_INFO_OFFSET_Y = "extraInfo.offsetY"

local pool = CreateFramePool("Frame", UIParent, "IIOItemInfoOverlayTemplate")

-- 渲染版本号: 外观/颜色/学会配方等变化时递增, 使各浮层的"同链接跳过"失效
local renderVersion = 0

-- 判断按钮是否属于某个界面: 逐层向上比对父框体 (最多 4 层, 覆盖模板嵌套)
-- 掉落拾取窗口等界面没有自己的更新钩子可挂, 只能靠按钮的归属来区分
local function IsButtonInFrame(button, frame)
    if not frame or not button or not button.GetParent then
        return false
    end

    local parent = button:GetParent()
    for _ = 1, 4 do
        if not parent then
            return false
        end
        if parent == frame then
            return true
        end
        parent = parent.GetParent and parent:GetParent() or nil
    end

    return false
end

local POINTS = Utils.POINTS

local POINTS_JUSTIFY_H = {
    "LEFT",
    "CENTER",
    "RIGHT",
    "LEFT",
    "CENTER",
    "RIGHT",
    "LEFT",
    "CENTER",
    "RIGHT"
}

local POINTS_BONDING_TYPE_ANCHOR_TO_ITEMLEVEL = {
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

--------------------
-- Mixin
--------------------
IIOItemInfoOverlayMixin = {}

function IIOItemInfoOverlayMixin:UpdateAppearance()
    self.ItemLevel:SetFont(Module:GetConfig(CONFIG_ITEM_LEVEL_FONT), Module:GetConfig(CONFIG_ITEM_LEVEL_FONT_SIZE), "OUTLINE")
    self.ItemLevel:ClearAllPoints()
    self.ItemLevel:SetPoint(
        POINTS[Module:GetConfig(CONFIG_ITEM_LEVEL_POINT)],
        self,
        POINTS[Module:GetConfig(CONFIG_ITEM_LEVEL_POINT)],
        Module:GetConfig(CONFIG_ITEM_LEVEL_OFFSET_X),
        Module:GetConfig(CONFIG_ITEM_LEVEL_OFFSET_Y)
    )

    self.ItemType:SetFont(Module:GetConfig(CONFIG_ITEM_TYPE_FONT), Module:GetConfig(CONFIG_ITEM_TYPE_FONT_SIZE), "OUTLINE")
    self.ItemType:SetJustifyH(POINTS_JUSTIFY_H[Module:GetConfig(CONFIG_ITEM_TYPE_POINT)])
    self.ItemType:ClearAllPoints()
    self.ItemType:SetPoint(
        POINTS[Module:GetConfig(CONFIG_ITEM_TYPE_POINT)],
        self,
        POINTS[Module:GetConfig(CONFIG_ITEM_TYPE_POINT)],
        Module:GetConfig(CONFIG_ITEM_TYPE_OFFSET_X),
        Module:GetConfig(CONFIG_ITEM_TYPE_OFFSET_Y)
    )

    self.BondingType:SetFont(Module:GetConfig(CONFIG_EXTRA_INFO_FONT), Module:GetConfig(CONFIG_EXTRA_INFO_FONT_SIZE), "OUTLINE")
    if Module:GetConfig(CONFIG_EXTRA_INFO_ANCHOR_TO_ICON) then
        self.BondingType:ClearAllPoints()
        self.BondingType:SetPoint(
            POINTS[Module:GetConfig(CONFIG_EXTRA_INFO_POINT)],
            self,
            POINTS[Module:GetConfig(CONFIG_EXTRA_INFO_POINT)],
            Module:GetConfig(CONFIG_EXTRA_INFO_OFFSET_X),
            Module:GetConfig(CONFIG_EXTRA_INFO_OFFSET_Y)
        )
    else
        self.BondingType:ClearAllPoints()
        self.BondingType:SetPoint(
            POINTS_BONDING_TYPE_ANCHOR_TO_ITEMLEVEL[Module:GetConfig(CONFIG_ITEM_LEVEL_POINT)][1],
            self.ItemLevel,
            POINTS_BONDING_TYPE_ANCHOR_TO_ITEMLEVEL[Module:GetConfig(CONFIG_ITEM_LEVEL_POINT)][2],
            Module:GetConfig(CONFIG_EXTRA_INFO_OFFSET_X),
            POINTS_BONDING_TYPE_ANCHOR_TO_ITEMLEVEL[Module:GetConfig(CONFIG_ITEM_LEVEL_POINT)][3] + Module:GetConfig(CONFIG_EXTRA_INFO_OFFSET_Y)
        )
    end


    -- 由于数量庞大, 并且很多按钮在显示时会更新一次, 所以仅刷新显示中的图标, 防止修改设置时的卡顿
    if self.alwaysRefresh or self:IsVisible() then
        self:Refresh()
    end
end

-- 掷骰链接和物品提示可能分批到达。每个来源只排一个定时器, 回收或换物品后旧回调失效。
local RETRY_DELAYS = { 0.1, 0.2, 0.4, 0.8 }
local function ScheduleOverlayRetry(overlay, field, refresh)
    local retry = overlay[field] or { attempt = 0 }
    overlay[field] = retry
    local delay = RETRY_DELAYS[retry.attempt + 1]
    if retry.pending or not delay or not Compat.API.After then
        return
    end

    retry.attempt = retry.attempt + 1
    retry.pending = true
    Compat.API.After(delay, function()
        if overlay[field] == retry then
            retry.pending = false
            refresh(overlay)
        end
    end)
end

local function RetryTooltip(overlay)
    overlay.renderedVersion = nil
    if not overlay:IsVisible() then
        overlay.tooltipRetry = nil
    elseif overlay.itemLocation then
        overlay:SetItemFromLocation(overlay.itemLocation, true)
    else
        overlay:Refresh()
    end
end

function IIOItemInfoOverlayMixin:SetItemData(itemLink, tooltipInfo, itemLevel, pvpItemLevel, tooltipExpected)
    local itemLevelText
    local itemTypeText
    local itemBondingText
    local dataReady = false   -- 物品数据是否已完整载入
    local isCosmetic
    local isRecipe

    local type, metaData, id, name = Utils.GetLinkTypeAndID(itemLink)

    -- 史诗钥石判定: 怀旧服没有 C_Item.IsItemKeystoneByID, 只有同名全局别名 (由 Compat 统一解析)
    local IsKeystoneByID = Compat.API.IsItemKeystoneByID

    if type == "item" then
        local itemName, _, itemQuality, _, _, itemType, itemSubType,
        itemStackCount, itemEquipLoc, itemTexture, sellPrice, classID, subclassID, bindType,
        expacID, setID, isCraftingReagent = Compat.API.GetItemInfo(itemLink)

        dataReady = itemName ~= nil
        -- 装饰品标记: 怀旧服没有 C_Item.IsCosmeticItem, 退回全局别名 (可能有也可能没有)
        local IsCosmeticItem = Compat.API.IsCosmeticItem
        isCosmetic = IsCosmeticItem and IsCosmeticItem(itemLink)

        local bonding, spellKnown
        if tooltipInfo and tooltipInfo.type == Enum.TooltipDataType.Item and tooltipInfo.lines then
            for _, line in ipairs(tooltipInfo.lines) do
                if line.type == Enum.TooltipDataLineType.ItemBinding then
                    -- 物品绑定类型
                    bonding = line.bonding
                elseif line.type == Enum.TooltipDataLineType.UsageRequirement
                    and line.requirementType == Enum.TooltipDataUsageRequirementType.NotAlreadyKnown then
                    -- 已经学会
                    spellKnown = true
                end
            end
        end

        -- 绑定类型归一: 提示数据里是枚举, 没有 C_TooltipInfo 的客户端(熊猫人/经典旧世)退回物品数据
        local bondingKind = Utils.GetItemBindingKind(bonding, bindType, itemQuality)

        if classID == Enum.ItemClass.Weapon or classID == Enum.ItemClass.Armor or classID == Enum.ItemClass.Profession then
            if itemLevel and Utils.ShouldDisplayItemLevel(itemEquipLoc) then
                itemLevelText = Utils.GetColoredItemLevelText(itemLevel, itemLink, nil, tooltipInfo)
            end
            -- 装备部位
            if classID == Enum.ItemClass.Armor then
                -- 护甲
                if subclassID == Enum.ItemArmorSubclass.Shield then
                    -- 护甲->盾牌: 盾牌
                    itemTypeText = itemSubType
                else
                    -- 其他: 护甲类型和装备栏位
                    if Utils.IsPreferredArmorType(classID, subclassID, itemEquipLoc) then
                        itemTypeText = _G[itemEquipLoc]
                    else
                        -- 非偏好护甲类型: 显示红色
                        itemTypeText = "|cffff0000".._G[itemEquipLoc].."|r"
                    end
                end
            else
                itemTypeText = itemSubType
            end
        elseif Enum.ItemReagentSubclass and classID == Enum.ItemClass.Reagent and subclassID == Enum.ItemReagentSubclass.ContextToken then
            -- 珍玩 套装兑换物(以及暗影国度的武器兑换物)
            itemLevelText = Utils.GetColoredItemLevelText(itemLevel, itemLink)
        elseif classID == Enum.ItemClass.Recipe then
            -- 配方
            isRecipe = true
            if itemStackCount == 1 then
                itemTypeText = itemSubType
            end
        elseif Utils.GetToyInfoCached(id) then
            -- 玩具 (走缓存, 避免对每个物品都调用玩具箱API)
            if Utils.PlayerHasToyCached(id) then
                itemTypeText = "|cff00ff00"..TOY.."|r"
            else
                itemTypeText = TOY
            end
        elseif classID == Enum.ItemClass.Miscellaneous then
            local miscSubclass = Enum.ItemMiscellaneousSubclass
            if miscSubclass and subclassID == miscSubclass.Junk and itemQuality >= Enum.ItemQuality.Epic and itemLevel and itemLevel > 1 and itemStackCount == 1 then
                -- 史诗品质垃圾 且只能堆叠一个 且物品等级大于1: 大概率是套装兑换物 显示装等
                itemLevelText = Utils.GetColoredItemLevelText(itemLevel, itemLink)
            elseif miscSubclass and subclassID == miscSubclass.CompanionPet then
                -- 战斗宠物
                itemTypeText = PET
            elseif miscSubclass and subclassID == miscSubclass.Mount then
                -- 坐骑
                itemTypeText = itemSubType
            end
        elseif IsKeystoneByID and IsKeystoneByID(id) then
            -- 史诗钥石 (偶尔有物品形式的：比如队友拾取的)
            local itemID, mapID, level, affix1, affix2, affix3, affix4 = strsplit(":", metaData)
            local r, g, b = 1, 1, 1

            local GetKeystoneLevelRarityColor = Compat.API.GetKeystoneLevelRarityColor
            if ItemInfoOverlay:GetConfig("color.itemLevel")  == 1 then
                r, g, b = Utils.GetRGBAFromHexColor(ItemInfoOverlay:GetConfig("color.itemLevel.custom"))
            elseif ItemInfoOverlay:GetConfig("color.itemLevel")  == 2 and GetKeystoneLevelRarityColor then
                r, g, b = GetKeystoneLevelRarityColor(level):GetRGB()
            end

            itemLevelText = format("|cff%02x%02x%02x+%d|r", r * 255, g * 255, b * 255, level)
        end

        if bondingKind == "account" then
            itemBondingText = "|cff00ccff"..L["itemInfoOverlay.bonding.btw"].."|r"
        elseif bondingKind == "equip" and classID ~= Enum.ItemClass.Recipe then
            itemBondingText = "|cffffffff"..L["itemInfoOverlay.bonding.boe"] .."|r"
        elseif bondingKind == "wue" then
            itemBondingText = "|cff00ccff"..L["itemInfoOverlay.bonding.wue"] .."|r"
        end

        if itemTypeText then
            if spellKnown then
                -- 已经学会
                itemTypeText = "|cff00ff00"..itemTypeText.."|r"
            elseif isCosmetic then
                -- 装饰品
                itemTypeText = "|cffff80ff"..itemTypeText.."|r"
            end
        end

    elseif type == "keystone" then
        -- 史诗钥石
        dataReady = true
        local itemID, mapID, level, affix1, affix2, affix3, affix4 = strsplit(":", metaData)
        local r, g, b = 1, 1, 1

        local GetKeystoneLevelRarityColor = Compat.API.GetKeystoneLevelRarityColor
        if ItemInfoOverlay:GetConfig("color.itemLevel")  == 1 then
            r, g, b = Utils.GetRGBAFromHexColor(ItemInfoOverlay:GetConfig("color.itemLevel.custom"))
        elseif ItemInfoOverlay:GetConfig("color.itemLevel")  == 2 and GetKeystoneLevelRarityColor then
            r, g, b = GetKeystoneLevelRarityColor(level):GetRGB()
        end

        itemLevelText = format("|cff%02x%02x%02x+%d|r", r * 255, g * 255, b * 255, level)
    elseif type == "battlepet" then
        dataReady = true
        itemTypeText = PET

        local speciesID, level, breedQuality, maxHealth, power, speed, battlePetID = strsplit(":", metaData)
        local r, g, b = 1, 1, 1

        if ItemInfoOverlay:GetConfig("color.itemLevel")  == 1 then
            r, g, b = Utils.GetRGBAFromHexColor(ItemInfoOverlay:GetConfig("color.itemLevel.custom"))
        elseif ItemInfoOverlay:GetConfig("color.itemLevel")  == 2 then
            local GetItemQualityColor = Compat.API.GetItemQualityColor
            if GetItemQualityColor then
                r, g, b = GetItemQualityColor(breedQuality)
            end
        end

        if speciesID then
            -- 需要 BattlePetBreedID 插件
            if BPBID_Internal and speciesID and breedQuality then
                local breedNum = BPBID_Internal.CalculateBreedID(
                    tonumber(speciesID),
                    tonumber(breedQuality) + 1,
                    tonumber(level),
                    tonumber(maxHealth),
                    tonumber(power),
                    tonumber(speed),
                    false,
                    false
                )
                local breed = BPBID_Internal.RetrieveBreedName(breedNum)
                if breed and breed ~= "NEW" then
                    itemTypeText = breed
                end
            end
        end
        itemLevelText = format("|cff%02x%02x%02x%d|r", r * 255, g * 255, b * 255, level)
    end

    if Module:GetConfig(CONFIG_ITEM_LEVEL) and itemLevelText then
        self.ItemLevel:SetText(itemLevelText)
        self.ItemLevel:Show()
    else
        self.ItemLevel:SetText()
        self.ItemLevel:Hide()
    end

    if Module:GetConfig(CONFIG_ITEM_TYPE) and itemTypeText then
        if L["itemInfoOverlay.itemType.alias"] and L["itemInfoOverlay.itemType.alias"][itemTypeText] then
            itemTypeText = L["itemInfoOverlay.itemType.alias"][itemTypeText]
        end

        if isCosmetic then
            itemTypeText = "|cffff80ff"..itemTypeText.."|r"
        end

        self.ItemType:SetTextToFit(itemTypeText)
        self.ItemType:Show()

        if self.ItemType:GetUnboundedStringWidth() >= 50 then
            self.ItemType:SetWidth(50)
        end
    else
        self.ItemType:Hide()
    end

    if Module:GetConfig(CONFIG_EXTRA_INFO)then
        if Module:GetConfig(CONFIG_EXTRA_INFO_BONDING_TYPE) and itemBondingText then
            self.BondingType:SetText(itemBondingText)
            self.BondingType:Show()
        elseif Module:GetConfig(CONFIG_EXTRA_INFO_PVP_ITEM_LEVEL) and pvpItemLevel then
            self.BondingType:SetText(Utils.GetColoredItemLevelText("("..pvpItemLevel..")", itemLink, true))
            self.BondingType:Show()
        else
            self.BondingType:Hide()
        end
    else
        self.BondingType:Hide()
    end

    self:Show()

    self.isRecipe = isRecipe
    self.renderedUntil = Utils.GetItemUpgradeRetryTime and Utils.GetItemUpgradeRetryTime(itemLink)
    -- 基础数据未到时走物品加载回调。仅在客户端支持提示接口且提示暂缺时补查。
    if dataReady and type == "item" and tooltipExpected
        and not (tooltipInfo and tooltipInfo.lines and tooltipInfo.lines[1]) then
        ScheduleOverlayRetry(self, "tooltipRetry", RetryTooltip)
        if not self.tooltipRetry.pending then
            -- 自动重试用尽后, 限制同一按钮的高频更新, 仍允许下一次正常刷新恢复。
            local retryAt = GetTime() + 1
            self.renderedUntil = math.min(self.renderedUntil or retryAt, retryAt)
        end
    else
        self.tooltipRetry = nil
    end

    if dataReady then
        self.renderedLink = itemLink
        self.renderedVersion = renderVersion
    else
        self.renderedLink = nil
        self.renderedVersion = nil
    end
end

local function ClearItemLocation(overlay)
    overlay.itemLocation = nil
    overlay.itemGUID = nil
    overlay.bagID = nil
    overlay.slotID = nil
end

local function ClearLootRoll(overlay)
    overlay.rollID = nil
    overlay.rollFrame = nil
    overlay.rollRetry = nil
end

local function ClearRenderedItem(overlay)
    overlay.isRecipe = nil
    overlay.tooltipRetry = nil
    overlay.renderedLink = nil
    overlay.renderedVersion = nil
    overlay.renderedUntil = nil
    overlay.loadingLink = nil
    overlay:Hide()
end

-- 空格子只隐藏浮层, 再次放入同一件物品时仍需重画。
local function IsRenderCurrent(overlay, itemLink)
    return overlay:IsShown() and overlay.renderedLink == itemLink and overlay.renderedVersion == renderVersion
        and (not overlay.renderedUntil or GetTime() < overlay.renderedUntil)
end

function IIOItemInfoOverlayMixin:SetItemFromLocation(itemLocation, retryingTooltip)
    local fromLocation = self.itemLocation ~= nil
    self.itemLocation = itemLocation
    self.itemLink = nil
    ClearLootRoll(self)

    if itemLocation and itemLocation:IsValid() then
        local GetItemLink = Compat.API.GetItemLink
        local itemLink = GetItemLink and GetItemLink(itemLocation)
        if not itemLink then
            -- 延迟刷新时格子可能还有效但链接尚未就绪, 保留位置供后续刷新重试。
            ClearRenderedItem(self)
            return
        end

        -- 同链接的不同物品可能有不同的绑定状态。位置对象也会被复用, 保存实际栏位值。
        local GetItemGUID = Compat.API.GetItemGUID
        local guid = GetItemGUID and GetItemGUID(itemLocation)
        if issecretvalue(guid) then
            guid = nil
        end
        local bag, slot
        if itemLocation:IsBagAndSlot() then
            bag, slot = itemLocation:GetBagAndSlot()
        elseif itemLocation:IsEquipmentSlot() then
            slot = itemLocation:GetEquipmentSlot()
        end

        -- 没有 GUID 时按位置判断。两者都取不到时不能确认来源, 保守重画。
        local sameItem = fromLocation and self.itemGUID == guid and self.bagID == bag and self.slotID == slot
            and self.renderedLink == itemLink
        if not sameItem then
            self.tooltipRetry = nil
            if retryingTooltip then
                -- 位置对象已被原地改写, 等按钮自身的更新绑定新物品。
                ClearRenderedItem(self)
                return
            end
        elseif (guid or slot) and IsRenderCurrent(self, itemLink) then
            return
        end
        self.itemGUID, self.bagID, self.slotID = guid, bag, slot

        local tooltipInfo, tooltipExpected = nil, true
        local GetBagItemTooltipInfo = Compat.API.GetBagItemTooltipInfo
        local GetInventoryItemTooltipInfo = Compat.API.GetInventoryItemTooltipInfo
        local GetHyperlinkTooltipInfo = Compat.API.GetHyperlinkTooltipInfo
        -- 怀旧服没有 C_TooltipInfo, 拿不到提示数据时由下面走装等兜底
        if bag and GetBagItemTooltipInfo then
            tooltipInfo = GetBagItemTooltipInfo(bag, slot)
        elseif not bag and slot and GetInventoryItemTooltipInfo then
            tooltipInfo = GetInventoryItemTooltipInfo("player", slot)
        elseif GetHyperlinkTooltipInfo then
            tooltipInfo = GetHyperlinkTooltipInfo(itemLink)
        else
            tooltipExpected = false
        end

        local itemLevel, _, pvpItemLevel = Utils.GetItemLevelFromTooltipInfo(tooltipInfo)
        if not itemLevel then
            -- 无限等客户端的物品提示不显示装等, 走物品数据兜底
            itemLevel = Utils.GetItemLevelFallback(itemLink, itemLocation)
        end

        self:SetItemData(itemLink, tooltipInfo, itemLevel, pvpItemLevel, tooltipExpected)

        Module:RefreshOnItemLoad(self, itemLink)

        return itemLevel, itemLink, tooltipInfo
    else
        ClearRenderedItem(self)
    end
end

function IIOItemInfoOverlayMixin:SetItemFromLink(itemLink)
    if itemLink then
        -- 只有上次也是纯链接来源才可复用, 不能沿用背包或掷骰提示里的绑定状态。
        if self.itemLink ~= itemLink then
            self.tooltipRetry = nil
        elseif IsRenderCurrent(self, itemLink) then
            return
        end

        ClearItemLocation(self)
        self.itemLink = itemLink
        ClearLootRoll(self)

        local GetHyperlinkTooltipInfo = Compat.API.GetHyperlinkTooltipInfo
        local tooltipInfo = GetHyperlinkTooltipInfo and GetHyperlinkTooltipInfo(itemLink)

        local itemLevel, _, pvpItemLevel = Utils.GetItemLevelFromTooltipInfo(tooltipInfo)
        if not itemLevel then
            -- 无限等客户端的物品提示不显示装等, 走物品数据兜底
            itemLevel = Utils.GetItemLevelFallback(itemLink)
        end
        self:SetItemData(itemLink, tooltipInfo, itemLevel, pvpItemLevel, GetHyperlinkTooltipInfo ~= nil)

        Module:RefreshOnItemLoad(self, itemLink)

        return itemLevel, itemLink, tooltipInfo
    else
        self:Clear()
    end
end

-- 掷骰窗口会复用同一个图标。重画时按本次 rollID 取提示, 保留掷骰物品专有的信息。
function IIOItemInfoOverlayMixin:SetItemFromLootRoll(rollID, rollFrame)
    if not rollID or not GetLootRollItemLink
        or (rollFrame and (not rollFrame:IsShown() or rollFrame.rollID ~= rollID or rollFrame.IconFrame ~= self.frame)) then
        self:Clear()
        return
    end

    if self.rollID ~= rollID or self.rollFrame ~= rollFrame then
        ClearItemLocation(self)
        self.itemLink = nil
        self.rollID = rollID
        self.rollFrame = rollFrame
        self.rollRetry = nil
        self.tooltipRetry = nil
    end

    local itemLink = GetLootRollItemLink(rollID)
    if not itemLink then
        ClearRenderedItem(self)
        ScheduleOverlayRetry(self, "rollRetry", self.Refresh)
        return
    end

    self.rollRetry = nil
    local GetLootRollItemTooltipInfo = Compat.API.GetLootRollItemTooltipInfo
    local tooltipInfo = GetLootRollItemTooltipInfo and GetLootRollItemTooltipInfo(rollID)
    local itemLevel, _, pvpItemLevel = Utils.GetItemLevelFromTooltipInfo(tooltipInfo)
    self:SetItemData(itemLink, tooltipInfo, itemLevel or Utils.GetItemLevelFallback(itemLink), pvpItemLevel, GetLootRollItemTooltipInfo ~= nil)
    Module:RefreshOnItemLoad(self, itemLink)
end

function IIOItemInfoOverlayMixin:Clear()
    ClearItemLocation(self)
    self.itemLink = nil
    ClearLootRoll(self)
    ClearRenderedItem(self)
end

function IIOItemInfoOverlayMixin:Refresh()
    -- 主动刷新可以提前取得完整提示, 高频按钮更新仍复用定时器等待期间的显示。
    if self.tooltipRetry then
        self.renderedVersion = nil
    end
    if self.rollID then
        self:SetItemFromLootRoll(self.rollID, self.rollFrame)
    elseif self.itemLocation then
        self:SetItemFromLocation(self.itemLocation)
    elseif self.itemLink then
        self:SetItemFromLink(self.itemLink)
    else
        self:Hide()
    end
end

IIOItemInfoOverlaySettingPreviewMixin = {}

-- 预览物品: 由版本文件提供 (Standard/Forever 的 ItemInfoOverlay.lua), 图标与品质都由物品数据决定
Module.PREVIEW_ITEMS = nil

function IIOItemInfoOverlaySettingPreviewMixin:OnLoad()
    local previews = Module.PREVIEW_ITEMS
    if not previews then
        return
    end
    local buttons = { self.itemButton1, self.itemButton2, self.itemButton3 }

    for i, button in ipairs(buttons) do
        local overlay = Module:CreateItemInfoOverlay(button)
        overlay.alwaysRefresh = true
        Utils.SetPreviewItemFromLink(overlay, button, previews[i].link, previews[i].id)

        if previews[i].stack then
            button:SetItemButtonCount(previews[i].stack)
        end
    end
end

--------------------
-- 创建浮层
--------------------

function Module:CreateItemInfoOverlay(frame)
    frame.ItemInfoOverlay = pool:Acquire()
    frame.ItemInfoOverlay:SetParent(frame)

    local overlay = frame.ItemInfoOverlay
    overlay.frame = frame
    overlay:Clear()

    if frame.IconOverlay then
        overlay:SetAllPoints(frame.IconOverlay)
    else
        overlay:SetAllPoints(frame)
    end

    overlay:UpdateAppearance()

    return overlay
end

function Module:ReleaseItemInfoOverlay(frame)
    if frame.ItemInfoOverlay and pool:IsActive(frame.ItemInfoOverlay) then
        if frame.ItemInfoOverlay.alwaysRefresh then
            -- 常驻浮层(设置界面预览)不回收: 预览按钮绘制品质时会触发 SetItemButtonQuality 钩子走到这里
            return
        end

        frame.ItemInfoOverlay:Clear()
        frame.ItemInfoOverlay.frame = nil
        frame.ItemInfoOverlay.type = nil

        pool:Release(frame.ItemInfoOverlay)
        frame.ItemInfoOverlay = nil
    end
end

function Module:DisableItemInfoOverlayByType(type)
    local frames = {}
    for overlay in pool:EnumerateActive() do
        if overlay.type == type and overlay.frame then
            frames[#frames + 1] = overlay.frame
        end
    end

    for _, frame in ipairs(frames) do
        self:ReleaseItemInfoOverlay(frame)
        frame.ItemInfoOverlay = false
    end
end

-- 释放通过通用钩子创建的浮层(无类型), 不阻止之后重新创建
function Module:ReleaseOtherOverlays()
    local frames = {}
    for overlay in pool:EnumerateActive() do
        -- 掉落拾取窗口与邮件列表有自己的开关, 不计入"其他"
        if not overlay.type and not overlay.alwaysRefresh and overlay.frame
            and not IsButtonInFrame(overlay.frame, LootFrame) and not IsButtonInFrame(overlay.frame, InboxFrame) then
            frames[#frames + 1] = overlay.frame
        end
    end

    for _, frame in ipairs(frames) do
        self:ReleaseItemInfoOverlay(frame)
    end
end

function Module:UpdateAllAppearance()
    renderVersion = renderVersion + 1
    Utils.InvalidateItemCaches()    -- 颜色设置变化后装等文本缓存一并失效
    for overlay in pool:EnumerateActive() do
        overlay:UpdateAppearance()
    end
end

-- 同一链接的低装等颜色也会改变。立即使旧记录失效, 等背包等界面自行更新后只补刷仍过期的装等。
local levelRefreshTimer
function Module:OnAverageItemLevelChanged()
    renderVersion = renderVersion + 1
    if levelRefreshTimer then
        return
    end

    levelRefreshTimer = Compat.API.NewTimer(0.05, function()
        levelRefreshTimer = nil
        for overlay in pool:EnumerateActive() do
            if overlay.renderedVersion ~= renderVersion and overlay.ItemLevel:IsVisible() then
                overlay:Refresh()
            end
        end
    end)
end

-- 物品数据未缓存时(如刚打开背包), 先按现有数据显示, 并在数据加载完成后自动刷新一次
-- 部分按钮(如 Baganator)在物品加载完成后不会再调用 SetItemDetails, 需要自行补刷新
function Module:RefreshOnItemLoad(overlay, itemLink)
    if not itemLink then
        overlay.loadingLink = nil
        return
    end

    local GetItemIDForItemInfo = Compat.API.GetItemIDForItemInfo
    local IsItemDataCachedByID = Compat.API.IsItemDataCachedByID
    if not (GetItemIDForItemInfo and IsItemDataCachedByID) then
        overlay.loadingLink = nil
        return
    end

    local itemID = GetItemIDForItemInfo(itemLink)
    if not itemID or itemID <= 0 or IsItemDataCachedByID(itemID) then
        overlay.loadingLink = nil
        return
    end

    -- 同一浮层对同一链接只注册一个回调, 避免批量重绘时重复创建 Item/回调
    if overlay.loadingLink == itemLink then
        return
    end
    overlay.loadingLink = itemLink

    local item = Item:CreateFromItemLink(itemLink)
    item:ContinueOnItemLoad(function()
        if overlay.loadingLink ~= itemLink then
            return
        end
        overlay.loadingLink = nil

        if not IsItemDataCachedByID(itemID) then
            return
        end

        if pool:IsActive(overlay) and overlay.frame then
            overlay:Refresh()
        end
    end)
end

--------------------
-- Baganator
--------------------

-- Baganator 的物品按钮通过方法调用 SetItemButtonQuality, 且其 mixin 被 table.freeze 冻结,
-- 无法钩住 mixin 方法, 因此改为逐按钮钩住 SetItemDetails
local BaganatorButtons

do
    local hooked = {}

    -- Baganator 按钮特征: 同时拥有 SetItemDetails 和 SetItemFiltered
    local function IsBaganatorItemButton(button)
        return button ~= nil and button.SetItemDetails ~= nil and button.SetItemFiltered ~= nil
    end

    local function UpdateOverlay(button, itemLink)
        if not Module:GetConfig("frames.addons.baganator") then
            Utils.GetItemInfoOverlay(button, false)
            return
        end

        itemLink = itemLink or (button.BGR and button.BGR.itemLink)

        if itemLink then
            local overlay = Utils.GetItemInfoOverlay(button, "Baganator")

            local itemLocation
            if button.GetBagID and button.GetID and button.BGR and button.BGR.guid then
                -- 实时背包/银行按钮: 通过物品GUID确认位置有效后, 使用位置获取更准确的绑定信息
                -- (缓存的其他角色银行按钮没有guid, 不会走到这里)
                itemLocation = ItemLocation:CreateFromBagAndSlot(button:GetBagID(), button:GetID())
                local DoesItemExist = Compat.API.DoesItemExist
                local GetItemGUID = Compat.API.GetItemGUID
                if not (DoesItemExist and GetItemGUID
                    and itemLocation:IsValid() and DoesItemExist(itemLocation)
                    and GetItemGUID(itemLocation) == button.BGR.guid) then
                    itemLocation = nil
                end
            end

            if itemLocation then
                overlay:SetItemFromLocation(itemLocation)
            else
                overlay:SetItemFromLink(itemLink)
            end
        else
            -- 空槽位或物品链接尚未就绪
            Module:ReleaseItemInfoOverlay(button)
        end
    end

    local function HookButton(button)
        if hooked[button] or not button.SetItemDetails then
            return false
        end
        hooked[button] = true
        hooksecurefunc(button, "SetItemDetails", function(self, details)
            UpdateOverlay(self, details and details.itemLink)
        end)
        return true
    end

    BaganatorButtons = {}

    -- 由通用钩子调用: 识别并接管 Baganator 按钮
    -- 返回 true 表示已处理, 通用钩子应跳过后续逻辑
    function BaganatorButtons.Handle(button, itemIDOrLink)
        if not IsBaganatorItemButton(button) then
            return false
        end

        HookButton(button)

        -- 逐按钮钩子对进行中的 SetItemDetails 调用不会触发, 当前这次更新在这里直接处理
        if itemIDOrLink and not tonumber(itemIDOrLink) then
            UpdateOverlay(button, itemIDOrLink)
        else
            UpdateOverlay(button)
        end

        return true
    end

    -- 通过 Baganator 的公开接口在每个物品按钮创建时挂钩
    function BaganatorButtons.Register()
        if not (Baganator and Baganator.API and Baganator.API.Skins and Baganator.API.Skins.RegisterListener) then
            return false
        end

        Baganator.API.Skins.RegisterListener(function(details)
            if details.regionType == "ItemButton" then
                HookButton(details.region)
            end
        end)

        -- 监听器只对注册后创建的按钮生效, 补挂监听注册前已创建的按钮
        -- (例如带着打开的背包/reload时, Baganator 在登录后立即恢复背包视图)
        if Baganator.API.Skins.GetAllFrames then
            for _, details in ipairs(Baganator.API.Skins.GetAllFrames()) do
                if details.regionType == "ItemButton" then
                    -- 新挂钩的按钮立即按当前物品刷新一次 (钩子对已完成的调用不生效)
                    if HookButton(details.region) then
                        UpdateOverlay(details.region)
                    end
                end
            end
        end

        return true
    end
end

--------------------
-- 暴雪函数安全钩子
--------------------

-- 通用处理: 全局 SetItemButtonQuality 与 ItemButtonMixin 方法都走这里,
-- 只有后者会尝试从按钮的 ItemLocation 取值
local function HandleItemButtonQuality(button, itemIDOrLink, fromMixin)
    -- 暴雪部分路径(如 LFG/场景框架)会传入空 button, 提前拦截避免索引报错
    if not button then
        return
    end

    if BaganatorButtons.Handle(button, itemIDOrLink) then
        return
    end

    -- 银行、背包等专属浮层由各自的钩子管理, 通用品质更新不能因“其他”关闭而回收它们。
    local overlay = button.ItemInfoOverlay
    if overlay == false or (overlay and (overlay.type or overlay.alwaysRefresh)) then
        return
    end

    -- 掉落拾取窗口有自己的开关, 不受"其他"影响
    local isLoot = IsButtonInFrame(button, _G.LootFrame)
    if isLoot and not Module:GetConfig("frames.blizzard.loot") then
        Module:ReleaseItemInfoOverlay(button)
        return
    end

    -- 邮件列表同理, 用 InboxFrame 归属区分 (打开邮件的附件按钮在 OpenMailFrame 下, 不会被算进来)
    local isMail = IsButtonInFrame(button, _G.InboxFrame)
    if isMail and not Module:GetConfig("frames.blizzard.mail") then
        Module:ReleaseItemInfoOverlay(button)
        return
    end

    if not isLoot and not isMail and not Module:GetConfig("frames.other") then
        Module:ReleaseItemInfoOverlay(button)
        return
    end

    if not fromMixin and button.SetItemButtonQuality then
        -- 跳过带有 ItemButtonMixin 等带有此函数的类型, 防止重复操作
        return
    end

    if fromMixin then
        local location = button.GetItemLocation and button:GetItemLocation()
        if location and location:IsValid() then
            -- GetItemLocation (背包/战团银行)
            Utils.GetItemInfoOverlay(button):SetItemFromLocation(location)
            return
        end
        location = button.GetItemLocationCallback and button:GetItemLocationCallback()
        if location and location:IsValid() then
            -- GetItemLocationCallback (专业装备栏)
            Utils.GetItemInfoOverlay(button):SetItemFromLocation(location)
            return
        end
    end

    if itemIDOrLink and not tonumber(itemIDOrLink) then
        -- 能直接获取到物品链接
        Utils.GetItemInfoOverlay(button):SetItemFromLink(itemIDOrLink)
        return
    end
    Module:ReleaseItemInfoOverlay(button)
end

-- 通用钩子
hooksecurefunc("SetItemButtonQuality", function(button, quality, itemIDOrLink)
    HandleItemButtonQuality(button, itemIDOrLink, false)
end)

-- 经典服(1.15.x / 2.5.x / 5.5.x)的 ItemButtonMixin 只有 SetItemLocation/GetItemLocation 等方法,
-- 没有 SetItemButtonQuality, 直接 hook 会在加载期报"non-existing function"
local function ItemButtonMixinSetItemButtonQuality(button, quality, itemIDOrLink)
    HandleItemButtonQuality(button, itemIDOrLink, true)
end

if ItemButtonMixin and ItemButtonMixin.SetItemButtonQuality then
    hooksecurefunc(ItemButtonMixin, "SetItemButtonQuality", ItemButtonMixinSetItemButtonQuality)
end

-- 清空格子: 背包类插件(如 EllesmereUIBags)把格子清空时只调 SetItemButtonTexture(nil) 与 SetItemButtonCount(0),
-- 不会走 SetItemButtonQuality, 不跟着释放浮层的话, 移动物品后旧信息会留在原来的格子上
local function ReleaseOverlayOnEmptySlot(button, texture)
    -- 个别客户端把 SetItemButtonTexture 定义成只收 texture 的全局函数, 这时拿不到按钮
    if type(button) ~= "table" then
        return
    end

    if texture == nil or texture == "" then
        if button.ItemInfoOverlay then
            Module:ReleaseItemInfoOverlay(button)
        end
    end
end

if ItemButtonMixin and ItemButtonMixin.SetItemButtonTexture then
    hooksecurefunc(ItemButtonMixin, "SetItemButtonTexture", ReleaseOverlayOnEmptySlot)
end

if type(SetItemButtonTexture) == "function" then
    hooksecurefunc("SetItemButtonTexture", ReleaseOverlayOnEmptySlot)
end

-- 专业装备槽提前创建兼容:
-- 声明了 ## Dependencies: Blizzard_Professions 的插件会让专业 UI 早于本插件加载,
-- 此时专业装备槽已经拷贝了未挂钩的 ItemButtonMixin 方法, 之后刷新不会进入上面的钩子.
-- 重新 Mixin 覆盖旧方法拷贝并刷新一次, 让浮层钩子重新生效
local function RefreshProfessionGearSlotOverlays()
    if InCombatLockdown() then
        return
    end

    local page = _G.ProfessionsFrame and _G.ProfessionsFrame.CraftingPage
    local slots = page and page.InventorySlots
    if not slots or not ItemButtonMixin then
        return
    end

    for _, slot in ipairs(slots) do
        if slot then
            Mixin(slot, ItemButtonMixin)
            if type(PaperDollItemSlotButton_Update) == "function" then
                PaperDollItemSlotButton_Update(slot)
            end
        end
    end
end

function Module:TRADE_SKILL_SHOW()
    RefreshProfessionGearSlotOverlays()
end
Module:RegisterEvent("TRADE_SKILL_SHOW")

-- 背包
do
    local function ContainerFrameUpdateItems(frame)
        for _, button in frame:EnumerateValidItems() do
            if not Module:GetConfig("frames.blizzard.container") then
                Utils.GetItemInfoOverlay(button, false)
            else
                Utils.GetItemInfoOverlay(button, "Container"):SetItemFromLocation(button:GetItemLocation())
            end
        end
    end

    -- 联合的大包 (10.0+ 的背包系统, 经典服没有)
    if ContainerFrameCombinedBags and ContainerFrameCombinedBags.UpdateItems then
        hooksecurefunc(ContainerFrameCombinedBags, "UpdateItems", ContainerFrameUpdateItems)
    end

    -- 分开的小包 (同上, 经典服的背包还是 ContainerFrame_GenerateFrame 的老结构)
    if ContainerFrameContainer and ContainerFrameContainer.ContainerFrames then
        for _, frame in ipairs(ContainerFrameContainer.ContainerFrames) do
            if frame.UpdateItems then
                hooksecurefunc(frame, "UpdateItems", ContainerFrameUpdateItems)
            end
        end
    end

    -- 经典服(1.15.x/2.5.x/5.5.x)的背包: 每次刷新走全局 ContainerFrame_Update,
    -- 按钮只带格子号, 用 frame:GetID() (背包号) 与 button:GetID() (格号) 自己组 ItemLocation
    local function ContainerFrameUpdateItemsClassic(frame)
        local bag = frame:GetID()
        for i = 1, frame.size or 0 do
            local button = _G[frame:GetName().."Item"..i]
            if button then
                if not Module:GetConfig("frames.blizzard.container") then
                    Utils.GetItemInfoOverlay(button, false)
                else
                    Utils.GetItemInfoOverlay(button, "Container"):SetItemFromLocation(ItemLocation:CreateFromBagAndSlot(bag, button:GetID()))
                end
            end
        end
    end

    if type(ContainerFrame_Update) == "function" then
        hooksecurefunc("ContainerFrame_Update", ContainerFrameUpdateItemsClassic)
    end

    -- 设置里重新启用背包浮层后, 立即刷新当前打开的背包
    function Module:RefreshContainerOverlays()
        if ContainerFrameCombinedBags and ContainerFrameCombinedBags:IsShown() then
            ContainerFrameUpdateItems(ContainerFrameCombinedBags)
        end

        if ContainerFrameContainer and ContainerFrameContainer.ContainerFrames then
            for _, frame in ipairs(ContainerFrameContainer.ContainerFrames) do
                if frame:IsShown() then
                    ContainerFrameUpdateItems(frame)
                end
            end
        end

        -- 经典服: 现成的 ContainerFrame1..12 里挑显示中的那个
        for i = 1, 12 do
            local frame = _G["ContainerFrame"..i]
            if frame and frame:IsShown() and frame.size then
                ContainerFrameUpdateItemsClassic(frame)
            end
        end
    end
end

-- 银行
do
    -- 经典服(1.15.x/2.5.x/5.5.x)的银行: 只有 BankFrameItemButton_Update(button), 按钮本身没有 ItemLocation
    local classicBankButtons = setmetatable({}, { __mode = "k" })
    local function UpdateClassicBankButton(button)
        if not Module:GetConfig("frames.blizzard.bank") then
            Utils.GetItemInfoOverlay(button, false)
        else
            local bag = button:GetParent():GetID()
            local slot = button:GetID()
            Utils.GetItemInfoOverlay(button, "Bank"):SetItemFromLocation(ItemLocation:CreateFromBagAndSlot(bag, slot))
        end
    end

    if type(BankFrameItemButton_Update) == "function" then
        hooksecurefunc("BankFrameItemButton_Update", function(button)
            -- 过滤银行背包栏
            if button.isBag then
                return
            end
            classicBankButtons[button] = true
            UpdateClassicBankButton(button)
        end)
    end

    local function BankPanelUpdateItems(frame)
        for button in frame:EnumerateValidItems() do
            if not Module:GetConfig("frames.blizzard.bank") then
                Utils.GetItemInfoOverlay(button, false)
            else
                Utils.GetItemInfoOverlay(button, "Bank"):SetItemFromLocation(button:GetItemLocation())
            end
        end
    end

    -- BankPanel 是 11.x 的银行界面, 经典服不存在 (经典服走上面的 BankFrameItemButton_Update)
    if BankPanel and BankPanel.GenerateItemSlotsForSelectedTab then
        hooksecurefunc(BankPanel, "GenerateItemSlotsForSelectedTab", BankPanelUpdateItems)
    end
    if BankPanel and BankPanel.RefreshAllItemsForSelectedTab then
        hooksecurefunc(BankPanel, "RefreshAllItemsForSelectedTab", BankPanelUpdateItems)
    end

    function Module:RefreshBankOverlays()
        if BankPanel and BankPanel.EnumerateValidItems and BankPanel:IsVisible() then
            BankPanelUpdateItems(BankPanel)
        end
        for button in pairs(classicBankButtons) do
            if button:IsVisible() then
                UpdateClassicBankButton(button)
            end
        end
    end
end

-- 装备选择器: EquipmentFlyout 只在 Cata/Mists 客户端加载 (Vanilla/TBC 的 toc 里没有 EquipmentFlyout.xml)
-- TODO(classic): 经典旧世 / TBC 没有装备选择器, MoP 可以原样沿用下面的逻辑
local function UpdateEquipmentFlyoutOverlays()
    local parent = EquipmentFlyoutFrame.button and EquipmentFlyoutFrame.button:GetParent()
    local flyoutSettings = parent and parent.flyoutSettings
    if not flyoutSettings or not EquipmentFlyoutFrame.buttons then
        return
    end
    for _, button in ipairs(EquipmentFlyoutFrame.buttons) do
        if not Module:GetConfig("frames.blizzard.equipmentFlyout") then
            Utils.GetItemInfoOverlay(button, false)
        elseif button:IsShown() then
            local overlay = Utils.GetItemInfoOverlay(button, "EquipmentFlyout")

            if flyoutSettings.useItemLocation then
                overlay:SetItemFromLocation(button:GetItemLocation())
            else
                local data = EquipmentManager_GetLocationData(button.location)
                if data.isBags then
                    -- 背包中的物品
                    overlay:SetItemFromLocation(ItemLocation:CreateFromBagAndSlot(data.bag, data.slot))
                elseif data.isPlayer then
                    overlay:SetItemFromLocation(ItemLocation:CreateFromEquipmentSlot(data.slot))
                end
            end
        else
            Module:ReleaseItemInfoOverlay(button)
        end
    end
end

if type(EquipmentFlyout_UpdateItems) == "function" then
    hooksecurefunc("EquipmentFlyout_UpdateItems", UpdateEquipmentFlyoutOverlays)
end

function Module:RefreshEquipmentFlyoutOverlays()
    if EquipmentFlyoutFrame and EquipmentFlyoutFrame:IsVisible() then
        UpdateEquipmentFlyoutOverlays()
    end
end

-- 商人界面
do
    -- 商品、回购列表和最近回购按钮共用这个钩子。关闭浮层期间翻页也要更新链接。
    local merchantLinks = setmetatable({}, { __mode = "k" })
    local function UpdateMerchantButton(button, link)
        if not Module:GetConfig("frames.blizzard.merchant") then
            Utils.GetItemInfoOverlay(button, false)
        else
            Utils.GetItemInfoOverlay(button, "Merchant"):SetItemFromLink(link)
        end
    end

    hooksecurefunc("MerchantFrameItem_UpdateQuality", function(row, link)
        merchantLinks[row.ItemButton] = link
        UpdateMerchantButton(row.ItemButton, link)
    end)

    function Module:RefreshMerchantOverlays()
        for button, link in pairs(merchantLinks) do
            if button:IsVisible() then
                UpdateMerchantButton(button, link)
            end
        end
    end
end

-- 邮件列表: 邮件里的附件被收走后, InboxFrame_Update 只隐藏 IconBorder/IconOverlay,
-- 不会重设品质, 浮层锚在按钮上不会跟着按钮一起消失, 所以每次刷新后按实际附件重新对齐
do
    local function SyncInboxOverlays()
        local enabled = Module:GetConfig("frames.blizzard.mail")
        local pageNum = InboxFrame and InboxFrame.pageNum or 1
        local numItems = GetInboxNumItems and GetInboxNumItems() or 0
        local perPage = INBOXITEMS_TO_DISPLAY or 7

        for i = 1, perPage do
            local button = _G["MailItem"..i.."Button"]
            if button then
                local index = (pageNum - 1) * perPage + i
                local itemLink
                if enabled and index <= numItems and button:IsShown() then
                    -- 第一个附件就是列表图标上显示的那件物品
                    if GetInboxItemLink then
                        itemLink = GetInboxItemLink(index, 1)
                    else
                        itemLink = select(15, GetInboxHeaderInfo(index))
                    end
                end

                if itemLink then
                    Utils.GetItemInfoOverlay(button):SetItemFromLink(itemLink)
                else
                    Module:ReleaseItemInfoOverlay(button)
                end
            end
        end
    end

    if InboxFrame_Update then
        hooksecurefunc("InboxFrame_Update", SyncInboxOverlays)
    end

    -- 无限服(以及部分新版客户端)的收件箱是 mixin 实现, 走 InboxFrame:Update 而不是全局函数
    if InboxFrame and InboxFrame.Update then
        hooksecurefunc(InboxFrame, "Update", SyncInboxOverlays)
    end

    function Module:RefreshMailOverlays()
        SyncInboxOverlays()
    end
end

-- roll点框体: 掷骰弹窗复用 GroupLootFrame1..4, 开关切换时也要能立刻重画
local function UpdateGroupLootFrames()
    local enabled = Module:GetConfig("frames.blizzard.groupLoot")

    for i = 1, 4 do
        local frame = _G["GroupLootFrame"..i]
        if frame and frame.IconFrame then
            if enabled and frame.rollID and frame:IsShown() and GetLootRollItemLink then
                Utils.GetItemInfoOverlay(frame.IconFrame, "GroupLootFrame"):SetItemFromLootRoll(frame.rollID, frame)
            else
                Module:ReleaseItemInfoOverlay(frame.IconFrame)
            end
        end
    end
end

-- 零售是 GroupLootContainer_OpenNewFrame; 经典服是 GroupLootFrame_OpenNewFrame
-- TODO(classic): 经典服改成钩 GroupLootFrame_OpenNewFrame, 且链接来源要换 (GetLootRollItemLink / C_TooltipInfo 都没有)
if type(GroupLootContainer_OpenNewFrame) == "function" then
    hooksecurefunc("GroupLootContainer_OpenNewFrame", UpdateGroupLootFrames)
end

function Module:RefreshGroupLootOverlays()
    UpdateGroupLootFrames()
end

-- 掉落拾取窗口: 按钮在滚动框里复用, 切换开关时逐个刷新
function Module:RefreshLootOverlays()
    local scrollBox = _G.LootFrame and _G.LootFrame.ScrollBox
    local rows = scrollBox and scrollBox.view and scrollBox.view.frames
    if type(rows) ~= "table" then
        return
    end

    local enabled = Module:GetConfig("frames.blizzard.loot")
    for _, row in pairs(rows) do
        local button = row.Item
        if button then
            if not enabled then
                Module:ReleaseItemInfoOverlay(button)
            else
                local index = row.GetSlotIndex and row:GetSlotIndex()
                local itemLink = index and GetLootSlotLink(index)
                if itemLink then
                    Utils.GetItemInfoOverlay(button):SetItemFromLink(itemLink)
                end
            end
        end
    end
end

function Module:AfterLogin()
    -- 提前加载的 Blizzard_Professions 会让专业装备槽在本插件挂钩前创建
    RefreshProfessionGearSlotOverlays()

    if Baganator then
        -- Baganator 背包/银行
        BaganatorButtons.Register()
    end

    if NDui then
        -- NDui整合背包 https://ngabbs.com/read.php?tid=5483616
        local NDuiBagpack = NDui.cargBags:GetImplementation("NDui_Backpack")
        if NDuiBagpack then
            hooksecurefunc(NDuiBagpack:GetItemButtonClass(), "OnUpdateButton", function(button, item)
                if not Module:GetConfig("frames.addons.ndui") then
                    Utils.GetItemInfoOverlay(button, false)
                else
                    local bag = item.bagId
                    local slot = item.slotId
                    Utils.GetItemInfoOverlay(button, "NDui"):SetItemFromLocation(ItemLocation:CreateFromBagAndSlot(bag, slot))
                end
            end)
        end
    end

    if NDui_Bags then
        -- NDui整合背包 独立插件版 https://ngabbs.com/read.php?tid=34318074
        local NDuiBagpack = NDui_Bags.cargBags:GetImplementation("NDui_Backpack")
        if NDuiBagpack then
            hooksecurefunc(NDuiBagpack:GetItemButtonClass(), "OnUpdateButton", function(button, item)
                if not Module:GetConfig("frames.addons.ndui") then
                    Utils.GetItemInfoOverlay(button, false)
                else
                    local bag = item.bagId
                    local slot = item.slotId
                    Utils.GetItemInfoOverlay(button, "NDui"):SetItemFromLocation(ItemLocation:CreateFromBagAndSlot(bag, slot))
                end
            end)
        end
    end
end


-- 事件给出的是配方 ID, 不能直接匹配物品 ID。只重查可见配方, 隐藏的留到下次显示时刷新。
function Module:NEW_RECIPE_LEARNED()
    for overlay in pool:EnumerateActive() do
        if overlay.isRecipe then
            overlay.renderedVersion = nil
            if overlay:IsVisible() then
                overlay:Refresh()
            end
        end
    end
end
Module:RegisterEvent("NEW_RECIPE_LEARNED")

-- 先清掉玩具查询缓存, 再刷新同一玩具的浮层, 避免等到下次背包更新才变色
function Module:NEW_TOY_ADDED(itemID)
    Utils.InvalidateToyCaches()
    if not itemID then
        renderVersion = renderVersion + 1
        return
    end

    local itemToken = "|Hitem:"..itemID..":"
    for overlay in pool:EnumerateActive() do
        if overlay.renderedLink and overlay.renderedLink:find(itemToken, 1, true) then
            overlay.renderedVersion = nil
            if overlay:IsVisible() then
                overlay:Refresh()
            end
        end
    end
end
if Compat.API.GetToyInfo then
    Module:RegisterEvent("NEW_TOY_ADDED")
end
