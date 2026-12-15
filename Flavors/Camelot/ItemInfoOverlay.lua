local ADDON_NAME, ItemInfoOverlay = ...

local Module = ItemInfoOverlay:GetModule("itemInfoOverlay")

-- 设置面板预览用的经典物品 (图标与品质都由物品数据决定)
Module.PREVIEW_ITEMS = {
    { id = 22632, link = "|cffff8000|Hitem:22632::::::::60:::::|h[埃提耶什，守护者的传说之杖]|h|r" },
    { id = 9206, link = "|cffffffff|Hitem:9206::::::::60:::::|h[强效力量药剂]|h|r" },
    { id = 9206, link = "|cffffffff|Hitem:9206::::::::60:::::|h[强效力量药剂]|h|r" },
}
