--[[
	Aetheris/Utils/VideoFade.luau

	Fades video through a tagged UIGradient, since VideoFrame.Transparency does
	not affect the rendered video. The NumberSequence is lerped per frame.
	License: MPL-2.0 - https://mozilla.org/MPL/2.0/
	Copyright (c) 2026 Saint0-0
]]

local RunService = game:GetService("RunService")
local UUID = require("./UUID")

local VideoFade = {}

VideoFade.ATTRIBUTE = UUID.Static("IsVideoFade")

function VideoFade.attach(videoFrame)
	local grad = Instance.new("UIGradient")
	grad.Name = UUID.Static("FadeGradient")
	grad:SetAttribute(VideoFade.ATTRIBUTE, true)
	grad.Transparency = NumberSequence.new(0)
	grad.Parent = videoFrame
	return grad
end

function VideoFade.set(grad, value)
	grad.Transparency = NumberSequence.new(value)
end

function VideoFade.get(grad)
	local kp = grad.Transparency.Keypoints
	if kp and kp[1] then
		return kp[1].Value
	end
	return 0
end

local EASING = {
	Out = function(t)
		return 1 - (1 - t) * (1 - t)
	end,
	InOut = function(t)
		if t < 0.5 then
			return 2 * t * t
		end
		return 1 - ((-2 * t + 2) ^ 2) / 2
	end,
	Linear = function(t)
		return t
	end,
}

local fades = setmetatable({}, { __mode = "k" })

function VideoFade.cancel(grad)
	if grad then
		fades[grad] = (fades[grad] or 0) + 1
	end
end

function VideoFade.fade(grad, target, duration, easingName, onComplete)
	duration = duration or 0.3
	local ease = EASING[easingName or "Out"] or EASING.Out
	local start = VideoFade.get(grad)
	local generation = (fades[grad] or 0) + 1
	fades[grad] = generation

	local finished = Instance.new("BindableEvent")
	local handle = { Tween = { Completed = finished.Event } }

	task.spawn(function()
		local t0 = os.clock()
		while true do
			if not grad.Parent or fades[grad] ~= generation then
				finished:Destroy()
				return
			end
			local raw = if duration > 0 then math.clamp((os.clock() - t0) / duration, 0, 1) else 1
			VideoFade.set(grad, start + (target - start) * ease(raw))
			if raw >= 1 then
				break
			end
			RunService.Heartbeat:Wait()
		end
		if fades[grad] == generation then
			fades[grad] = nil
		end
		task.defer(function()
			finished:Fire(Enum.PlaybackState.Completed)
			if onComplete then
				onComplete()
			end
			finished:Destroy()
		end)
	end)

	return handle
end

return VideoFade
