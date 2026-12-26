--[[
	Aetheris/Core/Settings/PageBuilder.luau

	Registers the default settings pages on a window's SettingsTabGroup.
	CreateWindow options append developer pages afterwards.
	License: MPL-2.0 - https://mozilla.org/MPL/2.0/
	Copyright (c) 2026 Saint0-0
]]

local Themes = require("./Themes")
local ThemeCreator = require("./ThemeCreator")
local UISettings = require("./UISettings")
local Configs = require("./Configs")
local Info = require("./Info")
local IconProvider = require("../../Utils/IconProvider")

local SettingsInit = {}

function SettingsInit.BuildDefaultPages(window)
	local group = window.SettingsTabGroup

	local themesTab = group:Tab({
		Name = "Themes",
		Icon = "rbxassetid://86350350950064",
		Active = true,
	})
	Themes.Build(window, themesTab)

	local themeCreatorTab = group:Tab({
		Name = "Theme Creator",
		Icon = IconProvider.Get("paintbrush") or "rbxassetid://125572663700289",
	})
	ThemeCreator.Build(window, themeCreatorTab)

	local uiTab = group:Tab({
		Name = "UI Settings",
		Icon = "rbxassetid://80758916183665",
	})
	UISettings.Build(window, uiTab)

	local configsTab = group:Tab({
		Name = "Configs",
		Icon = IconProvider.Get("save"),
	})
	Configs.Build(window, configsTab)

	local infoTab = group:Tab({
		Name = "Info",
		Icon = IconProvider.Get("info"),
	})
	Info.Build(window, infoTab)
end

return SettingsInit
