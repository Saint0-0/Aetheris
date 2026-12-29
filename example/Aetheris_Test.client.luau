--[[
	Aetheris/example/Aetheris_Test.client.luau

	Full feature demo: one window that exercises every Aetheris element, API,
	lock state, page search and benchmark across feature-oriented tabs.
	Drop it into StarterPlayerScripts or run it from the command bar.
	License: MPL-2.0 - https://mozilla.org/MPL/2.0/
	Copyright (c) 2026 Saint0-0
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Aetheris
local librarySource = "installed model"
local libraryLoadStarted = os.clock()
-- Use the installed model when present; WaitForChild would hang forever when it is absent.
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
	librarySource = "GitHub release download"
	local request = game:HttpGet("https://github.com/Saint0-0/Aetheris/releases/latest/download/Aetheris.luau")
	Aetheris = loadstring(request)()
end
local libraryLoadSeconds = os.clock() - libraryLoadStarted
local function ico(name)
	return Aetheris.IconProvider.Get(name, "crosshair")
end

local localPlayer = Players.LocalPlayer

local window, windowError = Aetheris:CreateWindow({
	Title = "Aetheris",
	BrandImage = 92458734285074,
	Tags = {
		{
			Name = "v1.18.4",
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
	Theme = "Bordeaux",
	Version = "1.18.4",
	Changelog = {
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
	AnimationStyle = "Smooth",
	DragStyle = "Smooth",
	MinimizeKey = "LeftControl",
	AETHERIS_SECUREMODE = false,
	KeySystem = {
		API = {
			{ Type = "stub", Keys = { "TEST" }, Link = "https://example.com/getkey" },
		},
		SaveKey = true,
		Background = 70539523986472,
		Discord = {
			Link = "https://discord.gg/yfvrXXaMSk",
			Id = "1183125389338476564",
			Image = 72739025491764,
		},
		Premium = {
			Link = "https://example.com/premium",
			Title = "Purchase premium",
			Description = "Longer sessions and priority support",
			-- Optional preflight during the loading phase; a failure only warns.
			Init = function()
				print("[Aetheris Demo] premium backend ready")
			end,
			-- Runs only after the key system accepts the key. TEST is the demo key.
			Check = function(key)
				if key == "TEST" then
					return true
				end
				return false, "Premium key required"
			end,
		},
	},
	SettingsPages = {
		{
			Name = "Keybinds",
			Icon = ico("keyboard"),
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
					Increment = 1,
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
		{
			Name = "Locked Page",
			Icon = ico("lock"),
			Build = function(_window, tab)
				local section = tab:Section({ Name = "Locked Page" })
				section:Paragraph({
					Title = "Settings page unlocked",
					Description = "This custom settings page starts unlocked. Lock it from the Settings tab, then open it again after unlocking it there.",
				})
				section:Label({
					Text = "Settings pages accept Locked and LockReason just like tabs. Sections and components carry Premium = true.",
					ShowContainer = false,
					ShowStroke = false,
				})
			end,
		},
	},
	DefaultSettingsPage = "Themes",
})

-- A dismissed key card returns nil, so stop before touching the window.
if not window then
	warn("[Aetheris Demo] Window was not created:", windowError or "unknown reason")
	return
end

local function findSettingsPage(name)
	local group = window.SettingsTabGroup
	if not group then
		return nil
	end
	for _, candidate in ipairs(group.Tabs) do
		if candidate.Name == name then
			return candidate
		end
	end
	return nil
end

local function openSettingsPage(name)
	if not window:NavigateTo(name) then
		window:Toast({
			Title = "Page unavailable",
			Description = name .. " is locked or missing. Unlock it first.",
			Duration = 3,
		})
	end
end

-- Tabs, in sidebar order. Feature pages come first, benchmark and placeholders last.
local homeTab = window:Tab("Home", ico("home"))
local controlsTab = window:Tab("Controls", ico("sliders-horizontal"))
local inputsTab = window:Tab("Inputs", ico("list"))
local feedbackTab = window:Tab("Feedback", ico("bell"))
local mediaTab = window:Tab("Media", ico("play"))
local dataTab = window:Tab("Data", ico("chart-line"))
local settingsTab = window:Tab("Settings", ico("settings"))
window:Divider()
local locksTab = window:Tab("Locks", ico("lock"))
local developerTab = window:Tab("Developer", ico("terminal"))
-- Tabs stay manual-lock only; Premium = true lives on sections and components.
local premiumTab = window:Tab("Premium", ico("crown"))
local vaultTab = window:Tab("Vault", ico("shield-check"))

-- Hub items come in three kinds: Plugin, Script and UIConfig. GameIds targets an
-- item to specific games; the page compares them with its GameId option, which
-- defaults to the current game's game.PlaceId. For a catalog shared with other
-- players, use literal IDs instead (for example GameIds = { 1234567890 }). Omit
-- GameIds or set Universal = true to show an item in every game.
local pluginsPage = window:Plugins("Plugins", ico("plug"), {
	Title = "Plugins & Scripts",
	Description = "Install a demo plugin, load its config, browse the inline source, apply a JSON UI config and run a sample script only after you confirm the consent prompt.",
	Sources = {
		{
			Id = "demo-inline",
			Name = "Inline demo source",
			Type = "inline",
			Items = {
				{
					Id = "plugin:demo-speed",
					Name = "Speed Control",
					Kind = "plugin",
					Universal = true,
					Version = "1.0.0",
					Author = "Aetheris Demo",
					AuthorSubtitle = "Aetheris Team",
					Verified = true,
					Category = "Utility",
					Description = "Sample plugin offered by the inline source. Install or update it to save its UI settings and demo spots in this game's plugin folder (a newer catalog version replaces the saved config), then press Load to apply them.",
					Icon = "gauge",
					Tags = { "demo", "speed" },
					UpdatedAt = os.time() - 3 * 3600,
					Config = {
						enabled = true,
						speed = 24,
						UI = { CompactMode = "auto", SpinsEnabled = true },
						Spots = {
							["Demo Boss"] = {
								cheese = { x = 0, y = 10, z = 0 },
								safe = { x = 0, y = 10, z = 6 },
							},
						},
					},
				},
				{
					Id = "script:demo-hello",
					Name = "Hello Script",
					Kind = "script",
					Universal = true,
					Version = "1.0.0",
					Author = "Aetheris Demo",
					AuthorSubtitle = "Sample scripts",
					Category = "Examples",
					Description = "Harmless sample script from the inline source. It runs in memory only and prints after you confirm the Run prompt.",
					Icon = "file-code",
					Tags = { "demo", "script" },
					UpdatedAt = os.time() - 5 * 86400,
					Code = [==[
print("[Aetheris Demo] Hello from the Plugins & Scripts Hub.")
return function()
	print("[Aetheris Demo] Hub script cleanup finished.")
end
]==],
				},
			},
		},
	},
})
if pluginsPage then
	pluginsPage:OnApplyPlugin(function(def, settings)
		if type(settings.Spots) ~= "table" then
			return
		end
		local names = {}
		for boss in pairs(settings.Spots) do
			names[#names + 1] = tostring(boss)
		end
		table.sort(names)
		print(string.format("[Aetheris Demo] %s applied spots: %s", tostring(def.Name), table.concat(names, ", ")))
	end)
	-- Game-specific plugin: GameIds = { game.PlaceId } matches this game only, and
	-- with Image unset the card uses the game thumbnail by default.
	pluginsPage:Plugin({
		Id = "plugin:demo-notes",
		Name = "Session Notes",
		Kind = "plugin",
		GameIds = { game.PlaceId },
		Version = "1.0.0",
		Author = "Aetheris Demo",
		AuthorSubtitle = "Aetheris Team",
		Verified = true,
		Category = "Utility",
		Description = "Registered directly with page:Plugin() for this game and stored as a JSON config in this game's plugin folder.",
		Icon = "notebook-pen",
		Tags = { "demo", "local" },
		UpdatedAt = os.time() - 400 * 86400,
		Config = { notes = {} },
	})
	-- Game-specific script: GameIds can list one ID or several.
	pluginsPage:Script({
		Id = "script:demo-counter",
		Name = "Count With Consent",
		Kind = "script",
		GameIds = { game.PlaceId },
		Version = "1.0.0",
		Author = "Aetheris Demo",
		AuthorSubtitle = "Automation",
		Category = "Examples",
		Description = "Registered directly with page:Script(); Run resolves the code in memory and executes it only after the explicit consent dialog.",
		Icon = "terminal",
		Tags = { "demo", "script" },
		UpdatedAt = os.time() - 12 * 86400,
		Code = [==[
for index = 1, 3 do
	print("[Aetheris Demo] consent script tick", index)
	task.wait(0.25)
end
return function()
	print("[Aetheris Demo] consent script cleanup.")
end
]==],
	})
	-- Game-specific UI config: imports JSON UI settings and applies them to the
	-- Aetheris window. It is a UI config item, not a regular Aetheris component.
	-- Config accepts a flat UI block, ConfigManager keys (_theme and dotted
	-- control names such as "Interface.UI Scale"), or both.
	pluginsPage:UIConfig({
		Id = "uiconfig:demo-compact",
		Name = "Compact UI Preset",
		Kind = "uiconfig",
		GameIds = { game.PlaceId },
		Version = "1.0.0",
		Author = "Aetheris Demo",
		AuthorSubtitle = "UI presets",
		Category = "Interface",
		Description = "Registered directly with page:UIConfig(). Press Apply to save its JSON UI settings and apply them to the window.",
		Icon = "sliders-horizontal",
		Tags = { "demo", "ui" },
		UpdatedAt = os.time() - 6 * 86400,
		Config = {
			UI = {
				Theme = "Default",
				CompactMode = "auto",
				SpinsEnabled = true,
			},
		},
	})
end

local benchTab = window:Tab("Benchmark", ico("gauge"))
window:Divider()
local farmTab = window:Tab("Farm", ico("sprout"))
local followTab = window:Tab("Follow", ico("users"))
local spotsTab = window:Tab("Spots", ico("map-pin"))
local extraTab = window:Tab("Extra", ico("box"))

-- Home ----------------------------------------------------------------------
local heroSection = homeTab:Section({ Name = "Welcome", Side = "Left" })

heroSection:Paragraph({
	Title = "Aetheris Component Showcase",
	Description = "Every element the library offers, organised by feature.\nSwitch tabs on the sidebar, tweak the settings, and watch the theme engine repaint everything live.",
})

heroSection:Divider()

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

local searchInfoSection = homeTab:Section({ Name = "Page search", Side = "Left" })

searchInfoSection:Paragraph({
	Title = "Search the page on screen",
	Description = "The search box filters only the page you are on. Type 'Quantum Anchor' on Locks to open its collapsed section, or 'Increment' on Controls to narrow the sliders. Switching tabs clears the page you leave and applies the same query to the tab you open.\nThe button below sets a query on Home; switch to Locks to watch the same query follow you.",
})

searchInfoSection:Button({
	Name = "Search 'Quantum Anchor' now",
	Callback = function()
		if window.SearchBox then
			window.SearchBox.Text = "Quantum Anchor"
		end
	end,
})

searchInfoSection:Label({
	Text = "Clear the box to restore the current page and fold search-opened sections back.",
	ShowContainer = false,
	ShowStroke = false,
})

local resizeSection = homeTab:Section({ Name = "Resize and compact", Side = "Left" })

resizeSection:Paragraph({
	Title = "Drag-resize",
	Description = "Drag the bottom-right corner to resize. The frame follows the pointer directly, and narrowing past 672 px folds the sidebar into the minimize pill while you are still dragging; widening past 712 px brings it back.",
})

resizeSection:Label({
	Text = "Compact switches mid-drag; separate enter and leave thresholds keep a drag near the edge from flickering.",
	ShowContainer = false,
	ShowStroke = false,
})

resizeSection:Button({
	Name = "Minimize / restore window",
	Callback = function()
		window:ToggleMinimize()
	end,
})

local actionSection = homeTab:Section({ Name = "Actions", Side = "Right" })

actionSection:Button({
	Name = "Do The Thing",
	Callback = function()
		print("[Demo] Button clicked")
	end,
})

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
	Name = "Copy invite (CopyToClipboard)",
	Callback = function()
		window:CopyToClipboard("https://discord.gg/yfvrXXaMSk", "Invite link")
	end,
})

apiSection:Button({
	Name = "Open Themes page (NavigateTo)",
	Callback = function()
		openSettingsPage("Themes")
	end,
})

apiSection:Button({
	Name = "Open Keybinds page (NavigateTo)",
	Callback = function()
		openSettingsPage("Keybinds")
	end,
})

apiSection:Button({
	Name = "Destroy label (Destroy)",
	Callback = function()
		apiLabel:Destroy()
	end,
})

-- Controls ------------------------------------------------------------------
local switchSection = controlsTab:Section({ Name = "Switches", Side = "Left" })

switchSection:Toggle({
	Name = "Enable Feature",
	Default = true,
	Callback = function(state)
		print("[Demo] Toggle:", state)
	end,
})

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

local sliderSection = controlsTab:Section({ Name = "Sliders", Side = "Left" })

local smoothSlider = sliderSection:Slider({
	Name = "Smoothness",
	Min = 0,
	Max = 100,
	Default = 50,
	Increment = 0.5,
	Precision = 1,
	SpinningEnabled = true,
	Callback = function(value)
		print("[Demo] Slider:", value)
	end,
})

local steppedSlider = sliderSection:Slider({
	Name = "Step size (Increment 5)",
	Min = 0,
	Max = 100,
	Default = 30,
	Increment = 5,
	Precision = 0,
	SpinningEnabled = false,
	Callback = function(value)
		print("[Demo] Stepped slider:", value)
	end,
})

local sliderControls = controlsTab:Section({ Name = "Slider API", Side = "Right" })

sliderControls:Paragraph({
	Title = "Increment and spin",
	Description = "Sliders snap to Increment and format the readout with Precision. The top-right field edits the value, the percentage follows the range and the reset button returns to Default. The fill carries a spinning gradient; SpinningEnabled chooses whether it starts spinning.",
})

sliderControls:Button({
	Name = "Set Smoothness to 75",
	Callback = function()
		smoothSlider:UpdateValue(75)
	end,
})

sliderControls:Button({
	Name = "Set Step slider to 83 (snaps to 85)",
	Callback = function()
		steppedSlider:UpdateValue(83)
	end,
})

local smoothSpinning = true
sliderControls:Button({
	Name = "Toggle Smoothness spin",
	Callback = function()
		smoothSpinning = not smoothSpinning
		smoothSlider:EnableSpinning(smoothSpinning)
		print("[Demo] Smoothness spin:", smoothSpinning)
	end,
})

sliderControls:Button({
	Name = "Read slider values",
	Callback = function()
		local summary =
			string.format("Smoothness %.1f, step slider %d", smoothSlider:GetValue(), steppedSlider:GetValue())
		print("[Demo] " .. summary)
		window:Toast({ Title = "Slider values", Description = summary, Duration = 3 })
	end,
})

local valueSection = controlsTab:Section({ Name = "Stepper", Side = "Left" })

valueSection:Stepper({
	Name = "Ammo Count",
	Min = 0,
	Max = 100,
	Default = 30,
	Step = 5,
	Integer = true,
	Callback = function(value)
		print("[Demo] Stepper:", value)
	end,
})

local textSection = controlsTab:Section({ Name = "Text", Side = "Right" })

textSection:Keybind({
	Name = "Primary Key",
	Default = "G",
	Callback = function(key)
		print("[Demo] Keybind:", key)
	end,
})

textSection:TextInput({
	Name = "Player Name",
	Placeholder = "Enter a name...",
	Default = "",
	Callback = function(text)
		print("[Demo] TextInput:", text)
	end,
})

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

-- Inputs --------------------------------------------------------------------
local dropdownItems = {
	{ name = "Apple", icon = ico("apple"), value = "apple" },
	{ name = "Banana", icon = ico("banana"), value = "banana" },
	{ name = "Orange", icon = ico("orange"), value = "orange" },
	{ name = "Grapes", icon = ico("grapes"), value = "grapes" },
	{ name = "Strawberry", icon = ico("strawberry"), value = "strawberry" },
	{ name = "Watermelon", icon = ico("watermelon"), value = "watermelon" },
}

local dropSection = inputsTab:Section({ Name = "Dropdowns", Side = "Left" })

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

-- Feedback ------------------------------------------------------------------
local statusSection = feedbackTab:Section({ Name = "System Status", Side = "Left" })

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

local downloadBar = progressSection:ProgressBar({
	Name = "Download",
	MinValue = 0,
	MaxValue = 100,
	Value = 42,
	ShowPercentage = true,
	Animate = false,
})

local downloadDone = false
progressSection:Button({
	Name = "Complete download",
	Callback = function()
		downloadDone = not downloadDone
		downloadBar:SetValue(downloadDone and 100 or 42)
	end,
})

local toastSection = feedbackTab:Section({ Name = "Notifications", Side = "Right" })

toastSection:Button({
	Name = "Plain toast",
	Callback = function()
		window:Toast({ Title = "Saved", Description = "Settings written to disk." })
	end,
})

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

toastSection:Button({
	Name = "Wrapped description",
	Callback = function()
		window:Toast({
			Title = "Long notification title that wraps across lines",
			Description = "A longer description tests wrapping, the glass corner gradient and the action button layout when the text takes several lines.",
			Duration = 6,
			TitleColor = Color3.fromRGB(250, 204, 21),
			Actions = {
				{
					Text = "Got it",
					Callback = function()
						print("[Demo] long toast acknowledged")
					end,
				},
			},
		})
	end,
})

toastSection:Button({
	Name = "Stack two toasts",
	Callback = function()
		window:Toast({ Title = "First toast", Description = "The stack grows upward from the corner.", Duration = 4 })
		window:Toast({ Title = "Second toast", Description = "Older toasts stay readable above it.", Duration = 4 })
	end,
})

-- Media ---------------------------------------------------------------------
local mediaSection = mediaTab:Section({ Name = "Video Player", Side = "Left" })

mediaSection:Video({
	VideoId = "rbxassetid://5670794788",
	Loop = true,
	Height = 90,
})

mediaSection:Paragraph({
	Title = "Video Element",
	Description = "The Video component wraps a VideoFrame with the library's stroke, rounding and shadow styling, all theme-aware.",
})

mediaSection:Carousel({
	{ "rbxassetid://87662746261506", "image" },
	{ "rbxassetid://5670794788", "video" },
	{ "rbxassetid://11094025229", "image" },
})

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

local viewportVariants = mediaTab:Section({ Name = "Viewport Variants", Side = "Right" })

viewportVariants:Paragraph({
	Title = "Health bar",
	Description = "The bar beside each viewport fills from the bottom and shifts red to yellow to green with the bound character's humanoid health. HealthBar = false drops it entirely.",
})

viewportVariants:Viewport({
	Name = "Viewport only",
	Player = Players.LocalPlayer,
	Framing = "Full",
	Rotate = true,
	Height = 170,
})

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

viewportVariants:Viewport({
	Name = "Compact card",
	Player = Players.LocalPlayer,
	Framing = "Torso",
	Rotate = true,
	Height = 120,
	Info = {},
})

-- Data ----------------------------------------------------------------------
local statSection = dataTab:Section({ Name = "Readouts", Side = "Left" })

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

local statControls = dataTab:Section({ Name = "Controls", Side = "Right" })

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

local tableSection = dataTab:Section({ Name = "Live Data", Side = "Left" })

local STATUS_COLORS = {
	Farming = Color3.fromRGB(74, 200, 120),
	Idle = Color3.fromRGB(200, 200, 200),
	Trade = Color3.fromRGB(96, 165, 250),
}

local demoTable
demoTable = tableSection:DataTable({
	Name = "Tracked Players",
	MaxRows = 6,
	SortBy = "Score",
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

local tableControls = dataTab:Section({ Name = "Data Controls", Side = "Right" })

tableControls:Button({
	Name = "Bump every score",
	Callback = function()
		for _, row in ipairs(demoTable:GetRows()) do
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

local graphSection = dataTab:Section({ Name = "Graph", Side = "Right" })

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

-- Settings tab --------------------------------------------------------------
local settingsSection = settingsTab:Section({ Name = "Settings Window", Side = "Left" })
settingsSection:Paragraph({
	Title = "Settings pages",
	Description = "The gear in the title bar opens the built-in settings window: Themes, Theme Creator, UI Settings, Configs and Info. Your custom Keybinds, Macros and Locked Page entries are appended after them.",
})

settingsSection:Button({
	Name = "Open Themes page",
	Callback = function()
		openSettingsPage("Themes")
	end,
})
settingsSection:Button({
	Name = "Open Theme Creator page",
	Callback = function()
		openSettingsPage("Theme Creator")
	end,
})
settingsSection:Button({
	Name = "Open UI Settings page",
	Callback = function()
		openSettingsPage("UI Settings")
	end,
})
settingsSection:Button({
	Name = "Open Configs page",
	Callback = function()
		openSettingsPage("Configs")
	end,
})
settingsSection:Button({
	Name = "Open Info page",
	Callback = function()
		openSettingsPage("Info")
	end,
})

local customSettingsSection = settingsTab:Section({ Name = "Custom & Locked Pages", Side = "Left" })
customSettingsSection:Paragraph({
	Title = "Custom settings pages",
	Description = "Keybinds and Macros come from the SettingsPages array. Locked Page starts unlocked; use Lock Locked Page to see NavigateTo refuse it until you unlock it again here.",
})

customSettingsSection:Button({
	Name = "Open Keybinds page",
	Callback = function()
		openSettingsPage("Keybinds")
	end,
})
customSettingsSection:Button({
	Name = "Open Macros page",
	Callback = function()
		openSettingsPage("Macros")
	end,
})
customSettingsSection:Button({
	Name = "Open Locked Page",
	Callback = function()
		openSettingsPage("Locked Page")
	end,
})
customSettingsSection:Button({
	Name = "Unlock Locked Page",
	Callback = function()
		local page = findSettingsPage("Locked Page")
		if not page then
			return
		end
		page:Unlock()
		window:Toast({
			Title = "Settings page unlocked",
			Description = "Open Locked Page from the custom pages list.",
			Duration = 3,
		})
	end,
})
customSettingsSection:Button({
	Name = "Lock Locked Page",
	Callback = function()
		local page = findSettingsPage("Locked Page")
		if not page then
			return
		end
		page:Lock("Unlock from the Settings tab")
		window:Toast({
			Title = "Settings page locked",
			Description = "NavigateTo refuses Locked Page again.",
			Duration = 3,
		})
	end,
})

local themeSection = settingsTab:Section({ Name = "Theme Switcher", Side = "Right" })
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

local windowSection = settingsTab:Section({ Name = "Window API", Side = "Right" })

windowSection:Button({
	Name = "Show script changelog",
	Callback = function()
		if window.Changelog then
			window.Changelog:Show()
		else
			window:Toast({ Title = "Changelog", Description = "No Changelog entries were passed to CreateWindow." })
		end
	end,
})

windowSection:Button({
	Name = "Show Aetheris changelog",
	Callback = function()
		if window.AetherisChangelog then
			window.AetherisChangelog:Show()
		else
			window:Toast({ Title = "Changelog", Description = "This build does not expose the library changelog." })
		end
	end,
})

windowSection:Button({
	Name = "Set custom title (SetTitle)",
	Callback = function()
		window:SetTitle("Aetheris Custom")
	end,
})

windowSection:Button({
	Name = "Restore title (SetTitle)",
	Callback = function()
		window:SetTitle("Aetheris")
	end,
})

windowSection:Button({
	Name = "Copy sample (CopyToClipboard)",
	Callback = function()
		window:CopyToClipboard("Aetheris 1.18.4 demo", "Sample text")
	end,
})

windowSection:Button({
	Name = "Minimize / restore",
	Callback = function()
		window:ToggleMinimize()
	end,
})

-- Locks ---------------------------------------------------------------------
local foldTarget = locksTab:Section({ Name = "Fold target", Side = "Left" })
foldTarget:Paragraph({
	Title = "Collapsible sections",
	Description = "Click the section header to fold it with the clipped slide animation ported from Rayfield Gen 2. The buttons on the right drive the same SetCollapsed API.",
})
foldTarget:Label({
	Text = "This section folds from its header or through Collapse, Expand and ToggleCollapsed.",
	ShowContainer = false,
	ShowStroke = false,
})

local lockSection = locksTab:Section({ Name = "Lockable Components", Side = "Left" })
lockSection:Paragraph({
	Title = "Presentation locks",
	Description = "Locking dims a row, covers it with a scrim and blocks pointer input; a locked section covers the whole card with a centred badge. It is a visual convenience, not access control; check window:IsPremium() for anything that matters. Programmatic setters keep working while locked.",
})

local lockables = {}
local lockStatus = lockSection:Status({
	Name = "Lock status",
	Entries = {
		{ "locks", "Locked 0 / 0", "green" },
		{ "vault", "Vault tab unlocked", "green" },
	},
})

local function registerLock(name, component)
	lockables[#lockables + 1] = { name = name, component = component }
	return component
end

registerLock(
	"Toggle",
	lockSection:Toggle({
		Name = "Lockable toggle",
		Default = true,
		Callback = function(state)
			print("[Demo] Lockable toggle:", state)
		end,
	})
)

registerLock(
	"Button",
	lockSection:Button({
		Name = "Lockable button",
		Callback = function()
			print("[Demo] Lockable button clicked")
		end,
	})
)

local lockSlider = registerLock(
	"Slider",
	lockSection:Slider({
		Name = "Lockable slider",
		Min = 0,
		Max = 100,
		Default = 40,
		Increment = 5,
		Callback = function(value)
			print("[Demo] Lockable slider:", value)
		end,
	})
)

local lockStepper = registerLock(
	"Stepper",
	lockSection:Stepper({
		Name = "Lockable stepper",
		Min = 0,
		Max = 50,
		Default = 12,
		Step = 1,
		Integer = true,
		Callback = function(value)
			print("[Demo] Lockable stepper:", value)
		end,
	})
)

local lockInput = registerLock(
	"TextInput",
	lockSection:TextInput({
		Name = "Lockable input",
		Placeholder = "Type here...",
		Default = "",
		Callback = function(text)
			print("[Demo] Lockable input:", text)
		end,
	})
)

registerLock(
	"Dropdown",
	lockSection:Dropdown({
		Name = "Lockable dropdown",
		Items = dropdownItems,
		Default = { "apple" },
		MaxItemsChoosable = 1,
		Placeholder = "Pick one...",
		Callback = function(selected)
			if selected[1] then
				print("[Demo] Lockable dropdown:", selected[1].name)
			end
		end,
	})
)

registerLock(
	"ColorPicker",
	lockSection:ColorPicker({
		Name = "Lockable colour",
		Default = Color3.fromRGB(108, 140, 255),
		Callback = function(color)
			print("[Demo] Lockable colour:", color)
		end,
	})
)

local lockRadio = lockSection:RadioButtonGroup()
lockRadio:RadioButton({
	Name = "Radio one",
	Default = true,
	Callback = function()
		print("[Demo] Lockable radio one")
	end,
})
lockRadio:RadioButton({
	Name = "Radio two",
	Callback = function()
		print("[Demo] Lockable radio two")
	end,
})
registerLock("Radio group", lockRadio)

local manualLockSection = locksTab:Section({ Name = "Lockable Section", Side = "Left" })

manualLockSection:Paragraph({
	Title = "Section lock",
	Description = "This whole section is a lockable surface: Lock() covers the card with a centred badge and blocks pointer input inside it, and Unlock() brings it back.",
})

manualLockSection:Button({
	Name = "Section action",
	Callback = function()
		print("[Demo] Lockable section action clicked")
	end,
})

registerLock("Section", manualLockSection)

local function refreshLockStatus()
	local lockedCount = 0
	for _, entry in ipairs(lockables) do
		if entry.component:IsLocked() then
			lockedCount += 1
		end
	end
	lockStatus:SetEntry(
		"locks",
		string.format("Locked %d / %d", lockedCount, #lockables),
		if lockedCount > 0 then "orange" else "green"
	)
	local vaultLocked = vaultTab:IsLocked()
	lockStatus:SetEntry(
		"vault",
		if vaultLocked then "Vault tab locked" else "Vault tab unlocked",
		if vaultLocked then "orange" else "green"
	)
end

local lockControls = locksTab:Section({ Name = "Lock controls", Side = "Right" })
lockControls:Paragraph({
	Title = "Lock all / unlock all",
	Description = "Every lockable component and the Lockable Section are registered with registerLock and counted in Lock status. Locking blocks pointer input, while programmatic setters keep working.",
})
lockControls:Button({
	Name = "Lock all",
	Callback = function()
		for _, entry in ipairs(lockables) do
			entry.component:Lock("Locked from Lock controls")
		end
		refreshLockStatus()
	end,
})
lockControls:Button({
	Name = "Unlock all",
	Callback = function()
		for _, entry in ipairs(lockables) do
			entry.component:Unlock()
		end
		refreshLockStatus()
	end,
})
lockControls:Button({
	Name = "Lock next unlocked",
	Callback = function()
		for _, entry in ipairs(lockables) do
			if not entry.component:IsLocked() then
				entry.component:Lock("Locked from Lock controls")
				refreshLockStatus()
				print("[Demo] Locked", entry.name)
				return
			end
		end
		window:Toast({ Title = "All locked", Description = "Every registered control is already locked.", Duration = 3 })
	end,
})
lockControls:Button({
	Name = "Set slider 75 (programmatic)",
	Callback = function()
		lockSlider:UpdateValue(75)
		print("[Demo] Lockable slider set while " .. (lockSlider:IsLocked() and "locked" or "unlocked"))
	end,
})
lockControls:Button({
	Name = "Set stepper 42 (programmatic)",
	Callback = function()
		lockStepper:SetValue(42)
		print("[Demo] Lockable stepper set while " .. (lockStepper:IsLocked() and "locked" or "unlocked"))
	end,
})
lockControls:Button({
	Name = "Set input text (programmatic)",
	Callback = function()
		lockInput:SetText("Programmatic")
		print("[Demo] Lockable input set while " .. (lockInput:IsLocked() and "locked" or "unlocked"))
	end,
})
lockControls:Button({
	Name = "Read back values",
	Callback = function()
		local summary = string.format(
			"slider %.1f, stepper %d, input '%s'",
			lockSlider:GetValue(),
			lockStepper:GetValue(),
			lockInput:GetText()
		)
		print("[Demo] " .. summary)
		window:Toast({ Title = "Lockable values", Description = summary, Duration = 4 })
	end,
})

local vaultToggle
local function setVaultLocked(locked, notify)
	if locked then
		vaultTab:Lock("Unlock from the Locks tab")
	else
		vaultTab:Unlock()
	end
	if vaultToggle then
		vaultToggle:UpdateState(not locked)
	end
	refreshLockStatus()
	if locked and window.TabGroup and window.TabGroup.ActiveTab == vaultTab then
		window:NavigateTo("Home")
	end
	if notify then
		window:Toast({
			Title = if locked then "Vault locked" else "Vault unlocked",
			Description = if locked
				then "The tab can no longer be opened."
				else "NavigateTo('Vault') or click the Vault tab now works.",
			Duration = 3,
		})
	end
end

local vaultSection = locksTab:Section({ Name = "Locked tab: Vault", Side = "Right" })
vaultSection:Paragraph({
	Title = "Locked tabs",
	Description = "The Vault tab starts unlocked. Turn the switch off to lock it: it cannot be selected while locked, and NavigateTo('Vault') returns false. Turn it back on to visit the page.",
})
vaultSection:Button({
	Name = "Try NavigateTo('Vault')",
	Callback = function()
		if window:NavigateTo("Vault") then
			print("[Demo] NavigateTo('Vault') succeeded")
		else
			print("[Demo] NavigateTo('Vault') refused: tab is locked")
			window:Toast({
				Title = "Vault is locked",
				Description = "Unlock the Vault tab before navigating to it.",
				Duration = 3,
			})
		end
	end,
})
vaultToggle = vaultSection:Toggle({
	Name = "Vault tab unlocked",
	Default = true,
	Callback = function(on)
		setVaultLocked(not on, true)
	end,
})

local foldControls = locksTab:Section({ Name = "Fold controls", Side = "Right" })
foldControls:Paragraph({
	Title = "Fold API",
	Description = "Collapse and Expand animate the clipped fold; pass true for an instant snap. ToggleCollapsed flips the current state.",
})
foldControls:Button({
	Name = "Collapse fold target",
	Callback = function()
		foldTarget:Collapse()
	end,
})
foldControls:Button({
	Name = "Expand fold target",
	Callback = function()
		foldTarget:Expand()
	end,
})
foldControls:Button({
	Name = "Toggle fold target",
	Callback = function()
		foldTarget:ToggleCollapsed()
	end,
})
foldControls:Button({
	Name = "Collapse instantly",
	Callback = function()
		foldTarget:Collapse(true)
	end,
})
foldControls:Button({
	Name = "Read fold state",
	Callback = function()
		local collapsed = foldTarget:IsCollapsed()
		print("[Demo] Fold target collapsed:", collapsed)
		window:Toast({
			Title = "Fold state",
			Description = collapsed and "Fold target is collapsed." or "Fold target is expanded.",
			Duration = 2.5,
		})
	end,
})

local searchableFold = locksTab:Section({
	Name = "Collapsed search target",
	Side = "Right",
	Collapsible = true,
	Collapsed = true,
})
searchableFold:Paragraph({
	Title = "Quantum Anchor",
	Description = "This section starts collapsed. Search 'quantum' on the Locks tab and the section opens by itself while the query matches; clear the query and it folds back.",
})
searchableFold:Label({
	Text = "Quantum Anchor label inside a collapsed section",
	ShowContainer = false,
	ShowStroke = false,
})

refreshLockStatus()

-- Developer -----------------------------------------------------------------
local consoleSection = developerTab:Section({ Name = "Console", Side = "Left" })

local demoConsole = consoleSection:Console({
	Name = "Output",
	Height = 140,
	Follow = true,
	MaxLines = 200,
	Text = "[Aetheris] Console ready.\nWaiting for output...",
	RichText = true,
})

local consoleLine = 0
local consoleControls = developerTab:Section({ Name = "Console Controls", Side = "Right" })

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

local codeSection = developerTab:Section({ Name = "CodeView", Side = "Left" })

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

local codeControls = developerTab:Section({ Name = "CodeView Editable", Side = "Right" })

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

local demoLanguage = "javascript"
codeControls:Button({
	Name = "Swap language (SetLanguage)",
	Callback = function()
		demoLanguage = if demoLanguage == "lua" then "javascript" else "lua"
		demoCodeEdit:SetLanguage(demoLanguage)
		print("[Aetheris Demo] language ->", demoLanguage)
	end,
})

local executorSection = developerTab:Section({ Name = "Executor Detection", Side = "Left" })
executorSection:Paragraph({
	Title = "Executor detection",
	Description = "Checks which executor-only globals exist in this environment. Studio reports no executor functions; an executor lists its name, hooks, filesystem, clipboard, custom assets, request APIs and extra helpers. Detection is informational only.",
})

local executorStatus = executorSection:Status({
	Name = "Environment",
	Entries = {
		{ "env", "Not scanned", "orange" },
		{ "executor", "Not scanned", "orange" },
		{ "hooks", "Not scanned", "orange" },
		{ "files", "Not scanned", "orange" },
		{ "clipboard", "Not scanned", "orange" },
		{ "assets", "Not scanned", "orange" },
		{ "network", "Not scanned", "orange" },
		{ "extra", "Not scanned", "orange" },
	},
})

local executorLogSection = developerTab:Section({ Name = "Detection Output", Side = "Right" })
executorLogSection:Paragraph({
	Title = "Capability checks",
	Description = "The top of the output records RunService:IsStudio() and identifyexecutor when present. getfenv(0) is read inside pcall so plain Roblox clients fall back to an empty table instead of erroring.",
})

local detectionConsole = executorLogSection:Console({
	Name = "Capability checks",
	Height = 150,
	Follow = true,
	MaxLines = 100,
	Text = "Press Run detection to scan this environment.",
})

local function executorEnvironment()
	local ok, env = pcall(function()
		return getfenv(0)
	end)
	if ok and type(env) == "table" then
		return env
	end
	return {}
end

local function hasEnvFunction(env, name)
	return type(rawget(env, name)) == "function"
end

local function collectEnvFunctions(env, names)
	local present = {}
	for _, name in ipairs(names) do
		if hasEnvFunction(env, name) then
			present[#present + 1] = name
		end
	end
	return present
end

local function summarizeNames(list)
	if #list == 0 then
		return "None"
	end
	if #list <= 2 then
		return table.concat(list, ", ")
	end
	return string.format("%d found (%s...)", #list, table.concat({ list[1], list[2] }, ", "))
end

local function runExecutorDetection(notify)
	local env = executorEnvironment()
	local studio = RunService:IsStudio()

	local executorName, executorVersion = nil, nil
	local identify = rawget(env, "identifyexecutor")
	if type(identify) == "function" then
		local ok, name, version = pcall(identify)
		if ok then
			if type(name) == "string" and name ~= "" then
				executorName = name
			end
			if type(version) == "string" and version ~= "" then
				executorVersion = version
			end
		end
	end
	if not executorName then
		local altIdentify = rawget(env, "getexecutorname")
		if type(altIdentify) == "function" then
			local ok, name = pcall(altIdentify)
			if ok and type(name) == "string" and name ~= "" then
				executorName = name
			end
		end
	end

	local hooks = collectEnvFunctions(env, {
		"hookfunction",
		"hookmetamethod",
		"replaceclosure",
		"getconnections",
		"firesignal",
		"sethiddenproperty",
		"getrawmetatable",
		"setreadonly",
		"checkcaller",
	})
	local files = collectEnvFunctions(env, {
		"writefile",
		"readfile",
		"appendfile",
		"isfile",
		"listfiles",
		"makefolder",
		"delfile",
	})
	local clipboard = collectEnvFunctions(env, {
		"setclipboard",
		"toclipboard",
		"setrbxclipboard",
		"getclipboard",
	})
	local assets = collectEnvFunctions(env, { "getcustomasset", "getsynasset" })
	local extras = collectEnvFunctions(env, {
		"loadstring",
		"getgenv",
		"gethui",
		"setfpscap",
		"queue_on_teleport",
		"queueonteleport",
		"cloneref",
		"firetouchinterest",
		"fireclickdetector",
		"decompile",
	})
	local network = {}
	if hasEnvFunction(env, "request") then
		network[#network + 1] = "request"
	end
	if hasEnvFunction(env, "http_request") then
		network[#network + 1] = "http_request"
	end
	if type(rawget(env, "syn")) == "table" then
		network[#network + 1] = "syn table"
	end
	local httpApi = rawget(env, "http")
	if type(httpApi) == "table" then
		network[#network + 1] = "http table"
		if type(rawget(httpApi, "request")) == "function" then
			network[#network + 1] = "http.request"
		end
	end

	local detected = executorName ~= nil or #hooks > 0 or #files > 0 or hasEnvFunction(env, "gethui")
	local executorLabel = if executorName
		then executorName .. (executorVersion and (" " .. executorVersion) or "")
		elseif studio then "not detected (Studio)"
		else "not detected"
	local present = "green"
	local missing = "orange"

	executorStatus:SetEntry(
		"env",
		if detected
			then "Executor environment"
			elseif studio then "Studio (plain Roblox)"
			else "Plain Roblox environment",
		if detected then present else missing
	)
	executorStatus:SetEntry("executor", executorLabel, if executorName then present else missing)
	executorStatus:SetEntry("hooks", summarizeNames(hooks), if #hooks > 0 then present else missing)
	executorStatus:SetEntry("files", summarizeNames(files), if #files > 0 then present else missing)
	executorStatus:SetEntry("clipboard", summarizeNames(clipboard), if #clipboard > 0 then present else missing)
	executorStatus:SetEntry("assets", summarizeNames(assets), if #assets > 0 then present else missing)
	executorStatus:SetEntry("network", summarizeNames(network), if #network > 0 then present else missing)
	executorStatus:SetEntry("extra", summarizeNames(extras), if #extras > 0 then present else missing)

	local lines = {
		string.format("RunService:IsStudio() = %s", tostring(studio)),
		string.format("identifyexecutor       %s", executorLabel),
		string.format("hooks                  %s", summarizeNames(hooks)),
		string.format("filesystem             %s", summarizeNames(files)),
		string.format("clipboard              %s", summarizeNames(clipboard)),
		string.format("custom assets          %s", summarizeNames(assets)),
		string.format("network                %s", summarizeNames(network)),
		string.format("extra                  %s", summarizeNames(extras)),
	}
	detectionConsole:Clear()
	for _, line in ipairs(lines) do
		detectionConsole:Append(line)
		if notify then
			print("[Aetheris Demo] [detect] " .. line)
		end
	end
	if notify then
		window:Toast({
			Title = "Detection finished",
			Description = if detected
				then "Executor functions found; see Environment."
				else "No executor functions found; see Environment.",
			Duration = 3,
		})
	end
end

executorSection:Button({
	Name = "Run detection",
	Callback = function()
		runExecutorDetection(true)
	end,
})
runExecutorDetection(false)

-- Premium -------------------------------------------------------------------
-- Tabs stay manual-lock only. Premium = true lives on sections and components.
local premiumControls = premiumTab:Section({ Name = "Premium mode", Side = "Left" })

premiumControls:Paragraph({
	Title = "Premium mode",
	Description = "Sections and individual components carry Premium = true and follow window:SetPremiumMode(). Premium mode only turns on after Premium.Check accepts the key, and SetPremiumMode(false) always locks them again.",
})

local revertingPremiumToggle = false
local premiumToggle
premiumToggle = premiumControls:Toggle({
	Name = "Premium mode",
	Default = window:IsPremiumMode(),
	Callback = function(on)
		if revertingPremiumToggle then
			revertingPremiumToggle = false
			return
		end
		if on and not window:IsPremium() then
			-- SetPremiumMode cannot unlock without a verified key result.
			revertingPremiumToggle = true
			premiumToggle:UpdateState(false)
			window:SetPremiumMode(false)
			window:Toast({
				Title = "Premium key required",
				Description = "This key did not pass the premium check.",
				Duration = 4,
			})
			return
		end
		local applied = window:SetPremiumMode(on)
		window:Toast({
			Title = applied and "Premium mode on" or "Premium mode off",
			Description = applied and "Premium items are unlocked." or "Premium items are locked.",
			Duration = 3,
		})
	end,
})

local premiumSection = premiumTab:Section({ Name = "Premium section", Side = "Left", Premium = true })

premiumSection:Paragraph({
	Title = "Whole-section lock",
	Description = "This card carries Premium = true, so premium mode covers the whole section with a centred lock badge. The action below has no mark of its own.",
})

premiumSection:Button({
	Name = "Section action",
	Callback = function()
		print("[Aetheris Demo] premium section action ran")
	end,
})

local premiumComponentSection = premiumTab:Section({ Name = "Premium component", Side = "Right" })

premiumComponentSection:Paragraph({
	Title = "Single-component lock",
	Description = "Only the action below carries Premium = true; the paragraph and the always-available button stay usable while premium mode is off.",
})

premiumComponentSection:Button({
	Name = "Premium action",
	Premium = true,
	Callback = function()
		-- Locks only shape the UI; check IsPremium() for anything that matters.
		if not window:IsPremium() then
			window:Toast({
				Title = "Premium required",
				Description = "This key did not pass the premium check.",
				Duration = 4,
			})
			return
		end
		print("[Aetheris Demo] premium action ran")
	end,
})

premiumComponentSection:Button({
	Name = "Always available",
	Callback = function()
		print("[Aetheris Demo] unmarked action ran")
	end,
})

local premiumInfo = premiumTab:Section({ Name = "Access checks", Side = "Right" })

premiumInfo:Paragraph({
	Title = "Verified access",
	Description = "window:IsPremium() only reports true when KeySystem.Premium.Check accepted the key. Client locks are a convenience and never access control.",
})

-- Vault (manually lockable tab) ---------------------------------------------
local vaultContent = vaultTab:Section({ Name = "Vault", Side = "Left" })
vaultContent:Paragraph({
	Title = "Vault",
	Description = "The Vault tab starts unlocked. Lock it from the Locks tab and it refuses clicks while NavigateTo returns false; unlock it again to come back.",
})
vaultContent:Label({
	Text = "Vault contents stay available while the tab is unlocked.",
	ShowContainer = false,
	ShowStroke = false,
})
vaultContent:Button({
	Name = "Lock Vault again",
	Callback = function()
		setVaultLocked(true, true)
	end,
})

-- Placeholder pages ---------------------------------------------------------
local function stubPage(tab, description)
	local section = tab:Section({ Name = tab.Name .. " Page", Side = "Left" })
	section:Paragraph({ Title = tab.Name, Description = description })
	section:Label({ Text = "Placeholder content - this page exists to test pill scrolling." })
end

stubPage(farmTab, "A stand-in farming page. Scroll the sidebar or the minimize pill to reach it.")
stubPage(followTab, "A stand-in follow page, kept clickable so tab switching and fades stay exercised.")
stubPage(spotsTab, "A stand-in teleport-spot page with no live logic behind the controls.")
stubPage(extraTab, "The last filler page; the pill should scroll cleanly to it without clipping.")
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

	local originalTheme = window._themeName or "Bordeaux"
	local otherTheme = if originalTheme == "Bordeaux" then "Basalt" else "Bordeaux"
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

	local themeSample = { "OneDark", "Lazuli", "Obsidian", "Glacier", "Basalt", "Marl", "CatppuccinMocha", "Saffron" }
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

local MEMORY_TOLERANCE_KB = 256
local MEMORY_TOLERANCE_INSTANCES = 8
local CAN_FORCE_GC = pcall(collectgarbage, "collect")

local function collectHeapKb()
	if CAN_FORCE_GC then
		collectgarbage("collect")
		collectgarbage("collect")
		return gcinfo()
	end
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

local STATIC_SHA_MESSAGE = string.rep("aetheris", 128)
local STATIC_SHA_EXPECTED = "cdc0962aec9d6fb9ead560abcd79267e05fd5d1b78c298408f7e452a9e772ad"

local function runStaticBenchmark()
	if benchRunning then
		return
	end
	benchRunning = true
	benchConsole:Clear()
	benchReport("Static benchmark: library load, catalogue counts, pure helper loops and heap")

	local failures = 0
	local checks = 0
	local function check(ok, label)
		checks += 1
		if not ok then
			failures += 1
			benchReport("! " .. label)
		end
	end

	local ok, err = pcall(function()
		local iconProvider = Aetheris.IconProvider
		local schema = Aetheris.HubSchema
		if not iconProvider or not schema then
			error("this Aetheris build does not expose IconProvider and HubSchema")
		end

		local iconCount = 0
		for _ in pairs(Aetheris.Icons or {}) do
			iconCount += 1
		end
		local themeCount = 0
		for name, def in pairs(Aetheris.ThemeDefinitions or {}) do
			if name ~= "Base" and type(def) == "table" then
				themeCount += 1
			end
		end
		local tabCount = if window.TabGroup then #window.TabGroup.Tabs else 0

		benchReport(string.format("Library load        %8.2f ms | source %s", libraryLoadSeconds * 1000, librarySource))
		benchReport(
			string.format(
				"Catalogue           %d local icons | %d themes | %d tabs | %d window instances",
				iconCount,
				themeCount,
				tabCount,
				uiInstanceCount()
			)
		)

		local function timeLoop(iterations, fn)
			local started = os.clock()
			for _ = 1, iterations do
				fn()
			end
			return (os.clock() - started) * 1000
		end

		local function reportLoop(label, iterations, ms)
			benchReport(
				string.format("Loop %-14s x%-5d %8.2f ms | %8.2f us/op", label, iterations, ms, ms * 1000 / iterations)
			)
		end

		local digest = schema.Sha256(STATIC_SHA_MESSAGE)
		local iterations = 100
		local shaMs = timeLoop(iterations, function()
			schema.Sha256(STATIC_SHA_MESSAGE)
		end)
		reportLoop("Sha256 (1 KB)", iterations, shaMs)
		check(digest == STATIC_SHA_EXPECTED, "Sha256 digest mismatch")

		local settingsInput = {
			UI = { Theme = "Obsidian", UIScale = 1.1, MinimizeKey = "m", CompactMode = "always" },
			Spots = { { Name = "Spot A", CFrame = { 1, 2, 3 } } },
		}
		local normalized = schema.NormalizePluginSettings(settingsInput)
		iterations = 500
		local settingsMs = timeLoop(iterations, function()
			schema.NormalizePluginSettings(settingsInput)
		end)
		reportLoop("NormalizePlugin", iterations, settingsMs)
		check(normalized.UI.Theme == "Obsidian" and normalized.UI.MinimizeKey == "M", "plugin settings normalize")

		iterations = 2000
		local compareMs = timeLoop(iterations, function()
			schema.CompareVersions("1.18.4", "1.18.3")
		end)
		reportLoop("CompareVersions", iterations, compareMs)
		check(schema.CompareVersions("1.18.4", "1.18.3") > 0, "version compare")

		iterations = 1000
		local slugMs = timeLoop(iterations, function()
			schema.Slugify("Kajiri UI Config & Spots 1.0.1")
		end)
		reportLoop("Slugify", iterations, slugMs)
		check(schema.Slugify("Kajiri UI Config & Spots 1.0.1") == "kajiri-ui-config-spots-1-0-1", "slug")

		local sampleDef = schema.NormalizeDef({
			Id = "plugin:static-bench",
			Name = "Static Bench",
			Kind = "plugin",
			Tags = { "farm", "auto" },
			Version = "1.2.3",
		})
		iterations = 2000
		local queryMs = timeLoop(iterations, function()
			schema.MatchesQuery(sampleDef, "static farm")
		end)
		reportLoop("MatchesQuery", iterations, queryMs)
		check(schema.MatchesQuery(sampleDef, "static farm") == true, "query match")

		iterations = 2000
		local nameMs = timeLoop(iterations, function()
			iconProvider.NormalizeName("  Sliders_Horizontal  ")
		end)
		reportLoop("NormalizeName", iterations, nameMs)
		check(iconProvider.NormalizeName("  Sliders_Horizontal  ") == "sliders-horizontal", "icon name normalize")

		local resolved = iconProvider.Resolve("house")
		iterations = 1000
		local resolveMs = timeLoop(iterations, function()
			iconProvider.Resolve("house")
		end)
		reportLoop("Resolve cached", iterations, resolveMs)
		check(resolved ~= nil and type(resolved.Url) == "string" and resolved.Url ~= "", "icon resolve")

		local heapBefore = gcinfo()
		local instancesBefore = uiInstanceCount()
		local checksumCount = 0
		local lastDigest = ""
		for _ = 1, 20 do
			local scratch = {}
			for index = 1, 100 do
				scratch[index] = schema.Sha256("scratch-" .. index)
			end
			checksumCount += #scratch
			lastDigest = scratch[100]
		end
		local heapAfter = gcinfo()
		local instanceDelta = uiInstanceCount() - instancesBefore
		benchReport(
			string.format(
				"Heap scratch        +%d KB gcinfo (informational) | instances %+d | %d checksums",
				heapAfter - heapBefore,
				instanceDelta,
				checksumCount
			)
		)
		check(checksumCount == 2000 and #lastDigest == 64, "scratch workload")
		check(instanceDelta == 0, "scratch workload must not create instances")
	end)

	if not ok then
		failures += 1
		benchReport("Static benchmark FAILED | " .. tostring(err))
	elseif failures == 0 then
		benchReport(string.format("Static benchmark PASS | %d checks", checks))
	else
		benchReport(string.format("Static benchmark FAILED | %d of %d checks failed", failures, checks))
	end
	benchRunning = false
end

local function runMemoryTest()
	if benchRunning then
		return
	end
	benchRunning = true
	benchConsole:Clear()
	benchReport("Memory test: binding counter, gcinfo heap, live Instances")
	task.wait(0.2)

	local themeManager = Aetheris.ThemeManager
	if not themeManager or not themeManager.GetDebugStats then
		benchReport("Memory test SKIP | this Aetheris build does not expose ThemeManager.GetDebugStats")
		benchRunning = false
		return
	end
	local themeDefinitions = Aetheris.ThemeDefinitions or {}
	local originalTheme = window._themeName or "Obsidian"
	local holder
	local interactionHolder

	local ok, err = pcall(function()
		local baselineInstances = uiInstanceCount()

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

		for _, target in ipairs(targets) do
			themeManager.BindColor(target, "BackgroundColor3", "AccentColor")
			themeManager.Unbind(target, "BackgroundColor3")
		end
		task.wait(0.1)

		local baselineStats = themeManager.GetDebugStats()
		local baselineKb = collectHeapKb()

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

		for _, target in ipairs(targets) do
			target:Destroy()
		end
		holder:Destroy()
		task.wait(0.2)
		local destroyStats = themeManager.GetDebugStats()
		local destroyKb = collectHeapKb() - baselineKb
		local destroyInstances = uiInstanceCount() - baselineInstances

		local themeNames =
			{ "OneDark", "Lazuli", "Glacier", "Basalt", "Marl", "CatppuccinMocha", "Saffron", "Obsidian" }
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

		benchTable:Open()
		task.wait(0.2)
		benchTable:Close()
		task.wait(0.3)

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
	local originalTheme = window._themeName or "Obsidian"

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
		for _ = 1, 3 do
			for _, tab in ipairs(tabs) do
				group:SetActiveTab(tab)
				task.wait(0.03)
			end
		end

		local themes = Aetheris.ThemeDefinitions or {}
		for _, name in ipairs({
			"OneDark",
			"Lazuli",
			"Glacier",
			"Basalt",
			"Marl",
			"CatppuccinMocha",
			"Saffron",
			"Obsidian",
		}) do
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

local FADE_TOLERANCE = 0.02

local function runFadeTest()
	if benchRunning then
		return
	end
	benchRunning = true
	benchConsole:Clear()
	benchReport("Component fade test: minimize, audit every opacity, restore, audit again")

	local Fade = Aetheris.Fade
	if not Fade or not Fade.Targets then
		benchReport("Fade test SKIP | this Aetheris build does not expose Fade.Targets")
		benchRunning = false
		return
	end

	if not window.MainFrame.Visible then
		window:ToggleMinimize()
		task.wait(0.5)
	end

	local function collectTargets()
		local out = {}
		for _, entry in ipairs(Fade.Targets(window.MainFrame, true, false)) do
			out[#out + 1] = entry
		end
		local page = window:GetActivePage()
		local layer = page and page.Parent
		if layer then
			for _, entry in ipairs(Fade.Targets(layer, false, false)) do
				out[#out + 1] = entry
			end
		end
		return out
	end

	local function readNumber(entry)
		local value = entry.Instance[entry.Property]
		if type(value) == "number" then
			return value
		end
		return nil
	end

	-- MODE_VEIL backgrounds go to 0; everything else goes to 1.
	local function hiddenValue(entry)
		return entry.Mode == 2 and 0 or 1
	end

	local function auditTargets(list, expectedFor)
		local total, checked, bad = #list, 0, 0
		local offenders = {}
		for _, entry in ipairs(list) do
			local value = readNumber(entry)
			local expected = expectedFor(entry)
			if value ~= nil and expected ~= nil then
				checked += 1
				if math.abs(value - expected) > FADE_TOLERANCE then
					bad += 1
					if #offenders < 6 then
						offenders[#offenders + 1] = string.format(
							"%s.%s %.2f (want %.2f)",
							entry.Instance:GetFullName(),
							entry.Property,
							value,
							expected
						)
					end
				end
			end
		end
		return total, checked, bad, offenders
	end

	local ok, err = pcall(function()
		benchTable:Open()
		task.wait(0.25)

		local Fade = Aetheris.Fade
		if Fade and Fade.Unmanaged then
			local misses = {}
			for _, miss in ipairs(Fade.Unmanaged(window.MainFrame, true)) do
				misses[#misses + 1] = miss
			end
			local page = window:GetActivePage()
			local layer = page and page.Parent
			if layer then
				for _, miss in ipairs(Fade.Unmanaged(layer, false)) do
					misses[#misses + 1] = miss
				end
			end
			benchReport(
				string.format(
					"Fade coverage      %s | %d unmanaged opacity targets",
					if #misses == 0 then "PASS" else "FAIL",
					#misses
				)
			)
			for index = 1, math.min(#misses, 8) do
				local miss = misses[index]
				benchReport("  miss " .. tostring(miss.Instance:GetFullName()) .. " | " .. tostring(miss.Reason))
			end
		else
			benchReport("Fade coverage SKIP | this build does not expose Fade.Unmanaged")
		end

		window:ToggleMinimize()
		task.wait(0.08)
		local moving = 0
		for _, entry in ipairs(collectTargets()) do
			local value = readNumber(entry)
			if value ~= nil and value > 0.03 and value < 0.97 then
				moving += 1
			end
		end

		task.wait(0.5)
		local hiddenList = collectTargets()
		local outTotal, outChecked, outBad, outOffenders = auditTargets(hiddenList, hiddenValue)
		benchReport(
			string.format(
				"Fade out           %s | %d/%d targets at hidden | %d moving mid-fade | %d off",
				if outBad == 0 then "PASS" else "FAIL",
				outChecked,
				outTotal,
				moving,
				outBad
			)
		)

		window:ToggleMinimize()
		task.wait(0.5)
		local inTotal, inChecked, inBad, inOffenders = auditTargets(hiddenList, function(entry)
			return entry.Rest
		end)
		benchReport(
			string.format(
				"Fade in            %s | %d/%d targets back at rest | %d off",
				if inBad == 0 then "PASS" else "FAIL",
				inChecked,
				inTotal,
				inBad
			)
		)

		for _, line in ipairs(outOffenders) do
			benchReport("  out " .. line)
		end
		for _, line in ipairs(inOffenders) do
			benchReport("  in  " .. line)
		end
	end)

	pcall(function()
		benchTable:Close()
	end)
	if not window.MainFrame.Visible then
		window:ToggleMinimize()
		task.wait(0.5)
	end
	benchRunning = false
	if not ok then
		benchReport("Fade test FAILED | " .. tostring(err))
	end
end

benchResults:Paragraph({
	Title = "Static benchmark",
	Description = "Reports the library load time recorded at the top of this script, counts local icons, themes, tabs and window instances, then loops the pure helpers (SHA-256, plugin settings, version compare, slug, search match, icon normalise and cached resolve) with exact-value checks and a scratch heap delta. Studio heap and GC numbers are informational and differ from the Lune pure benchmarks in tests/bench.luau.",
})

benchResults:Button({
	Name = "Run static benchmark",
	Callback = runStaticBenchmark,
})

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

benchResults:Paragraph({
	Title = "Fade test",
	Description = "Minimizes the window with the data table popup open, then reads every opacity property Aetheris fades (backgrounds, text, placeholders, images, gradients, strokes, group transparency, video) and asserts each one reached fully hidden. A coverage audit first proves the engine found every opacity target in the shell and the active page. Scrollbars fade themselves, so they are checked separately. Restores the window and asserts every target returned to the value captured before the fade. Offenders are named, not counted only.",
})

benchResults:Button({
	Name = "Run fade test",
	Callback = runFadeTest,
})

benchControls:Paragraph({
	Title = "Measured, not guessed",
	Description = "The benchmark opens the 200-row table, scrolls it, sweeps the incremental row methods, replaces the full row set, types and swaps filters, cycles sort keys, re-themes rapidly and churns the popup, then reports row-frame creation deltas from GetDebugStats.",
})

benchControls:Button({
	Name = "Run benchmark",
	Callback = runBenchmark,
})

print(
	"[Aetheris Demo] Window built. Tabs: Home, Controls, Inputs, Feedback, Media, Data, Settings, Locks, Developer, Premium, Vault, Plugins, Benchmark, Farm, Follow, Spots, Extra"
)
print("[Aetheris Demo] Active tab:", window.TabGroup.ActiveTab.Name)
print(
	"[Aetheris Demo] All components exercised: Toggle, Slider, Keybind, TextInput, Stepper, RadioButton(Group), Dropdown, ColorPicker, Status, ProgressBar, Button, Label, Paragraph, Divider, Video, Carousel, Viewport, LiveStat, Console, CodeView, DataTable, Graph."
)
print(
	"[Aetheris Demo] Feature tabs: current-page search and fold targets, lockable components and sections with status counts, premium section/component locks, a manually lockable Vault tab and custom settings page with NavigateTo checks, executor detection and the benchmark suite."
)
print(
	"[Aetheris Demo] Secure mode off (AETHERIS_SECUREMODE = false); Component API: SetName, SetVisible/GetVisible, Destroy, Status:AddEntry."
)
print(
	"[Aetheris Demo] Plugins tab uses window:Plugins(); demo plugins and scripts are registered but scripts never auto-run."
)

window:OnDestroy(function()
	task.cancel(graphThread)
	print("[Aetheris Demo] OnDestroy: graph feed stopped")
end)
