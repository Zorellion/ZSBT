-- Classes/Era/Hunter.lua — Hunter attribution for the Forever client
-- (Camelot, project 18). Loaded ONLY on Forever via the ClassDB gate —
-- mod.client = "era" makes this file inert on Retail.
--
-- Name-primary by design: Forever spellIds are RANKED (a different id per
-- rank), so no table below carries ids where a name match suffices — the
-- engine resolves each combat-log id to its localized name and matches
-- `names`. Facts below are derived from Camelot's own logs and
-- client-derived spell data — NOT classic-era databases; Camelot
-- re-schools and adds Forever-only spells freely (Sniper Shot, Strider
-- Kick, Summon Hawk, Forever Lacerate ranks).
--
-- Verified against Forever combat logs (2026-11):
--   SPELL_DAMAGE "Raptor Strike" 0x1 (sid 2973 — empowered swing reports
--     under the strike's own sid; same empty-report frame as HS)
--   SPELL_CAST_SUCCESS "Auto Shot" 0x1 (sid 75 — a real cast here)
--   SWING_DAMAGE — melee autos real
local ADDON_NAME, ZSBT = ...
if not ZSBT or not ZSBT.ClassDB then return end

local mod = {}
mod.client = "era"

mod.dotCadenceDisambig = true

-- The spellbook IS the baseline: the knowledge pane lists only module
-- rows whose spell exists in the current book, so it shows the level-
-- appropriate kit and grows as new spells/ranks are learned.
mod.bookScopedKnowledge = true

-- Durations verified against the Forever beta client records
-- (thewowdb.com, build 1.60.1.70532).
mod.dots = {
	-- Serpent Sting (r9 25295): nature, 15s / 3s — era-canonical.
	-- firstTickDelay: the sting rides the shot's missile — the whole
	-- tick series is offset by flight time (~0.5s at range), which would
	-- otherwise sit past the phase-jitter bound and rejCadence.
	{ names = { "Serpent Sting" },                    school = 8, interval = 3, duration = 15, firstTickDelay = 0.5 },
	-- Black Arrow on Forever is the SoD-style version (3674): shadow,
	-- 30s / 2s ticks, plus a slow + mana-leech aura.
	{ names = { "Black Arrow" },                      school = 32, interval = 2, duration = 30 },
	-- Lacerate (incl. Forever rank 1299332): physical bleed, 21s / 3s —
	-- Forever retuned it longer than SoD's 15s.
	{ names = { "Lacerate" },                         school = 1, interval = 3, duration = 21 },
	-- Immolation Trap r5 (14305): the trap's burn dot is 15s fire —
	-- ticks at the era 3s cadence.
	{ names = { "Immolation Trap Effect", "Immolation Trap" },
	                                                    school = 4, interval = 3, duration = 15 },
}

mod.channels = {
	-- Era Volley: 6s channel, ~1s arcane ticks (school 0x40) raining on
	-- a ground area — a real channel, not a DoT: it lives here so the
	-- live-channel record binds its ticks AND claims off-target waves
	-- (aoe=true → resolveOffTargetChannel phase-lock). Forever may
	-- retune duration/cadence — wrong values fail generic, not misnamed.
	{ names = { "Volley" }, duration = 6.0, tickMin = 0.5, school = 64, interval = 1, aoe = true },
}

-- Raptor Strike is the hunter's next-swing strike (a replaces-swing
-- mechanic; tape-verified pattern at sid 2973 — the queue emits an
-- empty report at the press instant, the real hit lands on the melee swing).
mod.nextSwing = {
	[2973] = true, [14260] = true, [14261] = true, [14262] = true,
	[14263] = true, [14264] = true, [14265] = true, [14266] = true,
}

mod.ranged = { "Auto Shot", "Shoot", "Shoot Bow", "Shoot Gun", "Shoot Crossbow", "Throw" }
mod.rangedIds = { 75, 5019, 2764, 2480, 7918, 7919 }

-- Denied outright: casts that never deal enemy damage on Camelot —
-- aspects/tracks/marks/pet utility are mechanical excludes; the sb-
-- listed Camelot customs (Read Leyline, Walk on Air) are non-damage
-- utility. Traps that deal damage on trigger (Immolation, Explosive,
-- Frost) are NOT here — only Freezing (CC) and Snake? no: Snake Trap
-- spawns adds (summon, not player damage) — excluded.
mod.exclude = {
	"Track Beasts", "Track Humanoids", "Track Hidden", "Track Undead",
	"Track Dragonkin", "Track Giants", "Track Elementals", "Track Demons",
	"Aspect of the Monkey", "Aspect of the Hawk", "Aspect of the Cheetah",
	"Aspect of the Pack", "Aspect of the Wild", "Aspect of the Beast",
	"Hunter's Mark", "Call Pet", "Dismiss Pet", "Feed Pet",
	"Revive Pet", "Tame Beast", "Beast Training", "Eyes of the Beast",
	"Beast Lore", "Scare Beast", "Eagle Eye", "Flare", "Feign Death",
	"Freezing Trap", "Frost Trap", "Snake Trap", "Scorpid Sting",
	"Viper Sting", "Distracting Shot", "Tranquilizing Shot",
	-- Camelot custom non-damage (sb-listed casts)
	"Read Leyline", "Walk on Air", "Elemental Insight", "Wind Blessed",
}

-- Multi-target casts: Multi-Shot caps at 3 (still on Forever — it now
-- shares Aimed Shot's cooldown per the client diff, but the target cap
-- is unchanged).
mod.castBudget = {
	[2643] = 3, -- Multi-Shot
}
-- Name-keyed so every rank claims, not just the verified r1 sid.
mod.castBudgetNames = {
	["Multi-Shot"] = 3,
}

-- Hunters fight across phys + arcane (Arcane Shot) + nature (Serpent)
-- + fire (Immolation) + shadow (Black Arrow) + weapon procs — no
-- useful foreign-school line exists for this class.
mod.schoolsAny = true

-- Pet damage contract — era warlock ships these hooks; without them a pet
-- hit fails petEligibleHit, falls to the player path, and the cls=pet line
-- vetoes it there: the damage vanishes instead of scrolling.
--
-- Forever pet proof is line-class based: the v2 source classifier tags
-- pet damage cls=pet (kind "melee") while own damage collapses to
-- "direct". _petCasts records (real pet UNIT_SPELLCAST_SUCCEEDED casts —
-- Bite/Claw verified in Forever logs) name spell hits; melee claims the
-- MY_PET line downstream.
mod.petExecuted = {
	[34026] = true, -- Kill Command (pet strike), if Forever keeps the era id
}

-- No school signature: hunter pet damage overlaps the player's own
-- schools, and era-correct claims come from cast records (same reasoning
-- as era warlock — a recordless claim is a misroute).
function mod.petSchoolHit(school, helpers)
	return false
end

function mod.petSchoolHitRecent(self, school, lastPlayerSpellId, helpers)
	return false
end

-- Physical pet eligibility: hunter pets melee constantly, so a school-1
-- hit the player's swing does NOT explain is pet-eligible. Only reached
-- when swingEvidence already ruled out the player's auto.
function mod.petPhysicalHit(school, helpers)
	return helpers and helpers.safeNumber and helpers.safeNumber(school)
		and school == 1
end

-- Auto-attack line restriction (palette mode only — srcMode bypasses this
-- table: own lines are all "direct" there): ranged shots produce
-- RANGE_DAMAGE lines while pet melee produces the pet line, so auto
-- claims stay on ranged and the melee line stays free for pet proof.
function mod.autoLineKinds(helpers)
	return { ranged = true }
end

-- Swing evidence via line-class peek: a melee-classified (cls=pet) line
-- near the wound is a pet swing — unless the player is also meleeing
-- (PLAYER_SWING stamps _swingAt.melee), where the lines can't separate
-- the swings. An own-classified (ranged/direct) line means the player's
-- shot explains the hit. Neither buffered: nil = permissive.
function mod.swingEvidence(self, t, helpers)
	local zbt = ZSBT.ZBattleText
	if not (zbt and zbt.PeekDamageLine) then return nil end
	if zbt:PeekDamageLine(t, 1.0, { melee = true }) then
		local mAt = self._swingAt and self._swingAt.melee
		if type(mAt) == "number" and (t - mAt) <= 1.2 then return nil end
		return false
	end
	if zbt:PeekDamageLine(t, 1.0, { ranged = true, direct = true }) then return true end
	return nil
end

-- Name physical pet hits "Auto Attack" (6603) when the user opts in —
-- the hit still must claim a MY_PET line downstream, so the name can only
-- land on class-proven pet damage. Class-page toggle, default off.
function mod.resolvePetMelee(self, helpers)
	local cm = ZSBT.db and ZSBT.db.profile and ZSBT.db.profile.classModule
	if cm and cm.namePetMelee == true then return 6603 end
	return nil
end

mod.toggles = {
	namePetMelee = true,
}

-- Own castable buffs — auraRules-seeded; Class-page show/hide tiles.
mod.buffs = {
	"Aspect of the Hawk", "Aspect of the Monkey", "Aspect of the Cheetah",
	"Aspect of the Pack", "Aspect of the Wild", "Aspect of the Beast",
	"Rapid Fire", "Feign Death", "Eyes of the Beast",
}

ZSBT.ClassDB.Register("HUNTER", mod)
return mod
