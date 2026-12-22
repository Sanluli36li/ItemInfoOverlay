local ADDON_NAME, ItemInfoOverlay = ...

local Utils = ItemInfoOverlay:NewModule("utils")
local Compat = ItemInfoOverlay.Compat

-- 锚点顺序与设置里的锚点下拉索引一一对应
Utils.POINTS = {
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

--------------------
--- 数据库
--------------------

-- 物品升级轨道的 BonusID 表与轨道常量在 Flavors/Standard/Utils.lua (正式服专有)

-- 双唯一物品
-- (除了"装备唯一"外, 还有其他"装备唯一: XXX"限制的物品
-- 由于暴雪API的限制, 此类物品在 C_Item.GetItemUniquenessByID 中无法获取第二个装备唯一条目)
local DOUBLE_UNIQUENESS_DATABASE = {
    [215133] = {2, 512},    -- 知己之矶
    [241140] = {2, 512},    -- 艾泽拉斯的祝福印戒
    [251513] = {2, 512},    -- 神灵崇拜者的指环
}

-- 可附魔的装备类型: 各版本在 Flavors/Standard/Utils.lua 与 Flavors/Camelot/Utils.lua 里填充
-- 值为 true / false, 或 { 最低装等, 最高装等 }
Utils.EquipLocCanEnchant = {}

-- 插槽数量表 (SOCKET_SETTING_ITEMS / EQUIP_LOC_MAX_SOCKETS) 是正式服专有数据, 见 Flavors/Standard/Utils.lua

--------------------
--- 计算结果缓存
--------------------
-- 装等染色缓存: 只存颜色前缀 (形如 "|cffa335ee"), 不存整段文本。
-- 键为 物品链接 + isPvP: 传入的文本只影响拼接结果, 不参与颜色计算, 所以不必进键。
-- 唯一的例外是低装等染色 (依赖传入的数字), 已在函数内提前判定, 不进这张表。
-- 升级/附魔/宝石都会改变链接, 天然不存在脏数据。
local coloredItemLevelCache = {}
local averageItemLevelCache = nil
local toyInfoCache = {}
local playerToyCache = {}

-- 物品链接里的宝石 ID 缓存 (键为链接; 镶嵌变化会改变链接, 所以不需要失效)
-- 链接只用到 gemID1~gemID3 (gemID4 客户端不使用), 一件装备最多 3 个孔
local itemGemIDsCache = {}
local itemGemIDsCacheCount = 0
local ITEM_GEM_IDS_CACHE_LIMIT = 300

function Utils.InvalidateItemCaches()
    wipe(coloredItemLevelCache)
    if Utils.InvalidateItemUpgradeCache then
        Utils.InvalidateItemUpgradeCache()
    end
    averageItemLevelCache = nil
end

-- 取链接中的 3 个孔位宝石 ID, 返回只读表 (没宝石的孔位为 nil)
-- 装备栏与总览每次刷新都会逐孔位查一遍, 缓存后避免重复调用 C_Item.GetItemGemID
function Utils.GetItemGemIDs(itemLink)
    local cached = itemGemIDsCache[itemLink]
    if cached then
        return cached
    end

    local GetItemGemID = Compat.API.GetItemGemID
    local gemIDs = {
        GetItemGemID and GetItemGemID(itemLink, 1),
        GetItemGemID and GetItemGemID(itemLink, 2),
        GetItemGemID and GetItemGemID(itemLink, 3),
    }

    if itemGemIDsCacheCount >= ITEM_GEM_IDS_CACHE_LIMIT then
        wipe(itemGemIDsCache)
        itemGemIDsCacheCount = 0
    end
    itemGemIDsCache[itemLink] = gemIDs
    itemGemIDsCacheCount = itemGemIDsCacheCount + 1

    return gemIDs
end

local function GetCachedAverageItemLevel()
    if not averageItemLevelCache then
        averageItemLevelCache = GetAverageItemLevel()
    end
    return averageItemLevelCache
end

-- 玩具箱查询缓存 (学习到新玩具时由 NEW_TOY_ADDED 事件失效)
function Utils.GetToyInfoCached(itemID)
    local cached = toyInfoCache[itemID]
    if cached ~= nil then
        return cached or nil
    end
    local GetToyInfo = Compat.API.GetToyInfo
    local info = GetToyInfo and GetToyInfo(itemID)
    toyInfoCache[itemID] = info or false
    return info
end

function Utils.PlayerHasToyCached(itemID)
    local cached = playerToyCache[itemID]
    if cached ~= nil then
        return cached
    end
    local has = PlayerHasToy(itemID)
    playerToyCache[itemID] = has
    return has
end

--------------------
--- 框体
--------------------

local INVALID_OVERLAY = {
    SetItemFromLocation = function() end,
    SetItemFromLink = function() end
}

function Utils.GetItemInfoOverlay(frame, type)
    if type == false then
        -- 禁止显示
        if frame.ItemInfoOverlay then
            ItemInfoOverlay:GetModule("itemInfoOverlay"):ReleaseItemInfoOverlay(frame)
        end

        frame.ItemInfoOverlay = false
        return INVALID_OVERLAY
    elseif frame.ItemInfoOverlay then
        if type and not frame.ItemInfoOverlay.type then
            frame.ItemInfoOverlay.type = type
        end

        if frame.ItemInfoOverlay.type == type then
            return frame.ItemInfoOverlay
        else
            return INVALID_OVERLAY
        end

    elseif type == nil and frame.ItemInfoOverlay == false then
        return INVALID_OVERLAY
    else
        local overlay = ItemInfoOverlay:GetModule("itemInfoOverlay"):CreateItemInfoOverlay(frame)
        overlay.type = type
        return overlay
    end
end

-- 没有 C_TooltipInfo 的客户端(熊猫人/经典旧世)读不到提示行里的绑定类型, 只能从物品数据推断:
--   传家宝(品质 7)在整个账号内通用, 等同正式服的"战团绑定"
--   bindType 2 = 装备后绑定, 3 = 使用后绑定; 7/8 是客户端里账号级绑定的取值
local HEIRLOOM_QUALITY = (Enum.ItemQuality and Enum.ItemQuality.Heirloom) or 7

function Utils.GetItemBindingFromItemInfo(bindType, itemQuality)
    if itemQuality == HEIRLOOM_QUALITY or bindType == 7 or bindType == 8 then
        return "account"
    end
    if bindType == 2 then
        return "equip"
    end
    if bindType == 3 then
        return "wue"
    end
end

--------------------
--- 设置界面预览
--------------------
-- 经典服的 ItemButtonMixin 只有 SetItemLocation/GetItemLocation, 没有 SetItemButtonTexture
-- 与 SetItemButtonQuality; 同名全局函数仍然在, 所以方法取不到时退回全局形式调用
local function CallItemButton(name, button, ...)
    local method = button[name]
    if method then
        return method(button, ...)
    end

    local func = rawget(_G, name)
    if func then
        return func(button, ...)
    end
end

-- 用指定链接填充设置界面预览: 物品数据载入后按真实物品同步图标与品质
-- itemID 存在时按 ID 创建 Item 对象 (比解析链接更稳妥), 链接用于读取完整数据(附魔/宝石等)
function Utils.SetPreviewItemFromLink(overlay, button, link, itemID)
    local item = itemID and Item:CreateFromItemID(itemID) or Item:CreateFromItemLink(link)
    item:ContinueOnItemLoad(function()
        local _, _, quality, _, _, _, _, _, _, icon = Compat.API.GetItemInfo(link)

        if icon then
            CallItemButton("SetItemButtonTexture", button, icon)
        end
        if quality then
            CallItemButton("SetItemButtonQuality", button, quality)
        end

        overlay:SetItemFromLink(link)
    end)
end

--------------------
--- 链接解析
--------------------
function Utils.GetLinkTypeAndID(link)
    -- 返回: 链接分类, 元数据, ID, 显示内容
    return strmatch(link, "\124c[\\a-zA-Z0-9:]+\124H([A-Za-z]+):(([0-9]+):[^\124]+)\124h(%b[])\124h\124r")
end

local ITEM_LINK_FORMAT = {
    "itemID",
    "enchantID",
    "gemID1",
    "gemID2",
    "gemID3",
    "gemID4",
    "suffixID",
    "uniqueID",
    "linkLevel",
    "specializationID",
    "modifierMask",
    "itemContext",
    { "bonusIDs", 1 },
    { "modifiers", 2, true },
    { "relic1BonuIDs", 1 },
    { "relic2BonuIDs", 1 },
    { "relic3BonuIDs", 1 },
    { "crafterGUID", "string" },
    "extraEnchantID"
}

function Utils.GetItemLinkDataTable(link)
    local linkType, meta, id, name = Utils.GetLinkTypeAndID(link)
    if linkType == "item" then
        local splited = { strsplit(":", meta) }
        local table = {}

        local i = 1
        for _, data in ipairs(ITEM_LINK_FORMAT) do
            if type(data) == "string" then
                table[data] = tonumber(splited[i])
            elseif type(data) == "table" then
                if type(data[2]) == "number" then
                    local num = tonumber(splited[i])
                    if num and num > 0 then
                        table[data[1]] = {}
                        for j = 1, num do
                            local key = (data[3] and tonumber(splited[i + 1])) or j

                            if data[2] == 1 then
                                table[data[1]][key] = tonumber(splited[i + 1])
                            else
                                table[data[1]][key] = {}
                                for k = 1, data[2] do
                                    table[data[1]][key][k] = tonumber(splited[i + k])
                                end
                            end
                            i = i + data[2]
                        end
                    end
                elseif data[2] == "string" then
                    table[data[1]] = splited[i]
                end
            end
            i = i + 1
        end
        return table
    end
end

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
            elseif PVP_ITEM_LEVEL_TOOLTIP_PATTERN and not pvpItemLevel and line.leftText:match(PVP_ITEM_LEVEL_TOOLTIP_PATTERN) then
                pvpItemLevel = line.leftText:match(PVP_ITEM_LEVEL_TOOLTIP_PATTERN)
            end
        end

        return tonumber(itemLevel), tonumber(currentItemLevel), tonumber(pvpItemLevel)
    end
end

-- 装等兜底: 部分客户端(如无限)的物品提示不显示物品等级, 提示里取不到时改从物品数据取
-- 顺序: 具体物品位置的当前装等 -> 详细物品装等(计入升级/传家宝缩放) -> 物品基础信息兜底
function Utils.GetItemLevelFallback(itemLink, itemLocation)
    local GetCurrentItemLevel = Compat.API.GetCurrentItemLevel
    if itemLocation and GetCurrentItemLevel then
        local ok, itemLevel = pcall(GetCurrentItemLevel, itemLocation)
        if ok and itemLevel and itemLevel > 0 then
            return itemLevel
        end
    end

    local GetDetailedItemLevelInfo = Compat.API.GetDetailedItemLevelInfo
    if itemLink and GetDetailedItemLevelInfo then
        local ok, itemLevel = pcall(GetDetailedItemLevelInfo, itemLink)
        if ok and itemLevel and itemLevel > 0 then
            return itemLevel
        end
    end

    local GetItemInfo = Compat.API.GetItemInfo
    if itemLink and GetItemInfo then
        local _, _, _, itemLevel = GetItemInfo(itemLink)
        if itemLevel and itemLevel > 0 then
            return itemLevel
        end
    end
end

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

-- 由各槽位数据统一计算平均装等, 同时产出普通与 PvP 平均装等
-- slots[slotID] = { itemLevel = 普通装等, pvpItemLevel = PvP 装等(可空), isTwoHand = 是否双手武器 }
-- unit 传入时正式服/熊猫人优先使用客户端平均装等接口
function Utils.CalculateAverageItemLevel(slots, unit)
    slots = slots or {}

    local averageItemLevel
    if unit and (Compat.Caps.IS_STANDARD or Compat.Caps.IS_MISTS) then
        local GetInspectItemLevel = Compat.API.GetInspectItemLevel
        if GetInspectItemLevel then
            local ok, itemLevel = pcall(GetInspectItemLevel, unit)
            if ok and itemLevel and itemLevel > 0 then
                averageItemLevel = itemLevel
            end
        end
    end

    return averageItemLevel or SumSlotAverage(slots, false), SumSlotAverage(slots, true)
end

local function ReadUnitSlotInfo(unit, slot)
    local itemLink = GetInventoryItemLink(unit, slot)
    if not itemLink then
        return nil
    end

    local GetInventoryItemTooltipInfo = Compat.API.GetInventoryItemTooltipInfo
    local tooltipInfo = GetInventoryItemTooltipInfo and GetInventoryItemTooltipInfo(unit, slot)
    local itemLevel, _, pvpItemLevel = Utils.GetItemLevelFromTooltipInfo(tooltipInfo)
    itemLevel = itemLevel or Utils.GetItemLevelFallback(itemLink)
    if not itemLevel then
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
    for _, slot in ipairs(AVERAGE_ARMOR_SLOTS) do
        slots[slot] = ReadUnitSlotInfo(unit, slot)
    end

    local rangedSlotID = Utils.GetRangedSlotID()
    if rangedSlotID then
        slots[rangedSlotID] = ReadUnitSlotInfo(unit, rangedSlotID)
    end

    slots[16] = ReadUnitSlotInfo(unit, 16)
    slots[17] = ReadUnitSlotInfo(unit, 17)
    return slots
end

function Utils.GetUnitAverageItemLevel(unit)
    if not unit then
        return nil
    end

    -- 正式服/熊猫人接口可用时直接返回, 不扫描全部槽位 (调用方只需要普通平均装等)
    if Compat.Caps.IS_STANDARD or Compat.Caps.IS_MISTS then
        local GetInspectItemLevel = Compat.API.GetInspectItemLevel
        if GetInspectItemLevel then
            local ok, itemLevel = pcall(GetInspectItemLevel, unit)
            if ok and itemLevel and itemLevel > 0 then
                return itemLevel
            end
        end
    end

    local slots = CollectUnitSlotInfo(unit)
    -- 返回未取整的平均值: 装备总览按一位小数显示, 鼠标提示与观察面板按整数显示,
    -- 取整交给调用方, 免得两处显示被同一套舍入规则绑死
    return (Utils.CalculateAverageItemLevel(slots))
end

-- 物品属性: 由各版本的属性接口提供 (正式服 C_Item.GetItemStats, 5.x 为全局 GetItemStats)
-- 不从鼠标提示里解析数值: 两端客户端的提示文案都不统一 (正式服的附魔只给名称不给数值,
-- 经典旧世多为"装备: 提高XXX的效果最多XX点"这类描述), 逐行正则既拿不全也容易误判
function Utils.GetItemStats(itemLink)
    if not itemLink then
        return nil
    end

    local GetItemStats = Compat.API.GetItemStats
    if not GetItemStats then
        return nil
    end

    -- 多数客户端直接吃链接; 少数要求传一个空表让它填, 两种签名都试一次
    local apiStats
    local ok, result = pcall(GetItemStats, itemLink)
    if ok and type(result) == "table" then
        apiStats = result
    else
        local container = {}
        local ok2 = pcall(GetItemStats, itemLink, container)
        if ok2 and next(container) then
            apiStats = container
        end
    end

    if not apiStats then
        return nil
    end

    local stats, primaryStat
    for stat, value in pairs(apiStats) do
        if type(stat) == "string" and type(value) == "number" then
            stats = stats or {}
            stats[stat] = value

            -- 5.x 的战斗属性键不带 _SHORT 后缀 (ITEM_MOD_CRIT_RATING / ITEM_MOD_HIT_RATING 等),
            -- 而属性行统一按 _SHORT 写, 这里把两种写法互相当别名补一份, 下游按固定键取即可
            if strfind(stat, "^ITEM_MOD_") then
                local alias = strfind(stat, "_SHORT$") and strsub(stat, 1, -7) or (stat.."_SHORT")
                if stats[alias] == nil then
                    stats[alias] = value
                end
            end

            -- 主属性: 力量/敏捷/智力 里数值最高的那项 (单件装备通常只有一项)
            if stat == "ITEM_MOD_STRENGTH_SHORT" or stat == "ITEM_MOD_AGILITY_SHORT" or stat == "ITEM_MOD_INTELLECT_SHORT" then
                if value > 0 and (not primaryStat or value > stats[primaryStat]) then
                    primaryStat = stat
                end
            end
        end
    end

    return stats, primaryStat
end

--- 属性行的标签文案: 不同版本里属性键带不带 _SHORT 不一致, 两种写法都试一次
-- _SHORT 优先: 不带后缀的那份在新版客户端里是带占位符的长句
-- (无限服的 "每五秒回复 %s 点法力值"), 直接当标签会又长又留着 %s
function Utils.GetStatLabel(key)
    if type(key) ~= "string" then
        return nil
    end

    local shortKey = strfind(key, "_SHORT$") and key or (key.."_SHORT")
    local label = _G[shortKey]
    if label then
        return label
    end

    return _G[key]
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

function Utils.GetColoredItemLevelText(itemLevel, itemLink, isPvP)
    -- 低装等染色在原实现里排在品质色与升级轨道色之后, 是最后一次无条件覆盖,
    -- 所以提前判定并直接返回, 结果与"先算完其它颜色再覆盖"完全一致, 只是省掉那串无用计算。
    -- 先用平均装等做纯算术预筛, 只有真的低装等时才去查品质, 避免命中路径产生额外的 API 调用。
    if type(itemLevel) == "number"
        and ItemInfoOverlay:GetConfig("color.itemLevel.lowLevel")
        and itemLevel < select(1, GetCachedAverageItemLevel()) - ItemInfoOverlay:GetConfig("color.itemLevel.lowLevel.threshold")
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
    local cached = coloredItemLevelCache[cacheKey]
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
            isPvP = isPvP,
            itemQuality = itemQuality,
            classID = classID,
            subclassID = subclassID,
        }, r, g, b)
    end

    local prefix = format("|cff%02x%02x%02x", r * 255, g * 255, b * 255)

    -- 物品数据还没进客户端缓存时 (GetItemInfo 返回 nil) 颜色只是兜底值, 不写入缓存以免被固化
    if itemName then
        coloredItemLevelCache[cacheKey] = prefix
    end

    return prefix..tostring(itemLevel).."|r"
end

-- 属性递减计算 (装等 -> 属性百分比) 是正式服专有的换算曲线, 实现在 Flavors/Standard/Utils.lua
-- 调用点需要判空: Utils.CalculateStatsRatings / Utils.GetCombatStatsRatings 在无限服不存在

--------------------
--- 装备信息数据
--------------------
local PRELOAD_UNIQUENESS_LINKS = {
    "|cnIQ4:|Hitem:215134::::::::80:102::13:1:3524:2:40:1277:38:4:::::|h[这是个\"装备唯一: 美化\"物品]|h|r"
}

local UNIQUENESS_NAMES = {}

function Utils.GetItemUniquenessByID(itemInfo)
    local GetItemIDForItemInfo = Compat.API.GetItemIDForItemInfo
    local id = GetItemIDForItemInfo and GetItemIDForItemInfo(itemInfo)
    if id and DOUBLE_UNIQUENESS_DATABASE[id] and UNIQUENESS_NAMES[DOUBLE_UNIQUENESS_DATABASE[id][2]] then
        return true, UNIQUENESS_NAMES[DOUBLE_UNIQUENESS_DATABASE[id][2]], DOUBLE_UNIQUENESS_DATABASE[id][1], DOUBLE_UNIQUENESS_DATABASE[id][2]
    end

    local GetItemUniquenessByID = Compat.API.GetItemUniquenessByID
    return GetItemUniquenessByID and GetItemUniquenessByID(itemInfo)
end

local NO_ITEM_LEVEL_EQUIP_LOCS = {
    INVTYPE_BODY = true,        -- 衬衣
    INVTYPE_TABARD = true,      -- 战袍
}

function Utils.ShouldDisplayItemLevel(itemEquipLoc)
    return not NO_ITEM_LEVEL_EQUIP_LOCS[itemEquipLoc]
end

function Utils.ItemCanEnchant(itemLevel, itemEquipLoc)
    local EQUIP_LOC_CAN_ENCHANT = Utils.EquipLocCanEnchant
    if not itemLevel then
        return false
    end

    if type(EQUIP_LOC_CAN_ENCHANT[itemEquipLoc]) == "table" then
        local minLevel = EQUIP_LOC_CAN_ENCHANT[itemEquipLoc][1]
        local maxLevel = EQUIP_LOC_CAN_ENCHANT[itemEquipLoc][2]
        return itemLevel >= minLevel and itemLevel <= maxLevel
    elseif type(EQUIP_LOC_CAN_ENCHANT[itemEquipLoc]) == "function" then
        return EQUIP_LOC_CAN_ENCHANT[itemEquipLoc](itemLevel)
    elseif EQUIP_LOC_CAN_ENCHANT[itemEquipLoc] then
        return true
    else
        return false
    end
end



-- 插槽数量计算 (Utils.ItemMaxSockets) 是正式服专有实现, 见 Flavors/Standard/Utils.lua
-- 调用点需要判空, 或用 Compat.Caps.HAS_ITEM_SOCKETS 判断

local PREFERRED_ARMOR_TYPE_BY_CLASS = {
    WARRIOR = Enum.ItemArmorSubclass.Plate,
    PALADIN = Enum.ItemArmorSubclass.Plate,
    HUNTER = Enum.ItemArmorSubclass.Mail,
    ROGUE = Enum.ItemArmorSubclass.Leather,
    PRIEST = Enum.ItemArmorSubclass.Cloth,
    DEATHKNIGHT = Enum.ItemArmorSubclass.Plate,
    SHAMAN = Enum.ItemArmorSubclass.Mail,
    MAGE = Enum.ItemArmorSubclass.Cloth,
    WARLOCK = Enum.ItemArmorSubclass.Cloth,
    MONK = Enum.ItemArmorSubclass.Leather,
    DRUID = Enum.ItemArmorSubclass.Leather,
    DEMONHUNTER = Enum.ItemArmorSubclass.Leather,
    EVOKER = Enum.ItemArmorSubclass.Mail,
}

local PREFERRED_ARMOR_TYPE = PREFERRED_ARMOR_TYPE_BY_CLASS[select(2, UnitClass("player"))]

function Utils.IsPreferredArmorType(classID, subclassID, itemEquipLoc)
    if PREFERRED_ARMOR_TYPE then
        if classID == 4 and subclassID >= 1 and subclassID <= 4 then
            if itemEquipLoc == "INVTYPE_CLOAK" then
                -- 披风总是布甲, 排除
                return true
            else
                return PREFERRED_ARMOR_TYPE == subclassID
            end
        else
            return true
        end
    else
        -- 未知偏好类型
        return true
    end
end

function Utils:AfterLogin()
    if Utils.UpdateCombatStatsRatings then
        Utils.UpdateCombatStatsRatings()
    end
    if Utils.UpdateMasteryCoefficient then
        Utils.UpdateMasteryCoefficient()
    end

    -- 预载入装备唯一信息名称
    local GetItemUniquenessByID = Compat.API.GetItemUniquenessByID
    if GetItemUniquenessByID then
        for _, link in ipairs(PRELOAD_UNIQUENESS_LINKS) do
            local isUnique, limitCategoryName, limitCategoryCount, limitCategoryID = GetItemUniquenessByID(link)
            if limitCategoryID and limitCategoryName then
                UNIQUENESS_NAMES[limitCategoryID] = limitCategoryName
            end
        end
    end

    -- 换装/学习玩具时使对应缓存失效
    self:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
    self:RegisterEvent("NEW_TOY_ADDED")
end

function Utils:PLAYER_EQUIPMENT_CHANGED()
    -- 换装会影响平均装等(低装等染色基准)与升级信息
    Utils.InvalidateItemCaches()
end

function Utils:NEW_TOY_ADDED()
    wipe(toyInfoCache)
    wipe(playerToyCache)
end

function Utils:PLAYER_LEVEL_CHANGED()
    if Utils.UpdateCombatStatsRatings then
        Utils.UpdateCombatStatsRatings()
    end
end
Utils:RegisterEvent("PLAYER_LEVEL_CHANGED")

--------------------
--- 客户端能力探测
--------------------

-- 远程/圣物栏位的槽位号: 由 Compat 统一探测并缓存
function Utils.GetRangedSlotID()
    return Compat.Caps.RANGED_SLOT_ID
end

--------------------
--- 暴雪界面兼容
--------------------

-- 观察面板装备栏刷新钩子
-- 12.1.7 起 InspectPaperDollFrame_UpdateButtons 等全局函数改为 InspectPaperDollFrameMixin 的方法,
-- XML 的 mixin 会把方法复制到框体本身, 因此优先钩住 InspectPaperDollFrame 上的同名方法
function Utils.HookInspectPaperDollUpdate(callback)
    local inspectFrame = _G.InspectPaperDollFrame
    if inspectFrame and type(inspectFrame.UpdateButtons) == "function" then
        hooksecurefunc(inspectFrame, "UpdateButtons", callback)
    elseif _G.InspectPaperDollFrameMixin and type(_G.InspectPaperDollFrameMixin.UpdateButtons) == "function" then
        hooksecurefunc(_G.InspectPaperDollFrameMixin, "UpdateButtons", callback)
    elseif type(_G.InspectPaperDollFrame_UpdateButtons) == "function" then
        hooksecurefunc("InspectPaperDollFrame_UpdateButtons", callback)
    else
        -- 未知版本, 无法挂钩
        return false
    end

    return true
end
