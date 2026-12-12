local ADDON_NAME, ItemInfoOverlay = ...

local Module = ItemInfoOverlay:NewModule("tooltip")
local Utils = ItemInfoOverlay:GetModule("utils")
local L = ItemInfoOverlay.Locale

local issecretvalue = issecretvalue or function(unit)
    return false
end

local CONFIG_ITEM_LEVEL = "itemLevel.enable"

local playerItemLevelCache = { }
-- 三系天赋点分配的文本缓存 (键为 GUID), 只有能读天赋树的客户端才会有内容
local talentPointCache = { }

local itemLevelLine
local itemLevelTooltip
local itemLevelGuid
local talentLine
local isBlzInspecting
local isIIOInspecting
local lastInspectTime
local lastInspectGuid

local function GetTooltipUnitInfo(self)
    local info = self:GetPrimaryTooltipInfo()
    if info and info.tooltipData and info.tooltipData.type then
        if issecretvalue(info.tooltipData.type) then
            return
        end

        if self:IsTooltipType(Enum.TooltipDataType.Unit) then
            local guid = info.tooltipData.guid
            if issecretvalue(guid) then
                return
            end

            local unit = guid and UnitTokenFromGUID(guid)
            if issecretvalue(unit) then
                return
            end

            return unit, guid
        end
    end
end

local function RefreshItemLevelTooltip()
    if not itemLevelTooltip or not itemLevelLine then
        return
    end

    local unit, guid = GetTooltipUnitInfo(itemLevelTooltip)
    if not unit or guid ~= itemLevelGuid then
        return
    end

    if playerItemLevelCache[guid] then
        itemLevelLine:SetText(playerItemLevelCache[guid][2])
    elseif guid == lastInspectGuid then
        itemLevelLine:SetText("...")
    else
        itemLevelLine:SetText("N/A")
    end

    if talentLine and talentLine.SetText then
        if talentPointCache[guid] then
            talentLine:SetText(talentPointCache[guid])
        elseif guid == lastInspectGuid then
            talentLine:SetText("...")
        else
            talentLine:SetText("N/A")
        end
    end
end

-- 天赋数据不一定和 INSPECT_READY 同帧到达, 拿不到就隔一会儿重试几次
local function CacheTalentPoints(guid, unit, attempt)
    if not Utils.GetTalentPointText or not unit then
        return
    end

    local text = Utils.GetTalentPointText(unit)
    if text then
        talentPointCache[guid] = text
        RefreshItemLevelTooltip()
        return
    end

    attempt = attempt or 0
    if attempt < 4 then
        C_Timer.After(0.5, function()
            local freshUnit = UnitTokenFromGUID(guid)
            if freshUnit then
                CacheTalentPoints(guid, freshUnit, attempt + 1)
            end
        end)
    end
end

local function TryNotifyInspect(unit)
    if not UnitIsUnit("player", unit) and CanInspect(unit) then
        local guid = UnitGUID(unit)
        if issecretvalue(guid) then
            return
        end

        if lastInspectGuid == guid and lastInspectTime and lastInspectTime + 3 > GetTime() then
            -- 3秒内已尝试观察的单位不再重复观察
            return
        elseif playerItemLevelCache[guid] and playerItemLevelCache[guid][1] + 60 > GetTime() then
            -- 装等有效时间在1分钟内的 不再尝试更新
            return
        end

        if (
            not isBlzInspecting and
            (
                not lastInspectTime or
                (lastInspectTime and isIIOInspecting) or
                (lastInspectTime + 3 > GetTime())
            )
        ) then
            ClearInspectPlayer()
            NotifyInspect(unit)
            isIIOInspecting = true
        end
    end
end

TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Unit, function(self, data)
    if Module:GetConfig(CONFIG_ITEM_LEVEL) then
        local unit, guid = GetTooltipUnitInfo(self)

        if unit and UnitIsPlayer(unit) then
            if not UnitIsUnit("player", unit) then
                self:AddDoubleLine(STAT_AVERAGE_ITEM_LEVEL..":", "...", nil, nil, nil, 1, 1, 1)

                itemLevelTooltip = self
                itemLevelGuid = guid

                local line
                if self.GetRightLine then
                    line = self:GetRightLine(self:NumLines())
                end
                if not line and self:GetName() then
                    line = _G[self:GetName().."TextRight"..self:NumLines()]
                end
                itemLevelLine = line

                -- 能读天赋树的客户端 (无限) 顺带列出三系天赋点分配
                talentLine = nil
                if Utils.GetTalentPointText then
                    self:AddDoubleLine((TALENTS or "Talents")..":", "...", nil, nil, nil, 1, 1, 1)

                    local talentRight
                    if self.GetRightLine then
                        talentRight = self:GetRightLine(self:NumLines())
                    end
                    if not talentRight and self:GetName() then
                        talentRight = _G[self:GetName().."TextRight"..self:NumLines()]
                    end
                    talentLine = talentRight
                end

                RefreshItemLevelTooltip()
            end
        end
    end
end)

hooksecurefunc("InspectUnit", function (unit)
    -- print("InspectUnit:", unit, UnitGUID(unit))
    isBlzInspecting = true
    isIIOInspecting = false
end)

hooksecurefunc("NotifyInspect", function(unit)
    -- print("NotifyInspect:", unit, UnitGUID(unit))
    lastInspectTime = GetTime()
    lastInspectGuid = UnitGUID(unit)

    RefreshItemLevelTooltip()
end)

hooksecurefunc("ClearInspectPlayer", function()
    -- print("ClearInspectPlayer")
    lastInspectTime = nil
    lastInspectGuid = nil
    isBlzInspecting = false
end)

function Module:INSPECT_READY(guid)
    lastInspectTime = nil
    lastInspectGuid = nil

    if Module:GetConfig(CONFIG_ITEM_LEVEL) then
        local unit = UnitTokenFromGUID(guid)
        -- print("INSPECT_READY:", guid, unit)
        if unit then
            -- print(C_PaperDollInfo.GetInspectItemLevel(unit))
            local itemLevel = C_PaperDollInfo.GetInspectItemLevel(unit)
            playerItemLevelCache[guid] = { GetTime(), itemLevel }

            RefreshItemLevelTooltip()

            -- 观察完成的同时把三系天赋点分配也取下来
            CacheTalentPoints(guid, unit)
        end

        if isIIOInspecting then
            isIIOInspecting = false
            ClearInspectPlayer()
        end

        TryNotifyInspect("mouseover")
    end
end
Module:RegisterEvent("INSPECT_READY")

function Module:UPDATE_MOUSEOVER_UNIT()
    if Module:GetConfig(CONFIG_ITEM_LEVEL) then
        TryNotifyInspect("mouseover")
    end
end
Module:RegisterEvent("UPDATE_MOUSEOVER_UNIT")
