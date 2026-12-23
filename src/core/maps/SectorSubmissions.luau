--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/maps/SectorSubmissions.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the presets' values are data; submissions are kept by sector id.

-- Class for temporarily (?) storing links to map submissions on Discord.
--
-- Upstream's registerSectors makes a SectorPreset for each submission and sets its values. Here ContentData builds the
-- presets from the content dump, as SectorPresets' header says, and register keeps what no preset holds, its links. The
-- dump has the rest of what registering does too: the preset's credit, difficulty and wave to survive, and the sector's
-- generateEnemyBase.
--
-- threadMap is by a Serpulo sector's id, where upstream's is by the Sector: a planet has its sectors only once
-- ContentData.finish has run. Every submission is Serpulo's.
local ContentData = require("../content/ContentData")
local Planets = require("../content/Planets")

local SectorSubmissions = {}

export type MapSubmission = { author: string, threadLink: string, mapFileLink: string }

local CHANNELS = "https://discord.com/channels/391020510269669376/"

local threadMap: { [number]: MapSubmission } = {}

local function newMapSubmission(): MapSubmission
	return { author = "", threadLink = "", mapFileLink = "" }
end

-- The link to the Discord discussion thread of the specified hidden sector submission, or nil.
function SectorSubmissions.getSectorThread(sector: any): string?
	if sector.generateEnemyBase then
		local sub = if sector.planet == Planets.serpulo then threadMap[sector.id] else nil
		if sub == nil then
			return nil
		end
		return if sub.mapFileLink == "" then sub.threadLink else sub.mapFileLink
	end
	return nil
end

local function register(id: number, author: string, mapFileLink: string)
	local sub = threadMap[id]
	if sub == nil then
		sub = newMapSubmission()
		threadMap[id] = sub
	end

	sub.author = author
	sub.mapFileLink = CHANNELS .. mapFileLink
end

function SectorSubmissions.registerSectors()
	ContentData.load("sector", nil, nil, function(entry: any): boolean
		return entry["$field"] == nil
	end)

	register(76, "Tyrant-classZzz", "1379926833411391580/1479890094486716499")
	register(47, "tinport", "1379926802591645820/1481778410018570274")
	register(225, "Summi", "1379926925719376152/1419026814826709103")
	register(111, "enwyz", "1379926842659569864/1523343841472675853")
	register(176, "wpx", "1379926887203213353/1419025548696621209")
	register(13, "chocomint", "1379926785164312810/1518092246300229677")
	register(259, "tinport", "1379928048245280871/1381300770866987049")
	register(192, "Skeledragon", "1379926914122256449/1380767793989029923")
	register(127, "playfree", "1379926869465632829/1380253194428354602")
	register(207, "cyan", "1379926923370827827/1405919087883976837")
	register(94, "Wine", "1379926838079393802/1433736458174468197")
	register(16, "Namero", "1379926788280680579/1409970152283312352")
	register(116, "Jamespire", "1379926845058711734/1483297088426082336")
	register(69, "Oct", "1379926831326822610/1406230980120940556")
	register(92, "Locla^Glass", "1379926835621527615/1525448711646482486")
	register(197, "Hengryton Luck", "1379926916911599676/1423257237341863966")
	register(67, "-RosaliaGream-", "1379926828696866898/1523254871187521589")
	register(180, "Locla^Glass", "1379926889648619580/1426523800815538178")
	register(55, "Amomogus391", "1379926823277695189/1478733623829200910")
	register(19, "Hengryton Luck", "1379926792479183019/1424375936169545730")
	register(200, "Axye", "1379926918429806755/1419180347232485448")
	register(191, "tinport", "1379926912004001914/1421139764819660884")
	register(6, "Locla^Glass", "1506531529847869590/1522968348575400129")
	register(265, "Dem0", "1379928052921929891/1450757980206137359")
	register(161, "Hengryton Luck", "1379926882203730024/1416686287204782217")
	register(24, "Stormrider", "1379926797042581716/1419213541512187935")
	register(263, "Locla^Glass", "1506531529847869590/1522968537256300677")
	register(66, "quad", "1379926825941078128/1419165493008535706")
	register(248, "iqtik123", "1379926979129774151/1417864622412922890")
	register(133, "wpx", "1379926871227240770/1419018550932279440")
	register(185, "quad", "1379926892181983283/1419231958336016458")
	register(254, "wpx", "1379928045577703424/1420456601667502193")
	register(0, "iqtik123", "1379926780860698784/1482671494268977341")
	register(30, "cyan", "1379926800854945823/1423932799647481910")
	register(20, "Namero", "1379926794114961634/1406768731471872162")
	register(162, "Bravo Tizmo", "1379926884606808247/1443239231366500415")
	register(230, "Jamespire", "1379926927585841163/1483113630202335447")
	register(240, "hhhi17", "1253758616117186590/1253758616117186590")
	register(202, "D&X", "1253760205091635201/1253760205091635201")

	-- megabases
	register(246, "enwyz", "1379926839559979030/1429203869514207255")
	register(244, "Chocomint", "1379926929636851812/1474447354982563840")
	register(242, "cyan", "1379926873152164004/1470268689201889464")
	register(243, "Jamespire", "1379926876457537547/1484013941477609543")
	register(247, "Locla^Glass", "1379926976361533752/1431827990295220266")
	register(245, "Grushashusha", "1379926971286290584/1523071426033221733")
	register(27, "Stormrider", "1379926798833287289/1451252137224044722")
end

local function registerThread(id: number, link: string)
	local sub = newMapSubmission()
	sub.threadLink = CHANNELS .. link
	threadMap[id] = sub
end

-- autogenerated
registerThread(0, "1379926780860698784")
registerThread(6, "1379926782966497322")
registerThread(13, "1379926785164312810")
registerThread(16, "1379926788280680579")
registerThread(19, "1379926792479183019")
registerThread(20, "1379926794114961634")
registerThread(24, "1379926797042581716")
registerThread(27, "1379926798833287289")
registerThread(30, "1379926800854945823")
registerThread(47, "1379926802591645820")
registerThread(55, "1379926823277695189")
registerThread(66, "1379926825941078128")
registerThread(67, "1379926828696866898")
registerThread(69, "1379926831326822610")
registerThread(76, "1379926833411391580")
registerThread(92, "1379926835621527615")
registerThread(94, "1379926838079393802")
registerThread(103, "1379926839559979030")
registerThread(111, "1379926842659569864")
registerThread(116, "1379926845058711734")
registerThread(127, "1379926869465632829")
registerThread(133, "1379926871227240770")
registerThread(138, "1379926873152164004")
registerThread(150, "1379926876457537547")
registerThread(157, "1379926879502598155")
registerThread(161, "1379926882203730024")
registerThread(162, "1379926884606808247")
registerThread(176, "1379926887203213353")
registerThread(180, "1379926889648619580")
registerThread(185, "1379926892181983283")
registerThread(191, "1379926912004001914")
registerThread(192, "1379926914122256449")
registerThread(197, "1379926916911599676")
registerThread(200, "1379926918429806755")
registerThread(204, "1379926921130807447")
registerThread(207, "1379926923370827827")
registerThread(225, "1379926925719376152")
registerThread(230, "1379926927585841163")
registerThread(237, "1379926929636851812")
registerThread(242, "1379926931923013843")
registerThread(243, "1379926955423694978")
registerThread(244, "1379926957738954762")
registerThread(245, "1379926971286290584")
registerThread(246, "1379926973454745600")
registerThread(247, "1379926976361533752")
registerThread(248, "1379926979129774151")
registerThread(251, "1379928042637361382")
registerThread(254, "1379928045577703424")
registerThread(259, "1379928048245280871")
registerThread(263, "1379928050010951694")
registerThread(265, "1379928052921929891")

return table.freeze(SectorSubmissions)
