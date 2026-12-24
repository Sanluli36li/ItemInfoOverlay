local ADDON_NAME, ItemInfoOverlay = ...

local Module = ItemInfoOverlay:NewModule("weeklyRewards")
local Utils = ItemInfoOverlay:GetModule("utils")
local L = ItemInfoOverlay.Locale
local Compat = ItemInfoOverlay.Compat

-- 宏伟宝库只在正式服存在, 怀旧服没有这个界面, 连事件都不注册
if not Compat.Caps.IS_STANDARD then
    return
end

local hookedFrames = {}

local function CreateObstruction(frame)
    if not Module:GetConfig("obstruction.enable") then
        if frame.obstruction then
            frame.obstruction:Hide()
        end
        return
    end

    if not frame.obstruction then
        frame.obstruction = CreateFrame("Frame", nil, frame)
        frame.obstruction:SetAllPoints(frame)
        frame.obstruction:SetFrameStrata("HIGH")

        frame.obstruction.texture = frame.obstruction:CreateTexture()
        frame.obstruction.texture:SetAllPoints(frame.obstruction)
        frame.obstruction.texture:SetColorTexture(0, 0, 0)

        frame.obstruction.text = frame.obstruction:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        frame.obstruction.text:SetPoint("BOTTOM", frame.obstruction, "BOTTOM", 0, 10)
        frame.obstruction.text:SetText("")

        frame.obstruction:SetScript("OnMouseUp", function (self)
            self:Hide()
            if self.isMyth then
                PlaySound(SOUNDKIT.UI_LEGENDARY_LOOT_TOAST)
            end
        end)
    end

    if frame.info and frame.hasRewards and frame.info.rewards and frame.info.type ~= 5 then
        frame.obstruction.isMyth = false
        frame.obstruction.text:SetText("")
        frame.obstruction:Show()

        local dbid
        for _, rewardInfo in ipairs(frame.info.rewards) do
            if rewardInfo.type == Enum.CachedRewardType.Item
                and rewardInfo.itemDBID
                and rewardInfo.id
                and not C_Item.IsItemKeystoneByID(rewardInfo.id) then
                dbid = rewardInfo.itemDBID
            end
        end

        if dbid then
            local hyperlink = C_WeeklyRewards.GetItemHyperlink(dbid)
            if hyperlink then
                -- 物品数据尚未缓存时先占位, 等 GET_ITEM_INFO_RECEIVED 后再刷新
                if not C_Item.GetItemInfo(hyperlink) then
                    frame.obstruction.text:SetText("...")
                    return
                end

                local itemUpgradeInfo = C_Item.GetItemUpgradeInfo(hyperlink)
                if itemUpgradeInfo and itemUpgradeInfo.trackString then
                    frame.obstruction.text:SetText(Utils.GetColoredItemLevelText(itemUpgradeInfo.trackString, hyperlink))
                    frame.obstruction.isMyth = itemUpgradeInfo.trackStringID == 978
                else
                    local itemLevel = C_Item.GetDetailedItemLevelInfo(hyperlink)
                    if itemLevel and itemLevel > 0 then
                        frame.obstruction.text:SetText(Utils.GetColoredItemLevelText(string.format(ITEM_LEVEL, itemLevel), hyperlink))
                    end
                end
            end
        end
    else
        frame.obstruction:Hide()
    end
end

function Module:RefreshAllObstructions()
    if not WeeklyRewardsFrame or not WeeklyRewardsFrame.Activities then
        return
    end

    for _, frame in pairs(WeeklyRewardsFrame.Activities) do
        CreateObstruction(frame)
    end
end

function Module:SetupWeeklyRewards()
    if not WeeklyRewardsFrame then
        return
    end

    if not hookedFrames[WeeklyRewardsFrame] then
        hookedFrames[WeeklyRewardsFrame] = true
        WeeklyRewardsFrame:HookScript("OnShow", function()
            self:SetupWeeklyRewards()
        end)
    end

    if not WeeklyRewardsFrame.Activities then
        return
    end

    for _, frame in pairs(WeeklyRewardsFrame.Activities) do
        if not hookedFrames[frame] then
            hookedFrames[frame] = true
            hooksecurefunc(frame, "Refresh", CreateObstruction)
        end
    end

    self:RefreshAllObstructions()
end

function Module:WEEKLY_REWARDS_UPDATE()
    self:RefreshAllObstructions()
end
Module:RegisterEvent("WEEKLY_REWARDS_UPDATE")

-- 物品数据加载完成后刷新遮挡上的装等, 避免一直停留在占位状态
function Module:GET_ITEM_INFO_RECEIVED(itemID, success)
    if success == false then
        return
    end

    if WeeklyRewardsFrame and WeeklyRewardsFrame:IsShown() then
        self:RefreshAllObstructions()
    end
end
Module:RegisterEvent("GET_ITEM_INFO_RECEIVED")

function Module:ADDON_LOADED(addon)
    if addon == "Blizzard_WeeklyRewards" then
        self:SetupWeeklyRewards()
    end
end
Module:RegisterEvent("ADDON_LOADED")

function Module:AfterLogin()
    if WeeklyRewardsFrame then
        self:SetupWeeklyRewards()
    end
end
