local ADDON_NAME, ItemInfoOverlay = ...

local Utils = ItemInfoOverlay:GetModule("utils")
local Compat = ItemInfoOverlay.Compat

--------------------
--- 框体
--------------------
local INVALID_OVERLAY = {
    SetItemFromLocation = function() end,
    SetItemFromLink = function() end,
    SetItemFromLootRoll = function() end
}

function Utils.GetItemInfoOverlay(frame, type)
    if type == false then
        -- 禁止显示
        if frame.ItemInfoOverlay then
            ItemInfoOverlay:GetModule("itemInfoOverlay"):ReleaseItemInfoOverlay(frame)
        end

        frame.ItemInfoOverlay = false
        return INVALID_OVERLAY
    elseif frame.ItemInfoOverlay then
        if type and not frame.ItemInfoOverlay.type then
            frame.ItemInfoOverlay.type = type
        end

        if frame.ItemInfoOverlay.type == type then
            return frame.ItemInfoOverlay
        else
            return INVALID_OVERLAY
        end

    elseif type == nil and frame.ItemInfoOverlay == false then
        return INVALID_OVERLAY
    else
        local overlay = ItemInfoOverlay:GetModule("itemInfoOverlay"):CreateItemInfoOverlay(frame)
        overlay.type = type
        return overlay
    end
end

--------------------
--- 设置界面预览
--------------------
-- 经典服的 ItemButtonMixin 只有 SetItemLocation/GetItemLocation, 没有 SetItemButtonTexture
-- 与 SetItemButtonQuality; 同名全局函数仍然在, 所以方法取不到时退回全局形式调用
local function CallItemButton(name, button, ...)
    local method = button[name]
    if method then
        return method(button, ...)
    end

    local func = rawget(_G, name)
    if func then
        return func(button, ...)
    end
end

-- 用指定链接填充设置界面预览: 物品数据载入后按真实物品同步图标与品质
-- itemID 存在时按 ID 创建 Item 对象 (比解析链接更稳妥), 链接用于读取完整数据(附魔/宝石等)
function Utils.SetPreviewItemFromLink(overlay, button, link, itemID)
    local item = itemID and Item:CreateFromItemID(itemID) or Item:CreateFromItemLink(link)
    item:ContinueOnItemLoad(function()
        local _, _, quality, _, _, _, _, _, _, icon = Compat.API.GetItemInfo(link)

        if icon then
            CallItemButton("SetItemButtonTexture", button, icon)
        end
        if quality then
            CallItemButton("SetItemButtonQuality", button, quality)
        end

        overlay:SetItemFromLink(link)
    end)
end

--------------------
--- 暴雪界面兼容
--------------------
-- 观察面板装备栏刷新钩子
-- 12.1.7 起 InspectPaperDollFrame_UpdateButtons 等全局函数改为 InspectPaperDollFrameMixin 的方法,
-- XML 的 mixin 会把方法复制到框体本身, 因此优先钩住 InspectPaperDollFrame 上的同名方法
function Utils.HookInspectPaperDollUpdate(callback)
    local inspectFrame = _G.InspectPaperDollFrame
    if inspectFrame and type(inspectFrame.UpdateButtons) == "function" then
        hooksecurefunc(inspectFrame, "UpdateButtons", callback)
    elseif _G.InspectPaperDollFrameMixin and type(_G.InspectPaperDollFrameMixin.UpdateButtons) == "function" then
        hooksecurefunc(_G.InspectPaperDollFrameMixin, "UpdateButtons", callback)
    elseif type(_G.InspectPaperDollFrame_UpdateButtons) == "function" then
        hooksecurefunc("InspectPaperDollFrame_UpdateButtons", callback)
    else
        -- 未知版本, 无法挂钩
        return false
    end

    return true
end