--[[
	Aetheris/Core/Settings/ConfigManager.luau

	Per-game config save and load as JSON under Aetheris/Games/<placeId>/<WindowTitle>/.
	Windowed sections register here, so Save writes their values and Load restores them.
	License: MPL-2.0 - https://mozilla.org/MPL/2.0/
	Copyright (c) 2026 Saint0-0
]]

--# selene: allow(undefined_variable)

local HttpService = game:GetService("HttpService")
local SettingsStore = require("./SettingsStore")
local Authorization = require("../Authorization")

local ROOT = "Aetheris"
local GAMES = ROOT .. "/Games"
local THEME_KEY = "_theme"
local SELECTION_KEY = "ConfigSelection"

local hasFileAPI = (type(writefile) == "function" and type(readfile) == "function")

local ConfigManager = {}
ConfigManager.__index = ConfigManager

local Parsers = {
	Toggle = {
		Save = function(comp)
			return comp:GetState()
		end,
		Load = function(comp, value)
			if type(value) == "boolean" then
				comp:UpdateState(value)
			end
		end,
	},
	Slider = {
		Save = function(comp)
			return comp:GetValue()
		end,
		Load = function(comp, value)
			if type(value) == "number" then
				comp:UpdateValue(value)
			end
		end,
	},
	Keybind = {
		Save = function(comp)
			return comp:GetBind()
		end,
		Load = function(comp, value)
			if type(value) == "string" then
				comp:SetBind(value)
			end
		end,
	},
	TextInput = {
		Save = function(comp)
			return comp:GetText()
		end,
		Load = function(comp, value)
			if type(value) == "string" then
				comp:SetText(value)
			end
		end,
	},
	Dropdown = {
		Save = function(comp)
			local values = {}
			for _, sel in ipairs(comp:GetSelected()) do
				table.insert(values, sel.value)
			end
			return values
		end,
		Load = function(comp, value)
			if type(value) == "table" then
				comp:SetValue(value)
			elseif type(value) == "string" or type(value) == "number" or type(value) == "boolean" then
				-- Hand-edited configs may store a single selected value bare.
				comp:SetValue({ value })
			end
		end,
	},
	Stepper = {
		Save = function(comp)
			return comp:GetValue()
		end,
		Load = function(comp, value)
			if value ~= nil then
				comp:SetValue(value)
			end
		end,
	},
	ColorPicker = {
		Save = function(comp)
			local color = comp:GetColor()
			if typeof(color) ~= "Color3" then
				return nil
			end
			return {
				math.floor(color.R * 255 + 0.5),
				math.floor(color.G * 255 + 0.5),
				math.floor(color.B * 255 + 0.5),
				math.floor(comp:GetAlpha() + 0.5),
			}
		end,
		Load = function(comp, value)
			if type(value) ~= "table" or #value < 3 then
				return
			end
			comp:SetColor(Color3.fromRGB(value[1] or 0, value[2] or 0, value[3] or 0))
			if #value >= 4 then
				comp:SetAlpha(value[4])
			end
		end,
	},
	RadioButtonGroup = {
		Save = function(comp)
			local selected = comp:GetSelected()
			return selected and selected._name or nil
		end,
		Load = function(comp, value)
			if type(value) ~= "string" then
				return
			end
			local wanted = string.lower(value)
			local fallback = nil
			for _, button in ipairs(comp.Buttons) do
				if button._name == value then
					comp:Select(button)
					return
				end
				if fallback == nil and type(button._name) == "string" and string.lower(button._name) == wanted then
					fallback = button
				end
			end
			if fallback then
				comp:Select(fallback)
			end
		end,
	},
}

local function sanitizeTitle(title)
	title = tostring(title or ""):gsub("<[^>]->", "")
	title = title:gsub('[\\/:*?"<>|]', ""):gsub("^%s+", ""):gsub("%s+$", "")
	if title == "" then
		return "Aetheris"
	end
	return title
end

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

local function selectionMap()
	local map = SettingsStore.Get(SELECTION_KEY)
	if type(map) ~= "table" then
		map = {}
		SettingsStore.Set(SELECTION_KEY, map)
	end
	return map
end

local function encodePretty(value, indent)
	indent = indent or 0
	local valueType = type(value)
	if valueType == "table" then
		if #value > 0 then
			local parts = {}
			for _, item in ipairs(value) do
				table.insert(parts, encodePretty(item, indent + 1))
			end
			return "[" .. table.concat(parts, ", ") .. "]"
		end
		local keys = {}
		for key in pairs(value) do
			table.insert(keys, key)
		end
		if #keys == 0 then
			return "{}"
		end
		table.sort(keys, function(a, b)
			return tostring(a) < tostring(b)
		end)
		local pad = string.rep("  ", indent)
		local childPad = string.rep("  ", indent + 1)
		local parts = {}
		for _, key in ipairs(keys) do
			local encodedKey = HttpService:JSONEncode(tostring(key))
			table.insert(parts, childPad .. encodedKey .. ": " .. encodePretty(value[key], indent + 1))
		end
		return "{\n" .. table.concat(parts, ",\n") .. "\n" .. pad .. "}"
	end
	if valueType == "string" then
		return HttpService:JSONEncode(value)
	end
	if valueType == "number" then
		return tostring(value)
	end
	if valueType == "boolean" then
		return value and "true" or "false"
	end
	return "null"
end

function ConfigManager.new(window)
	local self = setmetatable({}, ConfigManager)
	self._window = window
	self._entries = {}
	self._usedKeys = {}
	self._pendingSave = nil
	self.Active = nil
	self._autoSave = SettingsStore.Get("AutoSaveConfigs") == true
	self._autoLoad = SettingsStore.Get("AutoLoadConfig") == true
	self._onAutoLoad = {}
	self._destroyed = false
	self.Available = hasFileAPI

	local title = window and window.ScriptName and window.ScriptName.Text or "Aetheris"
	self.Folder = GAMES .. "/" .. tostring(game.PlaceId) .. "/" .. sanitizeTitle(title)
	self:_ensureFolders()
	return self
end

function ConfigManager:_ensureFolders()
	if not hasFileAPI then
		return
	end
	ensureFolder(ROOT)
	ensureFolder(GAMES)
	ensureFolder(GAMES .. "/" .. tostring(game.PlaceId))
	ensureFolder(self.Folder)
end

function ConfigManager:_rememberSelection(name)
	local map = selectionMap()
	local current = map[self.Folder]
	if type(name) == "string" and name ~= "" then
		if current == name then
			return
		end
		map[self.Folder] = name
	else
		if current == nil then
			return
		end
		map[self.Folder] = nil
	end
	SettingsStore.Set(SELECTION_KEY, map)
	SettingsStore.Flush()
end

function ConfigManager:Register(kind, sectionName, component)
	local parser = Parsers[kind]
	if not parser then
		return
	end
	local displayName = component._name or kind
	local primaryName = component._flag or displayName
	local function compose(name)
		if sectionName and sectionName ~= "" then
			return sectionName .. "." .. name
		end
		return name
	end
	local base = compose(primaryName)
	local key = base
	local n = 2
	while self._usedKeys[key] do
		key = base .. "#" .. n
		n += 1
	end
	self._usedKeys[key] = true
	-- Fall back to the display-name key so renamed labels keep their saved value.
	local legacyKey = if primaryName ~= displayName then compose(displayName) else nil
	table.insert(self._entries, { key = key, legacyKey = legacyKey, parser = parser, comp = component })
end

function ConfigManager:Serialize()
	local data = {}
	local themeName = self._window and self._window._themeName
	if type(themeName) == "string" then
		data[THEME_KEY] = themeName
	end
	for _, entry in ipairs(self._entries) do
		local ok, value = pcall(entry.parser.Save, entry.comp)
		if ok and value ~= nil then
			data[entry.key] = value
		end
	end
	return data
end

function ConfigManager:List()
	local names = {}
	if not hasFileAPI then
		return names
	end
	local ok, files = pcall(function()
		return listfiles(self.Folder)
	end)
	if ok and type(files) == "table" then
		for _, file in ipairs(files) do
			local name = tostring(file):match("([^/\\]+)%.json$")
			if name then
				table.insert(names, name)
			end
		end
	end
	table.sort(names)
	return names
end

local function sanitizeName(name)
	name = tostring(name or ""):gsub('[\\/:*?"<>|]', ""):gsub("^%s+", ""):gsub("%s+$", "")
	return name
end

function ConfigManager:Save(name)
	if not hasFileAPI then
		return false, "no file API"
	end
	name = sanitizeName(name)
	if name == "" then
		return false, "invalid name"
	end
	self:_ensureFolders()
	local ok, encoded = pcall(function()
		return encodePretty(self:Serialize())
	end)
	if not ok then
		return false, "encode failed"
	end
	local wrote = pcall(function()
		writefile(self.Folder .. "/" .. name .. ".json", encoded)
	end)
	if not wrote then
		return false, "write failed"
	end
	self.Active = name
	self:_rememberSelection(name)
	return true, name
end

function ConfigManager:_applyData(data, name)
	if name then
		self.Active = name
	end
	self._loading = true
	-- Silent mode updates component state without firing user callbacks and
	-- ignores presentation locks so saved values still restore.
	local ok, err = pcall(function()
		Authorization.Silent(function()
			local themeName = data[THEME_KEY]
			if type(themeName) == "string" and self._window and self._window.SetTheme then
				pcall(function()
					self._window:SetTheme(themeName)
				end)
			end
			for _, entry in ipairs(self._entries) do
				local value = data[entry.key]
				if value == nil and entry.legacyKey ~= nil then
					value = data[entry.legacyKey]
				end
				if value ~= nil then
					pcall(entry.parser.Load, entry.comp, value)
				end
			end
		end)
	end)
	self._loading = false
	if not ok then
		warn("[Aetheris] config apply failed: " .. tostring(err))
	end
end

function ConfigManager:Load(name)
	if not hasFileAPI then
		return false, "no file API"
	end
	name = sanitizeName(name)
	local ok, content = pcall(function()
		return readfile(self.Folder .. "/" .. name .. ".json")
	end)
	if not ok or not content then
		return false, "read failed"
	end
	local okDecode, data = pcall(function()
		return HttpService:JSONDecode(content)
	end)
	if not okDecode or type(data) ~= "table" then
		return false, "decode failed"
	end
	self:_applyData(data, name)
	self:_rememberSelection(name)
	return true
end

function ConfigManager:Apply(content)
	local okDecode, data = pcall(function()
		return HttpService:JSONDecode(content)
	end)
	if not okDecode or type(data) ~= "table" then
		return false, "invalid JSON"
	end
	self.Active = nil
	self:_applyData(data, nil)
	return true
end

function ConfigManager:Write(name, content)
	if not hasFileAPI then
		return false, "no file API"
	end
	name = sanitizeName(name)
	if name == "" then
		return false, "invalid name"
	end
	local okDecode, data = pcall(function()
		return HttpService:JSONDecode(content)
	end)
	if not okDecode or type(data) ~= "table" then
		return false, "invalid JSON"
	end
	local okEncode, encoded = pcall(function()
		return encodePretty(data)
	end)
	if not okEncode then
		return false, "encode failed"
	end
	self:_ensureFolders()
	local wrote = pcall(function()
		writefile(self.Folder .. "/" .. name .. ".json", encoded)
	end)
	if not wrote then
		return false, "write failed"
	end
	return true, name
end

function ConfigManager:Delete(name)
	if not hasFileAPI then
		return false, "no file API"
	end
	name = sanitizeName(name)
	local ok = pcall(function()
		delfile(self.Folder .. "/" .. name .. ".json")
	end)
	if not ok then
		return false, "delete failed"
	end
	if self.Active == name then
		self.Active = nil
	end
	local map = selectionMap()
	if map[self.Folder] == name then
		map[self.Folder] = nil
		SettingsStore.Set(SELECTION_KEY, map)
		SettingsStore.Flush()
	end
	return true
end

function ConfigManager:Preview(name)
	if not hasFileAPI then
		return nil
	end
	name = sanitizeName(name)
	local ok, content = pcall(function()
		return readfile(self.Folder .. "/" .. name .. ".json")
	end)
	if not ok or not content then
		return nil
	end
	local okDecode, data = pcall(function()
		return HttpService:JSONDecode(content)
	end)
	if okDecode and type(data) == "table" then
		local okEncode, pretty = pcall(function()
			return encodePretty(data)
		end)
		if okEncode then
			return pretty
		end
	end
	return content
end

function ConfigManager:NotifyChanged()
	if self._destroyed or self._loading or not self._autoSave or not self.Active then
		return
	end
	if self._pendingSave then
		task.cancel(self._pendingSave)
	end
	local name = self.Active
	self._pendingSave = task.delay(0.5, function()
		self._pendingSave = nil
		self:Save(name)
	end)
end

function ConfigManager:SetAutoSave(on)
	self._autoSave = on == true
	SettingsStore.Set("AutoSaveConfigs", self._autoSave)
	if self._autoSave and not self.Active then
		self.Active = "Autosave"
	end
end

function ConfigManager:GetAutoSave()
	return self._autoSave
end

function ConfigManager:SetAutoLoad(on)
	self._autoLoad = on == true
	SettingsStore.Set("AutoLoadConfig", self._autoLoad)
	if self._autoLoad and self.Active then
		self:_rememberSelection(self.Active)
	end
	SettingsStore.Flush()
end

function ConfigManager:GetAutoLoad()
	return self._autoLoad
end

function ConfigManager:OnAutoLoad(callback)
	if type(callback) ~= "function" then
		return function() end
	end
	self._onAutoLoad = self._onAutoLoad or {}
	table.insert(self._onAutoLoad, callback)
	local listed = self._onAutoLoad
	return function()
		for index, fn in ipairs(listed) do
			if fn == callback then
				table.remove(listed, index)
				return
			end
		end
	end
end

function ConfigManager:Select(name)
	self:_rememberSelection(name)
end

function ConfigManager:AutoLoad()
	if self._destroyed or not hasFileAPI or not self._autoLoad then
		return false
	end
	local map = SettingsStore.Get(SELECTION_KEY)
	local name = type(map) == "table" and map[self.Folder] or nil
	if type(name) ~= "string" or name == "" then
		return false
	end
	local ok = self:Load(name)
	if ok and self._onAutoLoad then
		for _, callback in ipairs(table.clone(self._onAutoLoad)) do
			local ran, err = pcall(callback)
			if not ran then
				warn("[Aetheris] OnAutoLoad callback errored: " .. tostring(err))
			end
		end
	end
	return ok
end

function ConfigManager:Flush()
	if self._pendingSave then
		local name = self.Active
		task.cancel(self._pendingSave)
		self._pendingSave = nil
		if name then
			self:Save(name)
		end
	end
end

function ConfigManager:Destroy()
	if self._destroyed then
		return
	end
	self:Flush()
	self._destroyed = true
	self._entries = {}
	self._usedKeys = {}
	self._onAutoLoad = {}
	self._window = nil
end

return ConfigManager
