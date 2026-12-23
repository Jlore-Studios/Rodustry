--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/ui/dialogs/CustomRulesDialog.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: show(Rules, Prov) is showRules, and the overloads are told apart by type.

-- Asks for a game's rules.
--
-- The translation:
-- - Java's show(Rules, Prov) is showRules(rules, resetter), since Dialog's show takes a Scene.
-- - Most of Java's lambdas only set or read a field of the rules, or of a team's: set(field, scale?) and get(field,
--   scale?, most?), of accessors, make those.
-- - number(text, [integer,] cons, prov, [condition,] [min, max]) and numberi(text, cons, prov, [condition,] min, max)
--   tell Java's overloads apart by the arguments' types. So does check, which is Table's too: check(text, cons, prov,
--   condition?) is this class's.
local BannedContentDialog = require("../../editor/BannedContentDialog")
local BaseDialog = require("./BaseDialog")
local Block = require("../../world/Block")
local ButtonGroup = require("../../arc/scene/ui/ButtonGroup")
local Class = require("../../java/Class")
local Color = require("../../arc/graphics/Color")
local ContentType = require("../../ctype/ContentType")
local Core = require("../../arc/Core") :: any
local Icon = require("../../gen/Icon")
local Image = require("../../arc/scene/ui/Image")
local Integer = require("../../java/Integer")
local ItemStack = require("../../type/ItemStack")
local Items = require("../../content/Items")
local JavaString = require("../../java/JavaString")
local JsonIO = require("../../io/JsonIO")
local JsonReader = require("../../arc/util/serialization/JsonReader")
local LoadoutDialog = require("./LoadoutDialog")
local Log = require("../../arc/util/Log")
local MusicContainer = require("../../audio/MusicContainer")
local Num = require("../../java/Num")
local Pal = require("../../graphics/Pal")
local Planets = require("../../content/Planets")
local Rules = require("../../game/Rules")
local Scl = require("../../arc/scene/ui/layout/Scl")
local Seq = require("../../arc/struct/Seq")
local Strings = require("../../arc/util/Strings")
local Styles = require("../Styles")
local Table = require("../../arc/scene/ui/layout/Table")
local Team = require("../../game/Team")
local Tex = require("../../gen/Tex")
local Throwable = require("../../java/Throwable")
local Time = require("../../arc/util/Time")
local Vars = require("../../Vars") :: any
local Weather = require("../../type/Weather") :: any

local f32 = Num.f32
local toLowerCase = JavaString.toLowerCase
local WeatherEntry = Weather.WeatherEntry

-- Float.MAX_VALUE
local MAX_FLOAT = 3.4028234663852886e38

local CustomRulesDialog: any = setmetatable({}, BaseDialog)
CustomRulesDialog.__index = CustomRulesDialog
CustomRulesDialog.__newindex = (BaseDialog :: any).__newindex

export type CustomRulesDialog = any

local function always(): boolean
	return true
end

-- set and get of the header, for the fields of what owner gives.
local function accessors(owner: () -> any): (any, any)
	local function set(field: string, scale: number?): (any) -> ()
		return function(value: any)
			owner()[field] = if scale == nil then value else f32(value * scale)
		end
	end
	local function get(field: string, scale: number?, most: number?): () -> any
		return function(): any
			local value = owner()[field]
			if scale ~= nil then
				value = f32(value / scale)
			end
			return if most == nil then value else math.min(value, most)
		end
	end
	return set, get
end

-- The music a comma-separated list names, or nil if it isn't one.
local function parseMusic(str: string): any?
	local ok, result = pcall(function(): any
		local list = JsonReader.new():parse("[" .. str .. "]") :: any
		return Seq.mapArray(list:asStringArray(), MusicContainer.new)
	end)
	return if ok then result else nil
end

local function isMusic(text: string): boolean
	return parseMusic(text) ~= nil
end

-- Whether the text of this key in the bundle has what's searched for.
local function searched(self: any, key: string): boolean
	return string.find(toLowerCase(Core.bundle:get(key)), self.ruleSearch, 1, true) ~= nil
end

local function editMenu(self: any)
	local ui = Vars.ui
	local dialog: any = BaseDialog.new("@edit.menu")
	dialog:addCloseButton()
	dialog:setFillParent(false)

	dialog.cont:table(Tex.button, function(t: any)
		local style = Styles.cleart
		t:defaults():size(280, 64):pad(2)

		t:button("@copy.clipboard", Icon.copy, style, function()
			ui:showInfoFade("@copied")

			-- hack: don't write the spawns, they just waste space
			local rules = self.rules
			local spawns = rules.spawns
			rules.spawns = Seq.new()
			Core.app:setClipboardText(JsonIO.write(rules))
			rules.spawns = spawns
			dialog:hide()
		end)
			:marginLeft(12)
			:row()

		local clipboard = Core.app:getClipboardText()
		t:button("@load.clipboard", Icon.download, style, function()
			local ok, thrown = pcall(function()
				local rules = self.rules
				local newRules = JsonIO.read(Rules, Core.app:getClipboardText())
				-- objectives and spawns are considered to be map-specific; don't use them
				newRules.spawns = rules.spawns
				newRules.objectives = rules.objectives
				JsonIO.copy(newRules, rules)
				self:refresh()
			end)
			if not ok then
				Log.errThrowable(Throwable.of(thrown))
				ui:showErrorMessage("@rules.invaliddata")
			end
			dialog:hide()
		end)
			:disabled(clipboard == nil or string.sub(clipboard, 1, 1) ~= "{")
			:marginLeft(12)
			:row()

		t:button("@settings.reset", Icon.refresh, style, function()
			JsonIO.copy(self.resetter(), self.rules)
			self:refresh()
		end):marginLeft(12)
	end)

	dialog:show()
end

function CustomRulesDialog.construct(self: any, showRuleEditRule: boolean?)
	BaseDialog.construct(self, "@mode.custom")
	self.rules = nil
	self.main = nil
	self.resetter = nil
	self.bannedBlocks = BannedContentDialog.new("@bannedblocks", ContentType.block, Block.canBeBuilt)
	self.bannedUnits = BannedContentDialog.new("@bannedunits", ContentType.unit, function(u: any): boolean
		return not u:isHidden()
	end)
	self.current = nil
	self.currentName = ""
	self.ruleSearch = ""

	self.showRuleEditRule = showRuleEditRule == true

	self.loadoutDialog = LoadoutDialog.new()

	self:setFillParent(true)
	self:shown(function()
		self:setup()
	end)
	self:addCloseButton()

	-- for modding to easily add new rules
	self.additionalSetup = Seq.new()
	self.categories = Seq.new()
	self.categoryNames = Seq.new()

	self.buttons:button("@edit", Icon.pencil, function()
		editMenu(self)
	end)
end

function CustomRulesDialog.new(showRuleEditRule: boolean?): CustomRulesDialog
	local self = setmetatable({}, CustomRulesDialog)
	CustomRulesDialog.construct(self, showRuleEditRule)
	return self
end

function CustomRulesDialog.refresh(self: CustomRulesDialog)
	self:setup()
	self:requestKeyboard()
	self:requestScroll()
end

function CustomRulesDialog.showRules(self: CustomRulesDialog, rules: any, resetter: () -> any)
	self.rules = rules
	self.resetter = resetter
	self:show()
end

function CustomRulesDialog.setup(self: CustomRulesDialog)
	local cont = self.cont
	cont:clear()
	cont:tableCons(function(t: any)
		t:image(Icon.zoom):padRight(8)
		local field = t:field(self.ruleSearch, function(text: string)
			self.ruleSearch = toLowerCase((string.gsub(JavaString.trim(text), " +", " ")))
			self:setupMain()
		end)
			:growX()
			:pad(8)
			:get()
		field:setMessageText("@players.search")
		field:setCursorPosition(JavaString.length(self.ruleSearch))
		Core.scene:setKeyboardFocus(field)
	end)
		:fillX()
		:row()
	local paneCell = cont:paneCons(function(m: any)
		self.main = m
	end)

	self:setupMain()

	paneCell:scrollX(f32(self.main:getPrefWidth() + 40) > Core.graphics:getWidth())
end

-- A table of rules that number, check and the rest add to, under a title.
local function addToMain(self: any, category: any, title: string)
	if category:hasChildren() then
		local main = self.main
		main:add(title):color(Pal.accent):padTop(20):padRight(100):padBottom(-3):fillX():left():pad(5):row()
		main:image():color(Pal.accent):height(3):padRight(100):padBottom(20):fillX():left():pad(5):row()
		main:add(category):row()
	end
end

-- A small field for a number.
local function smallField(t: any, value: number, setter: (number) -> ()): any
	return t:field(Strings.autoFixed(value, 2), function(v: string)
		setter(Strings.parseFloat(v))
	end)
		:valid(Strings.canParsePositiveFloat)
		:size(90, 40)
		:pad(2)
end

local function weatherDialog(self: any)
	local dialog: any = BaseDialog.new("@rules.weather")
	local rebuild: () -> ()

	dialog.cont
		:paneCons(function(base: any)
			function rebuild()
				local rules = self.rules
				base:clearChildren()
				local cols = math.max(1, Num.toInt(f32(Core.graphics:getWidth() / Scl.scl(450))))
				local idx = 0

				rules.weather:removeAll(function(w: any): boolean
					return w.weather == nil
				end)

				for _, entry in rules.weather do
					base:top()
					-- main container
					base:table(Tex.pane, function(c: any)
						c:margin(0)

						-- icons to perform actions
						c:table(Tex.whiteui, function(t: any)
							t:setColor(Pal.gray)

							t:top():left()
							t:add(entry.weather.localizedName):left():padLeft(6)

							t:add():growX()

							local style = Styles.geni
							t:defaults():size(42)

							t:button(Icon.cancel, style, function()
								self.rules.weather:remove(entry)
								rebuild()
							end)
						end):growX()

						c:row()

						-- all the options
						c:tableCons(function(f: any)
							f:marginLeft(4)
							f:left():top()

							f:defaults():padRight(4):left()

							local function minutes(name: string)
								smallField(f, f32(entry[name] / Time.toMinutes), function(v: number)
									entry[name] = f32(v * Time.toMinutes)
								end):disabledBoolf(function(): boolean
									return entry.always
								end)
							end

							f:add("@rules.weather.duration")
							minutes("minDuration")
							f:add("@waves.to")
							minutes("maxDuration")
							f:add("@unit.minutes")

							f:row()

							f:add("@rules.weather.frequency")
							minutes("minFrequency")
							f:add("@waves.to")
							minutes("maxFrequency")
							f:add("@unit.minutes")

							f:row()

							f:check("@rules.weather.always", function(val: boolean)
								entry.always = val
							end)
								:checkedBoolf(function(): boolean
									return entry.always
								end)
								:padBottom(4)

							-- intensity can't currently be customized
						end)
							:grow()
							:left()
							:pad(6)
							:top()
					end)
						:width(410)
						:pad(3)
						:top()
						:left()
						:fillY()

					idx += 1
					if idx % cols == 0 then
						base:row()
					end
				end
			end

			rebuild()
		end)
		:grow()

	dialog:addCloseButton()

	dialog.buttons
		:button("@add", Icon.add, function()
			local add: any = BaseDialog.new("@add")
			add.cont:paneCons(function(t: any)
				t:background(Tex.button)
				local i = 0
				for _, weather in Vars.content:getBy(ContentType.weather) do
					if weather.hidden then
						continue
					end

					t:button(weather.localizedName, Styles.flatt, function()
						self.rules.weather:add(WeatherEntry.new(weather))
						rebuild()

						add:hide()
					end):size(140, 50)
					i += 1
					if i % 2 == 0 then
						t:row()
					end
				end
			end)
			add:addCloseButton()
			add:show()
		end)
		:width(170)

	dialog:show()
end

function CustomRulesDialog.setupMain(self: CustomRulesDialog)
	local main = self.main
	local set, get = accessors(function(): any
		return self.rules
	end)

	self.categories:clear()
	main:clear()
	main:left():defaults():fillX():left()
	main:row()
	main:marginRight(25)

	self:category("waves")
	self:check("@rules.waves", set("waves"), get("waves"))
	self:check("@rules.wavesending", set("waveSending"), get("waveSending"), get("waves"))
	self:check("@rules.wavetimer", set("waveTimer"), get("waveTimer"), get("waves"))
	self:check("@rules.waitForWaveToEnd", set("waitEnemies"), get("waitEnemies"), function(): boolean
		return self.rules.waves and self.rules.waveTimer
	end)
	self:check("@rules.randomwaveai", set("randomWaveAI"), get("randomWaveAI"), get("waves"))
	self:check("@rules.wavespawnatcores", set("wavesSpawnAtCores"), get("wavesSpawnAtCores"), get("waves"))
	self:check("@rules.airUseSpawns", set("airUseSpawns"), get("airUseSpawns"), get("waves"))
	self:numberi("@rules.wavelimit", set("winWave"), get("winWave"), get("waves"), 0, Integer.MAX_VALUE)
	self:number("@rules.wavespacing", false, set("waveSpacing", 60), get("waveSpacing", 60), function(): boolean
		return self.rules.waves and self.rules.waveTimer
	end, 1, MAX_FLOAT)
	self:number(
		"@rules.initialwavespacing",
		false,
		set("initialWaveSpacing", 60),
		get("initialWaveSpacing", 60),
		function(): boolean
			return self.rules.waves and self.rules.waveTimer
		end,
		0,
		MAX_FLOAT
	)
	self:number(
		"@rules.dropzoneradius",
		false,
		set("dropZoneRadius", Vars.tilesize),
		get("dropZoneRadius", Vars.tilesize),
		get("waves")
	)

	self:category("resourcesbuilding")
	self:check("@rules.alloweditworldprocessors", set("allowEditWorldProcessors"), get("allowEditWorldProcessors"))
	self:check("@rules.infiniteresources", set("infiniteResources"), get("infiniteResources"))
	self:check("@rules.corebuildandconfig", set("coreBuildAndConfig"), get("coreBuildAndConfig"))
	self:check("@rules.onlydepositcore", set("onlyDepositCore"), get("onlyDepositCore"))
	self:check("@rules.coreunloaders", set("allowCoreUnloaders"), get("allowCoreUnloaders"))
	self:check("@rules.derelictrepair", set("derelictRepair"), get("derelictRepair"))
	self:check("@rules.reactorexplosions", set("reactorExplosions"), get("reactorExplosions"))
	self:check("@rules.schematic", set("schematicsAllowed"), get("schematicsAllowed"))
	self:check("@rules.coreincinerates", set("coreIncinerates"), get("coreIncinerates"))
	self:check("@rules.cleanupdeadteams", set("cleanupDeadTeams"), get("cleanupDeadTeams"), get("pvp"))
	self:check("@rules.disableworldprocessors", set("disableWorldProcessors"), get("disableWorldProcessors"))
	self:number(
		"@rules.buildcostmultiplier",
		false,
		set("buildCostMultiplier"),
		get("buildCostMultiplier"),
		function(): boolean
			return not self.rules.infiniteResources
		end
	)
	self:number("@rules.buildspeedmultiplier", set("buildSpeedMultiplier"), get("buildSpeedMultiplier"), f32(0.001), 50)
	self:number(
		"@rules.deconstructrefundmultiplier",
		false,
		set("deconstructRefundMultiplier"),
		get("deconstructRefundMultiplier"),
		function(): boolean
			return not self.rules.infiniteResources
		end,
		0,
		1
	)
	self:number("@rules.blockhealthmultiplier", set("blockHealthMultiplier"), get("blockHealthMultiplier"))
	self:number("@rules.blockdamagemultiplier", set("blockDamageMultiplier"), get("blockDamageMultiplier"))

	if searched(self, "configure") then
		self.current
			:button("@configure", Icon.boxSmall, function()
				self.loadoutDialog:showStacks(999999, self.rules.loadout, function(_i: any): boolean
					return true
				end, function()
					self.rules.loadout:clear():add(ItemStack.new(Items.copper, 100))
				end, function() end, function() end)
			end)
			:left()
			:width(300)
			:row()
	end

	if searched(self, "bannedblocks") then
		self.current
			:button("@bannedblocks", Icon.cancelSmall, function()
				self.bannedBlocks:showSet(self.rules.bannedBlocks)
			end)
			:left()
			:width(300)
			:row()
	end
	self:check("@rules.hidebannedblocks", set("hideBannedBlocks"), get("hideBannedBlocks"))
	self:check("@bannedblocks.whitelist", set("blockWhitelist"), get("blockWhitelist"))

	self:category("unit")
	self:check("@rules.unitcapvariable", set("unitCapVariable"), get("unitCapVariable"))
	self:check("@rules.unitpayloadsexplode", set("unitPayloadsExplode"), get("unitPayloadsExplode"))
	self:numberi("@rules.unitcap", set("unitCap"), get("unitCap"), -999, 999)

	self:number(
		"@rules.unitfactoryactivation",
		set("unitFactoryActivationDelay", 60),
		get("unitFactoryActivationDelay", 60)
	)
	self:number("@rules.unitdamagemultiplier", set("unitDamageMultiplier"), get("unitDamageMultiplier"))
	self:number("@rules.unitcrashdamagemultiplier", set("unitCrashDamageMultiplier"), get("unitCrashDamageMultiplier"))
	self:number("@rules.unitminespeedmultiplier", set("unitMineSpeedMultiplier"), get("unitMineSpeedMultiplier"))
	self:number(
		"@rules.unitbuildspeedmultiplier",
		set("unitBuildSpeedMultiplier"),
		get("unitBuildSpeedMultiplier"),
		0,
		50
	)
	self:number("@rules.unitcostmultiplier", set("unitCostMultiplier"), get("unitCostMultiplier"))
	self:check("@rules.logicunitcontrol", set("logicUnitControl"), get("logicUnitControl"))
	self:check("@rules.logicunitbuild", set("logicUnitBuild"), get("logicUnitBuild"), get("logicUnitControl"))
	self:check(
		"@rules.logicunitdeconstruct",
		set("logicUnitDeconstruct"),
		get("logicUnitDeconstruct"),
		get("logicUnitControl")
	)

	if searched(self, "bannedunits") then
		self.current
			:button("@bannedunits", Icon.unitsSmall, function()
				self.bannedUnits:showSet(self.rules.bannedUnits)
			end)
			:left()
			:width(300)
			:row()
	end
	self:check("@bannedunits.whitelist", set("unitWhitelist"), get("unitWhitelist"))

	self:category("enemy")
	self:check("@rules.attack", set("attackMode"), get("attackMode"))
	self:check("@rules.corecapture", set("coreCapture"), get("coreCapture"))
	self:check("@rules.placerangecheck", set("placeRangeCheck"), get("placeRangeCheck"))
	self:check("@rules.polygoncoreprotection", set("polygonCoreProtection"), get("polygonCoreProtection"))
	self:number(
		"@rules.enemycorebuildradius",
		set("enemyCoreBuildRadius", Vars.tilesize),
		get("enemyCoreBuildRadius", Vars.tilesize, 200),
		function(): boolean
			return not self.rules.polygonCoreProtection
		end
	)

	self:category("environment")
	self:check("@rules.pauseDisabled", set("pauseDisabled"), get("pauseDisabled"))
	self:check("@rules.explosions", set("damageExplosions"), get("damageExplosions"))
	self:check("@rules.fire", set("fire"), get("fire"))
	self:check("@rules.fog", set("fog"), get("fog"))
	self:check("@rules.lighting", set("lighting"), get("lighting"))

	self:check("@rules.limitarea", set("limitMapArea"), get("limitMapArea"), function(): boolean
		return not Vars.state:isGame()
	end)
	self:numberi("x", set("limitX"), get("limitX"), function(): boolean
		return self.rules.limitMapArea and not Vars.state:isGame()
	end, 0, 10000)
	self:numberi("y", set("limitY"), get("limitY"), function(): boolean
		return self.rules.limitMapArea and not Vars.state:isGame()
	end, 0, 10000)
	self:numberi("w", set("limitWidth"), get("limitWidth"), function(): boolean
		return self.rules.limitMapArea and not Vars.state:isGame()
	end, 0, 10000)
	self:numberi("h", set("limitHeight"), get("limitHeight"), function(): boolean
		return self.rules.limitMapArea and not Vars.state:isGame()
	end, 0, 10000)

	self:number("@rules.solarmultiplier", set("solarMultiplier"), get("solarMultiplier"))

	if searched(self, "rules.weather") then
		self.current
			:button("@rules.weather", Icon.rainSmall, function()
				weatherDialog(self)
			end)
			:width(250)
			:left()
			:row()
	end

	self:category("light")
	if searched(self, "rules.ambientlight") then
		self.current
			:buttonCons(function(b: any)
				b:left()
				b:table(Tex.pane, function(t: any)
					local swatch: any = Image.new(Tex.whiteui)
					swatch:update(function()
						swatch:setColor(self.rules.ambientLight)
					end)
					t:stack({ Image.new(Tex.alphaBg), swatch }):grow()
				end)
					:margin(4)
					:size(50)
					:padRight(10)
				b:add("@rules.ambientlight")
			end, function()
				local light = self.rules.ambientLight
				Vars.ui.picker:showColor(light, function(c: any)
					light:set(c)
				end)
			end)
			:left()
			:width(250)
			:row()
	end
	self:check("@rules.lighting.unitlight", set("unitLight"), get("unitLight"))

	self:category("music")

	local function allowMusic(): boolean
		return not self.rules.disableMusic
	end

	self:check("@rules.alwaysplaymusic", set("alwaysPlayMusic"), get("alwaysPlayMusic"), allowMusic)
	self:check("@rules.nomusic", set("disableMusic"), get("disableMusic"))

	self:text("@rules.ambientmusic", function(s: string)
		self.rules.ambientMusic = if JavaString.trim(s) == "" then nil else parseMusic(s)
	end, function(): string
		return if self.rules.ambientMusic == nil then "" else self.rules.ambientMusic:toString(", ")
	end, isMusic, allowMusic)

	self:text("@rules.darkmusic", function(s: string)
		self.rules.darkMusic = if JavaString.trim(s) == "" then nil else parseMusic(s)
	end, function(): string
		return if self.rules.darkMusic == nil then "" else self.rules.darkMusic:toString(", ")
	end, isMusic, allowMusic)

	self:category("planet")
	if searched(self, "rules.title.planet") then
		self.current
			:table(Tex.button, function(t: any)
				t:margin(10)
				local group = ButtonGroup.new()
				local style = Styles.flatTogglet

				t:defaults():size(140, 50)

				for _, planet in
					Vars.content:planets():select(function(p: any): boolean
						return p.accessible and p.visible and p:isLandable()
					end)
				do
					t:button(planet.localizedName, style, function()
						planet:applyRules(self.rules, true)
					end)
						:group(group)
						:checkedBoolf(function(): boolean
							return self.rules.planet == planet
						end)

					if t:getChildren().size % 3 == 0 then
						t:row()
					end
				end

				t:button("@rules.anyenv", style, function()
					self.rules.attributes:clear()
					self.rules.env = Vars.defaultEnv
					self.rules.planet = Planets.sun
				end)
					:group(group)
					:checkedBoolf(function(): boolean
						return self.rules.planet == Planets.sun
					end)
			end)
			:left()
			:fillBool(false)
			:expandBool(false, false)
			:row()
	end

	self:category("teams")
	-- not sure where else to put this
	if self.showRuleEditRule then
		self:check("@rules.allowedit", set("allowEditRules"), get("allowEditRules"))
	end
	self:team("@rules.playerteam", set("defaultTeam"), get("defaultTeam"))
	self:team("@rules.enemyteam", set("waveTeam"), get("waveTeam"))

	for _, team in Team.baseTeams do
		local shown = false
		local wasCurrent = self.current

		local teamRules: any = Table.new() -- just button and collapser in one table
		teamRules
			:button(team:coloredName(), Icon.downOpen, Styles.togglet, function()
				shown = not shown
			end)
			:marginLeft(14)
			:width(260)
			:height(55)
			:update(function(t: any)
				t:getChildren():get(1):setDrawable(if shown then Icon.upOpen else Icon.downOpen)
				t:setChecked(shown)
			end)
			:left()
			:padBottom(2)
			:row()

		teamRules
			:collapserCons(function(c: any)
				c:left():defaults():fillX():left():pad(5)
				self.current = c
				local teams = self.rules.teams:get(team)
				local setTeam, getTeam = accessors(function(): any
					return teams
				end)

				self:number(
					"@rules.blockhealthmultiplier",
					setTeam("blockHealthMultiplier"),
					getTeam("blockHealthMultiplier")
				)
				self:number(
					"@rules.blockdamagemultiplier",
					setTeam("blockDamageMultiplier"),
					getTeam("blockDamageMultiplier")
				)

				self:check("@rules.rtsai", setTeam("rtsAi"), getTeam("rtsAi"), function(): boolean
					return team ~= self.rules.defaultTeam
				end)
				self:numberi(
					"@rules.rtsminsquadsize",
					setTeam("rtsMinSquad"),
					getTeam("rtsMinSquad"),
					getTeam("rtsAi"),
					0,
					100
				)
				self:numberi(
					"@rules.rtsmaxsquadsize",
					setTeam("rtsMaxSquad"),
					getTeam("rtsMaxSquad"),
					getTeam("rtsAi"),
					1,
					1000
				)
				self:number(
					"@rules.rtsminattackweight",
					setTeam("rtsMinWeight"),
					getTeam("rtsMinWeight"),
					getTeam("rtsAi")
				)

				-- disallow on Erekir (this is broken for mods I'm sure, but whatever)
				self:check("@rules.buildai", setTeam("buildAi"), getTeam("buildAi"), function(): boolean
					return team ~= self.rules.defaultTeam
						and self.rules.env ~= (Planets.erekir :: any).defaultEnv
						and not self.rules.pvp
				end)
				self:number(
					"@rules.buildaitier",
					false,
					setTeam("buildAiTier"),
					getTeam("buildAiTier"),
					function(): boolean
						return teams.buildAi
							and self.rules.env ~= (Planets.erekir :: any).defaultEnv
							and not self.rules.pvp
					end,
					0,
					1
				)

				self:check("@rules.protectcores", setTeam("protectCores"), getTeam("protectCores"))
				self:number(
					"@rules.extracorebuildradius",
					setTeam("extraCoreBuildRadius", Vars.tilesize),
					getTeam("extraCoreBuildRadius", Vars.tilesize, 200),
					function(): boolean
						return not self.rules.polygonCoreProtection and teams.protectCores
					end
				)
				self:check("@rules.checkplacement", setTeam("checkPlacement"), getTeam("checkPlacement"))

				self:check("@rules.infiniteresources", setTeam("infiniteResources"), getTeam("infiniteResources"))
				self:check("@rules.fillitems", setTeam("fillItems"), getTeam("fillItems"))
				self:number(
					"@rules.buildspeedmultiplier",
					setTeam("buildSpeedMultiplier"),
					getTeam("buildSpeedMultiplier"),
					f32(0.001),
					50
				)

				self:number(
					"@rules.unitfactoryactivation",
					setTeam("unitFactoryActivationDelay", 60),
					getTeam("unitFactoryActivationDelay", 60)
				)
				self:number(
					"@rules.unitdamagemultiplier",
					setTeam("unitDamageMultiplier"),
					getTeam("unitDamageMultiplier")
				)
				self:number(
					"@rules.unitcrashdamagemultiplier",
					setTeam("unitCrashDamageMultiplier"),
					getTeam("unitCrashDamageMultiplier")
				)
				self:number(
					"@rules.unitminespeedmultiplier",
					setTeam("unitMineSpeedMultiplier"),
					getTeam("unitMineSpeedMultiplier")
				)
				self:number(
					"@rules.unitbuildspeedmultiplier",
					setTeam("unitBuildSpeedMultiplier"),
					getTeam("unitBuildSpeedMultiplier"),
					f32(0.001),
					50
				)
				self:number("@rules.unitcostmultiplier", setTeam("unitCostMultiplier"), getTeam("unitCostMultiplier"))
				self:number(
					"@rules.unithealthmultiplier",
					setTeam("unitHealthMultiplier"),
					getTeam("unitHealthMultiplier")
				)

				if not self.current:hasChildren() then
					teamRules:clear()
				else
					wasCurrent:add(teamRules):row()
				end

				self.current = wasCurrent
			end, function(): boolean
				return shown
			end)
			:left()
			:growX()
			:row()
	end

	self.additionalSetup:each(function(run: any)
		run()
	end)

	for i = 0, self.categories.size - 1 do
		addToMain(self, self.categories:get(i), Core.bundle:get("rules.title." .. self.categoryNames:get(i)))
	end
end

function CustomRulesDialog.category(self: CustomRulesDialog, name: string)
	self.current = Table.new()
	self.current:left():defaults():fillX():expandX():left():pad(5)
	self.currentName = name
	self.categories:add(self.current)
	self.categoryNames:add(self.currentName)
end

function CustomRulesDialog.team(self: CustomRulesDialog, text: string, cons: (any) -> (), prov: () -> any)
	if not searched(self, JavaString.substring(text, 1)) then
		return
	end
	self.current
		:tableCons(function(t: any)
			t:left()
			t:add(text):left():padRight(5)

			for _, team in Team.baseTeams do
				t:button(Tex.whiteui, Styles.squareTogglei, 38, function()
					cons(team)
				end)
					:pad(1)
					:checkedBoolf(function(): boolean
						return prov() == team
					end)
					:size(60)
					:tooltip(team:coloredName())
					:with(function(i: any)
						i:getStyle().imageUpColor = team.color
					end)
			end
		end)
		:padTop(0)
		:row()
end

-- A line with a field in it: number's, numberi's and text's.
local function line(
	self: any,
	text: string,
	value: string,
	cons: (string) -> (),
	condition: () -> boolean,
	valid: (string) -> boolean,
	padRight: number,
	width: number
)
	local cell = self.current
		:tableCons(function(t: any)
			t:left()
			t:add(text):left():padRight(5):update(function(a: any)
				a:setColor(if condition() then Color.white else Color.gray)
			end)
			t:field(value, cons)
				:update(function(a: any)
					a:setDisabled(not condition())
				end)
				:padRight(padRight)
				:valid(valid)
				:width(width)
				:left()
		end)
		:padTop(0)
	self:ruleInfo(cell, text)
	self.current:row()
end

function CustomRulesDialog.numberi(
	self: CustomRulesDialog,
	text: string,
	cons: (number) -> (),
	prov: () -> number,
	...: any
)
	local condition: () -> boolean, min: number, max: number = always, ...
	if type((...)) == "function" then
		condition, min, max = ...
	end
	if not searched(self, JavaString.substring(text, 1)) then
		return
	end
	line(
		self,
		text,
		tostring(prov()),
		function(s: string)
			cons(Strings.parseInt(s))
		end,
		condition,
		function(f: string): boolean
			return Strings.parseInt(f) >= min and Strings.parseInt(f) <= max
		end,
		100,
		120
	)
end

function CustomRulesDialog.number(self: CustomRulesDialog, text: string, ...: any)
	local integer = false
	local arguments = table.pack(...)
	local from = 1
	if type(arguments[1]) == "boolean" then
		integer, from = arguments[1], 2
	end
	local cons: (number) -> (), prov: () -> number = arguments[from], arguments[from + 1]
	from += 2
	local condition: () -> boolean = always
	if type(arguments[from]) == "function" then
		condition = arguments[from]
		from += 1
	end
	local min: number, max: number = arguments[from] or 0, arguments[from + 1] or MAX_FLOAT

	if not searched(self, JavaString.substring(text, 1)) then
		return
	end
	-- Java's integer ? (int)prov.get() : prov.get() is a float either way.
	local value = prov()
	line(
		self,
		text,
		Num.floatToString(if integer then Num.toInt(value) else value),
		function(s: string)
			cons(Strings.parseFloat(s))
		end,
		condition,
		function(f: string): boolean
			return Strings.canParsePositiveFloat(f) and Strings.parseFloat(f) >= min and Strings.parseFloat(f) <= max
		end,
		50,
		120
	)
end

function CustomRulesDialog.text(
	self: CustomRulesDialog,
	text: string,
	cons: (string) -> (),
	prov: () -> string,
	valid: (string) -> boolean,
	condition: () -> boolean
)
	if not searched(self, JavaString.substring(text, 1)) then
		return
	end
	line(self, text, prov(), cons, condition, valid, 50, 300)
end

function CustomRulesDialog.check(self: CustomRulesDialog, text: string, cons: any, prov: any, given: any): any
	if type(cons) ~= "function" or type(prov) ~= "function" then
		return Table.check(self, text, cons, prov, given)
	end
	local condition: () -> boolean = given or always
	if not searched(self, JavaString.substring(text, 1)) then
		return nil
	end
	local cell = self.current:check(text, cons):checked(prov()):update(function(a: any)
		a:setDisabled(not condition())
	end)
	cell:get():left()
	self:ruleInfo(cell, text)
	self.current:row()
	return nil
end

function CustomRulesDialog.ruleInfo(_self: CustomRulesDialog, cell: any, text: string)
	if Core.bundle:has(JavaString.substring(text, 1) .. ".info") then
		if Vars.mobile and not Core.graphics:isPortrait() then -- disabled in portrait - broken and goes offscreen
			local t: any = Table.new()
			t:add(cell:get()):left():expandX():fillX()
			cell:clearElement()
			t:button(Icon.infoSmall, function()
				Vars.ui:showInfo(text .. ".info")
			end)
				:size(32)
				:right()
			cell:setElement(t):left():expandX():fillX()
		else
			cell:tooltip(text .. ".info")
		end
	end
end

Class.define(CustomRulesDialog, {
	name = "mindustry.ui.dialogs.CustomRulesDialog",
	kind = "class",
	super = "mindustry.ui.dialogs.BaseDialog",
	opaque = true,
})

return table.freeze(CustomRulesDialog) :: any
