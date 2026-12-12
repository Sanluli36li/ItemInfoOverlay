-- 无限 (Camelot) 专属的 Utils 补充
-- 只由 ItemInfoOverlay_Camelot.toc 加载 (正式服走 Mainline/Utils.lua), 无需再做版本判断

local ADDON_NAME, ItemInfoOverlay = ...

local Utils = ItemInfoOverlay:GetModule("utils")

-- 可附魔的装备类型 (true / false, 或 { 最低装等, 最高装等 })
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

-- 专精: 无限的客户端没有专精 ID 数据 (GetSpecIDs 返回空, GetSpecialization 只是默认值),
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

function Utils.GetSpecNameAndIcon(unit)
    local trees = GetTalentTrees(unit)
    if not trees then
        return nil
    end

    local bestTree, bestSpent = nil, 0
    for _, tree in ipairs(trees) do
        if tree.spent > bestSpent then
            bestTree, bestSpent = tree, tree.spent
        end
    end

    -- 三系都没有点数 (新号 / 天赋数据未到) 时不算专精
    if not bestTree then
        return nil
    end

    return bestTree.name, bestTree.icon
end

-- 主天赋与三系点数, 例如 "平衡(1/0/0)": 三个数字按树组顺序 (平衡/野性战斗/恢复)
-- 全为 0 时返回 nil, 让调用方知道天赋数据还没到
function Utils.GetTalentPointText(unit)
    local trees = GetTalentTrees(unit)
    if not trees or #trees == 0 then
        return nil
    end

    local spentTexts = {}
    local total, bestTree, bestSpent = 0, nil, 0
    for _, tree in ipairs(trees) do
        spentTexts[#spentTexts + 1] = format("%d", tree.spent)
        total = total + tree.spent
        if tree.spent > bestSpent then
            bestTree, bestSpent = tree, tree.spent
        end
    end

    if total == 0 or not bestTree then
        return nil
    end

    return format("%s(%s)", bestTree.name or "?", table.concat(spentTexts, "/"))
end

