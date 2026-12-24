local ADDON_NAME, ItemInfoOverlay = ...

local Module = ItemInfoOverlay:GetModule("itemInfoOverlay")

-- 设置面板预览用的示例物品 (图标与品质都由物品数据决定)
-- 传说双刃 / 史诗双手剑 / 传说法杖, 三种物品类型都能看到效果
-- 这些旧版本物品在巫妖王之怒客户端数据库中也都存在
Module.PREVIEW_ITEMS = {
    { id = 32837, link = "|cffff8000|Hitem:32837::::::::70:::::|h[埃辛诺斯战刃]|h|r" },
    { id = 22691, link = "|cffa335ee|Hitem:22691::::::::70:::::|h[堕落的灰烬使者]|h|r" },
    { id = 22630, link = "|cffff8000|Hitem:22630::::::::70:::::|h[埃提耶什，守护者的传说之杖]|h|r" },
}