--!strict
-- Rodustry: original file (GPL-3.0).
-- Tower Defense at wave 20 (bench/TowerRound): the turrets of a team that has seen to its copper.
return require("../TowerRound").scenario(20, {
	{ block = "duo", count = 20 },
	{ block = "hail", count = 10 },
	{ block = "arc", count = 4 },
	{ block = "lancer", count = 8 },
	{ block = "salvo", count = 2 },
})
