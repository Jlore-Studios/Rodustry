--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/editor/data/MapAudioView.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the element that stops the sound is a class of its own, and the music is kept quiet in each frame of the game.
local Align = require("../../arc/util/Align")
local ContentParser = require("../../mod/ContentParser")
local Core = require("../../arc/Core")
local DataAssetType = require("../../mod/data/DataAssetType")
local DataAudioLoader = require("../../mod/DataAudioLoader")
local Element = require("../../arc/scene/Element")
local Events = require("../../arc/Events")
local EventType = require("../../game/EventType")
local FileChooser = require("../../ui/FileChooser")
local Icon = require("../../gen/Icon")
local JavaString = require("../../java/JavaString")
local Label = require("../../arc/scene/ui/Label")
local Music = require("../../arc/audio/Music")
local MusicAsset = require("../../mod/data/MusicAsset")
local Num = require("../../java/Num")
local Obj = require("../../java/Obj")
local Slider = require("../../arc/scene/ui/Slider")
local Sound = require("../../arc/audio/Sound")
local SoundAsset = require("../../mod/data/SoundAsset")
local Strings = require("../../arc/util/Strings")
local Styles = require("../../ui/Styles")
local Touchable = require("../../arc/scene/event/Touchable")
local UI = require("../../core/UI")
local Vars = require("../../Vars")

local f32 = Num.f32

local MapAudioView = {}
MapAudioView.__index = MapAudioView

export type MapAudioView = any

-- Has the music wait while the view plays something.
local function keepSilent(self: MapAudioView)
	if self.lastPlaying ~= nil and self.lastPlaying:countPlaying() > 0 then
		Vars.control.sound:keepSilent()
	end
end

function MapAudioView.new(type: any): MapAudioView
	local self: any = setmetatable({
		type = type,
		-- An AudioSource, or nil.
		lastPlaying = nil :: any,
		-- The Watcher of the list that was built last.
		watcher = nil :: any,
	}, MapAudioView)

	-- The port's: the watcher isn't acted in every frame of the game (src/view/Panes), and in one where nothing says so the music
	-- goes on.
	Events.run(EventType.Trigger.update, function()
		if self.watcher ~= nil and self.watcher.stage ~= nil then
			keepSilent(self)
		end
	end)
	return self
end

-- What upstream adds after the list: it keeps the music quiet while the view plays, and stops the sound as it goes.
local Watcher: any = setmetatable({}, Element)
Watcher.__index = Watcher
Watcher.__newindex = (Element :: any).__newindex

function Watcher.remove(self: any): boolean
	if self.view.lastPlaying ~= nil then
		self.view.lastPlaying:stop()
	end
	return Element.remove(self)
end

function Watcher.act(self: any, _delta: number)
	keepSilent(self.view)
end

function MapAudioView.build(self: MapAudioView, diag: any, list: any)
	local assets = Vars.state.data:getAssets(self.type)

	local h = 50

	list:defaults():pad(4)
	for _, asset in assets do
		if
			diag.searchString ~= nil
			and not string.find(JavaString.toLowerCase(asset.name), diag.searchString, 1, true)
		then
			continue
		end

		local file = asset:getCacheFile()
		local audioSource: any = Core.assets:getOrNull(
			DataAudioLoader.prefix .. asset.name,
			if self.type == DataAssetType.music then Music else Sound
		)
		local isMusic = Obj.instanceOf(audioSource, Music)

		if file == nil or audioSource == nil or (not audioSource:valid() and not audioSource:isLazy()) then
			list:button(Icon.warning, Styles.graySquarei, Vars.iconMed, function()
				Vars.ui:showInfo(if file == nil then "@asset.broken" else "@asset.audio.invalid")
			end):size(h)
		else
			list:button(Icon.play, Styles.graySquarei, Vars.iconMed, function()
				if not audioSource:valid() and not audioSource:isLazy() then
					Vars.ui:showInfo("@asset.audio.invalid")
					return
				end

				if self.lastPlaying ~= nil and self.lastPlaying:countPlaying() > 0 then
					self.lastPlaying:stop()
					if self.lastPlaying == audioSource then
						return
					end
				end

				if isMusic then
					self.lastPlaying = audioSource
					audioSource:play()
				elseif Obj.instanceOf(audioSource, Sound) then
					self.lastPlaying = audioSource
					audioSource:play(Vars.control.sound.uiBus)
				end
			end)
				:update(function(i)
					i:getStyle().imageUp = if not audioSource:isLazy() and not audioSource:valid()
						then Icon.warning
						elseif audioSource:countPlaying() > 0 then Icon.pause
						else Icon.play
				end)
				:size(h)
		end

		local w = if Vars.mobile then 390 else 450
		list:table(Styles.grayPanel, function(inner)
			inner:left()
			inner
				:tableCons(function(v)
					v:left()
					v:add("[accent]" .. asset.name)
						:labelAlign(Align.left)
						:left()
						:ellipsis(true)
						:width(if isMusic then w / 2 else f32(w * f32(0.8)))
					v:row()
					if audioSource ~= nil then
						local function addTime()
							v:add(`[lightgray][[{UI.formatTime(f32(audioSource:getLength() * 60))}]`):left()
						end

						if audioSource:valid() then
							addTime()
						elseif Obj.instanceOf(audioSource, Sound) then
							--force-load sounds when viewing so that length/invalid status is shown
							audioSource:checkLazyLoad(addTime)
						end
					end
				end)
				:width(w / 2)
				:tooltip("dp-" .. string.gsub(asset.name, " ", "_"))

			if isMusic then
				local slider = Slider.new(0, audioSource:getLength(), f32(0.1), false)
				slider:moved(function(value)
					if self.lastPlaying == audioSource then
						audioSource:setPosition(value)
					end
				end)
				slider:visible(function()
					local valid = self.lastPlaying == audioSource and audioSource:isPlaying()
					if valid then
						slider:setValue(audioSource:getPosition(), false)
					end
					return valid
				end)

				local label = Label.new(function()
					return if slider.visibleField then UI.formatTime(f32(slider:getValue() * 60)) else ""
				end)
				label:setAlignment(Align.center)
				label:setStyle(Styles.outlineLabel)
				label.touchableField = Touchable.disabled

				inner:stack({ slider, label }):growX():height(42)
			end
		end)
			:size(w, h)
			:margin(10)

		list:button(Icon.export, Styles.graySquarei, Vars.iconMed, function()
			FileChooser.export(asset.name, Strings.getFileExtension(asset.path), function(out)
				file:copyTo(out)
			end)
		end)
			:size(h)
			:disabled(file == nil)

		list:button(Icon.trash, Styles.graySquarei, Vars.iconMed, function()
			Vars.ui:showConfirm("@asset.delete.confirm", function()
				assets:remove(asset)
				Vars.state.data:reloadAudio()
				diag:rebuild()
			end)
		end):size(h)

		list:row()
	end

	if list:getChildren():isEmpty() then
		list:add("@none.found")
	end

	local watcher = setmetatable({}, Watcher) :: any
	Element.construct(watcher)
	watcher.view = self
	self.watcher = watcher
	list:add(watcher)
end

function MapAudioView.buildButtons(self: MapAudioView, diag: any, buttons: any)
	buttons
		:button("@add", Icon.add, function()
			FileChooser.open({ "ogg", "mp3" }):submitMulti(function(result)
				local assets = Vars.state.data:getAssets(self.type)

				for _, file in result do
					-- Whether an asset of that name stops it all.
					local stop = false
					local ok, thrown = (pcall :: any)(function()
						local name = file:nameWithoutExtension()
						local path = file:name()
						local other = Vars.state.data:getAssets(self.type):find(function(p)
							return JavaString.equalsIgnoreCase(p.path, path)
								or JavaString.equalsIgnoreCase(p.name, name)
						end)
						if other ~= nil then
							Vars.ui:showErrorMessage(
								Core.bundle:format("asset.exists", { `{other.name} ({other.path})` })
							)
							stop = true
							return
						elseif
							Core.assets:getOrNull("dp-" .. name, Music) ~= nil
							or Core.assets:getOrNull("dp-" .. name, Sound) ~= nil
						then
							Vars.ui:showErrorMessage(Core.bundle:format("asset.exists.audio", { name }))
							stop = true
							return
						end

						local asset = if self.type == DataAssetType.music then MusicAsset.new() else SoundAsset.new()
						asset:setPath(path)
						asset:updateData(file:readBytes())

						assets:add(asset)
					end)
					if not ok then
						Vars.ui:showException(ContentParser.caught(thrown))
					end
					if stop then
						return
					end
				end

				assets:sort()
				Vars.state.data:reloadAudio()
				diag:rebuild()
				self.lastPlaying = nil
			end)
		end)
		:size(190, 64)
end

return MapAudioView
