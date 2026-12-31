local ADDON_NAME, ItemInfoOverlay = ...

local Module = ItemInfoOverlay:NewModule("settings")
local Compat = ItemInfoOverlay.Compat
local Utils = ItemInfoOverlay:GetModule("utils")
local L = ItemInfoOverlay.Locale

local LibSharedMedia = LibStub("LibSharedMedia-3.0")
local LibBlzSettings = LibStub("LibBlzSettings-1.0")

local CONTROL_TYPE = LibBlzSettings.CONTROL_TYPE
local SETTING_TYPE = LibBlzSettings.SETTING_TYPE

local POINTS = Utils.POINTS
local ARMORY_STAT_ICON_PATH = "Interface\\AddOns\\ItemInfoOverlay\\Media\\icon\\stats_Armory\\"

local function requireCapability(capability)
    return function ()
        return Compat.Caps[capability]
    end
end

local requireStandardClient = requireCapability("IS_STANDARD")
local requireItemSockets = requireCapability("HAS_ITEM_SOCKETS")
-- 三系天赋点行只在能读天赋树的版本 (无限服) 里存在, 由无限服的版本模块打开
local requireTalentPoints = requireCapability("HAS_TALENT_POINTS")

local function armoryStatIcon(fileName)
    return "|T" .. ARMORY_STAT_ICON_PATH .. fileName .. ":12|t"
end

local function refreshItemInfoOverlay()
    ItemInfoOverlay.Modules.itemInfoOverlay:UpdateAllAppearance()
end

local function refreshCharacterFrame()
    ItemInfoOverlay.Modules.characterFrame:UpdateAllAppearance()
end

local function refreshEquipmentSummaryAppearance()
    IIOEquipmentSummaryPlayerFrame:UpdateAppearance()
    IIOEquipmentSummaryInspectFrame:UpdateAppearance()
end

local function refreshEquipmentSummary()
    IIOEquipmentSummaryPlayerFrame:Refresh()
    IIOEquipmentSummaryInspectFrame:Refresh()
end

local function updateSummaryPoints()
    ItemInfoOverlay.Modules.equipmentSummary.UpdateSummaryPoints()
end

local function refreshItemLevelModules()
    refreshItemInfoOverlay()
    refreshCharacterFrame()
    refreshEquipmentSummary()
end

local function showOnSelector(selectorKey, value)
    local settingPath = "ItemInfoOverlay." .. selectorKey
    return function ()
        return Settings.GetSetting(settingPath):GetValue() == value
            or SettingsPanel.SearchBox:GetText() ~= ""
    end
end

local function showWhenSanluliUtilsInactive()
    return not (Compat.API.IsAddOnLoaded and Compat.API.IsAddOnLoaded("SanluliUtils"))
end

local function showEquipmentSummaryStatIconTextOffset()
    local statIconPath = "ItemInfoOverlay.equipmentSummary.statIcon."
    local enabled = Settings.GetSetting(statIconPath .. "enable"):GetValue()
    local style = enabled and Settings.GetSetting(statIconPath .. "style"):GetValue()
    return (enabled and (style == "GearStatSummary" or style == "GearStatSummaryEn"))
        or SettingsPanel.SearchBox:GetText() ~= ""
end

local category, layout
local characterFrameSelector
local ItemInfoOverlaySelector

local function BuildMainSettings()
    return {
        {
            -- 预览
            controlType = CONTROL_TYPE.CUSTOM_FRAME,
            name = PREVIEW,
            template = "IIOItemInfoOverlaySettingPreviewTemplate"
        },
        {
            -- 编辑按钮
            controlType = CONTROL_TYPE.BUTTON,
            buttonText = L["itemInfoOverlay.editButton"],
            execute = function()
                LibBlzSettings:OpenToCategory(ADDON_NAME, L["itemInfoOverlay.title"])
            end
        },
        {
            -- 预览
            controlType = CONTROL_TYPE.CUSTOM_FRAME,
            name = PREVIEW,
            template = "IIOCharacterFrameItemInfoOverlaySettingPreviewTemplate"
        },
        {
            -- 编辑角色面板按钮
            controlType = CONTROL_TYPE.BUTTON,
            buttonText = L["characterFrame.editButton"],
            execute = function()
                LibBlzSettings:OpenToCategory(ADDON_NAME, L["characterFrame.title"])
            end
        },
        {
            controlType = CONTROL_TYPE.SECTION_HEADER,
            name = L["other.title"]
        },
        {
            -- 鼠标提示信息
            controlType = CONTROL_TYPE.CHECKBOX,
            settingType = SETTING_TYPE.ADDON_VARIABLE,
            name = L["tooltip.enable.title"],
            tooltip = L["tooltip.enable.tooltip"],
            key = "tooltip.enable",
            default = true,
            subSettings = {
                {
                    -- 显示物品等级
                    controlType = CONTROL_TYPE.CHECKBOX,
                    settingType = SETTING_TYPE.ADDON_VARIABLE,
                    name = L["tooltip.itemLevel.title"],
                    tooltip = L["tooltip.itemLevel.tooltip"],
                    key = "tooltip.itemLevel.enable",
                    default = true
                },
                {
                    -- 显示天赋信息
                    controlType = CONTROL_TYPE.CHECKBOX,
                    settingType = SETTING_TYPE.ADDON_VARIABLE,
                    name = L["tooltip.talentPoints.title"],
                    tooltip = L["tooltip.talentPoints.tooltip"],
                    key = "tooltip.talentPoints.enable",
                    default = true,
                    isVisible = function ()
                        return requireTalentPoints()
                    end
                },
                {
                    -- 显示自身信息
                    controlType = CONTROL_TYPE.CHECKBOX,
                    settingType = SETTING_TYPE.ADDON_VARIABLE,
                    name = L["tooltip.self.title"],
                    tooltip = L["tooltip.self.tooltip"],
                    key = "tooltip.self.enable",
                    default = false
                }
            }
        },
        {
            -- 聊天链接增强
            controlType = CONTROL_TYPE.CHECKBOX,
            settingType = SETTING_TYPE.ADDON_VARIABLE,
            name = L["chatLink.hyperlinkEnhance.title"],
            tooltip = L["chatLink.hyperlinkEnhance.tooltip"]..L["addon.sanluliUtils.tooltip"],
            key = "chatLink.hyperlinkEnhance.enable",
            default = true,
            isModifiable = function ()
                return not SanluliUtils
            end,
            subSettings = {
                {
                    -- 显示图标
                    controlType = CONTROL_TYPE.CHECKBOX,
                    settingType = SETTING_TYPE.ADDON_VARIABLE,
                    name = L["chatLink.hyperlinkEnhance.displayIcon.title"],
                    tooltip = L["chatLink.hyperlinkEnhance.displayIcon.tooltip"],
                    key = "chatLink.hyperlinkEnhance.displayIcon",
                    default = true,
                    isVisible = showWhenSanluliUtilsInactive
                },
                {
                    -- 显示物品等级
                    controlType = CONTROL_TYPE.CHECKBOX,
                    settingType = SETTING_TYPE.ADDON_VARIABLE,
                    name = L["chatLink.hyperlinkEnhance.displayItemLevel.title"],
                    tooltip = L["chatLink.hyperlinkEnhance.displayItemLevel.tooltip"],
                    key = "chatLink.hyperlinkEnhance.displayItemLevel",
                    default = true,
                    isVisible = showWhenSanluliUtilsInactive
                },
                {
                    -- 显示物品分类
                    controlType = CONTROL_TYPE.CHECKBOX,
                    settingType = SETTING_TYPE.ADDON_VARIABLE,
                    name = L["chatLink.hyperlinkEnhance.displayItemType.title"],
                    tooltip = L["chatLink.hyperlinkEnhance.displayItemType.tooltip"],
                    key = "chatLink.hyperlinkEnhance.displayItemType",
                    default = true,
                    isVisible = showWhenSanluliUtilsInactive
                },
                {
                    -- 显示插槽
                    controlType = CONTROL_TYPE.CHECKBOX,
                    settingType = SETTING_TYPE.ADDON_VARIABLE,
                    name = L["chatLink.hyperlinkEnhance.displaySockets.title"],
                    tooltip = L["chatLink.hyperlinkEnhance.displaySockets.tooltip"],
                    key = "chatLink.hyperlinkEnhance.displaySockets",
                    default = false,
                    isVisible = showWhenSanluliUtilsInactive
                },
                {
                    -- 应用于公会新闻
                    controlType = CONTROL_TYPE.CHECKBOX,
                    settingType = SETTING_TYPE.ADDON_VARIABLE,
                    name = L["chatLink.hyperlinkEnhance.applyToGuildNews.title"],
                    tooltip = L["chatLink.hyperlinkEnhance.applyToGuildNews.tooltip"],
                    key = "chatLink.hyperlinkEnhance.applyToGuildNews",
                    default = true,
                    isVisible = showWhenSanluliUtilsInactive
                }
            }
        },
        {
            -- 低保栏位遮挡
            controlType = CONTROL_TYPE.CHECKBOX,
            settingType = SETTING_TYPE.ADDON_VARIABLE,
            name = L["weeklyRewards.obstruction.title"],
            tooltip = L["weeklyRewards.obstruction.tooltip"],
            key = "weeklyRewards.obstruction.enable",
            default = false,
            require = requireStandardClient,
            onValueChanged = function()
                ItemInfoOverlay:GetModule("weeklyRewards"):RefreshAllObstructions()
            end
        }
    }
end

local function BuildItemInfoOverlaySettings()
    return {
        {
            -- 预览
            controlType = CONTROL_TYPE.CUSTOM_FRAME,
            name = PREVIEW,
            template = "IIOItemInfoOverlaySettingPreviewTemplate"
        },
        {
            controlType = CONTROL_TYPE.DROPDOWN,
            settingType = SETTING_TYPE.PROXY,
            name = "|cffffffff"..L["selector.title"].."|r",
            key = "itemInfoOverlay.selector",
            options = {
                { value = "itemLevel", name = L["selector.itemLevel"] },
                { value = "type", name = L["selector.type"] },
                { value = "other", name = L["selector.other"] },
            },
            getValue = function ()
                return ItemInfoOverlaySelector or "itemLevel"
            end,
            setValue = function (value)
                ItemInfoOverlaySelector = value
            end,
            canSearch = false,
        },
        {
            -- 物品等级
            controlType = CONTROL_TYPE.CHECKBOX_AND_DROPDOWN,
            settingType = SETTING_TYPE.ADDON_VARIABLE,
            name = L["itemInfoOverlay.itemLevel.title"],
            tooltip = L["itemInfoOverlay.itemLevel.tooltip"],
            key = "itemInfoOverlay.itemLevel.enable",
            default = true,
            onValueChanged = refreshItemInfoOverlay,
            dropdown = {
                -- 物品等级锚点
                settingType = SETTING_TYPE.ADDON_VARIABLE,
                key = "itemInfoOverlay.itemLevel.point",
                default = 2,
                options = POINTS,
                onValueChanged = refreshItemInfoOverlay
            },
            isVisible = showOnSelector("itemInfoOverlay.selector", "itemLevel"),
            subSettings = {
                {
                    controlType = CONTROL_TYPE.SLIDER,
                    settingType = SETTING_TYPE.ADDON_VARIABLE,
                    name = L["point.offsetX"],
                    key = "itemInfoOverlay.itemLevel.offsetX",
                    minValue = -20,
                    maxValue = 20,
                    step = 1,
                    default = 0,
                    onValueChanged = refreshItemInfoOverlay,
                    isVisible = showOnSelector("itemInfoOverlay.selector", "itemLevel")
                },
                {
                    controlType = CONTROL_TYPE.SLIDER,
                    settingType = SETTING_TYPE.ADDON_VARIABLE,
                    name = L["point.offsetY"],
                    key = "itemInfoOverlay.itemLevel.offsetY",
                    minValue = -20,
                    maxValue = 20,
                    step = 1,
                    default = 0,
                    onValueChanged = refreshItemInfoOverlay,
                    isVisible = showOnSelector("itemInfoOverlay.selector", "itemLevel")
                },
                {
                    -- 物品等级字体
                    controlType = CONTROL_TYPE.LIB_SHARED_MEDIA_DROPDOWN,
                    settingType = SETTING_TYPE.ADDON_VARIABLE,
                    name = L["itemInfoOverlay.itemLevel.font"],
                    key = "itemInfoOverlay.itemLevel.font",
                    mediaType = LibSharedMedia.MediaType.FONT,
                    default = LibSharedMedia:Fetch(LibSharedMedia.MediaType.FONT, LibSharedMedia:GetDefault(LibSharedMedia.MediaType.FONT)),
                    onValueChanged = refreshItemInfoOverlay,
                    isVisible = showOnSelector("itemInfoOverlay.selector", "itemLevel")
                },
                {
                    -- 物品等级文字大小
                    controlType = CONTROL_TYPE.SLIDER,
                    settingType = SETTING_TYPE.ADDON_VARIABLE,
                    name = L["itemInfoOverlay.itemLevel.fontSize"],
                    key = "itemInfoOverlay.itemLevel.fontSize",
                    minValue = 5,
                    maxValue = 20,
                    step = 1,
                    default = 14,
                    onValueChanged = refreshItemInfoOverlay,
                    isVisible = showOnSelector("itemInfoOverlay.selector", "itemLevel")
                }
            }
        },
        {
            -- 物品分类
            controlType = CONTROL_TYPE.CHECKBOX_AND_DROPDOWN,
            settingType = SETTING_TYPE.ADDON_VARIABLE,
            name = L["itemInfoOverlay.itemType.title"],
            tooltip = L["itemInfoOverlay.itemType.tooltip"],
            key = "itemInfoOverlay.itemType.enable",
            default = true,
            onValueChanged = refreshItemInfoOverlay,
            dropdown = {
                -- 物品分类锚点
                settingType = SETTING_TYPE.ADDON_VARIABLE,
                key = "itemInfoOverlay.itemType.point",
                default = 8,
                options = POINTS,
                onValueChanged = refreshItemInfoOverlay
            },
            isVisible = showOnSelector("itemInfoOverlay.selector", "type"),
            subSettings = {
                {
                    controlType = CONTROL_TYPE.SLIDER,
                    settingType = SETTING_TYPE.ADDON_VARIABLE,
                    name = L["point.offsetX"],
                    key = "itemInfoOverlay.itemType.offsetX",
                    minValue = -20,
                    maxValue = 20,
                    step = 1,
                    default = 0,
                    onValueChanged = refreshItemInfoOverlay,
                    isVisible = showOnSelector("itemInfoOverlay.selector", "type")
                },
                {
                    controlType = CONTROL_TYPE.SLIDER,
                    settingType = SETTING_TYPE.ADDON_VARIABLE,
                    name = L["point.offsetY"],
                    key = "itemInfoOverlay.itemType.offsetY",
                    minValue = -20,
                    maxValue = 20,
                    step = 1,
                    default = 0,
                    onValueChanged = refreshItemInfoOverlay,
                    isVisible = showOnSelector("itemInfoOverlay.selector", "type")
                },
                {
                    -- 物品分类字体
                    controlType = CONTROL_TYPE.LIB_SHARED_MEDIA_DROPDOWN,
                    settingType = SETTING_TYPE.ADDON_VARIABLE,
                    name = L["itemInfoOverlay.itemType.font"],
                    key = "itemInfoOverlay.itemType.font",
                    mediaType = LibSharedMedia.MediaType.FONT,
                    default = LibSharedMedia:Fetch(LibSharedMedia.MediaType.FONT, LibSharedMedia:GetDefault(LibSharedMedia.MediaType.FONT)),
                    onValueChanged = refreshItemInfoOverlay,
                    isVisible = showOnSelector("itemInfoOverlay.selector", "type")
                },
                {
                    -- 物品分类文字大小
                    controlType = CONTROL_TYPE.SLIDER,
                    settingType = SETTING_TYPE.ADDON_VARIABLE,
                    name = L["itemInfoOverlay.itemType.fontSize"],
                    key = "itemInfoOverlay.itemType.fontSize",
                    minValue = 5,
                    maxValue = 20,
                    step = 1,
                    default = 12,
                    onValueChanged = refreshItemInfoOverlay,
                    isVisible = showOnSelector("itemInfoOverlay.selector", "type")
                }
            }
        },
        {
            -- 绑定类型
            controlType = CONTROL_TYPE.CHECKBOX,
            settingType = SETTING_TYPE.ADDON_VARIABLE,
            name = L["itemInfoOverlay.extraInfo.title"],
            tooltip = L["itemInfoOverlay.extraInfo.tooltip"],
            key = "itemInfoOverlay.extraInfo.enable",
            default = true,
            onValueChanged = refreshItemInfoOverlay,
            isVisible = showOnSelector("itemInfoOverlay.selector", "other"),
            subSettings = {
                {
                    -- 显示绑定类型
                    controlType = CONTROL_TYPE.CHECKBOX,
                    settingType = SETTING_TYPE.ADDON_VARIABLE,
                    name = L["itemInfoOverlay.extraInfo.bondingType"],
                    tooltip = L["itemInfoOverlay.extraInfo.bondingType.tooltip"],
                    key = "itemInfoOverlay.extraInfo.bondingType",
                    default = true,
                    onValueChanged = refreshItemInfoOverlay,
                    isVisible = showOnSelector("itemInfoOverlay.selector", "other")
                },
                {
                    -- 显示PvP物品等级
                    controlType = CONTROL_TYPE.CHECKBOX,
                    settingType = SETTING_TYPE.ADDON_VARIABLE,
                    name = L["itemInfoOverlay.extraInfo.pvpItemLevel"],
                    key = "itemInfoOverlay.extraInfo.pvpItemLevel",
                    default = true,
                    require = requireStandardClient,
                    onValueChanged = refreshItemInfoOverlay,
                    isVisible = showOnSelector("itemInfoOverlay.selector", "other")
                },
                {
                    -- 额外信息独立锚点
                    controlType = CONTROL_TYPE.CHECKBOX_AND_DROPDOWN,
                    settingType = SETTING_TYPE.ADDON_VARIABLE,
                    name = L["itemInfoOverlay.customAnchor"],
                    key = "itemInfoOverlay.extraInfo.customAnchor",
                    default = false,
                    onValueChanged = refreshItemInfoOverlay,
                    isVisible = showOnSelector("itemInfoOverlay.selector", "other"),
                    dropdown = {
                        -- 绑定类型锚点
                        settingType = SETTING_TYPE.ADDON_VARIABLE,
                        key = "itemInfoOverlay.extraInfo.point",
                        default = 2,
                        options = POINTS,
                        onValueChanged = refreshItemInfoOverlay
                    }
                },
                {
                    controlType = CONTROL_TYPE.SLIDER,
                    settingType = SETTING_TYPE.ADDON_VARIABLE,
                    name = L["point.offsetX"],
                    key = "itemInfoOverlay.extraInfo.offsetX",
                    minValue = -20,
                    maxValue = 20,
                    step = 1,
                    default = 0,
                    onValueChanged = refreshItemInfoOverlay,
                    isVisible = showOnSelector("itemInfoOverlay.selector", "other")
                },
                {
                    controlType = CONTROL_TYPE.SLIDER,
                    settingType = SETTING_TYPE.ADDON_VARIABLE,
                    name = L["point.offsetY"],
                    key = "itemInfoOverlay.extraInfo.offsetY",
                    minValue = -20,
                    maxValue = 20,
                    step = 1,
                    default = 0,
                    onValueChanged = refreshItemInfoOverlay,
                    isVisible = showOnSelector("itemInfoOverlay.selector", "other")
                },
                {
                    -- 额外信息字体
                    controlType = CONTROL_TYPE.LIB_SHARED_MEDIA_DROPDOWN,
                    settingType = SETTING_TYPE.ADDON_VARIABLE,
                    name = L["itemInfoOverlay.extraInfo.font"],
                    key = "itemInfoOverlay.extraInfo.font",
                    mediaType = LibSharedMedia.MediaType.FONT,
                    default = LibSharedMedia:Fetch(LibSharedMedia.MediaType.FONT, LibSharedMedia:GetDefault(LibSharedMedia.MediaType.FONT)),
                    onValueChanged = refreshItemInfoOverlay,
                    isVisible = showOnSelector("itemInfoOverlay.selector", "other")
                },
                {
                    -- 额外信息字体大小
                    controlType = CONTROL_TYPE.SLIDER,
                    settingType = SETTING_TYPE.ADDON_VARIABLE,
                    name = L["itemInfoOverlay.extraInfo.fontSize"],
                    key = "itemInfoOverlay.extraInfo.fontSize",
                    minValue = 5,
                    maxValue = 20,
                    step = 1,
                    default = 12,
                    onValueChanged = refreshItemInfoOverlay,
                    isVisible = showOnSelector("itemInfoOverlay.selector", "other")
                }
            }
        }
    }
end

local function BuildCharacterFrameSettings()
    return {
        {
            -- 预览
            controlType = CONTROL_TYPE.CUSTOM_FRAME,
            name = PREVIEW,
            template = "IIOCharacterFrameItemInfoOverlaySettingPreviewTemplate"
        },
        {
            controlType = CONTROL_TYPE.DROPDOWN,
            settingType = SETTING_TYPE.PROXY,
            name = "|cffffffff"..L["selector.title"].."|r",
            key = "characterFrame.selector",
            options = {
                { value = "itemLevel", name = L["selector.itemLevel"] },
                { value = "enchantAndSockets", name = L["selector.enchantAndSockets"] },
                { value = "other", name = L["selector.other"] },
            },
            getValue = function ()
                return characterFrameSelector or "itemLevel"
            end,
            setValue = function (value)
                characterFrameSelector = value
            end,
            canSearch = false
        },
        {
            -- 物品等级
            controlType = CONTROL_TYPE.CHECKBOX,
            settingType = SETTING_TYPE.ADDON_VARIABLE,
            name = L["characterFrame.itemLevel.title"],
            tooltip = L["characterFrame.itemLevel.tooltip"],
            key = "characterFrame.itemLevel.enable",
            default = true,
            onValueChanged = refreshCharacterFrame,
            isVisible = showOnSelector("characterFrame.selector", "itemLevel"),
            subSettings = {
                {
                    -- 物品等级锚点至物品图标
                    controlType = CONTROL_TYPE.CHECKBOX_AND_DROPDOWN,
                    settingType = SETTING_TYPE.ADDON_VARIABLE,
                    name = L["characterFrame.itemLevel.anchorToIcon"],
                    key = "characterFrame.itemLevel.anchorToIcon",
                    default = false,
                    onValueChanged = refreshCharacterFrame,
                    dropdown = {
                        -- 物品等级锚点
                        settingType = SETTING_TYPE.ADDON_VARIABLE,
                        key = "characterFrame.itemLevel.point",
                        default = 2,
                        options = POINTS,
                        onValueChanged = refreshCharacterFrame
                    },
                    isVisible = showOnSelector("characterFrame.selector", "itemLevel")
                },
                {
                    controlType = CONTROL_TYPE.SLIDER,
                    settingType = SETTING_TYPE.ADDON_VARIABLE,
                    name = L["point.offsetX"],
                    key = "characterFrame.itemLevel.offsetX",
                    minValue = -20,
                    maxValue = 20,
                    step = 1,
                    default = 0,
                    onValueChanged = refreshCharacterFrame,
                    isVisible = showOnSelector("characterFrame.selector", "itemLevel")
                },
                {
                    controlType = CONTROL_TYPE.SLIDER,
                    settingType = SETTING_TYPE.ADDON_VARIABLE,
                    name = L["point.offsetY"],
                    key = "characterFrame.itemLevel.offsetY",
                    minValue = -20,
                    maxValue = 20,
                    step = 1,
                    default = 0,
                    onValueChanged = refreshCharacterFrame,
                    isVisible = showOnSelector("characterFrame.selector", "itemLevel")
                },
                {
                    -- 物品等级字体
                    controlType = CONTROL_TYPE.LIB_SHARED_MEDIA_DROPDOWN,
                    settingType = SETTING_TYPE.ADDON_VARIABLE,
                    name = L["characterFrame.itemLevel.font"],
                    key = "characterFrame.itemLevel.font",
                    mediaType = LibSharedMedia.MediaType.FONT,
                    default = LibSharedMedia:Fetch(LibSharedMedia.MediaType.FONT, LibSharedMedia:GetDefault(LibSharedMedia.MediaType.FONT)),
                    onValueChanged = refreshCharacterFrame,
                    isVisible = showOnSelector("characterFrame.selector", "itemLevel")
                },
                {
                    -- 物品等级文字大小
                    controlType = CONTROL_TYPE.SLIDER,
                    settingType = SETTING_TYPE.ADDON_VARIABLE,
                    name = L["characterFrame.itemLevel.fontSize"],
                    key = "characterFrame.itemLevel.fontSize",
                    minValue = 5,
                    maxValue = 20,
                    step = 1,
                    default = 14,
                    onValueChanged = refreshCharacterFrame,
                    isVisible = showOnSelector("characterFrame.selector", "itemLevel")
                }
            }
        },
        {
            -- PvP物品等级
            controlType = CONTROL_TYPE.CHECKBOX,
            settingType = SETTING_TYPE.ADDON_VARIABLE,
            name = L["characterFrame.pvpItemLevel.title"],
            tooltip = L["characterFrame.pvpItemLevel.tooltip"],
            key = "characterFrame.pvpItemLevel.enable",
            default = true,
            require = requireStandardClient,
            onValueChanged = refreshCharacterFrame,
            isVisible = showOnSelector("characterFrame.selector", "itemLevel"),
            subSettings = {
                {
                    -- PvP物品等级锚点至物品图标
                    controlType = CONTROL_TYPE.CHECKBOX_AND_DROPDOWN,
                    settingType = SETTING_TYPE.ADDON_VARIABLE,
                    name = L["itemInfoOverlay.customAnchor"],
                    key = "characterFrame.pvpItemLevel.customAnchor",
                    default = false,
                    onValueChanged = refreshCharacterFrame,
                    dropdown = {
                        -- PvP物品等级锚点
                        settingType = SETTING_TYPE.ADDON_VARIABLE,
                        key = "characterFrame.pvpItemLevel.point",
                        default = 2,
                        options = POINTS,
                        onValueChanged = refreshCharacterFrame
                    },
                    isVisible = showOnSelector("characterFrame.selector", "itemLevel")
                },
                {
                    controlType = CONTROL_TYPE.SLIDER,
                    settingType = SETTING_TYPE.ADDON_VARIABLE,
                    name = L["point.offsetX"],
                    key = "characterFrame.pvpItemLevel.offsetX",
                    minValue = -20,
                    maxValue = 20,
                    step = 1,
                    default = 0,
                    onValueChanged = refreshCharacterFrame,
                    isVisible = showOnSelector("characterFrame.selector", "itemLevel")
                },
                {
                    controlType = CONTROL_TYPE.SLIDER,
                    settingType = SETTING_TYPE.ADDON_VARIABLE,
                    name = L["point.offsetY"],
                    key = "characterFrame.pvpItemLevel.offsetY",
                    minValue = -20,
                    maxValue = 20,
                    step = 1,
                    default = 0,
                    onValueChanged = refreshCharacterFrame,
                    isVisible = showOnSelector("characterFrame.selector", "itemLevel")
                },
                {
                    -- PvP物品等级字体
                    controlType = CONTROL_TYPE.LIB_SHARED_MEDIA_DROPDOWN,
                    settingType = SETTING_TYPE.ADDON_VARIABLE,
                    name = L["characterFrame.pvpItemLevel.font"],
                    key = "characterFrame.pvpItemLevel.font",
                    mediaType = LibSharedMedia.MediaType.FONT,
                    default = LibSharedMedia:Fetch(LibSharedMedia.MediaType.FONT, LibSharedMedia:GetDefault(LibSharedMedia.MediaType.FONT)),
                    onValueChanged = refreshCharacterFrame,
                    isVisible = showOnSelector("characterFrame.selector", "itemLevel")
                },
                {
                    -- PvP物品等级文字大小
                    controlType = CONTROL_TYPE.SLIDER,
                    settingType = SETTING_TYPE.ADDON_VARIABLE,
                    name = L["characterFrame.pvpItemLevel.fontSize"],
                    key = "characterFrame.pvpItemLevel.fontSize",
                    minValue = 5,
                    maxValue = 20,
                    step = 1,
                    default = 12,
                    onValueChanged = refreshCharacterFrame,
                    isVisible = showOnSelector("characterFrame.selector", "itemLevel")
                }
            }
        },
        {
            -- 附魔
            controlType = CONTROL_TYPE.CHECKBOX,
            settingType = SETTING_TYPE.ADDON_VARIABLE,
            name = L["characterFrame.enchant.title"],
            tooltip = L["characterFrame.enchant.tooltip"],
            key = "characterFrame.enchant.enable",
            default = true,
            onValueChanged = refreshCharacterFrame,
            isVisible = showOnSelector("characterFrame.selector", "enchantAndSockets"),
            subSettings = {
                {
                    -- 显示缺少的附魔
                    controlType = CONTROL_TYPE.CHECKBOX,
                    settingType = SETTING_TYPE.ADDON_VARIABLE,
                    name = L["characterFrame.enchant.displayMissing"],
                    key = "characterFrame.enchant.displayMissing",
                    default = true,
                    onValueChanged = refreshCharacterFrame,
                    isVisible = showOnSelector("characterFrame.selector", "enchantAndSockets")
                },
                {
                    controlType = CONTROL_TYPE.SLIDER,
                    settingType = SETTING_TYPE.ADDON_VARIABLE,
                    name = L["point.offsetX"],
                    key = "characterFrame.enchant.offsetX",
                    minValue = -20,
                    maxValue = 20,
                    step = 1,
                    default = 0,
                    onValueChanged = refreshCharacterFrame,
                    isVisible = showOnSelector("characterFrame.selector", "enchantAndSockets")
                },
                {
                    -- 附魔字体
                    controlType = CONTROL_TYPE.LIB_SHARED_MEDIA_DROPDOWN,
                    settingType = SETTING_TYPE.ADDON_VARIABLE,
                    name = L["characterFrame.enchant.font"],
                    key = "characterFrame.enchant.font",
                    mediaType = LibSharedMedia.MediaType.FONT,
                    default = LibSharedMedia:Fetch(LibSharedMedia.MediaType.FONT, LibSharedMedia:GetDefault(LibSharedMedia.MediaType.FONT)),
                    onValueChanged = refreshCharacterFrame,
                    isVisible = showOnSelector("characterFrame.selector", "enchantAndSockets")
                },
                {
                    -- 附魔文字大小
                    controlType = CONTROL_TYPE.SLIDER,
                    settingType = SETTING_TYPE.ADDON_VARIABLE,
                    name = L["characterFrame.enchant.fontSize"],
                    key = "characterFrame.enchant.fontSize",
                    minValue = 5,
                    maxValue = 20,
                    step = 1,
                    default = 12,
                    onValueChanged = refreshCharacterFrame,
                    isVisible = showOnSelector("characterFrame.selector", "enchantAndSockets")
                }
            }
        },
        {
            -- 插槽
            controlType = CONTROL_TYPE.CHECKBOX,
            settingType = SETTING_TYPE.ADDON_VARIABLE,
            name = L["characterFrame.socket.title"],
            tooltip = L["characterFrame.socket.tooltip"],
            key = "characterFrame.socket.enable",
            default = true,
            require = requireItemSockets,
            onValueChanged = refreshCharacterFrame,
            isVisible = showOnSelector("characterFrame.selector", "enchantAndSockets"),
            subSettings = {
                {
                    -- 显示可打孔
                    controlType = CONTROL_TYPE.CHECKBOX,
                    settingType = SETTING_TYPE.ADDON_VARIABLE,
                    name = L["characterFrame.socket.displayMaxSockets"],
                    key = "characterFrame.socket.displayMaxSockets",
                    default = false,
                    require = requireCapability("HAS_SOCKET_PUNCH"),
                    onValueChanged = refreshCharacterFrame,
                    isVisible = showOnSelector("characterFrame.selector", "enchantAndSockets")
                },
                {
                    controlType = CONTROL_TYPE.SLIDER,
                    settingType = SETTING_TYPE.ADDON_VARIABLE,
                    name = L["point.offsetX"],
                    key = "characterFrame.socket.offsetX",
                    minValue = -20,
                    maxValue = 20,
                    step = 1,
                    default = 0,
                    onValueChanged = refreshCharacterFrame,
                    isVisible = showOnSelector("characterFrame.selector", "enchantAndSockets")
                },
                {
                    -- 插槽图标尺寸
                    controlType = CONTROL_TYPE.SLIDER,
                    settingType = SETTING_TYPE.ADDON_VARIABLE,
                    name = L["characterFrame.socket.iconSize"],
                    key = "characterFrame.socket.iconSize",
                    minValue = 5,
                    maxValue = 20,
                    step = 1,
                    default = 14,
                    onValueChanged = refreshCharacterFrame,
                    isVisible = showOnSelector("characterFrame.selector", "enchantAndSockets")
                }
            }
        },
        {
            -- 耐久度
            controlType = CONTROL_TYPE.CHECKBOX_AND_DROPDOWN,
            settingType = SETTING_TYPE.ADDON_VARIABLE,
            name = L["characterFrame.durability.title"],
            tooltip = L["characterFrame.durability.tooltip"],
            key = "characterFrame.durability.enable",
            default = true,
            onValueChanged = refreshCharacterFrame,
            isVisible = showOnSelector("characterFrame.selector", "other"),
            dropdown = {
                -- 耐久度锚点
                settingType = SETTING_TYPE.ADDON_VARIABLE,
                key = "characterFrame.durability.point",
                default = 8,
                options = POINTS,
                onValueChanged = refreshCharacterFrame
            },
            subSettings = {
                {
                    controlType = CONTROL_TYPE.SLIDER,
                    settingType = SETTING_TYPE.ADDON_VARIABLE,
                    name = L["point.offsetX"],
                    key = "characterFrame.durability.offsetX",
                    minValue = -20,
                    maxValue = 20,
                    step = 1,
                    default = 0,
                    onValueChanged = refreshCharacterFrame,
                    isVisible = showOnSelector("characterFrame.selector", "other")
                },
                {
                    controlType = CONTROL_TYPE.SLIDER,
                    settingType = SETTING_TYPE.ADDON_VARIABLE,
                    name = L["point.offsetY"],
                    key = "characterFrame.durability.offsetY",
                    minValue = -20,
                    maxValue = 20,
                    step = 1,
                    default = 0,
                    onValueChanged = refreshCharacterFrame,
                    isVisible = showOnSelector("characterFrame.selector", "other")
                },
                {
                    -- 耐久度字体
                    controlType = CONTROL_TYPE.LIB_SHARED_MEDIA_DROPDOWN,
                    settingType = SETTING_TYPE.ADDON_VARIABLE,
                    name = L["characterFrame.durability.font"],
                    key = "characterFrame.durability.font",
                    mediaType = LibSharedMedia.MediaType.FONT,
                    default = LibSharedMedia:Fetch(LibSharedMedia.MediaType.FONT, LibSharedMedia:GetDefault(LibSharedMedia.MediaType.FONT)),
                    onValueChanged = refreshCharacterFrame,
                    isVisible = showOnSelector("characterFrame.selector", "other")
                },
                {
                    -- 耐久度文字大小
                    controlType = CONTROL_TYPE.SLIDER,
                    settingType = SETTING_TYPE.ADDON_VARIABLE,
                    name = L["characterFrame.durability.fontSize"],
                    key = "characterFrame.durability.fontSize",
                    minValue = 5,
                    maxValue = 20,
                    step = 1,
                    default = 12,
                    onValueChanged = refreshCharacterFrame,
                    isVisible = showOnSelector("characterFrame.selector", "other")
                }
            }
        }
    }
end

local function BuildEquipmentSummarySettings()
    return {
        {
            -- 显示玩家装备总览
            controlType = CONTROL_TYPE.CHECKBOX,
            settingType = SETTING_TYPE.ADDON_VARIABLE,
            name = L["equipmentSummary.player.title"],
            tooltip = L["equipmentSummary.player.tooltip"],
            key = "equipmentSummary.player.enable",
            default = true,
            onValueChanged = updateSummaryPoints
        },
        {
            -- 观察时显示装备总览
            controlType = CONTROL_TYPE.CHECKBOX,
            settingType = SETTING_TYPE.ADDON_VARIABLE,
            name = L["equipmentSummary.inspect.title"],
            tooltip = L["equipmentSummary.inspect.tooltip"],
            key = "equipmentSummary.inspect.enable",
            default = true,
            onValueChanged = updateSummaryPoints
        },
        {
            -- 风格
            controlType = CONTROL_TYPE.DROPDOWN,
            settingType = SETTING_TYPE.ADDON_VARIABLE,
            name = L["equipmentSummary.style.title"],
            tooltip = L["equipmentSummary.style.tooltip"],
            key = "equipmentSummary.style",
            default = "Auto",
            options = {
                {
                    "Auto",
                    L["equipmentSummary.style.auto"],
                    ""
                },
                {
                    "Blizzard",
                    L["equipmentSummary.style.blizzard"],
                    ""
                },
                {
                    "NoBorder",
                    L["equipmentSummary.style.noBorder"],
                    ""
                },
                {
                    "Transparent",
                    L["equipmentSummary.style.transparent"],
                    ""
                }
            },
            onValueChanged = refreshEquipmentSummaryAppearance
        },
        {
            -- 背景透明度
            controlType = CONTROL_TYPE.SLIDER,
            settingType = SETTING_TYPE.ADDON_VARIABLE,
            name = L["equipmentSummary.backdrop.alpha"],
            key = "equipmentSummary.backdrop.alpha",
            minValue = 1,
            maxValue = 100,
            step = 1,
            default = 60,
            onValueChanged = refreshEquipmentSummaryAppearance
        },
        {
            -- 标题字体
            controlType = CONTROL_TYPE.LIB_SHARED_MEDIA_DROPDOWN,
            settingType = SETTING_TYPE.ADDON_VARIABLE,
            name = L["equipmentSummary.title.font"],
            key = "equipmentSummary.title.font",
            mediaType = LibSharedMedia.MediaType.FONT,
            default = select(1, GameTooltipHeaderText:GetFont()),
            onValueChanged = refreshEquipmentSummaryAppearance
        },
        {
            -- 标题文本尺寸
            controlType = CONTROL_TYPE.SLIDER,
            settingType = SETTING_TYPE.ADDON_VARIABLE,
            name = L["equipmentSummary.title.fontSize"],
            key = "equipmentSummary.title.fontSize",
            minValue = 5,
            maxValue = 20,
            step = 1,
            default = 16,
            onValueChanged = refreshEquipmentSummaryAppearance
        },
        {
            -- 内容字体
            controlType = CONTROL_TYPE.LIB_SHARED_MEDIA_DROPDOWN,
            settingType = SETTING_TYPE.ADDON_VARIABLE,
            name = L["equipmentSummary.font"],
            key = "equipmentSummary.font",
            mediaType = LibSharedMedia.MediaType.FONT,
            default = select(1, GameTooltipText:GetFont()),
            onValueChanged = refreshEquipmentSummaryAppearance
        },
        {
            -- 内容文本尺寸
            controlType = CONTROL_TYPE.SLIDER,
            settingType = SETTING_TYPE.ADDON_VARIABLE,
            name = L["equipmentSummary.fontSize"],
            key = "equipmentSummary.fontSize",
            minValue = 5,
            maxValue = 20,
            step = 1,
            default = 13,
            onValueChanged = refreshEquipmentSummaryAppearance
        },
        {
            -- 显示部位名称
            controlType = CONTROL_TYPE.CHECKBOX,
            settingType = SETTING_TYPE.ADDON_VARIABLE,
            name = L["equipmentSummary.slotName.title"],
            tooltip = L["equipmentSummary.slotName.tooltip"],
            key = "equipmentSummary.slotName.enable",
            default = false,
            onValueChanged = refreshEquipmentSummaryAppearance
        },
        {
            -- 显示属性图标
            controlType = CONTROL_TYPE.CHECKBOX_AND_DROPDOWN,
            settingType = SETTING_TYPE.ADDON_VARIABLE,
            name = L["equipmentSummary.statIcon.title"],
            tooltip = L["equipmentSummary.statIcon.tooltip"],
            key = "equipmentSummary.statIcon.enable",
            default = true,
            onValueChanged = refreshEquipmentSummaryAppearance,
            dropdown = {
                -- 属性图标风格
                settingType = SETTING_TYPE.ADDON_VARIABLE,
                key = "equipmentSummary.statIcon.style",
                default = "Armory",
                options = {
                    {
                        "Armory",
                        L["equipmentSummary.statIcon.style.armory.title"].."  "..
                        armoryStatIcon("ITEM_MOD_CRIT_RATING_SHORT.png")..
                        armoryStatIcon("ITEM_MOD_HASTE_RATING_SHORT.png")..
                        armoryStatIcon("ITEM_MOD_MASTERY_RATING_SHORT.png")..
                        armoryStatIcon("ITEM_MOD_VERSATILITY.png"),
                        "\n" .. armoryStatIcon("ITEM_MOD_CRIT_RATING_SHORT.png")..ITEM_MOD_CRIT_RATING_SHORT.." / "..
                        armoryStatIcon("ITEM_MOD_HASTE_RATING_SHORT.png")..ITEM_MOD_HASTE_RATING_SHORT.." / "..
                        armoryStatIcon("ITEM_MOD_MASTERY_RATING_SHORT.png")..ITEM_MOD_MASTERY_RATING_SHORT.." / "..
                        armoryStatIcon("ITEM_MOD_VERSATILITY.png")..ITEM_MOD_VERSATILITY
                    },
                    {
                        "GearStatSummary",
                        L["equipmentSummary.statIcon.style.gearStatSummary.title"].."  |cffff683f爆|cfffcff17急|cffc617ff精|cff1753bf全|r",
                        "\n|cffff683f爆|r击 / |cfffcff17急|r速 / |cffc617ff精|r通 / |cff1753bf全|r能"
                    },
                    {
                        "GearStatSummaryNoBorder",
                        L["equipmentSummary.statIcon.style.gearStatSummary.title"].." ("..L["equipmentSummary.style.noBorder"]..") ".."  |cffff683f爆|cfffcff17急|cffc617ff精|cff1753bf全|r",
                        "\n|cffff683f爆|r击 / |cfffcff17急|r速 / |cffc617ff精|r通 / |cff1753bf全|r能"
                    },
                    {
                        "GearStatSummaryEn",
                        L["equipmentSummary.statIcon.style.gearStatSummary.title"].."  |cffff683fC|cfffcff17H|cffc617ffM|cff1753bfV|r",
                        "\n|cffff683fC|rrit / |cfffcff17H|raste / |cffc617ffM|rastery / |cff1753bfV|rersatility"
                    },
                    {
                        "GearStatSummaryEnNoBorder",
                        L["equipmentSummary.statIcon.style.gearStatSummary.title"].." ("..L["equipmentSummary.style.noBorder"]..") ".."  |cffff683fC|cfffcff17H|cffc617ffM|cff1753bfV|r",
                        "\n|cffff683fC|rrit / |cfffcff17H|raste / |cffc617ffM|rastery / |cff1753bfV|rersatility"
                    }
                },
                onValueChanged = refreshEquipmentSummaryAppearance
            },
            subSettings = {
                {
                    -- 属性图标文字偏移
                    controlType = CONTROL_TYPE.SLIDER,
                    settingType = SETTING_TYPE.ADDON_VARIABLE,
                    name = L["point.offsetX"],
                    tooltip = L["equipmentSummary.statIcon.offset.tooltip"],
                    key = "equipmentSummary.statIcon.text.offsetX",
                    minValue = -10,
                    maxValue = 10,
                    step = 0.5,
                    default = 0,
                    onValueChanged = refreshEquipmentSummaryAppearance,
                    isVisible = showEquipmentSummaryStatIconTextOffset
                },
                {
                    -- 属性图标文字偏移
                    controlType = CONTROL_TYPE.SLIDER,
                    settingType = SETTING_TYPE.ADDON_VARIABLE,
                    name = L["point.offsetY"],
                    tooltip = L["equipmentSummary.statIcon.offset.tooltip"],
                    key = "equipmentSummary.statIcon.text.offsetY",
                    minValue = -10,
                    maxValue = 10,
                    step = 0.5,
                    default = 0,
                    onValueChanged = refreshEquipmentSummaryAppearance,
                    isVisible = showEquipmentSummaryStatIconTextOffset
                },
            }
        },
        {
            -- 物品等级
            controlType = CONTROL_TYPE.DROPDOWN,
            settingType = SETTING_TYPE.ADDON_VARIABLE,
            name = L["equipmentSummary.itemLevel.style.title"],
            tooltip = L["equipmentSummary.itemLevel.style.tooltip"],
            key = "equipmentSummary.itemLevel.style",
            default = 1,
            require = requireStandardClient,
            onValueChanged = refreshEquipmentSummary,
            options = {
                { L["equipmentSummary.itemLevel.style.dynamic"], L["equipmentSummary.itemLevel.style.dynamic.tooltip"] },
                { L["equipmentSummary.itemLevel.style.pvp"], L["equipmentSummary.itemLevel.style.pvp.tooltip"] },
                { L["equipmentSummary.itemLevel.style.normal"], L["equipmentSummary.itemLevel.style.normal.tooltip"] }
            }
        },
        {
            -- 预览
            controlType = CONTROL_TYPE.CUSTOM_FRAME,
            name = PREVIEW,
            template = "IIOEquipmentSummarySettingPreviewTemplate"
        },
        {
            -- 使用物品等级颜色
            controlType = CONTROL_TYPE.CHECKBOX,
            settingType = SETTING_TYPE.ADDON_VARIABLE,
            name = L["color.itemLevel.title"],
            key = "equipmentSummary.itemLevel.color",
            default = true,
            onValueChanged = refreshEquipmentSummaryAppearance
        },
        {
            -- 显示物品升级路线
            controlType = CONTROL_TYPE.CHECKBOX_AND_DROPDOWN,
            settingType = SETTING_TYPE.ADDON_VARIABLE,
            name = L["equipmentSummary.itemUpgradeTrack.title"],
            tooltip = L["equipmentSummary.itemUpgradeTrack.tooltip"],
            key = "equipmentSummary.itemUpgradeTrack.enable",
            default = true,
            require = requireStandardClient,
            onValueChanged = refreshEquipmentSummaryAppearance,
            dropdown = {
                settingType = SETTING_TYPE.ADDON_VARIABLE,
                key = "equipmentSummary.itemUpgradeTrack.style",
                default = 1,
                options = {
                    { L["color.itemLevel.itemUpgrade.myth"].." 1/6" },
                    { L["color.itemLevel.itemUpgrade.myth"] },
                    { "1/6" }
                },
                onValueChanged = refreshEquipmentSummaryAppearance
            },
            subSettings = {
                {
                    -- 移除括号
                    controlType = CONTROL_TYPE.CHECKBOX,
                    settingType = SETTING_TYPE.ADDON_VARIABLE,
                    name = L["equipmentSummary.itemUpgradeTrack.removeBrackets"],
                    tooltip = L["equipmentSummary.itemUpgradeTrack.removeBrackets.tooltip"],
                    key = "equipmentSummary.itemUpgradeTrack.removeBrackets",
                    default = false,
                    onValueChanged = refreshEquipmentSummaryAppearance
                },
            }
        },
        {
            -- 检查附魔与插槽
            controlType = CONTROL_TYPE.CHECKBOX,
            settingType = SETTING_TYPE.ADDON_VARIABLE,
            name = L["equipmentSummary.enchantAndSockets.title"],
            tooltip = L["equipmentSummary.enchantAndSockets.tooltip"],
            key = "equipmentSummary.enchantAndSockets.enable",
            default = true,
            onValueChanged = refreshEquipmentSummary
        },
        {
            -- 显示套装内容
            controlType = CONTROL_TYPE.CHECKBOX,
            settingType = SETTING_TYPE.ADDON_VARIABLE,
            name = L["equipmentSummary.itemSets.title"],
            tooltip = L["equipmentSummary.itemSets.tooltip"],
            key = "equipmentSummary.itemSets.enable",
            default = true,
            onValueChanged = refreshEquipmentSummary,
            subSettings = {
                {
                    controlType = CONTROL_TYPE.CHECKBOX,
                    settingType = SETTING_TYPE.ADDON_VARIABLE,
                    name = L["equipmentSummary.itemSets.unique.title"],
                    tooltip = L["equipmentSummary.itemSets.unique.tooltip"],
                    key = "equipmentSummary.itemSets.unique",
                    default = true,
                    onValueChanged = refreshEquipmentSummary
                }
            }
        },
        {
            -- 显示属性统计
            controlType = CONTROL_TYPE.CHECKBOX,
            settingType = SETTING_TYPE.ADDON_VARIABLE,
            name = L["equipmentSummary.itemStats.title"],
            tooltip = L["equipmentSummary.itemStats.tooltip"],
            key = "equipmentSummary.itemStats.enable",
            default = true,
            onValueChanged = refreshEquipmentSummary
        }
    }
end

local function BuildColorSettings()
    return {
        {
            -- 物品等级颜色
            controlType = CONTROL_TYPE.DROPDOWN,
            settingType = SETTING_TYPE.ADDON_VARIABLE,
            name = L["color.itemLevel.title"],
            tooltip = L["color.itemLevel.tooltip"],
            key = "color.itemLevel",
            default = 2,
            options = {
                { L["color.itemLevel.customColor"], L["color.itemLevel.customColor.tooltip"] },
                { L["color.itemLevel.itemQuality"], L["color.itemLevel.itemQuality.tooltip"] }
            },
            onValueChanged = refreshItemLevelModules,
            subSettings = {
                {
                    -- 自定义颜色
                    controlType = CONTROL_TYPE.COLOR,
                    settingType = SETTING_TYPE.ADDON_VARIABLE,
                    name = L["color.itemLevel.custom.title"],
                    key = "color.itemLevel.custom",
                    default = "#ffffff",
                    onValueChanged = refreshItemLevelModules,
                    template = "IIOSettingsColorControlTemplate"
                }
            }
        },
        {
            -- 使用物品升级等级颜色
            controlType = CONTROL_TYPE.CHECKBOX,
            settingType = SETTING_TYPE.ADDON_VARIABLE,
            name = L["color.itemLevel.itemUpgrade.title"],
            tooltip = L["color.itemLevel.itemUpgrade.tooltip"],
            key = "color.itemLevel.itemUpgrade",
            default = true,
            require = requireStandardClient,
            onValueChanged = refreshItemLevelModules,
            subSettings = {
                {
                    -- 忽略过时的物品
                    controlType = CONTROL_TYPE.CHECKBOX,
                    settingType = SETTING_TYPE.ADDON_VARIABLE,
                    name = L["color.itemLevel.itemUpgrade.ignoreLegacy.title"],
                    tooltip = L["color.itemLevel.itemUpgrade.ignoreLegacy.tooltip"],
                    key = "color.itemLevel.itemUpgrade.ignoreLegacy",
                    default = true,
                    onValueChanged = refreshItemLevelModules
                },
                {
                    -- 神话
                    controlType = CONTROL_TYPE.COLOR,
                    settingType = SETTING_TYPE.ADDON_VARIABLE,
                    name = L["color.itemLevel.itemUpgrade.myth"],
                    tooltip = L["color.itemLevel.itemUpgrade.myth.tooltip"],
                    key = "color.itemLevel.itemUpgrade.myth",
                    default = "#ff7d00",
                    onValueChanged = refreshItemLevelModules,
                    template = "IIOSettingsColorControlTemplate"
                },
                {
                    -- 英雄
                    controlType = CONTROL_TYPE.COLOR,
                    settingType = SETTING_TYPE.ADDON_VARIABLE,
                    name = L["color.itemLevel.itemUpgrade.hero"],
                    tooltip = L["color.itemLevel.itemUpgrade.hero.tooltip"],
                    key = "color.itemLevel.itemUpgrade.hero",
                    default = "#a335ee",
                    onValueChanged = refreshItemLevelModules,
                    template = "IIOSettingsColorControlTemplate"
                },
                {
                    -- 勇士
                    controlType = CONTROL_TYPE.COLOR,
                    settingType = SETTING_TYPE.ADDON_VARIABLE,
                    name = L["color.itemLevel.itemUpgrade.champion"],
                    tooltip = L["color.itemLevel.itemUpgrade.champion.tooltip"],
                    key = "color.itemLevel.itemUpgrade.champion",
                    default = "#0070dd",
                    onValueChanged = refreshItemLevelModules,
                    template = "IIOSettingsColorControlTemplate"
                },
                {
                    -- 老兵
                    controlType = CONTROL_TYPE.COLOR,
                    settingType = SETTING_TYPE.ADDON_VARIABLE,
                    name = L["color.itemLevel.itemUpgrade.veteran"],
                    key = "color.itemLevel.itemUpgrade.veteran",
                    default = "#1eff00",
                    onValueChanged = refreshItemLevelModules,
                    template = "IIOSettingsColorControlTemplate"
                },
                {
                    -- 冒险者和探索者
                    controlType = CONTROL_TYPE.COLOR,
                    settingType = SETTING_TYPE.ADDON_VARIABLE,
                    name = L["color.itemLevel.itemUpgrade.explorerAndAdventurer"],
                    key = "color.itemLevel.itemUpgrade.explorer",
                    default = "#ffffff",
                    onValueChanged = refreshItemLevelModules,
                    template = "IIOSettingsColorControlTemplate"
                }
            }
        },
        {
            -- 无限服不绑定的附魔装备
            controlType = CONTROL_TYPE.CHECKBOX,
            settingType = SETTING_TYPE.ADDON_VARIABLE,
            name = L["color.itemLevel.heirloom.title"],
            tooltip = L["color.itemLevel.heirloom.tooltip"],
            key = "color.itemLevel.heirloom",
            default = false,
            require = requireCapability("IS_FOREVER"),
            onValueChanged = refreshItemLevelModules
        },
        {
            -- 低等级物品颜色
            controlType = CONTROL_TYPE.CHECKBOX,
            settingType = SETTING_TYPE.ADDON_VARIABLE,
            name = L["color.itemLevel.lowLevel.title"],
            tooltip = L["color.itemLevel.lowLevel.tooltip"],
            key = "color.itemLevel.lowLevel",
            default = true,
            onValueChanged = refreshItemLevelModules,
            subSettings = {
                {
                    -- 低等级物品阈值
                    controlType = CONTROL_TYPE.SLIDER,
                    settingType = SETTING_TYPE.ADDON_VARIABLE,
                    name = L["color.itemLevel.lowLevel.threshold.title"],
                    tooltip = L["color.itemLevel.lowLevel.threshold.tooltip"],
                    key = "color.itemLevel.lowLevel.threshold",
                    minValue = 1,
                    maxValue = 100,
                    step = 1,
                    default = 55,
                    onValueChanged = refreshItemLevelModules
                },
                {
                    -- 低等级物品颜色
                    controlType = CONTROL_TYPE.COLOR,
                    settingType = SETTING_TYPE.ADDON_VARIABLE,
                    name = L["color.itemLevel.lowLevel.color.title"],
                    key = "color.itemLevel.lowLevel.color",
                    default = "#7f7f7f",
                    onValueChanged = refreshItemLevelModules,
                    template = "IIOSettingsColorControlTemplate"
                }
            }
        }
    }
end

local function BuildFrameSettings()
    return {
        {
            controlType = CONTROL_TYPE.SECTION_HEADER,
            name = L["itemInfoOverlay.frames.blizzard.title"]
        },
        {
            -- 背包
            controlType = CONTROL_TYPE.CHECKBOX,
            settingType = SETTING_TYPE.ADDON_VARIABLE,
            name = L["itemInfoOverlay.frames.blizzard.container.title"],
            tooltip = L["itemInfoOverlay.frames.blizzard.container.tooltip"],
            key = "itemInfoOverlay.frames.blizzard.container",
            default = true,
            onValueChanged = function(value)
                local module = ItemInfoOverlay:GetModule("itemInfoOverlay")
                if value then
                    module:RefreshContainerOverlays()
                else
                    module:DisableItemInfoOverlayByType("Container")
                end
            end
        },
        {
            -- 银行
            controlType = CONTROL_TYPE.CHECKBOX,
            settingType = SETTING_TYPE.ADDON_VARIABLE,
            name = L["itemInfoOverlay.frames.blizzard.bank.title"],
            tooltip = L["itemInfoOverlay.frames.blizzard.bank.tooltip"],
            key = "itemInfoOverlay.frames.blizzard.bank",
            default = true,
            onValueChanged = function(value)
                local module = ItemInfoOverlay:GetModule("itemInfoOverlay")
                if value then
                    module:RefreshBankOverlays()
                else
                    module:DisableItemInfoOverlayByType("Bank")
                end
            end
        },
        {
            -- 装备选择器
            controlType = CONTROL_TYPE.CHECKBOX,
            settingType = SETTING_TYPE.ADDON_VARIABLE,
            name = L["itemInfoOverlay.frames.blizzard.equipmentFlyout.title"],
            tooltip = L["itemInfoOverlay.frames.blizzard.equipmentFlyout.tooltip"],
            key = "itemInfoOverlay.frames.blizzard.equipmentFlyout",
            default = true,
            onValueChanged = function(value)
                local module = ItemInfoOverlay:GetModule("itemInfoOverlay")
                if value then
                    module:RefreshEquipmentFlyoutOverlays()
                else
                    module:DisableItemInfoOverlayByType("EquipmentFlyout")
                end
            end
        },
        {
            -- 商人界面
            controlType = CONTROL_TYPE.CHECKBOX,
            settingType = SETTING_TYPE.ADDON_VARIABLE,
            name = L["itemInfoOverlay.frames.blizzard.merchant.title"],
            tooltip = L["itemInfoOverlay.frames.blizzard.merchant.tooltip"],
            key = "itemInfoOverlay.frames.blizzard.merchant",
            default = true,
            onValueChanged = function(value)
                local module = ItemInfoOverlay:GetModule("itemInfoOverlay")
                if value then
                    module:RefreshMerchantOverlays()
                else
                    module:DisableItemInfoOverlayByType("Merchant")
                end
            end
        },
        {
            -- 掉落拾取窗口
            controlType = CONTROL_TYPE.CHECKBOX,
            settingType = SETTING_TYPE.ADDON_VARIABLE,
            name = L["itemInfoOverlay.frames.blizzard.loot.title"],
            tooltip = L["itemInfoOverlay.frames.blizzard.loot.tooltip"],
            key = "itemInfoOverlay.frames.blizzard.loot",
            default = true,
            onValueChanged = function(value)
                ItemInfoOverlay:GetModule("itemInfoOverlay"):RefreshLootOverlays()
            end
        },
        {
            -- 掷骰提示
            controlType = CONTROL_TYPE.CHECKBOX,
            settingType = SETTING_TYPE.ADDON_VARIABLE,
            name = L["itemInfoOverlay.frames.blizzard.groupLoot.title"],
            tooltip = L["itemInfoOverlay.frames.blizzard.groupLoot.tooltip"],
            key = "itemInfoOverlay.frames.blizzard.groupLoot",
            default = true,
            onValueChanged = function(value)
                ItemInfoOverlay:GetModule("itemInfoOverlay"):RefreshGroupLootOverlays()
            end
        },
        {
            -- 邮件列表
            controlType = CONTROL_TYPE.CHECKBOX,
            settingType = SETTING_TYPE.ADDON_VARIABLE,
            name = L["itemInfoOverlay.frames.blizzard.mail.title"],
            tooltip = L["itemInfoOverlay.frames.blizzard.mail.tooltip"],
            key = "itemInfoOverlay.frames.blizzard.mail",
            default = true,
            onValueChanged = function(value)
                ItemInfoOverlay:GetModule("itemInfoOverlay"):RefreshMailOverlays()
            end
        },
        {
            controlType = CONTROL_TYPE.SECTION_HEADER,
            name = ADDONS,
            require = function()
                return (NDui or NDui_Bags) or Baganator
            end
        },
        {
            -- NDui
            controlType = CONTROL_TYPE.CHECKBOX,
            settingType = SETTING_TYPE.ADDON_VARIABLE,
            name = "NDui",
            key = "itemInfoOverlay.frames.addons.ndui",
            default = true,
            onValueChanged = function(value)
                if not value then
                    ItemInfoOverlay:GetModule("itemInfoOverlay"):DisableItemInfoOverlayByType("NDui")
                end
            end,
            require = function()
                return NDui or NDui_Bags
            end
        },
        {
            -- Baganator
            controlType = CONTROL_TYPE.CHECKBOX,
            settingType = SETTING_TYPE.ADDON_VARIABLE,
            name = "Baganator",
            key = "itemInfoOverlay.frames.addons.baganator",
            default = true,
            onValueChanged = function(value)
                if value then
                    ItemInfoOverlay:Print(L["itemInfoOverlay.frames.addons.baganator.message"])
                else
                    ItemInfoOverlay:GetModule("itemInfoOverlay"):DisableItemInfoOverlayByType("Baganator")
                end
            end,
            require = function()
                return Baganator
            end
        },
        {
            controlType = CONTROL_TYPE.SECTION_HEADER,
            name = L["itemInfoOverlay.frames.other.title"]
        },
        {
            -- 其他
            controlType = CONTROL_TYPE.CHECKBOX,
            settingType = SETTING_TYPE.ADDON_VARIABLE,
            name = L["itemInfoOverlay.frames.other.title"],
            tooltip = L["itemInfoOverlay.frames.other.tooltip"],
            key = "itemInfoOverlay.frames.other",
            default = true,
            onValueChanged = function(value)
                if not value then
                    ItemInfoOverlay:GetModule("itemInfoOverlay"):ReleaseOtherOverlays()
                end
            end
        }
    }
end

local settings = {
    name = L["addon.name"],
    database = "ItemInfoOverlayDB",
    settings = BuildMainSettings(),
    subCategorys = {
        {
            name = L["itemInfoOverlay.title"],
            settings = BuildItemInfoOverlaySettings()
        },
        {   -- 角色与观察面板
            name = L["characterFrame.title"],
            settings = BuildCharacterFrameSettings()
        },
        {   -- 装备总览
            name = L["equipmentSummary.title"],
            settings = BuildEquipmentSummarySettings()
        },
        {   -- 颜色
            name = L["color.title"],
            settings = BuildColorSettings()
        },
        {
            name = L["itemInfoOverlay.frames.title"],
            settings = BuildFrameSettings()
        }
    }
}

local function Register()
    category, layout = LibBlzSettings:RegisterVerticalSettingsTable(ADDON_NAME, settings, nil, true)
end


function Module:OnLogin()
    Register()
end
