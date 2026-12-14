local ADDON_NAME, ItemInfoOverlay = ...

local Module = ItemInfoOverlay:GetModule("characterFrame")
local Compat = ItemInfoOverlay.Compat

-- 物品提示里带 PvP 物品等级 (7.0+ 才有, 怀旧服没有; 相关设置项也只在正式服注册, 取不到默认值)
Module.HAS_PVP_ITEM_LEVEL = Compat.Caps.IS_MAINLINE

-- 设置面板预览用的示例装备
Module.PREVIEW_ITEMS = {
    id = 220202,
    link = "|cffa335ee|Hitem:220202:7346:213746:213482:::::80:102::6:7:12030:6652:10356:10299:1540:10255:11215:1:28:2462:::|h[间谍大师裹网]|h|r",
}
