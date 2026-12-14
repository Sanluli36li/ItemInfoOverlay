local ADDON_NAME, ItemInfoOverlay = ...

local Utils = ItemInfoOverlay:GetModule("utils")
local Compat = ItemInfoOverlay.Compat

-- 本版本能读三条天赋树各自已用点数 (见下面的 GetTalentTrees), 天赋行与相关设置项据此开放
Compat.SetCapability("HAS_TALENT_POINTS", true)

-- 附魔: 经典旧世只有头/背/胸/腕/手/腿/脚/武器/盾牌这几栏有附魔卷轴,
-- 肩部附魔(奥尔多/占星者)、腰带扣、颈部与戒指附魔都是后面版本才有的
Utils.EquipLocCanEnchant = {
    INVTYPE_HEAD = true,            -- 头部
    INVTYPE_NECK = false,           -- 颈部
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
    INVTYPE_RANGED = false,         -- 远程武器
    INVTYPE_2HWEAPON = true,        -- 双手武器
    INVTYPE_WEAPONMAINHAND = true,  -- 主手武器
    INVTYPE_WEAPONOFFHAND = true,   -- 副手武器
    INVTYPE_RANGEDRIGHT = false,    -- 远程武器
    INVTYPE_SHIELD = true,          -- 盾牌
    INVTYPE_HOLDABLE = false,       -- 副手
}

-- 天赋: 经典旧世没有专精系统, 客户端眼里的"专精"就是三条天赋树,
-- C_SpecializationInfo.GetSpecializationInfo(树下标, ...) 会带出树名/图标与已用点数,
-- 点数最高的那棵树就是玩家/观察对象的主天赋 (与无限服同一套思路)
local MAX_TALENT_TABS_FALLBACK = 3

-- 取各天赋树的已用点数: { { name, icon, spent }, ... }, 客户端没有这项数据时返回 nil
local function GetTalentTrees(unit)
    local GetSpecializationInfo = Compat.API.GetSpecializationInfo
    if not GetSpecializationInfo then
        return nil
    end

    local isInspect = unit ~= nil and unit ~= "player"

    -- 签名: (树下标, isInspect, isPet, inspectTarget, sex, groupIndex) -> 树ID, 名字, 描述, 图标, 职责, 主属性, 已用点数
    local groupIndex
    if not isInspect then
        local GetActiveSpecGroup = Compat.API.GetActiveSpecGroup
        groupIndex = GetActiveSpecGroup and GetActiveSpecGroup()
    end

    local numTabs = rawget(_G, "MAX_TALENT_TABS") or MAX_TALENT_TABS_FALLBACK
    local trees
    for i = 1, numTabs do
        local ok, _, name, _, icon, _, _, pointsSpent = pcall(GetSpecializationInfo, i, isInspect, false, nil, nil, groupIndex)
        if ok and name then
            trees = trees or {}
            trees[#trees + 1] = { name = name, icon = icon, spent = pointsSpent or 0 }
        end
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

    -- 三点都没投 (新号 / 天赋数据未到) 时不算专精
    if not bestTree then
        return nil
    end

    return bestTree.name, bestTree.icon
end

-- 主天赋与三系点数, 例如 "平衡(1/0/0)": 三个数字按天赋树顺序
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