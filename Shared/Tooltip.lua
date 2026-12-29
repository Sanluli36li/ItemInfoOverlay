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

-- 观察结果缓存: guid -> { 时间, 值 }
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
        return cached and cached[1] + ttl > GetTime()
    end

    function Cache:Store(guid, value)
        if not entries[guid] then
            count = count + 1
            if count > CACHE_LIMIT then
                wipe(entries)
                count = 1
            end
        end

        entries[guid] = { GetTime(), value }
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

-- 悬停后还没发出观察请求的这段时间也要显示 "..." 而不是 N/A:
-- 先闪一下 N/A 再跳成 "..." 会很突兀, 只要这个目标还能观察, 等待期就统一按"在等"处理
-- guid -> 负责它的那次停留序列号 (同一目标可能被多个 tooltip 先后登记)
local dwellPending = {}

-- 同一时间只允许一个在途观察请求: 客户端只有一个"正在观察的目标"
local pendingGuid, pendingTime

-- 正在反复取样、等观察数据到齐的目标: 这期间提示行保持 "...", 不显示半截数据算出来的值
local samplingGuid = {}
-- 每个 guid 当前取样循环的代际号: 同一目标重复收到 INSPECT_READY 时, 新循环顶替旧循环
local samplingGeneration = {}

-- 每次悬停递增, 用来作废"鼠标已经移走"的延迟请求
local dwellSerial = 0

-- 当前显示着数据的 tooltip (弱键: tooltip 被回收后自动移出)
local activeTooltips = setmetatable({}, { __mode = "k" })

local function GetTooltipUnitInfo(tooltip)
    local info = tooltip:GetPrimaryTooltipInfo()
    if info and info.tooltipData and info.tooltipData.type then
        if issecretvalue(info.tooltipData.type) then
            return
        end

        if tooltip:IsTooltipType(Enum.TooltipDataType.Unit) then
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
        right.iioLeftLine = left
        right.iioTooltip = tooltip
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
            line.iioDotTicker = Compat.API.NewTicker(PENDING_DOT_INTERVAL, function()
                line.iioDotFrame = line.iioDotFrame % #PENDING_DOT_FRAMES + 1
                line:SetText(PENDING_DOT_FRAMES[line.iioDotFrame])
            end)
        else
            -- 已经在转: 把刷新时被覆盖成 "..." 的文本拉回当前帧
            line:SetText(PENDING_DOT_FRAMES[line.iioDotFrame])
        end
    elseif line.iioDotTicker then
        line.iioDotTicker:Cancel()
        line.iioDotTicker = nil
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
    local waiting = pendingGuid == guid or dwellPending[guid] ~= nil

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
        if tooltip.iioGuid == guid and tooltip:IsShown() then
            RefreshTooltip(tooltip)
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

-- 自身信息直接读 API, 不经过观察与缓存
local function GetSelfItemLevel()
    if not GetAverageItemLevel then
        return nil
    end
    local itemLevel = GetAverageItemLevel()
    if itemLevel and not issecretvalue(itemLevel) and itemLevel > 0 then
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
    if ShouldShowItemLevel() and not itemLevelCache:IsFresh(guid) then
        return true
    end
    return ShouldShowTalent() and HasTalentUnlocked(UnitTokenFromGUID(guid)) and not talentCache:IsFresh(guid)
end

local function RequestInspect(guid)
    if not guid or not CanIssueInspect() then
        return
    end

    if not NeedsInspect(guid) then
        return
    end

    local now = GetTime()
    if pendingGuid then
        if pendingGuid == guid then
            return
        end
        if now - pendingTime < REQUEST_TIMEOUT then
            -- 上一个请求还没结果, 等它超时再说, 别把它顶掉
            return
        end
        pendingGuid = nil
    end

    local unit = UnitTokenFromGUID(guid)
    if not unit or not UnitIsPlayer(unit) or not CanInspect(unit) then
        return
    end

    pendingGuid, pendingTime = guid, now
    NotifyInspect(unit)
    RefreshTooltipsForGuid(guid)

    -- 观察失败 (超出距离 / 客户端丢弃) 时没有人会回调, 到点自己把 "..." 降级成 N/A
    local requestTime = now
    Compat.API.After(REQUEST_TIMEOUT + 0.1, function()
        if pendingGuid ~= guid or pendingTime ~= requestTime then
            return
        end
        pendingGuid = nil
        RefreshTooltipsForGuid(guid)
    end)
end

-- 停留确认: 鼠标还停在同一目标上, 才值得发观察请求
local function ScheduleInspect(tooltip, guid)
    -- 压根观察不了的目标 (超出距离 / 观察面板占着) 不要假装在等, 直接留 N/A
    local unit = UnitTokenFromGUID(guid)
    if not unit or not CanIssueInspect() or not CanInspect(unit) then
        return
    end

    dwellSerial = dwellSerial + 1
    local serial = dwellSerial

    -- 从这一刻起就算"在等": 随后那次 RefreshTooltip 会直接显示 "...", 不必等请求真正发出去
    dwellPending[guid] = serial

    Compat.API.After(DWELL_DELAY, function()
        -- 只清自己登记的标记, 别把后来者的覆盖掉
        if dwellPending[guid] == serial then
            dwellPending[guid] = nil
        end

        if serial ~= dwellSerial then
            -- 期间已经悬停了别的目标, 这一批作废
            RefreshTooltipsForGuid(guid)
            return
        end
        if not tooltip:IsShown() or tooltip.iioGuid ~= guid then
            RefreshTooltipsForGuid(guid)
            return
        end

        RequestInspect(guid)
        -- 请求没发出去 (距离/在途/不需要) 时要把 "..." 收掉, 换成缓存值或 N/A
        RefreshTooltipsForGuid(guid)
    end)
end

-- 经典旧世(client 1.15.x)的 Blizzard_SharedXMLGame.toc 明确 ExcludeLoadGameType vanilla,
-- TooltipDataHandler 不加载, TooltipDataProcessor 不存在; 先定义回调, 注册时再判空
local function OnUnitTooltipPostCall(tooltip, data)
    -- tooltip 是复用的: 先停掉上一批行的补点动画并清引用, 免得刷新或动画打到别人的行上
    SetLinePending(tooltip.iioLevelLine, false)
    SetLinePending(tooltip.iioTalentLine, false)
    RestoreTooltipMinWidth(tooltip)
    tooltip.iioGuid = nil
    tooltip.iioLevelLine = nil
    tooltip.iioTalentLine = nil

    local showItemLevel = ShouldShowItemLevel()
    local showTalent = ShouldShowTalent()
    if not showItemLevel and not showTalent then
        return
    end

    local unit, guid = GetTooltipUnitInfo(tooltip)
    if not guid or not unit or not UnitIsPlayer(unit) then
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
            RestoreTooltipMinWidth(self)
            SetLinePending(self.iioLevelLine, false)
            SetLinePending(self.iioTalentLine, false)
            -- 鼠标已经离开, 这段停留等待作废, 免得下次悬停先看到残留的 "..."
            if self.iioGuid and dwellPending[self.iioGuid] then
                dwellPending[self.iioGuid] = nil
            end
        end)
        if hooksecurefunc then
            hooksecurefunc(tooltip, "ClearLines", RestoreTooltipMinWidth)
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
    if NeedsInspect(guid) then
        ScheduleInspect(tooltip, guid)
    end

    RefreshTooltip(tooltip)
end

local TOOLTIP_TYPE_UNIT = Enum.TooltipDataType and Enum.TooltipDataType.Unit
if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and TOOLTIP_TYPE_UNIT then
    TooltipDataProcessor.AddTooltipPostCall(TOOLTIP_TYPE_UNIT, OnUnitTooltipPostCall)
end

-- 悬停触发的观察, 装备数据经常在 INSPECT_READY 之后才陆续到位。
-- 缺格的快照算出来的平均值偏低, 而写进缓存后就不会再更新 (实测: 真实 30.2 被缓存成 14)。
-- 分母固定, 缺格只会让平均值更低, 不会更高, 所以连续取样取最大值必然对应最完整的那次快照。
local INSPECT_SAMPLE_ATTEMPTS = 30
local INSPECT_SAMPLE_INTERVAL = 0.05  -- 0.05s × 30 ≈ 1.5s 的总窗口, 数据一直不齐时的兜底上限
local INSPECT_SAMPLE_SAME_LIMIT = 2   -- 链接数连续相同的次数达到这个值, 认为数据已经稳定

local function CountEquippedLinks(unit)
    local count = 0
    for slot = 1, 19 do
        if GetInventoryItemLink(unit, slot) then
            count = count + 1
        end
    end
    return count
end

-- 正式服/熊猫人的客户端观察装等接口直接给出完整值, 不依赖逐槽位链接是否到齐,
-- 这条路走直接读取, 不经过取样门控 (否则会白白多等 0.2s 以上, 甚至被链接数拖住)
local function GetDirectInspectItemLevel(unit)
    if not (Compat.Caps.IS_STANDARD or Compat.Caps.IS_MISTS) then
        return nil
    end
    local GetInspectItemLevel = Compat.API.GetInspectItemLevel
    if not GetInspectItemLevel then
        return nil
    end
    local ok, itemLevel = pcall(GetInspectItemLevel, unit)
    if ok and itemLevel and itemLevel > 0 then
        return itemLevel
    end
end

function Module:INSPECT_READY(guid)
    -- 新结果取代上一轮观察, 即使这次目标无法解析或没有天赋也要作废旧回调
    CancelTalentRetry()

    -- 不管是本插件还是暴雪观察面板发起的观察, 结果都收进缓存
    if pendingGuid == guid then
        pendingGuid = nil
    end

    -- 两个开关都关时不处理, 但也不清缓存: 重新打开后旧值还能先用上
    local showItemLevel = ShouldShowItemLevel()
    local showTalent = ShouldShowTalent()
    if not showItemLevel and not showTalent then
        return
    end

    local unit = UnitTokenFromGUID(guid)
    if not unit then
        return
    end

    -- "接口 → 逐个槽位算平均"的兜底由 Utils 提供; 这里负责在数据陆续到位的过程中反复取样,
    -- 取样期间提示行保持 "...", 等链接数稳定后才把观察到的最大值写进缓存并显示
    -- (提示行按整数显示, 取整只在这里做)
    local attempts, bestLevel = 0, nil
    local lastLinkCount, sameCount = -1, 0
    local generation

    local function IsCurrentSampling()
        return generation ~= nil and samplingGeneration[guid] == generation
    end

    local function FinishSampling()
        if not IsCurrentSampling() then
            return
        end
        samplingGeneration[guid] = nil
        samplingGuid[guid] = nil
        RefreshTooltipsForGuid(guid)
    end

    local function SampleItemLevel()
        if not IsCurrentSampling() then
            return
        end
        attempts = attempts + 1
        -- 正式服会用 secret 值包装 UnitGUID 的返回值, 直接和 guid 比较会报错;
        -- 拿到 secret 值时无法确认目标是否换人, 只能继续取样等本轮结束
        local currentGuid = UnitGUID(unit)
        if not issecretvalue(currentGuid) and currentGuid ~= guid then
            FinishSampling()
            return
        end

        local itemLevel = Utils.GetUnitAverageItemLevel(unit)
        if itemLevel and itemLevel > 0 then
            itemLevel = math.floor(itemLevel)
            if not bestLevel or itemLevel > bestLevel then
                bestLevel = itemLevel
            end
        end

        -- 装备链接数连续几次不再增长, 说明这轮观察能拿到的最完整快照已经到了
        local linkCount = CountEquippedLinks(unit)
        if linkCount == lastLinkCount then
            sameCount = sameCount + 1
        else
            lastLinkCount, sameCount = linkCount, 0
        end

        local stable = bestLevel and sameCount >= INSPECT_SAMPLE_SAME_LIMIT
        local exhausted = attempts >= INSPECT_SAMPLE_ATTEMPTS

        if stable or exhausted then
            -- 稳定 (或确实等不到了) 才落缓存: 稳定时是完整快照的装等, 等不到时退回取到的最大值
            if bestLevel then
                itemLevelCache:Store(guid, bestLevel)
            end
            FinishSampling()
            return
        end

        Compat.API.After(INSPECT_SAMPLE_INTERVAL, SampleItemLevel)
    end

    if showItemLevel then
        local directItemLevel = GetDirectInspectItemLevel(unit)
        if directItemLevel then
            -- 直接拿到完整装等时, 若之前还有没跑完的取样循环, 一并作废
            samplingGeneration[guid] = nil
            samplingGuid[guid] = nil
            itemLevelCache:Store(guid, math.floor(directItemLevel))
            RefreshTooltipsForGuid(guid)
        else
            generation = (samplingGeneration[guid] or 0) + 1
            samplingGeneration[guid] = generation
            samplingGuid[guid] = true
            RefreshTooltipsForGuid(guid)
            SampleItemLevel()
        end
    end

    if showTalent and HasTalentUnlocked(unit) then
        CacheTalentPoints(guid, unit)
    end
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
