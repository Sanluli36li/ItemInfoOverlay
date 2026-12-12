local ADDON_NAME, ItemInfoOverlay = ...

local Utils = ItemInfoOverlay:NewModule("utils")

--------------------
--- 数据库
--------------------

-- BonusID
-- 一些物品使用 BonusID 区分物品升级路线
local BONUS_ID_DATABASE = {
    -- 至暗之夜第一赛季
    [13653] = { trackStringID = TRACK_STRING_ID_HERO, season = 34 },    -- 晋升虚空锻造: 英雄
    [13654] = { trackStringID = TRACK_STRING_ID_MYTH, season = 34 },    -- 晋升虚空锻造: 史诗
}

-- 双唯一物品
-- (除了"装备唯一"外, 还有其他"装备唯一: XXX"限制的物品
-- 由于暴雪API的限制, 此类物品在 C_Item.GetItemUniquenessByID 中无法获取第二个装备唯一条目)
local DOUBLE_UNIQUENESS_DATABASE = {
    [215133] = {2, 512},    -- 知己之矶
    [241140] = {2, 512},    -- 艾泽拉斯的祝福印戒
    [251513] = {2, 512},    -- 神灵崇拜者的指环
}

local EQUIP_LOC_CAN_ENCHANT_BY_PROJECT_ID = {
    retail = {
        INVTYPE_HEAD = {120, 999},      -- 头部 (至暗之夜 120+)
        INVTYPE_NECK = {0, 120},        -- 颈部
        INVTYPE_SHOULDER = true,        -- 肩部 (至暗之夜 120+)
        INVTYPE_CLOAK = {0, 170},       -- 背部
        INVTYPE_CHEST = true,           -- 胸部
        INVTYPE_ROBE = true,            -- 胸部 (长袍)
        INVTYPE_WRIST = {0, 170},       -- 手腕
        INVTYPE_HAND = {0, 120},        -- 手部
        INVTYPE_WAIST = false,          -- 腰部
        INVTYPE_LEGS = true,            -- 腿部
        INVTYPE_FEET = true,            -- 脚部
        INVTYPE_FINGER = true,          -- 手指
        INVTYPE_WEAPON = true,          -- 武器
        INVTYPE_RANGED = true,          -- 远程武器
        INVTYPE_2HWEAPON = true,        -- 双手武器
        INVTYPE_WEAPONMAINHAND = true,  -- 主手武器
        INVTYPE_WEAPONOFFHAND = true,   -- 副手武器
        INVTYPE_RANGEDRIGHT = true,     -- 远程武器
        INVTYPE_SHIELD = {0, 120},      -- 盾牌
        INVTYPE_HOLDABLE = {0, 120},    -- 副手
    },
    forever = {
        INVTYPE_HEAD = true,            -- 头部
        INVTYPE_NECK = true,            -- 颈部
        INVTYPE_SHOULDER = false,       -- 肩部
        INVTYPE_CLOAK = true,           -- 背部
        INVTYPE_CHEST = true,           -- 胸部
        INVTYPE_ROBE = true,            -- 胸部 (长袍)
        INVTYPE_WRIST = true,           -- 手腕
        INVTYPE_HAND = true,            -- 手部
        INVTYPE_WAIST = false,          -- 腰部
        INVTYPE_LEGS = true,            -- 腿部
        INVTYPE_FEET = true,            -- 脚部
        INVTYPE_FINGER = false,         -- 手指
        INVTYPE_WEAPON = true,          -- 武器
        INVTYPE_RANGED = true,          -- 远程武器
        INVTYPE_2HWEAPON = true,        -- 双手武器
        INVTYPE_WEAPONMAINHAND = true,  -- 主手武器
        INVTYPE_WEAPONOFFHAND = true,   -- 副手武器
        INVTYPE_RANGEDRIGHT = true,     -- 远程武器
        INVTYPE_HOLDABLE = false,    -- 副手
        INVTYPE_SHIELD = true,          -- 盾牌
    }
}

local EQUIP_LOC_CAN_ENCHANT

if ItemInfoOverlay.IsMainlineClient then
    EQUIP_LOC_CAN_ENCHANT = EQUIP_LOC_CAN_ENCHANT_BY_PROJECT_ID.retail
elseif ItemInfoOverlay.IsForever then
    EQUIP_LOC_CAN_ENCHANT = EQUIP_LOC_CAN_ENCHANT_BY_PROJECT_ID.forever
else
    EQUIP_LOC_CAN_ENCHANT = {}
end

-- 添加插槽用的物品
local SOCKET_SETTING_ITEMS = {
    [213777] = {213777, "professions"},  -- 卓越珠宝师的底座(珠宝加工)
    -- 至暗之夜 S2
    [275707] = {275707, "greatVault"},  -- 毒瘴珠宝镶嵌器(宏伟宝库)
    [276187] = {276187, "pvp"},         -- 烈毒珠宝师的底座(PvP)
    -- 至暗之夜 S1
    [263897] = {263897, "greatVault"},  -- 光耀珠宝镶嵌器(宏伟宝库)
    [257535] = {257535, "pvp"},         -- 星河珠宝师的底座(PvP)
}

-- 物品插槽最大数量
local EQUIP_LOC_MAX_SOCKETS = {
    expansion = {   -- 资料片中添加插槽的物品
        [LE_EXPANSION_DRAGONFLIGHT] = {
            -- 多层勋章镶嵌底座 已被移除
            -- INVTYPE_NECK = { 3, 192994 }
        },
        [LE_EXPANSION_WAR_WITHIN] = {
            INVTYPE_NECK = { 2, SOCKET_SETTING_ITEMS[213777], false },
            INVTYPE_FINGER = { 2, SOCKET_SETTING_ITEMS[213777], false }
        },
    },
    season = {      -- 赛季内有效的添加插槽的物品
        [37] = {
            minItemLevel = 266,
            -- 至暗之夜S2
            INVTYPE_HEAD = { 1, SOCKET_SETTING_ITEMS[275707], SOCKET_SETTING_ITEMS[257535] },
            INVTYPE_WAIST = { 1, SOCKET_SETTING_ITEMS[275707], SOCKET_SETTING_ITEMS[257535] },
            INVTYPE_WRIST = { 1, SOCKET_SETTING_ITEMS[275707], SOCKET_SETTING_ITEMS[257535] },
        },
        [34] = {
            minItemLevel = 220,
            -- 至暗之夜S1 /星河珠宝师的底座(PvP)
            INVTYPE_HEAD = { 1, SOCKET_SETTING_ITEMS[263897], SOCKET_SETTING_ITEMS[257535] },
            INVTYPE_WAIST = { 1, SOCKET_SETTING_ITEMS[263897], SOCKET_SETTING_ITEMS[257535] },
            INVTYPE_WRIST = { 1, SOCKET_SETTING_ITEMS[263897], SOCKET_SETTING_ITEMS[257535] },
        }
    }
}

--------------------
--- 计算结果缓存
--------------------
-- 装等染色文本缓存 (键为物品链接+装等; 升级/附魔/宝石都会改变链接, 天然不存在脏数据)
local coloredItemLevelCache = {}
local itemUpgradeInfoCache = {}
local averageItemLevelCache = nil
local toyInfoCache = {}
local playerToyCache = {}

function Utils.InvalidateItemCaches()
    wipe(coloredItemLevelCache)
    wipe(itemUpgradeInfoCache)
    averageItemLevelCache = nil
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
    local info = C_ToyBox.GetToyInfo(itemID)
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

local INVAILD_OVERLAY = {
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
        return INVAILD_OVERLAY
    elseif frame.ItemInfoOverlay then
        if type and not frame.ItemInfoOverlay.type then
            frame.ItemInfoOverlay.type = type
        end

        if frame.ItemInfoOverlay.type == type then
            return frame.ItemInfoOverlay
        else
            return INVAILD_OVERLAY
        end

    elseif type == nil and frame.ItemInfoOverlay == false then
        return INVAILD_OVERLAY
    else
        local overlay = ItemInfoOverlay:GetModule("itemInfoOverlay"):CreateItemInfoOverlay(frame)
        overlay.type = type
        return overlay
    end
end

--------------------
--- 设置界面预览
--------------------
-- 用指定链接填充设置界面预览: 物品数据载入后按真实物品同步图标与品质
-- itemID 存在时按 ID 创建 Item 对象 (比解析链接更稳妥), 链接用于读取完整数据(附魔/宝石等)
function Utils.SetPreviewItemFromLink(overlay, button, link, itemID)
    local item = itemID and Item:CreateFromItemID(itemID) or Item:CreateFromItemLink(link)
    item:ContinueOnItemLoad(function()
        local _, _, quality, _, _, _, _, _, _, icon = C_Item.GetItemInfo(link)

        if icon then
            button:SetItemButtonTexture(icon)
        end
        if quality then
            button:SetItemButtonQuality(quality)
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
local PVP_ITEM_LEVEL_TOOLTIP_PATTERN = PVP_ITEM_LEVEL_TOOLTIP:gsub("%%d", "(%%d+)")

function Utils.GetItemLevelFromTooltipInfo(tooltipInfo)
    if tooltipInfo and tooltipInfo.lines then
        local itemLevel, currentItemLevel, pvpItemLevel
        for _, line in ipairs(tooltipInfo.lines) do
            if line.type == Enum.TooltipDataLineType.ItemLevel then
                itemLevel = line.actualItemLevel or line.itemLevel
                currentItemLevel = line.itemLevel
            elseif not pvpItemLevel and line.leftText:match(PVP_ITEM_LEVEL_TOOLTIP_PATTERN) then
                pvpItemLevel = line.leftText:match(PVP_ITEM_LEVEL_TOOLTIP_PATTERN)
            end
        end

        return tonumber(itemLevel), tonumber(currentItemLevel), tonumber(pvpItemLevel)
    end
end

-- 装等兜底: 部分客户端(如无限)的物品提示不显示物品等级, 提示里取不到时改从物品数据取
function Utils.GetItemLevelFallback(itemLink, itemLocation)
    if itemLocation then
        local ok, itemLevel = pcall(C_Item.GetCurrentItemLevel, itemLocation)
        if ok and itemLevel and itemLevel > 0 then
            return itemLevel
        end
    end

    if itemLink then
        local _, _, _, itemLevel = C_Item.GetItemInfo(itemLink)
        if itemLevel and itemLevel > 0 then
            return itemLevel
        end
    end
end

-- 从鼠标提示里解析哪些属性: 客户端没有对应 globalstring 的键直接跳过,
-- 否则下面拼正则时的 _G[stat] 会索引 nil
local COLLECT_KEYS = {}
for _, stat in ipairs({
    "ITEM_MOD_STRENGTH_SHORT",          -- 力量
    "ITEM_MOD_AGILITY_SHORT",           -- 敏捷
    "ITEM_MOD_INTELLECT_SHORT",         -- 智力
    "ITEM_MOD_STAMINA_SHORT",           -- 耐力
    "ITEM_MOD_SPIRIT_SHORT",            -- 精神
    "ITEM_MOD_CRIT_RATING_SHORT",       -- 爆击
    "ITEM_MOD_HASTE_RATING_SHORT",      -- 急速
    "ITEM_MOD_MASTERY_RATING_SHORT",    -- 精通
    "ITEM_MOD_VERSATILITY",             -- 全能
    "ITEM_MOD_HIT_RATING_SHORT",        -- 命中
    "ITEM_MOD_ARMOR_PENETRATION_RATING_SHORT", -- 护甲穿透
    "ITEM_MOD_EXPERTISE_RATING_SHORT",  -- 精准
    "ITEM_MOD_RESILIENCE_RATING_SHORT", -- 韧性
    "ITEM_MOD_CR_SPEED_SHORT",          -- 加速
    "ITEM_MOD_CR_LIFESTEAL_SHORT",      -- 吸血
    "ITEM_MOD_CR_AVOIDANCE_SHORT",      -- 闪避
}) do
    if _G[stat] then
        COLLECT_KEYS[#COLLECT_KEYS + 1] = stat
    end
end

function Utils.GetItemStatsFromTooltipInfo(tooltipInfo)
    if tooltipInfo and tooltipInfo.lines then
        local primaryStat
        local stats = {}

        for _, line in ipairs(tooltipInfo.lines) do
            local lineText = line.leftText:gsub("[, ]", "")
            for i, stat in ipairs(COLLECT_KEYS) do
                local value = tonumber(lineText:match("%+([0-9]+)".._G[stat]:gsub(" ", "")))
                local color = line.leftColor:GenerateHexColorNoAlpha()

                if value and color ~= "808080" then
                    if not primaryStat and line.type == Enum.TooltipDataLineType.None and (stat == "ITEM_MOD_STRENGTH_SHORT" or stat == "ITEM_MOD_AGILITY_SHORT" or stat == "ITEM_MOD_INTELLECT_SHORT") then
                        primaryStat = stat
                    end

                    stats[stat] = (stats[stat] or 0) + value
                end
            end
        end
        return stats, primaryStat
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

local TRACK_STRING_ID_MYTH = 978
local TRACK_STRING_ID_HERO = 974
local TRACK_STRING_ID_CHAMPION = 973
local TRACK_STRING_ID_VETERAN = 972
local TRACK_STRING_ID_ADVENTURER = 971
local TRACK_STRING_ID_EXPLORER = 970


function Utils.GetColoredItemLevelText(itemLevel, itemLink, isPvP)
    local cacheKey = itemLink.."|"..tostring(itemLevel)..(isPvP and "|P" or "")
    local cached = coloredItemLevelCache[cacheKey]
    if cached then
        return cached
    end

    local r, g, b = 1, 1, 1
    local itemName, _, itemQuality, _, _, itemType, itemSubType,
        itemStackCount, itemEquipLoc, itemTexture, sellPrice, classID, subclassID, bindType,
        expacID, setID, isCraftingReagent = C_Item.GetItemInfo(itemLink)

    if ItemInfoOverlay:GetConfig("color.itemLevel") == 1 then
        -- 固定颜色
        r, g, b = Utils.GetRGBAFromHexColor(ItemInfoOverlay:GetConfig("color.itemLevel.custom"))
    elseif ItemInfoOverlay:GetConfig("color.itemLevel") == 2 then
        -- 基于物品品质染色
        local itemQuality = C_Item.GetItemQualityByID(itemLink)
        if itemQuality then
            r, g, b = C_Item.GetItemQualityColor(itemQuality)
        else
            r, g, b = Utils.GetRGBAFromHexColor(ItemInfoOverlay:GetConfig("color.itemLevel.custom"))
        end
    end

    if ItemInfoOverlay.IsMainlineClient and ItemInfoOverlay:GetConfig("color.itemLevel.itemUpgrade") then
        local trackStringID
        if C_Item.IsEquippableItem(itemLink) then
            -- 升级轨道信息按链接缓存 (该API开销较大)
            local itemUpgradeInfo = itemUpgradeInfoCache[itemLink]
            if itemUpgradeInfo == nil then
                itemUpgradeInfo = C_Item.GetItemUpgradeInfo(itemLink)
                itemUpgradeInfoCache[itemLink] = itemUpgradeInfo or false
            end
            if itemUpgradeInfo and itemUpgradeInfo.trackStringID then
                if not (ItemInfoOverlay:GetConfig("color.itemLevel.itemUpgrade.ignoreLegacy") and itemUpgradeInfo.maxLevel == 0) then
                    trackStringID = itemUpgradeInfo.trackStringID
                end
            else
                -- 通过bonusID判断
                local itemLinkData = Utils.GetItemLinkDataTable(itemLink)
                if itemLinkData and itemLinkData.bonusIDs then
                    for _, bonusID in pairs(itemLinkData.bonusIDs) do
                        if BONUS_ID_DATABASE[bonusID] then
                            if BONUS_ID_DATABASE[bonusID].trackStringID and not (ItemInfoOverlay:GetConfig("color.itemLevel.itemUpgrade.ignoreLegacy") and BONUS_ID_DATABASE[bonusID].season and BONUS_ID_DATABASE[bonusID].season < C_SeasonInfo.GetCurrentDisplaySeasonID()) then
                                trackStringID = BONUS_ID_DATABASE[bonusID].trackStringID
                                break
                            end
                        end
                    end
                end
            end
        elseif (classID == Enum.ItemClass.Reagent and subclassID == Enum.ItemReagentSubclass.ContextToken) or (classID == Enum.ItemClass.Miscellaneous and subclassID == Enum.ItemMiscellaneousSubclass.Junk and itemQuality >= Enum.ItemQuality.Epic) then
            -- 珍玩 / 套装兑换物
            local tooltipInfo = C_TooltipInfo.GetHyperlink(itemLink)
            if tooltipInfo and tooltipInfo.lines and tooltipInfo.lines[2] then
                if tooltipInfo.lines[2].leftText:find(PLAYER_DIFFICULTY6) then
                    -- 史诗难度 对应神话
                    trackStringID = TRACK_STRING_ID_MYTH
                elseif tooltipInfo.lines[2].leftText:find(PLAYER_DIFFICULTY2) then
                    -- 英雄难度 对应英雄
                    trackStringID = TRACK_STRING_ID_HERO
                elseif tooltipInfo.lines[2].leftText:find(PLAYER_DIFFICULTY3) then
                    -- 随机团队 对应老兵
                    trackStringID = TRACK_STRING_ID_VETERAN
                elseif tooltipInfo.lines[2].type == Enum.TooltipDataLineType.ItemLevel then
                    -- 没有难度行, 直接进入物品等级: 普通难度 对应勇士
                    trackStringID = TRACK_STRING_ID_CHAMPION
                end
            end
        end

        if trackStringID == TRACK_STRING_ID_MYTH or (isPvP and trackStringID == TRACK_STRING_ID_CHAMPION) then
            -- 神话
            r, g, b = Utils.GetRGBAFromHexColor(ItemInfoOverlay:GetConfig("color.itemLevel.itemUpgrade.myth"))
        elseif trackStringID == TRACK_STRING_ID_HERO or (isPvP and trackStringID == TRACK_STRING_ID_VETERAN) then
            -- 英雄
            r, g, b = Utils.GetRGBAFromHexColor(ItemInfoOverlay:GetConfig("color.itemLevel.itemUpgrade.hero"))
        elseif trackStringID == TRACK_STRING_ID_CHAMPION or (isPvP and trackStringID == TRACK_STRING_ID_EXPLORER) then
            -- 勇士
            r, g, b = Utils.GetRGBAFromHexColor(ItemInfoOverlay:GetConfig("color.itemLevel.itemUpgrade.champion"))
        elseif trackStringID == TRACK_STRING_ID_VETERAN then
            -- 老兵
            r, g, b = Utils.GetRGBAFromHexColor(ItemInfoOverlay:GetConfig("color.itemLevel.itemUpgrade.veteran"))
        elseif trackStringID == TRACK_STRING_ID_ADVENTURER or trackStringID == TRACK_STRING_ID_EXPLORER then
            -- 探索者 / 冒险者
            r, g, b = Utils.GetRGBAFromHexColor(ItemInfoOverlay:GetConfig("color.itemLevel.itemUpgrade.explorer"))
        end

        if ItemInfoOverlay:GetConfig("color.itemLevel") == 1 then
            -- 传家宝/神器/传说物品 通常拥有其特殊的升级方式
            -- 当默认使用固定颜色时，这些物品以品质染色以凸显其特殊的升级模式
            if itemQuality and itemQuality >= 5 then
                r, g, b = C_Item.GetItemQualityColor(itemQuality)
            end
        end
    end

    -- 低等级物品染色 (平均装等按换装事件缓存, 不再逐物品调用)
    if type(itemLevel) == "number" and ItemInfoOverlay:GetConfig("color.itemLevel.lowLevel") then
        local itemQuality = C_Item.GetItemQualityByID(itemLink)
        if itemQuality and itemQuality < 5 and itemLevel < select(1, GetCachedAverageItemLevel()) - ItemInfoOverlay:GetConfig("color.itemLevel.lowLevel.threshold") then
            -- 传说品质以下 / 物品等级 < 最高平均物品等级 - 设置的等级差
            r, g, b = Utils.GetRGBAFromHexColor(ItemInfoOverlay:GetConfig("color.itemLevel.lowLevel.color"))
        end
    end

    local result = format("|cff%02x%02x%02x%s|r", r * 255, g * 255, b * 255, itemLevel)
    coloredItemLevelCache[cacheKey] = result
    return result
end

--------------------
--- 属性递减计算
--------------------

local COMBAT_RATING_DECREASING = {  -- 递减曲线: 爆击, 急速, 精通, 全能
    { 200, 126, 0 },
    { 80, 66, 0.5 },
    { 60, 54, 0.6 },
    { 50, 47, 0.7 },
    { 40, 39, 0.8 },
    { 30, 30, 0.9 },
}

local COMBAT_RATING_DECREASING2 = { -- 递减曲线: 加速, 吸血, 闪避
    {100, 49, 0},
    {20, 17, 0.4},
    {15, 14, 0.6},
    {10, 10, 0.8},
}

local COMBAT_RATINGS = {
    ITEM_MOD_CRIT_RATING_SHORT = { CR_CRIT_SPELL, COMBAT_RATING_DECREASING },
    ITEM_MOD_HASTE_RATING_SHORT = { CR_HASTE_SPELL, COMBAT_RATING_DECREASING },
    ITEM_MOD_MASTERY_RATING_SHORT = { CR_MASTERY, COMBAT_RATING_DECREASING },
    ITEM_MOD_VERSATILITY = { CR_VERSATILITY_DAMAGE_DONE, COMBAT_RATING_DECREASING },
    ITEM_MOD_CR_SPEED_SHORT = { CR_SPEED, COMBAT_RATING_DECREASING2 },
    ITEM_MOD_CR_LIFESTEAL_SHORT = { CR_LIFESTEAL, COMBAT_RATING_DECREASING2 },
    ITEM_MOD_CR_AVOIDANCE_SHORT = { CR_AVOIDANCE, COMBAT_RATING_DECREASING2 }
}

local function UpdateCombatStatsRatings()
    local statsRatings = ItemInfoOverlay:GetConfig("statsRatings")

    if not statsRatings then
        statsRatings = {}
        ItemInfoOverlay:SetConfig("statsRatings", statsRatings)
    end

    statsRatings[UnitLevel("player")] = {}

    for i, stat in pairs(COMBAT_RATINGS) do
        -- 这好用多了
        statsRatings[UnitLevel("player")][i] = 1 /  GetCombatRatingBonusForCombatRatingValue(stat[1], 1)
    end
end

function Utils.GetCombatStatsRatings(stat, level)
    local statsRatings = ItemInfoOverlay:GetConfig("statsRatings")
    if not level then
        level = UnitLevel("player")
    end

    if statsRatings and statsRatings[level] then
        return statsRatings[level][stat]
    end
end

function Utils.CalculateStatsRatings(stat, statNum, level)
    local statsRatings = ItemInfoOverlay:GetConfig("statsRatings")
    if not level then
        level = UnitLevel("player")
    end

    if statNum and statNum > 0 and statsRatings and statsRatings[level] and statsRatings[level][stat] then
        local bonus = statNum / statsRatings[level][stat]
        -- 递减计算
        local decreasing = COMBAT_RATINGS[stat] and COMBAT_RATINGS[stat][2]
        if decreasing then
            for i, data in ipairs(decreasing) do
                if bonus > data[1] then
                    return (bonus - data[1]) * data[3] + data[2], bonus
                end
            end
        end

        return bonus
    end
end

--------------------
--- 装备信息数据
--------------------
local PRELOAD_UNIQUENESS_LINKS = {
    "|cnIQ4:|Hitem:215134::::::::80:102::13:1:3524:2:40:1277:38:4:::::|h[这是个\"装备唯一: 美化\"物品]|h|r"
}

local UNIQUENESS_NAMES = {}

function Utils.GetItemUniquenessByID(itemInfo)
    local id = C_Item.GetItemIDForItemInfo(itemInfo)
    if DOUBLE_UNIQUENESS_DATABASE[id] and UNIQUENESS_NAMES[DOUBLE_UNIQUENESS_DATABASE[id][2]] then
        return true, UNIQUENESS_NAMES[DOUBLE_UNIQUENESS_DATABASE[id][2]], DOUBLE_UNIQUENESS_DATABASE[id][1], DOUBLE_UNIQUENESS_DATABASE[id][2]
    else
        return C_Item.GetItemUniquenessByID(itemInfo)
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



local function isPvpItem(itemLink, pvpItemLevel)
    if not pvpItemLevel then
        -- 没有PvP物品等级
        return false
    end

    local itemEquipLoc, _, _, _, _, _, _, setID= select(9, C_Item.GetItemInfo(itemLink))

    if setID and (itemEquipLoc == "INVTYPE_HEAD"
    or itemEquipLoc == "INVTYPE_SHOULDER"
    or itemEquipLoc == "INVTYPE_CHEST" or itemEquipLoc == "INVTYPE_ROBE"
    or itemEquipLoc == "INVTYPE_HAND"
    or itemEquipLoc == "INVTYPE_LEGS") then
        -- 是套装部位 且拥有套装ID
        return false
    end

    return true
end

function Utils.ItemMaxSockets(itemLevel, itemLink, pvpItemLevel)
    local itemEquipLoc, _, _, _, _, _, expansionID = select(9, C_Item.GetItemInfo(itemLink))
    local seasonID = C_SeasonInfo.GetCurrentDisplaySeasonID()
    local maxSocketInfo

    if seasonID and EQUIP_LOC_MAX_SOCKETS.season[seasonID] and EQUIP_LOC_MAX_SOCKETS.season[seasonID][itemEquipLoc] and itemLevel >= EQUIP_LOC_MAX_SOCKETS.season[seasonID].minItemLevel then
        maxSocketInfo = EQUIP_LOC_MAX_SOCKETS.season[seasonID][itemEquipLoc]
    elseif EQUIP_LOC_MAX_SOCKETS.expansion[expansionID] and EQUIP_LOC_MAX_SOCKETS.expansion[expansionID][itemEquipLoc] then
        maxSocketInfo = EQUIP_LOC_MAX_SOCKETS.expansion[expansionID][itemEquipLoc]
    end

    if maxSocketInfo then
        if isPvpItem(itemLink, pvpItemLevel) then
            if maxSocketInfo[3] == false then
                return 0
            else
                return maxSocketInfo[1], maxSocketInfo[3] or maxSocketInfo[2]
            end
        else
            return maxSocketInfo[1], maxSocketInfo[2]
        end
    else
        return 0
    end
end

local PERFERRED_ARMOR_TYPE_BY_CLASS = {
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

local PERFERRED_ARMOR_TYPE = PERFERRED_ARMOR_TYPE_BY_CLASS[select(2, UnitClass("player"))]

function Utils.IsPerferedArmorType(classID, subclassID, itemEquipLoc)
    if PERFERRED_ARMOR_TYPE then
        if classID == 4 and subclassID >= 1 and subclassID <= 4 then
            if itemEquipLoc == "INVTYPE_CLOAK" then
                -- 披风总是布甲, 排除
                return true
            else
                return PERFERRED_ARMOR_TYPE == subclassID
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
    UpdateCombatStatsRatings()

    -- 预载入装备唯一信息名称
    for _, link in ipairs(PRELOAD_UNIQUENESS_LINKS) do
        local isUnique, limitCategoryName, limitCategoryCount, limitCategoryID = C_Item.GetItemUniquenessByID(link)
        if limitCategoryID and limitCategoryName then
            UNIQUENESS_NAMES[limitCategoryID] = limitCategoryName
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
    UpdateCombatStatsRatings()
end
Utils:RegisterEvent("PLAYER_LEVEL_CHANGED")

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
