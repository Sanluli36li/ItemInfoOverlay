local ADDON_NAME, ItemInfoOverlay = ...

local Module = ItemInfoOverlay:GetModule("itemInfoOverlay")

-- 设置面板预览用的示例物品 (图标与品质都由物品数据决定)
-- 传说法杖 / 史诗肩甲 / 传家宝斧, 三种品质色都能看到效果
Module.PREVIEW_ITEMS = {
    { id = 102246, link = "|cffff8000|Hitem:102246::::::::90:::::|h[心火，玉珑之息]|h|r" },
    { id = 105642, link = "|cffa335ee|Hitem:105642::::::::90:::::|h[玛诺洛斯的獠牙肩甲]|h|r" },
    { id = 105685, link = "|cff00ccff|Hitem:105685::::::::90:::::|h[地狱咆哮的战斧]|h|r" },
}