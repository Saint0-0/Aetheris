--[[
	Aetheris/Utils/VideoFade.luau

	Attaches the UIGradient that lets a bare VideoFrame fade. The fade itself is
	driven by Utils/Fade like every other opacity.
	License: MPL-2.0 - https://mozilla.org/MPL/2.0/
	Copyright (c) 2026 Saint0-0
]]

local Fade = require("./Fade")
local UUID = require("./UUID")

local VideoFade = {}

VideoFade.ATTRIBUTE = UUID.Static("IsVideoFade")

function VideoFade.attach(videoFrame)
	return Fade.AttachVideo(videoFrame)
end

return VideoFade
