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
	{ id = "discord",   label = L["|cFF5865F2Discord|r"],          order = 12,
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
local ensurePage -- forward-declared: requestActivePageRefed calls it

------------------------------------------------------------------------
-- NotifyChange fan-out: arg set() functions call NotifyChange("ZSBT"),
-- but page widgets live under ZSBT_pg_* app names. Fan "ZSBT" out to
-- every registered page app so hidden/disabled/order deps refresh.
------------------------------------------------------------------------
-- Embedded ACD:Open feeds don't re-feed on NotifyChange the way
-- standalone dialog groups do, so a lock/selection change made from
-- on-screen controls left the page stale (e.g. the button still read
-- "Lock Scroll Areas" after locking via the nav bar). Re-feeding the
-- active page rebuilds it — debounced so slider drags rebuild once, not
-- per step.
local refedPending = false
local function requestActivePageRefed()
	if refedPending then return end
	refedPending = true
	C_Timer.After(0.15, function()
		refedPending = false
		if frame and frame:IsShown() and activePage and pageFed[activePage] then
			pageFed[activePage] = nil
			ensurePage(activePage)
		end
	end)
end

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
			requestActivePageRefed()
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

	-- Live reflow while the resize grip drags: pages are anchored to the
	-- window edges so they stretch on their own, but anything laid out
	-- by width (tile grids, fixed text widths) needs the re-layout hook.
	frame:SetScript("OnSizeChanged", function()
		for _, pf in pairs(pageFrames) do
			local fn = pf._resize
			if fn and pf:IsShown() then fn() end
		end
	end)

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
-- Discord page: custom content (no AceConfig options). WoW has no addon
-- API for opening external URLs, so the invite link is shown in a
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
	-- Full-width tile grid: the knowledge list renders as grouped icon
	-- tiles inside one scroll. The detail drawer docks at the page
	-- bottom when a tile is selected (the scroll shrinks above it).
	--------------------------------------------------------------------
	-- Section header: centered title, a thin rule under it, then the
	-- explanation text (wraps against the live page width on resize).
	local knowledgeTitle = shellFont(pf, 13, COL.accent,
		L["|cFFFFD100Known spells|r"])
	knowledgeTitle:SetPoint("TOP", detail, "BOTTOM", 0, -16)
	knowledgeTitle:SetJustifyH("CENTER")

	local knowledgeRule = pf:CreateTexture(nil, "ARTWORK")
	knowledgeRule:SetHeight(1)
	-- Spans the full page width but tracks the centered title's bottom —
	-- offsets are recomputed from the live page width in pf._resize.
	knowledgeRule:SetPoint("TOPLEFT", knowledgeTitle, "BOTTOM", -330, -4)
	knowledgeRule:SetPoint("TOPRIGHT", knowledgeTitle, "BOTTOM", 330, -4)
	knowledgeRule:SetColorTexture(COL.accent[1], COL.accent[2], COL.accent[3], 0.3)

	local knowledgeHint = shellFont(pf, 10, COL.dim or COL.text,
		L["Every spell ZSBT can name or track, grouped by how it's recognized: periodic damage and healing by tick timing; direct damage and heals by their cast; procs by your weapon enchants and seals; reflected hits by live buffs. Self buffs control whether their gain/fade lines show. Click an icon to tune or hide that spell — names are school-colored. 'Not tracked' holds casts that produce no combat events of their own; 'Unrecognized auras' are things the engine saw but can't name yet."])
	knowledgeHint:SetPoint("TOPLEFT", knowledgeRule, "BOTTOMLEFT", 2, -5)
	knowledgeHint:SetPoint("RIGHT", pf, "RIGHT", -10, 0)
	knowledgeHint:SetWordWrap(true)
	knowledgeHint:SetJustifyH("LEFT")

	local knowledgeScroll = CreateFrame("ScrollFrame", nil, pf, "UIPanelScrollFrameTemplate")
	knowledgeScroll:SetPoint("TOPLEFT", knowledgeHint, "BOTTOMLEFT", -2, -4)
	knowledgeScroll:SetPoint("BOTTOMRIGHT", pf, "BOTTOMRIGHT", -10, 8)
	local knowledgeChild = CreateFrame("Frame", nil, knowledgeScroll)
	knowledgeChild:SetSize(420, 1)
	knowledgeScroll:SetScrollChild(knowledgeChild)

	--------------------------------------------------------------------
	-- Teaching UI removed: the book-derived layer already tracks every
	-- periodic spell in the player's book, and unresolved auras surface
	-- as "Unknown" knowledge rows in the list. Spellbook flyout below
	-- stays a pure browser.
	--------------------------------------------------------------------


	--------------------------------------------------------------------
	-- Spellbook browser: a full-page overlay that swaps in for the
	-- knowledge grid — never a side pane, the window stays one surface.
	-- High frame level so it covers the tile scroll and the detail
	-- drawer; opaque page-colored backdrop. Parented to the class page
	-- so it hides when the page does.
	--------------------------------------------------------------------
	local flyout = CreateFrame("Frame", nil, pf, "BackdropTemplate")
	flyout:SetPoint("TOPLEFT", pf, "TOPLEFT", 8, -46)
	flyout:SetPoint("BOTTOMRIGHT", pf, "BOTTOMRIGHT", -8, 8)
	flyout:SetFrameLevel(60)
	flyout:EnableMouse(true)
	flyout:Hide()
	setBg(flyout, COL.bg)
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

		local childW = math.max(200, math.floor(flyScroll:GetWidth() or 200))
		flyChild:SetWidth(childW)
		local cols = math.max(1, math.floor((childW - 4) / GRID_CELL))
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
					local tex = btn:CreateTexture(nil, "ARTWORK")
					tex:SetAllPoints()
					tex:SetTexCoord(0.07, 0.93, 0.07, 0.93)
					row = { btn = btn, tex = tex }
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
				local col = (i - 1) % cols
				local ri = math.floor((i - 1) / cols)
				row.btn:SetPoint("TOPLEFT", flyChild, "TOPLEFT",
					2 + col * GRID_CELL, y - ri * GRID_CELL)
				row.tex:SetTexture(e.icon or 134400)
				row.btn:Show()
			end
			y = y - math.ceil(#sec.items / cols) * GRID_CELL - 10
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
	local spellBtn = CreateFrame("Button", nil, pf, "UIPanelButtonTemplate")
	spellBtn:SetSize(90, 22)
	spellBtn:SetPoint("TOPRIGHT", pf, "TOPRIGHT", -8, -18)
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
	-- Knowledge tiles are clickable: DoT/Channel/Cast/HoT/Unknown tiles
	-- open the shared tuning drawer docked at the page bottom — the
	-- scroll shrinks above it, nothing reflows. The panel edits
	-- profile-level
	-- per-spell overrides; the module file stays the authored default.
	--------------------------------------------------------------------
	local knowledgeTiles = {}
	local knowledgeHeaders = {}
	local knowledgeDescs = {}
	local knowledgeExRows = {}
	local selectedKey = nil
	local detailPanel, dW = nil, nil
	local refreshKnowledge
	local DETAIL_H = 150
	local TILE_W, TILE_H, TILE_GAP = 78, 66, 4

	-- Grouped sections, display order: actionable kinds first, Excluded
	-- renders as a flat text list at the bottom (no tiles for those).
	local KNOW_ORDER = { "DoT", "Channel", "HoT", "Cast", "Heal", "Self",
		"NextSwing", "Ranged", "Proc", "Reactive", "Buff", "Summon",
		"Guardian", "Fact", "Unknown", "Exclude" }
	local KNOW_LABEL = {
		DoT = "Damage over time", Channel = "Channeled",
		HoT = "Healing over time", Cast = "Direct damage",
		Heal = "Direct heals", Self = "Self-inflicted",
		NextSwing = "Next-swing attacks", Ranged = "Ranged attacks",
		Proc = "On-attack procs", Reactive = "Reflected damage",
		Buff = "Self buffs",
		Summon = "Summons", Guardian = "Guardians", Fact = "Class facts",
		Unknown = "Unrecognized auras", Exclude = "Not tracked",
	}
	-- Dim descriptor to the right of each section header: the short "how
	-- this kind is tracked" so the grouping is self-explanatory.
	local KNOW_DESC = {
		DoT = "ticks named by timing", Channel = "channeled ticks",
		HoT = "heal ticks by timing", Cast = "direct damage casts",
		Heal = "direct heals", Self = "damage you deal yourself",
		NextSwing = "empowered melee swings", Ranged = "wand / ranged shots",
		Proc = "hits with no cast record",
		Reactive = "damage your buffs deal attackers",
		Buff = "gain/fade line visibility",
		Summon = "summon tracking", Guardian = "guardian claims",
		Fact = "engine data pins",
		Unknown = "auras seen but unnamed",
		Exclude = "casts that produce no events",
	}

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
		-- Docked drawer at the page bottom — a sibling of the scroll, so
		-- tile content never reflows when it opens. Higher frame level
		-- than the scroll child content it sits over.
		detailPanel = CreateFrame("Frame", nil, pf, "BackdropTemplate")
		detailPanel:SetHeight(DETAIL_H)
		detailPanel:SetPoint("BOTTOMLEFT", pf, "BOTTOMLEFT", 8, 8)
		detailPanel:SetPoint("BOTTOMRIGHT", pf, "BOTTOMRIGHT", -10, 8)
		detailPanel:SetFrameLevel(50)
		setBg(detailPanel, { 0.10, 0.11, 0.14, 0.97 },
			{ COL.accent[1], COL.accent[2], COL.accent[3], 0.55 })
		dW = {}

		-- Identity block, right side: big spell icon + colored name +
		-- kind/sid meta — the "what am I editing" readout.
		dW.bigIcon = detailPanel:CreateTexture(nil, "ARTWORK")
		dW.bigIcon:SetSize(44, 44)
		dW.bigIcon:SetPoint("TOPRIGHT", detailPanel, "TOPRIGHT", -56, -6)
		dW.bigName = shellFont(detailPanel, 12, COL.text, "")
		dW.bigName:SetPoint("TOP", dW.bigIcon, "BOTTOM", 0, -4)
		dW.bigName:SetWidth(120)
		dW.bigName:SetJustifyH("CENTER")
		dW.bigMeta = shellFont(detailPanel, 9, COL.dim or COL.text, "")
		dW.bigMeta:SetPoint("TOP", dW.bigName, "BOTTOM", 0, -1)
		dW.bigMeta:SetWidth(120)
		dW.bigMeta:SetJustifyH("CENTER")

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
		-- Shares the budget row's y-offset — budget is cast-only, this row
		-- is dot/channel/hot-only, so they never display together.
		dW.iv, dW.sch = fieldRow(-86, L["Tick interval"], L["School"])
		attachTip(dW.iv.eb, function()
			return L["Seconds between ticks. Overrides the declared and learned cadence — set this when a retune changed the tick rate."]
		end)
		attachTip(dW.sch.eb, function()
			return L["School mask for tick claims (1 phys, 2 holy, 4 fire, 8 nature, 16 frost, 32 shadow, 64 arcane — composites add up, e.g. 12 = fire+nature)."]
		end)

		dW.info = shellFont(detailPanel, 10, COL.dim or COL.text, "")
		dW.info:SetPoint("TOPLEFT", detailPanel, "TOPLEFT", 10, -112)
		dW.info:SetWidth(500)
		dW.info:SetJustifyH("LEFT")

		-- Learned-data actions: "Use learned" pins the observed cadence as
		-- the interval override; "Forget" wipes this spell's learned tick
		-- data (persisted + collector session state). Shown only when a
		-- learned record exists for the entry.
		dW.useLearned = CreateFrame("Button", nil, detailPanel, "UIPanelButtonTemplate")
		dW.useLearned:SetSize(85, 20)
		dW.useLearned:SetPoint("BOTTOMRIGHT", detailPanel, "BOTTOMRIGHT", -164, 8)
		dW.useLearned:SetText(L["Use learned"])
		attachTip(dW.useLearned, function()
			return L["Set the Tick interval override to the cadence the addon observed in combat."]
		end)
		dW.useLearned:SetScript("OnClick", function()
			if dW._name and dW._learnedVal then
				setOverride(dW._name, "interval", dW._learnedVal)
				refreshKnowledge()
			end
		end)

		dW.clearLearned = CreateFrame("Button", nil, detailPanel, "UIPanelButtonTemplate")
		dW.clearLearned:SetSize(85, 20)
		dW.clearLearned:SetPoint("BOTTOMRIGHT", detailPanel, "BOTTOMRIGHT", -74, 8)
		dW.clearLearned:SetText(L["Forget"])
		attachTip(dW.clearLearned, function()
			return L["Wipe learned tick data for this spell — use when it learned the wrong cadence or amount."]
		end)
		dW.clearLearned:SetScript("OnClick", function()
			local prof = ZSBT.db and ZSBT.db.profile
			local col = ZSBT.Parser and ZSBT.Parser.EventCollector
			for _, sid in ipairs(dW._learnedSids or {}) do
				if prof and prof.learnedDotPeriods then prof.learnedDotPeriods[sid] = nil end
				if prof and prof.learnedTickAmounts then prof.learnedTickAmounts[sid] = nil end
				if prof and prof.learnedSpellSchools then prof.learnedSpellSchools[sid] = nil end
				if col and col._dotTickState then col._dotTickState[sid] = nil end
				if col and col._dotTickAmounts then col._dotTickAmounts[sid] = nil end
				if col and col._learnedSpellSchool then col._learnedSpellSchool[sid] = nil end
			end
			refreshKnowledge()
		end)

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
				setOverride(dW._name, "interval", nil)
				setOverride(dW._name, "school", nil)
			end
			refreshKnowledge()
		end)

		-- Unknown-row actions: promote an unresolved sid into a taught
		-- entry (it re-renders as a DoT/Channel/Cast row with the full
		-- knob set) or dismiss it so the ledger stops surfacing it.
		local function trackAs(role)
			local sid = dW._unknownSid
			if sid and ZSBT.ClassDB and ZSBT.ClassDB.TeachSpell then
				local nm = dW._unknownName or tostring(sid)
				if ZSBT.ClassDB.TeachSpell(sid, nm, role) then
					local kindOf = { dot = "DoT", channel = "Channel", cast = "Cast" }
					-- Follow the promoted row: re-select under its new
					-- kind key so the panel re-opens on the real entry.
					selectedKey = tostring(kindOf[role] or "Cast") .. ":" .. tostring(nm)
				end
			end
			refreshKnowledge()
		end
		local actX = -8
		local function actBtn(label, role)
			local b = CreateFrame("Button", nil, detailPanel, "UIPanelButtonTemplate")
			b:SetSize(64, 20)
			b:SetPoint("BOTTOMRIGHT", detailPanel, "BOTTOMRIGHT", actX, 8)
			b:SetText(label)
			b:SetScript("OnClick", function()
				if role then
					trackAs(role)
				else
					local col = ZSBT.Parser and ZSBT.Parser.EventCollector
					if col and col.IgnoreUnresolvedSid and dW._unknownSid then
						col:IgnoreUnresolvedSid(dW._unknownSid)
					end
					selectedKey = nil
					detailPanel:Hide()
					refreshKnowledge()
				end
			end)
			actX = actX - 70
			return b
		end
		dW.actDismiss = actBtn(L["Dismiss"], nil)
		dW.actCast = actBtn(L["Cast"], "cast")
		dW.actChan = actBtn(L["Channel"], "channel")
		dW.actDot = actBtn(L["DoT"], "dot")

		-- Taught-entry removal: bottom-left so it never collides with the
		-- learned/reset cluster. Replaces the old taught list's "x".
		dW.actUnteach = CreateFrame("Button", nil, detailPanel, "UIPanelButtonTemplate")
		dW.actUnteach:SetSize(70, 20)
		dW.actUnteach:SetPoint("BOTTOMLEFT", detailPanel, "BOTTOMLEFT", 8, 8)
		dW.actUnteach:SetText(L["Unteach"])
		dW.actUnteach:SetScript("OnClick", function()
			if dW._sid and ZSBT.ClassDB and ZSBT.ClassDB.Unteach then
				ZSBT.ClassDB.Unteach(dW._sid)
			end
			selectedKey = nil
			detailPanel:Hide()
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
		local sid = type(e.ids) == "table" and e.ids[1] or nil
		dW._sid = sid

		-- Identity block: sid icon, else book-name lookup, else fallback.
		local itex, isid = nil, sid
		if not isid then
			local sbq = ZSBT.Spellbook
			local bsid = sbq and sbq.IdForName and sbq:IdForName(name)
			if type(bsid) == "number" then isid = bsid end
		end
		if isid and C_Spell and C_Spell.GetSpellTexture then
			local ok, t2 = pcall(C_Spell.GetSpellTexture, isid)
			if ok then itex = t2 end
		end
		dW.bigIcon:SetTexture(itex or 134400)
		local ic = ZSBT.SchoolColorFromMask and ZSBT.SchoolColorFromMask(e.school)
		if ic then dW.bigName:SetTextColor(ic.r, ic.g, ic.b, 1)
		else dW.bigName:SetTextColor(COL.text[1], COL.text[2], COL.text[3], 1) end
		dW.bigName:SetText(name)
		local meta = tostring(e.kind or "")
		if sid then meta = meta .. "  ·  " .. tostring(sid) end
		dW.bigMeta:SetText(meta)

		-- Unknown rows have no entry to tune: swap the whole knob set
		-- for promote/dismiss actions and explain what the engine saw.
		if e._unknown then
			dW._unknownSid = sid
			dW._unknownName = name
			dW.cbEnabled:Hide()
			dW.cbNoLearn:Hide()
			for _, f in ipairs({ dW.tol, dW.fd, dW.dur, dW.pri, dW.bud, dW.iv, dW.sch }) do
				f.lbl:Hide(); f.eb:Hide()
			end
			dW.useLearned:Hide()
			dW.clearLearned:Hide()
			dW.reset:Hide()
			dW.actDot:Show(); dW.actChan:Show(); dW.actCast:Show(); dW.actDismiss:Show()
			dW.actUnteach:Hide()
			local bits = { ("unresolved sid %s"):format(tostring(sid)) }
			if e.extra then bits[#bits + 1] = tostring(e.extra) end
			bits[#bits + 1] = L["player-applied aura the engine can't name — track it or dismiss"]
			dW.info:SetText(table.concat(bits, "  ·  "))
			return
		end
		dW._unknownSid = nil
		dW.actDot:Hide(); dW.actChan:Hide(); dW.actCast:Hide(); dW.actDismiss:Hide()
		dW.actUnteach:SetShown(entry ~= nil and entry._taught == true)

		local ef = ZSBT.ClassDB.EntryField

		-- Per-kind control set. The dot cadence machinery is era-only
		-- (DotCadenceDisambig hard-returns false on Retail), so dot timing
		-- knobs stay Forever-gated. But the shared paths Retail does run
		-- read real overrides: the channel claim window reads duration,
		-- the tick floor reads interval, the hot-rec cadence reads
		-- interval/duration, and the school vetoes read school on
		-- dot/channel entries — those knobs are live on Retail too.
		-- Channel tolerance only feeds the aoe-gated off-target
		-- phase-lock, so it shows per-entry, not per-kind.
		local isDot, isChan, isCast = kind == "dot", kind == "channel", kind == "cast"
		local isHot = kind == "hot"
		local isForever = ZSBT.ClassDB.IsForever and ZSBT.ClassDB.IsForever()
		local tolLive = (isDot and isForever) or (isChan and entry and entry.aoe == true)
		local durLive = isChan or isHot or (isDot and isForever)
		local priLive = (isDot or isChan) and isForever
		local ivLive = isChan or isHot or (isDot and isForever)
		local schLive = isDot or isChan
		dW.cbNoLearn:SetShown(isDot and isForever)
		dW.tol.lbl:SetShown(tolLive); dW.tol.eb:SetShown(tolLive)
		dW.fd.lbl:SetShown(isDot and isForever); dW.fd.eb:SetShown(isDot and isForever)
		dW.dur.lbl:SetShown(durLive); dW.dur.eb:SetShown(durLive)
		dW.pri.lbl:SetShown(priLive); dW.pri.eb:SetShown(priLive)
		dW.bud.lbl:SetShown(isCast); dW.bud.eb:SetShown(isCast)
		dW.iv.lbl:SetShown(ivLive); dW.iv.eb:SetShown(ivLive)
		dW.sch.lbl:SetShown(schLive); dW.sch.eb:SetShown(schLive)

		if entry then
			-- Buff rows bind the auraRules store, not spellOverrides —
			-- reading ef() here would surface a same-name override
			-- written by another kind's tile (Thorns = Reactive+Buff).
			if kind == "buff" and ZSBT.ClassDB.BuffRuleVisible then
				dW.cbEnabled:SetChecked(ZSBT.ClassDB.BuffRuleVisible(name))
			else
				dW.cbEnabled:SetChecked(ef(entry, "enabled", true) ~= false)
			end
			dW.cbNoLearn:SetChecked(ef(entry, "noLearn", false) == true)
			local tolDef = isChan and 0.35 or 0.45
			dW.tol.eb:SetText(fmtNum(ef(entry, "tolerance", tolDef)))
			dW.fd.eb:SetText(fmtNum(ef(entry, "firstTickDelay", 0)))
			dW.dur.eb:SetText(fmtNum(ef(entry, "duration", nil)))
			dW.pri.eb:SetText(fmtNum(ef(entry, "priority", 0)))
			dW.bud.eb:SetText(fmtNum(ef(entry, "budget", nil)))
			dW.iv.eb:SetText(fmtNum(ef(entry, "interval", nil)))
			dW.sch.eb:SetText(fmtNum(ef(entry, "school", nil)))
		else
			dW.cbEnabled:SetChecked(true)
			dW.tol.eb:SetText(""); dW.fd.eb:SetText(""); dW.dur.eb:SetText("")
			dW.pri.eb:SetText(""); dW.bud.eb:SetText("")
			dW.iv.eb:SetText(""); dW.sch.eb:SetText("")
		end

		dW.cbEnabled:SetScript("OnClick", function(self)
			if kind == "buff" and ZSBT.ClassDB and ZSBT.ClassDB.SetBuffVisible then
				ZSBT.ClassDB.SetBuffVisible(name, self:GetChecked() and true or false)
			else
				setOverride(name, "enabled", self:GetChecked() and true or false)
			end
		end)
		attachTip(dW.cbEnabled, function()
			if kind == "buff" then
				return L["Uncheck to hide this buff's gain/fade lines."]
			end
			return L["Uncheck to stop naming this spell's damage — its hits will show unnamed."]
		end)
		dW.cbNoLearn:SetScript("OnClick", function(self)
			setOverride(name, "noLearn", self:GetChecked() and true or false)
		end)
		bindNum(dW.tol.eb, name, "tolerance", 0.05, 1.5)
		bindNum(dW.fd.eb, name, "firstTickDelay", 0, 5)
		bindNum(dW.dur.eb, name, "duration", 1, 120)
		bindNum(dW.pri.eb, name, "priority", 0, 99)
		bindNum(dW.bud.eb, name, "budget", 1, 20)
		bindNum(dW.iv.eb, name, "interval", 0.5, 10)
		bindNum(dW.sch.eb, name, "school", 1, 127)

		-- Inspection line: declared vs learned vs effective cadence — the
		-- reason this panel exists (e.g. Immolate declared 3.0, learned 2.44).
		local bits = {}
		local effIv = entry and ef(entry, "interval", entry.interval)
		if type(effIv) == "number" then
			bits[#bits + 1] = ("ticks every %ss"):format(fmtNum(effIv))
		end
		local effDur = entry and ef(entry, "duration", nil)
		if type(effDur) == "number" then
			bits[#bits + 1] = ("lasts %ss"):format(fmtNum(effDur))
		end
		local effSch = entry and ef(entry, "school", entry.school)
		if type(effSch) == "number" then
			bits[#bits + 1] = "school " .. effSch
		end
		if isDot and not isForever then
			bits[#bits + 1] = L["timing knobs apply to the Forever client only"]
		end
		local prof = ZSBT.db and ZSBT.db.profile
		local lp = prof and prof.learnedDotPeriods
		-- Learned periods are keyed by the sid the learner saw in combat —
		-- rank-variant or alias ids, not the book's canonical sid. Reverse-
		-- map through the same sid→entry resolution the engine uses so an
		-- entry finds every learned sid that belongs to it.
		local learnedVal, learnedSids = nil, nil
		if lp and entry then
			learnedSids = {}
			local resolve = (isHot and ZSBT.ClassDB.HotEntry)
				or (isChan and ZSBT.ClassDB.ChannelMatch)
				or ZSBT.ClassDB.DotEntry
			if resolve then
				for sid, per in pairs(lp) do
					if type(sid) == "number" and type(per) == "number"
						and resolve(sid) == entry then
						learnedSids[#learnedSids + 1] = sid
						if learnedVal == nil then learnedVal = per end
					end
				end
			end
		end
		if learnedVal then
			bits[#bits + 1] = ("learned %ss"):format(fmtNum(learnedVal))
		end
		-- Audit-recommended override: when the observed cadence disagrees
		-- with the effective interval, flag it and offer Use learned.
		local offCadence = learnedVal ~= nil
			and (type(effIv) ~= "number" or math.abs(learnedVal - effIv) > 0.05)
		if offCadence then bits[#bits + 1] = L["off cadence"] end
		dW._learnedVal = learnedVal
		dW._learnedSids = learnedSids or {}
		dW.useLearned:SetShown(offCadence and isForever == true)
		dW.clearLearned:SetShown(learnedVal ~= nil and isForever == true)
		if entry and entry._taught then bits[#bits + 1] = "taught" end
		if entry and entry._derived then bits[#bits + 1] = "derived" end
		dW.info:SetText(#bits > 0 and table.concat(bits, "  ·  ") or "")
	end

	-- Truncate a fontstring to a pixel width with an ellipsis.
	local function fitText(fs, text, w)
		fs:SetText(text)
		if (fs:GetStringWidth() or 0) <= w then return end
		local s = text
		while #s > 1 do
			s = s:sub(1, -2)
			fs:SetText(s .. "…")
			if (fs:GetStringWidth() or 0) <= w then return end
		end
	end

	local TILE_BG = { 0.10, 0.11, 0.14, 0.95 }
	local TILE_BG_SEL = { 0.16, 0.18, 0.24, 0.97 }
	local TILE_EDGE = { 0.30, 0.33, 0.40, 0.9 }

	-- Tile icon: declared sid first, else the book resolves the
	-- canonical name; name-primary rows fall back to the file-icon.
	local function resolveIcon(e)
		local sid = (type(e.ids) == "table" and type(e.ids[1]) == "number")
			and e.ids[1] or nil
		if not sid then
			local sb = ZSBT.Spellbook
			local s2 = sb and sb.IdForName and sb:IdForName(e.name)
			if type(s2) == "number" then sid = s2 end
		end
		if sid and C_Spell and C_Spell.GetSpellTexture then
			local ok, tex = pcall(C_Spell.GetSpellTexture, sid)
			if ok and tex then return tex end
		end
		return 134400
	end

	local function getTile(i)
		local t = knowledgeTiles[i]
		if t then return t end
		t = {}
		local b = CreateFrame("Button", nil, knowledgeChild, "BackdropTemplate")
		b:SetSize(TILE_W, TILE_H)
		setBg(b, TILE_BG, TILE_EDGE)
		local hl = b:CreateTexture(nil, "HIGHLIGHT")
		hl:SetAllPoints()
		hl:SetColorTexture(1, 1, 1, 0.05)
		t.icon = b:CreateTexture(nil, "ARTWORK")
		t.icon:SetSize(32, 32)
		t.icon:SetPoint("TOP", b, "TOP", 0, -4)
		t.name = shellFont(b, 9, COL.text, "")
		t.name:SetPoint("TOP", b, "TOP", 0, -38)
		t.name:SetWidth(TILE_W - 8)
		t.name:SetJustifyH("CENTER")
		t.name:SetWordWrap(true)
		if t.name.SetMaxLines then t.name:SetMaxLines(2) end
		t.tag = shellFont(b, 8, COL.dim or COL.text, "")
		t.tag:SetPoint("BOTTOM", b, "BOTTOM", 0, 3)
		t.tag:SetJustifyH("CENTER")
		t.btn = b
		b:SetScript("OnEnter", function(self)
			if not t._e then return end
			local e = t._e
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			-- Real spell tooltip first (the client renders name, rank,
			-- icon, description); falls back to the plain name when the
			-- sid can't render — unknown rows, secret contexts.
			local sid = (type(e.ids) == "table" and e.ids[1]) or nil
			if not sid then
				local sb = ZSBT.Spellbook
				sid = sb and sb.IdForName and sb:IdForName(e.name) or nil
			end
			local shown = false
			if sid and GameTooltip.SetSpellByID then
				local ok = pcall(GameTooltip.SetSpellByID, GameTooltip, sid)
				shown = ok and (GameTooltip:NumLines() or 0) > 0
			end
			if not shown then
				GameTooltip:SetText(tostring(e.name))
			end
			-- Our layer: kind + tracked state + declared/learned data,
			-- resolved through the same entry the detail drawer binds.
			local entry, kind = nil, nil
			if ZSBT.ClassDB and ZSBT.ClassDB.KnowledgeEntry then
				entry, kind = ZSBT.ClassDB.KnowledgeEntry(e)
			end
			local ef = ZSBT.ClassDB and ZSBT.ClassDB.EntryField
			local parts = { tostring(KNOW_LABEL[e.kind] or e.kind) }
			if type(e.school) == "number" then
				parts[#parts + 1] = ("school %d"):format(e.school)
			end
			-- Enabled state only when an entry resolves — Unknown/Fact
			-- rows have nothing togglable, so "enabled" would mislead.
			if entry ~= nil then
				local enabled = true
				if kind == "buff" and ZSBT.ClassDB.BuffRuleVisible then
					enabled = ZSBT.ClassDB.BuffRuleVisible(tostring(e.name))
				elseif ef then
					enabled = ef(entry, "enabled", true) ~= false
				end
				parts[#parts + 1] = enabled and L["enabled"] or
					(kind == "buff" and L["hidden"] or L["disabled"])
			end
			if type(e.extra) == "string" then parts[#parts + 1] = e.extra end
			GameTooltip:AddLine(table.concat(parts, "  |cFF888888·|r  "), 0.7, 0.7, 0.7)
			if entry and ef then
				local d2 = {}
				local iv = ef(entry, "interval", entry.interval)
				if type(iv) == "number" then
					d2[#d2 + 1] = (L["ticks every %ss"]):format(fmtNum(iv))
				end
				local dur = ef(entry, "duration", nil)
				if type(dur) == "number" then
					d2[#d2 + 1] = (L["lasts %ss"]):format(fmtNum(dur))
				end
				local bud = ef(entry, "budget", nil)
				if type(bud) == "number" then
					d2[#d2 + 1] = (L["max %d targets"]):format(bud)
				end
				if #d2 > 0 then
					GameTooltip:AddLine(table.concat(d2, "  |cFF888888·|r  "), 0.7, 0.7, 0.7)
				end
				-- Learned cadence, reverse-mapped through the entry the
				-- same way the detail panel finds it (learned sids are
				-- rank-variant ids, not the book's canonical sid).
				local prof = ZSBT.db and ZSBT.db.profile
				local lp = prof and prof.learnedDotPeriods
				if lp then
					local resolve = (kind == "hot" and ZSBT.ClassDB.HotEntry)
						or (kind == "channel" and ZSBT.ClassDB.ChannelMatch)
						or ZSBT.ClassDB.DotEntry
					if resolve then
						for s2, per in pairs(lp) do
							if type(s2) == "number" and type(per) == "number"
								and resolve(s2) == entry then
								GameTooltip:AddLine(
									(L["learned tick %.2fs"]):format(per),
									0.5, 0.8, 1)
								break
							end
						end
					end
				end
			end
			GameTooltip:Show()
		end)
		b:SetScript("OnLeave", function() GameTooltip:Hide() end)
		b:SetScript("OnClick", function()
			if not t._clickable then return end
			if selectedKey == t._key then
				selectedKey = nil
				if detailPanel then detailPanel:Hide() end
			else
				selectedKey = t._key
				ensureDetailPanel()
			end
			refreshKnowledge()
		end)
		knowledgeTiles[i] = t
		return t
	end

	refreshKnowledge = function()
		local list = (ZSBT.ClassDB and ZSBT.ClassDB.KnowledgeList)
			and ZSBT.ClassDB.KnowledgeList() or {}
		-- Selection survives re-sorts; drop it if the entry left the list.
		local selIdx = nil
		if selectedKey then
			for i, e in ipairs(list) do
				if rowKey(e) == selectedKey then selIdx = i break end
			end
			if not selIdx then selectedKey = nil end
		end
		if not selectedKey and detailPanel then detailPanel:Hide() end

		local buckets = {}
		for _, e in ipairs(list) do
			local k = tostring(e.kind)
			local b = buckets[k]
			if not b then b = {} ; buckets[k] = b end
			b[#b + 1] = e
		end

		local childW = math.max(240, math.floor(knowledgeScroll:GetWidth() or 240))
		knowledgeChild:SetWidth(childW)
		local cols = math.max(1, math.floor((childW - 8 + TILE_GAP) / (TILE_W + TILE_GAP)))

		local ti, hi, ri = 0, 0, 0
		local y = -4
		for _, kind in ipairs(KNOW_ORDER) do
			local items = buckets[kind]
			if items and #items > 0 then
				hi = hi + 1
				local hdr = knowledgeHeaders[hi]
				if not hdr then
					hdr = shellFont(knowledgeChild, 11, COL.accent, "")
					knowledgeHeaders[hi] = hdr
				end
				hdr:SetText(L[KNOW_LABEL[kind]] or KNOW_LABEL[kind] or kind)
				hdr:ClearAllPoints()
				hdr:SetPoint("TOPLEFT", knowledgeChild, "TOPLEFT", 4, y)
				hdr:Show()
				local dsc = knowledgeDescs[hi]
				if not dsc then
					dsc = shellFont(knowledgeChild, 10, COL.dim or COL.text, "")
					knowledgeDescs[hi] = dsc
				end
				local dtxt = KNOW_DESC[kind]
				if dtxt then
					dsc:SetText(L[dtxt] or dtxt)
					dsc:ClearAllPoints()
					dsc:SetPoint("LEFT", hdr, "RIGHT", 10, -1)
					dsc:Show()
				else
					dsc:Hide()
				end
				y = y - 17

				if kind == "Exclude" then
					local colW = (childW - 12) / 3
					for j, e in ipairs(items) do
						ri = ri + 1
						local row = knowledgeExRows[ri]
						if not row then
							row = {
								fs = shellFont(knowledgeChild, 10, COL.dim or COL.text, ""),
								ic = knowledgeChild:CreateTexture(nil, "ARTWORK"),
							}
							row.fs:SetJustifyH("LEFT")
							row.ic:SetSize(12, 12)
							knowledgeExRows[ri] = row
						end
						local col = (j - 1) % 3
						local rr = math.floor((j - 1) / 3)
						row.ic:SetTexture(resolveIcon(e))
						row.ic:ClearAllPoints()
						row.ic:SetPoint("TOPLEFT", knowledgeChild, "TOPLEFT",
							6 + col * colW, y - rr * 13 - 1)
						row.ic:Show()
						fitText(row.fs, tostring(e.name), colW - 16)
						row.fs:ClearAllPoints()
						row.fs:SetPoint("TOPLEFT", knowledgeChild, "TOPLEFT",
							6 + col * colW + 16, y - rr * 13)
						row.fs:Show()
					end
					y = y - math.ceil(#items / 3) * 13 - 8
				else
					for j, e in ipairs(items) do
						ti = ti + 1
						local t = getTile(ti)
						t._e = e
						t._key = rowKey(e)
						t._clickable = (e.kind == "DoT" or e.kind == "Channel"
							or e.kind == "Cast" or e.kind == "HoT"
							or e.kind == "Heal" or e.kind == "Self"
							or e.kind == "Ranged" or e.kind == "Proc"
							or e.kind == "Reactive" or e.kind == "Buff"
							or e.kind == "Unknown")
						t.icon:SetTexture(resolveIcon(e))
						local c = ZSBT.SchoolColorFromMask
							and ZSBT.SchoolColorFromMask(e.school)
						if c then t.name:SetTextColor(c.r, c.g, c.b, 1)
						else t.name:SetTextColor(COL.text[1], COL.text[2], COL.text[3], 1) end
						t.name:SetText(tostring(e.name))
						-- Tag shows provenance/status only ("taught",
						-- sighting counts) — data values like durations,
						-- budgets and schools live in the hover tooltip,
						-- not on the tile. "derived" is deliberately not
						-- shown — book-derived rows are the common case
						-- and the badge was clutter on every tile.
						local badge = type(e.extra) == "string" and e.extra or nil
						local showTag = badge == "taught"
							or badge == "seen"
							or (badge ~= nil and badge:match("sightings") ~= nil)
						if showTag then
							t.tag:SetText(badge)
							t.tag:Show()
						else
							t.tag:Hide()
						end
						local isSel = (selectedKey ~= nil and t._key == selectedKey)
						setBg(t.btn, isSel and TILE_BG_SEL or TILE_BG,
							isSel and COL.accent or TILE_EDGE)
						local col = (j - 1) % cols
						local rr = math.floor((j - 1) / cols)
						t.btn:ClearAllPoints()
						t.btn:SetPoint("TOPLEFT", knowledgeChild, "TOPLEFT",
							4 + col * (TILE_W + TILE_GAP), y - rr * (TILE_H + TILE_GAP))
						t.btn:Show()
					end
					y = y - math.ceil(#items / cols) * (TILE_H + TILE_GAP) - 10
				end
			end
		end
		for i = ti + 1, #knowledgeTiles do knowledgeTiles[i].btn:Hide() end
		for i = hi + 1, #knowledgeHeaders do
			knowledgeHeaders[i]:Hide()
			if knowledgeDescs[i] then knowledgeDescs[i]:Hide() end
		end
		for i = ri + 1, #knowledgeExRows do
			knowledgeExRows[i].fs:Hide()
			knowledgeExRows[i].ic:Hide()
		end

		if selIdx and detailPanel then configurePanel(list[selIdx]) end
		-- Docked drawer: the scroll shrinks above it while a tile is open.
		if selIdx and detailPanel then
			detailPanel:Show()
			knowledgeScroll:SetPoint("BOTTOMRIGHT", pf, "BOTTOMRIGHT", -10, DETAIL_H + 16)
		else
			knowledgeScroll:SetPoint("BOTTOMRIGHT", pf, "BOTTOMRIGHT", -10, 8)
		end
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
			if pf._resize then pf._resize() else refreshKnowledge() end
			return
		end
		local prof = ZSBT.db and ZSBT.db.profile
		for _, t in ipairs(toggles) do
			t.cb:Show()
			t.cb:SetChecked(t.def.get(prof))
		end

		local autoVetoed = cdb.VetoAuto and cdb.VetoAuto() == true
		local lines = {
			L["This is what ZSBT knows about your class — the spells it can name and the timing it expects for damage over time."],
			"",
			("|cFFFFD100Active module:|r %s"):format(tostring(tag)),
			("|cFFFFD100Auto-attacks:|r %s"):format(autoVetoed and L["hidden (this class never swings)"] or L["shown"]),
			("|cFFFFD100Swing timer:|r %s"):format(st and st.swingSupported and L["available"] or L["not available on this client"]),
			("|cFFFFD100Schools learned so far:|r %d"):format(st and st.learnedCount or 0),
			("|cFFFFD100Casts being tracked:|r %d (plus %d pet casts)"):format(
				st and st.pendingCasts or 0, st and st.petCasts or 0),
		}
		body:SetText(table.concat(lines, "\n"))

		local d = {}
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
		if pf._resize then pf._resize() else refreshKnowledge() end
	end
	pf:SetScript("OnShow", refresh)

	-- Live re-layout while the window is being resized: text widths and
	-- the tile column count all derive from the live page width.
	pf._resize = function()
		local w = math.max(200, math.floor((pf:GetWidth() or 700) - 40))
		body:SetWidth(w)
		detail:SetWidth(w)
		-- Full-width rule centered under the title: re-derive the offsets
		-- from the live page width (title sits at horizontal center).
		local half = math.floor((pf:GetWidth() or 700) / 2)
		knowledgeRule:ClearAllPoints()
		knowledgeRule:SetPoint("TOPLEFT", knowledgeTitle, "BOTTOM", -(half - 4), -4)
		knowledgeRule:SetPoint("TOPRIGHT", knowledgeTitle, "BOTTOM", half - 10, -4)
		refreshKnowledge()
		if flyoutBuilt and flyout:IsShown() then buildSpellList() end
		-- Narrow pages: the drawer's right-side identity block would
		-- collide with the field columns — drop it under 600px.
		if detailPanel then
			local roomy = (pf:GetWidth() or 700) >= 600
			dW.bigIcon:SetShown(roomy)
			dW.bigName:SetShown(roomy)
			dW.bigMeta:SetShown(roomy)
		end
	end
end

local DISCORD_INVITE = "https://discord.gg/KrvFRjxVfp"

local function buildDiscordPage(pf)
	local emblem = pf:CreateTexture(nil, "ARTWORK")
	emblem:SetSize(128, 128)
	emblem:SetPoint("TOP", pf, "TOP", 0, -16)
	emblem:SetTexture("Interface\\AddOns\\ZSBT\\Media\\Textures\\ZSBT_CultOfZore.tga")

	local title = shellFont(pf, 18, COL.accent,
		L["|cFF5865F2Join the Cult of Zore|r"])
	title:SetPoint("TOP", emblem, "BOTTOM", 0, -8)

	local body = shellFont(pf, 13, COL.text,
		L["The Cult of Zore is the official Discord community for all of Zore's addons — ZSBT, zMail, and more.\n\nGet help with setup, share profile strings with other players, report bugs, and help shape what gets built next."])
	body:SetWidth(480)
	body:SetJustifyH("CENTER")
	body:SetPoint("TOP", title, "BOTTOM", 0, -20)

	local eb = CreateFrame("EditBox", nil, pf, "InputBoxTemplate")
	eb:SetSize(360, 24)
	eb:SetPoint("TOP", body, "BOTTOM", 0, -24)
	eb:SetText(DISCORD_INVITE)
	eb:SetCursorPosition(0)
	eb:SetScript("OnEditFocusGained", function(self)
		self:HighlightText()
	end)

	local btn = CreateFrame("Button", nil, pf, "UIPanelButtonTemplate")
	btn:SetSize(160, 24)
	btn:SetPoint("TOP", eb, "BOTTOM", 0, -16)
	btn:SetText(L["Copy Invite Link"])
	btn:SetScript("OnClick", function()
		eb:SetFocus()
		eb:HighlightText()
	end)

	local hint = shellFont(pf, 11, COL.text,
		L["Click the button above, press Ctrl+C, and paste the link into your browser."])
	hint:SetWidth(480)
	hint:SetJustifyH("CENTER")
	hint:SetPoint("TOP", btn, "BOTTOM", 0, -12)
end

------------------------------------------------------------------------
-- Pages: lazy AceGUI "BlizOptionsGroup" container per page, fed by
-- ACD:Open. This is the same chromeless container AceConfig uses for
-- option groups — no window chrome, just a title label + content frame,
-- so pages match the classic UI's look. FeedGroup wraps it in a
-- ScrollFrame automatically (it is not InlineGroup/SimpleGroup).
------------------------------------------------------------------------
ensurePage = function(id)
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
			if nav.id == "discord" then
				buildDiscordPage(pf)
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
