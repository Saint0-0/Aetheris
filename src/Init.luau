--[[
	Aetheris/Init.luau

	Single entry point for the library; require this once and reach every module
	through it. CreateWindow accepts Theme, KeySystem, Background, Version, Changelog and SettingsPages.
	License: MPL-2.0 - https://mozilla.org/MPL/2.0/
	Copyright (c) 2026 Saint0-0
]]

local Window = require("./Core/Window")
local KeyScreen = require("./Popups/KeyScreen")
local KeyScreenLayout = require("./Core/KeyScreenLayout")
local SettingsStore = require("./Core/Settings/SettingsStore")
local CustomThemeManager = require("./Themes/CustomThemeManager")
local IconProvider = require("./Utils/IconProvider")
local Aurora = require("./Utils/Aurora")
local ThemeManager = require("./Themes/ThemeManager")
local ThemeDefinitions = require("./Themes/ThemeDefinitions")
local Interaction = require("./Utils/Interaction")
local Fade = require("./Utils/Fade")
local PageFade = require("./Utils/PageFade")
local HubSchema = require("./Hub/HubSchema")
local HubStore = require("./Hub/HubStore")
local HubCatalog = require("./Hub/HubCatalog")
local HubRunner = require("./Hub/HubRunner")

local Aetheris = {}

Aetheris.Icons = IconProvider.LocalIcons()
Aetheris.IconProvider = IconProvider
Aetheris.Window = Window
Aetheris.ThemeManager = ThemeManager
Aetheris.ThemeDefinitions = ThemeDefinitions
Aetheris.Interaction = Interaction
Aetheris.Fade = Fade
Aetheris.PageFade = PageFade
Aetheris.HubSchema = HubSchema
Aetheris.HubStore = HubStore
Aetheris.HubCatalog = HubCatalog
Aetheris.HubRunner = HubRunner

function Aetheris.SetAuroraTexture(id)
	Aurora.SetTexture(id)
end

function Aetheris:CreateWindow(Settings)
	local options = table.clone(Settings or {})
	options.AETHERIS_SECUREMODE = options.AETHERIS_SECUREMODE == true

	local keyConfig = options.KeySystem
	if keyConfig == true then
		keyConfig = {}
	end

	-- The key screen and the loader read the saved theme before the window exists.
	SettingsStore.Load()
	-- Register saved custom themes before anything resolves the saved theme name.
	CustomThemeManager.LoadAll()

	local background = KeyScreenLayout.ResolveBackground(options, keyConfig)
	local keyResult = nil
	if type(keyConfig) == "table" then
		local passed, result = KeyScreen.Run(keyConfig, {
			Theme = options.Theme,
			Title = options.Title,
			Version = options.Version,
			BrandImage = options.BrandImage,
			Background = background or false,
			SecureMode = options.AETHERIS_SECUREMODE,
			DragStyle = options.DragStyle,
		})
		if not passed then
			return nil, "key system closed before a key was accepted."
		end
		keyResult = result
	elseif keyConfig ~= false and options.LoadingScreen ~= false then
		-- Without a key system the branded loader still runs to warm the assets.
		KeyScreen.Run({}, {
			Theme = options.Theme,
			Title = options.Title,
			Version = options.Version,
			BrandImage = options.BrandImage,
			Background = background or false,
			SecureMode = options.AETHERIS_SECUREMODE,
			DragStyle = options.DragStyle,
			LoadingOnly = true,
		})
	end

	return Window.new(options, keyResult)
end

return Aetheris
