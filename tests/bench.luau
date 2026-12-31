-- Pure Lune microbenchmarks for Aetheris's pure modules.
-- Run from the Aetheris root: .\tools\lune.exe run tests\bench.luau
-- Each benchmark records a baseline from this machine and fails when the run
-- exceeds max(baseline * 8, 150 ms). Budgets are generous so slower CI or
-- laptops still pass; a failure means something changed by an order of
-- magnitude. Studio-only work (Instance counts, GC heap, layout timings) is
-- measured in example/Aetheris_Test.client.luau instead.

local process = require("@lune/process")
local HubSchema = require("../src/Hub/HubSchema")
local IconProvider = require("../src/Utils/IconProvider")
local SearchStore = require("../src/Core/SearchStore")
local SearchResults = require("../src/Core/SearchResults")
local PremiumMode = require("../src/Core/PremiumMode")

local benchmarks = {}

local function benchmark(entry)
	benchmarks[#benchmarks + 1] = entry
end

-- Fixtures -------------------------------------------------------------------

local SHA_INPUT = string.rep("aetheris", 128) -- 1,024 bytes
local SHA_EXPECTED = "cdc0962aec9d6fb9ead560abcd79267e05fd5d1b78c2984078f7e452a9e772ad"

local SETTINGS_INPUT = {
	enabled = true,
	UI = {
		Theme = "Obsidian",
		UIScale = 1.1,
		Font = "Gotham",
		CompactMode = "always",
		PillPosition = "left",
		MinimizeKey = "m",
		Volume = 0.8,
		SpinsEnabled = false,
		AutoRefreshPlugins = false,
	},
	Spots = {
		["Demo Boss"] = {
			cheese = { x = 0, y = 10, z = 0 },
			safe = { x = 0, y = 10, z = 6 },
		},
	},
	Extra = { Nested = { 1, 2, 3 } },
}

local DEF_INPUT = {
	Id = "plugin:bench-helper",
	Name = "Bench Helper",
	Kind = "plugin",
	Description = "Pure schema fixture",
	Author = "Aetheris",
	Tags = { "farm", "auto" },
	Version = "1.2.3",
	Config = { enabled = true },
}

local SAMPLE_DEF = assert(HubSchema.NormalizeDef(DEF_INPUT))

local VERSION_PAIRS = {
	{ "1.18.5", "1.18.4", 1 },
	{ "1.18.4", "1.18.3", 1 },
	{ "2.0.0", "1.99.99", 1 },
	{ "1.2.3", "1.2.3", 0 },
	{ "0.0.1", "0.0.0", 1 },
	{ "1.2.0", "1.10.0", -1 },
}

local VERIFIER = PremiumMode.NewVerifier({
	Check = function(key)
		if key == "good" then
			return true
		end
		return false, "Premium key required"
	end,
})

local RESOLVED_HOUSE = IconProvider.Resolve("house")
local RESOLVED_MISSING = IconProvider.Resolve("definitely-missing-bench-icon")

-- Correctness checks that run before anything is timed ----------------------

local function checkFixture(cond, message)
	if not cond then
		error("bench fixture failed: " .. message, 2)
	end
end

checkFixture(HubSchema.Sha256(SHA_INPUT) == SHA_EXPECTED, "sha256 fixture digest")
local settingsFixture = HubSchema.NormalizePluginSettings(SETTINGS_INPUT)
checkFixture(settingsFixture.UI ~= nil and settingsFixture.UI.Theme == "Obsidian", "plugin settings theme")
checkFixture(settingsFixture.UI.MinimizeKey == "M", "plugin settings MinimizeKey")
checkFixture(settingsFixture.Spots["Demo Boss"].cheese.y == 10, "plugin settings Spots")
checkFixture(settingsFixture.Extra.Nested[3] == 3, "plugin settings pass-through")
checkFixture(HubSchema.MatchesQuery(SAMPLE_DEF, "bench farm"), "fixture query should match")
checkFixture(HubSchema.Slugify("Kajiri UI Config & Spots 1.0.1") == "kajiri-ui-config-spots-1-0-1", "slug fixture")
for _, pair in ipairs(VERSION_PAIRS) do
	local got = HubSchema.CompareVersions(pair[1], pair[2])
	local sign = if got > 0 then 1 elseif got < 0 then -1 else 0
	checkFixture(sign == pair[3], "version compare " .. pair[1] .. " vs " .. pair[2])
end
checkFixture(IconProvider.NormalizeName("  Sliders_Horizontal  ") == "sliders-horizontal", "icon name normalize")
checkFixture(RESOLVED_HOUSE ~= nil and RESOLVED_HOUSE.Url == "rbxassetid://98755624629571", "house icon resolve")
checkFixture(RESOLVED_MISSING == nil, "missing icon should resolve to nil")
checkFixture(VERIFIER:Check("good") == true, "verifier accept")
local badValid, badReason = VERIFIER:Check("bad")
checkFixture(badValid == false and badReason == "Premium key required", "verifier reject")

-- Benchmarks -----------------------------------------------------------------

benchmark({
	Name = "HubSchema.Sha256 (1 KB)",
	Iterations = 20,
	Baseline = 4.0,
	Run = function(count)
		local digest = SHA_EXPECTED
		for _ = 1, count do
			digest = HubSchema.Sha256(SHA_INPUT)
		end
		return digest
	end,
	Expected = function(result)
		return result == SHA_EXPECTED
	end,
})

benchmark({
	Name = "HubSchema.NormalizePluginSettings",
	Iterations = 1000,
	Baseline = 21.5,
	Run = function(count)
		local out
		for _ = 1, count do
			out = HubSchema.NormalizePluginSettings(SETTINGS_INPUT)
		end
		return out.UI.Theme .. ":" .. out.UI.MinimizeKey .. ":" .. out.Spots["Demo Boss"].safe.z
	end,
	Expected = function(result)
		return result == "Obsidian:M:6"
	end,
})

benchmark({
	Name = "HubSchema.NormalizeDef",
	Iterations = 500,
	Baseline = 16.6,
	Run = function(count)
		local def
		for _ = 1, count do
			def = HubSchema.NormalizeDef(DEF_INPUT)
		end
		return def.Id .. ":" .. #def.Tags
	end,
	Expected = function(result)
		return result == "plugin:bench-helper:2"
	end,
})

benchmark({
	Name = "HubSchema.MatchesQuery",
	Iterations = 5000,
	Baseline = 34.0,
	Run = function(count)
		local hits = 0
		for _ = 1, count do
			if HubSchema.MatchesQuery(SAMPLE_DEF, "bench farm") then
				hits += 1
			end
		end
		return hits
	end,
	Expected = function(result)
		return result == 5000
	end,
})

benchmark({
	Name = "HubSchema.CompareVersions",
	Iterations = 1000,
	Baseline = 70.9,
	Run = function(count)
		local sum = 0
		for _ = 1, count do
			for _, pair in ipairs(VERSION_PAIRS) do
				sum += HubSchema.CompareVersions(pair[1], pair[2])
			end
		end
		return sum
	end,
	Expected = function(result)
		return result == (1 + 1 + 1 + 0 + 1 - 1) * 1000
	end,
})

benchmark({
	Name = "HubSchema.Slugify",
	Iterations = 5000,
	Baseline = 40.1,
	Run = function(count)
		local slug
		for _ = 1, count do
			slug = HubSchema.Slugify("Kajiri UI Config & Spots 1.0.1")
		end
		return slug
	end,
	Expected = function(result)
		return result == "kajiri-ui-config-spots-1-0-1"
	end,
})

benchmark({
	Name = "IconProvider.NormalizeName",
	Iterations = 10000,
	Baseline = 49.8,
	Run = function(count)
		local name
		for _ = 1, count do
			name = IconProvider.NormalizeName("  Sliders_Horizontal  ")
		end
		return name
	end,
	Expected = function(result)
		return result == "sliders-horizontal"
	end,
})

benchmark({
	Name = "IconProvider.Resolve (cached)",
	Iterations = 5000,
	Baseline = 73.8,
	Run = function(count)
		local url
		local missingHits = 0
		for _ = 1, count do
			url = IconProvider.Resolve("house").Url
			if IconProvider.Resolve("definitely-missing-bench-icon") == nil then
				missingHits += 1
			end
		end
		return url .. ":" .. missingHits
	end,
	Expected = function(result)
		return result == "rbxassetid://98755624629571:5000"
	end,
})

benchmark({
	Name = "PremiumMode cached Check",
	Iterations = 20000,
	Baseline = 53.6,
	Run = function(count)
		local clean = 0
		for _ = 1, count do
			local good = VERIFIER:Check("good")
			local bad, reason = VERIFIER:Check("bad")
			if good == true and bad == false and reason == "Premium key required" then
				clean += 1
			end
		end
		return clean
	end,
	Expected = function(result)
		return result == 20000
	end,
})

benchmark({
	Name = "PremiumMode LockSet churn",
	Iterations = 5000,
	Baseline = 14.3,
	Run = function(count)
		local locks = PremiumMode.NewLocks()
		for _ = 1, count do
			locks:Lock("premium", "Premium access required")
			locks:Lock("manual", "Local hold")
			locks:IsLocked()
			locks:Reason()
			locks:Unlock("premium")
			locks:Unlock("manual")
		end
		return tostring(locks:IsLocked()) .. ":" .. #locks:Sources()
	end,
	Expected = function(result)
		return result == "false:0"
	end,
})

benchmark({
	Name = "SearchStore scope cycle",
	Iterations = 5000,
	Baseline = 6.3,
	Run = function(count)
		local store = SearchStore.new("main")
		for _ = 1, count do
			store:Set("farm", "main")
			store:Set("scale", "settings")
			store:Switch("settings")
			store:Get()
			store:Switch("main")
			store:Clear("settings")
		end
		return store:Scope() .. ":" .. store:Get("main") .. ":" .. tostring(store:Get("settings"))
	end,
	Expected = function(result)
		return result == "main:farm:"
	end,
})

benchmark({
	Name = "SearchResults aggregate/status",
	Iterations = 5000,
	Baseline = 80.7,
	Run = function(count)
		local pages = {
			{ Name = "Home", Matches = { { Section = "A", Label = "Button" } } },
			{ Name = "Controls", Matches = { { Section = "B", Label = "Slider" } } },
			{ Name = "Inputs", Matches = {} },
		}
		local summary
		for _ = 1, count do
			local others = SearchResults.Others(pages, "Home")
			local painted = SearchResults.BuildHighlight("Toggle Sprint", "sprint", "#60A5FA")
			summary = SearchResults.Status("Sprint", 1, others) .. (painted and ":" or "")
		end
		return summary
	end,
	Expected = function(result)
		return result == 'Search "Sprint" - showing results from multiple pages (2 results):'
	end,
})

-- Runner ---------------------------------------------------------------------

local function roundUp50(value)
	return math.ceil(value / 50) * 50
end

print("Aetheris pure benchmarks (Lune)")
print(string.format("%-34s %7s %10s %10s %8s  %s", "Benchmark", "Iters", "ms", "Baseline", "Budget", "Result"))

local passed, failed = 0, 0
for _, entry in ipairs(benchmarks) do
	entry.Run(1) -- warm caches and JIT-ish paths before timing
	local started = os.clock()
	local ok, result = pcall(entry.Run, entry.Iterations)
	local elapsed = (os.clock() - started) * 1000
	local budget = roundUp50(math.max(entry.Baseline * 8, 150))
	local correct = ok and entry.Expected(result)
	local withinBudget = ok and elapsed <= budget
	local status
	if not ok then
		status = "FAIL (error: " .. tostring(result) .. ")"
	elseif not correct then
		status = "FAIL (wrong result: " .. tostring(result) .. ")"
	elseif not withinBudget then
		status = string.format("FAIL (budget %.0f ms exceeded)", budget)
	else
		status = "PASS"
	end
	if correct and withinBudget then
		passed += 1
	else
		failed += 1
	end
	print(
		string.format(
			"%-34s %7d %10.2f %10.1f %8.1f  %s",
			entry.Name,
			entry.Iterations,
			elapsed,
			entry.Baseline,
			budget,
			status
		)
	)
end

print(string.format("bench: %d passed, %d failed", passed, failed))
if failed > 0 then
	process.exit(1)
end
