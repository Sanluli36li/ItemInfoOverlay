local ADDON_NAME, ItemInfoOverlay = ...

local Module = ItemInfoOverlay:GetModule("characterFrame")

-- 设置面板预览用的示例装备 (图标与品质都由物品数据决定)
Module.PREVIEW_ITEMS = {
    id = 105642,
    link = "|cffa335ee|Hitem:105642::::::::90:::::|h[玛诺洛斯的獠牙肩甲]|h|r",
}