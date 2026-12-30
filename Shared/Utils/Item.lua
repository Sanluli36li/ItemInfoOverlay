local ADDON_NAME, ItemInfoOverlay = ...

local Utils = ItemInfoOverlay:GetModule("utils")
local Compat = ItemInfoOverlay.Compat

--------------------
--- 物品缓存
--------------------
-- 物品链接里的宝石 ID 缓存 (键为链接; 镶嵌变化会改变链接, 所以不需要失效)
-- 链接只用到 gemID1~gemID3 (gemID4 客户端不使用), 一件装备最多 3 个孔
local itemGemIDsCache = {}
local itemGemIDsCacheCount = 0
local ITEM_GEM_IDS_CACHE_LIMIT = 300
local EMPTY_GEM_IDS = {}

local function GetGemItemID(itemLink, index)
    local GetItemGemID = Compat.API.GetItemGemID
    if GetItemGemID then
        local id = GetItemGemID(itemLink, index)
        if id and id > 0 then
            return id
        end
    end

    -- 部分客户端只能取得宝石链接, 或链接比 ID 更早就绪
    if Compat.API.GetItemGem then
        local _, link = Compat.API.GetItemGem(itemLink, index)
        local id = link and tonumber((link:match("item:(%d+)")))
        if id and id > 0 then
            return id
        end
    end
end

-- 返回只读表, 只缓存查到的宝石 ID。观察时同一链接的部分宝石可能稍后才可用。
function Utils.GetItemGemIDs(itemLink, socketCount)
    if socketCount == 0 then
        return itemGemIDsCache[itemLink] or EMPTY_GEM_IDS
    end
    local gemIDs = itemGemIDsCache[itemLink] or {}
    for i = 1, math.min(socketCount or 3, 3) do
        if not gemIDs[i] then
            gemIDs[i] = GetGemItemID(itemLink, i)
        end
    end

    if not itemGemIDsCache[itemLink] and next(gemIDs) then
        if itemGemIDsCacheCount >= ITEM_GEM_IDS_CACHE_LIMIT then
            wipe(itemGemIDsCache)
            itemGemIDsCacheCount = 0
        end
        itemGemIDsCache[itemLink] = gemIDs
        itemGemIDsCacheCount = itemGemIDsCacheCount + 1
    end
    return gemIDs
end

-- 玩具箱查询缓存 (学习到新玩具时由 NEW_TOY_ADDED 事件失效)
local toyInfoCache = {}
local playerToyCache = {}
local toyInfoCacheCount = 0
local TOY_INFO_CACHE_LIMIT = 500

function Utils.InvalidateToyCaches()
    wipe(toyInfoCache)
    wipe(playerToyCache)
    toyInfoCacheCount = 0
end

function Utils.GetToyInfoCached(itemID)
    local GetToyInfo = Compat.API.GetToyInfo
    if not GetToyInfo or not itemID then
        return nil
    end

    local cached = toyInfoCache[itemID]
    if cached ~= nil then
        return cached or nil
    end

    -- 普通物品也会缓存查询结果, 达到上限后连同对应的收藏状态一起清理。
    if toyInfoCacheCount >= TOY_INFO_CACHE_LIMIT then
        Utils.InvalidateToyCaches()
    end
    local info = GetToyInfo(itemID)
    toyInfoCache[itemID] = info or false
    toyInfoCacheCount = toyInfoCacheCount + 1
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
--- 绑定类型
--------------------
-- GetItemInfo 和提示行使用不同的绑定枚举, 分开映射。旧客户端缺少枚举时用对应数值。
-- 使用后绑定 (OnUse / BindOnUse) 不显示战团标记。
local HEIRLOOM_QUALITY = (Enum.ItemQuality and Enum.ItemQuality.Heirloom) or 7
local ItemBind = Enum.ItemBind or {}
local ITEM_BIND_KINDS = {
    [ItemBind.OnEquip or 2] = "equip",
    [ItemBind.ToWoWAccount or 7] = "account",
    [ItemBind.ToBnetAccount or 8] = "account",
    [ItemBind.ToBnetAccountUntilEquipped or 9] = "wue",
}

local TooltipBinding = Enum.TooltipDataItemBinding or {}
local TOOLTIP_BIND_KINDS = {
    [TooltipBinding.Account or 1] = "account",
    [TooltipBinding.BnetAccount or 2] = "account",
    [TooltipBinding.BindToAccount or 4] = "account",
    [TooltipBinding.BindToBnetAccount or 5] = "account",
    [TooltipBinding.BindOnEquip or 7] = "equip",
    [TooltipBinding.AccountUntilEquipped or 9] = "wue",
    [TooltipBinding.BindToAccountUntilEquipped or 10] = "wue",
}

function Utils.GetItemBindingFromItemInfo(bindType, itemQuality)
    if itemQuality == HEIRLOOM_QUALITY then
        return "account"
    end
    return ITEM_BIND_KINDS[bindType]
end

-- 提示行反映这件物品当前的绑定状态, 例如已灵魂绑定的装绑物品不能再标成装绑。
function Utils.GetItemBindingKind(bonding, bindType, itemQuality)
    if bonding ~= nil then
        return TOOLTIP_BIND_KINDS[bonding]
    end
    return Utils.GetItemBindingFromItemInfo(bindType, itemQuality)
end

--------------------
--- 物品属性
--------------------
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

-- 属性递减计算 (装等 -> 属性百分比) 是正式服专有的换算曲线, 实现在 Flavors/Standard/Utils.lua
-- 调用点需要判空: Utils.CalculateStatsRatings / Utils.GetCombatStatsRatings 在无限服不存在

--------------------
--- 装备信息数据
--------------------
-- 双唯一物品
-- (除了"装备唯一"外, 还有其他"装备唯一: XXX"限制的物品
-- 由于暴雪API的限制, 此类物品在 C_Item.GetItemUniquenessByID 中无法获取第二个装备唯一条目)
local DOUBLE_UNIQUENESS_DATABASE = {
    [215133] = {2, 512},    -- 知己之矶
    [241140] = {2, 512},    -- 艾泽拉斯的祝福印戒
    [251513] = {2, 512},    -- 神灵崇拜者的指环
}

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
    if GetItemUniquenessByID then
        return GetItemUniquenessByID(itemInfo)
    end
end

-- 预载入装备唯一信息名称, 由 AfterLogin 调用
function Utils.PreloadUniquenessInfo()
    local GetItemUniquenessByID = Compat.API.GetItemUniquenessByID
    if GetItemUniquenessByID then
        for _, link in ipairs(PRELOAD_UNIQUENESS_LINKS) do
            local _, limitCategoryName, _, limitCategoryID = GetItemUniquenessByID(link)
            if limitCategoryID and limitCategoryName then
                UNIQUENESS_NAMES[limitCategoryID] = limitCategoryName
            end
        end
    end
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

-- 角色面板和装备总览共用。hasEnchant 和 socketCount 为 nil 表示数据未知。
-- 这里只统计已有的孔, 正式服的额外打孔提示由 Utils.ItemMaxSockets 单独计算。
function Utils.GetItemEnhancements(itemLink, tooltipInfo, itemReady, includeSockets)
    local info = {}
    if not itemReady or not itemLink then
        return info
    end

    if tooltipInfo and tooltipInfo.lines then
        for _, line in ipairs(tooltipInfo.lines) do
            if line.type == Enum.TooltipDataLineType.ItemEnchantmentPermanent then
                info.hasEnchant = true
                info.enchantText = line.leftText
            elseif line.type == Enum.TooltipDataLineType.GemSocket then
                info.socketLines = info.socketLines or {}
                info.socketLines[#info.socketLines + 1] = line
            end
        end
    end

    -- 只读取链接前几个字段。显式空字段或 0 表示无附魔, 链接不完整时不报缺失。
    local fields = itemLink:match("item:%d+:([^|]+)")
    local enchant, gem1, gem2, gem3
    if fields then
        enchant, gem1, gem2, gem3 = strsplit(":", fields, 5)
        local enchantID = enchant == "" and 0 or tonumber(enchant)
        if not info.hasEnchant and enchantID and enchantID >= 0 then
            info.hasEnchant = enchantID > 0
        end
    end

    if not includeSockets or not Compat.Caps.HAS_ITEM_SOCKETS then
        return info
    end

    if info.socketLines then
        info.socketCount = #info.socketLines
    elseif Compat.API.GetItemNumSockets then
        info.socketCount = Compat.API.GetItemNumSockets(itemLink)
    end

    -- 链接只能证明某个孔已镶嵌, 不能推断总孔数。与已镶嵌位置冲突时保留未知。
    gem1 = (tonumber(gem1) or 0) > 0
    gem2 = (tonumber(gem2) or 0) > 0
    gem3 = (tonumber(gem3) or 0) > 0
    local lastGem = gem3 and 3 or gem2 and 2 or gem1 and 1 or 0
    local limit = info.socketCount and math.max(info.socketCount, lastGem)
    info.gemIDs = Utils.GetItemGemIDs(itemLink, limit)
    info.gemCount = 0
    for i = 1, 3 do
        local line = info.socketLines and info.socketLines[i]
        if info.gemIDs[i] or (line and line.gemIcon) or select(i, gem1, gem2, gem3) then
            info.gemCount = info.gemCount + 1
            if info.socketCount and i > info.socketCount then
                info.socketCount = nil
            end
        end
    end
    return info
end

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