-- Classes/Era/Rogue.lua — Rogue attribution stub for the Forever client
-- (Camelot, project 18). Loaded ONLY on Forever via the ClassDB gate —
-- mod.client = "era" makes this file inert on Retail.
--
-- STUB: closes the generic school gate only — book-derived ∪ wand ∪
-- physical whitelist. No dots/channels/exclude/pets declared: unverified
-- era mechanics stay generic rather than misnamed. Rogue is school-1
-- dominated with nature poisons, so the whitelist only bites genuinely
-- alien schools (holy/frost/arcane procs aside) — weapon procs outside
-- the book set are the accepted residual.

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

ZSBT.ClassDB.Register("ROGUE", mod)
return mod
