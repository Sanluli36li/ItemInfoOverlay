local ADDON_NAME, ItemInfoOverlay = ...

local Utils = ItemInfoOverlay:NewModule("utils")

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

-- 可附魔的装备类型: 各版本在 Flavors/Standard/Utils.lua 与 Flavors/Camelot/Utils.lua 里填充
-- 值为 true / false, 或 { 最低装等, 最高装等 }
Utils.EquipLocCanEnchant = {}

-- 具体实现按领域拆分在 Shared/Utils/ 目录, 由 Shared/Utils.xml 依次加载:
--   Item.lua      物品缓存、链接解析、属性、唯一性、附魔与护甲类型
--   Talent.lua    各版本天赋树读取与主天赋/点数汇总
--   Stats.lua     装备属性转化率与专精系数
--   ItemLevel.lua 物品等级解析、兜底与平均装等
--   Color.lua     颜色转换与装等染色
--   Frame.lua     框体覆盖层、设置预览与暴雪界面钩子

local function UpdatePlayerRatings()
    if Utils.UpdateCombatStatsRatings then
        Utils.UpdateCombatStatsRatings()
    end
    if Utils.UpdateMasteryCoefficient then
        Utils.UpdateMasteryCoefficient()
    end
end

function Utils:AfterLogin()
    UpdatePlayerRatings()
    self:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
    self:RegisterEvent("PLAYER_AVG_ITEM_LEVEL_UPDATE")
end

function Utils:PLAYER_EQUIPMENT_CHANGED()
    -- 换装会影响平均装等(低装等染色基准)与升级信息
    Utils.InvalidateItemCaches()
    Utils.UpdateAverageItemLevel()
end

function Utils:PLAYER_AVG_ITEM_LEVEL_UPDATE()
    Utils.UpdateAverageItemLevel()
end

function Utils:PLAYER_LEVEL_CHANGED()
    UpdatePlayerRatings()
end
Utils:RegisterEvent("PLAYER_LEVEL_CHANGED")