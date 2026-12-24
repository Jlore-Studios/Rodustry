--!strict
-- Rodustry: original file (GPL-3.0).
-- Tower Defense at wave 60 (bench/TowerRound): most of what the map has room for along its road.
return require("../TowerRound").scenario(60, {
	{ block = "duo", count = 24 },
	{ block = "hail", count = 16 },
	{ block = "arc", count = 6 },
	{ block = "wave", count = 8 },
	{ block = "lancer", count = 26 },
	{ block = "salvo", count = 20 },
	{ block = "ripple", count = 18 },
	{ block = "cyclone", count = 12 },
	{ block = "fuse", count = 6 },
})
