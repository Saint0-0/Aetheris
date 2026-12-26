--[[
	Aetheris/Utils/IconProvider.luau

	Resolves icon names to image assets. Molto's Fluent provider is fetched once,
	lazily, in the background; any name it cannot answer falls back to the local
	Lucide catalogue and a small embedded essential set, so icons still render
	offline or without an executor.
	License: MPL-2.0 - https://mozilla.org/MPL/2.0/
	Copyright (c) 2026 Saint0-0
]]

local IconProvider = {}

local FLUENT_PROVIDER_URL = "https://molto.pages.dev/providers/fluent.lua"
local MAX_ALIAS_DEPTH = 8

-- Enough ids to keep the shell and popups usable if the generated catalogue is
-- ever missing from a bundle. Assets/Icons.luau remains the full local catalogue.
local ESSENTIAL_ICONS = {
	["house"] = "rbxassetid://98755624629571",
	["settings"] = "rbxassetid://80758916183665",
	["search"] = "rbxassetid://121018724060431",
	["x"] = "rbxassetid://110786993356448",
	["check"] = "rbxassetid://93898873302694",
	["chevron-down"] = "rbxassetid://134243273101015",
	["chevron-right"] = "rbxassetid://92473583511724",
	["chevron-left"] = "rbxassetid://73780377692148",
	["chevron-up"] = "rbxassetid://122444883127455",
	["plus"] = "rbxassetid://111774323017047",
	["minus"] = "rbxassetid://118026365011536",
	["info"] = "rbxassetid://124560466474914",
	["triangle-alert"] = "rbxassetid://125920361880643",
	["shield-alert"] = "rbxassetid://114995877719925",
	["shield-check"] = "rbxassetid://87354736164608",
	["lock"] = "rbxassetid://134724289526879",
	["crown"] = "rbxassetid://127843403295538",
	["bell"] = "rbxassetid://97392696311902",
	["key"] = "rbxassetid://96510194465420",
	["key-round"] = "rbxassetid://83619031955390",
	["link"] = "rbxassetid://131607023382430",
	["copy"] = "rbxassetid://78979572434545",
	["clipboard"] = "rbxassetid://89601995828423",
	["clipboard-check"] = "rbxassetid://92649798577170",
	["refresh-cw"] = "rbxassetid://138133190015277",
	["rotate-ccw"] = "rbxassetid://110116685948665",
	["play"] = "rbxassetid://135609604299893",
	["trash"] = "rbxassetid://106723740584310",
	["palette"] = "rbxassetid://86350350950064",
	["paintbrush"] = "rbxassetid://125572663700289",
	["save"] = "rbxassetid://126116963775616",
	["sparkles"] = "rbxassetid://138635884129147",
	["circle"] = "rbxassetid://130359823580534",
	["circle-x"] = "rbxassetid://76821953846248",
	["arrow-up"] = "rbxassetid://89282378235317",
	["arrow-down"] = "rbxassetid://98764963621439",
	["arrow-right"] = "rbxassetid://113692007244654",
	["arrow-up-right"] = "rbxassetid://129280608535523",
	["folder-open"] = "rbxassetid://76018996254888",
	["file-code"] = "rbxassetid://130978036895504",
	["file-sliders"] = "rbxassetid://85787771732439",
	["package"] = "rbxassetid://97261141732706",
	["package-open"] = "rbxassetid://132890233237818",
	["puzzle"] = "rbxassetid://136837798892463",
	["user"] = "rbxassetid://81589895647169",
	["maximize"] = "rbxassetid://76045941763188",
	["minimize"] = "rbxassetid://121304296213645",
	["minimize-2"] = "rbxassetid://116269596042539",
	["square"] = "rbxassetid://86304921356806",
	["terminal"] = "rbxassetid://106783148545356",
	["loader-circle"] = "rbxassetid://116535712789945",
	["list-filter"] = "rbxassetid://103321376129527",
	["sliders-horizontal"] = "rbxassetid://85538382643347",
	["undo"] = "rbxassetid://111258459077271",
}

local localCatalog = nil
local fluent = nil
local fluentState = "idle"
local resolvedCache = {}

local function loadLocalCatalog()
	if localCatalog ~= nil then
		return localCatalog
	end
	local ok, catalog = pcall(function()
		return require("../Assets/Icons")
	end)
	if ok and type(catalog) == "table" then
		localCatalog = catalog
	else
		localCatalog = {}
	end
	return localCatalog
end

local function lookupLocal(name)
	local catalog = loadLocalCatalog()
	local url = catalog[name]
	if type(url) == "string" and url ~= "" then
		return url
	end
	url = ESSENTIAL_ICONS[name]
	if type(url) == "string" and url ~= "" then
		return url
	end
	return nil
end

function IconProvider.NormalizeName(name)
	if type(name) ~= "string" then
		return nil
	end
	local trimmed = name:match("^%s*(.-)%s*$")
	if trimmed == nil or trimmed == "" then
		return nil
	end
	local normalized = string.lower(trimmed):gsub("[%s_]+", "-")
	normalized = normalized:gsub("%-+", "-")
	if normalized == "" then
		return nil
	end
	return normalized
end

local function isAssetUri(name)
	if type(name) ~= "string" then
		return false
	end
	return name:match("^rbxassetid://%d+") ~= nil
		or name:match("^rbxasset://") ~= nil
		or name:match("^https?://") ~= nil
end

local function parseFluentUnsafe(data)
	if type(data) ~= "table" then
		return nil
	end
	local icons = data.Icons
	local rects = data.Rects
	local sheets = data.Sheets
	if type(icons) ~= "table" or type(rects) ~= "table" or type(sheets) ~= "table" then
		return nil
	end
	local index = {}
	local count = 0
	for position, name in ipairs(icons) do
		if type(name) == "string" and name ~= "" and index[name] == nil then
			index[name] = position
			count += 1
		end
	end
	if count == 0 then
		return nil
	end
	local aliases = {}
	if type(data.Aliases) == "table" then
		for from, to in pairs(data.Aliases) do
			if type(from) == "string" and type(to) == "string" and from ~= "" and to ~= "" then
				aliases[from] = to
			end
		end
	end
	return {
		Provider = "fluent",
		Icons = icons,
		Index = index,
		Aliases = aliases,
		Rects = rects,
		Sheets = sheets,
		Count = count,
	}
end

-- Accepts a parsed Molto provider table (Icons, Rects, Sheets, optional Aliases).
function IconProvider.ParseFluent(data)
	local ok, provider = pcall(parseFluentUnsafe, data)
	if not ok then
		return nil
	end
	return provider
end

local function isFiniteNumber(value)
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

local function resolveFluent(provider, name)
	local ok, descriptor = pcall(function()
		local resolved = name
		for _ = 1, MAX_ALIAS_DEPTH do
			local target = provider.Aliases[resolved]
			if type(target) ~= "string" then
				break
			end
			resolved = target
		end
		local position = provider.Index[resolved]
		if position == nil then
			return nil
		end
		local rect = provider.Rects[position]
		if type(rect) ~= "table" then
			return nil
		end
		local sheetIndex = rect[1]
		local url = provider.Sheets[sheetIndex]
		if type(url) ~= "string" or url == "" then
			return nil
		end
		local size = rect[2]
		local offset = rect[3]
		if type(size) ~= "table" or type(offset) ~= "table" then
			return nil
		end
		local width, height = size[1], size[2]
		local x, y = offset[1], offset[2]
		if
			not isFiniteNumber(width)
			or not isFiniteNumber(height)
			or not isFiniteNumber(x)
			or not isFiniteNumber(y)
		then
			return nil
		end
		if width <= 0 or height <= 0 then
			return nil
		end
		return {
			IconName = name,
			Provider = "fluent",
			Url = url,
			ImageRectSize = { width, height },
			ImageRectOffset = { x, y },
		}
	end)
	if ok then
		return descriptor
	end
	return nil
end

function IconProvider.InstallFluentData(data)
	local ok, provider = pcall(parseFluentUnsafe, data)
	if not ok or provider == nil then
		return false
	end
	fluent = provider
	fluentState = "ready"
	resolvedCache = {}
	return true
end

local function fetchFluentProvider()
	if type(loadstring) ~= "function" then
		return nil
	end
	local ok, data = pcall(function()
		-- selene: allow(incorrect_standard_library_use)
		local okFetch, source = pcall(function()
			return game:HttpGet(FLUENT_PROVIDER_URL)
		end)
		if not okFetch or type(source) ~= "string" or source == "" then
			return nil
		end
		local chunk, compileError = loadstring(source, "=molto-fluent-provider")
		if type(chunk) ~= "function" then
			error(compileError or "Molto provider failed to compile", 0)
		end
		local result = chunk()
		if type(result) ~= "table" then
			return nil
		end
		return result
	end)
	if not ok then
		return nil
	end
	return data
end

local function ensureFluentLoad()
	if fluentState ~= "idle" then
		return
	end
	if type(task) ~= "table" or type(task.spawn) ~= "function" then
		fluentState = "failed"
		return
	end
	fluentState = "loading"
	task.spawn(function()
		local ok, data = pcall(fetchFluentProvider)
		local installed = ok and IconProvider.InstallFluentData(data)
		if not installed and fluentState == "loading" then
			fluentState = "failed"
		end
	end)
end

function IconProvider.Resolve(name)
	if type(name) ~= "string" or name == "" then
		return nil
	end
	if isAssetUri(name) then
		return {
			IconName = name,
			Provider = "uri",
			Url = name,
		}
	end
	local key = IconProvider.NormalizeName(name)
	if key == nil then
		return nil
	end
	ensureFluentLoad()
	local cached = resolvedCache[key]
	if cached ~= nil then
		if cached == false then
			return nil
		end
		return cached
	end
	local descriptor = nil
	if fluent ~= nil then
		descriptor = resolveFluent(fluent, key)
	end
	if descriptor == nil then
		local url = lookupLocal(key)
		if url ~= nil then
			descriptor = {
				IconName = key,
				Provider = "lucide",
				Url = url,
			}
		end
	end
	resolvedCache[key] = descriptor or false
	return descriptor
end

-- Returns the first resolvable asset URL. Extra arguments are fallback names.
function IconProvider.Get(name, ...)
	local descriptor = IconProvider.Resolve(name)
	if descriptor ~= nil then
		return descriptor.Url
	end
	for index = 1, select("#", ...) do
		local fallback = IconProvider.Resolve(select(index, ...))
		if fallback ~= nil then
			return fallback.Url
		end
	end
	return nil
end

-- Applies the first resolvable icon to an ImageLabel/ImageButton, including
-- sprite rects for provider icons. Extra arguments are fallback names.
function IconProvider.Apply(imageInstance, ...)
	if imageInstance == nil then
		return nil
	end
	local descriptor = nil
	for index = 1, select("#", ...) do
		descriptor = IconProvider.Resolve(select(index, ...))
		if descriptor ~= nil then
			break
		end
	end
	if descriptor == nil then
		return nil
	end
	local okImage = pcall(function()
		imageInstance.Image = descriptor.Url
	end)
	if not okImage then
		return nil
	end
	if descriptor.ImageRectSize ~= nil or descriptor.ImageRectOffset ~= nil then
		pcall(function()
			local size = descriptor.ImageRectSize or { 0, 0 }
			local offset = descriptor.ImageRectOffset or { 0, 0 }
			imageInstance.ImageRectOffset = Vector2.new(offset[1], offset[2])
			imageInstance.ImageRectSize = Vector2.new(size[1], size[2])
		end)
	else
		pcall(function()
			if imageInstance.ImageRectOffset ~= nil then
				imageInstance.ImageRectOffset = Vector2.zero
				imageInstance.ImageRectSize = Vector2.zero
			end
		end)
	end
	return descriptor
end

-- The flat Lucide name -> rbxassetid table kept for Aetheris.Icons compatibility.
function IconProvider.LocalIcons()
	local catalog = loadLocalCatalog()
	if next(catalog) ~= nil then
		return catalog
	end
	return table.clone(ESSENTIAL_ICONS)
end

return IconProvider
