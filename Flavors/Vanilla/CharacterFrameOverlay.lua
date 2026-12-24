local ADDON_NAME, ItemInfoOverlay = ...

local Module = ItemInfoOverlay:GetModule("characterFrame")

-- 设置面板预览用的示例装备 (图标与品质都由物品数据决定)
Module.PREVIEW_ITEMS = {
    id = 17182,
    link = "|cffff8000|Hitem:17182::::::::60:::::|h[萨弗拉斯，炎魔拉格纳罗斯之手]|h|r",
}