--[[
	Aetheris/Utils/WallpaperManager.luau

	Resolves built-in Roblox wallpapers, small card thumbnails, and optional
	local executor files. Built-in art is baked into ThemeDefinitions as asset
	ids, so nothing is downloaded at runtime.
	License: MPL-2.0 - https://mozilla.org/MPL/2.0/
	Copyright (c) 2026 Saint0-0
]]

--# selene: allow(undefined_variable, incorrect_standard_library_use)

local ContentProvider = game:GetService("ContentProvider")
local ThemeDefinitions = require("../Themes/ThemeDefinitions")

local WallpaperManager = {}

local ROOT = "Aetheris"
local WALLPAPERS_FOLDER = "Aetheris/Wallpapers"
-- Roughly 2x the gallery card, so the art stays sharp without decoding a 4K image.
local CARD_WIDTH = 384
local CARD_HEIGHT = 216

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

-- False caches a miss so repeated gallery sweeps do not rescan the folder.
local localCache = {}

function WallpaperManager.ClearCache()
	localCache = {}
end

local function resolveLocal(name)
	local cached = localCache[name]
	if cached ~= nil then
		return cached or nil
	end
	if not customAssetFn or not hasFileAPI then
		localCache[name] = false
		return nil
	end
	local path = findLocalFile(name)
	if not path then
		localCache[name] = false
		return nil
	end
	local ok, asset = pcall(customAssetFn, path)
	local resolved = ok and type(asset) == "string" and asset ~= "" and asset or false
	localCache[name] = resolved
	return resolved or nil
end

local CONTENT_PREFIXES = {
	"rbxassetid://",
	"rbxasset://",
	"rbxthumb://",
	"http://",
	"https://",
}

local function isContentId(value)
	for _, prefix in ipairs(CONTENT_PREFIXES) do
		if string.sub(value, 1, #prefix) == prefix then
			return true
		end
	end
	return false
end

local function trim(value)
	return string.match(value, "^%s*(.-)%s*$") or ""
end

local function assetIdOf(value)
	if type(value) == "number" then
		return math.floor(value)
	end
	if type(value) ~= "string" then
		return nil
	end
	local str = trim(value)
	local id = string.match(str, "^rbxassetid://(%d+)$")
	if not id then
		id = string.match(str, "^rbxthumb://.-[?&]id=(%d+)")
	end
	if not id and tonumber(str) then
		id = str
	end
	return id and tonumber(id) or nil
end

-- Resolves a theme name, local file, bare number or content id to an Image.
local function resolveWallpaper(value, depth)
	depth = depth or 0
	if value == nil then
		return nil
	end
	if type(value) == "number" then
		return string.format("rbxassetid://%d", math.floor(value))
	end
	if type(value) == "table" then
		return resolveWallpaper(value.Wallpaper or value.Name, depth)
	end
	if type(value) ~= "string" then
		return nil
	end

	local str = trim(value)
	if str == "" then
		return nil
	end
	if isContentId(str) then
		return str
	end
	if tonumber(str) then
		return "rbxassetid://" .. str
	end

	local localAsset = resolveLocal(str)
	if localAsset then
		return localAsset
	end

	-- Theme presets may name another theme instead of repeating its id.
	if depth < 2 then
		local def = ThemeDefinitions[str]
		if ThemeDefinitions.IsTheme(def) and def.Wallpaper ~= nil and def.Wallpaper ~= str then
			return resolveWallpaper(def.Wallpaper, depth + 1)
		end
	end
	return nil
end

local function fallbackAsset()
	local base = ThemeDefinitions.Base
	return (base and base.Wallpaper) or ""
end

function WallpaperManager.GetAsset(value)
	return resolveWallpaper(value) or fallbackAsset()
end

-- Gallery art: use a decoded Roblox thumbnail for asset ids, a local file for
-- custom art, and the Base wallpaper only when a theme has no art at all.
function WallpaperManager.GetCardImage(value, fallback)
	local reference = value
	if type(value) == "table" then
		reference = value.Wallpaper
		if reference == nil or reference == "" then
			reference = value.Name
		end
	end
	if (reference == nil or reference == "") and fallback ~= nil then
		reference = fallback
	end

	local asset = resolveWallpaper(reference)
	if not asset and fallback ~= nil and fallback ~= reference then
		asset = resolveWallpaper(fallback)
	end
	if not asset or asset == "" then
		asset = fallbackAsset()
	end
	if asset == "" then
		return ""
	end

	local id = assetIdOf(asset)
	if id then
		return string.format("rbxthumb://type=Asset&id=%d&w=%d&h=%d", id, CARD_WIDTH, CARD_HEIGHT)
	end
	return asset
end

-- Small surfaces (pills, radios, sliders) reuse the gallery crop, which the
-- loading screen already preloads. Local custom art has no small variant.
function WallpaperManager.GetSmallAsset(value)
	local asset = WallpaperManager.GetAsset(value)
	local id = assetIdOf(asset)
	if id then
		return string.format("rbxthumb://type=Asset&id=%d&w=%d&h=%d", id, CARD_WIDTH, CARD_HEIGHT)
	end
	return asset
end

-- Native themes carry explicit ids; custom themes may override with a file,
-- another theme name, or an asset id.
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

function WallpaperManager.ApplyTo(image, theme, fallback)
	if not image then
		return nil
	end
	local key = WallpaperManager.KeyFor(theme, fallback)
	image.Image = WallpaperManager.GetAsset(key)
	return key
end

-- Same as ApplyTo, but for small surfaces that do not need the full 4K asset.
function WallpaperManager.ApplyThumb(image, theme, fallback)
	if not image then
		return nil
	end
	local key = WallpaperManager.KeyFor(theme, fallback)
	image.Image = WallpaperManager.GetSmallAsset(key)
	return key
end

-- Warms every gallery thumbnail plus the active full-size wallpaper. All other
-- full wallpapers stay cold until the player actually picks that theme.
function WallpaperManager.Preload(activeTheme, onProgress)
	local list, seen = {}, {}
	local function add(content)
		if type(content) == "string" and content ~= "" and not seen[content] then
			seen[content] = true
			list[#list + 1] = content
		end
	end

	for name, def in pairs(ThemeDefinitions) do
		if name ~= "Base" and ThemeDefinitions.IsTheme(def) then
			-- Custom local art has no small variant; leave it cold rather than
			-- decoding a full file per custom theme during startup.
			local card = WallpaperManager.GetCardImage(def, name)
			if string.sub(card, 1, 11) == "rbxthumb://" then
				add(card)
			end
		end
	end
	add(WallpaperManager.GetAsset(activeTheme))

	local total = #list
	if total == 0 then
		if onProgress then
			onProgress(1)
		end
		return
	end

	local loaded = 0
	local ok, err = pcall(ContentProvider.PreloadAsync, ContentProvider, list, function()
		loaded += 1
		if onProgress then
			onProgress(math.min(loaded / total, 1))
		end
	end)
	if not ok then
		warn("[Aetheris] wallpaper preload failed: " .. tostring(err))
	end
	if onProgress then
		onProgress(1)
	end
end

return WallpaperManager
