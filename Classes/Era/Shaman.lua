-- Classes/Era/Shaman.lua — Shaman attribution stub for the Forever
-- client (Camelot, project 18). Loaded ONLY on Forever via the ClassDB
-- gate — mod.client = "era" makes this file inert on Retail.
--
-- STUB: closes the school gates only — book-derived ∪ wand ∪ physical
-- whitelist, elemental guardian schools. No dots/channels/exclude
-- declared: unverified era mechanics stay generic rather than misnamed
-- (verify from a Camelot log before declaring).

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

-- Fire Elemental (fire) and Earth Elemental (physical): if they arrive
-- as pet units their school gate is physical + fire; holy/frost/arcane
-- on a pet-routed hit is provably foreign. If Forever logs show them as
-- unverifiable guardians instead, drop this and let the generic gate
-- handle them (Retail Warlock.lua has the guardian pattern).
local PET_SCHOOLS = { [1] = true, [4] = true }

function mod.petSchoolAllowed(school, helpers)
	if not (helpers and helpers.safeNumber and helpers.safeNumber(school)) then
		return nil
	end
	return PET_SCHOOLS[school] == true
end

mod.toggles = {
	namePetMelee = true,
}

ZSBT.ClassDB.Register("SHAMAN", mod)
return mod
