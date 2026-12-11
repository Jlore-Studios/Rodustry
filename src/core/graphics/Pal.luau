--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/graphics/Pal.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-11. Changes: none beyond Color's renames (a(float) is aFloat).

local Color = require("../arc/graphics/Color")
local Num = require("../java/Num")

local f32 = Num.f32

local Pal = {}

Pal.water = Color.valueOf("596ab8")
Pal.darkOutline = Color.valueOf("2d2f39")
Pal.thoriumPink = Color.valueOf("f9a3c7")
Pal.coalBlack = Color.valueOf("272727")

Pal.items = Color.valueOf("2ea756")
Pal.command = Color.valueOf("eab678")

Pal.sap = Color.valueOf("665c9f")
Pal.sapBullet = Color.valueOf("bf92f9")
Pal.sapBulletBack = Color.valueOf("6d56bf")

Pal.suppress = Pal.sap:cpy():mul(f32(1.6))

Pal.regen = Color.valueOf("d1efff")

Pal.reactorPurple = Color.valueOf("bf92f9")
Pal.reactorPurple2 = Color.valueOf("8a73c6")

Pal.spore = Color.valueOf("7457ce")

Pal.shield = Color.valueOf("ffd37f"):aFloat(f32(0.7))

Pal.bulletYellow = Color.valueOf("fff8e8")
Pal.bulletYellowBack = Color.valueOf("f9c27a")

Pal.darkMetal = Color.valueOf("6e7080")
Pal.darkerMetal = Color.valueOf("565666")
Pal.darkestMetal = Color.valueOf("38393f")

Pal.missileYellow = Color.valueOf("ffd2ae")
Pal.missileYellowBack = Color.valueOf("e58956")

Pal.meltdownHit = Color.valueOf("ffb98b")

Pal.plastaniumBack = Color.valueOf("d8d97f")
Pal.plastaniumFront = Color.valueOf("fffac6")

Pal.lightFlame = Color.valueOf("ffdd55")
Pal.darkFlame = Color.valueOf("db401c")

Pal.lightPyraFlame = Color.valueOf("ffb855")
Pal.darkPyraFlame = Color.valueOf("db661c")

Pal.turretHeat = Color.valueOf("ab3400")

Pal.lightOrange = Color.valueOf("f68021")
Pal.lightishOrange = Color.valueOf("f8ad42")
Pal.lighterOrange = Color.valueOf("f6e096")

Pal.lightishGray = Color.valueOf("a2a2a2")
Pal.darkishGray = Color.new(f32(0.3), f32(0.3), f32(0.3), 1)
Pal.darkerGray = Color.new(f32(0.2), f32(0.2), f32(0.2), 1)
Pal.darkestGray = Color.new(f32(0.1), f32(0.1), f32(0.1), 1)
Pal.darkestestGray = Color.new(f32(0.05), f32(0.05), f32(0.05), 1)
Pal.shadow = Color.new(0, 0, 0, f32(0.22))
Pal.ammo = Color.valueOf("ff8947")
Pal.rubble = Color.valueOf("1c1817")

Pal.boostTo = Color.valueOf("ffad4d")
Pal.boostFrom = Color.valueOf("ff7f57")

Pal.lancerLaser = Color.valueOf("a9d8ff")

Pal.stoneGray = Color.valueOf("8f8f8f")
Pal.engine = Color.valueOf("ffbb64")

Pal.yellowBoltFront = Color.valueOf("ffd27e")
Pal.health = Color.valueOf("ff341c")
Pal.heal = Color.valueOf("98ffa9")
Pal.bar = Color.slate
Pal.accent = Color.valueOf("ffd37f")
Pal.stat = Color.valueOf("ffd37f")
Pal.negativeStat = Color.valueOf("e55454")
Pal.gray = Color.valueOf("454545")
Pal.metalGrayDark = Color.valueOf("6e7080")
Pal.accentBack = Color.valueOf("d4816b")
Pal.place = Color.valueOf("6335f8")
Pal.remove = Color.valueOf("e55454")
Pal.noplace = Color.valueOf("ffa697")
Pal.removeBack = Color.valueOf("a73e3e")
Pal.placeRotate = Pal.accent
Pal.breakInvalid = Color.valueOf("d44b3d")
Pal.range = Color.valueOf("f4ba6e")
Pal.power = Color.valueOf("fbad67")
Pal.powerBar = Color.valueOf("ec7b4c")
Pal.powerLight = Color.valueOf("fbd367")
Pal.placing = Pal.accent

Pal.unitFront = Color.valueOf("ffa665")
Pal.unitBack = Color.valueOf("d06b53")

Pal.lightTrail = Color.valueOf("ffe2a9")

Pal.surge = Color.valueOf("f3e979")

Pal.plastanium = Color.valueOf("a1b46e")

Pal.redSpark = Color.valueOf("fbb97f")
Pal.orangeSpark = Color.valueOf("d2b29c")

Pal.redDust = Color.valueOf("ffa480")
Pal.redderDust = Color.valueOf("ff7b69")

Pal.plasticSmoke = Color.valueOf("f1e479")

Pal.adminChat = Color.valueOf("ff4000")

Pal.neoplasmOutline = Color.valueOf("2e191d")

Pal.neoplasm1 = Color.valueOf("f98f4a")
Pal.neoplasmMid = Color.valueOf("e05438")
Pal.neoplasm2 = Color.valueOf("9e172c")
Pal.neoplasmAcid = Color.valueOf("8ead44")
Pal.neoplasmAcidGlow = Color.valueOf("68e43e")

Pal.logicBlocks = Color.valueOf("d4816b")
Pal.logicControl = Color.valueOf("6bb2b2")
Pal.logicOperations = Color.valueOf("877bad")
Pal.logicIo = Color.valueOf("a08a8a")
Pal.logicUnits = Color.valueOf("c7b59d")
Pal.logicWorld = Color.valueOf("6b84d4")

Pal.berylShot = Color.valueOf("b1dd7e")
Pal.tungstenShot = Color.valueOf("768a9a")

Pal.plasticBurn = Color.valueOf("e9ead3")

Pal.muddy = Color.valueOf("432722")

Pal.redLight = Color.valueOf("feb380")
Pal.slagOrange = Color.valueOf("ffa166")
Pal.techBlue = Color.valueOf("8ca9e8")

Pal.vent = Color.valueOf("6b4e4e")
Pal.vent2 = Color.valueOf("3b2a2a")

Pal.copperAmmoFront = Color.valueOf("eac1a8")
Pal.copperAmmoBack = Color.valueOf("d39169")

Pal.graphiteAmmoBack = Color.valueOf("7d89d8")
Pal.graphiteAmmoFront = Color.valueOf("dae1ee")

Pal.siliconAmmoBack = Color.valueOf("707594")
Pal.siliconAmmoFront = Color.valueOf("999ba0")

Pal.glassAmmoBack = Color.valueOf("b9c9df")
Pal.glassAmmoFront = Color.valueOf("ffffff")

Pal.scrapAmmoFront = Color.valueOf("f5e0cc")
Pal.scrapAmmoBack = Color.valueOf("d8887e")

Pal.surgeAmmoFront = Color.white:cpy()
Pal.surgeAmmoBack = Pal.surge:cpy()

Pal.blastAmmoBack = Color.valueOf("e9665b")
Pal.blastAmmoFront = Color.valueOf("eeab89")

Pal.thoriumAmmoBack = Color.valueOf("f595be")
Pal.thoriumAmmoFront = Color.white:cpy()

return Pal
