-- 无限 (Camelot) 专属的 Utils 补充
-- 只由 ItemInfoOverlay_Camelot.toc 加载 (正式服走 Mainline/Utils.lua), 无需再做版本判断

local ADDON_NAME, ItemInfoOverlay = ...

local Utils = ItemInfoOverlay:GetModule("utils")

-- 可附魔的装备类型 (true / false, 或 { 最低装等, 最高装等 })
Utils.EquipLocCanEnchant = {
    INVTYPE_HEAD = true,            -- 头部
    INVTYPE_NECK = true,            -- 颈部
    INVTYPE_SHOULDER = false,       -- 肩部
    INVTYPE_CLOAK = true,           -- 背部
    INVTYPE_CHEST = true,           -- 胸部
    INVTYPE_ROBE = true,            -- 胸部 (长袍)
    INVTYPE_WRIST = true,           -- 手腕
    INVTYPE_HAND = true,            -- 手部
    INVTYPE_WAIST = false,          -- 腰部
    INVTYPE_LEGS = true,            -- 腿部
    INVTYPE_FEET = true,            -- 脚部
    INVTYPE_FINGER = false,         -- 手指
    INVTYPE_WEAPON = true,          -- 武器
    INVTYPE_RANGED = true,          -- 远程武器
    INVTYPE_2HWEAPON = true,        -- 双手武器
    INVTYPE_WEAPONMAINHAND = true,  -- 主手武器
    INVTYPE_WEAPONOFFHAND = true,   -- 副手武器
    INVTYPE_RANGEDRIGHT = true,     -- 远程武器
    INVTYPE_HOLDABLE = false,       -- 副手
    INVTYPE_SHIELD = true,          -- 盾牌
}

