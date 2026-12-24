--!strict
-- Rodustry: original file (GPL-3.0).
-- Tower Defense at wave 40 (bench/TowerRound): somewhat more than what holds it alone (docs/lanes/modes.md).
return require("../TowerRound").scenario(40, {
	{ block = "duo", count = 24 },
	{ block = "hail", count = 14 },
	{ block = "arc", count = 6 },
	{ block = "wave", count = 6 },
	{ block = "lancer", count = 18 },
	{ block = "salvo", count = 12 },
	{ block = "ripple", count = 10 },
})
