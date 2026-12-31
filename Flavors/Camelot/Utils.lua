local ADDON_NAME, ItemInfoOverlay = ...

local Utils = ItemInfoOverlay:GetModule("utils")
local Compat = ItemInfoOverlay.Compat

-- 本版本能读三系天赋树已用点数, 由共享 Talent 模块汇总显示, 天赋行与相关设置项据此开放
Compat.SetCapability("HAS_TALENT_POINTS", true)

Utils.EquipLocCanEnchant = {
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
    INVTYPE_HOLDABLE = false,       -- 副手
    INVTYPE_SHIELD = true,          -- 盾牌
}

-- 小号共用的“传家宝”。按部位匹配物品链接里的永久附魔 ID，同一 ID 在别的部位也可能是普通附魔。
local WEAPON_ENCHANTS = {
    [803] = true, [1900] = true,   -- 灼热武器、十字军
    [1894] = true, [1898] = true,  -- 冰冷武器、生命偷取
    [2563] = true, [2564] = true,  -- 力量、敏捷 +15
    [2504] = true, [2568] = true,  -- 法强 +30、智力 +22
}
local CHEST_ENCHANTS = { [1891] = true } -- 全属性 +4
local HEIRLOOM_ENCHANTS = {
    INVTYPE_WEAPON = WEAPON_ENCHANTS,
    INVTYPE_WEAPONMAINHAND = WEAPON_ENCHANTS,
    INVTYPE_WEAPONOFFHAND = WEAPON_ENCHANTS,
    INVTYPE_2HWEAPON = {
        [7662] = true, [8211] = true,  -- 法强 +65、+55
        [2646] = true, [8215] = true,  -- 敏捷、力量 +25
    },
    INVTYPE_NECK = { [8218] = true, [856] = true, [904] = true }, -- 法强 +6、力量或敏捷 +5
    INVTYPE_CLOAK = { [7667] = true }, -- 敏捷 +5
    INVTYPE_CHEST = CHEST_ENCHANTS,
    INVTYPE_ROBE = CHEST_ENCHANTS,
    INVTYPE_WRIST = {
        [7665] = true, [7655] = true, -- 法强 +16、+12
        [1885] = true, [7656] = true, [1886] = true, -- 力量、敏捷、耐力 +9
    },
    INVTYPE_HAND = {
        [8206] = true, [8207] = true, -- 敏捷、力量 +10
        [2564] = true, [2563] = true, -- 敏捷、力量 +15
        [931] = true, -- 急速 +1%
    },
    INVTYPE_FEET = { [8737] = true, [911] = true }, -- 移速 +8%、+4%
    INVTYPE_LEGS = {},
}
for id in pairs(WEAPON_ENCHANTS) do
    HEIRLOOM_ENCHANTS.INVTYPE_2HWEAPON[id] = true
end
-- 长袍与胸甲共用附魔表。
for _, slot in ipairs({ "INVTYPE_CHEST", "INVTYPE_LEGS", "INVTYPE_HAND", "INVTYPE_FEET" }) do
    HEIRLOOM_ENCHANTS[slot][8482] = true -- 秘法中型护甲片
    HEIRLOOM_ENCHANTS[slot][8483] = true -- 力效中型护甲片
end

local NO_BIND = (Enum.ItemBind and Enum.ItemBind.None) or 0
local heirloomCache = Utils.CreateItemLinkCache()
function Utils.IsHeirloomGear(itemLink, tooltipInfo)
    local matches = heirloomCache:Get(itemLink)
    if matches == nil then
        local enchantID = tonumber(itemLink:match("item:%d+:([^:|]+)"))
        if not enchantID or enchantID == 0 then
            return false
        end
        local name, _, _, _, _, _, _, _, slot, _, _, classID, _, bindType = Compat.API.GetItemInfo(itemLink)
        if not name or not slot or slot == "" or not classID or bindType == nil then
            return false
        end
        local enchants = HEIRLOOM_ENCHANTS[slot]
        matches = bindType == NO_BIND and (classID == Enum.ItemClass.Weapon or classID == Enum.ItemClass.Armor)
            and enchants ~= nil and enchants[enchantID] == true
        heirloomCache:Store(itemLink, matches)
    end

    -- 同一链接的不同实例可能有不同的绑定状态，提示里的绑定行不能按链接缓存。
    if matches and tooltipInfo and tooltipInfo.lines then
        for _, line in ipairs(tooltipInfo.lines) do
            if line.type == Enum.TooltipDataLineType.ItemBinding then
                return false
            end
        end
    end
    return matches
end

-- 专精: 客户端没有专精 ID 数据 (GetSpecIDs 返回空, GetSpecialization 只是默认值),
-- 天赋界面是按"树组"组织的, 每个树组带已用点数 currencyInfos[1].spent,
-- 点数最高的树组就是玩家的主天赋.
-- 观察他人时配置 ID 用 INSPECT_TRAIT_CONFIG_ID (-1), 客户端会映射到当前观察对象的天赋.
local INSPECT_TRAIT_CONFIG_ID = (Constants and Constants.TraitConsts and Constants.TraitConsts.INSPECT_TRAIT_CONFIG_ID) or -1

-- 取某个单位各天赋树的已用点数: { { name, icon, spent }, ... } (经典三系就是三个树组)
local function GetTalentTrees(unit)
    if not (C_Traits and C_Traits.GetConfigInfo and C_Traits.GetGroupDisplayInfoByTreeID and C_Traits.GetGroupCurrencyInfo) then
        return nil
    end

    local configID
    if unit and unit ~= "player" then
        configID = INSPECT_TRAIT_CONFIG_ID
    elseif C_ClassTalents and C_ClassTalents.GetActiveConfigID then
        configID = C_ClassTalents.GetActiveConfigID()
    end

    local configInfo = configID and C_Traits.GetConfigInfo(configID)
    local treeID = configInfo and configInfo.treeIDs and configInfo.treeIDs[1]
    local displayInfos = treeID and C_Traits.GetGroupDisplayInfoByTreeID(treeID)
    if not displayInfos or #displayInfos == 0 then
        return nil
    end

    local groupIDs = {}
    for _, displayInfo in ipairs(displayInfos) do
        groupIDs[#groupIDs + 1] = displayInfo.groupID
    end

    local spentByGroupID = {}
    local groupInfos = C_Traits.GetGroupCurrencyInfo(configID, groupIDs)
    for _, groupInfo in ipairs(groupInfos or {}) do
        local currencyInfo = groupInfo.currencyInfos and groupInfo.currencyInfos[1]
        spentByGroupID[groupInfo.traitNodeGroupID] = currencyInfo and currencyInfo.spent or 0
    end

    local trees = {}
    for _, displayInfo in ipairs(displayInfos) do
        trees[#trees + 1] = {
            name = displayInfo.displayName,
            icon = displayInfo.icon,
            spent = spentByGroupID[displayInfo.groupID] or 0,
        }
    end

    return trees
end

Utils.GetTalentTrees = GetTalentTrees

