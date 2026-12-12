-- 无限 (Camelot) 专属的角色面板补充
-- 只由 ItemInfoOverlay_Camelot.toc 加载 (正式服走 Mainline/CharacterFrameOverlay.lua), 无需再做版本判断

local ADDON_NAME, ItemInfoOverlay = ...

local Module = ItemInfoOverlay:GetModule("characterFrame")

-- 无限的角色面板底部是 主手 / 副手 / 圣物(远程) 三个栏位.
-- 主手沿用右侧; 圣物(远程)接过原本副手的左侧位置; 副手的装等与附魔改到图标下方居中显示.
Module.EQUIPMENT_SLOTS[18] = {id = 18, side = "LEFT", name = "Ranged", offsetY = -8}
Module.EQUIPMENT_SLOTS[17].below = true

-- 设置面板预览用的经典装备
Module.PREVIEW_ITEMS = {
    id = 22632,
    link = "|cffff8000|Hitem:22632::::::::60:::::|h[埃提耶什，守护者的传说之杖]|h|r",
}
