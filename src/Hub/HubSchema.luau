--[[
	Aetheris/Hub/HubSchema.luau

	Pure schema, validation, search, filter and sort rules for the Plugins &
	Scripts Hub. No Roblox instances or services are touched here so every
	rule is testable with Lune.
	License: MPL-2.0 - https://mozilla.org/MPL/2.0/
	Copyright (c) 2026 Saint0-0
]]

local HubSchema = {}

HubSchema.SCHEMA_VERSION = 1
HubSchema.KIND_PLUGIN = "plugin"
HubSchema.KIND_SCRIPT = "script"
HubSchema.KIND_UICONFIG = "uiconfig"
HubSchema.RECENT_WINDOW = 30 * 24 * 60 * 60
HubSchema.MAX_TAGS = 16
HubSchema.MAX_TAG_LENGTH = 32
HubSchema.MAX_FILE_NAME = 64
HubSchema.MAX_ID_LENGTH = 80
HubSchema.MAX_AUTHOR_SUBTITLE_LENGTH = 48
HubSchema.DEFAULT_IMAGE = "rbxassetid://129285684257756"

local SHA_K = {
	0x428a2f98,
	0x71374491,
	0xb5c0fbcf,
	0xe9b5dba5,
	0x3956c25b,
	0x59f111f1,
	0x923f82a4,
	0xab1c5ed5,
	0xd807aa98,
	0x12835b01,
	0x243185be,
	0x550c7dc3,
	0x72be5d74,
	0x80deb1fe,
	0x9bdc06a7,
	0xc19bf174,
	0xe49b69c1,
	0xefbe4786,
	0x0fc19dc6,
	0x240ca1cc,
	0x2de92c6f,
	0x4a7484aa,
	0x5cb0a9dc,
	0x76f988da,
	0x983e5152,
	0xa831c66d,
	0xb00327c8,
	0xbf597fc7,
	0xc6e00bf3,
	0xd5a79147,
	0x06ca6351,
	0x14292967,
	0x27b70a85,
	0x2e1b2138,
	0x4d2c6dfc,
	0x53380d13,
	0x650a7354,
	0x766a0abb,
	0x81c2c92e,
	0x92722c85,
	0xa2bfe8a1,
	0xa81a664b,
	0xc24b8b70,
	0xc76c51a3,
	0xd192e819,
	0xd6990624,
	0xf40e3585,
	0x106aa070,
	0x19a4c116,
	0x1e376c08,
	0x2748774c,
	0x34b0bcb5,
	0x391c0cb3,
	0x4ed8aa4a,
	0x5b9cca4f,
	0x682e6ff3,
	0x748f82ee,
	0x78a5636f,
	0x84c87814,
	0x8cc70208,
	0x90befffa,
	0xa4506ceb,
	0xbef9a3f7,
	0xc67178f2,
}

local band, bnot, bxor = bit32.band, bit32.bnot, bit32.bxor
local lshift, rshift, rrotate = bit32.lshift, bit32.rshift, bit32.rrotate

-- SHA-256 ------------------------------------------------------------------

function HubSchema.Sha256(message)
	message = tostring(message or "")
	local bytes = table.create(#message + 72)
	for index = 1, #message do
		bytes[index] = string.byte(message, index)
	end
	local bitLength = #message * 8
	table.insert(bytes, 0x80)
	while #bytes % 64 ~= 56 do
		table.insert(bytes, 0)
	end
	local highWord = math.floor(bitLength / 0x100000000)
	local lowWord = bitLength % 0x100000000
	for _, word in ipairs({ highWord, lowWord }) do
		for shift = 24, 0, -8 do
			table.insert(bytes, band(rshift(word, shift), 0xFF))
		end
	end

	local h0, h1, h2, h3 = 0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a
	local h4, h5, h6, h7 = 0x510e527f, 0x9b05688c, 0x1f83d9ab, 0x5be0cd19
	local w = table.create(64)
	for chunk = 1, #bytes, 64 do
		for i = 0, 15 do
			local j = chunk + i * 4
			w[i] = lshift(bytes[j], 24) + lshift(bytes[j + 1], 16) + lshift(bytes[j + 2], 8) + bytes[j + 3]
		end
		for i = 16, 63 do
			local w15, w2 = w[i - 15], w[i - 2]
			local s0 = bxor(rrotate(w15, 7), rrotate(w15, 18), rshift(w15, 3))
			local s1 = bxor(rrotate(w2, 17), rrotate(w2, 19), rshift(w2, 10))
			w[i] = (w[i - 16] + s0 + w[i - 7] + s1) % 0x100000000
		end
		local a, b, c, d, e, f, g, h = h0, h1, h2, h3, h4, h5, h6, h7
		for i = 0, 63 do
			local bigS1 = bxor(rrotate(e, 6), rrotate(e, 11), rrotate(e, 25))
			local ch = bxor(band(e, f), band(bnot(e), g))
			local temp1 = (h + bigS1 + ch + SHA_K[i + 1] + w[i]) % 0x100000000
			local bigS0 = bxor(rrotate(a, 2), rrotate(a, 13), rrotate(a, 22))
			local maj = bxor(band(a, b), band(a, c), band(b, c))
			local temp2 = (bigS0 + maj) % 0x100000000
			h = g
			g = f
			f = e
			e = (d + temp1) % 0x100000000
			d = c
			c = b
			b = a
			a = (temp1 + temp2) % 0x100000000
		end
		h0 = (h0 + a) % 0x100000000
		h1 = (h1 + b) % 0x100000000
		h2 = (h2 + c) % 0x100000000
		h3 = (h3 + d) % 0x100000000
		h4 = (h4 + e) % 0x100000000
		h5 = (h5 + f) % 0x100000000
		h6 = (h6 + g) % 0x100000000
		h7 = (h7 + h) % 0x100000000
	end
	return string.format("%08x%08x%08x%08x%08x%08x%08x%08x", h0, h1, h2, h3, h4, h5, h6, h7)
end

-- Strings ------------------------------------------------------------------

local function trim(text)
	return (string.gsub(tostring(text or ""), "^%s*(.-)%s*$", "%1"))
end

local function clampText(text, limit)
	if #text <= limit then
		return text
	end
	return string.sub(text, 1, limit)
end

local function normalizeCheckHex(checksum)
	checksum = trim(checksum):lower()
	checksum = checksum:gsub("^sha256:", "")
	checksum = checksum:gsub("%s+", "")
	return checksum
end

function HubSchema.Trim(text)
	return trim(text)
end

function HubSchema.CleanText(text, limit)
	if type(text) ~= "string" then
		return ""
	end
	text = trim(text)
	if limit then
		return clampText(text, limit)
	end
	return text
end

function HubSchema.Slugify(text)
	local lower = string.lower(tostring(text or ""))
	local slug = lower:gsub("[^a-z0-9]+", "-")
	slug = slug:gsub("%-+", "-"):gsub("^%-+", ""):gsub("%-+$", "")
	slug = clampText(slug, 48):gsub("%-+$", "")
	if slug == "" then
		slug = "unnamed"
	end
	return slug
end

function HubSchema.SafeFileName(text)
	local lower = string.lower(tostring(text or ""))
	lower = lower:gsub("[^a-z0-9%-_%.]+", "-")
	lower = lower:gsub("%-+", "-"):gsub("%.+", ".")
	lower = lower:gsub("^[%-%.]+", ""):gsub("[%-%.]+$", "")
	if #lower > HubSchema.MAX_FILE_NAME then
		lower = string.sub(lower, 1, HubSchema.MAX_FILE_NAME):gsub("[%-%.]+$", "")
	end
	if lower == "" or lower == "." or lower == ".." then
		lower = "unnamed"
	end
	return lower
end

function HubSchema.StableId(kind, name)
	return string.lower(tostring(kind or HubSchema.KIND_PLUGIN)) .. ":" .. HubSchema.Slugify(name)
end

local function normalizeId(rawId, kind, name)
	if type(rawId) == "string" then
		local id = string.lower(trim(rawId))
		id = id:gsub("%s+", "-")
		id = id:gsub("[^a-z0-9%-_%.:]+", "")
		id = id:gsub("%-+", "-"):gsub("^[%-%.]+", ""):gsub("[%-%.]+$", "")
		if id ~= "" then
			if string.sub(id, 1, 1) == ":" then
				id = string.gsub(id, "^:+", "")
			end
			if id ~= "" then
				return clampText(id, HubSchema.MAX_ID_LENGTH)
			end
		end
	end
	return HubSchema.StableId(kind, name)
end

-- Versions -----------------------------------------------------------------

local function splitLeadingInts(version)
	local numeric = trim(tostring(version or "")):gsub("^[vV]", "")
	numeric = numeric:match("^([%d%./%-_%+%w]*)") or ""
	local head = numeric:match("^([%d%.]+)") or "0"
	local parts = {}
	for token in string.gmatch(head, "%d+") do
		parts[#parts + 1] = tonumber(token) or 0
	end
	if #parts == 0 then
		parts[1] = 0
	end
	return parts
end

function HubSchema.IsValidVersion(version)
	if type(version) ~= "string" and type(version) ~= "number" then
		return false
	end
	local text = trim(tostring(version))
	if text == "" then
		return false
	end
	text = text:gsub("^[vV]", "")
	return text:match("^%d+[%w%./%-%+_]*$") ~= nil
end

function HubSchema.CompareVersions(a, b)
	local pa = splitLeadingInts(a)
	local pb = splitLeadingInts(b)
	local count = math.max(#pa, #pb, 3)
	for index = 1, count do
		local va = pa[index] or 0
		local vb = pb[index] or 0
		if va ~= vb then
			return if va < vb then -1 else 1
		end
	end
	return 0
end

function HubSchema.NormalizeVersion(version)
	if type(version) == "number" then
		return tostring(version)
	end
	if type(version) ~= "string" then
		return "0.0.0"
	end
	local text = trim(version):gsub("^[vV]", "")
	if text == "" then
		return "0.0.0"
	end
	return text
end

local function parseTimestamp(value)
	if type(value) == "number" and value == value and value > 0 then
		return math.floor(value)
	end
	if type(value) == "string" then
		local year, month, day = value:match("^(%d%d%d%d)%-(%d%d)%-(%d%d)")
		if year then
			local ok, stamp = pcall(function()
				return os.time({
					year = tonumber(year),
					month = tonumber(month),
					day = tonumber(day),
					hour = 12,
					min = 0,
					sec = 0,
				})
			end)
			if ok and type(stamp) == "number" and stamp > 0 then
				return stamp
			end
		end
	end
	return 0
end

-- Normalization -------------------------------------------------------------

local function normalizeStringList(value, limit, maxItems)
	local out = {}
	local seen = {}
	if type(value) == "string" then
		value = { value }
	end
	if type(value) ~= "table" then
		return out
	end
	for _, raw in ipairs(value) do
		if type(raw) == "string" or type(raw) == "number" then
			local text = trim(tostring(raw))
			if limit then
				text = clampText(text, limit)
			end
			if text ~= "" then
				local key = string.lower(text)
				if not seen[key] then
					seen[key] = true
					out[#out + 1] = text
					if maxItems and #out >= maxItems then
						break
					end
				end
			end
		end
	end
	return out
end

local function normalizeTags(raw)
	if type(raw) == "string" then
		raw = string.split(raw, ",")
	end
	local tags = {}
	local seen = {}
	if type(raw) ~= "table" then
		return tags
	end
	for _, value in ipairs(raw) do
		if type(value) == "string" or type(value) == "number" then
			local tag = clampText(trim(tostring(value)), HubSchema.MAX_TAG_LENGTH)
			tag = tag:gsub("^#+", "")
			local key = string.lower(tag)
			if tag ~= "" and not seen[key] then
				seen[key] = true
				tags[#tags + 1] = tag
				if #tags >= HubSchema.MAX_TAGS then
					break
				end
			end
		end
	end
	return tags
end

local function normalizeGameIds(raw)
	if type(raw) == "number" or type(raw) == "string" then
		raw = { raw }
	end
	if type(raw) == "table" then
		local out = {}
		local seen = {}
		for _, value in ipairs(raw) do
			local text
			if type(value) == "number" and value == value and value > 0 and value % 1 == 0 then
				text = tostring(math.floor(value))
			elseif type(value) == "string" then
				text = trim(value)
				if text == "" then
					return nil, "GameIds entries must be non-empty"
				end
				if #text > 64 then
					return nil, "GameIds entries are too long"
				end
			else
				return nil, "GameIds entries must be PlaceIds or non-empty strings"
			end
			if not seen[text] then
				seen[text] = true
				out[#out + 1] = text
			end
		end
		return out
	end
	if raw ~= nil then
		return nil, "GameIds must be a list"
	end
	return {}
end

local function normalizeChangelog(raw)
	local out = {}
	if type(raw) == "string" then
		local text = trim(raw)
		if text ~= "" then
			out[1] = clampText(text, 400)
		end
		return out
	end
	if type(raw) ~= "table" then
		return out
	end
	for _, entry in ipairs(raw) do
		local line
		if type(entry) == "string" then
			line = trim(entry)
		elseif type(entry) == "table" then
			local version = type(entry.Version) == "string" and trim(entry.Version) or nil
			local text = entry.Text or entry.Notes or entry.Description or entry.Title
			if type(text) == "string" and trim(text) ~= "" then
				line = if version and version ~= "" then version .. " - " .. trim(text) else trim(text)
			end
		end
		if line and line ~= "" then
			out[#out + 1] = clampText(line, 400)
			if #out >= 50 then
				break
			end
		end
	end
	return out
end

local function normalizeConfig(raw)
	if raw == nil then
		return {}
	end
	if type(raw) ~= "table" then
		return nil
	end
	-- A shallow copy with normalized keys is enough; the JSON layer encodes it.
	local copy = {}
	for key, value in pairs(raw) do
		if type(key) == "string" or type(key) == "number" then
			copy[key] = value
		end
	end
	return copy
end

local function normalizeImageAsset(value)
	if type(value) == "number" then
		if value == value and value > 0 and value ~= math.huge and value % 1 == 0 then
			return "rbxassetid://" .. tostring(math.floor(value))
		end
		return nil
	end
	if type(value) ~= "string" then
		return nil
	end
	local text = trim(value)
	if text == "" then
		return nil
	end
	if text:match("^%d+$") then
		if tonumber(text) == 0 then
			return nil
		end
		return "rbxassetid://" .. text
	end
	if text:match("^rbxassetid://%d+$") or text:match("^rbxasset://") or text:match("^rbxthumb://") then
		return text
	end
	return nil
end

function HubSchema.GameThumbnail(gameId)
	local id
	if type(gameId) == "number" then
		if gameId == gameId and gameId > 0 and gameId ~= math.huge and gameId % 1 == 0 then
			id = tostring(math.floor(gameId))
		end
	elseif type(gameId) == "string" then
		local text = trim(gameId)
		if text ~= "" and text:match("^%d+$") and tonumber(text) ~= 0 then
			id = text
		end
	end
	if not id then
		return nil
	end
	return "rbxthumb://type=GameThumbnail&id=" .. id .. "&w=480&h=270"
end

function HubSchema.DefaultImageForGame(gameIds)
	if type(gameIds) == "table" then
		for _, gameId in ipairs(gameIds) do
			local thumb = HubSchema.GameThumbnail(gameId)
			if thumb then
				return thumb
			end
		end
	elseif gameIds ~= nil then
		local thumb = HubSchema.GameThumbnail(gameIds)
		if thumb then
			return thumb
		end
	end
	return HubSchema.DEFAULT_IMAGE
end

local KIND_ALIASES = {
	scripts = HubSchema.KIND_SCRIPT,
	plugins = HubSchema.KIND_PLUGIN,
	uiconfigs = HubSchema.KIND_UICONFIG,
	["ui-config"] = HubSchema.KIND_UICONFIG,
	["ui-configs"] = HubSchema.KIND_UICONFIG,
	ui_config = HubSchema.KIND_UICONFIG,
	ui_configs = HubSchema.KIND_UICONFIG,
	["ui config"] = HubSchema.KIND_UICONFIG,
	["ui configs"] = HubSchema.KIND_UICONFIG,
}

local function normalizeKind(value)
	if type(value) ~= "string" then
		return nil
	end
	local kind = string.lower(trim(value))
	if KIND_ALIASES[kind] then
		return KIND_ALIASES[kind]
	end
	return kind
end

-- Plugin config normalization ------------------------------------------------

local MAX_PLUGIN_CONFIG_DEPTH = 20

local function isFiniteNumber(value)
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

local function clonePluginValue(value, depth, seen)
	local valueType = type(value)
	if valueType == "string" or valueType == "boolean" then
		return value
	end
	if valueType == "number" then
		return if isFiniteNumber(value) then value else nil
	end
	if valueType ~= "table" then
		return nil
	end
	depth = (depth or 0) + 1
	if depth > MAX_PLUGIN_CONFIG_DEPTH then
		return nil
	end
	seen = seen or {}
	if seen[value] then
		return nil
	end
	seen[value] = true
	local copy = {}
	for key, entry in pairs(value) do
		local keyOk = type(key) == "string" or (type(key) == "number" and isFiniteNumber(key))
		if keyOk then
			local cloned = clonePluginValue(entry, depth, seen)
			if cloned ~= nil then
				copy[key] = cloned
			end
		end
	end
	seen[value] = nil
	return copy
end

local function normalizeBoolean(value)
	return if type(value) == "boolean" then value else nil
end

local function normalizeBoundedNumber(value, minValue, maxValue)
	if not isFiniteNumber(value) then
		return nil
	end
	return math.clamp(value, minValue, maxValue)
end

local function normalizeChoice(value, choices)
	if type(value) ~= "string" then
		return nil
	end
	local text = string.lower(trim(value))
	return if choices[text] then text else nil
end

local function normalizeCleanString(value, limit)
	if type(value) ~= "string" then
		return nil
	end
	local text = trim(value)
	if text == "" or #text > limit then
		return nil
	end
	return text
end

local function normalizePluginUI(raw)
	local out = {}
	if type(raw) ~= "table" then
		return out
	end
	local theme = normalizeCleanString(raw.Theme, 64)
	if theme then
		out.Theme = theme
	end
	local uiScale = normalizeBoundedNumber(raw.UIScale, 0.8, 1.25)
	if uiScale ~= nil then
		out.UIScale = uiScale
	end
	local font = normalizeCleanString(raw.Font, 128)
	if font then
		out.Font = font
	end
	local locale = normalizeChoice(raw.Locale, { en = true, es = true, pt = true })
	if locale then
		out.Locale = locale
	end
	local compactMode = normalizeChoice(raw.CompactMode, { auto = true, always = true, never = true })
	if compactMode then
		out.CompactMode = compactMode
	end
	local pillPosition = normalizeChoice(raw.PillPosition, { right = true, left = true, top = true, bottom = true })
	if pillPosition then
		out.PillPosition = pillPosition
	end
	local minimizeKey = normalizeCleanString(raw.MinimizeKey, 32)
	if minimizeKey then
		if #minimizeKey == 1 then
			minimizeKey = string.upper(minimizeKey)
		end
		out.MinimizeKey = minimizeKey
	end
	local volume = normalizeBoundedNumber(raw.Volume, 0, 1)
	if volume ~= nil then
		out.Volume = volume
	end
	local auroraTransparency = normalizeBoundedNumber(raw.AuroraTransparency, 0.1, 0.95)
	if auroraTransparency ~= nil then
		out.AuroraTransparency = auroraTransparency
	end
	local wallpaperTransparency = normalizeBoundedNumber(raw.WallpaperTransparency, 0, 1)
	if wallpaperTransparency ~= nil then
		out.WallpaperTransparency = wallpaperTransparency
	end
	local booleanKeys = {
		"SpinsEnabled",
		"ConfirmClose",
		"AutoRefreshPlugins",
		"MaskDisplayName",
		"AutoSaveConfigs",
		"AutoLoadConfig",
		"WindowWallpaperEnabled",
		"ContentWallpaperEnabled",
		"AuroraEnabled",
	}
	for _, key in ipairs(booleanKeys) do
		local value = normalizeBoolean(raw[key])
		if value ~= nil then
			out[key] = value
		end
	end
	return out
end

-- Turns a plugin's Config (default or saved) into a clean payload for the
-- built-in UI applier and game integrations: known Aetheris UI keys are typed
-- and range checked, Spots is passed through, and unknown keys are copied.
function HubSchema.NormalizePluginSettings(rawConfig)
	local out = {}
	if type(rawConfig) ~= "table" then
		return out
	end
	for key, value in pairs(rawConfig) do
		if
			(type(key) == "string" or (type(key) == "number" and isFiniteNumber(key)))
			and key ~= "UI"
			and key ~= "UISettings"
			and key ~= "Ui"
		then
			local cloned = clonePluginValue(value)
			if cloned ~= nil then
				out[key] = cloned
			end
		end
	end
	local rawUI = rawConfig.UI
	if type(rawUI) ~= "table" then
		rawUI = rawConfig.UISettings
	end
	if type(rawUI) ~= "table" then
		rawUI = rawConfig.Ui
	end
	if type(rawUI) == "table" then
		local ui = normalizePluginUI(rawUI)
		if next(ui) ~= nil then
			out.UI = ui
		end
	end
	if out.Spots == nil and type(rawConfig.Config) == "table" and type(rawConfig.Config.Spots) == "table" then
		local spots = clonePluginValue(rawConfig.Config.Spots)
		if spots ~= nil then
			out.Spots = spots
		end
	end
	return out
end

local function isConfigManagerUIKey(key)
	if type(key) ~= "string" then
		return false
	end
	return key == "_theme" or string.find(key, ".", 1, true) ~= nil
end

function HubSchema.NormalizeUIConfigConfig(rawConfig)
	if type(rawConfig) ~= "table" then
		return nil, "UIConfig Config must be a JSON object"
	end
	local rawUI = rawConfig.UI
	if type(rawUI) ~= "table" then
		rawUI = rawConfig.UISettings
	end
	if type(rawUI) ~= "table" then
		rawUI = rawConfig.Ui
	end
	local ui = normalizePluginUI(if type(rawUI) == "table" then rawUI else rawConfig)
	local out = {}
	-- ConfigManager saves carry dotted control keys (e.g. "Interface.UI Scale")
	-- and "_theme"; keep them valid JSON values so the Hub bridge can apply them.
	for key, value in pairs(rawConfig) do
		if isConfigManagerUIKey(key) then
			local cloned = clonePluginValue(value)
			if cloned ~= nil then
				out[key] = cloned
			end
		end
	end
	if next(ui) ~= nil then
		out.UI = ui
	end
	if next(out) == nil then
		return nil, "UIConfig Config has no valid UI settings"
	end
	return out
end

function HubSchema.NormalizeDef(raw, defaultKind, opts)
	opts = opts or {}
	if type(raw) ~= "table" then
		return nil, "definition must be a table"
	end
	local kind = normalizeKind(raw.Kind or raw.kind or raw.Type)
	local hasScriptContent = type(raw.Code) == "string" or type(raw.CodeUrl) == "string"
	if not kind then
		if raw.Kind == nil and defaultKind then
			kind = normalizeKind(defaultKind) or defaultKind
		elseif hasScriptContent and defaultKind ~= HubSchema.KIND_PLUGIN then
			kind = HubSchema.KIND_SCRIPT
		else
			kind = HubSchema.KIND_PLUGIN
		end
	end
	if kind ~= HubSchema.KIND_PLUGIN and kind ~= HubSchema.KIND_SCRIPT and kind ~= HubSchema.KIND_UICONFIG then
		return nil, "Kind must be 'plugin', 'script' or 'uiconfig'"
	end

	local rawName = raw.Name or raw.Title
	if type(rawName) ~= "string" or trim(rawName) == "" then
		return nil, "Name is required"
	end
	local name = trim(rawName)
	if #name > 120 then
		return nil, "Name is too long"
	end

	local id = normalizeId(raw.Id, kind, name)
	if id == "" then
		return nil, "Id could not be normalized"
	end

	local code = raw.Code
	if code ~= nil and type(code) ~= "string" then
		return nil, "Code must be a string"
	end
	local codeUrl = raw.CodeUrl or raw.DownloadUrl
	if codeUrl ~= nil then
		if type(codeUrl) ~= "string" then
			return nil, "CodeUrl must be a string"
		end
		codeUrl = trim(codeUrl)
		if codeUrl ~= "" and not codeUrl:match("^https?://") then
			return nil, "CodeUrl must be an http(s) URL"
		end
		if codeUrl == "" then
			codeUrl = nil
		end
	end
	if kind == HubSchema.KIND_SCRIPT and (not code or code == "") and not codeUrl then
		return nil, "Script requires Code or CodeUrl"
	end

	local checksumRaw = raw.Checksum or raw.SHA256 or raw.Hash
	local checksum = nil
	if type(checksumRaw) == "string" and trim(checksumRaw) ~= "" then
		checksum = normalizeCheckHex(checksumRaw)
		if #checksum ~= 64 or not checksum:match("^[0-9a-f]+$") then
			return nil, "Checksum must be a SHA-256 hex digest"
		end
	end
	local codeHash = nil
	if type(code) == "string" and code ~= "" then
		codeHash = HubSchema.Sha256(code)
	end
	if checksum and codeHash and checksum ~= codeHash then
		return nil, "Checksum mismatch"
	end
	if kind ~= HubSchema.KIND_SCRIPT then
		code = nil
		codeUrl = nil
		codeHash = nil
		checksum = nil
	end

	local minApp = raw.MinAppVersion
	if minApp ~= nil and trim(tostring(minApp)) ~= "" then
		if not HubSchema.IsValidVersion(minApp) then
			return nil, "MinAppVersion is not a valid version"
		end
		minApp = HubSchema.NormalizeVersion(minApp)
	else
		minApp = nil
	end

	local gameIds, gameErr = normalizeGameIds(raw.GameIds or raw.Games or raw.Game)
	if not gameIds then
		return nil, gameErr
	end

	local config = {}
	if kind == HubSchema.KIND_PLUGIN then
		config = normalizeConfig(raw.Config or raw.DefaultConfig or raw.Data)
		if config == nil then
			return nil, "Config must be a JSON object"
		end
	elseif kind == HubSchema.KIND_UICONFIG then
		local rawConfig = raw.Config or raw.DefaultConfig or raw.Data or raw.UIConfig or raw.UISettings or raw.UI
		if rawConfig == nil then
			return nil, "UIConfig Config has no valid UI settings"
		end
		local normalized, configErr = HubSchema.NormalizeUIConfigConfig(rawConfig)
		if not normalized then
			return nil, configErr
		end
		config = normalized
	end

	local image =
		normalizeImageAsset(raw.Image or raw.ImageId or raw.Banner or raw.BannerImage or raw.Thumbnail or raw.Cover)
	if not image then
		image = HubSchema.DefaultImageForGame(gameIds)
	end

	local aliases = normalizeStringList(raw.Aliases or raw.OldNames or raw.RenamedFrom, nil, 16)
	for index, alias in ipairs(aliases) do
		aliases[index] = string.lower(alias):gsub("%s+", "-")
	end
	local supersedes = normalizeStringList(raw.Supersedes, nil, 16)
	for index, oldId in ipairs(supersedes) do
		supersedes[index] = string.lower(oldId):gsub("%s+", "-")
	end

	local dependencies = normalizeStringList(raw.Dependencies or raw.Depends, nil, 32)
	for index, dep in ipairs(dependencies) do
		dependencies[index] = string.lower(dep)
	end

	local addedAt = parseTimestamp(raw.AddedAt or raw.CreatedAt or raw.PublishedAt or raw.Published)
	local updatedAt = parseTimestamp(raw.UpdatedAt or raw.Updated or raw.ModifiedAt)
	if updatedAt == 0 then
		updatedAt = addedAt
	end
	if addedAt == 0 then
		addedAt = updatedAt
	end

	local def = {
		SchemaVersion = HubSchema.SCHEMA_VERSION,
		Id = id,
		Name = name,
		Kind = kind,
		Description = HubSchema.CleanText(raw.Description or raw.Desc or ""),
		Author = HubSchema.CleanText(raw.Author or raw.Creator or "", 80),
		AuthorSubtitle = HubSchema.CleanText(
			raw.AuthorSubtitle or raw.AuthorTag or raw.AuthorTitle or "",
			HubSchema.MAX_AUTHOR_SUBTITLE_LENGTH
		),
		Verified = raw.Verified == true,
		Image = image,
		Icon = type(raw.Icon) == "string" and trim(raw.Icon) or "",
		Version = HubSchema.NormalizeVersion(raw.Version),
		Category = HubSchema.CleanText(raw.Category or raw.Group or "", 48),
		Tags = normalizeTags(raw.Tags),
		GameIds = gameIds,
		Universal = #gameIds == 0 or raw.Universal == true,
		AddedAt = addedAt,
		UpdatedAt = updatedAt,
		Dependencies = dependencies,
		MinAppVersion = minApp,
		Changelog = normalizeChangelog(raw.Changelog or raw.Changes),
		Checksum = checksum,
		Code = code,
		CodeUrl = codeUrl,
		CodeHash = codeHash,
		CodeBytes = code and #code or 0,
		Source = type(raw.Source) == "string" and trim(raw.Source) or nil,
		Aliases = aliases,
		Supersedes = supersedes,
		Config = config or {},
		RequiresConsent = kind == HubSchema.KIND_SCRIPT,
		DuplicateName = false,
	}
	return def
end

function HubSchema.NormalizeList(rawEntries, opts)
	opts = opts or {}
	local issues = {}
	local defs = {}
	if type(rawEntries) ~= "table" then
		issues[#issues + 1] = { code = "invalid-list", message = "Catalog entries must be a list" }
		return defs, issues
	end

	for index, raw in ipairs(rawEntries) do
		local def, err = HubSchema.NormalizeDef(raw, opts.DefaultKind, opts)
		if not def then
			issues[#issues + 1] = {
				code = "invalid-def",
				index = index,
				message = "Entry " .. tostring(index) .. ": " .. tostring(err),
			}
		else
			if type(opts.SourceId) == "string" and opts.SourceId ~= "" then
				def.Source = opts.SourceId
			end
			defs[#defs + 1] = def
		end
	end

	-- Deduplicate stable IDs: newest UpdatedAt, then highest version, then later entry.
	local byId = {}
	for _, def in ipairs(defs) do
		local existing = byId[def.Id]
		if not existing then
			byId[def.Id] = def
		else
			local winner, loser = existing, def
			if def.UpdatedAt > existing.UpdatedAt then
				winner, loser = def, existing
			elseif def.UpdatedAt == existing.UpdatedAt then
				local cmp = HubSchema.CompareVersions(def.Version, existing.Version)
				if cmp >= 0 then
					winner, loser = def, existing
				end
			end
			if winner.Name ~= loser.Name then
				local aliasKey = string.lower(loser.Name):gsub("%s+", "-")
				local exists = false
				for _, alias in ipairs(winner.Aliases) do
					if alias == aliasKey or alias == loser.Id then
						exists = true
						break
					end
				end
				if not exists and aliasKey ~= "" then
					table.insert(winner.Aliases, aliasKey)
				end
				if loser.Id ~= winner.Id then
					table.insert(winner.Aliases, loser.Id)
				end
			end
			byId[def.Id] = winner
			issues[#issues + 1] = {
				code = "duplicate-id",
				message = "Duplicate id '" .. def.Id .. "' replaced by " .. winner.Name,
			}
		end
	end

	local unique = {}
	local order = {}
	for _, def in ipairs(defs) do
		if byId[def.Id] == def then
			unique[#unique + 1] = def
			order[#order + 1] = def.Id
		end
	end

	-- Supersedes removes older entries and turns their names/IDs into aliases.
	local removed = {}
	for _, def in ipairs(unique) do
		for _, oldId in ipairs(def.Supersedes) do
			if oldId ~= def.Id and byId[oldId] then
				removed[oldId] = true
				local aliasKey = string.lower(byId[oldId].Name):gsub("%s+", "-")
				local has = false
				for _, alias in ipairs(def.Aliases) do
					if alias == oldId or alias == aliasKey then
						has = true
						break
					end
				end
				if not has then
					table.insert(def.Aliases, oldId)
					if aliasKey ~= "" then
						table.insert(def.Aliases, aliasKey)
					end
				end
			end
		end
	end

	local final = {}
	for _, def in ipairs(unique) do
		if not removed[def.Id] then
			final[#final + 1] = def
		end
	end

	-- Flag duplicate display names across distinct stable IDs.
	local nameMap = {}
	for _, def in ipairs(final) do
		local key = string.lower(def.Name)
		nameMap[key] = (nameMap[key] or 0) + 1
	end
	for _, def in ipairs(final) do
		local key = string.lower(def.Name)
		if nameMap[key] > 1 then
			def.DuplicateName = true
			issues[#issues + 1] = {
				code = "duplicate-name",
				message = "Multiple items are named '" .. def.Name .. "'; their IDs stay distinct",
			}
		end
		if #def.Dependencies > 0 then
			local selfDep = false
			for _, dep in ipairs(def.Dependencies) do
				if dep == def.Id then
					selfDep = true
					break
				end
			end
			if selfDep then
				local filtered = {}
				for _, dep in ipairs(def.Dependencies) do
					if dep ~= def.Id then
						filtered[#filtered + 1] = dep
					end
				end
				def.Dependencies = filtered
				issues[#issues + 1] = {
					code = "self-dependency",
					message = def.Name .. " listed itself as a dependency",
				}
			end
		end
	end

	return final, issues
end

function HubSchema.VerifyChecksum(def)
	if type(def) ~= "table" then
		return false, "invalid definition"
	end
	if def.Kind ~= HubSchema.KIND_SCRIPT then
		return true
	end
	local code = def.Code
	if type(code) ~= "string" or code == "" then
		return true
	end
	local computed = HubSchema.Sha256(code)
	if def.CodeHash and def.CodeHash ~= computed then
		return false, "Code changed after validation"
	end
	if def.Checksum and def.Checksum ~= computed then
		return false, "Checksum mismatch"
	end
	return true
end

function HubSchema.GameAllowed(def, gameId)
	if not def then
		return false
	end
	if def.Universal == true or #(def.GameIds or {}) == 0 then
		return true
	end
	if gameId == nil then
		return false
	end
	local target = tostring(gameId)
	for _, id in ipairs(def.GameIds) do
		if tostring(id) == target then
			return true
		end
	end
	return false
end

function HubSchema.ScopeOf(def, ctx)
	if not def then
		return "other"
	end
	if def.Universal or #(def.GameIds or {}) == 0 then
		return "universal"
	end
	local gameId = ctx and ctx.GameId
	if gameId == nil then
		return "other"
	end
	return if HubSchema.GameAllowed(def, gameId) then "current" else "other"
end

function HubSchema.IsCompatible(def, ctx)
	ctx = ctx or {}
	if type(def) ~= "table" then
		return false, "Invalid definition"
	end
	if def.MinAppVersion then
		local appVersion = ctx.AppVersion
		if not appVersion or appVersion == "" then
			return false, "Requires Aetheris " .. tostring(def.MinAppVersion) .. " or newer"
		end
		if HubSchema.CompareVersions(appVersion, def.MinAppVersion) < 0 then
			return false, "Requires Aetheris " .. tostring(def.MinAppVersion) .. " or newer"
		end
	end
	local gameOk, gameReason = true, nil
	if not HubSchema.GameAllowed(def, ctx.GameId) then
		gameOk = false
		gameReason = "Not available for this game"
	end
	if not gameOk then
		return false, gameReason
	end
	local checksumOk, checksumReason = HubSchema.VerifyChecksum(def)
	if not checksumOk then
		return false, checksumReason
	end
	return true
end

-- Personal library shape ----------------------------------------------------

function HubSchema.NormalizeLibraryItem(id, raw)
	if type(id) ~= "string" or id == "" or type(raw) ~= "table" then
		return nil
	end
	local normalizedKind = normalizeKind(raw.Kind)
	local itemKind = HubSchema.KIND_PLUGIN
	if normalizedKind == HubSchema.KIND_SCRIPT then
		itemKind = HubSchema.KIND_SCRIPT
	elseif normalizedKind == HubSchema.KIND_UICONFIG then
		itemKind = HubSchema.KIND_UICONFIG
	end
	local item = {
		Id = string.lower(trim(id)),
		Name = HubSchema.CleanText(raw.Name, 120),
		Kind = itemKind,
		Version = HubSchema.NormalizeVersion(raw.Version),
		Saved = raw.Saved == true,
		Favorite = raw.Favorite == true,
		LastUsed = type(raw.LastUsed) == "number" and raw.LastUsed > 0 and math.floor(raw.LastUsed) or 0,
		SavedAt = type(raw.SavedAt) == "number" and raw.SavedAt > 0 and math.floor(raw.SavedAt) or 0,
		UpdatedAt = type(raw.UpdatedAt) == "number" and raw.UpdatedAt > 0 and math.floor(raw.UpdatedAt) or 0,
		Installed = raw.Installed == true,
		FileName = type(raw.FileName) == "string" and raw.FileName ~= "" and raw.FileName or nil,
		CodeHash = type(raw.CodeHash) == "string" and raw.CodeHash or nil,
		InstalledVersion = type(raw.InstalledVersion) == "string" and raw.InstalledVersion or nil,
		InstalledAt = type(raw.InstalledAt) == "number" and raw.InstalledAt > 0 and math.floor(raw.InstalledAt) or 0,
		Plugins = {},
	}
	if type(raw.Plugins) == "table" then
		for gameId, record in pairs(raw.Plugins) do
			if type(gameId) == "string" or type(gameId) == "number" then
				if type(record) == "table" then
					item.Plugins[tostring(gameId)] = {
						FileName = type(record.FileName) == "string" and record.FileName
							or (HubSchema.SafeFileName(item.Name) .. ".json"),
						Version = HubSchema.NormalizeVersion(record.Version),
						SavedAt = type(record.SavedAt) == "number" and math.floor(record.SavedAt) or 0,
						UpdatedAt = type(record.UpdatedAt) == "number" and math.floor(record.UpdatedAt) or 0,
					}
				end
			end
		end
	end
	return item
end

function HubSchema.NormalizeLibrary(raw)
	local library = {
		SchemaVersion = HubSchema.SCHEMA_VERSION,
		Items = {},
	}
	if type(raw) ~= "table" then
		return library
	end
	local source = raw.Items
	if type(source) ~= "table" then
		source = raw
	end
	for key, value in pairs(source) do
		if type(key) == "string" and type(value) == "table" and key ~= "SchemaVersion" then
			local item = HubSchema.NormalizeLibraryItem(value.Id or key, value)
			if item then
				library.Items[item.Id] = item
			end
		end
	end
	return library
end

-- Search, filter and sort ---------------------------------------------------

local function searchBlob(def)
	local parts = {
		def.Id,
		def.Name,
		def.Kind,
		def.Description or "",
		def.Author or "",
		def.AuthorSubtitle or "",
		def.Category or "",
		def.Version or "",
		def.MinAppVersion or "",
		def.Source or "",
		table.concat(def.Tags or {}, " "),
		table.concat(def.GameIds or {}, " "),
		table.concat(def.Aliases or {}, " "),
		table.concat(def.Dependencies or {}, " "),
		table.concat(def.Changelog or {}, " "),
	}
	return string.lower(table.concat(parts, "\n"))
end

function HubSchema.MatchesQuery(def, query)
	query = string.lower(trim(query or ""))
	if query == "" then
		return true
	end
	local blob = searchBlob(def)
	for token in string.gmatch(query, "%S+") do
		if not string.find(blob, token, 1, true) then
			return false
		end
	end
	return true
end

function HubSchema.FindLibraryItem(def, library)
	if not library or type(library.Items) ~= "table" or type(def) ~= "table" then
		return nil
	end
	local direct = library.Items[def.Id]
	if direct then
		return direct
	end
	for _, alias in ipairs(def.Aliases or {}) do
		local hit = library.Items[alias]
		if hit then
			return hit
		end
	end
	local lowered = string.lower(def.Name or "")
	for _, item in pairs(library.Items) do
		if type(item.Name) == "string" and string.lower(item.Name) == lowered and item.Kind == def.Kind then
			return item
		end
	end
	return nil
end

local function tagSet(def)
	local set = {}
	for _, tag in ipairs(def.Tags or {}) do
		set[string.lower(tag)] = true
	end
	return set
end

function HubSchema.MatchesState(def, state, ctx, library)
	state = state or {}
	ctx = ctx or {}
	if not HubSchema.MatchesQuery(def, state.Query or state.Search) then
		return false
	end
	local kind = state.Kind or "all"
	if kind ~= "all" and kind ~= "" and def.Kind ~= kind then
		return false
	end
	local scope = state.Scope or "all"
	if scope ~= "all" and scope ~= "" and HubSchema.ScopeOf(def, ctx) ~= scope then
		return false
	end
	local category = state.Category
	if type(category) == "string" and category ~= "" and category ~= "all" then
		if string.lower(def.Category or "") ~= string.lower(category) then
			return false
		end
	end
	if type(state.Tags) == "table" then
		local own = nil
		for key, selected in pairs(state.Tags) do
			if selected then
				local tag = key
				if type(key) == "number" then
					tag = selected
				end
				if type(tag) == "string" and tag ~= "" then
					if not own then
						own = tagSet(def)
					end
					if not own[string.lower(tag)] then
						return false
					end
				end
			end
		end
	end
	local recent = state.Recent
	if recent == "added" or recent == "updated" then
		local now = state.Now or ctx.Now or 0
		local stamp = if recent == "added" then def.AddedAt or 0 else def.UpdatedAt or 0
		if stamp <= 0 or stamp < now - HubSchema.RECENT_WINDOW then
			return false
		end
	end
	local item = HubSchema.FindLibraryItem(def, library)
	if (state.Saved or state.Bookmarked) and not (item and item.Saved) then
		return false
	end
	if state.Favorites and not (item and item.Favorite) then
		return false
	end
	if state.Verified and def.Verified ~= true then
		return false
	end
	if state.Installed or state.UpdateAvailable then
		if def.Kind == HubSchema.KIND_SCRIPT then
			return false
		end
		local install = nil
		if item and type(item.Plugins) == "table" and ctx.GameId ~= nil then
			install = item.Plugins[tostring(ctx.GameId)]
		end
		if state.Installed and not install then
			return false
		end
		if state.UpdateAvailable then
			if not install then
				return false
			end
			local installedVersion = type(install) == "table" and install.Version or "0.0.0"
			if HubSchema.CompareVersions(def.Version, installedVersion) <= 0 then
				return false
			end
		end
	end
	return true
end

local function lastUsedOf(def, library)
	local item = HubSchema.FindLibraryItem(def, library)
	return item and item.LastUsed or 0
end

local function favoriteOf(def, library)
	local item = HubSchema.FindLibraryItem(def, library)
	return item and item.Favorite == true or false
end

local function compareName(a, b)
	local an, bn = string.lower(a.Name or ""), string.lower(b.Name or "")
	if an ~= bn then
		return an < bn
	end
	return (a.Id or "") < (b.Id or "")
end

local sorters = {
	recentAdded = function(a, b, _, _library)
		local at, bt = a.AddedAt or 0, b.AddedAt or 0
		if at ~= bt then
			return at > bt
		end
		local au, bu = a.UpdatedAt or 0, b.UpdatedAt or 0
		if au ~= bu then
			return au > bu
		end
		return compareName(a, b)
	end,
	recentUpdated = function(a, b, _, _library)
		local at, bt = a.UpdatedAt or 0, b.UpdatedAt or 0
		if at ~= bt then
			return at > bt
		end
		local aa, ba = a.AddedAt or 0, b.AddedAt or 0
		if aa ~= ba then
			return aa > ba
		end
		return compareName(a, b)
	end,
	alphabetical = function(a, b)
		return compareName(a, b)
	end,
	recentlyUsed = function(a, b, _, library)
		local al, bl = lastUsedOf(a, library), lastUsedOf(b, library)
		if al ~= bl then
			return al > bl
		end
		return compareName(a, b)
	end,
	favorites = function(a, b, _, library)
		local af, bf = favoriteOf(a, library), favoriteOf(b, library)
		if af ~= bf then
			return af
		end
		return compareName(a, b)
	end,
}

HubSchema.Sorters = {
	{ value = "recentAdded", label = "Recently added" },
	{ value = "recentUpdated", label = "Recently updated" },
	{ value = "alphabetical", label = "Alphabetical" },
	{ value = "recentlyUsed", label = "Recently used" },
	{ value = "favorites", label = "Favorites first" },
}

function HubSchema.FilterSort(defs, state, ctx, library)
	state = state or {}
	local matched = {}
	for _, def in ipairs(defs or {}) do
		if HubSchema.MatchesState(def, state, ctx, library) then
			matched[#matched + 1] = def
		end
	end
	local key = state.Sort or "recentAdded"
	local sorter = sorters[key] or sorters.recentAdded
	table.sort(matched, function(a, b)
		return sorter(a, b, state, library)
	end)
	return matched
end

function HubSchema.CollectFacets(defs)
	local categories = {}
	local categorySeen = {}
	local tags = {}
	local tagSeen = {}
	for _, def in ipairs(defs or {}) do
		local category = def.Category or ""
		if category ~= "" then
			local key = string.lower(category)
			if not categorySeen[key] then
				categorySeen[key] = category
				categories[#categories + 1] = category
			end
		end
		for _, tag in ipairs(def.Tags or {}) do
			local key = string.lower(tag)
			if not tagSeen[key] then
				tagSeen[key] = tag
				tags[#tags + 1] = tag
			end
		end
	end
	table.sort(categories, function(a, b)
		return string.lower(a) < string.lower(b)
	end)
	table.sort(tags, function(a, b)
		return string.lower(a) < string.lower(b)
	end)
	return categories, tags
end

function HubSchema.ResolveAlias(defs, id)
	if type(id) ~= "string" or id == "" then
		return nil
	end
	local target = string.lower(trim(id))
	for _, def in ipairs(defs or {}) do
		if def.Id == target then
			return def
		end
	end
	for _, def in ipairs(defs or {}) do
		for _, alias in ipairs(def.Aliases or {}) do
			if alias == target then
				return def
			end
		end
	end
	return nil
end

return HubSchema
