local ADDON_NAME, ItemInfoOverlay = ...

local Utils = ItemInfoOverlay:GetModule("utils")
local Compat = ItemInfoOverlay.Compat

-- 附魔: MoP 仍是"附魔卷轴"时代, 与 WLK 基本一致 (戒指靠附魔专业, 盾牌/副手不能附)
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
    INVTYPE_FINGER = true,          -- 手指
    INVTYPE_WEAPON = true,          -- 武器
    INVTYPE_RANGED = true,          -- 远程武器
    INVTYPE_2HWEAPON = true,        -- 双手武器
    INVTYPE_WEAPONMAINHAND = true,  -- 主手武器
    INVTYPE_WEAPONOFFHAND = true,   -- 副手武器
    INVTYPE_RANGEDRIGHT = true,     -- 远程武器
    INVTYPE_SHIELD = false,         -- 盾牌
    INVTYPE_HOLDABLE = false,       -- 副手
}

-- 专精: MoP 的专精接口都在 C_SpecializationInfo 命名空间下, 同名全局函数只在
-- loadDeprecationFallbacks 打开时才注册, 所以走兼容层取 (命名空间/全局都能解析)
function Utils.GetSpecNameAndIcon(unit)
    local GetSpecialization = Compat.API.GetSpecialization
    local GetSpecializationInfo = Compat.API.GetSpecializationInfo
    local GetInspectSpecialization = Compat.API.GetInspectSpecialization
    local GetSpecializationInfoByID = Compat.API.GetSpecializationInfoByID

    if unit == "player" then
        local specIndex = GetSpecialization and GetSpecialization()
        if specIndex and GetSpecializationInfo then
            local _, specName, _, specIcon = GetSpecializationInfo(specIndex)
            return specName, specIcon
        end
    else
        local specID = GetInspectSpecialization and GetInspectSpecialization(unit)
        -- 观察数据还没到 (或目标没有专精) 时返回 0
        if specID and specID ~= 0 and GetSpecializationInfoByID then
            local _, specName, _, specIcon = GetSpecializationInfoByID(specID)
            return specName, specIcon
        end
    end
end
