local ADDON_NAME, ItemInfoOverlay = ...

local Module = ItemInfoOverlay:NewModule("tooltip")
local Utils = ItemInfoOverlay:GetModule("utils")
local Compat = ItemInfoOverlay.Compat

-- 正式服会用 secret 值包装单位信息, 读之前统一挡掉
local issecretvalue = issecretvalue or function() return false end

local CONFIG_ENABLE = "enable"
local CONFIG_ITEM_LEVEL = "itemLevel.enable"
local CONFIG_TALENT = "talentPoints.enable"
local CONFIG_SELF = "self.enable"

-- 装等和天赋都是"长期有效": 有旧值就先把旧值显示上去, 过期只代表值得重新观察, 不清数据
-- 下面两个有效期只决定"多久之后允许重扫", 与显示无关 (比如实但过时的数字更没用的是 N/A)
local ITEM_LEVEL_CACHE_TTL = 60
-- 天赋基本不会变, 用不着跟着装等一分钟一刷
local TALENT_CACHE_TTL = 1800
-- 缓存条目上限, 超出后整体清空 (与聊天链接缓存同一种做法, 不做 LRU)
local CACHE_LIMIT = 300

-- 观察结果缓存: guid -> { 时间, 值, 是否仍缺物品数据 }
-- 装等和天赋共用同一套过期判断、容量清空和按队伍 GUID 裁剪逻辑
local function CreateGuidCache(ttl)
    local Cache = {}
    local entries = {}
    local count = 0

    -- 不看时效: 过期的旧值继续顶上, 等到新数据回来再覆盖
    function Cache:Get(guid)
        local cached = entries[guid]
        return cached and cached[2]
    end

    -- 是否还在有效期内, 只用于判断要不要重新观察, 与显示无关
    function Cache:IsFresh(guid)
        local cached = entries[guid]
        return cached and not cached[3] and cached[1] + ttl > GetTime()
    end

    function Cache:Store(guid, value, incomplete)
        if not entries[guid] then
            count = count + 1
            if count > CACHE_LIMIT then
                wipe(entries)
                count = 1
            end
        end

        entries[guid] = { GetTime(), value, incomplete }
    end

    function Cache:Prune(inGroup)
        local remaining = 0
        for guid in pairs(entries) do
            if inGroup[guid] then
                remaining = remaining + 1
            else
                entries[guid] = nil
            end
        end
        count = remaining
    end

    return Cache
end

-- 鼠标在目标上停留多久才真正发起观察:
-- 快速扫过一串单位时, 每次悬停都发 NotifyInspect 只会被客户端节流丢掉, 反而一个都拿不到
local DWELL_DELAY = 0.25
-- 在途观察请求的等待上限, 超过就当作这次请求已经丢了, 允许发下一个
local REQUEST_TIMEOUT = 1.2

-- 天赋点数据可能晚于 INSPECT_READY 到达, 隔一会儿补查几次
local TALENT_RETRY_COUNT = 4
local TALENT_RETRY_INTERVAL = 0.5
-- 补查的等待窗口, 过了这个点还没拿到就让显示从 "..." 落到 N/A
local TALENT_PENDING_WINDOW = TALENT_RETRY_COUNT * TALENT_RETRY_INTERVAL + 0.5

-- 观察结果缓存: guid -> { 时间, 物品等级 } / guid -> { 时间, 主天赋文本 }
local itemLevelCache = CreateGuidCache(ITEM_LEVEL_CACHE_TTL)
local talentCache = CreateGuidCache(TALENT_CACHE_TTL)
-- 观察天赋共用客户端的当前目标。每轮补查独占一个表, 即使切回同一 GUID 也能识别旧回调
local talentPending

-- 同时只发一个观察请求。停留计时和等待上一人返回共用一个位置, 只保留最新悬停目标
local pendingInspect, queuedInspect

-- 每个 GUID 只保留最新一轮采样的回调, 旧回调不能覆盖它的结果
local samplingGuid = {}

-- 当前显示着数据的 tooltip (弱键: tooltip 被回收后自动移出)
local activeTooltips = setmetatable({}, { __mode = "k" })

local function GetTooltipUnitGUID(tooltip)
    local info = tooltip:GetPrimaryTooltipInfo()
    local data = info and info.tooltipData
    if not data or issecretvalue(data.type) or data.type ~= Enum.TooltipDataType.Unit then
        return
    end
    if not issecretvalue(data.guid) then
        return data.guid
    end
end

local function GetTooltipUnitInfo(tooltip)
    local guid = GetTooltipUnitGUID(tooltip)
    local unit = guid and UnitTokenFromGUID(guid)
    if not issecretvalue(unit) then
        return unit, guid
    end
end

-- 天赋缓存写入成功后顺带清掉待查标记
local function StoreTalent(guid, text)
    talentCache:Store(guid, text)
    talentPending = nil
end

local function IsTalentPending(guid)
    return talentPending and talentPending.guid == guid and GetTime() < talentPending.deadline
end

-- 天赋从 10 级开始解锁, 更低等级的目标不可能有天赋点, 不必观察
local MIN_TALENT_LEVEL = 10

local function HasTalentUnlocked(unit)
    if not unit then
        return false
    end

    local level = UnitLevel(unit)
    if level and level > 0 then
        return level >= MIN_TALENT_LEVEL
    end

    -- 读不到等级(-1)时放行, 免得把看得见却读不到等级的目标当成低等级
    return true
end

-- 往 tooltip 里加一行"标签: 数值", 返回右侧文字的引用
-- 行号用加之前后的 NumLines 差值定位: 之后再有别的插件追加行也不会顶偏我们的下标
-- 下面两列宽度按文字实际宽度预留: AddDoubleLine 之后再用 FontString:SetText 把右值从 "..."
-- 换成较长的天赋文本时, 提示框不会自己重新计算宽度; 目标名字较短时右列会向左压到标签上
local DOUBLE_LINE_HORIZONTAL_PADDING = 40

local function GetFontStringWidth(fontString)
    if not fontString then
        return nil
    end

    local width
    if fontString.GetUnboundedStringWidth then
        width = fontString:GetUnboundedStringWidth()
    elseif fontString.GetStringWidth then
        width = fontString:GetStringWidth()
    end

    -- 正式服提示里带 secret 文本时, 测出来的宽度也会是 secret 值, 不能参与算术
    if width == nil or issecretvalue(width) then
        return nil
    end
    return width
end

-- SetMinimumWidth 会一直留在复用的 tooltip 上, 所以记录原值并在清空/隐藏时还原
local function RestoreTooltipMinWidth(tooltip)
    local applied = tooltip.iioAppliedMinWidth
    if not applied then
        return
    end

    if tooltip.SetMinimumWidth and tooltip.GetMinimumWidth then
        local current = tooltip:GetMinimumWidth()
        if current ~= nil and not issecretvalue(current) and current == applied then
            tooltip:SetMinimumWidth(tooltip.iioBaseMinWidth or 0)
        end
    end
    tooltip.iioAppliedMinWidth = nil
    tooltip.iioBaseMinWidth = nil
end

local function FitTooltipDoubleLine(tooltip, left, right)
    if not (tooltip and left and right and tooltip.SetMinimumWidth and tooltip.GetMinimumWidth) then
        return
    end

    local leftWidth = GetFontStringWidth(left)
    local rightWidth = GetFontStringWidth(right)
    if not leftWidth or not rightWidth then
        return
    end

    local current = tooltip:GetMinimumWidth()
    if current == nil then
        current = 0
    elseif issecretvalue(current) then
        return
    end

    local required = math.ceil(leftWidth + rightWidth) + DOUBLE_LINE_HORIZONTAL_PADDING
    if current >= required then
        return
    end

    if not tooltip.iioAppliedMinWidth or current ~= tooltip.iioAppliedMinWidth then
        tooltip.iioBaseMinWidth = current
    end
    tooltip.iioAppliedMinWidth = required
    tooltip:SetMinimumWidth(required)
end

local function AddStatLine(tooltip, label, text)
    local before = tooltip:NumLines()
    tooltip:AddDoubleLine(label, text, nil, nil, nil, 1, 1, 1)

    local index = tooltip:NumLines()
    if index <= before then
        return
    end

    local name = tooltip:GetName()
    local left = tooltip.GetLeftLine and tooltip:GetLeftLine(index)
    if not left and name then
        left = _G[name.."TextLeft"..index]
    end

    local right = tooltip.GetRightLine and tooltip:GetRightLine(index)
    if not right and name then
        right = _G[name.."TextRight"..index]
    end

    if right then
        if tooltip.iioGuid then
            right.iioLeftLine = left
            right.iioTooltip = tooltip
        end
        FitTooltipDoubleLine(tooltip, left, right)
    end

    return right
end

local function SetLineText(line, text)
    if line and line.SetText then
        line:SetText(text)
        if line.iioTooltip and line.iioLeftLine then
            FitTooltipDoubleLine(line.iioTooltip, line.iioLeftLine, line)
        end
    end
end

local function StopLineTicker(line)
    if line.iioDotTicker then
        line.iioDotTicker:Cancel()
        line.iioDotTicker = nil
        line.iioDotFrame = nil
    end
end

local function ReleaseStatLine(line)
    if line then
        StopLineTicker(line)
        line.iioLeftLine = nil
        line.iioTooltip = nil
    end
end

-- 提示框和文字行都会被其他内容复用。清理显示状态, 不影响已发出的观察和缓存。
local function ClearTooltipLines(tooltip)
    activeTooltips[tooltip] = nil
    tooltip.iioGuid = nil
    ReleaseStatLine(tooltip.iioLevelLine)
    ReleaseStatLine(tooltip.iioTalentLine)
    tooltip.iioLevelLine = nil
    tooltip.iioTalentLine = nil
    RestoreTooltipMinWidth(tooltip)
end

local function IsCurrentUnitTooltip(tooltip)
    return tooltip.iioGuid and tooltip:IsShown() and GetTooltipUnitGUID(tooltip) == tooltip.iioGuid
end

-- "..." 用逐帧补点表示在等: 三帧都是 3 个字符宽, 不会带得 tooltip 宽度来回抖
-- (不用 Alpha 呼吸的原因: 单行淡入淡出在密集的 tooltip 里几乎看不出来)
local PENDING_DOT_FRAMES = { ".  ", ".. ", "..." }
local PENDING_DOT_INTERVAL = 0.35

local function SetLinePending(line, pending)
    if not line then
        return
    end

    if pending then
        if not line.iioDotTicker then
            line.iioDotFrame = 1
            line:SetText(PENDING_DOT_FRAMES[1])
            local ticker
            ticker = Compat.API.NewTicker(PENDING_DOT_INTERVAL, function()
                if line.iioDotTicker ~= ticker then
                    return
                end
                if not IsCurrentUnitTooltip(line.iioTooltip) then
                    ClearTooltipLines(line.iioTooltip)
                    return
                end
                line.iioDotFrame = line.iioDotFrame % #PENDING_DOT_FRAMES + 1
                line:SetText(PENDING_DOT_FRAMES[line.iioDotFrame])
            end)
            line.iioDotTicker = ticker
        else
            -- 已经在转: 把刷新时被覆盖成 "..." 的文本拉回当前帧
            line:SetText(PENDING_DOT_FRAMES[line.iioDotFrame])
        end
    else
        StopLineTicker(line)
    end
end

-- 按缓存/在途状态刷新一个 tooltip 的两行
-- 没有数据也没有在等的时候显示 N/A, 不让 "..." 无限挂在那里
local function RefreshTooltip(tooltip)
    local guid = tooltip.iioGuid
    if not guid then
        return
    end

    local itemLevel = itemLevelCache:Get(guid)
    -- 停留等待期和请求在途都算"在等", 免得先闪一下 N/A
    local waiting = (pendingInspect and pendingInspect.guid == guid)
        or (queuedInspect and queuedInspect.guid == guid)

    if samplingGuid[guid] then
        -- 观察数据还在陆续到位: 一律显示 "..."，等取样稳定后再换成数值
        SetLineText(tooltip.iioLevelLine, "...")
        SetLinePending(tooltip.iioLevelLine, true)
    elseif itemLevel then
        SetLineText(tooltip.iioLevelLine, itemLevel)
        SetLinePending(tooltip.iioLevelLine, false)
    elseif waiting then
        SetLineText(tooltip.iioLevelLine, "...")
        SetLinePending(tooltip.iioLevelLine, true)
    else
        SetLineText(tooltip.iioLevelLine, "N/A")
        SetLinePending(tooltip.iioLevelLine, false)
    end

    if tooltip.iioTalentLine then
        local talentText = talentCache:Get(guid)
        local talentWaiting = waiting or IsTalentPending(guid)
        if talentText then
            SetLineText(tooltip.iioTalentLine, talentText)
        elseif talentWaiting then
            SetLineText(tooltip.iioTalentLine, "...")
        else
            SetLineText(tooltip.iioTalentLine, "N/A")
        end
        SetLinePending(tooltip.iioTalentLine, not talentText and talentWaiting)
    end
end

-- 同一目标可能同时挂在多个 tooltip 上 (对比提示等), 一起刷新
local function RefreshTooltipsForGuid(guid)
    for tooltip in pairs(activeTooltips) do
        if tooltip.iioGuid == guid then
            if IsCurrentUnitTooltip(tooltip) then
                RefreshTooltip(tooltip)
            else
                ClearTooltipLines(tooltip)
            end
        end
    end
end

local function CancelTalentRetry()
    if not talentPending then
        return
    end
    local guid = talentPending.guid
    talentPending = nil
    RefreshTooltipsForGuid(guid)
end

-- 包括观察面板或其他插件发起的观察, 在新结果到达之前就停止读取上一人的天赋
function Module:OnLogin()
    if not Compat.Caps.HAS_TALENT_POINTS then
        return
    end
    if type(NotifyInspect) == "function" then
        hooksecurefunc("NotifyInspect", CancelTalentRetry)
    end
    if type(ClearInspectPlayer) == "function" then
        hooksecurefunc("ClearInspectPlayer", CancelTalentRetry)
    end
end

local function CacheTalentPoints(guid, unit, pending)
    if not Compat.Caps.HAS_TALENT_POINTS or not unit then
        return
    end

    local text = Utils.GetTalentPointText(unit)
    if text then
        StoreTalent(guid, text)
        RefreshTooltipsForGuid(guid)
        return
    end

    -- 数据还没到 (或目标已经出了观察范围): 先标成"在等", 让 tooltip 显示跳动的 "..."
    -- 只有第一次进入等待时算截止时间, 后面的补查不再顺延, 否则 "..." 会一直续期
    if not pending then
        pending = { guid = guid, deadline = GetTime() + TALENT_PENDING_WINDOW, attempts = 0 }
        talentPending = pending
        RefreshTooltipsForGuid(guid)

        Compat.API.After(TALENT_PENDING_WINDOW, function()
            if talentPending == pending then
                CancelTalentRetry()
            end
        end)
    end

    if pending.attempts < TALENT_RETRY_COUNT then
        Compat.API.After(TALENT_RETRY_INTERVAL, function()
            if talentPending ~= pending or not IsTalentPending(guid) then
                return
            end
            local freshUnit = UnitTokenFromGUID(guid)
            if freshUnit then
                pending.attempts = pending.attempts + 1
                CacheTalentPoints(guid, freshUnit, pending)
            end
        end)
    end
end

-- 玩家自己打开了观察面板时不要去抢观察目标, 否则面板会跳到别人身上
local function CanIssueInspect()
    return not (InspectFrame and InspectFrame:IsShown())
end

local function IsTooltipEnabled()
    return Module:GetConfig(CONFIG_ENABLE)
end

local function ShouldShowItemLevel()
    return IsTooltipEnabled() and Module:GetConfig(CONFIG_ITEM_LEVEL)
end

-- 天赋行是否显示: 开关打开, 且本版本能读天赋树 (Compat.Caps.HAS_TALENT_POINTS, 正式服为 false)
local function ShouldShowTalent()
    return IsTooltipEnabled() and Module:GetConfig(CONFIG_TALENT) and Compat.Caps.HAS_TALENT_POINTS
end

-- 多返回值版本的第二项是已装备装等。只有单返回值的旧接口才用第一项。
local function SelectEquippedItemLevel(overall, ...)
    if select("#", ...) == 0 then
        return overall
    end
    local equipped = ...
    return equipped
end

-- 自身信息直接读 API, 不经过观察与缓存
local function GetSelfItemLevel()
    if not GetAverageItemLevel then
        return nil
    end
    local itemLevel = SelectEquippedItemLevel(GetAverageItemLevel())
    if not issecretvalue(itemLevel) and type(itemLevel) == "number" and itemLevel > 0 then
        return math.floor(itemLevel)
    end
end

local function GetSelfTalentText(unit)
    local GetTalentPointText = Utils.GetTalentPointText
    if not GetTalentPointText then
        return nil
    end

    local text = GetTalentPointText(unit)
    if text and not issecretvalue(text) then
        return text
    end
end

-- 值不值得再观察一次: 只考虑真的会显示的项, 两个开关都关时不会为缓存而观察
local function NeedsInspect(guid)
    if ShouldShowItemLevel() and not samplingGuid[guid] and not itemLevelCache:IsFresh(guid) then
        return true
    end
    return ShouldShowTalent() and HasTalentUnlocked(UnitTokenFromGUID(guid))
        and not IsTalentPending(guid) and not talentCache:IsFresh(guid)
end

local function CancelQueuedInspect()
    if queuedInspect then
        local guid = queuedInspect.guid
        queuedInspect = nil
        RefreshTooltipsForGuid(guid)
    end
end

-- 停留时间已满且上一请求已结束时才发出。等待期间可能已移开鼠标、走远或打开观察面板
local function TryRequestInspect()
    local request = queuedInspect
    if pendingInspect or not request or not request.ready then
        return
    end

    local tooltip, guid = request.tooltip, request.guid
    if not tooltip:IsShown() or tooltip.iioGuid ~= guid or not CanIssueInspect() or not NeedsInspect(guid) then
        CancelQueuedInspect()
        return
    end
    local unit, currentGuid = GetTooltipUnitInfo(tooltip)
    if currentGuid ~= guid or not unit or not UnitIsPlayer(unit) or not CanInspect(unit) then
        CancelQueuedInspect()
        return
    end

    queuedInspect = nil
    pendingInspect = request
    NotifyInspect(unit)
    RefreshTooltipsForGuid(guid)

    -- 客户端丢弃请求时也要放行下一人, 旧的超时回调不能结束新请求
    Compat.API.After(REQUEST_TIMEOUT + 0.1, function()
        if pendingInspect ~= request then
            return
        end
        pendingInspect = nil
        RefreshTooltipsForGuid(guid)
        TryRequestInspect()
    end)
end

-- 停留确认: 鼠标还停在同一目标上, 才值得发观察请求
local function ScheduleInspect(tooltip, guid)
    if queuedInspect and queuedInspect.tooltip == tooltip and queuedInspect.guid == guid then
        return  -- 同一提示反复刷新时沿用原来的停留计时
    end
    CancelQueuedInspect()
    if (pendingInspect and pendingInspect.guid == guid) or not NeedsInspect(guid) then
        return
    end

    -- 压根观察不了的目标 (超出距离 / 观察面板占着) 不要假装在等, 直接留 N/A
    local unit = UnitTokenFromGUID(guid)
    if not unit or not CanIssueInspect() or not CanInspect(unit) then
        return
    end

    local request = { tooltip = tooltip, guid = guid }
    queuedInspect = request
    Compat.API.After(DWELL_DELAY, function()
        if queuedInspect == request then
            request.ready = true
            TryRequestInspect()
        end
    end)
end

-- 经典旧世(client 1.15.x)的 Blizzard_SharedXMLGame.toc 明确 ExcludeLoadGameType vanilla,
-- TooltipDataHandler 不加载, TooltipDataProcessor 不存在; 先定义回调, 注册时再判空
local function OnUnitTooltipPostCall(tooltip, data)
    ClearTooltipLines(tooltip)

    local showItemLevel = ShouldShowItemLevel()
    local showTalent = ShouldShowTalent()
    if not showItemLevel and not showTalent then
        return
    end

    local unit, guid = GetTooltipUnitInfo(tooltip)
    if not guid or not unit or not UnitIsPlayer(unit) then
        return
    end

    -- tooltip 显示期间动画会一直转, 隐藏时停掉, 重新悬停时 PostCall 会再开
    -- 同时清掉我们自己抬高的最小宽度, 避免共享 GameTooltip 污染后续提示
    if not tooltip.iioHideHooked then
        tooltip.iioHideHooked = true
        tooltip:HookScript("OnHide", function(self)
            ClearTooltipLines(self)
            -- 鼠标已经离开, 这段停留等待作废, 免得下次悬停先看到残留的 "..."
            if queuedInspect and queuedInspect.tooltip == self then
                CancelQueuedInspect()
            end
        end)
        if hooksecurefunc then
            -- 同一目标重绘也会清行, 保留停留计时, 发请求前再核对目标。
            hooksecurefunc(tooltip, "ClearLines", ClearTooltipLines)
        end
    end

    -- 自身信息是独立子选项, 未开启时保持原来的行为, 不处理自己的鼠标提示
    local isSelf = UnitIsUnit("player", unit)
    if isSelf then
        if not Module:GetConfig(CONFIG_SELF) then
            return
        end

        if showItemLevel then
            AddStatLine(tooltip, STAT_AVERAGE_ITEM_LEVEL..":", GetSelfItemLevel() or "N/A")
        end
        if showTalent and HasTalentUnlocked(unit) then
            AddStatLine(tooltip, (TALENTS or "Talents")..":", GetSelfTalentText(unit) or "N/A")
        end
        return
    end

    activeTooltips[tooltip] = true

    tooltip.iioGuid = guid
    if showItemLevel then
        tooltip.iioLevelLine = AddStatLine(tooltip, STAT_AVERAGE_ITEM_LEVEL..":", "...")
    end
    if showTalent and HasTalentUnlocked(unit) then
        tooltip.iioTalentLine = AddStatLine(tooltip, (TALENTS or "Talents")..":", "...")
    end

    -- 先登记"在等"再刷新: 等待期一上来就是 "...", 不会先闪一下 N/A
    ScheduleInspect(tooltip, guid)
    RefreshTooltip(tooltip)
end

local TOOLTIP_TYPE_UNIT = Enum.TooltipDataType and Enum.TooltipDataType.Unit
if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and TOOLTIP_TYPE_UNIT then
    TooltipDataProcessor.AddTooltipPostCall(TOOLTIP_TYPE_UNIT, OnUnitTooltipPostCall)
end

-- 链接数短时间不变也可能只到了第一批装备。完整数据立即采用, 缺槽时逐渐降低采样频率,
-- 最长等待约 1.5 秒, 避免真实空槽导致持续扫描。首次采样在 INSPECT_READY 内立即执行
local INSPECT_RETRY_DELAYS = { 0.05, 0.05, 0.15, 0.25, 0.25, 0.25, 0.25, 0.25 }

local function MatchesInspectTarget(unit, guid)
    if issecretvalue(unit) or not unit then
        return false
    end
    local currentGuid = UnitGUID(unit)
    return not issecretvalue(currentGuid) and currentGuid == guid
end

function Module:INSPECT_READY(guid)
    -- 新结果取代上一轮观察, 即使这次目标无法解析或没有天赋也要作废旧回调
    CancelTalentRetry()
    if issecretvalue(guid) or not guid then
        return
    end

    -- 其他插件或观察面板也可能触发事件, 只有匹配的结果才能结束在途请求
    if pendingInspect and pendingInspect.guid == guid then
        pendingInspect = nil
    end
    if queuedInspect and queuedInspect.guid == guid then
        queuedInspect = nil
    end

    local showItemLevel, showTalent = ShouldShowItemLevel(), ShouldShowTalent()
    local unit = (showItemLevel or showTalent) and UnitTokenFromGUID(guid)
    if issecretvalue(unit) then
        unit = nil
    end
    samplingGuid[guid] = nil
    if unit and showItemLevel then
        local attempts, bestLevel = 0, nil

        local function SampleItemLevel()
            if samplingGuid[guid] ~= SampleItemLevel then
                return
            end
            -- mouseover 可能已换人。尝试从队伍等其他单位重新定位, 无法确认身份就停止采样。
            if not MatchesInspectTarget(unit, guid) then
                local replacement = UnitTokenFromGUID(guid)
                if not MatchesInspectTarget(replacement, guid) then
                    unit = nil
                    samplingGuid[guid] = nil
                    RefreshTooltipsForGuid(guid)
                    return
                end
                unit = replacement
            end

            local itemLevel, complete, pending = Utils.GetUnitAverageItemLevel(unit)
            -- 完整结果优先 (包括稍后才可用的客户端平均装等), 只有不完整的快照才取最大值
            if itemLevel and itemLevel > 0 and (complete or not bestLevel or itemLevel > bestLevel) then
                bestLevel = itemLevel
            end

            attempts = attempts + 1
            local delay = INSPECT_RETRY_DELAYS[attempts]
            if not complete and delay then
                Compat.API.After(delay, SampleItemLevel)
                return
            end

            -- 真正的空槽按 0 计入。已知有物品但装等仍未到时仅作临时显示, 下次悬停可重查
            if bestLevel then
                itemLevelCache:Store(guid, math.floor(bestLevel), pending)
            end
            samplingGuid[guid] = nil
            if attempts > 1 then
                RefreshTooltipsForGuid(guid)
            end
        end

        samplingGuid[guid] = SampleItemLevel
        SampleItemLevel()
    end

    if unit and showTalent and HasTalentUnlocked(unit) then
        CacheTalentPoints(guid, unit)
    end

    -- 先读取本次观察的天赋, 再切换客户端的观察目标。即使目标已经离开也要放行下一人
    RefreshTooltipsForGuid(guid)
    TryRequestInspect()
end
Module:RegisterEvent("INSPECT_READY")

-- 换地图后队伍外的玩家基本不会再被悬停到, 直接清掉, 免得缓存被战场/随机本的人填满
local function PruneCachesOutsideGroup()
    local inGroup = {}
    local units = { "player" }
    if IsInRaid() then
        for i = 1, GetNumGroupMembers() do
            units[#units + 1] = "raid"..i
        end
    elseif IsInGroup() then
        for i = 1, GetNumSubgroupMembers() do
            units[#units + 1] = "party"..i
        end
    end

    for _, unit in ipairs(units) do
        local guid = UnitGUID(unit)
        if guid and not issecretvalue(guid) then
            inGroup[guid] = true
        end
    end

    itemLevelCache:Prune(inGroup)
    talentCache:Prune(inGroup)

    -- 队伍已经换了, 还挂着的 "..." 没有意义
    if talentPending and not inGroup[talentPending.guid] then
        CancelTalentRetry()
    end
end

function Module:ZONE_CHANGED()
    PruneCachesOutsideGroup()
end
Module:RegisterEvent("ZONE_CHANGED")

Module.ZONE_CHANGED_NEW_AREA = Module.ZONE_CHANGED
Module:RegisterEvent("ZONE_CHANGED_NEW_AREA")
