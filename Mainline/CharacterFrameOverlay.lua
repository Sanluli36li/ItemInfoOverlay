-- 正式服专属的角色面板补充
-- 只由 ItemInfoOverlay.toc 加载 (无限服走 Forever/CharacterFrameOverlay.lua), 无需再做版本判断

local ADDON_NAME, ItemInfoOverlay = ...

local Module = ItemInfoOverlay:GetModule("characterFrame")

-- 正式服的物品提示里带 PvP 物品等级
Module.HAS_PVP_ITEM_LEVEL = true

-- 设置面板预览用的示例装备
Module.PREVIEW_ITEMS = {
    id = 220202,
    link = "|cffa335ee|Hitem:220202:7346:213746:213482:::::80:102::6:7:12030:6652:10356:10299:1540:10255:11215:1:28:2462:::|h[间谍大师裹网]|h|r",
}
