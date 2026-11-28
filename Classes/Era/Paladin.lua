-- Classes/Era/Paladin.lua — Paladin attribution stub for the Forever
-- client (Camelot, project 18). Loaded ONLY on Forever via the ClassDB
-- gate — mod.client = "era" makes this file inert on Retail.
--
-- STUB: closes the generic school gate only — book-derived ∪ wand ∪
-- physical whitelist. No dots/channels/exclude/pets declared: unverified
-- era mechanics stay generic rather than misnamed.
--
-- Known residual — the reason Forever is uncontested-scoped at all:
-- paladin Seal/Judgement hits have been observed reporting school-32
-- (shadow) instead of holy on this client. When the contested detector
-- is armed those mislabeled own-hits can trip this whitelist and be
-- suppressed — the accepted trade for foreign-wound suppression.

local ADDON_NAME, ZSBT = ...
if not ZSBT or not ZSBT.ClassDB then return end

local mod = {}
mod.client = "era"

mod.bookScopedKnowledge = true

function mod.schoolAllowed(schoolMask, helpers)
	if not (helpers and helpers.safeNumber and helpers.safeNumber(schoolMask)) then
		return nil
	end
	local allowed = ZSBT.ClassDB.BookAndWandSchoolMask()
	if allowed == nil then return nil end
	return bit.band(schoolMask, allowed) ~= 0
end

ZSBT.ClassDB.Register("PALADIN", mod)
return mod
