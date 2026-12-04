--[[
============================================================================
  Aetheris  ·  Full Component Demo  (example/Aetheris_Test.client.luau)
============================================================================

  A living showcase of the ENTIRE Aetheris UI library. Every element the
  library exposes is created at least once here.

  What it demonstrates
  --------------------
    Window API : CreateWindow, :Tab, :Divider, :SetTheme, :Alert, :Error,
                 :Toast, :UINotification, :DropdownPopUp,
                 :ColorPickerPopUp, :Popover, :Destroy
    Layout     : Tabs, Left/Right Sections
    Components : Toggle, Slider, Keybind, TextInput, Stepper, RadioButtonGroup
                 (+ RadioButton), Dropdown, ColorPicker, Status, ProgressBar,
                 Button, Label, Paragraph, Divider, Video, LiveStat, Console,
                 CodeView, DataTable, Graph
    Security   : AETHERIS_SECUREMODE (gethui/CoreGui parenting + UUID rename)
    API        : SetName, SetVisible/GetVisible, Destroy,
                 and Status:AddEntry/SetEntry/SetEntries

  How to run
  ----------
    Drop this LocalScript into StarterPlayerScripts, or paste it into the
    command bar while the game is running. No pre-built assets required.
============================================================================
]]

-- == 0. LIBRARY BOOTSTRAP ==================================================
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")

-- Use a local ReplicatedStorage.Aetheris when the .rbxm is installed, otherwise
-- pull the latest release. FindFirstChild matters here: WaitForChild yields
-- forever when the model is absent (the usual executor case), so the fallback
-- would never run and no UI would appear.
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

-- A missing icon key falls back to the crosshair icon so a typo'd name can't crash the demo.
local function ico(name)
	return Icons[name] or Icons.crosshair
end

-- The health bar binds when the character is available; the window must not
-- wait for CharacterAdded, or the whole UI is delayed by the spawn.
local localPlayer = Players.LocalPlayer

-- == 1. CREATE THE MAIN WINDOW =============================================
-- CreateWindow is the preferred entry point; the theme name sets the starting theme.
-- The aurora behind the window uses the glow texture in Constants.AuroraGlow (tinted
-- per theme) - swap in your own neutral glow PNG, or pass nil for the fallback:
-- Aetheris.SetAuroraTexture("rbxassetid://0")
local window, windowError = Aetheris:CreateWindow({
	Title = "Aetheris",
	-- Up to 3 tag pills under the description. A plain string uses theme colours; a
	-- table pins explicit colours, override-locked so theme switches leave them alone.
	Tags = {
		{
			Name = "v0.2.0",
			BackgroundColor = Color3.fromRGB(217, 119, 6),
			TextColor = Color3.fromRGB(255, 255, 255),
			AccentColor = Color3.fromRGB(255, 221, 109),
		},
		{
			Name = "build",
			BackgroundColor = Color3.fromRGB(9, 52, 145),
			TextColor = Color3.fromRGB(255, 255, 255),
			AccentColor = Color3.fromRGB(167, 206, 255),
		},
		{
			Name = "DEMO",
			BackgroundColor = Color3.fromRGB(6, 119, 47),
			TextColor = Color3.fromRGB(255, 255, 255),
			AccentColor = Color3.fromRGB(149, 255, 188),
		},
	},
	Theme = "Alabaster", -- any name from ThemeDefinitions ("Default" still aliases the launch theme)
	-- Shown in the changelog popup; the stored ChangelogVersion decides whether
	-- the popup auto-opens (it stamps itself the first time it actually shows).
	Version = "1.2.0",
	Changelog = {
		-- Optional per entry: Icon (Icons key) and Tint
		-- (blue/purple/teal/orange/red/yellow); entries cycle tints when omitted.
		{
			Title = "Example changelog",
			Description = "This list is the script's own release notes. Leave Version and Changelog out to skip the popup entirely.",
			Icon = "rocket",
			Tint = "purple",
		},
		{
			Title = "Icons and tints",
			Description = "Every entry takes an optional Icon key and Tint name; without them the popup cycles through the tints.",
			Icon = "sparkles",
			Tint = "teal",
		},
	},
	AnimationStyle = "Smooth", -- "Smooth" | "Snappy"
	DragStyle = "Smooth", -- "Smooth" (glides) | "Instant" (snaps)
	MinimizeKey = "LeftControl",
	AETHERIS_SECUREMODE = false, -- true parents via gethui/CoreGui and renames to a UUID
	KeySystem = {
		-- "stub" accepts anything in Keys (or any key if Keys is omitted). Swap in a real
		-- service (platoboost/panda + ServiceId), or add Key = "MYKEY" for a static key.
		API = {
			{ Type = "stub", Keys = { "TEST" }, Link = "https://example.com/getkey" },
		},
		SaveKey = true,
		-- Discord = "https://discord.gg/invite", -- copy-link card on the key screen
		-- Discord = { Link = "https://discord.gg/invite", Id = "123456789" }, -- + live counts
	},
	SettingsPages = { -- extra pages shown in the Settings tab
		{
			Name = "Keybinds",
			Icon = ico("keyboard"),
			-- Dummy content exercising the custom-page pipeline. NOTE: Build runs DURING
			-- CreateWindow, so it can't use popup helpers (openDropdown, notify...) defined later.
			Build = function(window, tab)
				local move = tab:Section({ Name = "Movement" })
				move:Keybind({ Name = "Jump", Default = "Space", Callback = function() end })
				move:Keybind({ Name = "Crouch", Default = "LeftControl", Callback = function() end })
				move:Keybind({ Name = "Sprint", Default = "LeftShift", Callback = function() end })

				move:Divider({ Padding = 10 })
				move:Toggle({ Name = "Toggle Sprint", Default = false, Callback = function() end })

				local combat = tab:Section({ Name = "Combat" })
				combat:Keybind({ Name = "Aim", Default = "Q", Callback = function() end })
				combat:Keybind({ Name = "Reload", Default = "R", Callback = function() end })
				combat:Label({
					Text = "Dummy keybind page built via the Build callback.",
					ShowContainer = false,
					ShowStroke = false,
				})
			end,
		},
		{
			Name = "Macros",
			Icon = ico("mouse-pointer-click"),
			Build = function(window, tab)
				local list = tab:Section({ Name = "Recorded Macros" })
				list:Paragraph({
					Title = "Macros",
					Description = "Sample custom settings page. Everything here is a real Aetheris component, stacked in one column.",
				})
				list:Divider({ Padding = 10 })
				list:Label({
					Text = "No macros recorded yet.",
					FontWeight = "SemiBold",
					ShowContainer = false,
					ShowStroke = false,
				})

				local timing = tab:Section({ Name = "Timing" })
				timing:Slider({
					Name = "Loop Delay",
					Min = 0,
					Max = 100,
					Default = 25,
					Precision = 0,
					Callback = function() end,
				})
				timing:Stepper({
					Name = "Repeat Count",
					Min = 1,
					Max = 50,
					Default = 5,
					Step = 1,
					Integer = true,
					Callback = function() end,
				})
				timing:Toggle({ Name = "Loop Forever", Default = true, Callback = function() end })
				timing:Button({
					Name = "Record Macro",
					Callback = function()
						print("[Demo] Record Macro")
					end,
				})
			end,
		},
	},
	DefaultSettingsPage = "Themes",
})

-- CreateWindow returns nil when the key screen is dismissed before a key is
-- accepted. Without this guard the next line indexes nil and the demo errors.
if not window then
	warn("[Aetheris Demo] Window was not created:", windowError or "unknown reason")
	return
end

-- == 2. CREATE THE TABS ====================================================
-- window:Tab(name, icon) adds a sidebar page; window:Divider() adds a thin separator.
local homeTab = window:Tab("Home", ico("home"))
local controlsTab = window:Tab("Controls", ico("sliders-horizontal"))
local inputsTab = window:Tab("Inputs", ico("list"))
local feedbackTab = window:Tab("Feedback", ico("bell"))
local mediaTab = window:Tab("Media", ico("play"))
local statsTab = window:Tab("Stats", ico("chart-line"))
window:Divider()
local settingsTab = window:Tab("Settings", ico("settings"))
-- Deliberately more tabs than fit: the minimize pill scrolls past seven, and
-- these prove the hover-scaled buttons no longer clip at the strip edges.
local farmTab = window:Tab("Farm", ico("sprout"))
local followTab = window:Tab("Follow", ico("users"))
local spotsTab = window:Tab("Spots", ico("map-pin"))
local extraTab = window:Tab("Extra", ico("box"))
local benchTab = window:Tab("Benchmark", ico("gauge"))

-- =========================================================================
--  3. HOME TAB  -  Paragraph, Label, Divider, Button
-- =========================================================================
local heroSection = homeTab:Section({ Name = "Welcome", Side = "Left" })

-- Paragraph: a titled block of descriptive text.
heroSection:Paragraph({
	Title = "Aetheris Component Showcase",
	Description = "Every element the library offers, on one screen.\nSwitch tabs on the sidebar, tweak the settings, and watch the theme engine repaint everything live.",
})

-- Divider: a horizontal rule. Pass Color to tint it (defaults to the theme).
heroSection:Divider()

-- Label: single-line text. ShowContainer/ShowStroke toggle its card styling.
heroSection:Label({
	Text = "Plain label - no container, no stroke",
	ShowContainer = false,
	ShowStroke = false,
})

heroSection:Label({
	Text = "Bold label with container",
	FontWeight = "Bold",
})

heroSection:Divider({ Color = Color3.fromRGB(108, 140, 255) })

local actionSection = homeTab:Section({ Name = "Actions", Side = "Right" })

actionSection:Button({
	Name = "Do The Thing",
	Callback = function()
		print("[Demo] Button clicked")
	end,
})

-- A button that fires the full UINotification modal (confirm/cancel dialog).
actionSection:Button({
	Name = "Open UINotification",
	Callback = function()
		window:UINotification({
			Title = "Delete Save?",
			Description = "This action cannot be undone.",
			ConfirmText = "Delete",
			CancelText = "Keep",
			OnConfirm = function()
				print("[Demo] UINotification confirmed")
			end,
			OnCancel = function()
				print("[Demo] UINotification cancelled")
			end,
		})
	end,
})

actionSection:Button({
	Name = "Send a toast",
	Callback = function()
		window:Toast({
			Title = "Hello!",
			Description = "This is a variable notification with an action.",
			Duration = 6,
			ShowBackground = true,
			Actions = {
				{
					Text = "Nice",
					Callback = function()
						print("[Demo] toast action")
					end,
				},
			},
		})
	end,
})

-- Popover: a small non-modal menu anchored to a GuiObject, a Vector2 or a
-- world position. One is open at a time; outside clicks and Escape close it.
actionSection:Button({
	Name = "Open anchored popover",
	Callback = function()
		window:Popover({
			Title = "Quick actions",
			Anchor = actionSection.Frame,
			Offset = Vector2.new(16, 48),
			Width = 240,
			Items = {
				{
					Label = "Refresh data",
					Description = "Reload the current page.",
					Icon = "refresh-cw",
					Callback = function()
						print("[Demo] Popover refresh")
					end,
				},
				{
					Label = "Copy invite",
					Icon = "copy",
					Callback = function()
						print("[Demo] Popover copy")
					end,
				},
				{
					Label = "Unavailable",
					Description = "Disabled entries ignore clicks.",
					Icon = "lock",
					Disabled = true,
				},
			},
			OnClose = function()
				print("[Demo] Popover closed")
			end,
		})
	end,
})

-- =========================================================================
--  3a. SECURE MODE / COMPONENT API
-- =========================================================================
-- Every component shares the same public surface:
--   SetName      - change the displayed label
--   SetVisible   - show or hide the component's root
--   GetVisible   - current visibility
--   Destroy      - tear the component down
-- Status also exposes per-entry updates: AddEntry / SetEntry / SetEntries.
local apiSection = homeTab:Section({ Name = "Secure Mode / API", Side = "Right" })

local apiLabel = apiSection:Label({
	Text = "API target - drive me with the buttons",
	ShowContainer = false,
	ShowStroke = false,
})

local apiStatus = apiSection:Status({
	Name = "Live status",
	Entries = {
		{ "info", "Ready", "green" },
	},
})

apiSection:Button({
	Name = "Rename (SetName)",
	Callback = function()
		apiLabel:SetName("SetName @ " .. os.date("%H:%M:%S"))
	end,
})

apiSection:Button({
	Name = "Hide / Show (SetVisible)",
	Callback = function()
		apiLabel:SetVisible(not apiLabel:GetVisible())
	end,
})

apiSection:Button({
	Name = "Append entry (Status:AddEntry)",
	Callback = function()
		apiStatus:AddEntry("info", "Hi again @ " .. os.date("%H:%M:%S"), "green")
	end,
})

apiSection:Button({
	Name = "Update entry + colour (Status:SetEntry)",
	Callback = function()
		local flipping = apiStatus:GetEntry("info") ~= nil and apiStatus:GetEntry("info"):find("nominal") ~= nil
		if flipping then
			apiStatus:SetEntry("info", "CPU usage high", "orange")
		else
			apiStatus:SetEntry("info", "All systems nominal", "green")
		end
	end,
})

apiSection:Button({
	Name = "Destroy label (Destroy)",
	Callback = function()
		apiLabel:Destroy()
	end,
})

-- =========================================================================
--  3b. STATS TAB  -  LiveStat readouts (left) + the buttons that drive them (right)
-- =========================================================================
-- LiveStat shows ONE number driven via :Set(number). Two shapes: Size = "Full" (92px
-- card) or "Compact" (42px row). Its accent spin auto-pauses off-screen like the sliders.

local statSection = statsTab:Section({ Name = "Readouts", Side = "Left" })

local scoreStat = statSection:LiveStat({
	Name = "Score",
	Size = "Full",
	Icon = ico("trophy"),
	Value = 100,
})

local timeStat = statSection:LiveStat({
	Name = "Time",
	Size = "Compact",
	Icon = ico("clock"),
	Suffix = "s",
	Value = 0,
})

local statControls = statsTab:Section({ Name = "Controls", Side = "Right" })

-- Driving the value up vs down shows the count-up roll and accent direction change.
statControls:Button({
	Name = "Set Score = 100",
	Callback = function()
		scoreStat:Set(100)
	end,
})
statControls:Button({
	Name = "Set Score = 2500",
	Callback = function()
		scoreStat:Set(2500)
	end,
})
statControls:Button({
	Name = "Set Score = 40",
	Callback = function()
		scoreStat:Set(40)
	end,
})
statControls:Button({
	Name = "Tick Time",
	Callback = function()
		timeStat:Set(timeStat:Get() + 1)
	end,
})

-- =========================================================================
--  3c. DATA TABLE + GRAPH  -  live rows and a streaming line graph
-- =========================================================================
-- DataTable columns are weighted, never fixed-width: Weight 1 means an equal
-- share of the row, 2 twice the share. There is no Width option by design.
local tableSection = statsTab:Section({ Name = "Live Data", Side = "Left" })

local STATUS_COLORS = {
	Farming = Color3.fromRGB(74, 200, 120),
	Idle = Color3.fromRGB(200, 200, 200),
	Trade = Color3.fromRGB(96, 165, 250),
}

local demoTable
demoTable = tableSection:DataTable({
	Name = "Tracked Players",
	MaxRows = 6, -- popup grows to six rows, then the body scrolls
	SortBy = "Score", -- sort live: UpdateRow re-sorts automatically
	SortDescending = true,
	Columns = {
		{ Key = "Name", Label = "PLAYER", Weight = 2 },
		{ Key = "Score", Label = "SCORE", Weight = 1.4, Align = "right", Format = "number" },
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
			Weight = 1.3,
			Color = function(value)
				return STATUS_COLORS[value] or Color3.fromRGB(200, 200, 200)
			end,
		},
	},
	Action = {
		Label = "Kick",
		Callback = function(id, row)
			demoTable:RemoveRow(id)
			print("[Demo] DataTable kicked", row.Name)
		end,
	},
})

demoTable:SetRows({
	{ id = "alpha", Name = "Alpha", Score = 18450, Ping = 42, Status = "Farming" },
	{ id = "bravo", Name = "Bravo", Score = 9200, Ping = 87, Status = "Idle" },
	{ id = "charlie", Name = "Charlie", Score = 27800, Ping = 31, Status = "Trade" },
	{ id = "delta", Name = "Delta", Score = 5400, Ping = 120, Status = "Farming" },
	{ id = "echo", Name = "Echo", Score = 15100, Ping = 65, Status = "Idle" },
	{ id = "foxtrot", Name = "Foxtrot", Score = 7300, Ping = 98, Status = "Trade" },
})

-- A second table exercises row selection and the multi-button Actions form.
-- demoTable above keeps its single Action shorthand, which still works.
local recordsTable
recordsTable = tableSection:DataTable({
	Name = "Change Log",
	MaxRows = 5,
	Selectable = true,
	OnRowClick = function(id, row)
		print("[Demo] DataTable clicked", id, row.Name)
	end,
	OnSelectionChanged = function(id, row)
		print("[Demo] DataTable selected", id or "none", row and row.Name or "")
	end,
	Columns = {
		{ Key = "Name", Label = "ENTRY", Weight = 2 },
		{ Key = "Status", Label = "STATUS" },
	},
	Actions = {
		{
			Label = "Edit",
			Callback = function(id, row)
				print("[Demo] DataTable edit", id, row.Name)
			end,
		},
		{
			Label = "Flag",
			Callback = function(id)
				local color = recordsTable:GetRowColor(id)
				recordsTable:SetRowColor(id, color and nil or Color3.fromRGB(250, 204, 21))
			end,
		},
		{
			Label = "Copy",
			Callback = function(id, row)
				print("[Demo] DataTable copy", id, row.Name)
			end,
		},
		{
			Label = "Delete",
			Callback = function(id)
				recordsTable:RemoveRow(id)
			end,
		},
	},
})

recordsTable:SetRows({
	{ id = "rec_alpha", Name = "Alpha", Status = "Open" },
	{ id = "rec_bravo", Name = "Bravo", Status = "Closed" },
	{ id = "rec_charlie", Name = "Charlie", Status = "Open" },
})

-- Five actions need an explicit MaxActions; the default cap is four.
-- ActionWidth keeps the buttons legible while the columns keep their minimum.
local queueTable
queueTable = tableSection:DataTable({
	Name = "Queue (5 actions)",
	MaxRows = 4,
	MaxActions = 5,
	ActionWidth = 48,
	Columns = {
		{ Key = "Name", Label = "JOB", Weight = 2 },
		{ Key = "Priority", Label = "PRIORITY", Align = "right" },
		{ Key = "Status", Label = "STATUS" },
	},
	Actions = {
		{
			Label = "View",
			Callback = function(id, row)
				print("[Demo] Queue view", id, row.Name)
			end,
		},
		{
			Label = "Retry",
			Callback = function(id)
				queueTable:UpdateRow(id, { Status = "Retrying" })
			end,
		},
		{
			Label = "Pause",
			Callback = function(id)
				queueTable:UpdateRow(id, { Status = "Paused" })
			end,
		},
		{
			Label = "Skip",
			Callback = function(id)
				queueTable:UpdateRow(id, { Status = "Skipped" })
			end,
		},
		{
			Label = "Drop",
			Callback = function(id)
				queueTable:RemoveRow(id)
			end,
		},
	},
})

queueTable:SetRows({
	{ id = "job_1", Name = "Daily reward", Priority = 1, Status = "Queued" },
	{ id = "job_2", Name = "Inventory sync", Priority = 2, Status = "Queued" },
	{ id = "job_3", Name = "Teleport warmup", Priority = 3, Status = "Queued" },
})

local tableControls = statsTab:Section({ Name = "Data Controls", Side = "Right" })

tableControls:Button({
	Name = "Bump every score",
	Callback = function()
		for _, row in ipairs(demoTable:GetRows()) do
			-- UpdateRow patches fields and re-sorts against the active SortBy.
			demoTable:UpdateRow(row._id, { Score = row.Score + math.random(500, 4000) })
		end
	end,
})

tableControls:Button({
	Name = "Add a row",
	Callback = function()
		local id = "row_" .. tostring(os.clock())
		local statuses = { "Farming", "Idle", "Trade" }
		demoTable:AddRow({
			id = id,
			Name = "Guest",
			Score = math.random(1000, 20000),
			Ping = math.random(20, 150),
			Status = statuses[math.random(#statuses)],
		})
	end,
})

tableControls:Button({
	Name = "Highlight a row",
	Callback = function()
		local rows = demoTable:GetRows()
		if #rows > 0 then
			local pick = rows[math.random(#rows)]
			if demoTable:GetRowColor(pick._id) then
				demoTable:SetRowColor(pick._id, nil)
			else
				demoTable:SetRowColor(pick._id, Color3.fromRGB(96, 165, 250))
			end
		end
	end,
})

tableControls:Button({
	Name = "Select first record",
	Callback = function()
		local rows = recordsTable:GetRows()
		if #rows > 0 then
			recordsTable:SetSelected(rows[1]._id)
		end
	end,
})

tableControls:Button({
	Name = "Clear record selection",
	Callback = function()
		recordsTable:ClearSelected()
	end,
})

tableControls:Button({
	Name = "Sort by ping",
	Callback = function()
		local key, descending = demoTable:GetSort()
		local nextDescending = (key == "Ping") and not descending or false
		demoTable:SetSort("Ping", nextDescending)
	end,
})

-- Graph draws straight line segments (no bars) and interpolates between the
-- old and new values on every Push, so a live feed animates smoothly.
local graphSection = statsTab:Section({ Name = "Graph", Side = "Right" })

local graphSeed = {}
for index = 1, 18 do
	graphSeed[index] = 45 + math.sin(index * 0.55) * 18 + (index % 4) * 2
end

local demoGraph = graphSection:Graph({
	Name = "Throughput",
	Height = 130,
	MaxPoints = 40,
	Format = "number",
	Points = graphSeed,
})

local graphPaused = false
local graphTick = 0
local graphThread = task.spawn(function()
	while true do
		task.wait(1)
		if not graphPaused then
			graphTick += 1
			demoGraph:Push(50 + math.sin(graphTick * 0.4) * 25 + math.noise(graphTick * 0.3) * 14)
		end
	end
end)

graphSection:Button({
	Name = "Push spike",
	Callback = function()
		demoGraph:Push(165)
	end,
})

graphSection:Button({
	Name = "Pause / resume feed",
	Callback = function()
		graphPaused = not graphPaused
		print("[Demo] Graph feed paused:", graphPaused)
	end,
})

-- =========================================================================
--  4. CONTROLS TAB  -  Toggle, Slider, Keybind, TextInput, Stepper, Radio
-- =========================================================================

local switchSection = controlsTab:Section({ Name = "Switches", Side = "Left" })

-- Toggle: an on/off switch. `Default` sets the initial state.
switchSection:Toggle({
	Name = "Enable Feature",
	Default = true,
	Callback = function(state)
		print("[Demo] Toggle:", state)
	end,
})

-- Toggle with a confirmation prompt: when Confirm.Enabled, flipping the switch shows a modal.
switchSection:Toggle({
	Name = "Dangerous Toggle",
	Default = false,
	Confirm = {
		Enabled = true,
		Title = "Are you sure?",
		Description = 'This may cause <font color="#FF5555">performance issues</font>. Continue?',
		TitleColor = Color3.fromRGB(255, 100, 100),
		ConfirmText = "Yes, enable it",
		CancelText = "No, cancel",
	},
	Callback = function(state)
		print("[Demo] Dangerous toggle:", state)
	end,
})

local valueSection = controlsTab:Section({ Name = "Values", Side = "Left" })

-- Slider: numeric range. Precision = decimal places shown/stored.
valueSection:Slider({
	Name = "Smoothness",
	Min = 0,
	Max = 100,
	Default = 50,
	Precision = 1,
	Callback = function(v)
		print("[Demo] Slider:", v)
	end,
})

-- Stepper: an odometer value reel with +/- buttons; click the field to type a value.
-- Integer forces whole numbers, Step is the click increment.
valueSection:Stepper({
	Name = "Ammo Count",
	Min = 0,
	Max = 100,
	Default = 30,
	Step = 5,
	Integer = true,
	Callback = function(v)
		print("[Demo] Stepper:", v)
	end,
})

local textSection = controlsTab:Section({ Name = "Text", Side = "Right" })

-- Keybind: capture a keyboard key. Default is the starting key ("G").
textSection:Keybind({
	Name = "Primary Key",
	Default = "G",
	Callback = function(key)
		print("[Demo] Keybind:", key)
	end,
})

-- TextInput: free-form single-line text with a placeholder.
textSection:TextInput({
	Name = "Player Name",
	Placeholder = "Enter a name...",
	Default = "",
	Callback = function(text)
		print("[Demo] TextInput:", text)
	end,
})

-- RadioButtonGroup: mutually-exclusive choices - create the group, then add RadioButtons to it.
local choiceSection = controlsTab:Section({ Name = "Choices", Side = "Right" })
local radioGroup = choiceSection:RadioButtonGroup()
radioGroup:RadioButton({
	Name = "Option A",
	Default = true,
	Callback = function()
		print("[Demo] Radio A")
	end,
})
radioGroup:RadioButton({
	Name = "Option B",
	Callback = function()
		print("[Demo] Radio B")
	end,
})
radioGroup:RadioButton({
	Name = "Option C",
	Callback = function()
		print("[Demo] Radio C")
	end,
})

-- =========================================================================
--  5. INPUTS TAB  -  Dropdown, ColorPicker
-- =========================================================================
local dropdownItems = {
	{ name = "Apple", icon = ico("apple"), value = "apple" },
	{ name = "Banana", icon = ico("banana"), value = "banana" },
	{ name = "Orange", icon = ico("orange"), value = "orange" },
	{ name = "Grapes", icon = ico("grapes"), value = "grapes" },
	{ name = "Strawberry", icon = ico("strawberry"), value = "strawberry" },
	{ name = "Watermelon", icon = ico("watermelon"), value = "watermelon" },
}

local dropSection = inputsTab:Section({ Name = "Dropdowns", Side = "Left" })

-- Dropdown, single-select (MaxItemsChoosable = 1). Opens a themed popup.
dropSection:Dropdown({
	Name = "Favourite Fruit",
	Items = dropdownItems,
	Default = { "apple" },
	MaxItemsChoosable = 1,
	Placeholder = "Pick one...",
	Callback = function(selected)
		if selected[1] then
			print("[Demo] Dropdown (single):", selected[1].name)
		end
	end,
})

dropSection:Dropdown({
	Name = "Snack Selection (max 2)",
	Items = dropdownItems,
	Default = { "apple", "banana" },
	MaxItemsChoosable = 2,
	Placeholder = "Pick up to two...",
	Callback = function(selected)
		local names = {}
		for _, item in ipairs(selected) do
			table.insert(names, item.name)
		end
		print("[Demo] Dropdown (multi):", table.concat(names, ", "))
	end,
})

-- Dropdown, uncapped multi-select (omit MaxItemsChoosable).
dropSection:Dropdown({
	Name = "Fruit Salad (any amount)",
	Items = dropdownItems,
	Default = {},
	Placeholder = "Choose freely...",
	Callback = function(selected)
		print("[Demo] Dropdown (uncapped):", #selected, "items")
	end,
})

local colorSection = inputsTab:Section({ Name = "Colors", Side = "Right" })

-- ColorPicker: opens a themed colour-picker popup.
colorSection:ColorPicker({
	Name = "Accent Colour",
	Default = Color3.fromRGB(108, 140, 255),
	Callback = function(color, alpha)
		print("[Demo] ColorPicker:", color, "alpha", alpha)
	end,
})

colorSection:ColorPicker({
	Name = "Crosshair Colour",
	Default = Color3.fromRGB(255, 80, 80),
	Alpha = 180,
	Callback = function(color, alpha)
		print("[Demo] ColorPicker 2:", color, "alpha", alpha)
	end,
})

-- =========================================================================
--  6. FEEDBACK TAB  -  Status, ProgressBar, Notifications, Video
-- =========================================================================
local statusSection = feedbackTab:Section({ Name = "System Status", Side = "Left" })

-- Status: a list of { kind, text, color } entries; color is a name ("green"/"orange"/"red") or Color3.
statusSection:Status({
	Name = "Diagnostics",
	Entries = {
		{ "info", "All systems nominal", "green" },
		{ "alert", "CPU usage high", "orange" },
		{ "error", "Cache miss detected", "red" },
		{ "custom", "Custom-tinted entry", Color3.fromRGB(255, 200, 100) },
	},
})

local progressSection = feedbackTab:Section({ Name = "Progress", Side = "Left" })

-- ProgressBar bound to the local player's health. Animate tweens the fill.
local healthBar = progressSection:ProgressBar({
	Name = "Health",
	MinValue = 0,
	MaxValue = 100,
	Value = 100,
	Color = Color3.fromRGB(255, 60, 60),
	ShowPercentage = true,
	ShowFraction = true,
	Animate = true,
})

-- Bind to the current or next humanoid without blocking UI creation.
local function bindHealth(humanoid)
	healthBar:SetValue(humanoid.Health)
	humanoid.HealthChanged:Connect(function(hp)
		healthBar:SetValue(hp)
	end)
end
do
	local character = localPlayer.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		bindHealth(humanoid)
	end
end
localPlayer.CharacterAdded:Connect(function(character)
	bindHealth(character:WaitForChild("Humanoid"))
end)

progressSection:ProgressBar({
	Name = "Download",
	MinValue = 0,
	MaxValue = 100,
	Value = 42,
	ShowPercentage = true,
	Animate = false,
})

local toastSection = feedbackTab:Section({ Name = "Notifications", Side = "Right" })

toastSection:Button({
	Name = "Alert",
	Callback = function()
		window:Alert({ Title = "Alert", Description = "This is an alert notification.", Duration = 4 })
	end,
})

toastSection:Button({
	Name = "Error",
	Callback = function()
		window:Error({ Title = "Error", Description = "Something went wrong.", Duration = 4 })
	end,
})

toastSection:Button({
	Name = "Rich Toast",
	Callback = function()
		window:Toast({
			Title = "Update available",
			Description = "Version 2.0 is ready to install.",
			Duration = 8,
			Icon = ico("download"),
			IconColor = Color3.fromRGB(96, 165, 250),
			GradientColor = Color3.fromRGB(139, 92, 246),
			ShowBackground = true,
			Actions = {
				{
					Text = "Install",
					Callback = function()
						print("[Demo] Install")
					end,
				},
				{
					Text = "Later",
					Callback = function()
						print("[Demo] Later")
					end,
				},
			},
		})
	end,
})

-- =========================================================================
--  7. MEDIA TAB  -  Video
-- =========================================================================
local mediaSection = mediaTab:Section({ Name = "Video Player", Side = "Left" })

-- Video: embeds a Roblox VideoFrame. Loop repeats; Height is in pixels.
mediaSection:Video({
	VideoId = "rbxassetid://5670794788",
	Loop = true,
	Height = 90,
})

mediaSection:Paragraph({
	Title = "Video Element",
	Description = "The Video component wraps a VideoFrame with the library's stroke, rounding and shadow styling, all theme-aware.",
})

-- Carousel: stacked image/video pages, hard max 5. Clicking the media
-- crossfades to the next page. Pages also auto-advance every 4s
-- (Interval / AutoAdvance = false to change). The indicator capsule tracks
-- the current page — its pill fills with the video's playback progress (or
-- the dwell countdown for images), and off-view videos pause to save decode.
mediaSection:Carousel({
	{ "rbxassetid://92458734285074", "image" },
	{ "rbxassetid://5670794788", "video" },
	{ "rbxassetid://11094025229", "image" },
})

-- Viewport: renders a live character clone; Framing picks the camera crop.
-- Omitting `Info` hides the side labels (viewport centres and widens into the
-- freed space); the health bar hugs the viewport's right edge unless
-- HealthBar = false.
local viewportDemo = mediaSection:Viewport({
	Player = Players.LocalPlayer,
	Rotate = true,
	Framing = "UpperBody",
	Height = 170,
	Info = {
		{ Caption = "USERNAME", Key = "Name" },
		{ Caption = "USER ID", Key = "UserId" },
		{ Caption = "SESSION", Text = "live" },
	},
})

local framingModes = { "Full", "UpperBody", "Torso", "Head" }
local framingIndex = 2

mediaSection:Button({
	Name = "Cycle framing",
	Callback = function()
		framingIndex = framingIndex % #framingModes + 1
		viewportDemo:SetFraming(framingModes[framingIndex])
	end,
})

local orbitOn = true
mediaSection:Button({
	Name = "Toggle rotation",
	Callback = function()
		orbitOn = not orbitOn
		viewportDemo:SetRotate(orbitOn)
	end,
})

mediaSection:Button({
	Name = "Re-bind player (SetPlayer)",
	Callback = function()
		viewportDemo:SetPlayer(Players.LocalPlayer)
	end,
})

-- Three more variants so the card's options are easy to compare.
local viewportVariants = mediaTab:Section({ Name = "Viewport Variants", Side = "Right" })

viewportVariants:Paragraph({
	Title = "Health bar",
	Description = "The bar beside each viewport fills from the bottom and shifts red to yellow to green with the bound character's humanoid health. HealthBar = false drops it entirely.",
})

-- Viewport-only: no `Info` table, so the label column is skipped and the view
-- widens and centres into the freed space. The health bar still hugs its edge.
viewportVariants:Viewport({
	Name = "Viewport only",
	Player = Players.LocalPlayer,
	Framing = "Full",
	Rotate = true,
	Height = 170,
})

-- Static 3/4 head shot, fixed text rows plus a suffixed live value, and no
-- side bar (HealthBar = false).
viewportVariants:Viewport({
	Name = "Static + custom rows",
	Player = Players.LocalPlayer,
	Framing = "Head",
	Rotate = false,
	Height = 150,
	HealthBar = false,
	Info = {
		{ Caption = "USERNAME", Key = "Name" },
		{ Caption = "ACCOUNT AGE", Key = "AccountAge", Suffix = " days" },
		{ Caption = "STATUS", Text = "in lobby" },
	},
})

-- Short card with the default four rows (Name, DisplayName, UserId, AccountAge):
-- an empty `Info` table keeps the standard fields.
viewportVariants:Viewport({
	Name = "Compact card",
	Player = Players.LocalPlayer,
	Framing = "Torso",
	Rotate = true,
	Height = 120,
	Info = {},
})

-- =========================================================================
--  8. SETTINGS TAB  -  live theme switcher
-- =========================================================================
local settingsSection = settingsTab:Section({ Name = "General", Side = "Left" })
settingsSection:Paragraph({
	Title = "Settings",
	Description = "The Settings tab also hosts the Themes card grid that the library builds automatically. Use the dropdown opposite to switch themes live and watch every element crossfade.",
})

-- Re-opens the changelog on demand: the popup only auto-opens once per
-- stored version, so this is how you preview it again while testing.
settingsSection:Button({
	Name = "Show changelog",
	Callback = function()
		if window.Changelog then
			window.Changelog:Show()
		else
			window:Toast({ Title = "Changelog", Description = "No Changelog entries were passed to CreateWindow." })
		end
	end,
})

local themeSection = settingsTab:Section({ Name = "Theme Switcher", Side = "Right" })
-- Build from the live ThemeDefinitions so the list can't go stale; "Base" is the merge fallback, not a theme.
local themeItems = {}
for name in pairs(Aetheris.ThemeDefinitions) do
	if name ~= "Base" then
		table.insert(themeItems, { name = name, value = name })
	end
end
table.sort(themeItems, function(a, b)
	return a.name < b.name
end)

themeSection:Dropdown({
	Name = "Theme",
	Items = themeItems,
	Default = { window._themeName or "Basalt" },
	MaxItemsChoosable = 1,
	Placeholder = "Select theme...",
	Callback = function(selected)
		if selected[1] then
			window:SetTheme(selected[1].value)
			print("[Demo] Theme ->", selected[1].value)
		end
	end,
})

-- =========================================================================
--  8b. CONSOLE  -  monospaced, self-scrolling log block (ported from Rayfield)
-- =========================================================================
-- A Console holds its height and scrolls inside itself so a growing log never pushes
-- the page down. Lines are pooled and recycled in a ring, so Append stays O(1).
local consoleSection = settingsTab:Section({ Name = "Console", Side = "Left" })

local demoConsole = consoleSection:Console({
	Name = "Output",
	Height = 140,
	Follow = true, -- pin to the newest line on Append
	MaxLines = 200, -- oldest lines roll off past this
	Text = "[Aetheris] Console ready.\nWaiting for output...",
	RichText = true, -- let the numbered lines dim the number, not the text
})

local consoleLine = 0
local consoleControls = settingsTab:Section({ Name = "Console Controls", Side = "Right" })

consoleControls:Button({
	Name = "Append a line",
	Callback = function()
		consoleLine += 1
		demoConsole:Append(string.format('<font transparency="0.55">%3d</font>  appended line', consoleLine))
	end,
})

consoleControls:Button({
	Name = "Append 25 lines",
	Callback = function()
		for _ = 1, 25 do
			consoleLine += 1
			demoConsole:Append(string.format('<font transparency="0.55">%3d</font>  burst line', consoleLine))
		end
	end,
})

consoleControls:Button({
	Name = "Set body",
	Callback = function()
		demoConsole:Set("[Aetheris] Body replaced via Set().\nSecond line.\nThird line.")
	end,
})

consoleControls:Button({
	Name = "Clear",
	Callback = function()
		demoConsole:Clear()
		consoleLine = 0
	end,
})

-- =========================================================================
--  8c. CODE VIEW  -  syntax-highlighted block, line numbers, optional editing
-- =========================================================================
-- View mode renders theme-tinted RichText; clicking swaps in a multiline TextBox when
-- Editable (re-highlighted on blur). OnCopy receives the content - wire setclipboard there.
local codeSection = settingsTab:Section({ Name = "CodeView", Side = "Left" })

local demoCode = codeSection:CodeView({
	Name = "Highlighted (view only)",
	Height = 190,
	Language = "lua",
	Text = [==[local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

-- Tracks the local player's respawn and re-applies their loadout.
local function onCharacter(character: Model)
	local humanoid = character:WaitForChild("Humanoid")
	humanoid.WalkSpeed = 16
	print(`spawned: {character.Name}`)
end

local player = Players.LocalPlayer
if player then
	player.CharacterAdded:Connect(onCharacter)
end]==],
	OnCopy = function(content)
		print("[Aetheris Demo] copy requested,", #content, "bytes")
	end,
})

local codeControls = settingsTab:Section({ Name = "CodeView Editable", Side = "Right" })

local demoCodeEdit = codeControls:CodeView({
	Name = "Click the code to edit",
	Height = 190,
	Language = "javascript",
	Editable = true,
	Text = [==[// Debounce a resize handler.
const debounce = (fn, ms = 150) => {
  let timer = null;
  return (...args) => {
    clearTimeout(timer);
    timer = setTimeout(() => fn(...args), ms);
  };
};

window.addEventListener("resize", debounce(() => {
  console.log("resized", window.innerWidth);
}));]==],
})

codeControls:Button({
	Name = "Replace text (SetText)",
	Callback = function()
		demoCodeEdit:SetText(`// Replaced at ${os.date("%H:%M:%S")}\nprint("edit me");`)
	end,
})

codeControls:Button({
	Name = "Swap language (SetLanguage)",
	Callback = function()
		local nextLang = if demoCodeEdit:GetContent():find("local") then "javascript" else "lua"
		demoCodeEdit:SetLanguage(nextLang)
		print("[Aetheris Demo] language ->", nextLang)
	end,
})

-- =========================================================================
--  8d. EXTRA TABS  -  filler pages that push the sidebar past the pill's fit
-- =========================================================================
-- Four more tabs than the seven the minimize pill shows at once, so the strip
-- always scrolls and the edge-clipping fix is visible at rest and on hover.
local function stubPage(tab, description)
	local section = tab:Section({ Name = tab.Name .. " Page", Side = "Left" })
	section:Paragraph({ Title = tab.Name, Description = description })
	section:Label({ Text = "Placeholder content — this page exists to test pill scrolling." })
end

stubPage(farmTab, "A stand-in farming page. Scroll the sidebar or the minimize pill to reach it.")
stubPage(followTab, "A stand-in follow page, kept clickable so tab switching and fades stay exercised.")
stubPage(spotsTab, "A stand-in teleport-spot page with no live logic behind the controls.")
stubPage(extraTab, "The last filler page; the pill should scroll cleanly to it without clipping.")

-- =========================================================================
--  8e. BENCHMARK TAB  -  DataTable hot-path timings and action-cap checks
-- =========================================================================
-- The old standalone benchmark window now lives here. Press "Run benchmark"
-- to measure the live DataTable paths; results stream into the console and
-- the Output window. Every number comes from os.clock() at run time.
local benchResults = benchTab:Section({ Name = "Results", Side = "Left" })
local benchControls = benchTab:Section({ Name = "Data Table", Side = "Right" })

local benchConsole = benchResults:Console({
	Name = "Benchmark output",
	Height = 320,
	Follow = true,
	MaxLines = 400,
	Text = "Run the benchmark to fill this panel.",
})

local function benchReport(line)
	benchConsole:Append(line)
	print("[Benchmark] " .. line)
end

local BENCH_ROW_COUNT = 200
local benchStatusNames = { "Farming", "Idle", "Trade", "Questing" }
local benchStatusColors = {
	Farming = Color3.fromRGB(74, 200, 120),
	Idle = Color3.fromRGB(200, 200, 200),
	Trade = Color3.fromRGB(96, 165, 250),
	Questing = Color3.fromRGB(250, 204, 21),
}
local benchRegionNames = { "NA", "EU", "ASIA", "SA" }

-- Deterministic so the no-op SetRows case really is identical data.
local function makeBenchRows(seed)
	seed = seed or 0
	local rows = {}
	for index = 1, BENCH_ROW_COUNT do
		rows[index] = {
			id = string.format("row_%03d", index),
			Name = string.format("Player %03d", index),
			Score = (index * 7919 + seed * 104729) % 50000 + 1000,
			Ping = 20 + (index * 37 + seed * 11) % 130,
			Status = benchStatusNames[(index + seed) % #benchStatusNames + 1],
			Region = benchRegionNames[(index * 3 + seed) % #benchRegionNames + 1],
			Load = (index * 13 + seed * 7) % 100,
		}
	end
	return rows
end

local benchTable
benchTable = benchControls:DataTable({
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
				return benchStatusColors[value] or Color3.fromRGB(200, 200, 200)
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

benchTable:SetRows(makeBenchRows(0))

-- Two tiny tables for the action-cap regression: four buttons fit at the
-- default cap, five need MaxActions = 5.
local benchActionRows = {
	{ id = "a", Name = "Alpha", Status = "Open" },
	{ id = "b", Name = "Bravo", Status = "Closed" },
}
local fourLabels = { "A1", "A2", "A3", "A4" }
local fiveLabels = { "B1", "B2", "B3", "B4", "B5" }

local fourTable = benchControls:DataTable({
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
fourTable:SetRows(benchActionRows)

local fiveTable = benchControls:DataTable({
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
fiveTable:SetRows(benchActionRows)

local function benchElapsedMs(callback, iterations)
	iterations = iterations or 1
	local start = os.clock()
	for index = 1, iterations do
		callback(index)
	end
	return (os.clock() - start) * 1000
end

local function benchEmptyStats()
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

local function benchStats()
	return benchTable:GetDebugStats() or benchEmptyStats()
end

local function benchDelta(before, after, key)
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

-- The popup body is the only scrolling frame that scrolls on both axes; the
-- header strip only scrolls horizontally.
local function findScrollingBody(popup)
	if not popup then
		return nil
	end
	for _, descendant in ipairs(popup:GetDescendants()) do
		if descendant:IsA("ScrollingFrame") and descendant.ScrollingDirection == Enum.ScrollingDirection.XY then
			return descendant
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

local benchRunning = false

local function runBenchmark()
	if benchRunning then
		return
	end
	benchRunning = true
	benchConsole:Clear()

	benchReport(string.format("DataTable stress benchmark: %d rows, 6 columns, 3 actions", BENCH_ROW_COUNT))

	benchTable:SetRows(makeBenchRows(0))
	benchTable:ResetDebugStats()

	-- Cold open includes popup construction, pooled row creation and the first
	-- column bar. Stats are read after the open tween settles so the pooled
	-- rows are guaranteed to exist before the counts are sampled.
	local start = os.clock()
	benchTable:Open()
	local openMs = (os.clock() - start) * 1000
	task.wait(0.15)
	local afterOpen = benchStats()
	benchReport(
		string.format(
			"Open (cold)        %8.2f ms | rows created %d | column bars %d",
			openMs,
			afterOpen.RowsCreated,
			afterOpen.ColumnBarsBuilt
		)
	)

	-- Scroll sweep: moving the body must recycle and rebind pooled rows without
	-- creating new ones. The signal runs synchronously, so the loop captures the
	-- viewport work rather than just the property writes.
	local before, after
	local benchPopup = findPopup("Benchmark 200")
	local benchBody = findScrollingBody(benchPopup)
	if benchBody then
		local stepCount = 40
		local canvasY = benchBody.AbsoluteCanvasSize.Y
		local viewportY = benchBody.AbsoluteSize.Y
		local maxY = math.max(0, canvasY - viewportY)
		if maxY <= 0 then
			maxY = math.max(0, (BENCH_ROW_COUNT - 12) * 34)
		end
		before = benchStats()
		local scrollTotal = benchElapsedMs(function(index)
			benchBody.CanvasPosition = Vector2.new(0, maxY * (index / stepCount))
		end, stepCount)
		benchBody.CanvasPosition = Vector2.new(0, 0)
		after = benchStats()
		benchReport(
			string.format(
				"Scroll x%d         %8.2f ms total | %.3f ms avg | rows created +%d | rebinds +%d",
				stepCount,
				scrollTotal,
				scrollTotal / stepCount,
				benchDelta(before, after, "RowsCreated"),
				benchDelta(before, after, "RowRebinds")
			)
		)
	else
		benchReport("Scroll             SKIP | popup body not found")
	end

	-- Identical data must be a no-op: no row rebuild, no column bar rebuild.
	before = benchStats()
	local noopMs = benchElapsedMs(function()
		benchTable:SetRows(makeBenchRows(0))
	end, 5) / 5
	after = benchStats()
	benchReport(
		string.format(
			"SetRows (no-op)    %8.2f ms | rows created +%d | column bars +%d",
			noopMs,
			benchDelta(before, after, "RowsCreated"),
			benchDelta(before, after, "ColumnBarsBuilt")
		)
	)

	-- Two changed fields: the diff should reuse every row frame.
	local changed = makeBenchRows(0)
	changed[1].Ping = 999
	changed[100].Ping = 999
	before = benchStats()
	local diffMs = benchElapsedMs(function()
		benchTable:SetRows(changed)
	end)
	after = benchStats()
	benchReport(
		string.format(
			"SetRows (diff)     %8.2f ms | rows created +%d | column bars +%d",
			diffMs,
			benchDelta(before, after, "RowsCreated"),
			benchDelta(before, after, "ColumnBarsBuilt")
		)
	)

	-- Full replacement: fresh ids force new row objects, a search-index rebuild
	-- and a complete viewport rebind on every pass.
	before = benchStats()
	local replaceTotal = benchElapsedMs(function(index)
		local rows = makeBenchRows(index)
		for rowIndex, row in ipairs(rows) do
			row.id = string.format("swap_%d_%03d", index, rowIndex)
		end
		benchTable:SetRows(rows)
	end, 5)
	after = benchStats()
	benchReport(
		string.format(
			"SetRows (replace)  %8.2f ms total | %.3f ms avg | rows created +%d",
			replaceTotal,
			replaceTotal / 5,
			benchDelta(before, after, "RowsCreated")
		)
	)
	benchTable:SetRows(makeBenchRows(0))

	local ids = {}
	for _, row in ipairs(makeBenchRows(0)) do
		ids[#ids + 1] = row.id
	end

	-- Ping is not the sort key, so UpdateRow repaints one live frame per row.
	before = benchStats()
	local updateTotal = benchElapsedMs(function(index)
		benchTable:UpdateRow(ids[index], { Ping = 20 + index % 130 })
	end, BENCH_ROW_COUNT)
	after = benchStats()
	benchReport(
		string.format(
			"UpdateRow x%d     %8.2f ms total | %.3f ms avg | rows created +%d",
			BENCH_ROW_COUNT,
			updateTotal,
			updateTotal / BENCH_ROW_COUNT,
			benchDelta(before, after, "RowsCreated")
		)
	)

	-- Updating the active sort key forces a re-sort and a full popup refresh,
	-- which is the expensive update path; a short pass is enough to expose it.
	local sortUpdateCount = 50
	before = benchStats()
	local sortUpdateTotal = benchElapsedMs(function(index)
		benchTable:UpdateRow(ids[index], { Score = 1000 + index })
	end, sortUpdateCount)
	after = benchStats()
	benchReport(
		string.format(
			"UpdateRow(sort) x%d %8.2f ms total | %.3f ms avg | rows created +%d",
			sortUpdateCount,
			sortUpdateTotal,
			sortUpdateTotal / sortUpdateCount,
			benchDelta(before, after, "RowsCreated")
		)
	)
	benchTable:SetRows(makeBenchRows(0))

	before = benchStats()
	local colorTotal = benchElapsedMs(function(index)
		local color = if index % 2 == 0 then Color3.fromRGB(96, 165, 250) else Color3.fromRGB(74, 200, 120)
		benchTable:SetRowColor(ids[index], color)
	end, BENCH_ROW_COUNT)
	after = benchStats()
	benchReport(
		string.format(
			"SetRowColor x%d    %8.2f ms total | %.3f ms avg | rows created +%d",
			BENCH_ROW_COUNT,
			colorTotal,
			colorTotal / BENCH_ROW_COUNT,
			benchDelta(before, after, "RowsCreated")
		)
	)

	before = benchStats()
	local selectTotal = benchElapsedMs(function(index)
		benchTable:SetSelected(ids[index % 2 + 1])
	end, BENCH_ROW_COUNT)
	after = benchStats()
	benchTable:ClearSelected()
	benchReport(
		string.format(
			"SetSelected x%d    %8.2f ms total | %.3f ms avg | rows created +%d",
			BENCH_ROW_COUNT,
			selectTotal,
			selectTotal / BENCH_ROW_COUNT,
			benchDelta(before, after, "RowsCreated")
		)
	)

	-- Typing sweep: each keystroke narrows or widens the filter while the
	-- viewport usually keeps the same top rows. This is the common path and
	-- should stay well under the worst-case filter swap below.
	local typingQueries = {
		"P",
		"Pl",
		"Pla",
		"Play",
		"Playe",
		"Player",
		"Player ",
		"Player 1",
		"Player 12",
		"Player 123",
		"Player 12",
		"Player 1",
		"Player ",
		"Player",
		"Playe",
		"Play",
		"Pla",
		"Pl",
		"P",
		"",
	}
	before = benchStats()
	local typingTotal = benchElapsedMs(function(index)
		local query = typingQueries[(index - 1) % #typingQueries + 1]
		benchTable:ApplySearchQuery(query)
	end, #typingQueries * 3)
	after = benchStats()
	benchTable:SetSearchQuery("")
	benchReport(
		string.format(
			"Search typing x%d  %8.2f ms total | %.3f ms avg | rows created +%d",
			#typingQueries * 3,
			typingTotal,
			typingTotal / (#typingQueries * 3),
			benchDelta(before, after, "RowsCreated")
		)
	)

	-- Worst case: every keystroke replaces the visible window with a disjoint
	-- set, so all pooled views rebind. Kept as a separate line so a regression
	-- in view rebinding cannot hide behind the cheap prefix cases.
	before = benchStats()
	local searchTotal = benchElapsedMs(function(index)
		benchTable:ApplySearchQuery(if index % 2 == 0 then "" else "Player 1")
	end, 20)
	after = benchStats()
	benchTable:SetSearchQuery("")
	benchReport(
		string.format(
			"Search swap x20    %8.2f ms total | %.3f ms avg | rows created +%d",
			searchTotal,
			searchTotal / 20,
			benchDelta(before, after, "RowsCreated")
		)
	)

	before = benchStats()
	local sortTotal = benchElapsedMs(function(index)
		benchTable:SetSort(if index % 2 == 0 then "Name" else "Score", index % 2 == 0)
	end, 10)
	after = benchStats()
	benchTable:SetSort("Score", true)
	benchReport(
		string.format(
			"Sort x10           %8.2f ms total | %.3f ms avg | rows created +%d | column bars +%d",
			sortTotal,
			sortTotal / 10,
			benchDelta(before, after, "RowsCreated"),
			benchDelta(before, after, "ColumnBarsBuilt")
		)
	)

	-- Cold sort cycle: every call hits a key/direction pair that is not in the
	-- per-version cache, so this measures the decorated sort itself.
	local sortKeys = { "Name", "Score", "Ping", "Status", "Region", "Load" }
	local sortCycleCount = #sortKeys * 2
	before = benchStats()
	local sortCycleTotal = benchElapsedMs(function(index)
		local key = sortKeys[(index - 1) % #sortKeys + 1]
		benchTable:SetSort(key, index % 2 == 0)
	end, sortCycleCount)
	after = benchStats()
	benchTable:SetSort("Score", true)
	benchReport(
		string.format(
			"Sort cold x%d      %8.2f ms total | %.3f ms avg | rows created +%d",
			sortCycleCount,
			sortCycleTotal,
			sortCycleTotal / sortCycleCount,
			benchDelta(before, after, "RowsCreated")
		)
	)

	-- Theme changes restamp bindings; the table must not rebuild any rows.
	local originalTheme = window._themeName or "Alabaster"
	local otherTheme = if originalTheme == "Alabaster" then "Basalt" else "Alabaster"
	before = benchStats()
	local themeMs = benchElapsedMs(function()
		window:SetTheme(otherTheme)
	end)
	task.wait(0.25)
	window:SetTheme(originalTheme)
	task.wait(0.25)
	after = benchStats()
	benchReport(
		string.format(
			"Theme switch       %8.2f ms call | rows created +%d | column bars +%d",
			themeMs,
			benchDelta(before, after, "RowsCreated"),
			benchDelta(before, after, "ColumnBarsBuilt")
		)
	)

	-- Rapid re-theme cycle: tagged cancellation must stop the old fades without
	-- leaving a binding stuck on a cancelled tween. No waits between calls, so
	-- every switch interrupts the previous one.
	local themeSample = { "Verdant", "Lazuli", "Alabaster", "Glacier", "Basalt", "Marl", "Onyx", "Saffron" }
	local themeCycle = {}
	for _, name in ipairs(themeSample) do
		if Aetheris.ThemeDefinitions[name] ~= nil then
			themeCycle[#themeCycle + 1] = name
		end
	end
	if #themeCycle > 0 then
		before = benchStats()
		local themeCycleTotal = benchElapsedMs(function(index)
			local name = themeCycle[(index - 1) % #themeCycle + 1]
			window:SetTheme(name)
		end, #themeCycle * 2)
		window:SetTheme(originalTheme)
		task.wait(0.3)
		after = benchStats()
		benchReport(
			string.format(
				"Theme cycle x%d     %8.2f ms total | %.3f ms avg | rows created +%d",
				#themeCycle * 2,
				themeCycleTotal,
				themeCycleTotal / (#themeCycle * 2),
				benchDelta(before, after, "RowsCreated")
			)
		)
	end

	start = os.clock()
	benchTable:Close()
	local closeMs = (os.clock() - start) * 1000
	benchReport(string.format("Close              %8.2f ms call", closeMs))
	task.wait(0.4)

	-- Warm open: the popup and its row pool already exist.
	before = benchStats()
	start = os.clock()
	benchTable:Open()
	local warmMs = (os.clock() - start) * 1000
	after = benchStats()
	benchReport(
		string.format(
			"Open (warm)        %8.2f ms | rows created +%d | column bars +%d",
			warmMs,
			benchDelta(before, after, "RowsCreated"),
			benchDelta(before, after, "ColumnBarsBuilt")
		)
	)
	task.wait(0.15)
	benchTable:Close()
	task.wait(0.4)

	-- Open/close churn: the popup instance and its row pool must survive
	-- repeated cycles without creating new row frames.
	local cycleCount = 8
	local openChurnTotal, closeChurnTotal = 0, 0
	before = benchStats()
	for _ = 1, cycleCount do
		local cycleStart = os.clock()
		benchTable:Open()
		openChurnTotal += (os.clock() - cycleStart) * 1000
		task.wait(0.05)
		cycleStart = os.clock()
		benchTable:Close()
		closeChurnTotal += (os.clock() - cycleStart) * 1000
		task.wait(0.12)
	end
	after = benchStats()
	benchReport(
		string.format(
			"Open/close x%d      %8.2f ms open | %.2f ms close | rows created +%d | rebinds +%d",
			cycleCount,
			openChurnTotal / cycleCount,
			closeChurnTotal / cycleCount,
			benchDelta(before, after, "RowsCreated"),
			benchDelta(before, after, "RowRebinds")
		)
	)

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
	benchReport(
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
	benchReport(
		string.format(
			"Actions 5 visible  %s | %s",
			if fiveOk then "PASS" else "FAIL",
			labelSummary(fiveCounts, fiveLabels)
		)
	)

	benchReport("Done. Timings are per-run os.clock() measurements.")
	benchRunning = false
end

-- Memory test: repeated bind/unbind, interaction registration and popup churn
-- should leave no retained Luau objects. ThemeManager.GetDebugStats gives an
-- exact binding-array check; Interaction.GetDebugStats gives an exact
-- reset-registry check; gcinfo() reports the Luau heap only and Roblox scripts
-- cannot force a collection (only collectgarbage("count") is allowed), so
-- Studio settles for the incremental collector and reports heap as
-- informational. Executors that allow collectgarbage("collect") get exact heap
-- PASS/FAIL too.
local MEMORY_TOLERANCE_KB = 256
local MEMORY_TOLERANCE_INSTANCES = 8
local CAN_FORCE_GC = pcall(collectgarbage, "collect")

local function collectHeapKb()
	if CAN_FORCE_GC then
		collectgarbage("collect")
		collectgarbage("collect")
		return gcinfo()
	end
	-- Give the incremental collector a quiet window and keep the lowest
	-- reading, so a transient allocation cannot inflate the result.
	local best = gcinfo()
	local last = best
	local stable = 0
	for _ = 1, 10 do
		task.wait(0.2)
		local current = gcinfo()
		if current < best then
			best = current
		end
		if math.abs(current - last) <= 8 then
			stable += 1
			if stable >= 5 then
				break
			end
		else
			stable = 0
		end
		last = current
	end
	return best
end

local function uiInstanceCount()
	return #window.Base:GetDescendants()
end

local function runMemoryTest()
	if benchRunning then
		return
	end
	benchRunning = true
	benchConsole:Clear()
	benchReport("Memory test: binding counter, gcinfo heap, live Instances")
	task.wait(0.2)

	-- Older installed builds may not export the theme internals.
	local themeManager = Aetheris.ThemeManager
	if not themeManager or not themeManager.GetDebugStats then
		benchReport("Memory test SKIP | this Aetheris build does not expose ThemeManager.GetDebugStats")
		benchRunning = false
		return
	end
	local themeDefinitions = Aetheris.ThemeDefinitions or {}
	local originalTheme = window._themeName or "Alabaster"
	local holder
	local interactionHolder

	local ok, err = pcall(function()
		local baselineInstances = uiInstanceCount()

		-- Targets live under the window so Destroying cleanup and theme scoping
		-- run exactly as they do for real components.
		holder = Instance.new("Frame")
		holder.Name = "BenchmarkMemoryTargets"
		holder.Visible = false
		holder.Size = UDim2.fromOffset(0, 0)
		holder.Parent = window.Base

		local targets = {}
		for index = 1, 48 do
			local target = Instance.new("Frame")
			target.Name = "BindTarget" .. index
			target.Parent = holder
			targets[index] = target
		end

		-- Warm the bind path so one-time caches are not counted as growth.
		for _, target in ipairs(targets) do
			themeManager.BindColor(target, "BackgroundColor3", "AccentColor")
			themeManager.Unbind(target, "BackgroundColor3")
		end
		task.wait(0.1)

		local baselineStats = themeManager.GetDebugStats()
		local baselineKb = collectHeapKb()

		-- The bind/unbind churn is the path the binding compaction fixes.
		local cycles = 64
		for _ = 1, cycles do
			for _, target in ipairs(targets) do
				themeManager.BindColor(target, "BackgroundColor3", "AccentColor")
				themeManager.Unbind(target, "BackgroundColor3")
			end
		end
		task.wait(0.1)
		local bindStats = themeManager.GetDebugStats()
		local bindingGrowth = bindStats.Bindings - baselineStats.Bindings
		local bindingLimit = bindStats.Threshold + 128
		local bindingsOk = bindingGrowth <= bindingLimit
		local bindKb = collectHeapKb() - baselineKb

		-- Destroying must also drop the binding index entries.
		for _, target in ipairs(targets) do
			target:Destroy()
		end
		holder:Destroy()
		task.wait(0.2)
		local destroyStats = themeManager.GetDebugStats()
		local destroyKb = collectHeapKb() - baselineKb
		local destroyInstances = uiInstanceCount() - baselineInstances

		-- Theme churn touches every binding in the window and runs the
		-- ApplyTheme compaction pass as well.
		local themeNames = { "Verdant", "Lazuli", "Glacier", "Basalt", "Marl", "Onyx", "Saffron", "Alabaster" }
		local themes = {}
		for _, name in ipairs(themeNames) do
			if themeDefinitions[name] ~= nil then
				themes[#themes + 1] = name
			end
		end
		local themeKb = 0
		local themeGrowth = 0
		if #themes > 0 then
			local themeStatsBefore = themeManager.GetDebugStats()
			local themeBaseline = collectHeapKb()
			for index = 1, 24 do
				window:SetTheme(themes[(index - 1) % #themes + 1])
			end
			window:SetTheme(originalTheme)
			task.wait(1)
			themeGrowth = themeManager.GetDebugStats().Bindings - themeStatsBefore.Bindings
			themeKb = collectHeapKb() - themeBaseline
		end

		-- The first open builds the DataTable's pooled row set and its bindings;
		-- those stay cached by design. Warm the pool once so the baseline below
		-- measures open/close churn instead of that one-time allocation.
		benchTable:Open()
		task.wait(0.2)
		benchTable:Close()
		task.wait(0.3)

		-- The popup and its pooled rows must survive repeated open/close cycles
		-- without leaving anything behind.
		local popupStatsBefore = themeManager.GetDebugStats()
		local popupBaseline = collectHeapKb()
		local popupBaselineInstances = uiInstanceCount()
		for _ = 1, 10 do
			benchTable:Open()
			task.wait(0.05)
			benchTable:Close()
			task.wait(0.12)
		end
		task.wait(0.4)
		local popupGrowth = themeManager.GetDebugStats().Bindings - popupStatsBefore.Bindings
		local popupKb = collectHeapKb() - popupBaseline
		local popupInstances = uiInstanceCount() - popupBaselineInstances

		-- The interaction reset registry attaches one Destroying cleanup per
		-- root. Register a batch, reset it repeatedly, then destroy it: the
		-- entry count must return to baseline instead of growing per cycle.
		local interaction = Aetheris.Interaction
		local interactionKb = 0
		local interactionGrowth = 0
		local interactionAfter = 0
		local interactionResets = 0
		local interactionInstances = 0
		local interactionCount = 64
		local interactionOk = true
		local interactionSupported = interaction ~= nil and interaction.GetDebugStats ~= nil
		if interactionSupported then
			local interactionBaseline = interaction.GetDebugStats().Registered
			local interactionBaselineInstances = uiInstanceCount()
			local interactionBaselineKb = collectHeapKb()
			interactionHolder = Instance.new("Frame")
			interactionHolder.Name = "BenchmarkInteractionTargets"
			interactionHolder.Visible = false
			interactionHolder.Size = UDim2.fromOffset(0, 0)
			interactionHolder.Parent = window.Base
			local resetCalls = 0
			for index = 1, interactionCount do
				local target = Instance.new("Frame")
				target.Name = "InteractionTarget" .. index
				target.Parent = interactionHolder
				interaction.Register(target, function()
					resetCalls += 1
					target.Name = "InteractionTargetReset"
				end)
			end
			interactionGrowth = interaction.GetDebugStats().Registered - interactionBaseline
			-- Repeated resets must reuse the same entries, not add new ones.
			for _ = 1, 16 do
				interaction.ResetUnder(interactionHolder)
			end
			interactionResets = resetCalls
			local afterReset = interaction.GetDebugStats().Registered
			interactionHolder:Destroy()
			interactionHolder = nil
			task.wait(0.2)
			interactionAfter = interaction.GetDebugStats().Registered - interactionBaseline
			interactionInstances = uiInstanceCount() - interactionBaselineInstances
			interactionKb = collectHeapKb() - interactionBaselineKb
			interactionOk = interactionGrowth == interactionCount
				and afterReset - interactionBaseline == interactionCount
				and interactionAfter == 0
				and interactionResets == interactionCount * 16
				and math.abs(interactionInstances) <= MEMORY_TOLERANCE_INSTANCES
		end

		local heapNote = if CAN_FORCE_GC then "" else " (GC not forced)"
		local function counterVerdict(ok)
			return if ok then "PASS | " else "FAIL | "
		end
		local function combinedVerdict(kb, instances, growth)
			local okHeap = (not CAN_FORCE_GC) or kb <= MEMORY_TOLERANCE_KB
			local okInstances = math.abs(instances) <= MEMORY_TOLERANCE_INSTANCES
			local okBindings = growth == nil or growth <= bindingLimit
			return if okHeap and okInstances and okBindings then "PASS | " else "FAIL | "
		end

		benchReport(
			string.format(
				"Baseline           %d bindings | %.0f KB Lua heap | %d window instances",
				baselineStats.Bindings,
				baselineKb,
				baselineInstances
			)
		)
		benchReport(
			string.format(
				"Bind/unbind x%d  %sbindings %+d (live %+d, limit %d) | %+d KB%s",
				cycles * #targets,
				counterVerdict(bindingsOk),
				bindingGrowth,
				bindStats.Live - baselineStats.Live,
				bindingLimit,
				bindKb,
				heapNote
			)
		)
		benchReport(
			string.format(
				"Destroy targets    %sbindings %+d | %+d KB | %+d instances",
				combinedVerdict(destroyKb, destroyInstances),
				destroyStats.Bindings - baselineStats.Bindings,
				destroyKb,
				destroyInstances
			)
		)
		if #themes > 0 then
			benchReport(
				string.format(
					"Theme churn x24    %sbindings %+d (limit %d) | %+d KB%s",
					counterVerdict(themeGrowth <= bindingLimit),
					themeGrowth,
					bindingLimit,
					themeKb,
					heapNote
				)
			)
		end
		benchReport(
			string.format(
				"Popup churn x10    %sbindings %+d (limit %d) | %+d KB | %+d instances",
				combinedVerdict(popupKb, popupInstances, popupGrowth),
				popupGrowth,
				bindingLimit,
				popupKb,
				popupInstances
			)
		)
		if interactionSupported then
			benchReport(
				string.format(
					"Interaction churn  %sregistered %+d -> %+d | resets %d | %+d instances | %+d KB%s",
					counterVerdict(interactionOk),
					interactionGrowth,
					interactionAfter,
					interactionResets,
					interactionInstances,
					interactionKb,
					heapNote
				)
			)
		else
			benchReport("Interaction churn  SKIP | this Aetheris build does not expose Interaction.GetDebugStats")
		end
		benchReport(
			string.format(
				"Limits: bindings threshold+128, interaction entries back to baseline, %d KB, %d instances; forced GC: %s. gcinfo sees Luau memory only.",
				MEMORY_TOLERANCE_KB,
				MEMORY_TOLERANCE_INSTANCES,
				if CAN_FORCE_GC then "yes" else "no (Studio)"
			)
		)
	end)

	-- Clean up even if a phase errored, and never leave the benchmark locked.
	if interactionHolder then
		interactionHolder:Destroy()
	end
	if holder then
		holder:Destroy()
	end
	if not ok then
		pcall(function()
			benchTable:Close()
		end)
		pcall(function()
			window:SetTheme(originalTheme)
		end)
	end
	benchRunning = false
	if not ok then
		pcall(benchReport, "Memory test FAILED | " .. tostring(err))
	end
end

-- Page switch test: rapid switching used to leave a fully faded layer Visible
-- when the next switch superseded the incoming tween. After the fade settles,
-- exactly the active tab's layer may be visible.
local function runPageSwitchTest()
	if benchRunning then
		return
	end
	benchRunning = true
	benchConsole:Clear()
	benchReport("Page switch test: rapid switches plus a theme change mid-fade")
	task.wait(0.2)

	local group = window.TabGroup
	local tabs = group and group.Tabs or {}
	if #tabs < 2 then
		benchReport("Page switch test SKIP | fewer than two tabs")
		benchRunning = false
		return
	end

	local original = group.ActiveTab
	local originalTheme = window._themeName or "Alabaster"

	local function visibleLayers()
		local names = {}
		for _, tab in ipairs(tabs) do
			if tab.FadeLayer and tab.FadeLayer.Visible then
				names[#names + 1] = tab.Name
			end
		end
		return names
	end

	local ok, err = pcall(function()
		-- Faster than the 0.2s fade, so each switch supersedes the last one.
		for _ = 1, 3 do
			for _, tab in ipairs(tabs) do
				group:SetActiveTab(tab)
				task.wait(0.03)
			end
		end

		-- A theme switch during the settling fade must not resurrect a layer.
		local themes = Aetheris.ThemeDefinitions or {}
		for _, name in ipairs({ "Verdant", "Lazuli", "Glacier", "Basalt", "Marl", "Onyx", "Saffron", "Alabaster" }) do
			if name ~= originalTheme and themes[name] then
				window:SetTheme(name)
				break
			end
		end
		task.wait(0.7)

		local visible = visibleLayers()
		local active = group.ActiveTab
		local pass = #visible == 1 and visible[1] == active.Name
		benchReport(
			string.format(
				"Rapid switch x%d  %s | visible: %s | active: %s",
				#tabs * 3,
				pass and "PASS" or "FAIL",
				#visible == 0 and "none" or table.concat(visible, ", "),
				active.Name
			)
		)
	end)

	-- Always return to the page the user was on.
	if original then
		group:SetActiveTab(original)
	end
	window:SetTheme(originalTheme)
	task.wait(0.5)

	if ok then
		local visible = visibleLayers()
		local expected = original and original.Name or "none"
		local pass = original ~= nil and #visible == 1 and visible[1] == expected
		benchReport(
			string.format(
				"Settled state       %s | visible: %s | active: %s",
				pass and "PASS" or "FAIL",
				#visible == 0 and "none" or table.concat(visible, ", "),
				expected
			)
		)
	else
		benchReport("Page switch test FAILED | " .. tostring(err))
	end
	benchRunning = false
end

benchResults:Paragraph({
	Title = "Memory test",
	Description = "Uses ThemeManager.GetDebugStats to assert the binding array stays bounded and Interaction.GetDebugStats to assert registered reset roots return to baseline after destroy (both exact in Studio), and reports live window instances plus Luau heap (gcinfo). Studio cannot force a GC, so heap there is informational. Targets the bind/unbind, interaction and popup paths; GPU and C++ Instance memory are out of scope.",
})

benchResults:Button({
	Name = "Run memory test",
	Callback = runMemoryTest,
})

benchResults:Paragraph({
	Title = "Page switch test",
	Description = "Switches every tab three times faster than the 0.2s fade, changes theme mid-transition, then asserts exactly the active tab's fade layer is Visible. Restores the page and theme it started on.",
})

benchResults:Button({
	Name = "Run page switch test",
	Callback = runPageSwitchTest,
})

benchControls:Paragraph({
	Title = "Measured, not guessed",
	Description = "The benchmark opens the 200-row table, scrolls it, sweeps the incremental row methods, replaces the full row set, types and swaps filters, cycles sort keys, re-themes rapidly and churns the popup, then reports row-frame creation deltas from GetDebugStats.",
})

benchControls:Button({
	Name = "Run benchmark",
	Callback = runBenchmark,
})

-- =========================================================================
--  9. STARTUP LOG
-- =========================================================================
print(
	"[Aetheris Demo] Window built. Tabs: Home, Controls, Inputs, Feedback, Media, Stats, Settings, Farm, Follow, Spots, Extra, Benchmark"
)
print("[Aetheris Demo] Active tab:", window.TabGroup.ActiveTab.Name)
print(
	"[Aetheris Demo] All components exercised: Toggle, Slider, Keybind, TextInput, Stepper, RadioButton(Group), Dropdown, ColorPicker, Status, ProgressBar, Button, Label, Paragraph, Divider, Video, LiveStat, Console, CodeView, DataTable, Graph."
)
print(
	"[Aetheris Demo] Secure mode off (AETHERIS_SECUREMODE = false); Component API: SetName, SetVisible/GetVisible, Destroy, Status:AddEntry."
)

-- =========================================================================
-- 10. OPTIONAL: auto-destroy after 10s (uncomment to test teardown)
-- =========================================================================
-- task.wait(10)
-- window:Destroy()

-- =========================================================================
-- 11. ONDESTROY HOOK — script-side cleanup when the UI closes
-- =========================================================================
-- Stands in for a real loop (autofarm, autosell, ...): it would keep running after the
-- window is gone unless something stops it. Close the window to watch it cancel.
local demoLoopStart = os.clock()
local demoLoopThread = task.spawn(function()
	while true do
		task.wait(1)
		print(string.format("[Aetheris Demo] demo loop alive (%.0fs)", os.clock() - demoLoopStart))
	end
end)

window:OnDestroy(function()
	task.cancel(demoLoopThread)
	task.cancel(graphThread)
	print(string.format("[Aetheris Demo] OnDestroy: demo loop cancelled after %.1fs", os.clock() - demoLoopStart))
end)
