------------------------------------------------------------------------
-- Zore's Scrolling Battle Text - Scroll Area Visualization
--
-- Scroll/crit animation engine adapted from MikScrollingBattleText
-- (Mikord). Scroll-style, Pow, and sticky-crit placement follow the
-- reference implementation.
--
-- Feature A: Unlock/Lock mode - draggable colored frames showing area
--            positions and sizes on screen.
-- Feature B: Test animation - fires dummy text into a scroll area.
------------------------------------------------------------------------

local ADDON_NAME, ZSBT = ...

local L = ZSBT.L
local Addon = ZSBT.Addon

------------------------------------------------------------------------
-- Hidden recycling frame for orphaned UI objects.
-- WoW 12.0 can block rendering of frames with nil parents; reparenting
-- to a hidden frame is the safe disposal pattern.
------------------------------------------------------------------------
local recyclingBin = CreateFrame("Frame", "ZSBT_RecyclingBin", UIParent)
recyclingBin:Hide()
recyclingBin:SetAllPoints(UIParent)
recyclingBin:SetAlpha(0)

------------------------------------------------------------------------
-- Object Pools — reuse FontStrings and Frames to prevent memory leaks.
-- Without pooling, every combat text creates 1-2 FontStrings + 1 Frame
-- that accumulate forever (thousands per hour in AoE combat).
------------------------------------------------------------------------
local fontStringPool = {}  -- available FontStrings ready for reuse
local iconFSPool = {}      -- available icon FontStrings ready for reuse
local animFramePool = {}   -- available animation driver Frames ready for reuse
 

-- Forward declarations (AnimEngine is defined before the pool helpers below).
local RecycleFontString
local RecycleIconFS
local RecycleAnimFrame
local AcquireFontString

------------------------------------------------------------------------
-- Central Animation Engine (reference-style)
-- Single OnUpdate, per-scroll-area active event lists, and spawn-time
-- re-timing to prevent overlap.
------------------------------------------------------------------------

ZSBT.AnimEngine = ZSBT.AnimEngine or {}
local AnimEngine = ZSBT.AnimEngine

AnimEngine._enabled = AnimEngine._enabled or true
AnimEngine._frame = AnimEngine._frame or CreateFrame("Frame")
AnimEngine._areas = AnimEngine._areas or {} -- [areaKey] = { events = {}, staticLanes = {} }

local AE_MOVEMENT_SPEED = (3 / 260)
local AE_MIN_VERTICAL_SPACING = 8
local AE_DEFAULT_FADE_PERCENT = 0.8
local AE_ANIMATION_DELAY = 0.015

local AE_POW_FADE_IN_TIME = 0.17
local AE_POW_DISPLAY_TIME = 1.5
local AE_POW_FADE_OUT_TIME = 0.5
local AE_POW_TEXT_DELTA = 0.7
local AE_JIGGLE_DELAY_TIME = 0.05

local AE_POW_TEXT_DELTA_STICKY = 0.95
local AE_JIGGLE_DELAY_TIME_STICKY = 0.035
local AE_JIGGLE_RANGE_STICKY = 2

local function AE_Now()
	return (GetTime and GetTime()) or 0
end

local function AE_InitShockwave(newDisplayEvent)
	local animationSpeed = newDisplayEvent.animationSpeed or 1.0
	local scrollTime = (0.16 + (0.70 / animationSpeed) + 0.55)
	newDisplayEvent.scrollTime = scrollTime * animationSpeed
	newDisplayEvent.fadePercent = (0.16 + (0.70 / animationSpeed)) / scrollTime
	newDisplayEvent.positionX = newDisplayEvent.scrollWidth / 2
	newDisplayEvent.positionY = newDisplayEvent.scrollHeight / 2
	local rx = (math.random() * 2.0 - 1.0) * (newDisplayEvent.scrollWidth * 0.18)
	local ry = (math.random() * 2.0 - 1.0) * (newDisplayEvent.scrollHeight * 0.14)
	newDisplayEvent.positionX = newDisplayEvent.positionX + rx
	newDisplayEvent.positionY = newDisplayEvent.positionY + ry
	newDisplayEvent._zsbtShockwaveTheta = math.random() * (math.pi * 2.0)
end

local function AE_InitIgnite(newDisplayEvent)
	local animationSpeed = newDisplayEvent.animationSpeed or 1.0
	local scrollTime = (0.12 + (0.90 / animationSpeed) + 0.70)
	newDisplayEvent.scrollTime = scrollTime * animationSpeed
	newDisplayEvent.fadePercent = (0.12 + (0.90 / animationSpeed)) / scrollTime
	newDisplayEvent.positionX = newDisplayEvent.scrollWidth / 2
	newDisplayEvent.positionY = newDisplayEvent.scrollHeight / 2
	local rx = (math.random() * 2.0 - 1.0) * (newDisplayEvent.scrollWidth * 0.16)
	local ry = (math.random() * 2.0 - 1.0) * (newDisplayEvent.scrollHeight * 0.12)
	newDisplayEvent.positionX = newDisplayEvent.positionX + rx
	newDisplayEvent.positionY = newDisplayEvent.positionY + ry
end

local function AE_InitChromatic(newDisplayEvent)
	local animationSpeed = newDisplayEvent.animationSpeed or 1.0
	local scrollTime = (0.10 + (0.95 / animationSpeed) + 0.65)
	newDisplayEvent.scrollTime = scrollTime * animationSpeed
	newDisplayEvent.fadePercent = (0.10 + (0.95 / animationSpeed)) / scrollTime
	newDisplayEvent.positionX = newDisplayEvent.scrollWidth / 2
	newDisplayEvent.positionY = newDisplayEvent.scrollHeight / 2
	local rx = (math.random() * 2.0 - 1.0) * (newDisplayEvent.scrollWidth * 0.16)
	local ry = (math.random() * 2.0 - 1.0) * (newDisplayEvent.scrollHeight * 0.12)
	newDisplayEvent.positionX = newDisplayEvent.positionX + rx
	newDisplayEvent.positionY = newDisplayEvent.positionY + ry
	newDisplayEvent._zsbtChromPhase = math.random() * 10.0
end

local function AE_InitStomp(newDisplayEvent)
	local animationSpeed = newDisplayEvent.animationSpeed or 1.0
	local scrollTime = (0.14 + (0.60 / animationSpeed) + 0.55)
	newDisplayEvent.scrollTime = scrollTime * animationSpeed
	newDisplayEvent.fadePercent = (0.14 + (0.60 / animationSpeed)) / scrollTime
	newDisplayEvent.positionX = newDisplayEvent.scrollWidth / 2
	newDisplayEvent.positionY = newDisplayEvent.scrollHeight / 2
	local rx = (math.random() * 2.0 - 1.0) * (newDisplayEvent.scrollWidth * 0.18)
	local ry = (math.random() * 2.0 - 1.0) * (newDisplayEvent.scrollHeight * 0.14)
	newDisplayEvent.positionX = newDisplayEvent.positionX + rx
	newDisplayEvent.positionY = newDisplayEvent.positionY + ry
end

local function AE_InitScreenPunch(newDisplayEvent)
	local animationSpeed = newDisplayEvent.animationSpeed or 1.0
	local scrollTime = (0.12 + (0.52 / animationSpeed) + 0.45)
	newDisplayEvent.scrollTime = scrollTime * animationSpeed
	newDisplayEvent.fadePercent = (0.12 + (0.52 / animationSpeed)) / scrollTime
	newDisplayEvent.positionX = newDisplayEvent.scrollWidth / 2
	newDisplayEvent.positionY = newDisplayEvent.scrollHeight / 2
	local rx = (math.random() * 2.0 - 1.0) * (newDisplayEvent.scrollWidth * 0.16)
	local ry = (math.random() * 2.0 - 1.0) * (newDisplayEvent.scrollHeight * 0.12)
	newDisplayEvent.positionX = newDisplayEvent.positionX + rx
	newDisplayEvent.positionY = newDisplayEvent.positionY + ry
	newDisplayEvent._zsbtPunchTheta = math.random() * (math.pi * 2.0)
end

local function AE_InitShatter(newDisplayEvent)
	local animationSpeed = newDisplayEvent.animationSpeed or 1.0
	local scrollTime = (0.10 + (0.75 / animationSpeed) + 0.60)
	newDisplayEvent.scrollTime = scrollTime * animationSpeed
	newDisplayEvent.fadePercent = (0.10 + (0.75 / animationSpeed)) / scrollTime
	newDisplayEvent.positionX = newDisplayEvent.scrollWidth / 2
	newDisplayEvent.positionY = newDisplayEvent.scrollHeight / 2
	local rx = (math.random() * 2.0 - 1.0) * (newDisplayEvent.scrollWidth * 0.16)
	local ry = (math.random() * 2.0 - 1.0) * (newDisplayEvent.scrollHeight * 0.12)
	newDisplayEvent.positionX = newDisplayEvent.positionX + rx
	newDisplayEvent.positionY = newDisplayEvent.positionY + ry
end

local function AE_InitAfterimage(newDisplayEvent)
	local animationSpeed = newDisplayEvent.animationSpeed or 1.0
	local scrollTime = (0.12 + (0.85 / animationSpeed) + 0.70)
	newDisplayEvent.scrollTime = scrollTime * animationSpeed
	newDisplayEvent.fadePercent = (0.12 + (0.85 / animationSpeed)) / scrollTime
	newDisplayEvent.positionX = newDisplayEvent.scrollWidth / 2
	newDisplayEvent.positionY = newDisplayEvent.scrollHeight / 2
	local rx = (math.random() * 2.0 - 1.0) * (newDisplayEvent.scrollWidth * 0.16)
	local ry = (math.random() * 2.0 - 1.0) * (newDisplayEvent.scrollHeight * 0.12)
	newDisplayEvent.positionX = newDisplayEvent.positionX + rx
	newDisplayEvent.positionY = newDisplayEvent.positionY + ry
end

local function AE_InitRumble(newDisplayEvent)
	local animationSpeed = newDisplayEvent.animationSpeed or 1.0
	local scrollTime = (0.14 + (0.65 / animationSpeed) + 0.55)
	newDisplayEvent.scrollTime = scrollTime * animationSpeed
	newDisplayEvent.fadePercent = (0.14 + (0.65 / animationSpeed)) / scrollTime
	newDisplayEvent.positionX = newDisplayEvent.scrollWidth / 2
	newDisplayEvent.positionY = newDisplayEvent.scrollHeight / 2
	local rx = (math.random() * 2.0 - 1.0) * (newDisplayEvent.scrollWidth * 0.18)
	local ry = (math.random() * 2.0 - 1.0) * (newDisplayEvent.scrollHeight * 0.14)
	newDisplayEvent.positionX = newDisplayEvent.positionX + rx
	newDisplayEvent.positionY = newDisplayEvent.positionY + ry
	newDisplayEvent._zsbtRumbleTheta = math.random() * (math.pi * 2.0)
end

local function AE_InitWaterfallSpacing(newDisplayEvent, activeDisplayEvents, direction)
	-- Time-domain spacing like reference Straight/Parabola, but using Waterfall's scrollTime.
	-- This keeps waterfall variants unique (wave math stays in update), while preventing spawn-edge overlap.
	local scrollTime = newDisplayEvent.scrollTime
	local scrollHeight = newDisplayEvent.scrollHeight
	if not (scrollTime and scrollTime > 0 and scrollHeight and scrollHeight > 0) then
		return
	end
	local perPixelTime = scrollTime / scrollHeight
	local numActive = #activeDisplayEvents
	if numActive == 0 then
		return
	end
	if direction == "Down" then
		local current = newDisplayEvent
		for x = numActive, 1, -1 do
			local prev = activeDisplayEvents[x]
			local topTimeCurrent = current.elapsedTime + (current.fontSize + AE_MIN_VERTICAL_SPACING) * perPixelTime
			if prev.elapsedTime < topTimeCurrent then
				prev.elapsedTime = topTimeCurrent
			else
				break
			end
			current = prev
		end
	else
		local current = newDisplayEvent
		for x = numActive, 1, -1 do
			local prev = activeDisplayEvents[x]
			local topTimePrev = prev.elapsedTime + (prev.fontSize + AE_MIN_VERTICAL_SPACING) * perPixelTime
			if topTimePrev < current.elapsedTime then
				prev.elapsedTime = current.elapsedTime + (prev.fontSize + AE_MIN_VERTICAL_SPACING) * perPixelTime
			else
				break
			end
			current = prev
		end
	end
end

local function AE_GetAreaState(areaKey)
	local st = AnimEngine._areas[areaKey]
	if not st then
		st = { events = {}, staticLanes = {} }
		AnimEngine._areas[areaKey] = st
	end
	if not st.events then st.events = {} end
	if not st.staticLanes then st.staticLanes = {} end
	return st
end

local function AE_IsVerticalScrollStyle(styleId)
	return styleId == "Straight" or styleId == "Parabola" or styleId == "Waterfall"
end

local function AE_SecondsPerPixel(ev)
	local h = math.max(1, ev.areaH or 1)
	local d = math.max(0.05, ev.duration or 0.05)
	return d / h
end

local function AE_MinSeparationSeconds(ev)
	-- Approximate reference: (fontSize + MIN_VERTICAL_SPACING) worth of travel time.
	-- We don't have reference's MOVEMENT_SPEED, so we use duration/height.
	local fontSize = ev.effectiveFontSize or ev.fontSize or 18
	local spacing = 2
	local secondsPerPixel = AE_SecondsPerPixel(ev)
	return (fontSize + spacing) * secondsPerPixel
end

local function AE_MinSeparationSecondsBetween(newEv, oldEv)
	-- Use new event's movement rate to convert pixels->seconds, and ensure
	-- enough pixels to clear either line's height.
	local newFont = newEv.effectiveFontSize or newEv.fontSize or 18
	local oldFont = (oldEv and (oldEv.effectiveFontSize or oldEv.fontSize)) or newFont
	local spacingPx = math.max(newFont, oldFont) + 2
	return spacingPx * AE_SecondsPerPixel(newEv)
end

local function AE_ResolveStyleId(ev)
	-- Crit animations: Pow keeps its classic centered-sticky behavior.
	-- Every other crit style rides the scroll area's own animation as an
	-- FX overlay (critFxId) unless the user opts back into centered crits.
	if ev.meta and ev.meta.isCrit == true then
		local ca = ev.meta.critAnim
		if ca == "Glow" then ca = "Pow" end
		-- Flip is its own full-line animation (per-letter cascade) — never an
		-- FX overlay on the base scroll style. SlideLeft and DropSlam are the
		-- other level-up-only full-line animations; same treatment.
		if ca == "Flip" then return "Flip" end
		if ca == "SlideLeft" then return "SlideLeft" end
		if ca == "DropSlam" then return "DropSlam" end
		local gen = ZSBT and ZSBT.db and ZSBT.db.profile and ZSBT.db.profile.general
		if gen and gen.critsRidePath == false then
			-- Classic centered crits: the crit animation replaces the
			-- scroll area's animation entirely (pre-overlay behavior).
			if ca == "Slam" then return "Slam" end
			if ca == "Shockwave" then return "Shockwave" end
			if ca == "Ignite" then return "Ignite" end
			if ca == "Chromatic" then return "Chromatic" end
			if ca == "Stomp" then return "Stomp" end
			if ca == "ScreenPunch" then return "ScreenPunch" end
			if ca == "Shatter" then return "Shatter" end
			if ca == "Afterimage" then return "Afterimage" end
			if ca == "Rumble" then return "Rumble" end
			if ca == nil or ca == "Pow" then return "Pow" end
		else
			-- Default crit behavior: Pow (sticky) when critAnim is nil or Pow.
			if ca == nil or ca == "Pow" then return "Pow" end
			-- "Area" stays pure scroll motion (inline crit FX handles it);
			-- any other crit animation becomes an overlay on the base style.
			if ca == "Slam" or ca == "Shockwave" or ca == "Ignite" or ca == "Chromatic"
				or ca == "Stomp" or ca == "ScreenPunch" or ca == "Shatter"
				or ca == "Afterimage" or ca == "Rumble" then
				ev.critFxId = ca
			end
		end
	end
	-- Sticky non-crit notifications always use Pow.
	if ev.meta and ev.meta.isCrit ~= true and (ev.meta.sticky == true) then return "Pow" end
	if ev.usePow then return "Pow" end
	local style = ev.animStyle or "Straight"
	style = tostring(style)
	style = style:gsub("^%s+", ""):gsub("%s+$", "")
	if style:lower():find("fireworks", 1, true) then return "Fireworks" end
	if style:lower():find("waterfall", 1, true) then return "Waterfall" end
	if style:lower() == "static" then return "Static" end
	if style:lower():find("parabola", 1, true) then return "Parabola" end
	return "Straight"
end

local function AE_InitSlam(newDisplayEvent)
	-- Slam is a centered, impact-style crit animation.
	-- Use a short, fixed scrollTime similar to Pow but slightly punchier.
	local animationSpeed = newDisplayEvent.animationSpeed or 1.0
	local scrollTime = (0.18 + (0.55 / animationSpeed) + 0.45)
	newDisplayEvent.scrollTime = scrollTime * animationSpeed
	newDisplayEvent.fadePercent = (0.18 + (0.55 / animationSpeed)) / scrollTime
	newDisplayEvent.positionX = newDisplayEvent.scrollWidth / 2
	newDisplayEvent.positionY = newDisplayEvent.scrollHeight / 2
	-- Conservative random seed to avoid perfect stacking.
	local rx = (math.random() * 2.0 - 1.0) * (newDisplayEvent.scrollWidth * 0.20)
	local ry = (math.random() * 2.0 - 1.0) * (newDisplayEvent.scrollHeight * 0.16)
	newDisplayEvent.positionX = newDisplayEvent.positionX + rx
	newDisplayEvent.positionY = newDisplayEvent.positionY + ry
end


local function AE_InitFlip(newDisplayEvent)
	-- Letter-cascade crit: each letter tumbles in left-to-right on a stagger,
	-- so the intro lasts until the last letter lands; then hold and fade.
	local animationSpeed = newDisplayEvent.animationSpeed or 1.0
	-- Read the logical text, not fs:GetText() — fontstring reads return secret
	-- strings under tainted execution (e.g. timer-deferred emits), and secret
	-- strings can't be gsub'd/gmatch'd here.
	local evText = newDisplayEvent.text
	local txt = (type(evText) == "string"
		and (not ZSBT.IsSafeString or ZSBT.IsSafeString(evText)) and evText) or ""
	txt = txt:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|[rR]", "")
	local n = 0
	for _ in txt:gmatch("[%z\1-\127\194-\244][\128-\191]*") do n = n + 1 end
	local stagger = 0.075
	local flipDur = 0.42
	local intro = (stagger * math.max(0, n - 1)) + flipDur
	local scrollTime = intro + 1.7 + 0.55
	newDisplayEvent.scrollTime = scrollTime * animationSpeed
	newDisplayEvent.fadePercent = (intro + 1.7) / scrollTime
	newDisplayEvent._zsbtFlipStagger = stagger
	newDisplayEvent._zsbtFlipDur = flipDur
	newDisplayEvent.positionX = newDisplayEvent.scrollWidth / 2
	newDisplayEvent.positionY = newDisplayEvent.scrollHeight / 2
	newDisplayEvent.originalPositionX = newDisplayEvent.positionX
	newDisplayEvent.originalPositionY = newDisplayEvent.positionY
end

local function AE_InitSlideLeft(newDisplayEvent)
	-- Whole-text slide: starts just off the frame's left edge and eases to
	-- center, holds, then fades. Level-up only.
	local animationSpeed = newDisplayEvent.animationSpeed or 1.0
	local intro, hold, fade = 0.55, 1.7, 0.55
	local scrollTime = intro + hold + fade
	newDisplayEvent.scrollTime = scrollTime * animationSpeed
	newDisplayEvent.fadePercent = (intro + hold) / scrollTime
	newDisplayEvent._zsbtSlideIntro = intro / scrollTime
	newDisplayEvent.positionX = newDisplayEvent.scrollWidth / 2
	newDisplayEvent.positionY = newDisplayEvent.scrollHeight / 2
	newDisplayEvent.originalPositionX = newDisplayEvent.positionX
	newDisplayEvent.originalPositionY = newDisplayEvent.positionY
end

local function AE_InitDropSlam(newDisplayEvent)
	-- Oversized drop: text starts large well above the frame, plummets with
	-- cubic acceleration, slams into a squash, and rebounds to 1x; holds,
	-- then fades.
	local animationSpeed = newDisplayEvent.animationSpeed or 1.0
	local drop, settle, hold, fade = 0.38, 0.35, 1.6, 0.55
	local scrollTime = drop + settle + hold + fade
	newDisplayEvent.scrollTime = scrollTime * animationSpeed
	newDisplayEvent.fadePercent = (drop + settle + hold) / scrollTime
	newDisplayEvent._zsbtSlamDropEnd = drop / scrollTime
	newDisplayEvent._zsbtSlamSettleEnd = (drop + settle) / scrollTime
	newDisplayEvent.positionX = newDisplayEvent.scrollWidth / 2
	newDisplayEvent.positionY = newDisplayEvent.scrollHeight / 2
	newDisplayEvent.originalPositionX = newDisplayEvent.positionX
	newDisplayEvent.originalPositionY = newDisplayEvent.positionY
end


local function AE_ReRollCenteredPosition(newDisplayEvent, events)
	if not newDisplayEvent or not events then return end
	local w = newDisplayEvent.scrollWidth or newDisplayEvent.areaW or 0
	local h = newDisplayEvent.scrollHeight or newDisplayEvent.areaH or 0
	if w <= 0 or h <= 0 then return end

	local fontSize = newDisplayEvent.effectiveFontSize or newDisplayEvent.fontSize or 18
	local minDist = math.max(16, fontSize * 1.20)
	local minDist2 = minDist * minDist

	local function Collides(x, y)
		for i = 1, #events do
			local e = events[i]
			if e and (e.styleId == "Pow" or e.styleId == "Slam" or e.styleId == "Shockwave" or e.styleId == "Ignite" or e.styleId == "Chromatic" or e.styleId == "Stomp" or e.styleId == "ScreenPunch" or e.styleId == "Shatter" or e.styleId == "Afterimage" or e.styleId == "Rumble" or e.styleId == "Flip" or e.styleId == "SlideLeft" or e.styleId == "DropSlam") and e.elapsedTime ~= nil then
				local dx = (x - (e.positionX or 0))
				local dy = (y - (e.positionY or 0))
				if (dx * dx + dy * dy) < minDist2 then
					return true
				end
			end
		end
		return false
	end

	local centerX = w / 2
	local centerY = h / 2
	local maxX = w * 0.25
	local maxY = h * 0.20
	local tries = 14
	for _ = 1, tries do
		local x = centerX + ((math.random() * 2.0 - 1.0) * maxX)
		local y = centerY + ((math.random() * 2.0 - 1.0) * maxY)
		if not Collides(x, y) then
			newDisplayEvent.positionX = x
			newDisplayEvent.positionY = y
			return
		end
	end
end

local function AE_AnchorPoint(ev)
	local v = (ev.dirMult and ev.dirMult < 0) and "TOP" or "BOTTOM"
	if ev.anchorH == "LEFT" then
		return v .. "LEFT"
	elseif ev.anchorH == "RIGHT" then
		return v .. "RIGHT"
	end
	return v
end

local function AE_ScrollUp(displayEvent, animationProgress)
	displayEvent.positionY = displayEvent.scrollHeight * animationProgress
end

local function AE_ScrollDown(displayEvent, animationProgress)
	displayEvent.positionY = displayEvent.scrollHeight - displayEvent.scrollHeight * animationProgress
end

local function AE_ScrollLeftParabolaUp(displayEvent, animationProgress)
	AE_ScrollUp(displayEvent, animationProgress)
	local y = displayEvent.positionY - displayEvent.midPoint
	displayEvent.positionX = (y * y) / displayEvent.fourA
end

local function AE_ScrollLeftParabolaDown(displayEvent, animationProgress)
	AE_ScrollDown(displayEvent, animationProgress)
	local y = displayEvent.positionY - displayEvent.midPoint
	displayEvent.positionX = (y * y) / displayEvent.fourA
end

local function AE_ScrollRightParabolaUp(displayEvent, animationProgress)
	AE_ScrollUp(displayEvent, animationProgress)
	local y = displayEvent.positionY - displayEvent.midPoint
	displayEvent.positionX = displayEvent.scrollWidth - ((y * y) / displayEvent.fourA)
end

local function AE_ScrollRightParabolaDown(displayEvent, animationProgress)
	AE_ScrollDown(displayEvent, animationProgress)
	local y = displayEvent.positionY - displayEvent.midPoint
	displayEvent.positionX = displayEvent.scrollWidth - ((y * y) / displayEvent.fourA)
end

local function AE_InitStraight(newDisplayEvent, activeDisplayEvents, direction)
	newDisplayEvent.scrollTime = newDisplayEvent.scrollHeight * AE_MOVEMENT_SPEED

	local anchorPoint = newDisplayEvent.anchorPoint
	if anchorPoint == "BOTTOMLEFT" or anchorPoint == "TOPLEFT" then
		newDisplayEvent.positionX = 0
	elseif anchorPoint == "BOTTOMRIGHT" or anchorPoint == "TOPRIGHT" then
		newDisplayEvent.positionX = newDisplayEvent.scrollWidth
	else
		newDisplayEvent.positionX = newDisplayEvent.scrollWidth / 2
	end

	local numActiveAnimations = #activeDisplayEvents
	if direction == "Down" then
		newDisplayEvent.animationHandler = AE_ScrollDown
		if numActiveAnimations == 0 then return end

		local perPixelTime = AE_MOVEMENT_SPEED / newDisplayEvent.animationSpeed
		local currentDisplayEvent = newDisplayEvent
		local prevDisplayEvent, topTimeCurrent
		for x = numActiveAnimations, 1, -1 do
			prevDisplayEvent = activeDisplayEvents[x]
			topTimeCurrent = currentDisplayEvent.elapsedTime + (currentDisplayEvent.fontSize + AE_MIN_VERTICAL_SPACING) * perPixelTime
			if prevDisplayEvent.elapsedTime < topTimeCurrent then
				prevDisplayEvent.elapsedTime = topTimeCurrent
			else
				break
			end
			currentDisplayEvent = prevDisplayEvent
		end
	else
		newDisplayEvent.animationHandler = AE_ScrollUp
		if numActiveAnimations == 0 then return end

		local perPixelTime = AE_MOVEMENT_SPEED / newDisplayEvent.animationSpeed
		local currentDisplayEvent = newDisplayEvent
		local prevDisplayEvent, topTimePrev
		for x = numActiveAnimations, 1, -1 do
			prevDisplayEvent = activeDisplayEvents[x]
			topTimePrev = prevDisplayEvent.elapsedTime - (prevDisplayEvent.fontSize + AE_MIN_VERTICAL_SPACING) * perPixelTime
			if topTimePrev < currentDisplayEvent.elapsedTime then
				prevDisplayEvent.elapsedTime = currentDisplayEvent.elapsedTime + (prevDisplayEvent.fontSize + AE_MIN_VERTICAL_SPACING) * perPixelTime
			else
				return
			end
			currentDisplayEvent = prevDisplayEvent
		end
	end
end

local function AE_AnimatePowJiggle(displayEvent, animationProgress)
	local fadeInPercent = AE_POW_FADE_IN_TIME / displayEvent.scrollTime
	if animationProgress <= fadeInPercent then
		local isSticky = (displayEvent.meta and (displayEvent.meta.stickyCrit == true or displayEvent.meta.sticky == true))
		local d = isSticky and AE_POW_TEXT_DELTA_STICKY or AE_POW_TEXT_DELTA
		local t = (fadeInPercent > 0) and (animationProgress / fadeInPercent) or 1
		local k = 1 - t
		local slam = isSticky and 1.35 or 1.0
		displayEvent.fontString:SetTextHeight(displayEvent.fontSize * (1 + ((k * k) * d * slam)))
		return
	end

	if animationProgress <= (displayEvent.fadePercent or AE_DEFAULT_FADE_PERCENT) then
		local elapsedTime = displayEvent.elapsedTime or 0
		local last = displayEvent.timeLastJiggled or 0
		local delay = (displayEvent.meta and (displayEvent.meta.stickyCrit == true or displayEvent.meta.sticky == true)) and AE_JIGGLE_DELAY_TIME_STICKY or AE_JIGGLE_DELAY_TIME
		local range = (displayEvent.meta and (displayEvent.meta.stickyCrit == true or displayEvent.meta.sticky == true)) and AE_JIGGLE_RANGE_STICKY or 1
		if (elapsedTime - last) > delay then
			displayEvent.positionX = (displayEvent.originalPositionX or 0) + math.random(-range, range)
			displayEvent.positionY = (displayEvent.originalPositionY or 0) + math.random(-range, range)
			displayEvent.timeLastJiggled = elapsedTime
		end

		if not displayEvent._powFontRestored then
			local fontPath, _, fontOutline = displayEvent.fontString:GetFont()
			displayEvent.fontString:SetFont(fontPath, displayEvent.fontSize, fontOutline)
			displayEvent._powFontRestored = true
		end
	end
end

local function AE_InitParabola(newDisplayEvent, activeDisplayEvents, direction, behavior)
	AE_InitStraight(newDisplayEvent, activeDisplayEvents, direction)
	if direction == "Down" then
		newDisplayEvent.animationHandler = (behavior == "CurvedRight") and AE_ScrollRightParabolaDown or AE_ScrollLeftParabolaDown
	else
		newDisplayEvent.animationHandler = (behavior == "CurvedRight") and AE_ScrollRightParabolaUp or AE_ScrollLeftParabolaUp
	end
	local midPoint = newDisplayEvent.scrollHeight / 2
	newDisplayEvent.midPoint = midPoint
	local inten = tonumber(newDisplayEvent.parabolaIntensity) or 1.0
	if inten <= 0 then inten = 1.0 end
	-- Smaller fourA => larger lateral movement for a given y => wider/more aggressive curve.
	newDisplayEvent.fourA = ((midPoint * midPoint) / newDisplayEvent.scrollWidth) / inten
end

local function AE_AnimatePowNormal(displayEvent, animationProgress)
	local fadeInPercent = AE_POW_FADE_IN_TIME / displayEvent.scrollTime
	if animationProgress <= fadeInPercent then
		local isSticky = (displayEvent.meta and (displayEvent.meta.stickyCrit == true or displayEvent.meta.sticky == true))
		local d = isSticky and AE_POW_TEXT_DELTA_STICKY or AE_POW_TEXT_DELTA
		local t = (fadeInPercent > 0) and (animationProgress / fadeInPercent) or 1
		local k = 1 - t
		local slam = isSticky and 1.35 or 1.0
		displayEvent.fontString:SetTextHeight(displayEvent.fontSize * (1 + ((k * k) * d * slam)))
	else
		if not displayEvent._powFontRestored then
			local fontPath, _, fontOutline = displayEvent.fontString:GetFont()
			displayEvent.fontString:SetFont(fontPath, displayEvent.fontSize, fontOutline)
			displayEvent._powFontRestored = true
		end
	end
end

local function AE_InitPow(newDisplayEvent, activeDisplayEvents, direction)
	local animationSpeed = newDisplayEvent.animationSpeed
	local scrollTime = AE_POW_FADE_IN_TIME + (AE_POW_DISPLAY_TIME / animationSpeed) + AE_POW_FADE_OUT_TIME
	newDisplayEvent.scrollTime = scrollTime * animationSpeed
	newDisplayEvent.fadePercent = (AE_POW_FADE_IN_TIME + (AE_POW_DISPLAY_TIME / animationSpeed)) / scrollTime
	local wantJiggle = (newDisplayEvent.meta
		and (newDisplayEvent.meta.stickyCrit == true or newDisplayEvent.meta.sticky == true)
		and newDisplayEvent.meta.stickyJiggle ~= false)
	newDisplayEvent.animationHandler = wantJiggle and AE_AnimatePowJiggle or AE_AnimatePowNormal

	local anchorPoint = newDisplayEvent.anchorPoint
	if anchorPoint == "BOTTOMLEFT" or anchorPoint == "TOPLEFT" then
		newDisplayEvent.positionX = 0
	elseif anchorPoint == "BOTTOMRIGHT" or anchorPoint == "TOPRIGHT" then
		newDisplayEvent.positionX = newDisplayEvent.scrollWidth
	else
		newDisplayEvent.positionX = newDisplayEvent.scrollWidth / 2
	end
	newDisplayEvent.positionY = newDisplayEvent.scrollHeight / 2

	-- reference-exact: no random scatter. Every Pow event shares the anchor
	-- column and the re-stack below is the sole separation mechanism —
	-- unique Y per event makes overlap impossible by construction.
	newDisplayEvent.originalPositionX = newDisplayEvent.positionX
	newDisplayEvent.originalPositionY = newDisplayEvent.positionY
	newDisplayEvent.timeLastJiggled = 0

	local numActiveAnimations = #activeDisplayEvents
	if (numActiveAnimations == 0) then return end

	-- reference anti-overlap: re-stack existing Pow events vertically around a middle reference.
	if direction == "Down" then
		local middleSticky = math.floor((numActiveAnimations + 2) / 2)
		activeDisplayEvents[middleSticky].originalPositionY = newDisplayEvent.scrollHeight / 2
		activeDisplayEvents[middleSticky].positionY = activeDisplayEvents[middleSticky].originalPositionY
		for x = middleSticky - 1, 1, -1 do
			activeDisplayEvents[x].originalPositionY = activeDisplayEvents[x + 1].originalPositionY - activeDisplayEvents[x].fontSize - AE_MIN_VERTICAL_SPACING
			activeDisplayEvents[x].positionY = activeDisplayEvents[x].originalPositionY
		end
		for x = middleSticky + 1, numActiveAnimations do
			activeDisplayEvents[x].originalPositionY = activeDisplayEvents[x - 1].originalPositionY + activeDisplayEvents[x - 1].fontSize + AE_MIN_VERTICAL_SPACING
			activeDisplayEvents[x].positionY = activeDisplayEvents[x].originalPositionY
		end
		newDisplayEvent.originalPositionY = activeDisplayEvents[numActiveAnimations].originalPositionY + activeDisplayEvents[numActiveAnimations].fontSize + AE_MIN_VERTICAL_SPACING
		newDisplayEvent.positionY = newDisplayEvent.originalPositionY
	else
		local middleSticky = math.ceil(numActiveAnimations / 2)
		activeDisplayEvents[middleSticky].originalPositionY = newDisplayEvent.scrollHeight / 2
		activeDisplayEvents[middleSticky].positionY = activeDisplayEvents[middleSticky].originalPositionY
		for x = middleSticky - 1, 1, -1 do
			activeDisplayEvents[x].originalPositionY = activeDisplayEvents[x + 1].originalPositionY + activeDisplayEvents[x + 1].fontSize + AE_MIN_VERTICAL_SPACING
			activeDisplayEvents[x].positionY = activeDisplayEvents[x].originalPositionY
		end
		for x = middleSticky + 1, numActiveAnimations do
			activeDisplayEvents[x].originalPositionY = activeDisplayEvents[x - 1].originalPositionY - activeDisplayEvents[x].fontSize - AE_MIN_VERTICAL_SPACING
			activeDisplayEvents[x].positionY = activeDisplayEvents[x].originalPositionY
		end
		newDisplayEvent.originalPositionY = activeDisplayEvents[numActiveAnimations].originalPositionY - activeDisplayEvents[numActiveAnimations].fontSize - AE_MIN_VERTICAL_SPACING
		newDisplayEvent.positionY = newDisplayEvent.originalPositionY
	end
end

local function AE_ComputeAnchorPoint(anchorH, dirMult, forceLeft)
	local v = (dirMult > 0) and "BOTTOM" or "TOP"
	if forceLeft then
		return v .. "LEFT"
	end
	if anchorH == "LEFT" then
		return v .. "LEFT"
	elseif anchorH == "RIGHT" then
		return v .. "RIGHT"
	end
	return v
end

-- Notification sparkle: meta.sparkle emits get a shimmer — a soft halo
-- pulsing behind the text plus star motes orbiting and twinkling,
-- additive-blended and tinted with the event's own color. Textures anchor
-- to ev.fs so they track the text through every animation style; pooled
-- per scroll area.
local SPARKLE_DUR = 1.0
local SPARKLE_TEX_RING = "Interface\\AddOns\\ZSBT\\Media\\Textures\\ZSBT_Glow.tga"
local SPARKLE_TEX_MOTE = "Interface\\AddOns\\ZSBT\\Media\\Textures\\ZSBT_Spark.tga"
local SPARKLE_MOTES = 8

local function AE_SparkleTexture(ev, file)
	local parent = ev.parent
	if not parent then return nil end
	parent._sparkPool = parent._sparkPool or {}
	local t = table.remove(parent._sparkPool)
	if not t then
		t = parent:CreateTexture(nil, "OVERLAY")
		t.pool = parent._sparkPool
	end
	t:SetTexture(file)
	t:SetBlendMode("ADD")
	t:SetParent(parent)
	t:SetDrawLayer("OVERLAY", 0)
	t:SetAlpha(0)
	t:Show()
	return t
end

-- Front-lane sparkle textures can't beat the FontString on the same frame —
-- fontstrings always draw above every texture layer of their own frame. A
-- child frame renders above the parent entirely, so lane-front motes get
-- reparented here to draw over the text.
local function AE_SparkleOverlay(ev)
	local parent = ev.parent
	if not parent then return nil end
	local ov = parent._sparkOverlay
	if not ov then
		ov = CreateFrame("Frame", nil, parent)
		ov:SetAllPoints(parent)
		local okL, lv = pcall(parent.GetFrameLevel, parent)
		ov:SetFrameLevel((okL and type(lv) == "number") and lv + 5 or 50)
		parent._sparkOverlay = ov
	end
	return ov
end

local function AE_ReleaseSparkle(ev)
	local s = ev._sparkTex
	if not s then return end
	ev._sparkTex = nil
	local function free(t)
		if not t then return end
		t:Hide()
		if t.pool then t.pool[#t.pool + 1] = t end
	end
	free(s.ring)
	for _, m in ipairs(s.motes) do free(m) end
end

-- Crit impact FX: a generated crack decal + a brief glow flash that pops at
-- the "hit" moment of impact-class crit animations (Slam, ScreenPunch, Pow,
-- Stomp, DropSlam). Anchored to ev.fs so it rides the text; pooled through
-- the same texture pool as the sparkle.
local CRACK_TEXES = {
	"Interface\\AddOns\\ZSBT\\Media\\Textures\\ZSBT_Crack.tga",
	"Interface\\AddOns\\ZSBT\\Media\\Textures\\ZSBT_Crack2.tga",
	"Interface\\AddOns\\ZSBT\\Media\\Textures\\ZSBT_Crack3.tga",
}
local BLOOD_TEXES = {
	"Interface\\AddOns\\ZSBT\\Media\\Textures\\ZSBT_Splat.tga",
	"Interface\\AddOns\\ZSBT\\Media\\Textures\\ZSBT_Splat2.tga",
	"Interface\\AddOns\\ZSBT\\Media\\Textures\\ZSBT_Splat3.tga",
	"Interface\\AddOns\\ZSBT\\Media\\Textures\\ZSBT_Splat4.tga",
	"Interface\\AddOns\\ZSBT\\Media\\Textures\\ZSBT_Splat5.tga",
	"Interface\\AddOns\\ZSBT\\Media\\Textures\\ZSBT_Splat6.tga",
}
local _AE_IMPACT_TINT = {
	crack = { r = 0.00, g = 0.00, b = 0.00 },
	blood = { r = 0.78, g = 0.04, b = 0.04 },
}
-- Per-school impact silhouettes (white shapes, tinted at draw).
-- physical/unknown keeps the neutral crack set.
local SCHOOL_IMPACT_TEXES = {
	fire = {
		"Interface\\AddOns\\ZSBT\\Media\\Textures\\ZSBT_School_Fire1.tga",
		"Interface\\AddOns\\ZSBT\\Media\\Textures\\ZSBT_School_Fire2.tga",
		"Interface\\AddOns\\ZSBT\\Media\\Textures\\ZSBT_School_Fire3.tga",
	},
	nature = {
		"Interface\\AddOns\\ZSBT\\Media\\Textures\\ZSBT_School_Nature1.tga",
		"Interface\\AddOns\\ZSBT\\Media\\Textures\\ZSBT_School_Nature2.tga",
		"Interface\\AddOns\\ZSBT\\Media\\Textures\\ZSBT_School_Nature3.tga",
	},
	frost = {
		"Interface\\AddOns\\ZSBT\\Media\\Textures\\ZSBT_School_Frost1.tga",
		"Interface\\AddOns\\ZSBT\\Media\\Textures\\ZSBT_School_Frost2.tga",
		"Interface\\AddOns\\ZSBT\\Media\\Textures\\ZSBT_School_Frost3.tga",
	},
	shadow = {
		"Interface\\AddOns\\ZSBT\\Media\\Textures\\ZSBT_School_Shadow1.tga",
		"Interface\\AddOns\\ZSBT\\Media\\Textures\\ZSBT_School_Shadow2.tga",
		"Interface\\AddOns\\ZSBT\\Media\\Textures\\ZSBT_School_Shadow3.tga",
	},
	holy = {
		"Interface\\AddOns\\ZSBT\\Media\\Textures\\ZSBT_School_Holy1.tga",
		"Interface\\AddOns\\ZSBT\\Media\\Textures\\ZSBT_School_Holy2.tga",
		"Interface\\AddOns\\ZSBT\\Media\\Textures\\ZSBT_School_Holy3.tga",
	},
	arcane = {
		"Interface\\AddOns\\ZSBT\\Media\\Textures\\ZSBT_School_Arcane1.tga",
		"Interface\\AddOns\\ZSBT\\Media\\Textures\\ZSBT_School_Arcane2.tga",
		"Interface\\AddOns\\ZSBT\\Media\\Textures\\ZSBT_School_Arcane3.tga",
	},
}
-- Animated sprite sheets for the school-themed impact burst — one small
-- silhouette per particle, tinted by school color at draw.
local SCHOOL_SPR_TEXES = {
	embers = {
		"Interface\\AddOns\\ZSBT\\Media\\Textures\\ZSBT_Spr_Mote1.tga",
		"Interface\\AddOns\\ZSBT\\Media\\Textures\\ZSBT_Spr_Mote2.tga",
	},
	frost = {
		"Interface\\AddOns\\ZSBT\\Media\\Textures\\ZSBT_Spr_Snow1.tga",
		"Interface\\AddOns\\ZSBT\\Media\\Textures\\ZSBT_Spr_Snow2.tga",
	},
	nature = {
		"Interface\\AddOns\\ZSBT\\Media\\Textures\\ZSBT_Spr_Leaf1.tga",
		"Interface\\AddOns\\ZSBT\\Media\\Textures\\ZSBT_Spr_Leaf2.tga",
	},
	shadow = {
		"Interface\\AddOns\\ZSBT\\Media\\Textures\\ZSBT_Spr_Mote1.tga",
		"Interface\\AddOns\\ZSBT\\Media\\Textures\\ZSBT_Spr_Mote2.tga",
	},
	arcane = {
		"Interface\\AddOns\\ZSBT\\Media\\Textures\\ZSBT_Spr_Mote1.tga",
		"Interface\\AddOns\\ZSBT\\Media\\Textures\\ZSBT_Spr_Mote2.tga",
	},
	holy = {
		"Interface\\AddOns\\ZSBT\\Media\\Textures\\ZSBT_Spr_Star.tga",
	},
	bubbles = {
		"Interface\\AddOns\\ZSBT\\Media\\Textures\\ZSBT_Spr_Bubble1.tga",
		"Interface\\AddOns\\ZSBT\\Media\\Textures\\ZSBT_Spr_Bubble2.tga",
	},
	-- rain removed — stale profile values resolve via the school lookup.
	-- Sheen sprites are sourced via texPath/glow; this just needs to
	-- exist so the arm's table check passes.
	sheen = {
		"Interface\\AddOns\\ZSBT\\Media\\Textures\\ZSBT_Spark.tga",
	},
}

-- Fallback tints for bursts picked explicitly (heal style picker) or
-- resolved without a usable mask — mirrors the school palette.
local SCHOOL_FX_TINT = {
	embers = { r = 1.00, g = 0.30, b = 0.00 },
	frost  = { r = 0.40, g = 0.80, b = 1.00 },
	nature = { r = 0.30, g = 1.00, b = 0.30 },
	shadow = { r = 0.60, g = 0.20, b = 1.00 },
	holy   = { r = 1.00, g = 0.90, b = 0.50 },
	arcane = { r = 1.00, g = 0.50, b = 1.00 },
	bubbles = { r = 0.65, g = 0.88, b = 1.00 },
	sheen  = { r = 1.00, g = 0.95, b = 0.60 },
}
-- Animations a heal crit may take — the damage motifs (corruption,
-- snowflakes, flames, motes) stay off the heal picker and get remapped
-- to bubbles when a wound's own school would resolve one.
local HEAL_FX_SET = { sparkle = true, holy = true, nature = true, bubbles = true, splash = true, sheen = true, school = true }

-- Per-school particle recipes. Positions are in units of the crit text's
-- font height per second; each sprite gets velocity/gravity/sway/spin/
-- orbit params and an alpha envelope. `glow` sprites use the soft halo
-- texture; `popPh/popW` give a staggered pulse instead of the envelope.
local function fxr(a, b) return a + math.random() * (b - a) end
-- Flame palette: deep orange at the edges through yellow toward the
-- near-white core — sprites draw one tint each, staggered up the text.
local FIRE_PALETTE = {
	{ r = 1.00, g = 0.82, b = 0.35 },
	{ r = 1.00, g = 0.62, b = 0.10 },
	{ r = 1.00, g = 0.48, b = 0.03 },
	{ r = 1.00, g = 0.36, b = 0.00 },
	{ r = 0.92, g = 0.22, b = 0.00 },
}
-- Ice palette: near-white cores through cyan to deep blue.
local FROST_PALETTE = {
	{ r = 0.90, g = 0.97, b = 1.00 },
	{ r = 0.70, g = 0.90, b = 1.00 },
	{ r = 0.45, g = 0.80, b = 1.00 },
	{ r = 0.35, g = 0.65, b = 0.98 },
	{ r = 0.55, g = 0.85, b = 1.00 },
}
-- Water palette: pale foam through mid blue to deep.
local WATER_PALETTE = {
	{ r = 0.80, g = 0.95, b = 1.00 },
	{ r = 0.45, g = 0.85, b = 1.00 },
	{ r = 0.30, g = 0.75, b = 1.00 },
	{ r = 0.20, g = 0.60, b = 0.95 },
	{ r = 0.55, g = 0.90, b = 1.00 },
}
-- Bubble palette: near-white glassy tints (aMul does the transparency).
local BUBBLE_PALETTE = {
	{ r = 0.85, g = 0.95, b = 1.00 },
	{ r = 0.70, g = 0.90, b = 1.00 },
	{ r = 0.90, g = 1.00, b = 1.00 },
	{ r = 0.60, g = 0.85, b = 1.00 },
	{ r = 0.80, g = 1.00, b = 1.00 },
}
-- Foliage palette: deep through mid to yellow-green.
local NATURE_PALETTE = {
	{ r = 0.15, g = 0.65, b = 0.18 },
	{ r = 0.28, g = 0.82, b = 0.28 },
	{ r = 0.45, g = 0.95, b = 0.35 },
	{ r = 0.62, g = 0.88, b = 0.28 },
	{ r = 0.35, g = 0.72, b = 0.22 },
}
local SCHOOL_FX_BUILD = {
	embers = { n = 10, make = function(i, n)
		if i > 6 then
			-- Smoldering ember sparks drifting slowly up around the
			-- orbs — long holds so they linger past the pop.
			local a = fxr(0, 6.283)
			return { texPath = SPARKLE_TEX_MOTE, blend = "ADD",
				vx = math.cos(a) * fxr(0.08, 0.25), vy = fxr(0.15, 0.40),
				swayA = fxr(2, 5), swayF = fxr(1.5, 3.5), ph = fxr(0, 6.28),
				spin = fxr(-2, 2), rot0 = fxr(0, 6.28), twk = true,
				delay = fxr(0, 0.30),
				s0 = 0.12, s1 = 0.16, smul = fxr(0.8, 1.3),
				tint = FIRE_PALETTE[math.random(#FIRE_PALETTE)],
				aIn = 0.08, holdF = 0.70 }
		end
		-- Ember orbs: they don't swirl — they hover on lazy orbits and
		-- smolder. Deep slow breathing pulse + twinkle flicker is the
		-- burn; solid spheres rimmed in black stay readable.
		return { orbR0 = fxr(0.35, 0.65), orbR1 = fxr(0.30, 0.55),
			orbA0 = fxr(0, 6.283), orbV = fxr(0.4, 0.9) * ((i % 3 == 0) and -1 or 1),
			tilt = fxr(0, 6.28), weave = "flip",
			ph = fxr(0, 6.28), spin = 0, rot0 = 0,
			back = true, backScale = 1.16,
			pulseA = fxr(0.20, 0.40), pulseF = fxr(1.5, 3.5), twk = true,
			delay = fxr(0, 0.25),
			s0 = 0.26, s1 = 0.30, smul = fxr(0.6, 1.4),
			tint = FIRE_PALETTE[math.random(#FIRE_PALETTE)],
			aIn = 0.15, holdF = 0.72 }
	end },
	frost = { n = 8, make = function(i, n)
		-- Radial burst that arcs and falls: outward velocity plus gravity,
		-- so flakes ring out from the impact then drift down twinkling.
		local a = (i / n) * 6.283 + fxr(-0.3, 0.3)
		local spd = fxr(0.7, 1.3)
		return { vx = math.cos(a) * spd, vy = math.sin(a) * spd * 0.9 + 0.25,
			grav = fxr(1.6, 2.4),
			swayA = fxr(4, 8), swayF = fxr(1.5, 3), ph = fxr(0, 6.28),
			spin = fxr(-3, 3), rot0 = fxr(0, 6.28),
			delay = fxr(0, 0.06),
			s0 = 0.32, s1 = 0.38, smul = fxr(0.7, 1.15), twk = true,
			tint = FROST_PALETTE[math.random(#FROST_PALETTE)],
			aIn = 0.06, holdF = 0.62 }
	end },
	nature = { n = 9, make = function(i, n)
		-- Sparkle motes ride the leaf burst — pale green sparks.
		if i > 7 then
			local a = fxr(0, 6.283)
			return { texPath = SPARKLE_TEX_MOTE,
				vx = math.cos(a) * fxr(0.3, 0.7), vy = math.sin(a) * fxr(0.3, 0.7),
				swayA = fxr(2, 5), swayF = fxr(2, 4), ph = fxr(0, 6.28),
				spin = 0, rot0 = 0,
				s0 = 0.16, s1 = 0.20, smul = fxr(0.9, 1.3), twk = true,
				tint = { r = 0.85, g = 1.00, b = 0.60 },
				aIn = 0.03, holdF = 0.55 }
		end
		-- 3-point leaves: radial burst that arcs out then drifts down;
		-- a thin black underlay rims each leaf silhouette.
		local a = (i / 7) * 6.283 + fxr(-0.3, 0.3)
		local spd = fxr(0.6, 1.2)
		return { vx = math.cos(a) * spd, vy = math.sin(a) * spd * 0.9 + 0.30,
			grav = fxr(1.8, 2.6),
			swayA = fxr(4, 8), swayF = fxr(3, 6), ph = fxr(0, 6.28),
			spin = fxr(-8, 8), rot0 = fxr(0, 6.28), back = true,
			backScale = 1.12,
			delay = fxr(0, 0.06),
			s0 = 0.36, s1 = 0.22, smul = fxr(0.8, 1.3), twk = true,
			tint = NATURE_PALETTE[math.random(#NATURE_PALETTE)],
			aIn = 0.04, holdF = 0.55 }
	end },
	shadow = { n = 8, make = function(i, n)
		-- Corruption orbs: pulsing purple/black spheres of varied size
		-- spiraling inward on the text — orbit radius contracts so they
		-- read as infecting the numbers; weave flips them between the
		-- front and behind lanes on the orbit's near/far halves.
		local dark = (i % 2 == 0)
		return { orbR0 = fxr(0.5, 0.9), orbR1 = fxr(0.15, 0.40),
			orbA0 = fxr(0, 6.283), orbV = fxr(2.2, 4.0) * ((i % 3 == 0) and -1 or 1),
			tilt = fxr(0, 6.28), weave = (i % 3 ~= 0) and "flip" or "front",
			ph = fxr(0, 6.28), spin = 0, rot0 = 0,
			pulseA = fxr(0.18, 0.38), pulseF = fxr(3, 6),
			delay = fxr(0, 0.12),
			s0 = 0.30, s1 = 0.30, smul = fxr(0.5, 1.5),
			tint = dark and { r = 0.05, g = 0.02, b = 0.10 }
				or { r = 0.55, g = 0.15, b = 0.90 },
			aIn = 0.10, holdF = 0.55 }
	end },
	arcane = { n = 6, make = function(i, n)
		return { orbR0 = 0.18, orbR1 = fxr(0.8, 1.05),
			orbA0 = (i / n) * 6.283 + fxr(-0.3, 0.3),
			orbV = fxr(2.4, 3.6) * ((i % 2 == 0) and 1 or -1),
			ph = fxr(0, 6.28), spin = fxr(-1, 1), rot0 = 0,
			s0 = 0.28, s1 = 0.30, smul = fxr(0.8, 1.1), twk = true,
			aIn = 0.05, holdF = 0.60 }
	end },
	bubbles = { n = 8, make = function(i, n)
		-- Transparent bubbles: rise buoyantly with a wobble, slowly
		-- inflate, then pop — `burst` balloons scale through the
		-- fade-out so each bubble bursts instead of dissolving.
		return { ox = fxr(-0.55, 0.55), oy = fxr(-0.35, -0.05),
			vx = fxr(-0.20, 0.20), vy = fxr(0.45, 0.95),
			grav = fxr(-0.40, -0.15), burst = true, aMul = 0.80,
			swayA = fxr(4, 7), swayF = fxr(1.5, 3.5), ph = fxr(0, 6.28),
			spin = fxr(-0.8, 0.8), rot0 = fxr(0, 6.28),
			pulseA = 0.05, pulseF = fxr(3, 5),
			delay = fxr(0, 0.35),
			s0 = 0.10, s1 = 0.45, smul = fxr(0.7, 1.6),
			tint = BUBBLE_PALETTE[math.random(#BUBBLE_PALETTE)],
			aIn = 0.12, holdF = fxr(0.55, 0.75) }
	end },
	-- rain removed — stale profile values resolve via the school lookup.
	sheen = { n = 4, make = function(i, n)
		if i == 1 then
			-- Tall glow band crossing the numbers left to right —
			-- sweep range is kept tight so the light stays on the
			-- string and reads as the text illuminating.
			return { glow = true, blend = "ADD",
				ox = -0.60, oy = 0, vx = fxr(0.9, 1.2), vy = 0,
				swayA = 0, swayF = 0, ph = 0, spin = 0, rot0 = 0,
				ys = 1.6,
				s0 = 0.40, s1 = 0.40, smul = 1.0,
				aIn = 0.12, holdF = 0.70 }
		end
		-- Small pale sparks trailing just behind the sweep.
		local off = i - 2
		return { texPath = SPARKLE_TEX_MOTE, blend = "ADD",
			ox = -0.60 - 0.08 * (off + 1), oy = fxr(-0.25, 0.25),
			vx = fxr(0.9, 1.2), vy = 0,
			swayA = fxr(1, 3), swayF = fxr(2, 4), ph = fxr(0, 6.28),
			spin = 0, rot0 = 0, twk = true,
			s0 = 0.14, s1 = 0.18, smul = fxr(0.8, 1.1),
			aIn = 0.10, holdF = 0.68 }
	end },
	holy = { n = 7, make = function(i, n)
		if i == 1 then
			return { glow = true, vx = 0, vy = 0, swayA = 0, swayF = 0,
				ph = 0, spin = 0, rot0 = 0,
				s0 = 0.9, s1 = 2.1, smul = 1.0, aIn = 0.03, holdF = 0.30 }
		end
		local a = ((i - 2) / (n - 2)) * 6.283 + fxr(-0.3, 0.3)
		return { vx = math.cos(a) * 0.28, vy = 0.35 + math.sin(a) * 0.28,
			swayA = fxr(1.5, 3.5), swayF = fxr(2, 4), ph = fxr(0, 6.28),
			spin = 0, rot0 = 0,
			s0 = 0.26, s1 = 0.30, smul = fxr(0.8, 1.15),
			popPh = (i - 2) / (n - 2) * 0.45, popW = 0.4,
			aIn = 0.02, holdF = 0.80 }
	end },
}
-- Back-compat: profiles saved with the old "splash"/"fire" motifs
-- resolve to bubbles/embers; fire-school wounds key on "fire" too.
SCHOOL_SPR_TEXES.splash = SCHOOL_SPR_TEXES.bubbles
SCHOOL_FX_TINT.splash = SCHOOL_FX_TINT.bubbles
SCHOOL_FX_BUILD.splash = SCHOOL_FX_BUILD.bubbles
SCHOOL_SPR_TEXES.fire = SCHOOL_SPR_TEXES.embers
SCHOOL_FX_TINT.fire = SCHOOL_FX_TINT.embers
SCHOOL_FX_BUILD.fire = SCHOOL_FX_BUILD.embers

-- Impact-capable crit styles and the progress at which the hit lands.
-- Declared before every consumer — these are file-locals.
local _AE_IMPACT_STYLES = { Pow = true, Slam = true, ScreenPunch = true, Stomp = true, DropSlam = true }
local _AE_IMPACT_PROG = { Slam = 0.14, ScreenPunch = 0.10, Stomp = 0.16 }

-- Arm a school-themed sprite burst on the event. Reuses the crack state
-- slot (ev._crackTex) so arming, lifetime and release share one path.
local function AE_ArmSchoolFx(ev, fs, schoolKey, c, cd)
	local spec = SCHOOL_FX_BUILD[schoolKey]
	local texes = SCHOOL_SPR_TEXES[schoolKey]
	if not (spec and texes) then return false end
	local flash = AE_SparkleTexture(ev, SPARKLE_TEX_RING)
	if not flash then return false end
	flash:ClearAllPoints()
	flash:SetPoint("CENTER", fs, "CENTER", 0, 0)
	flash:SetRotation(0)
	flash:SetDrawLayer("OVERLAY", 7)
	local sprites = {}
	for i = 1, (spec.n or 6) do
		local sp = spec.make(i, spec.n or 6)
		local t = AE_SparkleTexture(ev,
			sp.texPath or (sp.glow and SPARKLE_TEX_RING or texes[math.random(#texes)]))
		if t then
			t:ClearAllPoints()
			t:SetPoint("CENTER", fs, "CENTER", 0, 0)
			t:SetDrawLayer("OVERLAY", 7)
			t:SetBlendMode(sp.blend or "BLEND")
			t:SetRotation(sp.rot0 or 0)
			sp.tex = t
			if sp.back then
				-- Dark rim: same silhouette one step bigger, drawn first.
				local bt = AE_SparkleTexture(ev, sp.texPath or texes[math.random(#texes)])
				if bt then
					bt:ClearAllPoints()
					bt:SetPoint("CENTER", fs, "CENTER", 0, 0)
					bt:SetDrawLayer("OVERLAY", 6)
					bt:SetBlendMode("BLEND")
					bt:SetRotation(sp.rot0 or 0)
					sp.btex = bt
				end
			end
			sprites[#sprites + 1] = sp
		end
	end
	if #sprites == 0 then
		flash:SetAlpha(0)
		flash:Hide()
		if flash.pool then flash.pool[#flash.pool + 1] = flash end
		return false
	end
	local progAt
	if ev.styleId == "DropSlam" then
		progAt = ev._zsbtSlamDropEnd or 0.13
	else
		progAt = _AE_IMPACT_PROG[ev.styleId] or _AE_IMPACT_PROG[ev.critFxId] or 0
	end
	local function clamp(v, lo, hi, def)
		v = tonumber(v) or def
		if v < lo then return lo end
		if v > hi then return hi end
		return v
	end
	local r, g, b = 1, 1, 1
	if type(c) == "table" and type(c.r) == "number" then r, g, b = c.r, c.g, c.b end
	ev._crackTex = { flash = flash, sprites = sprites,
		r = r, g = g, b = b, tintR = r, tintG = g, tintB = b,
		at = progAt, state = "armed", pool = true, style = "school",
		scale = clamp(cd.impactFxScale, 0.5, 3.0, 1.0),
		dur = clamp(cd.impactFxDur, 0.3, 3.0, 1.3),
		alpha = clamp(cd.impactFxAlpha, 0.1, 1.0, 0.95) }
	return true
end

------------------------------------------------------------------------
-- Camera shake: decayed-sine yaw jitter driven by FlipCameraYaw deltas.
-- The engine's own shake system (CameraShakes DB2) can't be invoked by
-- addons, so we fake it — each frame yaw the camera to a small absolute
-- offset (sine over a decaying envelope), tracking what we applied so we
-- can un-apply the residual at the end and never leave drift. Yaw is
-- unprotected in combat but fails while the camera is locked (vehicles,
-- cinematics), so every call is pcall'd. Amplitude stays small enough to
-- not fight mouse-look.
------------------------------------------------------------------------
local CameraShake = {}
ZSBT.CameraShake = CameraShake

local csFrame
local csT0, csDur, csAmp, csCycles, csPhase = 0, 0, 0, 3, 1
local csStyle = "rumble"
local csPh2, csPh3 = 0, 0
local csApplied, csAppliedPitch = 0, 0

local function csFlip(deg)
	if deg ~= 0 and type(FlipCameraYaw) == "function" then
		pcall(FlipCameraYaw, deg)
	end
end

local function csFlipPitch(deg)
	if deg ~= 0 and type(FlipCameraPitch) == "function" then
		pcall(FlipCameraPitch, deg)
	end
end

local function csOffsetYaw(p)
	if csStyle == "jolt" then
		-- Impulse + spring: fast attack to peak, then a damped cosine that
		-- settles through zero with one overshoot — recoil, not wobble.
		local attack = 0.12
		if p < attack then
			return csAmp * csPhase * (p / attack)
		end
		local p2 = (p - attack) / (1 - attack)
		return csAmp * csPhase * math.exp(-4.5 * p2) * math.cos(2 * math.pi * 1.4 * p2)
	end
	if csStyle == "shudder" then
		-- Summed incommensurate sines — noisy vibration instead of a clean
		-- left-right wobble.
		local s = math.sin(2 * math.pi * csCycles * p + csPhase * 2.1)
			+ 0.55 * math.sin(2 * math.pi * csCycles * 2.37 * p + csPh2)
			+ 0.30 * math.sin(2 * math.pi * csCycles * 4.61 * p + csPh3)
		return csAmp * (s / 1.85) * (1 - p)
	end
	if csStyle == "kick" then return 0 end
	-- rumble (default): the original decayed-sine yaw oscillation.
	return csAmp * csPhase * math.sin(2 * math.pi * csCycles * p) * (1 - p)
end

local function csOffsetPitch(p)
	if csStyle ~= "kick" then return 0 end
	-- A fast downward dip that springs back — the "punch" axis.
	return -csAmp * math.exp(-3.5 * p) * math.sin(math.pi * math.min(1, p * 1.6))
end

local function csOnUpdate()
	local t = GetTime() - csT0
	if t >= csDur then
		csFlip(-csApplied)
		csFlipPitch(-csAppliedPitch)
		csApplied, csAppliedPitch = 0, 0
		csAmp = 0
		csFrame:Hide()
		return
	end
	local p = t / csDur
	local off = csOffsetYaw(p)
	local delta = off - csApplied
	csFlip(delta)
	csApplied = off
	local poff = csOffsetPitch(p)
	local pdelta = poff - csAppliedPitch
	csFlipPitch(pdelta)
	csAppliedPitch = poff
end

-- Kick(ampDeg, durSec, style): starts or re-arms the shake. A retrigger keeps
-- the running offset (no snap) and takes the stronger amplitude, so a
-- burst of crits reads as a sustained rumble instead of stacked kicks.
-- Styles: rumble (default), jolt, shudder, kick (pitch; falls back to jolt
-- when FlipCameraPitch is unavailable).
function CameraShake:Kick(amp, dur, style)
	local st = (style == "jolt" or style == "shudder" or style == "kick") and style or "rumble"
	if st == "kick" and type(FlipCameraPitch) ~= "function" then st = "jolt" end
	if st ~= "kick" and type(FlipCameraYaw) ~= "function" then return end
	if not csFrame then
		csFrame = CreateFrame("Frame")
		csFrame:Hide()
		csFrame:SetScript("OnUpdate", csOnUpdate)
	end
	csStyle = st
	csAmp = math.max(amp or 0, csAmp)
	csDur = math.max(dur or 0.25, 0.05)
	csT0 = GetTime()
	csCycles = 3 + math.random() * 2
	csPhase = (math.random() < 0.5) and -1 or 1
	csPh2 = math.random() * math.pi * 2
	csPh3 = math.random() * math.pi * 2
	csFrame:Show()
end
local function AE_StepCrack(ev)
	local cr = ev._crackTex
	if not cr then
		if ZSBT_DBGCRACK and not ev._dbgCrackLogged then
			ev._dbgCrackLogged = true
			local cd = ZSBT.db and ZSBT.db.profile and ZSBT.db.profile.outgoing and ZSBT.db.profile.outgoing.critDamage
			ZSBT.Addon:Print(string.format("[CRACKDBG] stream=%s impactFx=%s styleId=%s critFxId=%s fs=%s",
				tostring(ev.meta and ev.meta.stream), tostring(cd and cd.impactFx),
				tostring(ev.styleId), tostring(ev.critFxId), tostring(ev.fs ~= nil)))
		end
		-- Each side reads its own crit bucket's Impact FX config; pet crits
		-- have a dedicated one. Heal crits only get the school-themed
		-- animation — crack/blood stay damage visuals.
		local prof = ZSBT.db and ZSBT.db.profile
		local cd
		if ev.meta and ev.meta.kind == "pet" then
			cd = prof and prof.pets and prof.pets.critDamage
		elseif ev.meta and ev.meta.kind == "pet_in_damage" then
			cd = prof and prof.pets and prof.pets.critIncoming
		elseif ev.meta and ev.meta.kind == "heal" then
			local sd = prof and prof[ev.meta and ev.meta.stream == "incoming" and "incoming" or "outgoing"]
			cd = sd and sd.critHealing
		elseif ev.meta and ev.meta.stream == "incoming" then
			cd = prof and prof.incoming and prof.incoming.critDamage
		else
			cd = prof and prof.outgoing and prof.outgoing.critDamage
		end
		if not (cd and cd.impactFx == true) then return end
		if not (_AE_IMPACT_STYLES[ev.styleId] or _AE_IMPACT_STYLES[ev.critFxId]) then return end
		local fs = ev.fs
		if not fs then return end
		local c = ev.baseColor or { r = 1, g = 1, b = 1 }
		local style = cd.impactFxStyle
		-- An explicit animation pick (shadow/frost/fire/arcane on damage
		-- buckets, holy/nature/bubbles/sheen on heal buckets) is a
		-- forced school theme rather than a decal style.
		if SCHOOL_FX_BUILD[style] then style = "school" end
		if style ~= "blood" and style ~= "school" then style = "crack" end
		local isHeal = ev.meta and ev.meta.kind == "heal"
		if isHeal then style = "school" end
		local schoolKey, schoolCol
		if style == "school" then
			-- "Sparkle" is the resident shimmer style — it lives on
			-- meta.sparkle (set in the probes), no burst to arm.
			if isHeal and cd.impactFxStyle == "sparkle" then return end
			local pick = cd.impactFxStyle
			if isHeal and pick and pick ~= "school" then
				-- Heal picker values are pre-vetted (sparkle/holy/nature/
				-- bubbles/sheen); anything else falls back to the
				-- school lookup.
				if HEAL_FX_SET[pick] then schoolKey = pick end
			elseif not isHeal and SCHOOL_FX_BUILD[pick] then
				schoolKey = pick
			end
			if not schoolKey then
				local mask = ev.meta and ev.meta.school
				schoolKey = ZSBT.SchoolKeyFromMask and ZSBT.SchoolKeyFromMask(mask)
				schoolCol = ZSBT.SchoolColorFromMask and ZSBT.SchoolColorFromMask(mask)
				-- Heals keep to heal-appropriate motifs even when the
				-- wound's own school would resolve a damage anim.
				if isHeal and schoolKey and not HEAL_FX_SET[schoolKey] then
					schoolKey = "bubbles"
					schoolCol = nil
				end
			end
			-- Heals default to the bubbles motif when the wound reports
			-- physical/unknown (or no) school; damage keeps the crack.
			if not schoolKey then
				if isHeal then
					schoolKey = "bubbles"
				else
					style = "crack"
				end
			end
			if not schoolCol then
				schoolCol = SCHOOL_FX_TINT[schoolKey]
			end
			if schoolCol then c = schoolCol end
		end
		if style == "school" and schoolKey then
			local spr = AE_ArmSchoolFx(ev, fs, schoolKey, c, cd)
			if spr then return end
			-- Pool exhausted: fall back to the plain crack path.
			style = "crack"
		end
		local texes = (style == "blood") and BLOOD_TEXES or CRACK_TEXES
		local crack = AE_SparkleTexture(ev, texes[math.random(#texes)])
		local flash = AE_SparkleTexture(ev, SPARKLE_TEX_RING)
		if not crack or not flash then return end
		crack:ClearAllPoints()
		crack:SetPoint("CENTER", fs, "CENTER", 0, 0)
		crack:SetRotation(math.random() * math.pi * 2)
		-- Random mirror flips multiply the per-hit variety beyond rotation.
		local flipX = math.random() < 0.5
		local flipY = math.random() < 0.5
		crack:SetTexCoord(flipX and 1 or 0, flipX and 0 or 1,
			flipY and 1 or 0, flipY and 0 or 1)
		crack:SetDrawLayer("OVERLAY", 7)
		crack:SetBlendMode("BLEND")
		flash:ClearAllPoints()
		flash:SetPoint("CENTER", fs, "CENTER", 0, 0)
		flash:SetRotation(0)
		flash:SetDrawLayer("OVERLAY", 7)
		local r, g, b = 1, 1, 1
		if type(c) == "table" and type(c.r) == "number" then r, g, b = c.r, c.g, c.b end
		-- Blood splatter gets satellite droplets scattered around the main
		-- splat, each a random variant/flip/scale at a random scatter angle.
		local sats
		if style == "blood" then
			sats = {}
			local nSat = 3 + math.random(3)
			for i = 1, nSat do
				local st = AE_SparkleTexture(ev, texes[math.random(#texes)])
				if st then
					st:ClearAllPoints()
					st:SetPoint("CENTER", fs, "CENTER", 0, 0)
					st:SetRotation(math.random() * math.pi * 2)
					local fx = math.random() < 0.5
					local fy = math.random() < 0.5
					st:SetTexCoord(fx and 1 or 0, fx and 0 or 1,
						fy and 1 or 0, fy and 0 or 1)
					st:SetDrawLayer("OVERLAY", 7)
					st:SetBlendMode("BLEND")
					sats[#sats + 1] = {
						tex = st,
						ang = math.random() * math.pi * 2,
						rad = 0.35 + math.random() * 1.05,
						s = 0.15 + math.random() * 0.45,
						sa = 0.55 + math.random() * 0.45,
					}
				end
			end
			if #sats == 0 then sats = nil end
		end
		local progAt
		if ev.styleId == "DropSlam" then
			progAt = ev._zsbtSlamDropEnd or 0.13
		else
			progAt = _AE_IMPACT_PROG[ev.styleId] or _AE_IMPACT_PROG[ev.critFxId] or 0
		end
		local function clamp(v, lo, hi, def)
			v = tonumber(v) or def
			if v < lo then return lo end
			if v > hi then return hi end
			return v
		end
		local tint = (style == "school" and schoolCol) or _AE_IMPACT_TINT[style] or _AE_IMPACT_TINT.crack
		cr = { crack = crack, flash = flash, r = r, g = g, b = b,
			at = progAt, state = "armed", pool = true, style = style, sats = sats,
			tintR = tint.r, tintG = tint.g, tintB = tint.b,
			jitter = (style == "blood") and (0.8 + math.random() * 0.45) or 1,
			scale = clamp(cd.impactFxScale, 0.5, 3.0, 1.0),
			dur = clamp(cd.impactFxDur, 0.3, 3.0, 1.3),
			alpha = clamp(cd.impactFxAlpha, 0.1, 1.0, 0.95) }
		ev._crackTex = cr
		if ZSBT_DBGCRACK then
			ZSBT.Addon:Print(string.format("[CRACKDBG] created at=%.2f", cr.at))
		end
	end
	if cr.state ~= "armed" and cr.state ~= "live" then return end
	local el = ev.elapsedTime or ev.elapsed or 0
	local prog = el
	if ev.scrollTime and ev.scrollTime > 0 and ev.elapsedTime then
		prog = ev.elapsedTime / ev.scrollTime
	end
	local fsA = 1
	if ev.fs and ev.fs.GetAlpha then
		local ok, a = pcall(ev.fs.GetAlpha, ev.fs)
		if ok and type(a) == "number" then fsA = a end
	end
	if cr.state == "armed" then
		if ZSBT_DBGCRACK and prog >= cr.at and not ev._dbgCrackLive then
			ev._dbgCrackLive = true
			ZSBT.Addon:Print(string.format("[CRACKDBG] live prog=%.3f el=%.3f fsA=%.2f", prog, el, fsA))
		end
		if prog < cr.at then return end
		cr.state = "live"
		cr.t0 = el
		if cr.style == "school" then
			-- School bursts orbit/sweep around the text — anchor to the
			-- FontString so the sprites ride it while it scrolls. ev.fs
			-- outlives the crack (AE_ReleaseCrack runs before it recycles).
			if ev.fs then
				cr.aframe, cr.ap, cr.ax, cr.ay = ev.fs, "CENTER", 0, 0
			end
		elseif ev.parent and type(ev._zsbtPlacedX) == "number" then
			-- Decals (crack/blood) land at the text's center and stay put:
			-- the FontString hugs its glyphs, so its center is the placed
			-- corner plus half the string size in the point's direction.
			-- GetCenter can't be read under taint — the placed offsets are
			-- the same safe numbers the text was just positioned with.
			local pp = ev._zsbtPlacedPoint or "CENTER"
			local px, py = ev._zsbtPlacedX, ev._zsbtPlacedY or 0
			local fw, fh = 0, ev.effectiveFontSize or ev.fontSize or 18
			if ev.fs then
				local okW, w = pcall(ev.fs.GetWidth, ev.fs)
				if okW and type(w) == "number"
					and (not ZSBT.IsSafeNumber or ZSBT.IsSafeNumber(w)) then fw = w end
				local okH, h = pcall(ev.fs.GetHeight, ev.fs)
				if okH and type(h) == "number"
					and (not ZSBT.IsSafeNumber or ZSBT.IsSafeNumber(h)) then fh = h end
			end
			local cx, cy = px, py
			if pp:find("LEFT") then cx = px + fw / 2
			elseif pp:find("RIGHT") then cx = px - fw / 2 end
			if pp:find("TOP") then cy = py - fh / 2
			elseif pp:find("BOTTOM") then cy = py + fh / 2 end
			cr.aframe, cr.ap, cr.ax, cr.ay = ev.parent, pp, cx, cy
			if cr.crack then
				cr.crack:ClearAllPoints()
				cr.crack:SetPoint("CENTER", ev.parent, pp, cx, cy)
			end
			cr.flash:ClearAllPoints()
			cr.flash:SetPoint("CENTER", ev.parent, pp, cx, cy)
			if cr.sats then
				local base = (ev.effectiveFontSize or ev.fontSize or 18) * 3.0 * cr.scale
				for _, s in ipairs(cr.sats) do
					s.tex:ClearAllPoints()
					s.tex:SetPoint("CENTER", ev.parent, pp,
						cx + math.cos(s.ang) * s.rad * base * 0.5,
						cy + math.sin(s.ang) * s.rad * base * 0.5)
				end
			end
		elseif ev.fs then
			cr.aframe, cr.ap, cr.ax, cr.ay = ev.fs, "CENTER", 0, 0
		end
	end
	local lt = el - (cr.t0 or el)
	local size = (ev.effectiveFontSize or ev.fontSize or 18)
	if lt < 0.22 then
		local p = lt / 0.22
		local fsz = size * (1.4 + p * 1.6)
		cr.flash:SetSize(fsz, fsz)
		cr.flash:SetVertexColor(cr.r, cr.g, cr.b)
		cr.flash:SetAlpha((1 - p) * 0.85 * fsA)
	else
		cr.flash:SetAlpha(0)
	end
	-- School-themed burst: per-sprite motion — velocities are in font
	-- heights/sec, sway is pixels, orbit params make arcane spiral.
	if cr.style == "school" then
		if lt < cr.dur and cr.aframe then
			local p = lt / cr.dur
			local size2 = size * cr.scale
			for _, sp in ipairs(cr.sprites) do
				local lt2 = lt - (sp.delay or 0)
				if lt2 <= 0 then
					sp.tex:SetAlpha(0)
					if sp.btex then sp.btex:SetAlpha(0) end
				else
				local p2 = lt2 / cr.dur
				local dx, dy
				if sp.orbV then
					local rad = (sp.orbR0 + (sp.orbR1 - sp.orbR0) * p2) * size2
					local a = sp.orbA0 + sp.orbV * lt2
					dx, dy = math.cos(a) * rad, math.sin(a) * rad
					-- Orbit-linked weave (corruption orbs): the far half of
					-- the tilted ring tucks the sprite behind the text via
					-- ARTWORK, the near half reparents to the overlay child
					-- so it draws over the FontString.
					if sp.weave then
						local want = 1
						if sp.weave == "back" then want = -1
						elseif sp.weave == "flip" then
							want = (math.sin(a + (sp.tilt or 0)) > 0) and -1 or 1
						end
						if want ~= sp.lane then
							if want > 0 then
								local ov = AE_SparkleOverlay(ev)
								if ov then
									sp.tex:SetParent(ov)
									sp.tex:SetDrawLayer("OVERLAY", 0)
									sp.tex:SetBlendMode(sp.blend or "BLEND")
									sp.lane = 1
								end
							elseif ev.parent then
								sp.tex:SetParent(ev.parent)
								sp.tex:SetDrawLayer("ARTWORK", 0)
								sp.tex:SetBlendMode(sp.blend or "BLEND")
								sp.lane = -1
							end
						end
					end
				else
					dx = sp.vx * size2 * lt2 + math.sin(lt2 * sp.swayF + sp.ph) * sp.swayA
					dy = sp.vy * size2 * lt2 - (sp.grav or 0) * size2 * lt2 * lt2 * 0.5
				end
				dx = dx + (sp.ox or 0) * size2
				dy = dy + (sp.oy or 0) * size2
				local ssz = size2 * sp.smul * (sp.s0 + (sp.s1 - sp.s0) * p2)
				if sp.pulseA then
					ssz = ssz * (1 + sp.pulseA * math.sin(lt2 * (sp.pulseF or 4) + sp.ph))
				end
				local holdEnd = cr.dur * (sp.holdF or 0.55)
				if sp.burst and lt2 > holdEnd then
					ssz = ssz * (1 + 1.8 * (lt2 - holdEnd) / (cr.dur - holdEnd))
				end
				local a
				if sp.popW then
					local w = sp.popW * cr.dur
					local t2 = lt2 - sp.popPh * cr.dur
					a = (t2 > 0 and t2 < w)
						and (math.sin(t2 / w * math.pi) * cr.alpha * fsA) or 0
				else
					local fadeIn = math.min(1, lt2 / (sp.aIn or 0.05))
					local fadeOut = (lt2 > holdEnd)
						and math.max(0, 1 - (lt2 - holdEnd) / (cr.dur - holdEnd)) or 1
					a = fadeIn * fadeOut * cr.alpha * fsA
					if sp.twk then
						a = a * (0.7 + 0.3 * math.sin(lt2 * 22 + sp.ph * 7))
					end
				end
				if sp.aMul then a = a * sp.aMul end
				if sp.lane == -1 then a = a * 0.55 end
				-- Fluid stretch: falling sprites elongate into streaks;
				-- `face` rotates the silhouette onto the velocity vector
				-- (teardrop tips point where the droplet is moving).
				local sy = sp.ys or 1
				local rot = (sp.rot0 or 0) + (sp.spin or 0) * lt2
				if sp.stretch or sp.face then
					local vyN = (sp.vy or 0) - (sp.grav or 0) * lt2
					if sp.stretch then
						sy = sy * (1 + math.min(1.1, math.max(0, -vyN) * 0.55))
					end
					if sp.face then
						local vxN = sp.vx or 0
						if math.atan2 then
							rot = math.atan2(vyN, vxN) - math.pi / 2
						elseif vxN ~= 0 then
							rot = math.atan(vyN / vxN) - math.pi / 2
						end
					end
				end
				local tr, tg, tb = cr.tintR, cr.tintG, cr.tintB
				if sp.tint then tr, tg, tb = sp.tint.r, sp.tint.g, sp.tint.b end
				if sp.btex then
					sp.btex:ClearAllPoints()
					sp.btex:SetPoint("CENTER", cr.aframe, cr.ap, cr.ax + dx, cr.ay + dy)
					sp.btex:SetSize(ssz * (sp.backScale or 1.28), ssz * (sp.backScale or 1.28))
					sp.btex:SetRotation(rot)
					sp.btex:SetVertexColor(0, 0, 0)
					sp.btex:SetAlpha(a * 0.85)
				end
				sp.tex:ClearAllPoints()
				sp.tex:SetPoint("CENTER", cr.aframe, cr.ap, cr.ax + dx, cr.ay + dy)
				sp.tex:SetSize(ssz, ssz * sy)
				sp.tex:SetRotation(rot)
				sp.tex:SetVertexColor(tr, tg, tb)
				sp.tex:SetAlpha(a)
				end
			end
		else
			for _, sp in ipairs(cr.sprites) do
				sp.tex:SetAlpha(0)
				if sp.btex then sp.btex:SetAlpha(0) end
			end
			cr.state = "done"
		end
		return
	end
	-- Black crack decal: snaps in small and spreads outward on impact,
	-- then lingers and fades. Additive can't darken, so this stays BLEND.
	if lt < cr.dur then
		local grow
		if lt < 0.30 then
			local p = lt / 0.30
			grow = 0.30 + (1 - (1 - p) * (1 - p)) * 0.85
		elseif lt < 0.42 then
			grow = 1.15 - ((lt - 0.30) / 0.12) * 0.15
		else
			grow = 1.0 + (lt - 0.42) * 0.04
		end
		local fadeIn = math.min(1, lt / 0.05)
		local holdEnd = cr.dur * 0.54
		local fadeOut = (lt > holdEnd) and (1 - (lt - holdEnd) / (cr.dur - holdEnd)) or 1
		local csz = size * 3.0 * grow * cr.scale * (cr.jitter or 1)
		local a = fadeIn * math.max(0, fadeOut) * cr.alpha * fsA
		cr.crack:SetSize(csz, csz)
		cr.crack:SetVertexColor(cr.tintR, cr.tintG, cr.tintB)
		cr.crack:SetAlpha(a)
		if cr.sats then
			for _, s in ipairs(cr.sats) do
				local ssz = csz * s.s
				s.tex:SetSize(ssz, ssz)
				s.tex:SetVertexColor(cr.tintR, cr.tintG, cr.tintB)
				s.tex:SetAlpha(a * s.sa)
			end
		end
	else
		cr.crack:SetAlpha(0)
		if cr.sats then
			for _, s in ipairs(cr.sats) do s.tex:SetAlpha(0) end
		end
		cr.state = "done"
	end
end

local function AE_ReleaseCrack(ev)
	local cr = ev._crackTex
	if not cr then return end
	ev._crackTex = nil
	local function free(t)
		if not t then return end
		t:SetAlpha(0)
		t:Hide()
		if t.pool then t.pool[#t.pool + 1] = t end
	end
	free(cr.crack)
	free(cr.flash)
	if cr.sats then
		for _, s in ipairs(cr.sats) do free(s.tex) end
	end
	if cr.sprites then
		for _, s in ipairs(cr.sprites) do free(s.tex) free(s.btex) end
	end
end

-- Crit camera shake: same "hit moment" timing as the crack — arms at the
-- style's impact progress and kicks once; non-impact styles arm at 0, so
-- the kick lands on the crit's first frame. Unlike the decal this works
-- on every crit bucket including heals.
local function AE_StepShake(ev)
	local sh = ev._shakeArmed
	if sh == nil then
		local prof = ZSBT.db and ZSBT.db.profile
		local cd
		if ev.meta and ev.meta.kind == "pet" then
			cd = prof and prof.pets and prof.pets.critDamage
		elseif ev.meta and ev.meta.kind == "pet_in_damage" then
			cd = prof and prof.pets and prof.pets.critIncoming
		else
			local bk = (ev.meta and ev.meta.kind == "heal") and "critHealing" or "critDamage"
			local sd = prof and prof[ev.meta and ev.meta.stream == "incoming" and "incoming" or "outgoing"]
			cd = sd and sd[bk]
		end
		if not (cd and cd.screenShake == true) then
			ev._shakeArmed = false
			return
		end
		local function clamp(v, lo, hi, def)
			v = tonumber(v) or def
			if v < lo then return lo end
			if v > hi then return hi end
			return v
		end
		local at
		if ev.styleId == "DropSlam" then
			at = ev._zsbtSlamDropEnd or 0.13
		else
			at = _AE_IMPACT_PROG[ev.styleId] or _AE_IMPACT_PROG[ev.critFxId] or 0
		end
		ev._shakeArmed = {
			at = at,
			amp = clamp(cd.screenShakeAmp, 0.1, 2.0, 1.0),
			dur = clamp(cd.screenShakeDur, 0.1, 0.6, 0.25),
			style = type(cd.screenShakeStyle) == "string" and cd.screenShakeStyle or "rumble",
		}
		sh = ev._shakeArmed
	end
	if sh == false then return end
	local el = ev.elapsedTime or ev.elapsed or 0
	local prog = el
	if ev.scrollTime and ev.scrollTime > 0 and ev.elapsedTime then
		prog = ev.elapsedTime / ev.scrollTime
	end
	if prog < sh.at then return end
	ev._shakeArmed = false
	CameraShake:Kick(sh.amp, sh.dur, sh.style)
end

local function AE_StepSparkle(ev)
	local s = ev._sparkTex
	if not s then
		local c = (ev.meta and type(ev.meta.sparkleColor) == "table" and ev.meta.sparkleColor) or ev.baseColor
		local r, g, b = 1, 1, 1
		if type(c) == "table" and type(c.r) == "number" then
			r, g, b = c.r, c.g, c.b
		end
		s = { r = r, g = g, b = b,
			ring = AE_SparkleTexture(ev, SPARKLE_TEX_RING), motes = {}, angles = {},
			weave = {}, tilt = {}, lane = {},
			dir = {}, spd = {}, radM = {}, flat = {}, ph = {} }
		for i = 1, SPARKLE_MOTES do
			s.motes[i] = AE_SparkleTexture(ev, SPARKLE_TEX_MOTE)
			-- Randomized orbit per mote: start angle, direction, speed,
			-- radius, ellipse squash and twinkle phase all roll per event.
			s.angles[i] = math.random() * math.pi * 2
			s.dir[i] = (math.random() < 0.5) and -1 or 1
			s.spd[i] = 0.35 + math.random() * 0.55
			s.radM[i] = 0.85 + math.random() * 0.75
			s.flat[i] = 0.45 + math.random() * 0.55
			s.ph[i] = math.random() * math.pi * 2
			-- Weave lanes vs the FontString (sublayer 0 on OVERLAY): "flip"
			-- motes dive behind the text on the far half of their orbit and
			-- emerge in front on the near half; the rest hold a fixed lane.
			local roll = math.random()
			s.weave[i] = (roll < 0.5) and "flip" or (roll < 0.75) and "front" or "back"
			s.tilt[i] = math.random() * math.pi * 2
			s.lane[i] = 0
		end
		ev._sparkTex = s
	end
	local meta = ev.meta
	local cyc = (meta and tonumber(meta.sparkleDuration)) or SPARKLE_DUR
	if cyc < 0.3 then cyc = 0.3 elseif cyc > 3 then cyc = 3 end
	local scale = (meta and tonumber(meta.sparkleScale)) or 1
	if scale < 0.25 then scale = 0.25 elseif scale > 3 then scale = 3 end
	-- The fontstring's own alpha folds in edge fade + visibility gating.
	-- The read can come back secret (the aura-visibility fold sets alpha
	-- through the secret-aware curve API); tainted code can't compare or
	-- multiply it, so an unsafe read collapses to a plain 1 — the shimmer
	-- keeps animating rather than erroring or ghost-blanking.
	local vis = 1
	if ev.fs and ev.fs.GetAlpha then
		local okA, a = pcall(ev.fs.GetAlpha, ev.fs)
		if okA and type(a) == "number"
			and (ZSBT.IsSafeNumber == nil or ZSBT.IsSafeNumber(a)) then
			vis = (a > 0) and a or 0
		end
	end
	local base = (ev.effectiveFontSize or ev.fontSize or 18) * scale
	-- Continuous shimmer while the text is up: the ring pulses on a loop
	-- (expand+fade each cycle), the motes orbit slowly and twinkle.
	local t = (ev.elapsedTime ~= nil and ev.elapsedTime) or (ev.elapsed or 0)
	local pr = (t % cyc) / cyc
	local style = (meta and meta.sparkleStyle) or "shimmer"
	-- Soft halo pulsing behind the text — expand + fade each cycle. In
	-- fireworks mode it doubles as the burst flash: faster, brighter pop.
	if s.ring and ev.fs then
		s.ring:ClearAllPoints()
		s.ring:SetPoint("CENTER", ev.fs, "CENTER", 0, 0)
		if style == "fireworks" then
			local w = base * (0.9 + 1.6 * (pr ^ 0.5))
			s.ring:SetSize(w, w)
			s.ring:SetVertexColor(s.r, s.g, s.b, 1)
			s.ring:SetAlpha(0.35 * (1 - pr) * (1 - pr) * vis)
		else
			local w = base * (1.3 + 1.8 * (pr ^ 0.5))
			s.ring:SetSize(w, w)
			s.ring:SetVertexColor(s.r, s.g, s.b, 1)
			s.ring:SetAlpha(0.22 * (1 - pr) * vis)
		end
	end
	if style == "halo" then
		for _, m in ipairs(s.motes) do if m then m:SetAlpha(0) end end
	elseif style == "fireworks" then
		-- One burst per cycle: motes launch from the text center, ease
		-- outward, droop, and die — directions re-roll every cycle.
		local cycN = math.floor(t / cyc)
		for i, m in ipairs(s.motes) do
			if m and ev.fs then
				local h1 = math.sin((cycN + 1) * 12.9898 + i * 78.233) * 43758.5453
				h1 = h1 - math.floor(h1)
				local h2 = math.sin((cycN + 7) * 5.3987 + i * 31.17) * 24634.6345
				h2 = h2 - math.floor(h2)
				local a = h1 * math.pi * 2
				local e = 1 - (1 - pr) ^ 3
				local d = base * (1.1 + 1.3 * h2) * e
				m:ClearAllPoints()
				m:SetPoint("CENTER", ev.fs, "CENTER",
					math.cos(a) * d, math.sin(a) * d - (pr * pr * base * 0.5))
				local w = base * (0.5 - 0.2 * pr)
				m:SetSize(w, w)
				m:SetVertexColor(s.r, s.g, s.b, 1)
				local h3 = math.sin((cycN + 3) * 27.13 + i * 11.7) * 12543.2
				h3 = h3 - math.floor(h3)
				local want = (h3 < 0.45) and -1 or 1
				if want ~= s.lane[i] then
					if want > 0 then
						local ov = AE_SparkleOverlay(ev)
						if ov then m:SetParent(ov) end
						m:SetDrawLayer("OVERLAY", 0)
						m:SetBlendMode("BLEND")
					elseif ev.parent then
						m:SetParent(ev.parent)
						m:SetDrawLayer("ARTWORK", 0)
						m:SetBlendMode("ADD")
					end
					s.lane[i] = want
				end
				m:SetAlpha((1 - pr) * (want < 0 and 0.7 or 1) * vis)
			end
		end
	else
		-- Star motes: slow orbit, drifting radius, independent size+alpha
		-- twinkle — the shine comes from the star texture itself.
		for i, m in ipairs(s.motes) do
			if m and ev.fs then
				local a = s.angles[i] + t * s.spd[i] * s.dir[i]
				local d = base * s.radM[i] * (0.85 + 0.25 * math.sin(t * 1.5 + s.ph[i]))
				m:ClearAllPoints()
				m:SetPoint("CENTER", ev.fs, "CENTER",
					math.cos(a) * d, math.sin(a) * d * s.flat[i])
				local tw = math.sin(t * 5 + s.ph[i])
				-- Orbit-linked weave: sin(a + tilt) > 0 is the "far" half of
				-- the mote's tilted ring — the star dips behind the text
				-- there. Behind-lane motes dim slightly for depth; front
				-- motes draw slightly larger so they read over the glyphs.
				local want = 1
				local wmode = s.weave[i]
				if wmode == "back" then want = -1
				elseif wmode == "flip" then
					want = (math.sin(a + s.tilt[i]) > 0) and -1 or 1
				end
				if want ~= s.lane[i] then
					-- Front-lane motes reparent to the overlay child frame —
					-- the only way to draw a texture over a FontString.
					if want > 0 then
						local ov = AE_SparkleOverlay(ev)
						if ov then m:SetParent(ov) end
						m:SetDrawLayer("OVERLAY", 0)
						m:SetBlendMode("BLEND")
					elseif ev.parent then
						m:SetParent(ev.parent)
						m:SetDrawLayer("ARTWORK", 0)
						m:SetBlendMode("ADD")
					end
					s.lane[i] = want
				end
				local w = base * (0.45 + 0.18 * tw) * (want > 0 and 1.2 or 1)
				m:SetSize(w, w)
				m:SetVertexColor(s.r, s.g, s.b, 1)
				-- Front lane must cover the glyph or the BLEND texture picks
				-- up the text color underneath — keep it near-opaque so it
				-- shows the same sparkle tint as the behind-lane glow.
				local aBase = (want > 0) and (0.75 + 0.25 * math.max(0, tw))
					or (0.35 + 0.65 * math.max(0, tw)) * 0.7
				m:SetAlpha(aBase * vis)
			end
		end
	end
end

local function AE_RecycleEvent(ev)
	if not ev then return end
	if ev._zsbtChromOrigTextColor and ev.fs and ev.fs.SetTextColor then
		local c = ev._zsbtChromOrigTextColor
		pcall(ev.fs.SetTextColor, ev.fs, c[1] or 1, c[2] or 1, c[3] or 1, c[4] or 1)
		ev._zsbtChromOrigTextColor = nil
	end
	ev._zsbtSpinStart = nil
	ev._zsbtSpinElapsed = nil
	ev._zsbtSpinDoneOnce = nil
	if ev._zsbtAfterimageFS1 then
		RecycleFontString(ev._zsbtAfterimageFS1)
		ev._zsbtAfterimageFS1 = nil
	end
	if ev._zsbtAfterimageFS2 then
		RecycleFontString(ev._zsbtAfterimageFS2)
		ev._zsbtAfterimageFS2 = nil
	end
	if ev._zsbtShatterFS then
		for i = 1, #ev._zsbtShatterFS do
			RecycleFontString(ev._zsbtShatterFS[i])
			ev._zsbtShatterFS[i] = nil
		end
		ev._zsbtShatterFS = nil
		ev._zsbtShatterDir = nil
	end
	if ev._zsbtFlipFS then
		for i = 1, #ev._zsbtFlipFS do
			local sfs = ev._zsbtFlipFS[i]
			if sfs and sfs.SetRotation then pcall(sfs.SetRotation, sfs, 0) end
			RecycleFontString(sfs)
			ev._zsbtFlipFS[i] = nil
		end
		ev._zsbtFlipFS = nil
		ev._zsbtFlipW = nil
		ev._zsbtFlipCX = nil
		ev._zsbtFlipTotalW = nil
	end
	AE_ReleaseSparkle(ev)
	AE_ReleaseCrack(ev)
	RecycleFontString(ev.fs)
	RecycleIconFS(ev.iconFS)
	if ev.iconTex then
		ev.iconTex:Hide()
		ev.iconTex:SetParent(recyclingBin)
	end
end

-- Composed crit FX: replays a crit animation's scale/shake/ghost math on top
-- of the base scroll style's motion. Returns dx, dy to add to the base
-- offsets (dy is up-positive, matching yOff2 semantics). The scroll style
-- keeps owning position and alpha — the crit layer only styles the line.
-- Fractional alpha for crit-fx echoes (afterimage/shatter copies). When the
-- base line's alpha is a secret value (aura-visibility fold landed on it), the
-- echoes must ride the same visibility decision — EvaluateColorValueFromBoolean
-- accepts secrets — instead of Lua math on a value it can't touch.
local function AE_EchoAlpha(ev, frac)
	local okF, fa = pcall(tonumber, ev.fontAlpha)
	local ref = ((okF and fa) or 1.0) * frac
	local vis = ev.meta and ev.meta.auraVisibility
	if vis and vis.visible ~= nil and C_CurveUtil and C_CurveUtil.EvaluateColorValueFromBoolean then
		local ok, folded = pcall(C_CurveUtil.EvaluateColorValueFromBoolean, vis.visible, ref, 0)
		if ok and folded ~= nil then return folded end
		return 0
	end
	return ref
end

local function AE_ApplyCritFx(ev, fx, t)
	local fs = ev.fs
	if not fs then return 0, 0 end
	if not ev._zsbtFxSeeded then
		ev._zsbtFxSeeded = true
		ev._zsbtShockwaveTheta = math.random() * (math.pi * 2.0)
		ev._zsbtPunchTheta = math.random() * (math.pi * 2.0)
		ev._zsbtRumbleTheta = math.random() * (math.pi * 2.0)
		ev._zsbtChromPhase = math.random() * 10.0
		ev.driftPhase = ev.driftPhase or (math.random() * 10.0)
	end
	local inten = (ev.meta and tonumber(ev.meta.critFxIntensity)) or 1.0
	if inten < 0 then inten = 0 end
	if inten > 3.0 then inten = 3.0 end
	local tWave = (ev.elapsedTime ~= nil) and ev.elapsedTime or (ev.elapsed or 0)
	local baseA = (fs.GetAlpha and fs:GetAlpha()) or (ev.fontAlpha or 1.0)
	local baseASecret = (type(baseA) == "number") and ZSBT.IsSafeNumber and not ZSBT.IsSafeNumber(baseA)
	if baseASecret and not ev._zsbtSecretAlphaLogged then
		-- Diagnostic: a secret alpha reached the crit layer. Record the meta
		-- fingerprint so '/zsbt avrep' can show what carried it.
		ev._zsbtSecretAlphaLogged = true
		local Core = ZSBT and ZSBT.Core
		local ring = Core and Core._auraVisLog
		if type(ring) == "table" then
			local m = ev.meta
			local keys = {}
			if type(m) == "table" then
				for k in pairs(m) do keys[#keys + 1] = tostring(k) end
				table.sort(keys)
			end
			ring[#ring + 1] = string.format("%.2f SECALPHA fx=%s crit=%s avis=%s keys={%s}",
				(GetTime and GetTime() or 0) % 100000,
				tostring(fx), tostring(m and m.isCrit), tostring(m and m.auraVisibility ~= nil),
				table.concat(keys, ","))
			if #ring > 120 then table.remove(ring, 1) end
		end
	end
	local dx, dy = 0, 0
	local scale = 1.0

	if fx == "Slam" then
		local shake = 0
		if t < 0.14 then
			local p = t / 0.14
			scale = 0.20 + (p * 1.70)
			shake = (1.0 - p) * 5
		elseif t < 0.26 then
			local p = (t - 0.14) / 0.12
			scale = 1.70 - (p * 0.55)
			shake = (1.0 - p) * 3
		elseif t < 0.62 then
			local p = (t - 0.26) / 0.36
			scale = 1.15 - (p * 0.10)
		else
			local p = (t - 0.62) / 0.38
			scale = 1.05 - (p * 0.35)
		end
		dx = math.sin(tWave * 55) * shake
		dy = math.cos(tWave * 48) * (shake * 0.65)

	elseif fx == "ScreenPunch" then
		local jolt = 0
		if t < 0.10 then
			local p = t / 0.10
			scale = 0.55 + (p * (1.60 + (0.25 * inten)))
			jolt = (1.0 - p) * (3 + (3 * inten))
		elseif t < 0.22 then
			local p = (t - 0.10) / 0.12
			scale = (1.60 + (0.25 * inten)) - (p * (0.55 + (0.10 * inten)))
			jolt = (1.0 - p) * (2 + (2 * inten))
		elseif t < 0.60 then
			local p = (t - 0.22) / 0.38
			scale = 1.05 - (p * 0.08)
		else
			local p = (t - 0.60) / 0.40
			scale = 0.97 - (p * 0.20)
		end
		local theta = ev._zsbtPunchTheta or 0
		dx = (math.cos(theta) * jolt) + (math.sin(tWave * 65) * (jolt * 0.35))
		dy = (math.sin(theta) * jolt) + (math.cos(tWave * 58) * (jolt * 0.25))

	elseif fx == "Afterimage" then
		scale = 1.0 + (math.sin(tWave * 8.0) * (0.02 + (0.02 * inten)))
		-- Lazy-create two afterimage echoes (reusing fontStringPool)
		if not ev._zsbtAfterimageFS1 then
			local tr, tg, tb, ta = 1, 1, 1, 1
			if fs.GetTextColor then
				local ok, r, g, b, a = pcall(fs.GetTextColor, fs)
				if ok then tr, tg, tb, ta = r or 1, g or 1, b or 1, a or 1 end
			end
			ev._zsbtAfterimageFS1 = AcquireFontString(ev.parent)
			pcall(ev._zsbtAfterimageFS1.SetFont, ev._zsbtAfterimageFS1, ev.fontFace, (ev.effectiveFontSize or ev.fontSize or 18), ev.outlineFlag or "OUTLINE")
			pcall(ev._zsbtAfterimageFS1.SetText, ev._zsbtAfterimageFS1, (fs.GetText and fs:GetText()) or "")
			pcall(ev._zsbtAfterimageFS1.SetTextColor, ev._zsbtAfterimageFS1, tr, tg, tb, ta)
		end
		if not ev._zsbtAfterimageFS2 then
			local tr, tg, tb, ta = 1, 1, 1, 1
			if fs.GetTextColor then
				local ok, r, g, b, a = pcall(fs.GetTextColor, fs)
				if ok then tr, tg, tb, ta = r or 1, g or 1, b or 1, a or 1 end
			end
			ev._zsbtAfterimageFS2 = AcquireFontString(ev.parent)
			pcall(ev._zsbtAfterimageFS2.SetFont, ev._zsbtAfterimageFS2, ev.fontFace, (ev.effectiveFontSize or ev.fontSize or 18), ev.outlineFlag or "OUTLINE")
			pcall(ev._zsbtAfterimageFS2.SetText, ev._zsbtAfterimageFS2, (fs.GetText and fs:GetText()) or "")
			pcall(ev._zsbtAfterimageFS2.SetTextColor, ev._zsbtAfterimageFS2, tr, tg, tb, ta)
		end
		local a1, a2
		if baseASecret then
			a1 = AE_EchoAlpha(ev, (t < 0.04) and 0 or (0.35 + (0.10 * inten)))
			a2 = AE_EchoAlpha(ev, (t < 0.08) and 0 or (0.20 + (0.08 * inten)))
		else
			a1 = math.max(0, baseA) * (0.35 + (0.10 * inten))
			a2 = math.max(0, baseA) * (0.20 + (0.08 * inten))
			if t < 0.04 then a1 = 0 end
			if t < 0.08 then a2 = 0 end
		end
		if ev._zsbtAfterimageFS1 then ev._zsbtAfterimageFS1:SetAlpha(a1) end
		if ev._zsbtAfterimageFS2 then ev._zsbtAfterimageFS2:SetAlpha(a2) end

	elseif fx == "Shatter" then
		if t < 0.10 then
			local p = t / 0.10
			scale = 0.40 + (p * (1.85 + (0.35 * inten)))
		elseif t < 0.22 then
			local p = (t - 0.10) / 0.12
			scale = (1.85 + (0.35 * inten)) - (p * (0.70 + (0.18 * inten)))
		elseif t < 0.62 then
			local p = (t - 0.22) / 0.40
			scale = 1.15 - (p * 0.12)
		else
			local p = (t - 0.62) / 0.38
			scale = 1.03 - (p * 0.28)
		end
		-- Lazy-create 4 shatter copies
		if not ev._zsbtShatterFS then
			ev._zsbtShatterFS = {}
			ev._zsbtShatterDir = {}
			local tr, tg, tb, ta = 1, 1, 1, 1
			if fs.GetTextColor then
				local ok, r, g, b, a = pcall(fs.GetTextColor, fs)
				if ok then tr, tg, tb, ta = r or 1, g or 1, b or 1, a or 1 end
			end
			for i = 1, 4 do
				local sfs = AcquireFontString(ev.parent)
				ev._zsbtShatterFS[i] = sfs
				local th = (math.pi * 2.0) * ((i - 1) / 4) + (math.random() * 0.7)
				ev._zsbtShatterDir[i] = th
				pcall(sfs.SetFont, sfs, ev.fontFace, (ev.effectiveFontSize or ev.fontSize or 18), ev.outlineFlag or "OUTLINE")
				pcall(sfs.SetText, sfs, (fs.GetText and fs:GetText()) or "")
				pcall(sfs.SetTextColor, sfs, tr, tg, tb, ta)
			end
		end
		local burst = math.min(1.0, t / 0.18)
		local dist = (18 + (42 * inten)) * burst
		local ghostAlpha = baseASecret and AE_EchoAlpha(ev, 0.18 + (0.06 * inten))
			or (math.max(0, baseA) * (0.18 + (0.06 * inten)))
		if ev._zsbtShatterFS and ev._zsbtShatterDir then
			for i = 1, #ev._zsbtShatterFS do
				local sfs = ev._zsbtShatterFS[i]
				if sfs then
					sfs._zsbtOffX = math.cos(ev._zsbtShatterDir[i] or 0) * dist
					sfs._zsbtOffY = math.sin(ev._zsbtShatterDir[i] or 0) * dist
					sfs:SetAlpha(ghostAlpha)
				end
			end
		end

	elseif fx == "Rumble" then
		local shake = 0
		if t < 0.14 then
			local p = t / 0.14
			scale = 0.25 + (p * (1.65 + (0.25 * inten)))
			shake = (1.0 - p) * (4 + (4 * inten))
		elseif t < 0.26 then
			local p = (t - 0.14) / 0.12
			scale = (1.65 + (0.25 * inten)) - (p * (0.55 + (0.12 * inten)))
			shake = (1.0 - p) * (3 + (3 * inten))
		elseif t < 0.36 then
			scale = 1.10
		elseif t < 0.48 then
			-- Second impact / thud
			local p = (t - 0.36) / 0.12
			scale = 1.10 + (math.sin(p * math.pi) * (0.22 + (0.10 * inten)))
			shake = math.sin(p * math.pi) * (3 + (4 * inten))
		elseif t < 0.70 then
			local p = (t - 0.48) / 0.22
			scale = 1.06 - (p * 0.08)
		else
			local p = (t - 0.70) / 0.30
			scale = 0.98 - (p * 0.22)
		end
		local theta = ev._zsbtRumbleTheta or 0
		dx = (math.sin(tWave * 48) * shake) + (math.cos(theta) * (shake * 0.25))
		dy = (math.cos(tWave * 44) * (shake * 0.55)) + (math.sin(theta) * (shake * 0.20))

	elseif fx == "Shockwave" then
		local pop
		if t < 0.12 then
			pop = t / 0.12
		elseif t < 0.30 then
			pop = 1.0 - ((t - 0.12) / 0.18)
		else
			pop = 0
		end
		local theta = ev._zsbtShockwaveTheta or 0
		local dist = (6 + (16 * inten)) * math.max(0, math.min(1, t / 0.55))
		dx = math.cos(theta) * dist
		dy = math.sin(theta) * dist
		scale = 1.0 + (pop * (0.55 + (0.30 * inten)))

	elseif fx == "Ignite" then
		dy = (10 + (26 * inten)) * (t ^ 0.75)
		local wave = math.sin((t * 10.0 + (ev.driftPhase or 0)) * math.pi) * (0.03 + (0.02 * inten))
		scale = 1.0 + wave

	elseif fx == "Chromatic" then
		if not ev._zsbtChromOrigTextColor and fs.GetTextColor then
			local r, g, b, a = fs:GetTextColor()
			ev._zsbtChromOrigTextColor = { r or 1, g or 1, b or 1, a or 1 }
		end
		if ev._zsbtChromOrigTextColor and fs.SetTextColor then
			local c = ev._zsbtChromOrigTextColor
			local ph = (ev._zsbtChromPhase or 0)
			local s = 0.5 + 0.5 * math.sin((tWave * 8.0) + ph)
			local amt = math.min(0.80, 0.20 + (0.18 * inten))
			local r2 = (0.75 * (1 - s)) + (0.20 * s)
			local g2 = (0.20 * (1 - s)) + (1.00 * s)
			local b2 = (1.00 * (1 - s)) + (1.00 * s)
			pcall(fs.SetTextColor, fs,
				(c[1] * (1 - amt)) + (r2 * amt),
				(c[2] * (1 - amt)) + (g2 * amt),
				(c[3] * (1 - amt)) + (b2 * amt),
				c[4] or 1)
		end
		scale = 1.0 + (0.06 * inten) * math.sin((tWave * 6.0) + (ev._zsbtChromPhase or 0))

	elseif fx == "Stomp" then
		local slamY = 0
		if t < 0.16 then
			local p = t / 0.16
			scale = 0.55 + (p * (0.95 + (0.35 * inten)))
			slamY = -(10 + (18 * inten)) * (1.0 - p)
		elseif t < 0.30 then
			local p = (t - 0.16) / 0.14
			scale = (1.50 + (0.35 * inten)) - (p * (0.45 + (0.15 * inten)))
			slamY = (4 + (6 * inten)) * p
		elseif t < 0.60 then
			local p = (t - 0.30) / 0.30
			scale = 1.10 - (p * 0.08)
		else
			local p = (t - 0.60) / 0.40
			scale = 1.02 - (p * 0.22)
		end
		dy = slamY
	end

	local scaledSize = math.max(8, math.floor((ev.effectiveFontSize or ev.fontSize or 18) * scale))
	if scaledSize ~= ev._lastFontSize then
		ev._lastFontSize = scaledSize
		pcall(fs.SetFont, fs, ev.fontFace, scaledSize, ev.outlineFlag or "OUTLINE")
	end
	return dx, dy
end

local function AE_AnchorOriginX(ev)
	local ap = ev.anchorPoint
	if ap == "BOTTOM" or ap == "TOP" then
		return (ev.scrollWidth or ev.areaW or 0) / 2
	elseif ap == "BOTTOMRIGHT" or ap == "TOPRIGHT" then
		return (ev.scrollWidth or ev.areaW or 0)
	end
	return 0
end

-- Secret aura-visibility fold (name:-rule blacklist on secret aura names):
-- meta.auraVisibility carries a secret boolean produced by
-- Core:SecretAuraVisibility through native collation APIs. Lua can't branch
-- on it, so EvaluateColorValueFromBoolean selects alpha-vs-0 inside C code
-- and the FontString renders at 0. Icon FSs inherit the folded alpha from
-- their ev.fs:GetAlpha() copies, so callers place this BEFORE those copies.
local _AE_SelectVisibilityAlpha = (C_CurveUtil and C_CurveUtil.EvaluateColorValueFromBoolean) or nil
local function AE_FoldVisibilityAlpha(fs, meta)
	local vis = meta and meta.auraVisibility
	if not vis or vis.visible == nil then return end
	if not _AE_SelectVisibilityAlpha then return end
	if not fs or not fs.GetAlpha or not fs.SetAlpha then return end
	local okA, curA = pcall(fs.GetAlpha, fs)
	if not okA or curA == nil then return end
	local okS, selA = pcall(_AE_SelectVisibilityAlpha, vis.visible, curA, 0)
	if okS and selA ~= nil then
		pcall(fs.SetAlpha, fs, selA)
		if not meta._visFoldLogged then
			-- Diagnostic (one per event): which meta carried the secret fold.
			meta._visFoldLogged = true
			local Core = ZSBT and ZSBT.Core
			local ring = Core and Core._auraVisLog
			if type(ring) == "table" then
				local sid = meta.spellId
				local sidT = (type(sid) == "number")
					and ((ZSBT.IsSafeNumber and ZSBT.IsSafeNumber(sid)) and tostring(sid) or "<sec>")
					or tostring(sid)
				ring[#ring + 1] = string.format("%.2f FOLD kind=%s cat=%s crit=%s sid=%s",
					(GetTime and GetTime() or 0) % 100000,
					tostring(meta.kind), tostring(meta.category),
					tostring(meta.isCrit), sidT)
				if #ring > 120 then table.remove(ring, 1) end
			end
		end
	end
end

local function AE_UpdateEvent(ev, dt)
	if not ev then return true end
	local tNow = AE_Now()
	if ev.startAt and tNow < ev.startAt then
		-- reference-like behavior: queued events should not be visible until they start.
		-- Without this, repeated tests create a cluttered pile at the spawn anchor.
		if ev.fs then ev.fs:SetAlpha(0) end
		if ev._zsbtAfterimageFS1 then ev._zsbtAfterimageFS1:SetAlpha(0) end
		if ev._zsbtAfterimageFS2 then ev._zsbtAfterimageFS2:SetAlpha(0) end
		if ev._zsbtShatterFS then
			for i = 1, #ev._zsbtShatterFS do
				local sfs = ev._zsbtShatterFS[i]
				if sfs then sfs:SetAlpha(0) end
			end
		end
		if ev._zsbtFlipFS then
			for i = 1, #ev._zsbtFlipFS do
				local sfs = ev._zsbtFlipFS[i]
				if sfs then sfs:SetAlpha(0) end
			end
		end
		if ev.iconFS then ev.iconFS:SetAlpha(0) end
		if ev.iconTex then ev.iconTex:SetAlpha(0) end
		AE_ReleaseSparkle(ev)
	AE_ReleaseCrack(ev)
		return false
	end

	-- reference throttles updates to ~66Hz using ANIMATION_DELAY.
	ev.timeSinceLastUpdate = (ev.timeSinceLastUpdate or 0) + dt
	if ev.timeSinceLastUpdate < AE_ANIMATION_DELAY then
		return false
	end
	local step = ev.timeSinceLastUpdate
	ev.timeSinceLastUpdate = 0

	if ev.elapsedTime ~= nil then
		ev.elapsedTime = ev.elapsedTime + step
	else
		ev.elapsed = (ev.elapsed or 0) + step
	end

	local progress
	if ev.scrollTime and ev.scrollTime > 0 and ev.elapsedTime ~= nil then
		progress = ev.elapsedTime / ev.scrollTime
	elseif ev.duration and ev.duration > 0 then
		progress = (ev.elapsed or 0) / ev.duration
	else
		progress = 1
	end
	if progress >= 1.0 then
		return true
	end

	local xOff2, yOff2 = 0, 0
	local alpha = ev.fontAlpha or 1.0
	local styleId = ev.styleId
	local laneOff = ev.slotOffset or 0

	if styleId == "Pow" then
		-- reference Pow: uses SetTextHeight during fade-in and restores font once.
		if ev.animationHandler then
			ev.animationHandler(ev, progress)
		end
		xOff2 = (ev.positionX or 0) - AE_AnchorOriginX(ev)
		yOff2 = ev.positionY or 0
		local maxX = ev.scrollWidth or ev.areaW or 0
		if type(xOff2) == "number" then
			if xOff2 > maxX then xOff2 = maxX elseif xOff2 < -maxX then xOff2 = -maxX end
		end
		-- No Y clamp: the re-stack may legitimately push a deep crit stack
		-- past the frame edges (reference does the same). Clamping Y here
		-- collapses every overflowed event onto the same edge line —
		-- recreating the overlap the stack exists to prevent.
		local fadePercent = ev.fadePercent or AE_DEFAULT_FADE_PERCENT
		if progress >= fadePercent then
			ev.alpha = (1 - progress) / (1 - fadePercent)
		else
			ev.alpha = 1
		end
		ev.fs:SetAlpha(math.max(0, (ev.masterAlpha or (ev.fontAlpha or 1)) * (ev.alpha or 1)))

	elseif styleId == "Slam" then
		-- Slam: quick overshoot + short shake + faster fade.
		local t = progress
		local scale = 1.0
		local shake = 0
		if t < 0.14 then
			local p = t / 0.14
			scale = 0.20 + (p * 1.70)
			shake = (1.0 - p) * 5
		elseif t < 0.26 then
			local p = (t - 0.14) / 0.12
			scale = 1.70 - (p * 0.55)
			shake = (1.0 - p) * 3
		elseif t < 0.62 then
			local p = (t - 0.26) / 0.36
			scale = 1.15 - (p * 0.10)
		else
			local p = (t - 0.62) / 0.38
			scale = 1.05 - (p * 0.35)
		end
		local tWave = (ev.elapsedTime ~= nil) and ev.elapsedTime or (ev.elapsed or 0)
		xOff2 = ((ev.positionX or 0) - AE_AnchorOriginX(ev)) + (math.sin(tWave * 55) * shake)
		yOff2 = (ev.positionY or 0) + (math.cos(tWave * 48) * (shake * 0.65))
		local scaledSize = math.max(8, math.floor((ev.effectiveFontSize or ev.fontSize or 18) * scale))
		if scaledSize ~= ev._lastFontSize then
			ev._lastFontSize = scaledSize
			pcall(ev.fs.SetFont, ev.fs, ev.fontFace, scaledSize, ev.outlineFlag or "OUTLINE")
		end
		alpha = ev.fontAlpha or 1.0
		if t > 0.55 then
			alpha = (ev.fontAlpha or 1.0) * (1.0 - ((t - 0.55) / 0.45))
		end
		ev.fs:SetAlpha(math.max(0, alpha))

	elseif styleId == "ScreenPunch" then
		local t = progress
		local inten = (ev.meta and tonumber(ev.meta.critFxIntensity)) or 1.0
		if inten < 0 then inten = 0 end
		if inten > 3.0 then inten = 3.0 end
		local scale = 1.0
		local jolt = 0
		if t < 0.10 then
			local p = t / 0.10
			scale = 0.55 + (p * (1.60 + (0.25 * inten)))
			jolt = (1.0 - p) * (3 + (3 * inten))
		elseif t < 0.22 then
			local p = (t - 0.10) / 0.12
			scale = (1.60 + (0.25 * inten)) - (p * (0.55 + (0.10 * inten)))
			jolt = (1.0 - p) * (2 + (2 * inten))
		elseif t < 0.60 then
			local p = (t - 0.22) / 0.38
			scale = 1.05 - (p * 0.08)
		else
			local p = (t - 0.60) / 0.40
			scale = 0.97 - (p * 0.20)
		end
		local tWave = (ev.elapsedTime ~= nil) and ev.elapsedTime or (ev.elapsed or 0)
		local theta = ev._zsbtPunchTheta or 0
		xOff2 = ((ev.positionX or 0) - AE_AnchorOriginX(ev)) + (math.cos(theta) * jolt) + (math.sin(tWave * 65) * (jolt * 0.35))
		yOff2 = (ev.positionY or 0) + (math.sin(theta) * jolt) + (math.cos(tWave * 58) * (jolt * 0.25))
		local scaledSize = math.max(8, math.floor((ev.effectiveFontSize or ev.fontSize or 18) * scale))
		if scaledSize ~= ev._lastFontSize then
			ev._lastFontSize = scaledSize
			pcall(ev.fs.SetFont, ev.fs, ev.fontFace, scaledSize, ev.outlineFlag or "OUTLINE")
		end
		alpha = ev.fontAlpha or 1.0
		if t > 0.55 then
			alpha = (ev.fontAlpha or 1.0) * (1.0 - ((t - 0.55) / 0.45))
		end
		ev.fs:SetAlpha(math.max(0, alpha))

	elseif styleId == "Afterimage" then
		local t = progress
		local inten = (ev.meta and tonumber(ev.meta.critFxIntensity)) or 1.0
		if inten < 0 then inten = 0 end
		if inten > 3.0 then inten = 3.0 end
		xOff2 = (ev.positionX or 0) - AE_AnchorOriginX(ev)
		yOff2 = ev.positionY or 0
		local wave = math.sin(((ev.elapsedTime ~= nil) and ev.elapsedTime or (ev.elapsed or 0)) * 8.0) * (0.02 + (0.02 * inten))
		local scale = 1.0 + wave
		local scaledSize = math.max(8, math.floor((ev.effectiveFontSize or ev.fontSize or 18) * scale))
		if scaledSize ~= ev._lastFontSize then
			ev._lastFontSize = scaledSize
			pcall(ev.fs.SetFont, ev.fs, ev.fontFace, scaledSize, ev.outlineFlag or "OUTLINE")
		end
		alpha = ev.fontAlpha or 1.0
		if t > 0.55 then
			alpha = (ev.fontAlpha or 1.0) * (1.0 - ((t - 0.55) / 0.45))
		end
		ev.fs:SetAlpha(math.max(0, alpha))

		-- Lazy-create two afterimage echoes (reusing fontStringPool)
		if not ev._zsbtAfterimageFS1 then
			local tr, tg, tb, ta = 1, 1, 1, 1
			if ev.fs and ev.fs.GetTextColor then
				local ok, r, g, b, a = pcall(ev.fs.GetTextColor, ev.fs)
				if ok then tr, tg, tb, ta = r or 1, g or 1, b or 1, a or 1 end
			end
			ev._zsbtAfterimageFS1 = AcquireFontString(ev.parent)
			pcall(ev._zsbtAfterimageFS1.SetFont, ev._zsbtAfterimageFS1, ev.fontFace, (ev.effectiveFontSize or ev.fontSize or 18), ev.outlineFlag or "OUTLINE")
			pcall(ev._zsbtAfterimageFS1.SetText, ev._zsbtAfterimageFS1, (ev.fs and ev.fs.GetText and ev.fs:GetText()) or "")
			pcall(ev._zsbtAfterimageFS1.SetTextColor, ev._zsbtAfterimageFS1, tr, tg, tb, ta)
		end
		if not ev._zsbtAfterimageFS2 then
			local tr, tg, tb, ta = 1, 1, 1, 1
			if ev.fs and ev.fs.GetTextColor then
				local ok, r, g, b, a = pcall(ev.fs.GetTextColor, ev.fs)
				if ok then tr, tg, tb, ta = r or 1, g or 1, b or 1, a or 1 end
			end
			ev._zsbtAfterimageFS2 = AcquireFontString(ev.parent)
			pcall(ev._zsbtAfterimageFS2.SetFont, ev._zsbtAfterimageFS2, ev.fontFace, (ev.effectiveFontSize or ev.fontSize or 18), ev.outlineFlag or "OUTLINE")
			pcall(ev._zsbtAfterimageFS2.SetText, ev._zsbtAfterimageFS2, (ev.fs and ev.fs.GetText and ev.fs:GetText()) or "")
			pcall(ev._zsbtAfterimageFS2.SetTextColor, ev._zsbtAfterimageFS2, tr, tg, tb, ta)
		end
		local a1 = math.max(0, alpha) * (0.35 + (0.10 * inten))
		local a2 = math.max(0, alpha) * (0.20 + (0.08 * inten))
		if t < 0.04 then a1 = 0 end
		if t < 0.08 then a2 = 0 end
		if ev._zsbtAfterimageFS1 then ev._zsbtAfterimageFS1:SetAlpha(a1) end
		if ev._zsbtAfterimageFS2 then ev._zsbtAfterimageFS2:SetAlpha(a2) end

	elseif styleId == "Shatter" then
		local t = progress
		local inten = (ev.meta and tonumber(ev.meta.critFxIntensity)) or 1.0
		if inten < 0 then inten = 0 end
		if inten > 3.0 then inten = 3.0 end
		xOff2 = (ev.positionX or 0) - AE_AnchorOriginX(ev)
		yOff2 = ev.positionY or 0
		local scale = 1.0
		if t < 0.10 then
			local p = t / 0.10
			scale = 0.40 + (p * (1.85 + (0.35 * inten)))
		elseif t < 0.22 then
			local p = (t - 0.10) / 0.12
			scale = (1.85 + (0.35 * inten)) - (p * (0.70 + (0.18 * inten)))
		elseif t < 0.62 then
			local p = (t - 0.22) / 0.40
			scale = 1.15 - (p * 0.12)
		else
			local p = (t - 0.62) / 0.38
			scale = 1.03 - (p * 0.28)
		end
		local scaledSize = math.max(8, math.floor((ev.effectiveFontSize or ev.fontSize or 18) * scale))
		if scaledSize ~= ev._lastFontSize then
			ev._lastFontSize = scaledSize
			pcall(ev.fs.SetFont, ev.fs, ev.fontFace, scaledSize, ev.outlineFlag or "OUTLINE")
		end
		alpha = ev.fontAlpha or 1.0
		if t > 0.55 then
			alpha = (ev.fontAlpha or 1.0) * (1.0 - ((t - 0.55) / 0.45))
		end
		ev.fs:SetAlpha(math.max(0, alpha))

		-- Lazy-create 4 shatter copies
		if not ev._zsbtShatterFS then
			ev._zsbtShatterFS = {}
			ev._zsbtShatterDir = {}
			local tr, tg, tb, ta = 1, 1, 1, 1
			if ev.fs and ev.fs.GetTextColor then
				local ok, r, g, b, a = pcall(ev.fs.GetTextColor, ev.fs)
				if ok then tr, tg, tb, ta = r or 1, g or 1, b or 1, a or 1 end
			end
			for i = 1, 4 do
				local sfs = AcquireFontString(ev.parent)
				ev._zsbtShatterFS[i] = sfs
				local th = (math.pi * 2.0) * ((i - 1) / 4) + (math.random() * 0.7)
				ev._zsbtShatterDir[i] = th
				pcall(sfs.SetFont, sfs, ev.fontFace, (ev.effectiveFontSize or ev.fontSize or 18), ev.outlineFlag or "OUTLINE")
				pcall(sfs.SetText, sfs, (ev.fs and ev.fs.GetText and ev.fs:GetText()) or "")
				pcall(sfs.SetTextColor, sfs, tr, tg, tb, ta)
			end
		end
		local burst = math.min(1.0, t / 0.18)
		local dist = (18 + (42 * inten)) * burst
		local ghostAlpha = math.max(0, alpha) * (0.18 + (0.06 * inten))
		if t > 0.55 then
			ghostAlpha = ghostAlpha * (1.0 - ((t - 0.55) / 0.45))
		end
		if ev._zsbtShatterFS and ev._zsbtShatterDir then
			for i = 1, #ev._zsbtShatterFS do
				local sfs = ev._zsbtShatterFS[i]
				if sfs then
					sfs._zsbtOffX = math.cos(ev._zsbtShatterDir[i] or 0) * dist
					sfs._zsbtOffY = math.sin(ev._zsbtShatterDir[i] or 0) * dist
					sfs:SetAlpha(ghostAlpha)
				end
			end
		end

	elseif styleId == "Rumble" then
		local t = progress
		local inten = (ev.meta and tonumber(ev.meta.critFxIntensity)) or 1.0
		if inten < 0 then inten = 0 end
		if inten > 3.0 then inten = 3.0 end
		local scale = 1.0
		local shake = 0
		if t < 0.14 then
			local p = t / 0.14
			scale = 0.25 + (p * (1.65 + (0.25 * inten)))
			shake = (1.0 - p) * (4 + (4 * inten))
		elseif t < 0.26 then
			local p = (t - 0.14) / 0.12
			scale = (1.65 + (0.25 * inten)) - (p * (0.55 + (0.12 * inten)))
			shake = (1.0 - p) * (3 + (3 * inten))
		elseif t < 0.36 then
			scale = 1.10
		elseif t < 0.48 then
			-- Second impact / thud
			local p = (t - 0.36) / 0.12
			scale = 1.10 + (math.sin(p * math.pi) * (0.22 + (0.10 * inten)))
			shake = math.sin(p * math.pi) * (3 + (4 * inten))
		elseif t < 0.70 then
			local p = (t - 0.48) / 0.22
			scale = 1.06 - (p * 0.08)
		else
			local p = (t - 0.70) / 0.30
			scale = 0.98 - (p * 0.22)
		end
		local tWave = (ev.elapsedTime ~= nil) and ev.elapsedTime or (ev.elapsed or 0)
		local theta = ev._zsbtRumbleTheta or 0
		xOff2 = ((ev.positionX or 0) - AE_AnchorOriginX(ev)) + (math.sin(tWave * 48) * shake) + (math.cos(theta) * (shake * 0.25))
		yOff2 = (ev.positionY or 0) + (math.cos(tWave * 44) * (shake * 0.55)) + (math.sin(theta) * (shake * 0.20))
		local scaledSize = math.max(8, math.floor((ev.effectiveFontSize or ev.fontSize or 18) * scale))
		if scaledSize ~= ev._lastFontSize then
			ev._lastFontSize = scaledSize
			pcall(ev.fs.SetFont, ev.fs, ev.fontFace, scaledSize, ev.outlineFlag or "OUTLINE")
		end
		alpha = ev.fontAlpha or 1.0
		if t > 0.55 then
			alpha = (ev.fontAlpha or 1.0) * (1.0 - ((t - 0.55) / 0.45))
		end
		ev.fs:SetAlpha(math.max(0, alpha))

	elseif styleId == "Shockwave" then
		local t = progress
		local inten = (ev.meta and tonumber(ev.meta.critFxIntensity)) or 1.0
		if inten < 0 then inten = 0 end
		if inten > 3.0 then inten = 3.0 end
		local theta = ev._zsbtShockwaveTheta or 0
		local pop
		if t < 0.12 then
			pop = t / 0.12
		elseif t < 0.30 then
			pop = 1.0 - ((t - 0.12) / 0.18)
		else
			pop = 0
		end
		local dist = (6 + (16 * inten)) * math.max(0, math.min(1, t / 0.55))
		xOff2 = ((ev.positionX or 0) - AE_AnchorOriginX(ev)) + (math.cos(theta) * dist)
		yOff2 = (ev.positionY or 0) + (math.sin(theta) * dist)
		local scale = 1.0 + (pop * (0.55 + (0.30 * inten)))
		local scaledSize = math.max(8, math.floor((ev.effectiveFontSize or ev.fontSize or 18) * scale))
		if scaledSize ~= ev._lastFontSize then
			ev._lastFontSize = scaledSize
			pcall(ev.fs.SetFont, ev.fs, ev.fontFace, scaledSize, ev.outlineFlag or "OUTLINE")
		end
		alpha = ev.fontAlpha or 1.0
		if t > 0.60 then
			alpha = (ev.fontAlpha or 1.0) * (1.0 - ((t - 0.60) / 0.40))
		end
		ev.fs:SetAlpha(math.max(0, alpha))

	elseif styleId == "Ignite" then
		local t = progress
		local inten = (ev.meta and tonumber(ev.meta.critFxIntensity)) or 1.0
		if inten < 0 then inten = 0 end
		if inten > 3.0 then inten = 3.0 end
		xOff2 = (ev.positionX or 0) - AE_AnchorOriginX(ev)
		yOff2 = (ev.positionY or 0) + ((10 + (26 * inten)) * (t ^ 0.75))
		local wave = math.sin((t * 10.0 + (ev.driftPhase or 0)) * math.pi) * (0.03 + (0.02 * inten))
		local scale = 1.0 + wave
		local scaledSize = math.max(8, math.floor((ev.effectiveFontSize or ev.fontSize or 18) * scale))
		if scaledSize ~= ev._lastFontSize then
			ev._lastFontSize = scaledSize
			pcall(ev.fs.SetFont, ev.fs, ev.fontFace, scaledSize, ev.outlineFlag or "OUTLINE")
		end
		alpha = ev.fontAlpha or 1.0
		if t > 0.45 then
			alpha = (ev.fontAlpha or 1.0) * (1.0 - ((t - 0.45) / 0.55))
		end
		ev.fs:SetAlpha(math.max(0, alpha))

	elseif styleId == "Chromatic" then
		local t = progress
		local inten = (ev.meta and tonumber(ev.meta.critFxIntensity)) or 1.0
		if inten < 0 then inten = 0 end
		if inten > 3.0 then inten = 3.0 end
		xOff2 = (ev.positionX or 0) - AE_AnchorOriginX(ev)
		yOff2 = ev.positionY or 0
		local tWave = (ev.elapsedTime ~= nil) and ev.elapsedTime or (ev.elapsed or 0)
		if not ev._zsbtChromOrigTextColor and ev.fs and ev.fs.GetTextColor then
			local r, g, b, a = ev.fs:GetTextColor()
			ev._zsbtChromOrigTextColor = { r or 1, g or 1, b or 1, a or 1 }
		end
		if ev._zsbtChromOrigTextColor and ev.fs and ev.fs.SetTextColor then
			local c = ev._zsbtChromOrigTextColor
			local ph = (ev._zsbtChromPhase or 0)
			local s = 0.5 + 0.5 * math.sin((tWave * 8.0) + ph)
			local amt = math.min(0.80, 0.20 + (0.18 * inten))
			local r2 = (0.75 * (1 - s)) + (0.20 * s)
			local g2 = (0.20 * (1 - s)) + (1.00 * s)
			local b2 = (1.00 * (1 - s)) + (1.00 * s)
			pcall(ev.fs.SetTextColor, ev.fs,
				(c[1] * (1 - amt)) + (r2 * amt),
				(c[2] * (1 - amt)) + (g2 * amt),
				(c[3] * (1 - amt)) + (b2 * amt),
				c[4] or 1)
		end
		local scale = 1.0 + (0.06 * inten) * math.sin((tWave * 6.0) + (ev._zsbtChromPhase or 0))
		local scaledSize = math.max(8, math.floor((ev.effectiveFontSize or ev.fontSize or 18) * scale))
		if scaledSize ~= ev._lastFontSize then
			ev._lastFontSize = scaledSize
			pcall(ev.fs.SetFont, ev.fs, ev.fontFace, scaledSize, ev.outlineFlag or "OUTLINE")
		end
		alpha = ev.fontAlpha or 1.0
		if t > 0.55 then
			alpha = (ev.fontAlpha or 1.0) * (1.0 - ((t - 0.55) / 0.45))
		end
		ev.fs:SetAlpha(math.max(0, alpha))

	elseif styleId == "Stomp" then
		local t = progress
		local inten = (ev.meta and tonumber(ev.meta.critFxIntensity)) or 1.0
		if inten < 0 then inten = 0 end
		if inten > 3.0 then inten = 3.0 end
		local slamY = 0
		local scale = 1.0
		if t < 0.16 then
			local p = t / 0.16
			scale = 0.55 + (p * (0.95 + (0.35 * inten)))
			slamY = -(10 + (18 * inten)) * (1.0 - p)
		elseif t < 0.30 then
			local p = (t - 0.16) / 0.14
			scale = (1.50 + (0.35 * inten)) - (p * (0.45 + (0.15 * inten)))
			slamY = (4 + (6 * inten)) * p
		elseif t < 0.60 then
			local p = (t - 0.30) / 0.30
			scale = 1.10 - (p * 0.08)
		else
			local p = (t - 0.60) / 0.40
			scale = 1.02 - (p * 0.22)
		end
		xOff2 = (ev.positionX or 0) - AE_AnchorOriginX(ev)
		yOff2 = (ev.positionY or 0) + slamY
		local scaledSize = math.max(8, math.floor((ev.effectiveFontSize or ev.fontSize or 18) * scale))
		if scaledSize ~= ev._lastFontSize then
			ev._lastFontSize = scaledSize
			pcall(ev.fs.SetFont, ev.fs, ev.fontFace, scaledSize, ev.outlineFlag or "OUTLINE")
		end
		alpha = ev.fontAlpha or 1.0
		if t > 0.55 then
			alpha = (ev.fontAlpha or 1.0) * (1.0 - ((t - 0.55) / 0.45))
		end
		ev.fs:SetAlpha(math.max(0, alpha))

	elseif styleId == "Flip" then
		-- Letter-cascade: the base string stays hidden; N letter fontstrings
		-- drop in and tumble upright left-to-right on a stagger, hold, then
		-- fade out together.
		local t = progress
		local inten = (ev.meta and tonumber(ev.meta.critFxIntensity)) or 1.0
		if inten < 0 then inten = 0 end
		if inten > 3.0 then inten = 3.0 end
		xOff2 = (ev.positionX or 0) - AE_AnchorOriginX(ev)
		yOff2 = ev.positionY or 0
		if not ev._zsbtFlipFS then
			ev._zsbtFlipFS = {}
			ev._zsbtFlipW = {}
			local evText = ev.text
			local raw = (type(evText) == "string"
				and (not ZSBT.IsSafeString or ZSBT.IsSafeString(evText)) and evText) or ""
			raw = raw:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|[rR]", "")
			local tr, tg, tb, ta = 1, 1, 1, 1
			if ev.fs and ev.fs.GetTextColor then
				local ok, r, g, b, a = pcall(ev.fs.GetTextColor, ev.fs)
				if ok then tr, tg, tb, ta = r or 1, g or 1, b or 1, a or 1 end
			end
			local sz = (ev.effectiveFontSize or ev.fontSize or 18)
			local totalW = 0
			for ch in raw:gmatch("[%z\1-\127\194-\244][\128-\191]*") do
				local sfs = AcquireFontString(ev.parent)
				pcall(sfs.SetFont, sfs, ev.fontFace, sz, ev.outlineFlag or "OUTLINE")
				pcall(sfs.SetText, sfs, ch)
				pcall(sfs.SetTextColor, sfs, tr, tg, tb, ta)
				sfs:SetAlpha(0)
				local okW, w = pcall(function() return sfs.GetStringWidth and sfs:GetStringWidth() end)
				w = (okW and type(w) == "number" and (not ZSBT.IsSafeNumber or ZSBT.IsSafeNumber(w)))
					and w or (sz * 0.6)
				ev._zsbtFlipFS[#ev._zsbtFlipFS + 1] = sfs
				ev._zsbtFlipW[#ev._zsbtFlipW + 1] = w
				totalW = totalW + w
			end
			ev._zsbtFlipCX = {}
			local acc = -totalW / 2
			for i = 1, #ev._zsbtFlipW do
				local w = ev._zsbtFlipW[i]
				acc = acc + (w / 2)
				ev._zsbtFlipCX[i] = acc
				acc = acc + (w / 2)
			end
			ev._zsbtFlipTotalW = totalW
		end
		local n = #ev._zsbtFlipFS
		if n == 0 or n > 32 then
			-- Degenerate or oversized text: fall back to showing the base
			-- string with a plain late fade (keeps the string pool sane).
			ev.fs:SetAlpha(math.max(0, (ev.fontAlpha or 1) * (1 - math.max(0,
				(t - (ev.fadePercent or 0.8)) / math.max(0.001, 1 - (ev.fadePercent or 0.8))))))
		else
			ev.fs:SetAlpha(0)
			local stagger = ev._zsbtFlipStagger or 0.075
			local flipDur = ev._zsbtFlipDur or 0.42
			local dropPx = (ev.effectiveFontSize or ev.fontSize or 18) * (0.9 + (0.5 * inten))
			local startRot = math.rad(70 + (40 * inten))
			local fadeIn = ev.fadePercent or 0.8
			local endAlpha = 1
			if t > fadeIn then
				endAlpha = math.max(0, 1 - ((t - fadeIn) / math.max(0.001, 1 - fadeIn)))
			end
			for i = 1, n do
				local sfs = ev._zsbtFlipFS[i]
				if sfs then
					local lt = (ev.elapsedTime or 0) - ((i - 1) * stagger)
					if lt <= 0 then
						sfs:SetAlpha(0)
						sfs._zsbtOffY = dropPx
					elseif lt < flipDur then
						local p = lt / flipDur
						local e = 1 - ((1 - p) * (1 - p) * (1 - p))
						local dip = math.sin(p * math.pi) * (dropPx * 0.18) * (1 - e)
						sfs._zsbtOffY = (dropPx * (1 - e)) - dip
						if sfs.SetRotation then pcall(sfs.SetRotation, sfs, startRot * (1 - e)) end
						sfs:SetAlpha(math.min(1, lt / (flipDur * 0.4)) * endAlpha)
					else
						sfs._zsbtOffY = 0
						if sfs.SetRotation then pcall(sfs.SetRotation, sfs, 0) end
						sfs:SetAlpha(endAlpha)
					end
				end
			end
		end

	elseif styleId == "SlideLeft" then
		-- Slides in from the frame's left edge to center with a cubic
		-- ease-out; holds centered, then fades at the tail.
		local t = progress
		local inten = (ev.meta and tonumber(ev.meta.critFxIntensity)) or 1.0
		if inten < 0 then inten = 0 end
		if inten > 3.0 then inten = 3.0 end
		local intro = ev._zsbtSlideIntro or 0.20
		local w = ev.scrollWidth or ev.areaW or 0
		local startX = -(w * (0.55 + (0.15 * inten)))
		local dx = 0
		if t < intro then
			local p = t / intro
			local e = 1 - ((1 - p) * (1 - p) * (1 - p))
			dx = startX * (1 - e)
		end
		xOff2 = ((ev.positionX or 0) - AE_AnchorOriginX(ev)) + dx
		yOff2 = ev.positionY or 0
		local fadeStart = ev.fadePercent or 0.85
		if t > fadeStart then
			alpha = alpha * (1.0 - ((t - fadeStart) / math.max(0.001, 1.0 - fadeStart)))
		end
		ev.fs:SetAlpha(math.max(0, alpha))

	elseif styleId == "DropSlam" then
		-- Drops oversized from well above with cubic acceleration, slams
		-- into a hard squash at impact, then rebounds through a damped
		-- bounce to 1x.
		local t = progress
		local inten = (ev.meta and tonumber(ev.meta.critFxIntensity)) or 1.0
		if inten < 0 then inten = 0 end
		if inten > 3.0 then inten = 3.0 end
		local dropEnd = ev._zsbtSlamDropEnd or 0.15
		local settleEnd = ev._zsbtSlamSettleEnd or 0.24
		local h = ev.scrollHeight or ev.areaH or 0
		local dropH = h * (1.10 + (0.50 * inten))
		local baseSize = ev.effectiveFontSize or ev.fontSize or 18
		local bigScale = 2.6 + (0.5 * inten)
		local scale, dy = 1.0, 0
		if t < dropEnd then
			local p = t / dropEnd
			local e = p * p * p
			dy = dropH * (1 - e)
			scale = bigScale - ((bigScale - 1.0) * (e * 0.70))
		elseif t < settleEnd then
			local p = (t - dropEnd) / math.max(0.001, settleEnd - dropEnd)
			-- Damped squash-and-rebound: compressed at impact, springs
			-- through a stretch and settles at 1x — with a matching jolt
			-- so the text visibly presses into place.
			local wob = math.cos(p * math.pi * 2.0)
			scale = 1.0 - (0.28 * (1 - p) * wob)
			dy = -(3 + (2 * inten)) * (1 - p) * wob
		end
		xOff2 = (ev.positionX or 0) - AE_AnchorOriginX(ev)
		yOff2 = (ev.positionY or 0) + dy
		local scaledSize = math.max(8, math.floor((baseSize * scale) + 0.5))
		if scaledSize ~= ev._lastFontSize then
			ev._lastFontSize = scaledSize
			pcall(ev.fs.SetFont, ev.fs, ev.fontFace, scaledSize, ev.outlineFlag or "OUTLINE")
		end
		local fadeStart = ev.fadePercent or 0.85
		if t > fadeStart then
			alpha = alpha * (1.0 - ((t - fadeStart) / math.max(0.001, 1.0 - fadeStart)))
		end
		ev.fs:SetAlpha(math.max(0, alpha))

	elseif styleId == "Static" then
		-- reference-like static: no movement, late fade only. Placement happens via lane.
		xOff2, yOff2 = 0, 0
		local fadeStart = 0.80
		if progress >= fadeStart then
			alpha = alpha * (1.0 - ((progress - fadeStart) / (1.0 - fadeStart)))
		end
		ev.fs:SetAlpha(math.max(0, alpha))

	elseif styleId == "Parabola" then
		-- reference exact parabola uses animationHandler set during init.
		if ev.animationHandler then
			ev.animationHandler(ev, progress)
			xOff2 = (ev.positionX or 0) - AE_AnchorOriginX(ev)
			yOff2 = ev.positionY or 0
		end
		local fadeInTime = 0.80
		local fadeInPercent = 0
		if ev.scrollTime and ev.scrollTime > 0 and fadeInTime > 0 then
			fadeInPercent = fadeInTime / ev.scrollTime
			if fadeInPercent > 0.90 then fadeInPercent = 0.90 end
		end
		local fadePercent = ev.fadePercent or AE_DEFAULT_FADE_PERCENT
		if fadeInPercent > 0 and progress <= fadeInPercent then
			ev.alpha = progress / fadeInPercent
		elseif progress >= fadePercent then
			ev.alpha = (1 - progress) / (1 - fadePercent)
		else
			ev.alpha = 1
		end
		ev.fs:SetAlpha(math.max(0, (ev.fontAlpha or 1) * (ev.alpha or 1)))

	elseif styleId == "Fireworks" then
		-- Fireworks (2B): keep the burst feel, but avoid identical spawn points.
		local t = progress
		local v = ev.fwSpeed or 1.0
		local g = 1.25
		local travel = t * v
		local gravity = (t * t) * g
		local axis = travel - (0.55 * gravity)
		local side = math.sin(ev.fwTheta or 0) * travel
		local perp = (travel * 0.90) * (ev.fwPerp or 0)

		local origin = ev.fwOrigin or "Bottom"
		local baseX = ev.fwBaseX or 0
		local baseY = ev.fwBaseY or 0
		if origin == "Bottom" then
			yOff2 = (ev.areaH * 0.80) * axis
			xOff2 = baseX + (ev.areaW * 0.55) * side
			xOff2 = xOff2 + (ev.areaW * 0.14) * perp
			yOff2 = yOff2 + baseY
		elseif origin == "Top" then
			yOff2 = -(ev.areaH * 0.80) * axis
			xOff2 = baseX + (ev.areaW * 0.55) * side
			xOff2 = xOff2 + (ev.areaW * 0.14) * perp
			yOff2 = yOff2 + baseY
		elseif origin == "Left" then
			xOff2 = (ev.areaW * 0.80) * axis
			yOff2 = baseY + (ev.areaH * 0.45) * side
			yOff2 = yOff2 + (ev.areaH * 0.14) * perp
			xOff2 = xOff2 + baseX
		elseif origin == "Right" then
			xOff2 = -(ev.areaW * 0.80) * axis
			yOff2 = baseY + (ev.areaH * 0.45) * side
			yOff2 = yOff2 + (ev.areaH * 0.14) * perp
			xOff2 = xOff2 + baseX
		end

		local margin = math.max(6, math.floor((ev.fontSize or 18) * 0.6))
		local maxX = (ev.areaW / 2) - margin
		local maxY = (ev.areaH / 2) - margin
		if xOff2 > maxX then xOff2 = maxX elseif xOff2 < -maxX then xOff2 = -maxX end
		if yOff2 > maxY then yOff2 = maxY elseif yOff2 < -maxY then yOff2 = -maxY end
		if progress < 0.08 then
			alpha = alpha * (progress / 0.08)
		elseif progress > 0.20 then
			alpha = alpha * (1.0 - ((progress - 0.20) / 0.80))
		end
		ev.fs:SetAlpha(math.max(0, alpha))

	elseif styleId == "Waterfall" then
		local eased = progress * (2.0 - progress)
		-- Reference-style positive offset (height above the bottom edge):
		-- Up climbs 0→95%, Down descends 100%→5%. The TOP-anchor conversion
		-- in placement applies the actual downward sign — baking dirMult in
		-- here double-flips it and spawns the text below the frame.
		local wsh = ev.scrollHeight or ev.areaH
		if ev.dirMult > 0 then
			yOff2 = wsh * 0.95 * eased
		else
			yOff2 = wsh * (1.0 - 0.95 * eased)
		end

		local amp = ev.areaW * 0.06
		local w1 = 2.8
		local w2 = 6.5
		local turb = 0
		local style = ev.waterfallStyle or "Smooth"
		if style == "Wavy" then
			amp = ev.areaW * 0.10
			w1 = 2.0
			w2 = 4.0
		elseif style == "Ripple" then
			amp = ev.areaW * 0.085
			w1 = 2.4
			w2 = 9.0
		elseif style == "Turbulent" then
			amp = ev.areaW * 0.095
			w1 = 3.8
			w2 = 11.5
			turb = ev.areaW * 0.025
		end

		local tWave = (ev.elapsedTime ~= nil) and ev.elapsedTime or (ev.elapsed or 0)
		local wave1 = math.sin((tWave * w1) + (ev.wfPhase1 or 0))
		local wave2 = math.sin((tWave * w2) + (ev.wfPhase2 or 0))
		xOff2 = (wave1 * amp) + (wave2 * (amp * 0.35))
		if turb > 0 then
			xOff2 = xOff2 + (math.sin((tWave * 15.0) + ((ev.wfNoise or 0) * 10.0)) * turb)
		end

		if progress > 0.30 then
			alpha = alpha * (1.0 - ((progress - 0.30) / 0.70))
		end
		ev.fs:SetAlpha(math.max(0, alpha))

	else
		-- Straight (reference exact)
		if ev.animationHandler then
			ev.animationHandler(ev, progress)
			xOff2 = (ev.positionX or 0) - AE_AnchorOriginX(ev)
			yOff2 = ev.positionY or 0
		end
		local fadePercent = ev.fadePercent or AE_DEFAULT_FADE_PERCENT
		if progress >= fadePercent then
			ev.alpha = (1 - progress) / (1 - fadePercent)
		else
			ev.alpha = 1
		end
		ev.fs:SetAlpha(math.max(0, (ev.fontAlpha or 1) * (ev.alpha or 1)))
	end

	-- Composed crit FX: the crit animation rides on top of the base scroll
	-- motion — scale/shake/ghosts layered over the path position.
	if ev.critFxId then
		local fdx, fdy = AE_ApplyCritFx(ev, ev.critFxId, progress)
		xOff2 = (xOff2 or 0) + fdx
		yOff2 = (yOff2 or 0) + fdy
	end

	-- Placement (match existing semantics)
	-- reference does not ClearAllPoints each tick; doing so can cause flicker.
	if styleId ~= "Straight" and styleId ~= "Parabola" and styleId ~= "Pow" and styleId ~= "Slam" then
		ev.fs:ClearAllPoints()
	end
	-- Inline crit FX: lightweight impact effects while remaining in normal scroll flow.
	if ev.meta and ev.meta.isCrit and ev.meta.critAnim == "Area" then
		pcall(function()
			local fx = ev.meta.inlineCritFx
			if fx ~= "Spin" and ev.fs and ev.fs.SetRotation then
				pcall(ev.fs.SetRotation, ev.fs, 0)
			end
			if fx == "Shake" then
				local inten = tonumber(ev.meta.inlineCritFxIntensity) or 1.0
				if inten < 0 then inten = 0 end
				if inten > 3.0 then inten = 3.0 end
				local tWave = (ev.elapsedTime ~= nil) and ev.elapsedTime or (ev.elapsed or 0)
				local mag = (0.6 + (1.2 * inten))
				xOff2 = (xOff2 or 0) + (math.sin(tWave * 60) * mag)
				yOff2 = (yOff2 or 0) + (math.cos(tWave * 52) * (mag * 0.55))
			elseif fx == "Pulse" then
				local inten = tonumber(ev.meta.inlineCritFxIntensity) or 1.0
				if inten < 0 then inten = 0 end
				if inten > 3.0 then inten = 3.0 end
				local tWave = (ev.elapsedTime ~= nil) and ev.elapsedTime or (ev.elapsed or 0)
				local wave = math.sin(tWave * 7.0) * (0.03 + (0.03 * inten))
				local scale = 1.0 + wave
				local scaledSize = math.max(8, math.floor((ev.effectiveFontSize or ev.fontSize or 18) * scale))
				if scaledSize ~= ev._lastFontSize then
					ev._lastFontSize = scaledSize
					pcall(ev.fs.SetFont, ev.fs, ev.fontFace, scaledSize, ev.outlineFlag or "OUTLINE")
				end
			elseif fx == "Spin" then
				local inten = tonumber(ev.meta.inlineCritFxIntensity) or 1.0
				if inten < 0 then inten = 0 end
				if inten > 3.0 then inten = 3.0 end
				local tWave = (ev.elapsedTime ~= nil) and ev.elapsedTime or (ev.elapsed or 0)
				if ev.fs and ev.fs.SetRotation then
					-- Continuous spin: intensity slider controls spins-per-second.
					local spinsPerSec = 0.50 + (0.85 * inten)
					pcall(ev.fs.SetRotation, ev.fs, (tWave * (math.pi * 2) * spinsPerSec))
				end
			elseif fx == "Chromatic" then
				local inten = tonumber(ev.meta.inlineCritFxIntensity) or 1.0
				if inten < 0 then inten = 0 end
				if inten > 3.0 then inten = 3.0 end
				local tWave = (ev.elapsedTime ~= nil) and ev.elapsedTime or (ev.elapsed or 0)
				-- Defensive: ensure the FontString isn't left invisible/blank by any external state.
				if ev.fs and ev.fs.GetAlpha and ev.fs.SetAlpha then
					local okA, aNow = pcall(ev.fs.GetAlpha, ev.fs)
					if okA and (type(aNow) ~= "number" or ((ZSBT.IsSafeNumber == nil or ZSBT.IsSafeNumber(aNow)) and aNow <= 0)) then
						pcall(ev.fs.SetAlpha, ev.fs, math.max(0.01, (ev.fontAlpha or 1.0)))
					end
				end
				if ev.fs and ev.fs.GetText and ev.fs.SetText then
					local okT, tNow = pcall(ev.fs.GetText, ev.fs)
					if okT and (tNow == nil or tNow == "") and ev.text then
						pcall(ev.fs.SetText, ev.fs, ev.text)
					end
				end
				-- Use the event's spawn color as the base color (stable, no protected reads).
				local c = ev._zsbtChromOrigTextColor
				if not c then
					local bc = ev.baseColor
					if type(bc) == "table" then
						c = { bc[1] or bc.r or 1, bc[2] or bc.g or 1, bc[3] or bc.b or 1, bc[4] or bc.a or 1 }
					else
						c = { 1, 1, 1, 1 }
					end
					ev._zsbtChromOrigTextColor = c
				end
				if c and ev.fs and ev.fs.SetTextColor then
					local ph = (ev._zsbtChromPhase or 0)
					local s = 0.5 + 0.5 * math.sin((tWave * 8.0) + ph)
					local amt = math.min(0.80, 0.20 + (0.18 * inten))
					local r2 = (0.75 * (1 - s)) + (0.20 * s)
					local g2 = (0.20 * (1 - s)) + (1.00 * s)
					local b2 = (1.00 * (1 - s)) + (1.00 * s)
					local rr = ((c[1] or 1) * (1 - amt)) + (r2 * amt)
					local gg = ((c[2] or 1) * (1 - amt)) + (g2 * amt)
					local bb = ((c[3] or 1) * (1 - amt)) + (b2 * amt)
					local aa = ((c[4] ~= nil) and c[4] or 1)
					if aa <= 0 then aa = 1 end
					pcall(ev.fs.SetTextColor, ev.fs, rr, gg, bb, aa)
				end
			end
		end)
	end
	local point = ev.anchorPoint or ev.startPoint
	local placedPoint, placedX, placedY = point, xOff2, yOff2
	if styleId == "Static" and ev.staticPoint and ev.staticSlotY ~= nil then
		placedPoint = ev.staticPoint
		placedX = (xOff2 or 0)
		placedY = ev.staticSlotY + (yOff2 or 0)
		ev.fs:SetPoint(ev.staticPoint, ev.parent, ev.staticPoint, placedX, placedY)
	elseif styleId == "Pow" or styleId == "Slam" or styleId == "Shockwave" or styleId == "Ignite" or styleId == "Chromatic" or styleId == "Stomp" or styleId == "ScreenPunch" or styleId == "Shatter" or styleId == "Afterimage" or styleId == "Rumble" or styleId == "Flip" or styleId == "SlideLeft" or styleId == "DropSlam" then
		-- reference Pow uses the scroll area's anchorPoint. Centered-style
		-- yOff2 is in [0..scrollHeight] space measured from the bottom — for
		-- TOP* anchors (Down scrolling) a positive offset would place the
		-- text above the frame, so convert to a downward-negative offset,
		-- same as the scroll-style branch below.
		if type(point) == "string" and point:sub(1, 3) == "TOP" then
			local sh = ev.scrollHeight or ev.areaH or 0
			yOff2 = (yOff2 or 0) - sh
			placedY = yOff2
		end
		ev.fs:SetPoint(point, ev.parent, point, xOff2, yOff2)
	else
		local yPlaced = laneOff + yOff2
		-- When anchored to TOP* for Down scrolling, positive y offsets move ABOVE the frame.
		-- Convert reference-style [0..scrollHeight] offsets into downward-negative offsets.
		if type(point) == "string" and point:sub(1, 3) == "TOP" then
			local sh = ev.scrollHeight or ev.areaH or 0
			yPlaced = laneOff - (sh - (yOff2 or 0))
		end
		ev.fs:SetPoint(point, ev.parent, point, xOff2, yPlaced)
		placedY = yPlaced
	end
	-- Stash the frame-space position for the impact-decal freeze: secret
	-- geometry reads (GetCenter) can't be used under taint, but these are
	-- the same safe offsets the text was just placed with.
	ev._zsbtPlacedPoint = placedPoint
	ev._zsbtPlacedX = placedX
	ev._zsbtPlacedY = placedY
	-- Edge fade (keep your existing edge behavior)
	-- reference Straight/Parabola doesn't apply extra post-fade; it can cause visible jitter.
	if styleId ~= "Straight" and styleId ~= "Parabola" and styleId ~= "Pow" and styleId ~= "Slam" then
		local currentAlpha = ev.fs:GetAlpha()
		local alphaSecret = (type(currentAlpha) == "number") and ZSBT.IsSafeNumber and not ZSBT.IsSafeNumber(currentAlpha)
		local absY = alphaSecret and 0 or math.abs(laneOff + yOff2)
		local fadeStart = ev.areaH * 0.75
		local fadeEnd = ev.areaH * 1.2
		if absY > fadeStart then
			local edgeFade = 1.0 - math.min(1.0, (absY - fadeStart) / (fadeEnd - fadeStart))
			currentAlpha = currentAlpha * edgeFade
			ev.fs:SetAlpha(math.max(0, currentAlpha))
		end
	end

	AE_FoldVisibilityAlpha(ev.fs, ev.meta)

	if ev.iconFS then
		ev.iconFS:SetAlpha(ev.fs:GetAlpha())
	end
	if ev.iconTex then
		ev.iconTex:SetAlpha(ev.fs:GetAlpha())
	end

	-- Extra crit layers for some centered animations (and their composed
	-- critFxId counterparts — ghosts track the line's placed position).
	if styleId == "Afterimage" or ev.critFxId == "Afterimage" then
		if ev._zsbtAfterimageFS1 then
			ev._zsbtAfterimageFS1:ClearAllPoints()
			ev._zsbtAfterimageFS1:SetPoint(placedPoint, ev.parent, placedPoint, placedX - (4 + (2 * ((ev.meta and tonumber(ev.meta.critFxIntensity)) or 1.0))), placedY + 2)
		end
		if ev._zsbtAfterimageFS2 then
			ev._zsbtAfterimageFS2:ClearAllPoints()
			ev._zsbtAfterimageFS2:SetPoint(placedPoint, ev.parent, placedPoint, placedX + (4 + (2 * ((ev.meta and tonumber(ev.meta.critFxIntensity)) or 1.0))), placedY - 2)
		end
	elseif styleId == "Shatter" or ev.critFxId == "Shatter" then
		if ev._zsbtShatterFS then
			for i = 1, #ev._zsbtShatterFS do
				local sfs = ev._zsbtShatterFS[i]
				if sfs then
					local ox = sfs._zsbtOffX or 0
					local oy = sfs._zsbtOffY or 0
					sfs:ClearAllPoints()
					sfs:SetPoint(placedPoint, ev.parent, placedPoint, placedX + ox, placedY + oy)
				end
			end
		end
	elseif styleId == "Flip" then
		if ev._zsbtFlipFS and ev._zsbtFlipCX then
			local pt = tostring(placedPoint or "CENTER")
			local shiftX, shiftY = 0, 0
			if pt:find("LEFT") then
				shiftX = (ev._zsbtFlipTotalW or 0) / 2
			elseif pt:find("RIGHT") then
				shiftX = -(ev._zsbtFlipTotalW or 0) / 2
			end
			local sz = (ev.effectiveFontSize or ev.fontSize or 18)
			if pt:sub(1, 3) == "TOP" then
				shiftY = -sz * 0.5
			elseif pt:sub(1, 6) == "BOTTOM" then
				shiftY = sz * 0.5
			end
			for i = 1, #ev._zsbtFlipFS do
				local sfs = ev._zsbtFlipFS[i]
				if sfs then
					sfs:ClearAllPoints()
					sfs:SetPoint("CENTER", ev.parent, placedPoint,
						placedX + shiftX + (ev._zsbtFlipCX[i] or 0),
						placedY + shiftY + (sfs._zsbtOffY or 0))
				end
			end
		end
	end

	if ev.meta and ev.meta.sparkle == true then
		AE_StepSparkle(ev)
	end

	if ev.meta and ev.meta.isCrit == true then
		AE_StepCrack(ev)
		AE_StepShake(ev)
	end

	return false
end

function AnimEngine:Enqueue(areaKey, ev)
	if not self._enabled then
		-- Fall back to old behavior if disabled.
		return false
	end

	ev.styleId = AE_ResolveStyleId(ev)
	ev.elapsed = 0
	ev.timeSinceLastUpdate = 0
	ev.startAt = AE_Now()

	local st = AE_GetAreaState(areaKey)
	local events = st.events

	-- reference-exact initialization for Straight/Parabola.
	if ev.styleId == "Straight" or ev.styleId == "Parabola" then
		ev.startAt = nil
		ev.elapsedTime = 0
		ev.scrollHeight = ev.areaH
		ev.scrollWidth = ev.areaW
		ev.anchorPoint = AE_AnchorPoint(ev)
		ev.animationSpeed = (type(ev.animationSpeed) == "number" and ev.animationSpeed > 0) and ev.animationSpeed or 1
		ev.masterAlpha = ev.fontAlpha or 1
		ev.fadePercent = AE_DEFAULT_FADE_PERCENT
		ev.alpha = 1
		ev.fontSize = ev.effectiveFontSize or ev.fontSize or 18
		-- Keep the baseline inside the area so large/crit text doesn't spawn above the frame.
		ev.scrollHeight = math.max(1, (ev.areaH or 1) - (ev.fontSize or 18))
		ev.positionX = 0
		ev.positionY = 0
		ev.slotOffset = 0

		local direction = (ev.dirMult and ev.dirMult < 0) and "Down" or "Up"
		local active = {}
		for i = 1, #events do
			local e = events[i]
			if e and (e.styleId == "Straight" or e.styleId == "Parabola") then
				active[#active + 1] = e
			end
		end

		if ev.styleId == "Parabola" then
			local behavior = (ev.paraDir and ev.paraDir > 0) and "CurvedRight" or "CurvedLeft"
			AE_InitParabola(ev, active, direction, behavior)
			-- Prevent first-frame lateral snap: seed position on the curve at progress=0.
			if ev.animationHandler then
				ev.animationHandler(ev, 0)
			end
			ev.alpha = 0
			if ev.fs then ev.fs:SetAlpha(0) end
		else
			AE_InitStraight(ev, active, direction)
		end
		-- reference applies speed after init.
		ev.scrollTime = (ev.scrollTime or 0) / ev.animationSpeed
	end

	-- Slam centered init.
	if ev.styleId == "Slam" then
		ev.startAt = nil
		ev.elapsedTime = 0
		ev.scrollHeight = ev.areaH
		ev.scrollWidth = ev.areaW
		ev.anchorPoint = AE_AnchorPoint(ev)
		AE_InitSlam(ev)
		AE_ReRollCenteredPosition(ev, events)
		ev.scrollTime = (ev.scrollTime or 0) / (ev.animationSpeed or 1.0)
	end

	if ev.styleId == "Shockwave" then
		ev.startAt = nil
		ev.elapsedTime = 0
		ev.scrollHeight = ev.areaH
		ev.scrollWidth = ev.areaW
		ev.anchorPoint = AE_AnchorPoint(ev)
		AE_InitShockwave(ev)
		AE_ReRollCenteredPosition(ev, events)
		ev.scrollTime = (ev.scrollTime or 0) / (ev.animationSpeed or 1.0)
	end

	if ev.styleId == "Ignite" then
		ev.startAt = nil
		ev.elapsedTime = 0
		ev.scrollHeight = ev.areaH
		ev.scrollWidth = ev.areaW
		ev.anchorPoint = AE_AnchorPoint(ev)
		AE_InitIgnite(ev)
		AE_ReRollCenteredPosition(ev, events)
		ev.scrollTime = (ev.scrollTime or 0) / (ev.animationSpeed or 1.0)
	end

	if ev.styleId == "Chromatic" then
		ev.startAt = nil
		ev.elapsedTime = 0
		ev.scrollHeight = ev.areaH
		ev.scrollWidth = ev.areaW
		ev.anchorPoint = AE_AnchorPoint(ev)
		AE_InitChromatic(ev)
		AE_ReRollCenteredPosition(ev, events)
		ev.scrollTime = (ev.scrollTime or 0) / (ev.animationSpeed or 1.0)
	end

	if ev.styleId == "Stomp" then
		ev.startAt = nil
		ev.elapsedTime = 0
		ev.scrollHeight = ev.areaH
		ev.scrollWidth = ev.areaW
		ev.anchorPoint = AE_AnchorPoint(ev)
		AE_InitStomp(ev)
		AE_ReRollCenteredPosition(ev, events)
		ev.scrollTime = (ev.scrollTime or 0) / (ev.animationSpeed or 1.0)
	end

	if ev.styleId == "ScreenPunch" then
		ev.startAt = nil
		ev.elapsedTime = 0
		ev.scrollHeight = ev.areaH
		ev.scrollWidth = ev.areaW
		ev.anchorPoint = AE_AnchorPoint(ev)
		AE_InitScreenPunch(ev)
		AE_ReRollCenteredPosition(ev, events)
		ev.scrollTime = (ev.scrollTime or 0) / (ev.animationSpeed or 1.0)
	end

	if ev.styleId == "Shatter" then
		ev.startAt = nil
		ev.elapsedTime = 0
		ev.scrollHeight = ev.areaH
		ev.scrollWidth = ev.areaW
		ev.anchorPoint = AE_AnchorPoint(ev)
		AE_InitShatter(ev)
		AE_ReRollCenteredPosition(ev, events)
		ev.scrollTime = (ev.scrollTime or 0) / (ev.animationSpeed or 1.0)
	end

	if ev.styleId == "Afterimage" then
		ev.startAt = nil
		ev.elapsedTime = 0
		ev.scrollHeight = ev.areaH
		ev.scrollWidth = ev.areaW
		ev.anchorPoint = AE_AnchorPoint(ev)
		AE_InitAfterimage(ev)
		AE_ReRollCenteredPosition(ev, events)
		ev.scrollTime = (ev.scrollTime or 0) / (ev.animationSpeed or 1.0)
	end

	if ev.styleId == "Rumble" then
		ev.startAt = nil
		ev.elapsedTime = 0
		ev.scrollHeight = ev.areaH
		ev.scrollWidth = ev.areaW
		ev.anchorPoint = AE_AnchorPoint(ev)
		AE_InitRumble(ev)
		AE_ReRollCenteredPosition(ev, events)
		ev.scrollTime = (ev.scrollTime or 0) / (ev.animationSpeed or 1.0)
	end


	-- Waterfall: keep unique wave motion, but use reference-style retiming to prevent overlap.
	if ev.styleId == "Waterfall" then
		ev.startAt = nil
		ev.elapsedTime = 0
		ev.scrollHeight = ev.areaH
		ev.scrollWidth = ev.areaW
		ev.anchorPoint = AE_ComputeAnchorPoint(ev.anchorH, ev.dirMult or 1)
		ev.animationSpeed = (type(ev.animationSpeed) == "number" and ev.animationSpeed > 0) and ev.animationSpeed or 1
		-- Keep the baseline inside the area so large/crit text doesn't spawn above the frame.
		local fontSize = ev.effectiveFontSize or ev.fontSize or 18
		ev.scrollHeight = math.max(1, (ev.areaH or 1) - fontSize)
		-- Use the resolved duration as the baseline scroll time.
		ev.scrollTime = (ev.duration or 3.5)
		-- Apply speed like other styles.
		ev.scrollTime = (ev.scrollTime or 0) / ev.animationSpeed

		local direction = (ev.dirMult and ev.dirMult < 0) and "Down" or "Up"
		local active = {}
		for i = 1, #events do
			local e = events[i]
			if e and e.styleId == "Waterfall" and e.elapsedTime ~= nil and e.scrollTime and e.scrollTime > 0 then
				active[#active + 1] = e
			end
		end
		AE_InitWaterfallSpacing(ev, active, direction)
	end

	-- Flip letter-cascade centered init.
	if ev.styleId == "Flip" then
		ev.startAt = nil
		ev.elapsedTime = 0
		ev.scrollHeight = ev.areaH
		ev.scrollWidth = ev.areaW
		ev.anchorPoint = AE_AnchorPoint(ev)
		AE_InitFlip(ev)
		AE_ReRollCenteredPosition(ev, events)
		ev.scrollTime = (ev.scrollTime or 0) / (ev.animationSpeed or 1.0)
	end

	-- Level-up slide-in-from-left centered init.
	if ev.styleId == "SlideLeft" then
		ev.startAt = nil
		ev.elapsedTime = 0
		ev.scrollHeight = ev.areaH
		ev.scrollWidth = ev.areaW
		ev.anchorPoint = AE_AnchorPoint(ev)
		AE_InitSlideLeft(ev)
		AE_ReRollCenteredPosition(ev, events)
		ev.scrollTime = (ev.scrollTime or 0) / (ev.animationSpeed or 1.0)
	end

	-- Level-up drop-slam centered init.
	if ev.styleId == "DropSlam" then
		ev.startAt = nil
		ev.elapsedTime = 0
		ev.scrollHeight = ev.areaH
		ev.scrollWidth = ev.areaW
		ev.anchorPoint = AE_AnchorPoint(ev)
		AE_InitDropSlam(ev)
		AE_ReRollCenteredPosition(ev, events)
		ev.scrollTime = (ev.scrollTime or 0) / (ev.animationSpeed or 1.0)
	end

	-- reference-exact initialization for Pow (sticky crits).
	if ev.styleId == "Pow" then
		ev.startAt = nil
		ev.elapsedTime = 0
		ev.scrollHeight = ev.areaH
		ev.scrollWidth = ev.areaW
		ev.anchorPoint = AE_AnchorPoint(ev)
		ev.animationSpeed = (type(ev.animationSpeed) == "number" and ev.animationSpeed > 0) and ev.animationSpeed or 1
		ev.masterAlpha = ev.fontAlpha or 1
		ev.fadePercent = AE_DEFAULT_FADE_PERCENT
		ev.alpha = 1
		ev.fontSize = ev.effectiveFontSize or ev.fontSize or 18
		-- Keep the baseline inside the area so large/crit text doesn't spawn above the frame.
		ev.scrollHeight = math.max(1, (ev.areaH or 1) - (ev.fontSize or 18))
		ev.positionX = 0
		ev.positionY = 0
		ev.fontString = ev.fs

		local direction = (ev.dirMult and ev.dirMult < 0) and "Down" or "Up"
		local active = {}
		for i = 1, #events do
			local e = events[i]
			if e and e.styleId == "Pow" then
				active[#active + 1] = e
			end
		end
		AE_InitPow(ev, active, direction)
		-- No AE_ReRollCenteredPosition for Pow: the re-stack already
		-- guarantees a unique Y per event (reference behavior). Re-rolling
		-- would overwrite it with a center-band scatter whose fontSize-only
		-- distance check ignores text width — the overlap that prompted this.
		ev.scrollTime = (ev.scrollTime or 0) / ev.animationSpeed
	end

	-- Static stacking: choose a lane; if colliding, expire older lines.
	if ev.styleId == "Static" then
		local fontSize = ev.effectiveFontSize or ev.fontSize or 18
		local lineHeight = fontSize + 2
		local usable = math.max(1, (ev.areaH or 1) - fontSize)
		local maxSlots = math.max(1, math.floor(usable / lineHeight) + 1)
		-- meta.staticLane pins the event to a bottom-relative lane (0 =
		-- bottommost) regardless of scroll direction — used by lines that
		-- must sit under a centered animation (level-up stat gains).
		local pinned = ev.meta and tonumber(ev.meta.staticLane) or nil
		local lane
		if pinned ~= nil then
			lane = math.max(0, math.min(maxSlots - 1, math.floor(pinned)))
		else
			lane = (st._staticNextLane or 0) % maxSlots
			st._staticNextLane = lane + 1
		end
		if ev.dirMult and ev.dirMult < 0 and pinned == nil then
			ev.staticSlotY = ((ev.areaH - fontSize) - (lane * lineHeight))
		else
			ev.staticSlotY = lane * lineHeight
		end
		if ev.anchorH == "LEFT" then
			ev.staticPoint = "BOTTOMLEFT"
		elseif ev.anchorH == "RIGHT" then
			ev.staticPoint = "BOTTOMRIGHT"
		else
			ev.staticPoint = "BOTTOM"
		end
		-- Expire older static events in the same lane band.
		for i = 1, #events do
			local oe = events[i]
			if oe and oe.styleId == "Static" and oe.staticSlotY == ev.staticSlotY then
				oe.elapsed = oe.duration
			end
		end
	end

	-- Fireworks soft separation (2B): nudge random seeds based on recent spawns.
	if ev.styleId == "Fireworks" then
		st._fwSpawnSerial = (st._fwSpawnSerial or 0) + 1
		local s = st._fwSpawnSerial
		ev.fwTheta = (ev.fwTheta or 0) + (math.sin(s * 1.7) * 0.12)
		ev.fwPerp = (ev.fwPerp or 0) + (math.cos(s * 1.3) * 0.10)

		-- Randomize the launch point along the selected origin edge so bursts don't stack.
		local origin = ev.fwOrigin or "Bottom"
		local w = ev.areaW or 0
		local h = ev.areaH or 0
		if origin == "Bottom" or origin == "Top" then
			-- Horizontal spread along the edge.
			ev.fwBaseX = (math.random() * 2.0 - 1.0) * (w * 0.20)
			ev.fwBaseY = 0
		else
			-- Vertical spread along the edge.
			ev.fwBaseX = 0
			ev.fwBaseY = (math.random() * 2.0 - 1.0) * (h * 0.18)
		end

		-- Tiny stagger to separate dense bursts (keeps cadence, reduces overlap).
		local stagger = (s % 3) * 0.02
		ev.startAt = (ev.startAt or AE_Now()) + stagger
	end

	-- meta.centered pins a sticky event to the exact area center: the sticky
	-- scatter in the init functions and the AE_ReRollCenteredPosition
	-- re-roll exist so stacked crits don't overlap, which just reads as
	-- off-center for single-event host frames like the level-up frame.
	if ev.meta and ev.meta.centered == true
		and (ev.styleId == "Pow" or ev.styleId == "Slam" or ev.styleId == "Shockwave"
			or ev.styleId == "Ignite" or ev.styleId == "Chromatic" or ev.styleId == "Stomp"
			or ev.styleId == "ScreenPunch" or ev.styleId == "Shatter"
			or ev.styleId == "Afterimage" or ev.styleId == "Rumble" or ev.styleId == "Flip"
			or ev.styleId == "SlideLeft" or ev.styleId == "DropSlam") then
		local sw = ev.scrollWidth or ev.areaW or 0
		local sh = ev.scrollHeight or ev.areaH or 0
		if sw > 0 then
			ev.positionX = sw / 2
			ev.originalPositionX = sw / 2
		end
		if sh > 0 then
			ev.positionY = sh / 2
			ev.originalPositionY = sh / 2
		end
	end

	-- meta.critYOffset shifts the whole event's anchor vertically after
	-- style init (styles base positionY on the area center). Used to lift
	-- a headline animation so a pinned Static line fits beneath it.
	local cyo = ev.meta and tonumber(ev.meta.critYOffset) or nil
	if cyo and cyo ~= 0 then
		ev.positionY = (ev.positionY or 0) + cyo
	end

	events[#events + 1] = ev

	if not self._frame:IsShown() then
		self._frame:Show()
	end
	return true
end

AnimEngine._frame:SetScript("OnUpdate", function(_, dt)
	if not AnimEngine._enabled then return end
	if next(AnimEngine._areas) == nil then
		AnimEngine._frame:Hide()
		return
	end
	local tok = ZSBT.Addon and ZSBT.Addon.PerfBegin and ZSBT.Addon:PerfBegin("UI.Anim")
	local budgetMs = nil
	local tStart = nil
	do
		local d = ZSBT.db and ZSBT.db.profile and ZSBT.db.profile.diagnostics
		local b = d and tonumber(d.animBudgetMs)
		if type(b) == "number" and b > 0 and type(debugprofilestop) == "function" then
			budgetMs = b
			tStart = debugprofilestop()
		end
	end

	local allEmpty = true
	for areaKey, st in pairs(AnimEngine._areas) do
		local events = st and st.events
		if events and #events > 0 then
			allEmpty = false
			for i = #events, 1, -1 do
				local ev = events[i]
				local done = AE_UpdateEvent(ev, dt)
				if done then
					AE_RecycleEvent(ev)
					table.remove(events, i)
				end
				if budgetMs and tStart then
					local elapsedMs = debugprofilestop() - tStart
					if elapsedMs >= budgetMs then
						if tok and ZSBT.Addon and ZSBT.Addon.PerfEnd then ZSBT.Addon:PerfEnd(tok) end
						return
					end
				end
			end
		end
	end
	if tok and ZSBT.Addon and ZSBT.Addon.PerfEnd then ZSBT.Addon:PerfEnd(tok) end

	if allEmpty then
		AnimEngine._frame:Hide()
	end
end)

AcquireFontString = function(parent)
    local fs = table.remove(fontStringPool)
    if fs then
        fs:SetParent(parent)
        fs:ClearAllPoints()
        fs:SetAlpha(1)
		pcall(fs.SetShadowColor, fs, 0, 0, 0, 0)
		pcall(fs.SetShadowOffset, fs, 0, 0)
		pcall(fs.SetRotation, fs, 0)
        local okFont, fontPath = pcall(fs.GetFont, fs)
        if okFont and not fontPath and fs.SetFont then
            pcall(fs.SetFont, fs, STANDARD_TEXT_FONT, 12, "")
        end
        pcall(fs.SetText, fs, "")
        fs:Show()
        return fs
    end
    return parent:CreateFontString(nil, "OVERLAY")
end

local function AcquireIconFS(parent)
    local fs = table.remove(iconFSPool)
    if fs then
        fs:SetParent(parent)
        fs:ClearAllPoints()
        fs:SetAlpha(1)
        local okFont, fontPath = pcall(fs.GetFont, fs)
        if okFont and not fontPath and fs.SetFont then
            pcall(fs.SetFont, fs, STANDARD_TEXT_FONT, 12, "")
        end
        pcall(fs.SetText, fs, "")
        fs:Show()
        return fs
    end
    return parent:CreateFontString(nil, "OVERLAY")
end

local function AcquireAnimFrame()
    local f = table.remove(animFramePool)
    if f then
        f:SetScript("OnUpdate", nil)
        return f
    end
    return CreateFrame("Frame")
end

local MAX_POOL_SIZE = 60  -- cap to prevent unbounded growth

RecycleFontString = function(fs)
    if not fs then return end
    fs:Hide()
    fs:SetParent(recyclingBin)
	pcall(fs.SetAlpha, fs, 1)  -- clear any secret/leftover alpha before pooling
	pcall(fs.SetShadowColor, fs, 0, 0, 0, 0)
	pcall(fs.SetShadowOffset, fs, 0, 0)
	pcall(fs.SetRotation, fs, 0)
    local okFont, fontPath = pcall(fs.GetFont, fs)
    if okFont and not fontPath and fs.SetFont then
        pcall(fs.SetFont, fs, STANDARD_TEXT_FONT, 12, "")
    end
    pcall(fs.SetText, fs, "")
    if #fontStringPool < MAX_POOL_SIZE then
        fontStringPool[#fontStringPool + 1] = fs
    end
end

RecycleIconFS = function(fs)
    if not fs then return end
    fs:Hide()
    fs:SetParent(recyclingBin)
    pcall(fs.SetAlpha, fs, 1)  -- clear any secret/leftover alpha before pooling
    local okFont, fontPath = pcall(fs.GetFont, fs)
    if okFont and not fontPath and fs.SetFont then
        pcall(fs.SetFont, fs, STANDARD_TEXT_FONT, 12, "")
    end
    pcall(fs.SetText, fs, "")
    pcall(fs.SetRotation, fs, 0)
    if #iconFSPool < MAX_POOL_SIZE then
        iconFSPool[#iconFSPool + 1] = fs
    end
end

RecycleAnimFrame = function(f)
    if not f then return end
    f:SetScript("OnUpdate", nil)
    if #animFramePool < MAX_POOL_SIZE then
        animFramePool[#animFramePool + 1] = f
    end
end

------------------------------------------------------------------------
-- Constants for visualization frames
------------------------------------------------------------------------

-- Color cycle for scroll area overlay frames (one per area, wraps)
local AREA_COLORS = {
    { r = 1.0, g = 0.2, b = 0.2, a = 0.3 },   -- Red
    { r = 0.2, g = 0.4, b = 1.0, a = 0.3 },   -- Blue
    { r = 0.2, g = 1.0, b = 0.2, a = 0.3 },   -- Green
    { r = 1.0, g = 1.0, b = 0.2, a = 0.3 },   -- Yellow
    { r = 0.7, g = 0.2, b = 1.0, a = 0.3 },   -- Purple
    { r = 1.0, g = 0.6, b = 0.1, a = 0.3 },   -- Orange
}

-- Border alpha is higher for visibility
local BORDER_ALPHA = 0.8

-- Storage for active visualization frames
local activeFrames = {}

-- Track unlock state
local isUnlocked = false

local navBar = nil
local navButtons = {}
local gridFrame = nil
local mockPlate = nil
local npEditorActive = false
local npEditorBoxes = {}

-- Track continuous test state
local isContinuousTesting = false
local continuousTestTimer = nil

------------------------------------------------------------------------
-- Unlock-mode nav bar + alignment grid.
-- Nav chrome mirrors the quick control bar: flat backdrop, 1px border,
-- gold hover edge, width-fit labels. The grid is a screen overlay drawn
-- while unlocked; snapping rounds drag-stop offsets to the grid step.
------------------------------------------------------------------------
local NAV_COL = {
    bg      = { 0.055, 0.065, 0.085, 0.97 },
    sidebar = { 0.075, 0.09, 0.115, 1.0 },
    track   = { 0.16, 0.19, 0.24, 1.0 },
    accent  = { 1.00, 0.82, 0.00, 1.0 },
    text    = { 0.92, 0.93, 0.95, 1.0 },
    border  = { 0.35, 0.55, 0.35, 0.9 },
}
local NAV_BTN_GAP = 4
local GRID_STEP = 32
local GRID_MAJOR = 160

local function navFlat(f, color, border)
    f:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Buttons\\WHITE8X8",
        tile = true, tileSize = 8, edgeSize = 1,
        insets = { left = 1, right = 1, top = 1, bottom = 1 },
    })
    f:SetBackdropColor(color[1], color[2], color[3], color[4] or 1)
    if border then
        f:SetBackdropBorderColor(border[1], border[2], border[3], border[4] or 1)
    end
end

local function fitNavWidth()
    if not navBar then return end
    -- Re-chain anchors so a hidden button leaves no gap, and size the bar
    -- to the visible buttons only.
    local w = 8
    local prev = nil
    for _, b in ipairs(navButtons) do
        if b:IsShown() then
            b:ClearAllPoints()
            if prev then
                b:SetPoint("LEFT", prev, "RIGHT", NAV_BTN_GAP, 0)
            else
                b:SetPoint("LEFT", navBar, "LEFT", 8, 0)
            end
            w = w + (b._w or 80) + (prev and NAV_BTN_GAP or 0)
            prev = b
        end
    end
    navBar:SetWidth(w + 8)
end

local function makeNavButton(h)
    local b = CreateFrame("Button", nil, navBar, "BackdropTemplate")
    navFlat(b, NAV_COL.sidebar, NAV_COL.track)
    b:SetHeight(h)
    local t = b:CreateFontString(nil, "OVERLAY")
    t:SetFont(GameFontNormal:GetFont())
    t:SetTextColor(NAV_COL.text[1], NAV_COL.text[2], NAV_COL.text[3], NAV_COL.text[4])
    t:SetPoint("CENTER", 0, 0)
    b:SetFontString(t)
    local rawSetText = b.SetText
    function b:SetText(s)
        rawSetText(self, s)
        local okW, tw = pcall(t.GetStringWidth, t)
        if not okW or type(tw) ~= "number"
            or (ZSBT.IsSafeNumber ~= nil and not ZSBT.IsSafeNumber(tw)) then
            tw = 48 -- metric unreadable (secret): plain fallback width
        end
        b._w = math.max(44, math.ceil(tw) + 18)
        b:SetWidth(b._w)
        fitNavWidth()
    end
    b:HookScript("OnEnter", function(self) navFlat(self, NAV_COL.track, NAV_COL.accent) end)
    b:HookScript("OnLeave", function(self) navFlat(self, NAV_COL.sidebar, NAV_COL.track) end)
    return b
end

local function unlockPrefs()
    return ZSBT.db and ZSBT.db.profile and ZSBT.db.profile.general or nil
end

local buildGridLines -- forward-declared: grid resize handler rebuilds

local function ensureGridFrame()
    if gridFrame then return gridFrame end
    gridFrame = CreateFrame("Frame", "ZSBT_UnlockGrid", UIParent)
    gridFrame:SetAllPoints(UIParent)
    -- LOW keeps the grid under the config window and every other panel —
    -- it's an alignment aid, not a topmost overlay.
    gridFrame:SetFrameStrata("LOW")
    gridFrame:SetFrameLevel(1)
    gridFrame:EnableMouse(false)
    -- Dim the world behind the grid so the lines stay readable.
    local dim = gridFrame:CreateTexture(nil, "BACKGROUND", nil, -7)
    dim:SetAllPoints(gridFrame)
    dim:SetColorTexture(0, 0, 0, 0.38)
    gridFrame._lines = {}
    gridFrame:SetScript("OnSizeChanged", function(self)
        if self:IsShown() then buildGridLines() end
    end)
    return gridFrame
end

-- Minor lines every GRID_STEP px out from screen center, brighter majors
-- every GRID_MAJOR, accent axes on the center cross. Textures are pooled
-- on the frame so re-showing never rebuilds them.
buildGridLines = function()
    local f = ensureGridFrame()
    local w = UIParent:GetWidth() or 0
    local h = UIParent:GetHeight() or 0
    local li = 0
    local function put(vert, off)
        li = li + 1
        local t = f._lines[li]
        if not t then
            t = f:CreateTexture(nil, "ARTWORK")
            f._lines[li] = t
        end
        t:ClearAllPoints()
        local major = (off % GRID_MAJOR) == 0
        if vert then
            t:SetSize(major and 2 or 1, h)
            t:SetPoint("CENTER", f, "CENTER", off, 0)
        else
            t:SetSize(w, major and 2 or 1)
            t:SetPoint("CENTER", f, "CENTER", 0, off)
        end
        if off == 0 then
            t:SetColorTexture(NAV_COL.border[1], NAV_COL.border[2], NAV_COL.border[3], 0.7)
        elseif major then
            t:SetColorTexture(1, 1, 1, 0.32)
        else
            t:SetColorTexture(1, 1, 1, 0.14)
        end
        t:Show()
    end
    local hw = math.floor(w / 2 / GRID_STEP) * GRID_STEP
    for off = -hw, hw, GRID_STEP do put(true, off) end
    local hh = math.floor(h / 2 / GRID_STEP) * GRID_STEP
    for off = -hh, hh, GRID_STEP do put(false, off) end
    for i = li + 1, #f._lines do f._lines[i]:Hide() end
end

local function applyGridVisibility()
    local g = unlockPrefs()
    if g and g.gridShow == true and isUnlocked then
        buildGridLines()
        ensureGridFrame():Show()
    elseif gridFrame then
        gridFrame:Hide()
    end
end

-- Round drag-stop offsets to the grid when snapping is on.
local function snapOffsets(x, y)
    local g = unlockPrefs()
    if g and g.gridSnap == true then
        x = math.floor(x / GRID_STEP + 0.5) * GRID_STEP
        y = math.floor(y / GRID_STEP + 0.5) * GRID_STEP
    end
    return x, y
end

local navRefreshing = false

local function navRefreshLabels()
    if not navBar or navRefreshing then return end
    navRefreshing = true
    local g = unlockPrefs() or {}
    -- The nameplate editor only matters once something is anchored to a
    -- plate; hide its button otherwise. If the last anchored area is
    -- switched away while the editor is open, close it too.
    local anyNp = false
    local areas = ZSBT.db and ZSBT.db.profile and ZSBT.db.profile.scrollAreas
    for _, a in pairs(areas or {}) do
        if ZSBT.IsNpAnchored and ZSBT.IsNpAnchored(a) then anyNp = true break end
    end
    if not anyNp and npEditorActive and ZSBT.HideNameplateEditor then
        ZSBT.HideNameplateEditor() -- re-enters here; the flag blocks it
    end
    for _, b in ipairs(navButtons) do
        local k = b._key
        if k == "np" then
            b:SetShown(anyNp)
            b:SetText(npEditorActive and L["Hide Nameplate Editor"] or L["Show Nameplate Editor"])
        elseif k == "testAll" then
            b:SetText(isContinuousTesting and L["Stop All Tests"] or L["Test All"])
        elseif k == "grid" then
            b:SetText(g.gridShow == true and L["Hide Grid"] or L["Show Grid"])
        elseif k == "snap" then
            b:SetText(g.gridSnap == true and L["Snap: On"] or L["Snap: Off"])
        end
    end
    fitNavWidth()
    navRefreshing = false
end

local function ensureNavBar()
    if navBar then return navBar end
    navBar = CreateFrame("Frame", "ZSBT_UnlockNav", UIParent, "BackdropTemplate")
    navFlat(navBar, NAV_COL.bg, NAV_COL.border)
    navBar:SetHeight(32)
    navBar:SetPoint("TOP", UIParent, "TOP", 0, -64)
    navBar:SetFrameStrata("FULLSCREEN_DIALOG")
    navBar:SetFrameLevel(1150)

    local prev = nil
    local function addBtn(key, label, onclick)
        local b = makeNavButton(22)
        b._key = key
        b:SetText(label)
        if prev then
            b:SetPoint("LEFT", prev, "RIGHT", NAV_BTN_GAP, 0)
        else
            b:SetPoint("LEFT", navBar, "LEFT", 8, 0)
        end
        b:SetScript("OnClick", onclick)
        navButtons[#navButtons + 1] = b
        prev = b
        return b
    end

    addBtn("lock", L["Lock Scroll Areas"], function()
        if ZSBT.HideScrollAreaFrames then
            ZSBT.HideScrollAreaFrames()
        end
        local reg = LibStub and LibStub("AceConfigRegistry-3.0", true)
        if reg and reg.NotifyChange then
            reg:NotifyChange("ZSBT")
        end
    end)

    addBtn("np", L["Show Nameplate Editor"], function()
        if ZSBT.IsNameplateEditorOpen and ZSBT.IsNameplateEditorOpen() then
            ZSBT.HideNameplateEditor()
        elseif ZSBT.ShowNameplateEditor then
            ZSBT.ShowNameplateEditor()
        end
    end)

    addBtn("testSel", L["Test Selected"], function()
        local n = ZSBT.GetSelectedScrollArea and ZSBT.GetSelectedScrollArea()
        if n and ZSBT.TestScrollArea then
            ZSBT.TestScrollArea(n)
        end
    end)

    addBtn("testCrit", L["Test Crit"], function()
        local sel = ZSBT.GetSelectedScrollArea and ZSBT.GetSelectedScrollArea()
        if sel and ZSBT.TestScrollAreaCrit then
            -- Selected area only: TestScrollAreaCrit fires each crit
            -- class that resolves to it (routed confs included).
            ZSBT.TestScrollAreaCrit(sel)
        end
    end)

    addBtn("testAll", L["Test All"], function()
        if ZSBT.IsContinuousTesting and ZSBT.IsContinuousTesting() then
            ZSBT.StopContinuousTesting()
        elseif ZSBT.StartContinuousTesting then
            ZSBT.StartContinuousTesting()
        end
        navRefreshLabels()
    end)

    addBtn("grid", L["Show Grid"], function()
        local g = unlockPrefs()
        if not g then return end
        g.gridShow = not (g.gridShow == true)
        applyGridVisibility()
        navRefreshLabels()
    end)

    addBtn("snap", L["Snap: Off"], function()
        local g = unlockPrefs()
        if not g then return end
        g.gridSnap = not (g.gridSnap == true)
        navRefreshLabels()
    end)

    fitNavWidth()
    return navBar
end

------------------------------------------------------------------------
-- Font Resolution
--
-- Scroll areas may override the global font. This is used by the test
-- animation now and will be consumed by the runtime display engine later.
------------------------------------------------------------------------
local function ResolveFontForArea(areaName, forNp)
    local profile = ZSBT.db and ZSBT.db.profile
    if not profile then
        return "Fonts\\FRIZQT__.TTF", 18, "OUTLINE", 1.0
    end

    local general = (profile.general and profile.general.font) or {}
    local area = (profile.scrollAreas and profile.scrollAreas[areaName]) or nil
    -- forNp: resolve the nameplate view's independent font (area.np.font)
    -- instead of the screen settings' font.
    local areaFont = (forNp and area and type(area.np) == "table" and area.np.font)
        or (area and area.font) or nil

    local useGlobal = true
    if areaFont and areaFont.useGlobal == false then
        useGlobal = false
    end

    local faceKey    = (not useGlobal and areaFont and areaFont.face)    or general.face or L["Friz Quadrata TT"]
    local sizeVal    = (not useGlobal and areaFont and areaFont.size)    or general.size or 18
    local outlineKey = (not useGlobal and areaFont and areaFont.outline) or general.outline or "Thin"
    local alphaVal   = (not useGlobal and areaFont and areaFont.alpha)   or general.alpha or 1.0

    local LSM = LibStub("LibSharedMedia-3.0", true)
    local fontFace = "Fonts\\FRIZQT__.TTF" -- fallback
    if LSM and faceKey then
        local fetched = LSM:Fetch("font", faceKey)
        if fetched then fontFace = fetched end
    end

    local fontSize = tonumber(sizeVal) or 18
    local outlineFlag = ZSBT.OUTLINE_STYLES[outlineKey] or "OUTLINE"
    local fontAlpha = tonumber(alphaVal) or 1.0

    return fontFace, fontSize, outlineFlag, fontAlpha
end

-- Test-view resolution: an np-anchored area previews through its
-- nameplate settings (geometry/font/anim) anchored on the mock plate.
-- gateOnCtx = only when the Settings-For context is "nameplate" (Test
-- Selected/Crit follow the edited view); gateOnCtx = false previews the
-- plate stream whenever the np editor is open (Test All). Returns the
-- view to fire through plus the plate to anchor to (nil = screen).
local function TestAreaView(area, gateOnCtx)
    if npEditorActive and mockPlate and mockPlate:IsShown()
        and ZSBT.IsNpAnchored and ZSBT.IsNpAnchored(area)
        and (not gateOnCtx
             or (ZSBT.GetNpEditContext and ZSBT.GetNpEditContext() == "nameplate")) then
        return ZSBT.NpAreaView(area), mockPlate
    end
    return area, nil
end


------------------------------------------------------------------------
-- Resolve a unit token to its live nameplate frame. Direct lookup first;
-- when the token maps to no plate ("softenemy", "targettarget", recycled
-- slots) scan every live plate and match by unit identity — the same mob
-- reports wounds under many alias tokens, so identity beats token shape.
------------------------------------------------------------------------
ZSBT.ResolveUnitNamePlate = function(u)
    if type(u) ~= "string" or u == "" then return nil end
    local getNP = C_NamePlate and C_NamePlate.GetNamePlateForUnit
    if type(getNP) ~= "function" then return nil end
    local ok, npf = pcall(getNP, u)
    if ok and npf and type(npf.GetObjectType) == "function" then
        return npf
    end
    local all = C_NamePlate.GetNamePlates
    if type(all) ~= "function" or type(UnitIsUnit) ~= "function" then
        return nil
    end
    local okL, list = pcall(all)
    if not (okL and type(list) == "table") then return nil end
    for _, pf in ipairs(list) do
        -- Blizzard plates expose namePlateUnitToken; custom-client
        -- plates may name the same field unitToken.
        local tok = pf.namePlateUnitToken or pf.unitToken
        if type(tok) == "string" then
            local okU, same = pcall(UnitIsUnit, tok, u)
            if okU and same == true then return pf end
        end
    end
    return nil
end

-- Nameplate attach presets: [box edge] -> [plate edge]. npAnchor picks
-- the pair; xOffset/yOffset are interpreted relative to it.
ZSBT.NP_ANCHOR_POINTS = {
    above = { "BOTTOM", "TOP" },
    below = { "TOP", "BOTTOM" },
    over  = { "CENTER", "CENTER" },
    left  = { "RIGHT", "LEFT" },
    right = { "LEFT", "RIGHT" },
}

------------------------------------------------------------------------
-- Nameplate settings model. A plate-anchored area keeps TWO independent
-- setting sets: the area's own fields drive the screen (fallback)
-- stream, area.np drives the stream drawn on nameplates. Neither reads
-- the other — editing one never moves or restyles the other.
------------------------------------------------------------------------
local NP_DEFAULTS = {
    xOffset = 0, yOffset = 6, width = 140, height = 160,
    npAnchor = "above", npMatchWidth = true,
    direction = "Up", animation = "Straight", alignment = "Center",
    animSpeed = 1,
}
local NP_KEYS = {
    xOffset = true, yOffset = true, width = true, height = true,
    npAnchor = true, npMatchWidth = true,
    direction = true, animation = true, alignment = true, animSpeed = true,
    fireworksOrigin = true, parabolaSide = true, parabolaIntensity = true,
    waterfallStyle = true, font = true,
}
ZSBT.NP_AREA_DEFAULTS = NP_DEFAULTS

-- Returns area.np, creating and seeding it on first use. The font is
-- copied (not referenced) from the screen settings so the plate stream
-- starts out looking familiar but is independent from then on.
function ZSBT.EnsureAreaNp(area)
    if type(area) ~= "table" then return nil end
    local np = area.np
    if type(np) ~= "table" then
        np = {}
        for k, v in pairs(NP_DEFAULTS) do np[k] = v end
        if type(area.font) == "table" then
            local f = {}
            for k, v in pairs(area.font) do f[k] = v end
            np.font = f
        end
        area.np = np
    end
    return np
end

-- Read-only view of an area with its nameplate settings on top. Cached
-- per area (weak keys) so the hot emit path allocates nothing.
local npViewCache = setmetatable({}, { __mode = "k" })
function ZSBT.NpAreaView(area)
    local v = npViewCache[area]
    if v then return v end
    v = setmetatable({ _npView = true, _npBase = area }, {
        __index = function(_, k)
            if NP_KEYS[k] then
                local np = area.np
                local val = nil
                if type(np) == "table" then val = np[k] end
                if val == nil then val = NP_DEFAULTS[k] end
                return val
            end
            return area[k]
        end,
    })
    npViewCache[area] = v
    return v
end

-- True when an area streams onto nameplates ("hits"; legacy "target").
function ZSBT.IsNpAnchored(area)
    local m = type(area) == "table" and area.anchorMode or nil
    return m == "hits" or m == "target"
end

-- Only OUTGOING hits (the player's and the pet's damage/heals/misses on
-- other units) may land on a nameplate. Incoming, pet-incoming,
-- notifications and anything untagged always stay on screen.
function ZSBT.IsOutgoingMeta(meta)
    if type(meta) ~= "table" then return false end
    return meta.stream == "outgoing" or meta.kind == "pet" or meta.kind == "pet_heal"
end

-- True when at least one outgoing event type routes into this area —
-- only those areas can usefully anchor to nameplates.
function ZSBT.AreaReceivesOutgoing(name)
    local p = ZSBT.db and ZSBT.db.profile
    if not p or type(name) ~= "string" then return false end
    local o = type(p.outgoing) == "table" and p.outgoing or {}
    local dmg = (type(o.damage) == "table" and o.damage.scrollArea) or "Outgoing"
    local heal = (type(o.healing) == "table" and o.healing.scrollArea) or "Outgoing"
    local miss = (type(o.misses) == "table" and o.misses.scrollArea) or dmg
    if name == dmg or name == heal or name == miss then return true end
    for _, k in ipairs({ "crits", "critDamage", "critHealing" }) do
        local c = o[k]
        if type(c) == "table" and c.enabled == true and c.scrollArea == name then return true end
    end
    local pets = type(p.pets) == "table" and p.pets or {}
    local pa = pets.scrollArea or "Outgoing"
    if name == pa or name == (pets.healScrollArea or pa) then return true end
    if type(pets.critDamage) == "table" and pets.critDamage.enabled == true
        and pets.critDamage.scrollArea == name then return true end
    local routing = type(p.spamControl) == "table" and p.spamControl.routing or nil
    if type(routing) == "table" and routing.spellRulesDefaultArea == name then return true end
    local sr = ZSBT.db.char and ZSBT.db.char.spamControl and ZSBT.db.char.spamControl.spellRules
    if type(sr) == "table" then
        for _, rule in pairs(sr) do
            if type(rule) == "table" and rule.enabled ~= false and rule.scrollArea == name then
                return true
            end
        end
    end
    return false
end

-- Which nameplate (if any) this emit should land on. Order: the plate
-- captured when the wound arrived -> the event's unit -> current target.
-- Hits on the player/pet with no own plate stay on screen.
-- The "current target" fallback only fits damage/miss metas (their unit
-- is the victim; an unresolvable token is usually a target alias). A heal
-- lands on the HEALED unit — an ally with no plate (instances suppress
-- friendly plates) must stay on screen, never borrow the enemy's.
function ZSBT.ResolveAreaPlate(area, meta)
    if not ZSBT.IsNpAnchored(area) then return nil end
    local npFor = ZSBT.ResolveUnitNamePlate
    if type(npFor) ~= "function" then return nil end
    local mp = type(meta) == "table" and meta.anchorPlate or nil
    if type(mp) == "table" and type(mp.IsShown) == "function" then
        local ok, shown = pcall(mp.IsShown, mp)
        if ok and shown == true then return mp end
    end
    local unit = type(meta) == "table" and meta.unit or nil
    if not (ZSBT.IsSafeString and ZSBT.IsSafeString(unit)) then unit = nil end
    if unit then
        local f = npFor(unit)
        if f then return f end
        if unit == "player" or unit == "pet" then return nil end
    end
    local kind = type(meta) == "table" and meta.kind or nil
    if kind == "heal" or kind == "pet_heal" then return nil end
    return npFor("target")
end

-- Box size + attach points for a nameplate view on a given plate.
function ZSBT.NameplateAnchorLayout(view, plate)
    local w = tonumber(view.width) or NP_DEFAULTS.width
    local h = tonumber(view.height) or NP_DEFAULTS.height
    if view.npMatchWidth ~= false and plate then
        local pw = (plate.GetWidth and plate:GetWidth()) or 0
        if pw > 0 then w = pw end
    end
    local pair = ZSBT.NP_ANCHOR_POINTS[view.npAnchor or "above"] or ZSBT.NP_ANCHOR_POINTS.above
    return w, h, pair[1], pair[2]
end

-- Screen layout (unlock editor + screen streams): always the area's own
-- geometry, centered on UIParent. Never touches a nameplate.
local function ApplyAreaAnchor(frame, area)
    frame:ClearAllPoints()
    frame:SetSize(tonumber(area.width) or 100, tonumber(area.height) or 200)
    frame:SetPoint("CENTER", UIParent, "CENTER",
        tonumber(area.xOffset) or 0, tonumber(area.yOffset) or 0)
end
ZSBT.ApplyScrollAreaAnchor = ApplyAreaAnchor

------------------------------------------------------------------------
-- Feature A: Unlock/Lock Mode
------------------------------------------------------------------------

-- Diffuse gold glow for the selected area: concentric soft rings with a
-- faint fill, plus a slow alpha pulse. Plain textures/backdrops so it
-- renders on every client — no glow-library assets needed.
local function CreateSelGlow(parent)
    local g = CreateFrame("Frame", nil, parent)
    g:SetAllPoints(parent)
    g:SetFrameLevel(parent:GetFrameLevel() + 8)
    for i = 1, 4 do
        local pad = i * 2
        local r = CreateFrame("Frame", nil, g, "BackdropTemplate")
        r:SetPoint("TOPLEFT", -pad, pad)
        r:SetPoint("BOTTOMRIGHT", pad, -pad)
        r:SetBackdrop({
            bgFile = "Interface\\Buttons\\WHITE8X8",
            edgeFile = "Interface\\Buttons\\WHITE8X8",
            edgeSize = 2,
        })
        r:SetBackdropColor(1, 0.82, 0, 0.02)
        r:SetBackdropBorderColor(1, 0.82, 0, 0.46 - i * 0.09)
    end
    g.pulse = g:CreateAnimationGroup()
    g.pulse:SetLooping("BOUNCE")
    local a = g.pulse:CreateAnimation("Alpha")
    a:SetFromAlpha(0.6)
    a:SetToAlpha(1.0)
    a:SetDuration(0.7)
    g:Hide()
    return g
end

------------------------------------------------------------------------
-- CreateAreaFrame: Build a single visualization frame for one scroll area
-- @param areaName  (string) Name of the scroll area
-- @param areaData  (table)  Scroll area config {xOffset, yOffset, width, height, ...}
-- @param colorIdx  (number) Index into AREA_COLORS (1-based, wraps)
-- @return frame    (Frame)  The created visualization frame
------------------------------------------------------------------------
local function CreateAreaFrame(areaName, areaData, colorIdx)
    local color = AREA_COLORS[((colorIdx - 1) % #AREA_COLORS) + 1]

    -- Create the frame anchored to screen center (UIParent CENTER)
    local frame = CreateFrame("Frame", "ZSBT_AreaViz_" .. areaName, UIParent,
        "BackdropTemplate")
    frame:SetSize(areaData.width, areaData.height)
    frame:SetPoint("CENTER", UIParent, "CENTER", areaData.xOffset, areaData.yOffset)
    -- Keep frames above the config window while unlocked (new areas must be visible immediately)
    frame:SetFrameStrata("FULLSCREEN_DIALOG")
    frame:SetFrameLevel(1000)

    -- Semi-transparent colored backdrop with rounded corners
    frame:SetBackdrop({
        bgFile   = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        edgeSize = 16,  -- Minimum size for rounded border texture
        insets   = { left = 16, right = 16, top = 16, bottom = 16 },
    })
    frame:SetBackdropColor(color.r, color.g, color.b, color.a)
    frame:SetBackdropBorderColor(color.r, color.g, color.b, BORDER_ALPHA)

    -- Area name label (centered in frame)
    local label = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    label:SetPoint("CENTER", frame, "CENTER", 0, 0)
    if ZSBT.IsNpAnchored(areaData) then
        label:SetText(areaName .. "\n|cFFAAAAAA" .. L["(screen fallback)"] .. "|r")
    else
        label:SetText(areaName)
    end
    label:SetTextColor(1, 1, 1, 0.9)

    -- Offset readout below the name (updates during drag)
    local offsetLabel = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    offsetLabel:SetPoint("TOP", label, "BOTTOM", 0, -4)
    offsetLabel:SetTextColor(0.8, 0.8, 0.8, 0.8)
    offsetLabel:SetText(string.format(L["X: %d  Y: %d"], areaData.xOffset, areaData.yOffset))
    frame.offsetLabel = offsetLabel

    -- Selected marker: gold tag above the frame, shown by
    -- UpdateSelectedAreaVisual when the options panel selection matches.
    local selTag = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    selTag:SetPoint("BOTTOM", frame, "TOP", 0, 4)
    selTag:SetTextColor(1.0, 0.82, 0.0, 1)
    selTag:SetText(L["▼ Selected"])
    selTag:Hide()
    frame.selTag = selTag
    frame.selGlow = CreateSelGlow(frame)

    -- Make the frame draggable
    frame:SetMovable(true)
    if frame.SetResizable then
        frame:SetResizable(true)
    end
    local minW = (ZSBT and ZSBT.SCROLL_WIDTH_MIN) or 50
    local minH = (ZSBT and ZSBT.SCROLL_HEIGHT_MIN) or 50
    local maxW = (ZSBT and ZSBT.SCROLL_WIDTH_MAX) or 800
    local maxH = (ZSBT and ZSBT.SCROLL_HEIGHT_MAX) or 800
    if frame.SetResizeBounds then
        frame:SetResizeBounds(minW, minH, maxW, maxH)
    else
        if frame.SetMinResize then frame:SetMinResize(minW, minH) end
        if frame.SetMaxResize then frame:SetMaxResize(maxW, maxH) end
    end
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")

    -- Store references for drag handler
    frame.areaName = areaName

    frame:SetScript("OnMouseDown", function(self)
        if ZSBT and ZSBT.SetSelectedScrollArea and self and self.areaName then
            -- Screen frame edits the screen (fallback) settings view.
            ZSBT.SetSelectedScrollArea(self.areaName, "screen")
        end
    end)

    frame:SetScript("OnDragStart", function(self)
        self:StartMoving()
    end)

    frame:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()

        -- Calculate new offset from UIParent CENTER
        local centerX = UIParent:GetWidth() / 2
        local centerY = UIParent:GetHeight() / 2
        local frameX = self:GetLeft() + (self:GetWidth() / 2)
        local frameY = self:GetBottom() + (self:GetHeight() / 2)

        local newXOffset = math.floor(frameX - centerX + 0.5)
        local newYOffset = math.floor(frameY - centerY + 0.5)

        newXOffset, newYOffset = snapOffsets(newXOffset, newYOffset)

        -- Clamp to slider range
        newXOffset = math.max(ZSBT.SCROLL_OFFSET_MIN,
                     math.min(ZSBT.SCROLL_OFFSET_MAX, newXOffset))
        newYOffset = math.max(ZSBT.SCROLL_OFFSET_MIN,
                     math.min(ZSBT.SCROLL_OFFSET_MAX, newYOffset))

        -- Update the saved profile data
        local area = ZSBT.db.profile.scrollAreas[self.areaName]
        if area then
            area.xOffset = newXOffset
            area.yOffset = newYOffset
        end

        -- Snap the frame to the clamped position (in case we clamped)
        self:ClearAllPoints()
        self:SetPoint("CENTER", UIParent, "CENTER", newXOffset, newYOffset)

        -- Update the offset readout label immediately
        if self.offsetLabel then
            self.offsetLabel:SetText(string.format(L["X: %d  Y: %d"],
                newXOffset, newYOffset))
        end

        -- Notify AceConfig to refresh sliders if the config dialog is open
        LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
    end)

    -- Optional resize grip (bottom-right)
    local grip = CreateFrame("Button", nil, frame)
    grip:SetSize(16, 16)
    grip:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -2, 2)
    grip:SetFrameLevel(frame:GetFrameLevel() + 5)
    grip:EnableMouse(true)
    grip:RegisterForClicks("LeftButtonDown", "LeftButtonUp")
    local tex = grip:CreateTexture(nil, "OVERLAY")
    tex:SetAllPoints(grip)
    tex:SetTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    grip.tex = tex

    -- Delta-based sizing (same pattern as the nameplate boxes): pull
    -- right = wider, pull down = taller, TOPLEFT stays pinned.
    -- StartSizing is avoided deliberately — its interactive mode keeps
    -- tracking the cursor if the release lands off the 16px grip, which
    -- read as the frame "jumping around" on later clicks. The OnUpdate
    -- also self-terminates on release for the same reason.
    local function commitResize()
        local w, h = frame:GetSize()
        w = math.floor((tonumber(w) or 0) + 0.5)
        h = math.floor((tonumber(h) or 0) + 0.5)
        local minW2 = (ZSBT and ZSBT.SCROLL_WIDTH_MIN) or 50
        local minH2 = (ZSBT and ZSBT.SCROLL_HEIGHT_MIN) or 50
        local maxW2 = (ZSBT and ZSBT.SCROLL_WIDTH_MAX) or 800
        local maxH2 = (ZSBT and ZSBT.SCROLL_HEIGHT_MAX) or 800
        w = math.max(minW2, math.min(maxW2, w))
        h = math.max(minH2, math.min(maxH2, h))
        frame:SetSize(w, h)

        local area = ZSBT.db.profile.scrollAreas[frame.areaName]
        if area then
            area.width = w
            area.height = h
            -- Sizing grew the rect from TOPLEFT — recompute the CENTER
            -- offset so the area doesn't drift on the next refresh.
            local cx = UIParent:GetWidth() / 2
            local cy = UIParent:GetHeight() / 2
            local fx = (frame:GetLeft() or cx) + w / 2
            local fy = (frame:GetBottom() or cy) + h / 2
            local nx = math.floor(fx - cx + 0.5)
            local ny = math.floor(fy - cy + 0.5)
            nx, ny = snapOffsets(nx, ny)
            nx = math.max(ZSBT.SCROLL_OFFSET_MIN, math.min(ZSBT.SCROLL_OFFSET_MAX, nx))
            ny = math.max(ZSBT.SCROLL_OFFSET_MIN, math.min(ZSBT.SCROLL_OFFSET_MAX, ny))
            area.xOffset = nx
            area.yOffset = ny
            frame:ClearAllPoints()
            frame:SetPoint("CENTER", UIParent, "CENTER", nx, ny)
            if frame.offsetLabel then
                frame.offsetLabel:SetText(string.format(L["X: %d  Y: %d"], nx, ny))
            end
        end
        LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
    end

    grip:SetScript("OnMouseDown", function(_, button)
        if button ~= "LeftButton" then return end
        local l0, t0 = frame:GetLeft(), frame:GetTop()
        local w0, h0 = frame:GetWidth(), frame:GetHeight()
        if not (l0 and t0 and w0 and h0) then return end
        -- Pin the top-left corner once: TOPLEFT needs the TOP edge
        -- (GetBottom would drop the frame by its own height). From here
        -- SetSize grows the rect down-right under the cursor.
        frame:ClearAllPoints()
        frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", l0, t0)
        local sc = frame:GetEffectiveScale() or 1
        local cx0, cy0 = GetCursorPosition()
        cx0, cy0 = cx0 / sc, cy0 / sc
        local minW = (ZSBT and ZSBT.SCROLL_WIDTH_MIN) or 50
        local minH = (ZSBT and ZSBT.SCROLL_HEIGHT_MIN) or 50
        local maxW = (ZSBT and ZSBT.SCROLL_WIDTH_MAX) or 800
        local maxH = (ZSBT and ZSBT.SCROLL_HEIGHT_MAX) or 800
        grip:SetScript("OnUpdate", function()
            if not IsMouseButtonDown("LeftButton") then
                grip:SetScript("OnUpdate", nil)
                commitResize()
                return
            end
            local cx, cy = GetCursorPosition()
            cx, cy = cx / sc, cy / sc
            local w = math.floor(math.max(minW, math.min(maxW, w0 + (cx - cx0))) + 0.5)
            local h = math.floor(math.max(minH, math.min(maxH, h0 + (cy0 - cy))) + 0.5)
            frame:SetSize(w, h)
        end)
    end)
    grip:SetScript("OnMouseUp", function(_, button)
        if button ~= "LeftButton" then return end
        if grip:GetScript("OnUpdate") then
            grip:SetScript("OnUpdate", nil)
            commitResize()
        end
    end)

    frame:Show()
    return frame
end

------------------------------------------------------------------------
-- Nameplate layout editor
--
-- A dedicated editing screen for plate-anchored scroll areas: the config
-- window steps aside, a mock nameplate appears (sized from a live plate
-- when one exists), and every plate-anchored area gets an outlined box
-- attached to it using its NAMEPLATE settings (area.np). Boxes drag to
-- set the offset from the attach edge and resize from the corner grip.
-- Everything is drawn with plain textures so it renders on every client.
------------------------------------------------------------------------
local function Outline(frame, r, g, b, fillA, edge)
    edge = edge or 2
    local bg = frame:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(frame)
    bg:SetColorTexture(r, g, b, fillA)
    local function line()
        local t = frame:CreateTexture(nil, "BORDER")
        t:SetColorTexture(r, g, b, 1)
        return t
    end
    local top, bot, lef, rig = line(), line(), line(), line()
    top:SetPoint("TOPLEFT"); top:SetPoint("TOPRIGHT"); top:SetHeight(edge)
    bot:SetPoint("BOTTOMLEFT"); bot:SetPoint("BOTTOMRIGHT"); bot:SetHeight(edge)
    lef:SetPoint("TOPLEFT"); lef:SetPoint("BOTTOMLEFT"); lef:SetWidth(edge)
    rig:SetPoint("TOPRIGHT"); rig:SetPoint("BOTTOMRIGHT"); rig:SetWidth(edge)
    frame._bg = bg
end

-- Plate size: copy a live nameplate's frame size when one is up, so the
-- attach math in the editor matches what real plates do.
local function LivePlateSize()
    local all = C_NamePlate and C_NamePlate.GetNamePlates
    if type(all) == "function" then
        local ok, list = pcall(all)
        if ok and type(list) == "table" and list[1] then
            local okS, w, h = pcall(list[1].GetSize, list[1])
            if okS and type(w) == "number" and w > 20 and type(h) == "number" and h > 4 then
                return w, h
            end
        end
    end
    return 178, 32
end

local function CreateMockNameplate()
    local w, h = LivePlateSize()
    -- Live plate frames are much taller than their visible chrome (the
    -- hitbox includes dead space); clamp the mock so the drawn bounds
    -- look like an actual nameplate.
    h = math.min(h, 40)
    local f = CreateFrame("Frame", nil, UIParent)
    f:SetSize(w, h)
    f:SetFrameStrata("FULLSCREEN_DIALOG")
    f:SetFrameLevel(1010)
    f:SetClampedToScreen(true)

    local pos = ZSBT.db.profile.npEditorPlatePos
    local px = (type(pos) == "table" and tonumber(pos.x)) or 0
    local py = (type(pos) == "table" and tonumber(pos.y)) or -60
    f:SetPoint("CENTER", UIParent, "CENTER", px, py)

    -- Faint frame bounds (what the attach math uses) + a nameplate-style
    -- health bar and name inside it.
    Outline(f, 1, 1, 1, 0.06, 1)
    local barW = math.min(w - 8, 140)
    local barBg = f:CreateTexture(nil, "ARTWORK")
    barBg:SetSize(barW, 10)
    barBg:SetPoint("BOTTOM", f, "BOTTOM", 0, 6)
    barBg:SetColorTexture(0, 0, 0, 0.85)
    local bar = f:CreateTexture(nil, "ARTWORK", nil, 1)
    bar:SetPoint("TOPLEFT", barBg, "TOPLEFT", 1, -1)
    bar:SetPoint("BOTTOMLEFT", barBg, "BOTTOMLEFT", 1, 1)
    bar:SetWidth((barW - 2) * 0.72)
    bar:SetTexture("Interface\\TargetingFrame\\UI-StatusBar")
    bar:SetVertexColor(0.85, 0.12, 0.10, 1)
    local name = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    name:SetPoint("BOTTOM", barBg, "TOP", 0, 2)
    name:SetText(L["Mock Nameplate"])
    name:SetTextColor(1, 0.25, 0.2, 1)

    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self) self:StartMoving() end)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local cx, cy = self:GetCenter()
        local ux, uy = UIParent:GetCenter()
        local nx = math.floor(cx - ux + 0.5)
        local ny = math.floor(cy - uy + 0.5)
        ZSBT.db.profile.npEditorPlatePos = { x = nx, y = ny }
        self:ClearAllPoints()
        self:SetPoint("CENTER", UIParent, "CENTER", nx, ny)
    end)
    return f
end

-- Screen position of a named edge point on a frame.
local function EdgePos(frame, pt)
    local l, b = frame:GetLeft(), frame:GetBottom()
    local w, h = frame:GetWidth(), frame:GetHeight()
    if not (l and b and w and h) then return 0, 0 end
    local cx, cy = l + w / 2, b + h / 2
    if pt == "TOP" then return cx, b + h
    elseif pt == "BOTTOM" then return cx, b
    elseif pt == "LEFT" then return l, cy
    elseif pt == "RIGHT" then return l + w, cy
    end
    return cx, cy
end

-- Which plate edge a dropped box belongs to: fully above / below / beside
-- the plate pins that edge; anything overlapping the plate centers on it.
local function PickNpAttach(box, plate)
    local bl, bb = box:GetLeft(), box:GetBottom()
    local pl, pb = plate:GetLeft(), plate:GetBottom()
    if not (bl and bb and pl and pb) then return "above" end
    local br, bt = bl + box:GetWidth(), bb + box:GetHeight()
    local pr, pt = pl + plate:GetWidth(), pb + plate:GetHeight()
    if bb >= pt - 4 then return "above" end
    if bt <= pb + 4 then return "below" end
    if br <= pl + 4 then return "left" end
    if bl >= pr - 4 then return "right" end
    return "over"
end

local NP_ATTACH_LABEL = {
    above = "Above plate", below = "Below plate", over = "Overlapping plate",
    left = "Left of plate", right = "Right of plate",
}

local function LayoutNpBox(box)
    local area = ZSBT.db.profile.scrollAreas[box.areaName]
    if not (area and mockPlate) then return end
    local view = ZSBT.NpAreaView(area)
    local w, h, bp, pp = ZSBT.NameplateAnchorLayout(view, mockPlate)
    local x, y = tonumber(view.xOffset) or 0, tonumber(view.yOffset) or 0
    box:ClearAllPoints()
    box:SetSize(w, h)
    box:SetPoint(bp, mockPlate, pp, x, y)
    if box.info then
        box.info:SetText(string.format("%s\nX %d  Y %d   %d x %d",
            L[NP_ATTACH_LABEL[view.npAnchor] or "Above plate"],
            x, y, math.floor(w + 0.5), math.floor(h + 0.5)))
    end
end

local function MakeNpEditorBox(areaName, colorIdx)
    local c = AREA_COLORS[((colorIdx - 1) % #AREA_COLORS) + 1]
    -- Same chrome as the screen-area frames: translucent color fill +
    -- rounded tooltip border, name centered, info under it.
    local box = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
    box:SetSize(140, 160)
    box:SetFrameStrata("FULLSCREEN_DIALOG")
    box:SetFrameLevel(1020 + colorIdx * 5)
    box:SetClampedToScreen(true)
    box:SetBackdrop({
        bgFile   = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        edgeSize = 16,
        insets   = { left = 16, right = 16, top = 16, bottom = 16 },
    })
    box:SetBackdropColor(c.r, c.g, c.b, c.a)
    box:SetBackdropBorderColor(c.r, c.g, c.b, BORDER_ALPHA)
    box.areaName = areaName

    local label = box:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    label:SetPoint("CENTER", box, "CENTER", 0, 0)
    label:SetText(areaName .. "\n|cFFAAAAAA" .. L["(nameplate)"] .. "|r")
    label:SetTextColor(1, 1, 1, 0.9)
    local info = box:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    info:SetPoint("TOP", label, "BOTTOM", 0, -4)
    info:SetTextColor(0.8, 0.8, 0.8, 0.8)
    box.info = info

    local selTag = box:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    selTag:SetPoint("BOTTOM", box, "TOP", 0, 4)
    selTag:SetTextColor(1.0, 0.82, 0.0, 1)
    selTag:SetText(L["▼ Selected"])
    selTag:Hide()
    box.selTag = selTag
    box.selGlow = CreateSelGlow(box)

    box:SetMovable(true)
    box:EnableMouse(true)
    box:RegisterForDrag("LeftButton")
    box:SetScript("OnMouseDown", function(self)
        if ZSBT.SetSelectedScrollArea then
            -- Nameplate box edits the nameplate settings view.
            ZSBT.SetSelectedScrollArea(self.areaName, "nameplate")
        end
    end)
    box:SetScript("OnDragStart", function(self) self:StartMoving() end)
    box:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local area = ZSBT.db.profile.scrollAreas[self.areaName]
        if area and mockPlate then
            local np = ZSBT.EnsureAreaNp(area)
            np.npAnchor = PickNpAttach(self, mockPlate)
            local _, _, bp, pp = ZSBT.NameplateAnchorLayout(ZSBT.NpAreaView(area), mockPlate)
            local bx, by = EdgePos(self, bp)
            local px, py = EdgePos(mockPlate, pp)
            np.xOffset = math.floor(bx - px + 0.5)
            np.yOffset = math.floor(by - py + 0.5)
        end
        LayoutNpBox(self)
        LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
    end)

    -- Resize grip bottom-right, same as the screen-area frames. Button so
    -- the click can't also start the box's drag; delta-tracked sizing
    -- keeps the edge pinned to the plate from moving.
    local grip = CreateFrame("Button", nil, box)
    grip:SetSize(16, 16)
    grip:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", -2, 2)
    grip:SetFrameLevel(box:GetFrameLevel() + 3)
    grip:EnableMouse(true)
    grip:RegisterForClicks("LeftButtonDown", "LeftButtonUp")
    local gtex = grip:CreateTexture(nil, "OVERLAY")
    gtex:SetAllPoints(grip)
    gtex:SetTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    grip.tex = gtex
    box.grip = grip
    grip:SetScript("OnEnter", function() gtex:SetTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight") end)
    grip:SetScript("OnLeave", function() gtex:SetTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up") end)
    grip:SetScript("OnMouseDown", function(_, button)
        if button ~= "LeftButton" or not mockPlate then return end
        local area = ZSBT.db.profile.scrollAreas[box.areaName]
        if not area then return end
        local np = ZSBT.EnsureAreaNp(area)
        np.npMatchWidth = false
        -- Delta-based sizing from the fixed bottom-right grip: pull right
        -- = wider, pull down = taller. The pinned edge is re-anchored by
        -- LayoutNpBox each tick, so absolute cursor math can't measure
        -- the free dimension — deltas can. Center-pinned boxes grow
        -- symmetric, so the delta doubles.
        local sc = box:GetEffectiveScale() or 1
        local cx0, cy0 = GetCursorPosition()
        cx0, cy0 = cx0 / sc, cy0 / sc
        local w0 = box:GetWidth() or 100
        local h0 = box:GetHeight() or 100
        local _, _, bp = ZSBT.NameplateAnchorLayout(ZSBT.NpAreaView(area), mockPlate)
        local sym = (bp == "CENTER") and 2 or 1
        grip:SetScript("OnUpdate", function()
            local cx, cy = GetCursorPosition()
            cx, cy = cx / sc, cy / sc
            np.width = math.floor(math.max(30, math.min(800,
                w0 + (cx - cx0) * sym)) + 0.5)
            np.height = math.floor(math.max(30, math.min(800,
                h0 + (cy0 - cy) * sym)) + 0.5)
            LayoutNpBox(box)
        end)
    end)
    grip:SetScript("OnMouseUp", function()
        grip:SetScript("OnUpdate", nil)
        LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
    end)
    return box
end

-- Keep the gold "▼ Selected" tags in sync with the options selection —
-- covers both screen frames and nameplate-editor boxes.
local function SetSelGlowVisible(g, on)
    if not g then return end
    if on then
        g:Show()
        if g.pulse then g.pulse:Play() end
    else
        if g.pulse then g.pulse:Stop() end
        g:Hide()
    end
end

-- Which editor view the selected np-anchored area is being edited in:
-- the glow/tag belong on that representation only, never both.
local function SelViewIsNameplate(name)
    local area = ZSBT.db and ZSBT.db.profile
        and ZSBT.db.profile.scrollAreas and ZSBT.db.profile.scrollAreas[name]
    if not (ZSBT.IsNpAnchored and ZSBT.IsNpAnchored(area)) then return false end
    local ctx = ZSBT.GetNpEditContext and ZSBT.GetNpEditContext()
    return ctx ~= "screen"
end

function ZSBT.UpdateSelectedAreaVisual()
    local sel = ZSBT.GetSelectedScrollArea and ZSBT.GetSelectedScrollArea()
    for name, f in pairs(activeFrames) do
        -- Screen frame glows when selected AND the edited view is screen
        -- (non-anchored areas always edit the screen view).
        local on = (name == sel) and not SelViewIsNameplate(name)
        if f.selTag then f.selTag:SetShown(on) end
        SetSelGlowVisible(f.selGlow, on)
    end
    for name, b in pairs(npEditorBoxes) do
        local on = (name == sel) and SelViewIsNameplate(name)
        if b.selTag then b.selTag:SetShown(on) end
        SetSelGlowVisible(b.selGlow, on)
    end
end

function ZSBT.RefreshNameplateEditor()
    if not npEditorActive then return end
    for _, box in pairs(npEditorBoxes) do LayoutNpBox(box) end
end

function ZSBT.ShowNameplateEditor()
    ZSBT.HideNameplateEditor()
    local areas = ZSBT.db and ZSBT.db.profile and ZSBT.db.profile.scrollAreas
    if not areas then return end
    npEditorActive = true

    mockPlate = CreateMockNameplate()
    mockPlate:Show()

    local names = {}
    for areaName, areaData in pairs(areas) do
        if ZSBT.IsNpAnchored(areaData) then
            names[#names + 1] = areaName
        end
    end
    table.sort(names)
    for i, areaName in ipairs(names) do
        ZSBT.EnsureAreaNp(areas[areaName])
        local box = MakeNpEditorBox(areaName, i)
        npEditorBoxes[areaName] = box
        LayoutNpBox(box)
        box:Show()
    end
    if #names == 0 then
        Addon:Print(L["No scroll areas are anchored to nameplates. Set an area's Anchor to Target nameplate first."])
    end
    navRefreshLabels()
    ZSBT.UpdateSelectedAreaVisual()
end

function ZSBT.HideNameplateEditor()
    npEditorActive = false
    for _, box in pairs(npEditorBoxes) do
        box:Hide()
        box:SetParent(recyclingBin)
    end
    wipe(npEditorBoxes)
    if mockPlate then
        mockPlate:Hide()
        mockPlate:SetParent(recyclingBin)
        mockPlate = nil
    end
    navRefreshLabels()
end

function ZSBT.IsNameplateEditorOpen()
    return npEditorActive == true
end

------------------------------------------------------------------------
-- ShowScrollAreaFrames: Create and display visualization frames for all
-- configured scroll areas. Called when user clicks "Unlock Scroll Areas".
------------------------------------------------------------------------
function ZSBT.ShowScrollAreaFrames()
    -- Clean up any existing frames first
    ZSBT.HideScrollAreaFrames()
    if ZSBT.HideNameplateEditor then ZSBT.HideNameplateEditor() end

    if not ZSBT.db or not ZSBT.db.profile or not ZSBT.db.profile.scrollAreas then
        return
    end

    local colorIdx = 0
    for areaName, areaData in pairs(ZSBT.db.profile.scrollAreas) do
        colorIdx = colorIdx + 1
        local frame = CreateAreaFrame(areaName, areaData, colorIdx)
        activeFrames[areaName] = frame
    end

    isUnlocked = true
    ensureNavBar()
    navRefreshLabels()
    navBar:Show()
    applyGridVisibility()
    ZSBT.UpdateSelectedAreaVisual()
    Addon:Print(L["Scroll areas unlocked. Drag to reposition."])
end

------------------------------------------------------------------------
-- RefreshScrollAreaFrames: Reconcile active visualization frames with
-- current profile scrollAreas without requiring a lock/unlock cycle.
-- Called after create/delete while unlocked.
------------------------------------------------------------------------
function ZSBT.RefreshScrollAreaFrames()
    if not isUnlocked or not ZSBT.db or not ZSBT.db.profile or not ZSBT.db.profile.scrollAreas then
        return
    end

    local areas = ZSBT.db.profile.scrollAreas

    -- Remove frames that no longer exist
    for areaName, frame in pairs(activeFrames) do
        if not areas[areaName] then
            frame:Hide()
            frame:SetParent(recyclingBin)
            activeFrames[areaName] = nil
        end
    end

    -- Add frames for newly created areas
    local colorIdx = 0
    for _ in pairs(activeFrames) do colorIdx = colorIdx + 1 end

    for areaName, areaData in pairs(areas) do
        if not activeFrames[areaName] then
            colorIdx = colorIdx + 1
            activeFrames[areaName] = CreateAreaFrame(areaName, areaData, colorIdx)
        end
    end

    ZSBT.UpdateScrollAreaFrames()
end

------------------------------------------------------------------------
-- UpdateScrollAreaFrames: Update all active visualization frames to match
-- current profile settings (size, position). Called when sliders are adjusted.
------------------------------------------------------------------------
function ZSBT.UpdateScrollAreaFrames()
    if ZSBT.RefreshNameplateEditor then ZSBT.RefreshNameplateEditor() end
    -- Anchor-mode changes also gate the nameplate-editor nav button.
    if navBar then navRefreshLabels() end
    if not isUnlocked or not ZSBT.db or not ZSBT.db.profile then
        return
    end

    for areaName, frame in pairs(activeFrames) do
        local areaData = ZSBT.db.profile.scrollAreas[areaName]
        if areaData then
            -- Update size+position via the shared anchor layout
            ZSBT.ApplyScrollAreaAnchor(frame, areaData)
            
            -- Update offset label
            if frame.offsetLabel then
                frame.offsetLabel:SetText(string.format(L["X: %d  Y: %d"],
                    areaData.xOffset, areaData.yOffset))
            end
        end
    end
end


------------------------------------------------------------------------
-- HideScrollAreaFrames: Destroy all visualization frames.
-- Called when user clicks "Lock Scroll Areas".
------------------------------------------------------------------------
function ZSBT.HideScrollAreaFrames()
    -- Stop continuous testing if active
    if isContinuousTesting then
        ZSBT.StopContinuousTesting()
    end
    if ZSBT._areaVizTicker then
        ZSBT._areaVizTicker:Cancel()
        ZSBT._areaVizTicker = nil
    end

	if navBar then
		navBar:Hide()
	end
	if gridFrame then
		gridFrame:Hide()
	end
	if ZSBT.HideNameplateEditor then
		ZSBT.HideNameplateEditor()
	end
    for areaName, frame in pairs(activeFrames) do
        frame:Hide()
        frame:SetParent(recyclingBin)  -- Release from UI hierarchy
    end
    wipe(activeFrames)

    isUnlocked = false
end

------------------------------------------------------------------------
-- IsUnlocked: Query whether scroll areas are currently in unlock mode.
-- Used by the toggle button in ConfigTabs.
------------------------------------------------------------------------
function ZSBT.IsScrollAreasUnlocked()
    return isUnlocked
end

------------------------------------------------------------------------
-- Feature B: Test Animation
------------------------------------------------------------------------
-- Forward declaration: BuildCritMeta is defined after TestScrollAreaCrit
-- but called inside it and the routed test sampler (click-time, so the
-- upvalue is already bound).
local BuildCritMeta

-- School-theme cycler for crit tests: persists across clicks so each
-- successive crit sample rotates the motif — a single queued crit would
-- otherwise re-roll fire on every press. Damage buckets only; heal
-- buckets have no auto-school mode.
local testCritSchoolIdx = 0
local TEST_SCHOOL_CYCLE = { 4, 8, 16, 32, 64 }  -- fire, nature, frost, shadow, arcane
local function NextTestSchoolMask()
    testCritSchoolIdx = testCritSchoolIdx + 1
    return TEST_SCHOOL_CYCLE[((testCritSchoolIdx - 1) % #TEST_SCHOOL_CYCLE) + 1]
end

-- Test text must read exactly like live events: amounts go through
-- FormatDisplayAmount (general.numberFormat), outgoing lines append
-- the spell name AFTER the amount only when showSpellNames is on,
-- incoming lines never carry names, pet damage labels via the
-- aggregation mode, pet-in damage takes a "-" sign and pet heals "+".
local function TestFmtAmount(n)
    if ZSBT.FormatDisplayAmount then
        local t = ZSBT.FormatDisplayAmount(n)
        if type(t) == "string" then return t end
    end
    return tostring(math.floor(n + 0.5))
end

local function TestNamedAmount(n, spellName)
    local t = TestFmtAmount(n)
    local namesOn = ZSBT.db and ZSBT.db.profile
        and ZSBT.db.profile.outgoing
        and ZSBT.db.profile.outgoing.showSpellNames == true
    if namesOn and spellName then
        t = t .. " " .. spellName
    end
    return t
end

local function TestPetPrefix()
    local pets = ZSBT.db and ZSBT.db.profile and ZSBT.db.profile.pets
    local aggMode = (pets and pets.aggregation) or "Generic"
    if type(aggMode) ~= "string" then aggMode = "Generic" end
    if aggMode:find("Spell") then
        return L["Firebolt"] or "Firebolt"
    elseif aggMode:find("Generic") then
        return L["Pet"] or "Pet"
    elseif aggMode:find("None") then
        return ""
    elseif aggMode:find("Attempt") then
        local ok, name = pcall(UnitName, "pet")
        if ok and type(name) == "string" and name ~= "" then return name end
        return L["Pet"] or "Pet"
    end
    return L["Pet"] or "Pet"
end

local function TestPetAmount(n)
    local p = TestPetPrefix()
    if p == "" then return TestFmtAmount(n) end
    return p .. " " .. TestFmtAmount(n)
end

-- Mirror the real incoming emit path (Core/Incoming_Probe): resolve the
-- kind-override crit conf (critHealing/critDamage) over incoming.crits,
-- apply its routing first, then carry the configured sticky/jiggle flags.
local function ResolveIncomingCritConf(kind)
	local incomingProf = ZSBT.db and ZSBT.db.profile and ZSBT.db.profile.incoming
	local baseCritConf = incomingProf and incomingProf.crits
	local override = nil
	if incomingProf then
		if kind == "heal" and type(incomingProf.critHealing) == "table" and incomingProf.critHealing.enabled == true then
			override = incomingProf.critHealing
		elseif kind ~= "heal" and type(incomingProf.critDamage) == "table" and incomingProf.critDamage.enabled == true then
			override = incomingProf.critDamage
		end
	end
	return override or baseCritConf, incomingProf
end

local function ApplyResolvedCritMeta(critMeta, resolved, conf)
	if resolved and resolved.enabled == true then
		if resolved.sticky ~= false then
			critMeta.stickyCrit = true
			critMeta.stickyJiggle = (resolved.stickyJiggle ~= false)
			critMeta.stickyScale = 1.12
			critMeta.stickyDurationMult = 1.25
		end
		if type(resolved.scrollArea) == "string" and resolved.scrollArea ~= "" then
			critMeta.critRouted = true
		end
	end
	if not critMeta.critRouted and conf and type(conf.critScrollArea) == "string" and conf.critScrollArea ~= "" then
		critMeta.critRouted = true
	end
end

-- Heal-crit extras that live on the critHealing bucket (both probes):
-- incoming heal crits ride the scroll path unless the bucket's critFont
-- picks an explicit anim; either stream gets the sparkle impact FX when
-- it's selected.
local function ApplyHealCritMeta(meta, stream)
	local prof = ZSBT.db and ZSBT.db.profile
	local side = (stream == "incoming") and (prof and prof.incoming) or (prof and prof.outgoing)
	local ch = type(side) == "table" and side.critHealing or nil
	if stream == "incoming" then
		local cf = type(ch) == "table" and ch.critFont or nil
		meta.critAnim = (type(cf) == "table" and cf.anim) or "Area"
		meta.critAnimExplicit = (type(cf) == "table" and cf.anim ~= nil)
		meta.critScale = (type(cf) == "table" and tonumber(cf.scale)) or 1.2
	end
	if type(ch) == "table" and ch.impactFx == true and ch.impactFxStyle == "sparkle" then
		meta.sparkle = true
	end
end

------------------------------------------------------------------------
-- TestScrollArea: Fire 3 dummy text numbers into the named scroll area.
-- Uses a 0.3s delay between each. Text uses the area's animation style,
-- direction, and alignment settings from the current profile.
-- Only works when scroll areas are unlocked.
--
-- @param areaName (string) Name of scroll area to test
------------------------------------------------------------------------
function ZSBT.TestScrollArea(areaName)
    if not areaName then
        Addon:Print(L["No scroll area selected for test."])
        return
    end

    -- Require scroll areas to be unlocked
    if not isUnlocked then
        Addon:Print(L["Scroll areas must be unlocked to test. Click 'Unlock Scroll Areas' first."])
        return
    end

    local area = ZSBT.db and ZSBT.db.profile
                  and ZSBT.db.profile.scrollAreas
                  and ZSBT.db.profile.scrollAreas[areaName]
    if not area then
        Addon:Print(L["Scroll area '"] .. areaName .. L["' not found."])
        return
    end

    -- Nameplate view: when the selected area is being edited on plates,
    -- the test fires through the np settings and lands on the mock plate.
    local viewArea, testPlate = TestAreaView(area, true)
    local fontFace, fontSize, outlineFlag, fontAlpha =
        ResolveFontForArea(areaName, testPlate ~= nil)

    -- Determine alignment anchor point
    local alignmentMap = {
        ["Left"]   = "LEFT",
        ["Center"] = "CENTER",
        ["Right"]  = "RIGHT",
    }
    local anchorH = alignmentMap[viewArea.alignment] or "CENTER"

    -- Determine scroll direction multiplier (Up = positive Y, Down = negative)
    local dirMult = (viewArea.direction == "Down") and -1 or 1

    -- Animation duration base (modified by animSpeed)
    local baseDuration = 2.0   -- seconds for full scroll
    local duration = baseDuration / (viewArea.animSpeed or 1.0)

    -- Sample the event kinds this area is actually configured to
    -- receive (routing-driven; see GetAreaTestEvents).
    local evts = ZSBT.GetAreaTestEvents and ZSBT.GetAreaTestEvents(areaName)
        or { { text = L["Fireball 1523"], color = {r = 1, g = 0.25, b = 0.25} } }

    for i, e in ipairs(evts) do
        -- Use C_Timer.After for staggered firing (0.0, 0.3, 0.6 seconds)
        C_Timer.After((i - 1) * 0.3, function()
            local meta = nil
            if e.crit and BuildCritMeta then
                meta = BuildCritMeta(
                    (e.kind == "pet" or e.kind == "pet_in_damage") and nil
                        or (e.stream or "outgoing"),
                    e.kind)
                local sc = e.stickyConf
                if sc and sc.sticky ~= false then
                    meta.stickyCrit = true
                    meta.stickyJiggle = (sc.stickyJiggle ~= false)
                    meta.stickyScale = 1.12
                    meta.stickyDurationMult = 1.25
                end
                if e.kind == "heal" then ApplyHealCritMeta(meta, e.stream) end
                if e.school then meta.school = e.school end
            end
            if testPlate then
                meta = meta or {}
                meta.anchorPlate = testPlate
            end
            ZSBT.FireTestText(e.text, viewArea, fontFace, fontSize, outlineFlag,
                              fontAlpha, anchorH, dirMult, duration, e.color, meta)
        end)
    end
end

------------------------------------------------------------------------
-- TestScrollAreaCrit: Fire crit test events into the named scroll area.
-- Uses the crit font settings for the "Pow" sticky animation.
------------------------------------------------------------------------
function ZSBT.TestScrollAreaCrit(areaName)
    if not areaName then
        Addon:Print(L["No scroll area selected for crit test."])
        return
    end

    if not isUnlocked then
        Addon:Print(L["Scroll areas must be unlocked to test. Click 'Unlock Scroll Areas' first."])
        return
    end

    local area = ZSBT.db and ZSBT.db.profile
                  and ZSBT.db.profile.scrollAreas
                  and ZSBT.db.profile.scrollAreas[areaName]
    if not area then
        Addon:Print(L["Scroll area '"] .. areaName .. L["' not found."])
        return
    end

    local viewArea, testPlate = TestAreaView(area, true)
    local fontFace, fontSize, outlineFlag, fontAlpha =
        ResolveFontForArea(areaName, testPlate ~= nil)
    local anchorH = ({["Left"] = "LEFT", ["Center"] = "CENTER", ["Right"] = "RIGHT"})[viewArea.alignment] or "CENTER"
    local dirMult = (viewArea.direction == "Down") and -1 or 1
    local duration = 2.0 / (viewArea.animSpeed or 1.0)

    -- Fire one sample per crit class that resolves to this area, with the
    -- class's own configured color/font/sticky — the same resolution the
    -- real emit probes apply (kind buckets win over the base crits conf;
    -- routing honored unless forceCritsInline scrolls crits).
    local profile = ZSBT.db and ZSBT.db.profile
    local outgoing = type(profile.outgoing) == "table" and profile.outgoing or {}
    local incoming = type(profile.incoming) == "table" and profile.incoming or {}
    local pets = type(profile.pets) == "table" and profile.pets or {}
    local forceInline = profile and profile.general and profile.general.forceCritsInline == true
    local schoolCol = ZSBT.SchoolColorFromMask

    local function outCritConf(kind)
        if kind == "heal" and type(outgoing.critHealing) == "table" then
            return outgoing.critHealing
        elseif kind ~= "heal" and type(outgoing.critDamage) == "table" then
            return outgoing.critDamage
        end
        return outgoing.crits
    end

    local function critColor(conf, schoolMask, fallback)
        local cc = type(conf) == "table" and conf.color or nil
        if type(cc) == "table" and type(cc.r) == "number"
            and type(cc.g) == "number" and type(cc.b) == "number" then
            return { r = cc.r, g = cc.g, b = cc.b }
        end
        if type(conf) == "table" and conf.useSchoolColors == true and schoolCol and schoolMask then
            return schoolCol(schoolMask) or { r = 1, g = 1, b = 1 }
        end
        return fallback
    end

    local YELLOW = { r = 1.00, g = 1.00, b = 0.00 }
    local GREEN  = { r = 0.20, g = 1.00, b = 0.40 }

    local samples = {}
    -- When a crit bucket's impact FX is school-themed (auto), the motif
    -- comes from the wound's school mask — cycle the test samples
    -- through real schools (persistent counter, so it rotates across
    -- clicks too) instead of always fire. Heal buckets have no
    -- auto-school mode; their fixed holy mask stays. fxBucket mirrors
    -- AE_StepCrack's bucket lookup.
    local function fxBucket(stream, kind)
        if kind == "pet" then return pets.critDamage end
        if kind == "pet_in_damage" then return pets.critIncoming end
        if kind == "heal" then
            return (stream == "incoming" and incoming or outgoing).critHealing
        end
        return (stream == "incoming" and incoming or outgoing).critDamage
    end
    -- legacyCritArea: incoming buckets keep a legacy per-category crit
    -- scroll-area setting that still routes in the live path.
    local function queue(text, stream, kind, conf, baseArea, color, legacyCritArea, school)
        local dest, routed = baseArea, false
        if not forceInline then
            if type(conf) == "table" and conf.enabled == true
                and type(conf.scrollArea) == "string" and conf.scrollArea ~= "" then
                dest, routed = conf.scrollArea, true
            elseif type(legacyCritArea) == "string" and legacyCritArea ~= "" then
                dest, routed = legacyCritArea, true
            end
        end
        if dest ~= areaName then return end
        local b = fxBucket(stream, kind)
        if type(b) == "table" and b.impactFxStyle == "school" then
            school = NextTestSchoolMask()
            -- School-colored text follows the cycled motif too.
            if type(conf) == "table" and conf.useSchoolColors == true and schoolCol then
                color = schoolCol(school) or color
            end
        end
        samples[#samples + 1] = {
            text = text, stream = stream, kind = kind, conf = conf,
            color = color, routed = routed, school = school,
        }
    end

    -- School masks on the sample metas let school-themed impact FX pick
    -- a real motif (fire for damage, holy for heals) like live wounds.
    -- Texts mirror live formats: outgoing appends the spell name when
    -- showSpellNames is on, pets label via the aggregation mode.
    local ocD = outCritConf("damage")
    queue(TestNamedAmount(4271, L["Fireball"] or "Fireball"), "outgoing", "damage", ocD,
        (type(outgoing.damage) == "table" and outgoing.damage.scrollArea) or "Outgoing",
        critColor(ocD, 4, YELLOW), nil, 4)
    local ocH = outCritConf("heal")
    queue(TestNamedAmount(2150, L["Rejuvenation"] or "Rejuvenation"), "outgoing", "heal", ocH,
        (type(outgoing.healing) == "table" and outgoing.healing.scrollArea) or "Outgoing",
        critColor(ocH, 2, GREEN), nil, 2)
    local icD = ResolveIncomingCritConf("damage")
    local inDmg = type(incoming.damage) == "table" and incoming.damage or {}
    queue(TestFmtAmount(4206), "incoming", "damage", icD,
        inDmg.scrollArea or "Incoming",
        critColor(icD, nil, YELLOW), inDmg.critScrollArea, 4)
    local icH = ResolveIncomingCritConf("heal")
    local inHeal = type(incoming.healing) == "table" and incoming.healing or {}
    queue(TestFmtAmount(2150), "incoming", "heal", icH,
        inHeal.scrollArea or "Incoming",
        critColor(icH, nil, GREEN), inHeal.critScrollArea, 2)
    -- Pet kinds carry no stream — ResolveCritFont picks the bucket off
    -- kind alone (pets.critDamage / pets.critIncoming).
    queue(TestPetAmount(963), nil, "pet", pets.critDamage,
        pets.scrollArea or "Outgoing",
        critColor(pets.critDamage, 4, (type(pets.outgoingCritColor) == "table" and pets.outgoingCritColor) or YELLOW), nil, 4)
    queue("-" .. TestFmtAmount(1204), nil, "pet_in_damage", pets.critIncoming,
        pets.incomingDamageScrollArea or "Pet Incoming",
        critColor(pets.critIncoming, 4, (type(pets.incomingDamageCritColor) == "table" and pets.incomingDamageCritColor) or YELLOW), nil, 4)

    for i, s in ipairs(samples) do
        local meta = BuildCritMeta(s.stream, s.kind)
        local conf = s.conf
        -- Sticky mirrors the emit paths: outgoing applies it whenever
        -- conf.sticky ~= false; incoming only when the bucket is enabled.
        local stickyOn = (type(conf) == "table") and (conf.sticky ~= false)
            and (s.stream ~= "incoming" or conf.enabled == true)
        if stickyOn then
            meta.stickyCrit = true
            meta.stickyJiggle = (conf.stickyJiggle ~= false)
            meta.stickyScale = 1.12
            meta.stickyDurationMult = 1.25
        end
        if s.routed then meta.critRouted = true end
        if s.kind == "heal" then ApplyHealCritMeta(meta, s.stream) end
        if s.school then meta.school = s.school end
        if testPlate then meta.anchorPlate = testPlate end
        C_Timer.After((i - 1) * 0.6, function()
            ZSBT.FireTestText(s.text, viewArea, fontFace, fontSize, outlineFlag,
                              fontAlpha, anchorH, dirMult, duration, s.color, meta)
        end)
    end
    if #samples == 0 then
        Addon:Print(string.format(L["No crits are configured to scroll into '%s'."], tostring(areaName)))
    end
end

BuildCritMeta = function(stream, kind)
	local critMeta = { isCrit = true }
	if type(stream) == "string" and stream ~= "" then
		critMeta.stream = stream
	end
	if type(kind) == "string" and kind ~= "" then
		critMeta.kind = kind
	end
	-- Resolve through the real emit-path resolver (Core/Display_Decide) so
	-- tests honor every configured layer: kind buckets
	-- (critDamage/critHealing/pets.critDamage), stream overrides, then
	-- the global critFont, including anim + FX intensity.
	if ZSBT.ResolveCritFont then
		local face, size, outline, scale, mode, fx = ZSBT.ResolveCritFont(critMeta)
		critMeta.critFace = face
		critMeta.critSize = size
		critMeta.critOutline = outline
		critMeta.critScale = scale or 1.5
		critMeta.critAnim = mode or "Pow"
		critMeta.critFxIntensity = fx or 1.0
	else
		critMeta.critSize = 28
		critMeta.critOutline = "THICKOUTLINE"
		critMeta.critScale = 1.5
		critMeta.critAnim = "Pow"
		critMeta.critFxIntensity = 1.0
	end

	-- Incoming heal crits may carry an explicit anim in the bucket's
	-- critFont — the flag must exist before the forceInline block or it
	-- would be overridden (mirrors Incoming_Probe → Display:Emit order).
	local profile = ZSBT.db and ZSBT.db.profile
	if critMeta.stream == "incoming" and critMeta.kind == "heal" then
		local cf = profile and profile.incoming and profile.incoming.critHealing
			and profile.incoming.critHealing.critFont
		if type(cf) == "table" and cf.anim ~= nil then
			critMeta.critAnimExplicit = true
		end
	end

	-- Inline crits (mirrors Display:Emit's forceCritsInline branch):
	-- general.inlineCrit owns face/outline/size/scale + the optional FX
	-- pass — unless the bucket picked an explicit anim.
	local general = profile and profile.general
	if general and general.forceCritsInline == true
		and critMeta.critAnimExplicit ~= true then
		critMeta.critAnim = "Area"
		critMeta.stickyCrit = nil
		local ic = general.inlineCrit
		if type(ic) == "table" then
			local LSM = LibStub("LibSharedMedia-3.0", true)
			local faceKey = ic.face
			if LSM and type(faceKey) == "string" and faceKey ~= "" then
				local fetched = LSM:Fetch("font", faceKey)
				if fetched then critMeta.critFace = fetched end
			else
				critMeta.critFace = nil
			end
			local outlineKey = ic.outline
			if type(outlineKey) == "string" and outlineKey ~= "" then
				critMeta.critOutline = ZSBT.OUTLINE_STYLES and ZSBT.OUTLINE_STYLES[outlineKey] or nil
			else
				critMeta.critOutline = nil
			end
			if ic.useScale == false then
				local sz = tonumber(ic.size)
				critMeta.critSize = (sz and sz > 0) and sz or nil
			else
				critMeta.critSize = nil
			end
			local fxKey = ic.fx
			if fxKey == "Shake" or fxKey == "Pulse" or fxKey == "Chromatic" or fxKey == "Spin" then
				critMeta.inlineCritFx = fxKey
			else
				critMeta.inlineCritFx = "None"
			end
			local fi = tonumber(ic.fxIntensity)
			critMeta.inlineCritFxIntensity = (fi ~= nil) and fi or 1.0
		end
		local sc = (type(ic) == "table") and tonumber(ic.scale) or nil
		critMeta.critScale = (sc and sc > 0) and sc or 1.0
	end

	return critMeta
end

function ZSBT.TestIncomingHealCrit()
	if not isUnlocked then
		Addon:Print(L["Scroll areas must be unlocked to test. Click 'Unlock Scroll Areas' first."])
		return
	end
	local prof = ZSBT.db and ZSBT.db.profile and ZSBT.db.profile.incoming
	local conf = prof and prof.healing
	local resolved = ResolveIncomingCritConf("heal")
	local forceInline = ZSBT.db and ZSBT.db.profile and ZSBT.db.profile.general and ZSBT.db.profile.general.forceCritsInline == true
	local areaName = "Incoming"
	if (not forceInline) and resolved and resolved.enabled == true and type(resolved.scrollArea) == "string" and resolved.scrollArea ~= "" then
		areaName = resolved.scrollArea
	elseif conf and type(conf.critScrollArea) == "string" and conf.critScrollArea ~= "" then
		areaName = conf.critScrollArea
	elseif conf and type(conf.scrollArea) == "string" and conf.scrollArea ~= "" then
		areaName = conf.scrollArea
	end
	local area = ZSBT.db and ZSBT.db.profile and ZSBT.db.profile.scrollAreas and ZSBT.db.profile.scrollAreas[areaName]
	if not area then
		Addon:Print(L["Scroll area '"] .. tostring(areaName) .. L["' not found."])
		return
	end
	local fontFace, fontSize, outlineFlag, fontAlpha = ResolveFontForArea(areaName)
	local anchorH = ({["Left"] = "LEFT", ["Center"] = "CENTER", ["Right"] = "RIGHT"})[area.alignment] or "CENTER"
	local dirMult = (area.direction == "Down") and -1 or 1
	local duration = 2.0 / (area.animSpeed or 1.0)
	local critMeta = BuildCritMeta("incoming", "heal")
	ApplyResolvedCritMeta(critMeta, resolved, conf)
	ApplyHealCritMeta(critMeta, "incoming")
	local cc = resolved and resolved.color
	local color = (type(cc) == "table" and type(cc.r) == "number" and type(cc.g) == "number" and type(cc.b) == "number")
		and { r = cc.r, g = cc.g, b = cc.b } or {r = 0.20, g = 1.00, b = 0.40}
	ZSBT.FireTestText(TestFmtAmount(7777), area, fontFace, fontSize, outlineFlag, fontAlpha, anchorH, dirMult, duration, color, critMeta)
end

function ZSBT.TestIncomingDamageCrit()
	if not isUnlocked then
		Addon:Print(L["Scroll areas must be unlocked to test. Click 'Unlock Scroll Areas' first."])
		return
	end
	local prof = ZSBT.db and ZSBT.db.profile and ZSBT.db.profile.incoming
	local conf = prof and prof.damage
	local resolved = ResolveIncomingCritConf("damage")
	local forceInline = ZSBT.db and ZSBT.db.profile and ZSBT.db.profile.general and ZSBT.db.profile.general.forceCritsInline == true
	local areaName = "Incoming"
	if (not forceInline) and resolved and resolved.enabled == true and type(resolved.scrollArea) == "string" and resolved.scrollArea ~= "" then
		areaName = resolved.scrollArea
	elseif conf and type(conf.critScrollArea) == "string" and conf.critScrollArea ~= "" then
		areaName = conf.critScrollArea
	elseif conf and type(conf.scrollArea) == "string" and conf.scrollArea ~= "" then
		areaName = conf.scrollArea
	end
	local area = ZSBT.db and ZSBT.db.profile and ZSBT.db.profile.scrollAreas and ZSBT.db.profile.scrollAreas[areaName]
	if not area then
		Addon:Print(L["Scroll area '"] .. tostring(areaName) .. L["' not found."])
		return
	end
	local fontFace, fontSize, outlineFlag, fontAlpha = ResolveFontForArea(areaName)
	local anchorH = ({["Left"] = "LEFT", ["Center"] = "CENTER", ["Right"] = "RIGHT"})[area.alignment] or "CENTER"
	local dirMult = (area.direction == "Down") and -1 or 1
	local duration = 2.0 / (area.animSpeed or 1.0)
	local critMeta = BuildCritMeta("incoming", "damage")
	ApplyResolvedCritMeta(critMeta, resolved, conf)
	if forceInline then critMeta.critAnim = "Area" end
	local cc = resolved and resolved.color
	local color = (type(cc) == "table" and type(cc.r) == "number" and type(cc.g) == "number" and type(cc.b) == "number")
		and { r = cc.r, g = cc.g, b = cc.b } or {r = 1.00, g = 1.00, b = 0.00}
	ZSBT.FireTestText(TestFmtAmount(9999), area, fontFace, fontSize, outlineFlag, fontAlpha, anchorH, dirMult, duration, color, critMeta)
end

------------------------------------------------------------------------
-- TestAllScrollAreas: Fire test events into ALL unlocked scroll areas.
-- Only fires into areas that are currently unlocked (visualization frames shown).
-- Uses a variety of mock events: damage, healing, and notifications.
-- Each area gets 3 events with 0.3s stagger, respecting each area's
-- individual animation settings.
-- Internal function - called once per test cycle.
------------------------------------------------------------------------
------------------------------------------------------------------------
-- GetAreaTestEvents: the sample stream for a test click, built from
-- profile routing so each area previews what the player's config
-- actually sends it — incoming/outgoing damage, heals, misses, crits
-- (with their sticky conf), pets, interrupts, cooldowns, triggers and
-- the spam-rule default. Falls back to a small generic set when nothing
-- routes to the area.
------------------------------------------------------------------------
function ZSBT.GetAreaTestEvents(areaName)
    local evts = {}
    local WHITE = { r = 1, g = 1, b = 1 }
    local function add(text, color, isCrit, stream, stickyConf, kind, school)
        if #evts < 6 then
            evts[#evts + 1] = {
                text = text, color = (type(color) == "table" and color) or WHITE,
                crit = isCrit == true, stream = stream, stickyConf = stickyConf,
                kind = kind, school = school,
            }
        end
    end

    local prof = ZSBT.db and ZSBT.db.profile
    if not prof then
        add(L["Fireball 1523"], { r = 1, g = 0.25, b = 0.25 })
        return evts
    end

    local incoming = type(prof.incoming) == "table" and prof.incoming or {}
    local outgoing = type(prof.outgoing) == "table" and prof.outgoing or {}
    local pets = type(prof.pets) == "table" and prof.pets or {}
    local forceInline = prof.general and prof.general.forceCritsInline == true
    local schoolCol = ZSBT.SchoolColorFromMask
    -- Auto school-themed impact FX resolves the motif off the wound's
    -- school mask — test samples cycle real masks (persistent counter,
    -- so it rotates across clicks) instead of always landing fire.
    local function fxSchoolMask(bucket, fallback)
        if type(bucket) == "table" and bucket.impactFxStyle == "school" then
            return NextTestSchoolMask()
        end
        return fallback
    end

    -- Incoming damage / healing / misses
    local inDmg = incoming.damage or {}
    if inDmg.scrollArea == areaName then
        if incoming.useSchoolColors and schoolCol then
            add(TestFmtAmount(1842), schoolCol(4))
            add(TestFmtAmount(673), schoolCol(32))
        else
            add(TestFmtAmount(1842), incoming.customDamageColor)
            add(TestFmtAmount(673), incoming.customDamageColor)
        end
    end
    local inHeal = incoming.healing or {}
    if inHeal.scrollArea == areaName then
        add(TestFmtAmount(512), incoming.customHealingColor)
        add(TestFmtAmount(98), incoming.customHealingColor)
    end
    local inMiss = incoming.misses or {}
    local inMissArea = inMiss.scrollArea or inDmg.scrollArea
    if inMissArea == areaName and inDmg.showMisses ~= false then
        add("Dodge", inMiss.color)
    end
    -- Incoming crit routing (kind-override confs win, same as live)
    if not forceInline then
        local resDmg = ResolveIncomingCritConf("damage")
        if type(resDmg) == "table" and resDmg.enabled == true and resDmg.scrollArea == areaName then
            local mask = fxSchoolMask(incoming.critDamage, 4)
            add(TestFmtAmount(4206),
                (resDmg.useSchoolColors == true and schoolCol and schoolCol(mask)) or resDmg.color,
                true, "incoming", resDmg, "damage", mask)
        end
        local resHeal = ResolveIncomingCritConf("heal")
        if type(resHeal) == "table" and resHeal.enabled == true and resHeal.scrollArea == areaName then
            add(TestFmtAmount(2150), resHeal.color, true, "incoming", resHeal, "heal", 2)
        end
    end

    -- Outgoing damage / healing / misses
    local outDmg = outgoing.damage or {}
    if outDmg.scrollArea == areaName then
        if outgoing.useSchoolColors and schoolCol then
            add(TestNamedAmount(1523, L["Fireball"] or "Fireball"), schoolCol(4))
            add(TestNamedAmount(2841, L["Pyroblast"] or "Pyroblast"), schoolCol(4))
        else
            add(TestNamedAmount(1523, L["Fireball"] or "Fireball"), outgoing.customDamageColor)
            add(TestNamedAmount(2841, L["Pyroblast"] or "Pyroblast"), outgoing.customDamageColor)
        end
    end
    local outHeal = outgoing.healing or {}
    if outHeal.scrollArea == areaName then
        add(TestNamedAmount(842, L["Rejuvenation"] or "Rejuvenation"), outgoing.customHealingColor)
    end
    local outMiss = outgoing.misses or {}
    local outMissArea = outMiss.scrollArea or outDmg.scrollArea
    if outMissArea == areaName and outDmg.showMisses ~= false then
        add("Parry", outMiss.color)
    end
    -- Outgoing crit routing (kind buckets win on presence, like live)
    if not forceInline then
        local ocd = type(outgoing.critDamage) == "table" and outgoing.critDamage or outgoing.crits
        if type(ocd) == "table" and ocd.enabled == true and ocd.scrollArea == areaName then
            local mask = fxSchoolMask(outgoing.critDamage, 4)
            add(TestNamedAmount(4271, L["Fireball"] or "Fireball"),
                (ocd.useSchoolColors == true and schoolCol and schoolCol(mask)) or ocd.color,
                true, "outgoing", ocd, "damage", mask)
        end
        local och = type(outgoing.critHealing) == "table" and outgoing.critHealing or outgoing.crits
        if type(och) == "table" and och.enabled == true and och.scrollArea == areaName then
            add(TestNamedAmount(2150, L["Rejuvenation"] or "Rejuvenation"),
                (och.useSchoolColors == true and schoolCol and schoolCol(2)) or och.color,
                true, "outgoing", och, "heal", 2)
        end
    end

    -- Pets (live formats: aggregation label for outgoing, "+amt name"
    -- for pet heals, "-amt" bare for incoming damage)
    if pets.scrollArea == areaName and pets.enabled ~= false then
        add(TestPetAmount(412), pets.outgoingDamageColor)
    end
    if pets.showHealing == true and pets.healScrollArea == areaName then
        add("+" .. TestFmtAmount(214) .. " " .. (L["Healing Surge"] or "Healing Surge"),
            pets.incomingHealColor)
    end
    if pets.showIncomingDamage == true and pets.incomingDamageScrollArea == areaName then
        add("-" .. TestFmtAmount(318), pets.incomingDamageColor)
    end
    local pc = pets.critDamage
    if type(pc) == "table" and pc.enabled == true and pc.scrollArea == areaName then
        local mask = fxSchoolMask(pc, 4)
        add(TestPetAmount(963),
            (pc.useSchoolColors == true and schoolCol and schoolCol(mask)) or pets.outgoingCritColor,
            true, nil, pc, "pet", mask)
    end
    -- Incoming pet crits: route via pets.critIncoming when enabled,
    -- else they land on the base incoming-pet-damage area.
    local pci = pets.critIncoming
    local pciDest = pets.incomingDamageScrollArea or "Pet Incoming"
    if not forceInline and type(pci) == "table" and pci.enabled == true
        and type(pci.scrollArea) == "string" and pci.scrollArea ~= "" then
        pciDest = pci.scrollArea
    end
    if pets.showIncomingDamage == true and pciDest == areaName then
        local mask = fxSchoolMask(pci, 4)
        add("-" .. TestFmtAmount(1204),
            (type(pci) == "table" and pci.useSchoolColors == true and schoolCol and schoolCol(mask))
                or (type(pci) == "table" and pci.color) or pets.incomingDamageCritColor,
            true, nil, pci, "pet_in_damage", mask)
    end

    -- Notifications family: interrupts, cooldowns, triggers
    local intA = prof.interruptAlerts
    if type(intA) == "table" and intA.scrollArea == areaName then
        add(L["Interrupted!"], intA.color)
    end
    local cds = prof.cooldowns
    if type(cds) == "table" and cds.enabled ~= false and cds.scrollArea == areaName then
        add((cds.format or "%s Ready!"):gsub("%%s", L["Wind Shear"] or "Wind Shear"), WHITE)
    end
    local trigItems = prof.triggers and prof.triggers.items
    if type(trigItems) == "table" then
        for _, it in pairs(trigItems) do
            local a = type(it) == "table" and it.action or nil
            if it.enabled ~= false and type(a) == "table"
                and a.scrollArea == areaName and type(a.text) == "string" and a.text ~= "" then
                add((a.text:gsub("{spell}", L["Spell"])), a.color)
            end
        end
    end
    -- Spam-control default rule area
    local routing = prof.spamControl and prof.spamControl.routing
    if type(routing) == "table" and routing.spellRulesDefaultArea == areaName then
        add(TestNamedAmount(1204, L["Shadow Bolt"] or "Shadow Bolt"),
            outgoing.useSchoolColors and schoolCol and schoolCol(32) or nil)
    end

    -- Nothing routes here — keep a small generic sample so the area is
    -- still testable.
    if #evts == 0 then
        add(TestNamedAmount(1523, L["Fireball"] or "Fireball"), { r = 1, g = 0.25, b = 0.25 })
        add(TestFmtAmount(842), { r = 0.2, g = 1, b = 0.2 })
        add(TestNamedAmount(2841, L["Pyroblast"] or "Pyroblast"), { r = 1, g = 0.5, b = 0 })
    end

    -- Everything sampled is a crit — the stream reads like the crit
    -- test, which confused at least one player; say why out loud.
    if #evts > 0 then
        local allCrit = true
        for _, e in ipairs(evts) do
            if not e.crit then allCrit = false break end
        end
        if allCrit and Addon and Addon.Print then
            Addon:Print(string.format(
                L["Only crits are configured to scroll into '%s'."],
                tostring(areaName)))
        end
    end
    return evts
end

local function FireAllAreasOnce()
    -- Fire each area's routed sample stream (see GetAreaTestEvents)
    for areaName, _ in pairs(activeFrames) do
        local area = ZSBT.db and ZSBT.db.profile
                      and ZSBT.db.profile.scrollAreas
                      and ZSBT.db.profile.scrollAreas[areaName]
        
        if area then
            -- With the np editor open, np-anchored areas preview their
            -- plate stream on the mock plate (Test All).
            local viewArea, testPlate = TestAreaView(area, false)
            local fontFace, fontSize, outlineFlag, fontAlpha =
                ResolveFontForArea(areaName, testPlate ~= nil)

            -- Determine alignment anchor point
            local alignmentMap = {
                ["Left"]   = "LEFT",
                ["Center"] = "CENTER",
                ["Right"]  = "RIGHT",
            }
            local anchorH = alignmentMap[viewArea.alignment] or "CENTER"

            -- Determine scroll direction multiplier
            local dirMult = (viewArea.direction == "Down") and -1 or 1

            -- Animation duration
            local baseDuration = 2.0
            local duration = baseDuration / (viewArea.animSpeed or 1.0)

            local evts = ZSBT.GetAreaTestEvents and ZSBT.GetAreaTestEvents(areaName) or {}
            for i, e in ipairs(evts) do
                C_Timer.After((i - 1) * 0.3, function()
                    local meta = nil
                    if e.crit and BuildCritMeta then
                        meta = BuildCritMeta(
                            (e.kind == "pet" or e.kind == "pet_in_damage") and nil
                                or (e.stream or "outgoing"),
                            e.kind)
                        local sc = e.stickyConf
                        if sc and sc.sticky ~= false then
                            meta.stickyCrit = true
                            meta.stickyJiggle = (sc.stickyJiggle ~= false)
                            meta.stickyScale = 1.12
                            meta.stickyDurationMult = 1.25
                        end
                        if e.kind == "heal" then ApplyHealCritMeta(meta, e.stream) end
                        if e.school then meta.school = e.school end
                    end
                    if testPlate then
                        meta = meta or {}
                        meta.anchorPlate = testPlate
                    end
                    ZSBT.FireTestText(e.text, viewArea, fontFace, fontSize,
                                      outlineFlag, fontAlpha, anchorH, dirMult, duration, e.color, meta)
                end)
            end
        end
    end
end

------------------------------------------------------------------------
-- StartContinuousTesting: Start continuous test animation loop
------------------------------------------------------------------------
function ZSBT.StartContinuousTesting()
    -- Check if any areas are unlocked
    local hasUnlockedAreas = false
    for areaName, _ in pairs(activeFrames) do
        hasUnlockedAreas = true
        break
    end

    if not hasUnlockedAreas then
        Addon:Print(L["No scroll areas are unlocked. Use 'Unlock Scroll Areas' first."])
        return
    end

    if isContinuousTesting then
        -- Already running
        return
    end

    isContinuousTesting = true
    Addon:Print(L["Continuous testing started. Animations will repeat every 3 seconds."])

    -- Fire immediately
    FireAllAreasOnce()

    -- Set up repeating timer (3 second interval to allow animations to complete)
    local function RepeatTest()
        if not isContinuousTesting then
            return
        end
        
        FireAllAreasOnce()
        
        -- Schedule next iteration
        continuousTestTimer = C_Timer.After(3.0, RepeatTest)
    end

    -- Schedule first repeat
    continuousTestTimer = C_Timer.After(3.0, RepeatTest)
    
    -- Notify AceConfig to update button name
    LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
end

------------------------------------------------------------------------
-- StopContinuousTesting: Stop continuous test animation loop
------------------------------------------------------------------------
function ZSBT.StopContinuousTesting()
    if not isContinuousTesting then
        return
    end

    isContinuousTesting = false
    
    -- Cancel pending timer if any
    if continuousTestTimer then
        continuousTestTimer = nil
    end

    Addon:Print(L["Continuous testing stopped."])
    
    -- Notify AceConfig to update button name
    LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
end

------------------------------------------------------------------------
-- IsContinuousTesting: Query whether continuous testing is active
------------------------------------------------------------------------
function ZSBT.IsContinuousTesting()
    return isContinuousTesting
end

------------------------------------------------------------------------
-- FireTestText: Create and animate a single test text FontString.
-- This is a standalone test display, independent of the future
-- Display.lua pooling system.
--
-- @param text         (string) Text to display
-- @param area         (table)  Scroll area config
-- @param fontFace     (string) Font file path
-- @param fontSize     (number) Font size
-- @param outlineFlag  (string) WoW outline flag ("", "OUTLINE", etc.)
-- @param fontAlpha    (number) Starting alpha (0-1)
-- @param anchorH      (string) Horizontal anchor ("LEFT","CENTER","RIGHT")
-- @param dirMult      (number) Direction multiplier (+1 up, -1 down)
-- @param duration     (number) Animation duration in seconds
------------------------------------------------------------------------
-- @param color        (table|nil) Optional {r,g,b,a} text color. If nil,
--                      uses ZSBT.COLORS.ACCENT.
function ZSBT.FireTestText(text, area, fontFace, fontSize, outlineFlag,
                           fontAlpha, anchorH, dirMult, duration, color, meta)
	-- Audit: the actual render record — pairs with the emit-side
	-- "AUD ... pid=N" via meta.traceId so a screen line can be traced
	-- back to the wound that claimed it (and vice versa).
	if ZSBT._auditTrace == true then
		local zbt = ZSBT.ZBattleText
		if zbt and zbt.Audit then
			local txt = (ZSBT.IsSafeString and ZSBT.IsSafeString(text)) and text or "<secret>"
			zbt:Audit("AUDRNDR tid=%s sid=%s icon=%s icon2=%s stream=%s crit=%s text=%s", tostring(meta and meta.traceId), tostring(meta and meta.spellId),
					tostring(meta and meta.spellIcon), tostring(meta and meta.spellIcon2),
					tostring(meta and meta.stream),
					tostring(meta and meta.isCrit == true), tostring(txt))
		end
	end
	local tok = ZSBT.Addon and ZSBT.Addon.PerfBegin and ZSBT.Addon:PerfBegin("UI.FireText")
    -- Validate area data with safe defaults
    local xOff = (type(area.xOffset) == "number") and area.xOffset or 0
    local yOff = (type(area.yOffset) == "number") and area.yOffset or 0
    local areaW = (type(area.width) == "number") and area.width or 300
    local areaH = (type(area.height) == "number") and area.height or 200

    local animStyle = area.animation or "Straight"
    local isFireworksEarly = animStyle:find("Fireworks") or animStyle:find("fireworks")
    local fwOriginEarly = nil
    if isFireworksEarly then
        if animStyle == "Fireworks" or animStyle == "fireworks" then
            fwOriginEarly = (area and area.fireworksOrigin) or "Bottom"
        elseif animStyle == "Fireworks Bottom" or animStyle == "fireworks_bottom" then
            fwOriginEarly = "Bottom"
        elseif animStyle == "Fireworks Top" or animStyle == "fireworks_top" then
            fwOriginEarly = "Top"
        elseif animStyle == "Fireworks Left" or animStyle == "fireworks_left" then
            fwOriginEarly = "Left"
        elseif animStyle == "Fireworks Right" or animStyle == "fireworks_right" then
            fwOriginEarly = "Right"
        end
        if not fwOriginEarly then fwOriginEarly = "Bottom" end
    end

    -- Crit / Sticky detection from meta
    local isCrit = meta and meta.isCrit
    local isSticky = meta and meta.sticky == true

    -- Crits can either force Pow (sticky) or follow the scroll area's animation
    local usePow = false
    local critAnim = meta and meta.critAnim
    local critFace = meta and meta.critFace
    local critOutline = meta and meta.critOutline
    local critSize = meta and meta.critSize
    local critScale = (meta and meta.critScale) or 1.5
    local stickyScale = (meta and meta.stickyScale) or 1.0
    local stickyDurationMult = (meta and meta.stickyDurationMult) or 1.0
    local effectiveFontSize = fontSize or 18

    if isCrit then
        if critAnim == nil or critAnim == "Pow" then
            usePow = true
        end
        duration = math.max(duration, 1.5)
        if critSize then
            effectiveFontSize = critSize
        else
            effectiveFontSize = math.floor(effectiveFontSize * critScale)
        end
        if stickyScale and stickyScale > 1 then
            effectiveFontSize = math.floor(effectiveFontSize * stickyScale)
        end
        -- Override font face and outline for crits if configured
        if critFace then fontFace = critFace end
        if critOutline then outlineFlag = critOutline end
    end

    -- Sticky (crit-style) notifications without marking as crit
    if (not isCrit) and isSticky then
        usePow = true
        if type(stickyDurationMult) == "number" and stickyDurationMult > 1 then
            duration = duration * stickyDurationMult
        end
        if type(stickyScale) == "number" and stickyScale > 1 then
            effectiveFontSize = math.floor(effectiveFontSize * stickyScale)
        end
    end

	-- Nameplate streams: Display:Emit hands us a nameplate VIEW of the
	-- area (its independent np settings) plus meta.anchorPlate when the
	-- hit belongs on a plate. Everything else is a plain screen stream.
	local anchorUnit = (type(meta) == "table" and ZSBT.IsSafeString
		and ZSBT.IsSafeString(meta.unit)) and meta.unit or nil
	local anchorFrame, anchorMode = nil, "screen"
	if type(area) == "table" and area._npView then
		local p = type(meta) == "table" and meta.anchorPlate or nil
		if type(p) == "table" and type(p.IsShown) == "function" then
			local okS, shown = pcall(p.IsShown, p)
			if okS and shown == true then anchorFrame, anchorMode = p, "hits" end
		end
		if not anchorFrame then
			-- Plate vanished between emit and render (merge window): fall
			-- back to the area's own screen geometry, never np offsets on
			-- the screen.
			area = area._npBase
			xOff = (type(area.xOffset) == "number") and area.xOffset or 0
			yOff = (type(area.yOffset) == "number") and area.yOffset or 0
			areaW = (type(area.width) == "number") and area.width or 300
			areaH = (type(area.height) == "number") and area.height or 200
		end
	end
	if ZSBT._ucDropTrace == true and anchorMode ~= "screen" then
		local zbt = ZSBT.ZBattleText
		if zbt and zbt.FileLog then
			-- Where did the plate actually resolve? cx/cy = plate center in
			-- screen coords, pw = plate width, nm = plate's unit name. When
			-- the plate is the wrong frame (recycled, hidden, off-screen)
			-- these numbers make it visible in the log.
			local cx, cy, pw, nm = "?", "?", "?", "?"
			if anchorFrame then
				local okC, rx, ry = pcall(anchorFrame.GetCenter, anchorFrame)
				if okC then
					cx = type(rx) == "number" and string.format("%.0f", rx) or "?"
					cy = type(ry) == "number" and string.format("%.0f", ry) or "?"
				end
				local okW, rw = pcall(anchorFrame.GetWidth, anchorFrame)
				if okW and type(rw) == "number" then pw = string.format("%.0f", rw) end
				local pTok = anchorFrame.namePlateUnitToken or anchorFrame.unitToken
				if type(pTok) == "string" and UnitName then
					local okN, rn = pcall(UnitName, pTok)
					if okN and type(rn) == "string" then nm = rn end
				end
				local okS, vis = pcall(anchorFrame.IsShown, anchorFrame)
				if okS then pw = pw .. (vis == true and "s" or "h") end
			end
			zbt:FileLog("ANCHR mode=%s unit=%s rawU=%s resolved=%s cx=%s cy=%s pw=%s nm=%s",
				tostring(anchorMode), tostring(anchorUnit),
				tostring(meta and meta.unit), tostring(anchorFrame ~= nil),
				cx, cy, pw, nm)
		end
	end
	if anchorFrame then
		local lw = select(1, ZSBT.NameplateAnchorLayout(area, anchorFrame))
		if lw and lw > 0 then areaW = lw end
	end
	local parentKey
	if anchorFrame then
		if anchorMode == "hits" then
			-- Each plate gets its own parent + lane stack so hits on
			-- different mobs stream off their own heads.
			ZSBT._npParentIds = ZSBT._npParentIds or setmetatable({}, {__mode = "k"})
			local nid = ZSBT._npParentIds[anchorFrame]
			if not nid then
				ZSBT._npParentSeq = (ZSBT._npParentSeq or 0) + 1
				nid = ZSBT._npParentSeq
				ZSBT._npParentIds[anchorFrame] = nid
			end
			parentKey = string.format("np_%s_%d_%d_%d", anchorMode, xOff, yOff, nid)
		else
			parentKey = string.format("np_%s_%d_%d", anchorMode, xOff, yOff)
		end
	else
		parentKey = string.format("test_%d_%d", xOff, yOff)
	end

	-- meta.hostFrame hosts the event on a caller-owned frame (e.g. the
	-- dedicated level-up frame). The frame's own geometry is authoritative —
	-- never re-anchor or resize it here.
	local hostOverride = (type(meta) == "table" and type(meta.hostFrame) == "table")
		and meta.hostFrame or nil
	local parent = hostOverride
	if not parent then
		if not ZSBT._testParentFrames then
			ZSBT._testParentFrames = {}
		end

		parent = ZSBT._testParentFrames[parentKey]
		if not parent then
			parent = CreateFrame("Frame", "ZSBT_TestParent_" .. parentKey, UIParent)
			parent:SetFrameStrata("HIGH")
			-- No clipping — text fades at edges instead
			ZSBT._testParentFrames[parentKey] = parent
		end

		-- Only re-anchor when geometry actually changed.  Re-anchoring every event (10-30+/sec
		-- during AoE) is wasteful because parentKey already encodes the position.
		local boundTo = anchorFrame or UIParent
		if parent._npBound ~= boundTo or parent._lastW ~= areaW
		   or parent._lastH ~= areaH
		   or parent._lastXOff ~= xOff or parent._lastYOff ~= yOff then
			parent:ClearAllPoints()
			parent:SetSize(areaW, areaH)
			if anchorFrame then
				local _, _, bp, pp = ZSBT.NameplateAnchorLayout(area, anchorFrame)
				parent:SetPoint(bp, anchorFrame, pp, xOff, yOff)
			else
				parent:SetPoint("CENTER", boundTo, "CENTER", xOff, yOff)
			end
			parent._npBound = boundTo
			parent._lastW = areaW; parent._lastH = areaH
			parent._lastXOff = xOff; parent._lastYOff = yOff
		end
	end
    parent:Show()

    -- Slot tracking: stagger new texts so they don't stack on each other.
    -- Wraps around when slots exceed area height.
    if not ZSBT._slotTrackers then
        ZSBT._slotTrackers = {}
    end
    if not ZSBT._slotTrackers[parentKey] then
        ZSBT._slotTrackers[parentKey] = { nextSlot = 0, lastTime = 0, slotExpiry = {} }
    end
    local tracker = ZSBT._slotTrackers[parentKey]
    local now = GetTime()
    -- Reset slot counter after a gap (no events for 0.5s).
    -- For Static text, do NOT reset early, because the whole point is that
    -- it stays on screen and occupies lanes for its full duration.
    local isStaticStyle = (animStyle == "Static" or animStyle == "static")
    local isParabolaStyle = (animStyle == "Parabola" or animStyle == "parabola"
        or animStyle == "Parabola Right" or animStyle == "parabola_right"
        or animStyle == "Parabola Left" or animStyle == "parabola_left")
    if (not isStaticStyle) and (not isParabolaStyle) and (now - tracker.lastTime) > 0.5 then
        tracker.nextSlot = 0
        if tracker.slotExpiry then
            for k in pairs(tracker.slotExpiry) do
                tracker.slotExpiry[k] = nil
            end
        end
    end
    -- Lane spacing. Static in reference uses very tight spacing (fontSize + small padding).
    -- Using too much padding makes Static run out of lanes and wrap early.
    local lineHeight = effectiveFontSize + 6
    if isStaticStyle then
        lineHeight = effectiveFontSize + 2
    end
    local maxSlots = math.max(1, math.floor(areaH / lineHeight))
    if isStaticStyle then
        -- Static lanes should fill the entire area up to the top edge.
        -- Account for font height so the last line isn't treated as out-of-bounds
        -- too early (which makes stacking appear to stop around the center).
        local usable = math.max(1, areaH - effectiveFontSize)
        maxSlots = math.max(1, math.floor(usable / lineHeight) + 1)
    end
    local slotOffset = 0
    local staticSlotY = nil
    if not usePow then
        if not tracker.slotExpiry then tracker.slotExpiry = {} end

        -- Find an available lane whose previous text has expired.
        local pickedSlot = nil
        for i = 0, (maxSlots - 1) do
            if not tracker.slotExpiry[i] or tracker.slotExpiry[i] <= now then
                pickedSlot = i
                break
            end
        end
        if pickedSlot == nil then
            -- All lanes are occupied; fall back to round-robin.
            pickedSlot = (tracker.nextSlot % maxSlots)
        end

        -- Fireworks should ignore scroll direction. Use the chosen origin edge
        -- to decide how slots spread so they stay anchored to that border.
        if isFireworksEarly then
            if fwOriginEarly == "Top" then
                -- Spread downward into the area
                slotOffset = -(pickedSlot * lineHeight)
            elseif fwOriginEarly == "Bottom" then
                -- Spread upward into the area
                slotOffset = (pickedSlot * lineHeight)
            else
                -- Left/Right origins: spread around the center vertically
                local center = (maxSlots - 1) / 2
                slotOffset = (pickedSlot - center) * lineHeight
            end
        elseif animStyle == "Static" or animStyle == "static" then
            -- reference Static stacks in fixed lanes in a bottom-anchored coordinate space.
            -- Up: start at bottom (0) and go up. Down: start at top (areaH) and go down.
            if dirMult > 0 then
                staticSlotY = pickedSlot * lineHeight
            else
                -- Keep the baseline inside the area so the first line doesn't clip.
                staticSlotY = (areaH - effectiveFontSize) - (pickedSlot * lineHeight)
            end
            slotOffset = 0
        else
            slotOffset = pickedSlot * lineHeight * dirMult
        end
        -- Mark this lane as occupied long enough for the text to clear.
        -- Static should occupy the lane for the full duration (reference-like).
        local occupyFor = duration
        if isStaticStyle then
            occupyFor = duration
        elseif isParabolaStyle then
            -- For Parabola (and other vertical scrolling), overlap happens near the
            -- spawn edge if we reuse the lane before the previous text has moved.
            -- Estimate the time needed to move by one line height.
            local travelTime = (lineHeight * duration) / math.max(1, areaH)
            occupyFor = math.min(duration, travelTime + 0.05)
        else
            -- Using most of the duration prevents overlap for dense scrolling bursts.
            occupyFor = duration * 0.85
        end
        tracker.slotExpiry[pickedSlot] = now + occupyFor
        tracker.nextSlot = tracker.nextSlot + 1
    end
    tracker.lastTime = now

    -- Acquire a FontString from pool (or create new)
    local fs = AcquireFontString(parent)
    local fontOk = fs:SetFont(fontFace, effectiveFontSize, outlineFlag or "OUTLINE")
    if not fontOk then
        fs:SetFont("Fonts\\FRIZQT__.TTF", effectiveFontSize, "OUTLINE")
    end

    -- SetText: clean strings directly, tainted via pcall
    if ZSBT.IsSafeString(text) then
        fs:SetText(text)
    elseif ZSBT.IsSafeNumber(text) then
        fs:SetText(tostring(math.floor(text + 0.5)))
    else
        local ok = pcall(fs.SetText, fs, text)
        if not ok then
            fs:SetText("*")
        end
    end
    fs:SetAlpha(fontAlpha or 1.0)
    fs:Show()

    -- Spell icon: prepend |T texture escape to text if clean,
    -- or use a separate icon FontString for raw pipe (tainted) text
    local iconTex = nil  -- kept for cleanup compatibility
    local iconFS = nil   -- second FontString for icon-only
    local iconSize = math.min(fontSize or 18, 16)
    local hasInlineIcon = false

    if meta and meta.spellIcon then
        local iconRight = (meta.iconSide == "right")
        -- Empower claims carry a second texture: base cast icon then the
        -- proc icon (e.g. Shadow Bolt + Secrets of the Coven).
        local iconStr = "|T" .. meta.spellIcon .. ":" .. iconSize .. ":" .. iconSize .. "|t"
        if meta.spellIcon2 then
            iconStr = iconStr .. "|T" .. meta.spellIcon2 .. ":" .. iconSize .. ":" .. iconSize .. "|t"
        end
        -- For Center alignment, keep the TEXT centered by itself.
        -- Inline icons become part of the string width and shift the letters to the right.
        -- Use a separate icon FontString instead.
        if anchorH == "CENTER" then
            iconFS = AcquireIconFS(parent)
            iconFS:SetFont(fontFace, effectiveFontSize, outlineFlag or "OUTLINE")
            iconFS:SetText(iconStr)
            if iconRight then
                iconFS:SetPoint("LEFT", fs, "RIGHT", 2, 0)
            else
                iconFS:SetPoint("RIGHT", fs, "LEFT", -2, 0)
            end
            iconFS:SetAlpha(fontAlpha or 1.0)
            iconFS:Show()
        else
            if ZSBT.IsSafeString(text) then
                -- Clean text: inline icon escape
                if iconRight then
                    fs:SetText(text .. " " .. iconStr)
                else
                    fs:SetText(iconStr .. L["|t "] .. text)
                end
                hasInlineIcon = true
            else
                -- Tainted: use separate icon FontString with embedded texture escape
                iconFS = AcquireIconFS(parent)
                iconFS:SetFont(fontFace, effectiveFontSize, outlineFlag or "OUTLINE")
                iconFS:SetText(iconStr)
                if iconRight then
                    iconFS:SetPoint("LEFT", fs, "RIGHT", 2, 0)
                else
                    iconFS:SetPoint("RIGHT", fs, "LEFT", -2, 0)
                end
                iconFS:SetAlpha(fontAlpha or 1.0)
                iconFS:Show()
            end
        end
    end

    local c = color or ZSBT.COLORS.ACCENT
    if c then
        fs:SetTextColor(c.r or 1, c.g or 1, c.b or 1, c.a or 1.0)
    else
        fs:SetTextColor(1, 1, 1, 1)
    end

    -- Secret value visual filtering (Midnight dungeon-safe)
    -- If meta carries a tainted value + threshold, use C_CurveUtil / StatusBar
    -- to determine if this text should be visible.
    if meta and meta.secretRawValue and meta.filterThreshold then
        local alphaResult = ZSBT.EvaluateSecretThreshold(meta.secretRawValue, meta.filterThreshold)
        if alphaResult == 0 then
            -- Threshold says hide — recycle and bail
            RecycleFontString(fs)
            RecycleIconFS(iconFS)
            if iconTex then iconTex:Hide(); iconTex:SetParent(recyclingBin) end
			if tok and ZSBT.Addon and ZSBT.Addon.PerfEnd then ZSBT.Addon:PerfEnd(tok) end
            return
        end
    end

    -- Starting position with stagger offset
    local startAnchorV = (dirMult > 0) and "BOTTOM" or "TOP"
    local startPoint = startAnchorV
    if anchorH == "LEFT" then
        startPoint = startAnchorV .. "LEFT"
    elseif anchorH == "RIGHT" then
        startPoint = startAnchorV .. "RIGHT"
    end

    -- Fireworks ignores scroll direction; anchor to the chosen origin border.
    -- Use the early-resolved origin here (fwOrigin is computed later).
    if isFireworksEarly and fwOriginEarly then
        if fwOriginEarly == "Top" then
            startPoint = "TOP"
        elseif fwOriginEarly == "Bottom" then
            startPoint = "BOTTOM"
        elseif fwOriginEarly == "Left" then
            startPoint = "LEFT"
        elseif fwOriginEarly == "Right" then
            startPoint = "RIGHT"
        end
    end

    if usePow then
        fs:SetPoint("CENTER", parent, "CENTER", 0, 0)
    else
        fs:SetPoint(startPoint, parent, startPoint, 0, slotOffset)
    end

    -- Animation
    local totalDistance = areaH
    local elapsed = 0
    local lastFontSize = nil

    -- Determine parabola direction
    local paraDir = 1
    if animStyle == "Parabola Left" or animStyle == "parabola_left" then
        paraDir = -1
    elseif animStyle == "Parabola Right" or animStyle == "parabola_right" then
        paraDir = 1
    elseif animStyle == "Parabola" or animStyle == "parabola" then
        local side = area and area.parabolaSide
        if side == "Left" then
            paraDir = -1
        elseif side == "Right" then
            paraDir = 1
        end
    end
    local isParabola = (animStyle == "Parabola" or animStyle == "parabola"
        or animStyle == "Parabola Right" or animStyle == "parabola_right"
        or animStyle == "Parabola Left" or animStyle == "parabola_left")

    -- Detect new animation types
    local isFireworks = animStyle:find("Fireworks") or animStyle:find("fireworks")
    local isWaterfall = animStyle:find("Waterfall") or animStyle:find("waterfall")

    -- Fireworks: each text gets a random spray vector in a hemisphere
    local fwTheta = 0
    local fwSpeed = 0
    local fwPerp = 0
    local fwOrigin = nil
    if isFireworks then
        if animStyle == "Fireworks" or animStyle == "fireworks" then
            fwOrigin = (area and area.fireworksOrigin) or "Bottom"
        elseif animStyle == "Fireworks Bottom" or animStyle == "fireworks_bottom" then
            fwOrigin = "Bottom"
        elseif animStyle == "Fireworks Top" or animStyle == "fireworks_top" then
            fwOrigin = "Top"
        elseif animStyle == "Fireworks Left" or animStyle == "fireworks_left" then
            fwOrigin = "Left"
        elseif animStyle == "Fireworks Right" or animStyle == "fireworks_right" then
            fwOrigin = "Right"
        end
        -- Spray angle within ~75 degrees of the main axis
        local maxAngle = math.rad(75)
        fwTheta = (math.random() * 2.0 - 1.0) * maxAngle
        -- Perpendicular wobble so bursts look like a bloom, not a line
        fwPerp = (math.random() * 2.0 - 1.0) * 0.35
        -- Base speed (scaled later by area size)
        fwSpeed = 0.95 + math.random() * 0.55
    end

    -- Waterfall: each text gets its own wave phase so lines don't synchronize
    local wfPhase1 = 0
    local wfPhase2 = 0
    local wfNoise = 0
    if isWaterfall then
        wfPhase1 = math.random() * 6.28318
        wfPhase2 = math.random() * 6.28318
        wfNoise = (math.random() * 2.0 - 1.0)
    end

    -- Random position offset for crits
    local critRandX = 0
    local critRandY = 0
    if usePow then
        -- Spread crits across the whole scroll area to reduce overlap.
        -- Use padding so large crits don't spawn clipped at the edges.
        local padX = math.min(areaW * 0.10, (effectiveFontSize or 18) * 2.0)
        local padY = math.min(areaH * 0.10, (effectiveFontSize or 18) * 2.0)
        local maxX = math.max(0, (areaW * 0.5) - padX)
        local maxY = math.max(0, (areaH * 0.5) - padY)
        -- When crits share the normal scroll area (not routed to a crit area),
        -- keep the vertical spread tighter so crits stay closer to the center.
        if meta and meta.isCrit == true and meta.critRouted ~= true then
            maxY = maxY * 0.45
        end
        critRandX = (math.random() * 2.0 - 1.0) * maxX
        critRandY = (math.random() * 2.0 - 1.0) * maxY
    end

    -- Small drift seed to reduce overlap when many events fire together
    local driftPhase = math.random() * 10.0

    -- Central engine path (preferred): enqueue and return.
    -- Keep the legacy per-event OnUpdate path as a fallback.
    if AnimEngine and AnimEngine.Enqueue and AnimEngine._enabled then
        local startPointEngine = startPoint
        -- Parabola in reference uses a left-origin coordinate space.
        if isParabola then
            startPointEngine = (dirMult > 0) and "BOTTOMLEFT" or "TOPLEFT"
        end

		-- Prevent first-frame anchor flash before the animation engine positions the event.
		if fs then fs:SetAlpha(0) end
		if iconFS then iconFS:SetAlpha(0) end
		if iconTex then iconTex:SetAlpha(0) end

        local ev = {
            text = text,
            baseColor = color,
            fs = fs,
            iconFS = iconFS,
            iconTex = iconTex,
            parent = parent,
            slotOffset = slotOffset,
            areaW = areaW,
            areaH = areaH,
            animationSpeed = (area and area.animSpeed) or 1.0,
            animStyle = animStyle,
            anchorH = anchorH,
            dirMult = dirMult,
            duration = duration,
            fontFace = fontFace,
            fontSize = fontSize,
            effectiveFontSize = effectiveFontSize,
            outlineFlag = outlineFlag,
            fontAlpha = fontAlpha or 1.0,
            startPoint = startPointEngine,
            paraDir = paraDir,
			parabolaIntensity = (area and area.parabolaIntensity) or 1.0,
            waterfallStyle = (area and area.waterfallStyle) or "Smooth",
            wfPhase1 = wfPhase1,
            wfPhase2 = wfPhase2,
            wfNoise = wfNoise,
            fwTheta = fwTheta,
            fwSpeed = fwSpeed,
            fwPerp = fwPerp,
            fwOrigin = fwOriginEarly,
            critRandX = critRandX,
            critRandY = critRandY,
            usePow = usePow,
            driftPhase = driftPhase,
            meta = meta,
        }

        local ok = AnimEngine:Enqueue(parentKey, ev)
        if ok then
			if tok and ZSBT.Addon and ZSBT.Addon.PerfEnd then ZSBT.Addon:PerfEnd(tok) end
            return
        end
    end

    local animFrame = AcquireAnimFrame()
    local spinElapsed = 0
    local spinDoneOnce = false
    animFrame:SetScript("OnUpdate", function(self, dt)
        elapsed = elapsed + dt
        local progress = elapsed / duration
        if progress >= 1.0 then
            RecycleFontString(fs)
            RecycleIconFS(iconFS)
            if iconTex then iconTex:Hide(); iconTex:SetParent(recyclingBin) end
            RecycleAnimFrame(self)
			if tok and ZSBT.Addon and ZSBT.Addon.PerfEnd then ZSBT.Addon:PerfEnd(tok) end
            return
        end

        if meta and meta.isCrit and meta.critAnim == "Area" and fs and fs.SetRotation then
            local fx = meta.inlineCritFx
            if fx ~= "Spin" then
                pcall(fs.SetRotation, fs, 0)
            elseif fx == "Spin" then
                local inten = tonumber(meta.inlineCritFxIntensity) or 1.0
                if inten < 0 then inten = 0 end
                if inten > 3.0 then inten = 3.0 end
                local spinsPerSec = 0.50 + (0.85 * inten)
                pcall(fs.SetRotation, fs, (elapsed * (math.pi * 2) * spinsPerSec))
            end
        end

        local yOff2 = 0
        local xOff2 = 0

        if usePow then
            --------------------------------------------------------
            -- CRIT "POW" — zoom in BIG, shake hard, hold, fade out
            --------------------------------------------------------
            local scale = 1.0
            local shakeX = 0
            local shakeY = 0

            if progress < 0.07 then
                local zoomProg = progress / 0.07
                scale = 0.15 + (zoomProg * 1.55)
            elseif progress < 0.18 then
                local shakeProg = (progress - 0.07) / 0.11
                local intensity = (1.0 - shakeProg) * 18
                shakeX = math.sin(elapsed * 60) * intensity
                shakeY = math.cos(elapsed * 55) * (intensity * 0.55)
                scale = 1.55 - (shakeProg * 0.35)
            elseif progress < 0.55 then
                local holdProg = (progress - 0.18) / 0.37
                scale = 1.12 - (holdProg * 0.12)
            elseif progress < 0.70 then
                local bounceProg = (progress - 0.55) / 0.15
                scale = 1.0 + math.sin(bounceProg * math.pi) * 0.06
            else
                local fadeProg = (progress - 0.70) / 0.30
                scale = 1.0 - (fadeProg * 0.45)
            end
            -- Position at random spot within the area (pre-computed)
            yOff2 = critRandY + shakeY
            xOff2 = critRandX + shakeX

            local scaledSize = math.max(8, math.floor(effectiveFontSize * scale))
            if scaledSize ~= lastFontSize then
                lastFontSize = scaledSize
                pcall(fs.SetFont, fs, fontFace, scaledSize, outlineFlag or "OUTLINE")
            end

            local alpha = fontAlpha
            if progress < 0.10 then
                alpha = fontAlpha
            elseif progress > 0.70 then
                alpha = fontAlpha * (1.0 - ((progress - 0.70) / 0.30))
            end
            fs:SetAlpha(math.max(0, alpha))

        elseif animStyle == "Static" or animStyle == "static" then
            --------------------------------------------------------
            -- STATIC — fade in, hold, fade out (notifications)
            --------------------------------------------------------
            -- reference Static: no movement; alpha stays full until late fade.
            xOff2 = 0
            yOff2 = 0
            local alpha = fontAlpha
            local fadeStart = 0.80
            if progress >= fadeStart then
                alpha = fontAlpha * (1.0 - ((progress - fadeStart) / (1.0 - fadeStart)))
            end
            fs:SetAlpha(math.max(0, alpha))

        elseif isParabola then
            --------------------------------------------------------
            -- PARABOLA — deep half-moon arc
            --------------------------------------------------------
            -- Match reference's Parabola math:
            -- ScrollUp:  positionY = scrollHeight * progress
            -- ScrollDown:positionY = scrollHeight - scrollHeight * progress
            -- x = (y-mid)^2 / fourA, where fourA = (mid^2)/scrollWidth
            -- CurvedRight mirrors X: x = scrollWidth - x

            local positionY
            if dirMult > 0 then
                positionY = totalDistance * progress
            else
                positionY = totalDistance - (totalDistance * progress)
            end

            -- Convert positionY to anchor-relative offset for our SetPoint call.
            yOff2 = (totalDistance * progress) * dirMult

            local midPoint = totalDistance / 2
            local y = positionY - midPoint
            local inten = (area and tonumber(area.parabolaIntensity)) or 1.0
            if inten <= 0 then inten = 1.0 end
            local fourA = ((midPoint * midPoint) / math.max(1, areaW)) / inten
            local x = (y * y) / fourA

            local positionX
            if paraDir > 0 then
                -- CurvedRight
                positionX = areaW - x
            else
                -- CurvedLeft
                positionX = x
            end

            -- reference's parabola always operates in a left-origin coordinate space.
            -- To match CurvedLeft/CurvedRight semantics, we treat positionX as
            -- the literal offset from the LEFT edge and ignore the area's alignment.
            xOff2 = positionX

            local alpha = fontAlpha
            if progress > 0.30 then
                alpha = fontAlpha * (1.0 - ((progress - 0.30) / 0.70))
            end
            fs:SetAlpha(math.max(0, alpha))

        elseif isFireworks then
            --------------------------------------------------------
            -- FIREWORKS — scatter/bloom burst from an origin edge
            -- Each text gets a random spray vector (hemisphere) so
            -- bursts feel like a scatter shot rather than a line.
            --------------------------------------------------------
            local origin = fwOrigin
            if not origin then
                -- Backstop for any unexpected style strings
                if animStyle:find("Bottom") or animStyle:find("bottom") then origin = "Bottom" end
                if animStyle:find("Top") or animStyle:find("top") then origin = "Top" end
                if animStyle:find("Left") or animStyle:find("left") then origin = "Left" end
                if animStyle:find("Right") or animStyle:find("right") then origin = "Right" end
                if not origin then origin = "Bottom" end
            end

            local t = progress
            -- Ballistic feel: strong initial burst + gravity pullback
            local v = fwSpeed
            local g = 1.25
            local travel = t * v
            local gravity = (t * t) * g

            -- Main axis distance (fast start, slow end)
            local axis = travel - (0.55 * gravity)
            -- Lateral spread (bounded). Using sin avoids tan() blowups near 90deg.
            local side = math.sin(fwTheta) * travel
            -- Perp grows early for bloom, then stabilizes
            local perp = (travel * 0.90) * fwPerp

            if origin == "Bottom" then
                -- Launch upward
                yOff2 = (areaH * 0.80) * axis
                xOff2 = (areaW * 0.55) * side
                xOff2 = xOff2 + (areaW * 0.14) * perp
            elseif origin == "Top" then
                -- Launch downward
                yOff2 = -(areaH * 0.80) * axis
                xOff2 = (areaW * 0.55) * side
                xOff2 = xOff2 + (areaW * 0.14) * perp
            elseif origin == "Left" then
                -- Launch rightward
                xOff2 = (areaW * 0.80) * axis
                yOff2 = (areaH * 0.45) * side
                yOff2 = yOff2 + (areaH * 0.14) * perp
            elseif origin == "Right" then
                -- Launch leftward
                xOff2 = -(areaW * 0.80) * axis
                yOff2 = (areaH * 0.45) * side
                yOff2 = yOff2 + (areaH * 0.14) * perp
            end

            -- Keep sparks roughly within the scroll area region (no clipping frame).
            local maxX = areaW * 0.65
            local maxY = areaH * 0.95
            if xOff2 > maxX then xOff2 = maxX elseif xOff2 < -maxX then xOff2 = -maxX end
            if yOff2 > maxY then yOff2 = maxY elseif yOff2 < -maxY then yOff2 = -maxY end

            local alpha = fontAlpha
            if progress > 0.20 then
                alpha = fontAlpha * (1.0 - ((progress - 0.20) / 0.80))
            end
            fs:SetAlpha(math.max(0, alpha))

        elseif isWaterfall then
            --------------------------------------------------------
            -- WATERFALL — vertical flow with optional wavy/ripple feel
            -- Follows scroll area direction (dirMult).
            --------------------------------------------------------
            local t = progress
            local eased = t * (2.0 - t) -- OutQuad

            -- Primary vertical movement (follow scroll direction)
            yOff2 = (totalDistance * 0.95) * eased * dirMult

            local style = (area and area.waterfallStyle) or "Smooth"
            -- Backward compat: style strings might be stored lowercase
            if style == "smooth" then style = "Smooth" end
            if style == "wavy" then style = "Wavy" end
            if style == "ripple" then style = "Ripple" end
            if style == "turbulent" then style = "Turbulent" end

            local amp = areaW * 0.06
            local w1 = 2.8
            local w2 = 6.5
            local turb = 0
            if style == "Wavy" then
                amp = areaW * 0.10
                w1 = 2.0
                w2 = 4.0
            elseif style == "Ripple" then
                amp = areaW * 0.085
                w1 = 2.4
                w2 = 9.0
            elseif style == "Turbulent" then
                amp = areaW * 0.095
                w1 = 3.8
                w2 = 11.5
                turb = areaW * 0.025
            end

            local wave1 = math.sin((elapsed * w1) + wfPhase1)
            local wave2 = math.sin((elapsed * w2) + wfPhase2)
            xOff2 = (wave1 * amp) + (wave2 * (amp * 0.35))
            if turb > 0 then
                -- pseudo-noise: fast small oscillation keyed by wfNoise seed
                xOff2 = xOff2 + (math.sin((elapsed * 15.0) + (wfNoise * 10.0)) * turb)
            end

            local alpha = fontAlpha
            if progress > 0.30 then
                alpha = fontAlpha * (1.0 - ((progress - 0.30) / 0.70))
            end
            fs:SetAlpha(math.max(0, alpha))

        else
            --------------------------------------------------------
            -- STRAIGHT — clean vertical scroll, up or down
            --------------------------------------------------------

            -- OutQuad easing for smooth deceleration
            local eased = progress * (2.0 - progress)
            yOff2 = (totalDistance * 0.75) * eased * dirMult

            -- Fade: visible for first 50%, fade over last 50%
            local alpha = fontAlpha
            if progress > 0.5 then
                alpha = fontAlpha * (1.0 - ((progress - 0.5) / 0.5))
            end
            fs:SetAlpha(math.max(0, alpha))
        end

        fs:ClearAllPoints()
        if usePow then
            fs:SetPoint("CENTER", parent, "CENTER", xOff2, yOff2)
        else
            -- reference parabola anchors to the left edge (BottomLeft/TopLeft) regardless
            -- of the scroll area's alignment setting.
            local point = startPoint
            if isParabola then
                point = (dirMult > 0) and "BOTTOMLEFT" or "TOPLEFT"
            end
            -- reference Static uses bottom-anchored Y coordinates for stacking.
            if staticSlotY ~= nil then
                if anchorH == "LEFT" then
                    point = "BOTTOMLEFT"
                elseif anchorH == "RIGHT" then
                    point = "BOTTOMRIGHT"
                else
                    point = "BOTTOM"
                end
                fs:SetPoint(point, parent, point, 0, staticSlotY)
            else
                fs:SetPoint(point, parent, point, xOff2, slotOffset + yOff2)
            end
        end

        -- Edge fade: smoothly fade text near top/bottom of area.
        -- Text can go ~20% past the edge before fully invisible.
        -- Skip when the alpha is a secret value (aura-visibility fold owns it).
        local currentAlpha = fs:GetAlpha()
        local alphaSecret = (type(currentAlpha) == "number") and ZSBT.IsSafeNumber and not ZSBT.IsSafeNumber(currentAlpha)
        local absY = alphaSecret and 0 or math.abs(slotOffset + yOff2)
        local fadeStart = areaH * 0.75  -- start fading at 75% of area
        local fadeEnd = areaH * 1.2     -- fully invisible at 120% (slightly past edge)
        if absY > fadeStart then
            local edgeFade = 1.0 - math.min(1.0, (absY - fadeStart) / (fadeEnd - fadeStart))
            currentAlpha = currentAlpha * edgeFade
            fs:SetAlpha(math.max(0, currentAlpha))
        end

        AE_FoldVisibilityAlpha(fs, meta)

        -- Position icon to the left of text, matching alpha
        if iconTex then
            iconTex:ClearAllPoints()
            if meta and meta.iconSide == "right" then
                iconTex:SetPoint("LEFT", fs, "RIGHT", 2, 0)
            else
                iconTex:SetPoint("RIGHT", fs, "LEFT", -2, 0)
            end
            iconTex:SetAlpha(fs:GetAlpha())
        end
        if iconFS then
            iconFS:ClearAllPoints()
            if meta and meta.iconSide == "right" then
                iconFS:SetPoint("LEFT", fs, "RIGHT", 2, 0)
            else
                iconFS:SetPoint("RIGHT", fs, "LEFT", -2, 0)
            end
            iconFS:SetAlpha(fs:GetAlpha())
        end
    end)
end

