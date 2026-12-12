--[[
	Aetheris/Utils/PageFade.luau

	Page transitions on top of Utils/Fade. Layers stay plain Frames; the engine
	captures every opacity inside them, so nothing is rasterised into a group
	texture and no component value is left behind.
	License: MPL-2.0 - https://mozilla.org/MPL/2.0/
	Copyright (c) 2026 Saint0-0
]]

local Tween = require("./Tween")
local Fade = require("./Fade")
local UUID = require("./UUID")

local PageFade = {}

PageFade.TIME = Fade.TIME

PageFade.PRESET = Fade.PRESET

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
	Fade.MarkRoot(layer)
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
	Fade.Snap(layer, (transparency or 0) >= 0.5, skipRootsFor(layer))
end

function PageFade.Show(layer, instant, onComplete, preset)
	if not layer then
		if onComplete then
			onComplete()
		end
		return
	end
	Fade.Set(layer, false, instant, preset or PageFade.PRESET, onComplete, skipRootsFor(layer))
end

function PageFade.Hide(layer, instant, onComplete, preset)
	if not layer then
		if onComplete then
			onComplete()
		end
		return
	end
	Fade.Set(layer, true, instant, preset or PageFade.PRESET, onComplete, skipRootsFor(layer))
end

function PageFade.Crossfade(outgoing, incoming, onComplete)
	if outgoing then
		Fade.Set(outgoing, true, false, PageFade.PRESET, onComplete, skipRootsFor(outgoing))
	elseif onComplete then
		onComplete()
	end

	if incoming then
		Fade.Set(incoming, false, false, PageFade.PRESET, nil, skipRootsFor(incoming))
	end
end

function PageFade.FadeDecorations(group, hidden, instant, preset)
	Fade.Decorations(group, hidden, instant, preset)
end

function PageFade.InvalidateDecorationBases()
	Fade.InvalidateDecorations()
end

function PageFade.ReassertHidden()
	Fade.ReassertHidden()
end

return PageFade
