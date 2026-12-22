local ADDON_NAME, ItemInfoOverlay = ...

local Utils = ItemInfoOverlay:GetModule("utils")
local Compat = ItemInfoOverlay.Compat

--------------------
--- 天赋树
--------------------
-- 怀旧服 (TBC/Vanilla/Wrath) 的三条天赋树: C_SpecializationInfo.GetSpecializationInfo
-- 会带出树名、图标与已用点数, 这里把各树整理成统一的数据结构
local MAX_TALENT_TABS_FALLBACK = 3

function Utils.GetTalentTreesBySpecializationInfo(unit)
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

-- 各版本提供 Utils.GetTalentTrees(unit), 返回 { { name, icon, spent }, ... }, 没有数据时返回 nil
function Utils.GetSpecNameAndIcon(unit)
    local GetTalentTrees = Utils.GetTalentTrees
    local trees = GetTalentTrees and GetTalentTrees(unit)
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

-- 主天赋与三系点数, 例如 "平衡(1/0/0)": 三个数字按天赋树顺序
-- 全为 0 时返回 nil, 让调用方知道天赋数据还没到
function Utils.GetTalentPointText(unit)
    local GetTalentTrees = Utils.GetTalentTrees
    local trees = GetTalentTrees and GetTalentTrees(unit)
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