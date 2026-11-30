-- Classes/Era/Druid.lua — Druid attribution stub for the Forever client
-- (Camelot, project 18). Loaded ONLY on Forever via the ClassDB gate —
-- mod.client = "era" makes this file inert on Retail.
--
-- Closes the generic school gate (book-derived ∪ wand ∪ physical
-- whitelist) and declares the druid's AoE kit from Forever client-data
-- diffs (1.60.1 vs Classic Era). No dots/exclude/pets yet: unverified
-- era mechanics stay generic rather than misnamed (verify from a
-- Camelot log before declaring). Force of Nature treants are guardians,
-- not permanent pets — no petSchoolAllowed.

local ADDON_NAME, ZSBT = ...
if not ZSBT or not ZSBT.ClassDB then return end

local mod = {}
mod.client = "era"

mod.bookScopedKnowledge = true

mod.channels = {
	-- Era Hurricane: 10s channel, ~1s nature ticks (school 0x8).
	-- aoe=true: every tick wounds every mob in the area — off-target
	-- nameplate wounds claim it via resolveOffTargetChannel phase-lock.
	-- Forever may retune duration/cadence — a wrong interval fails to
	-- phase-lock and the tick stays generic, honest not misnamed.
	{ names = { "Hurricane" }, duration = 10.0, tickMin = 0.5, school = 8, interval = 1, aoe = true },
}

-- Instant multi-target casts: budget seeds so each target's hit can
-- claim the name (direct lines self-limit to the real hit count).
mod.castBudgetNames = {
	["Swipe"] = 3, -- bear-form frontal, ~3 targets (era-canonical)
	-- Primal Bite cleaves only under Berserk on Forever — left
	-- undeclared rather than over-claim outside the window.
}

-- Druids can't equip wands, so the wand term is always absent; the set
-- is effectively book-derived ∪ physical (nature/arcane kit plus feral
-- melee — weapon procs outside the book set are the accepted residual).
function mod.schoolAllowed(schoolMask, helpers)
	if not (helpers and helpers.safeNumber and helpers.safeNumber(schoolMask)) then
		return nil
	end
	local allowed = ZSBT.ClassDB.BookAndWandSchoolMask()
	if allowed == nil then return nil end
	return bit.band(schoolMask, allowed) ~= 0
end

ZSBT.ClassDB.Register("DRUID", mod)
return mod
