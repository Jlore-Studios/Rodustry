--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/audio/SoundPriority.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: translated to Luau; its varargs are Luau arrays.

-- Sets up priorities and groups for various sounds.
local Core = require("../arc/Core")
local Seq = require("../arc/struct/Seq")
local Sound = require("../arc/audio/Sound")
local Sounds = require("../gen/Sounds")
local Vars: any = require("../Vars")

local SoundPriority = {}

SoundPriority.lastGroup = 1

local function max(count: number, sounds: { any })
	for _, s in sounds do
		s:setMaxConcurrent(count)
	end
end

local function sameGroup(sounds: { any })
	local id = SoundPriority.lastGroup
	SoundPriority.lastGroup += 1
	for _, s in sounds do
		s:setConcurrentGroup(id)
	end
end

local function set(value: number, sounds: { any })
	for _, s in sounds do
		s:setPriority(value)
	end
end

function SoundPriority.init()
	--launching should not get interrupted by the loading screen
	Sounds.coreLaunch:setBus(Vars.control.sound.uiBus)

	max(7, { Sounds.beamPlasma, Sounds.shootMeltdown, Sounds.beamMeltdown })

	--priority 3: absolutely do not interrupt these
	set(3, { Sounds.acceleratorLaunch, Sounds.acceleratorCharge, Sounds.coreLand, Sounds.coreLaunch })

	--priority 2: long weapon loops and big explosions
	set(2, {
		Sounds.beamMeltdown,
		Sounds.beamLustre,
		Sounds.beamPlasma,
		Sounds.explosionReactor,
		Sounds.explosionReactor2,
		Sounds.explosionReactorNeoplasm,
		Sounds.explosionCore,
		Sounds.blockExplodeElectricBig,
		Sounds.blockExplodeExplosive,
		Sounds.blockExplodeExplosiveAlt,
	})

	--priority 1.5: big weapon sounds, not loops
	set(1.5, {
		Sounds.shootMeltdown,
		Sounds.shootSublimate,
		Sounds.shootForeshadow,
		Sounds.shootConquer,
		Sounds.shootCorvus,
		Sounds.chargeCorvus,
		Sounds.chargeVela,
		Sounds.chargeLancer,
		Sounds.shootReign,
		Sounds.shootEclipse,
		Sounds.shootArtillerySapBig,
		Sounds.shootToxopidShotgun,
		Sounds.beamPlasmaSmall,
		Sounds.shootNavanax,
		Sounds.explosionNavanax,
	})

	--priority 1: ambient noises
	set(1, {
		Sounds.loopConveyor,
		Sounds.loopSmelter,
		Sounds.loopDrill,
		Sounds.loopExtract,
		Sounds.loopFlux,
		Sounds.loopHum,
		Sounds.loopBio,
		Sounds.loopTech,
		Sounds.loopUnitBuilding,
	})

	--very loud
	Sounds.shootLancer:setMaxConcurrent(5)

	sameGroup({ Sounds.shootFlame, Sounds.shootFlamePlasma })
	sameGroup({ Sounds.shootMissile, Sounds.shootMissileShort, Sounds.shootMissilePlasmaShort })
	sameGroup({ Sounds.shootArc, Sounds.shootPulsar })

	for _, sound in Core.assets:getAll(Sound, Seq.new()) do
		sound:setMinConcurrentInterruptFraction(0.25, 0.5)
	end

	Sounds.mechStepSmall:setMinConcurrentInterrupt(0.5)
	Sounds.mechStep:setMinConcurrentInterrupt(0.5)
	Sounds.walkerStep:setMinConcurrentInterrupt(0.6)
	Sounds.mechStepHeavy:setMinConcurrentInterrupt(0.6)

	Sounds.shieldHit:setMaxConcurrent(4)

	max(5, { Sounds.mechStep, Sounds.mechStepHeavy, Sounds.walkerStep, Sounds.walkerStepSmall, Sounds.walkerStepTiny })

	--repair sounds are lower priority and generally not important
	set(-1, { Sounds.blockHeal, Sounds.healWave })

	--step sounds are low priority
	set(-2, {
		Sounds.mechStep,
		Sounds.mechStepHeavy,
		Sounds.walkerStep,
		Sounds.walkerStepSmall,
		Sounds.walkerStepTiny,
		Sounds.mechStepSmall,
	})

	Sounds.explosionCore:setFalloffOffset(100)
	Sounds.blockExplodeElectricBig:setFalloffOffset(70)
end

return SoundPriority
