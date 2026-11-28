--[[
	Aetheris/Utils/WallpaperManager.luau

	Resolves theme wallpapers from local executor files, GitHub downloads, or Roblox asset fallbacks.
	License: MPL-2.0 - https://mozilla.org/MPL/2.0/
	Copyright (c) 2026 Saint0-0
]]

--# selene: allow(undefined_variable, incorrect_standard_library_use)

local Constants = require("../Constants")

local WallpaperManager = {}

local ROOT = "Aetheris"
local WALLPAPERS_FOLDER = "Aetheris/Wallpapers"
local GITHUB_BASE = "https://raw.githubusercontent.com/Saint0-0/Aetheris/main/assets/wallpapers/"

WallpaperManager.Repository = GITHUB_BASE

local FALLBACK_WALLPAPERS = {
	Base = "rbxassetid://126475867393987",
	Basalt = "rbxassetid://108134687422467",
	Pewter = "rbxassetid://126475867393987",
	Tungsten = "rbxassetid://98569091830887",
	Flint = "rbxassetid://123969479560901",
	Obsidian = "rbxassetid://74675854421559",
	Marl = "rbxassetid://126475867393987",
	Abyss = "rbxassetid://108134687422467",
	Riptide = "rbxassetid://135568871834704",
	Lazuli = "rbxassetid://98569091830887",
	Murex = "rbxassetid://74675854421559",
	Dahlia = "rbxassetid://95435913199118",
	Carmine = "rbxassetid://112056619173488",
	Kiln = "rbxassetid://131979800493713",
	Saffron = "rbxassetid://79886157813963",
	Malachite = "rbxassetid://116321051235221",
	Lagoon = "rbxassetid://123969479560901",
	Chartreuse = "rbxassetid://117265363863813",
	Bordeaux = "rbxassetid://84448785488489",
	Cognac = "rbxassetid://88171125327716",
	Sienna = "rbxassetid://131979800493713",
	Rosewood = "rbxassetid://107522899082679",
	Mist = "rbxassetid://92445107726358",
	Haze = "rbxassetid://114699504726298",
	Lucent = "rbxassetid://78613064348772",
	Plinth = "rbxassetid://108134687422467",
	Alabaster = "rbxassetid://88171125327716",
	Wheat = "rbxassetid://73850635447680",
	Glacier = "rbxassetid://81270141924137",
	Blossom = "rbxassetid://83848197180836",
	Apricot = "rbxassetid://88171125327716",
}

WallpaperManager.FallbackRegistry = FALLBACK_WALLPAPERS

local customAssetFn = (typeof(getcustomasset) == "function" and getcustomasset)
	or (typeof(getsynasset) == "function" and getsynasset)
	or nil

local hasFileAPI = (typeof(writefile) == "function" and typeof(readfile) == "function")

local function ensureFolder(path)
	if typeof(makefolder) ~= "function" then
		return
	end
	if typeof(isfolder) == "function" and isfolder(path) then
		return
	end
	pcall(makefolder, path)
end

function WallpaperManager.EnsureFolders()
	if not hasFileAPI then
		return
	end
	ensureFolder(ROOT)
	ensureFolder(WALLPAPERS_FOLDER)
end

local function cleanFileName(path)
	local name = string.gsub(path, "\\", "/")
	local lastSlash = string.find(string.reverse(name), "/")
	if lastSlash then
		return string.sub(name, #name - lastSlash + 2)
	end
	return name
end

local IMAGE_EXTENSIONS = {
	png = true,
	jpg = true,
	jpeg = true,
	webp = true,
	bmp = true,
	gif = true,
	tga = true,
}

local function isImageFile(name)
	local ext = string.match(string.lower(name), "%.([%w]+)$")
	return ext ~= nil and IMAGE_EXTENSIONS[ext] == true
end

function WallpaperManager.ListLocal()
	WallpaperManager.EnsureFolders()
	local list = {}
	if typeof(listfiles) ~= "function" then
		return list
	end
	local ok, files = pcall(listfiles, WALLPAPERS_FOLDER)
	if not ok or type(files) ~= "table" then
		return list
	end
	for _, path in ipairs(files) do
		local isDir = false
		if typeof(isfolder) == "function" then
			local dirOk, dirResult = pcall(isfolder, path)
			isDir = dirOk and dirResult == true
		end
		if not isDir then
			local name = cleanFileName(path)
			if name ~= "" and isImageFile(name) then
				table.insert(list, name)
			end
		end
	end
	table.sort(list)
	return list
end

local LOCAL_EXTENSIONS = { "", ".png", ".jpg", ".jpeg", ".PNG", ".JPG", ".JPEG" }

local function findLocalFile(query)
	if not hasFileAPI or typeof(isfile) ~= "function" then
		return nil
	end
	local bases = { query }
	local lower = string.lower(query)
	if lower ~= query then
		table.insert(bases, lower)
	end
	for _, base in ipairs(bases) do
		for _, ext in ipairs(LOCAL_EXTENSIONS) do
			local path = WALLPAPERS_FOLDER .. "/" .. base .. ext
			local ok, exists = pcall(isfile, path)
			if ok and exists then
				return path
			end
		end
	end
	-- Case-insensitive fallback for mixed-case filenames on case-sensitive
	-- filesystems; the direct probes above only cover exact and lower-case.
	if typeof(listfiles) == "function" then
		local wanted = string.lower(query)
		local listOk, files = pcall(listfiles, WALLPAPERS_FOLDER)
		if listOk and type(files) == "table" then
			for _, path in ipairs(files) do
				local name = string.lower(cleanFileName(path))
				local matches = name == wanted
				if not matches then
					for _, ext in ipairs(LOCAL_EXTENSIONS) do
						if name == wanted .. string.lower(ext) then
							matches = true
							break
						end
					end
				end
				if matches then
					local fileOk, exists = pcall(isfile, path)
					if fileOk and exists then
						return path
					end
				end
			end
		end
	end
	return nil
end

-- Percent-encode only what raw.githubusercontent.com needs; slashes and
-- ordinary filename characters stay readable.
local function encodePath(value)
	return (string.gsub(value, "[^%w%-%._~/]", function(char)
		return string.format("%%%02X", string.byte(char))
	end))
end

local function httpGet(url)
	if typeof(game) == "Instance" and typeof(game.HttpGet) == "function" then
		local ok, res = pcall(function()
			return game:HttpGet(url)
		end)
		if ok and type(res) == "string" and #res > 0 then
			return res
		end
	end
	local req = (typeof(request) == "function" and request) or (typeof(http_request) == "function" and http_request)
	if req then
		local ok, response = pcall(req, { Url = url, Method = "GET" })
		if ok and type(response) == "table" and (response.StatusCode == 200 or response.Status == 200) then
			return response.Body
		end
	end
	return nil
end

local REMOTE_EXTENSIONS = { "", ".png", ".jpg", ".jpeg" }

local function downloadFromGitHub(name)
	if not hasFileAPI or typeof(writefile) ~= "function" then
		return nil
	end
	WallpaperManager.EnsureFolders()
	local hasExtension = string.match(name, "%.[%w]+$") ~= nil
	local extensions = hasExtension and { "" } or REMOTE_EXTENSIONS
	for _, ext in ipairs(extensions) do
		local fileName = name .. ext
		local url = WallpaperManager.Repository .. encodePath(fileName)
		local data = httpGet(url)
		if data and #data > 0 then
			local savePath = WALLPAPERS_FOLDER .. "/" .. fileName
			local ok = pcall(writefile, savePath, data)
			if ok then
				return savePath
			end
		end
	end
	return nil
end

local cache = {}
local pending = {}

function WallpaperManager.ClearCache()
	cache = {}
end

local function assetFor(str, callback)
	if cache[str] then
		return cache[str]
	end

	local fallback = FALLBACK_WALLPAPERS[str] or Constants.FallbackImage

	if not customAssetFn then
		return fallback
	end

	local localPath = findLocalFile(str)
	if localPath then
		local ok, asset = pcall(customAssetFn, localPath)
		if ok and asset then
			cache[str] = asset
			return asset
		end
	end

	if hasFileAPI then
		local entry = pending[str]
		if entry then
			table.insert(entry.callbacks, callback)
			return fallback
		end
		entry = { callbacks = { callback } }
		pending[str] = entry
		task.spawn(function()
			local downloadedPath = downloadFromGitHub(str)
			if downloadedPath then
				local ok, asset = pcall(customAssetFn, downloadedPath)
				if ok and asset then
					cache[str] = asset
					for _, fn in ipairs(entry.callbacks) do
						if type(fn) == "function" then
							pcall(fn, asset)
						end
					end
				end
			end
			pending[str] = nil
		end)
	end

	return fallback
end

function WallpaperManager.GetAsset(wallpaperInput, callback)
	if wallpaperInput == nil or wallpaperInput == "" then
		return Constants.FallbackImage
	end

	if type(wallpaperInput) == "number" then
		return string.format("rbxassetid://%d", wallpaperInput)
	end

	local str = tostring(wallpaperInput)
	if
		string.sub(str, 1, 13) == "rbxassetid://"
		or string.sub(str, 1, 11) == "rbxasset://"
		or string.sub(str, 1, 7) == "http://"
		or string.sub(str, 1, 8) == "https://"
	then
		return str
	end

	if tonumber(str) then
		return "rbxassetid://" .. str
	end

	return assetFor(str, callback)
end

return WallpaperManager
