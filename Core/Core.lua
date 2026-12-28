------------------------------------------------------------------------
-- ZSBT - Core Orchestrator (Skeleton)
------------------------------------------------------------------------
local ADDON_NAME, ZSBT = ...

local L = ZSBT.L

ZSBT.Core = ZSBT.Core or {}
local Core  = ZSBT.Core
local Addon = ZSBT.Addon

Core._initialized = Core._initialized or false
Core._enabled     = Core._enabled or false
Core._inGroupInstance = Core._inGroupInstance or false

-- Secret-value compare/read helpers: hoisted so hot event paths can pcall()
-- them without allocating a fresh closure per call.
local function _secTrue(v) return v == true end
local function _secGet(t, k) return t[k] end
local function _secFieldTrue(t, k) return t[k] == true end
local function _secEmpty(s) return s == "" end
local function _secConcat(a, b) return a .. b end
local function _secAffectingCombat() return UnitAffectingCombat and UnitAffectingCombat("player") end
local function _secSpellId7(n) return select(7, GetSpellInfo(n)) end
local function _secSpellName(id) return GetSpellInfo and GetSpellInfo(id) end
local function _secTargetDead()
	if UnitIsDeadOrGhost then return UnitIsDeadOrGhost("target") end
	if UnitIsDead then return UnitIsDead("target") end
	return false
end

function Core:IsAurasSecretContext(updateInfo)
	-- Prefer a direct probe of the UNIT_AURA update payload when available.
	if updateInfo ~= nil and HasSecretValues then
		local ok, res = pcall(HasSecretValues, updateInfo)
		if ok and res == true then
			return true
		end
	end

	-- Arena/BG contexts should be treated as restricted even outside combat.
	if type(IsInInstance) == "function" then
		local ok, inInst, instType = pcall(IsInInstance)
		if ok and inInst == true and (instType == "arena" or instType == "pvp") then
			return true
		end
	end

	-- Combat is the primary secret-aura context for player aura tracking.
	if UnitAffectingCombat then
		local ok, inCombat = pcall(UnitAffectingCombat, "player")
		if ok and inCombat == true then
			return true
		end
	end

	return false
end

-- C_Secrets predicates (SecretPredicateAPIDocumentation): per-index and
-- per-instance answers let us skip individual secret auras instead of
-- abandoning the whole scan. All feature-detected; absent on older clients.
function Core:AuraSecretGlobal()
	if C_Secrets and C_Secrets.ShouldAurasBeSecret then
		local ok, res = pcall(C_Secrets.ShouldAurasBeSecret)
		if ok and type(res) == "boolean" then return res end
	end
	return nil
end

function Core:AuraIndexSecret(index, filter)
	if C_Secrets and C_Secrets.ShouldUnitAuraIndexBeSecret then
		local ok, res = pcall(C_Secrets.ShouldUnitAuraIndexBeSecret, "player", index, filter)
		if ok then return res == true end
	end
	return false
end

function Core:AuraInstanceSecret(instanceId)
	if C_Secrets and C_Secrets.ShouldUnitAuraInstanceBeSecret then
		local ok, res = pcall(C_Secrets.ShouldUnitAuraInstanceBeSecret, "player", instanceId)
		if ok then return res == true end
	end
	return false
end

function Core:IsMasterEnabled()
    return ZSBT.db
       and ZSBT.db.profile
       and ZSBT.db.profile.general
       and ZSBT.db.profile.general.enabled == true
end

local function recordRecentStats(stats, spellID)
	local now = GetTime and GetTime() or 0
	local entry = stats[spellID]
	if type(entry) ~= "table" then
		entry = { count = 0, lastSeen = 0 }
		stats[spellID] = entry
	end
	entry.count = (entry.count or 0) + 1
	entry.lastSeen = now

	local total = 0
	for _ in pairs(stats) do total = total + 1 end
	local MAX = 60
	if total > MAX then
		local oldestId, oldestTs = nil, nil
		for sid, e in pairs(stats) do
			local ts = type(e) == "table" and e.lastSeen or 0
			if not oldestTs or ts < oldestTs then
				oldestTs = ts
				oldestId = sid
			end
		end
		if oldestId then stats[oldestId] = nil end
	end
end

function Core:RecordRecentBuff(spellID)
	if type(spellID) ~= "number" then return end
	if not self._recentBuffStats then self._recentBuffStats = {} end
	recordRecentStats(self._recentBuffStats, spellID)
end

function Core:RecordRecentDebuff(spellID)
	if type(spellID) ~= "number" then return end
	if not self._recentDebuffStats then self._recentDebuffStats = {} end
	recordRecentStats(self._recentDebuffStats, spellID)
end

local function getAuraRulesTable(isHarmful)
	local sc = ZSBT and ZSBT.db and ZSBT.db.char and ZSBT.db.char.spamControl
	if not sc then return nil end
	return (isHarmful == true) and sc.debuffRules or sc.auraRules
end

local function getAuraRuleForSpell(spellID, isHarmful)
	local rules = getAuraRulesTable(isHarmful)
	if type(spellID) ~= "number" or type(rules) ~= "table" then return nil end
	local rule = rules[spellID]
	if type(rule) ~= "table" then return nil end
	if rule.enabled == false then return nil end
	return rule
end

function Core:ShouldEmitBuffNotif(spellID, isGain, isHarmfulOverride, auraName, trusted)
	local isHarmful = (isHarmfulOverride == true)
	if isHarmfulOverride == nil and type(spellID) == "number" then
		if type(AuraUtil) == "table" and type(AuraUtil.FindAuraBySpellId) == "function" then
			local ok, aura = pcall(AuraUtil.FindAuraBySpellId, spellID, "player", "HARMFUL")
			isHarmful = ok and aura ~= nil
		end
	end
	local rule = getAuraRuleForSpell(spellID, isHarmful)
	local ruleKey = nil
	if rule ~= nil then
		ruleKey = (type(spellID) == "number") and spellID or nil
	end
	-- Name-keyed rules ("name:X") match every rank of an aura by name; only
	-- consulted when no spellID rule exists and the name is readable.
	if rule == nil and type(auraName) == "string"
		and ZSBT.IsSafeString and ZSBT.IsSafeString(auraName) then
		local rules = getAuraRulesTable(isHarmful)
		local nkey = "name:" .. auraName
		local nr = type(rules) == "table" and rules[nkey] or nil
		if type(nr) == "table" and nr.enabled ~= false then
			rule = nr
			ruleKey = nkey
		end
	end
	local dl = (Addon and Addon.GetDebugLevel and Addon:GetDebugLevel("core"))
		or (ZSBT.db and ZSBT.db.profile and ZSBT.db.profile.diagnostics and (ZSBT.db.profile.diagnostics.debugLevel or 0) or 0)
	if not rule then
		-- 12.1+ combat/secret context: do not emit unconfigured aura gains/fades.
		-- Trusted sources (combat-text notices, recast pairing) are reliable
		-- Blizzard UI signals and bypass this blanket suppression.
		if trusted ~= true and self.IsAurasSecretContext and self:IsAurasSecretContext() == true then
			return false
		end
		local sc = ZSBT and ZSBT.db and ZSBT.db.profile and ZSBT.db.profile.spamControl
		local g = sc and sc.auraGlobal
		if isHarmful and isGain and g and g.showUnconfiguredDebuffGains == false then
			if dl >= 4 then
				if Addon and Addon.Dbg then
					Addon:Dbg("core", 4, "[AURA] ShouldEmit: blocked unconfigured debuff gain sid=" .. tostring(spellID))
				else
					local ZSBTAddon = ZSBT and ZSBT.Addon
					if ZSBTAddon and ZSBTAddon.Print then ZSBTAddon:Print("[AURA] ShouldEmit: blocked unconfigured debuff gain sid=" .. tostring(spellID)) end
				end
			end
			return false
		end
		if isHarmful and (not isGain) and g and g.showUnconfiguredDebuffFades == false then
			if dl >= 4 then
				if Addon and Addon.Dbg then
					Addon:Dbg("core", 4, "[AURA] ShouldEmit: blocked unconfigured debuff fade sid=" .. tostring(spellID))
				else
					local ZSBTAddon = ZSBT and ZSBT.Addon
					if ZSBTAddon and ZSBTAddon.Print then ZSBTAddon:Print("[AURA] ShouldEmit: blocked unconfigured debuff fade sid=" .. tostring(spellID)) end
				end
			end
			return false
		end
		if (not isHarmful) and isGain and g and g.showUnconfiguredGains == false then 
			if dl >= 4 then
				if Addon and Addon.Dbg then
					Addon:Dbg("core", 4, "[AURA] ShouldEmit: blocked unconfigured gain sid=" .. tostring(spellID))
				else
					local ZSBTAddon = ZSBT and ZSBT.Addon
					if ZSBTAddon and ZSBTAddon.Print then ZSBTAddon:Print("[AURA] ShouldEmit: blocked unconfigured gain sid=" .. tostring(spellID)) end
				end
			end
			return false 
		end
		if (not isHarmful) and (not isGain) and g and g.showUnconfiguredFades == false then 
			if dl >= 4 then
				if Addon and Addon.Dbg then
					Addon:Dbg("core", 4, "[AURA] ShouldEmit: blocked unconfigured fade sid=" .. tostring(spellID))
				else
					local ZSBTAddon = ZSBT and ZSBT.Addon
					if ZSBTAddon and ZSBTAddon.Print then ZSBTAddon:Print("[AURA] ShouldEmit: blocked unconfigured fade sid=" .. tostring(spellID)) end
				end
			end
			return false 
		end
		return true
	end
	if ruleKey == nil then
		return true
	end
	if isGain and rule.suppressGain then 
		if dl >= 4 then
			if Addon and Addon.Dbg then
				Addon:Dbg("core", 4, "[AURA] ShouldEmit: suppressGain sid=" .. tostring(spellID))
			else
				local ZSBTAddon = ZSBT and ZSBT.Addon
				if ZSBTAddon and ZSBTAddon.Print then ZSBTAddon:Print("[AURA] ShouldEmit: suppressGain sid=" .. tostring(spellID)) end
			end
		end
		return false 
	end
	if (not isGain) and rule.suppressFade then 
		if dl >= 4 then
			if Addon and Addon.Dbg then
				Addon:Dbg("core", 4, "[AURA] ShouldEmit: suppressFade sid=" .. tostring(spellID))
			else
				local ZSBTAddon = ZSBT and ZSBT.Addon
				if ZSBTAddon and ZSBTAddon.Print then ZSBTAddon:Print("[AURA] ShouldEmit: suppressFade sid=" .. tostring(spellID)) end
			end
		end
		return false 
	end

	return true
end

------------------------------------------------------------------------
-- Secret aura-name matching
-- A secret string can never be compared in Lua, so name:-keyed auraRules
-- are matched inside native secret-accepting APIs (the client's own
-- collation pipeline): CompareStrings yields a secret number (0 = identical),
-- TruncateWhenZero -> WrapString injects a non-NFC marker on mismatch,
-- IsNormalized folds that back into a secret boolean, and
-- EvaluateColorValueFromBoolean accumulates the per-rule result. The
-- returned {visible=...} object is threaded to the display layer, which
-- applies it as font alpha without Lua ever branching on the secret.
-- Direction flags (enabled / suppressGain / suppressFade) are public
-- config, so gain-vs-fade suppression stays selective on secret names.
------------------------------------------------------------------------
-- Debug ring for the aura-visibility/blacklist path. Ungated on purpose —
-- the user runs '/zsbt avrep' to dump it; records only safe values.
Core._auraVisLog = Core._auraVisLog or {}
local AURA_VIS_LOG_MAX = 120
local function AuraVisLog(msg)
	local ring = Core._auraVisLog
	if type(ring) ~= "table" then return end
	ring[#ring + 1] = string.format("%.2f %s", (GetTime and GetTime() or 0) % 100000, msg)
	if #ring > AURA_VIS_LOG_MAX then table.remove(ring, 1) end
end

-- Decision logging wrapper: records what ShouldEmitBuffNotif saw and
-- decided — the read side of '/zsbt avrep' for blacklist debugging.
local _rawShouldEmitBuffNotif = Core.ShouldEmitBuffNotif
function Core:ShouldEmitBuffNotif(spellID, isGain, isHarmfulOverride, auraName, trusted)
	local r = _rawShouldEmitBuffNotif(self, spellID, isGain, isHarmfulOverride, auraName, trusted)
	local sidT = "nil"
	if type(spellID) == "number" then
		sidT = (ZSBT.IsSafeNumber and ZSBT.IsSafeNumber(spellID)) and tostring(spellID) or "<sec>"
	end
	local nmT = "nil"
	if type(auraName) == "string" then
		nmT = (ZSBT.IsSafeString and ZSBT.IsSafeString(auraName)) and auraName or "<sec>"
	end
	AuraVisLog(("SEBN %s sid=%s nm=%s harm=%s tr=%s -> %s"):format(
		isGain and "G" or "F", sidT, nmT,
		tostring(isHarmfulOverride == true), tostring(trusted == true), tostring(r)))
	return r
end

local _secretIntlReady = nil
local function SecretIntlReady()
	if _secretIntlReady ~= nil then return _secretIntlReady end
	_secretIntlReady = (C_Intl and C_StringUtil and C_CurveUtil
		and Enum and Enum.CollationStrength and Enum.NormalizationForm
		and Enum.CollationStrength.Identical and Enum.NormalizationForm.Nfc
		and type(C_Intl.CompareStrings) == "function"
		and type(C_Intl.IsNormalized) == "function"
		and type(C_StringUtil.TruncateWhenZero) == "function"
		and type(C_StringUtil.WrapString) == "function"
		and type(C_CurveUtil.EvaluateColorValueFromBoolean) == "function") and true or false
	return _secretIntlReady
end

-- Zero -> empty normalized text; nonzero retains a decomposed marker.
local function SecretIsZero(value)
	local text = C_StringUtil.TruncateWhenZero(value)
	local marker = C_StringUtil.WrapString(text, "e\204\129", "")
	return C_Intl.IsNormalized(marker, Enum.NormalizationForm.Nfc)
end

-- Public Lua-side test: does this rule suppress the given direction?
local function AuraRuleHides(rule, isGain)
	if type(rule) ~= "table" then return false end
	if rule.enabled == false then return false end
	if isGain and rule.suppressGain == true then return true end
	if (not isGain) and rule.suppressFade == true then return true end
	return false
end

local function ResolveRuleDisplayName(spellID)
	if type(spellID) ~= "number" then return nil end
	local nm = (ZSBT.CleanSpellName and ZSBT.CleanSpellName(spellID)) or nil
	if not nm and C_Spell and C_Spell.GetSpellName then
		local ok, s = pcall(C_Spell.GetSpellName, spellID)
		if ok then nm = s end
	end
	if not nm and GetSpellInfo then
		local ok, s = pcall(GetSpellInfo, spellID)
		if ok then nm = s end
	end
	if type(nm) ~= "string" or nm == "" then return nil end
	if ZSBT.IsSafeString and not ZSBT.IsSafeString(nm) then return nil end
	return nm
end

-- Returns { visible = <secret bool> } when at least one rule suppresses
-- this direction, else nil (display normally). name: rules compare
-- verbatim; numeric rules compare by their resolved spell name so rules
-- added from Recently Seen Buffs still work on secret names.
function Core:SecretAuraVisibility(secretName, isGain, isHarmful)
	if not SecretIntlReady() then return nil end
	if type(secretName) ~= "string" then return nil end
	local rules = getAuraRulesTable(isHarmful)
	if type(rules) ~= "table" then return nil end
	local names
	for key, rule in pairs(rules) do
		if AuraRuleHides(rule, isGain) then
			local nm = nil
			if type(key) == "string" then
				nm = key:match("^name:(.+)$")
			elseif type(key) == "number" then
				nm = ResolveRuleDisplayName(key)
			end
			if nm then
				if not names then names = {} end
				names[#names + 1] = nm
			end
		end
	end
	if not names then return nil end
	local ok, visibility = pcall(function()
		local hidden = 0
		for i = 1, #names do
			local cmp = C_Intl.CompareStrings(secretName, names[i], Enum.CollationStrength.Identical)
			hidden = C_CurveUtil.EvaluateColorValueFromBoolean(SecretIsZero(cmp), 1, hidden)
		end
		return { visible = SecretIsZero(hidden) }
	end)
	-- NOTE: SetShown/Show reject secret args from tainted (addon) execution —
	-- verified live 2025-12 ("Secret values are only allowed during untainted
	-- execution"). No Lua-reachable API can branch on a secret bool, so
	-- conditional sound/routing on secret-name matches is impossible.
	if ok then return visibility, #names end
	return nil, #names
end

-- extraMeta fragment for aura emits: attaches the display-side visibility
-- gate only when the name is a secret string AND a rule could match.
-- Safe names already run through ShouldEmitBuffNotif's rule checks.
function Core:AuraVisibilityMeta(auraName, isGain, isHarmful)
	if auraName == nil then return nil end
	if ZSBT.IsSafeString and ZSBT.IsSafeString(auraName) then return nil end
	if not (ZSBT.IsSecret and ZSBT.IsSecret(auraName)) then return nil end
	local vis, ruleCount = self:SecretAuraVisibility(auraName, isGain, isHarmful)
	AuraVisLog(("AVM dir=%s intl=%s hidingRules=%d vis=%s"):format(
		isGain and "gain" or "fade", tostring(SecretIntlReady()),
		ruleCount or 0, tostring(vis ~= nil)))
	if vis then return { auraVisibility = vis } end
	return nil
end

-- Combined meta for aura emits: the secret-visibility gate plus the aura's
-- icon when the spellID is readable (secret sids resolve nothing — the
-- cast-match/recast paths cover those).
function Core:AuraNotifMeta(spellID, auraName, isGain, isHarmful)
	local meta = self:AuraVisibilityMeta(auraName, isGain, isHarmful)
	if type(spellID) == "number" and (not ZSBT.IsSafeNumber or ZSBT.IsSafeNumber(spellID)) then
		local tex = nil
		if C_Spell and C_Spell.GetSpellTexture then
			local ok, res = pcall(C_Spell.GetSpellTexture, spellID)
			if ok and type(res) == "number" then tex = res end
		end
		if not tex and GetSpellTexture then
			local ok, res = pcall(GetSpellTexture, spellID)
			if ok and type(res) == "number" then tex = res end
		end
		if tex then
			if type(meta) ~= "table" then meta = {} end
			meta.spellIcon = tex
		end
	end
	return meta
end

function Core:IsCombatOnlyEnabled()
    return ZSBT.db
       and ZSBT.db.profile
       and ZSBT.db.profile.general
       and ZSBT.db.profile.general.combatOnly == true
end

function Core:IsInstanceAwareOutgoingEnabled()
	return ZSBT.db
		and ZSBT.db.profile
		and ZSBT.db.profile.general
		and ZSBT.db.profile.general.instanceAwareOutgoing == true
end

function Core:ShouldAutoRelaxOutgoingWhenSoloInstance()
	local g = ZSBT.db and ZSBT.db.profile and ZSBT.db.profile.general
	if not (g and g.autoRelaxOutgoingWhenSolo == true) then
		return false
	end
	if type(IsInInstance) ~= "function" then return false end
	local ok, inInstance, instanceType = pcall(IsInInstance)
	if not ok or inInstance ~= true then return false end
	if instanceType ~= "party" and instanceType ~= "raid" then return false end
	local members = 0
	if type(GetNumGroupMembers) == "function" then
		local okM, m = pcall(GetNumGroupMembers)
		if okM and type(m) == "number" then members = m end
	end
	return members <= 1
end

function Core:IsStrictOutgoingCombatLogOnlyEnabled()
	if not (ZSBT.db and ZSBT.db.profile and ZSBT.db.profile.general) then return false end
	local g = ZSBT.db.profile.general
	if self.ShouldAutoRelaxOutgoingWhenSoloInstance and self:ShouldAutoRelaxOutgoingWhenSoloInstance() then
		return false
	end
	return g.strictOutgoingCombatLogOnly == true
end

function Core:IsInPvPInstanceType()
	local inInstance, instanceType = false, "none"
	if type(IsInInstance) == "function" then
		local ok, ii, it = pcall(IsInInstance)
		if ok then
			inInstance = ii == true
			instanceType = it
		end
	end
	if not inInstance then return false end
	return instanceType == "pvp" or instanceType == "arena"
end

function Core:IsPvPStrictEnabled()
	return ZSBT.db
		and ZSBT.db.profile
		and ZSBT.db.profile.general
		and ZSBT.db.profile.general.pvpStrictEnabled == true
end

function Core:IsPvPStrictActive()
	return self:IsPvPStrictEnabled() and self:IsInPvPInstanceType()
end

function Core:IsQuietOutgoingWhenIdleEnabled()
	if self.ShouldAutoRelaxOutgoingWhenSoloInstance and self:ShouldAutoRelaxOutgoingWhenSoloInstance() then
		return false
	end
	return ZSBT.db
		and ZSBT.db.profile
		and ZSBT.db.profile.general
		and ZSBT.db.profile.general.quietOutgoingWhenIdle == true
end

function Core:IsQuietOutgoingAutoAttacksEnabled()
	return ZSBT.db
		and ZSBT.db.profile
		and ZSBT.db.profile.general
		and ZSBT.db.profile.general.quietOutgoingAutoAttacks == true
end

function Core:IsInGroupInstance()
	return Core._inGroupInstance == true
end

-- Context-tiered outgoing strictness (CLAUDE.md masterplan).
-- The combat-log veto is the everyday ownership proof; strictness only
-- matters in the degraded veto-dead mode, where context decides how
-- conservative unattributed wounds must be.
-- Returns: "live" | "dead_solo" | "dead_group" | "dead_pvp"
function Core:OutgoingStrictnessTier()
	local zb = ZSBT.ZBattleText
	if zb and zb.VetoActive and zb:VetoActive() == true then
		return "live"
	end
	if self.IsInPvPInstanceType and self:IsInPvPInstanceType() then
		if not self:IsPvPRelaxedEnabled() then
			return "dead_pvp"
		end
		-- relaxed mode falls through to the normal group/solo check.
	end
	local members = 0
	if type(GetNumGroupMembers) == "function" then
		local okM, m = pcall(GetNumGroupMembers)
		if okM and type(m) == "number" then members = m end
	end
	if members > 1 or self:IsInGroupInstance() then
		return "dead_group"
	end
	return "dead_solo"
end

-- Dead-feed mode "relaxed": unproven hits flow when the feed is dead,
-- releasing the automatic veto-dead group/instance/PvP restrict (never
-- relaxes an explicitly enabled strict toggle — those are the user's
-- own choice).
function Core:IsShowUnprovenInGroupsEnabled()
	local g = ZSBT.db and ZSBT.db.profile and ZSBT.db.profile.general
	return g ~= nil and g.deadFeedMode == "relaxed"
end

-- Dead-feed mode "relaxed" also opts out of auto-strict in pvp/arena.
function Core:IsPvPRelaxedEnabled()
	local g = ZSBT.db and ZSBT.db.profile and ZSBT.db.profile.general
	return g ~= nil and g.deadFeedMode == "relaxed"
end

-- True when the context tier alone forces restrict — i.e., veto-dead
-- plus a bleed-capable context, not relaxed by the user. Legacy
-- toggles are intentionally NOT part of this; Pulse_Engine's
-- damage-meter fallback keys off the same automatic signal.
function Core:IsAutoRestrictActive()
	if self.IsShowUnprovenInGroupsEnabled and self:IsShowUnprovenInGroupsEnabled() then
		return false
	end
	local tier = self:OutgoingStrictnessTier()
	return tier == "dead_group" or tier == "dead_pvp"
end

function Core:ShouldRestrictOutgoingFallback()
	return self:IsInstanceAwareOutgoingEnabled() and self:IsInGroupInstance()
end

function Core:UpdateInstanceState(_silent)
	local inInstance, instanceType = false, "none"
	if type(IsInInstance) == "function" then
		local ok, ii, it = pcall(IsInInstance)
		if ok then
			inInstance = ii == true
			instanceType = it
		end
	end
	local isPartyOrRaidInstance = (inInstance == true) and (instanceType == "party" or instanceType == "raid")
	local isPvPInstance = (inInstance == true) and (instanceType == "pvp" or instanceType == "arena")
	local members = 0
	if type(GetNumGroupMembers) == "function" then
		local okM, m = pcall(GetNumGroupMembers)
		if okM and type(m) == "number" then members = m end
	end
	local isGroup = isPartyOrRaidInstance and members > 1
	if isGroup ~= true and isPvPInstance and members > 1 then
		local g = ZSBT.db and ZSBT.db.profile and ZSBT.db.profile.general
		if g and g.pvpStrictEnabled == true then
			isGroup = true
		end
	end
	Core._inGroupInstance = isGroup
end

function Core:ShouldEmitNow()
    if not self:IsMasterEnabled() then return false end
    if self:IsCombatOnlyEnabled() then
		local inPlayerCombat = false
		if UnitAffectingCombat then
			local ok, res = pcall(UnitAffectingCombat, "player")
			if ok and type(res) == "boolean" then inPlayerCombat = res end
		end
		if not inPlayerCombat then
			local inPetCombat = false
			if UnitAffectingCombat then
				local ok, res = pcall(UnitAffectingCombat, "pet")
				if ok and type(res) == "boolean" then inPetCombat = res end
			end
			if not inPetCombat then
				-- Combat-only grace: very fast kills can produce a combat event before
				-- UnitAffectingCombat() flips true. If we have evidence of very recent
				-- combat activity, allow emission.
				local tNow = (GetTime and GetTime()) or 0
				local lastAt = tonumber(self._lastCombatActivityAt) or 0
				if lastAt > 0 and (tNow - lastAt) <= 0.75 then
					return true
				end
				return false
			end
		end
    end
    return true
end

------------------------------------------------------------------------
-- CVar helpers (pcall-safe, silent on missing APIs)
------------------------------------------------------------------------
-- securecallfunction runs a Blizzard Lua callee in its own security
-- context — C++ calls made inside it attribute to that secure context
-- rather than to ZSBT. That is what makes
-- CombatTextUtil.UpdateEventRegistration / CombatText_UpdateDisplayedMessages
-- safe to invoke from addon code.
--
-- It does NOT help for direct C++ calls (SetCVar, frame:RegisterEvent,
-- C_CombatText.SetActiveUnit): events and callbacks they fire are
-- attributed to the calling addon no matter how the call is wrapped.
-- Those are handled by ordering (hidden CombatText frames early-return
-- before secret compares) and by routing registration changes through
-- Blizzard's own Lua wrappers — see updateCombatTextRegistration.
local function untaintedCall(fn, ...)
    if type(securecallfunction) == "function" then
        return securecallfunction(fn, ...)
    end
    if type(securecall) == "function" then
        return securecall(fn, ...)
    end
    return pcall(fn, ...)
end

local function trySetCVar(name, value)
    if type(SetCVar) ~= "function" then return end
    untaintedCall(SetCVar, name, value)
end

local function tryGetCVar(name)
    if type(GetCVar) ~= "function" then return nil end
    local ok, val = pcall(GetCVar, name)
    if ok then return val end
    return nil
end

local function ResolveSafeAuraSpellID(auraData)
	if not auraData then return nil end
	local sid = auraData.spellId or auraData.spellID
	if ZSBT.IsSafeNumber and ZSBT.IsSafeNumber(sid) then
		return sid
	end

	local instanceId = auraData.auraInstanceID
	if instanceId and C_UnitAuras and C_UnitAuras.GetAuraDataByAuraInstanceID then
		local ok, refetched = pcall(C_UnitAuras.GetAuraDataByAuraInstanceID, "player", instanceId)
		if ok and refetched then
			local rsid = refetched.spellId or refetched.spellID
			if ZSBT.IsSafeNumber and ZSBT.IsSafeNumber(rsid) then
				return rsid
			end
		end
	end

	return nil
end

------------------------------------------------------------------------
-- Blizzard FCT CVar management
------------------------------------------------------------------------

-- All known Blizzard floating combat text CVars.
-- Setting these to "0" disables Blizzard's own scrolling numbers.
local BLIZZARD_FCT_CVARS = {
    -- Global combat text enable (some clients gate XP/combat text via this)
    "enableCombatText",

    -- Legacy CVars
    "floatingCombatTextCombatDamage",
    "floatingCombatTextCombatHealing",
    "floatingCombatTextCombatXP",
    "floatingCombatTextCombatDamageAllAutos",
    "floatingCombatTextCombatHealingAbsorbTarget",
    "floatingCombatTextCombatHealingAbsorbSelf",
    "floatingCombatTextCombatLogPeriodicSpells",
    "floatingCombatTextCombatState",
    "floatingCombatTextComboPoints",
    "floatingCombatTextDamageReduction",
    "floatingCombatTextDodgeParryMiss",
    "floatingCombatTextEnergyGains",
    "floatingCombatTextFloatMode",
    "floatingCombatTextFriendlyHealers",
    "floatingCombatTextHonorGains",
    "floatingCombatTextLowManaHealth",
    "floatingCombatTextPeriodicEnergyGains",
    "floatingCombatTextPetMeleeDamage",
    "floatingCombatTextPetSpellDamage",
    "floatingCombatTextReactives",
    "floatingCombatTextRepChanges",
    "floatingCombatTextSpellMechanics",
    "floatingCombatTextSpellMechanicsOther",
    "enableFloatingCombatText",

    -- Alternate/compat CVars seen on some clients/addons
    "fctCombatXP",
    "fctCombatXP_v2",

    -- Midnight-era XP gain gate (used by MidnightXP; present on 12.x clients)
    "floatingCombatTextXPChanges",
    "floatingCombatTextXPChanges_v2",

    -- Midnight 12.0 _v2 CVars (override the legacy ones for crits/procs)
    "floatingCombatTextCombatDamage_v2",
    "floatingCombatTextCombatHealing_v2",
    "floatingCombatTextCombatXP_v2",
    "floatingCombatTextReactives_v2",
    "floatingCombatTextCombatDamageAllAutos_v2",
    "floatingCombatTextCombatHealingAbsorbTarget_v2",
    "floatingCombatTextCombatHealingAbsorbSelf_v2",
    "floatingCombatTextCombatLogPeriodicSpells_v2",
    "floatingCombatTextDodgeParryMiss_v2",
    "floatingCombatTextPetMeleeDamage_v2",
    "floatingCombatTextPetSpellDamage_v2",
    "floatingCombatTextSpellMechanics_v2",
    "floatingCombatTextSpellMechanicsOther_v2",
}

-- When the user wants Blizzard outgoing combat text while ZSBT is enabled,
-- we re-enable only the outgoing-related CVars after suppression. This is a
-- best-effort separation: Blizzard routing is shared, but these CVars gate
-- which kinds of messages actually render.
local BLIZZARD_FCT_OUTGOING_CVARS = {
	"floatingCombatTextCombatDamage",
	"floatingCombatTextCombatDamage_v2",
	"floatingCombatTextCombatDamageAllAutos",
	"floatingCombatTextCombatDamageAllAutos_v2",
}

-- Best-effort: CVars that primarily affect "incoming" style text (heals/mitigation)
-- while leaving outgoing damage numbers off.
local BLIZZARD_FCT_INCOMING_CVARS = {
	"floatingCombatTextCombatHealing",
	"floatingCombatTextCombatHealing_v2",
	"floatingCombatTextCombatHealingAbsorbSelf",
	"floatingCombatTextCombatHealingAbsorbSelf_v2",
	"floatingCombatTextCombatHealingAbsorbTarget",
	"floatingCombatTextCombatHealingAbsorbTarget_v2",
}

local BLIZZARD_FCT_INCOMING_DAMAGE_CVARS = {
	"floatingCombatTextDodgeParryMiss",
	"floatingCombatTextDodgeParryMiss_v2",
	"floatingCombatTextDamageReduction",
}

local BLIZZARD_FCT_REACTIVES_CVARS = {
	"floatingCombatTextReactives",
	"floatingCombatTextReactives_v2",
	"floatingCombatTextSpellMechanics",
	"floatingCombatTextSpellMechanics_v2",
	"floatingCombatTextSpellMechanicsOther",
	"floatingCombatTextSpellMechanicsOther_v2",
	"floatingCombatTextComboPoints",
}

local BLIZZARD_FCT_XP_REP_HONOR_CVARS = {
	"floatingCombatTextCombatXP",
	"floatingCombatTextCombatXP_v2",
	"fctCombatXP",
	"fctCombatXP_v2",
	"floatingCombatTextXPChanges",
	"floatingCombatTextXPChanges_v2",
	"floatingCombatTextRepChanges",
	"floatingCombatTextHonorGains",
}

local BLIZZARD_FCT_RESOURCE_GAINS_CVARS = {
	"floatingCombatTextEnergyGains",
	"floatingCombatTextPeriodicEnergyGains",
	"floatingCombatTextLowManaHealth",
}

local BLIZZARD_FCT_PET_CVARS = {
	"floatingCombatTextPetMeleeDamage",
	"floatingCombatTextPetMeleeDamage_v2",
	"floatingCombatTextPetSpellDamage",
	"floatingCombatTextPetSpellDamage_v2",
}

-- World text CVars gate the C++-side floating text that has no Lua hook
-- (XP gains, honor/rep toasts, etc.). There is no guaranteed off switch,
-- so when ZSBT suppresses every Blizzard text category we additionally
-- inflate world text far off-screen as a last-resort mitigation (same
-- approach as MidnightXP). These are snapshotted with the FCT backup and
-- restored with it; only applied while ALL categories are hidden.
local BLIZZARD_WORLDTEXT_SCALE_CVARS = {
	"WorldTextScale",
	"WorldTextScale_v2",
}
local BLIZZARD_WORLDTEXT_Y_CVARS = {
	"WorldTextScreenY",
	"WorldTextScreenY_v2",
}
local BLIZZARD_WORLDTEXT_CVARS = {}
for _, cvar in ipairs(BLIZZARD_WORLDTEXT_SCALE_CVARS) do
	BLIZZARD_WORLDTEXT_CVARS[#BLIZZARD_WORLDTEXT_CVARS + 1] = cvar
end
for _, cvar in ipairs(BLIZZARD_WORLDTEXT_Y_CVARS) do
	BLIZZARD_WORLDTEXT_CVARS[#BLIZZARD_WORLDTEXT_CVARS + 1] = cvar
end

-- Stable filter function for CHAT_MSG_COMBAT_XP_GAIN. On some clients the
-- floating XP popup is spawned by the chat-event display path, so filtering
-- the chat message can suppress it. Filters only gate chat-frame display;
-- other addons' event handlers (including ours) still receive the event.
local XP_GAIN_CHAT_FILTER = function() return true end

local function setXPGainChatFilter(enabled)
	if enabled then
		if ChatFrame_AddMessageEventFilter then
			ChatFrame_AddMessageEventFilter("CHAT_MSG_COMBAT_XP_GAIN", XP_GAIN_CHAT_FILTER)
		end
	else
		if ChatFrame_RemoveMessageEventFilter then
			ChatFrame_RemoveMessageEventFilter("CHAT_MSG_COMBAT_XP_GAIN", XP_GAIN_CHAT_FILTER)
		end
	end
end

local function trySetCVarGroup(cvars, value)
	if type(cvars) ~= "table" then return end
	for _, cvar in ipairs(cvars) do
		trySetCVar(cvar, value)
	end
end

-- Apply one FCT category. Hidden categories are forced off and marked as
-- suppressed-by-us in st.suppressed. Shown categories restore their
-- pre-suppression backup value ONLY when we are the ones who turned them
-- off (marked now, or — for pre-mark backups — suppressedByZSBT is set and
-- the cvar currently sits at 0). Categories the user controls themselves
-- are never written.
local function applyFCTCategory(cvars, hide, st)
	if type(cvars) ~= "table" then return end
	for _, cvar in ipairs(cvars) do
		if hide then
			trySetCVar(cvar, "0")
			if st then
				st.suppressed = st.suppressed or {}
				st.suppressed[cvar] = true
			end
		else
			local marked = st and st.suppressed and st.suppressed[cvar] == true
			local backup = st and st.backup and st.backup[cvar]
			local legacyOurs = st and st.suppressedByZSBT == true and tryGetCVar(cvar) == "0"
			if backup ~= nil and (marked or legacyOurs) then
				trySetCVar(cvar, backup)
			end
			if st and st.suppressed then st.suppressed[cvar] = nil end
		end
	end
end

local function getFCTStateTable()
    local db = ZSBT and ZSBT.db
    if not db then return nil end
    db.global = db.global or {}
    db.global.blizzardFCT = db.global.blizzardFCT or {}
    return db.global.blizzardFCT
end

local function snapshotBlizzardFCTCVarsOnce()
    local st = getFCTStateTable()
    if not st then return end

    -- Only snapshot once per "suppression lifecycle" so we restore the user's original state.
    if type(st.backup) == "table" and st.hasBackup == true then
        return
    end

    local backup = {}
    for _, cvar in ipairs(BLIZZARD_FCT_CVARS) do
        backup[cvar] = tryGetCVar(cvar)
    end
    for _, cvar in ipairs(BLIZZARD_WORLDTEXT_CVARS) do
        backup[cvar] = tryGetCVar(cvar)
    end

    st.backup = backup
    st.hasBackup = true
    st.suppressedByZSBT = true
    st.promptShown = st.promptShown or false
end

local function restoreBlizzardFCTFromBackup()
    local st = getFCTStateTable()
    local backup = st and st.backup
    if type(backup) ~= "table" then
        return false
    end

    for cvar, val in pairs(backup) do
        if val ~= nil then
            trySetCVar(cvar, val)
        end
    end

    st.suppressedByZSBT = false
    return true
end

-- Runtime (non-persisted) capture of live Blizzard combat-text plumbing.
-- st.backup must survive sessions so restores can put the user's CVars
-- back, but frame registrations and function references are per-session
-- state — functions don't survive SavedVariables at all, so a persisted
-- snapshot loads as an empty table and silently disables suppression at
-- every login. Keep these out of db.global.
local fctRuntime = {
	frames = nil,        -- {[frameName] = {events = {[evt] = true}}}
	addFns = nil,        -- {[fnName] = fn}
	eraGlobals = nil,    -- {[globalName] = capturedValue}
}

-- Events Blizzard's CombatText frame may hold. Era registers the whole
-- set through SHOW_COMBAT_TEXT; retail goes through CombatTextUtil's
-- per-event registration. We snapshot exactly what is registered so a
-- restore puts back precisely what we took down.
local BLIZZARD_COMBATTEXT_FRAME_EVENTS = {
	"COMBAT_TEXT_UPDATE", "UNIT_HEALTH", "UNIT_MANA", "UNIT_POWER_UPDATE",
	"PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED",
	"PLAYER_COMBO_POINTS", "RUNE_POWER_UPDATE",
	"CURRENCY_DISPLAY_UPDATE", "UNIT_ENTERED_VEHICLE", "UNIT_EXITING_VEHICLE",
}

-- The client's own re-read of FCT state: era refreshes SHOW_COMBAT_TEXT
-- registration and per-type show flags here; retail refreshes show
-- flags and the watched unit. Harmless where it doesn't exist, and
-- required for our SetCVar writes to take effect without a reload.
local function refreshBlizzardCombatText()
	if type(CombatText_UpdateDisplayedMessages) == "function" then
		untaintedCall(CombatText_UpdateDisplayedMessages)
	end
end

-- Era-style clients drive CombatText display off COMBAT_TEXT_SHOW_*
-- globals (and the SHOW_COMBAT_TEXT master) rather than reading CVars
-- live — and addon SetCVar writes don't reliably re-sync them, which is
-- why re-hiding mid-session left stale show flags until a reload.
-- Write them directly, capturing originals once for exact restore.
local function setEraGlobal(name, value)
	if type(_G[name]) ~= "string" then return end
	fctRuntime.eraGlobals = fctRuntime.eraGlobals or {}
	if fctRuntime.eraGlobals[name] == nil then
		fctRuntime.eraGlobals[name] = _G[name]
	end
	_G[name] = value
end

local function restoreEraGlobals(names)
	local g = fctRuntime.eraGlobals
	if type(g) ~= "table" then return end
	for name, val in pairs(g) do
		if names == nil or names[name] then
			if type(_G[name]) == "string" then _G[name] = val end
			g[name] = nil
		end
	end
	if next(g) == nil then fctRuntime.eraGlobals = nil end
end

local function setEraGlobalSet(names, hide)
	if type(names) ~= "table" then return end
	if hide then
		for _, name in ipairs(names) do setEraGlobal(name, "0") end
	else
		local set = {}
		for _, name in ipairs(names) do set[name] = true end
		restoreEraGlobals(set)
	end
end

-- Per-category era globals, mapped to our hide toggles. Heal/outgoing/pet
-- types have no era global (heals are always-on, outgoing isn't routed
-- through the self CombatText frame) — those are covered by frame
-- unregistration and the AddMessage nulls instead.
local ERA_GLOBAL_INCOMING_DAMAGE = { "COMBAT_TEXT_SHOW_DODGE_PARRY_MISS", "COMBAT_TEXT_SHOW_RESISTANCES" }
local ERA_GLOBAL_REACTIVES = { "COMBAT_TEXT_SHOW_REACTIVES", "COMBAT_TEXT_SHOW_COMBO_POINTS", "COMBAT_TEXT_SHOW_AURAS", "COMBAT_TEXT_SHOW_AURA_FADE" }
local ERA_GLOBAL_XP_REP_HONOR = { "COMBAT_TEXT_SHOW_REPUTATION", "COMBAT_TEXT_SHOW_HONOR_GAINED", "COMBAT_TEXT_SHOW_XP_GAIN" }
local ERA_GLOBAL_RESOURCE_GAINS = { "COMBAT_TEXT_SHOW_MANA", "COMBAT_TEXT_SHOW_ENERGIZE", "COMBAT_TEXT_SHOW_PERIODIC_ENERGIZE", "COMBAT_TEXT_SHOW_LOW_HEALTH_MANA" }

local function clearBlizzardFCTBackup()
    local st = getFCTStateTable()
    if not st then return end
    st.backup = nil
    st.hasBackup = false
    st.suppressedByZSBT = false
    st.combatText = nil
    st.ctAddFns = nil
    st.worldTextMinimized = false
    st.suppressed = nil
    fctRuntime.frames = nil
    fctRuntime.addFns = nil
    fctRuntime.eraGlobals = nil
end

local function snapshotCombatTextFramesOnce()
    if type(fctRuntime.frames) == "table" then return end

    local frames = {}
    for _, name in ipairs({ "CombatText", "CombatText2" }) do
        local f = _G[name]
        if f and type(f.IsEventRegistered) == "function" then
            local reg = {}
            for _, evt in ipairs(BLIZZARD_COMBATTEXT_FRAME_EVENTS) do
                if f:IsEventRegistered(evt) == true then
                    reg[evt] = true
                end
            end
            frames[name] = {
                events = reg,
                wasShown = type(f.IsShown) == "function" and f:IsShown() == true or nil,
            }
        end
    end
    fctRuntime.frames = frames
end

local function snapshotCombatTextAddFnsOnce()
    if type(fctRuntime.addFns) == "table" then return end

    local fns = {}
    for _, name in ipairs({
        "CombatText_AddMessage",
        "CombatText_AddMessage_v2",
        "CombatText_AddMessage2",
        "CombatText_AddMessage2_v2",
    }) do
        if type(_G[name]) == "function" then
            fns[name] = _G[name]
        end
    end
    fctRuntime.addFns = fns
end

local function suppressCombatTextAddFns()
    local fns = fctRuntime.addFns
    if type(fns) ~= "table" then return end

    for name, fn in pairs(fns) do
        if type(fn) == "function" and type(name) == "string" then
            _G[name] = function() end
        end
    end
end

local function restoreCombatTextAddFns()
    local fns = fctRuntime.addFns
    if type(fns) ~= "table" then return end

    for name, fn in pairs(fns) do
        if type(fn) == "function" and type(name) == "string" then
            _G[name] = fn
        end
    end
    fctRuntime.addFns = nil
end

-- Registers/unregisters a Blizzard CombatText frame's events through
-- Blizzard's own Lua wrapper (CombatTextUtil.UpdateEventRegistration),
-- invoked elevated. Calling frame:RegisterEvent/UnregisterEvent directly
-- is NOT safe on secret-value clients: the C++ call attributes the
-- registration to the calling addon regardless of securecall, and a
-- registration recorded under ZSBT's taint makes every subsequent
-- dispatch of that event run the frame's OnEvent under our taint —
-- CombatText:AddMessage then errors on secret fontstring compares.
-- Inside the elevated Blizzard helper the same C++ calls attribute to
-- that secure context instead, keeping the registrations clean.
local function updateCombatTextRegistration(f, register)
	if type(CombatTextUtil) == "table"
		and type(CombatTextUtil.UpdateEventRegistration) == "function"
		and f and type(f.RegisterEvent) == "function" then
		untaintedCall(CombatTextUtil.UpdateEventRegistration, f, register and true or false)
		return true
	end
	return false
end

local function suppressCombatTextFrames()
    local frames = fctRuntime.frames
    if type(frames) ~= "table" then return end

    for name, info in pairs(frames) do
        local f = _G[name]
        if f and info and type(info.events) == "table" then
            if not updateCombatTextRegistration(f, false)
                and type(f.UnregisterEvent) == "function" then
                for evt in pairs(info.events) do
                    untaintedCall(f.UnregisterEvent, f, evt)
                end
            end
        end
    end
end

local function restoreCombatTextFrames()
    local frames = fctRuntime.frames
    if type(frames) ~= "table" then return end

    for name, info in pairs(frames) do
        local f = _G[name]
        if f and info and type(info.events) == "table" and next(info.events) ~= nil then
            if not updateCombatTextRegistration(f, true)
                and type(f.RegisterEvent) == "function" then
                for evt in pairs(info.events) do
                    untaintedCall(f.RegisterEvent, f, evt)
                end
            end
        end
    end
end

-- Era-style clients gate the whole CombatText frame on the
-- SHOW_COMBAT_TEXT global; per-type display reads COMBAT_TEXT_SHOW_*
-- globals. Both refresh only through CombatText_UpdateDisplayedMessages,
-- so writes must hit the globals directly for live toggling.
local function suppressEraCombatTextGlobal()
	setEraGlobal("SHOW_COMBAT_TEXT", "0")
end

-- Zero the master gate AND every per-category era global. Era-style
-- clients gate the CombatText frame's OnEvent on these globals rather
-- than IsVisible, so frame-hiding alone does NOT cover the synchronous
-- Settings-callback CT_UPDATE flush a SetCVar write can fire under our
-- taint. Call before any cvar write block; intended per-category state
-- is re-armed afterwards via setEraGlobalSet/restoreEraGlobals.
local function suppressAllEraGlobals()
	suppressEraCombatTextGlobal()
	for _, names in ipairs({
		ERA_GLOBAL_INCOMING_DAMAGE, ERA_GLOBAL_REACTIVES,
		ERA_GLOBAL_XP_REP_HONOR, ERA_GLOBAL_RESOURCE_GAINS,
	}) do
		for _, name in ipairs(names) do setEraGlobal(name, "0") end
	end
end

-- The live kill switch on newer clients: CombatText's OnEvent bails on
-- "not self:IsVisible()", so Hide/Show toggles rendering instantly with
-- no reload and without touching the feed CVars. Show only restores
-- frames that were visible when we snapshotted them.
local function setCombatTextFramesHidden(hidden)
	local frames = fctRuntime.frames
	if type(frames) ~= "table" then return end
	for name, info in pairs(frames) do
		local f = _G[name]
		if f then
			if hidden and type(f.Hide) == "function" then
				untaintedCall(f.Hide, f)
			elseif not hidden and info and info.wasShown == true and type(f.Show) == "function" then
				untaintedCall(f.Show, f)
			end
		end
	end
end

local function suppressBlizzardFCTExceptOutgoing()
	snapshotBlizzardFCTCVarsOnce()
	snapshotCombatTextFramesOnce()
	snapshotCombatTextAddFnsOnce()
	-- Best-effort: suppress all known Blizzard FCT CVars, then re-enable only
	-- outgoing damage/healing ones. Do NOT touch CombatText frame routing here,
	-- since restoring routing can also re-enable incoming text.
	for _, cvar in ipairs(BLIZZARD_FCT_CVARS) do
		trySetCVar(cvar, "0")
	end
	for _, cvar in ipairs(BLIZZARD_FCT_OUTGOING_CVARS) do
		trySetCVar(cvar, "1")
	end

	-- Keep Blizzard CombatText (center-screen style) suppressed, otherwise some
	-- heal/self events can still render even when the floating combat text heal
	-- CVars are 0.
	suppressCombatTextFrames()
	suppressCombatTextAddFns()
end

local function suppressBlizzardFCTExceptIncoming()
	snapshotBlizzardFCTCVarsOnce()
	snapshotCombatTextFramesOnce()
	snapshotCombatTextAddFnsOnce()
	-- Best-effort: suppress all known Blizzard FCT CVars, then re-enable only
	-- "incoming" (healing/absorb) ones.
	for _, cvar in ipairs(BLIZZARD_FCT_CVARS) do
		trySetCVar(cvar, "0")
	end
	for _, cvar in ipairs(BLIZZARD_FCT_INCOMING_CVARS) do
		trySetCVar(cvar, "1")
	end
end

local function cvarsLookSuppressed()
    local v1 = tryGetCVar("enableFloatingCombatText")
    local dmg = tryGetCVar("floatingCombatTextCombatDamage")
    local heal = tryGetCVar("floatingCombatTextCombatHealing")
    local dmg2 = tryGetCVar("floatingCombatTextCombatDamage_v2")
    local heal2 = tryGetCVar("floatingCombatTextCombatHealing_v2")

    return (v1 == "0")
        or (dmg == "0")
        or (heal == "0")
        or (dmg2 == "0")
        or (heal2 == "0")
end

-- CombatText taint watch state (diagnostic). Capture machinery lives
-- further down; the table itself must predate the FCT functions that
-- flag it — see the watch block after cvarWatchFrame.
local fctWatch = {
	inFCTWrite = nil,        -- "apply"|"suppress"|"restore" during a write window
	lastApplyTrigger = nil,  -- event (or "direct") that ran the last apply
	lastApplyAt = 0,
	_pendingTrigger = nil,
	captures = {},
	_lastAlive = nil,
	_lastCapSig = nil,
	_lastCapAt = 0,
}
ZSBT._fctWatch = fctWatch

function Core:SuppressBlizzardFCT()
    snapshotBlizzardFCTCVarsOnce()
    snapshotCombatTextFramesOnce()
    snapshotCombatTextAddFnsOnce()
	fctWatch.inFCTWrite = "suppress"

	-- Hide BEFORE any cvar writes: writing enableFloatingCombatText runs
	-- Blizzard's Settings callback inside our tainted C++ dispatch — it
	-- re-registers the frame's events and (on the "1" write) flushes
	-- pending CT_UPDATE via UpdateDisplayedMessages → SetActiveUnit. A
	-- hidden frame's OnEvent early-returns before any secret compares, so
	-- tainted dispatches during the writes below are harmless.
	setCombatTextFramesHidden(true)
	-- Same coverage for the era gate: OnEvent checks SHOW_COMBAT_TEXT,
	-- not IsVisible — zero it before the writes, not after.
	suppressAllEraGlobals()

    for _, cvar in ipairs(BLIZZARD_FCT_CVARS) do
        trySetCVar(cvar, "0")
    end

    -- Additional fallback: some clients route XP/rep/honor through CombatText_AddMessage* paths
    -- even when COMBAT_TEXT_UPDATE isn't exposed. Null them out while suppression is active.
    suppressCombatTextAddFns()

	-- The master switches are feed gates on newer clients, not display
	-- gates — the blanket zero above kills our own COMBAT_TEXT_UPDATE
	-- feed. Put them back; hiding happens render-side.
	for _, cvar in ipairs({ "enableCombatText", "enableFloatingCombatText" }) do
		if tryGetCVar(cvar) == "0" then trySetCVar(cvar, "1") end
	end

    -- Unregister the frame's events through Blizzard's own Lua wrapper —
    -- also replaces the tainted registrations the cvar writes stamped.
    suppressCombatTextFrames()

	-- Client refresh (era globals already zeroed above), then re-suppress
	-- in case the refresh re-registered the frame (see ApplyBlizzardFCTCVars).
	refreshBlizzardCombatText()
	suppressCombatTextFrames()
	setCombatTextFramesHidden(true)

    -- Last-resort world text mitigation (same as the hideAll path in
    -- ApplyBlizzardFCTCVars); values restored via the FCT backup.
    for _, cvar in ipairs(BLIZZARD_WORLDTEXT_SCALE_CVARS) do
        trySetCVar(cvar, "1000")
    end
    for _, cvar in ipairs(BLIZZARD_WORLDTEXT_Y_CVARS) do
        trySetCVar(cvar, "0")
    end
    local st = getFCTStateTable()
    if st then st.worldTextMinimized = true end
	fctWatch.inFCTWrite = nil
end

-- Reset one CVar to the client's own default (GetCVarDefault), falling
-- back to a supplied value on clients that cannot report one.
local function setCVarDefaultOr(cvar, fallback)
	local v = nil
	if type(GetCVarDefault) == "function" then
		local ok, d = pcall(GetCVarDefault, cvar)
		if ok and type(d) == "string" and d ~= "" then v = d end
	end
	trySetCVar(cvar, v or fallback)
end

-- No-backup full revert: every CVar this addon touches goes back to the
-- client's reported default (or a sane fallback). Used for explicit
-- restores (panic button, /zsbt restorefct, uninstall preparation) when
-- the snapshot was lost — reinstalls, cleared SavedVariables, crashes.
local function revertFCTToDefaults()
	for _, cvar in ipairs(BLIZZARD_FCT_CVARS) do
		setCVarDefaultOr(cvar, "1")
	end
	for _, cvar in ipairs(BLIZZARD_WORLDTEXT_SCALE_CVARS) do
		setCVarDefaultOr(cvar, "1")
	end
	for _, cvar in ipairs(BLIZZARD_WORLDTEXT_Y_CVARS) do
		setCVarDefaultOr(cvar, "0.5")
	end
	-- UNIT_COMBAT gates we force on — defaults are 1 everywhere known.
	trySetCVar("CombatDamage", "1")
	trySetCVar("CombatHealing", "1")
end

function Core:RestoreBlizzardFCT(force)
    setXPGainChatFilter(false)

    -- Passive restores (config transitions, zone/regen re-apply) must not
    -- write CVars when ZSBT never suppressed: the user's own FCT settings
    -- are not ours to stomp. Explicit calls (panic button, slash command,
    -- restore prompt) pass force=true and always revert.
    local st = getFCTStateTable()
    if force ~= true and st
        and st.suppressedByZSBT ~= true and st.hasBackup ~= true then
        return false
    end
	fctWatch.inFCTWrite = "restore"

	-- Close the flush window for the cvar writes below: writing
	-- enableFloatingCombatText fires Blizzard's Settings callback inside
	-- our tainted dispatch (re-registers the frame's events tainted and
	-- flushes pending CT_UPDATE through SetActiveUnit). Hidden frames
	-- early-return in OnEvent before any secret compares.
	snapshotCombatTextFramesOnce()
	setCombatTextFramesHidden(true)
	-- Era clients gate OnEvent on SHOW_COMBAT_TEXT, not IsVisible —
	-- zero the globals for the write window; restoreEraGlobals below
	-- puts the originals back once the writes are done.
	suppressAllEraGlobals()

    if restoreBlizzardFCTFromBackup() then
		-- Order matters on secret-value clients: the refresh (and
		-- SetActiveUnit inside UpdateDisplayedMessages) can synchronously
		-- flush pending CT_UPDATE events — the frame must still be
		-- unregistered/unshown when that runs, or its OnEvent → AddMessage
		-- executes on our tainted stack and errors on secret compares.
		-- Re-registering goes through Blizzard's own Lua wrapper so the
		-- new registrations are stamped clean; showing comes last.
        restoreEraGlobals()
        refreshBlizzardCombatText()
        restoreCombatTextFrames()
        setCombatTextFramesHidden(false)
        restoreCombatTextAddFns()
        clearBlizzardFCTBackup()
		fctWatch.inFCTWrite = nil
        return true
    end

	-- Fallback: no snapshot exists — revert everything we touch to client
	-- defaults, including the WorldText scale/Y inflation used to hide XP.
	revertFCTToDefaults()

	-- Same flush ordering as the backup path above.
	restoreEraGlobals()
	refreshBlizzardCombatText()
	restoreCombatTextFrames()
	setCombatTextFramesHidden(false)
	restoreCombatTextAddFns()
	clearBlizzardFCTBackup()
	fctWatch.inFCTWrite = nil
	return true
end

function Core:EnsureBlizzardFCTEnabled()
    -- Deprecated: previously forced Blizzard FCT CVars on during lifecycle events.
    -- This was reported as re-enabling Options -> Combat -> Scrolling combat text settings.
    -- Keep as a no-op for backward compatibility.
end

function Core:MaybePromptRestoreBlizzardFCT()
    if not ZSBT.db or not ZSBT.db.profile or not ZSBT.db.profile.general then return end
    local g = ZSBT.db.profile.general
    -- No prompt while the user has suppression configured on: suppressed
    -- CVars are the expected state there, not leftovers to restore.
    if g.hideBlizzardFCT == true or g.suppressBlizzardFCT == true then return end

    local st = getFCTStateTable()
    if not st or st.promptShown == true then return end
    if type(StaticPopupDialogs) ~= "table" or type(StaticPopup_Show) ~= "function" then return end
    if type(st.backup) ~= "table" or st.hasBackup ~= true then return end
    if not cvarsLookSuppressed() then return end

    StaticPopupDialogs["ZSBT_RESTORE_BLIZZARD_FCT"] = {
        text = L["ZSBT detected Blizzard Floating Combat Text is currently disabled.\n\nRestore your previous Blizzard combat text settings?"],
        button1 = L["Restore"],
        button2 = L["Not Now"],
        timeout = 0,
        whileDead = true,
        hideOnEscape = true,
        OnAccept = function()
            Core:RestoreBlizzardFCT(true)
        end,
        OnCancel = function()
        end,
    }

    st.promptShown = true
    StaticPopup_Show("ZSBT_RESTORE_BLIZZARD_FCT")
end

function Core:ApplyBlizzardFCTCVars()
    if not ZSBT.db or not ZSBT.db.profile or not ZSBT.db.profile.general then return end
	if InCombatLockdown and InCombatLockdown() then
		self._pendingCVarApply = true
		return
	end

    local g = ZSBT.db.profile.general
    if not g.enabled then return end

	fctWatch.inFCTWrite = "apply"
	fctWatch.lastApplyTrigger = fctWatch._pendingTrigger or "direct"
	fctWatch._pendingTrigger = nil
	if GetTime then fctWatch.lastApplyAt = GetTime() end

	if ZSBT.db and ZSBT.db.profile and ZSBT.db.profile.outgoing and ZSBT.db.profile.outgoing.useBlizzardFCTInstead == true then
		ZSBT.db.profile.outgoing.useBlizzardFCTInstead = false
	end

	if g.hideBlizzardFCT == nil then
		local mode = g.blizzardFCTSuppressMode
		if mode == nil then
			mode = (g.suppressBlizzardFCT == true) and "all" or "none"
		end
		if mode == "none" then
			g.hideBlizzardFCT = false
		else
			g.hideBlizzardFCT = true
			g.hideBlizzardFCTOutgoing = (mode == "incoming") and false or true
			g.hideBlizzardFCTIncomingDamage = (mode == "outgoing") and false or true
			g.hideBlizzardFCTIncomingHealing = (mode == "outgoing") and false or true
			g.hideBlizzardFCTReactives = true
			g.hideBlizzardFCTXPRepHonor = true
			g.hideBlizzardFCTResourceGains = true
			g.hideBlizzardFCTPet = true
		end
	end

	snapshotBlizzardFCTCVarsOnce()
	snapshotCombatTextFramesOnce()
	snapshotCombatTextAddFnsOnce()

	if g.hideBlizzardFCT == true then
		-- Drop BOTH display gates BEFORE the first cvar write this
		-- function makes: every FCT cvar write can fire a synchronous
		-- Settings callback inside our tainted C++ dispatch that
		-- re-registers the frame and flushes pending CT_UPDATE into
		-- OnEvent → AddMessage (secret compares → error). Retail gates
		-- OnEvent on IsVisible; era-style clients gate on
		-- SHOW_COMBAT_TEXT/COMBAT_TEXT_SHOW_* globals — both must be
		-- down first or the flush reaches the compare. Intended state
		-- is re-armed at the tail before the display refresh.
		setCombatTextFramesHidden(true)
		suppressAllEraGlobals()
	end

    -- CRITICAL: Always ensure CombatDamage/CombatHealing are ON.
    -- A previous build wrongly set these to 0, which kills UNIT_COMBAT events.
    trySetCVar("CombatDamage", "1")
    trySetCVar("CombatHealing", "1")

	if g.hideBlizzardFCT ~= true then
		setXPGainChatFilter(false)
		fctWatch.inFCTWrite = nil
		self:RestoreBlizzardFCT()
		return
	end

	local hideOutgoing = (g.hideBlizzardFCTOutgoing ~= false)
	local hideInDmg = (g.hideBlizzardFCTIncomingDamage ~= false)
	local hideInHeal = (g.hideBlizzardFCTIncomingHealing ~= false)
	local hideReact = (g.hideBlizzardFCTReactives ~= false)
	local hideXP = (g.hideBlizzardFCTXPRepHonor ~= false)
	local hideRes = (g.hideBlizzardFCTResourceGains ~= false)
	local hidePet = (g.hideBlizzardFCTPet ~= false)

	local hideAll = hideOutgoing and hideInDmg and hideInHeal and hideReact and hideXP and hideRes and hidePet
	local st = getFCTStateTable()
	-- The master switches are FEED gates, not display gates — on newer
	-- clients the engine only emits COMBAT_TEXT_UPDATE while
	-- enableFloatingCombatText is on, so zeroing them starves ZSBT's own
	-- incoming feed along with Blizzard's. Never write them: put back any
	-- zero we previously applied, then force the feed alive — hiding is
	-- done render-side (frame Hide + event unregistration), not by
	-- starving the bus.
	applyFCTCategory({ "enableCombatText", "enableFloatingCombatText" }, false, st)
	for _, cvar in ipairs({ "enableCombatText", "enableFloatingCombatText" }) do
		if tryGetCVar(cvar) == "0" then trySetCVar(cvar, "1") end
	end

	applyFCTCategory(BLIZZARD_FCT_OUTGOING_CVARS, hideOutgoing, st)
	applyFCTCategory(BLIZZARD_FCT_INCOMING_CVARS, hideInHeal, st)
	-- CVars outside every category group (CombatState, FloatMode,
	-- FriendlyHealers): a full suppress must take them down like the rest,
	-- and a partial config should put back what a previous suppress
	-- zeroed — otherwise they stay stuck at 0 until a full restore.
	if not self._fctGroupedSet then
		local grouped = { enableCombatText = true, enableFloatingCombatText = true }
		for _, grp in ipairs({
			BLIZZARD_FCT_OUTGOING_CVARS, BLIZZARD_FCT_INCOMING_CVARS,
			BLIZZARD_FCT_INCOMING_DAMAGE_CVARS, BLIZZARD_FCT_REACTIVES_CVARS,
			BLIZZARD_FCT_XP_REP_HONOR_CVARS, BLIZZARD_FCT_RESOURCE_GAINS_CVARS,
			BLIZZARD_FCT_PET_CVARS,
		}) do
			for _, c in ipairs(grp) do grouped[c] = true end
		end
		self._fctGroupedSet = grouped
	end
	local orphanSt = st
	for _, cvar in ipairs(BLIZZARD_FCT_CVARS) do
		if not self._fctGroupedSet[cvar] then
			if hideAll then
				trySetCVar(cvar, "0")
			else
				local bval = orphanSt and orphanSt.backup and orphanSt.backup[cvar]
				if bval ~= nil then trySetCVar(cvar, bval) end
			end
		end
	end
	applyFCTCategory(BLIZZARD_FCT_INCOMING_DAMAGE_CVARS, hideInDmg, st)
	applyFCTCategory(BLIZZARD_FCT_REACTIVES_CVARS, hideReact, st)
	applyFCTCategory(BLIZZARD_FCT_XP_REP_HONOR_CVARS, hideXP, st)
	applyFCTCategory(BLIZZARD_FCT_RESOURCE_GAINS_CVARS, hideRes, st)
	applyFCTCategory(BLIZZARD_FCT_PET_CVARS, hidePet, st)

	-- Chat-event filter for XP gain: suppresses the chat line and, on clients
	-- where the floating XP popup is spawned by that display path, the popup
	-- too. ZSBT's own XP notification still fires (filters don't block events).
	setXPGainChatFilter(hideXP == true)

	local framesSuppressed = false
	if hideAll then
		suppressCombatTextFrames()
		suppressCombatTextAddFns()
		framesSuppressed = true
	else
		-- WoW 12.x can still render incoming/self damage/heals via CombatText paths
		-- even when the floating combat text CVars are 0. If the user is allowing
		-- Blizzard outgoing but hiding incoming/reactives, keep CombatText suppressed
		-- to avoid "leaking" Blizzard incoming numbers.
		local allowOutgoing = (hideOutgoing == false)
		local hideAnyIncomingLike = (hideInDmg == true) or (hideInHeal == true) or (hideReact == true)
		if allowOutgoing and hideAnyIncomingLike then
			suppressCombatTextFrames()
			suppressCombatTextAddFns()
			framesSuppressed = true
		end
	end

	-- Era-style clients drive CombatText display off SHOW_COMBAT_TEXT and
	-- per-type COMBAT_TEXT_SHOW_* globals that addon SetCVar writes do not
	-- re-sync — without this, re-hiding mid-session left the frame
	-- registered with stale show flags until a reload. The globals were
	-- all zeroed up front so the cvar-write window was flush-safe; now
	-- re-arm the intended state — hidden categories stay "0", shown ones
	-- restore their originals, and partial hides re-arm the master —
	-- then refresh through the client's own display update.
	if hideAll then
		suppressEraCombatTextGlobal()
	else
		restoreEraGlobals({ SHOW_COMBAT_TEXT = true })
	end
	setEraGlobalSet(ERA_GLOBAL_INCOMING_DAMAGE, hideInDmg)
	setEraGlobalSet(ERA_GLOBAL_REACTIVES, hideReact)
	setEraGlobalSet(ERA_GLOBAL_XP_REP_HONOR, hideXP)
	setEraGlobalSet(ERA_GLOBAL_RESOURCE_GAINS, hideRes)
	refreshBlizzardCombatText()
	if framesSuppressed then
		suppressCombatTextFrames()
		setCombatTextFramesHidden(true)
	else
		-- Restore AFTER the refresh: UpdateDisplayedMessages can flush
		-- pending CT_UPDATE synchronously — the frame must stay
		-- unregistered/unshown until that runs (see RestoreBlizzardFCT).
		-- Re-register via Blizzard's own Lua wrapper (clean registrations),
		-- then show — no window where a visible frame holds a tainted
		-- registration.
		restoreCombatTextFrames()
		setCombatTextFramesHidden(false)
		restoreCombatTextAddFns()
	end

	-- World text mitigation: only when every text category is hidden do we
	-- inflate world text off-screen, since it affects ALL floating text
	-- (including kinds ZSBT doesn't cover). Values chosen to match
	-- MidnightXP's approach.
	if hideAll then
		for _, cvar in ipairs(BLIZZARD_WORLDTEXT_SCALE_CVARS) do
			trySetCVar(cvar, "1000")
		end
		for _, cvar in ipairs(BLIZZARD_WORLDTEXT_Y_CVARS) do
			trySetCVar(cvar, "0")
		end
		if st then st.worldTextMinimized = true end
	elseif st and st.worldTextMinimized == true then
		for _, cvar in ipairs(BLIZZARD_WORLDTEXT_CVARS) do
			local backup = st.backup and st.backup[cvar]
			if backup ~= nil then
				trySetCVar(cvar, backup)
			end
		end
		st.worldTextMinimized = false
	end

	fctWatch.inFCTWrite = nil

    -- Option C: if ZSBT previously suppressed and the CVars still look off,
    -- prompt to restore the user's previous values.
    self:MaybePromptRestoreBlizzardFCT()
end

------------------------------------------------------------------------
-- CVar re-application on combat state changes
------------------------------------------------------------------------
-- Blizzard may reset text rendering CVars during zone transitions or
-- combat log filter changes. Re-apply our settings on key lifecycle
-- events to ensure text stays visible.
local cvarWatchFrame = (ZSBT.Perf and ZSBT.Perf.frame or CreateFrame)("CVAR")
cvarWatchFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
cvarWatchFrame:RegisterEvent("ZONE_CHANGED_NEW_AREA")
cvarWatchFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
cvarWatchFrame:SetScript("OnEvent", function(_, event)
    if Core._enabled then
		fctWatch._pendingTrigger = event
		Core:UpdateInstanceState(true)
		if Core._pendingCVarApply == true then
			Core._pendingCVarApply = false
			Core:ApplyBlizzardFCTCVars()
		else
			Core:ApplyBlizzardFCTCVars()
		end
    end
end)

------------------------------------------------------------------------
-- CombatText taint watch (diagnostic)
------------------------------------------------------------------------
-- Captures context when Blizzard's CombatText path misbehaves while our
-- suppression is armed: the lowestMessage secret-compare error (via
-- LUA_ERROR and/or a chained error handler — whichever the client
-- delivers), the frame resurrecting while it should be dead, and an
-- apply that fails to leave the frame unregistered. Edge-triggered and
-- deduped — idle cost is one event check plus a 3s two-call poll.
-- /zsbt ctwatch dumps the capture ring.
------------------------------------------------------------------------
local FCT_WATCH_CAP = 12

local function fctGateSnapshot(reason)
	local snap = { at = (time and time()) or 0, reason = reason }
	snap.inWrite = fctWatch.inFCTWrite
	snap.lastTrigger = fctWatch.lastApplyTrigger
	if fctWatch.lastApplyAt > 0 and GetTime then
		snap.applyAge = GetTime() - fctWatch.lastApplyAt
	end
	local g = ZSBT.db and ZSBT.db.profile and ZSBT.db.profile.general
	snap.hideFCT = g and g.hideBlizzardFCT
	local f = _G.CombatText
	if f then
		local okV, v = pcall(f.IsVisible, f)
		local okR, r = pcall(f.IsEventRegistered, f, "COMBAT_TEXT_UPDATE")
		snap.visible = okV and v or "?"
		snap.regCT = okR and r or "?"
	else
		snap.visible, snap.regCT = "noframe", "noframe"
	end
	snap.showCT = _G.SHOW_COMBAT_TEXT
	snap.enableFCT = tryGetCVar("enableFloatingCombatText")
	snap.combatDmg = tryGetCVar("CombatDamage")
	return snap
end

local function fctWatchCapture(reason, detail)
	local now = GetTime and GetTime() or 0
	local sig = reason .. "|" .. tostring(detail or ""):sub(1, 60)
	if sig == fctWatch._lastCapSig and (now - fctWatch._lastCapAt) < 30 then
		local last = fctWatch.captures[#fctWatch.captures]
		if last then last.count = (last.count or 1) + 1 end
		return
	end
	fctWatch._lastCapSig, fctWatch._lastCapAt = sig, now
	local snap = fctGateSnapshot(reason)
	snap.detail = detail
	snap.count = 1
	local cap = fctWatch.captures
	cap[#cap + 1] = snap
	while #cap > FCT_WATCH_CAP do table.remove(cap, 1) end
	if Addon and Addon.Print then
		Addon:Print(("|cFFFFAA00FCTWATCH %s|r write=%s vis=%s regCT=%s SHOW_CT=%s trig=%s ago=%s%s"):format(
			reason,
			tostring(snap.inWrite), tostring(snap.visible), tostring(snap.regCT),
			tostring(snap.showCT), tostring(snap.lastTrigger),
			snap.applyAge and ("%.1fs"):format(snap.applyAge) or "?",
			detail and (" | " .. tostring(detail):gsub("\n.*", "")) or ""))
	end
end

-- The error itself: LUA_ERROR where the client fires it, plus a chained
-- error handler as fallback (same signature dedupe collapses doubles).
local function fctWatchCheckError(msg)
	if type(msg) ~= "string" then return end
	local safe = (ZSBT.IsSafeString and ZSBT.IsSafeString(msg)) and msg or nil
	if not safe then return end
	if safe:find("lowestMessage")
		or (safe:find("CombatText") and (safe:find("secret") or safe:find("tainted"))) then
		fctWatchCapture("lua_error", safe:gsub("\n.*", ""):sub(1, 200))
	end
end
local fctErrFrame = (ZSBT.Perf and ZSBT.Perf.frame or CreateFrame)("FCTW")
if fctErrFrame then
	pcall(fctErrFrame.RegisterEvent, fctErrFrame, "LUA_ERROR")
	fctErrFrame:SetScript("OnEvent", function(_, _, msg)
		fctWatchCheckError(msg)
	end)
end
if type(geterrorhandler) == "function" and type(seterrorhandler) == "function" then
	local prev = geterrorhandler()
	if type(prev) == "function" and prev ~= fctWatchCheckError then
		seterrorhandler(function(msg)
			fctWatchCheckError(msg)
			return prev(msg)
		end)
	end
end

-- Resurrection watch: while suppression is armed, the frame must stay
-- dead. A 3s edge-check catches Blizzard (or another addon) bringing it
-- back outside our write windows — the state that makes tainted
-- dispatches possible at all.
if C_Timer and C_Timer.NewTicker then
	C_Timer.NewTicker(3, function()
		local g = ZSBT.db and ZSBT.db.profile and ZSBT.db.profile.general
		if not (g and g.hideBlizzardFCT == true) then
			fctWatch._lastAlive = nil
			return
		end
		if fctWatch.inFCTWrite then return end
		local f = _G.CombatText
		if not f then return end
		local okR, reg = pcall(f.IsEventRegistered, f, "COMBAT_TEXT_UPDATE")
		local okV, vis = pcall(f.IsVisible, f)
		local alive = (okR and reg == true) or (okV and vis == true)
		if alive and fctWatch._lastAlive ~= true then
			fctWatchCapture("frame_resurrected",
				("reg=%s vis=%s while hidden"):format(tostring(reg), tostring(vis)))
		end
		fctWatch._lastAlive = alive == true
	end)
end

function Core:FCTWatchCommand(arg, printFn)
	local p = printFn or (Addon and Addon.Print and function(s) Addon:Print(s) end) or print
	arg = (type(arg) == "string" and arg:lower():match("^%s*(.-)%s*$")) or ""
	if arg == "clear" then
		fctWatch.captures = {}
		p("FCT watch: captures cleared.")
		return
	end
	local snap = fctGateSnapshot("status")
	p(("FCT watch: hideFCT=%s vis=%s regCT=%s SHOW_CT=%s enableFCT=%s CombatDamage=%s write=%s"):format(
		tostring(snap.hideFCT), tostring(snap.visible), tostring(snap.regCT),
		tostring(snap.showCT), tostring(snap.enableFCT), tostring(snap.combatDmg),
		tostring(snap.inWrite)))
	local cap = fctWatch.captures
	if #cap == 0 then
		p("FCT watch: no captures. /zsbt ctwatch clear to reset.")
		return
	end
	for i, c in ipairs(cap) do
		local ts = c.at and c.at > 0 and date("%H:%M:%S", c.at) or "?"
		p(("%d) [%s] %s x%d write=%s vis=%s regCT=%s SHOW_CT=%s trig=%s ago=%s"):format(
			i, ts, c.reason, c.count or 1,
			tostring(c.inWrite), tostring(c.visible), tostring(c.regCT),
			tostring(c.showCT), tostring(c.lastTrigger),
			c.applyAge and ("%.1fs"):format(c.applyAge) or "?"))
		if c.detail then p("    " .. tostring(c.detail):sub(1, 220)) end
	end
	p("/zsbt ctwatch clear — wipe captures")
end

function Core:Init()
    if self._initialized then return end
    self._initialized = true

    	if Addon and Addon.Dbg then
		Addon:Dbg("core", 3, "Core:Init()")
	elseif Addon and Addon.DebugPrint then
		Addon:DebugPrint(1, "Core:Init()")
	end

	if self.InitLibSinkOutput then
		self:InitLibSinkOutput()
	end

    if self.IncomingProbe and self.IncomingProbe.Init then
        self.IncomingProbe:Init()
    end
end

function Core:InitLibSinkOutput()
	if self._libSinkInitialized == true then return end
	self._libSinkInitialized = true

	local function getLibSink()
		local t = type(LibStub)
		if t ~= "function" and t ~= "table" then return nil end
		return LibStub("LibSink-2.0", true)
	end

	local function getScrollAreasList()
		local names = {}
		local prof = ZSBT.db and ZSBT.db.profile
		local areas = prof and prof.scrollAreas
		if type(areas) ~= "table" then
			return names
		end
		for areaName in pairs(areas) do
			if type(areaName) == "string" and areaName ~= "" then
				names[#names + 1] = areaName
			end
		end
		table.sort(names)
		return names
	end

	local function resolveAreaForExternal(addonObj, libSink)
		local override = nil
		if addonObj then
			local st = nil
			if libSink and libSink.storageForAddon then
				st = libSink.storageForAddon[addonObj]
			end
			if type(st) ~= "table" then
				local candidates = {
					addonObj.sink_opts,
					addonObj.sinkOpts,
					addonObj.db and addonObj.db.profile and addonObj.db.profile.sink_opts,
					addonObj.db and addonObj.db.profile and addonObj.db.profile.sinkOpts,
					addonObj.db and addonObj.db.sink_opts,
					addonObj.db and addonObj.db.sinkOpts,
					addonObj.db and addonObj.db.profile,
					addonObj.db,
					addonObj.profile,
				}
				for i = 1, #candidates do
					local c = candidates[i]
					if type(c) == "table" and type(c.sink20ScrollArea) ~= "nil" then
						st = c
						break
					end
				end
			end
			override = st and st.sink20ScrollArea
		end
		if type(override) ~= "string" or override == "" then
			if self.GetNotificationScrollArea then
				override = self:GetNotificationScrollArea("externalAddons")
			end
		end
		if type(override) ~= "string" or override == "" then
			override = "Notifications"
		end
		local prof = ZSBT.db and ZSBT.db.profile
		if prof and prof.scrollAreas and prof.scrollAreas[override] == nil then
			override = "Notifications"
		end
		return override
	end

	local function applyNotificationStyle(category, baseColor)
		local meta = { kind = "notification", category = category }
		local finalColor = baseColor
		local conf = (type(category) == "string" and category ~= "") and (self.GetNotificationPerTypeConfig and self:GetNotificationPerTypeConfig(category)) or nil
		if conf then
			local style = conf.style
			if type(style) == "table" then
				if type(style.color) == "table" and type(style.color.r) == "number" then
					finalColor = style.color
				end
				if style.fontOverride == true then
					meta.spellFontOverride = true
					meta.spellFontFace = (type(style.fontFace) == "string" and style.fontFace ~= "") and style.fontFace or nil
					meta.spellFontOutline = (type(style.fontOutline) == "string" and style.fontOutline ~= "") and style.fontOutline or nil
					meta.spellFontSize = tonumber(style.fontSize)
				end
			end
		end
		return finalColor, meta
	end

	local function registerIfAvailable()
		local libSink = getLibSink()
		if not (libSink and libSink.RegisterSink) then
			return false
		end
		if self._zsbtLibSinkRegistered == true then
			return true
		end

		local function sinkHandler(addonObj, text, r, g, b, _, _, _, sticky, _, icon)
			if type(text) ~= "string" then
				text = tostring(text or "")
			end
			if type(icon) == "string" and icon ~= "" then
				text = "|T" .. icon .. L[":15:15:0:0:64:64:4:60:4:60|t "] .. text
			end
			local area = resolveAreaForExternal(addonObj, libSink)
			local color = { r = type(r) == "number" and r or 1, g = type(g) == "number" and g or 1, b = type(b) == "number" and b or 1 }
			local finalColor, meta = applyNotificationStyle("externalAddons", color)
			if sticky == true then
				meta.sticky = true
			end
			if ZSBT.DisplayText then
				ZSBT.DisplayText(area, text, finalColor, meta)
			elseif self.Display and self.Display.Emit then
				self.Display:Emit(area, text, finalColor, meta)
			end
		end

		local ok = pcall(function()
			libSink:RegisterSink(
				"ZSBT",
				"ZSBT",
				L["Route output to Zore's Scrolling Battle Text."],
				sinkHandler,
				getScrollAreasList,
				true
			)
		end)
		if ok then
			self._zsbtLibSinkRegistered = true
			local reg = LibStub and LibStub("AceConfigRegistry-3.0", true)
			if reg and reg.NotifyChange then
				pcall(reg.NotifyChange, reg, "ZSBT")
				pcall(reg.NotifyChange, reg, "KalielsTracker")
				pcall(reg.NotifyChange, reg, "SilverDragon")
			end

			pcall(function()
				local aceAddon = LibStub and LibStub("AceAddon-3.0", true)
				if not aceAddon then return end
				local sd = aceAddon:GetAddon("SilverDragon", true)
				if not sd then return end
				local announce = sd:GetModule("Announce", true)
				if not announce then return end
				if type(announce.GetSinkAce3OptionsDataTable) ~= "function" then return end
				local sinkConfig = announce:GetSinkAce3OptionsDataTable()
				if type(sinkConfig) ~= "table" or type(sinkConfig.args) ~= "table" then return end
				if sinkConfig.args.ZSBT ~= nil then return end
				sinkConfig.args.ZSBT = {
					type = "toggle",
					name = "ZSBT",
					desc = L["Route output through ZSBT."],
				}
			end)

			return true
		end
		return false
	end

	if registerIfAvailable() then
		return
	end

	if self._libSinkWatchFrame then
		return
	end
	self._libSinkWatchFrame = (ZSBT.Perf and ZSBT.Perf.frame or CreateFrame)("SINK")
	self._libSinkWatchFrame:RegisterEvent("ADDON_LOADED")
	self._libSinkWatchFrame:SetScript("OnEvent", function()
		if registerIfAvailable() then
			if self._libSinkWatchFrame then
				self._libSinkWatchFrame:UnregisterAllEvents()
				self._libSinkWatchFrame:SetScript("OnEvent", nil)
				self._libSinkWatchFrame = nil
			end
		end
	end)
end

function Core:Enable()
    if self._enabled then return end
    self:Init()
    self._enabled = true

    if Addon and Addon.Dbg then
		Addon:Dbg("core", 3, "Core:Enable()")
	elseif Addon and Addon.DebugPrint then
		Addon:DebugPrint(1, "Core:Enable()")
	end

    self:ApplyBlizzardFCTCVars()

    if self.Display and self.Display.Enable then self.Display:Enable() end
    if self.Triggers and self.Triggers.Enable then self.Triggers:Enable() end
    if self.Cooldowns and self.Cooldowns.Enable then self.Cooldowns:Enable() end
    if self.Combat and self.Combat.Enable then self.Combat:Enable() end
    self:InitNotifications()
    self:InitHealthWarnings()
    self:InitBuffTracking()
    self:InitKillAnnouncer()
    self:InitLevelUpNotifier()
    self:InitLootTracking()
    self:InitTradeSkillTracking()
	self:InitInterruptTracking()
    self:InitPowerTracking()
    self:InitComboPoints()
    self:InitProgressTracking()
end

function Core:Disable()
    if not self._enabled then return end
    self._enabled = false

    if Addon and Addon.Dbg then
		Addon:Dbg("core", 3, "Core:Disable()")
	elseif Addon and Addon.DebugPrint then
		Addon:DebugPrint(1, "Core:Disable()")
	end

    if self.Combat and self.Combat.Disable then self.Combat:Disable() end
    if self.Cooldowns and self.Cooldowns.Disable then self.Cooldowns:Disable() end
    if self.Triggers and self.Triggers.Disable then self.Triggers:Disable() end
    if self.Display and self.Display.Disable then self.Display:Disable() end

    -- Hand combat text back to Blizzard: undo the FCT suppression we applied
    -- (passive restore — only reverts if ZSBT actually suppressed, so a user
    -- who never had suppression on keeps their own FCT settings).
    self:RestoreBlizzardFCT()
end

function Core:SetEnabled(enabled)
    enabled = enabled == true
    if enabled then
        self:Enable()
    else
        self:Disable()
    end
    if ZSBT.Parser then
        if enabled then
            if ZSBT.Parser.CombatLog and ZSBT.Parser.CombatLog.Enable then ZSBT.Parser.CombatLog:Enable() end
            if ZSBT.Parser.Cooldowns and ZSBT.Parser.Cooldowns.Enable then ZSBT.Parser.Cooldowns:Enable() end
        else
            if ZSBT.Parser.Cooldowns and ZSBT.Parser.Cooldowns.Disable then ZSBT.Parser.Cooldowns:Disable() end
            if ZSBT.Parser.CombatLog and ZSBT.Parser.CombatLog.Disable then ZSBT.Parser.CombatLog:Disable() end
        end
    end
end

------------------------------------------------------------------------
-- Notification System
-- Emits text to the "Notifications" scroll area for combat events.
------------------------------------------------------------------------
function Core:InitNotifications()
    if self._notifFrame then return end
    self._notifFrame = (ZSBT.Perf and ZSBT.Perf.frame or CreateFrame)("NOTIF")
    self._notifFrame:RegisterEvent("PLAYER_REGEN_DISABLED")
    self._notifFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
    self._notifFrame:SetScript("OnEvent", function(_, event)
        if not Core:IsMasterEnabled() then return end
        if event == "PLAYER_REGEN_DISABLED" then
			Core:EmitNotificationTemplate("enterCombat", "%e", { e = "+Combat" }, {r = 1, g = 0.2, b = 0.2})
        elseif event == "PLAYER_REGEN_ENABLED" then
			local p = ZSBT.db and ZSBT.db.profile
			local per = p and p.notificationsPerType
			local ec = per and per.enterCombat
			local stopOnLeave = ec and ec.sound and ec.sound.stopOnLeaveCombat == true
			if stopOnLeave and self._enterCombatSoundHandle and StopSound then
				pcall(function() StopSound(self._enterCombatSoundHandle) end)
			end
			self._enterCombatSoundHandle = nil
			Core:EmitNotificationTemplate("leaveCombat", "%e", { e = "-Combat" }, {r = 0.2, g = 1, b = 0.2})
        end
    end)
end

------------------------------------------------------------------------
-- Trade Skill Notifications
-- Skill ups and learned recipes/spells routed via Notifications.
------------------------------------------------------------------------
function Core:InitTradeSkillTracking()
	if self._tradeSkillFrame then return end

	local function getTemplate(key, fallback)
		local p = ZSBT.db and ZSBT.db.profile
		local t = p and p.notificationsTemplates
		local v = t and t[key]
		if type(v) ~= "string" or v == "" then
			return fallback
		end
		return v
	end

	local function getMoneyFormat(key, fallback)
		local p = ZSBT.db and ZSBT.db.profile
		local t = p and p.notificationsMoneyFormat
		local v = t and t[key]
		if type(v) ~= "string" or v == "" then
			return fallback
		end
		return v
	end

	local function applyTemplate(tpl, ctx)
		if type(tpl) ~= "string" or tpl == "" then return nil end
		ctx = ctx or {}
		local out = tpl
		out = out:gsub("%%e", tostring(ctx.e or ""))
		out = out:gsub("%%a", tostring(ctx.a or ""))
		out = out:gsub("%%t", tostring(ctx.t or ""))
		return out
	end

	local function convertGlobalStringToPattern(gs)
		if type(gs) ~= "string" or gs == "" then return nil end
		local pat = gs
		pat = pat:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1")
		pat = pat:gsub("%%%%%d%$d", "(%%d+)")
		pat = pat:gsub("%%%%d", "(%%d+)")
		pat = pat:gsub("%%%%%d%$s", "(.+)")
		pat = pat:gsub("%%%%s", "(.+)")
		return "^" .. pat .. "$"
	end

	local skillUpPat = convertGlobalStringToPattern(_G.SKILL_RANK_UP)
	local learnRecipePat = convertGlobalStringToPattern(_G.ERR_LEARN_RECIPE_S)
	local learnSpellPat = convertGlobalStringToPattern(_G.ERR_LEARN_SPELL_S)

	self._tradeSkillFrame = (ZSBT.Perf and ZSBT.Perf.frame or CreateFrame)("TRADE")
	self._tradeSkillFrame:RegisterEvent("CHAT_MSG_SKILL")
	self._tradeSkillFrame:RegisterEvent("CHAT_MSG_SYSTEM")
	self._tradeSkillFrame:SetScript("OnEvent", function(_, event, msg)
		if not Core:IsMasterEnabled() then return end
		if not msg or type(msg) ~= "string" then return end
		if not ZSBT.IsSafeString(msg) then return end

		if event == "CHAT_MSG_SKILL" then
			-- Example (localized): "%s increased to %d."
			local skillName, newRank = nil, nil
			if skillUpPat then
				skillName, newRank = msg:match(skillUpPat)
			end
			if not skillName or not newRank then
				return
			end
			local newLevel = tonumber(newRank)
			if not newLevel then return end
			local tpl = getTemplate("tradeskillUps", "%e +%a (%t)")
			local out = applyTemplate(tpl, { e = skillName, a = 1, t = newLevel })
			if out and out ~= "" then
				Core:EmitNotification(out, { r = 0.2, g = 0.8, b = 1.0 }, "tradeskillUps")
			end
			return
		end

		if event == "CHAT_MSG_SYSTEM" then
			-- Learned recipe/spell messages (localized)
			local learned = nil
			if learnRecipePat then
				learned = msg:match(learnRecipePat)
			end
			if not learned and learnSpellPat then
				learned = msg:match(learnSpellPat)
			end
			if not learned or learned == "" then
				return
			end
			local tpl = getTemplate("tradeskillLearned", L["Learned: %e"])
			local out = applyTemplate(tpl, { e = learned })
			if out and out ~= "" then
				Core:EmitNotification(out, { r = 0.2, g = 0.8, b = 1.0 }, "tradeskillLearned")
			end
			return
		end
	end)
end

function Core:InitInterruptTracking()
	if self._interruptFrame then return end

	local INTERRUPT_SPELL_IDS = {
		-- Rogue / Shaman / Demon Hunter
		[1766] = true,  -- Kick
		[57994] = true, -- Wind Shear
		[183752] = true, -- Disrupt
		-- Death Knight / Hunter / Paladin (extra common interrupts)
		[47528] = true, -- Mind Freeze
		[187707] = true, -- Muzzle
		[31935] = true, -- Avenger's Shield
		-- Warrior / Paladin / Monk / Druid
		[6552] = true,  -- Pummel
		[96231] = true, -- Rebuke
		[116705] = true, -- Spear Hand Strike
		[106839] = true, -- Skull Bash
		-- Mage / Warlock / Priest / Hunter / Evoker
		[2139] = true,  -- Counterspell
		[19647] = true, -- Spell Lock
		[89766] = true, -- Axe Toss
		[347008] = true, -- Axe Toss (alt)
		[15487] = true, -- Silence
		[147362] = true, -- Counter Shot
		[351338] = true, -- Quell
		-- Blood Elf racial
		[28730] = true, -- Arcane Torrent
	}
	-- Warlock: Command Demon is a player-cast wrapper that triggers a pet ability.
	-- Resolve it to the actual pet spellId so interrupt/caststop detection works.
	-- Some clients report a different wrapper spellId (e.g. 119914).
	local COMMAND_DEMON_SPELL_IDS = {
		[119898] = true,
		[119914] = true,
	}
	local CASTSTOP_SPELL_IDS = {
		-- Warrior
		[107570] = true, -- Storm Bolt
		[46968] = true,  -- Shockwave
		[132168] = true, -- Shockwave (alt)
		[5246] = true,   -- Intimidating Shout
		-- Demon Hunter
		[179057] = true, -- Chaos Nova
		[205630] = true, -- Illidan's Grasp (talent)
		-- Death Knight
		[221562] = true, -- Asphyxiate
		[108194] = true, -- Asphyxiate (old/alt)
		[91800] = true,  -- Gnaw (pet stun)
		[47481] = true,  -- Gnaw (old/alt)
		-- Warlock
		[30283] = true,  -- Shadowfury
		[6789] = true,   -- Mortal Coil
		[6358] = true,   -- Seduction
		[5782] = true,   -- Fear
		[261589] = true, -- Seduction ( Succubus via Grimoire of Service )
		-- Shaman
		[192058] = true, -- Capacitor Totem
		[51514] = true,  -- Hex
		[118905] = true, -- Static Charge (Capacitor Totem via talent)
		-- Hunter
		[19577] = true,  -- Intimidation
		[186387] = true, -- Bursting Shot (talent)
		[213691] = true, -- Scatter Shot (talent)
		[187650] = true, -- Freezing Trap
		-- Paladin
		[853] = true,    -- Hammer of Justice
		[20066] = true,  -- Repentance
		-- Rogue
		[408] = true,    -- Kidney Shot
		[1833] = true,   -- Cheap Shot
		[6770] = true,   -- Sap
		[2094] = true,   -- Blind
		[1776] = true,   -- Gouge
		-- Monk
		[119381] = true, -- Leg Sweep
		[5211] = true,   -- Mighty Bash
		[115078] = true, -- Paralysis
		-- Druid
		[33786] = true,  -- Cyclone
		[339] = true,    -- Entangling Roots
		[5211] = true,   -- Mighty Bash (shared)
		-- Mage
		[118] = true,    -- Polymorph
		[82691] = true,  -- Ring of Frost
		[157981] = true, -- Blizzard (talent, slow but can break casts)
		-- Priest
		[8122] = true,   -- Psychic Scream
		[9484] = true,   -- Shackle Undead
		[605] = true,    -- Mind Control (can interrupt casts)
		-- Evoker
		[374348] = true, -- Land Slide
		[370565] = true, -- Terrorize (talent)
	}
	local function resolvePetStopperSpellId()
		if not (UnitExists and UnitExists("pet")) then return nil end
		if type(GetPetActionInfo) ~= "function" then return nil end
		if type(GetSpellInfo) ~= "function" then return nil end
		local maxSlots = _G.NUM_PET_ACTION_SLOTS
		if type(maxSlots) ~= "number" or maxSlots <= 0 then
			maxSlots = 12
		end
		local bestInterrupt = nil
		local bestCastStop = nil
		for i = 1, maxSlots do
			local ok, name, _, _, isToken = pcall(GetPetActionInfo, i)
			if ok and type(name) == "string" and name ~= "" then
				local actionName = name
				if isToken == true and type(_G[actionName]) == "string" then
					actionName = _G[actionName]
				end
				local sid = nil
				-- GetSpellInfo(spellName) returns (name, rank, icon, castTime, minRange, maxRange, spellId)
				local okSid, sidGot = pcall(_secSpellId7, actionName)
				if okSid then sid = sidGot end
				if type(sid) == "number" then
					if (not bestInterrupt) and INTERRUPT_SPELL_IDS[sid] then
						bestInterrupt = sid
					elseif (not bestCastStop) and CASTSTOP_SPELL_IDS[sid] then
						bestCastStop = sid
					end
				end
			end
		end
		return bestInterrupt or bestCastStop
	end
	local function resolveWarlockCommandDemonFallbackSpellId()
		if not UnitCreatureFamily then return nil end
		local okF, fam = pcall(UnitCreatureFamily, "pet")
		if not okF or type(fam) ~= "string" or fam == "" then return nil end
		local f = fam:lower()
		-- Felguard / Wrathguard -> Axe Toss
		if f:find("felguard", 1, true) or f:find("wrathguard", 1, true) then
			return 89766
		end
		-- Felhunter / Observer -> Spell Lock
		if f:find("felhunter", 1, true) or f:find("observer", 1, true) then
			return 19647
		end
		-- Succubus / Incubus -> Seduction (cast-stop)
		if f:find("succubus", 1, true) or f:find("incubus", 1, true) then
			return 6358
		end
		return nil
	end

	local function getTemplate(key, fallback)
		local p = ZSBT.db and ZSBT.db.profile
		local t = p and p.notificationsTemplates
		local v = t and t[key]
		if type(v) ~= "string" or v == "" then
			return fallback
		end
		return v
	end

	local function SafeDbgPrint(msg)
		if Addon and Addon.Dbg then
			Addon:Dbg("notifications", 5, msg)
			return
		end
		if not (ZSBT and ZSBT.Addon and ZSBT.Addon.Print) then return end
		if type(msg) ~= "string" then return end
		if ZSBT.IsSafeString and not ZSBT.IsSafeString(msg) then return end
		ZSBT.Addon:Print(msg)
	end

	local function safeStr(v)
		if type(v) ~= "string" then return tostring(v) end
		if ZSBT.IsSafeString and ZSBT.IsSafeString(v) then return v end
		return "<secret>"
	end

	local function coerceSafe(v)
		if type(v) ~= "string" then
			v = tostring(v or "")
		end
		if ZSBT.IsSafeString and not ZSBT.IsSafeString(v) then
			return "<secret>"
		end
		return v
	end

	local _spellLabelCache = {}
	local STOPPER_NAMES = {
		-- Interrupts
		[1766] = L["Kick"],
		[57994] = L["Wind Shear"],
		[183752] = L["Disrupt"],
		[47528] = L["Mind Freeze"],
		[187707] = L["Muzzle"],
		[31935] = L["Avenger's Shield"],
		[6552] = L["Pummel"],
		[96231] = L["Rebuke"],
		[116705] = L["Spear Hand Strike"],
		[106839] = L["Skull Bash"],
		[2139] = L["Counterspell"],
		[19647] = L["Spell Lock"],
		[89766] = L["Axe Toss"],
		[347008] = L["Axe Toss"],
		[15487] = L["Silence"],
		[147362] = L["Counter Shot"],
		[351338] = L["Quell"],
		[28730] = L["Arcane Torrent"],
		-- Cast-stops (stuns/CC)
		[107570] = L["Storm Bolt"],
		[46968] = L["Shockwave"],
		[132168] = L["Shockwave"],
		[5246] = L["Intimidating Shout"],
		[179057] = L["Chaos Nova"],
		[205630] = L["Illidan's Grasp"],
		[221562] = L["Asphyxiate"],
		[108194] = L["Asphyxiate"],
		[91800] = L["Gnaw"],
		[47481] = L["Gnaw"],
		[30283] = L["Shadowfury"],
		[6789] = L["Mortal Coil"],
		[6358] = L["Seduction"],
		[5782] = L["Fear"],
		[261589] = L["Seduction"],
		[192058] = L["Capacitor Totem"],
		[51514] = L["Hex"],
		[118905] = L["Static Charge"],
		[19577] = L["Intimidation"],
		[186387] = L["Bursting Shot"],
		[213691] = L["Scatter Shot"],
		[187650] = L["Freezing Trap"],
		[853] = L["Hammer of Justice"],
		[20066] = L["Repentance"],
		[408] = L["Kidney Shot"],
		[1833] = L["Cheap Shot"],
		[6770] = L["Sap"],
		[2094] = L["Blind"],
		[1776] = L["Gouge"],
		[119381] = L["Leg Sweep"],
		[5211] = L["Mighty Bash"],
		[115078] = L["Paralysis"],
		[33786] = L["Cyclone"],
		[339] = L["Entangling Roots"],
		[118] = L["Polymorph"],
		[82691] = L["Ring of Frost"],
		[157981] = L["Blizzard"],
		[8122] = L["Psychic Scream"],
		[9484] = L["Shackle Undead"],
		[605] = L["Mind Control"],
		[374348] = L["Land Slide"],
		[370565] = L["Terrorize"],
	}
	for id, nm in pairs(STOPPER_NAMES) do
		_spellLabelCache[id] = nm
	end

	local function safeSpellLabel(spellId)
		spellId = tonumber(spellId)
		if not spellId then return "" end
		local cached = _spellLabelCache[spellId]
		if type(cached) == "string" then
			return cached
		end
		local hardcoded = STOPPER_NAMES[spellId]
		if type(hardcoded) == "string" and hardcoded ~= "" then
			_spellLabelCache[spellId] = hardcoded
			return hardcoded
		end
		local name = nil
		local okN, nm = pcall(_secSpellName, spellId)
		if okN then name = nm end
		if type(name) == "string" and name ~= "" and (not ZSBT.IsSafeString or ZSBT.IsSafeString(name)) then
			_spellLabelCache[spellId] = name
			return name
		end
		local fallback = "SpellID:" .. tostring(spellId)
		_spellLabelCache[spellId] = fallback
		return fallback
	end

	local function applyTemplate(tpl, ctx)
		if type(tpl) ~= "string" or tpl == "" then return nil end
		ctx = ctx or {}
		local out = tpl
		local e = coerceSafe(ctx.e)
		local s = coerceSafe(ctx.s)
		local p = coerceSafe(ctx.p)
		local t = coerceSafe(ctx.t)
		out = out:gsub("%%e", e)
		out = out:gsub("%%s", s)
		out = out:gsub("%%p", p)
		out = out:gsub("%%t", t)
		return out
	end

	local function convertGlobalStringToPattern(gs)
		if type(gs) ~= "string" or gs == "" then return nil end
		local pat = gs
		pat = pat:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1")
		pat = pat:gsub("%%%%%d%$d", "(%%d+)")
		pat = pat:gsub("%%%%d", "(%%d+)")
		pat = pat:gsub("%%%%%d%$s", "(.+)")
		pat = pat:gsub("%%%%s", "(.+)")
		return "^" .. pat .. "$"
	end

	local interruptPat = nil
	if type(_G.ERR_SPELL_INTERRUPTED_S) == "string" then
		interruptPat = convertGlobalStringToPattern(_G.ERR_SPELL_INTERRUPTED_S)
	end

	self._interruptFrame = (ZSBT.Perf and ZSBT.Perf.frame or CreateFrame)("INT")
	pcall(function() self._interruptFrame:RegisterEvent("COMBAT_TEXT_UPDATE") end)
	pcall(function() self._interruptFrame:RegisterEvent("CHAT_MSG_COMBAT_LOG") end)
	pcall(function() self._interruptFrame:RegisterEvent("CHAT_MSG_COMBAT_MISC_INFO") end)
	pcall(function() self._interruptFrame:RegisterEvent("CHAT_MSG_SPELL_SELF_DAMAGE") end)
	pcall(function() self._interruptFrame:RegisterEvent("CHAT_MSG_SPELL_DAMAGES") end)
	pcall(function() self._interruptFrame:RegisterEvent("CHAT_MSG_SPELL_HOSTILEPLAYER_DAMAGE") end)
	pcall(function() self._interruptFrame:RegisterEvent("CHAT_MSG_SPELL_CREATURE_VS_SELF_DAMAGE") end)
	pcall(function() self._interruptFrame:RegisterEvent("CHAT_MSG_SPELL_CREATURE_VS_CREATURE_DAMAGE") end)
	pcall(function() self._interruptFrame:RegisterEvent("UNIT_SPELLCAST_SUCCEEDED") end)
	pcall(function() self._interruptFrame:RegisterEvent("UNIT_SPELLCAST_START") end)
	pcall(function() self._interruptFrame:RegisterEvent("UNIT_SPELLCAST_INTERRUPTED") end)
	pcall(function() self._interruptFrame:RegisterEvent("UNIT_SPELLCAST_STOP") end)
	pcall(function() self._interruptFrame:RegisterEvent("UNIT_SPELLCAST_FAILED") end)
	pcall(function() self._interruptFrame:RegisterEvent("UNIT_SPELLCAST_SUCCEEDED") end)

	self._interruptFrame:SetScript("OnEvent", function(_, event, msg, ...)
		if not Core:IsMasterEnabled() then return end
		local targetName, spellName = nil, nil
		local emitCategory = nil
		local templateKey = nil

		-- Cache last-seen cast spellId per unit so we can attribute stops even if
		-- UnitCastingInfo() returns nil by the time our own spell SUCCEEDED fires.
		if event == "UNIT_SPELLCAST_START" then
			local unit, castGuid, spellId = msg, ...
			if type(unit) == "string" then
				Core._unitLastCastSpellId = Core._unitLastCastSpellId or {}
				Core._unitLastCastAt = Core._unitLastCastAt or {}
				-- Always record that we saw a cast start, even if spellId is unavailable/secret.
				Core._unitLastCastAt[unit] = GetTime and GetTime() or 0
				if type(spellId) == "number" then
					Core._unitLastCastSpellId[unit] = spellId
				end

				-- Track expected cast end time for interrupt validation
				if unit == "target" or unit == "focus" or unit == "mouseover" or (unit:match("^nameplate")) then
					local startTime, endTime = nil, nil
					pcall(function()
						if UnitCastingInfo then
							startTime, endTime = select(4, UnitCastingInfo(unit))
						end
					end)
					local safeNum = (ZSBT and ZSBT.IsSafeNumber) or nil
					if startTime and endTime and (not safeNum or (safeNum(startTime) and safeNum(endTime))) then
						Core._pendingCasts = Core._pendingCasts or {}
						Core._pendingCasts[unit] = {
							spellId = spellId,
							startTime = startTime / 1000.0,
							endTime = endTime / 1000.0,
							castGuid = castGuid,
						}
						local dl = (Addon and Addon.GetDebugLevel and Addon:GetDebugLevel("notifications"))
							or (ZSBT.db and ZSBT.db.profile and ZSBT.db.profile.diagnostics and (ZSBT.db.profile.diagnostics.debugLevel or 0) or 0)
						if dl >= 5 then
							SafeDbgPrint("[Cast Start] unit=" .. tostring(unit) .. " spellId=" .. tostring(spellId) .. " endTime=" .. string.format("%.3f", endTime / 1000.0))
						end
					end
				end
			end
			return
		end

		-- Castbar-based interrupt inference: when YOU cast something and a watched unit
		-- immediately fires UNIT_SPELLCAST_INTERRUPTED, treat it as a successful interrupt.
		if event == "UNIT_SPELLCAST_SUCCEEDED" then
			local unit, _, spellId = msg, ...
			if (unit == "player" or unit == "pet") and type(spellId) == "number" then
				local dl = (Addon and Addon.GetDebugLevel and Addon:GetDebugLevel("notifications"))
					or (ZSBT.db and ZSBT.db.profile and ZSBT.db.profile.diagnostics and (ZSBT.db.profile.diagnostics.debugLevel or 0) or 0)
				if dl >= 5 and unit == "player" then
					SafeDbgPrint("[Stopper Player SUCCEEDED] spellId=" .. tostring(spellId) .. " label=" .. safeStr(safeSpellLabel(spellId)))
				end
				-- If the player cast Command Demon, resolve to the actual pet ability.
				if unit == "player" and COMMAND_DEMON_SPELL_IDS[spellId] then
					local resolved = resolvePetStopperSpellId()
					if dl >= 5 then
						SafeDbgPrint("[Stopper Command Demon] resolveStart")
						local maxSlots = _G.NUM_PET_ACTION_SLOTS
						if type(maxSlots) ~= "number" or maxSlots <= 0 then maxSlots = 12 end
						if UnitExists and UnitExists("pet") and type(GetPetActionInfo) == "function" then
							for i = 1, maxSlots do
								local okA, name, _, _, isToken = pcall(GetPetActionInfo, i)
								if okA and type(name) == "string" and name ~= "" then
									local actionName = name
									if isToken == true and type(_G[actionName]) == "string" then
										actionName = _G[actionName]
									end
									local sid = nil
									pcall(function() sid = select(7, GetSpellInfo(actionName)) end)
									SafeDbgPrint("[Stopper PetAction] slot=" .. tostring(i)
										.. " name=" .. safeStr(name)
										.. " actionName=" .. safeStr(actionName)
										.. " sid=" .. tostring(sid))
								end
							end
						end
					end
					if not resolved then
						resolved = resolveWarlockCommandDemonFallbackSpellId()
						if type(resolved) == "number" then
							SafeDbgPrint("[Stopper Command Demon] fallbackResolvedSpellId=" .. tostring(resolved))
						end
					end
					if type(resolved) == "number" then
						spellId = resolved
						if dl >= 5 then
							SafeDbgPrint("[Stopper Command Demon] resolvedSpellId=" .. tostring(spellId) .. " label=" .. safeStr(safeSpellLabel(spellId)))
						end
					end
				end
				Core._lastStopperSpellId = spellId
				if dl >= 5 and unit == "pet" then
					SafeDbgPrint("[Stopper Pet SUCCEEDED] spellId=" .. tostring(spellId) .. " label=" .. safeStr(safeSpellLabel(spellId)))
				end

				if INTERRUPT_SPELL_IDS[spellId] then
					Core._lastInterruptAttemptAt = GetTime and GetTime() or 0
					Core._lastInterruptAttemptSpellId = spellId
					-- Cache the spell name at cast time to avoid per-mob GetSpellInfo variability
					Core._lastInterruptSpellName = safeSpellLabel(spellId)
					Core._lastCastStopSpellName = nil
					-- Determine target from priority: target > focus > mouseover > nameplates
					local targetUnit = nil
					local targetGUID = nil
					local targetName = nil
					if UnitGUID and UnitGUID("target") then
						targetUnit = "target"
						targetGUID = UnitGUID("target")
						targetName = UnitName and UnitName("target")
					elseif UnitGUID and UnitGUID("focus") then
						targetUnit = "focus"
						targetGUID = UnitGUID("focus")
						targetName = UnitName and UnitName("focus")
					elseif UnitGUID and UnitGUID("mouseover") then
						targetUnit = "mouseover"
						targetGUID = UnitGUID("mouseover")
						targetName = UnitName and UnitName("mouseover")
					else
						-- Fallback to nameplates if available
						for i = 1, 40 do
							local unit = ("nameplate%d"):format(i)
							if UnitGUID then
								local okG, g = pcall(UnitGUID, unit)
								if okG and type(g) == "string" and ZSBT.IsSafeString and ZSBT.IsSafeString(g) then
									targetUnit = unit
									targetGUID = g
									targetName = UnitName and UnitName(unit)
									break
								end
							end
						end
					end
					Core._lastInterruptTargetGUID = targetGUID
					Core._lastInterruptTargetName = targetName
					Core._lastInterruptTargetUnit = targetUnit
					Core._lastInterruptTargetCastSpellId = nil
					if Core._unitLastCastSpellId and type(Core._unitLastCastSpellId["target"]) == "number" then
						Core._lastInterruptTargetCastSpellId = Core._unitLastCastSpellId["target"]
					end
					pcall(function()
						if UnitCastingInfo then
							local castSpellId = select(9, UnitCastingInfo("target"))
							if type(castSpellId) == "number" then
								Core._lastInterruptTargetCastSpellId = castSpellId
							end
						end
						if UnitChannelInfo and not Core._lastInterruptTargetCastSpellId then
							local chSpellId = select(8, UnitChannelInfo("target"))
							if type(chSpellId) == "number" then
								Core._lastInterruptTargetCastSpellId = chSpellId
							end
						end
					end)
					if dl >= 4 then
						SafeDbgPrint("[Interrupt Attempt] spellId=" .. tostring(spellId) .. " targetCastSpellId=" .. tostring(Core._lastInterruptTargetCastSpellId))
					end
					if dl >= 5 then
						-- Avoid printing spell names directly (can be secret strings in 12.x).
						SafeDbgPrint("[Interrupt Attempt] castSpellName=" .. safeStr((type(Core._lastInterruptTargetCastSpellId) == "number" and GetSpellInfo) and (select(1, GetSpellInfo(Core._lastInterruptTargetCastSpellId))) or nil))
					end

				end

				local castStopsEnabled = Core:IsNotificationCategoryEnabled("caststops")
				if castStopsEnabled and CASTSTOP_SPELL_IDS[spellId] then
					Core._lastCastStopAttemptAt = GetTime and GetTime() or 0
					Core._lastCastStopAttemptSpellId = spellId
					-- Cache the spell name at cast time to avoid per-mob GetSpellInfo variability
					Core._lastCastStopSpellName = safeSpellLabel(spellId)
					Core._lastInterruptSpellName = nil

					-- Determine target from priority: target > focus > mouseover > nameplates
					local targetUnit = nil
					local targetGUID = nil
					local targetName = nil
					if UnitGUID and UnitGUID("target") then
						targetUnit = "target"
						targetGUID = UnitGUID("target")
						targetName = UnitName and UnitName("target")
					elseif UnitGUID and UnitGUID("focus") then
						targetUnit = "focus"
						targetGUID = UnitGUID("focus")
						targetName = UnitName and UnitName("focus")
					elseif UnitGUID and UnitGUID("mouseover") then
						targetUnit = "mouseover"
						targetGUID = UnitGUID("mouseover")
						targetName = UnitName and UnitName("mouseover")
					else
						-- Fallback to nameplates if available
						for i = 1, 40 do
							local unit = ("nameplate%d"):format(i)
							if UnitGUID then
								local okG, g = pcall(UnitGUID, unit)
								if okG and type(g) == "string" and ZSBT.IsSafeString and ZSBT.IsSafeString(g) then
									targetUnit = unit
									targetGUID = g
									targetName = UnitName and UnitName(unit)
									break
								end
							end
						end
					end

					Core._lastCastStopTargetGUID = targetGUID
					Core._lastCastStopTargetName = targetName
					Core._lastCastStopTargetUnit = targetUnit
					-- Some clients do not reliably fire UNIT_SPELLCAST_START for nameplate units
					-- or under certain UI setups. If the target is currently casting at the moment
					-- we attempt a cast-stop, backfill the cast-start timestamp so later validation
					-- can succeed.
					pcall(function()
						if targetUnit and (UnitCastingInfo or UnitChannelInfo) then
							local castSpellId = nil
							if UnitCastingInfo then
								castSpellId = select(9, UnitCastingInfo(targetUnit))
							end
							if not castSpellId and UnitChannelInfo then
								castSpellId = select(8, UnitChannelInfo(targetUnit))
							end
							if type(castSpellId) == "number" then
								Core._unitLastCastAt = Core._unitLastCastAt or {}
								Core._unitLastCastAt[targetUnit] = Core._lastCastStopAttemptAt
							end
						end
					end)

					-- Snapshot target cast info so we can report which spell was stopped.
					Core._lastCastStopSpellId = nil
					if Core._unitLastCastSpellId and targetUnit and type(Core._unitLastCastSpellId[targetUnit]) == "number" then
						Core._lastCastStopSpellId = Core._unitLastCastSpellId[targetUnit]
					end
					Core._lastCastStopSeenAt = (Core._unitLastCastAt and targetUnit and Core._unitLastCastAt[targetUnit]) or nil
					Core._lastCastStopEmittedAt = nil
					pcall(function()
						if UnitCastingInfo and targetUnit then
							local castSpellId = select(9, UnitCastingInfo(targetUnit))
							if type(castSpellId) == "number" then
								Core._lastCastStopSpellId = castSpellId
							end
						end
						if UnitChannelInfo and not Core._lastCastStopSpellId and targetUnit then
							local chSpellId = select(8, UnitChannelInfo(targetUnit))
							if type(chSpellId) == "number" then
								Core._lastCastStopSpellId = chSpellId
							end
						end
					end)

					-- Poll fallback: some clients don't fire UNIT_SPELLCAST_STOP/FAILED reliably for stuns.
					pcall(function()
						if not C_Timer or not C_Timer.After then return end
						local attemptAt = Core._lastCastStopAttemptAt
						local targetGUID = Core._lastCastStopTargetGUID
						local targetUnit = Core._lastCastStopTargetUnit
						local castSpellId = Core._lastCastStopSpellId
						local seenAt = Core._lastCastStopSeenAt
						local function poll()
							if not Core:IsMasterEnabled() then return end
							if not Core:IsNotificationCategoryEnabled("caststops") then return end
							if not attemptAt or (GetTime() - attemptAt) > 0.45 then return end
							if Core._lastCastStopEmittedAt and (GetTime() - Core._lastCastStopEmittedAt) < 0.50 then return end
							if targetGUID and UnitGUID and targetUnit then
								local cur = UnitGUID(targetUnit)
								if type(cur) == "string" and type(targetGUID) == "string" and ZSBT.IsSafeString and ZSBT.IsSafeString(cur) and ZSBT.IsSafeString(targetGUID) then
									if cur ~= targetGUID then return end
								end
							end
							-- Require that we actually saw the cast start very recently (reduces false positives
							-- for casts ending naturally near the attempt time).
							if not seenAt or (attemptAt - seenAt) > 0.25 then return end

							local dl2 = (Addon and Addon.GetDebugLevel and Addon:GetDebugLevel("notifications"))
								or (ZSBT.db and ZSBT.db.profile and ZSBT.db.profile.diagnostics and (ZSBT.db.profile.diagnostics.debugLevel or 0) or 0)
							if dl2 >= 5 then
								SafeDbgPrint("[CastStop Poll] dt=" .. string.format("%.3f", (GetTime() - attemptAt)) .. " castSpellId=" .. tostring(castSpellId))
							end

							local s1 = nil
							local s2 = nil
							pcall(function()
								if UnitCastingInfo and targetUnit then s1 = select(9, UnitCastingInfo(targetUnit)) end
								if UnitChannelInfo and targetUnit then s2 = select(8, UnitChannelInfo(targetUnit)) end
							end)
							local stillCasting = (type(s1) == "number") or (type(s2) == "number")
							if stillCasting then
								-- In instanced content (Delves), spellIDs can become "secret" and comparing them can taint.
								-- If the unit is still casting/channeling, keep waiting rather than trying to match spell IDs.
								return
							end

							-- Cast disappeared early: emit caststop immediately.
							local tn = Core._lastCastStopTargetName
							local sn = nil
							if type(castSpellId) == "number" and GetSpellInfo then
								local n = GetSpellInfo(castSpellId)
								if type(n) == "string" and n ~= "" and (not ZSBT.IsSafeString or ZSBT.IsSafeString(n)) then
									sn = n
								end
							end
							if type(sn) ~= "string" or sn == "" then
								if type(castSpellId) == "number" then
									sn = "SpellID:" .. tostring(castSpellId)
								else
									sn = "Spell"
								end
							end
							if dl2 >= 5 then
								SafeDbgPrint("[CastStop Emit] target=" .. safeStr(tn) .. " spellId=" .. tostring(castSpellId) .. " spellName=" .. safeStr(sn))
							end
							local tpl = getTemplate("caststops", L["Stopped: %e (%t)"])
							local out = applyTemplate(tpl, { e = sn, t = tn })
							if out and out ~= "" then
								Core._lastCastStopEmittedAt = GetTime()
								Core:EmitNotification(out, { r = 1.0, g = 0.6, b = 0.0 }, "caststops")
							end
						end
						C_Timer.After(0.05, poll)
						C_Timer.After(0.12, poll)
						C_Timer.After(0.25, poll)
					end)

					if dl >= 4 then
						SafeDbgPrint("[CastStop Attempt] spellId=" .. tostring(spellId) .. " castSpellId=" .. tostring(Core._lastCastStopSpellId))
					end
				end
			end
			return
		end

		-- Clear pending cast timing when a watched unit successfully completes a cast.
		-- This prevents stale timing from causing later false attributions.
		if event == "UNIT_SPELLCAST_SUCCEEDED" then
			local unit = msg
			if type(unit) == "string" then
				if unit == "target" or unit == "focus" or unit == "mouseover" or unit:match("^nameplate") then
					if Core._pendingCasts and Core._pendingCasts[unit] then
						Core._pendingCasts[unit] = nil
					end
				end
			end
			return
		end

		local isCastEndEvent = (event == "UNIT_SPELLCAST_INTERRUPTED" or event == "UNIT_SPELLCAST_STOP" or event == "UNIT_SPELLCAST_FAILED")
		if isCastEndEvent then
			local unit, castGuid, interruptedSpellId = msg, ...
			local tNow = GetTime and GetTime() or 0
			local dl = (Addon and Addon.GetDebugLevel and Addon:GetDebugLevel("notifications"))
				or (ZSBT.db and ZSBT.db.profile and ZSBT.db.profile.diagnostics and (ZSBT.db.profile.diagnostics.debugLevel or 0) or 0)
			local lastInterruptAt = Core._lastInterruptAttemptAt or 0
			local lastCastStopAt = Core._lastCastStopAttemptAt or 0

			if type(unit) ~= "string" then return end
			if unit ~= "target" and unit ~= "focus" and unit ~= "mouseover" and (not unit:match("^nameplate")) then
				return
			end

			-- Validate if this was an early stop (interrupt) vs natural completion.
			-- IMPORTANT: In some restricted content (e.g. Delves), cast timestamps can be secret/tainted.
			-- Only enforce early-stop gating when we have a safe endTime; otherwise fall back to timing heuristics.
			local pendingCast = Core._pendingCasts and Core._pendingCasts[unit]
			local hasSafeTiming = (pendingCast and ZSBT.IsSafeNumber and ZSBT.IsSafeNumber(pendingCast.endTime)) or false
			local isEarlyStop = false
			if hasSafeTiming then
				local timeToEnd = pendingCast.endTime - tNow
				if timeToEnd > 0.15 then
					isEarlyStop = true
				end
				if dl >= 5 then
					SafeDbgPrint("[Cast End Validation] unit=" .. tostring(unit) .. " event=" .. tostring(event) .. " timeToEnd=" .. string.format("%.3f", timeToEnd) .. " isEarlyStop=" .. tostring(isEarlyStop))
				end
			end

			local function sawCastStartRecently(unitKey, attemptAt)
				if not attemptAt then return false end
				local seenAt = (Core._unitLastCastAt and Core._unitLastCastAt[unitKey]) or nil
				if type(seenAt) ~= "number" then return false end
				return (attemptAt - seenAt) >= 0 and (attemptAt - seenAt) <= 0.25
			end

			-- Prefer true interrupt attribution when within window.
			if (tNow - lastInterruptAt) <= 0.60 then
				-- For UNIT_SPELLCAST_INTERRUPTED, always allow (explicit interrupt)
				-- For STOP/FAILED, require early-stop validation only when safe timing data is available.
				-- Otherwise, fall back to a conservative heuristic: we must have just seen the cast start.
				if event ~= "UNIT_SPELLCAST_INTERRUPTED" then
					if hasSafeTiming then
						if not isEarlyStop then
							if dl >= 4 then
								SafeDbgPrint("[Interrupt Rejected] unit=" .. tostring(unit) .. " event=" .. tostring(event) .. " not early enough")
							end
							return
						end
					else
						if not sawCastStartRecently(unit, lastInterruptAt) then
							if dl >= 4 then
								SafeDbgPrint("[Interrupt Rejected] unit=" .. tostring(unit) .. " event=" .. tostring(event) .. " no recent cast start")
							end
							return
						end
					end
				end
				if dl >= 4 then
					SafeDbgPrint("[Interrupt Unit] event=" .. tostring(event) .. " unit=" .. tostring(unit) .. " spellId=" .. tostring(interruptedSpellId) .. " dt=" .. string.format("%.3f", (tNow - lastInterruptAt)))
				end
				spellName = ""
				local okName, uName = UnitName and pcall(UnitName, unit)
				if okName and type(uName) == "string" and ZSBT.IsSafeString and ZSBT.IsSafeString(uName) then
					if uName ~= "" then
						targetName = uName
					end
				end
				if not targetName then
					if type(Core._lastInterruptTargetName) == "string" and ZSBT.IsSafeString and ZSBT.IsSafeString(Core._lastInterruptTargetName) then
						targetName = Core._lastInterruptTargetName
					end
				end
				emitCategory = "interrupts"
				templateKey = "interrupts"
			end

			-- If not a true interrupt, attempt cast-stop attribution if enabled.
			if not emitCategory and Core:IsNotificationCategoryEnabled("caststops") and (tNow - lastCastStopAt) <= 0.40 then
				-- Require early-stop validation only when safe timing is available.
				-- Otherwise require that we just saw the cast start near the cast-stop attempt.
				if event == "UNIT_SPELLCAST_INTERRUPTED" then
					-- Explicit cast interrupt event: trust it even if we didn't observe cast start.
				elseif hasSafeTiming then
					if not isEarlyStop then
						if dl >= 4 then
							SafeDbgPrint("[CastStop Rejected] unit=" .. tostring(unit) .. " event=" .. tostring(event) .. " not early enough")
						end
						return
					end
				else
					if not sawCastStartRecently(unit, lastCastStopAt) then
						if dl >= 4 then
							SafeDbgPrint("[CastStop Rejected] unit=" .. tostring(unit) .. " event=" .. tostring(event) .. " no recent cast start")
						end
						return
					end
				end
				local expectedGUID = Core._lastCastStopTargetGUID
				local unitGUID = UnitGUID and UnitGUID(unit) or nil
				if expectedGUID and unitGUID then
					if type(expectedGUID) == "string" and type(unitGUID) == "string" and ZSBT.IsSafeString and ZSBT.IsSafeString(expectedGUID) and ZSBT.IsSafeString(unitGUID) then
						if expectedGUID ~= unitGUID then return end
					end
				end

				if dl >= 4 then
					SafeDbgPrint("[CastStop Unit] event=" .. tostring(event) .. " unit=" .. tostring(unit) .. " dt=" .. string.format("%.3f", (tNow - lastCastStopAt)))
				end

				targetName = nil
				if type(Core._lastCastStopTargetName) == "string" and ZSBT.IsSafeString and ZSBT.IsSafeString(Core._lastCastStopTargetName) then
					targetName = Core._lastCastStopTargetName
				end
				if not targetName then
					local okName, uName = UnitName and pcall(UnitName, unit)
					if okName and type(uName) == "string" and ZSBT.IsSafeString and ZSBT.IsSafeString(uName) then
						if uName ~= "" then
							targetName = uName
						end
					end
				end
				spellName = ""
				emitCategory = "caststops"
				templateKey = "caststops"
			end
		end
		if emitCategory then
			-- Clean up pending cast state for this unit since we've processed the interrupt/caststop
			if Core._pendingCasts and Core._pendingCasts[unit] then
				Core._pendingCasts[unit] = nil
			end
			local t = GetTime and GetTime() or 0
			Core._notifDedup = Core._notifDedup or {}
			local attemptAt = nil
			local guid = nil
			if emitCategory == "caststops" then
				attemptAt = Core._lastCastStopAttemptAt
				guid = Core._lastCastStopTargetGUID
			else
				attemptAt = Core._lastInterruptAttemptAt
				guid = Core._lastInterruptTargetGUID
			end
			if not guid and UnitGUID and type(unit) == "string" then
				local okG, g = pcall(UnitGUID, unit)
				if okG and type(g) == "string" and (not ZSBT.IsSafeString or ZSBT.IsSafeString(g)) then
					guid = g
				end
			end
			local safeGuid = (guid and ZSBT.IsSafeString and ZSBT.IsSafeString(guid)) and guid or ""
			local key = tostring(emitCategory) .. ":" .. tostring(attemptAt or 0) .. ":" .. safeGuid
			local lastKeyAt = Core._notifDedup[key]
			if type(lastKeyAt) == "number" and (t - lastKeyAt) >= 0 and (t - lastKeyAt) < 0.80 then
				return
			end
			Core._notifDedup[key] = t
			if Core._lastNotifCat == emitCategory and (t - (Core._lastNotifAt or 0)) < 0.35 then
				return
			end
			Core._lastNotifCat = emitCategory
			Core._lastNotifAt = t

			local stopperLabel = nil
			if emitCategory == "caststops" then
				stopperLabel = Core._lastCastStopSpellName or safeSpellLabel(Core._lastStopperSpellId)
			else
				stopperLabel = Core._lastInterruptSpellName or safeSpellLabel(Core._lastStopperSpellId)
			end
			local playerName = UnitName and UnitName("player") or ""
			local tpl = getTemplate(templateKey or emitCategory, L["%t Interrupted!"])
			local out = applyTemplate(tpl, { e = "", p = playerName, s = stopperLabel, t = targetName })
			if out and out ~= "" then
				if emitCategory == "caststops" then
					Core._lastCastStopEmittedAt = t
				end
				Core:EmitInterruptAlert(out, emitCategory, { p = playerName, s = stopperLabel, t = targetName })
			end
			return
		end

		-- COMBAT_TEXT_UPDATE interrupt (often available even when CLEU is restricted).
		if event == "COMBAT_TEXT_UPDATE" then
			local ctType = msg
			if ctType == "SPELL_INTERRUPT" then
				local dl = (Addon and Addon.GetDebugLevel and Addon:GetDebugLevel("notifications"))
					or (ZSBT.db and ZSBT.db.profile and ZSBT.db.profile.diagnostics and (ZSBT.db.profile.diagnostics.debugLevel or 0) or 0)
				local a1, a2, a3, a4 = ...
				if dl >= 4 then
					SafeDbgPrint("[Interrupt CT] a1=" .. safeStr(a1) .. " a2=" .. safeStr(a2) .. " a3=" .. safeStr(a3) .. " a4=" .. safeStr(a4))
				end
				if type(a1) == "string" and a1 ~= "" then targetName = a1 end
				if type(a2) == "string" and a2 ~= "" then spellName = a2 end
				if not spellName and type(a3) == "string" and a3 ~= "" then spellName = a3 end
			end
		end

		-- Fallback: parse chat messages.
		if not spellName then
			if not msg or type(msg) ~= "string" then return end
			if not ZSBT.IsSafeString(msg) then return end

			if interruptPat then
				local a, b = msg:match(interruptPat)
				if a and b then
					if type(a) == "string" and type(b) == "string" then
						spellName = a
						targetName = b
					end
				end
			end

			if not spellName then
				local a, b = msg:match(L["You interrupt (.+)'s (.+)%.?"])
				if a and b then
					b = b:gsub("%s+$", "")
					b = b:gsub("%.$", "")
					targetName = a
					spellName = b
				end
			end

			if not spellName then
				local m = msg:lower()
				if not m:find("interrupt", 1, true) then
					return
				end
				spellName = msg
			end
		end

		local t = GetTime and GetTime() or 0
		if Core._lastNotifCat == "interrupts" and (t - (Core._lastNotifAt or 0)) < 0.35 then
			return
		end
		Core._lastNotifCat = "interrupts"
		Core._lastNotifAt = t

		emitCategory = "interrupts"
		local tpl = getTemplate("interrupts", L["Interrupted: %e"])
		local out = applyTemplate(tpl, { e = spellName, t = targetName })
		if out and out ~= "" then
			Core:EmitNotification(out, { r = 1.0, g = 0.6, b = 0.0 }, emitCategory)
		end
	end)
end

function Core:InitKillAnnouncer()
	if self._killAnnouncerFrame then return end
	self._killAnnouncerFrame = (ZSBT.Perf and ZSBT.Perf.frame or CreateFrame)("KILL")
	pcall(function() self._killAnnouncerFrame:RegisterEvent("CHAT_MSG_COMBAT_HOSTILE_DEATH") end)
	pcall(function() self._killAnnouncerFrame:RegisterEvent("CHAT_MSG_COMBAT_LOG") end)
	pcall(function() self._killAnnouncerFrame:RegisterEvent("CHAT_MSG_COMBAT_MISC_INFO") end)
	pcall(function() self._killAnnouncerFrame:RegisterEvent("CHAT_MSG_SYSTEM") end)
	Core._utKillCreditOnly = Core._utKillCreditOnly or false
	Core._utKillCreditSeen = Core._utKillCreditSeen or false
	-- Kill-credit and death-witness events verified on Forever/16001 via the
	-- warcraft.wiki event docs: PARTY_KILL (attackerGUID, targetGUID) fires on
	-- party kill credit; UNIT_DIED (unitGUID) fires on any nearby unit death;
	-- PLAYER_PVP_KILLS_CHANGED (unitTarget) fires on honorable PvP credit. GUIDs
	-- may be secret when unit identity is restricted — handlers degrade to
	-- name/timing in that case. PLAYER_KILLING_BLOW is not a documented event —
	-- registered defensively anyway; it is real credit if it ever fires.
	pcall(function() self._killAnnouncerFrame:RegisterEvent("PLAYER_KILLING_BLOW") end)
	pcall(function() self._killAnnouncerFrame:RegisterEvent("PARTY_KILL") end)
	pcall(function() self._killAnnouncerFrame:RegisterEvent("UNIT_DIED") end)
	pcall(function() self._killAnnouncerFrame:RegisterEvent("PLAYER_PVP_KILLS_CHANGED") end)
	pcall(function() self._killAnnouncerFrame:RegisterEvent("CHAT_MSG_COMBAT_HONOR_GAIN") end)
	pcall(function() self._killAnnouncerFrame:RegisterEvent("COMBAT_TEXT_UPDATE") end)
	pcall(function() self._killAnnouncerFrame:RegisterUnitEvent("UNIT_HEALTH", "target") end)
	pcall(function() self._killAnnouncerFrame:RegisterUnitEvent("UNIT_HEALTH_FREQUENT", "target") end)
	pcall(function() self._killAnnouncerFrame:RegisterEvent("PLAYER_TARGET_CHANGED") end)
	-- Death-witness diagnostics (Camelot): the target clears instantly on death
	-- and PTC's UnitExists always reads false at delivery, so kill-vs-switch
	-- must be corroborated by another signal. Register every candidate source;
	-- whichever actually fires decides the fix.
	pcall(function() self._killAnnouncerFrame:RegisterEvent("CHAT_MSG_COMBAT_XP_GAIN") end)
	pcall(function() self._killAnnouncerFrame:RegisterEvent("CHAT_MSG_LOOT") end)
	pcall(function() self._killAnnouncerFrame:RegisterEvent("CHAT_MSG_MONEY") end)
	-- Nameplate UNIT_HEALTH registrations were removed: Camelot (1.60.1) does
	-- not deliver health events for nameplateN units — UNIT_DIED covers death.
	Core._utLastTargetDead = Core._utLastTargetDead or nil
	Core._utLastTargetName = Core._utLastTargetName or nil
	Core._utLastTargetSeenAt = Core._utLastTargetSeenAt or 0

	local function dbgSafe(v)
		if v == nil then return "nil" end
		if ZSBT.IsSafeString and ZSBT.IsSafeString(v) then return v end
		if ZSBT.IsSafeNumber and ZSBT.IsSafeNumber(v) then return tostring(v) end
		if type(v) == "number" then return tostring(v) end
		if type(v) == "boolean" then return tostring(v) end
		return "<secret>"
	end

	local function SafePrint(msg)
		if not (ZSBT and ZSBT.Addon and ZSBT.Addon.Print) then return end
		if ZSBT.IsSafeString and not ZSBT.IsSafeString(msg) then return end
		ZSBT.Addon:Print(msg)
	end

	-- Secrets report type()=="boolean" but throw on comparison — normalize.
	local function safeBool(v)
		if type(v) ~= "boolean" then return nil end
		local ok, r = pcall(function() return v == true end)
		if not ok then return nil end
		return r
	end

	-- Restricted-context check for the event-credit tier: instances are always
	-- restricted; C_Secrets.HasSecretRestrictions catches world-PvP/other
	-- restricted zones when the predicate exists (Forever has it).
	local function utRestrictedContext()
		if IsInInstance and IsInInstance() then return true end
		if C_Secrets and C_Secrets.HasSecretRestrictions then
			local ok, r = pcall(C_Secrets.HasSecretRestrictions)
			if ok and r == true then return true end
		end
		return false
	end

	-- Honor-gain chat lines are plain text — never secret. Named variants name
	-- the victim: deformat the client's own GlobalStrings for localization.
	-- A missing global just yields no pattern for that variant.
	local honorNamePats = {}
	local honorAwardPat = nil
	do
		local function gspat(gs)
			if type(gs) ~= "string" or gs == "" then return nil end
			local pat = gs
			pat = pat:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1")
			pat = pat:gsub("%%%%%d%$d", "(%%d+)")
			pat = pat:gsub("%%%%d", "(%%d+)")
			pat = pat:gsub("%%%%%d%$s", "(.+)")
			pat = pat:gsub("%%%%s", "(.+)")
			return "^" .. pat .. "$"
		end
		for _, gname in ipairs({ "COMBATLOG_HONORGAIN", "COMBATLOG_HONORGAIN_NO_RANK",
			"COMBATLOG_HONORGAIN_EXHAUSTION", "COMBATLOG_DISHONORGAIN" }) do
			local pat = gspat(_G[gname])
			if pat then honorNamePats[#honorNamePats + 1] = pat end
		end
		-- Last-resort enUS shape in case the globals moved.
		honorNamePats[#honorNamePats + 1] = "^(.+) dies, honorable kill"
		honorAwardPat = gspat(_G.COMBATLOG_HONORAWARD)
	end

	local function FireUT(targetName, src, key)
		local t0 = GetTime and GetTime() or 0
		-- Dedup: a single kill can arrive as PARTY_KILL + UNIT_DIED + an XP-witness
		-- line within the same frame — announce it once. Keyed by GUID when the
		-- event supplies one, and by victim name when resolvable.
		if type(key) == "string" and key ~= "" then
			Core._utFireKeys = Core._utFireKeys or {}
			if Core._utFireKeys[key] and (t0 - Core._utFireKeys[key]) <= 0.75 then
				if Core._utTrace then SafePrint("|cFF00CC66[UT]|r dupkey " .. dbgSafe(key)) end
				return
			end
			Core._utFireKeys[key] = t0
			-- Longer claim on the victim GUID: a corpse keeps resolving dead
			-- on its nameplate, so a same-named packmate's "X dies." seconds
			-- later would re-prove this kill. GUID-keyed so real kills on
			-- other units still announce.
			Core._utDeadClaimed = Core._utDeadClaimed or {}
			Core._utDeadClaimed[key] = t0
			for g, at in pairs(Core._utDeadClaimed) do
				if (t0 - at) > 8 then Core._utDeadClaimed[g] = nil end
			end
		end
		if type(targetName) == "string" and targetName ~= "" and targetName ~= "Target" then
			Core._utFireNames = Core._utFireNames or {}
			if Core._utFireNames[targetName] and (t0 - Core._utFireNames[targetName]) <= 0.75 then
				if Core._utTrace then SafePrint("|cFF00CC66[UT]|r dupname " .. dbgSafe(targetName)) end
				return
			end
			Core._utFireNames[targetName] = t0
		end
		-- Named/unnamed mutual suppression: a named fire (real victim name) and
		-- an unnamed fire ("Target") for the same kill arrive from different
		-- signals in either order — one announce wins, whichever came first.
		local named = (type(targetName) == "string" and targetName ~= "" and targetName ~= "Target")
		if named then
			local u = Core._utRecentUnnamedFireAt
			if u and (t0 - u) <= 1.5 then
				if Core._utTrace then SafePrint("|cFF00CC66[UT]|r unnamed-supp " .. dbgSafe(targetName)) end
				return
			end
		else
			local n = Core._utRecentNamedFireAt
			if n and (t0 - n) <= 1.5 then
				if Core._utTrace then SafePrint("|cFF00CC66[UT]|r named-supp src=" .. dbgSafe(src)) end
				return
			end
		end
		if named then
			Core._utRecentNamedFireAt = t0
		else
			Core._utRecentUnnamedFireAt = t0
		end
		if Core._utTrace then
			SafePrint("|cFF00CC66[UT]|r FIRE src=" .. dbgSafe(src) .. " tn=" .. dbgSafe(targetName)
				.. " utGuid=" .. dbgSafe(Core._utLastTargetGUID)
				.. " lastGuid=" .. dbgSafe(ZSBT.Parser and ZSBT.Parser.EventCollector and ZSBT.Parser.EventCollector._lastOutgoingCombatTargetGUID))
		end
		local t = GetTime and GetTime() or 0
		local perKillWindowSec = 12.0
		local maxChainDurationSec = 30.0

		local lastAt = Core._utKillLastAt or 0
		local startAt = Core._utChainStartAt or 0
		local withinRolling = (t - lastAt) <= perKillWindowSec
		local withinCap = (startAt > 0) and ((t - startAt) <= maxChainDurationSec) or true

		if withinRolling and withinCap then
			Core._utKillChain = (Core._utKillChain or 0) + 1
		else
			Core._utKillChain = 1
			Core._utChainStartAt = t
		end
		Core._utKillLastAt = t
		if not Core._utChainStartAt or Core._utChainStartAt == 0 then
			Core._utChainStartAt = t
		end

		local n = Core._utKillChain or 1
		local tier = tonumber(n) or 1
		if tier < 1 then tier = 1 end
		if tier > 7 then tier = 7 end
		local eventType = "UT_KILL_" .. tostring(tier)
		local trg = ZSBT.Core and ZSBT.Core.Triggers
		if trg and trg.FireEvent and type(eventType) == "string" then
			trg:FireEvent(eventType, {
				eventType = eventType,
				event = eventType,
				unit = "player",
				value = targetName,
				count = n,
			})
		end
	end

	-- Foreign-blow veto (shared by the non-credit inference paths): the
	-- collector's _woundAtByGuid stamps every wound on a unit's token — ours
	-- AND a co-attacker's — while _ownAtByGuid only moves on our attributed
	-- emits to that same unit. A wound on this GUID newer than our last own
	-- hit on it, close to the death, is someone else's blow — not ours.
	local function foreignBlowNear(guid, deadAt)
		local ec = ZSBT.Parser and ZSBT.Parser.EventCollector
		local wAt = ec and ec._woundAtByGuid and ec._woundAtByGuid[guid]
		local lAt = ec and ec._ownAtByGuid and ec._ownAtByGuid[guid]
		if type(wAt) ~= "number" or type(lAt) ~= "number" or type(deadAt) ~= "number" then
			return false
		end
		return (wAt - lAt) > 0.05 and (deadAt - wAt) <= 1.5 and (deadAt - wAt) >= -0.10
	end

	-- In a group, name-keyed evidence is ambiguous: packs share names, and
	-- a party member's kill on a same-named mob can corroborate a death
	-- that isn't ours. GUID-keyed proof only there — `_utDiedGuids` says
	-- WHICH unit died, `_ownAtByGuid` says we hit it.
	local function utInGroup()
		return IsInGroup and IsInGroup() == true
	end

	-- Open-world death proof: resolve a GUID to any visible unit token and
	-- read UnitIsDeadOrGhost. true = dead now; false = alive, a conclusive
	-- negative (the "X dies." line named a same-named packmate); nil =
	-- unresolvable (corpse cleaned, out of range, or secret — restricted
	-- contexts land here, where the name-keyed fallbacks remain necessary).
	local function utGuidDeadState(guid)
		if type(guid) ~= "string" or guid == "" then return nil end
		if ZSBT.IsSafeString and not ZSBT.IsSafeString(guid) then return nil end
		local function stateOf(tok)
			local okG, g = pcall(UnitGUID, tok)
			if not okG or type(g) ~= "string" or g ~= guid
				or (ZSBT.IsSafeString and not ZSBT.IsSafeString(g)) then
				return nil
			end
			local okD, d = pcall(UnitIsDeadOrGhost, tok)
			if not okD then return nil end
			local b = safeBool(d)
			if b == nil then return nil end
			return b == true
		end
		if UnitTokenFromGUID then
			local okT, tok = pcall(UnitTokenFromGUID, guid)
			if okT and type(tok) == "string" and tok ~= "" then
				local r = stateOf(tok)
				if r ~= nil then return r end
			end
		end
		for _, tok in ipairs({ "target", "targettarget", "focus", "mouseover" }) do
			local r = stateOf(tok)
			if r ~= nil then return r end
		end
		for i = 1, 40 do
			local r = stateOf("nameplate" .. i)
			if r ~= nil then return r end
		end
		return nil
	end

	-- Resolve a victim NAME to a dead GUID we own-hit: the same GUID must
	-- be in _utTargetNames (name seen), _ownAtByGuid fresh (we hit it),
	-- and _utDiedGuids recent (it actually died). Returns the guid, or
	-- true (name resolved but unproven), or nil (unresolvable).
	local function utNameToProvenDeadGuid(name, tNow)
		local ec = ZSBT.Parser and ZSBT.Parser.EventCollector
		local resolved = nil
		if Core._utTargetNames then
			for g, rec in pairs(Core._utTargetNames) do
				if type(rec) == "table" and rec.n == name then
					resolved = resolved or g
					local ownV = ec and ec._ownAtByGuid and ec._ownAtByGuid[g]
					local hit = type(ownV) == "number" and (tNow - ownV) <= 3
					if hit then
						local dAt = Core._utDiedGuids and Core._utDiedGuids[g]
						if type(dAt) == "number" and (tNow - dAt) <= 1.5 and (tNow - dAt) >= -1.0 then
							return g
						end
					end
				end
			end
		end
		return nil, resolved
	end

	self._killAnnouncerFrame:SetScript("OnEvent", function(_, event, msg, ...)
		if not Core:IsMasterEnabled() then return end
		local dl = (Addon and Addon.GetDebugLevel and Addon:GetDebugLevel("notifications"))
			or (ZSBT.db and ZSBT.db.profile and ZSBT.db.profile.diagnostics and (ZSBT.db.profile.diagnostics.debugLevel or 0) or 0)
		if event == "PARTY_KILL" then
			-- attackerGUID, targetGUID. PARTY_KILL fires for party members'
			-- kills too, not just ours — scope before announcing.
			local attackerG, victimG = msg, select(1, ...)
			local aSafe = (type(attackerG) == "string" and (not ZSBT.IsSafeString or ZSBT.IsSafeString(attackerG))) and attackerG or nil
			local vSafe = (type(victimG) == "string" and (not ZSBT.IsSafeString or ZSBT.IsSafeString(victimG))) and victimG or nil
			local ec = ZSBT.Parser and ZSBT.Parser.EventCollector
			local tK = GetTime and GetTime() or 0
			-- Readable attacker must be us or our pet; a readable foreign
			-- attacker is conclusive. Unreadable attacker falls to evidence:
			-- a recent own hit on THIS victim, else involvement when there is
			-- no GUID data to disprove it (victim GUIDs are secret in
			-- instances, leaving recency the only check).
			local ours = nil
			if aSafe then
				local mine, any = false, false
				for _, tok in ipairs({ "player", "pet" }) do
					local okG, g = pcall(UnitGUID, tok)
					if okG and ZSBT.IsSafeString and ZSBT.IsSafeString(g) then
						any = true
						if g == aSafe then mine = true end
					end
				end
				if any then ours = mine end
			end
			local ownV = (vSafe and ec and ec._ownAtByGuid) and ec._ownAtByGuid[vSafe] or nil
			local hitVictim = type(ownV) == "number" and (tK - ownV) <= 3
			local lastAt = ec and ec._lastOutgoingCombatAt
			local involved = type(lastAt) == "number" and (tK - lastAt) <= 2.5
			local hasGuidData = ec and ec._ownAtByGuid and next(ec._ownAtByGuid) ~= nil
			local skip = false
			if ours == false then skip = true
			elseif ours ~= true then
				if hitVictim or involved then
					if vSafe and hasGuidData and not hitVictim then skip = true end
				else skip = true end
			end
			if skip then
				if Core._utTrace or dl >= 4 then
					SafePrint("|cFF00CC66[UT]|r partykill-notmine attacker=" .. dbgSafe(aSafe)
						.. " victim=" .. dbgSafe(vSafe) .. " hitV=" .. tostring(hitVictim)
						.. " gdata=" .. tostring(hasGuidData == true))
				end
				Core._utKillCreditSeen = true
				return
			end
			local tn = nil
			if vSafe then
				local rec = Core._utTargetNames and Core._utTargetNames[vSafe]
				if rec and type(rec.n) == "string" and rec.n ~= "" then tn = rec.n end
				if not tn and Core._utLastTargetGUID == vSafe then tn = Core._utLastTargetName end
				if not tn and ec and ec._lastOutgoingCombatTargetGUID == vSafe then
					tn = ec._lastOutgoingCombatTargetName
				end
			end
			if not (ZSBT.IsSafeString and ZSBT.IsSafeString(tn) and tn ~= "") then tn = nil end
			if tn and vSafe then
				Core._utTargetNames = Core._utTargetNames or {}
				Core._utTargetNames[vSafe] = { n = tn, at = GetTime and GetTime() or 0 }
			end
			if Core._utTrace or dl >= 4 then
				SafePrint("|cFF00CC66[UT]|r partykill attacker=" .. dbgSafe(aSafe)
					.. " victim=" .. dbgSafe(vSafe) .. " tn=" .. dbgSafe(tn))
			end
			Core._utKillCreditSeen = true
			FireUT(tn or "Target", "partykill", vSafe)
			return
		end
		if event == "UNIT_DIED" then
			-- unitGUID — any nearby unit death. GUID-grade death witness: confirms
			-- pending clear candidates, and directly attributes when the dead unit
			-- was our last outgoing victim (untargeted kills included).
			local tD = GetTime and GetTime() or 0
			local g = msg
			local gSafe = (type(g) == "string" and (not ZSBT.IsSafeString or ZSBT.IsSafeString(g))) and g or nil
			if Core._utTrace or dl >= 4 then
				SafePrint("|cFF00CC66[UT]|r unitdied guid=" .. dbgSafe(g))
			end
			if not gSafe then return end
			Core._utDiedGuids = Core._utDiedGuids or {}
			Core._utDiedGuids[gSafe] = tD
			for k, v in pairs(Core._utDiedGuids) do
				if (tD - v) > 5 then Core._utDiedGuids[k] = nil end
			end
			-- Restricted tier: a dead PLAYER pairs with a pending HK credit.
			-- Player GUIDs arrive readable even under identity restriction;
			-- resolve the victim name from stamped GUID names, or a live unit
			-- token for the corpse (nameplate etc.) via UnitTokenFromGUID.
			-- No pending credit → not our kill → no announce.
			if gSafe:sub(1, 7) == "Player-" and utRestrictedContext() then
				local credits = Core._utPvpCredits
				local cAt = nil
				if credits then
					for i = #credits, 1, -1 do
						if (tD - credits[i]) > 2 then table.remove(credits, i) end
					end
					-- Oldest credit not newer than the death (+0.5s jitter for
					-- delivery-order inversions) claims this victim.
					for i = 1, #credits do
						if credits[i] <= tD + 0.5 then cAt = table.remove(credits, i) break end
					end
				end
				if cAt then
					-- Pairing alone is too loose: HK credits arrive raid-wide and
					-- any nearby death can claim one. Victim scope first: a
					-- recent own hit on THIS dead GUID (_ownAtByGuid) is the
					-- strongest evidence we can get under restriction. When
					-- GUID stamps exist but this victim isn't one (we hit
					-- other units — a party member's kill near us), suppress.
					-- With no GUID data at all, fall back to the involvement
					-- gate — a recent own hit on anything — and the
					-- foreign-blow veto when the data exists.
					local ec = ZSBT.Parser and ZSBT.Parser.EventCollector
					local ownV = ec and ec._ownAtByGuid and ec._ownAtByGuid[gSafe]
					local hitVictim = type(ownV) == "number" and (tD - ownV) <= 3
					local lastAt = ec and ec._lastOutgoingCombatAt
					local ownAge = lastAt and (tD - lastAt) or nil
					local involved = ownAge ~= nil and ownAge <= 2.5
					local hasGuidData = ec and ec._ownAtByGuid and next(ec._ownAtByGuid) ~= nil
					local foreign = foreignBlowNear(gSafe, tD)
					local announce = not foreign
						and (hitVictim or (involved and not hasGuidData))
					if announce then
						local tn = nil
						local rec = Core._utTargetNames and Core._utTargetNames[gSafe]
						if rec and type(rec.n) == "string" and rec.n ~= "" then tn = rec.n end
						if not tn and UnitTokenFromGUID then
							local okT, tok = pcall(UnitTokenFromGUID, gSafe)
							if okT and type(tok) == "string" and tok ~= "" then
								local okN, n = pcall(UnitName, tok)
								if okN and ZSBT.IsSafeString and ZSBT.IsSafeString(n) and n ~= "" then tn = n end
							end
						end
						if Core._utTrace or dl >= 4 then
							SafePrint("|cFF00CC66[UT]|r pvpkill-died guid=" .. dbgSafe(gSafe)
								.. " tn=" .. dbgSafe(tn) .. " hitV=" .. tostring(hitVictim)
								.. " ownAge=" .. dbgSafe(ownAge)
								.. " pend=" .. tostring(credits and #credits or 0))
						end
						FireUT(tn or "Target", "pvpkill", gSafe)
					elseif Core._utTrace or dl >= 4 then
						SafePrint("|cFF00CC66[UT]|r pvpkill-nofight guid=" .. dbgSafe(gSafe)
							.. " hitV=" .. tostring(hitVictim)
							.. " gdata=" .. tostring(hasGuidData == true)
							.. " foreign=" .. tostring(foreign == true)
							.. " ownAge=" .. dbgSafe(ownAge))
					end
					return
				end
			end
			if Core._utClearCands then
				for cn, c in pairs(Core._utClearCands) do
					if c.guid == gSafe and c.at and (tD - c.at) <= 1.5 then
						Core._utClearCands[cn] = nil
						Core._utDiedGuids[gSafe] = nil
						if foreignBlowNear(gSafe, tD) then
							if Core._utTrace or dl >= 4 then
								SafePrint("|cFF00CC66[UT]|r unitdied-cand-veto guid=" .. dbgSafe(gSafe))
							end
						else
							FireUT(cn, "unitdied-cand", gSafe)
						end
						return
					end
				end
			end
			local ec = ZSBT.Parser and ZSBT.Parser.EventCollector
			local lG = ec and ec._lastOutgoingCombatTargetGUID
			local lAt = ec and ec._lastOutgoingCombatAt
			if lG == gSafe and lAt and (tD - lAt) <= 3.0 then
				if foreignBlowNear(gSafe, tD) then
					if Core._utTrace or dl >= 4 then
						SafePrint("|cFF00CC66[UT]|r unitdied-veto guid=" .. dbgSafe(gSafe))
					end
				else
					local tn = nil
					local rec = Core._utTargetNames and Core._utTargetNames[gSafe]
					if rec and type(rec.n) == "string" and rec.n ~= "" then tn = rec.n end
					if not tn then tn = ec._lastOutgoingCombatTargetName end
					if not (ZSBT.IsSafeString and ZSBT.IsSafeString(tn) and tn ~= "") then tn = "Target" end
					Core._utDiedGuids[gSafe] = nil
					FireUT(tn, "unitdied", gSafe)
				end
			end
			return
		end
		if event == "PLAYER_PVP_KILLS_CHANGED" then
			if utRestrictedContext() then
				-- Restricted tier: unitTarget is the CREDITED unit — the killer,
				-- via its token aliases ("player" + "raidN" resolve to the same
				-- unit → the same credit fires once per alias). It is never the
				-- victim: announcing its name would name the killer. Credits are
				-- pushed onto _utPvpCredits (dedup'd by HK session-stat delta
				-- when readable, near-instant repeats otherwise) and ONLY become
				-- announces when a witnessed Player- death pairs with them —
				-- HK credit arrives raid-wide (assists, across-the-map kills)
				-- so a naked credit must never announce.
				local tNow = GetTime and GetTime() or 0
				local hkNow = nil
				if GetPVPSessionStats then
					local okHK, hk = pcall(GetPVPSessionStats)
					if okHK and type(hk) == "number"
						and (not ZSBT.IsSafeNumber or ZSBT.IsSafeNumber(hk)) then
						hkNow = hk
					end
				end
				local newCredits = 0
				if hkNow then
					local delta = hkNow - (Core._utPvpLastHK or hkNow)
					Core._utPvpLastHK = hkNow
					newCredits = (delta > 0) and delta or 0
				elseif (tNow - (Core._utPvpCreditAt or 0)) > 0.15 then
					newCredits = 1
				end
				Core._utPvpCreditAt = tNow
				if newCredits > 0 then
					Core._utPvpCredits = Core._utPvpCredits or {}
					for i = #Core._utPvpCredits, 1, -1 do
						if (tNow - Core._utPvpCredits[i]) > 2 then table.remove(Core._utPvpCredits, i) end
					end
					for i = 1, newCredits do
						Core._utPvpCredits[#Core._utPvpCredits + 1] = tNow
					end
					if Core._utTrace or dl >= 4 then
						SafePrint("|cFF00CC66[UT]|r pvpkill credit unit=" .. dbgSafe(msg)
							.. " +" .. tostring(newCredits) .. " pend=" .. tostring(#Core._utPvpCredits))
					end
				elseif Core._utTrace or dl >= 4 then
					SafePrint("|cFF00CC66[UT]|r pvpkill dup unit=" .. dbgSafe(msg))
				end
				return
			end
			-- unitTarget — credited honorable kill (PvP). The payload is a unit
			-- token for the victim; resolve its name if we can.
			local tn = nil
			if type(msg) == "string" and msg ~= "" then
				local okN, n = pcall(UnitName, msg)
				if okN and ZSBT.IsSafeString and ZSBT.IsSafeString(n) and n ~= "" then tn = n end
			end
			if not tn and ZSBT.IsSafeString and ZSBT.IsSafeString(Core._utLastTargetName) then
				tn = Core._utLastTargetName
			end
			if Core._utTrace or dl >= 4 then
				SafePrint("|cFF00CC66[UT]|r pvpkill unit=" .. dbgSafe(msg) .. " tn=" .. dbgSafe(tn))
			end
			FireUT(tn or "Target", "pvpkill")
			return
		end
		if event == "COMBAT_TEXT_UPDATE" then
			local ctType = msg
			if (Core._utTrace or dl >= 4) and type(ctType) == "string" then
				Core._utCtSeen = Core._utCtSeen or {}
				if not Core._utCtSeen[ctType] then
					Core._utCtSeen[ctType] = true
					local a1, a2 = ...
					SafePrint("|cFF00CC66[UT]|r cttype " .. dbgSafe(ctType)
						.. " a1=" .. dbgSafe(a1) .. " a2=" .. dbgSafe(a2))
				end
			end
			if ctType ~= "PARTYKILL" and ctType ~= "PARTY_KILL" then return end
			Core._utKillCreditSeen = true
			Core._utKillCreditOnly = true
			local tn = select(1, ...)
			if not (ZSBT.IsSafeString and ZSBT.IsSafeString(tn)) then
				tn = nil
			end
			if not tn or tn == "" then
				tn = (ZSBT.IsSafeString and ZSBT.IsSafeString(Core._utLastTargetName) and Core._utLastTargetName ~= "") and Core._utLastTargetName or nil
			end
			-- The ct party-kill type fires for party members' kills too (it is
			-- the FCT feed, not own-kill credit). Scope like honor-gain: the
			-- named victim must resolve to a dead GUID we own-hit. In a group
			-- there is no involvement fallback — every pull feeds party kills
			-- and "we were fighting" is always true.
			local tC = GetTime and GetTime() or 0
			local ec = ZSBT.Parser and ZSBT.Parser.EventCollector
			local pGuid, rGuid
			if tn then pGuid, rGuid = utNameToProvenDeadGuid(tn, tC) end
			local hitVictim = pGuid ~= nil
			local guid = pGuid or rGuid
			local lastAt = ec and ec._lastOutgoingCombatAt
			local involved = type(lastAt) == "number" and (tC - lastAt) <= 2.5
			local ok = hitVictim or (involved and not guid and not utInGroup())
			if dl >= 4 then
				SafePrint("|cFF00CC66[UT]|r ct PARTYKILL tn=" .. dbgSafe(tn or nil)
					.. " hitV=" .. tostring(hitVictim) .. " fire=" .. tostring(ok))
			end
			if ok then
				FireUT(tn or "Target", "ct")
			end
			return
		end
		if event == "PLAYER_KILLING_BLOW" then
			-- Not a documented event on any client — kept defensively (registration
			-- is pcall-guarded); if it ever fires, it is real kill credit.
			Core._utKillCreditSeen = true
			Core._utKillCreditOnly = true
			local tn = nil
			if ZSBT.IsSafeString and ZSBT.IsSafeString(msg) and msg ~= "" then
				tn = msg
			elseif ZSBT.IsSafeString and ZSBT.IsSafeString(Core._utLastTargetName) and Core._utLastTargetName ~= "" then
				tn = Core._utLastTargetName
			end
			if dl >= 4 then
				SafePrint("|cFF00CC66[UT]|r killingblow tn=" .. dbgSafe(tn or nil))
			end
			FireUT(tn or "Target", "kb")
			return
		end
		if event == "PLAYER_TARGET_CHANGED" then
			-- Compare inside pcall: UnitExists may return a secret under identity
			-- restriction, and comparing a secret throws.
			local okExists, hasT = pcall(function()
				return UnitExists and (UnitExists("target") == true) or false
			end)
			local hasTarget = okExists and hasT == true
			if Core._utTrace then
				SafePrint("|cFF00CC66[UT]|r ptc hasTarget=" .. dbgSafe(hasTarget)
					.. " dead=" .. dbgSafe(Core._utLastTargetDead)
					.. " utGuid=" .. dbgSafe(Core._utLastTargetGUID))
			end

			-- If the player is tab-targeting and switching to a NEW target, do not infer a kill.
			-- Only consider a kill inference when the target is CLEARED (no target).
			if hasTarget then
				Core._utLastTargetSeenAt = GetTime and GetTime() or 0
				local tn = UnitName and UnitName("target")
				if ZSBT.IsSafeString and ZSBT.IsSafeString(tn) and tn ~= "" then
					Core._utLastTargetName = tn
				end
				-- Re-baseline death/GUID state for the new target so the first
				-- UNIT_HEALTH tick can't manufacture a false dead edge carried
				-- over from the previous target (tab-targeting corpses).
				local okD2, d2 = pcall(_secTargetDead)
				Core._utLastTargetDead = okD2 and safeBool(d2) or nil
				local okTg, tg = pcall(UnitGUID, "target")
				Core._utLastTargetGUID = (okTg and type(tg) == "string" and ZSBT.IsSafeString(tg) and tg ~= "") and tg or nil
				if Core._utLastTargetGUID and ZSBT.IsSafeString and ZSBT.IsSafeString(tn) and tn ~= "" then
					Core._utTargetNames = Core._utTargetNames or {}
					Core._utTargetNames[Core._utLastTargetGUID] = { n = tn, at = GetTime and GetTime() or 0 }
				end
				return
			end

			-- Target cleared: can happen on death for some clients.
			local tNow = GetTime and GetTime() or 0
			local lastSeenAge = (Core._utLastTargetSeenAt and (tNow - Core._utLastTargetSeenAt)) or nil
			local ec = ZSBT.Parser and ZSBT.Parser.EventCollector
			local lastAt = ec and ec._lastOutgoingCombatAt
			local lastName = ec and ec._lastOutgoingCombatTargetName
			local outAge = (lastAt and (tNow - lastAt)) or nil
			-- Prefer the name recorded for THIS guid — _utLastTargetName and
			-- _utLastTargetGUID are stamped on different ticks and can desync by
			-- one target under fast switching (mislabeled a kill as "Raid Leader").
			local tn = Core._utLastTargetName
			local recT = Core._utLastTargetGUID and Core._utTargetNames and Core._utTargetNames[Core._utLastTargetGUID]
			if recT and type(recT.n) == "string" and recT.n ~= "" then
				tn = recT.n
			end
			local nameMatch = false
			if ZSBT.IsSafeString and ZSBT.IsSafeString(tn) and ZSBT.IsSafeString(lastName) and tn ~= "" and lastName ~= "" then
				nameMatch = (tn == lastName)
			end
			local lastGuid = ec and ec._lastOutgoingCombatTargetGUID
			local guidCmp = (Core._utLastTargetGUID ~= nil and lastGuid ~= nil)
			-- When both GUIDs are readable, identity is decided by GUID alone —
			-- a mismatch proves a different mob cleared (names can collide on
			-- same-named packs; "Blackrock Outrunner" != "Blackrock Outrunner").
			-- Only when GUIDs can't compare do we fall back to the name match.
			local identityOK = (guidCmp and Core._utLastTargetGUID == lastGuid)
				or (not guidCmp and nameMatch)
			local okAC, inC = pcall(function() return _secAffectingCombat() == true end)
			local inCombat = okAC and inC == true
			if dl >= 4 then
				local wN = (ec and ec._woundAtByGuid and next(ec._woundAtByGuid) ~= nil) and "Y" or "n"
				local oN = (ec and ec._ownAtByGuid and next(ec._ownAtByGuid) ~= nil) and "Y" or "n"
				local dN = (Core._utDiedGuids and next(Core._utDiedGuids) ~= nil) and "Y" or "n"
				SafePrint("|cFF00CC66[UT]|r targetclear lastDead=" .. dbgSafe(Core._utLastTargetDead)
					.. " lastSeenAge=" .. dbgSafe(lastSeenAge)
					.. " outAge=" .. dbgSafe(outAge)
					.. " nameMatch=" .. dbgSafe(nameMatch)
					.. " identityOK=" .. dbgSafe(identityOK)
					.. " combat=" .. dbgSafe(inCombat)
					.. " tg=" .. dbgSafe(Core._utLastTargetGUID)
					.. " wmap=" .. wN .. "/" .. oN
					.. " dmap=" .. dN)
			end
			-- Kill-vs-switch proof: on clients where the target clears instantly
			-- on death (Camelot), a clear can only be a kill if a death witness
			-- corroborates it — either the unit was seen dead at its last health
			-- tick, or a "X dies" chat line (e.g. CHAT_MSG_COMBAT_XP_GAIN's
			-- "X dies, you gain N experience.") recently named it. Otherwise arm
			-- a short-lived candidate that a later witness can still confirm.
			local minGapSec = 0.25
			local sinceLastUt = (Core._utKillLastAt and (tNow - Core._utKillLastAt)) or nil
			local witnessAt = (tn and Core._utDeathWitness and Core._utDeathWitness[tn]) or nil
			local witnessed = (witnessAt ~= nil) and ((tNow - witnessAt) <= 1.5)
			local diedAt = (Core._utLastTargetGUID and Core._utDiedGuids and Core._utDiedGuids[Core._utLastTargetGUID]) or nil
			local guidWitnessed = (diedAt ~= nil) and ((tNow - diedAt) <= 1.5)
			if inCombat and (not sinceLastUt or sinceLastUt >= minGapSec)
				and identityOK
				and outAge and outAge <= 0.90
				and lastSeenAge and lastSeenAge <= 2.0 then
				if Core._utLastTargetDead == true or witnessed or guidWitnessed then
					if witnessed then Core._utDeathWitness[tn] = nil end
					if guidWitnessed then
						if foreignBlowNear(Core._utLastTargetGUID, diedAt) then
							if Core._utTrace or dl >= 4 then
								SafePrint("|cFF00CC66[UT]|r clear-died-veto guid=" .. dbgSafe(Core._utLastTargetGUID))
							end
						else
							FireUT(tn, "clear-died", Core._utLastTargetGUID)
						end
						Core._utDiedGuids[Core._utLastTargetGUID] = nil
					elseif Core._utLastTargetDead == true and not witnessed
						and foreignBlowNear(Core._utLastTargetGUID, tNow) then
						if Core._utTrace or dl >= 4 then
							SafePrint("|cFF00CC66[UT]|r clear-dead-veto guid=" .. dbgSafe(Core._utLastTargetGUID))
						end
					elseif witnessed and Core._utLastTargetDead ~= true
						and utGuidDeadState(Core._utLastTargetGUID) == false then
						-- The cleared target still lives — the witness named a
						-- same-named packmate; this clear was a deselect.
						if Core._utTrace or dl >= 4 then
							SafePrint("|cFF00CC66[UT]|r clear-wit-alive guid=" .. dbgSafe(Core._utLastTargetGUID))
						end
					elseif witnessed and Core._utDeadClaimed
						and type(Core._utDeadClaimed[Core._utLastTargetGUID]) == "number"
						and (tNow - Core._utDeadClaimed[Core._utLastTargetGUID]) <= 8 then
						-- Already announced this victim's death — the witness
						-- is a same-named packmate echo of the claimed corpse.
						if Core._utTrace or dl >= 4 then
							SafePrint("|cFF00CC66[UT]|r clear-wit-dup guid=" .. dbgSafe(Core._utLastTargetGUID))
						end
					elseif witnessed and utInGroup() and Core._utLastTargetDead ~= true then
						-- Group + name-only witness: a party member's kill on
						-- a same-named packmate writes an identical "X dies"
						-- line — the witness alone can't prove OUR target
						-- died. Arm a candidate and wait on the GUID-exact
						-- unitdied-cand confirmation instead.
						if type(tn) == "string" and tn ~= "" then
							Core._utClearCands = Core._utClearCands or {}
							Core._utClearCands[tn] = { guid = Core._utLastTargetGUID, at = tNow }
						end
						if Core._utTrace or dl >= 4 then
							SafePrint("|cFF00CC66[UT]|r clear-wit-ambg tn=" .. dbgSafe(tn))
						end
					elseif witnessed and foreignBlowNear(Core._utLastTargetGUID, witnessAt or tNow) then
						if Core._utTrace or dl >= 4 then
							SafePrint("|cFF00CC66[UT]|r clear-wit-veto guid=" .. dbgSafe(Core._utLastTargetGUID))
						end
					else
						FireUT(tn, witnessed and "clear-witness" or "clear-dead")
					end
				elseif type(tn) == "string" and tn ~= "" then
					Core._utClearCands = Core._utClearCands or {}
					Core._utClearCands[tn] = { guid = Core._utLastTargetGUID, at = tNow }
					if Core._utLastTargetGUID then
						Core._utTargetNames = Core._utTargetNames or {}
						Core._utTargetNames[Core._utLastTargetGUID] = { n = tn, at = tNow }
					end
					if Core._utTrace or dl >= 4 then
						SafePrint("|cFF00CC66[UT]|r clearcand tn=" .. dbgSafe(tn))
					end
				end
			end
			Core._utLastTargetDead = nil
			Core._utLastTargetName = nil
			Core._utLastTargetGUID = nil
			Core._utLastTargetSeenAt = 0
			return
		end

		if event == "UNIT_HEALTH" or event == "UNIT_HEALTH_FREQUENT" then
			if Core._utKillCreditOnly and Core._utKillCreditSeen then
				if dl >= 4 then
					SafePrint(L["|cFF00CC66[UT]|r suppress UNIT_HEALTH (killCreditOnly=true)"])
				end
				return
			end
			local unit = msg
			if unit ~= "target" then
				if (Core._utTrace or dl >= 4) and type(unit) == "string" and unit:sub(1, 9) == "nameplate" then
					Core._utNpSeen = Core._utNpSeen or {}
					if not Core._utNpSeen[unit] then
						Core._utNpSeen[unit] = true
						SafePrint("|cFF00CC66[UT]|r nptick unit=" .. dbgSafe(unit))
					end
					local okD, d = pcall(UnitIsDeadOrGhost, unit)
					if okD and safeBool(d) == true then
						local okG, g = pcall(UnitGUID, unit)
						SafePrint("|cFF00CC66[UT]|r npdead unit=" .. dbgSafe(unit)
							.. " guid=" .. dbgSafe((okG and type(g) == "string") and g or nil))
					end
				end
				return
			end
local okDead, isDead = pcall(_secTargetDead)
			isDead = (okDead and safeBool(isDead)) or nil
			if isDead == nil then return end
			local prevDead = Core._utLastTargetDead
			Core._utLastTargetDead = isDead
			Core._utLastTargetSeenAt = GetTime and GetTime() or 0
			local tn = UnitName and UnitName("target")
			if ZSBT.IsSafeString and ZSBT.IsSafeString(tn) and tn ~= "" then
				Core._utLastTargetName = tn
			end
			local okTg, tg = pcall(UnitGUID, "target")
			local tgSafe = (okTg and type(tg) == "string" and ZSBT.IsSafeString and ZSBT.IsSafeString(tg)) and tg or nil
			if tgSafe and tgSafe ~= "" then
				if (Core._utTrace or dl >= 4) and tgSafe ~= Core._utLastTargetGUID then
					SafePrint("|cFF00CC66[UT]|r guidstamp " .. dbgSafe(tgSafe)
						.. " dead=" .. dbgSafe(isDead))
				end
				Core._utLastTargetGUID = tgSafe
				-- Atomic guid→name map: name resolution for PARTY_KILL victims
				-- must pair the name with the guid it was captured alongside.
				if ZSBT.IsSafeString and ZSBT.IsSafeString(tn) and tn ~= "" then
					Core._utTargetNames = Core._utTargetNames or {}
					Core._utTargetNames[tgSafe] = { n = tn, at = GetTime and GetTime() or 0 }
					local tP = GetTime and GetTime() or 0
					if tP - (Core._utTargetNamesPrune or 0) > 30 then
						Core._utTargetNamesPrune = tP
						for gk, rec in pairs(Core._utTargetNames) do
							if not rec.at or (tP - rec.at) > 60 then Core._utTargetNames[gk] = nil end
						end
					end
				end
			end
			if prevDead == nil then return end
			if prevDead == false and isDead == true then
				local ec = ZSBT.Parser and ZSBT.Parser.EventCollector
				local lastAt = ec and ec._lastOutgoingCombatAt
				local lastName = ec and ec._lastOutgoingCombatTargetName
				local tNow = GetTime and GetTime() or 0
				local age = (lastAt and (tNow - lastAt)) or nil
				local tnSafe = (ZSBT.IsSafeString and ZSBT.IsSafeString(tn))
				local lastSafe = (ZSBT.IsSafeString and ZSBT.IsSafeString(lastName))
				if dl >= 4 then
					local wN = (ec and ec._woundAtByGuid and next(ec._woundAtByGuid) ~= nil) and "Y" or "n"
					local oN = (ec and ec._ownAtByGuid and next(ec._ownAtByGuid) ~= nil) and "Y" or "n"
					SafePrint(L["|cFF00CC66[UT]|r killcheck deadEdge=true"]
						.. " age=" .. dbgSafe(age)
						.. " tn=" .. dbgSafe(tnSafe and tn or nil)
						.. " last=" .. dbgSafe(lastSafe and lastName or nil)
						.. " tg=" .. dbgSafe(Core._utLastTargetGUID)
						.. " wmap=" .. wN .. "/" .. oN)
				end

				-- Attribution:
				-- 1) Best: match the edged unit's GUID to the last outgoing target's GUID.
				-- 2) Match safe target name to last outgoing target name.
				-- 3) Fallback: only when NEITHER identity is readable, rely on a recent outgoing hit.
				--    (A readable GUID that mismatches proves a different mob died — never fire.)
				if lastAt and age and age <= 1.5 then
					local lastGuid = ec and ec._lastOutgoingCombatTargetGUID
					local tguid = Core._utLastTargetGUID
					local guidCmp = (tguid ~= nil and lastGuid ~= nil)
					-- A targeted mob killed by a party member edges dead the
					-- same way — veto when a foreign blow on it is newer than
					-- our last own hit (readable GUID required).
					local vetoed = tguid ~= nil and foreignBlowNear(tguid, tNow)
					if vetoed then
						if Core._utTrace or dl >= 4 then
							SafePrint("|cFF00CC66[UT]|r edge-veto guid=" .. dbgSafe(tguid))
						end
					elseif guidCmp and tguid == lastGuid then
						FireUT(tnSafe and tn or "Target", "edge-guid")
					elseif not guidCmp and tnSafe and tn ~= "" and lastSafe and tn == lastName then
						FireUT(tn, "edge-name")
					elseif not guidCmp and not lastSafe then
						FireUT(tnSafe and tn or "Target", "edge-recency")
					end
				end
			end
			return
		end

		-- Honor-gain credit (restricted contexts only): "X dies, honorable
		-- kill…" names the victim in plain text — a credit-backed announce
		-- that survives secret identity. In the open world these lines keep
		-- falling through to the generic witness path below — unchanged.
		if event == "CHAT_MSG_COMBAT_HONOR_GAIN" and type(msg) == "string" and utRestrictedContext() then
			local tH = GetTime and GetTime() or 0
			local victim = nil
			for _, pat in ipairs(honorNamePats) do
				victim = msg:match(pat)
				if victim then break end
			end
			if type(victim) == "string" and victim ~= "" then
				Core._utDeathWitness = Core._utDeathWitness or {}
				Core._utDeathWitness[victim] = tH
				-- Named honor lines fire for every credited HK — assists on
				-- party members' kills included. Scope: the named victim must
				-- resolve to a GUID we own-hit that actually died in-window
				-- (utNameToProvenDeadGuid); an unresolvable name falls back
				-- to involvement — the same hole the credit pairing carries.
				local ec = ZSBT.Parser and ZSBT.Parser.EventCollector
				local pGuid, rGuid = utNameToProvenDeadGuid(victim, tH)
				local hitVictim = pGuid ~= nil
				local guid = pGuid or rGuid
				local lastAt = ec and ec._lastOutgoingCombatAt
				local involved = type(lastAt) == "number" and (tH - lastAt) <= 2.5
				local ok = hitVictim or (involved and not guid and not utInGroup())
				if Core._utTrace or dl >= 4 then
					SafePrint("|cFF00CC66[UT]|r honor-gain victim=" .. dbgSafe(victim)
						.. " hitV=" .. tostring(hitVictim)
						.. " g=" .. dbgSafe(guid) .. " fire=" .. tostring(ok))
				end
				if ok then
					FireUT(victim, "honor-gain")
				end
			else
				Core._utHonorCreditAt = tH
				if Core._utTrace or dl >= 4 then
					SafePrint("|cFF00CC66[UT]|r honor credit (unnamed)")
				end
			end
			return
		end

		if type(msg) ~= "string" then return end

		local dl = (Addon and Addon.GetDebugLevel and Addon:GetDebugLevel("notifications"))
			or (ZSBT.db and ZSBT.db.profile and ZSBT.db.profile.diagnostics and (ZSBT.db.profile.diagnostics.debugLevel or 0) or 0)
		local msgIsSafe = (not ZSBT.IsSafeString) or (ZSBT.IsSafeString and ZSBT.IsSafeString(msg))
		if (Core._utTrace or dl >= 4) and ZSBT.Addon and ZSBT.Addon.Print then
			local safeMsg = msgIsSafe and msg or "<secret>"
			ZSBT.Addon:Print("|cFF00CC66[UT]|r evt=" .. tostring(event) .. " msg=" .. tostring(safeMsg))
		end
		if not msgIsSafe then return end

		-- Death witness: "X dies, you gain N experience." / "X dies." proves a
		-- named mob actually died. Records a timestamp per name so target-clears
		-- can corroborate kill-vs-switch; also confirms a pending clear
		-- candidate directly when the witness lands after the clear event.
		local wtn = msg:match("^(.-) dies[,%.!]")
		if wtn then
			wtn = wtn:gsub("[%.!]+$", "")
			if wtn ~= "" then
				local tW = GetTime and GetTime() or 0
				Core._utDeathWitness = Core._utDeathWitness or {}
				Core._utDeathWitness[wtn] = tW
				for wn, wt in pairs(Core._utDeathWitness) do
					if (tW - wt) > 5 then Core._utDeathWitness[wn] = nil end
				end
				if Core._utTrace or dl >= 4 then
					SafePrint("|cFF00CC66[UT]|r witness tn=" .. dbgSafe(wtn))
				end
				local cand = Core._utClearCands and Core._utClearCands[wtn]
				if cand and cand.at and (tW - cand.at) <= 1.5 then
					-- The cand armed on a clear with no death evidence — maybe
					-- a deselect — so the witness must prove the CAND'S OWN
					-- guid died. A same-named packmate's death (a co-player's
					-- kill included) writes an identical line; the name-only
					-- confirm survives only where GUID data can't exist, or
					-- the cand never got a guid stamped.
					local cg = cand.guid
					local xpCredited = (event == "CHAT_MSG_COMBAT_XP_GAIN") and not utInGroup()
					local dAt = cg and Core._utDiedGuids and Core._utDiedGuids[cg]
					local guidDead = type(dAt) == "number" and (tW - dAt) <= 1.5 and (tW - dAt) >= -0.5
					local dst = (not guidDead and cg) and utGuidDeadState(cg) or nil
					if dst == true then guidDead = true end
					local claimed = cg and Core._utDeadClaimed and Core._utDeadClaimed[cg]
					claimed = (type(claimed) == "number") and (tW - claimed) <= 8
					if xpCredited or (guidDead and not claimed
						and not foreignBlowNear(cg, dAt or tW)) then
						Core._utClearCands[wtn] = nil
						Core._utDeathWitness[wtn] = nil
						if cg and Core._utDiedGuids then Core._utDiedGuids[cg] = nil end
						if cg then
							Core._utDeadClaimed = Core._utDeadClaimed or {}
							Core._utDeadClaimed[cg] = tW
						end
						FireUT(wtn, "clear-witnessed")
						return
					elseif dst == false then
						-- The cleared unit lives — a deselect, not a kill; the
						-- dead one is a packmate. Fall through so the last-
						-- victim check can still claim an XP-credited kill.
						Core._utClearCands[wtn] = nil
						if Core._utTrace or dl >= 4 then
							SafePrint("|cFF00CC66[UT]|r cand-alive tn=" .. dbgSafe(wtn))
						end
					elseif guidDead then
						if Core._utTrace or dl >= 4 then
							SafePrint("|cFF00CC66[UT]|r cand-veto tn=" .. dbgSafe(wtn)
								.. " claimed=" .. dbgSafe(claimed))
						end
					elseif (not cg or utRestrictedContext()) and not utInGroup() then
						-- Solo with no provable guid (never stamped, or
						-- restricted data): the name confirm is all there is.
						Core._utClearCands[wtn] = nil
						Core._utDeathWitness[wtn] = nil
						FireUT(wtn, "clear-witnessed")
						return
					elseif Core._utTrace or dl >= 4 then
						SafePrint("|cFF00CC66[UT]|r clear-wit-ambg tn=" .. dbgSafe(wtn)
							.. " dst=" .. dbgSafe(dst))
					end
				end
				-- No pending clear: the victim may have died untargeted (e.g. a
				-- dot finishing it while on another mob — no clear event ever
				-- fires for it). If the witness names our last outgoing victim
				-- and the hit was recent, the witness alone is the proof. In a
				-- group the name match isn't enough — same-named packs write
				-- identical lines — so OUR last victim's GUID must be the one
				-- that died.
				local ec = ZSBT.Parser and ZSBT.Parser.EventCollector
				local lName = ec and ec._lastOutgoingCombatTargetName
				local lAt = ec and ec._lastOutgoingCombatAt
				local lAge = lAt and (tW - lAt) or nil
				if ZSBT.IsSafeString and ZSBT.IsSafeString(lName) and lName == wtn
					and lAge and lAge <= 3.0 then
					-- "X dies." fires for EVERY nearby hostile death — a
					-- co-player's kill on a same-named packmate writes the
					-- same line, so name+recency alone can't claim it where
					-- real data exists. Proof, in order: a solo XP-credited
					-- death line (own XP only credits our kills); our last
					-- victim's GUID on the died record or resolving dead on
					-- a unit token — foreign-blow vetoed; and only where
					-- GUID data can't exist (restricted contexts) or no
					-- guid was ever stamped, the legacy name+recency. Our
					-- victim still ALIVE is conclusive against — the dead
					-- one was a packmate.
					local lG = ec._lastOutgoingCombatTargetGUID
					local xpCredited = (event == "CHAT_MSG_COMBAT_XP_GAIN") and not utInGroup()
					local dAt = lG and Core._utDiedGuids and Core._utDiedGuids[lG]
					local guidDead = type(dAt) == "number" and (tW - dAt) <= 1.5 and (tW - dAt) >= -0.5
					local dst = (not guidDead and lG) and utGuidDeadState(lG) or nil
					if dst == true then guidDead = true end
					local claimed = lG and Core._utDeadClaimed and Core._utDeadClaimed[lG]
					claimed = (type(claimed) == "number") and (tW - claimed) <= 8
					if xpCredited then
						Core._utDeathWitness[wtn] = nil
						if lG and Core._utDiedGuids then Core._utDiedGuids[lG] = nil end
						if lG then
							Core._utDeadClaimed = Core._utDeadClaimed or {}
							Core._utDeadClaimed[lG] = tW
						end
						FireUT(wtn, "witness")
					elseif dst == false then
						if Core._utTrace or dl >= 4 then
							SafePrint("|cFF00CC66[UT]|r witness-packmate tn=" .. dbgSafe(wtn)
								.. " lG=" .. dbgSafe(lG))
						end
					elseif guidDead and not claimed and not foreignBlowNear(lG, dAt or tW) then
						Core._utDeathWitness[wtn] = nil
						if lG and Core._utDiedGuids then Core._utDiedGuids[lG] = nil end
						Core._utDeadClaimed = Core._utDeadClaimed or {}
						Core._utDeadClaimed[lG] = tW
						FireUT(wtn, "witness")
					elseif guidDead then
						if Core._utTrace or dl >= 4 then
							SafePrint("|cFF00CC66[UT]|r witness-veto tn=" .. dbgSafe(wtn)
								.. " claimed=" .. dbgSafe(claimed))
						end
					elseif (not lG or utRestrictedContext()) and not utInGroup() then
						-- No provable guid and solo: name+recency is all
						-- there is (instances/BGs carry secret data).
						Core._utDeathWitness[wtn] = nil
						FireUT(wtn, "witness")
					elseif Core._utTrace or dl >= 4 then
						SafePrint("|cFF00CC66[UT]|r witness-ambg tn=" .. dbgSafe(wtn)
							.. " lG=" .. dbgSafe(lG) .. " dst=" .. dbgSafe(dst))
					end
					return
				end
			end
		end

		local function extractTarget(m)
			if type(m) ~= "string" then return nil end
			local t = m:match(L["You have slain (.+)"])
			if t then
				t = t:gsub("[!.]+$", "")
				return t
			end
			t = m:match(L["You have killed (.+)"])
			if t then
				t = t:gsub("[!.]+$", "")
				return t
			end
			return nil
		end

		local target = extractTarget(msg)
		if not target then return end
		FireUT(target, "chat")
	end)
end

------------------------------------------------------------------------
-- Level Up frame: a dedicated host frame for the level-up display. Not a
-- scroll area — the headline animates in place and the stat line is
-- Static beneath it. Unlockable/movable/resizable like the resource
-- counter frames; display events parent to it so text follows the frame.
------------------------------------------------------------------------
local LEVELUP_FRAME_DEFAULTS = { xOffset = 10, yOffset = 289, width = 340, height = 110 }

function ZSBT.LevelUpFrameConfig()
	local p = ZSBT.db and ZSBT.db.profile
	if not p then return nil end
	if type(p.levelUpFrame) ~= "table" then p.levelUpFrame = {} end
	local f = p.levelUpFrame
	for k, v in pairs(LEVELUP_FRAME_DEFAULTS) do
		if f[k] == nil then f[k] = v end
	end
	return f
end

local function LevelUpEditUnlocked()
	return (ZSBT.IsScrollAreasUnlocked and ZSBT.IsScrollAreasUnlocked())
		or ZSBT._levelUpUnlocked == true
end

function ZSBT.IsLevelUpUnlocked()
	return ZSBT._levelUpUnlocked == true
end

function ZSBT.ToggleLevelUpUnlock()
	ZSBT._levelUpUnlocked = not (ZSBT._levelUpUnlocked == true)
	if Core and Core.EnsureLevelUpFrame then Core:EnsureLevelUpFrame() end
	if ZSBT.RefreshLevelUpFrame then ZSBT.RefreshLevelUpFrame() end
end

local function SetLevelUpBorder(frame, on)
	if on then
		if not frame._luBorder then
			local edges = {}
			for _, e in ipairs({
				{ "TOPLEFT", "TOPRIGHT", 1, -1, -1, -3 },
				{ "BOTTOMLEFT", "BOTTOMRIGHT", 1, 3, -1, 1 },
				{ "TOPLEFT", "BOTTOMLEFT", 1, -1, 3, 1 },
				{ "TOPRIGHT", "BOTTOMRIGHT", -3, -1, -1, 1 },
			}) do
				local t = frame:CreateTexture(nil, "OVERLAY")
				t:SetColorTexture(1, 0.82, 0, 0.9)
				t:SetPoint("TOPLEFT", frame, e[1], e[3], e[4])
				t:SetPoint("BOTTOMRIGHT", frame, e[2], e[5], e[6])
				t:Hide()
				edges[#edges + 1] = t
			end
			frame._luBorder = edges
		end
		for _, t in ipairs(frame._luBorder) do t:Show() end
	elseif frame._luBorder then
		for _, t in ipairs(frame._luBorder) do t:Hide() end
	end
end

function ZSBT.RefreshLevelUpFrame()
	local f = Core and Core._levelUpHostFrame
	if not f then return end
	local c = ZSBT.LevelUpFrameConfig()
	if not c then return end
	f:ClearAllPoints()
	f:SetPoint("CENTER", UIParent, "CENTER", c.xOffset, c.yOffset)
	f:SetSize(c.width, c.height)
end

function Core:EnsureLevelUpFrame()
	if self._levelUpHostFrame then return self._levelUpHostFrame end
	local cfg = ZSBT.LevelUpFrameConfig() or LEVELUP_FRAME_DEFAULTS
	local frame = CreateFrame("Frame", "ZSBT_LevelUpFrame", UIParent)
	self._levelUpHostFrame = frame
	frame:SetSize(cfg.width, cfg.height)
	frame:SetPoint("CENTER", UIParent, "CENTER", cfg.xOffset, cfg.yOffset)
	frame:SetFrameStrata("HIGH")
	frame:SetClampedToScreen(true)

	local label = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	label:SetPoint("TOP", frame, "TOP", 0, -2)
	label:SetText(L["Level Up"])
	label:SetTextColor(1, 0.82, 0, 0.9)
	label:Hide()
	frame._luLabel = label

	frame:SetResizable(true)
	if frame.SetResizeBounds then frame:SetResizeBounds(120, 40, 800, 400) end
	local grip = CreateFrame("Button", nil, frame)
	grip:SetSize(16, 16)
	grip:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -2, 2)
	grip:SetFrameLevel(frame:GetFrameLevel() + 5)
	grip:EnableMouse(true)
	local gripTex = grip:CreateTexture(nil, "OVERLAY")
	gripTex:SetAllPoints(grip)
	gripTex:SetTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
	grip:Hide()
	frame._luGrip = grip
	grip:SetScript("OnMouseDown", function(_, button)
		if button ~= "LeftButton" or not LevelUpEditUnlocked() then return end
		frame:StartSizing("BOTTOMRIGHT")
	end)
	grip:SetScript("OnMouseUp", function(_, button)
		if button ~= "LeftButton" then return end
		frame:StopMovingOrSizing()
		if not LevelUpEditUnlocked() then return end
		local w = math.floor((frame:GetWidth() or 0) + 0.5)
		local h = math.floor((frame:GetHeight() or 0) + 0.5)
		local c = ZSBT.LevelUpFrameConfig()
		if c then
			c.width = math.max(120, math.min(800, w))
			c.height = math.max(40, math.min(400, h))
		end
		LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
	end)

	frame:SetMovable(true)
	frame:RegisterForDrag("LeftButton")
	frame:SetScript("OnDragStart", function(self)
		if LevelUpEditUnlocked() then self:StartMoving() end
	end)
	frame:SetScript("OnDragStop", function(self)
		self:StopMovingOrSizing()
		if not LevelUpEditUnlocked() then return end
		local cx, cy = self:GetCenter()
		local ucx, ucy = UIParent:GetCenter()
		local c = ZSBT.LevelUpFrameConfig()
		if not c or not cx then return end
		c.xOffset = math.floor(cx - ucx + 0.5)
		c.yOffset = math.floor(cy - ucy + 0.5)
		LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
	end)

	C_Timer.NewTicker(0.5, function()
		local unl = LevelUpEditUnlocked()
		if unl ~= frame._luMouseOn then
			frame._luMouseOn = unl
			frame:EnableMouse(unl == true)
			SetLevelUpBorder(frame, unl == true)
			if frame._luGrip then
				if unl then frame._luGrip:Show() else frame._luGrip:Hide() end
			end
			if frame._luLabel then
				if unl then frame._luLabel:Show() else frame._luLabel:Hide() end
			end
		end
	end)

	frame:Show()
	return frame
end

-- Virtual scroll-area config for the level-up display: geometry comes from
-- the movable frame; the fixed fields keep every event in place — the
-- headline's crit animation plays at its anchor and everything else is
-- Static, so nothing ever scrolls.
function Core:_levelUpAreaConfig()
	local c = ZSBT.LevelUpFrameConfig() or LEVELUP_FRAME_DEFAULTS
	return {
		xOffset = c.xOffset,
		yOffset = c.yOffset,
		width = c.width,
		height = c.height,
		alignment = "Center",
		direction = "Up",
		animation = "Static",
		animSpeed = 1.0,
	}
end

------------------------------------------------------------------------
-- Level Up Notification
-- PLAYER_LEVEL_UP -> template notification (optional crit styling + per-
-- category LSM sound). Optionally dims the stock level-up toast so only
-- ours shows.
------------------------------------------------------------------------
function Core:InitLevelUpNotifier()
	if self._levelUpFrame then return end
	local f = CreateFrame("Frame")
	self._levelUpFrame = f

	local function safeNum(v)
		if type(v) ~= "number" then return nil end
		if ZSBT.IsSafeNumber and not ZSBT.IsSafeNumber(v) then return nil end
		return v
	end

	local function gainsText(hp, power, str, agi, sta, int)
		local powerName
		if type(UnitPowerType) == "function" then
			local ok, _, token = pcall(UnitPowerType, "player")
			powerName = ok and type(token) == "string" and _G[token] or nil
		end
		local parts = {}
		local function add(n, name)
			local v = safeNum(n)
			if v and v > 0 and type(name) == "string" and name ~= "" then
				parts[#parts + 1] = string.format("+%d %s", v, name)
			end
		end
		add(hp, HEALTH)
		add(power, powerName)
		add(str, SPELL_STAT1_NAME)
		add(agi, SPELL_STAT2_NAME)
		add(sta, SPELL_STAT3_NAME)
		add(int, SPELL_STAT4_NAME)
		return table.concat(parts, "  ·  ")
	end

	pcall(f.RegisterEvent, f, "PLAYER_LEVEL_UP")
	f:SetScript("OnEvent", function(_, _, level, hp, power, talents, _, str, agi, sta, int)
		if not self:IsNotificationCategoryEnabled("levelUp") then return end
		local lvl = safeNum(level)
		if not lvl then return end
		local tp = safeNum(talents)
		local ctx = {
			e = lvl,
			a = gainsText(hp, power, str, agi, sta, int),
			t = (tp and tp > 0) and ((tp == 1) and L["1 new talent point"]
				or string.format(L["%d new talent points"], tp)) or "",
			p = UnitName("player"),
		}
		self:EmitNotificationTemplate("levelUp", L["Level %e!"], ctx, nil, self:_levelUpEmitMeta())
		self:_levelUpEmitStats(ctx)
		if self.CheckLevelUpToast then self:CheckLevelUpToast() end
	end)

	-- The toast manager re-animates alpha and rotates toasts without hiding,
	-- so a level-up toast must be re-checked every frame the manager is shown.
	local LEVEL_TOAST = Enum and Enum.EventToastEventType and Enum.EventToastEventType.LevelUp
	local toastWatch = CreateFrame("Frame")
	function Core:CheckLevelUpToast()
		local m = _G.EventToastManagerFrame
		if type(m) ~= "table" then return end
		local conf = self:GetNotificationPerTypeConfig("levelUp")
		local want = LEVEL_TOAST ~= nil
			and self:IsNotificationCategoryEnabled("levelUp")
			and (conf == nil or conf.hideToast ~= false)
			and m:IsShown() or false
		if want then
			local t = m.currentDisplayingToast
			local info = type(t) == "table" and t.toastInfo
			want = type(info) == "table" and info.eventType == LEVEL_TOAST
		end
		if want then m:SetAlpha(0) end
		if want ~= self._levelUpToastBlanked then
			self._levelUpToastBlanked = want and true or false
			if not want then m:SetAlpha(1) end
			m:EnableMouse(not want)
		end
	end
	local tm = _G.EventToastManagerFrame
	if type(tm) == "table" and tm.HookScript then
		tm:HookScript("OnShow", function()
			toastWatch:SetScript("OnUpdate", function() Core:CheckLevelUpToast() end)
			Core:CheckLevelUpToast()
		end)
		tm:HookScript("OnHide", function()
			toastWatch:SetScript("OnUpdate", nil)
			Core:CheckLevelUpToast()
		end)
	end
end

function Core:_levelUpEmitMeta()
	local conf = self:GetNotificationPerTypeConfig("levelUp")
	-- forcedDuration is the leaf's Display Duration; it governs both the
	-- headline animation and the stat line's time on screen.
	local dur = tonumber(conf and conf.duration) or 3
	if conf ~= nil and conf.crit == false then
		-- Plain fallback: still pins above the stat line (lane 0) so the
		-- pair keeps its stacked layout instead of colliding on lane 0.
		return { forcedDuration = dur, staticLane = 1, centered = true }
	end
	-- critSizeFromScale keeps Display_Decide from filling critSize with the
	-- global crit font size, so the leaf's Scale always multiplies the
	-- (overridden or area) font size instead of being replaced by it.
	-- critYOffset lifts the headline a touch so the pinned stat line
	-- beneath centers the pair in the area.
	-- Flip/SlideLeft/DropSlam are the level-up-only animations;
	-- critAnimExplicit keeps Display_Decide's forceCritsInline flattening
	-- from overriding the choice.
	local meta = { isCrit = true, critSizeFromScale = true, critYOffset = 10,
		forcedDuration = dur, critAnim = "Flip", critAnimExplicit = true,
		centered = true }
	if type(conf) == "table" then
		if conf.critAnim == "SlideLeft" or conf.critAnim == "DropSlam"
			or conf.critAnim == "Flip" then
			meta.critAnim = conf.critAnim
		end
		meta.critScale = tonumber(conf.critScale) or 1.5
		meta.critFxIntensity = tonumber(conf.critIntensity) or 1
		local style = conf.style
		if type(style) == "table" and style.fontOverride == true then
			local LSM = LibStub and LibStub("LibSharedMedia-3.0", true)
			local faceKey = style.fontFace
			if LSM and type(faceKey) == "string" and faceKey ~= "" then
				local fetched = LSM:Fetch("font", faceKey)
				if fetched then meta.critFace = fetched end
			end
			local outlineKey = style.fontOutline
			if type(outlineKey) == "string" and ZSBT.OUTLINE_STYLES and ZSBT.OUTLINE_STYLES[outlineKey] ~= nil then
				meta.critOutline = ZSBT.OUTLINE_STYLES[outlineKey]
			end
		end
	end
	return meta
end

-- Stat gains line: emits the gain summary (+ talent points) as a plain
-- Static event pinned to the bottom lane of the level-up frame at regular
-- font size — never crit-styled, never animated. It sits beneath the
-- headline and fades when the display duration ends.
function Core:_levelUpEmitStats(ctx, preview)
	local conf = self:GetNotificationPerTypeConfig("levelUp")
	if conf ~= nil and conf.statsLine == false then return end
	ctx = type(ctx) == "table" and ctx or {}
	local parts = {}
	if type(ctx.a) == "string" and ctx.a ~= "" then parts[#parts + 1] = ctx.a end
	if type(ctx.t) == "string" and ctx.t ~= "" then parts[#parts + 1] = ctx.t end
	local text = table.concat(parts, "    ")
	if text == "" then return end
	local meta = {
		noSound = true,
		staticLane = 0,
		centered = true,
		forcedDuration = tonumber(conf and conf.duration) or 3,
	}
	if preview then meta.preview = true end
	self:EmitNotification(text, nil, "levelUp", meta)
end

function Core:PreviewLevelUp()
	local lvl = 2
	if type(UnitLevel) == "function" then
		local ok, v = pcall(UnitLevel, "player")
		if ok and type(v) == "number" and (not ZSBT.IsSafeNumber or ZSBT.IsSafeNumber(v)) then
			lvl = v + 1
		end
	end
	local meta = self:_levelUpEmitMeta() or {}
	meta.preview = true
	local ctx = {
		e = lvl,
		a = "+18 " .. (HEALTH or "Health") .. "  ·  +2 " .. (SPELL_STAT1_NAME or "Strength"),
		t = L["1 new talent point"],
		p = UnitName("player"),
	}
	self:EmitNotificationTemplate("levelUp", L["Level %e!"], ctx, nil, meta)
	self:_levelUpEmitStats(ctx, true)
end

-- /zsbt utprobe — dump readability of the unit APIs the kill announcer relies
-- on, so we can see what the current client/state actually exposes (e.g. in
-- combat on Camelot where names may be secret but GUIDs readable).
function Core:RunUTProbe()
	local function stat(label, fn)
		local ok, v = pcall(fn)
		if not ok then return label .. "=<error>" end
		if v == nil then return label .. "=nil" end
		if type(v) == "string" and ZSBT.IsSafeString and not ZSBT.IsSafeString(v) then
			return label .. "=<secret>"
		end
		if type(v) == "number" and ZSBT.IsSafeNumber and not ZSBT.IsSafeNumber(v) then
			return label .. "=<secret>"
		end
		return label .. "=" .. tostring(v)
	end
	local parts = {
		stat("combat", function() return UnitAffectingCombat("player") end),
		stat("exists", function() return UnitExists("target") end),
		stat("name", function() return UnitName("target") end),
		stat("guid", function() return UnitGUID("target") end),
		stat("dead", function() return UnitIsDeadOrGhost("target") end),
		stat("hp", function() return UnitHealth("target") end),
		stat("hpmax", function() return UnitHealthMax("target") end),
	}
	if ZSBT and ZSBT.Addon and ZSBT.Addon.Print then
		ZSBT.Addon:Print("UT probe: " .. table.concat(parts, "  "))
	end
end

function Core:IsNotificationCategoryEnabled(category)
	if type(category) ~= "string" or category == "" then return true end
	local p = ZSBT.db and ZSBT.db.profile
	local n = p and p.notifications
	local v = n and n[category]
	if v == nil then return true end
	return v ~= false
end

function Core:GetNotificationScrollArea(category)
	local p = ZSBT.db and ZSBT.db.profile
	local routing = p and p.notificationsRouting
	local area = routing and routing[category] or nil
	if type(area) ~= "string" or area == "" then
		area = "Notifications"
	end
	local scrollAreas = p and p.scrollAreas
	if type(scrollAreas) ~= "table" or type(scrollAreas[area]) ~= "table" then
		area = "Notifications"
	end
	return area
end

function Core:EmitInterruptAlert(text, category, ctx)
	if category and not self:IsNotificationCategoryEnabled(category) then
		return
	end
	pcall(function()
		local LibStub = _G.LibStub
		if not LibStub or type(LibStub.GetLibrary) ~= "function" then return end
		local lcp = LibStub:GetLibrary("LibCombatPulse-1.0", true)
		if not (lcp and lcp.Emit) then return end
		ctx = type(ctx) == "table" and ctx or {}
		local kind = (category == "interrupts") and "interrupt" or ((category == "caststops") and "cast_stop" or nil)
		if not kind then return end
		local et = (category == "interrupts") and "INTERRUPT" or ((category == "caststops") and "CAST_STOP" or "INTERRUPT")
		lcp:Emit({
			kind = kind,
			eventType = et,
			direction = "outgoing",
			spellId = tonumber(self._lastStopperSpellId),
			spellName = ctx.s,
			targetName = ctx.t,
			timestamp = (GetTime and GetTime()) or 0,
			confidence = "HIGH",
		})
	end)
	local p = ZSBT.db and ZSBT.db.profile
	local conf = p and p.interruptAlerts
	local area = (conf and type(conf.scrollArea) == "string" and conf.scrollArea ~= "") and conf.scrollArea or nil
	if not area then
		area = (type(category) == "string" and category ~= "" and self.GetNotificationScrollArea) and self:GetNotificationScrollArea(category) or "Notifications"
	end
	local scrollAreas = p and p.scrollAreas
	if type(scrollAreas) ~= "table" or type(scrollAreas[area]) ~= "table" then
		area = "Notifications"
	end
	local color = (conf and type(conf.color) == "table") and conf.color or nil
	if type(color) ~= "table" then
		color = { r = 1.0, g = 0.6, b = 0.0 }
	end
	local meta = { kind = "notification" }
	if conf and conf.fontOverride == true then
		meta.spellFontOverride = true
		meta.spellFontFace = (type(conf.fontFace) == "string" and conf.fontFace ~= "") and conf.fontFace or nil
		meta.spellFontOutline = (type(conf.fontOutline) == "string" and conf.fontOutline ~= "") and conf.fontOutline or nil
		meta.spellFontSize = tonumber(conf.fontSize)
	end

	if conf and conf.soundEnabled == true and ZSBT.PlayLSMSound then
		local soundKey = conf.sound
		if type(soundKey) == "string" and soundKey ~= "" and soundKey ~= "None" then
			ZSBT.PlayLSMSound(soundKey)
		end
	end

	pcall(function()
		if not (conf and conf.chatEnabled == true) then return end
		-- Announce only for true interrupts by default.
		if category ~= "interrupts" then return end
		if type(conf.chatTemplate) ~= "string" or conf.chatTemplate == "" then return end
		ctx = type(ctx) == "table" and ctx or {}
		local pName = tostring(ctx.p or (UnitName and UnitName("player")) or "")
		local sName = tostring(ctx.s or "")
		local tName = tostring(ctx.t or "")
		local msg = conf.chatTemplate
		msg = msg:gsub("%%p", pName)
		msg = msg:gsub("%%s", sName)
		msg = msg:gsub("%%t", tName)
		-- Ensure final message is safe before sending.
		if ZSBT.IsSafeString and not ZSBT.IsSafeString(msg) then return end
		-- Use local chat output instead of SendChatMessage (protected).
		if DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.AddMessage then
			DEFAULT_CHAT_FRAME:AddMessage(msg)
		elseif ChatFrame1 and ChatFrame1.AddMessage then
			ChatFrame1:AddMessage(msg)
		elseif ZSBT and ZSBT.Addon and ZSBT.Addon.Print then
			ZSBT.Addon:Print(msg)
		end
	end)

	if ZSBT.DisplayText then
		ZSBT.DisplayText(area, text, color, meta)
	elseif self.Display and self.Display.Emit then
		self.Display:Emit(area, text, color, meta)
	end
end

function Core:EmitNotificationTemplate(category, fallbackTpl, ctx, fallbackColor, extraMeta)
	if category and not self:IsNotificationCategoryEnabled(category)
		and not (type(extraMeta) == "table" and extraMeta.preview) then
		return
	end
	local p = ZSBT.db and ZSBT.db.profile
	local t = p and p.notificationsTemplates
	local tpl = (t and type(t[category]) == "string" and t[category] ~= "") and t[category] or fallbackTpl
	if type(tpl) ~= "string" or tpl == "" then return end
	ctx = type(ctx) == "table" and ctx or {}
	local function coerceSafe(v)
		if type(v) ~= "string" then v = tostring(v or "") end
		if ZSBT.IsSafeString and not ZSBT.IsSafeString(v) then
			return "<secret>"
		end
		return v
	end
	local out = tpl
	out = out:gsub("%%e", coerceSafe(ctx.e))
	out = out:gsub("%%a", coerceSafe(ctx.a))
	out = out:gsub("%%t", coerceSafe(ctx.t))
	out = out:gsub("%%s", coerceSafe(ctx.s))
	out = out:gsub("%%p", coerceSafe(ctx.p))
	if out and out ~= "" then
		self:EmitNotification(out, fallbackColor, category, extraMeta)
	end
end

function Core:GetNotificationPerTypeConfig(category)
	local p = ZSBT.db and ZSBT.db.profile
	local nt = p and p.notificationsPerType
	local conf = nt and nt[category]
	return type(conf) == "table" and conf or nil
end

function Core:EmitNotification(text, color, category, extraMeta)
	if category and not self:IsNotificationCategoryEnabled(category)
		and not (type(extraMeta) == "table" and extraMeta.preview) then
		return
	end
	-- Optional level-up delay: let the client stinger/sounds settle before our
	-- display and sound fire. Headline and stats emits both pass through here
	-- with the same delay, so ordering is preserved. Previews fire instantly.
	-- _levelUpDelayed marks the deferred re-entry so it can't reschedule itself.
	if category == "levelUp"
		and not (type(extraMeta) == "table" and (extraMeta.preview == true or extraMeta._levelUpDelayed == true)) then
		local luConf = self.GetNotificationPerTypeConfig and self:GetNotificationPerTypeConfig("levelUp")
		local delay = luConf and tonumber(luConf.delay) or 0
		if delay > 0 and C_Timer and C_Timer.After then
			local reMeta = {}
			if type(extraMeta) == "table" then
				for k, v in pairs(extraMeta) do reMeta[k] = v end
			end
			reMeta._levelUpDelayed = true
			C_Timer.After(delay, function()
				self:EmitNotification(text, color, category, reMeta)
			end)
			return
		end
	end
	if category == "interrupts" or category == "caststops" then
		local area = "Notifications"
		if type(category) == "string" and category ~= "" and self.GetNotificationScrollArea then
			area = self:GetNotificationScrollArea(category)
		end
		local imeta = { kind = "notification", category = category }
		if type(extraMeta) == "table" then
			for k, v in pairs(extraMeta) do imeta[k] = v end
		end
		if ZSBT.DisplayText then
			ZSBT.DisplayText(area, text, color, imeta)
		elseif self.Display and self.Display.Emit then
			self.Display:Emit(area, text, color, imeta)
		end
		return
	end
	local area = "Notifications"
	if type(category) == "string" and category ~= "" and self.GetNotificationScrollArea then
		area = self:GetNotificationScrollArea(category)
	end
	local meta = { kind = "notification", category = category }
	local finalColor = color
	local conf = type(category) == "string" and category ~= "" and self.GetNotificationPerTypeConfig and self:GetNotificationPerTypeConfig(category) or nil
	if conf then
		local style = conf.style
		if type(style) == "table" then
			if type(style.color) == "table" and type(style.color.r) == "number" then
				finalColor = style.color
			end
			if style.fontOverride == true then
				meta.spellFontOverride = true
				meta.spellFontFace = (type(style.fontFace) == "string" and style.fontFace ~= "") and style.fontFace or nil
				meta.spellFontOutline = (type(style.fontOutline) == "string" and style.fontOutline ~= "") and style.fontOutline or nil
				meta.spellFontSize = tonumber(style.fontSize)
			end
		end
		local sconf = conf.sound
		-- Secret-visibility gated emits may resolve to hidden; sound can't be
		-- gated natively, so silence it on that path.
		local visGated = type(extraMeta) == "table" and extraMeta.auraVisibility ~= nil
		local noSound = type(extraMeta) == "table" and extraMeta.noSound == true
		-- Level-up can request a short window where the Leave Combat sound is
		-- skipped entirely (regen often ends a beat after PLAYER_LEVEL_UP).
		local lcSuppressed = category == "leaveCombat"
			and type(self._suppressLeaveCombatSoundUntil) == "number"
			and (GetTime() or 0) < self._suppressLeaveCombatSoundUntil
		if type(sconf) == "table" and sconf.enabled == true and ZSBT.PlayLSMSound and not visGated and not noSound and not lcSuppressed then
			local soundKey = sconf.soundKey
			if type(soundKey) == "string" and soundKey ~= "" and soundKey ~= "None" then
				local handle = ZSBT.PlayLSMSound(soundKey)
				if category == "enterCombat" then
					self._enterCombatSoundHandle = handle
				elseif category == "leaveCombat" then
					self._leaveCombatSoundHandle = handle
				end
			end
		end
	end
	if type(extraMeta) == "table" then
		for k, v in pairs(extraMeta) do meta[k] = v end
	end
	if category == "levelUp" then
		area = "Level Up"
		meta.hostFrame = self:EnsureLevelUpFrame()
		meta.areaConfig = self:_levelUpAreaConfig()
		-- "Stop combat sounds": kill any Enter/Leave Combat notification sound
		-- still playing, and suppress a Leave Combat sound that hasn't fired yet
		-- (PLAYER_REGEN_ENABLED can land a beat after the level-up).
		if conf and type(conf.sound) == "table" and conf.sound.stopCombatSounds == true
			and not (type(extraMeta) == "table" and extraMeta.preview == true) then
			self._suppressLeaveCombatSoundUntil = (GetTime and GetTime() or 0) + 4
			if self._leaveCombatSoundHandle and StopSound then
				pcall(function() StopSound(self._leaveCombatSoundHandle) end)
			end
			self._leaveCombatSoundHandle = nil
			if self._enterCombatSoundHandle and StopSound then
				pcall(function() StopSound(self._enterCombatSoundHandle) end)
			end
			self._enterCombatSoundHandle = nil
		end
	end
	if ZSBT.DisplayText then
		ZSBT.DisplayText(area, text, finalColor, meta)
	elseif self.Display and self.Display.Emit then
		self.Display:Emit(area, text, finalColor, meta)
	end
end

function Core:EmitBuffNotification(spellID, text, color, category, extraMeta)
	if category and not self:IsNotificationCategoryEnabled(category) then
		return
	end
	if category == "interrupts" or category == "caststops" then
		local area = "Notifications"
		if type(category) == "string" and category ~= "" and self.GetNotificationScrollArea then
			area = self:GetNotificationScrollArea(category)
		end
		local bmeta = { kind = "notification" }
		if type(extraMeta) == "table" then
			for k, v in pairs(extraMeta) do bmeta[k] = v end
		end
		if ZSBT.DisplayText then
			ZSBT.DisplayText(area, text, color, bmeta)
		elseif self.Display and self.Display.Emit then
			self.Display:Emit(area, text, color, bmeta)
		end
		return
	end
	local area = "Notifications"
	if type(category) == "string" and category ~= "" and self.GetNotificationScrollArea then
		area = self:GetNotificationScrollArea(category)
	end
	local meta = { kind = "notification" }
	local finalColor = color
	local conf = type(category) == "string" and category ~= "" and self.GetNotificationPerTypeConfig and self:GetNotificationPerTypeConfig(category) or nil
	if conf then
		local style = conf.style
		if type(style) == "table" then
			if type(style.color) == "table" and type(style.color.r) == "number" then
				finalColor = style.color
			end
			if style.fontOverride == true then
				meta.spellFontOverride = true
				meta.spellFontFace = (type(style.fontFace) == "string" and style.fontFace ~= "") and style.fontFace or nil
				meta.spellFontOutline = (type(style.fontOutline) == "string" and style.fontOutline ~= "") and style.fontOutline or nil
				meta.spellFontSize = tonumber(style.fontSize)
			end
		end
		local sconf = conf.sound
		-- Secret-visibility gated emits may resolve to hidden; sound can't be
		-- gated natively, so silence it on that path.
		local visGated = type(extraMeta) == "table" and extraMeta.auraVisibility ~= nil
		if type(sconf) == "table" and sconf.enabled == true and ZSBT.PlayLSMSound and not visGated then
			local soundKey = sconf.soundKey
			if type(soundKey) == "string" and soundKey ~= "" and soundKey ~= "None" then
				ZSBT.PlayLSMSound(soundKey)
			end
		end
	end
	if type(extraMeta) == "table" then
		for k, v in pairs(extraMeta) do meta[k] = v end
	end
	if ZSBT.DisplayText then
		ZSBT.DisplayText(area, text, finalColor, meta)
	elseif self.Display and self.Display.Emit then
		self.Display:Emit(area, text, finalColor, meta)
	end
end
------------------------------------------------------------------------
-- Buff / Debuff Tracking
-- Watches UNIT_AURA on "player" for buff gains and fades.
-- Tracks by NAME (not spellId) for Midnight dungeon compatibility
-- where spellId may be tainted/secret.
------------------------------------------------------------------------
Core._trackedAuraNames = {}  -- [name] = true (currently active)
Core._auraInstanceMap = {}   -- [auraInstanceID] = name
Core._auraInstanceSpellIDs = {} -- [auraInstanceID] = spellID (helpful auras only)
Core._auraInstanceHarmfulSpellIDs = {} -- [auraInstanceID] = spellID (harmful auras only)
Core._auraInstanceIsHarmful = {} -- [auraInstanceID] = boolean
Core._recentBuffStats = nil   -- runtime-only: [spellID] = { count=N, lastSeen=ts }
Core._recentDebuffStats = nil -- runtime-only: [spellID] = { count=N, lastSeen=ts }
Core._auraReadAt = nil          -- last readable UNIT_AURA payload (combat-text dedup)
Core._lastUnreadAuraAt = nil    -- last secret/unreadable UNIT_AURA payload (recast pairing)
Core._auraInstanceExpires = Core._auraInstanceExpires or {} -- [instanceID] = expirationTime
Core._buffSpellCache = Core._buffSpellCache or {}           -- [spellID] = { name=, icon= }
Core._pendingBuffCast = nil     -- { spell=, at= } awaiting an unreadable aura update
Core._lastCastSpellId = nil
Core._lastCastAt = nil

function Core:InitBuffTracking()
    if self._buffFrame then return end
    self._buffFrame = CreateFrame("Frame")
    self._buffFrame:RegisterUnitEvent("UNIT_AURA", "player")
	pcall(function() self._buffFrame:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player") end)
    self._buffFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
    self._buffFrame:RegisterEvent("ZONE_CHANGED_NEW_AREA")
    self._buffFrame:RegisterEvent("PLAYER_REGEN_DISABLED")
    self._buffFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
    -- COMBAT_TEXT_UPDATE carries SPELL_AURA_* notices that remain visible
    -- when UNIT_AURA payloads go secret in combat. Not present on all clients.
    pcall(function()
        if C_EventUtils and C_EventUtils.IsEventValid and not C_EventUtils.IsEventValid("COMBAT_TEXT_UPDATE") then return end
        self._buffFrame:RegisterEvent("COMBAT_TEXT_UPDATE")
    end)
    self._buffFrame:SetScript("OnEvent", function(_, event, unit, ...)
		local _perf = ZSBT.Perf
		local _pt0 = _perf and _perf.on and _perf.t()
        local info = ...
		if event == "PLAYER_ENTERING_WORLD" then
			-- On login/reload: populate tracking tables without clearing
			-- Mark auras seen during init to suppress their notifications later
			Core._auraInitSeq = (tonumber(Core._auraInitSeq) or 0) + 1
			local auraInitSeq = Core._auraInitSeq
			Core._auraInitInProgress = true
			Core._aurasSeenDuringInit = {}
			Core._auraGracePeriodUntil = 0
			-- Immediate scan to capture current auras before any removal happens
			-- Deferred by 0.1s to let the game fully load auras
			C_Timer.After(0.1, function()
				local dl = (Addon and Addon.GetDebugLevel and Addon:GetDebugLevel("core"))
					or (ZSBT.db and ZSBT.db.profile and ZSBT.db.profile.diagnostics and (ZSBT.db.profile.diagnostics.debugLevel or 0) or 0)
				if dl >= 4 then
					if Addon and Addon.Dbg then
						Addon:Dbg("core", 4, "[AURA] PEW deferred scan masterEnabled=" .. tostring(Core:IsMasterEnabled()))
					else
						local ZSBTAddon = ZSBT and ZSBT.Addon
						if ZSBTAddon and ZSBTAddon.Print then
							ZSBTAddon:Print("[AURA] PEW deferred scan masterEnabled=" .. tostring(Core:IsMasterEnabled()))
						end
					end
				end
				if Core.IsMasterEnabled and Core:IsMasterEnabled() then
					Core:ScanPlayerAuras(nil, true)
					if dl >= 4 then
						local count = 0
						local ids = {}
						for id, name in pairs(Core._auraInstanceMap or {}) do
							count = count + 1
							if count <= 5 then
								table.insert(ids, tostring(id) .. "=" .. tostring(name))
							end
						end
						if Addon and Addon.Dbg then
							Addon:Dbg("core", 4, "[AURA] Deferred scan complete, tracked auras: " .. tostring(count) .. " sampleIDs: " .. table.concat(ids, ", "))
						else
							local ZSBTAddon = ZSBT and ZSBT.Addon
							if ZSBTAddon and ZSBTAddon.Print then
								ZSBTAddon:Print("[AURA] Deferred scan complete, tracked auras: " .. tostring(count) .. L[" sampleIDs: "] .. table.concat(ids, ", "))
							end
						end
					end
				elseif dl >= 4 then
					if Addon and Addon.Dbg then
						Addon:Dbg("core", 4, "[AURA] SKIPPED deferred scan - not enabled")
					else
						local ZSBTAddon = ZSBT and ZSBT.Addon
						if ZSBTAddon and ZSBTAddon.Print then
							ZSBTAddon:Print("[AURA] SKIPPED deferred scan - not enabled")
						end
					end
				end
			end)
			-- Follow-up scans at 0.5s and 1.5s to catch any late-loading auras
			C_Timer.After(0.5, function()
				if Core.IsMasterEnabled and Core:IsMasterEnabled() then
					Core:ScanPlayerAuras(nil, true)
				end
			end)
			C_Timer.After(1.5, function()
				if Core.IsMasterEnabled and Core:IsMasterEnabled() then
					Core:ScanPlayerAuras(nil, true)
					Core._auraInitInProgress = false
					-- Keep suppression table for 60 seconds to prevent buff spam when removing auras
					C_Timer.After(60.0, function()
						if Core._auraInitSeq == auraInitSeq then
							Core._aurasSeenDuringInit = nil
						end
					end)
				end
			end)
			return
		end

		if event == "ZONE_CHANGED_NEW_AREA" then
			-- On zone change (flying, teleport): clear tracking and suppress briefly
			-- This prevents buff spam during loading screens between zones
			Core._auraInstanceMap = {}
			Core._trackedAuraNames = {}
			Core._auraInstanceSpellIDs = {}
			Core._auraInstanceHarmfulSpellIDs = {}
			Core._auraInstanceIsHarmful = {}
			Core._auraInstanceExpires = {}
			Core._auraInitSeq = (tonumber(Core._auraInitSeq) or 0) + 1
			local auraInitSeq = Core._auraInitSeq
			Core._auraInitInProgress = true
			Core._aurasSeenDuringInit = {}
			Core._auraGracePeriodUntil = 0
			Core._suppressAurasUntil = (GetTime and GetTime() or 0) + 2.0
			C_Timer.After(0.5, function()
				if Core.IsMasterEnabled and Core:IsMasterEnabled() then
					Core:ScanPlayerAuras(nil, true)
					Core._auraInitInProgress = false
					-- Keep suppression table for 60 seconds to prevent buff spam when removing auras
					C_Timer.After(60.0, function()
						if Core._auraInitSeq == auraInitSeq then
							Core._aurasSeenDuringInit = nil
						end
					end)
				end
			end)
			return
		end

        if event == "PLAYER_REGEN_DISABLED" then
            if not Core:IsMasterEnabled() then return end
            -- Combat-enter: suppress aura notifications briefly to avoid false fade/gain bursts
            -- when aura enumeration becomes incomplete/secret.
            Core._suppressAurasUntil = (GetTime and GetTime() or 0) + 1.0
            Core:ScanPlayerAuras(nil, true)
            if C_Timer and C_Timer.NewTicker then
                if Core._auraCombatTicker then
                    Core._auraCombatTicker:Cancel()
                    Core._auraCombatTicker = nil
                end
                Core._auraCombatTicker = C_Timer.NewTicker(0.20, function()
                    if Core.IsMasterEnabled and Core:IsMasterEnabled() then
                        local trg = ZSBT.Core and ZSBT.Core.Triggers
                        if trg and trg.SyncWatchedAurasFromCore then
                            pcall(trg.SyncWatchedAurasFromCore, trg)
                        end
                        Core:ScanPlayerAuras(nil)
                    end
                end)
            end
            return
        elseif event == "PLAYER_REGEN_ENABLED" then
            if Core._auraCombatTicker then
                Core._auraCombatTicker:Cancel()
                Core._auraCombatTicker = nil
            end
            if Core.IsMasterEnabled and Core:IsMasterEnabled() then
                local trg = ZSBT.Core and ZSBT.Core.Triggers
                if trg and trg.SyncWatchedAurasFromCore then
                    pcall(trg.SyncWatchedAurasFromCore, trg)
                end
                -- Leaving combat after restricted/secret aura updates can make the next UNIT_AURA
                -- snapshot look like a burst of "new" auras. Suppress aura notifications briefly
                -- and resync silently.
                Core._suppressAurasUntil = (GetTime and GetTime() or 0) + 1.0
                Core:ScanPlayerAuras(nil, true)
                C_Timer.After(0.25, function()
                    if Core.IsMasterEnabled and Core:IsMasterEnabled() then
                        Core:ScanPlayerAuras(nil, true)
                    end
                end)
            end
            return
        end
        if event == "COMBAT_TEXT_UPDATE" then
			-- For this event the first payload arg lands in `unit`.
			Core:OnCombatTextAura(unit)
			return
		end
        if event == "UNIT_SPELLCAST_SUCCEEDED" then
			if unit ~= "player" then return end
			if not Core:IsMasterEnabled() then return end
			local _, spellId = ...
			local trg = ZSBT.Core and ZSBT.Core.Triggers
			if trg and trg.OnSpellcastSucceeded then
				pcall(trg.OnSpellcastSucceeded, trg, unit, spellId)
			end
			-- Track the last player cast for aura icon attribution and buff
			-- recast pairing (secret aura contexts can't see the refresh).
			Core._lastCastSpellId = spellId
			Core._lastCastAt = GetTime and GetTime() or 0
			if type(spellId) == "number" and type(Core._buffSpellCache) == "table" and Core._buffSpellCache[spellId] then
				-- A cast on a friendly target is theirs, not a self-buff recast.
				local exists = UnitExists and UnitExists("target")
				local assist = exists and UnitCanAssist and UnitCanAssist("player", "target")
				local isSelf = exists and UnitIsUnit and UnitIsUnit("target", "player")
				if not (assist and not isSelf) then
					Core._pendingBuffCast = { spell = spellId, at = Core._lastCastAt }
					Core:TryRecastBuffMatch()
				end
			end
			return
		end

		if unit ~= "player" then return end
		if not Core:IsMasterEnabled() then return end

        -- Performance filter: skip noisy updates that don't affect our tracking
        if AuraUtil and AuraUtil.ShouldSkipAuraUpdate then
            local ok, skip = pcall(AuraUtil.ShouldSkipAuraUpdate, info)
            if ok and skip then
                -- Never skip while in combat: skipping causes us to miss real changes
                -- and then emit a burst of "new" auras after combat ends.
                if not UnitAffectingCombat("player") then
                    -- Outside combat, only skip when the update does not report actual additions/removals.
                    local hasSignal = false
                    if info then
                        local function isSecret(v)
                            if v == nil then return false end
                            if HasSecretValues then
                                local okS, resS = pcall(HasSecretValues, v)
                                if okS and resS then return true end
                            end
                            if ZSBT and ZSBT.IsSecret then
                                local okZ, resZ = pcall(ZSBT.IsSecret, v)
                                if okZ and resZ then return true end
                            end
                            return false
                        end

                        local okFull, vFull = pcall(_secGet, info, "isFullUpdate")
                        if okFull and not isSecret(vFull) then
                            local okCmp, isTrue = pcall(_secTrue, vFull)
                            if okCmp and isTrue == true then
                                hasSignal = true
                            end
                        end
                        if not hasSignal then
                            local okAdd, vAdd = pcall(_secGet, info, "addedAuras")
                            if okAdd and type(vAdd) == "table" and not isSecret(vAdd) then
                                hasSignal = true
                            end
                        end
                        if not hasSignal then
                            local okRem, vRem = pcall(_secGet, info, "removedAuraInstanceIDs")
                            if okRem and type(vRem) == "table" and not isSecret(vRem) then
                                hasSignal = true
                            end
                        end
                    end
                    if not hasSignal then
                        return
                    end
                end
            end
        end

        local trg = ZSBT.Core and ZSBT.Core.Triggers
        if trg and trg.SyncWatchedAurasFromCore then
            pcall(trg.SyncWatchedAurasFromCore, trg)
        end
        Core:ScanPlayerAuras(info)
		if _pt0 then _perf:done("BUFF." .. tostring(event), _pt0) end
    end)
end

function Core:RunAuraTest()
    if not self.IsMasterEnabled or not self:IsMasterEnabled() then
        if Addon and Addon.Print then
            Addon:Print(L["AuraTest: ZSBT is disabled."])
        end
        return
    end
    self._auraInstanceMap = {}
    self:EmitNotification(L["AuraTest: scanning..."], {r = 1.0, g = 1.0, b = 0.2})
    self:ScanPlayerAuras(nil)

    local count = 0
    for _ in pairs(self._auraInstanceMap or {}) do
        count = count + 1
    end
    self:EmitNotification(L["AuraTest: found "] .. tostring(count), {r = 1.0, g = 1.0, b = 0.2})
end

 local function BuildAuraNotifText(prefix, auraName)
     if type(auraName) ~= "string" then
         return prefix
     end
local ok, combined = pcall(_secConcat, prefix, auraName)
     if ok and type(combined) == "string" then
         return combined
     end
     -- Secret/tainted strings can fail concatenation; show the name without prefix.
     return auraName
 end

-- Helper: extract a usable name from aura data.
-- Tries: clean spellId -> CleanSpellName, then aura.name field directly.
-- Returns name, isHarmful (or nil)
local function extractAuraInfo(auraData)
    local sid = auraData.spellId or auraData.spellID
    local name = nil
    local isHarmful = nil

    -- Try to read isHarmful safely
    if type(auraData.isHarmful) == "boolean" then
        -- In 12.0, even booleans can be "secret"; never propagate the raw value.
        -- Convert to a plain Lua boolean via pcall-comparison.
local ok, val = pcall(_secFieldTrue, auraData, "isHarmful")
        if ok then
            isHarmful = val
        end
    end

    -- Prefer spellId -> clean name
    if sid and ZSBT.CleanSpellName and ZSBT.IsSafeNumber and ZSBT.IsSafeNumber(sid) then
        name = ZSBT.CleanSpellName(sid)
        if name then
            return name, isHarmful
        end
    end

    if type(sid) == "number" and ZSBT.IsSafeString then
        if C_Spell and C_Spell.GetSpellName then
            local ok, fetched = pcall(C_Spell.GetSpellName, sid)
            if ok and type(fetched) == "string" and ZSBT.IsSafeString(fetched) then
                if fetched ~= "" then
                    return fetched, isHarmful
                end
            end
        end
        if GetSpellInfo then
            local ok, fetched = pcall(GetSpellInfo, sid)
            if ok and type(fetched) == "string" and ZSBT.IsSafeString(fetched) then
                if fetched ~= "" then
                    return fetched, isHarmful
                end
            end
        end
    end

    -- Fallback: read name directly from aura data.
    -- NOTE: In WoW 12.0 combat, auraData.name may be a secret value.
    -- We allow it through and handle concatenation safely at emit time.
    if auraData.name and type(auraData.name) == "string" then
        return auraData.name, isHarmful
    end

    -- Last resort: refetch by auraInstanceID (some payloads are incomplete/tainted)
    if auraData.auraInstanceID and C_UnitAuras and C_UnitAuras.GetAuraDataByAuraInstanceID then
        local refetched = C_UnitAuras.GetAuraDataByAuraInstanceID("player", auraData.auraInstanceID)
        if refetched then
            local rsid = refetched.spellId or refetched.spellID
            if rsid and ZSBT.CleanSpellName and ZSBT.IsSafeNumber and ZSBT.IsSafeNumber(rsid) then
                local rname = ZSBT.CleanSpellName(rsid)
                if rname then
                    return rname, isHarmful
                end
            end
            if refetched.name and type(refetched.name) == "string" then
                return refetched.name, isHarmful
            end
        end
    end

    return nil, isHarmful
end

local function GetPlayerAuraByIndex(index, filter)
    if Core.AuraIndexSecret and Core:AuraIndexSecret(index, filter) then return nil end
    if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
        local ok, aura = pcall(C_UnitAuras.GetAuraDataByIndex, "player", index, filter)
        if ok then return aura end
        return nil
    end
    if type(filter) == "string" and filter:find("HELPFUL", 1, true) then
        if C_UnitAuras and C_UnitAuras.GetBuffDataByIndex then
            local ok, aura = pcall(C_UnitAuras.GetBuffDataByIndex, "player", index)
            if ok then return aura end
            return nil
        end
    elseif type(filter) == "string" and filter:find("HARMFUL", 1, true) then
        if C_UnitAuras and C_UnitAuras.GetDebuffDataByIndex then
            local ok, aura = pcall(C_UnitAuras.GetDebuffDataByIndex, "player", index)
            if ok then return aura end
            return nil
        end
    end
    return nil
end

function Core:ScanAuraRulesWatchedPresence(silent)
	local sc = ZSBT and ZSBT.db and ZSBT.db.char and ZSBT.db.char.spamControl
	local rules = sc and sc.auraRules
	if type(rules) ~= "table" then return end
	self._auraRulesPresent = self._auraRulesPresent or {}
	local cache = self._auraRulesPresent

	local trg = ZSBT.Core and ZSBT.Core.Triggers
	local hasPresenceFn = trg and trg.IsAuraPresentSpellId

	local function isHarmfulSpellId(sid)
		if not (AuraUtil and AuraUtil.FindAuraBySpellId) then return false end
		local ok, aura = pcall(AuraUtil.FindAuraBySpellId, sid, "player", "HARMFUL")
		return ok and aura ~= nil
	end

	for sid, rule in pairs(rules) do
		if type(sid) == "number" and type(rule) == "table" and rule.enabled ~= false then
			local present = false
			if hasPresenceFn then
				local okP, resP = pcall(trg.IsAuraPresentSpellId, trg, sid)
				present = okP and resP == true
			else
				if AuraUtil and AuraUtil.FindAuraBySpellId then
					local ok, aura = pcall(AuraUtil.FindAuraBySpellId, sid, "player", "HELPFUL")
					present = ok and aura ~= nil
					if not present then
						ok, aura = pcall(AuraUtil.FindAuraBySpellId, sid, "player", "HARMFUL")
						present = ok and aura ~= nil
					end
				end
			end

			local was = cache[sid]
			local wasPresent = type(was) == "table" and was.present == true
			if present and not wasPresent then
				local harmful = isHarmfulSpellId(sid)
				cache[sid] = { present = true, harmful = harmful }
				if not silent then
					local name = (ZSBT and ZSBT.CleanSpellName and ZSBT.CleanSpellName(sid)) or (GetSpellInfo and GetSpellInfo(sid)) or (L["Spell #"] .. tostring(sid))
					local okToShow = self:ShouldEmitBuffNotif(sid, true, harmful, name)
					if okToShow then
						-- Mark handled so the combat-text fallback doesn't double it.
						self._auraReadAt = GetTime and GetTime() or 0
						local color = harmful and { r = 1.0, g = 0.4, b = 0.4 } or { r = 0.5, g = 0.8, b = 1.0 }
						local visMeta = self:AuraNotifMeta(sid, name, true, harmful)
						if harmful then
							self:EmitNotification(BuildAuraNotifText("+", name), color, "debuffs", visMeta)
						else
							self:EmitBuffNotification(sid, BuildAuraNotifText("+", name), color, "buffs", visMeta)
						end
					end
				end
			elseif (not present) and wasPresent then
				local harmful = type(was) == "table" and was.harmful == true
				cache[sid] = { present = false, harmful = harmful }
				if not silent then
					local name = (ZSBT and ZSBT.CleanSpellName and ZSBT.CleanSpellName(sid)) or (GetSpellInfo and GetSpellInfo(sid)) or (L["Spell #"] .. tostring(sid))
					local okToShow = self:ShouldEmitBuffNotif(sid, false, harmful, name)
					if okToShow then
						-- Mark handled so the combat-text fallback doesn't double it.
						self._auraReadAt = GetTime and GetTime() or 0
						local color = { r = 0.6, g = 0.6, b = 0.6 }
						local visMeta = self:AuraNotifMeta(sid, name, false, harmful)
						if harmful then
							self:EmitNotification(BuildAuraNotifText("-", name), color, "debuffs", visMeta)
						else
							self:EmitBuffNotification(sid, BuildAuraNotifText("-", name), color, "buffs", visMeta)
						end
					end
				end
			end
		end
	end
end

function Core:ScanPlayerAuras(updateInfo, silent)
    if not self._auraInstanceMap then self._auraInstanceMap = {} end
    if not self._trackedAuraNames then self._trackedAuraNames = {} end

	-- 12.1+ secret aura contexts: do not parse UNIT_AURA delta payloads.
	-- Maintain configured auraRules via watched spellID presence checks only.
	-- C_Secrets.ShouldAurasBeSecret gives an authoritative answer when the
	-- client provides it; the combat/arena heuristics remain as fallback and
	-- a genuinely secret payload always wins over an explicit "not secret".
	local secretCtx = self.IsAurasSecretContext and self:IsAurasSecretContext(updateInfo) == true or false
	local payloadSecret = false
	if updateInfo ~= nil and HasSecretValues then
		local okP, resP = pcall(HasSecretValues, updateInfo)
		payloadSecret = okP and resP == true
	end
	local auraSecret = self:AuraSecretGlobal()
	if auraSecret == true then
		secretCtx = true
	elseif auraSecret == false and not payloadSecret then
		secretCtx = false
	end
	if secretCtx then
		if updateInfo ~= nil then
			self._lastUnreadAuraAt = GetTime and GetTime() or 0
			self:TryRecastBuffMatch()
		end
		self:ScanAuraRulesWatchedPresence(silent)
		return
	end

	local function isSecret(v)
		if v == nil then return false end
		if HasSecretValues then
			local ok, res = pcall(HasSecretValues, v)
			if ok and res then return true end
		end
		if ZSBT and ZSBT.IsSecret then
			local ok, res = pcall(ZSBT.IsSecret, v)
			if ok and res then return true end
		end
		return false
	end

	local function safeNonSecretTable(v)
		if type(v) ~= "table" then return nil end
		if isSecret(v) then return nil end
		return v
	end

	local function safeIpairs(v)
		local ok, iter, tbl, idx = pcall(ipairs, v)
		if not ok then
			return function() end, nil, nil
		end
		return iter, tbl, idx
	end

	local function safeHasAny(v)
		local ok, k = pcall(next, v)
		return ok and k ~= nil
	end
    
    -- Check loading/transition suppression (zone changes only)
    if not silent and self._suppressAurasUntil then
        local now = GetTime and GetTime() or 0
        if now < self._suppressAurasUntil then
            silent = true
        else
            self._suppressAurasUntil = nil
        end
    end

	local function ResolveSpellIdByName(name)
		if type(name) ~= "string" then return nil end
		if ZSBT.IsSafeString and not ZSBT.IsSafeString(name) then return nil end
		local okEmpty, isEmpty = pcall(_secEmpty, name)
		if not okEmpty or isEmpty == true then return nil end
		if C_Spell and C_Spell.GetSpellInfo then
			local ok, info = pcall(C_Spell.GetSpellInfo, name)
			local sid = ok and info and (info.spellID or info.spellId) or nil
			if ZSBT.IsSafeNumber and ZSBT.IsSafeNumber(sid) then
				return sid
			end
		end
		if GetSpellInfo then
			local ok, _, _, _, _, _, _, spellId = pcall(GetSpellInfo, name)
			if ok and ZSBT.IsSafeNumber and ZSBT.IsSafeNumber(spellId) then
				return spellId
			end
		end
		return nil
	end

    -- Full scan: rebuild everything from scratch
    local isFullUpdate = false
    if not updateInfo then
        isFullUpdate = true
    else
        local ok, v = pcall(function() return updateInfo.isFullUpdate end)
        if ok then
            local okCmp, isTrue = pcall(_secTrue, v)
            if okCmp and isTrue == true and not isSecret(v) then
                isFullUpdate = true
            end
        end
    end
    if isFullUpdate then
		local trg = ZSBT.Core and ZSBT.Core.Triggers
		if trg and trg.SyncWatchedAurasFromCore then
			pcall(trg.SyncWatchedAurasFromCore, trg)
		end
        local oldInstances = self._auraInstanceMap
        local newInstances = {}  -- [instanceID] = name (name may be secret)

        local function tryAddAura(auraData, defaultName, gainColor, isHelpful)
            if not auraData then return end
            local instanceId = auraData.auraInstanceID
            if not instanceId then return end
            -- Secret values (toys, some client builds) can't be used as table
            -- keys — skip auras whose instanceId isn't a usable number.
            if ZSBT.IsSafeNumber and not ZSBT.IsSafeNumber(instanceId) then return end

            -- Track expirationTime for refresh detection (updated auras whose
            -- time left jumped were recast).
            local auraExp = auraData.expirationTime
            if type(auraExp) == "number" and not isSecret(auraExp) then
                if self._auraInstanceExpires then self._auraInstanceExpires[instanceId] = auraExp end
            end

            local sid = ResolveSafeAuraSpellID(auraData)
            local name = extractAuraInfo(auraData)
			if type(sid) ~= "number" then
				sid = ResolveSpellIdByName(name)
			end
            if not newInstances[instanceId] then
                newInstances[instanceId] = name or defaultName
                if type(self._auraInstanceIsHarmful) == "table" then
                    self._auraInstanceIsHarmful[instanceId] = isHelpful ~= true and true or false
                end
                if isHelpful ~= true and type(sid) == "number" then
                    self:RecordRecentDebuff(sid)
                end
                if isHelpful and type(sid) == "number" then
                    self:RecordRecentBuff(sid)
                    -- Cache helpful auras by spell for recast pairing and icon
                    -- attribution when UNIT_AURA payloads go secret.
                    if self._buffSpellCache then
                        local centry = self._buffSpellCache[sid]
                        if type(centry) ~= "table" then centry = {}; self._buffSpellCache[sid] = centry end
                        if name then centry.name = name end
                        local icon = auraData.icon
                        if icon ~= nil and not isSecret(icon) and (type(icon) == "string" or type(icon) == "number") then centry.icon = icon end
                    end
                end
                if type(sid) == "number" then
                    if isHelpful and self._auraInstanceSpellIDs then
                        self._auraInstanceSpellIDs[instanceId] = sid
                    elseif (not isHelpful) and self._auraInstanceHarmfulSpellIDs then
                        self._auraInstanceHarmfulSpellIDs[instanceId] = sid
                    end
                end
                -- Track auras seen during init to suppress their notifications later
                if silent and self._auraInitInProgress and type(sid) == "number" then
                    self._aurasSeenDuringInit[sid] = true
                end
            end
            if not oldInstances[instanceId] then
                -- Skip notification if this aura was seen during init (prevents reload spam)
                local seenDuringInit = type(sid) == "number" and self._aurasSeenDuringInit and self._aurasSeenDuringInit[sid]
                -- Skip notification during grace period after aura removal (prevents instance ID refresh spam)
                local inGracePeriod = self._auraGracePeriodUntil and (GetTime and GetTime() or 0) < self._auraGracePeriodUntil
                if not silent and not seenDuringInit and not inGracePeriod then
                    local okToShow = self:ShouldEmitBuffNotif(sid, true, isHelpful ~= true, name)
                    if okToShow then
                        local visMeta = self:AuraNotifMeta(sid, newInstances[instanceId], true, isHelpful ~= true)
                        if sid and type(sid) == "number" then
                            self:EmitBuffNotification(sid, BuildAuraNotifText("+", newInstances[instanceId]), gainColor, (isHelpful ~= true) and "debuffs" or "buffs", visMeta)
                        else
                            self:EmitNotification(BuildAuraNotifText("+", newInstances[instanceId]), gainColor, (isHelpful ~= true) and "debuffs" or "buffs", visMeta)
                        end
                    end
                end
            end
        end

        local function scanWithSlots(filter, defaultName, gainColor)
            if not (C_UnitAuras and C_UnitAuras.GetAuraSlots and C_UnitAuras.GetAuraDataBySlot) then
                return false
            end

            local continuationToken = nil
            while true do
                local slots
                local ok, a, b = pcall(C_UnitAuras.GetAuraSlots, "player", filter, 255, continuationToken)
                if not ok then
                    return false
                end

                -- API return order can vary by client build:
                -- either (slots, continuationToken) or (continuationToken, slots).
                if type(a) == "table" then
                    slots = a
                    continuationToken = b
                elseif type(b) == "table" then
                    slots = b
                    continuationToken = a
                else
                    slots = nil
                    continuationToken = nil
                end

                if not slots and not continuationToken then
                    -- Nothing usable from this API on this client.
                    return false
                end

                if type(slots) == "table" then
                    for i = 1, #slots do
                        local slot = slots[i]
                        local ok2, auraData = pcall(C_UnitAuras.GetAuraDataBySlot, "player", slot)
                        if ok2 and auraData then
                            tryAddAura(auraData, defaultName, gainColor, filter == "HELPFUL")
                        end
                    end
                end

                if not continuationToken or continuationToken == 0 then
                    break
                end
            end
            return true
        end

        local function scanWithForEach(filter, defaultName, gainColor)
            if not (AuraUtil and AuraUtil.ForEachAura) then return false end
            local ok = pcall(AuraUtil.ForEachAura, "player", filter, 255, function(auraData)
                    if not auraData then return true end
                    tryAddAura(auraData, defaultName, gainColor, filter == "HELPFUL")
                    return true
                end, true)
            return ok
        end

        -- Scan buffs (aggregate multiple sources to avoid partial enumeration)
        scanWithSlots("HELPFUL", "Buff", {r = 0.5, g = 0.8, b = 1.0})
        scanWithForEach("HELPFUL", "Buff", {r = 0.5, g = 0.8, b = 1.0})
        for i = 1, 255 do
            local auraData = GetPlayerAuraByIndex(i, "HELPFUL")
            if not auraData then break end
            tryAddAura(auraData, "Buff", {r = 0.5, g = 0.8, b = 1.0}, true)
        end

        -- Scan debuffs
        scanWithSlots("HARMFUL", "Debuff", {r = 1.0, g = 0.4, b = 0.4})
        scanWithForEach("HARMFUL", "Debuff", {r = 1.0, g = 0.4, b = 0.4})
        for i = 1, 255 do
            local auraData = GetPlayerAuraByIndex(i, "HARMFUL")
            if not auraData then break end
            tryAddAura(auraData, "Debuff", {r = 1.0, g = 0.4, b = 0.4}, false)
        end

		-- 12.1+ safety: in some combat contexts the aura APIs can return incomplete/empty
		-- results due to secret value restrictions. If a combat scan yields *no* auras but
		-- we previously had some, treat it as unreliable and do not emit fades/gains.
		local newCount = 0
		for _ in pairs(newInstances) do newCount = newCount + 1 end
		local oldCount = 0
		for _ in pairs(oldInstances) do oldCount = oldCount + 1 end
		if UnitAffectingCombat and UnitAffectingCombat("player") and newCount == 0 and oldCount > 0 then
			return
		end

        -- Detect fades by instance ID
        for oldInstanceId, oldName in pairs(oldInstances) do
            if not newInstances[oldInstanceId] then
                if not silent then
                    local sid = self._auraInstanceSpellIDs and self._auraInstanceSpellIDs[oldInstanceId]
                    local isHarmful = self._auraInstanceIsHarmful and self._auraInstanceIsHarmful[oldInstanceId] == true
                    if isHarmful and (not sid) then
                        sid = self._auraInstanceHarmfulSpellIDs and self._auraInstanceHarmfulSpellIDs[oldInstanceId]
                    end
                    local okToShow = self:ShouldEmitBuffNotif(sid, false, isHarmful, oldName)
                    if okToShow then
                        local visMeta = self:AuraNotifMeta(sid, oldName, false, isHarmful)
                        if sid and type(sid) == "number" then
                            self:EmitBuffNotification(sid, BuildAuraNotifText("-", oldName or "Aura"), {r = 0.6, g = 0.6, b = 0.6}, isHarmful and "debuffs" or "buffs", visMeta)
                        else
                            self:EmitNotification(BuildAuraNotifText("-", oldName or "Aura"), {r = 0.6, g = 0.6, b = 0.6}, isHarmful and "debuffs" or "buffs", visMeta)
                        end
                    end
                end
                if type(sid) == "number" then
                    local trg = ZSBT.Core and ZSBT.Core.Triggers
                    if trg then
                        -- Skip synthetic auras to prevent double events
                        local isSynthetic = trg._syntheticAuraExpireAt and type(trg._syntheticAuraExpireAt[sid]) == "number"
                        if isSynthetic then
                            local now = GetTime and GetTime() or 0
                            isSynthetic = now < (trg._syntheticAuraExpireAt[sid] or 0)
                        end
                        if not isSynthetic and trg.OnAuraFade then
                            trg:OnAuraFade(sid, "core")
                        end
                    end
                end
                if self._auraInstanceSpellIDs then self._auraInstanceSpellIDs[oldInstanceId] = nil end
                if self._auraInstanceHarmfulSpellIDs then self._auraInstanceHarmfulSpellIDs[oldInstanceId] = nil end
                if self._auraInstanceIsHarmful then self._auraInstanceIsHarmful[oldInstanceId] = nil end
                if self._auraInstanceExpires then self._auraInstanceExpires[oldInstanceId] = nil end
            end
        end

        self._auraInstanceMap = newInstances
        if updateInfo ~= nil then
            self._auraReadAt = GetTime and GetTime() or 0
        end
        return
    end

    -- Incremental: handle added auras
    local addedAuras = nil
    if updateInfo then
        local ok, v = pcall(_secGet, updateInfo, "addedAuras")
        if ok and type(v) == "table" and not isSecret(v) then
            addedAuras = v
        end
    end
    if addedAuras then
		local trg = ZSBT.Core and ZSBT.Core.Triggers
		if trg and trg.SyncWatchedAurasFromCore then
			pcall(trg.SyncWatchedAurasFromCore, trg)
		end
        local needsRescan = false
        for _, aura in safeIpairs(addedAuras) do
            local name, isHarmful = extractAuraInfo(aura)
            local instanceId = aura.auraInstanceID
            local sid = ResolveSafeAuraSpellID(aura)
			if type(sid) ~= "number" then
				sid = ResolveSpellIdByName(name)
			end
            if not instanceId then
                -- Some combat updates can omit instance IDs; fall back to full rescan.
                needsRescan = true
            else
                if updateInfo ~= nil then
                    self._auraReadAt = GetTime and GetTime() or 0
                end
                local auraExp = aura.expirationTime
                if type(auraExp) == "number" and not isSecret(auraExp) then
                    if self._auraInstanceExpires then self._auraInstanceExpires[instanceId] = auraExp end
                end
                if not self._auraInstanceMap[instanceId] then
                    self._auraInstanceMap[instanceId] = name or "Aura"
                    local color = {r = 0.5, g = 0.8, b = 1.0}  -- buff blue
                    if isHarmful == true then
                        color = {r = 1.0, g = 0.4, b = 0.4}  -- debuff red
                    end
                    if isHarmful == true and type(sid) == "number" then
                        self:RecordRecentDebuff(sid)
                    end
                    if isHarmful ~= true and type(sid) == "number" then
                        self:RecordRecentBuff(sid)
                        if self._buffSpellCache then
                            local centry = self._buffSpellCache[sid]
                            if type(centry) ~= "table" then centry = {}; self._buffSpellCache[sid] = centry end
                            if name then centry.name = name end
                            local icon = aura.icon
                            if icon ~= nil and not isSecret(icon) and (type(icon) == "string" or type(icon) == "number") then centry.icon = icon end
                        end
                    end
                    if type(self._auraInstanceIsHarmful) == "table" then
                        self._auraInstanceIsHarmful[instanceId] = isHarmful == true
                    end
                    if type(sid) == "number" then
                        if isHarmful and self._auraInstanceHarmfulSpellIDs then
                            self._auraInstanceHarmfulSpellIDs[instanceId] = sid
                        elseif (not isHarmful) and self._auraInstanceSpellIDs then
                            self._auraInstanceSpellIDs[instanceId] = sid
                        end
                    end
                    -- Track auras seen during init to suppress their notifications later
                    if silent and self._auraInitInProgress and type(sid) == "number" then
                        self._aurasSeenDuringInit[sid] = true
                    end
                    if not silent then
                        local okToShow = self:ShouldEmitBuffNotif(sid, true, isHarmful, name)
                        if okToShow then
							local visMeta = self:AuraNotifMeta(sid, self._auraInstanceMap[instanceId], true, isHarmful)
							if isHarmful then
								self:EmitNotification(BuildAuraNotifText("+", self._auraInstanceMap[instanceId]), color, "debuffs", visMeta)
							else
								if sid and type(sid) == "number" then
									self:EmitBuffNotification(sid, BuildAuraNotifText("+", self._auraInstanceMap[instanceId]), color, "buffs", visMeta)
								else
									self:EmitNotification(BuildAuraNotifText("+", self._auraInstanceMap[instanceId]), color, "buffs", visMeta)
								end
							end
                        end
                    end
                    if type(sid) == "number" then
                        local trg = ZSBT.Core and ZSBT.Core.Triggers
                        if trg then
                            -- Skip synthetic auras to prevent double events
                            local isSynthetic = trg._syntheticAuraExpireAt and type(trg._syntheticAuraExpireAt[sid]) == "number"
                            if isSynthetic then
                                local now = GetTime and GetTime() or 0
                                isSynthetic = now < (trg._syntheticAuraExpireAt[sid] or 0)
                            end
                            if not isSynthetic and trg.OnAuraGain then
                                trg:OnAuraGain(sid, "core-inc")
                            end
                        end
                    end
                end
            end
        end

        if needsRescan then
            self:ScanPlayerAuras(nil)
            return
        end
    end

    -- Incremental: handle refreshed/updated auras (same instance ID)
	-- This catches recasts like Battle Shout that refresh an existing buff.
	local updatedAuraInstanceIDs = nil
	if updateInfo then
		local ok, v = pcall(_secGet, updateInfo, "updatedAuraInstanceIDs")
		if ok and type(v) == "table" and not isSecret(v) then
			updatedAuraInstanceIDs = v
		end
	end
	if updatedAuraInstanceIDs then
		local needsRescan = false
		for _, instanceId in safeIpairs(updatedAuraInstanceIDs) do
			if instanceId and not self:AuraInstanceSecret(instanceId) then
				local auraData = nil
				if C_UnitAuras and C_UnitAuras.GetAuraDataByAuraInstanceID then
					-- In some builds, this can throw when payloads are secret.
					local okAD, ad = pcall(C_UnitAuras.GetAuraDataByAuraInstanceID, "player", instanceId)
					if okAD then auraData = ad end
				end

				if auraData then
					if updateInfo ~= nil then
						self._auraReadAt = GetTime and GetTime() or 0
					end
					local name, isHarmful = extractAuraInfo(auraData)
					local sid = ResolveSafeAuraSpellID(auraData)
					if type(sid) == "number" and isHarmful == true then
						self:RecordRecentDebuff(sid)
					end
					if type(sid) == "number" and isHarmful ~= true then
						self:RecordRecentBuff(sid)
						if self._buffSpellCache then
							local centry = self._buffSpellCache[sid]
							if type(centry) ~= "table" then centry = {}; self._buffSpellCache[sid] = centry end
							if name then centry.name = name end
							local icon = auraData.icon
							if icon ~= nil and not isSecret(icon) and (type(icon) == "string" or type(icon) == "number") then centry.icon = icon end
						end
					end
					if type(self._auraInstanceIsHarmful) == "table" then
						self._auraInstanceIsHarmful[instanceId] = isHarmful == true
					end
					if type(sid) == "number" then
						if isHarmful == true and self._auraInstanceHarmfulSpellIDs then
							self._auraInstanceHarmfulSpellIDs[instanceId] = sid
						elseif isHarmful ~= true and self._auraInstanceSpellIDs then
							self._auraInstanceSpellIDs[instanceId] = sid
						end
					end
					-- Refresh detection: a recast keeps the same instanceID but
					-- jumps expirationTime forward. Re-notify like a fresh gain.
					local newExp = auraData.expirationTime
					if self._auraInstanceExpires then
						local oldExp = self._auraInstanceExpires[instanceId]
						if type(oldExp) == "number" and oldExp > 0
							and type(newExp) == "number" and not isSecret(newExp)
							and newExp > oldExp + 2.0 and silent ~= true then
							local rname = name or self._auraInstanceMap[instanceId]
							local rsid = (type(sid) == "number") and sid
								or (self._auraInstanceSpellIDs and self._auraInstanceSpellIDs[instanceId])
							local isHarmfulAura = (isHarmful == true)
								or (self._auraInstanceIsHarmful and self._auraInstanceIsHarmful[instanceId] == true)
							local okToShow = self:ShouldEmitBuffNotif(rsid, true, isHarmfulAura, rname)
							if okToShow then
								local rtext = BuildAuraNotifText("+", rname or "Aura")
								local rcolor = isHarmfulAura and {r = 1.0, g = 0.4, b = 0.4} or {r = 0.5, g = 0.8, b = 1.0}
								local visMeta = self:AuraNotifMeta(rsid, rname, true, isHarmfulAura)
								if type(rsid) == "number" and not isHarmfulAura then
									self:EmitBuffNotification(rsid, rtext, rcolor, "buffs", visMeta)
								else
									self:EmitNotification(rtext, rcolor, "debuffs", visMeta)
								end
							end
						end
						if type(newExp) == "number" and not isSecret(newExp) then
							self._auraInstanceExpires[instanceId] = newExp
						end
					end
					if instanceId and name then
						self._auraInstanceMap[instanceId] = name
					end
				else
					-- Could not resolve the updated aura; rescan to resync.
					needsRescan = true
				end
			end
		end

		if needsRescan then
			self:ScanPlayerAuras(nil)
			return
		end
	end

    -- Incremental: handle removed auras
	local removedAuraInstanceIDs = nil
	if updateInfo then
		local ok, v = pcall(_secGet, updateInfo, "removedAuraInstanceIDs")
		if ok then
			removedAuraInstanceIDs = safeNonSecretTable(v)
		end
	end
	if removedAuraInstanceIDs then
		local trg = ZSBT.Core and ZSBT.Core.Triggers
		if trg and trg.SyncWatchedAurasFromCore then
			pcall(trg.SyncWatchedAurasFromCore, trg)
		end
        local needsRescan = false
        local dl = (Addon and Addon.GetDebugLevel and Addon:GetDebugLevel("core"))
			or (ZSBT.db and ZSBT.db.profile and ZSBT.db.profile.diagnostics and (ZSBT.db.profile.diagnostics.debugLevel or 0) or 0)
		for _, instanceId in safeIpairs(removedAuraInstanceIDs) do
			local name = self._auraInstanceMap[instanceId]
			local sid = self._auraInstanceSpellIDs and self._auraInstanceSpellIDs[instanceId]
			local isHarmful = self._auraInstanceIsHarmful and self._auraInstanceIsHarmful[instanceId] == true
			if isHarmful and (not sid) then
				sid = self._auraInstanceHarmfulSpellIDs and self._auraInstanceHarmfulSpellIDs[instanceId]
			end
            -- Fallback: if not in cache, try to resolve from game API
            if not name and not self:AuraInstanceSecret(instanceId)
                and C_UnitAuras and C_UnitAuras.GetAuraDataByAuraInstanceID then
                local ok, auraData = pcall(C_UnitAuras.GetAuraDataByAuraInstanceID, "player", instanceId)
                if ok and auraData then
                    name = extractAuraInfo(auraData)
                    if isHarmful == false and type(auraData.isHarmful) == "boolean" then
                        local okH, v = pcall(_secFieldTrue, auraData, "isHarmful")
                        if okH then isHarmful = v end
                    end
                    if type(sid) ~= "number" then
                        sid = ResolveSafeAuraSpellID(auraData)
                        if type(sid) ~= "number" then
                            sid = ResolveSpellIdByName(name)
                        end
                    end
                end
            end
            if dl >= 4 then
				if Addon and Addon.Dbg then
					local function safeDbg(v)
						if v == nil then return "nil" end
						if ZSBT.IsSafeString and ZSBT.IsSafeString(v) then return v end
						if ZSBT.IsSafeNumber and ZSBT.IsSafeNumber(v) then return tostring(v) end
						return "<secret>"
					end
					Addon:Dbg("core", 4, "[AURA] REMOVE instanceId=" .. safeDbg(instanceId)
						.. " name=" .. safeDbg(name)
						.. " inCache=" .. safeDbg(self._auraInstanceMap[instanceId] ~= nil)
						.. " sid=" .. safeDbg(sid))
				else
					local ZSBTAddon = ZSBT and ZSBT.Addon
					if ZSBTAddon and ZSBTAddon.Print then
						local function safeDbg(v)
							if v == nil then return "nil" end
							if ZSBT.IsSafeString and ZSBT.IsSafeString(v) then return v end
							if ZSBT.IsSafeNumber and ZSBT.IsSafeNumber(v) then return tostring(v) end
							return "<secret>"
						end
						pcall(function()
							ZSBTAddon:Print("[AURA] REMOVE instanceId=" .. safeDbg(instanceId)
								.. " name=" .. safeDbg(name)
								.. " inCache=" .. safeDbg(self._auraInstanceMap[instanceId] ~= nil)
								.. " sid=" .. safeDbg(sid))
						end)
					end
				end
			end
			if name then
				if updateInfo ~= nil then
					self._auraReadAt = GetTime and GetTime() or 0
				end
				self._auraInstanceMap[instanceId] = nil
				-- Skip fade notifications during init (instance IDs are unstable after reload)
				local inInitWindow = Core._auraInitInProgress
				if dl >= 4 then
					if Addon and Addon.Dbg then
						local function safeDbg(v)
							if v == nil then return "nil" end
							if ZSBT.IsSafeString and ZSBT.IsSafeString(v) then return v end
							if ZSBT.IsSafeNumber and ZSBT.IsSafeNumber(v) then return tostring(v) end
							return "<secret>"
						end
						Addon:Dbg("core", 4, "[AURA] FADE check silent=" .. safeDbg(silent)
							.. " init=" .. safeDbg(inInitWindow)
							.. " sid=" .. safeDbg(sid)
							.. " name=" .. safeDbg(name))
					else
						local ZSBTAddon = ZSBT and ZSBT.Addon
						if ZSBTAddon and ZSBTAddon.Print then
							local function safeDbg(v)
								if v == nil then return "nil" end
								if ZSBT.IsSafeString and ZSBT.IsSafeString(v) then return v end
								if ZSBT.IsSafeNumber and ZSBT.IsSafeNumber(v) then return tostring(v) end
								return "<secret>"
							end
							pcall(function()
								ZSBTAddon:Print("[AURA] FADE check silent=" .. safeDbg(silent)
									.. " init=" .. safeDbg(inInitWindow)
									.. " sid=" .. safeDbg(sid)
									.. " name=" .. safeDbg(name))
							end)
						end
					end
				end
				if silent ~= true and not inInitWindow then
					local okToShow = self:ShouldEmitBuffNotif(sid, false, isHarmful, name)
					if dl >= 4 then
						if Addon and Addon.Dbg then
							Addon:Dbg("core", 4, "[AURA] FADE okToShow=" .. tostring(okToShow))
						else
							local ZSBTAddon = ZSBT and ZSBT.Addon
							if ZSBTAddon and ZSBTAddon.Print then
								ZSBTAddon:Print("[AURA] FADE okToShow=" .. tostring(okToShow))
							end
						end
					end
					if okToShow then
						if sid and type(sid) == "number" then
							if dl >= 4 then
								if Addon and Addon.Dbg then
									Addon:Dbg("core", 4, "[AURA] FADE EMITTING sid=" .. tostring(sid))
								else
									local ZSBTAddon = ZSBT and ZSBT.Addon
									if ZSBTAddon and ZSBTAddon.Print then
										ZSBTAddon:Print("[AURA] FADE EMITTING sid=" .. tostring(sid))
									end
								end
							end
							self:EmitBuffNotification(sid, BuildAuraNotifText("-", name), {r = 0.6, g = 0.6, b = 0.6}, isHarmful and "debuffs" or "buffs", self:AuraNotifMeta(sid, name, false, isHarmful))
						else
							if dl >= 4 then
								if Addon and Addon.Dbg then
									local function safeDbg(v)
										if v == nil then return "nil" end
										if ZSBT.IsSafeString and ZSBT.IsSafeString(v) then return v end
										if ZSBT.IsSafeNumber and ZSBT.IsSafeNumber(v) then return tostring(v) end
										return "<secret>"
									end
									Addon:Dbg("core", 4, "[AURA] FADE EMITTING (no sid) name=" .. safeDbg(name))
								else
									local ZSBTAddon = ZSBT and ZSBT.Addon
									if ZSBTAddon and ZSBTAddon.Print then
										local function safeDbg(v)
											if v == nil then return "nil" end
											if ZSBT.IsSafeString and ZSBT.IsSafeString(v) then return v end
											if ZSBT.IsSafeNumber and ZSBT.IsSafeNumber(v) then return tostring(v) end
											return "<secret>"
										end
										pcall(function()
											ZSBTAddon:Print("[AURA] FADE EMITTING (no sid) name=" .. safeDbg(name))
										end)
									end
								end
							end
							self:EmitNotification(BuildAuraNotifText("-", name), {r = 0.6, g = 0.6, b = 0.6}, isHarmful and "debuffs" or "buffs", self:AuraNotifMeta(sid, name, false, isHarmful))
						end
					elseif dl >= 4 then
						if Addon and Addon.Dbg then
							Addon:Dbg("core", 4, "[AURA] FADE BLOCKED by ShouldEmitBuffNotif sid=" .. tostring(sid))
						else
							local ZSBTAddon = ZSBT and ZSBT.Addon
							if ZSBTAddon and ZSBTAddon.Print then
								ZSBTAddon:Print("[AURA] FADE BLOCKED by ShouldEmitBuffNotif sid=" .. tostring(sid))
							end
						end
					end
				end
				if type(sid) == "number" then
					local trg = ZSBT.Core and ZSBT.Core.Triggers
					if trg then
						-- Skip synthetic auras to prevent double events
						local isSynthetic = trg._syntheticAuraExpireAt and type(trg._syntheticAuraExpireAt[sid]) == "number"
						if isSynthetic then
							local now = GetTime and GetTime() or 0
							isSynthetic = now < (trg._syntheticAuraExpireAt[sid] or 0)
						end
						if not isSynthetic and trg.OnAuraFade then
							trg:OnAuraFade(sid, "core-rm")
						end
					end
				end
				if self._auraInstanceSpellIDs then self._auraInstanceSpellIDs[instanceId] = nil end
				if self._auraInstanceHarmfulSpellIDs then self._auraInstanceHarmfulSpellIDs[instanceId] = nil end
				if self._auraInstanceIsHarmful then self._auraInstanceIsHarmful[instanceId] = nil end
				if self._auraInstanceExpires then self._auraInstanceExpires[instanceId] = nil end
			end
		end
		if needsRescan then
			-- Set grace period BEFORE rescan so it catches the refreshed auras
			local graceStart = GetTime and GetTime() or 0
			self._auraGracePeriodUntil = graceStart + 1.0
			local dl = (Addon and Addon.GetDebugLevel and Addon:GetDebugLevel("core"))
				or (ZSBT.db and ZSBT.db.profile and ZSBT.db.profile.diagnostics and (ZSBT.db.profile.diagnostics.debugLevel or 0) or 0)
			if dl >= 4 then
				if Addon and Addon.Dbg then
					Addon:Dbg("core", 4, "[AURA] SET grace period (rescan) until=" .. tostring(self._auraGracePeriodUntil))
				else
					local ZSBTAddon = ZSBT and ZSBT.Addon
					if ZSBTAddon and ZSBTAddon.Print then
						ZSBTAddon:Print("[AURA] SET grace period (rescan) until=" .. tostring(self._auraGracePeriodUntil))
					end
				end
			end
			self:ScanPlayerAuras(nil)
			return
		end
        -- Set grace period AFTER processing removals to suppress gain notifications from instance ID refreshes
        -- This ensures fade notifications are shown before suppression kicks in
        local graceStart = GetTime and GetTime() or 0
        self._auraGracePeriodUntil = graceStart + 1.0
        local dl = (Addon and Addon.GetDebugLevel and Addon:GetDebugLevel("core"))
			or (ZSBT.db and ZSBT.db.profile and ZSBT.db.profile.diagnostics and (ZSBT.db.profile.diagnostics.debugLevel or 0) or 0)
        if dl >= 4 then
			if Addon and Addon.Dbg then
				Addon:Dbg("core", 4, "[AURA] SET grace period until=" .. tostring(self._auraGracePeriodUntil))
			else
				local ZSBTAddon = ZSBT and ZSBT.Addon
				if ZSBTAddon and ZSBTAddon.Print then
					ZSBTAddon:Print("[AURA] SET grace period until=" .. tostring(self._auraGracePeriodUntil))
				end
			end
		end
    end

    -- Fallback: if neither added nor removed, do full rescan
    if updateInfo then
        local okFull, vFull = pcall(_secGet, updateInfo, "isFullUpdate")
        local isFull = false
        if okFull and not isSecret(vFull) then
            local okCmp, isTrue = pcall(_secTrue, vFull)
            if okCmp and isTrue == true then
                isFull = true
            end
        end

        local okAdd, vAdd = pcall(_secGet, updateInfo, "addedAuras")
        local hasAdded = okAdd and type(vAdd) == "table" and not isSecret(vAdd) and safeHasAny(vAdd)

        local okRem, vRem = pcall(_secGet, updateInfo, "removedAuraInstanceIDs")
        local hasRemoved = okRem and type(vRem) == "table" and not isSecret(vRem) and safeHasAny(vRem)

        if not isFull and not hasAdded and not hasRemoved then
            self:ScanPlayerAuras(nil)
        end
    end
end

-- Perf span: covers every call site (UNIT_AURA dispatch, 0.20s combat
-- ticker, internal rescans) — self-calls through the method resolve the
-- wrapper too, so recursive rescans count as their own span.
local _rawScanPlayerAuras = Core.ScanPlayerAuras
function Core:ScanPlayerAuras(updateInfo, silent)
    local _perf = ZSBT.Perf
    local _pt0 = _perf and _perf.on and _perf.t()
    _rawScanPlayerAuras(self, updateInfo, silent)
    if _pt0 then _perf:done("aura.scan", _pt0) end
end

------------------------------------------------------------------------
-- Combat-text aura fallback
-- SPELL_AURA_* combat-text notices still fire when UNIT_AURA payloads go
-- secret in combat. Deduped against _auraReadAt so readable UNIT_AURA
-- updates always win.
------------------------------------------------------------------------
function Core:OnCombatTextAura(kind)
	if type(kind) ~= "string" then return end
	local gained = kind == "SPELL_AURA_START" or kind == "SPELL_AURA_START_HARMFUL"
	local faded  = kind == "SPELL_AURA_END" or kind == "SPELL_AURA_END_HARMFUL"
	if not (gained or faded) then return end
	if not (C_CombatText and C_CombatText.GetCurrentEventInfo) then return end
	local name = C_CombatText.GetCurrentEventInfo()
	if name == nil then return end
	local harmful = kind:find("HARMFUL", 1, true) ~= nil
	local at = GetTime and GetTime() or 0
	C_Timer.After(0.15, function()
		if not (Core.IsMasterEnabled and Core:IsMasterEnabled()) then return end
		if self._auraReadAt and self._auraReadAt >= at - 0.2 then return end
		-- Respect the same anti-spam windows the UNIT_AURA path uses.
		local now = GetTime and GetTime() or 0
		if self._auraInitInProgress or (self._suppressAurasUntil and now < self._suppressAurasUntil) then return end
		local safeName = (ZSBT.IsSafeString and ZSBT.IsSafeString(name)) and name or nil
		local okToShow = self:ShouldEmitBuffNotif(nil, gained, harmful, safeName, true)
		if not okToShow then return end
		local prefix = gained and "+" or "-"
		local color
		if gained then
			color = harmful and {r = 1.0, g = 0.4, b = 0.4} or {r = 0.5, g = 0.8, b = 1.0}
		else
			color = {r = 0.6, g = 0.6, b = 0.6}
		end
		-- Attribute the buff's icon from a same-frame helpful cast of your own;
		-- secret aura names can't be resolved to icons.
		local extraMeta = nil
		if gained and not harmful and self._lastCastSpellId
			and math.abs((self._lastCastAt or 0) - at) <= 0.005 then
			local spell = self._lastCastSpellId
			local helpful = false
			if C_Spell and C_Spell.IsSpellHelpful then
				local okH, resH = pcall(C_Spell.IsSpellHelpful, spell)
				helpful = okH and resH == true
			end
			if helpful then
				local tex = nil
				if C_Spell and C_Spell.GetSpellTexture then
					local okT, resT = pcall(C_Spell.GetSpellTexture, spell)
					if okT and type(resT) == "number" then tex = resT end
				end
				if not tex and GetSpellTexture then
					local okT2, resT2 = pcall(GetSpellTexture, spell)
					if okT2 and type(resT2) == "number" then tex = resT2 end
				end
				if tex then extraMeta = { spellIcon = tex } end
			end
		end
		-- Secret-name auras: name: rules can't match inside ShouldEmitBuffNotif,
		-- so carry the secret-visibility gate to the display layer instead.
		local visMeta = self:AuraNotifMeta(nil, name, gained, harmful)
		if visMeta then
			if type(extraMeta) ~= "table" then extraMeta = {} end
			for k, v in pairs(visMeta) do extraMeta[k] = v end
		end
		self:EmitNotification(BuildAuraNotifText(prefix, name), color, harmful and "debuffs" or "buffs", extraMeta)
	end)
end

------------------------------------------------------------------------
-- Buff recast pairing
-- Recasting a buff you already have refreshes it: no aura is added, and in
-- secret contexts the UNIT_AURA payload can't be read at all. A cast of a
-- spell we've previously seen as our own buff, within 0.5s of an unreadable
-- aura update, re-shows that buff's cached name/icon.
------------------------------------------------------------------------
function Core:TryRecastBuffMatch()
	local cast = self._pendingBuffCast
	if type(cast) ~= "table" then return end
	local now = GetTime and GetTime() or 0
	if now - (cast.at or 0) > 2.0 then
		self._pendingBuffCast = nil
		return
	end
	local unread = self._lastUnreadAuraAt
	if type(unread) ~= "number" or math.abs(cast.at - unread) > 0.5 then return end
	self._pendingBuffCast = nil
	local entry = self._buffSpellCache and self._buffSpellCache[cast.spell]
	if type(entry) ~= "table" then return end
	local now2 = GetTime and GetTime() or 0
	if self._auraInitInProgress or (self._suppressAurasUntil and now2 < self._suppressAurasUntil) then return end
	local okToShow = self:ShouldEmitBuffNotif(cast.spell, true, false, entry.name, true)
	if not okToShow then return end
	-- Mark the aura as handled so the combat-text fallback doesn't double it.
	self._auraReadAt = now2
	local extraMeta = nil
	if entry.icon ~= nil and (type(entry.icon) == "string" or type(entry.icon) == "number") then
		extraMeta = { spellIcon = entry.icon }
	end
	local visMeta = self:AuraNotifMeta(cast.spell, entry.name, true, false)
	if visMeta then
		if type(extraMeta) ~= "table" then extraMeta = {} end
		for k, v in pairs(visMeta) do extraMeta[k] = v end
	end
	self:EmitBuffNotification(cast.spell, BuildAuraNotifText("+", entry.name or "Aura"),
		{r = 0.5, g = 0.8, b = 1.0}, "buffs", extraMeta)
end

function Core:InitLootTracking()
    if self._lootFrame then return end

	local function getLootSettings()
		local p = ZSBT.db and ZSBT.db.profile
		local loot = p and p.loot
		if type(loot) ~= "table" then loot = {} end
		return loot
	end

	local function getTemplate(key, fallback)
		local p = ZSBT.db and ZSBT.db.profile
		local t = p and p.notificationsTemplates
		local v = t and t[key]
		if type(v) ~= "string" or v == "" then
			return fallback
		end
		return v
	end

	local function getMoneyFormat(key, fallback)
		local p = ZSBT.db and ZSBT.db.profile
		local t = p and p.notificationsMoneyFormat
		local v = t and t[key]
		if type(v) ~= "string" or v == "" then
			return fallback
		end
		return v
	end

	local function applyTemplate(tpl, ctx)
		if type(tpl) ~= "string" or tpl == "" then return nil end
		ctx = ctx or {}
		local out = tpl
		out = out:gsub("%%e", tostring(ctx.e or ""))
		out = out:gsub("%%a", tostring(ctx.a or ""))
		out = out:gsub("%%t", tostring(ctx.t or ""))
		return out
	end

	local function convertGlobalStringToPattern(gs)
		if type(gs) ~= "string" or gs == "" then return nil end
		local pat = gs
		pat = pat:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1")
		pat = pat:gsub("%%%%%d%$d", "(%%d+)")
		pat = pat:gsub("%%%%d", "(%%d+)")
		pat = pat:gsub("%%%%%d%$s", "(.+)")
		pat = pat:gsub("%%%%s", "(.+)")
		return "^" .. pat .. "$"
	end

	local function buildPatterns(defs)
		for i = 1, #defs do
			local k = defs[i] and defs[i].key
			defs[i].pat = k and convertGlobalStringToPattern(_G[k]) or nil
		end
		return defs
	end

	local lootDefs = buildPatterns({
		{ key = "LOOT_ITEM_SELF", isCreate = false },
		{ key = "LOOT_ITEM_SELF_MULTIPLE", isCreate = false },
		{ key = "LOOT_ITEM_CREATED_SELF", isCreate = true },
		{ key = "LOOT_ITEM_CREATED_SELF_MULTIPLE", isCreate = true },
		{ key = "LOOT_ITEM_PUSHED_SELF", isCreate = true },
		{ key = "LOOT_ITEM_PUSHED_SELF_MULTIPLE", isCreate = true },
	})

	local moneyDefs = buildPatterns({
		{ key = "YOU_LOOT_MONEY" },
		{ key = "LOOT_MONEY_SPLIT" },
	})

	local currencyDefs = buildPatterns({
		{ key = "CURRENCY_GAINED" },
		{ key = "CURRENCY_GAINED_MULTIPLE" },
		{ key = "CURRENCY_GAINED_MULTIPLE_BONUS" },
	})

	local function escapePattern(s)
		if type(s) ~= "string" then return nil end
		return (s:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1"))
	end

	local GOLD = (type(GOLD_AMOUNT) == "string") and GOLD_AMOUNT:gsub(L["%%d *"], "") or nil
	local SILVER = (type(SILVER_AMOUNT) == "string") and SILVER_AMOUNT:gsub(L["%%d *"], "") or nil
	local COPPER = (type(COPPER_AMOUNT) == "string") and COPPER_AMOUNT:gsub(L["%%d *"], "") or nil
	local GOLD_PAT = GOLD and escapePattern(GOLD) or nil
	local SILVER_PAT = SILVER and escapePattern(SILVER) or nil
	local COPPER_PAT = COPPER and escapePattern(COPPER) or nil

	local function parseMoneyStringToCopper(moneyString)
		if type(moneyString) ~= "string" or moneyString == "" then return nil end
		local g, s, c = 0, 0, 0
		if GOLD_PAT then g = tonumber(moneyString:match("(%d+)%s*" .. GOLD_PAT) or "0") or 0 end
		if SILVER_PAT then s = tonumber(moneyString:match("(%d+)%s*" .. SILVER_PAT) or "0") or 0 end
		if COPPER_PAT then c = tonumber(moneyString:match("(%d+)%s*" .. COPPER_PAT) or "0") or 0 end
		local total = g * 10000 + s * 100 + c
		if total <= 0 then return nil end
		return total
	end

	local function recolorMoneyString(moneyString)
		if type(moneyString) ~= "string" or moneyString == "" then return moneyString end
		local s = moneyString
		if GOLD_PAT then s = s:gsub("(%d+)%s*" .. GOLD_PAT, "|cffffd700%1|r" .. GOLD) end
		if SILVER_PAT then s = s:gsub("(%d+)%s*" .. SILVER_PAT, "|cff808080%1|r" .. SILVER) end
		if COPPER_PAT then s = s:gsub("(%d+)%s*" .. COPPER_PAT, "|cffeda55f%1|r" .. COPPER) end
		return s
	end

	local function tryMatch(defs, msg)
		for i = 1, #defs do
			local d = defs[i]
			local pat = d and d.pat
			if pat then
				local a, b, c = msg:match(pat)
				if a ~= nil then
					return d, a, b, c
				end
			end
		end
		return nil
	end

	local function shouldShowItem(itemLink)
		local loot = getLootSettings()
		local show = true
		local itemName, _, itemQuality, _, _, itemType = nil
		if C_Item and C_Item.GetItemInfo then
			itemName, _, itemQuality, _, _, itemType = C_Item.GetItemInfo(itemLink)
		elseif GetItemInfo then
			itemName, _, itemQuality, _, _, itemType = GetItemInfo(itemLink)
		end

		if type(itemName) == "string" and itemName ~= "" then
			if type(loot.itemsAllowed) == "table" and loot.itemsAllowed[itemName] then
				return true
			end
			if type(loot.itemExclusions) == "table" and loot.itemExclusions[itemName] then
				show = false
			end
		end

		if type(itemQuality) == "number" then
			if type(loot.qualityExclusions) == "table" and loot.qualityExclusions[itemQuality] then
				show = false
			end
		end

		if loot.alwaysShowQuestItems == true and type(itemType) == "string" then
			local questType = nil
			if C_Item and C_Item.GetItemClassInfo then
				questType = C_Item.GetItemClassInfo(LE_ITEM_CLASS_QUESTITEM or (Enum and Enum.ItemClass and Enum.ItemClass.Questitem))
			end
			if questType and itemType == questType then
				show = true
			end
		end

		if type(itemName) == "string" and itemName ~= "" then
			if type(loot.itemsAllowed) == "table" and loot.itemsAllowed[itemName] then
				show = true
			end
		end

		return show
	end

	self._lootFrame = (ZSBT.Perf and ZSBT.Perf.frame or CreateFrame)("LOOT")
	self._lootFrame:RegisterEvent("CHAT_MSG_LOOT")
	self._lootFrame:RegisterEvent("CHAT_MSG_MONEY")
    self._lootFrame:RegisterEvent("CHAT_MSG_CURRENCY")
    self._lootFrame:SetScript("OnEvent", function(_, event, msg)
        if not Core:IsMasterEnabled() then return end
        if not msg or type(msg) ~= "string" then return end
        if not ZSBT.IsSafeString(msg) then return end

        if event == "CHAT_MSG_MONEY" then
            local d, moneyString = tryMatch(moneyDefs, msg)
            local fmt = getMoneyFormat("lootMoney", "text")
            local text = nil
            if fmt == "icons" and GetCoinTextureString then
                local copper = parseMoneyStringToCopper(moneyString or msg)
                if copper then
                    text = GetCoinTextureString(copper)
                end
            end
            if not text then
                text = recolorMoneyString(moneyString or msg)
            end
            local tpl = getTemplate("lootMoney", "+%e")
            local out = applyTemplate(tpl, { e = text })
            if out and out ~= "" then
                Core:EmitNotification(out, {r = 1.0, g = 0.85, b = 0.0}, "lootMoney")
            end
        elseif event == "CHAT_MSG_LOOT" then
            local d, itemLinkOrName, amount = tryMatch(lootDefs, msg)
            local loot = getLootSettings()
            if d and d.isCreate == true and loot.showCreated ~= true then
                return
            end
            local itemLink = itemLinkOrName
            if type(itemLink) ~= "string" or itemLink == "" then
                return
            end
            if not shouldShowItem(itemLink) then
                return
            end
            local numLooted = tonumber(amount) or 1
            local total = nil
            if C_Item and C_Item.GetItemCount then
                total = C_Item.GetItemCount(itemLink)
            elseif GetItemCount then
                total = GetItemCount(itemLink)
            end
            if type(total) ~= "number" or total <= 0 then
                total = numLooted
            else
                total = total + numLooted
            end
            local tpl = getTemplate("lootItems", "+%a %e (%t)")
            local out = applyTemplate(tpl, { e = itemLink, a = numLooted, t = total })
            if out and out ~= "" then
                Core:EmitNotification(out, {r = 0.6, g = 0.4, b = 1.0}, "lootItems")
            end
        elseif event == "CHAT_MSG_CURRENCY" then
            local d, currencyLinkOrName, amount = tryMatch(currencyDefs, msg)
            local link = currencyLinkOrName
            if type(link) ~= "string" or link == "" then
                return
            end
            local numLooted = tonumber(amount) or 1
            local text = link
            local total = nil
            if C_CurrencyInfo and C_CurrencyInfo.GetCurrencyInfoFromLink then
                local info = C_CurrencyInfo.GetCurrencyInfoFromLink(link)
                if info and type(info.quantity) == "number" then
                    total = info.quantity
                end
            end
            if type(total) ~= "number" or total < 0 then
                total = 0
            end
            local tpl = getTemplate("lootCurrency", "+%a %e (%t)")
            local out = applyTemplate(tpl, { e = text, a = numLooted, t = total })
            if out and out ~= "" then
                Core:EmitNotification(out, {r = 1.0, g = 0.82, b = 0.0}, "lootCurrency")
            end
        end
    end)
end

------------------------------------------------------------------------
-- Honor / XP / Reputation Tracking
-- Backup path via CHAT_MSG events (COMBAT_TEXT_UPDATE may not fire
-- for all honor/XP gains, especially from quests/bonus events).
-- Dedup: COMBAT_TEXT_UPDATE path sets timestamps; CHAT_MSG skips if recent.
------------------------------------------------------------------------
Core._lastXPNotifAt = 0
Core._lastCompanionXPNotifAt = 0
Core._lastHonorNotifAt = 0
Core._lastRepNotifAt = 0
local PROGRESS_DEDUP_WINDOW = 1.0  -- 1 second dedup window

Core._utKillLastAt = 0
Core._utKillChain = 0

local _repChangePatterns = nil

local function _escapeLuaPattern(s)
	return (s:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1"))
end

local function _formatToLuaPattern(fmt)
	if type(fmt) ~= "string" or fmt == "" then return nil end
	local litPercent = "\002"
	local tokenS = "\003"
	local tokenD = "\004"
	local s = fmt
	s = s:gsub("%%%%", litPercent)
	s = s:gsub("%%[%d%$]*s", tokenS)
	s = s:gsub("%%[%d%$]*d", tokenD)
	s = _escapeLuaPattern(s)
	s = s:gsub(litPercent, "%%")
	s = s:gsub(tokenS, "(.+)")
	s = s:gsub(tokenD, "([%d,]+)")
	return s
end

local function _initRepChangePatterns()
	if _repChangePatterns then return end
	_repChangePatterns = {}

	local function add(fmt, sign)
		local pat = _formatToLuaPattern(fmt)
		if pat and pat ~= "" then
			table.insert(_repChangePatterns, { pat = pat, sign = sign })
		end
	end

	add(_G.FACTION_STANDING_INCREASED, 1)
	add(_G.FACTION_STANDING_INCREASED_GENERIC, 1)
	add(_G.FACTION_STANDING_INCREASED_ACH_BONUS, 1)
	add(_G.FACTION_STANDING_INCREASED_ACH_BONUS_GENERIC, 1)
	add(_G.FACTION_STANDING_DECREASED, -1)
	add(_G.FACTION_STANDING_DECREASED_GENERIC, -1)

	add(L["Reputation with %s increased by %d."], 1)
	add(L["Reputation with %s decreased by %d."], -1)
	add(L["Your reputation with %s has increased by %d."], 1)
	add(L["Your reputation with %s has decreased by %d."], -1)

	table.insert(_repChangePatterns, { pat = L["Reputation with (.+) increased by ([%d,]+)"], sign = 1 })
	table.insert(_repChangePatterns, { pat = L["Reputation with (.+) decreased by ([%d,]+)"], sign = -1 })
	table.insert(_repChangePatterns, { pat = L["Your reputation with (.+) has increased by ([%d,]+)"], sign = 1 })
	table.insert(_repChangePatterns, { pat = L["Your reputation with (.+) has decreased by ([%d,]+)"], sign = -1 })
end

function Core:ParseReputationChangeMessage(msg)
	_initRepChangePatterns()
	if type(msg) ~= "string" or msg == "" then return nil end

	for _, entry in ipairs(_repChangePatterns) do
		local a, b = msg:match(entry.pat)
		if a and b then
			local na = tonumber((tostring(a):gsub(",", "")))
			local nb = tonumber((tostring(b):gsub(",", "")))
			local faction, amount
			if na and not nb then
				amount = na
				faction = tostring(b)
			elseif nb and not na then
				amount = nb
				faction = tostring(a)
			elseif nb and na then
				amount = nb
				faction = tostring(a)
			else
				amount = tonumber((tostring(b):gsub(",", "")))
				faction = tostring(a)
			end

			if type(amount) == "number" and amount > 0 and faction and faction ~= "" then
				return entry.sign * amount, faction
			end
		end
	end

	return nil
end

function Core:GetWatchedFactionName()
	if C_Reputation and type(C_Reputation.GetWatchedFactionData) == "function" then
		local data = C_Reputation.GetWatchedFactionData()
		if data and type(data.name) == "string" and data.name ~= "" then
			return data.name
		end
	end

	if type(GetWatchedFactionInfo) == "function" then
		local name = GetWatchedFactionInfo()
		if type(name) == "string" and name ~= "" then
			return name
		end
	end

	return nil
end

Core._lastWatchedRepValue = Core._lastWatchedRepValue

function Core:GetWatchedReputationValue()
	if type(GetWatchedFactionInfo) == "function" then
		local name, _, _, _, _, barValue = GetWatchedFactionInfo()
		if type(name) == "string" and name ~= "" and type(barValue) == "number" then
			return barValue, name
		end
	end

	if C_Reputation and type(C_Reputation.GetWatchedFactionData) == "function" then
		local data = C_Reputation.GetWatchedFactionData()
		if data and type(data.name) == "string" and data.name ~= "" then
			local candidates = { "currentReputation", "currentStanding", "barValue", "currentValue", "value" }
			for _, k in ipairs(candidates) do
				if type(data[k]) == "number" then
					return data[k], data.name
				end
			end
		end
	end

	return nil
end

function Core:ComputeWatchedReputationDelta()
	local current, name = self:GetWatchedReputationValue()
	if type(current) ~= "number" then
		return nil
	end
	local prev = self._lastWatchedRepValue
	self._lastWatchedRepValue = current
	if type(prev) ~= "number" then
		return nil
	end
	local delta = current - prev
	if delta == 0 then
		return nil
	end
	return delta, name
end

function Core:InitProgressTracking()
    if self._progressFrame then return end
    self._progressFrame = (ZSBT.Perf and ZSBT.Perf.frame or CreateFrame)("PROG")
    self._progressFrame:RegisterEvent("CHAT_MSG_COMBAT_XP_GAIN")
	self._progressFrame:RegisterEvent("CHAT_MSG_SYSTEM")
	self._progressFrame:RegisterEvent("CHAT_MSG_COMBAT_MISC_INFO")
    self._progressFrame:RegisterEvent("CHAT_MSG_COMBAT_HONOR_GAIN")
    self._progressFrame:RegisterEvent("CHAT_MSG_COMBAT_FACTION_CHANGE")
	pcall(function() self._progressFrame:RegisterEvent("CHAT_MSG_COMBAT_FACTION_CHANGE_STAT") end)
	if not self._companionXPChatHooked then
		self._companionXPChatHooked = true
		pcall(function()
			local function hookChatFrame(f)
				if not f or type(f) ~= "table" then return end
				if type(f.AddMessage) ~= "function" then return end
				hooksecurefunc(f, "AddMessage", function(_, text)
					if not Core:IsMasterEnabled() then return end
					if type(text) ~= "string" then return end
					local isSafeText = (ZSBT.IsSafeString and ZSBT.IsSafeString(text)) == true
					-- WoW 12.x can pass "secret" strings through chat output; never index/match them.
					if not isSafeText then return end
					local dl = (Addon and Addon.GetDebugLevel and Addon:GetDebugLevel("diagnostics"))
						or (ZSBT.db and ZSBT.db.profile and ZSBT.db.profile.diagnostics and (ZSBT.db.profile.diagnostics.debugLevel or 0) or 0)
					local okName, playerName = pcall(UnitName, "player")
					if not okName or type(playerName) ~= "string" then playerName = nil end
					local who, amt = text:match(L["(.+) has gained (%d[%d,]+) experience"])
					if not who or not amt then
						who, amt = text:match(L["(.+) gains (%d[%d,]+) experience"])
					end
					if not who or not amt then return end
					if playerName and who == playerName then return end
					local tNow = GetTime()
					if (tNow - (Core._lastCompanionXPNotifAt or 0)) < PROGRESS_DEDUP_WINDOW then return end
					local xp = amt:gsub(",", "")
					Core._lastCompanionXPNotifAt = tNow
					local whoLabel = who
					if not (ZSBT.IsSafeString and ZSBT.IsSafeString(whoLabel)) then
						whoLabel = "Companion"
					end
					Core:EmitNotification("+" .. xp .. " XP (" .. whoLabel .. ")", {r = 0.6, g = 0.4, b = 1.0}, "companionXP")
					if dl >= 4 and Addon and Addon.Dbg then
						local okS, sText = pcall(tostring, text)
						if not okS or type(sText) ~= "string" or not (ZSBT.IsSafeString and ZSBT.IsSafeString(sText)) then sText = "<secret>" end
						Addon:Dbg("diagnostics", 4, "[XPDBG] ev=CHATFRAME safe=" .. tostring(isSafeText)
							.. " who=" .. tostring(whoLabel)
							.. " xp=" .. tostring(xp)
							.. " msg=" .. sText)
					elseif dl >= 4 and ZSBT.Addon and ZSBT.Addon.Print then
						local okS, sText = pcall(tostring, text)
						if not okS or type(sText) ~= "string" or not (ZSBT.IsSafeString and ZSBT.IsSafeString(sText)) then sText = "<secret>" end
						ZSBT.Addon:Print("[XPDBG] ev=CHATFRAME safe=" .. tostring(isSafeText) .. " who=" .. tostring(whoLabel) .. " xp=" .. tostring(xp) .. " msg=" .. sText)
					end
				end)
			end
			hookChatFrame(DEFAULT_CHAT_FRAME)
			hookChatFrame(ChatFrame1)
		end)
	end
    self._progressFrame:SetScript("OnEvent", function(_, event, msg)
        if not Core:IsMasterEnabled() then return end
        if not msg or type(msg) ~= "string" then return end
		local isSafe = (ZSBT.IsSafeString and ZSBT.IsSafeString(msg)) == true
		local dl = (Addon and Addon.GetDebugLevel and Addon:GetDebugLevel("diagnostics"))
			or (ZSBT.db and ZSBT.db.profile and ZSBT.db.profile.diagnostics and (ZSBT.db.profile.diagnostics.debugLevel or 0) or 0)
		local isXPEvent = event == "CHAT_MSG_COMBAT_XP_GAIN" or event == "CHAT_MSG_SYSTEM" or event == "CHAT_MSG_COMBAT_MISC_INFO"
		if not isSafe and not isXPEvent then return end
        local t = GetTime()

		if event == "CHAT_MSG_COMBAT_XP_GAIN" or event == "CHAT_MSG_SYSTEM" or event == "CHAT_MSG_COMBAT_MISC_INFO" then
			local okName, playerName = pcall(UnitName, "player")
			if not okName or type(playerName) ~= "string" then playerName = nil end
			local xp, whoXP = nil, nil
			pcall(function()
				xp = msg:match(L["You gain (%d[%d,]+) experience"])
				if not xp then
					-- Forever/Classic-style: "<mob> dies, you gain 70 experience."
					xp = msg:match(L["you gain (%d[%d,]+) experience"])
				end
				if not xp then
					local who, amt = msg:match(L["(.+) gains (%d[%d,]+) experience"])
					if not who or not amt then
						who, amt = msg:match(L["(.+) has gained (%d[%d,]+) experience"])
					end
					if who and amt then
						if playerName and who == playerName then
							xp = amt
						else
							whoXP = who
							xp = amt
						end
					end
				end
			end)
			if dl >= 4 and Addon and Addon.Dbg then
				local okS, sMsg = pcall(tostring, msg)
				if not okS or type(sMsg) ~= "string" or not (ZSBT.IsSafeString and ZSBT.IsSafeString(sMsg)) then sMsg = "<secret>" end
				Addon:Dbg("diagnostics", 4, "[XPDBG] ev=" .. tostring(event)
					.. " safe=" .. tostring(isSafe)
					.. " who=" .. tostring(whoXP)
					.. " xp=" .. tostring(xp)
					.. " msg=" .. sMsg)
			elseif dl >= 4 and ZSBT.Addon and ZSBT.Addon.Print then
				local okS, sMsg = pcall(tostring, msg)
				if not okS or type(sMsg) ~= "string" or not (ZSBT.IsSafeString and ZSBT.IsSafeString(sMsg)) then sMsg = "<secret>" end
				ZSBT.Addon:Print("[XPDBG] ev=" .. tostring(event) .. " safe=" .. tostring(isSafe) .. " who=" .. tostring(whoXP) .. " xp=" .. tostring(xp) .. " msg=" .. sMsg)
			end
			if xp then
				xp = xp:gsub(",", "")
				if whoXP and whoXP ~= "" then
					if (t - Core._lastCompanionXPNotifAt) < PROGRESS_DEDUP_WINDOW then return end
					Core._lastCompanionXPNotifAt = t
					local whoLabel = whoXP
					if not (ZSBT.IsSafeString and ZSBT.IsSafeString(whoLabel)) then
						whoLabel = "Companion"
					end
					Core:EmitNotification("+" .. xp .. " XP (" .. whoLabel .. ")", {r = 0.6, g = 0.4, b = 1.0}, "companionXP")
				elseif isSafe then
					if (t - Core._lastXPNotifAt) < PROGRESS_DEDUP_WINDOW then return end
					Core._lastXPNotifAt = t
					local xpConf = Core.GetNotificationPerTypeConfig and Core:GetNotificationPerTypeConfig("playerXP")
					local xpMeta = { sparkle = not (type(xpConf) == "table" and xpConf.sparkle == false) }
					if type(xpConf) == "table" then
						if xpConf.sparkleUseEventColor == false and type(xpConf.sparkleColor) == "table" then
							xpMeta.sparkleColor = xpConf.sparkleColor
						end
						if type(xpConf.sparkleStyle) == "string" and xpConf.sparkleStyle ~= "" then
							xpMeta.sparkleStyle = xpConf.sparkleStyle
						end
						if type(xpConf.sparkleScale) == "number" then xpMeta.sparkleScale = xpConf.sparkleScale end
						if type(xpConf.sparkleDuration) == "number" then xpMeta.sparkleDuration = xpConf.sparkleDuration end
					end
					Core:EmitNotification("+" .. xp .. " XP", {r = 0.6, g = 0.4, b = 1.0}, "playerXP", xpMeta)
				end
			end
        elseif event == "CHAT_MSG_COMBAT_HONOR_GAIN" then
            if (t - Core._lastHonorNotifAt) < PROGRESS_DEDUP_WINDOW then return end
            local honor = msg:match(L["(%d[%d,]+) honor"])
            if honor then
                honor = honor:gsub(",", "")
                Core._lastHonorNotifAt = t
				Core:EmitNotification("+" .. honor .. L[" Honor"], {r = 1.0, g = 0.5, b = 0.0}, "honor")
            end
		elseif event == "CHAT_MSG_COMBAT_FACTION_CHANGE" or event == "CHAT_MSG_COMBAT_FACTION_CHANGE_STAT" then
			if (t - Core._lastRepNotifAt) < PROGRESS_DEDUP_WINDOW then return end
			local delta, faction = Core:ParseReputationChangeMessage(msg)
			if delta and faction then
				Core._lastRepNotifAt = t
				if delta > 0 then
					Core:EmitNotification("+" .. tostring(delta) .. " " .. faction, {r = 0.0, g = 0.8, b = 0.6}, "reputation")
				else
					Core:EmitNotification(tostring(delta) .. " " .. faction, {r = 0.8, g = 0.2, b = 0.2}, "reputation")
				end
			end
        end
    end)
end

------------------------------------------------------------------------
-- Power Gain Notifications
-- Fires when player reaches max resource (100 Rage, full combo pts, etc.)
------------------------------------------------------------------------
Core._lastPowerPct = {}

function Core:InitPowerTracking()
    if self._powerFrame then return end
    self._powerFrame = (ZSBT.Perf and ZSBT.Perf.frame or CreateFrame)("POWER")
    self._powerFrame:RegisterUnitEvent("UNIT_POWER_UPDATE", "player")
    self._powerFrame:SetScript("OnEvent", function(_, event, unit, powerType)
        if unit ~= "player" then return end
        if not Core:IsMasterEnabled() then return end

        -- Track every power type this class can use so each resource's
        -- "Resource Full" text notification fires independently.
        local types = {}
        for i = 0, 20 do
            if ZSBT.CpPowerTypeAllowed and ZSBT.CpPowerTypeAllowed(i) then
                types[#types + 1] = i
            end
        end
        if #types == 0 then
            local pType = UnitPowerType("player")
            if pType ~= nil then types[1] = pType end
        end

        for _, pt in ipairs(types) do
            local current = UnitPower("player", pt)
            local max = UnitPowerMax("player", pt)

            if ZSBT.IsSafeNumber(current) and ZSBT.IsSafeNumber(max) and max > 0 then
                local pct = (current / max) * 100
                local prevPct = Core._lastPowerPct[pt] or 0
                Core._lastPowerPct[pt] = pct

                -- Notify at full resource. Per-resource opt-in: the
                -- "power_<pt>" flag must be explicitly enabled in that
                -- resource's config window (absent = off, so classes with
                -- several power types don't spam "X Full!" texts).
                if pct >= 100 and prevPct < 100 then
                    local p = ZSBT.db and ZSBT.db.profile
                    local n = p and p.notifications
                    if n and n["power_" .. pt] == true then
                        Core:EmitNotificationTemplate("power_" .. pt, "%e Full!",
                            { e = ZSBT.PowerTypeName and ZSBT.PowerTypeName(pt) or "Resource" },
                            {r = 1.0, g = 0.6, b = 0.0})
                    end
                end
            end
        end
    end)
end

------------------------------------------------------------------------
-- Resource Counter
-- Persistent on-screen counters for unit power types (combo points,
-- soul shards, mana, etc.), one frame per configured power type.
------------------------------------------------------------------------

local CP_ANCHORS = {
    ["Top Left"]     = { fx = -1, fy =  1 },
    ["Top"]          = { fx =  0, fy =  1 },
    ["Top Right"]    = { fx =  1, fy =  1 },
    ["Left"]         = { fx = -1, fy =  0 },
    ["Center"]       = { fx =  0, fy =  0 },
    ["Right"]        = { fx =  1, fy =  0 },
    ["Bottom Left"]  = { fx = -1, fy = -1 },
    ["Bottom"]       = { fx =  0, fy = -1 },
    ["Bottom Right"] = { fx =  1, fy = -1 },
}

local CP_MAX_PIPS = 12
local CP_PIP_SIZE = 12
local CP_PIP_SPACING = 18

-- DK rune slot shapes (power type 5). White-with-alpha TGAs tinted by the
-- counter's color settings; "square" could reuse WHITE8X8 but keeping all
-- four in Media keeps the code path uniform.
local RUNE_SHAPE_TEX = {
    square  = "Interface\\AddOns\\ZSBT\\Media\\Textures\\ZSBT_Rune_Square.tga",
    diamond = "Interface\\AddOns\\ZSBT\\Media\\Textures\\ZSBT_Rune_Diamond.tga",
    circle  = "Interface\\AddOns\\ZSBT\\Media\\Textures\\ZSBT_Rune_Circle.tga",
    hexagon = "Interface\\AddOns\\ZSBT\\Media\\Textures\\ZSBT_Rune_Hexagon.tga",
}

------------------------------------------------------------------------
-- Resource counters are keyed by power type under
-- profile.resourceCounters[powerType]. Legacy profiles keep their single
-- counter settings in flat comboPoints.* keys; the first access migrates
-- them onto the effective power type (saved powerType when the class can
-- use it, otherwise the unit's main power).
------------------------------------------------------------------------

-- Power types each class can actually use. UnitPowerMax returns a positive
-- max for EVERY power type (combo points reads 5 even on a warlock), so
-- "readable value" checks alone cannot filter — gate by class token.
local ZSBT_CP_CLASS_POWERS = {
	WARRIOR      = { [1] = true },
	PALADIN      = { [0] = true, [9] = true },
	HUNTER       = { [2] = true },
	ROGUE        = { [3] = true, [4] = true },
	PRIEST       = { [0] = true, [13] = true },
	DEATHKNIGHT  = { [5] = true, [6] = true },
	SHAMAN       = { [0] = true, [11] = true },
	MAGE         = { [0] = true, [16] = true },
	WARLOCK      = { [0] = true, [7] = true },
	MONK         = { [3] = true, [12] = true },
	DRUID        = { [0] = true, [1] = true, [3] = true, [4] = true },
	DEMONHUNTER  = { [17] = true, [18] = true },
	EVOKER       = { [0] = true },
}

function ZSBT.CpPowerTypeAllowed(i)
	local _, classToken = UnitClass("player")
	local allowed = classToken and ZSBT_CP_CLASS_POWERS[classToken]
	if not allowed then return true end
	if allowed[i] then return true end
	-- Always allow the unit's current main power type so forms/specs we
	-- didn't enumerate still work.
	local main = UnitPowerType and UnitPowerType("player")
	return i == main
end

local CP_POWER_NAMES = {
	[0] = "Mana", [1] = "Rage", [2] = "Focus", [3] = "Energy",
	[4] = "Combo Points", [5] = "Runes", [6] = "Runic Power",
	[7] = "Soul Shards", [8] = "Astral Power", [9] = "Holy Power",
	[11] = "Maelstrom", [12] = "Chi", [13] = "Insanity",
	[16] = "Arcane Charges", [17] = "Fury", [18] = "Pain",
}

function ZSBT.PowerTypeName(i)
	return CP_POWER_NAMES[tonumber(i) or -1] or ("Power " .. tostring(i))
end

-- Retail 12.x secrets the *current* value of primary power types (mana,
-- rage, ...) while capped count resources (combo points, soul shards, ...)
-- stay readable. C_Secrets.ShouldUnitPowerBeSecret is the authoritative
-- per-type answer; older clients lack it and report false (readable).
function ZSBT.PowerTypeSecret(i)
	if C_Secrets and C_Secrets.ShouldUnitPowerBeSecret then
		local ok, res = pcall(C_Secrets.ShouldUnitPowerBeSecret, "player", tonumber(i))
		if ok and type(res) == "boolean" then return res end
	end
	return false
end

local function CpEffectivePowerType()
	local p = ZSBT.db and ZSBT.db.profile
	local cp = p and p.comboPoints
	local saved = cp and tonumber(cp.powerType)
	if saved and ZSBT.CpPowerTypeAllowed(saved)
		and not ZSBT.PowerTypeSecret(saved) then
		return saved
	end
	local main = UnitPowerType and UnitPowerType("player")
	if main ~= nil and not ZSBT.PowerTypeSecret(main) then return main end
	-- Main power is secret (e.g. warlock mana on Retail): fall back to the
	-- first class-allowed, non-secret type with a real pool.
	for i = 0, 20 do
		if ZSBT.CpPowerTypeAllowed(i) and not ZSBT.PowerTypeSecret(i) then
			local mx = UnitPowerMax and UnitPowerMax("player", i)
			if ZSBT.IsSafeNumber(mx) and mx > 0 then return i end
		end
	end
	return (main ~= nil) and main or (saved or 0)
end

-- Read accessor: returns the counter config for a power type, or nil.
-- Lazily migrates the legacy flat comboPoints.* block the first time.
function ZSBT.ResourceCounterConfig(powerType)
	powerType = tonumber(powerType)
	if not powerType then return nil end
	local p = ZSBT.db and ZSBT.db.profile
	local rc = p and p.resourceCounters
	if rc == nil then
		rc = {}
		p.resourceCounters = rc
		local cp = p.comboPoints
		if cp then
			local pt = CpEffectivePowerType()
			local dst = {}
			for k, v in pairs(cp) do
				if k ~= "powerType" then dst[k] = v end
			end
			rc[pt] = dst

			-- Carry the legacy global "power" notification settings over to
			-- the per-resource "power_<pt>" category (once).
			local nkey = "power_" .. pt
			if type(p.notifications) == "table" and p.notifications[nkey] == nil and p.notifications.power ~= nil then
				p.notifications[nkey] = p.notifications.power
			end
			if type(p.notificationsTemplates) == "table" and p.notificationsTemplates[nkey] == nil and p.notificationsTemplates.power ~= nil then
				p.notificationsTemplates[nkey] = p.notificationsTemplates.power
			end
			if type(p.notificationsRouting) == "table" and p.notificationsRouting[nkey] == nil and p.notificationsRouting.power ~= nil then
				p.notificationsRouting[nkey] = p.notificationsRouting.power
			end
			if type(p.notificationsPerType) == "table" and p.notificationsPerType[nkey] == nil and type(p.notificationsPerType.power) == "table" then
				p.notificationsPerType[nkey] = p.notificationsPerType.power
			end
		end
	end
	return rc[powerType]
end

-- Sensible out-of-box appearance for a counter created from scratch
-- (enabled stays unset so "Show Resource Tracker" begins off).
local RC_DEFAULTS = {
	attachArea = "None",
	anchor = "Bottom",
	xOffset = 7,
	yOffset = 128,
	format = "pips",
	color = { r = 0.8274510502815247, g = 0.0, b = 0.03921568766236305 },
	emptyColor = { r = 0.35, g = 0.35, b = 0.35 },
	outlineColor = { r = 0.0, g = 0.0, b = 0.0 },
	fontSize = 0,
	fontOverride = true,
	fontFace = "ZSBT: Bungee",
	fontOutline = "Thin",
	fontScale = 2.0,
	width = 257,
	height = 77,
	hideAtZero = true,
	hideOutOfCombat = true,
	fullSoundEnabled = false,
	fullSoundKey = "None",
	fullEffect = "none",
}

-- Write accessor: ensures profile.resourceCounters exists (running the
-- legacy migration if needed) and returns the slot for powerType.
function ZSBT.ResourceCounterConfigWrite(powerType)
	powerType = tonumber(powerType)
	if not powerType then return nil end
	ZSBT.ResourceCounterConfig(0) -- force migration/init
	local p = ZSBT.db and ZSBT.db.profile
	local rc = p and p.resourceCounters
	if not rc then return nil end
	local s = rc[powerType]
	if not s then
		s = {}
		for k, v in pairs(RC_DEFAULTS) do s[k] = v end
		rc[powerType] = s
	end
	return s
end

-- Edit mode is shared: scroll-area unlock OR the counter's own unlock.
local function CpEditUnlocked()
    return (ZSBT.IsScrollAreasUnlocked and ZSBT.IsScrollAreasUnlocked())
        or ZSBT._cpUnlocked == true
end

function ZSBT.IsResourceCounterUnlocked()
    return ZSBT._cpUnlocked == true
end

function ZSBT.ToggleResourceCounterUnlock()
    ZSBT._cpUnlocked = not (ZSBT._cpUnlocked == true)
    if ZSBT.RefreshComboPoints then ZSBT.RefreshComboPoints() end
end

-- Gold border shown around the counter while it is in edit mode. Built from
-- edge textures (SetBackdrop is unavailable on this client's frames).
local function SetCpBorder(frame, on)
    if on then
        if not frame._cpBorder then
            local edges = {}
            for _, e in ipairs({
                { "TOPLEFT", "TOPRIGHT", 1, -1, -1, -3 },
                { "BOTTOMLEFT", "BOTTOMRIGHT", 1, 3, -1, 1 },
                { "TOPLEFT", "BOTTOMLEFT", 1, -1, 3, 1 },
                { "TOPRIGHT", "BOTTOMRIGHT", -3, -1, -1, 1 },
            }) do
                local t = frame:CreateTexture(nil, "OVERLAY")
                t:SetColorTexture(1, 0.82, 0, 0.9)
                t:SetPoint("TOPLEFT", frame, e[1], e[3], e[4])
                t:SetPoint("BOTTOMRIGHT", frame, e[2], e[5], e[6])
                t:Hide()
                edges[#edges + 1] = t
            end
            frame._cpBorder = edges
        end
        for _, t in ipairs(frame._cpBorder) do t:Show() end
    elseif frame._cpBorder then
        for _, t in ipairs(frame._cpBorder) do t:Hide() end
    end
end

local function ResolveCpFont(cfg)
    local profile = ZSBT.db and ZSBT.db.profile
    local general = profile and profile.general and profile.general.font or {}
    local LSM = LibStub("LibSharedMedia-3.0", true)
    local override = cfg and cfg.fontOverride == true
    local faceKey = general.face
    if override and type(cfg.fontFace) == "string" and cfg.fontFace ~= "" then
        faceKey = cfg.fontFace
    end
    local face = "Fonts\\FRIZQT__.TTF"
    local fetched = LSM and faceKey and LSM:Fetch("font", faceKey)
    if fetched then face = fetched end
    local size = tonumber(cfg and cfg.fontSize) or 0
    if size <= 0 then
        local sc = override and (tonumber(cfg.fontScale) or 1.0) or 1.0
        size = math.max(8, math.floor(((tonumber(general.size) or 16) * sc) + 0.5))
    end
    local outlineKey = general.outline or "Thin"
    if override and type(cfg.fontOutline) == "string" and cfg.fontOutline ~= "" then
        outlineKey = cfg.fontOutline
    end
    local outline = (ZSBT.OUTLINE_STYLES and ZSBT.OUTLINE_STYLES[outlineKey]) or "OUTLINE"
    return face, size, outline
end

local function PositionComboPoints(frame, cfg)
    local areaName = cfg.attachArea
    local areas = ZSBT.db and ZSBT.db.profile and ZSBT.db.profile.scrollAreas
    local area = areaName and areaName ~= "" and areaName ~= "None" and areas and areas[areaName]

    -- Include live area geometry so dragging a scroll area re-anchors the counter.
    local geo = ""
    if area then
        geo = "|" .. tostring(area.xOffset) .. "," .. tostring(area.yOffset)
            .. "," .. tostring(area.width) .. "," .. tostring(area.height)
    end
    local posKey = table.concat({
        tostring(cfg.attachArea), tostring(cfg.anchor),
        tostring(cfg.xOffset), tostring(cfg.yOffset), geo,
    }, "|")
    if frame._cpPosKey == posKey then return end
    frame._cpPosKey = posKey

    local px, py = tonumber(cfg.xOffset) or 0, tonumber(cfg.yOffset) or 0
    if area then
        local a = CP_ANCHORS[cfg.anchor]
        if not a and type(cfg.anchor) == "string" then
            a = CP_ANCHORS[cfg.anchor:sub(1, 1):upper() .. cfg.anchor:sub(2):lower()]
        end
        a = a or CP_ANCHORS["Center"] or { fx = 0, fy = 0 }
        px = (tonumber(area.xOffset) or 0) + a.fx * ((tonumber(area.width) or 100) / 2)
        py = (tonumber(area.yOffset) or 0) + a.fy * ((tonumber(area.height) or 100) / 2)
    end
    frame:ClearAllPoints()
    frame:SetPoint("CENTER", UIParent, "CENTER", px, py)
end

-- Full-effect styles animate the counter's own pip textures / text and LOOP
-- while the resource stays at max, giving a persistent "ready" indicator.
-- The ticker is stopped by RefreshComboPoints the moment the value drops.
local CP_FX_DUR = {
    ignite = 1.2, chromatic = 1.6, shatter = 1.4, afterimage = 1.6,
}

local RefreshComboPoints -- forward declaration (defined below)

local function HsvToRgb(h, s, v)
    h = (h % 360) / 60
    local i = math.floor(h) % 6
    local f = h - math.floor(h)
    local p, q, t = v * (1 - s), v * (1 - s * f), v * (1 - s * (1 - f))
    if i == 0 then return v, t, p
    elseif i == 1 then return q, v, p
    elseif i == 2 then return p, v, t
    elseif i == 3 then return p, q, v
    elseif i == 4 then return t, p, v
    else return v, p, q end
end

local function CpFxUpdate(frame, cfg)
    local st = frame._cpFx
    if not st then return end
    local p = (GetTime() - st.t0) / st.dur
    if p >= 1 then
        -- Loop: the effect runs continuously while the resource is maxed.
        -- RefreshComboPoints cancels the ticker when the value drops.
        st.t0 = GetTime()
        p = 0
        if st.style == "shatter" and st.dirs then
            for i = 1, st.mx do
                local a = math.random() * 6.28318
                local d = 20 + math.random() * 30
                st.dirs[i] = { math.cos(a) * d, math.sin(a) * d }
            end
        end
    end

    local style = st.style
    local gx, gy, gs, ga = 0, 0, 1, 1
    local hueFx = nil
    local flicker = nil

    if style == "ignite" then
        gs = 1 + 0.07 * math.sin(p * math.pi * 4)
        flicker = (math.sin(p * math.pi * 6) > 0) and 0.75 or 0.15
    elseif style == "chromatic" then
        hueFx = (p * 360) % 360
    elseif style == "afterimage" then
        gs = 1 + 0.22 * math.sin(p * math.pi * 2)
    end

    local pips = frame._cpPips
    local backs = frame._cpPipBacks
    local onR, onG, onB = st.onR, st.onG, st.onB

    for i = 1, st.mx do
        local pip = pips[i]
        local back = backs[i]
        local dx, dy, s, a = gx, gy, gs, ga

        if style == "shatter" then
            local d = st.dirs[i]
            if p < 0.55 then
                local q = p / 0.55
                dx, dy = d[1] * q, d[2] * q
                s, a = 1 - 0.55 * q, 1 - q
            else
                local q = (p - 0.55) / 0.45
                dx, dy = d[1] * (1 - q), d[2] * (1 - q)
                s, a = 0.45 + 0.55 * q, q
            end
        end

        local x = st.xs[i] + dx
        local psz = math.max(2, st.pipSize * s)
        pip:SetSize(psz, psz)
        pip:ClearAllPoints()
        pip:SetPoint("CENTER", frame, "CENTER", x, dy)
        pip:SetAlpha(a)
        if i <= st.cur and (hueFx or flicker) then
            local r, g, b = onR, onG, onB
            if hueFx then
                r, g, b = HsvToRgb(hueFx + i * 25, 0.85, 1)
            elseif flicker then
                r = onR + (1 - onR) * flicker
                g = onG + (1 - onG) * flicker
                b = onB + (1 - onB) * flicker
            end
            pip:SetVertexColor(r, g, b, a)
        end

        local bSize = st.backSize * s
        if style == "afterimage" then
            bSize = st.backSize * (1 + 0.55 * math.sin(math.pi * 2 * p))
        end
        back:SetSize(math.max(2, bSize), math.max(2, bSize))
        back:ClearAllPoints()
        back:SetPoint("CENTER", frame, "CENTER", x, dy)
        back:SetAlpha(0.9 * a)
    end

    local fs = frame._cpText
    if fs then
        fs:ClearAllPoints()
        fs:SetPoint("CENTER", frame, "CENTER", gx, gy)
        fs:SetAlpha(ga)
        if gs ~= 1 and st.fsFace then
            fs:SetFont(st.fsFace, math.max(8, st.fsSize * gs), st.fsOutline)
        end
    end
end

-- Fires the full-resource celebration on the counter's own pips/text. The
-- ticker loops until StopComboPointsFx cancels it (value drops or hides).
local function FireComboPointsEffect(frame, cfg, cur, mx)
    local style = cfg.fullEffect or "ignite"
    local dur = CP_FX_DUR[style]
    if not dur then return end
    local pips = frame._cpPips
    if not pips then return end

    local fw = frame:GetWidth() or 200
    local fh = frame:GetHeight() or 26
    local spacing = fw / mx
    local pipSize = math.min(fh - 8, spacing / 1.5)
    pipSize = math.max(5, math.min(48, pipSize))
    local xs = {}
    for i = 1, mx do xs[i] = (i - (mx + 1) / 2) * spacing end

    local fs = frame._cpText
    local fsFace, fsSize, fsOutline = nil, nil, nil
    if fs then fsFace, fsSize, fsOutline = fs:GetFont() end

    local on = cfg.color or { r = 1, g = 0.82, b = 0 }
    local st = {
        style = style, t0 = GetTime(), dur = dur, mx = mx, cur = cur,
        xs = xs, spacing = spacing, pipSize = pipSize, backSize = pipSize + 4,
        onR = on.r or 1, onG = on.g or 0.82, onB = on.b or 0,
        fsFace = fsFace, fsSize = fsSize, fsOutline = fsOutline,
        dirs = nil,
    }
    if style == "shatter" then
        st.dirs = {}
        for i = 1, mx do
            local a = math.random() * 6.28318
            local d = 20 + math.random() * 30
            st.dirs[i] = { math.cos(a) * d, math.sin(a) * d }
        end
    end

    if frame._cpFxTicker then
        frame._cpFxTicker:Cancel()
        frame._cpFxTicker = nil
    end
    frame._cpFx = st
    frame._cpFxTicker = C_Timer.NewTicker(0.033, function()
        local _perf = ZSBT.Perf
        local _pt0 = _perf and _perf.on and _perf.t()
        CpFxUpdate(frame, cfg)
        if _pt0 then _perf:done("fx.cp", _pt0) end
    end)
end

-- Cancels the looping full effect and restores the text element. Pip visuals
-- are re-laid-out canonically by the next RefreshComboPoints pass.
local function StopComboPointsFx(frame)
    if frame._cpFxTicker then
        frame._cpFxTicker:Cancel()
        frame._cpFxTicker = nil
    end
    local st = frame._cpFx
    frame._cpFx = nil
    if not st then return end
    local f = frame._cpText
    if f then
        f:ClearAllPoints()
        f:SetPoint("CENTER", frame, "CENTER", 0, 0)
        f:SetAlpha(1)
        if st.fsFace then f:SetFont(st.fsFace, st.fsSize, st.fsOutline) end
    end
end

local function RefreshCpFrame(frame)
    local pt = frame._cpPowerType
    local cfg = pt and ZSBT.ResourceCounterConfig(pt) or nil
    local fs = frame._cpText

    if not cfg or cfg.enabled ~= true then
        StopComboPointsFx(frame)
        frame:Hide()
        frame._cpWasFull = false
        return
    end

    -- The counter is keyed by power type, so the frame's key IS the power.
    local cpType = pt
    local curRaw = UnitPower("player", cpType)
    local mxRaw = UnitPowerMax("player", cpType)
    -- Retail 12.x secrets the current value of primary power types (mana,
    -- rage, ...). Those counters are unsupported — hide rather than display.
    if not ZSBT.IsSafeNumber(curRaw) or not ZSBT.IsSafeNumber(mxRaw) then
        StopComboPointsFx(frame)
        frame:Hide()
        frame._cpWasFull = false
        return
    end
    local cur = math.floor(curRaw)
    local mx = math.floor(mxRaw)
    if mx <= 0 then
        StopComboPointsFx(frame)
        frame:Hide()
        frame._cpWasFull = false
        return
    end

    -- While in edit mode (scroll-area unlock or counter unlock) the counter
    -- must stay visible & grabbable.
    local unlocked = CpEditUnlocked()
    if unlocked ~= frame._cpMouseOn then
        frame._cpMouseOn = unlocked
        frame:EnableMouse(unlocked == true)
        SetCpBorder(frame, unlocked == true)
        if frame._cpGrip then
            if unlocked then frame._cpGrip:Show() else frame._cpGrip:Hide() end
        end
    end
    -- Rune counters stay visible at 0: an all-cooldown board is exactly when
    -- the per-slot sweeps are useful.
    local isRuneMode = cpType == 5 and type(GetRuneCooldown) == "function" and frame._cpRuneBars ~= nil
    if not isRuneMode and not unlocked and cfg.hideAtZero ~= false and cur <= 0 then
        StopComboPointsFx(frame)
        frame:Hide()
        return
    end
    if not unlocked and cfg.hideOutOfCombat == true and not UnitAffectingCombat("player") then
        StopComboPointsFx(frame)
        frame:Hide()
        return
    end

    -- Rune mode snapshots cooldowns for rendering/hide-checks only; runes
    -- continuously recharge so there is no "full"/"depleted" alert edge.
    if isRuneMode then
        frame._cpRuneCd = frame._cpRuneCd or {}
        local ready = 0
        for i = 1, 6 do
            local s, d, r = GetRuneCooldown(i)
            frame._cpRuneCd[i] = { start = s, duration = d, ready = r and true or false }
            if r then ready = ready + 1 end
        end
        frame._cpRuneReady = ready
    end

    -- Full indicator: the chosen effect loops while at max and stops the
    -- instant CP drops below max. Sound still fires only on the rising edge;
    -- re-entering combat at full resumes the loop without replaying the sound.
    -- Secret values cannot be compared, so full detection is skipped entirely.
    local isFull = not isRuneMode and cur >= mx
    if isFull then
        if not frame._cpWasFull
            and cfg.fullSoundEnabled == true
            and type(cfg.fullSoundKey) == "string" and cfg.fullSoundKey ~= "" and cfg.fullSoundKey ~= "None"
            and ZSBT.PlayLSMSound then
            ZSBT.PlayLSMSound(cfg.fullSoundKey)
        end
        local fxKey = cfg.fullEffect or "ignite"
        local running = frame._cpFx ~= nil
        if CP_FX_DUR[fxKey] and (not running or frame._cpFx.style ~= fxKey) then
            FireComboPointsEffect(frame, cfg, cur, mx)
        elseif not CP_FX_DUR[fxKey] and running then
            StopComboPointsFx(frame)
        end
    else
        StopComboPointsFx(frame)
    end
    frame._cpWasFull = isFull
    -- Apply configured frame size (set by resize grip or sliders).
    local tw = tonumber(cfg.width)
    local th = tonumber(cfg.height)
    local nw = tw and math.max(80, math.min(800, tw)) or (frame:GetWidth() or 220)
    local nh = th and math.max(20, math.min(200, th)) or (frame:GetHeight() or 26)
    if frame._cpAppliedW ~= nw or frame._cpAppliedH ~= nh then
        frame._cpAppliedW, frame._cpAppliedH = nw, nh
        frame:SetSize(nw, nh)
    end

    -- DK runes: per-slot cooldown display instead of count pips/text.
    -- Ready runes render in the "on" color; cooling runes fill upward in the
    -- "empty" color (fill = recharge progress). Shapes come from cfg.runeShape.
    if isRuneMode then
        fs:Hide()
        for i = 1, CP_MAX_PIPS do
            frame._cpPips[i]:Hide()
            frame._cpPipBacks[i]:Hide()
        end
        -- Optional: hide the whole tracker while every rune is ready —
        -- runes are normally full, so the tracker only matters mid-fight.
        if cfg.hideAllReady == true and frame._cpRuneReady >= mx and not unlocked then
            frame:Hide()
            return
        end
        local onR, onG, onB = (cfg.color or {}).r or 1, (cfg.color or {}).g or 0.82, (cfg.color or {}).b or 0
        local offR, offG, offB = (cfg.emptyColor or {}).r or 0.35, (cfg.emptyColor or {}).g or 0.35, (cfg.emptyColor or {}).b or 0.35
        local ol = cfg.outlineColor or { r = 0, g = 0, b = 0 }
        local olR, olG, olB = ol.r or 0, ol.g or 0, ol.b or 0
        local shape = (type(cfg.runeShape) == "string" and RUNE_SHAPE_TEX[cfg.runeShape]) and cfg.runeShape or "square"
        local tex = RUNE_SHAPE_TEX[shape]
        if frame._cpRuneTex ~= tex then
            frame._cpRuneTex = tex
            for i = 1, 6 do
                frame._cpRuneBars[i]:SetStatusBarTexture(tex)
                local bk = frame._cpRuneBacks and frame._cpRuneBacks[i]
                if bk then bk:SetTexture(tex) end
            end
        end
        local showTime = cfg.showRuneTime == true
        local rface, rsize, routine = ResolveCpFont(cfg)
        local runeFontKey = rface .. "|" .. tostring(rsize) .. "|" .. tostring(routine)
        if showTime and frame._cpRuneFontKey ~= runeFontKey then
            frame._cpRuneFontKey = runeFontKey
            for j = 1, 6 do
                local t = frame._cpRuneTexts and frame._cpRuneTexts[j]
                if t then t:SetFont(rface, rsize, routine) end
            end
        end
        local fw = frame:GetWidth() or 200
        local fh = frame:GetHeight() or 26
        local slots = math.max(1, math.min(6, mx))
        local spacing = fw / slots
        local slotSize = math.max(5, math.min(48, math.min(fh - 8, spacing / 1.5)))
        local backSize = slotSize + 4
        local now = GetTime()
        for i = 1, 6 do
            local bar = frame._cpRuneBars[i]
            local back = frame._cpRuneBacks and frame._cpRuneBacks[i]
            local cd = frame._cpRuneCd and frame._cpRuneCd[i]
            local rtxt = frame._cpRuneTexts and frame._cpRuneTexts[i]
            if i <= slots then
                local x = (i - (slots + 1) / 2) * spacing
                local ready = cd and cd.ready == true
                local cooling = (not ready) and cd and cd.start and cd.duration and cd.duration > 0
                -- Outline back sits slightly larger behind the shape.
                if back then
                    back:SetVertexColor(olR, olG, olB, 0.9)
                    back:SetSize(backSize, backSize)
                    back:ClearAllPoints()
                    back:SetPoint("CENTER", frame, "CENTER", x, 0)
                    back:Show()
                end
                if ready then
                    bar:SetMinMaxValues(0, 1)
                    bar:SetValue(1)
                    bar:SetStatusBarColor(onR, onG, onB, 1)
                elseif cooling then
                    local elapsed = now - cd.start
                    if elapsed < 0 then elapsed = 0 elseif elapsed > cd.duration then elapsed = cd.duration end
                    bar:SetMinMaxValues(0, cd.duration)
                    bar:SetValue(elapsed)
                    bar:SetStatusBarColor(offR, offG, offB, 0.9)
                else
                    -- No cooldown data and not flagged ready: show empty.
                    bar:SetMinMaxValues(0, 1)
                    bar:SetValue(0)
                    bar:SetStatusBarColor(offR, offG, offB, 0.35)
                end
                bar:SetSize(slotSize, slotSize)
                bar:ClearAllPoints()
                bar:SetPoint("CENTER", frame, "CENTER", x, 0)
                bar:Show()
                -- Optional seconds-remaining readout inside cooling runes.
                if rtxt then
                    if showTime and cooling then
                        local remain = cd.duration - math.max(0, now - cd.start)
                        if remain < 0 then remain = 0 end
                        rtxt:SetText(string.format("%.0f", math.ceil(remain)))
                        rtxt:SetTextColor(onR, onG, onB, 1)
                        rtxt:Show()
                    else
                        rtxt:Hide()
                    end
                end
            else
                bar:Hide()
                if back then back:Hide() end
                if rtxt then rtxt:Hide() end
            end
        end
        PositionComboPoints(frame, cfg)
        frame:Show()
        return
    end

    -- Text / pips
    local fmt = cfg.format or "pips"
    local usePips = (fmt == "pips" and mx <= CP_MAX_PIPS)
    if usePips then
        fs:Hide()
        local onR, onG, onB = (cfg.color or {}).r or 1, (cfg.color or {}).g or 0.82, (cfg.color or {}).b or 0
        local offR, offG, offB = (cfg.emptyColor or {}).r or 0.35, (cfg.emptyColor or {}).g or 0.35, (cfg.emptyColor or {}).b or 0.35
        local ol = cfg.outlineColor or { r = 1, g = 1, b = 1 }
        local olR, olG, olB = ol.r or 1, ol.g or 1, ol.b or 1
        local backs = frame._cpPipBacks
        local pips = frame._cpPips
        -- Pips spread across the frame width; diamond size fits height & spacing.
        local fw = frame:GetWidth() or 200
        local fh = frame:GetHeight() or 26
        local spacing = fw / mx
        local pipSize = math.min(fh - 8, spacing / 1.5)
        pipSize = math.max(5, math.min(48, pipSize))
        local backSize = pipSize + 4
        for i = 1, CP_MAX_PIPS do
            local pip = pips[i]
            local back = backs[i]
            if i <= mx then
                local x = (i - (mx + 1) / 2) * spacing
                if i <= cur then
                    pip:SetVertexColor(onR, onG, onB, 1)
                else
                    pip:SetVertexColor(offR, offG, offB, 0.8)
                end
                back:SetVertexColor(olR, olG, olB, 0.9)
                back:SetSize(backSize, backSize)
                back:ClearAllPoints()
                back:SetPoint("CENTER", frame, "CENTER", x, 0)
                back:Show()
                pip:SetSize(pipSize, pipSize)
                pip:ClearAllPoints()
                pip:SetPoint("CENTER", frame, "CENTER", x, 0)
                pip:Show()
            else
                pip:Hide()
                back:Hide()
            end
        end
    else
        for i = 1, CP_MAX_PIPS do
            frame._cpPips[i]:Hide()
            frame._cpPipBacks[i]:Hide()
        end
        fs:Show()
        local text
        if fmt == "number" then
            text = tostring(cur)
        else
            text = tostring(cur) .. "/" .. tostring(mx)
        end
        fs:SetText(text)
        fs:ClearAllPoints()
        fs:SetPoint("CENTER", frame, "CENTER", 0, 0)
        fs:SetAlpha(1)

        local col = cfg.color or { r = 1, g = 0.82, b = 0 }
        fs:SetTextColor(col.r or 1, col.g or 0.82, col.b or 0)
    end

    local face, size, outline = ResolveCpFont(cfg)
    local fontKey = face .. "|" .. tostring(size) .. "|" .. tostring(outline)
    if frame._cpFontKey ~= fontKey then
        frame._cpFontKey = fontKey
        fs:SetFont(face, size, outline)
    end

    PositionComboPoints(frame, cfg)
    frame:Show()
end

-- Creates (once) and returns the counter frame for a power type.
local function EnsureCpFrame(powerType)
    powerType = tonumber(powerType)
    if not powerType then return nil end
    Core._cpWidgets = Core._cpWidgets or {}
    local frame = Core._cpWidgets[powerType]
    if frame then return frame end

    frame = CreateFrame("Frame", "ZSBT_ResourceCounter_" .. powerType, UIParent)
    frame._cpPowerType = powerType
    frame:SetFrameStrata("HIGH")
    frame:SetSize(220, 26)
    frame:EnableMouse(false)
    frame:Hide()

    -- Pip outline backs: slightly larger rotated squares drawn behind each
    -- diamond for contrast. Drawn on BACKGROUND so pips (ARTWORK) sit on top.
    frame._cpPipBacks = {}
    frame._cpPips = {}
    for i = 1, CP_MAX_PIPS do
        local back = frame:CreateTexture(nil, "BACKGROUND")
        back:SetTexture("Interface\\Buttons\\WHITE8X8")
        back:SetRotation(math.pi / 4)
        back:SetVertexColor(1, 1, 1, 0.9)
        back:Hide()
        frame._cpPipBacks[i] = back

        local pip = frame:CreateTexture(nil, "ARTWORK")
        pip:SetTexture("Interface\\Buttons\\WHITE8X8")
        pip:SetRotation(math.pi / 4)
        pip:SetVertexColor(0.35, 0.35, 0.35, 0.8)
        pip:Hide()
        frame._cpPips[i] = pip
    end

    -- DK runes (power type 5) deplete from full rather than fill, so a count
    -- is misleading: each of the 6 slots is driven by GetRuneCooldown and
    -- shows ready (lit) vs cooling (sweep). Same model as Blizzard's
    -- RuneFrame / MSUF's RUNE_CD mode.
    if powerType == 5 then
        frame._cpRuneBars = {}
        frame._cpRuneBacks = {}
        frame._cpRuneTexts = {}
        for i = 1, 6 do
            -- Outline back: same shape, slightly larger, drawn on BACKGROUND
            -- so the status bar shape sits on top (mirrors the pip backs).
            local back = frame:CreateTexture(nil, "BACKGROUND")
            back:SetVertexColor(0, 0, 0, 0.9)
            back:Hide()
            frame._cpRuneBacks[i] = back

            local bar = CreateFrame("StatusBar", nil, frame)
            bar:SetStatusBarTexture(RUNE_SHAPE_TEX.square)
            bar:SetOrientation("VERTICAL") -- fill grows upward = recharging
            bar:SetMinMaxValues(0, 1)
            bar:Hide()
            frame._cpRuneBars[i] = bar

            local rtxt = bar:CreateFontString(nil, "OVERLAY")
            rtxt:SetPoint("CENTER", bar, "CENTER", 0, 0)
            rtxt:SetJustifyH("CENTER")
            rtxt:SetJustifyV("MIDDLE")
            rtxt:Hide()
            frame._cpRuneTexts[i] = rtxt
        end
        -- Cooldown sweeps need per-frame-ish updates: RUNE_POWER_UPDATE only
        -- fires on spend/energize, not while a rune is recharging.
        frame._cpRuneTick = 0
        frame:SetScript("OnUpdate", function(self, elapsed)
            self._cpRuneTick = (self._cpRuneTick or 0) + elapsed
            if self._cpRuneTick < 0.1 then return end
            self._cpRuneTick = 0
            if self:IsShown() and self._cpRuneBars then
                local _perf = ZSBT.Perf
                local _pt0 = _perf and _perf.on and _perf.t()
                RefreshCpFrame(self)
                if _pt0 then _perf:done("fx.cpframe", _pt0) end
            end
        end)
    end

    -- Resizable while unlocked (edit mode), like scroll area frames.
    frame:SetResizable(true)
    if frame.SetResizeBounds then
        frame:SetResizeBounds(80, 20, 800, 200)
    end
    local grip = CreateFrame("Button", nil, frame)
    grip:SetSize(16, 16)
    grip:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -2, 2)
    grip:SetFrameLevel(frame:GetFrameLevel() + 5)
    grip:EnableMouse(true)
    local gripTex = grip:CreateTexture(nil, "OVERLAY")
    gripTex:SetAllPoints(grip)
    gripTex:SetTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    grip._cpGripTex = gripTex
    grip:Hide()
    frame._cpGrip = grip
    grip:SetScript("OnMouseDown", function(_, button)
        if button ~= "LeftButton" then return end
        if not CpEditUnlocked() then return end
        frame:StartSizing("BOTTOMRIGHT")
    end)
    grip:SetScript("OnMouseUp", function(_, button)
        if button ~= "LeftButton" then return end
        frame:StopMovingOrSizing()
        if not CpEditUnlocked() then return end
        local w = math.floor((frame:GetWidth() or 0) + 0.5)
        local h = math.floor((frame:GetHeight() or 0) + 0.5)
        local cfg = ZSBT.ResourceCounterConfigWrite(powerType)
        if cfg then
            cfg.width = math.max(80, math.min(800, w))
            cfg.height = math.max(20, math.min(200, h))
            local ACR = LibStub("AceConfigRegistry-3.0", true)
            if ACR then ACR:NotifyChange("ZSBT") end
        end
        frame._cpAppliedW, frame._cpAppliedH = nil, nil
        RefreshComboPoints()
    end)

    -- Drag-to-move, only while scroll areas are unlocked (edit mode).
    frame:SetMovable(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", function(self)
        if CpEditUnlocked() then
            self:StartMoving()
        end
    end)
    frame:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        if not CpEditUnlocked() then return end
        local cx, cy = self:GetCenter()
        local ucx, ucy = UIParent:GetCenter()
        local cfg = ZSBT.ResourceCounterConfigWrite(powerType)
        if not cfg or not cx then return end
        -- Dropping anywhere detaches to a free position.
        cfg.attachArea = "None"
        cfg.xOffset = math.floor(cx - ucx + 0.5)
        cfg.yOffset = math.floor(cy - ucy + 0.5)
        local ACR = LibStub("AceConfigRegistry-3.0", true)
        if ACR then ACR:NotifyChange("ZSBT") end
        frame._cpPosKey = nil
        RefreshComboPoints()
    end)

    -- Watcher: unlock mode can toggle without a power update, so poll lightly
    -- to enable mouse (drag) and force the counter visible while editing.
    C_Timer.NewTicker(0.5, function()
        local _perf = ZSBT.Perf
        local _pt0 = _perf and _perf.on and _perf.t()
        local unl = CpEditUnlocked()
        if unl ~= frame._cpMouseOn then
            frame._cpMouseOn = unl
            frame:EnableMouse(unl == true)
            SetCpBorder(frame, unl == true)
            if frame._cpGrip then
                if unl then frame._cpGrip:Show() else frame._cpGrip:Hide() end
            end
            if unl then RefreshComboPoints() end
        end
        if _pt0 then _perf:done("core.0.5t", _pt0) end
    end)

    local fs = frame:CreateFontString(nil, "OVERLAY")
    fs:SetPoint("CENTER", frame, "CENTER", 0, 0)
    fs:SetJustifyH("CENTER")
    frame._cpText = fs

    Core._cpWidgets[powerType] = frame
    return frame
end

RefreshComboPoints = function()
    -- Force the legacy flat->resourceCounters migration, then refresh every
    -- configured counter and hide frames whose config was removed/disabled.
    ZSBT.ResourceCounterConfig(0)
    local p = ZSBT.db and ZSBT.db.profile
    local rc = p and p.resourceCounters
    local seen = {}
    if rc then
        for pt, cfg in pairs(rc) do
            pt = tonumber(pt)
            if pt and cfg and cfg.enabled == true then
                seen[pt] = true
                local frame = EnsureCpFrame(pt)
                if frame then RefreshCpFrame(frame) end
            end
        end
    end
    if Core._cpWidgets then
        for pt, frame in pairs(Core._cpWidgets) do
            if not seen[pt] then
                StopComboPointsFx(frame)
                frame:Hide()
                frame._cpWasFull = false
            end
        end
    end
end
ZSBT.RefreshComboPoints = function() RefreshComboPoints() end

function Core:InitComboPoints()
    if self._cpEventFrame then return end
    Core._cpWidgets = Core._cpWidgets or {}

    local evFrame = (ZSBT.Perf and ZSBT.Perf.frame or CreateFrame)("EV")
    evFrame:RegisterUnitEvent("UNIT_POWER_UPDATE", "player")
    evFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
    evFrame:RegisterEvent("PLAYER_TALENT_UPDATE")
    evFrame:RegisterEvent("RUNE_POWER_UPDATE")
    evFrame:SetScript("OnEvent", function(_, event, unit)
        if event == "UNIT_POWER_UPDATE" and unit ~= "player" then return end
        if not Core:IsMasterEnabled() then
            if Core._cpWidgets then
                for _, f in pairs(Core._cpWidgets) do
                    if f:IsShown() then untaintedCall(f.Hide, f) end
                end
            end
            return
        end
        RefreshComboPoints()
    end)
    self._cpEventFrame = evFrame

    -- Unit power data can be unreadable/secret for a moment after login;
    -- a single early refresh would hide counters with no later event to
    -- bring them back. Retry on a short backoff so the state self-corrects.
    for _, delay in ipairs({ 0.5, 2, 5 }) do
        C_Timer.After(delay, function() RefreshComboPoints() end)
    end
end

------------------------------------------------------------------------
-- Low Health / Low Mana Warning System
-- Monitors player health and mana, fires warnings when crossing thresholds.
------------------------------------------------------------------------
Core._healthWarnState = false  -- true = already warned, resets when above threshold
Core._healthBorderWarnState = false
Core._manaWarnState   = false

function Core:InitHealthWarnings()
    if self._healthWarnFrame then return end
    self._healthWarnFrame = (ZSBT.Perf and ZSBT.Perf.frame or CreateFrame)("HWARN")
    self._healthWarnFrame:RegisterEvent("UNIT_HEALTH")
    self._healthWarnFrame:SetScript("OnEvent", function(_, event, unit, ...)
        if unit ~= "player" then return end
        if not Core:IsMasterEnabled() then return end

        local profile = ZSBT.db and ZSBT.db.profile
        if not profile then return end

        if event == "UNIT_HEALTH" then
            Core:CheckLowHealth(profile)
        end
    end)
end

function Core:CheckLowHealth(profile)
    self._healthWarnState = false
    local borderShown = false
    if LowHealthFrame and LowHealthFrame.IsShown then
        local ok, shown = pcall(LowHealthFrame.IsShown, LowHealthFrame)
        if ok and shown == true then borderShown = true end
    end

    if borderShown then
        if not self._healthBorderWarnState then
            self._healthBorderWarnState = true
            local soundKey = profile.media and profile.media.sounds and profile.media.sounds.lowHealth
            if soundKey and soundKey ~= "None" and ZSBT.PlayLSMSound then
                ZSBT.PlayLSMSound(soundKey)
            end
        end
    else
        self._healthBorderWarnState = false
    end
end
