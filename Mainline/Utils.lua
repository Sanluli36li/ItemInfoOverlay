-- 正式服专属的 Utils 补充
-- 只由 ItemInfoOverlay.toc 加载 (无限服走 Forever/Utils.lua), 无需再做版本判断

local ADDON_NAME, ItemInfoOverlay = ...

local Utils = ItemInfoOverlay:GetModule("utils")

-- 可附魔的装备类型 (true / false, 或 { 最低装等, 最高装等 })
Utils.EquipLocCanEnchant = {
    INVTYPE_HEAD = {120, 999},      -- 头部 (至暗之夜 120+)
    INVTYPE_NECK = {0, 120},        -- 颈部
    INVTYPE_SHOULDER = true,        -- 肩部 (至暗之夜 120+)
    INVTYPE_CLOAK = {0, 170},       -- 背部
    INVTYPE_CHEST = true,           -- 胸部
    INVTYPE_ROBE = true,            -- 胸部 (长袍)
    INVTYPE_WRIST = {0, 170},       -- 手腕
    INVTYPE_HAND = {0, 120},        -- 手部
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
    INVTYPE_SHIELD = {0, 120},      -- 盾牌
    INVTYPE_HOLDABLE = {0, 120},    -- 副手
}

-- 专精: 正式服直接查专精信息 (玩家查当前专精, 他人查观察到的专精)
local issecretvalue = issecretvalue or function() return false end

function Utils.GetSpecNameAndIcon(unit)
    if unit == "player" then
        local specIndex = C_SpecializationInfo.GetSpecialization()
        if specIndex then
            local _, specName, _, specIcon = C_SpecializationInfo.GetSpecializationInfo(specIndex)
            return specName, specIcon
        end
    else
        local specID = C_SpecializationInfo.GetInspectSpecialization(unit)
        if specID and not issecretvalue(specID) and specID ~= 0 then
            local _, specName, _, specIcon = GetSpecializationInfoByID(specID)
            return specName, specIcon
        end
    end
end
