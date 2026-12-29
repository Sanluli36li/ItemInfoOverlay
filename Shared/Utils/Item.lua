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

-- 玩具箱查询缓存 (学习到新玩具时由 NEW_TOY_ADDED 事件失效)
local toyInfoCache = {}
local playerToyCache = {}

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

function Utils.InvalidateToyCaches()
    wipe(toyInfoCache)
    wipe(playerToyCache)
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

-- 把提示行里的绑定枚举与物品数据回退统一归成 account/equip/wue:
-- 正式服枚举在不同资料片改过命名, 这里兼容新旧别名; 没有提示数据的客户端退回物品数据推断
function Utils.GetItemBindingKind(bonding, bindType, itemQuality)
    if bonding then
        local bindingEnum = Enum.TooltipDataItemBinding
        if bindingEnum then
            if bonding == bindingEnum.Account
                or bonding == bindingEnum.BnetAccount
                or bonding == bindingEnum.BindToBnetAccount
            then
                return "account"
            elseif bonding == bindingEnum.AccountUntilEquipped
                or bonding == bindingEnum.BindToAccountUntilEquipped
            then
                return "wue"
            elseif bonding == bindingEnum.BindOnEquip then
                return "equip"
            end
        end
        return nil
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