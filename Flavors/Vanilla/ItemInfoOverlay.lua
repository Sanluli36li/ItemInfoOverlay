local ADDON_NAME, ItemInfoOverlay = ...

local Module = ItemInfoOverlay:GetModule("itemInfoOverlay")

-- 设置面板预览用的示例物品 (图标与品质都由物品数据决定)
-- 传说双手锤 / 传说单手剑 / 传说法杖, 三种物品类型都能看到效果
Module.PREVIEW_ITEMS = {
    { id = 17182, link = "|cffff8000|Hitem:17182::::::::60:::::|h[萨弗拉斯，炎魔拉格纳罗斯之手]|h|r" },
    { id = 19019, link = "|cffff8000|Hitem:19019::::::::60:::::|h[雷霆之怒，逐风者的祝福之剑]|h|r" },
    { id = 22630, link = "|cffff8000|Hitem:22630::::::::60:::::|h[埃提耶什，守护者的传说之杖]|h|r" },
}