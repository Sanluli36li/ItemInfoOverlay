local ADDON_NAME, ItemInfoOverlay = ...

local Utils = ItemInfoOverlay:GetModule("utils")
local Compat = ItemInfoOverlay.Compat

--------------------
--- 计算结果缓存
--------------------
-- 颜色和轨道分别按写入顺序淘汰最早的链接。同一链接更新时复用原位置。
local ITEM_LINK_CACHE_LIMIT = 1000
function Utils.CreateItemLinkCache()
    local cache = {}
    local entries, keys = {}, {}
    local nextSlot = 1

    function cache:Get(key)
        return entries[key]
    end

    function cache:Store(key, value)
        if entries[key] == nil then
            local oldest = keys[nextSlot]
            if oldest then
                entries[oldest] = nil
            end
            keys[nextSlot] = key
            nextSlot = nextSlot % ITEM_LINK_CACHE_LIMIT + 1
        end
        entries[key] = value
    end

    function cache:Clear()
        wipe(entries)
        wipe(keys)
        nextSlot = 1
    end

    return cache
end

-- 装等染色缓存: 只存颜色前缀 (形如 "|cffa335ee"), 不存整段文本。
-- 键为 物品链接 + isPvP: 传入的文本只影响拼接结果, 不参与颜色计算, 所以不必进键。
-- 唯一的例外是低装等染色 (依赖传入的数字), 已在函数内提前判定, 不进这张表。
-- 升级/附魔/宝石都会改变链接, 天然不存在脏数据。
local coloredItemLevelCache = Utils.CreateItemLinkCache()
local averageItemLevelCache = nil

function Utils.InvalidateItemCaches()
    coloredItemLevelCache:Clear()
    if Utils.InvalidateItemUpgradeCache then
        Utils.InvalidateItemUpgradeCache()
    end
end

local function GetCachedAverageItemLevel()
    if not averageItemLevelCache then
        averageItemLevelCache = (GetAverageItemLevel and GetAverageItemLevel()) or 0
    end
    return averageItemLevelCache
end

-- 最高平均装等可能只因获得装备而变化。未使用过低装等染色时, 留到首次绘制再查询。
function Utils.UpdateAverageItemLevel()
    local previous = averageItemLevelCache
    averageItemLevelCache = nil
    if previous and ItemInfoOverlay:GetConfig("color.itemLevel.lowLevel") and GetCachedAverageItemLevel() ~= previous then
        ItemInfoOverlay:ForAllModules("OnAverageItemLevelChanged")
    end
end

--------------------
--- RGB转换
--------------------
function Utils.GetRGBAFromHexColor(hex)
    -- 存档里还没有这个颜色(老配置, 或用代理设置项的颜色项没写默认值)时按白色处理
    if type(hex) ~= "string" or strsub(hex, 1, 1) ~= "#" then
        return 1, 1, 1, 1
    end

    local len = string.len(hex)
    local r, g, b, a = 1, 1, 1, 1
    if len == 7 then
        r = (tonumber(strsub(hex, 2, 3), 16) or 255) / 255
        g = (tonumber(strsub(hex, 4, 5), 16) or 255) / 255
        b = (tonumber(strsub(hex, 6, 7), 16) or 255) / 255
    elseif len == 9 then
        r = (tonumber(strsub(hex, 2, 3), 16) or 255) / 255
        g = (tonumber(strsub(hex, 4, 5), 16) or 255) / 255
        b = (tonumber(strsub(hex, 6, 7), 16) or 255) / 255
        a = (tonumber(strsub(hex, 8, 9), 16) or 255) / 255
    end

    return r, g, b, a
end

function Utils.GetColoredItemLevelText(itemLevel, itemLink, isPvP, tooltipInfo)
    -- 无限服共用的小号装备通常装等很低，优先于低装等染色。
    if Utils.IsHeirloomGear and ItemInfoOverlay:GetConfig("color.itemLevel.heirloom")
        and Utils.IsHeirloomGear(itemLink, tooltipInfo) then
        return "|cnIQ7:"..tostring(itemLevel).."|r"
    end

    -- 先用平均装等做纯算术预筛, 只有真的低装等时才去查品质, 避免命中路径产生额外的 API 调用。
    if type(itemLevel) == "number"
        and ItemInfoOverlay:GetConfig("color.itemLevel.lowLevel")
        and itemLevel < GetCachedAverageItemLevel() - ItemInfoOverlay:GetConfig("color.itemLevel.lowLevel.threshold")
    then
        local GetItemQualityByID = Compat.API.GetItemQualityByID
        local lowLevelQuality = GetItemQualityByID and GetItemQualityByID(itemLink)
        if lowLevelQuality and lowLevelQuality < 5 then
            -- 传说品质以下 / 物品等级 < 最高平均物品等级 - 设置的等级差
            local r, g, b = Utils.GetRGBAFromHexColor(ItemInfoOverlay:GetConfig("color.itemLevel.lowLevel.color"))
            return format("|cff%02x%02x%02x%s|r", r * 255, g * 255, b * 255, itemLevel)
        end
    end

    -- 除低装等外, 颜色只由 链接 + isPvP + 颜色设置 决定, 与传入的文本无关
    local cacheKey = itemLink..(isPvP and "|P" or "")
    local cached = coloredItemLevelCache:Get(cacheKey)
    if cached then
        return cached..tostring(itemLevel).."|r"
    end

    local r, g, b = 1, 1, 1
    local itemName, _, itemQuality, _, _, itemType, itemSubType,
        itemStackCount, itemEquipLoc, itemTexture, sellPrice, classID, subclassID, bindType,
        expacID, setID, isCraftingReagent = Compat.API.GetItemInfo(itemLink)

    if ItemInfoOverlay:GetConfig("color.itemLevel") == 1 then
        -- 固定颜色
        r, g, b = Utils.GetRGBAFromHexColor(ItemInfoOverlay:GetConfig("color.itemLevel.custom"))
    elseif ItemInfoOverlay:GetConfig("color.itemLevel") == 2 then
        -- 基于物品品质染色
        local GetItemQualityByID = Compat.API.GetItemQualityByID
        local GetItemQualityColor = Compat.API.GetItemQualityColor
        local itemQuality = GetItemQualityByID and GetItemQualityByID(itemLink)
        if itemQuality and GetItemQualityColor then
            r, g, b = GetItemQualityColor(itemQuality)
        else
            r, g, b = Utils.GetRGBAFromHexColor(ItemInfoOverlay:GetConfig("color.itemLevel.custom"))
        end
    end

    -- 物品升级轨道染色 (正式服专有): 由 Flavors/Standard/Utils.lua 实现, 返回覆盖后的颜色
    if Utils.GetItemUpgradeTrackColor then
        r, g, b = Utils.GetItemUpgradeTrackColor({
            itemLink = itemLink,
            itemReady = itemName ~= nil,
            isPvP = isPvP,
            itemQuality = itemQuality,
            classID = classID,
            subclassID = subclassID,
        }, r, g, b)
    end

    local prefix = format("|cff%02x%02x%02x", r * 255, g * 255, b * 255)

    -- 基础数据或升级轨道尚未就绪时, 不能让兜底颜色挡住后续查询。
    if itemName and not (Utils.GetItemUpgradeRetryTime and Utils.GetItemUpgradeRetryTime(itemLink)) then
        coloredItemLevelCache:Store(cacheKey, prefix)
    end

    return prefix..tostring(itemLevel).."|r"
end