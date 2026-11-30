------------------------------------------------------------------------
-- Zore's Scrolling Battle Text - Config shell
-- Left-sidebar page navigation + focused page content, built on ZSBT's
-- AceConfig options.
--
-- Each nav page registers its own options table (ZSBT_pg_<id>) whose
-- args are extracted from ZSBT.BuildOptionsTable(), then is rendered by
-- AceConfigDialog:Open(appName, container) into an AceGUI "Frame"
-- widget reparented inside the page frame. All get/set/hidden logic
-- stays verbatim — this is presentation-only.
--
-- This shell IS the UI. "/zsbt" opens it. The classic AceConfigDialog
-- "ZSBT" window is DISABLED — see Addon:OpenConfig in Core/Init.lua.
------------------------------------------------------------------------

local ADDON_NAME, ZSBT = ...

local L = ZSBT.L

local Shell = {}
ZSBT.ConfigShell = Shell

local ACD = LibStub("AceConfigDialog-3.0", true)
local ACR = LibStub("AceConfigRegistry-3.0", true)
local AceGUI = LibStub("AceGUI-3.0", true)

------------------------------------------------------------------------
-- Teach-a-spell drag capture state (file scope so a page rebuild never
-- orphans the hook closures). Cursor args are ambiguous — GetCursorInfo
-- returns slot/book indices alongside the spellId, and any small number
-- validates as *a* spell name. The pickups carry the true spellId; the
-- action slot is recorded so a bar drag can be restored — the pickup
-- empties the slot before our drop fires, so without the restore the
-- spell would be deleted from the bar.
------------------------------------------------------------------------
local dragActionSlot, dragActionAt, dragSpellId, dragSpellAt
if type(hooksecurefunc) == "function" then
	if type(_G.PickupAction) == "function" then
		hooksecurefunc("PickupAction", function(slot)
			if type(slot) == "number" then
				dragActionSlot = slot
				dragActionAt = GetTime and GetTime() or 0
			end
		end)
	end
	if type(_G.PickupSpell) == "function" then
		hooksecurefunc("PickupSpell", function(id)
			if type(id) == "number" then
				dragSpellId = id
				dragSpellAt = GetTime and GetTime() or 0
			end
		end)
	end
end

------------------------------------------------------------------------
-- Nav pages. getArgs resolves into BuildOptionsTable()
-- output and must return a GROUP table (not bare args): AceConfig only
-- adds a ScrollFrame for mixed leaf+group content one level below a
-- tree node, so each page root holds exactly one group child — the
-- same shape the classic UI's root tree produces.
------------------------------------------------------------------------
local function wrapGroup(label, args)
	return { type = "group", name = label, order = 1, childGroups = "tree", args = args }
end

local NAV = {
	{ id = "general",   label = L["|cFFFFD100General|r"],           order = 1,
	  getArgs = function(a) return a.general end },
	{ id = "profiles",  label = L["|cFFFFD100DB Profiles|r"],      order = 2,
	  getArgs = function(a) return a.profiles end },
	{ id = "combat",    label = L["|cFFFFD100Combat Text|r"],      order = 3,
	  getArgs = function(a)
		  local ct = a.combatText
		  if not (ct and ct.args) then return nil end
		  -- Spam Control lives on its own nav page; drop it here.
		  local copy = {}
		  for k, v in pairs(ct.args) do
			  if k ~= "spamControl" then copy[k] = v end
		  end
		  return wrapGroup(L["|cFFFFD100Combat Text|r"], copy)
	  end },
	{ id = "crits",     label = L["|cFFFFD100Crits|r"],            order = 4,
	  getArgs = function(a) return a.crits end },
	{ id = "alerts",    label = L["|cFFFFD100Alerts|r"],           order = 5,
	  getArgs = function(a) return a.alerts end },
	{ id = "resources", label = L["|cFFFFD100Resources|r"],        order = 6,
	  getArgs = function(a)
		  local r = a.resources
		  local rt = r and r.args and r.args.resourceTracker
		  if not (rt and rt.args) then return nil end
		  return wrapGroup(L["|cFFFFD100Resource Tracker|r"], rt.args)
	  end },
	{ id = "areas",     label = L["|cFFFFD100Scroll Areas|r"],     order = 7,
	  getArgs = function(a) return a.scrollAreas end },
	{ id = "spam",      label = L["|cFFFFD100Spam Control|r"],     order = 8,
	  getArgs = function(a)
		  local ct = a.combatText
		  local sc = ct and ct.args and ct.args.spamControl
		  if not (sc and sc.args) then return nil end
		  return wrapGroup(L["|cFFFFD100Spam Control|r"], sc.args)
	  end },
	{ id = "class",     label = L["|cFFFFD100Class|r"],            order = 9,
	  customPage = true },
	{ id = "guide",     label = L["|cFFFFD100User Guide|r"],       order = 10,
	  getArgs = function(a) return a.userGuide end },
	{ id = "help",      label = L["|cFFFFD100Help and Support|r"], order = 11,
	  getArgs = function(a) return a.maintenance end },
	{ id = "donate",    label = L["|cFFFFD100Donate|r"],           order = 12,
	  customPage = true },
}

local DEFAULT_W, DEFAULT_H = ZSBT.CONFIG_WIDTH or 900, ZSBT.CONFIG_HEIGHT or 820
local MIN_W, MIN_H = 640, 480
local SIDE_W = 150

local frame, content, sidebar
local navButtons = {}
local pageFrames = {}
local pageWidgets = {}
local pageFed = {}
local activePage
local registeredApps = {}

------------------------------------------------------------------------
-- NotifyChange fan-out: arg set() functions call NotifyChange("ZSBT"),
-- but page widgets live under ZSBT_pg_* app names. Fan "ZSBT" out to
-- every registered page app so hidden/disabled/order deps refresh.
------------------------------------------------------------------------
local function installNotifyFanout()
	if not ACR or ACR._zsbtShellFanout then return end
	ACR._zsbtShellFanout = true
	local orig = ACR.NotifyChange
	ACR.NotifyChange = function(self, appName, ...)
		orig(self, appName, ...)
		if appName == "ZSBT" then
			for app in pairs(registeredApps) do
				orig(self, app)
			end
		end
	end
end

------------------------------------------------------------------------
-- Shell chrome
------------------------------------------------------------------------
local COL = {
	bg      = { 0.055, 0.065, 0.085, 0.97 },
	sidebar = { 0.075, 0.09, 0.115, 1.0 },
	track   = { 0.16, 0.19, 0.24, 1.0 },
	accent  = { 1.00, 0.82, 0.00, 1.0 },   -- ZSBT gold
	text    = { 0.92, 0.93, 0.95, 1.0 },
}

local function setBg(f, color, border)
	f:SetBackdrop({
		bgFile = "Interface\\Buttons\\WHITE8X8",
		edgeFile = "Interface\\Buttons\\WHITE8X8",
		tile = true, tileSize = 8, edgeSize = 1,
		insets = { left = 1, right = 1, top = 1, bottom = 1 },
	})
	f:SetBackdropColor(color[1], color[2], color[3], color[4] or 1)
	if border then f:SetBackdropBorderColor(border[1], border[2], border[3], border[4]) end
end

local function shellFont(parent, size, color, text)
	local fs = parent:CreateFontString(nil, "OVERLAY")
	fs:SetFont(GameFontNormal:GetFont())
	fs:SetTextColor(color[1], color[2], color[3], color[4] or 1)
	fs:SetText(text or "")
	-- No SetHeight: a fontstring auto-sizes to its text. Pinning it to
	-- one line silently clipped every multi-line message on these pages.
	return fs
end

local function getShellSize()
	local g = ZSBT.db and ZSBT.db.profile and ZSBT.db.profile.general
	local s = g and g.configShellSize
	local w = (type(s) == "table" and tonumber(s.width)) or DEFAULT_W
	local h = (type(s) == "table" and tonumber(s.height)) or DEFAULT_H
	-- Clamp restored sizes to the same bounds the grip enforces — a
	-- persisted out-of-range value (unbounded-resize session, different
	-- resolution, UI-scale change) would otherwise restore huge forever.
	local mw = math.max(MIN_W, math.floor(GetScreenWidth() or DEFAULT_W))
	local mh = math.max(MIN_H, math.floor(GetScreenHeight() or DEFAULT_H))
	w = math.min(math.max(w, MIN_W), mw)
	h = math.min(math.max(h, MIN_H), mh)
	return w, h
end

local function saveShellSize()
	if not frame then return end
	local w, h = frame:GetWidth(), frame:GetHeight()
	ZSBT.db.profile.general = ZSBT.db.profile.general or {}
	ZSBT.db.profile.general.configShellSize = { width = w, height = h }
end

local function buildShell()
	if frame then return end
	frame = CreateFrame("Frame", "ZSBT_ConfigShell", UIParent, "BackdropTemplate")
	local w, h = getShellSize()
	frame:SetSize(w, h)
	frame:SetPoint("CENTER")
	frame:SetMovable(true)
	frame:EnableMouse(true)
	frame:RegisterForDrag("LeftButton")
	frame:SetScript("OnDragStart", frame.StartMoving)
	frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
	frame:SetResizable(true)
	-- Max bound = screen size: an unbounded resize can grow the frame
	-- past the display and strand the grip off-screen (the stuck-huge
	-- window bug). Floor the max at the min for tiny resolutions.
	local maxW = math.max(MIN_W, math.floor(GetScreenWidth() or DEFAULT_W))
	local maxH = math.max(MIN_H, math.floor(GetScreenHeight() or DEFAULT_H))
	frame:SetResizeBounds(MIN_W, MIN_H, maxW, maxH)
	frame:SetFrameStrata("DIALOG")
	frame:SetClampedToScreen(true)
	setBg(frame, COL.bg, { 0.35, 0.55, 0.35, 1 })

	-- Drag strip across the top
	local drag = CreateFrame("Frame", nil, frame)
	drag:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, -4)
	drag:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 0, -4)
	drag:SetHeight(30)
	drag:EnableMouse(true)
	drag:RegisterForDrag("LeftButton")
	drag:SetScript("OnDragStart", function() frame:StartMoving() end)
	drag:SetScript("OnDragStop", function() frame:StopMovingOrSizing() end)

	local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
	close:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -4, -4)

	-- Resize grip (bottom-right), persists size on release.
	-- UIPanelResizeButtonTemplate does not exist on this client — custom grip.
	local rs = CreateFrame("Button", nil, frame)
	rs:SetSize(18, 18)
	rs:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -4, 4)
	rs:EnableMouse(true)
	rs:RegisterForDrag("LeftButton")
	rs:SetScript("OnMouseDown", function() frame:StartSizing("BOTTOMRIGHT") end)
	rs:SetScript("OnMouseUp", function()
		frame:StopMovingOrSizing()
		saveShellSize()
	end)
	for i = 1, 2 do
		local line = rs:CreateTexture(nil, "ARTWORK")
		local sz = 14 - (i - 1) * 6
		line:SetSize(sz, sz)
		line:SetPoint("BOTTOMRIGHT", -4 + (i - 1) * 3, 4 - (i - 1) * 3)
		line:SetTexture(137057) -- Interface\\Tooltips\\UI-Tooltip-Border
		local x = 0.1 * sz / 17
		line:SetTexCoord(0.05 - x, 0.5, 0.05, 0.5 + x, 0.05, 0.5 - x, 0.5 + x, 0.5)
	end

	sidebar = CreateFrame("Frame", nil, frame, "BackdropTemplate")
	sidebar:SetWidth(SIDE_W)
	sidebar:SetPoint("TOPLEFT", frame, "TOPLEFT", 8, -8)
	sidebar:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 8, 8)
	setBg(sidebar, COL.sidebar)

	-- Title pinned to the bottom of the nav sidebar
	local title = shellFont(sidebar, 12, COL.text,
		"ZSBT  |cFF888888v" .. tostring(ZSBT.VERSION or "?"))
	title:SetPoint("BOTTOM", sidebar, "BOTTOM", 0, 10)

	content = CreateFrame("Frame", nil, frame)
	content:SetPoint("TOPLEFT", frame, "TOPLEFT", SIDE_W + 18, -12)
	content:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -14, 14)

	navButtons, pageFrames, pageWidgets, pageFed = {}, {}, {}, {}
	local navY = -14
	for _, nav in ipairs(NAV) do
		local b = CreateFrame("Button", nil, sidebar, "BackdropTemplate")
		b:SetSize(SIDE_W - 16, 30)
		b:SetPoint("TOP", sidebar, "TOP", 0, navY)
		setBg(b, COL.sidebar, COL.track)
		local t = shellFont(b, 14, COL.text, nav.label)
		t:SetPoint("LEFT", b, "LEFT", 12, 0)
		b._label = t
		b:SetScript("OnClick", function() Shell:ShowPage(nav.id) end)
		navButtons[nav.id] = b
		navY = navY - 36
	end
end

------------------------------------------------------------------------
-- Donate page: custom content (no AceConfig options). WoW has no addon
-- API for opening external URLs, so the Ko-fi link is shown in a
-- selectable edit box for copy/paste.
------------------------------------------------------------------------
-- Class page: custom content (no AceConfig options). Shows the active
-- class module, its live attribution state (learned schools, guardian
-- activity, tracked casts), and the class tweaks the module exposes.
-- Refreshes on every show — guardian windows count down in real time.
local function buildClassPage(pf)
	local title = shellFont(pf, 18, COL.accent,
		L["|cFFFFD100Class Module|r"])
	title:SetPoint("TOP", pf, "TOP", 0, -20)

	local body = shellFont(pf, 13, COL.text, "")
	body:SetWidth(620)
	body:SetJustifyH("LEFT")
	body:SetPoint("TOPLEFT", pf, "TOPLEFT", 20, -56)

	-- Long descriptions live in hover tooltips so the page stays compact.
	-- Word-wrap manually: GameTooltip's own wrap flag depends on a width
	-- that isn't set for a fresh tooltip, so wrapped text ran clipped.
	local function tipWrap(s, limit)
		local lines, line = {}, ""
		for w in tostring(s):gmatch("%S+") do
			if #line > 0 and #line + 1 + #w > limit then
				lines[#lines + 1] = line
				line = w
			else
				line = (#line > 0) and (line .. " " .. w) or w
			end
		end
		if #line > 0 then lines[#lines + 1] = line end
		return lines
	end
	local function attachTip(f, tipFn)
		f:SetScript("OnEnter", function(self)
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			GameTooltip:SetClampedToScreen(true)
			GameTooltip:ClearLines()
			for _, ln in ipairs(tipWrap(tipFn(), 52)) do
				GameTooltip:AddLine(ln, 1, 1, 1)
			end
			-- Line 1 renders in the larger header font by default — pin
			-- every line to the body font so wrapped text is one size.
			local bodyFont = GameTooltipText or GameFontHighlightSmall
			for i = 1, GameTooltip:NumLines() do
				local fs = _G["GameTooltipTextLeft" .. i]
				if fs then fs:SetFontObject(bodyFont) end
			end
			GameTooltip:Show()
		end)
		f:SetScript("OnLeave", function()
			GameTooltip:Hide()
			-- Restore line 1's header font — GameTooltip is shared state
			-- and the next user's tooltip expects the default.
			local fs = GameTooltipTextLeft1
			if fs and GameTooltipHeaderText then fs:SetFontObject(GameTooltipHeaderText) end
		end)
	end

	-- Class-flavored guardian naming for the tooltip (module-declared).
	local function guardianLabel()
		local mod = ZSBT.ClassDB and ZSBT.ClassDB.ActiveModule
			and ZSBT.ClassDB.ActiveModule()
		return (mod and mod.guardianLabel) or L["your pets and guardians"]
	end

	-- Toggle set is module-declared (mod.toggles): only supported keys
	-- render. Hints are tooltips, not inline text.
	local toggleDefs = {
		{ key = "resolveGuardians",
			label = L["Name guardian spells"],
			tip = function()
				return (L["Guardian damage (%s) is named from summon tracking. Off = those hits fall back to generic pet damage."])
					:format(guardianLabel())
			end,
			get = function(prof) return not (prof and prof.classModule and prof.classModule.resolveGuardians == false) end,
			set = function(prof, v) prof.classModule.resolveGuardians = v end,
		},
		-- namePetMelee lives in General > Outgoing Accuracy (and the
		-- quick-bar Outgoing menu) — module still declares support via
		-- mod.toggles so those surfaces can gate it.
	}
	local toggles = {}
	for _, def in ipairs(toggleDefs) do
		if ZSBT.ClassDB and ZSBT.ClassDB.SupportsToggle
			and ZSBT.ClassDB.SupportsToggle(def.key) then
			local cb = CreateFrame("CheckButton", nil, pf, "InterfaceOptionsCheckButtonTemplate")
			cb:SetPoint("TOPLEFT", body, "BOTTOMLEFT", -4, -8 - #toggles * 26)
			cb.Text:SetText(def.label)
			cb.Text:SetTextColor(1, 1, 1)
			cb:SetScript("OnClick", function(self)
				local prof = ZSBT.db and ZSBT.db.profile
				if not prof then return end
				prof.classModule = prof.classModule or {}
				def.set(prof, self:GetChecked() == true)
			end)
			attachTip(cb, def.tip)
			toggles[#toggles + 1] = { def = def, cb = cb }
		end
	end

	-- Status detail (inferred schools, active guardians) spans full width
	-- under the toggles, above the split panes.
	local detail = shellFont(pf, 12, COL.dim or COL.text, "")
	detail:SetWidth(620)
	detail:SetJustifyH("LEFT")
	if toggles[#toggles] then
		detail:SetPoint("TOPLEFT", toggles[#toggles].cb, "BOTTOMLEFT", -4, -10)
	else
		detail:SetPoint("TOPLEFT", body, "BOTTOMLEFT", 4, -16)
	end

	--------------------------------------------------------------------
	-- Split panes: module knowledge scrolls on the left; teach-a-spell
	-- and taught spells sit in a right column. Both panes anchor to the
	-- page edges so they track the resizable window.
	--------------------------------------------------------------------
	local knowledgeTitle = shellFont(pf, 12, COL.accent,
		L["|cFFFFD100Module knowledge|r"])
	knowledgeTitle:SetPoint("TOPLEFT", detail, "BOTTOMLEFT", 0, -16)

	local knowledgeScroll = CreateFrame("ScrollFrame", nil, pf, "UIPanelScrollFrameTemplate")
	knowledgeScroll:SetPoint("TOPLEFT", knowledgeTitle, "BOTTOMLEFT", 0, -6)
	knowledgeScroll:SetPoint("BOTTOMRIGHT", pf, "BOTTOM", -10, 8)
	local knowledgeChild = CreateFrame("Frame", nil, knowledgeScroll)
	knowledgeChild:SetSize(420, 1)
	knowledgeScroll:SetScrollChild(knowledgeChild)

	local rightCol = CreateFrame("Frame", nil, pf)
	rightCol:SetPoint("TOPRIGHT", pf, "TOPRIGHT", -8, 0)
	rightCol:SetPoint("TOP", knowledgeTitle, "TOP", 0, 0)
	rightCol:SetPoint("BOTTOMLEFT", pf, "BOTTOM", 10, 8)

	local teachTitle = shellFont(rightCol, 12, COL.accent,
		L["|cFFFFD100Teach a spell|r"])
	teachTitle:SetPoint("TOPLEFT", rightCol, "TOPLEFT", 0, 0)

	-- Drop row: label text left, drop target right styled as a Blizzard
	-- empty action-bar slot (reads as "a spell goes here" instead of a
	-- random ability icon). A taught spell's icon shows inside the slot.
	local dropRow = CreateFrame("Frame", nil, rightCol)
	dropRow:SetPoint("TOPLEFT", teachTitle, "BOTTOMLEFT", 0, -6)
	dropRow:SetSize(240, 64)
	local dropLabel = shellFont(dropRow, 11, COL.dim or COL.text,
		L["Drag a spell from your bar or spellbook here"])
	dropLabel:SetPoint("TOPLEFT", dropRow, "TOPLEFT", 0, -8)
	dropLabel:SetWidth(160)
	dropLabel:SetJustifyH("LEFT")
	local drop = CreateFrame("Button", nil, dropRow)
	drop:SetSize(56, 56)
	drop:SetPoint("LEFT", dropLabel, "RIGHT", 6, 4)
	local dropSlot = drop:CreateTexture(nil, "BACKGROUND")
	dropSlot:SetAllPoints()
	dropSlot:SetTexture("Interface\\Buttons\\UI-Quickslot2")
	local dropText = shellFont(drop, 10, COL.dim or COL.text, "DROP")
	dropText:SetPoint("CENTER", drop, "CENTER", 0, 0)
	local dropIcon = drop:CreateTexture(nil, "ARTWORK")
	dropIcon:SetPoint("TOPLEFT", 6, -6)
	dropIcon:SetPoint("BOTTOMRIGHT", -6, 6)
	dropIcon:SetTexCoord(0.07, 0.93, 0.07, 0.93)

	local roleState = { role = "auto" }
	local roleDefs = {
		{ key = "auto",    label = L["Auto (guess)"] },
		{ key = "dot",     label = L["Damage over Time"] },
		{ key = "channel", label = L["Channeled"] },
		{ key = "cast",    label = L["Multi-hit cast"] },
	}
	local roleCbs = {}
	for i, rd in ipairs(roleDefs) do
		local cb = CreateFrame("CheckButton", nil, rightCol, "InterfaceOptionsCheckButtonTemplate")
		cb:SetSize(24, 24)
		cb:SetPoint("TOPLEFT", dropRow, "BOTTOMLEFT", -4, -4 - (i - 1) * 26)
		cb.Text:SetText(rd.label)
		cb.Text:SetTextColor(1, 1, 1)
		cb:SetScript("OnClick", function(self)
			roleState.role = rd.key
			for _, other in ipairs(roleCbs) do
				other:SetChecked(other == self)
			end
		end)
		cb:SetChecked(rd.key == roleState.role)
		roleCbs[i] = cb
	end

	local budgetBox = CreateFrame("EditBox", nil, rightCol, "InputBoxTemplate")
	budgetBox:SetSize(44, 20)
	budgetBox:SetPoint("LEFT", roleCbs[4], "RIGHT", 120, 0)
	budgetBox:SetAutoFocus(false)
	budgetBox:SetNumeric(true)
	budgetBox:SetMaxLetters(3)
	budgetBox:SetText("5")
	budgetBox:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
	local budgetLabel = shellFont(rightCol, 11, COL.dim or COL.text, L["hits"])
	budgetLabel:SetPoint("LEFT", budgetBox, "RIGHT", 6, 0)
	attachTip(budgetBox, function()
		return L["How many hits one cast of this spell may name."]
	end)

	local confirmFs = shellFont(rightCol, 11, COL.text, "")
	confirmFs:SetPoint("TOPLEFT", roleCbs[4], "BOTTOMLEFT", 4, -10)
	confirmFs:SetWidth(300)
	confirmFs:SetJustifyH("LEFT")

	local taughtTitle = shellFont(rightCol, 12, COL.accent,
		L["|cFFFFD100Taught spells|r"])
	taughtTitle:SetPoint("TOPLEFT", confirmFs, "BOTTOMLEFT", -4, -14)

	local taughtRows = {}
	local refreshTaught

	local function dragNow()
		return GetTime and GetTime() or 0
	end
	local function nameFor(sid)
		local nm = ZSBT.CleanSpellName and ZSBT.CleanSpellName(sid)
		return (type(nm) == "string" and nm ~= "") and nm or nil
	end
	local function slotSpell(slot)
		if type(_G.GetActionInfo) ~= "function" then return nil end
		local ok, at, aid = pcall(GetActionInfo, slot)
		if ok and at == "spell" and type(aid) == "number" and aid > 0 then
			return aid
		end
		return nil
	end

	-- Pickup records win (true spellId); cursor args are last resort.
	-- Returns spellId, name, sourceSlot(optional).
	local function resolveDrag()
		local now = dragNow()
		if dragSpellId and (now - (dragSpellAt or -99)) < 3 then
			local nm = nameFor(dragSpellId)
			if nm then
				local slot = (dragActionAt and (now - dragActionAt) < 3)
					and dragActionSlot or nil
				return dragSpellId, nm, slot
			end
		end
		if dragActionSlot and dragActionAt and (now - dragActionAt) < 3 then
			local aid = slotSpell(dragActionSlot)
			local nm = aid and nameFor(aid)
			if nm then return aid, nm, dragActionSlot end
		end
		if type(GetCursorInfo) ~= "function" then return nil end
		local ctype, a1, a2, a3 = GetCursorInfo()
		if ctype == "action" and type(a1) == "number" then
			local aid = slotSpell(a1)
			local nm = aid and nameFor(aid)
			if nm then return aid, nm, a1 end
		end
		if ctype ~= "spell" then return nil end
		for _, v in ipairs({ a3, a2, a1 }) do
			if type(v) == "number" and v > 0 then
				local nm = nameFor(v)
				if nm then return v, nm, nil end
			end
		end
		return nil
	end

	local function applyTeach(sid, nm)
		local known = ZSBT.ClassDB and ZSBT.ClassDB.KnowsSpell
			and ZSBT.ClassDB.KnowsSpell(sid) or nil
		if known then
			confirmFs:SetText(("|cFFFFAA00%s|r (%d) already known: %s")
				:format(tostring(nm), sid, tostring(known)))
			return
		end
		local budget = tonumber(budgetBox:GetText())
		local role = roleState.role
		if role == "auto" and ZSBT.ClassDB and ZSBT.ClassDB.InferRole then
			role = ZSBT.ClassDB.InferRole(sid)
		end
		if ZSBT.ClassDB and ZSBT.ClassDB.TeachSpell
			and ZSBT.ClassDB.TeachSpell(sid, nm, role, budget) then
			confirmFs:SetText(("|cFF55FF55+%s|r (%d) → %s")
				:format(tostring(nm), sid, tostring(role)))
			local tex = C_Spell and C_Spell.GetSpellTexture
				and C_Spell.GetSpellTexture(sid)
			if tex then
				dropIcon:SetTexture(tex)
				dropText:Hide()
			end
			if refreshTaught then refreshTaught() end
		end
	end

	local function tryTeach()
		local sid, nm, srcSlot = resolveDrag()
		if not sid then return end
		if ClearCursor then ClearCursor() end
		-- Restore a bar-dragged spell into its source slot; a pickup
		-- empties the slot before our drop fires. PickupSpell and
		-- PlaceAction are protected in combat — a block raises
		-- ADDON_ACTION_BLOCKED, which pcall cannot shield, so the
		-- restore is skipped under lockdown instead.
		if srcSlot and type(_G.PickupSpell) == "function"
			and type(_G.PlaceAction) == "function"
			and not (InCombatLockdown and InCombatLockdown()) then
			pcall(PickupSpell, sid)
			pcall(PlaceAction, srcSlot)
		end
		dragActionSlot, dragSpellId = nil, nil
		applyTeach(sid, nm)
	end
	drop:SetScript("OnReceiveDrag", tryTeach)
	drop:SetScript("OnClick", tryTeach)

	local taughtMore = shellFont(rightCol, 11, COL.dim or COL.text, "")
	taughtMore:Hide()

	refreshTaught = function()
		local list = (ZSBT.ClassDB and ZSBT.ClassDB.TaughtList)
			and ZSBT.ClassDB.TaughtList() or {}
		local MAX_ROWS = 12
		local need = math.max(#taughtRows, math.min(#list, MAX_ROWS))
		for i = 1, need do
			local row = taughtRows[i]
			local e = list[i]
			if e and i <= MAX_ROWS then
				if not row then
					row = {}
					row.fs = shellFont(rightCol, 11, COL.text, "")
					row.fs:SetPoint("TOPLEFT", taughtTitle, "BOTTOMLEFT", 10, -6 - (i - 1) * 16)
					row.rm = CreateFrame("Button", nil, rightCol)
					row.rm:SetSize(16, 16)
					row.rm:SetPoint("LEFT", row.fs, "RIGHT", 8, 0)
					local rmT = shellFont(row.rm, 11, COL.dim or COL.text, "x")
					rmT:SetAllPoints()
					row.rm:SetScript("OnClick", function()
						if row._sid and ZSBT.ClassDB and ZSBT.ClassDB.Unteach then
							ZSBT.ClassDB.Unteach(row._sid)
						end
						refreshTaught()
					end)
					taughtRows[i] = row
				end
				row._sid = e.sid
				local label = ("%s (%d) . %s")
					:format(tostring(e.name), e.sid, tostring(e.role))
				if e.role == "cast" and e.budget then
					label = label .. (" x%d"):format(tonumber(e.budget) or 0)
				end
				row.fs:SetText(label)
				row.fs:Show()
				row.rm:Show()
			elseif row then
				row._sid = nil
				row.fs:Hide()
				row.rm:Hide()
			end
		end
		if #list > MAX_ROWS then
			taughtMore:SetText(("+%d more"):format(#list - MAX_ROWS))
			taughtMore:SetPoint("TOPLEFT", taughtTitle, "BOTTOMLEFT", 10, -6 - MAX_ROWS * 16)
			taughtMore:Show()
		else
			taughtMore:Hide()
		end
	end

	--------------------------------------------------------------------
	-- Spellbook flyout: a movable pop-out panel listing the player's
	-- spellbook entries, anchored just outside the page's right edge.
	-- Parented to the class page so it hides when the page does. Rows
	-- drag via C_Spell.PickupSpell — the pickup hook captures the exact
	-- id and no bar slot is emptied. Clicking a row teaches directly.
	--------------------------------------------------------------------
	local flyout = CreateFrame("Frame", nil, pf, "BackdropTemplate")
	flyout:SetSize(250, 420)
	flyout:SetPoint("TOPLEFT", pf, "TOPRIGHT", 10, 0)
	flyout:SetMovable(true)
	flyout:EnableMouse(true)
	flyout:RegisterForDrag("LeftButton")
	flyout:SetScript("OnDragStart", function(self) self:StartMoving() end)
	flyout:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
	flyout:Hide()
	setBg(flyout, COL.sidebar)
	local flyTitle = shellFont(flyout, 12, COL.accent, L["Spellbook"])
	flyTitle:SetPoint("TOP", flyout, "TOP", 0, -8)

	local flyScroll = CreateFrame("ScrollFrame", nil, flyout, "UIPanelScrollFrameTemplate")
	flyScroll:SetPoint("TOPLEFT", flyout, "TOPLEFT", 4, -30)
	flyScroll:SetPoint("BOTTOMRIGHT", flyout, "BOTTOMRIGHT", -24, 8)
	local flyChild = CreateFrame("Frame", nil, flyScroll)
	flyChild:SetSize(200, 1)
	flyScroll:SetScrollChild(flyChild)

	-- Grid layout matching the in-game spellbook: labeled section per
	-- skill line, larger icon cells. Only class + current-spec lines —
	-- "General" and other-spec lines are skipped; entries dedup by
	-- spellID (the same spell appears under multiple skill lines).
	local flyRows = {}
	local flyHeaders = {}
	local flyEmpty
	local GRID_COLS = 4
	local GRID_CELL = 48

	local function buildSpellList()
		local seen = {}
		local sections = {}
		if C_SpellBook and C_SpellBook.GetNumSpellBookSkillLines
			and C_SpellBook.GetSpellBookItemInfo and Enum
			and Enum.SpellBookSpellBank and Enum.SpellBookItemType then
			local n = C_SpellBook.GetNumSpellBookSkillLines() or 0
			for li = 1, n do
				local info = C_SpellBook.GetSpellBookSkillLineInfo
					and C_SpellBook.GetSpellBookSkillLineInfo(li)
				local name = info and info.name
				local skip = not info
					or info.shouldHide
					or type(info.offSpecID) == "number"
					or (type(name) == "string" and name == "General")
				if not skip then
					local sec = { name = tostring(name or "?"), items = {} }
					local count = info and (info.numSpellBookItems or 0) or 0
					local base = info and (info.itemIndexOffset or 0) or 0
					for j = 1, count do
						local ok, it = pcall(C_SpellBook.GetSpellBookItemInfo,
							base + j, Enum.SpellBookSpellBank.Player)
						local sid = ok and type(it) == "table"
							and it.itemType == Enum.SpellBookItemType.Spell
							and not it.isOffSpec
							and (it.spellID or it.actionID) or nil
						if sid and not seen[sid] then
							seen[sid] = true
							sec.items[#sec.items + 1] = {
								sid = sid,
								name = it.name or "?",
								icon = it.iconID or it.iconFileID,
							}
						end
					end
					if #sec.items > 0 then sections[#sections + 1] = sec end
				end
			end
		end

		local y, r, h = -4, 0, 0
		for _, sec in ipairs(sections) do
			h = h + 1
			local hdr = flyHeaders[h]
			if not hdr then
				hdr = shellFont(flyChild, 12, COL.accent, "")
				flyHeaders[h] = hdr
			end
			hdr:SetPoint("TOPLEFT", flyChild, "TOPLEFT", 2, y)
			hdr:SetText(sec.name)
			hdr:Show()
			y = y - 18
			table.sort(sec.items, function(a, b)
				return tostring(a.name) < tostring(b.name)
			end)
			for i, e in ipairs(sec.items) do
				r = r + 1
				local row = flyRows[r]
				if not row then
					local btn = CreateFrame("Button", nil, flyChild)
					btn:SetSize(40, 40)
					btn:RegisterForDrag("LeftButton")
					local tex = btn:CreateTexture(nil, "ARTWORK")
					tex:SetAllPoints()
					tex:SetTexCoord(0.07, 0.93, 0.07, 0.93)
					row = { btn = btn, tex = tex }
					row.btn:SetScript("OnDragStart", function()
						-- PickupSpell is protected: blocked in combat,
						-- pcall cannot shield ADDON_ACTION_BLOCKED.
						if row._sid and not (InCombatLockdown and InCombatLockdown()) then
							local pick = (C_Spell and C_Spell.PickupSpell) or _G.PickupSpell
							if type(pick) == "function" then pick(row._sid) end
						end
					end)
					row.btn:SetScript("OnClick", function()
						if row._sid then
							local nm = nameFor(row._sid) or tostring(row._sid)
							applyTeach(row._sid, nm)
						end
					end)
					row.btn:SetScript("OnEnter", function(self)
						if row._sid then
							GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
							GameTooltip:SetText(tostring(row._name or "?"))
							GameTooltip:AddLine(tostring(row._sid), 0.6, 0.6, 0.6)
							GameTooltip:Show()
						end
					end)
					row.btn:SetScript("OnLeave", function() GameTooltip:Hide() end)
					flyRows[r] = row
				end
				row._sid = e.sid
				row._name = e.name
				local col = (i - 1) % GRID_COLS
				local ri = math.floor((i - 1) / GRID_COLS)
				row.btn:SetPoint("TOPLEFT", flyChild, "TOPLEFT",
					2 + col * GRID_CELL, y - ri * GRID_CELL)
				row.tex:SetTexture(e.icon or 134400)
				row.btn:Show()
			end
			y = y - math.ceil(#sec.items / GRID_COLS) * GRID_CELL - 10
		end
		for i = r + 1, #flyRows do flyRows[i].btn:Hide() end
		for i = h + 1, #flyHeaders do flyHeaders[i]:Hide() end
		flyChild:SetHeight(math.max(1, -y + 6))
		if r == 0 then
			if not flyEmpty then
				flyEmpty = shellFont(flyChild, 11, COL.dim or COL.text,
					L["Spellbook enumeration unavailable"])
				flyEmpty:SetPoint("TOPLEFT", flyChild, "TOPLEFT", 4, -4)
			end
			flyEmpty:Show()
		elseif flyEmpty then
			flyEmpty:Hide()
		end
	end

	local flyoutBuilt = false
	local spellBtn = CreateFrame("Button", nil, rightCol, "UIPanelButtonTemplate")
	spellBtn:SetSize(90, 22)
	spellBtn:SetPoint("TOPRIGHT", rightCol, "TOPRIGHT", 0, 0)
	spellBtn:SetText(L["Spellbook"])
	spellBtn:SetScript("OnClick", function()
		if flyout:IsShown() then
			flyout:Hide()
		else
			if not flyoutBuilt then
				flyoutBuilt = true
				buildSpellList()
			end
			flyout:Show()
		end
	end)

	--------------------------------------------------------------------
	-- Module knowledge rows are clickable: DoT/Channel/Cast rows expand
	-- a shared tuning panel INSIDE the scroll (accordion — the rows below
	-- re-flow under it, nothing overlaps). The panel edits profile-level
	-- per-spell overrides; the module file stays the authored default.
	--------------------------------------------------------------------
	local knowledgeRows = {}
	local selectedKey = nil
	local detailPanel, dW = nil, nil
	local refreshKnowledge
	local DETAIL_H = 150

	local function rowKey(e)
		return tostring(e.kind) .. ":" .. tostring(e.name)
	end

	local function setOverride(name, key, val)
		local prof = ZSBT.db and ZSBT.db.profile
		if not prof then return end
		prof.classModule = prof.classModule or {}
		local so = prof.classModule.spellOverrides or {}
		prof.classModule.spellOverrides = so
		local ov = so[name] or {}
		so[name] = ov
		ov[key] = val
		if next(ov) == nil then so[name] = nil end
		if next(so) == nil then prof.classModule.spellOverrides = nil end
	end

	local function numBox(parent, x, y)
		local eb = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
		eb:SetSize(46, 18)
		eb:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
		eb:SetAutoFocus(false)
		eb:SetMaxLetters(6)
		eb:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
		return eb
	end

	local function panelLabel(x, y, text)
		local fs = shellFont(detailPanel, 10, COL.dim or COL.text, text)
		fs:SetPoint("TOPLEFT", detailPanel, "TOPLEFT", x, y)
		return fs
	end

	local function fieldRow(y, l1, l2)
		local a = { lbl = panelLabel(10, y, l1), eb = numBox(detailPanel, 132, y + 4) }
		local b = { lbl = panelLabel(206, y, l2), eb = numBox(detailPanel, 332, y + 4) }
		return a, b
	end

	local function fmtNum(v)
		if type(v) ~= "number" then return "" end
		return (v == math.floor(v)) and tostring(v) or ("%.2f"):format(v)
	end

	local function commitNum(eb, name, key, lo, hi)
		local raw = eb:GetText()
		local v = tonumber(raw)
		if v ~= nil and v >= lo and v <= hi then
			setOverride(name, key, v)
		elseif raw == "" then
			setOverride(name, key, nil)
		else
			return false
		end
		return true
	end

	local function ensureDetailPanel()
		if detailPanel then return end
		detailPanel = CreateFrame("Frame", nil, knowledgeChild, "BackdropTemplate")
		detailPanel:SetSize(400, DETAIL_H)
		setBg(detailPanel, { 0.10, 0.11, 0.14, 0.95 },
			{ COL.accent[1], COL.accent[2], COL.accent[3], 0.55 })
		dW = {}

		dW.cbEnabled = CreateFrame("CheckButton", nil, detailPanel, "InterfaceOptionsCheckButtonTemplate")
		dW.cbEnabled:SetSize(22, 22)
		dW.cbEnabled:SetPoint("TOPLEFT", detailPanel, "TOPLEFT", 6, -5)
		dW.cbEnabled.Text:SetText(L["Enabled"])
		dW.cbEnabled.Text:SetTextColor(1, 1, 1)
		attachTip(dW.cbEnabled, function()
			return L["Uncheck to stop naming this spell's damage — its hits will show unnamed."]
		end)

		dW.cbNoLearn = CreateFrame("CheckButton", nil, detailPanel, "InterfaceOptionsCheckButtonTemplate")
		dW.cbNoLearn:SetSize(22, 22)
		dW.cbNoLearn:SetPoint("TOPLEFT", detailPanel, "TOPLEFT", 150, -5)
		dW.cbNoLearn.Text:SetText(L["Ignore learned data"])
		dW.cbNoLearn.Text:SetTextColor(1, 1, 1)
		attachTip(dW.cbNoLearn, function()
			return L["Lock this spell to the built-in tick timing and ignore anything the addon has learned about it."]
		end)

		dW.tol, dW.fd = fieldRow(-34, L["Timing tolerance"], L["First-tick delay"])
		attachTip(dW.tol.eb, function()
			return L["How far off the expected tick time a hit can be and still get this spell's name, in seconds (0.15-0.80). Raise it if ticks show up unnamed."]
		end)
		attachTip(dW.fd.eb, function()
			return L["Seconds before the first tick after the spell lands — for spells whose damage arrives late, like missiles in flight."]
		end)
		dW.dur, dW.pri = fieldRow(-60, L["Aura duration"], L["Priority"])
		attachTip(dW.dur.eb, function()
			return L["How long the effect lasts, in seconds. Damage after that is never named as this spell."]
		end)
		attachTip(dW.pri.eb, function()
			return L["When two spells could own the same tick, the higher number wins. Guessing wrong is possible — leave blank to always show unnamed on a tie."]
		end)
		dW.bud = { lbl = panelLabel(10, -86, L["Max targets"]), eb = numBox(detailPanel, 132, -82) }
		attachTip(dW.bud.eb, function()
			return L["The most targets one cast of this spell can hit."]
		end)

		dW.info = shellFont(detailPanel, 10, COL.dim or COL.text, "")
		dW.info:SetPoint("TOPLEFT", detailPanel, "TOPLEFT", 10, -112)
		dW.info:SetWidth(300)
		dW.info:SetJustifyH("LEFT")

		dW.reset = CreateFrame("Button", nil, detailPanel, "UIPanelButtonTemplate")
		dW.reset:SetSize(60, 20)
		dW.reset:SetPoint("BOTTOMRIGHT", detailPanel, "BOTTOMRIGHT", -8, 8)
		dW.reset:SetText(L["Reset"])
		dW.reset:SetScript("OnClick", function()
			if dW._name then
				setOverride(dW._name, "enabled", nil)
				setOverride(dW._name, "noLearn", nil)
				setOverride(dW._name, "tolerance", nil)
				setOverride(dW._name, "firstTickDelay", nil)
				setOverride(dW._name, "duration", nil)
				setOverride(dW._name, "priority", nil)
				setOverride(dW._name, "budget", nil)
			end
			refreshKnowledge()
		end)
	end

	local function bindNum(eb, name, key, lo, hi)
		eb:SetScript("OnEnterPressed", function(self)
			if commitNum(self, name, key, lo, hi) then
				self:ClearFocus()
				refreshKnowledge()
			end
		end)
	end

	local function configurePanel(e)
		local entry, kind = nil, nil
		if ZSBT.ClassDB and ZSBT.ClassDB.KnowledgeEntry then
			entry, kind = ZSBT.ClassDB.KnowledgeEntry(e)
		end
		local name = tostring(e.name)
		dW._name = name
		local ef = ZSBT.ClassDB.EntryField

		-- Per-kind control set: dots expose the full cadence kit, channels
		-- tolerance+priority, casts only enabled+budget.
		local isDot, isChan, isCast = kind == "dot", kind == "channel", kind == "cast"
		dW.cbNoLearn:SetShown(isDot)
		dW.tol.lbl:SetShown(isDot or isChan); dW.tol.eb:SetShown(isDot or isChan)
		dW.fd.lbl:SetShown(isDot); dW.fd.eb:SetShown(isDot)
		dW.dur.lbl:SetShown(isDot); dW.dur.eb:SetShown(isDot)
		dW.pri.lbl:SetShown(isDot or isChan); dW.pri.eb:SetShown(isDot or isChan)
		dW.bud.lbl:SetShown(isCast); dW.bud.eb:SetShown(isCast)

		if entry then
			dW.cbEnabled:SetChecked(ef(entry, "enabled", true) ~= false)
			dW.cbNoLearn:SetChecked(ef(entry, "noLearn", false) == true)
			local tolDef = isChan and 0.35 or 0.45
			dW.tol.eb:SetText(fmtNum(ef(entry, "tolerance", tolDef)))
			dW.fd.eb:SetText(fmtNum(ef(entry, "firstTickDelay", 0)))
			dW.dur.eb:SetText(fmtNum(ef(entry, "duration", nil)))
			dW.pri.eb:SetText(fmtNum(ef(entry, "priority", 0)))
			dW.bud.eb:SetText(fmtNum(ef(entry, "budget", nil)))
		else
			dW.cbEnabled:SetChecked(true)
			dW.tol.eb:SetText(""); dW.fd.eb:SetText(""); dW.dur.eb:SetText("")
			dW.pri.eb:SetText(""); dW.bud.eb:SetText("")
		end

		dW.cbEnabled:SetScript("OnClick", function(self)
			setOverride(name, "enabled", self:GetChecked() and true or false)
		end)
		dW.cbNoLearn:SetScript("OnClick", function(self)
			setOverride(name, "noLearn", self:GetChecked() and true or false)
		end)
		bindNum(dW.tol.eb, name, "tolerance", 0.05, 1.5)
		bindNum(dW.fd.eb, name, "firstTickDelay", 0, 5)
		bindNum(dW.dur.eb, name, "duration", 1, 120)
		bindNum(dW.pri.eb, name, "priority", 0, 99)
		bindNum(dW.bud.eb, name, "budget", 1, 20)

		-- Inspection line: declared vs learned vs effective cadence — the
		-- reason this panel exists (e.g. Immolate declared 3.0, learned 2.44).
		local bits = {}
		if entry and type(entry.interval) == "number" then
			bits[#bits + 1] = ("ticks every %ss"):format(fmtNum(entry.interval))
		end
		local effDur = entry and ef(entry, "duration", nil)
		if type(effDur) == "number" then
			bits[#bits + 1] = ("lasts %ss"):format(fmtNum(effDur))
		end
		if entry and type(entry.school) == "number" then
			bits[#bits + 1] = "school " .. entry.school
		end
		local prof = ZSBT.db and ZSBT.db.profile
		local lp = prof and prof.learnedDotPeriods
		if lp and entry then
			local sids = (type(entry.ids) == "table" and entry.ids) or {}
			-- Name-primary entries (era) may carry no ids — resolve the
			-- canonical name through the spellbook as the fallback key.
			if #sids == 0 then
				local sb = ZSBT.Spellbook
				local sid = sb and sb.IdForName and sb:IdForName(name) or nil
				if type(sid) == "number" then sids = { sid } end
			end
			for _, sid in ipairs(sids) do
				if type(lp[sid]) == "number" then
					bits[#bits + 1] = ("learned %ss"):format(fmtNum(lp[sid]))
					break
				end
			end
		end
		if entry and entry._taught then bits[#bits + 1] = "taught" end
		if entry and entry._derived then bits[#bits + 1] = "derived" end
		dW.info:SetText(#bits > 0 and table.concat(bits, "  ·  ") or "")
	end

	refreshKnowledge = function()
		local list = (ZSBT.ClassDB and ZSBT.ClassDB.KnowledgeList)
			and ZSBT.ClassDB.KnowledgeList() or {}
		-- Selection survives re-sorts; drop it if the row left the list.
		local selIdx = nil
		if selectedKey then
			for i, e in ipairs(list) do
				if rowKey(e) == selectedKey then selIdx = i break end
			end
			if not selIdx then
				selectedKey = nil
				if detailPanel then detailPanel:Hide() end
			end
		end
		local need = math.max(#knowledgeRows, #list)
		local y = -4
		for i = 1, need do
			local row = knowledgeRows[i]
			local e = list[i]
			if e then
				if not row then
					row = {}
					row.fs = shellFont(knowledgeChild, 11, COL.text, "")
					row.fs:SetWidth(400)
					row.fs:SetJustifyH("LEFT")
					row.hit = CreateFrame("Button", nil, knowledgeChild)
					row.hit:SetSize(404, 14)
					row.hit:SetPoint("TOPLEFT", row.fs, "TOPLEFT", -4, 0)
					local hl = row.hit:CreateTexture(nil, "HIGHLIGHT")
					hl:SetAllPoints()
					hl:SetColorTexture(1, 1, 1, 0.06)
					row.hit:RegisterForClicks("LeftButtonUp")
					row.hit:SetScript("OnClick", function()
						selectedKey = (selectedKey == row._key) and nil or row._key
						if selectedKey then ensureDetailPanel() end
						refreshKnowledge()
					end)
					knowledgeRows[i] = row
				end
				row._key = rowKey(e)
				local clickable = (e.kind == "DoT" or e.kind == "Channel" or e.kind == "Cast")
				row.hit:SetShown(clickable)
				row.fs:ClearAllPoints()
				row.fs:SetPoint("TOPLEFT", knowledgeChild, "TOPLEFT", 8, y)
				y = y - 14
				local ids = ""
				if type(e.ids) == "table" and #e.ids > 0 then
					local parts = {}
					for _, id in ipairs(e.ids) do parts[#parts + 1] = tostring(id) end
					ids = " (" .. table.concat(parts, ",") .. ")"
				end
				-- School-colored name, same palette the scroll uses —
				-- a wrong declared/derived school reads wrong at a glance.
				local nameText = tostring(e.name)
				local c = ZSBT.SchoolColorFromMask and ZSBT.SchoolColorFromMask(e.school)
				if c then
					nameText = ("|cff%02x%02x%02x%s|r")
						:format(c.r * 255, c.g * 255, c.b * 255, nameText)
				end
				local marker = ""
				if clickable then
					marker = (selIdx == i) and "|cFFFFD100-|r " or "|cFF666666+|r "
				end
				row.fs:SetText(("%s|cFF888888%s|r %s%s%s")
					:format(marker, tostring(e.kind), nameText, ids,
						e.extra and (" - " .. tostring(e.extra)) or ""))
				row.fs:Show()
				if selIdx == i and detailPanel then
					detailPanel:ClearAllPoints()
					detailPanel:SetPoint("TOPLEFT", knowledgeChild, "TOPLEFT", 12, y)
					detailPanel:Show()
					y = y - DETAIL_H - 4
				end
			elseif row then
				row.fs:Hide()
				row.hit:Hide()
			end
		end
		if selIdx and detailPanel then configurePanel(list[selIdx]) end
		knowledgeChild:SetHeight(math.max(1, 10 - y))
	end

	--------------------------------------------------------------------
	-- No-module notice: a static floating panel centered on the page,
	-- shown until a class module ships. Not a cover — just a raised
	-- window above the page content. EnableMouse so clicks on it don't
	-- fall through to the controls behind it.
	--------------------------------------------------------------------
	local ovPanel = CreateFrame("Frame", nil, pf, "BackdropTemplate")
	ovPanel:SetSize(560, 260)
	ovPanel:SetPoint("CENTER", pf, "CENTER", 0, 10)
	ovPanel:SetToplevel(true)
	ovPanel:EnableMouse(true)
	setBg(ovPanel, { 0.06, 0.07, 0.09, 1.0 },
		{ COL.accent[1], COL.accent[2], COL.accent[3], 0.9 })
	ovPanel:Hide()

	local ovText = shellFont(ovPanel, 13, COL.text, L["NoModulePageBody"])
	ovText:SetWidth(520)
	ovText:SetJustifyH("CENTER")
	ovText:SetPoint("CENTER", ovPanel, "CENTER", 0, 0)

	local function refresh()
		local cdb = ZSBT.ClassDB
		local mod = cdb and cdb.ActiveModule and cdb.ActiveModule()
		-- mod._stub: registered placeholder files carry no attribution
		-- data — they behave as "no module" for the page's purposes.
		local noMod = (mod == nil) or (mod._stub == true)
		ovPanel:SetShown(noMod)
		local tag = cdb and cdb.PlayerTag and cdb.PlayerTag() or "?"
		local ec = ZSBT.Parser and ZSBT.Parser.EventCollector
		local st = ec and ec.ClassModuleState and ec:ClassModuleState() or nil

		if noMod then
			body:SetText(L["NoModulePageBody"])
			for _, t in ipairs(toggles) do t.cb:Hide() end
			detail:SetText("")
			refreshTaught()
			refreshKnowledge()
			return
		end
		local prof = ZSBT.db and ZSBT.db.profile
		for _, t in ipairs(toggles) do
			t.cb:Show()
			t.cb:SetChecked(t.def.get(prof))
		end

		local autoVetoed = cdb.VetoAuto and cdb.VetoAuto() == true
		local lines = {
			("|cFFFFD100Module:|r %s"):format(tostring(tag)),
			("|cFFFFD100Auto-attacks:|r %s"):format(autoVetoed and "vetoed (class never swings)" or "allowed"),
			("|cFFFFD100PLAYER_SWING:|r %s"):format(st and st.swingSupported and "available" or "unavailable (Retail)"),
			("|cFFFFD100Inferred spell schools:|r %d"):format(st and st.learnedCount or 0),
			("|cFFFFD100Casts tracked:|r %d pending / %d pet"):format(
				st and st.pendingCasts or 0, st and st.petCasts or 0),
		}
		body:SetText(table.concat(lines, "\n"))

		local d = {}
		if st and type(st.learned) == "table" then
			local names = {}
			for sid, school in pairs(st.learned) do
				local nm = ZSBT.CleanSpellName and ZSBT.CleanSpellName(sid) or tostring(sid)
				names[#names + 1] = ("%s=%s"):format(tostring(nm), tostring(school))
			end
			table.sort(names)
			if #names > 0 then
				d[#d + 1] = L["Inferred (spells with no static school data):"]
					.. " " .. table.concat(names, ", ")
			end
		end
		if st and type(st.guardianUntil) == "table" then
			local t = GetTime and GetTime() or 0
			local g = {}
			for group, untilAt in pairs(st.guardianUntil) do
				if type(untilAt) == "number" and untilAt > t then
					g[#g + 1] = ("%s %.1fs"):format(tostring(group), untilAt - t)
				end
			end
			table.sort(g)
			d[#d + 1] = L["Active guardians:"] .. " " .. (#g > 0 and table.concat(g, ", ") or L["none"])
		end
		detail:SetText(table.concat(d, "\n"))
		refreshTaught()
		refreshKnowledge()
	end
	pf:SetScript("OnShow", refresh)
end

local function buildDonatePage(pf)
	local title = shellFont(pf, 18, COL.accent,
		L["|cFFFFD100Support Zore's Scrolling Battle Text|r"])
	title:SetPoint("TOP", pf, "TOP", 0, -20)

	local body = shellFont(pf, 13, COL.text,
		L["Thank you for using ZSBT! Donations are appreciated but never required — they help keep development going.\n\nIf you'd like to support the project, you can donate on Ko-fi:"])
	body:SetWidth(480)
	body:SetJustifyH("CENTER")
	body:SetPoint("TOP", title, "BOTTOM", 0, -20)

	local eb = CreateFrame("EditBox", nil, pf, "InputBoxTemplate")
	eb:SetSize(360, 24)
	eb:SetPoint("TOP", body, "BOTTOM", 0, -24)
	eb:SetText("https://ko-fi.com/zorellion")
	eb:SetCursorPosition(0)

	local hint = shellFont(pf, 11, COL.text,
		L["Click the link above, press Ctrl+A then Ctrl+C, and paste it into your browser."])
	hint:SetWidth(480)
	hint:SetJustifyH("CENTER")
	hint:SetPoint("TOP", eb, "BOTTOM", 0, -12)
end

------------------------------------------------------------------------
-- Pages: lazy AceGUI "BlizOptionsGroup" container per page, fed by
-- ACD:Open. This is the same chromeless container AceConfig uses for
-- option groups — no window chrome, just a title label + content frame,
-- so pages match the classic UI's look. FeedGroup wraps it in a
-- ScrollFrame automatically (it is not InlineGroup/SimpleGroup).
------------------------------------------------------------------------
local function ensurePage(id)
	local pf = pageFrames[id]
	if not (pf and ACD and AceGUI) then return end
	if pageFed[id] then return end
	for _, nav in ipairs(NAV) do
		if nav.id == id and nav.customPage then
			pageFed[id] = true
			return
		end
	end

	-- Reuse the widget across re-opens: ACD:Open ReleaseChildren +
	-- re-feeds it, which is exactly the refresh we want after a rebuild.
	local w = pageWidgets[id]
	if not w then
		w = AceGUI:Create("BlizOptionsGroup")
		pageWidgets[id] = w
	end

	local appName = "ZSBT_pg_" .. id
	local ok, err = pcall(ACD.Open, ACD, appName, w)
	if not ok then
		ZSBT:Print("[ZSBT] config page '" .. id .. "' failed: " .. tostring(err))
		return
	end

	w.frame:ClearAllPoints()
	w.frame:SetParent(pf)
	w.frame:SetAllPoints(pf)
	w.frame:SetFrameStrata("DIALOG")
	-- BlizOptionsGroup has no Show() method, so ACD:Open's `if f.Show`
	-- skips it and the frame stays hidden from its constructor.
	w.frame:Show()
	pageFed[id] = true
end

function Shell:ShowPage(id)
	if not frame then return end
	if activePage == id then return end
	activePage = id
	for bid, btn in pairs(navButtons) do
		local on = bid == id
		if btn._label then
			if on then
				btn._label:SetTextColor(COL.accent[1], COL.accent[2], COL.accent[3], 1)
			else
				btn._label:SetTextColor(COL.text[1], COL.text[2], COL.text[3], 1)
			end
		end
	end
	for pid, pf in pairs(pageFrames) do
		pf:SetShown(pid == id)
	end
	ensurePage(id)
end

------------------------------------------------------------------------
-- Open / close
------------------------------------------------------------------------
function Shell:Open()
	if not (ACD and ACR and AceGUI and ZSBT.BuildOptionsTable) then
		ZSBT:Print(L["Config UI unavailable."])
		return
	end
	installNotifyFanout()

	-- Rebuild options so dynamic args (resource buttons per class etc.)
	-- reflect the current character, same as OpenConfig does. _shellMode
	-- tells the tab builders to harvest args into page buckets; the
	-- legacy UI builds without it and keeps the original structure.
	ZSBT._shellMode = true
	local ok, options = pcall(ZSBT.BuildOptionsTable)
	ZSBT._shellMode = nil
	if not (ok and type(options) == "table" and options.args) then
		ZSBT:Print("[ZSBT] config build failed: " .. tostring(options))
		return
	end

	-- The AceDBOptions profiles table is injected into the options tree at
	-- OnInitialize and again by OpenConfig on rebuild — the shell rebuilds
	-- its own table every open, so it must inject too or DB Profiles is blank.
	if ZSBT.Addon and ZSBT.Addon.InjectDBProfilesOptions then
		pcall(ZSBT.Addon.InjectDBProfilesOptions, ZSBT.Addon, options)
	end

	-- (Re)register page option tables. Root holds exactly one group
	-- child so AceConfig renders the same tree+scroll shape as the
	-- classic UI's top-level tabs.
	wipe(registeredApps)
	for _, nav in ipairs(NAV) do
		if not nav.customPage then
		local group = nav.getArgs(options.args)
		if type(group) == "table" and type(group.args) == "table" then
			local appName = "ZSBT_pg_" .. nav.id
			ACR:RegisterOptionsTable(appName, {
				type = "group",
				name = nav.label,
				order = nav.order,
				childGroups = "tree",
				args = { [nav.id] = group },
			}, true)
			registeredApps[appName] = true
		end
		end
	end

	buildShell()

	-- Page frames (created once, reused across opens)
	for _, nav in ipairs(NAV) do
		if not pageFrames[nav.id] then
			local pf = CreateFrame("Frame", nil, content)
			pf:SetAllPoints(content)
			pf:Hide()
			pageFrames[nav.id] = pf
			if nav.id == "donate" then
				buildDonatePage(pf)
			elseif nav.id == "class" then
				buildClassPage(pf)
			end
		end
	end

	-- Pages fed under a previous registration are stale — refed lazily
	-- only if the app name changed is not a concern (same names), but
	-- args were rebuilt, so drop fed flags to re-feed on next show.
	for id in pairs(pageFed) do pageFed[id] = nil end

	frame:Show()
	if activePage and pageFrames[activePage] then
		Shell:ShowPage(activePage)
	else
		Shell:ShowPage("general")
	end
end

function Shell:Toggle()
	if frame and frame:IsShown() then
		frame:Hide()
	else
		Shell:Open()
	end
end

function Shell:IsShown()
	return frame ~= nil and frame:IsShown()
end
