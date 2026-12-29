-- Pure Lune tests for the Aetheris Plugins & Scripts Hub modules.
local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")

local HubSchema = require("../src/Hub/HubSchema")
local HubStore = require("../src/Hub/HubStore")
local HubCatalog = require("../src/Hub/HubCatalog")
local HubRunner = require("../src/Hub/HubRunner")
local IconProvider = require("../src/Utils/IconProvider")
local SearchStore = require("../src/Core/SearchStore")
local SearchResults = require("../src/Core/SearchResults")
local PremiumMode = require("../src/Core/PremiumMode")
local Authorization = require("../src/Core/Authorization")

local passed, failed = 0, 0
local failures = {}

local function test(name, fn)
	local ok, err = pcall(fn)
	if ok then
		passed += 1
	else
		failed += 1
		table.insert(failures, name .. ": " .. tostring(err))
		print("FAIL " .. name .. " -> " .. tostring(err))
	end
end

local function check(cond, message)
	if not cond then
		error(message or "check failed", 2)
	end
end

local function eq(actual, expected, message)
	if actual ~= expected then
		error((message or "eq failed") .. " (expected " .. tostring(expected) .. ", got " .. tostring(actual) .. ")", 2)
	end
end

local Json = {
	encode = function(value)
		return serde.encode("json", value)
	end,
	decode = function(text)
		return serde.decode("json", text)
	end,
}

local function makeFs()
	local files = {}
	local folders = {}
	local fs = {}
	fs.failWrite = false
	fs.failRead = false
	fs.renameWorks = true
	fs.exists = function(path)
		return files[path] ~= nil or folders[path] == true
	end
	fs.isFolder = function(path)
		return folders[path] == true
	end
	fs.read = function(path)
		if fs.failRead then
			error("permission denied")
		end
		if files[path] == nil then
			error("missing file")
		end
		return files[path]
	end
	fs.write = function(path, content)
		if fs.failWrite then
			error("permission denied")
		end
		files[path] = content
		return true
	end
	fs.makeFolder = function(path)
		folders[path] = true
		return true
	end
	fs.remove = function(path)
		if files[path] == nil and folders[path] == nil then
			return false
		end
		files[path] = nil
		folders[path] = nil
		return true
	end
	fs.rename = function(from, to)
		if not fs.renameWorks or files[from] == nil then
			return false
		end
		files[to] = files[from]
		files[from] = nil
		return true
	end
	fs.list = function(folder)
		local out = {}
		local prefix = folder .. "/"
		for path in pairs(files) do
			if string.sub(path, 1, #prefix) == prefix then
				local rest = string.sub(path, #prefix + 1)
				if not rest:find("/") then
					out[#out + 1] = path
				end
			end
		end
		table.sort(out)
		return out
	end
	fs._files = files
	return fs
end

local function newStore(overrides)
	local store = HubStore.new({
		Root = "aetheris",
		Fs = makeFs(),
		Json = Json,
		Now = function()
			return 1000
		end,
		AppVersion = "1.16.0",
	})
	if overrides then
		for key, value in pairs(overrides) do
			store[key] = value
		end
	end
	return store
end

-- Schema tests --------------------------------------------------------------

test("sha256 known vectors", function()
	eq(HubSchema.Sha256("abc"), "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
	eq(HubSchema.Sha256(""), "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855")
	eq(#HubSchema.Sha256("aetheris"), 64)
end)

test("safe filenames never traverse", function()
	local name = HubSchema.SafeFileName("../../Evil\\Name:?.lua")
	check(not name:find("%.%."), "traversal survived: " .. name)
	check(not name:find("[/\\:]"), "separator survived: " .. name)
	eq(HubSchema.SafeFileName("   "), "unnamed")
	check(#HubSchema.SafeFileName(string.rep("a", 300)) <= 64, "length cap failed")
end)

test("normalize def legacy fields and defaults", function()
	local def, err = HubSchema.NormalizeDef({
		Title = "Auto Farm Helper",
		Desc = "Farms things",
		Game = 123,
		Updated = 500,
		Category = "Farming",
		Tags = { "Farm", "farm", " Auto " },
		Author = "Saint",
		Version = "1.2.3",
		Changelog = { "First", "", "Second" },
	})
	check(def, err)
	eq(def.Id, "plugin:auto-farm-helper")
	eq(def.Kind, "plugin")
	eq(def.Description, "Farms things")
	eq(def.GameIds[1], "123")
	eq(#def.Tags, 2)
	eq(def.Category, "Farming")
	eq(def.UpdatedAt, 500)
	eq(def.AddedAt, 500)
	eq(#def.Changelog, 2)
end)

test("normalize card fields, default image and metadata", function()
	local base, err = HubSchema.NormalizeDef({ Name = "Card Defaults", Kind = "plugin" })
	check(base, err)
	eq(base.Image, HubSchema.DEFAULT_IMAGE)
	eq(base.Image, "rbxassetid://129285684257756")
	eq(base.Views, nil)
	eq(base.Likes, nil)
	eq(base.Runs, nil)
	eq(base.Verified, false)
	eq(base.AuthorSubtitle, "")

	local numeric = HubSchema.NormalizeDef({ Name = "Numeric Image", Kind = "plugin", Image = 987654321 })
	eq(numeric.Image, "rbxassetid://987654321")
	local numericText = HubSchema.NormalizeDef({ Name = "Numeric Text", Kind = "plugin", Image = " 123456 " })
	eq(numericText.Image, "rbxassetid://123456")
	for _, image in ipairs({
		"rbxassetid://4444",
		"rbxasset://textures/foo.png",
		"rbxthumb://type=Asset&id=1&w=150&h=150",
	}) do
		local def =
			HubSchema.NormalizeDef({ Name = "Explicit", Id = "plugin:explicit", Kind = "plugin", Image = image })
		eq(def.Image, image)
	end
	for _, invalid in ipairs({ "", "nope", "rbxassetid://abc", "https://example.com/a.png", -5, 0, 12.5 }) do
		local def =
			HubSchema.NormalizeDef({ Name = "Invalid", Id = "plugin:invalid", Kind = "plugin", Image = invalid })
		eq(def.Image, HubSchema.DEFAULT_IMAGE, "invalid image should fall back: " .. tostring(invalid))
	end
	eq(
		HubSchema.NormalizeDef({ Name = "Banner", Id = "plugin:b", Kind = "plugin", Banner = 42 }).Image,
		"rbxassetid://42"
	)
	eq(
		HubSchema.NormalizeDef({ Name = "Thumb", Id = "plugin:t", Kind = "plugin", Thumbnail = "rbxassetid://7" }).Image,
		"rbxassetid://7"
	)
	eq(
		HubSchema.NormalizeDef({ Name = "Cover", Id = "plugin:c", Kind = "plugin", Cover = 99 }).Image,
		"rbxassetid://99"
	)

	local def = HubSchema.NormalizeDef({
		Name = "Metadata",
		Kind = "plugin",
		Verified = true,
		AuthorSubtitle = "  Verified creator  ",
		Views = 1234,
		Likes = "5.3M",
		Runs = "780,500",
		UpdatedAt = 100,
	})
	check(def)
	eq(def.Views, nil)
	eq(def.Likes, nil)
	eq(def.Runs, nil)
	eq(def.Verified, true)
	eq(def.AuthorSubtitle, "Verified creator")
	check(HubSchema.MatchesQuery(def, "creator"), "search should cover AuthorSubtitle")

	local aliases = HubSchema.NormalizeDef({
		Name = "Aliases",
		Id = "plugin:aliases",
		Kind = "plugin",
		ViewCount = 10,
		LikeCount = "20",
		RunCount = 30,
		AuthorTag = "Tagged",
		Verified = "yes",
	})
	eq(aliases.Views, nil)
	eq(aliases.Likes, nil)
	eq(aliases.Runs, nil)
	eq(aliases.AuthorSubtitle, "Tagged")
	eq(aliases.Verified, false)
	local subtitle = HubSchema.NormalizeDef({
		Name = "Subtitle",
		Id = "plugin:subtitle",
		Kind = "plugin",
		AuthorSubtitle = string.rep("a", 80),
	})
	eq(#subtitle.AuthorSubtitle, HubSchema.MAX_AUTHOR_SUBTITLE_LENGTH)
end)

test("plugin settings normalize UI and pass through config", function()
	local raw = {
		UI = {
			Theme = "  Obsidian ",
			UIScale = 2.5,
			Font = "Gotham",
			CompactMode = "Always",
			PillPosition = "left",
			MinimizeKey = "m",
			Volume = -1,
			AuroraTransparency = 2,
			WallpaperTransparency = 0.5,
			SpinsEnabled = false,
			ConfirmClose = "yes",
			AutoRefreshPlugins = false,
			MaskDisplayName = true,
			AutoSaveConfigs = true,
			AutoLoadConfig = false,
			WindowWallpaperEnabled = true,
			ContentWallpaperEnabled = false,
			AuroraEnabled = false,
			UnknownKey = "drop",
		},
		Spots = { { Name = "Spot A", CFrame = { 1, 2, 3 } } },
		Extra = { Nested = { 1, 2 } },
	}
	local out = HubSchema.NormalizePluginSettings(raw)
	eq(out.UI.Theme, "Obsidian")
	eq(out.UI.UIScale, 1.25)
	eq(out.UI.Font, "Gotham")
	eq(out.UI.CompactMode, "always")
	eq(out.UI.PillPosition, "left")
	eq(out.UI.MinimizeKey, "M")
	eq(out.UI.Volume, 0)
	eq(out.UI.AuroraTransparency, 0.95)
	eq(out.UI.WallpaperTransparency, 0.5)
	eq(out.UI.SpinsEnabled, false)
	eq(out.UI.ConfirmClose, nil)
	eq(out.UI.AutoRefreshPlugins, false)
	eq(out.UI.MaskDisplayName, true)
	eq(out.UI.AutoSaveConfigs, true)
	eq(out.UI.AutoLoadConfig, false)
	eq(out.UI.WindowWallpaperEnabled, true)
	eq(out.UI.ContentWallpaperEnabled, false)
	eq(out.UI.AuroraEnabled, false)
	eq(out.UI.UnknownKey, nil)
	eq(out.UI.UISettings, nil)
	eq(out.Spots[1].Name, "Spot A")
	eq(out.Extra.Nested[2], 2)
	-- Passed-through values must be cloned, not aliased to the input.
	out.Spots[1].Name = "Changed"
	out.Extra.Nested[1] = 99
	eq(raw.Spots[1].Name, "Spot A")
	eq(raw.Extra.Nested[1], 1)
end)

test("plugin settings validate invalid values and Config.Spots", function()
	local out = HubSchema.NormalizePluginSettings({
		UISettings = {
			Theme = "   ",
			UIScale = "big",
			CompactMode = "sometimes",
			PillPosition = "diagonal",
			MinimizeKey = string.rep("k", 40),
			Volume = math.huge,
			AuroraTransparency = "cold",
			SpinsEnabled = 1,
			AutoRefreshPlugins = "always",
		},
		Config = { Spots = { { Name = "Nested" } } },
	})
	eq(out.UI, nil)
	eq(out.Spots[1].Name, "Nested")
	eq(out.UISettings, nil)

	local clamped = HubSchema.NormalizePluginSettings({ Ui = { UIScale = 0.1, AuroraTransparency = 0.01 } })
	eq(clamped.UI.UIScale, 0.8)
	eq(clamped.UI.AuroraTransparency, 0.1)
	eq(clamped.Ui, nil)

	local empty = HubSchema.NormalizePluginSettings("nope")
	eq(next(empty), nil)
	local cyclic = {}
	cyclic.Self = cyclic
	cyclic.Name = "cycle"
	local cleaned = HubSchema.NormalizePluginSettings(cyclic)
	eq(cleaned.Name, "cycle")
	check(cleaned.Self ~= cyclic, "cyclic input must be copied")
	eq(cleaned.Self.Name, "cycle")
	eq(cleaned.Self.Self, nil)
	eq(
		HubSchema.NormalizePluginSettings({
			UI = { UIScale = 1 },
			Spots = { "kept" },
			Config = { Spots = { "ignored" } },
		}).Spots[1],
		"kept",
		"top-level Spots should win over Config.Spots"
	)
end)

test("normalize rejects invalid definitions", function()
	local invalid = {
		{ "not a table" },
		{ { Kind = "plugin" } },
		{ { Name = "  " } },
		{ { Name = "Script", Kind = "script" } },
		{ { Name = "Script", Kind = "script", Code = "print(1)", Checksum = string.rep("0", 64) } },
		{ { Name = "Plugin", Kind = "plugin", GameIds = {}, MinAppVersion = "nope" } },
		{ { Name = "Plugin", Kind = "plugin", GameIds = { true } } },
	}
	for index, args in ipairs(invalid) do
		local def = HubSchema.NormalizeDef(table.unpack(args))
		check(def == nil, "case " .. index .. " should fail")
	end
end)

test("script normalization validates checksum and code requirement", function()
	local code = "return 42"
	local sum = HubSchema.Sha256(code)
	local okDef, err = HubSchema.NormalizeDef({
		Name = "Hello",
		Kind = "script",
		Code = code,
		Checksum = sum,
		MinAppVersion = "1.16.0",
		GameIds = { 42 },
	})
	check(okDef, err)
	eq(okDef.Id, "script:hello")
	eq(okDef.CodeHash, sum)
	eq(okDef.RequiresConsent, true)
	local bad, badErr = HubSchema.NormalizeDef({
		Name = "Hello",
		Kind = "script",
		Code = code,
		Checksum = string.rep("f", 64),
	})
	check(not bad)
	check(tostring(badErr):find("mismatch"), "expected mismatch: " .. tostring(badErr))
end)

test("normalize list dedupes ids, aliases, duplicate names and supersedes", function()
	local defs, issues = HubSchema.NormalizeList({
		{ Name = "Farm", Id = "Old", Version = "1.0.0", UpdatedAt = 10, Kind = "plugin" },
		{ Name = "Farm+", Id = "Old", Version = "2.0.0", UpdatedAt = 20, Kind = "plugin" },
		{ Name = "Farm+", Id = "Other", Version = "1.0.0", UpdatedAt = 30, Kind = "plugin" },
		{ Name = "Replacement", Id = "New", Supersedes = { "Other" }, Kind = "plugin" },
	})
	local byId = {}
	for _, def in ipairs(defs) do
		byId[def.Id] = def
	end
	check(byId["old"], "old should exist")
	eq(byId["old"].Version, "2.0.0")
	check(byId["new"], "new should exist")
	check(byId["other"] == nil, "superseded id should be removed")
	local codes = {}
	for _, issue in ipairs(issues) do
		codes[#codes + 1] = issue.code
	end
	check(#codes > 0, "expected issues")
end)

test("normalize flags duplicate names", function()
	local defs, issues = HubSchema.NormalizeList({
		{ Name = "Same Name", Id = "plugin:a", Kind = "plugin" },
		{ Name = "Same Name", Id = "plugin:b", Kind = "plugin" },
	})
	eq(#defs, 2)
	check(defs[1].DuplicateName and defs[2].DuplicateName, "both should be flagged")
	local found = false
	for _, issue in ipairs(issues) do
		if issue.code == "duplicate-name" then
			found = true
		end
	end
	check(found, "duplicate-name issue missing")
end)

test("versions", function()
	check(HubSchema.IsValidVersion("1.2.3"))
	check(not HubSchema.IsValidVersion("nope"))
	check(not HubSchema.IsValidVersion(""))
	check(HubSchema.IsValidVersion("1.2"))
	check(HubSchema.CompareVersions("1.10.0", "1.2.9") > 0, "numeric compare failed")
	check(HubSchema.CompareVersions("1.2.3", "1.2.3") == 0, "equal compare failed")
	check(HubSchema.CompareVersions("2.0.0", "10.0.0") < 0, "less compare failed")
end)

test("compatibility checks game, version and checksum", function()
	local script = HubSchema.NormalizeDef({
		Name = "Run",
		Kind = "script",
		Code = "print(1)",
		GameIds = { 10 },
		MinAppVersion = "1.16.0",
	})
	local ok, reason = HubSchema.IsCompatible(script, { GameId = 10, AppVersion = "1.16.0" })
	check(ok, reason)
	ok, reason = HubSchema.IsCompatible(script, { GameId = 10, AppVersion = "1.15.9" })
	check(not ok and tostring(reason):find("Requires"), "expected version failure: " .. tostring(reason))
	ok = HubSchema.IsCompatible(script, { GameId = 11, AppVersion = "1.16.0" })
	check(not ok, "expected game failure")
	script.Code = "print(2)"
	ok = HubSchema.IsCompatible(script, { GameId = 10, AppVersion = "1.16.0" })
	check(not ok, "expected checksum failure")
end)

test("search filters and sorters", function()
	local defs = HubSchema.NormalizeList({
		{
			Name = "Alpha",
			Id = "plugin:alpha",
			Kind = "plugin",
			Category = "Farming",
			Tags = { "auto" },
			GameIds = { 1 },
			AddedAt = 100,
			UpdatedAt = 200,
			Description = "secret keyword",
		},
		{
			Name = "Beta",
			Id = "script:beta",
			Kind = "script",
			Code = "print(1)",
			Category = "Tools",
			Tags = { "utility" },
			UpdatedAt = 300,
			AddedAt = 300,
		},
		{ Name = "Gamma", Id = "plugin:gamma", Kind = "plugin", Category = "Tools", GameIds = { 2 } },
	})
	local library = {
		Items = {
			["plugin:alpha"] = { Saved = true, Favorite = true, LastUsed = 50 },
			["script:beta"] = { Saved = true, Favorite = false, LastUsed = 500 },
		},
	}
	local ctx = { GameId = 1, AppVersion = "1.16.0", Now = 400 }
	local hits = HubSchema.FilterSort(defs, { Query = "secret keyword" }, ctx, library)
	eq(#hits, 1)
	eq(hits[1].Id, "plugin:alpha")
	hits = HubSchema.FilterSort(defs, { Query = "auto farm" }, ctx, library)
	eq(#hits, 1)
	hits = HubSchema.FilterSort(defs, { Kind = "script" }, ctx, library)
	eq(#hits, 1)
	eq(hits[1].Id, "script:beta")
	hits = HubSchema.FilterSort(defs, { Scope = "current" }, ctx, library)
	eq(#hits, 1)
	eq(hits[1].Id, "plugin:alpha")
	hits = HubSchema.FilterSort(defs, { Category = "Tools" }, ctx, library)
	eq(#hits, 2)
	hits = HubSchema.FilterSort(defs, { Tags = { "utility" } }, ctx, library)
	eq(#hits, 1)
	hits = HubSchema.FilterSort(defs, { Saved = true }, ctx, library)
	eq(#hits, 2)
	hits = HubSchema.FilterSort(defs, { Favorites = true }, ctx, library)
	eq(#hits, 1)
	hits = HubSchema.FilterSort(defs, { Sort = "alphabetical" }, ctx, library)
	eq(hits[1].Name, "Alpha")
	hits = HubSchema.FilterSort(defs, { Sort = "recentUpdated" }, ctx, library)
	eq(hits[1].Name, "Beta")
	hits = HubSchema.FilterSort(defs, { Sort = "recentlyUsed" }, ctx, library)
	eq(hits[1].Name, "Beta")
	local categories, tags = HubSchema.CollectFacets(defs)
	eq(#categories, 2)
	eq(#tags, 2)
	eq(HubSchema.ResolveAlias({ { Id = "new", Aliases = { "old", "legacy" } } }, "old").Id, "new")
end)

test("uiconfig kind aliases and config normalization", function()
	for _, kind in ipairs({ "uiconfig", "UIConfig", "ui-config", "UI Config", "ui_configs", "UiConfigs" }) do
		local def, err = HubSchema.NormalizeDef({
			Name = "UI " .. kind,
			Kind = kind,
			Config = { Theme = " Obsidian ", UIScale = 5, MinimizeKey = "m" },
		})
		check(def, err)
		eq(def.Kind, HubSchema.KIND_UICONFIG)
		eq(def.Config.UI.Theme, "Obsidian")
		eq(def.Config.UI.UIScale, 1.25)
		eq(def.Config.UI.MinimizeKey, "M")
		eq(def.RequiresConsent, false)
	end
	local bad, badErr = HubSchema.NormalizeDef({ Name = "Bad", Kind = "dropdown", Config = {} })
	check(bad == nil)
	eq(badErr, "Kind must be 'plugin', 'script' or 'uiconfig'")
	local noCfg, noCfgErr = HubSchema.NormalizeDef({ Name = "No Cfg", Kind = "uiconfig" })
	check(noCfg == nil)
	eq(noCfgErr, "UIConfig Config has no valid UI settings")
	local invalidCfg, invalidErr =
		HubSchema.NormalizeDef({ Name = "Bad Cfg", Kind = "uiconfig", Config = { Theme = 5 } })
	check(invalidCfg == nil)
	eq(invalidErr, "UIConfig Config has no valid UI settings")

	local wrapped = HubSchema.NormalizeUIConfigConfig({ UI = { Theme = " Midnight " } })
	check(wrapped)
	eq(wrapped.UI.Theme, "Midnight")
	eq(wrapped.UI.UI, nil)
	local aliasWrapped = HubSchema.NormalizeUIConfigConfig({ UISettings = { CompactMode = "Always" } })
	eq(aliasWrapped.UI.CompactMode, "always")
	local camel = HubSchema.NormalizeUIConfigConfig({ Ui = { PillPosition = "LEFT" } })
	eq(camel.UI.PillPosition, "left")
	local direct = HubSchema.NormalizeUIConfigConfig({ SpinsEnabled = false, Unknown = true })
	eq(direct.UI.SpinsEnabled, false)
	eq(direct.UI.Unknown, nil)
	local notTable, notTableErr = HubSchema.NormalizeUIConfigConfig("nope")
	check(notTable == nil)
	eq(notTableErr, "UIConfig Config must be a JSON object")
	local empty, emptyErr = HubSchema.NormalizeUIConfigConfig({})
	check(empty == nil)
	eq(emptyErr, "UIConfig Config has no valid UI settings")

	local topLevel = HubSchema.NormalizeDef({
		Name = "Top Level UI",
		Kind = "uiconfig",
		UI = { AuroraEnabled = false, UIScale = 0.8 },
	})
	check(topLevel)
	eq(topLevel.Config.UI.AuroraEnabled, false)
	eq(topLevel.Config.UI.UIScale, 0.8)
end)

test("uiconfig keeps ConfigManager dotted keys and _theme", function()
	local raw = {
		_theme = "Carmine",
		["Interface.UI Scale"] = 100,
		["Interface.Font"] = "rbxassetid://12187365364",
		["Interface.Extra Toggle"] = true,
		["Interface.Auto Mask"] = true,
		["Interface.Top activity bar"] = true,
		["Compact Mode.RadioButtonGroup"] = "Auto",
		["Behaviour.Spinning Animations"] = true,
		["Behaviour.Confirm On Close"] = true,
		["Behaviour.Minimize UI"] = "RightControl",
		["Visuals.Aurora Background"] = true,
		["Visuals.Aurora Transparency"] = 94,
		["Visuals.RadioButtonGroup"] = "Off",
		["Visuals.Wallpaper Transparency"] = 96,
		["Visuals.UI Volume"] = 100,
		["Minimize Pill.RadioButtonGroup"] = "Right",
	}
	local normalized, err = HubSchema.NormalizeUIConfigConfig(raw)
	check(normalized, err)
	eq(normalized._theme, "Carmine")
	eq(normalized["Interface.UI Scale"], 100)
	eq(normalized["Interface.Auto Mask"], true)
	eq(normalized["Visuals.Aurora Transparency"], 94)
	eq(normalized["Minimize Pill.RadioButtonGroup"], "Right")
	eq(normalized.UI, nil)

	local mixed = HubSchema.NormalizeUIConfigConfig({
		UI = { Theme = "Midnight", UIScale = 1.1 },
		_theme = "Carmine",
		["Interface.Extra Toggle"] = true,
	})
	check(mixed)
	eq(mixed._theme, "Carmine")
	eq(mixed["Interface.Extra Toggle"], true)
	eq(mixed.UI.Theme, "Midnight")
	eq(mixed.UI.UIScale, 1.1)

	local def = HubSchema.NormalizeDef({
		Name = "Kajiri UI Config",
		Kind = "plugin",
		GameIds = { 914010731 },
		Config = raw,
	})
	check(def)
	eq(def.Config._theme, "Carmine")
	eq(def.Config["Interface.UI Scale"], 100)
	local settings = HubSchema.NormalizePluginSettings(def.Config)
	eq(settings._theme, "Carmine")
	eq(settings["Interface.Top activity bar"], true)
	eq(settings.UI, nil)
	local mixedSettings = HubSchema.NormalizePluginSettings(mixed)
	eq(mixedSettings._theme, "Carmine")
	eq(mixedSettings["Interface.Extra Toggle"], true)
	eq(mixedSettings.UI.Theme, "Midnight")

	local bad, badErr = HubSchema.NormalizeUIConfigConfig({ ["Interface.Bad"] = function() end })
	check(bad == nil)
	eq(badErr, "UIConfig Config has no valid UI settings")
	local unknown, unknownErr = HubSchema.NormalizeUIConfigConfig({ Unknown = true })
	check(unknown == nil)
	eq(unknownErr, "UIConfig Config has no valid UI settings")
end)

test("filters for bookmarked, verified, installed and update available", function()
	local defs = HubSchema.NormalizeList({
		{
			Name = "Installed Current",
			Id = "plugin:current",
			Kind = "plugin",
			Version = "1.0.0",
			Verified = true,
			GameIds = { 5 },
		},
		{ Name = "Installed Old", Id = "plugin:old", Kind = "plugin", Version = "1.1.0", GameIds = { 5 } },
		{ Name = "Not Installed", Id = "plugin:new", Kind = "plugin", Version = "1.0.0", GameIds = { 5 } },
		{
			Name = "UI Config",
			Id = "uiconfig:compact",
			Kind = "uiconfig",
			Version = "2.0.0",
			Verified = true,
			GameIds = { 5 },
			Config = { Theme = "Obsidian" },
		},
		{ Name = "Script One", Id = "script:one", Kind = "script", Code = "return 1", Version = "9.0.0" },
	})
	local library = {
		Items = {
			["plugin:current"] = {
				Saved = true,
				Plugins = { ["5"] = { Version = "1.0.0" } },
			},
			["plugin:old"] = {
				Favorite = true,
				Plugins = { ["5"] = { Version = "1.0.0" } },
			},
			["uiconfig:compact"] = {
				Plugins = { ["5"] = { Version = "1.0.0" } },
			},
			["script:one"] = {
				Saved = true,
				Plugins = { ["5"] = { Version = "1.0.0" } },
			},
		},
	}
	local ctx = { GameId = 5, AppVersion = "1.16.3", Now = 400 }
	local function ids(state)
		local hits = HubSchema.FilterSort(defs, state, ctx, library)
		local out = {}
		for _, def in ipairs(hits) do
			out[#out + 1] = def.Id
		end
		table.sort(out)
		return table.concat(out, ",")
	end
	eq(ids({ Bookmarked = true }), "plugin:current,script:one")
	eq(ids({ Saved = true }), "plugin:current,script:one")
	eq(ids({ Verified = true }), "plugin:current,uiconfig:compact")
	eq(ids({ Installed = true }), "plugin:current,plugin:old,uiconfig:compact")
	eq(ids({ UpdateAvailable = true }), "plugin:old,uiconfig:compact")
	eq(ids({ Installed = true, Verified = true }), "plugin:current,uiconfig:compact")
	eq(ids({ Installed = true, Kind = "script" }), "")
end)

test("game thumbnail fallback for game-specific images", function()
	eq(HubSchema.GameThumbnail(123), "rbxthumb://type=GameThumbnail&id=123&w=480&h=270")
	eq(HubSchema.GameThumbnail(" 456 "), "rbxthumb://type=GameThumbnail&id=456&w=480&h=270")
	for _, bad in ipairs({ 0, -5, 1.5, "abc", "0", {}, true }) do
		eq(HubSchema.GameThumbnail(bad), nil, "expected nil thumbnail for " .. tostring(bad))
	end
	eq(HubSchema.DefaultImageForGame({}), HubSchema.DEFAULT_IMAGE)
	eq(HubSchema.DefaultImageForGame({ "abc", 42 }), "rbxthumb://type=GameThumbnail&id=42&w=480&h=270")
	eq(HubSchema.DefaultImageForGame({ 99, 42 }), "rbxthumb://type=GameThumbnail&id=99&w=480&h=270")
	eq(HubSchema.DefaultImageForGame("77"), "rbxthumb://type=GameThumbnail&id=77&w=480&h=270")

	local gameDef, err = HubSchema.NormalizeDef({ Name = "Game Only", Kind = "plugin", GameIds = { 123 } })
	check(gameDef, err)
	eq(gameDef.Image, "rbxthumb://type=GameThumbnail&id=123&w=480&h=270")
	eq(gameDef.Universal, false)
	local universal, uErr = HubSchema.NormalizeDef({ Name = "Universal", Kind = "plugin" })
	check(universal, uErr)
	eq(universal.Image, HubSchema.DEFAULT_IMAGE)
	eq(universal.Universal, true)
	local explicit = HubSchema.NormalizeDef({
		Name = "Explicit",
		Kind = "plugin",
		GameIds = { 123 },
		Image = 987654321,
	})
	eq(explicit.Image, "rbxassetid://987654321")
	local invalid = HubSchema.NormalizeDef({
		Name = "Invalid Image Game",
		Kind = "uiconfig",
		GameIds = { 321 },
		Config = { Theme = "Obsidian" },
		Image = "nope",
	})
	eq(invalid.Image, "rbxthumb://type=GameThumbnail&id=321&w=480&h=270")
	local forced = HubSchema.NormalizeDef({
		Name = "Forced Universal",
		Kind = "plugin",
		GameIds = { 123 },
		Universal = true,
	})
	eq(forced.Universal, true)
	check(HubSchema.GameAllowed(forced, 999), "Universal = true should win over GameIds")
end)

-- Store tests ---------------------------------------------------------------

test("store installs plugin with per-game config layout", function()
	local store = newStore()
	local def = {
		Name = "Farm Helper",
		Kind = "plugin",
		GameIds = { 123 },
		Version = "1.0.0",
		Config = { Speed = 16 },
	}
	local record, path = store:InstallPlugin(def, 123)
	check(record, path)
	eq(path, "aetheris/games/123/plugins/farm-helper.json")
	local loaded = store:LoadPlugin(123, "plugin:farm-helper")
	check(loaded, "plugin should load")
	eq(loaded.Config.Speed, 16)
	eq(loaded.GameId, "123")
	local records = store:ListPlugins(123)
	eq(#records, 1)
	local lib = store:GetLibrary()
	check(not lib.Items["plugin:farm-helper"].Saved, "install should not auto-bookmark")
	check(lib.Items["plugin:farm-helper"].Plugins["123"].FileName, "plugin install map missing")
	store:SetSaved("plugin:farm-helper", true)
	check(store:GetLibrary().Items["plugin:farm-helper"].Saved, "explicit bookmark should persist")
end)

test("store rejects game mismatch and duplicate filename", function()
	local store = newStore()
	local def = { Name = "Locked", Kind = "plugin", GameIds = { 999 } }
	local rec, code = store:InstallPlugin(def, 123)
	check(rec == nil)
	eq(code, "game-mismatch")
	store:InstallPlugin({ Name = "Same", Id = "plugin:one", Kind = "plugin", GameIds = { 123 } }, 123)
	local second, err =
		store:InstallPlugin({ Name = "Same", Id = "plugin:two", Kind = "plugin", GameIds = { 123 } }, 123)
	check(second == nil)
	eq(err, "duplicate-name")
end)

test("store update adopts catalog config on newer version and preserves on save", function()
	local store = newStore()
	local def = {
		Name = "Configurable",
		Kind = "plugin",
		GameIds = { 5 },
		Version = "1.0.0",
		Config = { A = 1 },
	}
	store:InstallPlugin(def, 5)
	local saved, savedPath = store:SavePluginConfig(5, "plugin:configurable", { A = 2, B = "x" })
	check(saved, savedPath)
	local same, sameErr = store:UpdatePlugin(def, 5)
	check(same, sameErr)
	eq(same.Config.A, 2)
	eq(same.Config.B, "x")
	def.Version = "1.1.0"
	def.Config = { A = 3, Spots = { Boss = { x = 1 } } }
	local updated, upErr = store:UpdatePlugin(def, 5)
	check(updated, upErr)
	eq(updated.Config.A, 3)
	eq(updated.Config.B, nil)
	eq(updated.Config.Spots.Boss.x, 1)
	eq(updated.Version, "1.1.0")
	local override, overrideErr = store:InstallPlugin(def, 5, { A = 9 })
	check(override, overrideErr)
	eq(override.Config.A, 9)
end)

test("store archives and restores plugin", function()
	local store = newStore()
	store:InstallPlugin({ Name = "Archive Me", Kind = "plugin", GameIds = { 5 } }, 5)
	local ok, err = store:RemovePlugin(5, "plugin:archive-me")
	check(ok, err)
	check(store:LoadPlugin(5, "plugin:archive-me") == nil, "removed plugin still loads")
	check(not store:GetLibraryItem("plugin:archive-me").Saved, "install should not auto-bookmark")
	local archived = store:ListArchivedPlugins(5)
	check(#archived >= 1, "archive missing")
	local restored = store:RestorePlugin(5, archived[1])
	check(restored, "restore failed")
	check(store:LoadPlugin(5, "plugin:archive-me"), "restored plugin missing")
	check(not store:GetLibraryItem("plugin:archive-me").Saved, "restore should not auto-bookmark")
end)

test("store plugin corrupt file quarantine and recovery", function()
	local store = newStore()
	store:InstallPlugin({ Name = "Broken", Kind = "plugin", GameIds = { 5 } }, 5)
	local path = "aetheris/games/5/plugins/broken.json"
	local original = store.Fs._files[path]
	check(original, "plugin file missing")
	-- Interrupted write: main corrupt, .bak valid; load should recover.
	store.Fs._files[path] = "{bad json"
	store.Fs._files[path .. ".bak"] = original
	local data, meta = store:ReadJson(path)
	check(data ~= nil, "backup should recover")
	check(meta.recovered == true, "recovery flag missing")
	eq(store.Fs._files[path], original)
	-- No backup: corrupt main is quarantined.
	store.Fs._files[path] = "{bad"
	store.Fs._files[path .. ".bak"] = nil
	local none, corrupt = store:ReadJson(path)
	check(none == nil)
	eq(corrupt, "corrupt")
	check(store.Fs._files[path .. ".corrupt"] == "{bad", "quarantine copy missing")
	check(store.Fs._files[path] == nil, "corrupt main should be removed")
end)

test("store atomic write recovers temp and reports permission errors", function()
	local store = newStore()
	store.Fs._files["aetheris/atomic.json.tmp"] = '{"a":1}'
	local data, meta = store:ReadJson("aetheris/atomic.json")
	check(data and data.a == 1, "tmp recovery failed")
	check(meta.recovered, "expected recovered flag")
	check(store.Fs._files["aetheris/atomic.json"] ~= nil, "recovered main missing")

	store.Fs.failWrite = true
	local ok, err = store:WriteAtomic("aetheris/nope.json", "{}")
	store.Fs.failWrite = false
	check(ok == nil and err ~= nil, "permission error should surface")
	store.Fs.write("aetheris/existing.json", "{}")
	store.Fs.failRead = true
	local blocked, blockErr = store:WriteAtomic("aetheris/existing.json", '{"changed":true}')
	store.Fs.failRead = false
	eq(store.Fs._files["aetheris/existing.json"], "{}")
	check(
		blocked == nil and tostring(blockErr):find("read"),
		"read permission should not be overwritten: " .. tostring(blockErr)
	)
end)

test("store scripts: checksum, separation, duplicate/version rules, archive", function()
	local store = newStore()
	local def = { Name = "Test Script", Kind = "script", Code = "return 1", Version = "1.0.0" }
	local rec, path, err = store:InstallScript(def, { GameId = 5 })
	check(rec, path or err)
	eq(path, "aetheris/scripts/test-script.json")
	check(not store.Fs._files["aetheris/games/5/plugins/test-script.json"], "script leaked into plugins")
	local loaded = store:LoadScript("script:test-script")
	check(loaded, "script should load")
	eq(loaded.Code, "return 1")
	local lib = store:GetLibraryItem("script:test-script")
	check(lib.Installed and lib.CodeHash == HubSchema.Sha256("return 1"), "library script bookkeeping missing")

	-- Same version different code must be refused.
	local conflict =
		store:InstallScript({ Name = "Test Script", Kind = "script", Code = "return 2", Version = "1.0.0" })
	check(conflict == nil)
	-- Downgrade refused.
	local downgrade =
		store:InstallScript({ Name = "Test Script", Kind = "script", Code = "return 0", Version = "0.9.0" })
	check(downgrade == nil)
	-- Tampered code on disk is refused and not executed.
	local raw = store.Fs._files[path]
	local decoded = Json.decode(raw)
	decoded.Code = "return 999"
	store.Fs._files[path] = Json.encode(decoded)
	local bad, badCode = store:LoadScript("script:test-script")
	check(bad == nil)
	eq(badCode, "integrity-mismatch")
	-- Restore original and archive.
	store.Fs._files[path] = raw
	local removed, rmErr = store:RemoveScript("script:test-script")
	check(removed, rmErr)
	local archived = store:ListArchivedScripts()
	check(#archived >= 1, "script archive missing")
	local restored, restoreErr = store:RestoreScript(archived[1])
	check(restored, restoreErr)
end)

test("store library favorite/used/saved and cache", function()
	local store = newStore()
	store:ToggleFavorite("Demo", { Name = "Demo", Kind = "plugin" })
	local item = store:GetLibraryItem("demo")
	check(item and item.Favorite and not item.Saved, "favorite should persist without bookmarking")
	store:MarkUsed("demo")
	local used = store:GetLibraryItem("demo")
	check(used.LastUsed == 1000, "LastUsed missing")
	check(not used.Saved, "use should not bookmark")
	store:SetSaved("demo", true)
	check(store:GetLibraryItem("demo").Saved, "explicit bookmark failed")
	store:SetSaved("demo", false)
	check(not store:GetLibraryItem("demo").Saved, "unsave failed")
	local ok, cacheErr = store:WriteCache("key-a", { entries = { { Name = "X" } } }, { Fingerprint = "fp1" })
	check(ok, cacheErr)
	local cached = store:ReadCache("key-a", "fp1")
	check(cached and cached.data.entries[1].Name == "X", "cache read failed")
	check(store:ReadCache("key-a", "fp2") == nil, "fingerprint guard failed")
	eq(store:GetDebugStats().AtomicWrites > 0, true)
end)

test("store separates plugin and uiconfig records", function()
	local store = newStore()
	local plugin = { Name = "Regular Plugin", Kind = "plugin", GameIds = { 5 }, Version = "1.0.0" }
	local ui = {
		Name = "Compact UI",
		Kind = "uiconfig",
		GameIds = { 5 },
		Version = "1.0.0",
		Config = { UI = { Theme = "Obsidian", UIScale = 2 } },
	}
	local pRec, pPath = store:InstallPlugin(plugin, 5)
	check(pRec, pPath)
	local uRec, uPath = store:InstallPlugin(ui, 5)
	check(uRec, uPath)
	eq(uPath, "aetheris/games/5/plugins/compact-ui.json")
	eq(uRec.Kind, "uiconfig")
	eq(uRec.Config.UI.Theme, "Obsidian")
	eq(uRec.Config.UI.UIScale, 1.25)

	local plugins = store:ListPlugins(5)
	local uiconfigs, issues = store:ListUIConfigs(5)
	eq(#plugins, 1)
	eq(plugins[1].Id, "plugin:regular-plugin")
	eq(#uiconfigs, 1)
	eq(uiconfigs[1].Id, "uiconfig:compact-ui")
	eq(#issues, 0)

	local loaded = store:LoadPlugin(5, "uiconfig:compact-ui")
	check(loaded, "uiconfig should load")
	eq(loaded.Def.Kind, "uiconfig")

	local saved, saveErr =
		store:SavePluginConfig(5, "uiconfig:compact-ui", { UISettings = { PillPosition = "left", UIScale = 0.1 } })
	check(saved, saveErr)
	eq(saved.Config.UI.PillPosition, "left")
	eq(saved.Config.UI.UIScale, 0.8)
	local badSave, badSaveCode = store:SavePluginConfig(5, "uiconfig:compact-ui", { Theme = 42 })
	check(badSave == nil)
	eq(badSaveCode, "invalid-config")
	ui.Version = "1.1.0"
	ui.Config = { UI = { Theme = "Carmine", UIScale = 1.1 } }
	local updatedUI, updateUIErr = store:UpdatePlugin(ui, 5)
	check(updatedUI, updateUIErr)
	eq(updatedUI.Config.UI.Theme, "Carmine")
	eq(updatedUI.Config.UI.UIScale, 1.1)
	eq(updatedUI.Config.UI.PillPosition, nil)
	ui.Version = "1.0.0"

	local uiMismatch, mismatchCode = store:InstallPlugin({
		Name = "Other Game UI",
		Kind = "uiconfig",
		GameIds = { 999 },
		Config = { Theme = "Obsidian" },
	}, 5)
	check(uiMismatch == nil)
	eq(mismatchCode, "game-mismatch")

	local removed, removeErr = store:RemovePlugin(5, "uiconfig:compact-ui")
	check(removed, removeErr)
	eq(#store:ListUIConfigs(5), 0)
	eq(#store:ListPlugins(5), 1)

	store.Fs._files["aetheris/games/5/plugins/dropdown.json"] = Json.encode({
		SchemaVersion = 1,
		Id = "dropdown:bad",
		Name = "Dropdown",
		Kind = "dropdown",
		GameId = "5",
		Version = "1.0.0",
		Config = {},
	})
	local _, listIssues = store:ListUIConfigs(5)
	local invalidKind = false
	for _, issue in ipairs(listIssues) do
		if issue.code == "invalid-kind" then
			invalidKind = true
		end
	end
	check(invalidKind, "invalid-kind issue missing for non-hub record kind")
end)

-- Catalog tests -------------------------------------------------------------

local function inlineCatalog(opts)
	opts = opts or {}
	local store = opts.Store
	local catalog = HubCatalog.new({
		Store = store,
		Json = Json,
		Spawn = opts.Spawn or function(worker)
			worker()
		end,
		Delay = opts.Delay or function()
			return true
		end,
		Fetch = opts.Fetch,
		Now = function()
			return 1000
		end,
		AppVersion = "1.16.0",
		GameId = 5,
	})
	catalog:AddSource({
		Id = opts.SourceId or "inline",
		Name = "Inline",
		Type = "inline",
		Items = opts.Items or {
			{ Name = "One", Id = "plugin:one", Kind = "plugin", GameIds = { 5 }, Category = "A" },
			{ Name = "Two", Id = "script:two", Kind = "script", Code = "return 2", Version = "1.0.0" },
		},
	})
	return catalog
end

test("catalog inline refresh returns defs and issues", function()
	local catalog = inlineCatalog()
	local result
	local token = catalog:Refresh({ Force = true }, function(res)
		result = res
	end)
	check(token > 0)
	check(result, "refresh callback did not fire")
	eq(#result.defs, 2)
	eq(result.cancelled, false)
	eq(#catalog:GetDefs(), 2)
	eq(catalog:GetSourceStates()[1].Status, "ready")
	-- Invalid entries become issues without failing the whole source.
	catalog:AddSource({
		Id = "bad",
		Type = "inline",
		Items = { { Name = "" }, { Name = "Okay", Id = "plugin:okay", Kind = "plugin" } },
	})
	catalog:Refresh({ Force = true })
	eq(#catalog:GetDefs(), 3)
	local issueFound = false
	for _, issue in ipairs(catalog:GetIssues()) do
		if issue.code == "invalid-def" then
			issueFound = true
		end
	end
	check(issueFound, "invalid entry issue missing")
end)

test("catalog merges duplicates across sources preferring newer", function()
	local catalog = inlineCatalog({
		Items = { { Name = "One", Id = "plugin:one", Kind = "plugin", Version = "1.0.0", UpdatedAt = 10 } },
	})
	catalog:AddSource({
		Id = "second",
		Type = "inline",
		Items = { { Name = "One Renamed", Id = "plugin:one", Kind = "plugin", Version = "2.0.0", UpdatedAt = 20 } },
	})
	catalog:Refresh({ Force = true })
	local defs = catalog:GetDefs()
	eq(#defs, 1)
	eq(defs[1].Version, "2.0.0")
	check(defs[1].Name == "One Renamed", "newer should win")
end)

test("catalog isolates source failures and falls back to cache offline", function()
	local store = newStore()
	local online = true
	local fetch = function(url)
		if not online then
			error("offline")
		end
		if url:find("bad") then
			error("boom")
		end
		return Json.encode({
			items = { { Name = "Remote", Id = "plugin:remote", Kind = "plugin", GameIds = { 5 } } },
		})
	end
	local catalog = HubCatalog.new({
		Store = store,
		Json = Json,
		Fetch = fetch,
		Spawn = function(worker)
			worker()
		end,
		Delay = function()
			return true
		end,
		Now = function()
			return 2000
		end,
		AppVersion = "1.16.0",
		GameId = 5,
	})
	catalog:AddSource({ Id = "good", Type = "json", Url = "https://example.test/good.json" })
	catalog:AddSource({ Id = "broken", Type = "json", Url = "https://example.test/bad.json" })
	catalog:Refresh({ Force = true })
	local result = catalog:GetLastResult()
	eq(#result.defs, 1)
	local states = catalog:GetSourceStates()
	local byId = {}
	for _, state in ipairs(states) do
		byId[state.Id] = state
	end
	eq(byId.good.Status, "ready")
	eq(byId.broken.Status, "error")
	-- Offline restart: cache serves the good source, broken stays failed but does not hide good.
	online = false
	local catalog2 = HubCatalog.new({
		Store = store,
		Json = Json,
		Fetch = fetch,
		Spawn = function(worker)
			worker()
		end,
		Delay = function()
			return true
		end,
		Now = function()
			return 2000
		end,
		AppVersion = "1.16.0",
		GameId = 5,
	})
	catalog2:AddSource({ Id = "good", Type = "json", Url = "https://example.test/good.json" })
	catalog2:AddSource({ Id = "broken", Type = "json", Url = "https://example.test/bad.json" })
	local hydrated = catalog2:HydrateFromCache()
	check(hydrated, "hydrate should return result")
	eq(#catalog2:GetDefs(), 1)
	catalog2:Refresh({ Force = true })
	local after = catalog2:GetLastResult()
	eq(#after.defs, 1, "stale cache fallback should keep good source")
	local goodState = catalog2:GetSourceState("good")
	check(goodState.UsedStaleCache, "stale cache flag missing")
end)

test("catalog timeout and stale generation guards", function()
	local store = newStore()
	local timeouts = {}
	local spawned = {}
	local catalog = HubCatalog.new({
		Store = store,
		Json = Json,
		Fetch = function()
			return pending -- never resolves within worker
		end,
		Spawn = function(worker)
			spawned[#spawned + 1] = worker
		end,
		Delay = function(fn, seconds)
			timeouts[#timeouts + 1] = { fn = fn, seconds = seconds }
			return true
		end,
		Now = function()
			return 3000
		end,
		Timeout = 5,
		AppVersion = "1.16.0",
		GameId = 5,
	})
	catalog:AddSource({ Id = "slow", Type = "json", Url = "https://example.test/slow.json" })
	catalog:Refresh({ Force = true })
	eq(#timeouts, 1)
	eq(timeouts[1].seconds, 5)
	timeouts[1].fn()
	local state = catalog:GetSourceState("slow")
	eq(state.Status, "timeout")
	eq(state.Loading, false)
	-- A stale worker finishing after cancel/refresh must not overwrite newer state.
	local catalog2 = HubCatalog.new({
		Store = store,
		Json = Json,
		Fetch = function()
			return Json.encode({ items = { { Name = "Late", Id = "plugin:late", Kind = "plugin" } } })
		end,
		Spawn = function(worker)
			spawned[#spawned + 1] = worker
		end,
		Delay = function()
			return true
		end,
		Now = function()
			return 3000
		end,
		AppVersion = "1.16.0",
		GameId = 5,
	})
	catalog2:AddSource({ Id = "race", Type = "json", Url = "https://example.test/race.json" })
	spawned = {}
	catalog2:Refresh({ Force = true })
	local staleWorker = spawned[1]
	catalog2:Cancel()
	catalog2:Refresh({ Force = true, NoCache = true })
	local freshWorker = spawned[2]
	staleWorker()
	eq(#catalog2:GetDefs(), 0, "stale worker should be ignored")
	freshWorker()
	eq(#catalog2:GetDefs(), 1, "fresh worker should apply")
end)

test("catalog source management and invalid source issue", function()
	local catalog = inlineCatalog()
	local src, err = catalog:AddSource({ Id = "badtype", Type = "wat" })
	check(src == nil and err ~= nil, "invalid source should fail")
	check(#catalog:GetIssues() >= 0)
	eq(catalog:RemoveSource("inline"), true)
	eq(catalog:RemoveSource("missing"), false)
end)

test("catalog manifest supports explicit uiconfig lists", function()
	local catalog = inlineCatalog({
		Items = {
			plugins = { { Name = "Manifest Plugin", Version = "1.0.0" } },
			scripts = { { Name = "Manifest Script", Code = "return 1", Version = "1.0.0" } },
			uiconfigs = {
				{
					Name = "Manifest UI",
					Version = "1.0.0",
					Config = { UI = { Theme = "Obsidian", UIScale = 1.1 } },
				},
			},
		},
	})
	catalog:Refresh({ Force = true })
	local defs = catalog:GetDefs()
	eq(#defs, 3)
	local byId = {}
	for _, def in ipairs(defs) do
		byId[def.Id] = def
	end
	eq(byId["plugin:manifest-plugin"].Kind, "plugin")
	eq(byId["script:manifest-script"].Kind, "script")
	local ui = byId["uiconfig:manifest-ui"]
	check(ui, "manifest uiconfig missing")
	eq(ui.Kind, "uiconfig")
	eq(ui.Config.UI.Theme, "Obsidian")
	eq(ui.Config.UI.UIScale, 1.1)

	local aliasCatalog = inlineCatalog({
		Items = {
			["ui-configs"] = {
				{ Name = "Alias UI", Config = { CompactMode = "always" } },
			},
		},
	})
	aliasCatalog:Refresh({ Force = true })
	local aliasDefs = aliasCatalog:GetDefs()
	eq(#aliasDefs, 1)
	eq(aliasDefs[1].Kind, "uiconfig")
	eq(aliasDefs[1].Config.UI.CompactMode, "always")
end)

-- Runner tests --------------------------------------------------------------

local function makeRunner(opts)
	local runner = HubRunner.new({
		LoadString = opts and opts.LoadString or function(code)
			return function()
				return code
			end
		end,
		Spawn = opts and opts.Spawn or function(worker)
			worker()
			return "token"
		end,
		Cancel = opts and opts.Cancel or function()
			return true
		end,
		Now = function()
			return 500
		end,
		AppVersion = "1.16.0",
		GameId = 5,
	})
	return runner
end

local scriptDef = {
	Name = "Runner Test",
	Kind = "script",
	Code = "return 'ran'",
	Version = "1.0.0",
	GameIds = { 5 },
}

test("runner requires explicit consent per code hash", function()
	local runner = makeRunner()
	local def, err = HubSchema.NormalizeDef(scriptDef)
	check(def, err)
	local result, code = runner:Run(def)
	check(result == nil)
	eq(code, "consent-required")
	eq(runner:GetState(def.Id).Phase, "consent")
	check(not runner:HasConsent(def))
	runner:GrantConsent(def)
	check(runner:HasConsent(def), "consent should exist")
	local ok, stateOrErr = runner:Run(def)
	check(ok, stateOrErr)
	eq(runner:GetState(def.Id).Status, "completed")
	-- New code invalidates the old consent.
	local changed = table.clone(def)
	changed.Code = "return 'v2'"
	changed.CodeHash = nil
	local norm2 = HubSchema.NormalizeDef(changed)
	check(not runner:HasConsent(norm2), "new code must need new consent")
	local blocked = runner:Run(norm2)
	check(blocked == nil)
end)

test("runner captures compile and runtime errors with phase and trace", function()
	local compileRunner = makeRunner({
		LoadString = function()
			return nil, "syntax error near 'x'"
		end,
	})
	local def = HubSchema.NormalizeDef(scriptDef)
	compileRunner:GrantConsent(def)
	local ok, code = compileRunner:Run(def)
	check(ok == nil)
	eq(code, "compile-failed")
	local state = compileRunner:GetState(def.Id)
	eq(state.Status, "error")
	eq(state.Phase, "compile")
	check(tostring(state.Message):find("syntax error"))

	local runtimeRunner = makeRunner({
		LoadString = function()
			return function()
				error("runtime boom")
			end
		end,
	})
	runtimeRunner:GrantConsent(def)
	local runOk, runSecond = runtimeRunner:Run(def)
	check(runOk == true, "run should start")
	eq(runtimeRunner:GetState(def.Id).Status, "error")
	eq(runtimeRunner:GetState(def.Id).Phase, "runtime")
	state = runtimeRunner:GetState(def.Id)
	check(tostring(state.Message):find("runtime boom"))
	check(type(state.Trace) == "string" and #state.Trace > 0, "traceback missing")
end)

test("runner refuses duplicate concurrent runs and stops cleanup", function()
	local workers = {}
	local cancelled = {}
	local runner = makeRunner({
		LoadString = function()
			return function()
				return function()
					return "cleanup"
				end
			end
		end,
		Spawn = function(worker)
			workers[#workers + 1] = worker
			return { handle = #workers }
		end,
		Cancel = function(token)
			cancelled[#cancelled + 1] = token
			return true
		end,
	})
	local def = HubSchema.NormalizeDef(scriptDef)
	runner:GrantConsent(def)
	local first = runner:Run(def)
	check(first, "first run should start")
	eq(runner:GetState(def.Id).Status, "running")
	check(runner:IsRunning(def.Id))
	local second, dupCode = runner:Run(def)
	check(second == nil)
	eq(dupCode, "already-running")
	local cleaned = false
	runner:GetState(def.Id).Status = "running"
	local stopOk = runner:Stop(def.Id)
	check(stopOk, "stop should succeed")
	eq(runner:GetState(def.Id).Status, "stopped")
	eq(#cancelled, 1)
	check(not runner:IsRunning(def.Id))
	workers[1]()
	eq(runner:GetState(def.Id).Status, "stopped", "stopped worker must not change state")
	eq(cleaned, false)
end)

test("runner validates compatibility and checksum", function()
	local runner = makeRunner()
	local incompatible = HubSchema.NormalizeDef({
		Name = "Needs New",
		Kind = "script",
		Code = "return 1",
		MinAppVersion = "9.0.0",
		GameIds = { 5 },
	})
	runner:GrantConsent({ Id = incompatible.Id, Code = incompatible.Code })
	local res, code = runner:Run(incompatible)
	check(res == nil)
	eq(code, "incompatible")
	eq(runner:GetState(incompatible.Id).Phase, "compatibility")
	local tampered = table.clone(HubSchema.NormalizeDef(scriptDef))
	tampered.Checksum = string.rep("0", 64)
	runner:GrantConsent({ Id = tampered.Id, Code = tampered.Code })
	local res2, code2 = runner:Run(tampered)
	check(res2 == nil, "tampered checksum must be refused")
	check(code2 == "invalid-def" or code2 == "checksum-mismatch", "unexpected code: " .. tostring(code2))
	check(runner:GetState(tampered.Id).Status == "error", "state should record the failure")
end)

test("runner callbacks and destroy", function()
	local events = {}
	local runner = HubRunner.new({
		LoadString = function()
			return function() end
		end,
		Spawn = function(worker)
			worker()
			return "t"
		end,
		Now = function()
			return 10
		end,
		AppVersion = "1.16.0",
		GameId = 5,
		OnChange = function(state)
			events[#events + 1] = state.Status
		end,
	})
	local def = HubSchema.NormalizeDef(scriptDef)
	runner:GrantConsent(def)
	local ok = runner:Run(def)
	check(ok)
	eq(runner:GetState(def.Id).Status, "completed")
	check(#events >= 2, "state callbacks missing")
	local consentCount = runner:RevokeConsent(def.Id)
	eq(consentCount, 1)
	check(not runner:HasConsent(def))
	runner:Destroy()
	check(runner:GetState(def.Id) == nil, "states should clear on destroy")
	local after = runner:Run(def)
	check(after == nil)
end)

local function fakeFluent()
	return {
		Icons = { "house", "fluent-only", "bad-rect" },
		Rects = {
			{ 2, { 24, 24 }, { 0, 0 } },
			{ 1, { 32, 32 }, { 64, 32 } },
			{ 1, { 0, 24 }, { 0, 0 } },
		},
		Sheets = { "rbxassetid://1001", "rbxassetid://1002" },
		Aliases = {
			["alias-one"] = "alias-two",
			["alias-two"] = "fluent-only",
			["loop-a"] = "loop-b",
			["loop-b"] = "loop-a",
		},
	}
end

test("icon provider normalizes names and resolves local icons", function()
	eq(IconProvider.NormalizeName("  File_Code  "), "file-code")
	eq(IconProvider.NormalizeName("chevron   down"), "chevron-down")
	eq(IconProvider.NormalizeName(""), nil)
	eq(IconProvider.NormalizeName("   "), nil)
	eq(IconProvider.NormalizeName(nil), nil)

	local catalog = IconProvider.LocalIcons()
	check(type(catalog) == "table")
	local house = catalog.house
	check(
		type(house) == "string" and house:match("^rbxassetid://%d+") ~= nil,
		"local catalogue must keep Aetheris.Icons compatible"
	)

	local descriptor = IconProvider.Resolve(" House ")
	check(descriptor ~= nil)
	eq(descriptor.Provider, "lucide")
	eq(descriptor.IconName, "house")
	eq(IconProvider.Get("house"), descriptor.Url)
	check(IconProvider.Get("   ") == nil)
	check(IconProvider.Get("definitely-not-a-real-icon-xyz") == nil)
	eq(IconProvider.Get("definitely-not-a-real-icon-xyz", "house"), descriptor.Url)

	local uri = IconProvider.Resolve("rbxassetid://123456")
	check(uri ~= nil)
	eq(uri.Provider, "uri")
	eq(uri.Url, "rbxassetid://123456")
	eq(IconProvider.Get("https://example.com/icon.png"), "https://example.com/icon.png")

	-- Cache this miss before Fluent is installed; InstallFluentData must clear it.
	eq(IconProvider.Get("fluent-only", "house"), descriptor.Url)
end)

test("icon provider installs fluent data with aliases and sprites", function()
	check(IconProvider.InstallFluentData(fakeFluent()))
	local fluentOnly = IconProvider.Resolve("fluent-only")
	check(fluentOnly ~= nil, "cached miss must clear when Fluent is installed")
	eq(fluentOnly.Provider, "fluent")
	eq(fluentOnly.Url, "rbxassetid://1001")
	eq(fluentOnly.ImageRectSize[1], 32)
	eq(fluentOnly.ImageRectSize[2], 32)
	eq(fluentOnly.ImageRectOffset[1], 64)
	eq(fluentOnly.ImageRectOffset[2], 32)

	local aliased = IconProvider.Resolve("alias-one")
	check(aliased ~= nil, "alias chain should resolve")
	eq(aliased.Url, "rbxassetid://1001")
	eq(aliased.IconName, "alias-one")

	local house = IconProvider.Resolve("house")
	check(house ~= nil)
	eq(house.Provider, "fluent", "Fluent should take precedence over local Lucide")
	eq(house.Url, "rbxassetid://1002")

	local searchUrl = IconProvider.LocalIcons().search
	local fallback = IconProvider.Resolve("search")
	check(fallback ~= nil)
	eq(fallback.Provider, "lucide", "a Fluent miss should fall through to local Lucide")
	eq(fallback.Url, searchUrl)
	eq(IconProvider.Get("loop-a"), nil, "alias loops must not resolve")
	eq(IconProvider.Get("bad-rect"), nil, "malformed sprite rects must be rejected")
	eq(IconProvider.Get("bad-rect", "search"), searchUrl)

	check(not IconProvider.InstallFluentData({}), "empty provider data must be rejected")
	check(not IconProvider.InstallFluentData(nil), "nil provider data must be rejected")
	check(
		not IconProvider.InstallFluentData({ Icons = {}, Rects = {}, Sheets = {} }),
		"provider without icons must be rejected"
	)
	check(
		not IconProvider.InstallFluentData({ Icons = { "x" }, Rects = "bad", Sheets = {} }),
		"provider with malformed rects must be rejected"
	)
	local kept = IconProvider.Resolve("fluent-only")
	check(kept ~= nil, "a rejected install must keep the previous provider")
	eq(kept.Provider, "fluent")
	eq(kept.Url, "rbxassetid://1001")
end)

test("icon provider applies images and sprite rects", function()
	local originalVector2 = Vector2
	local stub = {
		new = function(x, y)
			return { X = x, Y = y }
		end,
		zero = { X = 0, Y = 0 },
	}
	-- selene: allow(incorrect_standard_library_use)
	Vector2 = stub
	local ok, err = pcall(function()
		local fake = { Image = "old", ImageRectOffset = { X = 9, Y = 9 }, ImageRectSize = { X = 9, Y = 9 } }
		local descriptor = IconProvider.Apply(fake, "missing-name")
		eq(descriptor, nil)
		eq(fake.Image, "old", "an unresolved icon must leave the image alone")

		descriptor = IconProvider.Apply(fake, "fluent-only")
		check(descriptor ~= nil)
		eq(fake.Image, "rbxassetid://1001")
		eq(fake.ImageRectOffset.X, 64)
		eq(fake.ImageRectOffset.Y, 32)
		eq(fake.ImageRectSize.X, 32)
		eq(fake.ImageRectSize.Y, 32)

		descriptor = IconProvider.Apply(fake, "missing-name", "fluent-only")
		check(descriptor ~= nil, "variadic fallback names must resolve")
		eq(fake.Image, "rbxassetid://1001")

		fake.Image = "old"
		descriptor = IconProvider.Apply(fake, "search")
		check(descriptor ~= nil)
		eq(descriptor.Provider, "lucide")
		eq(fake.Image, IconProvider.LocalIcons().search)
		check(fake.ImageRectOffset == stub.zero, "Lucide fallback must reset sprite offset")
		check(fake.ImageRectSize == stub.zero, "Lucide fallback must reset sprite size")

		fake.Image = "old"
		eq(IconProvider.Apply(nil, "house"), nil)
		eq(fake.Image, "old")
	end)
	Vector2 = originalVector2
	if not ok then
		error(err, 0)
	end
end)

test("search store keeps separate queries per scope", function()
	local store = SearchStore.new("main")
	eq(store:Scope(), "main")
	eq(store:Get(), "")
	eq(store:Get("settings"), "")

	store:Set("speed")
	eq(store:Get("main"), "speed")
	eq(store:Get(), "speed")
	eq(store:Get("settings"), "")

	local changed, text = store:Switch("settings")
	eq(changed, true)
	eq(text, "")
	eq(store:Scope(), "settings")

	store:Set("theme")
	eq(store:Get("settings"), "theme")
	eq(store:Get("main"), "speed")

	changed, text = store:Switch("main")
	eq(changed, true)
	eq(text, "speed")

	changed, text = store:Switch("main")
	eq(changed, false, "switching to the active scope reports no change")
	eq(text, "speed")

	store:Clear()
	eq(store:Get("main"), "")
	eq(store:Get("settings"), "theme", "clearing only touches the active scope")

	store:Set(nil, "settings")
	eq(store:Get("settings"), "")
end)

test("search store normalizes unknown scopes to main", function()
	local store = SearchStore.new("bogus")
	eq(store:Scope(), "main")
	store:Set("query", "unknown")
	eq(store:Get("unknown"), "query")
	eq(store:Get("main"), "query")
	eq(store:Get("settings"), "")

	local changed, text = store:Switch("settings")
	eq(changed, true)
	eq(text, "")
	store:Set("settings-query")
	store:Clear("main")
	eq(store:Get("main"), "")
	eq(store:Get("settings"), "settings-query")
end)

test("premium config normalizes key system premium blocks", function()
	eq(PremiumMode.NormalizeConfig(nil), nil)
	eq(PremiumMode.NormalizeConfig(42), nil)
	eq(PremiumMode.NormalizeConfig(""), nil)
	local linkOnly = PremiumMode.NormalizeConfig("https://example.com/premium")
	check(linkOnly ~= nil)
	eq(linkOnly.Link, "https://example.com/premium")
	eq(linkOnly.Title, "")
	eq(linkOnly.Description, "")
	eq(linkOnly.Check, nil)
	eq(linkOnly.Init, nil)
	eq(linkOnly.HasCheck, false)
	eq(linkOnly.HasInit, false)

	local ignored = PremiumMode.NormalizeConfig({
		Link = 123,
		Title = {},
		Description = false,
		Check = "nope",
		Init = 5,
	})
	check(ignored ~= nil)
	eq(ignored.Link, "")
	eq(ignored.Title, "")
	eq(ignored.Description, "")
	eq(ignored.HasCheck, false)
	eq(ignored.HasInit, false)

	local checkFn = function()
		return true
	end
	local initFn = function() end
	local full = PremiumMode.NormalizeConfig({
		Link = "https://example.com/key",
		Title = "Premium",
		Description = "Unlocks premium tools",
		Check = checkFn,
		Init = initFn,
	})
	eq(full.Link, "https://example.com/key")
	eq(full.Title, "Premium")
	eq(full.Description, "Unlocks premium tools")
	eq(full.Check, checkFn)
	eq(full.Init, initFn)
	eq(full.HasCheck, true)
	eq(full.HasInit, true)
end)

test("premium verifier exposes config hooks and runs optional init", function()
	local bare = PremiumMode.NewVerifier(nil)
	eq(bare:Config(), nil)
	eq(bare:HasConfig(), false)
	eq(bare:HasCheck(), false)
	eq(bare:HasInit(), false)
	local progressCalls = {}
	eq(
		bare:Init(function(fraction)
			table.insert(progressCalls, fraction)
		end),
		true
	)
	eq(#progressCalls, 1)
	eq(progressCalls[1], 1)
	local valid, reason = bare:Check("anything")
	eq(valid, false)
	eq(reason, nil)

	local initCalls = 0
	local initError = PremiumMode.NewVerifier({
		Init = function()
			initCalls += 1
			error("backend offline")
		end,
	})
	progressCalls = {}
	local ok, err = initError:Init(function(fraction)
		table.insert(progressCalls, fraction)
	end)
	eq(ok, false)
	check(type(err) == "string" and err:find("backend offline", 1, true) ~= nil, "init error should surface")
	eq(initCalls, 1)
	eq(#progressCalls, 1)
	eq(progressCalls[1], 1)
	eq(initError:HasInit(), true)
	eq(initError:HasCheck(), false)

	local initOk = PremiumMode.NewVerifier({ Init = function() end })
	eq(initOk:HasConfig(), true)
	eq(initOk:Init(), true)
end)

test("premium verifier caches checks and retries transient failures", function()
	local calls = 0
	local failNext = true
	local verifier = PremiumMode.NewVerifier({
		Check = function(key)
			calls += 1
			if key == "good" then
				return true
			elseif key == "bad" then
				return false, "not on the list"
			elseif key == "flaky" then
				if failNext then
					failNext = false
					error("backend timeout")
				end
				return true
			elseif key == "truthy" then
				return "yes"
			end
			return false, 404
		end,
	})
	check(verifier:HasConfig())
	check(verifier:HasCheck())
	eq(verifier:HasInit(), false)

	local valid, reason = verifier:Check("  good  ")
	eq(valid, true)
	eq(reason, nil)
	eq(calls, 1)
	valid, reason = verifier:Check("good")
	eq(valid, true)
	eq(reason, nil)
	eq(calls, 1, "a successful check must be cached")

	valid, reason = verifier:Check("bad")
	eq(valid, false)
	eq(reason, "not on the list")
	eq(calls, 2)
	valid, reason = verifier:Check("bad")
	eq(valid, false)
	eq(reason, "not on the list")
	eq(calls, 2, "a rejection must be cached")

	valid, reason = verifier:Check("unknown")
	eq(valid, false)
	eq(reason, "premium access required.", "non-string reasons get the default")
	eq(calls, 3)

	valid = verifier:Check("truthy")
	eq(valid, false, "only literal true is accepted")
	eq(calls, 4)

	valid, reason = verifier:Check("")
	eq(valid, false)
	eq(reason, "key is empty.")
	eq(calls, 4, "empty keys never hit the backend")

	valid, reason = verifier:Check("flaky")
	eq(valid, false)
	check(type(reason) == "string" and reason:find("backend timeout", 1, true) ~= nil)
	eq(calls, 5)
	valid, reason = verifier:Check("flaky")
	eq(valid, true, "a thrown check must not be cached")
	eq(reason, nil)
	eq(calls, 6)

	valid, reason = verifier:Peek(" good ")
	eq(valid, true)
	eq(reason, nil)
	valid, reason = verifier:Peek("bad")
	eq(valid, false)
	eq(reason, "not on the list")
	valid, reason = verifier:Peek("missing")
	eq(valid, nil)
	eq(reason, nil)
	eq(calls, 6, "Peek must not run the backend")

	eq(verifier:Clear(), verifier)
	valid, reason = verifier:Peek("good")
	eq(valid, nil)
	eq(reason, nil)
	valid, reason = verifier:Check("good")
	eq(valid, true)
	eq(calls, 7, "Clear must drop cached verdicts")
end)

test("premium lock set keeps independent sources", function()
	local locks = PremiumMode.NewLocks()
	eq(locks:IsLocked(), false)
	eq(locks:Reason(), nil)
	eq(#locks:Sources(), 0)
	eq(locks:Unlock("missing"), locks)

	locks:Lock("manual", "Manual hold")
	eq(locks:IsLocked(), true)
	eq(locks:HasSource("manual"), true)
	eq(locks:Reason(), "Manual hold")
	local sources = locks:Sources()
	eq(#sources, 1)
	eq(sources[1], "manual")
	sources[1] = "changed"
	eq(locks:Sources()[1], "manual", "Sources must return a copy")

	locks:Lock("premium", "Premium access required")
	eq(locks:IsLocked(), true)
	eq(locks:HasSource("manual"), true)
	eq(locks:HasSource("premium"), true)
	eq(locks:Reason(), "Manual hold", "a manual reason outranks premium")
	eq(#locks:Sources(), 2)

	-- Updating an existing source changes its reason without reordering it.
	locks:Lock("manual", "New manual reason")
	local ordered = locks:Sources()
	eq(ordered[1], "manual")
	eq(ordered[2], "premium")
	eq(locks:Reason(), "New manual reason")

	locks:Unlock("premium")
	eq(locks:IsLocked(), true, "unlocking one source must not clear another")
	eq(locks:HasSource("premium"), false)
	eq(locks:Reason(), "New manual reason")
	locks:Unlock("manual")
	eq(locks:IsLocked(), false)
	eq(locks:Reason(), nil)
	eq(#locks:Sources(), 0)
end)

test("premium lock set picks first source with a reason and defaults manual", function()
	local locks = PremiumMode.NewLocks()
	locks:Lock()
	eq(locks:IsLocked(), true)
	eq(locks:HasSource(nil), true)
	eq(locks:Sources()[1], "manual")
	eq(locks:Reason(), nil)

	locks:Lock("group")
	locks:Lock("premium", "Premium access required")
	eq(locks:Reason(), "Premium access required", "sources without reasons fall through")
	eq(locks:Sources()[1], "manual")
	eq(locks:Sources()[2], "group")
	eq(locks:Sources()[3], "premium")

	locks:Unlock("premium")
	eq(locks:IsLocked(), true)
	eq(locks:Reason(), nil)

	locks:Lock("group", "Group locked")
	eq(locks:Reason(), "Group locked")
	locks:Unlock()
	eq(locks:HasSource("manual"), false)
	eq(locks:HasSource("group"), true)
	eq(locks:Reason(), "Group locked")

	locks:Lock("manual")
	eq(locks:Reason(), "Group locked", "a reasonless manual lock yields to a reasoned source")
	locks:Lock("manual", "Manual wins")
	eq(locks:Reason(), "Manual wins")
end)

test("premium verifier expires cached checks and revokes single keys", function()
	local calls = 0
	local verifier = PremiumMode.NewVerifier({
		Check = function(key)
			calls += 1
			return key == "good" or key == "other"
		end,
		TTL = 5,
	}, { TTL = 0.04 })
	local valid = verifier:Check("good")
	eq(valid, true)
	eq(verifier:Check("other"), true)
	eq(calls, 2)
	verifier:Revoke(" good ")
	eq(verifier:Peek("good"), nil, "revoked verdict is dropped")
	eq(verifier:Peek("other"), true, "revoking one key leaves others cached")
	eq(verifier:Check("good"), true)
	eq(calls, 3)
	local deadline = os.clock() + 0.08
	while os.clock() < deadline do
	end
	eq(verifier:Peek("good"), nil, "expired verdict is dropped")
	verifier:SetTTL(nil)
	eq(verifier:Check("good"), true)
	eq(calls, 4)
	eq(verifier:Check("good"), true)
	eq(calls, 4, "a verdict cached with no TTL stays cached")
	local deadline2 = os.clock() + 0.05
	while os.clock() < deadline2 do
	end
	eq(verifier:Peek("good"), true)
	verifier:SetTTL(0.03)
	verifier:Check("other")
	local deadline3 = os.clock() + 0.05
	while os.clock() < deadline3 do
	end
	eq(verifier:Check("other"), true, "a fresh check uses the new TTL")
	eq(calls, 6, "Peek after SetTTL expires the old entry and Check reruns")
end)

test("premium grants only accept capabilities issued by the key screen", function()
	local forged = { Premium = true, Reason = "forged" }
	local forgedPremium, forgedReason = PremiumMode.ReadGrant(forged)
	eq(forgedPremium, nil, "a plain result table must not grant premium")
	eq(forgedReason, nil)
	eq(PremiumMode.IssueGrant(false, "nope"), nil)
	local grant = PremiumMode.IssueGrant(true, "Server unlocked")
	eq(type(grant), "table")
	local premium, reason = PremiumMode.ReadGrant(grant)
	eq(premium, true)
	eq(reason, "Server unlocked")
	eq(PremiumMode.ReadGrant({ Premium = true }), nil)
	eq(PremiumMode.ReadGrant(nil), nil)
end)

test("authorization tree propagates ancestor locks and keeps sources separate", function()
	local page = Authorization.NewNode()
	local tab = Authorization.NewNode(page)
	local section = Authorization.NewNode(tab)
	local item = Authorization.NewNode(section)
	local sibling = Authorization.NewNode(section)

	eq(page:IsLocked(), false)
	eq(item:IsLocked(), false)
	tab:SetSource("premium", true, "Premium access required")
	eq(page:IsLocked(), false, "child locks must not lock ancestors")
	eq(tab:IsLocked(), true)
	eq(section:IsLocked(), true)
	eq(item:IsLocked(), true)
	eq(sibling:IsLocked(), true)
	eq(item:Reason(), "Premium access required")
	eq(item:HasSource("premium"), false, "inherited sources stay on the owner node")
	local inherited = item:EffectiveSources()
	eq(#inherited, 1)
	eq(inherited[1], "premium")

	section:SetSource("manual", true, "Section locked")
	eq(page:IsLocked(), false)
	eq(item:Reason(), "Section locked", "nearest manual reason wins over ancestor")
	tab:Unlock()
	eq(tab:HasSource("premium"), true, "manual unlock must not clear a premium source")
	eq(item:IsLocked(), true)
	section:Unlock()
	eq(item:IsLocked(), true, "ancestor premium still locks the item")
	eq(item:Reason(), "Premium access required")
	tab:SetSource("premium", false)
	eq(item:IsLocked(), false)
	eq(item:Reason(), nil)
	eq(#item:EffectiveSources(), 0)

	-- Manual reasons outrank other sources even from a farther ancestor.
	page:SetSource("manual", true, "Page hold")
	tab:SetSource("premium", true, "Premium access required")
	eq(item:Reason(), "Page hold")
	eq(page:SetSource("premium", false), false, "removing a missing source reports no change")
	eq(Authorization.Snapshot(item).reason, "Page hold")
	eq(#Authorization.Snapshot(item).sources, 2)
end)

test("authorization listeners fire only when the effective lock or reason changes", function()
	local page = Authorization.NewNode()
	local section = Authorization.NewNode(page)
	local item = Authorization.NewNode(section)
	local calls = {}
	item:AddListener(function(_, locked, reason)
		calls[#calls + 1] = { locked = locked, reason = reason }
	end)

	section:Lock("Hold")
	eq(#calls, 1)
	eq(calls[1].locked, true)
	eq(calls[1].reason, "Hold")
	section:Lock("Hold")
	eq(#calls, 1, "repeating the same source and reason must not notify")
	section:Lock("New reason")
	eq(#calls, 2)
	eq(calls[2].reason, "New reason")
	page:SetSource("premium", true)
	eq(#calls, 2, "hidden source changes must not notify")
	section:Unlock()
	eq(#calls, 3)
	eq(calls[3].locked, true)
	eq(calls[3].reason, nil)
	page:SetSource("premium", false)
	eq(#calls, 4)
	eq(calls[4].locked, false)
	eq(calls[4].reason, nil)

	local baselineCalls = 0
	local other = Authorization.NewNode()
	other:AddListener(function()
		baselineCalls += 1
	end)
	other:Lock()
	Authorization.SyncBaseline(other)
	eq(baselineCalls, 1, "SyncBaseline must not fire listeners")
	other:Unlock()
	eq(baselineCalls, 2)
end)

test("covering ancestor changes notify already locked children", function()
	local tab = Authorization.NewNode()
	local section = Authorization.NewNode(tab)
	section:SetCoversDescendants(true)
	local item = Authorization.NewNode(section)
	local events = {}
	item:AddListener(function(node, locked, reason)
		events[#events + 1] = {
			locked = locked,
			reason = reason,
			covered = node:Covered(),
		}
	end)

	item:Lock("Item hold")
	eq(#events, 1)
	eq(events[1].locked, true)
	eq(events[1].reason, "Item hold")
	eq(events[1].covered, false)

	section:Lock("Section hold")
	eq(#events, 2, "locking a covering section must notify a locked child")
	eq(events[2].locked, true)
	eq(events[2].reason, "Item hold", "the child keeps its own manual reason")
	eq(events[2].covered, true)
	eq(item:Covered(), true)
	eq(Authorization.Snapshot(item).covered, true)

	section:Unlock()
	eq(#events, 3)
	eq(events[3].locked, true)
	eq(events[3].reason, "Item hold")
	eq(events[3].covered, false)
	eq(item:Covered(), false)
end)

test("authorization reparent, destroy and silent scope unwind cleanly", function()
	local root = Authorization.NewNode()
	root:Lock("Root")
	local middle = Authorization.NewNode(root)
	local leaf = Authorization.NewNode(middle)
	local events = {}
	leaf:AddListener(function(_, locked, reason)
		events[#events + 1] = tostring(locked) .. ":" .. tostring(reason)
	end)

	local other = Authorization.NewNode()
	leaf:SetParent(other)
	eq(leaf:IsLocked(), false, "reparenting clears the inherited lock")
	eq(#events, 1)
	eq(events[1], "false:nil")

	other:SetParent(leaf)
	eq(other:Parent(), nil, "cycles must be rejected")
	leaf:SetParent(leaf)
	eq(leaf:Parent(), other, "self-parenting must be ignored")

	middle:Destroy()
	eq(middle:Parent(), nil)
	local lonely = Authorization.NewNode(root)
	local destroyed = false
	lonely:AddListener(function()
		destroyed = true
	end)
	root:Destroy()
	eq(lonely:Parent(), nil)
	eq(lonely:IsLocked(), false)
	eq(destroyed, true, "destroying a parent releases and notifies children")

	eq(Authorization.IsSilent(), false)
	eq(
		Authorization.Silent(function()
			return Authorization.Silent(function()
				return Authorization.IsSilent()
			end)
		end),
		true
	)
	eq(Authorization.IsSilent(), false)
	eq(
		Authorization.Silent(function(a, b)
			return a + b
		end, 2, 3),
		5
	)
	local ok = pcall(Authorization.Silent, function()
		error("boom")
	end)
	eq(ok, false)
	eq(Authorization.IsSilent(), false, "a throwing silent block must unwind its depth")
	Authorization.EndSilent()
	eq(Authorization.IsSilent(), false, "EndSilent must not underflow")
end)

test("search results matches plain text case insensitively", function()
	eq(SearchResults.Matches("Toggle Sprint", "SPRINT"), true)
	eq(SearchResults.Matches("Toggle Sprint", ""), false)
	eq(SearchResults.Matches(nil, "x"), false)
	eq(SearchResults.Matches("100% (safe)", "%"), true)
	eq(SearchResults.Matches("100% (safe)", "("), true)
	eq(SearchResults.Matches("Alpha", "beta"), false)
end)

test("search results add matches without duplicates", function()
	local list = {}
	eq(SearchResults.AddMatch(list, "Movement", "Jump"), true)
	eq(SearchResults.AddMatch(list, "Movement", "Jump"), false)
	eq(SearchResults.AddMatch(list, "Movement", "Sprint"), true)
	eq(SearchResults.AddMatch(list, "", "Jump"), true)
	eq(SearchResults.AddMatch(list, "Movement", "Jump"), false)
	eq(SearchResults.CountMatches(list), 3)
	eq(list[1].Section, "Movement")
	eq(list[1].Label, "Jump")
	eq(SearchResults.CountMatches(nil), 0)
end)

test("search results aggregate other pages in input order", function()
	local pages = {
		{ Name = "Home", Matches = { { Section = "A", Label = "Button" } } },
		{ Name = "Controls", Matches = { { Section = "B", Label = "Slider" }, { Section = "B", Label = "Stepper" } } },
		{ Name = "Inputs", Matches = {} },
		{ Name = "Media", Matches = { { Section = "C", Label = "Video" } } },
	}
	local others = SearchResults.Others(pages, "Home")
	eq(#others, 2)
	eq(others[1].Name, "Controls")
	eq(#others[1].Matches, 2)
	eq(others[2].Name, "Media")
	eq(others[2].Matches[1].Label, "Video")
	eq(#SearchResults.Others(nil, "Home"), 0)
end)

test("search results escape rich text and highlight every match", function()
	eq(SearchResults.EscapeRich("A & B < C > D"), "A &amp; B &lt; C &gt; D")
	eq(SearchResults.BuildHighlight("Toggle", "", "#fff"), nil)
	eq(SearchResults.BuildHighlight("Toggle", "zzz", "#fff"), nil)
	eq(SearchResults.BuildHighlight(nil, "a", "#fff"), nil)
	eq(
		SearchResults.BuildHighlight("Toggle toggle", "TOGGLE", "#FFAA00"),
		'<font color="#FFAA00">Toggle</font> <font color="#FFAA00">toggle</font>'
	)
	eq(SearchResults.BuildHighlight("A & B", "&", "#000000"), 'A <font color="#000000">&amp;</font> B')
	eq(SearchResults.BuildHighlight("Alpha", "alpha", nil), '<font color="#60A5FA">Alpha</font>')
end)

test("search results status reports own, single page and multi-page matches", function()
	local others = {
		{ Name = "Controls", Matches = { { Section = "", Label = "Slider" } } },
	}
	eq(SearchResults.Status("", 0, {}), nil)
	eq(SearchResults.Status("zzz", 0, {}), 'Search "zzz" - no results')
	eq(SearchResults.Status("Jump", 1, {}), 'Search "Jump" - 1 result on this page')
	eq(SearchResults.Status("Button", 2, {}), 'Search "Button" - 2 results on this page')
	eq(SearchResults.Status("Slider", 0, others), 'Search "Slider" - 1 result on Controls')
	eq(SearchResults.Status("Slider", 1, others), 'Search "Slider" - showing results from multiple pages (2 results)')
	eq(
		SearchResults.Status("Slider", 0, {
			{ Name = "Controls", Matches = { { Section = "", Label = "Slider" } } },
			{
				Name = "Media",
				Matches = { { Section = "", Label = "Slider 2" }, { Section = "", Label = "Slider 3" } },
			},
		}),
		'Search "Slider" - showing results from multiple pages (3 results)'
	)
	eq(
		SearchResults.Status("Slider", 0, {
			{ Name = "", Matches = { { Section = "", Label = "Slider" } } },
		}),
		'Search "Slider" - 1 result on another page'
	)
	eq(
		SearchResults.Status("Slider", 0, {
			{ Name = "Empty", Matches = {} },
			{ Name = "Controls", Matches = { { Section = "", Label = "Slider" } } },
		}),
		'Search "Slider" - 1 result on Controls'
	)
end)

test("config apply runs outside Authorization.Silent so callbacks fire", function()
	-- ConfigManager needs Roblox services, so guard the source path in Lune.
	local managerSource = fs.readFile("src/Core/Settings/ConfigManager.luau")
	check(not string.find(managerSource, "Authorization.Silent", 1, true), "config apply must not force silent mode")
	check(
		not string.find(managerSource, 'require("../Authorization")', 1, true),
		"ConfigManager should not need Authorization"
	)
	check(
		string.find(managerSource, "SetTheme(themeName, true)", 1, true),
		"config theme restore should skip the switch sound"
	)
	local applyStart = string.find(managerSource, "function ConfigManager:_applyData", 1, true)
	local applyEnd = string.find(managerSource, "function ConfigManager:Load", 1, true)
	check(applyStart and applyEnd and applyStart < applyEnd, "ConfigManager:_applyData block missing")
	local applyBlock = string.sub(managerSource, applyStart, applyEnd - 1)
	check(
		string.find(applyBlock, "pcall(entry.parser.Load, entry.comp, value)", 1, true),
		"config apply should still call entry loaders"
	)
	check(string.find(applyBlock, "self._loading = true", 1, true), "config apply should still mark loading")
	local lockableSource = fs.readFile("src/Utils/Lockable.luau")
	check(string.find(lockableSource, "node:IsLocked()", 1, true), "locks must still suppress callbacks")
end)

-- Summary -------------------------------------------------------------------

print(string.format("hub_test: %d passed, %d failed", passed, failed))
if failed > 0 then
	for _, line in ipairs(failures) do
		print("  - " .. line)
	end
	process.exit(1)
end
