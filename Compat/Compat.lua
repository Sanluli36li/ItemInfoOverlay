local ADDON_NAME, ItemInfoOverlay = ...

-- 客户端 API 兼容层
-- 目的: 把各版本"名字不同 / 签名不同 / 根本没有"的官方接口收敛到一处, 版本文件只负责表现与统计口径
-- 约定:
--   1) Compat.Resolve(名字) / Compat.API.名字 返回原始实现, 客户端没有时为 nil; 不做任何返回值改造,
--      返回结构不同的接口(如 GetItemStats)放到 Compat/Item.lua 等域封装里归一
--   2) Compat.Caps 收拢"这个客户端有没有某项能力", 取代各文件里散落的判空与客户端判断
--   3) 热路径请在文件顶部取局部变量: local GetItemInfo = Compat.API.GetItemInfo,
--      只有加载/首次使用时才走解析与缓存

local Compat = {}
ItemInfoOverlay.Compat = Compat

local format, gmatch, lower, strtrim = string.format, string.gmatch, string.lower, strtrim

-- 统一定义表: { 统一名, { 候选实现路径... } }, 按顺序探测, 前者优先
-- 路径 "C_Item.GetItemInfo" 表示 _G.C_Item.GetItemInfo; "GetItemInfo" 表示 _G.GetItemInfo
local API_DEFS = {
	-- 物品基础
	{ "GetItemInfo",               { "C_Item.GetItemInfo", "GetItemInfo" } },
	{ "GetItemStats",              { "C_Item.GetItemStats", "GetItemStats" } },
	{ "GetItemSetInfo",            { "C_Item.GetItemSetInfo", "GetItemSetInfo" } },
	{ "GetItemQualityByID",        { "C_Item.GetItemQualityByID" } },
	{ "GetItemQualityColor",       { "C_Item.GetItemQualityColor" } },
	{ "GetItemClassInfo",          { "C_Item.GetItemClassInfo" } },
	{ "GetItemLink",               { "C_Item.GetItemLink" } },
	{ "GetItemGUID",               { "C_Item.GetItemGUID" } },
	{ "GetItemIDForItemInfo",      { "C_Item.GetItemIDForItemInfo" } },
	{ "GetItemUniquenessByID",     { "C_Item.GetItemUniquenessByID" } },
	{ "DoesItemExist",             { "C_Item.DoesItemExist" } },
	{ "IsEquippableItem",          { "C_Item.IsEquippableItem" } },
	{ "IsCosmeticItem",            { "C_Item.IsCosmeticItem", "IsCosmeticItem" } },
	{ "IsItemKeystoneByID",        { "C_Item.IsItemKeystoneByID", "IsItemKeystoneByID" } },
	{ "IsItemDataCachedByID",      { "C_Item.IsItemDataCachedByID" } },
	{ "RequestLoadItemDataByID",   { "C_Item.RequestLoadItemDataByID" } },

	-- 物品等级 / 升级
	{ "GetCurrentItemLevel",       { "C_Item.GetCurrentItemLevel", "GetCurrentItemLevel" } },
	{ "GetDetailedItemLevelInfo",  { "C_Item.GetDetailedItemLevelInfo" } },
	-- 无限服(1.60)把观察装等放在全局函数里, 没有 C_PaperDollInfo 的方法
	{ "GetInspectItemLevel",       { "C_PaperDollInfo.GetInspectItemLevel", "GetInspectItemLevel" } },
	{ "GetItemUpgradeInfo",        { "C_Item.GetItemUpgradeInfo" } },

	-- 插槽 / 宝石
	{ "GetItemNumSockets",         { "C_Item.GetItemNumSockets", "GetItemNumSockets" } },
	{ "GetItemGem",                { "C_Item.GetItemGem", "GetItemGem" } },
	{ "GetItemGemID",              { "C_Item.GetItemGemID", "GetItemGemID" } },
	{ "GetItemSocketInfo",         { "C_Item.GetItemSocketInfo" } },

	-- 套装 / 收藏
	{ "GetItemSetItems",           { "C_LootJournal.GetItemSetItems" } },
	{ "GetToyInfo",                { "C_ToyBox.GetToyInfo" } },

	-- 提示数据 (怀旧服没有 C_TooltipInfo, 全部为 nil)
	{ "GetBagItemTooltipInfo",     { "C_TooltipInfo.GetBagItem" } },
	{ "GetInventoryItemTooltipInfo", { "C_TooltipInfo.GetInventoryItem" } },
	{ "GetHyperlinkTooltipInfo",   { "C_TooltipInfo.GetHyperlink" } },
	{ "GetLootRollItemTooltipInfo", { "C_TooltipInfo.GetLootRollItem" } },

	-- 专精 / 职业
	{ "GetSpecialization",         { "C_SpecializationInfo.GetSpecialization", "GetSpecialization" } },
	{ "GetSpecializationInfo",     { "C_SpecializationInfo.GetSpecializationInfo", "GetSpecializationInfo" } },
	{ "GetNumSpecializationsForClassID", { "C_SpecializationInfo.GetNumSpecializationsForClassID", "GetNumSpecializationsForClassID" } },
	{ "GetSpecializationInfoByID", { "C_SpecializationInfo.GetSpecializationInfoByID", "GetSpecializationInfoByID" } },
	{ "GetInspectSpecialization",  { "C_SpecializationInfo.GetInspectSpecialization", "GetInspectSpecialization" } },
	-- 经典旧世/燃烧的远征没有专精, 只有"当前是哪一组天赋"(GetSpecializationInfo 的 groupIndex)
	{ "GetActiveSpecGroup",        { "C_SpecializationInfo.GetActiveSpecGroup", "GetActiveTalentGroup" } },
	{ "GetActiveTalentConfigID",   { "C_ClassTalents.GetActiveConfigID" } },
	{ "GetClassColor",             { "C_ClassColor.GetClassColor", "GetClassColor" } },
	{ "GetSpellInfo",              { "C_Spell.GetSpellInfo", "GetSpellInfo" } },
	{ "GetMasteryEffect",          { "GetMasteryEffect" } },

	-- 属性换算
	{ "GetCombatRating",           { "GetCombatRating" } },
	{ "GetCombatRatingBonus",      { "GetCombatRatingBonus" } },
	{ "GetCombatRatingBonusForCombatRatingValue", { "GetCombatRatingBonusForCombatRatingValue" } },

	-- 其他
	{ "GetBuildInfo",              { "GetBuildInfo" } },
	{ "IsAddOnLoaded",             { "C_AddOns.IsAddOnLoaded", "IsAddOnLoaded" } },
	{ "GetCurrencyInfoFromLink",   { "C_CurrencyInfo.GetCurrencyInfoFromLink", "GetCurrencyInfoFromLink" } },
	{ "GetKeystoneLevelRarityColor", { "C_ChallengeMode.GetKeystoneLevelRarityColor" } },
	{ "GetChallengeMapUIInfo",     { "C_ChallengeMode.GetMapUIInfo" } },
	{ "GetCurrentDisplaySeasonID", { "C_SeasonInfo.GetCurrentDisplaySeasonID" } },
	{ "GetItemReagentQualityInfo", { "C_TradeSkillUI.GetItemReagentQualityInfo" } },
	{ "GetWeeklyRewardItemHyperlink", { "C_WeeklyRewards.GetItemHyperlink" } },

	-- 计时器
	{ "After",                     { "C_Timer.After" } },
	{ "NewTimer",                  { "C_Timer.NewTimer" } },
	{ "NewTicker",                 { "C_Timer.NewTicker" } },
}

local definitions = {}      -- [统一名] = 候选路径表
local definitionOrder = {}  -- 声明顺序, 保证调试输出稳定

for _, def in ipairs(API_DEFS) do
	definitions[def[1]] = def[2]
	definitionOrder[#definitionOrder + 1] = def[1]
end

Compat.DefinitionOrder = definitionOrder

-- 解析结果缓存: false 表示"已解析过且客户端没有"
local resolveCache = {}
local resolvedPath = {}

local function LookupPath(path)
	local value = _G
	for part in gmatch(path, "[^.]+") do
		if type(value) ~= "table" then
			return nil
		end
		value = value[part]
	end
	if type(value) ~= "function" then
		return nil
	end
	return value
end

local function Resolve(name)
	local cached = resolveCache[name]
	if cached ~= nil then
		return cached or nil
	end

	local func
	local paths = definitions[name]
	if paths then
		for _, path in ipairs(paths) do
			func = LookupPath(path)
			if func then
				resolvedPath[name] = path
				break
			end
		end
	end

	resolveCache[name] = func or false
	return func
end
Compat.Resolve = Resolve

-- 调试用: 某个统一名最终解析到的实现路径
function Compat.GetResolvedPath(name)
	Resolve(name)
	return resolvedPath[name]
end

-- 取实现的主入口: 首次访问解析并缓存进表, 之后就是普通表读取
-- 注意热路径仍建议在文件顶部取成局部变量
Compat.API = setmetatable({}, {
	__index = function(tbl, name)
		local func = Resolve(name)
		if func then
			rawset(tbl, name, func)
		end
		return func
	end,
})

--------------------
--- 能力标记
--------------------
local caps

-- 版本模块手动打开的能力, 独立于客户端探测结果保存,
-- 这样 RefreshCaps 重算后不会被冲掉
local capOverrides = {}

-- 远程/圣物栏位 ID: 靠槽位名反查, 移除该栏的客户端(正式服/熊猫人)拿不到槽位
-- 各客户端登记的名字大小写不统一, 两种写法都试; 返回实际槽位号供各模块统一使用
local RANGED_SLOT_NAMES = { "RangedSlot", "RANGEDSLOT" }

local function GetRangedSlotID()
	local getSlotInfo = rawget(_G, "GetInventorySlotInfo")
	if type(getSlotInfo) ~= "function" then
		return nil
	end
	for _, slotName in ipairs(RANGED_SLOT_NAMES) do
		local ok, slotID = pcall(getSlotInfo, slotName)
		if ok and type(slotID) == "number" then
			return slotID
		end
	end
	return nil
end

local function ComputeCaps()
	local standardProjectID = rawget(_G, "WOW_PROJECT_MAINLINE") or 1
	local vanillaProjectID = rawget(_G, "WOW_PROJECT_CLASSIC") or 2
	local tbcProjectID = rawget(_G, "WOW_PROJECT_BURNING_CRUSADE_CLASSIC") or 5
	local wrathProjectID = rawget(_G, "WOW_PROJECT_WRATH_CLASSIC") or 11
	local cataProjectID = rawget(_G, "WOW_PROJECT_CATACLYSM_CLASSIC") or 14
	local mistsProjectID = rawget(_G, "WOW_PROJECT_MISTS_CLASSIC") or 19
	local foreverProjectID = rawget(_G, "WOW_PROJECT_FOREVER") or 18

	local isStandard = WOW_PROJECT_ID == standardProjectID
	local isVanilla = WOW_PROJECT_ID == vanillaProjectID
	local isMists = WOW_PROJECT_ID == mistsProjectID
	local isForever = WOW_PROJECT_ID == foreverProjectID

	-- 家族: 暴雪把客户端分成 mainline(正式服/无限) 与 classic(怀旧各版本) 两个家族.
	-- 版本目录按游戏类型划分 (Flavors/Standard, Flavors/Mists ...), 家族只以标记的形式存在
	local isClassicFamily = isVanilla or isMists
		or WOW_PROJECT_ID == tbcProjectID or WOW_PROJECT_ID == wrathProjectID or WOW_PROJECT_ID == cataProjectID

	local tooltipInfo = rawget(_G, "C_TooltipInfo")
	local rangedSlotID = GetRangedSlotID()

	local result = {
		-- 游戏类型
		IS_STANDARD = isStandard,
		IS_VANILLA = isVanilla,
		IS_FOREVER = isForever,
		-- MoP Classic 的 WOW_PROJECT_ID 是 19, 与经典旧世、无限、正式服都不同
		IS_MISTS = isMists,
		IS_MAINLINE_FAMILY = not isClassicFamily,
		IS_CLASSIC_FAMILY = isClassicFamily,

		-- 宝石与插槽: 经典旧世与无限(60级上限的版本)都没有, 燃烧的远征之后的版本才有
		HAS_ITEM_SOCKETS = not (isVanilla or isForever),

		-- 远程/圣物栏位: 正式服与熊猫人已移除, 经典旧世与无限仍在使用,
		-- 平均装等的槽位分母要据此 +1; RANGED_SLOT_ID 为客户端实际槽位号
		HAS_RANGED_SLOT = rangedSlotID ~= nil,
		RANGED_SLOT_ID = rangedSlotID,

		-- 三系天赋点 (无限服的专精要靠它推断): 客户端没有这项数据, 由实现了
		-- GetTalentPointText 的版本模块通过 Compat.SetCapability 打开
		HAS_TALENT_POINTS = false,

		-- 数据来源
		HAS_TOOLTIP_INFO = type(tooltipInfo) == "table" and type(tooltipInfo.GetInventoryItem) == "function",
		-- 物品提示是否带物品等级行: 只有正式服按提示取装等 (无限服提示里没有装等行,
		-- 怀旧各版本也没有 C_TooltipInfo)
		HAS_TOOLTIP_ITEM_LEVEL = isStandard,
		HAS_ITEM_STATS = Resolve("GetItemStats") ~= nil,
		HAS_ITEM_SET_TOTAL = Resolve("GetItemSetItems") ~= nil,

		-- 正式服专有概念
		HAS_UPGRADE_TRACK = Resolve("GetItemUpgradeInfo") ~= nil,
		HAS_SOCKET_PUNCH = isStandard,
		HAS_PVP_ITEM_LEVEL = isStandard,

		-- 专精
		HAS_SPECIALIZATION = Resolve("GetSpecialization") ~= nil,
		HAS_INSPECT_SPECIALIZATION = Resolve("GetInspectSpecialization") ~= nil,

		-- 正式服可直接查询任意点数的加成，熊猫人可从当前等级和加成反推转化率。
		HAS_COMBAT_RATING_PERCENT = Resolve("GetCombatRatingBonusForCombatRatingValue") ~= nil
			or (isMists and Resolve("GetCombatRating") ~= nil and Resolve("GetCombatRatingBonus") ~= nil),
	}

	for name, value in pairs(capOverrides) do
		result[name] = value
	end

	return result
end

function Compat.GetCaps()
	if not caps then
		caps = ComputeCaps()
	end
	return caps
end

-- 解析结果与能力标记在客户端补齐 FrameXML 之后可能需要重算 (例如登录后)
function Compat.RefreshCaps()
	for name in pairs(resolveCache) do
		resolveCache[name] = nil
	end
	for name in pairs(resolvedPath) do
		resolvedPath[name] = nil
	end
	wipe(Compat.API)
	caps = nil
end

Compat.Caps = setmetatable({}, {
	__index = function(_, key)
		return Compat.GetCaps()[key]
	end,
})

-- 版本模块用来打开"客户端本身没暴露、但本版本实现了"的能力 (例如无限服的天赋点读取)
-- 存进 capOverrides 后, RefreshCaps 重新探测也会再套用一次
function Compat.SetCapability(name, value)
	capOverrides[name] = value
	Compat.GetCaps()[name] = value
end

--------------------
--- 调试输出
--------------------
-- 报告按"每行一条"生成, 既能整段打到聊天框, 也能原样写进存档给外部读取
local function BuildReportLines()
	local lines = {}
	lines[#lines + 1] = format("client: WOW_PROJECT_ID=%s standard=%s forever=%s mainline_family=%s",
		tostring(WOW_PROJECT_ID), tostring(Compat.Caps.IS_STANDARD), tostring(Compat.Caps.IS_FOREVER),
		tostring(Compat.Caps.IS_MAINLINE_FAMILY))

	for _, name in ipairs(definitionOrder) do
		local path = Compat.GetResolvedPath(name)
		lines[#lines + 1] = format("%s = %s", name, path or "nil")
	end

	lines[#lines + 1] = "caps:"
	local capsTable = Compat.GetCaps()
	local keys = {}
	for key in pairs(capsTable) do
		keys[#keys + 1] = key
	end
	table.sort(keys)
	for _, key in ipairs(keys) do
		lines[#lines + 1] = format("  %s = %s", key, tostring(capsTable[key]))
	end

	return lines, #keys
end

local function StoreReport()
	local lines, capsNum = BuildReportLines()
	if ItemInfoOverlay.Database then
		ItemInfoOverlay.Database["compat.debugReport"] = table.concat(lines, "\n")
	end
	return capsNum
end

SLASH_IIO1 = "/iio"
SlashCmdList.IIO = function(msg)
	local command = lower(strtrim(msg or ""))

	if command == "" then
		local LibBlzSettings = LibStub and LibStub("LibBlzSettings-1.0", true)
		if not LibBlzSettings or not LibBlzSettings:OpenToCategory(ADDON_NAME) then
			ItemInfoOverlay:Print("暂时无法打开设置界面（战斗中或设置尚未加载）")
		end
	elseif command == "caps" then
		-- 聊天框太短, 默认只写报告到存档; 需要看全文时用 /iio caps print
		local capsNum = StoreReport()
		ItemInfoOverlay:Print(format("%d 项接口 / %d 项能力标记已写入存档 compat.debugReport, /reload 后可从 SavedVariables 读取; 想直接看用 /iio caps print", #definitionOrder, capsNum))
	elseif command == "caps print" then
		DEFAULT_CHAT_FRAME:AddMessage(table.concat(BuildReportLines(), "\n"))
	else
		ItemInfoOverlay:Print("用法: /iio (打开设置) / /iio caps (写报告到存档) / /iio caps print (直接打印)")
	end
end

function ItemInfoOverlay.Compat:PLAYER_LOGIN()
	-- 登录时 FrameXML 已全部加载, 重算一遍, 避免加载期解析到 nil
	Compat.RefreshCaps()
end
ItemInfoOverlay:RegisterEvent("PLAYER_LOGIN", Compat)
