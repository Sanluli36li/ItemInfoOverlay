local ADDON_NAME, ItemInfoOverlay = ...

local Utils = ItemInfoOverlay:GetModule("utils")
local Compat = ItemInfoOverlay.Compat

-- 本版本能读三条天赋树各自已用点数, 由共享 Talent 模块汇总显示, 天赋行与相关设置项据此开放
Compat.SetCapability("HAS_TALENT_POINTS", true)

-- 附魔: 经典旧世只有头/背/胸/腕/手/腿/脚/武器/盾牌这几栏有附魔卷轴,
-- 肩部附魔(奥尔多/占星者)、腰带扣、颈部与戒指附魔都是后面版本才有的
Utils.EquipLocCanEnchant = {
    INVTYPE_HEAD = true,            -- 头部
    INVTYPE_NECK = false,           -- 颈部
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
    INVTYPE_RANGED = false,         -- 远程武器
    INVTYPE_2HWEAPON = true,        -- 双手武器
    INVTYPE_WEAPONMAINHAND = true,  -- 主手武器
    INVTYPE_WEAPONOFFHAND = true,   -- 副手武器
    INVTYPE_RANGEDRIGHT = false,    -- 远程武器
    INVTYPE_SHIELD = true,          -- 盾牌
    INVTYPE_HOLDABLE = false,       -- 副手
}

-- 天赋树: 本版本没有专精系统, 客户端眼里的"专精"就是三条天赋树
Utils.GetTalentTrees = Utils.GetTalentTreesBySpecializationInfo