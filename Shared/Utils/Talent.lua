local ADDON_NAME, ItemInfoOverlay = ...

local Utils = ItemInfoOverlay:GetModule("utils")
local Compat = ItemInfoOverlay.Compat
local issecretvalue = issecretvalue or function() return false end

--------------------
--- 正式服与熊猫人的专精
--------------------
-- GetSpecializationInfo 的第六个返回值是属性编号, GetSpecializationInfoByID 的同一位置是职业。
local PRIMARY_STAT_KEYS = {
    [1] = "ITEM_MOD_STRENGTH_SHORT",
    [2] = "ITEM_MOD_AGILITY_SHORT",
    [4] = "ITEM_MOD_INTELLECT_SHORT",
}
local primaryStatBySpecID = {}

local function ValidID(id)
    return not issecretvalue(id) and type(id) == "number" and id > 0
end

local function GetPlayerSpecialization()
    local api = Compat.API
    local index = api.GetSpecialization and api.GetSpecialization()
    if ValidID(index) and api.GetSpecializationInfo then
        local specID, name, _, icon, _, stat = api.GetSpecializationInfo(index)
        if ValidID(specID) then
            return specID, name, icon, ValidID(stat) and PRIMARY_STAT_KEYS[stat] or nil
        end
    end
end

function Utils.GetSpecID(unit)
    if unit == "player" then
        local specID = GetPlayerSpecialization()
        return specID
    end

    local GetInspectSpecialization = Compat.API.GetInspectSpecialization
    if GetInspectSpecialization and unit then
        local ok, specID = pcall(GetInspectSpecialization, unit)
        if ok and ValidID(specID) then
            return specID
        end
    end
end

local function GetInspectPrimaryStat(unit, specID)
    if primaryStatBySpecID[specID] then
        return primaryStatBySpecID[specID]
    end

    local api = Compat.API
    local _, _, classID = UnitClass(unit)
    if not ValidID(classID) or not api.GetNumSpecializationsForClassID or not api.GetSpecializationInfo then
        return
    end

    -- 按目标职业枚举, 用返回的专精 ID 匹配。只缓存有效结果, 数据未到时允许下次重查。
    local ok, count = pcall(api.GetNumSpecializationsForClassID, classID)
    if not ok or not ValidID(count) then
        return
    end
    for index = 1, count do
        local success, id, _, _, _, _, stat = pcall(api.GetSpecializationInfo, index, false, false, nil, nil, nil, classID)
        if success and ValidID(id) and ValidID(stat) and PRIMARY_STAT_KEYS[stat] then
            primaryStatBySpecID[id] = PRIMARY_STAT_KEYS[stat]
        end
    end
    return primaryStatBySpecID[specID]
end

-- 标题和属性总览共用一次专精查询。关闭属性统计时无需枚举目标职业的专精。
function Utils.GetSpecializationDetails(unit, includeStats)
    if unit == "player" then
        local _, name, icon, primaryStat = GetPlayerSpecialization()
        return name, icon, includeStats and primaryStat or nil
    end

    local specID = Utils.GetSpecID(unit)
    if not specID then
        return
    end
    local name, icon
    local GetSpecializationInfoByID = Compat.API.GetSpecializationInfoByID
    if GetSpecializationInfoByID then
        local _, specName, _, specIcon = GetSpecializationInfoByID(specID)
        name, icon = specName, specIcon
    end
    return name, icon, includeStats and GetInspectPrimaryStat(unit, specID) or nil
end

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