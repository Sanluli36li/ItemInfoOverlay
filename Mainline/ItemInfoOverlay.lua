-- 正式服专属的物品信息补充
-- 只由 ItemInfoOverlay.toc 加载 (无限服走 Forever/ItemInfoOverlay.lua), 无需再做版本判断

local ADDON_NAME, ItemInfoOverlay = ...

local Module = ItemInfoOverlay:GetModule("itemInfoOverlay")

-- 设置面板预览用的示例物品 (图标与品质都由物品数据决定)
Module.PREVIEW_ITEMS = {
    { id = 220202, link = "|cnIQ4:|Hitem:220202::::::::80:102::6:6:6652:10356:10299:1540:10255:11215:1:28:2462::::|h[间谍大师裹网]|h|r" },
    { id = 222776, link = "|cnIQ3:|Hitem:222776::::::::80:102:::::::::|h[丰盛的贝雷达尔之慷]|h|r", stack = 100 },
    { id = 229783, link = "|cnIQ4:|Hitem:229783::::::::80:102::14:5:11977:12030:1524:10255:1:28:2462:::::|h[至臻角斗士的勋章]|h|r" },
}
