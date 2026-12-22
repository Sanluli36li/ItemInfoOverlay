local ADDON_NAME, ItemInfoOverlay = ...

local Utils = ItemInfoOverlay:GetModule("utils")
local Compat = ItemInfoOverlay.Compat

-- 本版本能读三条天赋树各自已用点数, 由共享 Talent 模块汇总显示, 天赋行与相关设置项据此开放
Compat.SetCapability("HAS_TALENT_POINTS", true)

-- 附魔: 燃烧的远征在经典旧世的基础上多了肩部铭文(奥尔多/占星者)与头部附魔,
-- 颈部、戒指、腰带扣仍然没有通用附魔
Utils.EquipLocCanEnchant = {
    INVTYPE_HEAD = true,            -- 头部
    INVTYPE_NECK = false,           -- 颈部
    INVTYPE_SHOULDER = true,        -- 肩部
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
    INVTYPE_SHIELD = true,          -- 盾牌
    INVTYPE_HOLDABLE = false,       -- 副手
}

-- 天赋树: 本版本没有专精系统, 客户端眼里的"专精"就是三条天赋树
Utils.GetTalentTrees = Utils.GetTalentTreesBySpecializationInfo