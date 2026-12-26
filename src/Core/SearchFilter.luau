--[[
	Aetheris/Core/SearchFilter.luau

	Filters a page by text so a query narrows components inside each section
	instead of only hiding whole sections. Labels are indexed once per page and
	cached until the tree changes, and match summaries feed the cross-page board.
	License: MPL-2.0 - https://mozilla.org/MPL/2.0/
	Copyright (c) 2026 Saint0-0
]]

local PageFade = require("../Utils/PageFade")
local UUID = require("../Utils/UUID")
local Constants = require("../Constants")
local SearchResults = require("./SearchResults")

local SearchFilter = {}

local function colorToHex(c)
	local r = math.floor(c.R * 255 + 0.5)
	local g = math.floor(c.G * 255 + 0.5)
	local b = math.floor(c.B * 255 + 0.5)
	return string.format("#%02X%02X%02X", r, g, b)
end

function SearchFilter.Highlight(base, query, color)
	return SearchResults.BuildHighlight(base, query, colorToHex(color or Color3.fromRGB(96, 165, 250)))
end

local indexByPage = setmetatable({}, { __mode = "k" })
local dirtyByPage = setmetatable({}, { __mode = "k" })
local connectedByPage = setmetatable({}, { __mode = "k" })
local queryByPage = setmetatable({}, { __mode = "k" })
local accentByPage = setmetatable({}, { __mode = "k" })
local matchesByPage = setmetatable({}, { __mode = "k" })
local othersByPage = setmetatable({}, { __mode = "k" })
local boardByPage = setmetatable({}, { __mode = "k" })
local boardQueryByPage = setmetatable({}, { __mode = "k" })
local boardThemeByPage = setmetatable({}, { __mode = "k" })
local boardMountByPage = setmetatable({}, { __mode = "k" })

local function resolveAccent(theme)
	return (theme and (theme.AccentColor or theme.PrimaryColor)) or Color3.fromRGB(96, 165, 250)
end

local function nearestAncestor(instance, attribute)
	local parent = instance.Parent
	while parent do
		if parent:GetAttribute(attribute) then
			return parent
		end
		parent = parent.Parent
	end
	return nil
end

local function buildIndex(page, previous)
	local sections = {}
	local components = {}
	local componentByRoot = {}
	local sectionByInstance = {}

	local function ensureSection(section)
		local record = sectionByInstance[section]
		if not record then
			record = { instance = section, titleLabels = {}, components = {} }
			local old = previous and previous.sectionByInstance[section]
			if old then
				record.hidden = old.hidden
			end
			sectionByInstance[section] = record
			sections[#sections + 1] = record
		end
		return record
	end

	local function ensureComponent(root)
		local record = componentByRoot[root]
		if not record then
			local sectionRoot = nearestAncestor(root, UUID.Static("IsSection"))
			record = {
				root = root,
				section = sectionRoot and ensureSection(sectionRoot) or nil,
				labels = {},
			}
			local old = previous and previous.componentByRoot[root]
			if old then
				record.hidden = old.hidden
				record.hiddenWasVisible = old.hiddenWasVisible
			end
			componentByRoot[root] = record
			components[#components + 1] = record
			if record.section then
				record.section.components[#record.section.components + 1] = record
			end
		end
		return record
	end

	for _, d in ipairs(page:GetDescendants()) do
		if d:GetAttribute(UUID.Static("IsSection")) then
			ensureSection(d)
		elseif d:GetAttribute(UUID.Static("IsComponentContainer")) then
			ensureComponent(d)
		end
	end

	for _, d in ipairs(page:GetDescendants()) do
		if d:IsA("TextLabel") or d:IsA("TextButton") then
			local name = d.Name
			if name == UUID.Static("ElementName") or name == UUID.Static("LabelDescription") then
				local componentRoot = nearestAncestor(d, UUID.Static("IsComponentContainer"))
				local component = componentRoot and componentByRoot[componentRoot]
				if component then
					component.labels[#component.labels + 1] = d
				end
			elseif name == UUID.Static("SectionTitle") then
				local sectionRoot = nearestAncestor(d, UUID.Static("IsSection"))
				if sectionRoot then
					local section = ensureSection(sectionRoot)
					section.titleLabels[#section.titleLabels + 1] = d
				end
			end
		end
	end

	return {
		sections = sections,
		components = components,
		componentByRoot = componentByRoot,
		sectionByInstance = sectionByInstance,
	}
end

local function getIndex(page)
	local idx = indexByPage[page]
	if idx and not dirtyByPage[page] then
		return idx
	end
	idx = buildIndex(page, idx)
	indexByPage[page] = idx
	dirtyByPage[page] = nil
	if not connectedByPage[page] then
		connectedByPage[page] = true
		page.DescendantAdded:Connect(function()
			dirtyByPage[page] = true
		end)
		page.DescendantRemoving:Connect(function()
			dirtyByPage[page] = true
		end)
	end
	return idx
end

local function baseText(label)
	local base = label:GetAttribute(UUID.Static("SearchBaseText"))
	if base == nil then
		base = label.Text
		label:SetAttribute(UUID.Static("SearchBaseText"), base)
		label:SetAttribute(UUID.Static("SearchBaseRich"), label.RichText)
		return base
	end
	local current = label.Text
	if current ~= base and current ~= label:GetAttribute(UUID.Static("SearchHighlightText")) then
		base = current
		label:SetAttribute(UUID.Static("SearchBaseText"), base)
		label:SetAttribute(UUID.Static("SearchBaseRich"), label.RichText)
		label:SetAttribute(UUID.Static("SearchHighlightText"), nil)
	end
	return base
end

local function restore(label)
	local base = label:GetAttribute(UUID.Static("SearchBaseText"))
	if base == nil then
		return
	end
	label.Text = base
	local rich = label:GetAttribute(UUID.Static("SearchBaseRich"))
	if rich ~= nil then
		label.RichText = rich
	end
	label:SetAttribute(UUID.Static("SearchBaseText"), nil)
	label:SetAttribute(UUID.Static("SearchBaseRich"), nil)
	label:SetAttribute(UUID.Static("SearchHighlightText"), nil)
end

local function highlight(label, query, hex)
	local base = baseText(label)
	local painted = SearchResults.BuildHighlight(base, query, hex)
	if painted then
		label.RichText = true
		label.Text = painted
		label:SetAttribute(UUID.Static("SearchHighlightText"), painted)
		return true
	end
	label.Text = base
	local rich = label:GetAttribute(UUID.Static("SearchBaseRich"))
	if rich ~= nil then
		label.RichText = rich
	end
	label:SetAttribute(UUID.Static("SearchHighlightText"), nil)
	return false
end

local function showComponent(record)
	local root = record.root
	if not root.Parent then
		return
	end
	if not record.hidden then
		-- Do not force visibility on a component the app hid for its own reasons.
		if record.hiddenWasVisible ~= false and not root.Visible then
			root.Visible = true
		end
		return
	end
	record.hidden = false
	if record.hiddenWasVisible ~= false then
		root.Visible = true
		PageFade.Show(root, false, nil, PageFade.WINDOW_PRESET)
	end
end

local function hideComponent(record)
	local root = record.root
	if not root.Parent then
		return
	end
	if record.hidden then
		return
	end
	record.hidden = true
	record.hiddenWasVisible = root.Visible
	if not root.Visible then
		return
	end
	PageFade.Hide(root, false, function()
		-- The record is the source of truth; a stale fade token must not decide visibility.
		if not root.Parent or not record.hidden then
			return
		end
		root.Visible = false
	end, PageFade.WINDOW_PRESET)
end

local function showSection(record, animate)
	local section = record.instance
	if not section.Parent then
		return
	end
	if not record.hidden and section.Visible then
		return
	end
	section.Visible = true
	if not animate then
		PageFade.Snap(section, 0)
	else
		PageFade.Show(section, false, nil, PageFade.WINDOW_PRESET)
	end
	record.hidden = false
end

local function hideSection(record)
	local section = record.instance
	if not section.Parent then
		return
	end
	if record.hidden then
		return
	end
	record.hidden = true
	PageFade.Hide(section, false, function()
		if not section.Parent or not record.hidden then
			return
		end
		section.Visible = false
	end, PageFade.WINDOW_PRESET)
end

local function destroyBoard(page)
	local board = boardByPage[page]
	boardByPage[page] = nil
	if board and board.Parent then
		board:Destroy()
	end
end

local function ensureBoard(page, mountParent, theme)
	local board = boardByPage[page]
	if board and board.Parent ~= mountParent then
		board:Destroy()
		board = nil
	end
	if board and not board.Parent then
		board = nil
	end
	if not board then
		board = Instance.new("Frame")
		board.Name = UUID.Static("SearchOtherResults")
		board.BorderSizePixel = 0
		board.Size = UDim2.fromScale(1, 0)
		board.AutomaticSize = Enum.AutomaticSize.Y
		board.LayoutOrder = -1
		board.Parent = mountParent
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0, 6)
		corner.Parent = board
		local layout = Instance.new("UIListLayout")
		layout.FillDirection = Enum.FillDirection.Vertical
		layout.HorizontalAlignment = Enum.HorizontalAlignment.Left
		layout.Padding = UDim.new(0, 6)
		layout.SortOrder = Enum.SortOrder.LayoutOrder
		layout.Parent = board
		local padding = Instance.new("UIPadding")
		padding.PaddingTop = UDim.new(0, 10)
		padding.PaddingBottom = UDim.new(0, 12)
		padding.PaddingLeft = UDim.new(0, 15)
		padding.PaddingRight = UDim.new(0, 15)
		padding.Parent = board
		boardByPage[page] = board
	end
	board.BackgroundColor3 = (theme and theme.SectionBackgroundColor) or Color3.fromRGB(255, 255, 255)
	board.BackgroundTransparency = (theme and theme.SectionBackgroundTransparency) or 0.85
	for _, child in ipairs(board:GetChildren()) do
		if child:IsA("TextLabel") then
			child:Destroy()
		end
	end
	return board
end

local function createBoardLabel(board, order, opts)
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 0)
	label.AutomaticSize = Enum.AutomaticSize.Y
	label.BackgroundTransparency = 1
	label.BorderSizePixel = 0
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextYAlignment = Enum.TextYAlignment.Top
	label.FontFace = Constants.Font(opts.weight or Enum.FontWeight.Medium)
	label.TextSize = opts.textSize
	label.TextColor3 = opts.color
	label.TextTransparency = opts.transparency or 0
	label.TextWrapped = opts.wrapped == true
	label.RichText = opts.rich == true
	label.Text = opts.text
	label.LayoutOrder = order
	label.Parent = board
	return label
end

local function renderBoard(page, results, query, theme, mountParent)
	if not mountParent or not mountParent.Parent then
		destroyBoard(page)
		return
	end
	local total = 0
	for _, other in ipairs(results) do
		total += SearchResults.CountMatches(other.Matches)
	end
	if total == 0 then
		destroyBoard(page)
		return
	end
	local board = ensureBoard(page, mountParent, theme)
	local accent = resolveAccent(theme)
	local accentHex = colorToHex(accent)
	local mutedHex = colorToHex((theme and theme.SecondaryTextColor) or Color3.fromRGB(200, 200, 200))
	createBoardLabel(board, 0, {
		text = 'Also found on other pages <font color="' .. mutedHex .. '">(' .. total .. ")</font>",
		rich = true,
		textSize = 13,
		weight = Enum.FontWeight.SemiBold,
		color = (theme and theme.TitleTextColor) or Color3.fromRGB(255, 255, 255),
		transparency = 0.15,
	})
	local order = 1
	for _, other in ipairs(results) do
		local pageName = tostring(other.Name or "")
		if pageName == "" then
			pageName = "Another page"
		end
		createBoardLabel(board, order, {
			text = pageName,
			textSize = 12,
			weight = Enum.FontWeight.SemiBold,
			color = accent,
			transparency = 0.15,
		})
		order += 1
		for _, entry in ipairs(other.Matches or {}) do
			local labelText = SearchResults.BuildHighlight(entry.Label, query, accentHex)
				or SearchResults.EscapeRich(entry.Label)
			local prefix = if entry.Section ~= "" then entry.Section else "Section"
			createBoardLabel(board, order, {
				text = '<font color="'
					.. mutedHex
					.. '">'
					.. SearchResults.EscapeRich(prefix)
					.. "</font>  /  "
					.. labelText,
				rich = true,
				wrapped = true,
				textSize = 12,
				weight = Enum.FontWeight.Medium,
				color = (theme and theme.PrimaryTextColor) or Color3.fromRGB(255, 255, 255),
				transparency = (theme and theme.PrimaryTextTransparency) or 0.1,
			})
			order += 1
		end
	end
end

function SearchFilter.Apply(page, query, theme)
	if not page then
		return {}
	end
	query = string.lower(query or "")
	if query == "" then
		SearchFilter.Clear(page)
		return {}
	end
	queryByPage[page] = query
	local accent = resolveAccent(theme)
	accentByPage[page] = accent
	local hex = colorToHex(accent)
	local idx = getIndex(page)
	local matches = {}
	local sectionNames = {}
	for _, section in ipairs(idx.sections) do
		local first = section.titleLabels[1]
		sectionNames[section] = first and baseText(first) or ""
	end

	local matchingLabelsByComponent = {}
	local matchedSections = {}
	for _, component in ipairs(idx.components) do
		local matched = false
		local matchingLabels = {}
		for _, label in ipairs(component.labels) do
			local base = baseText(label)
			if SearchResults.Matches(base, query) then
				matched = true
				matchingLabels[#matchingLabels + 1] = base
			end
			highlight(label, query, hex)
		end
		component.matched = matched
		matchingLabelsByComponent[component] = matchingLabels
		if matched and component.section then
			matchedSections[component.section] = true
		end
	end

	local sectionExpanded = UUID.Static("SectionSearchExpanded")
	for _, section in ipairs(idx.sections) do
		local titleMatch = false
		for _, label in ipairs(section.titleLabels) do
			local base = baseText(label)
			if SearchResults.Matches(base, query) then
				titleMatch = true
				SearchResults.AddMatch(matches, "", base)
			end
			highlight(label, query, hex)
		end
		local visible = titleMatch or matchedSections[section] == true
		-- Collapsed sections temporarily open while a query shows their matches.
		if section.instance:GetAttribute(sectionExpanded) ~= visible then
			section.instance:SetAttribute(sectionExpanded, visible)
		end
		for _, component in ipairs(section.components) do
			for _, base in ipairs(matchingLabelsByComponent[component] or {}) do
				SearchResults.AddMatch(matches, sectionNames[section] or "", base)
			end
		end
		if visible then
			showSection(section, true)
			for _, component in ipairs(section.components) do
				if titleMatch or component.matched then
					showComponent(component)
				else
					hideComponent(component)
				end
			end
		else
			hideSection(section)
		end
	end

	for _, component in ipairs(idx.components) do
		if not component.section then
			for _, base in ipairs(matchingLabelsByComponent[component] or {}) do
				SearchResults.AddMatch(matches, "", base)
			end
			if component.matched then
				showComponent(component)
			else
				hideComponent(component)
			end
		end
	end

	matchesByPage[page] = matches
	return matches
end

function SearchFilter.SetOtherResults(page, results, query, theme, mountParent)
	if not page then
		return
	end
	if not query or query == "" or type(results) ~= "table" or #results == 0 then
		othersByPage[page] = nil
		boardQueryByPage[page] = nil
		boardThemeByPage[page] = nil
		boardMountByPage[page] = nil
		destroyBoard(page)
		return
	end
	local copied = {}
	for _, other in ipairs(results) do
		if type(other) == "table" and SearchResults.CountMatches(other.Matches) > 0 then
			copied[#copied + 1] = other
		end
	end
	if #copied == 0 then
		othersByPage[page] = nil
		boardQueryByPage[page] = nil
		boardThemeByPage[page] = nil
		boardMountByPage[page] = nil
		destroyBoard(page)
		return
	end
	othersByPage[page] = copied
	boardQueryByPage[page] = query
	boardThemeByPage[page] = theme
	boardMountByPage[page] = mountParent
	renderBoard(page, copied, query, theme, mountParent)
end

function SearchFilter.GetMatches(page)
	if not page then
		return {}
	end
	return matchesByPage[page] or {}
end

function SearchFilter.GetOtherResults(page)
	if not page then
		return {}
	end
	return othersByPage[page] or {}
end

function SearchFilter.CountMatches(results)
	return SearchResults.CountMatches(results)
end

function SearchFilter.GetQuery(page)
	if not page then
		return nil
	end
	return queryByPage[page]
end

-- Re-highlights filtered pages and repaints stored boards under a new theme.
function SearchFilter.RefreshTheme(theme, scopeRoot)
	local targets = {}
	local seen = {}
	local function inScope(page)
		if not page.Parent then
			return false
		end
		return scopeRoot == nil or page == scopeRoot or page:IsDescendantOf(scopeRoot)
	end
	for page in pairs(queryByPage) do
		if inScope(page) then
			targets[#targets + 1] = page
			seen[page] = true
		end
	end
	for page in pairs(othersByPage) do
		if inScope(page) and not seen[page] then
			targets[#targets + 1] = page
			seen[page] = true
		end
	end
	for _, page in ipairs(targets) do
		local query = queryByPage[page]
		if query then
			SearchFilter.Apply(page, query, theme or { AccentColor = accentByPage[page] })
		end
		local others = othersByPage[page]
		if others and #others > 0 then
			local renderQuery = boardQueryByPage[page] or query
			local mount = boardMountByPage[page]
			if renderQuery and mount then
				SearchFilter.SetOtherResults(page, others, renderQuery, theme or boardThemeByPage[page], mount)
			end
		end
	end
end

function SearchFilter.Clear(page)
	if not page then
		return
	end
	local hadQuery = queryByPage[page] ~= nil
	queryByPage[page] = nil
	accentByPage[page] = nil
	matchesByPage[page] = nil
	othersByPage[page] = nil
	boardQueryByPage[page] = nil
	boardThemeByPage[page] = nil
	boardMountByPage[page] = nil
	destroyBoard(page)
	if not hadQuery then
		return
	end
	local idx = getIndex(page)
	for _, section in ipairs(idx.sections) do
		if section.instance:GetAttribute(UUID.Static("SectionSearchExpanded")) ~= false then
			section.instance:SetAttribute(UUID.Static("SectionSearchExpanded"), false)
		end
		showSection(section, true)
		for _, component in ipairs(section.components) do
			showComponent(component)
		end
		for _, label in ipairs(section.titleLabels) do
			restore(label)
		end
	end
	for _, component in ipairs(idx.components) do
		for _, label in ipairs(component.labels) do
			restore(label)
		end
	end
end

-- Every searched page has to be unfiltered, or a later tab switch shows hidden content.
function SearchFilter.ClearAll()
	local pages = {}
	local seen = {}
	for page in pairs(queryByPage) do
		if not seen[page] then
			seen[page] = true
			pages[#pages + 1] = page
		end
	end
	for page in pairs(othersByPage) do
		if not seen[page] then
			seen[page] = true
			pages[#pages + 1] = page
		end
	end
	for page in pairs(boardByPage) do
		if not seen[page] then
			seen[page] = true
			pages[#pages + 1] = page
		end
	end
	for _, page in ipairs(pages) do
		SearchFilter.Clear(page)
	end
end

return SearchFilter
