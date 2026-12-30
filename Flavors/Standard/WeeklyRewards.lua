local ADDON_NAME, ItemInfoOverlay = ...

local Module = ItemInfoOverlay:NewModule("weeklyRewards")
local Utils = ItemInfoOverlay:GetModule("utils")
local Compat = ItemInfoOverlay.Compat

-- 宏伟宝库只在正式服存在, 怀旧服没有这个界面, 连事件都不注册
if not Compat.Caps.IS_STANDARD then
    return
end

local hookedFrames = {}
local revealedRewards = {}
local pendingItems = {}

local function GetRewardItem(frame)
    local displayed = frame.ItemFrame and frame.ItemFrame.displayedItemDBID
    local item
    for _, reward in ipairs(frame.info.rewards) do
        if reward.type == Enum.CachedRewardType.Item and reward.itemDBID and reward.id
            and not C_Item.IsItemKeystoneByID(reward.id) then
            item = reward
            if reward.itemDBID == displayed then
                break
            end
        end
    end
    return item
end

local function UpdateObstruction(frame)
    pendingItems[frame] = nil
    local info = frame.info
    if not Module:GetConfig("obstruction.enable") or not info or not frame.hasRewards
        or not info.rewards or info.type == 5 then
        if frame.obstruction then
            frame.obstruction:Hide()
        end
        return
    end

    -- 同一栏位可能换到另一件同名装备, 用奖励实例而非物品 ID 区分。
    local item = GetRewardItem(frame)
    local rewardKey = item and item.itemDBID or info.claimID or info.id or frame
    if revealedRewards[frame] == rewardKey then
        return
    end
    revealedRewards[frame] = nil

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

        frame.obstruction:SetScript("OnMouseUp", function(self)
            revealedRewards[frame] = self.rewardKey
            pendingItems[frame] = nil
            self:Hide()
            if self.isMyth then
                PlaySound(SOUNDKIT.UI_LEGENDARY_LOOT_TOAST)
            end
        end)
    end

    local obstruction = frame.obstruction
    obstruction.rewardKey = rewardKey
    obstruction.isMyth = false
    obstruction.text:SetText("")
    obstruction:Show()
    if not item then
        return
    end

    local hyperlink = C_WeeklyRewards.GetItemHyperlink(item.itemDBID)
    if not hyperlink or not C_Item.GetItemInfo(hyperlink) then
        pendingItems[frame] = item.id
        obstruction.text:SetText("...")
        return
    end

    local itemUpgradeInfo = C_Item.GetItemUpgradeInfo(hyperlink)
    if itemUpgradeInfo and itemUpgradeInfo.trackString then
        obstruction.text:SetText(Utils.GetColoredItemLevelText(itemUpgradeInfo.trackString, hyperlink))
        obstruction.isMyth = itemUpgradeInfo.trackStringID == 978
    else
        local itemLevel = C_Item.GetDetailedItemLevelInfo(hyperlink)
        if itemLevel and itemLevel > 0 then
            obstruction.text:SetText(Utils.GetColoredItemLevelText(string.format(ITEM_LEVEL, itemLevel), hyperlink))
        end
    end
end

function Module:RefreshAllObstructions()
    if not WeeklyRewardsFrame or not WeeklyRewardsFrame.Activities then
        return
    end

    for _, frame in pairs(WeeklyRewardsFrame.Activities) do
        UpdateObstruction(frame)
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
        WeeklyRewardsFrame:HookScript("OnHide", function()
            wipe(revealedRewards)
            wipe(pendingItems)
        end)
    end

    if not WeeklyRewardsFrame.Activities then
        return
    end

    for _, frame in pairs(WeeklyRewardsFrame.Activities) do
        if not hookedFrames[frame] then
            hookedFrames[frame] = true
            hooksecurefunc(frame, "Refresh", UpdateObstruction)
        end
    end

    self:RefreshAllObstructions()
end

function Module:WEEKLY_REWARDS_UPDATE()
    self:RefreshAllObstructions()
end
Module:RegisterEvent("WEEKLY_REWARDS_UPDATE")

-- 只补刷仍在等这件物品的栏位, 无关物品加载不影响宝库。
function Module:GET_ITEM_INFO_RECEIVED(itemID, success)
    if success == false or not WeeklyRewardsFrame or not WeeklyRewardsFrame:IsShown() then
        return
    end

    for frame, pendingID in pairs(pendingItems) do
        if pendingID == itemID then
            UpdateObstruction(frame)
        end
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
