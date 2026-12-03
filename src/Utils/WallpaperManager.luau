--[[
	Aetheris/Utils/WallpaperManager.luau

	Resolves theme wallpapers from local executor files, GitHub downloads, or Roblox asset fallbacks.
	License: MPL-2.0 - https://mozilla.org/MPL/2.0/
	Copyright (c) 2026 Saint0-0
]]

--# selene: allow(undefined_variable, incorrect_standard_library_use)

local Constants = require("../Constants")
local UUID = require("./UUID")

local WallpaperManager = {}

local ROOT = "Aetheris"
local WALLPAPERS_FOLDER = "Aetheris/Wallpapers"
local GITHUB_BASE = "https://raw.githubusercontent.com/Saint0-0/Aetheris/main/assets/wallpapers/"

WallpaperManager.Repository = GITHUB_BASE

-- Only the friend-made fallbacks are kept; the stock mountain art was removed.
local FALLBACK_WALLPAPERS = {
	Graphite = "rbxassetid://98569091830887",
	Sable = "rbxassetid://88171125327716",
	Carmine = "rbxassetid://112056619173488",
	Alabaster = "rbxassetid://88171125327716",
	Blossom = "rbxassetid://83848197180836",
	Lucent = "rbxassetid://78613064348772",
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

-- Repository art is JPG, so try that first and avoid two guaranteed 404s.
local REMOTE_EXTENSIONS = { ".jpg", ".png", ".jpeg", "" }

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

-- Downloads are throttled so a cold Themes tab does not open every request at once.
local MAX_ACTIVE_DOWNLOADS = 3
local downloadQueue = {}
local activeDownloads = 0

function WallpaperManager.ClearCache()
	cache = {}
end

local function pumpDownloads()
	while activeDownloads < MAX_ACTIVE_DOWNLOADS and #downloadQueue > 0 do
		local job = table.remove(downloadQueue, 1)
		activeDownloads += 1
		task.spawn(function()
			local downloadedPath = downloadFromGitHub(job.name)
			local asset
			if downloadedPath then
				local ok, resolved = pcall(customAssetFn, downloadedPath)
				if ok and resolved then
					asset = resolved
					cache[job.name] = resolved
				end
			end
			if asset then
				for _, fn in ipairs(job.callbacks) do
					if type(fn) == "function" then
						pcall(fn, asset)
					end
				end
			end
			pending[job.name] = nil
			activeDownloads -= 1
			pumpDownloads()
		end)
	end
end

-- Returns the best asset now and whether it is final; a queued download reports false.
local function assetFor(str, callback)
	if cache[str] then
		return cache[str], true
	end

	local fallback = FALLBACK_WALLPAPERS[str]

	if not customAssetFn then
		return fallback, true
	end

	local localPath = findLocalFile(str)
	if localPath then
		local ok, asset = pcall(customAssetFn, localPath)
		if ok and asset then
			cache[str] = asset
			return asset, true
		end
	end

	if not hasFileAPI then
		return fallback, true
	end

	local entry = pending[str]
	if entry then
		if type(callback) == "function" then
			table.insert(entry.callbacks, callback)
		end
		return fallback, false
	end
	entry = { callbacks = {} }
	if type(callback) == "function" then
		table.insert(entry.callbacks, callback)
	end
	pending[str] = entry
	downloadQueue[#downloadQueue + 1] = { name = str, callbacks = entry.callbacks }
	pumpDownloads()

	return fallback, false
end

-- Warms every named wallpaper and reports progress as each one resolves.
function WallpaperManager.Prefetch(names, onProgress)
	local seen = {}
	local queue = {}
	for _, name in ipairs(names or {}) do
		if type(name) == "string" and name ~= "" and not seen[name] then
			seen[name] = true
			queue[#queue + 1] = name
		end
	end
	local total = #queue
	if total == 0 then
		if onProgress then
			onProgress(1, 1)
		end
		return
	end
	local done = 0
	local function advance()
		done += 1
		if onProgress then
			onProgress(done, total)
		end
	end
	for _, name in ipairs(queue) do
		local _, resolved = assetFor(name, advance)
		if resolved then
			advance()
		end
	end
end

-- Card art: resolve the small `<name>_thumb` JPG first so a gallery never
-- decodes full-size wallpapers. Custom files and asset ids pass through.
function WallpaperManager.GetThumbnail(wallpaperInput, callback)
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

	local thumb = str .. "_thumb"
	local asset, final = assetFor(thumb, callback)
	if asset ~= nil and asset ~= "" then
		return asset
	end
	if final then
		-- Older installs may have the full JPG but no thumbnail.
		return WallpaperManager.GetAsset(str, callback)
	end
	return ""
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

	-- ImageLabel.Image rejects nil, so an empty ContentId clears the art.
	local asset = assetFor(str, callback)
	return asset or ""
end

local WALLPAPER_KEY_ATTR = UUID.Static("WallpaperKey")

-- Native themes key their art by name; custom themes may override with a file or id.
function WallpaperManager.KeyFor(theme, fallback)
	if type(theme) == "string" then
		return theme
	end
	if type(theme) == "table" then
		local explicit = theme.Wallpaper
		if (type(explicit) == "string" and explicit ~= "") or type(explicit) == "number" then
			return explicit
		end
		if type(theme.Name) == "string" and theme.Name ~= "" then
			return theme.Name
		end
	end
	return fallback or "Base"
end

-- Applies a theme wallpaper and ignores callbacks from older themes.
function WallpaperManager.ApplyTo(image, theme, fallback)
	if not image then
		return nil
	end
	local key = WallpaperManager.KeyFor(theme, fallback)
	image:SetAttribute(WALLPAPER_KEY_ATTR, key)
	image.Image = WallpaperManager.GetAsset(key, function(resolved)
		if image.Parent and image:GetAttribute(WALLPAPER_KEY_ATTR) == key then
			image.Image = resolved
		end
	end)
	return key
end

return WallpaperManager
