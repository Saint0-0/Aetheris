--[[
	Aetheris/Core/SearchFilter.luau

	Filters a page by text so a query narrows components inside each section
	instead of only hiding whole sections. Labels are indexed once per page and
	cached until the tree changes.
	License: MPL-2.0 - https://mozilla.org/MPL/2.0/
	Copyright (c) 2026 Saint0-0
]]

local PageFade = require("../Utils/PageFade")
local UUID = require("../Utils/UUID")

local SearchFilter = {}

local function colorToHex(c)
	local r = math.floor(c.R * 255 + 0.5)
	local g = math.floor(c.G * 255 + 0.5)
	local b = math.floor(c.B * 255 + 0.5)
	return string.format("#%02X%02X%02X", r, g, b)
end

local function escapeRich(s)
	s = string.gsub(s, "&", "&amp;")
	s = string.gsub(s, "<", "&lt;")
	s = string.gsub(s, ">", "&gt;")
	return s
end

local function buildHighlight(base, lower, lq, hex)
	local out = {}
	local pos = 1
	while true do
		local s, e = string.find(lower, lq, pos, true)
		if not s then
			table.insert(out, escapeRich(string.sub(base, pos)))
			break
		end
		table.insert(out, escapeRich(string.sub(base, pos, s - 1)))
		table.insert(out, '<font color="' .. hex .. '">' .. escapeRich(string.sub(base, s, e)) .. "</font>")
		pos = e + 1
	end
	return table.concat(out)
end

function SearchFilter.Highlight(base, query, color)
	if not base or base == "" then
		return nil
	end
	local lq = string.lower(query or "")
	if lq == "" then
		return nil
	end
	local lower = string.lower(base)
	if not string.find(lower, lq, 1, true) then
		return nil
	end
	local hex = colorToHex(color or Color3.fromRGB(96, 165, 250))
	return buildHighlight(base, lower, lq, hex)
end

local indexByPage = setmetatable({}, { __mode = "k" })
local dirtyByPage = setmetatable({}, { __mode = "k" })
local connectedByPage = setmetatable({}, { __mode = "k" })
local queryByPage = setmetatable({}, { __mode = "k" })
local accentByPage = setmetatable({}, { __mode = "k" })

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
	local lower = string.lower(base)
	if string.find(lower, query, 1, true) then
		local painted = buildHighlight(base, lower, query, hex)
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

function SearchFilter.Apply(page, query, theme)
	if not page then
		return
	end
	query = string.lower(query or "")
	if query == "" then
		SearchFilter.Clear(page)
		return
	end
	queryByPage[page] = query
	local accent = resolveAccent(theme)
	accentByPage[page] = accent
	local hex = colorToHex(accent)
	local idx = getIndex(page)

	local matchedSections = {}
	for _, component in ipairs(idx.components) do
		local matched = false
		for _, label in ipairs(component.labels) do
			local base = baseText(label)
			if string.find(string.lower(base), query, 1, true) then
				matched = true
			end
			highlight(label, query, hex)
		end
		component.matched = matched
		if matched and component.section then
			matchedSections[component.section] = true
		end
	end

	local sectionExpanded = UUID.Static("SectionSearchExpanded")
	for _, section in ipairs(idx.sections) do
		local titleMatch = false
		for _, label in ipairs(section.titleLabels) do
			local base = baseText(label)
			if string.find(string.lower(base), query, 1, true) then
				titleMatch = true
			end
			highlight(label, query, hex)
		end
		local visible = titleMatch or matchedSections[section] == true
		-- Collapsed sections temporarily open while a query shows their matches.
		if section.instance:GetAttribute(sectionExpanded) ~= visible then
			section.instance:SetAttribute(sectionExpanded, visible)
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
			if component.matched then
				showComponent(component)
			else
				hideComponent(component)
			end
		end
	end
end

function SearchFilter.GetQuery(page)
	if not page then
		return nil
	end
	return queryByPage[page]
end

-- Re-highlights filtered pages under a new theme without re-running the visibility pass.
function SearchFilter.RefreshTheme(theme, scopeRoot)
	local targets = {}
	for page in pairs(queryByPage) do
		if page.Parent and (scopeRoot == nil or page == scopeRoot or page:IsDescendantOf(scopeRoot)) then
			targets[#targets + 1] = page
		end
	end
	for _, page in ipairs(targets) do
		local query = queryByPage[page]
		if query then
			SearchFilter.Apply(page, query, theme or { AccentColor = accentByPage[page] })
		end
	end
end

function SearchFilter.Clear(page)
	if not page then
		return
	end
	if queryByPage[page] == nil then
		return
	end
	queryByPage[page] = nil
	accentByPage[page] = nil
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
	for page in pairs(queryByPage) do
		SearchFilter.Clear(page)
	end
end

return SearchFilter
