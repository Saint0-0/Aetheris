--[[
	Aetheris/Utils/PageFade.luau

	Fades whole pages through Utils/TreeFade instead of a CanvasGroup, so page
	content is never rasterised into the 1024px group texture that made wide
	windows and tall sections soft. Component-owned transparency is captured on
	hide and restored on show.
	License: MPL-2.0 - https://mozilla.org/MPL/2.0/
	Copyright (c) 2026 Saint0-0
]]

local Tween = require("./Tween")
local TreeFade = require("./TreeFade")
local UUID = require("./UUID")

local PageFade = {}

PageFade.TIME = 0.2

PageFade.PRESET = "Fast"

PageFade.WINDOW_PRESET = "WindowFade"

function PageFade.Layer(parent, name)
	local layer = Instance.new("Frame")
	layer.Name = name or UUID.Generate("PageFadeLayer")
	layer.BackgroundTransparency = 1
	layer.BorderSizePixel = 0
	layer.AnchorPoint = Vector2.new(0, 0)
	layer.Position = UDim2.fromScale(0, 0)
	layer.Size = UDim2.fromScale(1, 1)
	layer.Parent = parent
	TreeFade.MarkRoot(layer)
	layer:SetAttribute(UUID.Static("FadeHidden"), true)
	return layer
end

local function skipRootsFor(layer)
	return layer:GetAttribute(UUID.Static("SkipFadeRoots")) == true
end

function PageFade.Snap(layer, transparency)
	if not layer then
		return
	end
	Tween.CancelAll(layer)
	TreeFade.Snap(layer, (transparency or 0) >= 0.5, skipRootsFor(layer))
end

-- UIShadow and UIStroke sit outside CanvasGroup transparency, so fade them directly.
local decorationCache = setmetatable({}, { __mode = "k" })

local function getDecorations(group)
	local entry = decorationCache[group]
	if not entry then
		entry = { list = {}, dirty = true }
		decorationCache[group] = entry
		group.DescendantAdded:Connect(function()
			entry.dirty = true
		end)
		group.DescendantRemoving:Connect(function()
			entry.dirty = true
		end)
	end
	if entry.dirty then
		table.clear(entry.list)
		for _, d in ipairs(group:GetDescendants()) do
			if d:IsA("UIStroke") or d:IsA("UIShadow") then
				entry.list[#entry.list + 1] = d
			end
		end
		entry.dirty = false
	end
	return entry.list
end

function PageFade.FadeDecorations(group, hidden, instant, preset)
	if not group then
		return
	end
	for _, d in ipairs(getDecorations(group)) do
		local themeRest = d:GetAttribute(UUID.Static("ThemeLive_Transparency"))
		local base
		if themeRest ~= nil then
			base = themeRest
		else
			base = d:GetAttribute(UUID.Static("PageFadeBase"))
		end
		if base == nil then
			if d.Transparency < 1 then
				base = d.Transparency
				d:SetAttribute(UUID.Static("PageFadeBase"), base)
			end
		end
		local target = hidden and 1 or (base or d.Transparency)
		if instant then
			Tween.CancelProperty(d, "Transparency")
			d.Transparency = target
		else
			Tween.Play(d, preset or PageFade.PRESET, { Transparency = target })
		end
	end
end

function PageFade.Show(layer, instant, onComplete, preset)
	if not layer then
		if onComplete then
			onComplete()
		end
		return
	end
	TreeFade.Set(layer, false, instant, preset or PageFade.PRESET, onComplete, skipRootsFor(layer))
end

function PageFade.Hide(layer, instant, onComplete, preset)
	if not layer then
		if onComplete then
			onComplete()
		end
		return
	end
	TreeFade.Set(layer, true, instant, preset or PageFade.PRESET, onComplete, skipRootsFor(layer))
end

function PageFade.Crossfade(outgoing, incoming, onComplete)
	if outgoing then
		TreeFade.Set(outgoing, true, false, PageFade.PRESET, onComplete, skipRootsFor(outgoing))
	elseif onComplete then
		onComplete()
	end

	if incoming then
		TreeFade.Set(incoming, false, false, PageFade.PRESET, nil, skipRootsFor(incoming))
	end
end

function PageFade.InvalidateDecorationBases()
	for _, entry in pairs(decorationCache) do
		entry.dirty = true
	end
end

return PageFade
