--[[
============================================================================
  Aetheris  ·  DataTable Performance Benchmark
  (example/Benchmark.client.luau)
============================================================================

  Measures the v1.9 DataTable hot paths against a 200-row, 6-column,
  3-action table and prints real timings from the current runtime:

    * cold and warm popup opens
    * identical SetRows (no-op) and changed SetRows (diff)
    * UpdateRow, SetRowColor and SetSelected sweeps
    * search apply after the debounce window
    * sort changes
    * a live theme switch
    * row-frame and column-bar creation counts (GetDebugStats)

  It also opens a 4-action table and a 5-action table and counts the
  rendered buttons, so the default cap and the raised cap are both visible.

  Every number below comes from os.clock() at run time. Nothing is
  hard-coded: run it and compare on your own machine.

  How to run
  ----------
    Drop this LocalScript into StarterPlayerScripts, or paste it into the
    command bar while the game is running. Results appear in the console
    panel and in the output window.
============================================================================
]]

-- == 0. LIBRARY BOOTSTRAP ==================================================
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Aetheris
local installed = ReplicatedStorage:FindFirstChild("Aetheris")
if installed then
	local ok, result = pcall(function()
		return require(installed:FindFirstChild("Init") or installed)
	end)
	if ok then
		Aetheris = result
	end
end
if not Aetheris then
	local request = game:HttpGet("https://github.com/Saint0-0/Aetheris/releases/latest/download/Aetheris.luau")
	Aetheris = loadstring(request)()
end
local Icons = Aetheris.Icons

local function ico(name)
	return Icons[name] or Icons.crosshair
end

-- == 1. WINDOW =============================================================
local window = Aetheris:CreateWindow({
	Title = "Aetheris Benchmark",
	Theme = "Umbral",
	AnimationStyle = "Smooth",
	DragStyle = "Smooth",
})

local benchTab = window:Tab("Benchmark", ico("gauge"))
local resultsSection = benchTab:Section({ Name = "Results", Side = "Left" })
local controlSection = benchTab:Section({ Name = "Data Table", Side = "Right" })

local resultsConsole = resultsSection:Console({
	Name = "Benchmark output",
	Height = 320,
	Follow = true,
	MaxLines = 400,
	Text = "Run the benchmark to fill this panel.",
})

local function report(line)
	resultsConsole:Append(line)
	print("[Benchmark] " .. line)
end

-- == 2. BENCHMARK TABLE ====================================================
local ROW_COUNT = 200
local STATUS_NAMES = { "Farming", "Idle", "Trade", "Questing" }
local STATUS_COLORS = {
	Farming = Color3.fromRGB(74, 200, 120),
	Idle = Color3.fromRGB(200, 200, 200),
	Trade = Color3.fromRGB(96, 165, 250),
	Questing = Color3.fromRGB(250, 204, 21),
}
local REGION_NAMES = { "NA", "EU", "ASIA", "SA" }

-- Deterministic so the no-op SetRows case really is identical data.
local function makeRows(seed)
	seed = seed or 0
	local rows = {}
	for index = 1, ROW_COUNT do
		rows[index] = {
			id = string.format("row_%03d", index),
			Name = string.format("Player %03d", index),
			Score = (index * 7919 + seed * 104729) % 50000 + 1000,
			Ping = 20 + (index * 37 + seed * 11) % 130,
			Status = STATUS_NAMES[(index + seed) % #STATUS_NAMES + 1],
			Region = REGION_NAMES[(index * 3 + seed) % #REGION_NAMES + 1],
			Load = (index * 13 + seed * 7) % 100,
		}
	end
	return rows
end

local benchTable
benchTable = controlSection:DataTable({
	Name = "Benchmark 200",
	MaxRows = 12,
	SortBy = "Score",
	SortDescending = true,
	ActionWidth = 52,
	MinColumnWidth = 78,
	Columns = {
		{ Key = "Name", Label = "PLAYER", Weight = 2 },
		{ Key = "Score", Label = "SCORE", Weight = 1.2, Align = "right", Format = "number" },
		{
			Key = "Ping",
			Label = "PING",
			Weight = 1,
			Align = "right",
			Format = function(value)
				return tostring(math.floor(value + 0.5)) .. " ms"
			end,
		},
		{
			Key = "Status",
			Label = "STATUS",
			Weight = 1.2,
			Color = function(value)
				return STATUS_COLORS[value] or Color3.fromRGB(200, 200, 200)
			end,
		},
		{ Key = "Region", Label = "REGION", Weight = 1 },
		{ Key = "Load", Label = "LOAD", Weight = 1, Align = "right", Format = "percent" },
	},
	Actions = {
		{ Label = "View", Callback = function() end },
		{ Label = "Flag", Callback = function() end },
		{
			Label = "Kick",
			Callback = function(id)
				benchTable:RemoveRow(id)
			end,
		},
	},
})

benchTable:SetRows(makeRows(0))

-- Two tiny tables for the action-cap regression: four buttons fit at the
-- default cap, five need MaxActions = 5.
local actionRows = {
	{ id = "a", Name = "Alpha", Status = "Open" },
	{ id = "b", Name = "Bravo", Status = "Closed" },
}
local fourLabels = { "A1", "A2", "A3", "A4" }
local fiveLabels = { "B1", "B2", "B3", "B4", "B5" }

local fourTable = controlSection:DataTable({
	Name = "Actions 4",
	MaxRows = 4,
	Columns = {
		{ Key = "Name", Label = "NAME", Weight = 2 },
		{ Key = "Status", Label = "STATUS" },
	},
	Actions = {
		{ Label = "A1", Callback = function() end },
		{ Label = "A2", Callback = function() end },
		{ Label = "A3", Callback = function() end },
		{ Label = "A4", Callback = function() end },
	},
})
fourTable:SetRows(actionRows)

local fiveTable = controlSection:DataTable({
	Name = "Actions 5",
	MaxRows = 4,
	MaxActions = 5,
	Columns = {
		{ Key = "Name", Label = "NAME", Weight = 2 },
		{ Key = "Status", Label = "STATUS" },
	},
	Actions = {
		{ Label = "B1", Callback = function() end },
		{ Label = "B2", Callback = function() end },
		{ Label = "B3", Callback = function() end },
		{ Label = "B4", Callback = function() end },
		{ Label = "B5", Callback = function() end },
	},
})
fiveTable:SetRows(actionRows)

-- == 3. HELPERS ============================================================
local function elapsedMs(callback, iterations)
	iterations = iterations or 1
	local start = os.clock()
	for index = 1, iterations do
		callback(index)
	end
	return (os.clock() - start) * 1000
end

local function emptyStats()
	return {
		RowsCreated = 0,
		RowRebinds = 0,
		ColumnBarsBuilt = 0,
		PoolSize = 0,
		ActiveRows = 0,
		RowCount = 0,
		VisibleRows = 0,
	}
end

local function stats()
	return benchTable:GetDebugStats() or emptyStats()
end

local function delta(before, after, key)
	return (after[key] or 0) - (before[key] or 0)
end

local function findPopup(title)
	for _, child in ipairs(window.PopUpsFolder:GetChildren()) do
		if child:IsA("CanvasGroup") then
			for _, descendant in ipairs(child:GetDescendants()) do
				if descendant:IsA("TextLabel") and descendant.Text == title then
					return child
				end
			end
		end
	end
	return nil
end

local function countActionLabels(popup, labels)
	local counts = {}
	for _, label in ipairs(labels) do
		counts[label] = 0
	end
	if not popup then
		return counts
	end
	for _, descendant in ipairs(popup:GetDescendants()) do
		if descendant:IsA("TextButton") and counts[descendant.Text] ~= nil then
			counts[descendant.Text] += 1
		end
	end
	return counts
end

local function labelSummary(counts, labels)
	local parts = {}
	for _, label in ipairs(labels) do
		parts[#parts + 1] = label .. "=" .. tostring(counts[label] or 0)
	end
	return table.concat(parts, " ")
end

-- == 4. RUN ================================================================
local running = false

local function runBenchmark()
	if running then
		return
	end
	running = true
	resultsConsole:Clear()

	report(string.format("DataTable benchmark: %d rows, 6 columns, 3 actions", ROW_COUNT))

	benchTable:SetRows(makeRows(0))
	benchTable:ResetDebugStats()

	-- Cold open includes popup construction, pooled row creation and the first
	-- column bar. This is the worst case.
	local start = os.clock()
	benchTable:Open()
	local openMs = (os.clock() - start) * 1000
	local afterOpen = stats()
	report(
		string.format(
			"Open (cold)        %8.2f ms | rows created %d | column bars %d",
			openMs,
			afterOpen.RowsCreated,
			afterOpen.ColumnBarsBuilt
		)
	)

	task.wait(0.15)

	-- Identical data must be a no-op: no row rebuild, no column bar rebuild.
	local before = stats()
	local noopMs = elapsedMs(function()
		benchTable:SetRows(makeRows(0))
	end, 5) / 5
	local after = stats()
	report(
		string.format(
			"SetRows (no-op)    %8.2f ms | rows created +%d | column bars +%d",
			noopMs,
			delta(before, after, "RowsCreated"),
			delta(before, after, "ColumnBarsBuilt")
		)
	)

	-- Two changed fields: the diff should reuse every row frame.
	local changed = makeRows(0)
	changed[1].Ping = 999
	changed[100].Ping = 999
	before = stats()
	local diffMs = elapsedMs(function()
		benchTable:SetRows(changed)
	end)
	after = stats()
	report(
		string.format(
			"SetRows (diff)     %8.2f ms | rows created +%d | column bars +%d",
			diffMs,
			delta(before, after, "RowsCreated"),
			delta(before, after, "ColumnBarsBuilt")
		)
	)

	local ids = {}
	for _, row in ipairs(makeRows(0)) do
		ids[#ids + 1] = row.id
	end

	-- Ping is not the sort key, so UpdateRow repaints one live frame per row.
	before = stats()
	local updateTotal = elapsedMs(function(index)
		benchTable:UpdateRow(ids[index], { Ping = 20 + index % 130 })
	end, ROW_COUNT)
	after = stats()
	report(
		string.format(
			"UpdateRow x%d     %8.2f ms total | %.3f ms avg | rows created +%d",
			ROW_COUNT,
			updateTotal,
			updateTotal / ROW_COUNT,
			delta(before, after, "RowsCreated")
		)
	)

	before = stats()
	local colorTotal = elapsedMs(function(index)
		local color = if index % 2 == 0 then Color3.fromRGB(96, 165, 250) else Color3.fromRGB(74, 200, 120)
		benchTable:SetRowColor(ids[index], color)
	end, ROW_COUNT)
	after = stats()
	report(
		string.format(
			"SetRowColor x%d    %8.2f ms total | %.3f ms avg | rows created +%d",
			ROW_COUNT,
			colorTotal,
			colorTotal / ROW_COUNT,
			delta(before, after, "RowsCreated")
		)
	)

	before = stats()
	local selectTotal = elapsedMs(function(index)
		benchTable:SetSelected(ids[index % 2 + 1])
	end, ROW_COUNT)
	after = stats()
	benchTable:ClearSelected()
	report(
		string.format(
			"SetSelected x%d    %8.2f ms total | %.3f ms avg | rows created +%d",
			ROW_COUNT,
			selectTotal,
			selectTotal / ROW_COUNT,
			delta(before, after, "RowsCreated")
		)
	)

	-- Direct query application measures the work that happens after the
	-- 0.12s typing debounce, with the pooled frames already in place.
	before = stats()
	local searchTotal = elapsedMs(function(index)
		benchTable:SetSearchQuery(if index % 2 == 0 then "" else "Player 1")
	end, 20)
	after = stats()
	benchTable:SetSearchQuery("")
	report(
		string.format(
			"Search apply x20   %8.2f ms total | %.3f ms avg | rows created +%d",
			searchTotal,
			searchTotal / 20,
			delta(before, after, "RowsCreated")
		)
	)

	before = stats()
	local sortTotal = elapsedMs(function(index)
		benchTable:SetSort(if index % 2 == 0 then "Name" else "Score", index % 2 == 0)
	end, 10)
	after = stats()
	benchTable:SetSort("Score", true)
	report(
		string.format(
			"Sort x10           %8.2f ms total | %.3f ms avg | rows created +%d | column bars +%d",
			sortTotal,
			sortTotal / 10,
			delta(before, after, "RowsCreated"),
			delta(before, after, "ColumnBarsBuilt")
		)
	)

	-- Theme changes restamp bindings; the table must not rebuild any rows.
	local originalTheme = window._themeName or "Umbral"
	local otherTheme = if originalTheme == "Linen" then "Umbral" else "Linen"
	before = stats()
	local themeMs = elapsedMs(function()
		window:SetTheme(otherTheme)
	end)
	task.wait(0.25)
	window:SetTheme(originalTheme)
	task.wait(0.25)
	after = stats()
	report(
		string.format(
			"Theme switch       %8.2f ms call | rows created +%d | column bars +%d",
			themeMs,
			delta(before, after, "RowsCreated"),
			delta(before, after, "ColumnBarsBuilt")
		)
	)

	start = os.clock()
	benchTable:Close()
	local closeMs = (os.clock() - start) * 1000
	report(string.format("Close              %8.2f ms call", closeMs))
	task.wait(0.4)

	-- Warm open: the popup and its row pool already exist.
	before = stats()
	start = os.clock()
	benchTable:Open()
	local warmMs = (os.clock() - start) * 1000
	after = stats()
	report(
		string.format(
			"Open (warm)        %8.2f ms | rows created +%d | column bars +%d",
			warmMs,
			delta(before, after, "RowsCreated"),
			delta(before, after, "ColumnBarsBuilt")
		)
	)
	task.wait(0.15)
	benchTable:Close()
	task.wait(0.4)

	-- Action-cap regression: each row should render every supplied button.
	fourTable:Open()
	task.wait(0.1)
	local fourPopup = findPopup("Actions 4")
	local fourCounts = countActionLabels(fourPopup, fourLabels)
	fourTable:Close()
	task.wait(0.4)
	local fourOk = true
	for _, label in ipairs(fourLabels) do
		if fourCounts[label] ~= 2 then
			fourOk = false
		end
	end
	report(
		string.format(
			"Actions 4 visible  %s | %s",
			if fourOk then "PASS" else "FAIL",
			labelSummary(fourCounts, fourLabels)
		)
	)

	fiveTable:Open()
	task.wait(0.1)
	local fivePopup = findPopup("Actions 5")
	local fiveCounts = countActionLabels(fivePopup, fiveLabels)
	fiveTable:Close()
	task.wait(0.4)
	local fiveOk = true
	for _, label in ipairs(fiveLabels) do
		if fiveCounts[label] ~= 2 then
			fiveOk = false
		end
	end
	report(
		string.format(
			"Actions 5 visible  %s | %s",
			if fiveOk then "PASS" else "FAIL",
			labelSummary(fiveCounts, fiveLabels)
		)
	)

	report("Done. Timings are per-run os.clock() measurements.")
	running = false
end

controlSection:Paragraph({
	Title = "Measured, not guessed",
	Description = "The benchmark opens the 200-row table, sweeps the incremental row methods, filters, sorts and switches theme, then reports row-frame creation deltas from GetDebugStats.",
})

controlSection:Button({
	Name = "Run benchmark",
	Callback = runBenchmark,
})

task.delay(1, function()
	runBenchmark()
end)
