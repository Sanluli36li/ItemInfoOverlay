local ADDON_NAME, ItemInfoOverlay = ...

local Module = ItemInfoOverlay:GetModule("characterFrame")

-- 设置面板预览用的示例装备 (图标与品质都由物品数据决定)
Module.PREVIEW_ITEMS = {
    id = 32837,
    link = "|cffff8000|Hitem:32837::::::::70:::::|h[埃辛诺斯战刃]|h|r",
}