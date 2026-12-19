--[[
	Aetheris/Components/Video.luau

	Video player with a configurable source, height and looping, rendered in a
	CanvasGroup so page fades can carry its transparency. Borderless surface
	with a floating halo shadow; one live theme repaint keeps the fill,
	transparency and shadow in sync. A tagged gradient stays attached for
	callers that drive `FadeGradient` directly.
	License: MPL-2.0 - https://mozilla.org/MPL/2.0/
	Copyright (c) 2026 Saint0-0
]]

local VideoFade = require("../Utils/VideoFade")
local ThemeManager = require("../Themes/ThemeManager")
local ComponentAPI = require("../Utils/ComponentAPI")
local PageAwareness = require("../Utils/PageAwareness")
local Tween = require("../Utils/Tween")
local UUID = require("../Utils/UUID")
local Video = {}
Video.__index = Video

local PANEL_SHADOW_BLUR = 18
local PANEL_SHADOW_OFFSET_Y = 6
local PANEL_SHADOW_REST = 0.45

function Video.new(parent, Settings, theme)
	theme = ThemeManager.GetTheme(theme)
	Settings = Settings or {}
	local self = setmetatable({}, Video)
	self._theme = theme
	local videoId = Settings.VideoId or "rbxassetid://5670794788"
	local loop = Settings.Loop or true
	local height = Settings.Height or 100
	local frame = Instance.new("Frame")
	frame.Name = UUID.Static("Video")
	frame.BorderSizePixel = 0
	frame.BackgroundColor3 = (theme and theme.ComponentBackgroundColor) or Color3.fromRGB(255, 255, 255)
	local frameTransparency = (theme and theme.ComponentBackgroundTransparency) or 0.985
	frame.BackgroundTransparency = frameTransparency
	frame:SetAttribute(UUID.Static("ThemeLive_BackgroundTransparency"), frameTransparency)
	frame.Size = UDim2.new(1, 0, 0, height)
	frame.Position = UDim2.fromScale(0, 0.8891)
	frame.AnchorPoint = Vector2.new(0, 0)
	frame.BorderColor3 = Color3.fromRGB(0, 0, 0)
	frame:SetAttribute(UUID.Static("IsComponentContainer"), true)
	frame.Parent = parent
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 6)
	corner.Parent = frame

	-- Mask the shadow behind the translucent panel so only the outer halo shows.
	local panelShadow = Instance.new("UIShadow")
	panelShadow.Name = UUID.Static("PanelShadow")
	panelShadow.ShowBehindParent = false
	panelShadow.BlurRadius = UDim.new(0, PANEL_SHADOW_BLUR)
	panelShadow.Offset = UDim2.fromOffset(0, PANEL_SHADOW_OFFSET_Y)
	panelShadow.Transparency = PANEL_SHADOW_REST
	panelShadow.Color = (theme and (theme.PopupShadowColor or theme.NotificationShadowColor)) or Color3.fromRGB(0, 0, 0)
	panelShadow.Parent = frame
	self._panelShadow = panelShadow

	-- VideoFrame has no transparency of its own, so a CanvasGroup carries page fades.
	local media = Instance.new("CanvasGroup")
	media.Name = UUID.Static("VideoMedia")
	media.BorderSizePixel = 0
	media.BackgroundTransparency = 1
	media.AnchorPoint = Vector2.new(0.5, 0.5)
	media.Position = UDim2.fromScale(0.5, 0.5)
	media.Size = UDim2.fromScale(1, 1)
	media.GroupTransparency = 0
	media.Parent = frame
	local videoFrame = Instance.new("VideoFrame")
	videoFrame.Name = UUID.Static("VideoFrame")
	videoFrame.BorderSizePixel = 0
	videoFrame.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	videoFrame.BackgroundTransparency = 1
	videoFrame.AnchorPoint = Vector2.new(0.5, 0.5)
	videoFrame.Size = UDim2.fromScale(1, 1)
	videoFrame.Position = UDim2.fromScale(0.5, 0.5)
	videoFrame.BorderColor3 = Color3.fromRGB(0, 0, 0)
	videoFrame.Parent = media
	local videoCorner = Instance.new("UICorner")
	videoCorner.CornerRadius = UDim.new(0, 6)
	videoCorner.Parent = videoFrame
	local fadeGradient = VideoFade.attach(videoFrame)
	self.FadeGradient = fadeGradient
	videoFrame.Video = videoId
	videoFrame.Looped = loop
	videoFrame.Volume = (Settings.Volume ~= nil) and Settings.Volume or 1
	videoFrame:Play()
	self.Frame = frame
	self.Media = media
	self.VideoFrame = videoFrame
	self._wantPlay = true
	PageAwareness.Register(frame, {
		OnInactive = function()
			if self._wantPlay then
				videoFrame:Pause()
			end
		end,
		OnActive = function()
			if self._wantPlay then
				videoFrame:Play()
			end
		end,
	})
	if not PageAwareness.IsActive(frame) and self._wantPlay then
		videoFrame:Pause()
	end
	local function applyTheme(newTheme)
		local t = ThemeManager.GetTheme(newTheme) or theme
		if not t then
			return
		end
		theme = t
		self._theme = t
		frame.BackgroundColor3 = t.ComponentBackgroundColor or frame.BackgroundColor3
		local background = t.ComponentBackgroundTransparency or 0.985
		frame.BackgroundTransparency = background
		frame:SetAttribute(UUID.Static("ThemeLive_BackgroundTransparency"), background)
		panelShadow.Color = t.PopupShadowColor or t.NotificationShadowColor or panelShadow.Color
	end
	local unregisterTheme = ThemeManager.OnThemeApplied(applyTheme, frame)
	ComponentAPI.Apply(self, {
		Root = frame,
		Name = Settings.Name,
		Methods = {
			ApplyTheme = function(_, newTheme)
				applyTheme(newTheme)
			end,
			Destroy = function(_me)
				if unregisterTheme then
					unregisterTheme()
					unregisterTheme = nil
				end
				if frame and frame.Parent then
					frame:Destroy()
				end
			end,
			SetVideo = function(_, newVideoId)
				videoFrame.Video = newVideoId
				self._wantPlay = true
				videoFrame:Play()
			end,
			Play = function()
				self._wantPlay = true
				videoFrame:Play()
			end,
			Pause = function()
				self._wantPlay = false
				videoFrame:Pause()
			end,
			Stop = function()
				self._wantPlay = false
				videoFrame:Stop()
			end,
			SetVolume = function(_, volume)
				videoFrame.Volume = volume
			end,
			GetVolume = function()
				return videoFrame.Volume
			end,
			SetLoop = function(_, loopState)
				videoFrame.Looped = loopState
			end,
			SetHeight = function(_, newHeight)
				frame.Size = UDim2.new(1, 0, 0, newHeight)
			end,
			SetFade = function(_, value, duration)
				local target = math.clamp(value or 0, 0, 1)
				local info = if duration
					then TweenInfo.new(duration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
					else "Fast"
				Tween.Play(media, info, { GroupTransparency = target })
			end,
		},
	})
	return self
end
return Video
