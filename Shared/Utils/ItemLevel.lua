local ADDON_NAME, ItemInfoOverlay = ...

local Utils = ItemInfoOverlay:GetModule("utils")
local Compat = ItemInfoOverlay.Compat

local issecretvalue = issecretvalue or function() return false end

--------------------
--- 鼠标提示信息解析
--------------------
-- 该全局字符串只在零售 / 无限服存在, 经典服为 nil, 不能无条件 :gsub 否则整个文件加载失败
local PVP_ITEM_LEVEL_TOOLTIP_PATTERN = PVP_ITEM_LEVEL_TOOLTIP and PVP_ITEM_LEVEL_TOOLTIP:gsub("%%d", "(%%d+)")

function Utils.GetItemLevelFromTooltipInfo(tooltipInfo)
    if tooltipInfo and tooltipInfo.lines then
        local itemLevel, currentItemLevel, pvpItemLevel
        for _, line in ipairs(tooltipInfo.lines) do
            if line.type == Enum.TooltipDataLineType.ItemLevel then
                itemLevel = line.actualItemLevel or line.itemLevel
                currentItemLevel = line.itemLevel
            elseif PVP_ITEM_LEVEL_TOOLTIP_PATTERN and not pvpItemLevel and line.leftText then
                pvpItemLevel = line.leftText:match(PVP_ITEM_LEVEL_TOOLTIP_PATTERN)
            end
        end

        return tonumber(itemLevel), tonumber(currentItemLevel), tonumber(pvpItemLevel)
    end
end

-- 装等兜底: 部分客户端(如无限)的物品提示不显示物品等级, 提示里取不到时改从物品数据取
-- 顺序: 具体物品位置的当前装等 -> 详细物品装等(计入升级/传家宝缩放) -> 物品基础信息兜底
function Utils.GetItemLevelFallback(itemLink, itemLocation, knownLevel)
    local GetCurrentItemLevel = Compat.API.GetCurrentItemLevel
    if itemLocation and GetCurrentItemLevel then
        local ok, itemLevel = pcall(GetCurrentItemLevel, itemLocation)
        if ok and type(itemLevel) == "number" and not issecretvalue(itemLevel) and itemLevel > 0 then
            return itemLevel
        end
    end

    local GetDetailedItemLevelInfo = Compat.API.GetDetailedItemLevelInfo
    if itemLink and GetDetailedItemLevelInfo then
        local ok, itemLevel = pcall(GetDetailedItemLevelInfo, itemLink)
        if ok and type(itemLevel) == "number" and not issecretvalue(itemLevel) and itemLevel > 0 then
            return itemLevel
        end
    end

    -- 调用方已经读过提示文本或基础信息时, 复用已有的值。
    if not issecretvalue(knownLevel) and knownLevel == nil and itemLink and Compat.API.GetItemInfo then
        knownLevel = select(4, Compat.API.GetItemInfo(itemLink))
    end
    if type(knownLevel) == "number" and not issecretvalue(knownLevel) and knownLevel > 0 then
        return knownLevel
    end
end

--------------------
--- 客户端能力探测
--------------------
-- 远程/圣物栏位的槽位号: 由 Compat 统一探测并缓存
function Utils.GetRangedSlotID()
    return Compat.Caps.RANGED_SLOT_ID
end

--------------------
--- 平均装等
--------------------
-- 平均装等: 按客户端的槽位口径计算, 不按"已装备件数"取平均
--   14 个护甲/饰品/背披槽 + 主副手 2 槽 = 16 (正式服/熊猫人)
--   有远程/圣物栏的客户端(经典旧世/无限)再加槽位 18 = 17
--   衬衫(4)、战旗(19)不计; 空槽按 0 计入, 所以缺装备会拉低平均值
--   双手武器同时占主副手两栏, 它的装等按两份计入 (实测正式服/熊猫人的平均值都这么算);
--   两栏都是双手武器(泰坦之握)时按较高的一件算两份
-- 取数来源: 正式服/熊猫人能拿到接口值就直接用; 经典旧世/无限以槽位算法为准
--   (无限服的观察接口返回的是按等级缩放后的"当前装等", 与物品数据不是一套, 且客户端不展示)
local AVERAGE_ARMOR_SLOTS = { 1, 2, 3, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15 }

-- 占满主副手两个栏位的武器: 双手武器, 以及移除远程栏后放入主手的远程武器(如熊猫人)
function Utils.IsTwoSlotWeapon(itemEquipLoc)
    return itemEquipLoc == "INVTYPE_2HWEAPON"
        or itemEquipLoc == "INVTYPE_RANGED"
        or itemEquipLoc == "INVTYPE_RANGEDRIGHT"
end

local function GetSlotAverageLevel(slotInfo, usePvp)
    if not slotInfo then
        return 0
    end
    if usePvp then
        return slotInfo.pvpItemLevel or slotInfo.itemLevel or 0
    end
    return slotInfo.itemLevel or 0
end

local function SumSlotAverage(slots, usePvp)
    local total = 0
    local slotCount = #AVERAGE_ARMOR_SLOTS + 2
    for _, slot in ipairs(AVERAGE_ARMOR_SLOTS) do
        total = total + GetSlotAverageLevel(slots[slot], usePvp)
    end

    local rangedSlotID = Utils.GetRangedSlotID()
    if rangedSlotID then
        total = total + GetSlotAverageLevel(slots[rangedSlotID], usePvp)
        slotCount = slotCount + 1
    end

    local mainHandLevel = GetSlotAverageLevel(slots[16], usePvp)
    local offHandLevel = GetSlotAverageLevel(slots[17], usePvp)
    local hasTwoHand = (slots[16] and slots[16].isTwoHand) or (slots[17] and slots[17].isTwoHand)
    if hasTwoHand then
        -- 双手武器占满主副手两栏, 按较高的一件算两份
        total = total + math.max(mainHandLevel, offHandLevel) * 2
    else
        total = total + mainHandLevel + offHandLevel
    end

    return total / slotCount
end

local function GetDirectInspectItemLevel(unit)
    if unit and (Compat.Caps.IS_STANDARD or Compat.Caps.IS_MISTS) then
        local GetInspectItemLevel = Compat.API.GetInspectItemLevel
        if GetInspectItemLevel then
            local ok, itemLevel = pcall(GetInspectItemLevel, unit)
            if ok and not issecretvalue(itemLevel) and type(itemLevel) == "number" and itemLevel > 0 then
                return itemLevel
            end
        end
    end
end

-- 由各槽位数据统一计算平均装等, 同时产出普通与 PvP 平均装等
-- slots[slotID] = { itemLevel = 普通装等, pvpItemLevel = PvP 装等(可空), isTwoHand = 是否双手武器 }
-- unit 传入时正式服/熊猫人优先使用客户端平均装等接口
function Utils.CalculateAverageItemLevel(slots, unit)
    slots = slots or {}
    return GetDirectInspectItemLevel(unit) or SumSlotAverage(slots, false), SumSlotAverage(slots, true)
end

local function ReadUnitSlotInfo(unit, slot, itemLink)
    local itemLevel, pvpItemLevel
    -- 无限服有 C_TooltipInfo 但物品提示不显示装等行, 直接走物品数据, 不为装等构造完整提示数据
    if Compat.Caps.HAS_TOOLTIP_ITEM_LEVEL then
        local GetInventoryItemTooltipInfo = Compat.API.GetInventoryItemTooltipInfo
        local tooltipInfo = GetInventoryItemTooltipInfo and GetInventoryItemTooltipInfo(unit, slot)
        local level, _, pvp = Utils.GetItemLevelFromTooltipInfo(tooltipInfo)
        itemLevel, pvpItemLevel = level, pvp
    end
    itemLevel = itemLevel or Utils.GetItemLevelFallback(itemLink)
    if not itemLevel or itemLevel <= 0 then
        return nil
    end

    local slotInfo = {
        itemLevel = itemLevel,
        pvpItemLevel = pvpItemLevel or itemLevel,
        isTwoHand = false,
    }
    if slot == 16 or slot == 17 then
        local GetItemInfo = Compat.API.GetItemInfo
        if GetItemInfo then
            local equipLoc = select(9, GetItemInfo(itemLink))
            slotInfo.isTwoHand = Utils.IsTwoSlotWeapon(equipLoc)
        end
    end
    return slotInfo
end

local function CollectUnitSlotInfo(unit)
    local slots = {}
    local complete, pending = true, false

    -- 没有链接可能是空槽, 也可能是观察数据还没到。已有物品但读不到装等时不能当成空槽
    local function ReadSlot(slot)
        local link = GetInventoryItemLink(unit, slot)
        if issecretvalue(link) then
            pending = true
        elseif link then
            slots[slot] = ReadUnitSlotInfo(unit, slot, link)
            if slots[slot] then
                return
            end
            pending = true
        else
            local id = GetInventoryItemID and GetInventoryItemID(unit, slot)
            if issecretvalue(id) or (id and id > 0) then
                pending = true
            elseif slot == 17 and slots[16] and slots[16].isTwoHand then
                return  -- 双手武器已经占满主副手
            end
        end
        complete = false
    end

    for _, slot in ipairs(AVERAGE_ARMOR_SLOTS) do
        ReadSlot(slot)
    end

    local rangedSlotID = Utils.GetRangedSlotID()
    if rangedSlotID then
        ReadSlot(rangedSlotID)
    end

    ReadSlot(16)
    ReadSlot(17)
    return slots, complete, pending
end

-- 返回未取整的平均值、是否已读齐计入平均值的槽位、是否有已知物品仍缺数据
function Utils.GetUnitAverageItemLevel(unit)
    if not unit then
        return nil
    end

    -- 正式服/熊猫人接口可用时直接返回, 不扫描全部槽位 (调用方只需要普通平均装等)
    local itemLevel = GetDirectInspectItemLevel(unit)
    if itemLevel then
        return itemLevel, true, false
    end

    local slots, complete, pending = CollectUnitSlotInfo(unit)
    return SumSlotAverage(slots, false), complete, pending
end