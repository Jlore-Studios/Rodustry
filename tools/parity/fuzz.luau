--!strict
-- Rodustry: original file (GPL-3.0).
-- Makes scenarios nobody would think of (parity/README.md, "Made-up worlds"): blocks of one kind packed side by side with
-- what they need, or half of it, some switched off, replaced, turned, hurt or taken away as they work, and a save and a
-- load in the middle. Java says what is right, as for every scenario.
--
--   lune run tools/parity/fuzz <theme|all> <first seed> <how many> [times as long]
--   lune run tools/parity/fuzz keep <theme> <seed> [times as long]
--
-- The first writes build/fuzz/scenarios/<theme>-<seed>.json, or into another folder that RODUSTRY_PARITY names, the same ones for
-- the same seeds, and the second one of them, made smaller, into parity/scenarios. Then
--
--   RODUSTRY_PARITY=build/fuzz sh tools/parity/run.sh            # Java's digests, and the port held to them
--   RODUSTRY_PARITY=build/fuzz lune run tools/parity check       # the port again
--   RODUSTRY_PARITY=build/fuzz lune run tools/parity check awake # the port with no building at rest
--   RODUSTRY_PARITY=build/fuzz lune run tools/parity check seldom # the port, looked at one to three times
--
-- What a scenario probes is every plain field of each block's building, by parity/fields.json, and what each building and
-- each unit writes to a save.
local fs = require("@lune/fs")
local process = require("@lune/process")
local json = require("../json")
local writing = require("./writing")

type Object = { [string]: any }

local OUT = `{process.env.RODUSTRY_PARITY or "build/fuzz"}/scenarios`
local content = "data/upstream/content/initialized"

local blocks: { [string]: any } = {}
for _, block in json.decode(fs.readFile(`{content}/block.json`)).entries do
	blocks[block.name] = block
end
local function names(kind: string): { string }
	local out = {}
	for _, one in json.decode(fs.readFile(`{content}/{kind}.json`)).entries do
		table.insert(out, one.name)
	end
	return out
end
local ITEMS, LIQUIDS = names("item"), names("liquid")
local fields = json.decode(fs.readFile("parity/fields.json"))

-- A config of null, which clears one.
local NULL = writing.NULL

--#region chance

local function chance(p: number): boolean
	return math.random() < p
end

local function pick(list: { any }): any
	return list[math.random(#list)]
end

local function words(text: string): { string }
	return string.split((string.gsub(text, "%s+", " ")), " ")
end

--#endregion
--#region themes

export type Theme = {
	-- the blocks in the middle of a cell, and what is put around them
	main: { string },
	around: { string },
	-- how likely a slot around one is what it takes
	fed: number,
	units: { string }?,
	enemies: { string }?,
	core: string?,
	-- cells of one size side by side, as payloads pass
	grid: number?,
	-- lines instead: what one is made of, what stands in it now and then, and what it leads to
	line: { string }?,
	-- lines of payloads: what one goes through, and where it comes from and ends
	payload: { string }?,
	-- blocks for builders to put up
	built: { string }?,
	-- a campaign's, which launches and lands
	sector: Object?,
	ticks: number?,
	step: number?,
	-- lines whose payloads fit what they go through, and assemblers with all they take
	fitting: { Fitting }?,
	assembles: boolean?,
	-- lots of open ground instead, each fit for one of these, which builders put up there if it isn't yet
	lots: { string }?,
	-- how many of the lots have theirs from the start
	stands: number?,
	-- a player who carries blocks about, in every world
	carries: boolean?,
	-- how fast units build
	speed: number?,
	-- each block there is and each thing that can happen to it, so many of them to a world: PAIRS
	each: number?,
	-- and one or two more things soon before or after
	twice: boolean?,
	-- not what happens to a block, but what it is beside, given and set to: CASES
	cases: boolean?,
	-- rules that change while the game runs
	ruled: boolean?,
	-- processors that read, stop and set all that is there while it runs
	watched: boolean?,
}

-- One kind of such a line: what comes (blocks or units), what may make it, and what takes it.
export type Fitting = {
	blocks: { string }?,
	units: { string }?,
	makers: { string }?,
	through: { string },
	ends: { string },
}

local MOVERS = words(
	"conveyor titanium-conveyor armored-conveyor plastanium-conveyor junction bridge-conveyor phase-conveyor sorter "
		.. "inverted-sorter router overflow-gate underflow-gate unloader item-source item-void conveyor bridge-conveyor"
)
local DUCTS = words(
	"duct duct armored-duct duct-router overflow-duct underflow-duct duct-bridge duct-unloader surge-conveyor "
		.. "surge-router item-source item-void duct-unloader"
)
local PIPES = words(
	"conduit pulse-conduit plated-conduit liquid-router liquid-junction bridge-conduit phase-conduit liquid-source "
		.. "liquid-void conduit"
)
local PIPES2 = words(
	"reinforced-conduit reinforced-conduit reinforced-liquid-junction reinforced-bridge-conduit reinforced-liquid-router "
		.. "liquid-source liquid-void"
)
local WIRES =
	words("power-node diode battery solar-panel power-void beam-node combustion-generator illuminator power-node")

local function join(...: { string }): { string }
	local out = {}
	for _, list in { ... } do
		table.move(list, 1, #list, #out + 1, out)
	end
	return out
end

local THEMES: { [string]: Theme } = {
	stacks = {
		main = words("container vault router distributor plastanium-conveyor core-shard item-void conveyor unloader"),
		around = MOVERS,
		line = { "plastanium-conveyor" },
		fed = 0.2,
	},
	stacks2 = {
		main = words("reinforced-container surge-router duct-router slag-incinerator item-void duct duct-unloader"),
		around = DUCTS,
		line = { "surge-conveyor" },
		fed = 0.2,
	},
	lines = {
		main = words(
			"junction router sorter inverted-sorter overflow-gate underflow-gate bridge-conveyor container unloader"
		),
		around = MOVERS,
		line = words("conveyor titanium-conveyor armored-conveyor"),
		fed = 0.2,
	},
	lines2 = {
		main = words(
			"duct-router overflow-duct underflow-duct duct-bridge reinforced-container duct-unloader surge-router"
		),
		around = DUCTS,
		line = words("duct armored-duct"),
		fed = 0.2,
	},
	flows = {
		main = words(
			"liquid-router liquid-junction bridge-conduit liquid-container liquid-void phase-conduit liquid-tank"
		),
		around = PIPES,
		line = words("conduit pulse-conduit plated-conduit"),
		fed = 0.2,
	},
	flows2 = {
		main = words(
			"reinforced-liquid-router reinforced-liquid-junction reinforced-bridge-conduit reinforced-liquid-container"
		),
		around = PIPES2,
		line = { "reinforced-conduit" },
		fed = 0.2,
	},
	paylines = {
		main = {},
		around = words("item-source power-source battery liquid-source unloader conveyor liquid-void"),
		payload = { "payload-conveyor" },
		fitting = {
			{
				blocks = words(
					"container vault liquid-container liquid-tank battery battery-large bridge-conveyor mender duo silicon-smelter combustion-generator unloader"
				),
				through = words(
					"payload-conveyor payload-loader payload-loader payload-unloader payload-unloader payload-router"
				),
				ends = words("small-deconstructor small-deconstructor payload-conveyor payload-unloader"),
			},
			{
				blocks = words("container liquid-container battery thorium-reactor combustion-generator"),
				through = words("payload-conveyor payload-loader payload-mass-driver payload-router"),
				ends = words("payload-conveyor small-deconstructor"),
			},
			{
				units = words("dagger nova crawler flare mono risso retusa"),
				makers = words("ground-factory air-factory"),
				through = words("payload-conveyor additive-reconstructor payload-router additive-reconstructor"),
				ends = words("payload-conveyor small-deconstructor"),
			},
		},
		fed = 0.95,
		core = "core-nucleus",
		ticks = 600,
	},
	paylines2 = {
		main = {},
		around = words("item-source power-source beam-node liquid-source duct-unloader duct reinforced-conduit"),
		payload = { "reinforced-payload-conveyor" },
		fitting = {
			{
				blocks = words(
					"reinforced-container reinforced-vault reinforced-liquid-container reinforced-liquid-tank beam-node breach"
				),
				makers = { "constructor" },
				through = words(
					"reinforced-payload-conveyor payload-loader payload-unloader reinforced-payload-router payload-mass-driver"
				),
				ends = words("small-deconstructor reinforced-payload-conveyor"),
			},
			{
				units = { "stell" },
				makers = { "tank-fabricator" },
				through = words("reinforced-payload-conveyor tank-refabricator reinforced-payload-router"),
				ends = words("reinforced-payload-conveyor small-deconstructor"),
			},
			{
				units = { "elude" },
				makers = { "ship-fabricator" },
				through = words("reinforced-payload-conveyor ship-refabricator reinforced-payload-router"),
				ends = { "reinforced-payload-conveyor" },
			},
			{
				units = { "merui" },
				makers = { "mech-fabricator" },
				through = words("reinforced-payload-conveyor mech-refabricator payload-mass-driver"),
				ends = { "reinforced-payload-conveyor" },
			},
		},
		fed = 0.95,
		core = "core-acropolis",
		ticks = 600,
	},
	paylines5 = {
		main = {},
		around = words("item-source power-source battery liquid-source unloader conveyor"),
		payload = { "large-payload-mass-driver" },
		fitting = {
			{
				blocks = words("ripple cyclone vault laser-drill spectre thruster"),
				makers = { "large-constructor" },
				through = words("large-payload-mass-driver"),
				ends = words("deconstructor payload-void large-payload-mass-driver"),
			},
			{
				units = words("mace horizon poly minke pulsar atrax oxynoe"),
				through = words("multiplicative-reconstructor large-payload-mass-driver"),
				ends = words("deconstructor payload-void multiplicative-reconstructor"),
			},
			{
				units = words("locus cleroi avert"),
				through = words("prime-refabricator large-payload-mass-driver"),
				ends = words("deconstructor payload-void prime-refabricator"),
			},
		},
		fed = 0.95,
		core = "core-acropolis",
		ticks = 600,
	},
	assembling = {
		main = {},
		around = words("power-source beam-node battery reinforced-conduit"),
		assembles = true,
		units = words("tecta cleroi obviate dagger nova atrax stell elude merui avert"),
		fed = 1,
		core = "core-acropolis",
		ticks = 600,
	},
	building = {
		main = words(
			"container graphite-press duo conveyor router copper-wall-large mender silicon-smelter battery liquid-router"
		),
		around = words("conveyor junction copper-wall conduit router sorter bridge-conveyor power-node battery door"),
		built = words(
			"titanium-conveyor conveyor plastanium-conveyor junction sorter bridge-conveyor titanium-wall titanium-wall-large vault container kiln salvo lancer power-node mass-driver pulse-conduit liquid-tank overflow-gate router door door-large unloader mechanical-drill thorium-wall force-projector solar-panel-large"
		),
		fed = 0.3,
		units = words("poly mega poly"),
		core = "core-foundation",
	},
	building2 = {
		main = words(
			"reinforced-container duct breach beryllium-wall-large beam-node duct-router reinforced-liquid-container"
		),
		around = words("duct duct-router beryllium-wall reinforced-conduit duct-bridge beam-node battery"),
		built = words(
			"duct armored-duct duct-router overflow-duct duct-bridge duct-unloader surge-conveyor surge-router tungsten-wall tungsten-wall-large carbide-wall reinforced-vault electric-heater silicon-arc-furnace diffuse beam-tower regen-projector reinforced-conduit reinforced-liquid-tank blast-door shielded-wall constructor"
		),
		fed = 0.3,
		units = words("poly evoke emanate incite"),
		core = "core-citadel",
	},
	booms = {
		main = words(
			"thorium-reactor flux-reactor neoplasia-reactor impact-reactor container vault liquid-tank battery-large combustion-generator steam-generator power-node-large mass-driver"
		),
		around = words(
			"battery container conveyor copper-wall surge-wall plastanium-wall thorium-wall mender item-source"
		),
		fed = 0.45,
		units = words("dagger poly"),
		core = "core-shard",
	},
	fixing = {
		main = words(
			"mender mend-projector repair-point repair-turret unit-repair-tower regen-projector container duo segment build-tower force-projector shielded-wall thruster scrap-wall-huge scrap-wall-gigantic"
		),
		around = words(
			"copper-wall titanium-wall plastanium-wall thorium-wall phase-wall surge-wall scrap-wall beryllium-wall tungsten-wall reinforced-surge-wall carbide-wall shock-mine"
		),
		fed = 0.85,
		units = words("dagger mace fortress nova poly stell locus merui"),
		enemies = words("dagger crawler flare horizon atrax avert stell quell navanax"),
		core = "core-shard",
	},
	cargo = {
		main = words(
			"unit-cargo-loader unit-cargo-unload-point unit-cargo-unload-point reinforced-container unit-cargo-loader core-bastion"
		),
		around = words("duct duct-unloader item-source beam-node duct-router surge-router"),
		fed = 0.9,
		core = "core-bastion",
	},
	cores = {
		main = words(
			"core-shard core-foundation core-bastion core-citadel container vault reinforced-vault container core-nucleus core-acropolis"
		),
		around = words(
			"container container vault reinforced-container reinforced-vault unloader conveyor router duct-unloader sorter bridge-conveyor plastanium-conveyor mender duct-router mass-driver"
		),
		built = words(
			"core-foundation core-nucleus core-citadel core-acropolis container vault reinforced-container reinforced-vault unloader conveyor duct-unloader core-shard"
		),
		fed = 0.4,
		units = words("poly mega alpha evoke"),
		core = "core-shard",
	},
	walls = {
		main = words(
			"plastanium-wall-large thorium-wall-large phase-wall-large surge-wall-large scrap-wall-large reinforced-surge-wall-large copper-wall-large carbide-wall-large tungsten-wall-large shielded-wall scrap-wall-huge thruster door-large blast-door large-logic-display"
		),
		around = words(
			"plastanium-wall phase-wall surge-wall reinforced-surge-wall door scrap-wall battery mender shock-mine power-node"
		),
		fed = 0.5,
		units = words("dagger nova stell"),
		enemies = words("dagger mace fortress arkyid quasar horizon zenith quad"),
		core = "core-shard",
	},
	launches = {
		main = words("launch-pad advanced-launch-pad landing-pad landing-pad container interplanetary-accelerator"),
		around = words("unloader conveyor battery conduit bridge-conveyor"),
		fed = 0.9,
		core = "core-foundation",
		sector = { planet = "serpulo", id = 100 },
		ticks = 600,
		step = 4,
	},
	items = {
		main = words(
			"container vault distributor mass-driver router junction sorter unloader core-shard incinerator bridge-conveyor"
		),
		around = MOVERS,
		fed = 0.2,
	},
	ducts = {
		main = words(
			"reinforced-container reinforced-vault duct-router slag-incinerator unit-cargo-loader unit-cargo-unload-point surge-router duct-bridge container"
		),
		around = DUCTS,
		fed = 0.25,
		core = "core-bastion",
	},
	liquids = {
		main = words(
			"liquid-container liquid-tank mechanical-pump rotary-pump impulse-pump liquid-router bridge-conduit phase-conduit water-extractor incinerator wave"
		),
		around = PIPES,
		fed = 0.2,
	},
	pipes = {
		main = words(
			"reinforced-liquid-container reinforced-liquid-tank reinforced-pump reinforced-liquid-router reinforced-bridge-conduit vent-condenser turbine-condenser"
		),
		around = PIPES2,
		fed = 0.2,
	},
	power = {
		main = words(
			"battery-large solar-panel-large power-node-large surge-tower combustion-generator steam-generator differential-generator rtg-generator thermal-generator thorium-reactor impact-reactor laser-drill mender battery"
		),
		around = WIRES,
		fed = 0.5,
	},
	beams = {
		main = words(
			"beam-node beam-tower beam-link turbine-condenser chemical-combustion-chamber pyrolysis-generator flux-reactor neoplasia-reactor battery-large radar regen-projector"
		),
		around = words("beam-node battery beam-node solar-panel reinforced-conduit heat-source power-void diode"),
		fed = 0.55,
	},
	crafters = {
		main = words(
			"graphite-press multi-press silicon-smelter silicon-crucible kiln plastanium-compressor phase-weaver surge-smelter cryofluid-mixer pyratite-mixer blast-mixer melter separator disassembler spore-press pulverizer coal-centrifuge cultivator"
		),
		around = join(MOVERS, PIPES),
		fed = 0.75,
	},
	heat = {
		main = words(
			"silicon-arc-furnace electrolyzer atmospheric-concentrator oxidation-chamber electric-heater slag-heater phase-heater heat-redirector small-heat-redirector heat-router slag-incinerator carbide-crucible slag-centrifuge surge-crucible cyanogen-synthesizer phase-synthesizer heat-reactor"
		),
		around = join(DUCTS, PIPES2, words("heat-source heat-source heat-source")),
		fed = 0.7,
	},
	drills = {
		main = words(
			"mechanical-drill pneumatic-drill laser-drill blast-drill water-extractor oil-extractor cliff-crusher large-cliff-crusher plasma-bore large-plasma-bore impact-drill eruption-drill mechanical-pump rotary-pump cultivator"
		),
		around = join(MOVERS, PIPES),
		fed = 0.55,
	},
	support = {
		main = words(
			"mender mend-projector overdrive-projector overdrive-dome force-projector regen-projector shockwave-tower shield-projector large-shield-projector shielded-wall repair-point repair-turret unit-repair-tower radar door-large blast-door shock-mine target-dummy build-tower"
		),
		around = words(
			"battery door copper-wall mender shock-mine conveyor plastanium-wall surge-wall phase-wall thruster"
		),
		fed = 0.6,
		units = words("dagger poly flare stell"),
		enemies = words("dagger flare crawler elude"),
		core = "core-shard",
	},
	turrets = {
		main = words(
			"duo scatter scorch hail wave lancer arc parallax swarmer salvo segment tsunami fuse ripple cyclone foreshadow spectre meltdown"
		),
		around = words("conveyor bridge-conveyor router copper-wall mender conduit battery unloader"),
		fed = 0.65,
		enemies = words("dagger flare mace horizon crawler fortress zenith risso"),
	},
	turrets2 = {
		main = words("breach diffuse sublimate titan disperse afflict lustre scathe smite malign"),
		around = words("duct duct-router beryllium-wall reinforced-conduit heat-source beam-node carbide-wall"),
		fed = 0.75,
		enemies = words("stell elude merui locus dagger flare avert"),
	},
	payloads = {
		main = words(
			"payload-conveyor payload-router payload-conveyor reinforced-payload-conveyor reinforced-payload-router payload-loader payload-unloader small-deconstructor constructor payload-mass-driver ground-factory additive-reconstructor container vault liquid-tank mech-fabricator mech-refabricator payload-conveyor"
		),
		around = words("item-source power-source battery liquid-source unloader conveyor"),
		fed = 0.6,
		grid = 3,
		core = "core-foundation",
	},
	payloads5 = {
		main = words(
			"payload-source payload-void deconstructor large-constructor large-payload-mass-driver payload-source multiplicative-reconstructor tank-assembler ship-assembler mech-assembler basic-assembler-module prime-refabricator"
		),
		around = words("item-source power-source battery liquid-source unloader conveyor"),
		fed = 0.7,
		grid = 5,
		core = "core-citadel",
	},
	units = {
		main = words(
			"ground-factory air-factory naval-factory additive-reconstructor multiplicative-reconstructor exponential-reconstructor tetrative-reconstructor tank-fabricator ship-fabricator mech-fabricator tank-refabricator ship-refabricator mech-refabricator prime-refabricator"
		),
		around = words("unloader conveyor battery container payload-conveyor"),
		fed = 0.75,
		core = "core-nucleus",
	},
	pads = {
		main = words(
			"launch-pad advanced-launch-pad landing-pad interplanetary-accelerator container vault landing-pad"
		),
		around = words("unloader conveyor battery conduit bridge-conveyor"),
		fed = 0.7,
		core = "core-shard",
	},
	placing = {
		main = {},
		around = words("item-source liquid-source battery conveyor conduit power-source"),
		lots = words(
			"mechanical-drill pneumatic-drill laser-drill blast-drill water-extractor oil-extractor cultivator thermal-generator mechanical-pump rotary-pump impulse-pump naval-factory additive-reconstructor power-node bridge-conveyor mass-driver force-projector core-foundation core-shard launch-pad thorium-reactor duo container"
		),
		stands = 0.25,
		fed = 0.4,
		units = words("poly mega poly gamma"),
		core = "core-shard",
	},
	placing2 = {
		main = {},
		around = words("item-source liquid-source duct reinforced-conduit beam-node power-source"),
		lots = words(
			"impact-drill eruption-drill cliff-crusher large-cliff-crusher plasma-bore large-plasma-bore turbine-condenser vent-condenser reinforced-pump unit-cargo-loader unit-cargo-loader unit-cargo-unload-point tank-assembler ship-assembler mech-assembler basic-assembler-module basic-assembler-module tank-assembler beam-node beam-tower duct-bridge build-tower regen-projector core-citadel core-bastion breach shielded-wall reinforced-container"
		),
		stands = 0.25,
		fed = 0.4,
		units = words("evoke emanate poly mega poly"),
		core = "core-bastion",
	},
	-- towers that build, on their own, what a unit builds, or again what was lost
	towers = {
		main = {},
		around = words("liquid-source power-source beam-node reinforced-conduit duct beryllium-wall"),
		lots = words(
			"build-tower build-tower breach shielded-wall reinforced-container regen-projector duct-bridge beam-tower plasma-bore unit-cargo-unload-point electrolyzer"
		),
		stands = 0.55,
		fed = 0.8,
		units = words("evoke emanate poly"),
		core = "core-bastion",
		speed = 1,
	},
	carrying = {
		main = {},
		around = words("item-source liquid-source battery conveyor conduit duct reinforced-conduit power-node diode"),
		lots = words(
			"mechanical-drill pneumatic-drill laser-drill water-extractor cliff-crusher plasma-bore cultivator thermal-generator turbine-condenser vent-condenser mechanical-pump rotary-pump reinforced-pump force-projector shield-projector shielded-wall mender mend-projector regen-projector overdrive-projector power-node beam-node bridge-conveyor phase-conveyor duct-bridge mass-driver unloader duct-unloader sorter container vault reinforced-container liquid-tank battery battery-large solar-panel rtg-generator combustion-generator thorium-reactor silicon-smelter heat-redirector slag-heater duo lancer ripple breach segment unit-cargo-loader ground-factory payload-loader canvas micro-processor memory-cell plastanium-conveyor surge-conveyor door parallax radar logic-display"
		),
		stands = 0.95,
		carries = true,
		fed = 0.6,
		core = "core-foundation",
	},
	-- what processors do to other blocks
	control = {
		main = words(
			"logic-processor world-processor logic-processor hyper-processor memory-bank canvas ripple salvo lancer breach afflict wave force-projector payload-source air-factory tank-fabricator constructor thorium-reactor battery-large mass-driver additive-reconstructor container core-shard target-dummy payload-router surge-tower"
		),
		around = words(
			"micro-processor memory-cell message duo hail sorter inverted-sorter unloader bridge-conveyor phase-conveyor door switch illuminator power-node diode mender item-source liquid-source duct-router duct-unloader mechanical-drill conveyor battery world-cell canvas"
		),
		fed = 0.6,
		units = words("dagger poly mono"),
		enemies = words("dagger flare stell"),
	},
	logic = {
		main = words(
			"micro-processor logic-processor hyper-processor memory-cell memory-bank logic-display tile-logic-display message switch illuminator canvas large-canvas reinforced-message world-processor world-cell world-message world-switch"
		),
		around = words("switch conveyor unloader sorter memory-cell door message duo battery"),
		fed = 0.4,
	},
}
do
	local all = {}
	for name, theme in THEMES do
		if theme.grid == nil and name ~= "logic" and name ~= "control" and theme.sector == nil and #theme.main > 0 then
			all = join(all, theme.main)
		end
	end
	table.sort(all)
	THEMES.mix = {
		main = all,
		around = join(MOVERS, PIPES, WIRES, DUCTS, PIPES2),
		fed = 0.5,
		core = "core-shard",
	}
	-- `each` from seed 1 on: `lune run tools/parity/fuzz each 1 80` goes through all of it.
	THEMES.each = {
		main = {},
		around = words("conveyor conduit container battery duct reinforced-conduit router"),
		fed = 1,
		each = 60,
		speed = 4,
		core = "core-nucleus",
	}
	THEMES.twice = table.clone(THEMES.each)
	THEMES.twice.twice = true
	THEMES.cases = table.clone(THEMES.each)
	THEMES.cases.cases = true
	THEMES.ruled = table.clone(THEMES.each)
	THEMES.ruled.ruled = true
	THEMES.ruledmix = table.clone(THEMES.mix)
	THEMES.ruledmix.ruled = true
	for _, name in
		words("lines lines2 stacks stacks2 flows flows2 items ducts liquids pipes power beams crafters heat drills mix")
	do
		local theme = table.clone(THEMES[name])
		theme.watched = true
		THEMES[`watched{name}`] = theme
	end
end

-- What reads a block that works, now and then or all the time, and what takes from it or turns it off.
local WATCHES = {
	"sensor a l @totalItems\nsensor b l @firstItem\nop add s s a",
	"sensor a l @copper\nsensor b l @lead\nsensor c l @sand\nop add s a b",
	"sensor a l @totalLiquids\nsensor b l @water\nsensor c l @oil\nsensor d l @slag\nsensor f l @cryofluid",
	"sensor a l @progress\nsensor b l @efficiency\nop add s s a",
	"sensor a l @heat\nsensor b l @timescale\nsensor c l @enabled",
	"sensor a l @powerNetStored\nsensor b l @powerNetIn\nsensor c l @powerNetOut\nsensor d l @totalPower",
	"sensor a l @itemCapacity\nsensor b l @liquidCapacity\nsensor c l @health\nsensor d l @rotation",
	"sensor a l @config\nsensor b l @type\nsensor c l @team",
	-- off while it holds much, as people do
	"sensor a l @totalItems\nop lessThan b a 3\ncontrol enabled l b 0 0 0",
	"sensor a l @totalLiquids\nop lessThan b a 5\ncontrol enabled l b 0 0 0",
	"sensor a l @copper\nop greaterThan b a 1\ncontrol enabled l b 0 0 0",
	"op rand r 2 0\nop floor r r 0\ncontrol enabled l r 0 0 0",
	"sensor a l @firstItem\ncontrol config l a 0 0 0",
	"op rand r 16 0\nlookup item v r\ncontrol config l v 0 0 0",
	"ubind @mega\nucontrol approach lx ly 1 0 0\nucontrol itemTake l @copper 5 0 0\nucontrol itemDrop l 5 0 0 0",
	"ubind @quad\nsensor lx l @x\nsensor ly l @y\nucontrol approach lx ly 1 0 0\nucontrol itemTake l @sand 5 0 0",
}
local PAUSES = { "", "", "wait 0.02", "wait 0.05", "wait 0.3", "wait 0.8" }

-- What can happen to a block, or to a site where one is built, and leaves it there.
local STAYS = words("off hurt slow fast team burn health off slow fast turn set clear cut choked")
local ANYWHERE = 7

-- What the theme `each` goes through, always in the same order: every block with a building, by what happens to it.
local PAIRS: { { string } } = {}
do
	local HAPPENS = words(
		"off half hurt kill slow fast replaced again turn set clear team burn built stopped taken left health cut choked"
	)
	local all = {}
	for name in fields do
		if blocks[name] and not string.find(blocks[name].buildVisibility["$static"], "hidden") then
			table.insert(all, name)
		end
	end
	table.sort(all)
	for _, what in HAPPENS do
		for _, name in all do
			local block = blocks[name]
			if (what ~= "turn" or block.rotate) and (what ~= "set" and what ~= "clear" or block.configurable) then
				table.insert(PAIRS, { name, what })
			end
		end
	end
	math.randomseed(1)
	for i = #PAIRS, 2, -1 do
		local j = math.random(i)
		PAIRS[i], PAIRS[j] = PAIRS[j], PAIRS[i]
	end
end

--#endregion
--#region one scenario

local FLOORS = words(
	"deep-water sand-water tar molten-slag sand-floor hotrock magmarock basalt spore-moss shale grass ice salt stone"
)
local ORES = words("ore-copper ore-lead ore-scrap ore-coal ore-titanium ore-thorium ore-beryllium ore-tungsten")
local VENTS = words("rhyolite-vent stone-vent arkyic-vent")
local WALLS = words("stone-wall sand-wall ice-wall dune-wall beryllic-stone-wall")
local WALL_ORES = words("ore-wall-beryllium ore-wall-tungsten ore-wall-graphite ore-wall-thorium")

local function filtered(filter: { boolean }?, all: { string }): { string }
	local out = {}
	for i, takes in filter or {} do
		if takes then
			table.insert(out, all[i])
		end
	end
	return out
end

local function classOf(block: any): string
	return string.match(block["$extends"] or block["$class"], "([%w_]+)$") :: string
end

-- What the unit factories, constructors and reconstructors are set to.
local PLANS: { [string]: { string } } = {
	["ground-factory"] = words("dagger crawler nova"),
	["air-factory"] = words("flare mono"),
	["naval-factory"] = words("risso retusa"),
	["tank-fabricator"] = { "stell" },
	["ship-fabricator"] = { "elude" },
	["mech-fabricator"] = { "merui" },
}
local PLAN_ITEMS =
	words("silicon lead titanium copper beryllium graphite metaglass coal tungsten thorium carbide plastanium")
local SMALL = words(
	"copper-wall-large duo mender router battery container conveyor scrap-wall titanium-wall-large liquid-router power-node graphite-press beryllium-wall-large tungsten-wall-large door hail unloader"
)
local UNITS = words("dagger nova flare mace fortress stell merui elude mono poly crawler atrax locus")

local COMMANDS = words("move repair rebuild assist mine enterPayload loadUnits loopPayload")

local EACH = "getlink l i\nop add i i 1\nop mod i i @links\n"
local CODE = {
	"sensor a switch1 @enabled\nop add n n 1\nwrite n cell1 0\nread b cell1 0",
	"op rand r 10 0\nprint r\nprintflush message1\nwait 0.1",
	EACH .. "control enabled l r 0 0 0\nop mod r @tick 2",
	"drawflush display1\ndraw clear 0 0 0\ndraw color 255 0 0 255\ndraw rect 5 5 n 20\nop add n n 1\ndrawflush display1",
	"set x 1\nsensor t @this @totalItems\nsensor h @this @health\nend",
	-- the turrets it is linked to shoot where it says, or at whom they see
	EACH .. "op add x @thisx 9\nop rand r 20 0\nop sub y @thisy 10\nop add y y r\ncontrol shoot l x y 1 0",
	EACH .. "radar enemy any any distance l 1 u\nsensor t @this @team\ncontrol shootp l u 1 0 0",
	-- it sets what it is linked to
	EACH .. "op rand r 16 0\nlookup item v r\ncontrol config l v 0 0 0",
	EACH .. "control config l l 0 0 0\ncontrol color l %ff880080 0 0 0\nop mod o @second 2\ncontrol config l o 0 0 0",
	EACH .. "sensor v l @config\ncontrol config p v 0 0 0\nset p l",
	-- what it reads of them it writes down, and into the pictures
	EACH .. "sensor a l @progress\nwrite a cell1 i\nsensor b l @firstItem\nsensor c l b\nop add j i 8\nwrite c cell1 j",
	'op rand p 144 0\nop rand c 8 0\nwrite c canvas1 p\nread d canvas1 p\nwrite d cell1 3\nwrite d processor2 "n"',
	'read a processor1 "n"\nwrite a cell1 1\nread b message1 2\nwrite b cell1 2\nset n @tick',
}
-- What only a world processor may do.
local WORLD_CODE = {
	EACH .. "op rand r 60 0\nsetprop @copper l r\nsetprop @water l r\nsetprop @silicon l 5\nwait 0.2",
	EACH .. "op rand r 900 1\nsetprop @health l r\nsetprop @shield l r\nwait 0.3",
	EACH .. "setprop @totalPower l 500\nsetprop @rotation l i\nwait 0.2",
	EACH .. "setprop @team l @crux\nwait 0.5\nsetprop @team l @sharded\nwait 0.5",
	EACH
		.. "setprop @payloadType l @router\nwait 0.2\nsetprop @payloadType l @dagger\nwait 0.3\nsetprop @payloadType l null",
	"op rand x 38 2\nop rand y 38 2\ngetblock building b x y\ngetblock block k x y\nsetblock block k x y @crux 1\nwait 0.4",
	"op rand x 38 2\nop rand y 38 2\nsetblock block @conveyor x y @sharded 2\nsetblock ore @ore-lead x y\nwait 0.2",
	"op rand x 38 2\nop rand y 38 2\nsetblock floor @deep-water x y\nsetblock floor @magmarock x y\nwait 0.2",
	"op rand x 38 2\nop rand y 38 2\nexplosion @crux x y 4 90 true true false false\nwait 0.5",
	"op rand x 38 2\nop rand y 38 2\nspawn @dagger x y 90 @crux u\nstatus false burning u 5\nwait 1",
}

local FILTER = words(
	"tungsten-wall-large beryllium-wall-large carbide-wall-large reinforced-liquid-container reinforced-container beam-node"
)
local LARGE = words("vault ripple laser-drill cyclone thruster battery-large liquid-tank")

local function config(name: string): any
	local block = blocks[name]
	local class = classOf(block)
	if name == "liquid-source" then
		return { liquid = pick(LIQUIDS) }
	elseif PLANS[name] and chance(0.1) then
		return { command = pick(COMMANDS) }
	elseif class == "Reconstructor" and chance(0.5) then
		return { command = pick(COMMANDS) }
	elseif PLANS[name] then
		return { unit = pick(PLANS[name]) }
	elseif class == "Constructor" then
		return { block = pick(if name == "constructor" then FILTER else LARGE) }
	elseif class == "PayloadSource" then
		return if chance(0.5) then { block = pick(SMALL) } else { unit = pick(UNITS) }
	elseif class == "PayloadRouter" then
		return if chance(0.5) then { block = pick(SMALL) } else { unit = pick(UNITS) }
	elseif class == "Door" or class == "SwitchBlock" then
		return chance(0.5)
	elseif class == "MessageBlock" then
		return pick({ "hello", "", "a longer message\nof two lines" })
	elseif class == "LightBlock" then
		return math.random(0, 16777215)
	elseif class == "LogicBlock" then
		return { code = pick(if name == "world-processor" and chance(0.8) then WORLD_CODE else CODE) }
	elseif class == "CanvasBlock" then
		local bytes = table.create(block.canvasSize ^ 2 * (if name == "canvas" then 3 else 4) // 8, 0)
		for i = 1, #bytes do
			bytes[i] = math.random(-128, 127)
		end
		return { bytes = bytes }
	elseif class == "TargetDummy" then
		-- of whom, boosting, armor, how long until it rests, and the bits of a size
		return {
			ints = {
				math.random(0, 1),
				math.random(0, 1),
				math.random(0, 20),
				math.random(10, 200),
				pick({ 1090519040, 1098907648, 1107296256, 2143289344 }),
			},
		}
	elseif block.configurations then
		for _, entry in block.configurations["$map"] do
			if type(entry[1]) == "table" and entry[1]["$javaclass"] == "mindustry.type.Item" then
				return { item = pick(ITEMS) }
			end
		end
	end
	return nil
end

-- The items of what a constructor or a unit factory is set to make.
local function made(name: string, set: any?): { string }?
	local requirements
	if type(set) ~= "table" then
		return nil
	elseif set.block and string.find(name, "constructor") and not string.find(name, "de") then
		requirements = blocks[set.block].requirements
	elseif set.unit then
		for _, plan in blocks[name].plans or {} do
			if plan.unit and plan.unit["$ref"] == `unit/{set.unit}` then
				requirements = plan.requirements
			end
		end
	end
	if requirements == nil then
		return nil
	end
	local out = {}
	for _, stack in requirements do
		table.insert(out, (string.gsub(stack.item["$ref"], "^item/", "")))
	end
	return out
end

-- The blocks that can be built over this one: of its group, and its size or larger.
local function replaces(old: any): { string }
	local out = {}
	if old.group["$enum"] ~= "none" then
		for name, block in blocks do
			if
				block.group["$enum"] == old.group["$enum"]
				and (block.size == old.size or block.size == old.size + 1)
				and not string.find(block.buildVisibility["$static"], "hidden")
				and name ~= old.name
			then
				table.insert(out, name)
			end
		end
	end
	table.sort(out)
	return out
end

-- All that a player can put up.
local BUILDABLE = {}
for name, block in blocks do
	if
		(block.update or block.destructible)
		and block.buildVisibility["$static"] == "mindustry.world.meta.BuildVisibility.shown"
	then
		table.insert(BUILDABLE, name)
	end
end
table.sort(BUILDABLE)

-- What the theme `cases` goes through, always in the same order. "beside": a block that passes things on, between its source and
-- each block that may take them, and again behind that. "given": a block and one of the things it takes. "set": a block and
-- one of the things it can be set to. "carried": what a payload source makes, a block or a unit, down a line of payload blocks.
-- "asked": a block and four of the things that a client can send for it, of whatever kind, or a processor can do to it.
type Case = { kind: string, block: string, with: any, far: string? }
local CASES: { Case } = {}
do
	local all = {}
	for name in fields do
		if blocks[name] and not string.find(blocks[name].buildVisibility["$static"], "hidden") then
			table.insert(all, name)
		end
	end
	table.sort(all)
	local function has(name: string, ...: string): boolean
		for _, field in { ... } do
			if blocks[name][field] then
				return true
			end
		end
		return false
	end
	local function beside(movers: { string }, ...: string)
		for _, mover in movers do
			for _, name in all do
				if has(name, ...) then
					table.insert(CASES, { kind = "beside", block = mover, with = name, far = (...) })
				end
			end
		end
	end
	beside(
		words(
			"conveyor titanium-conveyor armored-conveyor plastanium-conveyor junction bridge-conveyor sorter inverted-sorter "
				.. "router distributor overflow-gate underflow-gate unloader mass-driver duct armored-duct duct-router "
				.. "overflow-duct underflow-duct duct-bridge duct-unloader surge-conveyor surge-router container"
		),
		"acceptsItems",
		"hasItems"
	)
	beside(
		words(
			"conduit pulse-conduit plated-conduit liquid-router liquid-junction bridge-conduit reinforced-conduit "
				.. "reinforced-liquid-junction reinforced-bridge-conduit reinforced-liquid-router"
		),
		"hasLiquids"
	)
	beside(
		words(
			"payload-conveyor payload-router reinforced-payload-conveyor reinforced-payload-router payload-mass-driver "
				.. "payload-loader payload-unloader constructor ground-factory additive-reconstructor deconstructor"
		),
		"acceptsPayload",
		"outputsPayload"
	)
	for _, name in all do
		local block = blocks[name]
		for _, item in filtered(block.itemFilter, ITEMS) do
			table.insert(CASES, { kind = "given", block = name, with = { item = item } })
		end
		for _, liquid in filtered(block.liquidFilter, LIQUIDS) do
			table.insert(CASES, { kind = "given", block = name, with = { liquid = liquid } })
		end
		local class = classOf(block)
		local ofItems = false
		for _, entry in (block.configurations or { ["$map"] = {} })["$map"] do
			if type(entry[1]) == "table" and entry[1]["$javaclass"] == "mindustry.type.Item" then
				ofItems = true
			end
		end
		if ofItems then
			for _, item in ITEMS do
				table.insert(CASES, { kind = "set", block = name, with = { item = item } })
			end
		end
		for _, unit in PLANS[name] or {} do
			table.insert(CASES, { kind = "set", block = name, with = { unit = unit } })
		end
		if PLANS[name] or class == "Reconstructor" then
			for _, command in COMMANDS do
				table.insert(CASES, { kind = "set", block = name, with = { command = command } })
			end
		end
		if
			blocks[name].buildVisibility["$static"] == "mindustry.world.meta.BuildVisibility.shown"
			and block.size <= 4
		then
			table.insert(CASES, { kind = "carried", block = "payload-source", with = { block = name } })
			if class ~= "CoreBlock" then
				table.insert(CASES, {
					kind = "set",
					block = if block.size <= 2 then "constructor" else "large-constructor",
					with = { block = name },
				})
			end
		end
	end
	-- what a block is set to, right or wrong (src/api/Plain.luau refuses a number that is not whole)
	local ANY: { any } = {
		NULL,
		{ item = "lead" },
		{ liquid = "cryofluid" },
		{ block = "duo" },
		{ block = "vault" },
		{ block = "air" },
		{ unit = "dagger" },
		{ unit = "eclipse" },
		{ command = "rebuild" },
		{ status = "burning" },
		{ planet = "erekir" },
		{ team = "crux" },
		{ point = { 1, 0 } },
		{ point = { 0, 0 } },
		{ point = { -90, 3 } },
		{ points = { { 1, 1 }, { 0, 0 }, { 90, 90 } } },
		{ points = {} },
		{ ints = { 3, 1, 4 } },
		0,
		7,
		-1,
		2147483647,
		true,
		false,
		"",
		"text",
	}
	math.randomseed(3)
	for _, name in all do
		local block = blocks[name]
		local asks: { any } = {}
		local function ask(kind: string, more: any)
			more["do"] = kind
			table.insert(asks, more)
		end
		if block.configurable then
			for _, set in ANY do
				ask("config", { config = set })
			end
		end
		for _, amount in { 0, -3, 2, 40, 1e9 } do
			if has(name, "hasItems", "acceptsItems") then
				local wanted = filtered(block.itemFilter, ITEMS)
				ask("prop", { what = { item = pick(if #wanted > 0 then wanted else ITEMS) }, value = amount })
			end
			if block.hasLiquids then
				local wanted = filtered(block.liquidFilter, LIQUIDS)
				ask("prop", { what = { liquid = pick(if #wanted > 0 then wanted else LIQUIDS) }, value = amount + 0.5 })
			end
			if block.hasPower and amount ~= 40 then
				ask("prop", { what = "totalPower", value = amount * 100 })
			end
		end
		ask("prop", { what = "health", value = 1e9 })
		ask("prop", { what = "health", value = pick({ 0, -5 }) })
		ask("prop", { what = "team", value = pick({ 0, 2, 99, 300 }) })
		ask("prop", { what = pick(words("x rotation armor shield speed flag")), value = 3 })
		ask("control", { what = "enabled", p1 = pick({ 0, 0.5, -1 }) })
		ask("control", { what = "shoot", p1 = 20, p2 = 9, p3 = 1 })
		ask("control", { what = "shootp", p1 = NULL, p2 = 1 })
		ask("control", { what = "color", p1 = 1e6 })
		ask("control", { what = "config", p1 = pick(ANY) })
		ask("control", { what = "config", p1 = pick(ANY) })
		for i = #asks, 2, -1 do
			local j = math.random(i)
			asks[i], asks[j] = asks[j], asks[i]
		end
		for i = 1, #asks, 4 do
			table.insert(CASES, { kind = "asked", block = name, with = table.move(asks, i, i + 3, 1, {}) })
		end
	end
	for _, unit in names("unit") do
		if not blocks[unit] and not string.find(unit, "missile") and not string.find(unit, "^turret%-") then
			table.insert(CASES, { kind = "carried", block = "payload-source", with = { unit = unit } })
		end
	end
	math.randomseed(2)
	for i = #CASES, 2, -1 do
		local j = math.random(i)
		CASES[i], CASES[j] = CASES[j], CASES[i]
	end
end

-- A power node's reach and a bridge's, in tiles.
local LINKED: { [string]: { reach: number, straight: boolean, many: number? } } = {
	["bridge-conveyor"] = { reach = 3, straight = true },
	["phase-conveyor"] = { reach = 11, straight = true },
	["bridge-conduit"] = { reach = 3, straight = true },
	["phase-conduit"] = { reach = 11, straight = true },
	["mass-driver"] = { reach = 50, straight = false },
	["payload-mass-driver"] = { reach = 80, straight = false },
	["large-payload-mass-driver"] = { reach = 120, straight = false },
	["power-node"] = { reach = 6, straight = false, many = 4 },
	["power-node-large"] = { reach = 14, straight = false, many = 5 },
	["surge-tower"] = { reach = 40, straight = false, many = 2 },
	["beam-link"] = { reach = 200, straight = false, many = 1 },
	["power-source"] = { reach = 6, straight = false, many = 2 },
}

-- Rules that change what blocks do.
local RULES: { [string]: { any } } = {
	reactorExplosions = { false },
	fire = { false },
	blockHealthMultiplier = { 0.5, 3 },
	blockDamageMultiplier = { 2 },
	solarMultiplier = { 0.3, 2 },
	unitCostMultiplier = { 2 },
	deconstructRefundMultiplier = { 1, 0 },
	coreIncinerates = { false },
	allowCoreUnloaders = { false },
	unitPayloadUpdate = { true },
	unitPayloadsExplode = { true },
	instantBuild = { true },
	ghostBlocks = { false },
	disableUnitCap = { true },
	unitCap = { 3 },
	unitCapVariable = { false },
	derelictRepair = { false },
	damageExplosions = { false },
	lighting = { true },
	infiniteResources = { true },
	attackMode = { true },
	fog = { true },
	coreCapture = { true },
	coreBuildAndConfig = { true },
	onlyDepositCore = { true },
	polygonCoreProtection = { true },
	unitWhitelist = { true },
	borderDarkness = { false },
	coreDestroyClear = { true },
	allowEnvironmentDeconstruct = { true },
	planet = { { planet = "erekir" }, { planet = "serpulo" } },
	unitFactoryActivationDelay = { 120 },
	bannedUnits = {
		words("mono flare dagger stell elude merui poly mega atrax pulsar mace"),
		words("nova horizon crawler zenith quasar locus avert cleroi oct quad"),
	},
	bannedBlocks = {
		words("battery conveyor duo mender beam-node build-tower tank-assembler thorium-reactor mechanical-drill"),
	},
	blockLimits = { { ["power-node"] = 3, ["beam-node"] = 2, duo = 1, container = 1, ["unit-cargo-loader"] = 1 } },
	buildCostMultiplier = { 0.5, 2 },
	unitMineSpeedMultiplier = { 3 },
	logicUnitControl = { false },
	logicUnitBuild = { false },
	logicUnitDeconstruct = { true },
	disableWorldProcessors = { true },
	itemDepositCooldown = { 0, 2 },
	placeRangeCheck = { true },
	-- in space, under water, on land without spores and oxygen, and in what every one of them is
	env = { 2, 4, 1, 255 },
	editor = { true },
	pvp = { true },
	unitDamageMultiplier = { 0.4, 2 },
	unitHealthMultiplier = { 0.5, 3 },
	dragMultiplier = { 0.3 },
	possessionAllowed = { false },
	allowLogicData = { true },
	weather = {
		{ { weather = "rain", always = true } },
		{ { weather = "sandstorm", always = true } },
		{ { weather = "sporestorm", always = true } },
		{ { weather = "suspend-particles", always = true } },
	},
}

local function commandable(block: any): boolean
	return block.commandable == true
end
local function holdsItems(block: any): boolean
	return block.hasItems == true
end
local function possessed(block: any): boolean
	return block.group["$enum"] == "turrets" or block.name == "router"
end
local function enterable(block: any): boolean
	return block.acceptsPayload == true or block.acceptsUnitPayloads == true
end
-- For each number that a player's hands draw, which blocks it is for (make).
local HANDY: { [number]: (any) -> boolean } = {
	[4] = holdsItems,
	[5] = holdsItems,
	[6] = holdsItems,
	[7] = holdsItems,
	[10] = commandable,
	[11] = enterable,
	[12] = possessed,
}

-- What every building answers.
local ASKED = words(
	"senses status() shouldConsume() getPowerProduction() progress() totalProgress() warmup() canPickup() isValid() "
		.. "productionValid() shouldAmbientSound() explosionItemCap() efficiencyScale() getCommandPosition()"
)

-- What only those of a class answer, by a name's start or end in it.
local ASKED_OF: { { any } } = {
	{ "Turret$", { "estimateDps()" }, { BuildTurret = true, RepairTurret = true } },
	{
		"Turret$",
		{ "isShooting()", "getAmmoFraction()", "hasAmmo()", "shouldActiveSound()", "activeSoundVolume()" },
		{ BuildTurret = true, RepairTurret = true, TractorBeamTurret = true, PointDefenseTurret = true },
	},
	{ "^HeatCrafter$", { "heatRequirement()", "sideHeat()" } },
	{ "^HeatConductor$", { "heatRequirement()", "sideHeat()", "heatFrac()" } },
	{ "^VariableReactor$", { "heatRequirement()", "sideHeat()" } },
	{ "^NuclearReactor$", { "heatFrac()" } },
	{ "^HeaterGenerator$", { "heatFrac()" } },
	{ "^HeatProducer$", { "heatFrac()" } },
	{ "^UnitFactory$", { "fraction()", "canSetCommand()" } },
	{ "^Reconstructor$", { "fraction()", "canSetCommand()" } },
	{ "^PayloadLoader$", { "fraction()" } },
	{ "^PayloadUnloader$", { "fraction()" } },
	{ "^Constructor$", { "fraction()" } },
	{ "^UnitAssembler$", { "ready()" } },
	{ "^SolidPump$", { "typeLiquid()" } },
	{ "^Fracker$", { "typeLiquid()" } },
	{ "^AttributeCrafter$", { "efficiencyMultiplier()" } },
	{ "^ForceProjector$", { "realRadius()" } },
	{ "^Accelerator$", { "canLaunch()" } },
}

-- By tick, and those of one tick as they came.
local function inOrder(actions: { Object })
	local place: { [Object]: number } = {}
	for i, action in actions do
		place[action] = i
	end
	table.sort(actions, function(a, b)
		return if a.tick == b.tick then place[a] < place[b] else a.tick < b.tick
	end)
end

local function make(themeName: string, seed: number, times: number): Object
	math.randomseed(seed * 7919 + #themeName)
	-- the seeds beside each other begin alike
	for _ = 1, 10 do
		local _ = math.random()
	end
	local theme = THEMES[themeName]
	local size = if theme.grid == 5
			or theme.payload
			or theme.assembles
		then 34
		elseif theme.lots then 40
		elseif theme.each then 116
		elseif themeName == "units" or themeName == "pads" then 36
		else 28
	local tiles: { Object }, list: { Object } = {}, {}
	local used: { [number]: Object } = {}
	local lots: { Object } = {}
	-- What happens to which, and what is to be built where nothing stands yet.
	local happens: { { record: Object, what: string, near: { Object }? } } = {}
	local enemies: { Object } = {}
	-- what is asked of which
	local asked: { Object } = {}
	-- the bridges that lead where they are to already
	local leads: { [Object]: boolean } = {}
	-- Now and then the blocks go up to the very edge of the map.
	local edge = if chance(0.3) then 0 else 1
	-- Whether there is less power than is wanted.
	local scarce = chance(0.4)

	local function origin(name: string, x: number, y: number): (number, number)
		-- the lowest tile a block covers, to the tile it is placed on
		local offset = (blocks[name].size - 1) // 2
		return x + offset, y + offset
	end
	local function free(name: string, x: number, y: number): boolean
		local s = blocks[name].size
		if x < edge or y < edge or x + s > size - edge or y + s > size - edge then
			return false
		end
		for dy = 0, s - 1 do
			for dx = 0, s - 1 do
				if used[(y + dy) * size + x + dx] then
					return false
				end
			end
		end
		return true
	end
	local function put(name: string, x: number, y: number, rotation: number?): Object?
		if not free(name, x, y) then
			return nil
		end
		local ox, oy = origin(name, x, y)
		local block = blocks[name]
		local record: Object = { block = name, x = ox, y = oy }
		if block.rotate then
			record.rotation = rotation or math.random(0, 3)
		end
		if chance(0.85) then
			record.config = config(name)
		end
		if block.hasPower and block.consPower and block.consPower.buffered then
			record.power = math.random(0, 10) / 10
		end
		if chance(0.08) then
			record.health = math.max(1, math.floor(block.health * math.random()))
		end
		for dy = 0, block.size - 1 do
			for dx = 0, block.size - 1 do
				used[(y + dy) * size + x + dx] = record
			end
		end
		table.insert(list, record)
		return record
	end
	local function floor(name: string, x: number, y: number, s: number, overlay: string?)
		table.insert(tiles, { x = x, y = y, x2 = x + s - 1, y2 = y + s - 1, floor = name, overlay = overlay })
	end

	-- What a block works on: the ground under it, or the wall before it.
	local function ground(name: string, x: number, y: number, rotation: number)
		local block = blocks[name]
		local s = block.size
		local class = string.match(block["$extends"] or block["$class"], "([%w_]+)$") :: string
		if class == "Drill" or class == "BurstDrill" then
			floor(pick({ "stone", "sand-floor", "basalt" }), x, y, s, if chance(0.9) then pick(ORES) else nil)
			if chance(0.5) then
				floor("stone", x, y, 1, pick(ORES))
			end
		elseif class == "Pump" then
			floor(
				pick({ "deep-water", "sand-water", "tar", "molten-slag", "pooled-cryofluid", "arkycite-floor" }),
				x,
				y,
				s
			)
		elseif class == "ThermalGenerator" or class == "AttributeCrafter" then
			if name == "turbine-condenser" or name == "vent-condenser" then
				floor(pick(VENTS), x, y, s)
			else
				floor(pick({ "hotrock", "magmarock", "basalt", "spore-moss", "grass" }), x, y, s)
				floor(pick(FLOORS), x, y, 1)
			end
		elseif class == "SolidPump" or class == "Fracker" then
			floor(pick({ "sand-floor", "shale", "ice", "stone", "tar" }), x, y, s)
		elseif class == "WallCrafter" or class == "BeamDrill" then
			for i = 0, s - 1 do
				local far = if class == "BeamDrill" then math.random(0, 2) else 0
				local wx = if rotation == 0 then x + s + far elseif rotation == 2 then x - 1 - far else x + i
				local wy = if rotation == 1 then y + s + far elseif rotation == 3 then y - 1 - far else y + i
				if wx >= 0 and wy >= 0 and wx < size and wy < size and not used[wy * size + wx] and chance(0.9) then
					used[wy * size + wx] = {}
					table.insert(tiles, {
						x = wx,
						y = wy,
						block = pick(WALLS),
						overlay = if class == "BeamDrill" and chance(0.9) then pick(WALL_ORES) else nil,
					})
				end
			end
		end
	end

	-- What stands around a block, and gives it what it takes: for what it is set to make, all of that.
	local function surround(name: string, x: number, y: number, set: any?)
		local block = blocks[name]
		local s = block.size
		local feeds: { Object } = {}
		local wanted = filtered(block.itemFilter, ITEMS)
		if PLANS[name] or name == "constructor" or name == "large-constructor" then
			wanted = PLAN_ITEMS
		end
		local needs = made(name, set)
		if needs then
			wanted = needs
		elseif #wanted > 4 and not PLANS[name] then
			wanted = { pick(wanted), pick(wanted), pick(wanted) }
		end
		for _, item in wanted do
			table.insert(feeds, { block = "item-source", config = { item = item } })
		end
		local liquids = filtered(block.liquidFilter, LIQUIDS)
		if name == "tank-assembler" or name == "ship-assembler" or name == "mech-assembler" then
			liquids = words("cyanogen hydrogen nitrogen")
		elseif #liquids > 2 then
			liquids = { pick(liquids) }
		end
		for _, liquid in liquids do
			table.insert(feeds, { block = "liquid-source", config = { liquid = liquid } })
		end
		if block.consPower then
			table.insert(
				feeds,
				{ block = if scarce then pick({ "solar-panel", "battery", "rtg" }) else "power-source" }
			)
		end
		if
			block.heatRequirement and block.heatRequirement > 0
			or string.find(name, "heat%-r")
			or name == "flux-reactor"
		then
			table.insert(feeds, { block = "heat-source" })
			table.insert(feeds, { block = "heat-source" })
		end
		-- the slots around it: x, y, and which way it is from there
		local slots = {}
		for i = 0, s - 1 do
			table.insert(slots, { x + s, y + i, 2 })
			table.insert(slots, { x + i, y + s, 3 })
			table.insert(slots, { x - 1, y + i, 0 })
			table.insert(slots, { x + i, y - 1, 1 })
		end
		for i = #slots, 2, -1 do
			local j = math.random(i)
			slots[i], slots[j] = slots[j], slots[i]
		end
		for _, slot in slots do
			local toward = slot[3]
			local rotation = if chance(0.35) then toward elseif chance(0.5) then (toward + 2) % 4 else math.random(0, 3)
			local feed = if #feeds > 0 and chance(theme.fed) then table.remove(feeds, math.random(#feeds)) else nil
			if feed then
				local what = if feed.block == "rtg" then "battery" else feed.block
				local record = put(what, slot[1], slot[2], toward)
				if record then
					record.config = feed.config or record.config
				else
					table.insert(feeds, feed)
				end
			elseif chance(0.8) then
				put(pick(theme.around), slot[1], slot[2], rotation)
			end
		end
	end

	-- A little of what it takes, as if it had been given it.
	local function stock(record: Object)
		local block = blocks[record.block]
		if block.hasItems and (block.itemCapacity or 0) > 0 then
			local class = string.match(block["$extends"] or block["$class"], "([%w_]+)$")
			local wanted = if class == "StorageBlock"
					or class == "CoreBlock"
					or class == "Router" and block.size > 1
				then ITEMS
				else {}
			if class == "PayloadDeconstructor" then
				wanted = PLAN_ITEMS
			end
			if
				class == "GenericCrafter"
				or class == "ConsumeGenerator"
				or class == "HeatCrafter"
				or class == "NuclearReactor"
			then
				wanted = filtered(block.itemFilter, ITEMS)
			end
			if #wanted > 0 and chance(0.6) then
				record.items = {}
				for _ = 1, math.random(3) do
					local most = if class == "PayloadDeconstructor" then block.itemCapacity else block.itemCapacity // 3
					record.items[pick(wanted)] = math.random(1, math.max(1, most))
				end
			end
		end
		if block.hasLiquids and chance(0.4) then
			local wanted = filtered(block.liquidFilter, LIQUIDS)
			if #wanted > 0 then
				record.liquids = { [pick(wanted)] = math.random(1, 10) / 10 * math.min(block.liquidCapacity, 100) }
			end
		end
	end

	if theme.core and (theme.built or theme.lots or theme.each or chance(0.9)) then
		local s = blocks[theme.core].size
		put(theme.core, size - s - 2, size - s - 2)
	end
	if theme.enemies then
		local core = put("core-shard", size - 5, 2)
		if core then
			core.team = "crux"
		end
	end
	local grid = theme.grid
	local WAYS = { { 1, 0 }, { 0, 1 }, { -1, 0 }, { 0, -1 } }
	if theme.line then
		-- Lines that wind about, each fed at its start, with something else in the way now and then.
		for _ = 1, 14 do
			local x, y, way = math.random(3, size - 4), math.random(3, size - 4), math.random(0, 3)
			local kind = pick(theme.line)
			local source = blocks[kind].hasLiquids and "liquid-source" or "item-source"
			local first = put(source, x - WAYS[way + 1][1], y - WAYS[way + 1][2])
			if first then
				first.config = config(source)
			end
			local long = math.random(4, 14)
			for i = 1, long do
				local last = i == long
				if last or i > 2 and chance(0.08) then
					local name = pick(theme.main)
					if last or blocks[name].size == 1 then
						local s = blocks[name].size
						-- a larger one with its middle before the line
						local bx = if way == 2 then x - s + 1 elseif way == 0 then x else x - (s - 1) // 2
						local by = if way == 3 then y - s + 1 elseif way == 1 then y else y - (s - 1) // 2
						local record = put(name, bx, by, way)
						if record then
							stock(record)
							if chance(0.6) then
								surround(name, bx, by)
							end
						end
					end
				elseif not put(kind, x, y, way) then
					break
				end
				if blocks[kind].consPower and chance(0.3) then
					put(if scarce then "battery" else "power-source", x + WAYS[way + 1][2], y + WAYS[way + 1][1])
				end
				if chance(0.2) then
					way = (way + pick({ 1, 3 })) % 4
				elseif chance(0.05) then
					kind = pick(theme.line)
				end
				x += WAYS[way + 1][1]
				y += WAYS[way + 1][2]
			end
		end
	elseif theme.payload then
		-- Payloads made at one end, through three or four things to the other, with room for what those need between.
		local s = blocks[theme.payload[1]].size
		local small = s == 3
		local y = 3
		while y + s < size - 2 do
			local fit = pick(theme.fitting :: any)
			local back = chance(0.4)
			local at = {}
			for x = 2, size - s - 2, s do
				table.insert(at, x)
			end
			if back then
				local other = {}
				for i = #at, 1, -1 do
					table.insert(other, at[i])
				end
				at = other
			end
			local way = if back then 2 else 0
			local ending = math.random(4, math.max(4, #at))
			for i, x in at do
				local record
				if i == 1 then
					if fit.makers and chance(0.4) then
						local name = pick(fit.makers)
						record = put(name, x, y, way)
						if record then
							record.config = config(name)
							surround(name, x, y, record.config)
						end
						continue
					elseif small then
						-- 5 wide, two tiles of which stand beside the line
						record = put("payload-source", if back then x - 1 else x - 1, y - 1, way)
					else
						record = put("payload-source", x, y, way)
					end
					if record then
						record.config = if fit.blocks then { block = pick(fit.blocks) } else { unit = pick(fit.units) }
					end
				elseif i == 2 and small then
					-- behind the source, whose last tile it would stand on
					record = put(theme.payload[1], if back then x - 1 else x + 1, y, way)
				elseif i <= ending then
					local name = pick(if i == ending then fit.ends else fit.through)
					record = put(
						name,
						if small then (if back then x - 1 else x + 1) else x,
						y,
						if chance(0.96) then way else math.random(0, 3)
					)
					if record then
						if name ~= "payload-mass-driver" and name ~= "large-payload-mass-driver" then
							record.config = config(name)
						end
						stock(record)
						surround(name, if small then (if back then x - 1 else x + 1) else x, y)
					end
				end
			end
			y += s + 2
		end
	elseif theme.assembles then
		local x, y = math.random(8, 10), math.random(12, 16)
		local name = pick(words("tank-assembler ship-assembler mech-assembler"))
		local plan = pick(blocks[name].plans)
		local advanced = plan ~= blocks[name].plans[1]
		put(name, x, y, 0)
		if advanced then
			put("basic-assembler-module", x, y + 5, 3)
		end
		for i, one in plan.requirements do
			local kind, what = string.match(one.item["$ref"], "^(%w+)/(.+)$")
			local source = if i == 1 then put("payload-source", x - 5, y, 0) else put("payload-source", x, y - 5, 1)
			if source then
				source.config = { [kind :: string] = what }
			end
		end
		surround(name, x, y)
		if chance(0.4) then
			-- what it makes stands on this, and goes away with it
			put("reinforced-payload-conveyor", x + blocks[name].size + blocks[name].areaSize // 2 - 1, y + 1, 0)
		end
		if advanced then
			surround("basic-assembler-module", x, y + 5)
		end
	elseif theme.cases then
		-- A stack conveyor works by three, a bridge and a mass driver by two, one tile apart: how long that is, and
		-- where each of them stands.
		local function leg(name: string): (number, { number })
			local s = blocks[name].size
			if name == "plastanium-conveyor" or name == "surge-conveyor" then
				return 3, { 0, 1, 2 }
			elseif
				LINKED[name] and LINKED[name].many == nil
				or name == "duct-bridge"
				or name == "reinforced-bridge-conduit"
			then
				return 2 * s + 1, { 0, s + 1 }
			end
			return s, { 0 }
		end
		local x, y, tall = 2, 2, 0
		for i = (seed - 1) * theme.each :: number + 1, seed * theme.each :: number do
			local case = CASES[(i - 1) % #CASES + 1]
			local name = case.block
			local s = blocks[name].size
			local other = if case.kind == "beside" then blocks[case.with] else nil
			local wide = if other
				then 2 * leg(name) + other.size + (if case.far == "acceptsPayload" then 9 else 5)
				elseif case.kind == "carried" then 5 + 3 + 3 + 4
				else s + 6 + (blocks[name].areaSize or 0)
			local high = math.max(s, if other then other.size else 0) + 5 + (blocks[name].areaSize or 0)
			if x + wide > size - 8 then
				x, y, tall = 2, y + tall, 0
			end
			if y + high > size - 2 then
				break
			end
			tall = math.max(tall, high)
			local payload = case.kind == "beside" and case.far == "acceptsPayload"
			local bx, by = x + (if payload then 6 else 2), y + 2 + (blocks[name].areaSize or 0) // 2
			x += wide
			if case.kind == "beside" then
				-- a source, the one that passes it on, the other, and the first once more
				local wanted = filtered(other.itemFilter, ITEMS)
				local source: string, what: any
				if case.far == "hasLiquids" then
					wanted = filtered(other.liquidFilter, LIQUIDS)
					source, what = "liquid-source", { liquid = pick(if #wanted > 0 then wanted else LIQUIDS) }
				elseif case.far == "acceptsPayload" then
					source, what = "payload-source", config("payload-source")
				else
					source, what = "item-source", { item = pick(if #wanted > 0 then wanted else ITEMS) }
				end
				local middle = by + (math.max(s, other.size) - 1) // 2
				local sy, oy = middle - (s - 1) // 2, middle - (other.size - 1) // 2
				local long, places = leg(name)
				local between = put(case.with, bx + long, oy, 0)
				for _, start in { bx, bx + long + other.size } do
					for n, dx in places do
						local one = put(name, start + dx, sy, 0)
						if one == nil then
							continue
						elseif LINKED[name] then
							one.config = if n == 1 then { point = { s + 1, 0 } } else nil
							leads[one] = true
							if blocks[name].consPower then
								put("power-source", start + dx, sy + s, 0)
							end
						elseif blocks[name].configurable and what.item and (one.config == nil or chance(0.5)) then
							one.config = what
						end
					end
				end
				local fed = if source == "payload-source"
					then put(source, bx - 5, middle - 2, 0)
					else put(source, bx - 1, sy + math.random(0, s - 1), 0)
				if fed then
					fed.config = what
				end
				if between then
					stock(between)
					surround(case.with, bx + s, oy, between.config)
				end
			elseif case.kind == "carried" then
				local source = put("payload-source", bx, by, 0)
				if source then
					source.config = case.with
				end
				local line = if chance(0.5)
					then { "payload-conveyor", "payload-router" }
					else { "reinforced-payload-conveyor", "reinforced-payload-router" }
				put(line[1], bx + 5, by + 1, 0)
				put(
					if chance(0.4)
						then line[2]
						else pick(words("deconstructor payload-void payload-loader payload-unloader")),
					bx + 8,
					by + 1,
					0
				)
				put("power-source", bx + 5, by, 0)
			else
				local record = put(name, bx, by, if blocks[name].areaSize then 0 else math.random(0, 3))
				if record then
					ground(name, bx, by, record.rotation or 0)
					if case.kind == "set" then
						record.config = case.with
					elseif case.kind == "asked" then
						stock(record)
						for _, one in case.with do
							local action = table.clone(one)
							action.x, action.y, action.ifThere = record.x, record.y, true
							if action.what == "shootp" and chance(0.7) then
								action.p1 = { build = { record.x, record.y } }
							end
							table.insert(asked, action)
						end
					else
						-- what is asked for is there whatever else is
						local given = put(
							if case.with.item then "item-source" else "liquid-source",
							bx - 1,
							by + math.random(0, s - 1)
						)
						if given then
							given.config = case.with
						end
						if string.find(classOf(blocks[name]), "Turret") then
							table.insert(enemies, {
								type = pick(words("dagger flare")),
								team = "crux",
								x = bx + math.random(-1, 1),
								y = by + s + 2,
							})
						end
					end
					surround(name, bx, by, record.config)
				end
			end
		end
	elseif theme.each then
		local x, y, tall = 2, 2, 0
		for i = (seed - 1) * theme.each + 1, seed * theme.each do
			local pair = PAIRS[(i - 1) % #PAIRS + 1]
			local name, what = pair[1], pair[2]
			local s = blocks[name].size
			-- an assembler works on the ground before it, and a beam drill on the wall
			local wide = s + 5 + (blocks[name].areaSize or 0)
			if x + wide > size - 8 then
				x, y, tall = 2, y + tall, 0
			end
			if y + wide > size - 2 then
				break
			end
			tall = math.max(tall, wide)
			local bx, by = x + 1, y + 1 + (blocks[name].areaSize or 0) // 2
			local rotation = if blocks[name].areaSize then 0 else math.random(0, 3)
			x += wide
			scarce = what == "half"
			ground(name, bx, by, rotation)
			local ox, oy = origin(name, bx, by)
			if what == "built" or what == "stopped" then
				local plan: Object = { block = name, x = ox, y = oy, config = config(name) }
				if blocks[name].rotate then
					plan.rotation = rotation
				end
				table.insert(happens, { record = plan, what = what })
				-- where it is to stand stays free
				local around = {}
				for dy = 0, s - 1 do
					for dx = 0, s - 1 do
						local at = (by + dy) * size + bx + dx
						if used[at] == nil then
							used[at] = around
						end
					end
				end
				surround(name, bx, by, plan.config)
			else
				local record = put(name, bx, by, rotation)
				if record then
					stock(record)
					local before = #list
					surround(name, bx, by, record.config)
					local near = table.move(list, before + 1, #list, 1, {})
					table.insert(happens, { record = record, what = what, near = near })
				end
			end
		end
	elseif theme.lots then
		for y = 2, size - 8, 7 do
			for x = 2, size - 8, 7 do
				local name = pick(theme.lots)
				local rotation = math.random(0, 3)
				-- an assembler works on the ground before it
				if not free(name, x, y) then
					continue
				end
				ground(name, x, y, rotation)
				if chance(theme.stands :: number) then
					local record: any = put(name, x, y, rotation)
					stock(record)
					surround(name, x, y, record.config)
				elseif chance(0.5) then
					surround(name, x, y)
				end
				table.insert(lots, { block = name, x = x, y = y, rotation = rotation })
			end
		end
	elseif grid then
		local flow = math.random(0, 3)
		for y = 2 * edge, size - grid - 2 * edge, grid do
			for x = 2 * edge, size - grid - 2 * edge, grid do
				local name = pick(theme.main)
				if chance(0.3) then
					-- a patch of small ones
					for dy = 0, grid - 1 do
						for dx = 0, grid - 1 do
							local small = pick(theme.around)
							local record = put(small, x + dx, y + dy)
							if record and small == "item-source" then
								record.config = { item = pick(PLAN_ITEMS) }
							end
						end
					end
				elseif blocks[name].size == grid then
					local record = put(name, x, y, if chance(0.5) then flow else math.random(0, 3))
					if record then
						stock(record)
					end
				end
			end
		end
	else
		local y = 2 * edge
		while y < size - 3 do
			local x = 2 * edge + math.random(0, 2)
			local tall = 1
			while x < size - 3 do
				local name = pick(theme.main)
				local s = blocks[name].size
				local rotation = math.random(0, 3)
				if free(name, x, y) then
					ground(name, x, y, rotation)
					local record: any = put(name, x, y, rotation)
					stock(record)
					surround(name, x, y, record.config)
				end
				tall = math.max(tall, s)
				x += s + math.random(1, 2)
			end
			y += tall + math.random(1, 2)
		end
	end

	-- Where the bridges, the nodes and the mass drivers lead.
	for _, record in list do
		local linked = LINKED[record.block]
		if linked == nil or leads[record] then
			continue
		end
		local targets = {}
		for _, other in list do
			local dx, dy = other.x - record.x, other.y - record.y
			local reaches = math.max(math.abs(dx), math.abs(dy)) <= linked.reach
			if other == record or not reaches then
				continue
			elseif linked.straight then
				if (dx == 0 or dy == 0) and other.block == record.block then
					table.insert(targets, { dx, dy })
				end
			elseif linked.many then
				if blocks[other.block].hasPower and (record.block ~= "beam-link" or other.block == "beam-link") then
					table.insert(targets, { dx, dy })
				end
			elseif other.block == record.block then
				table.insert(targets, { dx, dy })
			end
		end
		if #targets > 0 and chance(0.8) then
			if linked.many then
				local points = {}
				for _ = 1, math.random(linked.many) do
					table.insert(points, pick(targets))
				end
				record.config = { points = points }
			else
				record.config = { point = pick(targets) }
			end
		end
	end

	if chance(0.25) then
		-- What lies about between them, and other ground under some.
		for _ = 1, math.random(4, 40) do
			local x, y = math.random(0, size - 1), math.random(0, size - 1)
			if not used[y * size + x] then
				used[y * size + x] = {}
				table.insert(tiles, { x = x, y = y, block = pick(WALLS) })
			end
		end
		for _ = 1, math.random(5) do
			local x, y, s = math.random(0, size - 6), math.random(0, size - 6), math.random(2, 5)
			-- the first, so that what a block works on stays
			table.insert(tiles, 1, { x = x, y = y, x2 = x + s, y2 = y + s, floor = pick(FLOORS) })
		end
	end

	local ticks = (theme.ticks or 300) * times
	local scenario: Object = {
		about = `Made up: {themeName}, seed {seed}.`,
		map = { width = size, height = size, floor = pick({ "stone", "sand-floor", "basalt", "grass" }), tiles = tiles },
		rules = { waves = false, canGameOver = false, unitBuildSpeedMultiplier = if theme.ticks then 40 else 8 },
		seed = seed,
		blocks = list,
		ticks = ticks,
		sample = ticks // 30,
		metrics = { "builds", "unitList", "bulletList", "fires", "puddles", "plans", "refused", "lastId", "rand" },
	}
	if theme.step then
		scenario.step = theme.step
	elseif chance(0.2) then
		scenario.step = math.random(2, 4)
	elseif chance(0.25) then
		-- a server that is late now and then
		scenario.step = {}
		for i = 1, math.random(3, 9) do
			scenario.step[i] = if chance(0.6) then 1 else math.random(2, 4)
		end
	end
	if chance(0.2) then
		-- a server that has been up for hours, or for days, where a float can't tell one tick from the next
		scenario.clock = pick({ 1048576, 5000001, 16777066, 20000001, 33554300, 90000001 })
	end
	if themeName == "logic" then
		scenario.rules.allowEditWorldProcessors = true
	end
	if theme.sector or themeName == "cores" and chance(0.4) then
		scenario.sector = theme.sector or { planet = "serpulo", id = 100 }
		-- what other sectors send
		local rates = {}
		for _ = 1, math.random(2, 5) do
			rates[pick(ITEMS)] = math.random(3, 60)
		end
		scenario.sector = table.clone(scenario.sector)
		scenario.sector.info = { importRateCache = { rates = rates } }
	end
	if theme.built or theme.lots or theme.each then
		scenario.cores = { { team = "sharded", items = {} } }
		for _, item in ITEMS do
			scenario.cores[1].items[item] = if theme.each or theme.lots and chance(0.95)
				then 4000
				elseif chance(0.8) then math.random(200, 4000)
				else math.random(0, 40)
		end
		scenario.rules.buildSpeedMultiplier = if theme.lots or theme.each then theme.speed or 20 else pick({ 1, 3, 10 })
	end
	for rule, values in RULES do
		if chance(0.12) then
			scenario.rules[rule] = pick(values)
		end
	end
	if chance(0.08) then
		-- what is outside of this is switched off, or only out of reach
		scenario.rules.limitMapArea = true
		scenario.rules.limitX, scenario.rules.limitY = math.random(0, 9), math.random(0, 9)
		scenario.rules.limitWidth, scenario.rules.limitHeight = math.random(9, size - 9), math.random(9, size - 9)
		scenario.rules.disableOutsideArea = chance(0.7)
	end
	if theme.lots or theme.each then
		-- where the blocks of every planet can be built
		scenario.rules.planet = { planet = "sun" }
	end
	if chance(0.15) then
		scenario.rules.teams = {
			[pick({ "sharded", "sharded", "crux" })] = { [pick({ "cheat", "infiniteResources", "fillItems" })] = true },
		}
	elseif chance(0.15) then
		scenario.rules.teams = {
			sharded = {
				[pick(
					words(
						"unitBuildSpeedMultiplier unitCostMultiplier unitHealthMultiplier unitDamageMultiplier blockHealthMultiplier blockDamageMultiplier buildSpeedMultiplier"
					)
				)] = pick({ 0.5, 2, 3 }),
				unitFactoryActivationDelay = if chance(0.4) then math.random(1, 200) else nil,
			},
		}
	end

	-- What happens as they work.
	local actions: { Object } = {}
	scenario.actions = actions
	if #list == 0 then
		error(`{themeName} {seed} is empty`)
	end
	for _, record in list do
		if string.find(record.block, "processor") then
			-- linked to what is near, one after the other
			for _ = 1, 12 do
				local other = pick(list)
				if math.abs(other.x - record.x) + math.abs(other.y - record.y) < 16 and other ~= record then
					table.insert(actions, {
						tick = math.random(1, 3),
						["do"] = "config",
						x = record.x,
						y = record.y,
						config = { pos = { other.x, other.y } },
						ifThere = true,
					})
				end
			end
		end
	end
	local gone: { [Object]: boolean } = {}
	local function act(kind: string, record: Object, more: Object)
		local action: Object =
			{ tick = math.random(5, ticks - 5), ["do"] = kind, x = record.x, y = record.y, ifThere = true }
		for key, v in more do
			action[key] = v
		end
		action.tick = math.min(action.tick, ticks - 1)
		table.insert(actions, action)
	end
	if theme.each then
		-- what would keep a block from being built
		for _, rule in words("limitMapArea env editor bannedBlocks blockLimits unitCap unitWhitelist") do
			scenario.rules[rule] = nil
		end
	end
	for _, action in asked do
		action.tick = math.random(20, ticks - 30)
		table.insert(actions, action)
	end
	local workers: { Object } = {}
	local sooner: { [any]: number } = {}
	if theme.twice then
		local all = {}
		for _, one in happens do
			local record, what = one.record, one.what
			local site = what == "built" or what == "stopped"
			local stays = site or what == "half" or table.find(STAYS, what) ~= nil
			local block = blocks[record.block]
			local at = math.random(60, ticks // 2)
			local more = {}
			for _ = 1, math.random(2) do
				local other = STAYS[math.random(if site then ANYWHERE else #STAYS)]
				if
					(other ~= "turn" or block.rotate) and (other ~= "set" and other ~= "clear" or block.configurable)
				then
					local extra: any = { record = record, what = other, near = one.near }
					table.insert(more, extra)
					-- what is gone has to be the last
					sooner[extra] = math.max(at + math.random(if stays then -40 else -90, if stays then 90 else -1), 5)
				end
			end
			sooner[one] = at
			table.move(more, 1, #more, #all + 1, all)
			table.insert(all, one)
		end
		happens = all
	end
	for _, one in happens do
		local record, what = one.record, one.what
		local block = blocks[record.block]
		local at = sooner[one] or math.random(60, ticks // 2)
		if what == "off" then
			act("control", record, { tick = at, what = "enabled", p1 = 0 })
			act("control", record, { tick = at + math.random(30, 120), what = "enabled", p1 = 1 })
		elseif what == "hurt" then
			act("damage", record, { tick = at, amount = math.ceil(block.health * 0.7) })
		elseif what == "health" then
			act("prop", record, { tick = at, what = "health", value = math.ceil(block.health * 0.1) })
		elseif what == "kill" then
			act("kill", record, { tick = at })
		elseif what == "slow" or what == "fast" then
			local scale = if what == "slow" then 0.4 else 2.5
			act("build", record, { tick = at, set = { timeScale = scale, timeScaleDuration = 80 } })
		elseif what == "replaced" or what == "again" then
			local same = replaces(block)
			local name = if what == "replaced" and #same > 0 then pick(same) else record.block
			if what == "again" then
				act("remove", record, { tick = at })
			end
			act("place", record, {
				tick = at + if what == "again" then math.random(0, 40) else 0,
				ifThere = what ~= "again",
				block = name,
				rotation = if blocks[name].rotate then math.random(0, 3) else nil,
				config = config(name),
			})
			gone[record] = true
		elseif what == "turn" then
			act("rotate", record, { tick = at, rotation = (record.rotation + math.random(3)) % 4 })
		elseif what == "set" or what == "clear" then
			act("config", record, { tick = at, config = if what == "set" then config(record.block) or NULL else NULL })
		elseif what == "cut" or what == "choked" then
			-- All that feeds it goes for a while, or all that it may give to.
			local back = at + math.random(20, 150)
			for _, other in one.near :: { Object } do
				if (string.find(other.block, "%-source$") ~= nil) == (what == "cut") and not gone[other] then
					act("remove", other, { tick = at })
					act("place", other, {
						tick = back + math.random(0, 9),
						block = other.block,
						rotation = other.rotation,
						config = other.config,
					})
					gone[other] = true
				end
			end
		elseif what == "team" then
			act("prop", record, { tick = at, what = "team", value = { team = "crux" } })
			if chance(0.7) then
				act("prop", record, { tick = at + 50, what = "team", value = { team = "sharded" } })
			end
		elseif what == "burn" then
			act("puddle", record, { tick = at, liquid = "oil", amount = 60 })
			act("fire", record, { tick = at + 2 })
		elseif what == "built" or what == "stopped" or what == "taken" or what == "left" then
			local plan = if what == "built" or what == "stopped"
				then record
				else { x = record.x, y = record.y, breaking = true }
			-- a block that is half done has none of its own fields
			gone[record] = true
			table.insert(workers, { plan = plan, stops = if what == "stopped" or what == "left" then at else nil })
		end
	end
	for _ = 1, math.random(5, 25) do
		local record = pick(list)
		-- a block that has been replaced has no use for the next thing
		if gone[record] then
			continue
		end
		local block = blocks[record.block]
		local what = math.random(15)
		if what == 11 then
			act("areaDamage", record, {
				radius = math.random(1, 6),
				amount = math.random(10, 400),
				team = if chance(0.7) then "crux" else nil,
			})
		elseif what == 12 then
			act("puddle", record, { liquid = pick(LIQUIDS), amount = math.random(5, 70) })
		elseif what == 13 then
			act("fire", record, {})
		elseif what == 1 then
			act("remove", record, {})
		elseif what == 2 then
			local again = if chance(0.25) then NULL else config(record.block)
			if again ~= nil and block.configurable then
				act("config", record, { config = again })
			end
		elseif what == 3 and block.rotate then
			act("rotate", record, { rotation = math.random(0, 3) })
		elseif what == 4 then
			act("damage", record, { amount = math.floor(block.health * (0.2 + math.random())) })
		elseif what == 5 then
			act("control", record, { what = "enabled", p1 = 0 })
			if chance(0.7) then
				act("control", record, { what = "enabled", p1 = 1 })
			end
		elseif what == 6 then
			act(
				"build",
				record,
				{ set = { timeScale = pick({ 0.5, 1.5, 2.5 }), timeScaleDuration = math.random(20, 90) } }
			)
		elseif what == 7 then
			-- another of the same size in its place
			gone[record] = true
			local same = {}
			for _, name in join(theme.main, theme.around, theme.line or {}) do
				if blocks[name].size == block.size then
					table.insert(same, name)
				end
			end
			local name = if #same > 0 then pick(same) else record.block
			act("place", record, {
				block = name,
				rotation = if blocks[name].rotate then math.random(0, 3) else nil,
				config = config(name),
			})
		elseif what == 14 then
			-- the one that it can be linked to, for the most part
			local other = pick(list)
			for _ = 1, 30 do
				if other ~= record and (other.block == record.block or blocks[record.block].consPower) then
					if math.abs(other.x - record.x) < 8 and math.abs(other.y - record.y) < 8 then
						break
					end
				end
				other = pick(list)
			end
			act("tap", record, { on = { build = { other.x, other.y } } })
		elseif what == 15 and not theme.each then
			-- (one that a builder is building again asks Java for the player at the screen)
			local door = record
			for _ = 1, 30 do
				if string.find(door.block, "^door") then
					act("tap", door, {})
					break
				end
				door = pick(list)
			end
		elseif what == 8 then
			act("kill", record, {})
		elseif what == 9 then
			act("prop", record, { what = "team", value = { team = pick({ "crux", "derelict", "sharded" }) } })
		elseif what == 10 then
			act("prop", record, { what = "health", value = math.floor(block.health * math.random()) })
		end
	end
	-- What comes to only a few kinds.
	for _, record in list do
		if gone[record] then
			continue
		elseif record.block == "landing-pad" and scenario.sector and chance(0.7) then
			-- a player can choose only what is unlocked
			local coming = {}
			for name in scenario.sector.info.importRateCache.rates do
				table.insert(coming, name)
			end
			table.sort(coming)
			act("build", record, { set = { config = { item = pick(coming) } } })
		elseif record.block == "impact-reactor" and chance(0.6) then
			act("build", record, { set = { warmup = 0.9995 } })
		elseif record.block == "force-projector" and chance(0.3) then
			act("prop", record, { what = "shield", value = math.random(0, 900) })
		elseif string.find(record.block, "^core") and chance(0.12) then
			-- enough to have it change hands, where the rules say that it does
			act("areaDamage", record, { radius = 3, amount = 40000, team = "crux" })
			scenario.rules.coreCapture = if chance(0.7) then true else nil
		elseif record.block == "target-dummy" and chance(0.3) then
			act("prop", record, { what = "team", value = { team = "derelict" } })
		elseif commandable(blocks[record.block]) and chance(0.05) then
			scenario.rules.unitFactoryActivationDelay = 150
		end
	end
	if chance(0.1) and not theme.carries then
		-- all at once: drones, those of a dummy, and who carries something
		table.insert(actions, { tick = math.random(20, ticks - 10), ["do"] = "killUnits", team = "sharded" })
	end
	if theme.watched then
		local kinds = words("micro-processor micro-processor logic-processor hyper-processor")
		for _ = 1, math.random(2, 6) do
			local name = pick(kinds)
			local record: Object? = nil
			for _ = 1, 40 do
				record = record or put(name, math.random(1, size - 4), math.random(1, size - 4))
			end
			if record == nil then
				continue
			end
			local code = {}
			if chance(0.6) then
				-- one after another
				table.insert(code, "getlink l i\nop add i i 1\nop mod i i @links")
			else
				table.insert(code, `getlink l {math.random(0, 5)}`)
			end
			for _ = 1, math.random(1, 3) do
				table.insert(code, pick(WATCHES))
			end
			local pause = pick(PAUSES)
			if pause ~= "" then
				table.insert(code, pause)
			end
			record.config = { code = table.concat(code, "\n") }
			record.power = nil
			record.health = nil
			if name == "hyper-processor" then
				record.liquids = { cryofluid = 60 }
			end
			local near = {}
			for _, other in list do
				if other ~= record and math.max(math.abs(other.x - record.x), math.abs(other.y - record.y)) <= 8 then
					table.insert(near, other)
				end
			end
			for i = 1, math.min(#near, math.random(1, 16)) do
				local other = table.remove(near, math.random(#near)) :: Object
				table.insert(actions, {
					tick = i // 4 + (if chance(0.8) then 1 else math.random(1, ticks - 10)),
					["do"] = "config",
					x = record.x,
					y = record.y,
					config = { pos = { other.x, other.y } },
					ifThere = true,
				})
			end
		end
	end
	if theme.ruled then
		-- What world processors, objectives and the owner of a place change.
		local rulesThere = {}
		for rule in RULES do
			if not table.find({ "planet", "weather", "editor", "env" }, rule) then
				table.insert(rulesThere, rule)
			end
		end
		table.sort(rulesThere)
		for _ = 1, math.random(5, 14) do
			local rules: Object = {}
			if chance(0.3) then
				local own: Object = {}
				local rule = pick(
					words(
						"cheat infiniteResources unitBuildSpeedMultiplier unitCostMultiplier unitHealthMultiplier unitDamageMultiplier blockHealthMultiplier blockDamageMultiplier buildSpeedMultiplier unitMineSpeedMultiplier unitFactoryActivationDelay"
					)
				)
				if rule == "cheat" or rule == "infiniteResources" then
					own[rule] = chance(0.6)
				elseif rule == "unitFactoryActivationDelay" then
					own[rule] = math.random(0, ticks)
				else
					own[rule] = pick({ 0.01, 0.5, 1, 2, 3 })
				end
				rules.teams = { [pick({ "sharded", "sharded", "sharded", "crux" })] = own }
			else
				local rule = pick(rulesThere)
				local value = pick(RULES[rule])
				if type(value) == "boolean" then
					value = chance(0.5)
				elseif rule == "unitFactoryActivationDelay" then
					value = math.random(0, ticks)
				end
				rules[rule] = value
			end
			table.insert(actions, { tick = math.random(5, ticks - 5), ["do"] = "rules", rules = rules })
		end
		if chance(0.4) then
			for _ = 1, math.random(3) do
				local x, y = math.random(0, size // 3), math.random(0, size // 3)
				local w, h = math.random(size // 3, size - x), math.random(size // 3, size - y)
				table.insert(actions, {
					tick = math.random(5, ticks - 5),
					["do"] = "call",
					name = "setMapArea",
					args = if chance(0.2) then { 0, 0, size, size } else { x, y, w, h },
				})
			end
		end
	end
	-- A save loaded this way is no longer a campaign's.
	local reload = if chance(0.35) and scenario.sector == nil then math.random(60, ticks - 60) else nil
	if reload then
		table.insert(actions, { tick = reload, ["do"] = "reload" })
		if chance(0.3) and reload < ticks - 10 then
			table.insert(actions, { tick = math.random(reload + 1, ticks - 5), ["do"] = "reload" })
		end
	end
	inOrder(actions)

	local units = {}
	for _, team in { { theme.units, "sharded" }, { theme.enemies, "crux" } } :: { any } do
		for _ = 1, if team[1] then math.random(3, 9) else 0 do
			table.insert(units, {
				type = pick(team[1]),
				team = team[2],
				x = math.random(2, size - 3),
				y = math.random(2, size - 3),
				rotation = math.random(0, 3) * 90,
				ai = if team[2] == "crux" and chance(0.5) then "GroundAI" else nil,
				health = if chance(0.4) then math.random(10, 90) else nil,
			})
		end
	end
	table.move(enemies, 1, #enemies, #units + 1, units)
	for i, worker in workers do
		table.insert(units, {
			type = pick(words("poly mega poly")),
			team = "sharded",
			x = worker.plan.x,
			y = worker.plan.y + 3,
			plans = { worker.plan },
		})
		if worker.stops and (reload == nil or worker.stops < reload) then
			-- which leaves it half done
			table.insert(actions, { tick = worker.stops, ["do"] = "killUnit", unit = i - 1 })
		end
	end
	inOrder(actions)
	for _, unit in units do
		if theme.lots and unit.team == "sharded" then
			unit.plans = {}
			for _ = 1, math.random(3, 8) do
				local lot = pick(lots)
				local name = if chance(0.85) then lot.block else pick(theme.lots)
				local middle = (blocks[name].size - 1) // 2
				table.insert(unit.plans, {
					block = name,
					-- now and then not quite where it belongs
					x = lot.x + middle + if chance(0.1) then math.random(-1, 1) else 0,
					y = lot.y + middle + if chance(0.1) then math.random(-1, 1) else 0,
					rotation = if not blocks[name].rotate
						then nil
						elseif chance(0.9) then lot.rotation
						else math.random(0, 3),
					config = config(name),
				})
			end
			if chance(0.5) then
				local lot = pick(lots)
				table.insert(unit.plans, { x = lot.x, y = lot.y, breaking = true })
			end
		elseif theme.built and unit.team == "sharded" then
			-- over what stands there, or beside it, or away with it
			unit.plans = {}
			for _, record in list do
				if string.find(record.block, "^core") and chance(0.4) then
					table.insert(unit.plans, {
						block = pick(words("core-foundation core-nucleus core-bastion core-citadel core-acropolis")),
						x = record.x,
						y = record.y,
					})
				end
			end
			for _ = 1, math.random(4, 9) do
				local record = pick(list)
				if chance(0.3) then
					table.insert(unit.plans, { x = record.x, y = record.y, breaking = true })
				else
					local old = blocks[record.block]
					local same = replaces(old)
					for _, name in theme.built do
						if blocks[name].size == old.size then
							table.insert(same, name)
						end
					end
					local name = if chance(0.7) and #same > 0
						then pick(same)
						elseif chance(0.3) then pick(BUILDABLE)
						else pick(theme.built)
					table.insert(unit.plans, {
						block = name,
						x = record.x,
						y = record.y,
						rotation = if blocks[name].rotate then math.random(0, 3) else nil,
						config = config(name),
					})
				end
			end
		end
	end
	-- A player, who flies about in one of the units and does by hand what players do.
	if theme.carries or chance(0.5) then
		-- a unit that was loaded is another one, and so is a player's
		local last = if reload then reload - 1 else ticks - 5
		local hands = #units
		table.insert(units, {
			type = if theme.carries then "oct" else pick({ "mega", "quad", "oct", "poly", "oct" }),
			team = "sharded",
			x = math.random(2, size - 3),
			y = math.random(2, size - 3),
		})
		table.insert(actions, { tick = 1, ["do"] = "player" })
		local tick = 2
		local function call(name: string, args: { any }, at: Object?)
			table.insert(actions, {
				tick = tick,
				["do"] = "call",
				name = name,
				args = args,
				x = at and at.x,
				y = at and at.y,
				ifThere = if at then true else nil,
			})
		end
		local me = { player = 0 }
		call("unitControl", { me, { placed = hands } })
		for _, record in list do
			if commandable(blocks[record.block]) and chance(0.5) then
				local one = pick(list)
				call("commandBuilding", {
					me,
					{ positions = { { record.x, record.y } } },
					-- where units are to go once they are made, or what they are to go into
					{ vec = { one.x, one.y } },
				})
			end
		end
		local carries = false
		while true do
			tick += math.random(3, math.max(4, ticks // 40))
			if tick > last then
				break
			end
			local what = if theme.carries and chance(0.75) then 1 else math.random(13)
			local record = pick(list)
			if theme.carries and what <= 3 then
				-- one that this can lift, for the most part
				for _ = 1, 20 do
					if blocks[record.block].size <= 3 and table.find(theme.lots :: any, record.block) then
						break
					end
					record = pick(list)
				end
			end
			-- what this is for, if any is there
			for _ = 1, 40 do
				local fits = HANDY[what]
				if not fits or fits(blocks[record.block]) then
					break
				end
				record = pick(list)
			end
			local block = blocks[record.block]
			local here = { build = { record.x, record.y } }
			-- in reach of it, which a player is once their next update has been
			table.insert(actions, {
				tick = tick - 2,
				["do"] = "unit",
				snap = true,
				unit = hands,
				set = { x = record.x * 8, y = record.y * 8 },
			})
			if what <= 2 or what == 3 and carries then
				if carries then
					local there = if #lots > 0 and chance(0.7)
						then pick(lots)
						elseif chance(0.5) then record
						else { x = math.random(2, size - 3), y = record.y }
					if chance(0.5) then
						table.insert(
							actions,
							{ tick = tick, ["do"] = "remove", x = there.x, y = there.y, ifThere = true }
						)
					end
					if chance(0.8) then
						table.insert(actions, {
							tick = tick - 2,
							["do"] = "unit",
							snap = true,
							unit = hands,
							set = { x = there.x * 8, y = there.y * 8 },
						})
					end
					call("requestDropPayload", { me, there.x * 8, there.y * 8 })
				else
					call("requestBuildPayload", { me, here }, record)
				end
				carries = not carries
			elseif what <= 5 then
				local wanted = filtered(block.itemFilter, ITEMS)
				local item = pick(if #wanted > 0 and chance(0.8) then wanted else ITEMS)
				call("dropItem", { me, 0 })
				table.insert(actions, {
					tick = tick,
					["do"] = "unit",
					unit = hands,
					items = { [item] = math.random(1, 60) },
				})
				call("transferInventory", { me, here }, record)
			elseif what <= 7 then
				local held = if record.items then next(record.items) else nil
				local wanted = filtered(block.itemFilter, ITEMS)
				call(
					"requestItem",
					{ me, here, { item = held or pick(if #wanted > 0 then wanted else ITEMS) }, math.random(1, 40) },
					record
				)
			elseif what == 8 then
				call("rotateBlock", { me, here, chance(0.5) }, record)
			elseif what == 9 and block.configurable then
				call("tileConfig", { me, here, if chance(0.3) then NULL else config(record.block) or NULL }, record)
			elseif what == 10 then
				call("commandBuilding", {
					me,
					{ positions = { { record.x, record.y } } },
					{ vec = { math.random(size - 1), math.random(size - 1) } },
				})
			elseif what == 13 then
				-- a new unit from the core, then back
				call("unitClear", { me })
				call("unitControl", { me, { placed = hands } })
			elseif what == 11 and #units > 1 then
				call("unitEnteredPayload", { { placed = math.random(0, #units - 2) }, here }, record)
			elseif what == 12 then
				if chance(0.2) then
					call("buildingControlSelect", { me, here }, record)
				else
					call("unitControl", { me, { unitOf = { record.x, record.y } } }, record)
				end
				for _ = 1, 3 do
					table.insert(actions, {
						tick = math.min(tick + math.random(0, 20), last),
						["do"] = "aim",
						player = 0,
						x = math.random(size - 1),
						y = math.random(size - 1),
						shoot = chance(0.7),
					})
				end
				tick += math.random(20, 40)
				if tick > last then
					break
				end
				call("unitControl", { me, { placed = hands } })
			end
		end
		inOrder(actions)
	end
	if #units > 0 then
		scenario.units = units
	end

	-- What its getters and a processor's sensor say too, now and then: there is much of it.
	local asks = chance(0.35)
	if asks then
		scenario.sample = ticks // 10
	end
	local probe = {}
	for _, records in { list, actions } do
		for _, record in records do
			local block = blocks[record.block or ""]
			if block and probe[record.block] == nil then
				probe[record.block] = table.clone(fields[record.block] or {})
				if asks then
					table.move(ASKED, 1, #ASKED, #probe[record.block] + 1, probe[record.block])
					local class = string.match(block["$extends"] or block["$class"], "([%w_]+)$") :: string
					for _, of in ASKED_OF do
						if string.find(class, of[1]) and not (of[3] and of[3][class]) then
							table.move(of[2], 1, #of[2], #probe[record.block] + 1, probe[record.block])
						end
					end
					-- a processor's is compressed, which each does in its own way
					if string.find(record.block, "processor") == nil then
						table.insert(probe[record.block], "config()")
					end
				end
				if string.find(record.block, "processor") == nil then
					table.insert(probe[record.block], "saved")
				end
				if #probe[record.block] == 0 then
					probe[record.block] = nil
				end
			end
		end
	end
	for _, name in names("unit") do
		probe[name] = { "saved" }
	end
	scenario.probe = probe
	return scenario
end

--#endregion

if process.args[1] == "keep" and THEMES[process.args[2]] and tonumber(process.args[3]) then
	-- Small enough to commit: the numbers drawn and the entities made hold the ticks between the samples to Java's.
	local name, seed = process.args[2], tonumber(process.args[3]) :: number
	local scenario = make(name, seed, tonumber(process.args[4]) or 1)
	scenario.sample = scenario.ticks // 3
	scenario.metrics = { "builds", "unitList", "refused", "lastId", "rand" }
	scenario.probe = nil
	writing.write(`parity/scenarios/made-up-{name}-{seed}.json`, scenario)
	process.exit(0)
end
local themeName, first, count = process.args[1], tonumber(process.args[2]), tonumber(process.args[3])
if first == nil or count == nil or (themeName ~= "all" and THEMES[themeName] == nil) then
	print(
		"usage: lune run tools/parity/fuzz <theme|all> <first seed> <how many> [times], or keep <theme> <seed> [times]"
	)
	process.exit(2)
	error("unreachable")
end
fs.writeDir(OUT)
for name in THEMES do
	if themeName == "all" or name == themeName then
		for seed = first, first + count - 1 do
			writing.write(`{OUT}/{name}-{seed}.json`, make(name, seed, tonumber(process.args[4]) or 1))
		end
	end
end
