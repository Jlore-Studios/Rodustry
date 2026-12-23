--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/net/Host.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the constructor without a port is newDefault.

-- What a server says of itself when it is asked.
local Gamemode = require("../game/Gamemode")
local Vars: any = require("../Vars")

local Host = {}
Host.__index = Host

type Fields = {
	name: string,
	address: string?,
	mapname: string,
	description: string,
	wave: number,
	players: number,
	playerLimit: number,
	version: number,
	versionType: string,
	mode: Gamemode.Gamemode,
	modeName: string?,
	ping: number,
	port: number,
}

export type Host = typeof(setmetatable({} :: Fields, Host))

function Host.new(
	ping: number,
	name: string,
	address: string?,
	port: number,
	mapname: string,
	wave: number,
	players: number,
	version: number,
	versionType: string,
	mode: Gamemode.Gamemode,
	playerLimit: number,
	description: string,
	modeName: string?
): Host
	return setmetatable(
		{
			ping = ping,
			name = name,
			address = address,
			port = port,
			mapname = mapname,
			wave = wave,
			players = players,
			version = version,
			versionType = versionType,
			mode = mode,
			playerLimit = playerLimit,
			description = description,
			modeName = modeName,
		} :: Fields,
		Host
	)
end

-- At the default port.
function Host.newDefault(
	ping: number,
	name: string,
	address: string?,
	mapname: string,
	wave: number,
	players: number,
	version: number,
	versionType: string,
	mode: Gamemode.Gamemode,
	playerLimit: number,
	description: string,
	modeName: string?
): Host
	return Host.new(
		ping,
		name,
		address,
		Vars.port,
		mapname,
		wave,
		players,
		version,
		versionType,
		mode,
		playerLimit,
		description,
		modeName
	)
end

return Host
