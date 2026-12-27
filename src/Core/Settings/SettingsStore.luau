--[[
	Aetheris/Core/Settings/SettingsStore.luau

	Central store for user settings, persisted as JSON to Aetheris/UI Settings/.
	Without an executor file API the values are session-only.
	License: MPL-2.0 - https://mozilla.org/MPL/2.0/
	Copyright (c) 2026 Saint0-0
]]

--# selene: allow(undefined_variable)

local HttpService = game:GetService("HttpService")

local SettingsStore = {}

local SETTINGS_FOLDER = "Aetheris/UI Settings"
local FILE_NAME = SETTINGS_FOLDER .. "/UI Settings.json"
local LEGACY_FILE = "Aetheris_settings.json"

local hasFileAPI = (type(writefile) == "function" and type(readfile) == "function")

local function ensureFolder(path)
	if type(makefolder) ~= "function" then
		return
	end
	if isfolder and isfolder(path) then
		return
	end
	pcall(function()
		makefolder(path)
	end)
end

local migratedFromLegacy = false
local loaded = false

SettingsStore.Defaults = {
	Theme = nil,
	UIScale = 1,
	MinimizeKey = nil,
	SpinsEnabled = true,
	ConfirmClose = true,
	AutoRefreshPlugins = true,
	Volume = 1,
	PillPosition = "right",
	CompactMode = "auto",
	Font = nil,
	MaskDisplayName = false,
	AutoSaveConfigs = false,
	AutoLoadConfig = false,
	ConfigSelection = {},
	WindowWallpaperEnabled = false,
	ContentWallpaperEnabled = false,
	WallpaperTransparency = 0.85,
	AuroraEnabled = true,
	AuroraTransparency = nil,
	PlatoboostHost = nil,
}

SettingsStore.Data = {}
-- Table defaults are cloned so runtime writes cannot mutate the defaults.
for k, v in pairs(SettingsStore.Defaults) do
	SettingsStore.Data[k] = if type(v) == "table" then table.clone(v) else v
end

SettingsStore.NilDefaultKeys = {
	"Theme",
	"MinimizeKey",
	"Font",
	"AuroraTransparency",
	"PlatoboostHost",
	"ChangelogVersion",
	"UIChangeLogVersion",
}

function SettingsStore.Load()
	if loaded or not hasFileAPI then
		return SettingsStore.Data
	end
	loaded = true
	local ok, content = pcall(function()
		if isfile and not isfile(FILE_NAME) then
			return nil
		end
		return readfile(FILE_NAME)
	end)
	if not (ok and content and content ~= "") then
		local okLegacy, legacy = pcall(function()
			if isfile and not isfile(LEGACY_FILE) then
				return nil
			end
			return readfile(LEGACY_FILE)
		end)
		if okLegacy and legacy and legacy ~= "" then
			content = legacy
			migratedFromLegacy = true
		end
	end
	if content and content ~= "" then
		local decoded
		local ok2, result = pcall(function()
			return HttpService:JSONDecode(content)
		end)
		if ok2 and type(result) == "table" then
			decoded = result
		end
		if decoded then
			local allowed = {}
			for k in pairs(SettingsStore.Defaults) do
				allowed[k] = true
			end
			for _, k in ipairs(SettingsStore.NilDefaultKeys) do
				allowed[k] = true
			end
			for k, v in pairs(decoded) do
				if allowed[k] and v ~= nil then
					SettingsStore.Data[k] = v
				end
			end
		end
	end
	return SettingsStore.Data
end

function SettingsStore.SaveNow()
	if not hasFileAPI then
		return
	end
	local ok, encoded = pcall(function()
		return HttpService:JSONEncode(SettingsStore.Data)
	end)
	if ok and encoded then
		local wrote = pcall(function()
			ensureFolder("Aetheris")
			ensureFolder(SETTINGS_FOLDER)
			writefile(FILE_NAME, encoded)
		end)
		if wrote and migratedFromLegacy then
			migratedFromLegacy = false
			pcall(function()
				if delfile then
					delfile(LEGACY_FILE)
				end
			end)
		end
	end
end

local SAVE_DEBOUNCE = 0.3
local pendingSave = nil

function SettingsStore.Save()
	if not hasFileAPI then
		return
	end
	if pendingSave then
		task.cancel(pendingSave)
	end
	pendingSave = task.delay(SAVE_DEBOUNCE, function()
		pendingSave = nil
		SettingsStore.SaveNow()
	end)
end

function SettingsStore.Flush()
	if pendingSave then
		task.cancel(pendingSave)
		pendingSave = nil
		SettingsStore.SaveNow()
	end
end

function SettingsStore.Get(key)
	local v = SettingsStore.Data[key]
	if v == nil then
		return SettingsStore.Defaults[key]
	end
	return v
end

function SettingsStore.Set(key, value)
	SettingsStore.Data[key] = value
	SettingsStore.Save()
end

return SettingsStore
