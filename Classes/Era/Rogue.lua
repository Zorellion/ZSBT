-- Classes/Era/Rogue.lua — Rogue attribution stub for the Forever client
-- (Camelot, project 18). Loaded ONLY on Forever via the ClassDB gate —
-- mod.client = "era" makes this file inert on Retail.
--
-- Closes the generic school gate (book-derived ∪ wand ∪ physical
-- whitelist) and declares the rogue's bleed/poison DoT kit from the
-- wow-forever spell records (build 1.60.1.70532). Rogue is school-1
-- dominated with nature poisons, so the whitelist only bites genuinely
-- alien schools (holy/frost/arcane procs aside) — weapon procs outside
-- the book set are the accepted residual.

local ADDON_NAME, ZSBT = ...
if not ZSBT or not ZSBT.ClassDB then return end

local mod = {}
mod.client = "era"

mod.bookScopedKnowledge = true

-- DoTs verified against the wow-forever spell records (max rank):
-- Rupture keeps the era CP-varying duration (8/10/12/14/16s) — 16s is
-- the max bound so long-finned ticks still claim; Garrote and the
-- Deadly Poison debuff (the proc-applied aura, not the crafting spell)
-- are era-canonical. Blade Flurry is a cleave buff, not periodic —
-- same shape as warrior's Sweeping Strikes: the extra strike lands as
-- melee and claims through the normal melee path (excluded below).
mod.dots = {
	{ names = { "Rupture" },       school = 1, interval = 2, duration = 16 }, -- max CP
	{ names = { "Garrote" },       school = 1, interval = 3, duration = 18 },
	{ names = { "Deadly Poison" }, school = 8, interval = 3, duration = 12 },
}

-- Weapon poisons ride the enchant on the weapon, not an aura —
-- `enchant = true` requires the named Temporary enchant verifiably on
-- a melee hand (C_Item.GetWeaponEnchantInfo) before a nature wound
-- near a swing can claim it, which kills the "any nature wound" guess
-- entirely. Instant Poison's proc deals a wound; Wound Poison's does
-- on Forever too. Deadly's proc applies the debuff declared above
-- instead — it never claims through here. The crafting casts stay
-- excluded — exclusion denies cast anchoring, not the claim.
mod.procRiders = {
	{ name = "Instant Poison", school = 8, minGap = 0.30, enchant = true },
	{ name = "Wound Poison",   school = 8, minGap = 0.30, enchant = true },
}

-- Denied outright: casts that never deal enemy damage — without
-- exclusion a pending record's name can ride a coincident wound (same
-- defect class as warlock's "Fear"/"Health Funnel" misnames). Kick,
-- Gouge, Cheap/Kidney Shot are positional/CC, not damage; the poison
-- crafts (Instant/Crippling/Mind-numbing/Wound) make items — the debuff
-- shares the "Deadly Poison" name but is claimed via mod.dots, and
-- exclude never lists a dot name.
mod.exclude = {
	"Vanish", "Sprint", "Evasion", "Stealth", "Distract",
	"Pick Pocket", "Pick Lock", "Sap", "Blind", "Feint",
	"Kick", "Gouge", "Cheap Shot", "Kidney Shot", "Expose Armor",
	"Slice and Dice", "Blade Flurry", "Adrenaline Rush",
	"Preparation", "Cold Blood", "Premeditation", "Venom",
	"Detect Traps", "Disarm Trap",
	"Instant Poison", "Crippling Poison", "Mind-numbing Poison",
	"Wound Poison",
}

function mod.schoolAllowed(schoolMask, helpers)
	if not (helpers and helpers.safeNumber and helpers.safeNumber(schoolMask)) then
		return nil
	end
	local allowed = ZSBT.ClassDB.BookAndWandSchoolMask()
	if allowed == nil then return nil end
	return bit.band(schoolMask, allowed) ~= 0
end

-- Own castable buffs — poisons are weapon enchants (not auras), so
-- they are not listed here; auraRules-seeded; Class-page tiles.
mod.buffs = {
	"Slice and Dice", "Blade Flurry", "Adrenaline Rush",
	"Evasion", "Sprint", "Vanish", "Stealth", "Cold Blood",
	"Ghostly Strike",
}

ZSBT.ClassDB.Register("ROGUE", mod)
return mod
