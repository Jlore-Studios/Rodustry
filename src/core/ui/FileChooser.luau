--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/ui/FileChooser.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: three fields have a Field suffix, and varargs are arrays.
--
-- FileChooser.open({ "png", "jpg" }):submit(function(file) ... end) asks the player for a file through
-- Vars.platform:showFileChooser(params). A host shows its own chooser and calls params:handleChooseResult({ file }).
--
-- - The methods open, extensions and title set the fields openField, extensionsField and titleField (CLAUDE.md, rule 3).
-- - open(...), save(...), extensions(...) and handleChooseResult(...) take varargs in Java: a Luau array each.
-- - export's writer is a Platform.FileWriter: a function of the file.
local Core = require("../arc/Core")
local Log = require("../arc/util/Log")
local Strings = require("../arc/util/Strings")
local Throwable = require("../java/Throwable")
local Vars = require("../Vars")

local FileChooser = {}

export type FileChooserParams = any

local FileChooserParams = {}
FileChooserParams.__index = FileChooserParams
FileChooser.FileChooserParams = FileChooserParams

function FileChooserParams.new(): FileChooserParams
	return setmetatable({
		openField = false,
		allowMultiple = false,
		titleField = nil :: string?,
		fileName = nil :: string?,
		extensionsField = nil :: { string }?,
		handler = nil :: ((any) -> ())?,
		multipleHandler = nil :: (({ any }) -> ())?,
	}, FileChooserParams)
end

local function checkParams(self: any)
	if self.extensionsField == nil or #self.extensionsField == 0 then
		error("IllegalArgumentException: Extension types must be defined.", 0)
	end

	if self.titleField == nil then
		self.titleField = if self.openField then Core.bundle:get("open") else Core.bundle:get("save")
	elseif string.sub(self.titleField, 1, 1) == "@" then
		self.titleField = Core.bundle:get(string.sub(self.titleField, 2))
	end

	if self.fileName == nil then
		self.fileName = "file." .. self.extensionsField[1]
	end
	self.fileName = Strings.sanitizeFilename(self.fileName)
end

-- Submits the request to handle a single file.
function FileChooserParams.submit(self: FileChooserParams, handler: (any) -> ())
	checkParams(self)
	self.handler = handler;
	(Vars :: any).platform:showFileChooser(self)
end

-- Submits the request to handle multiple files.
function FileChooserParams.submitMulti(self: FileChooserParams, multipleHandler: ({ any }) -> ())
	checkParams(self)
	if not self.openField then
		error("IllegalArgumentException: Saving in a file chooser with multiple choices does not make sense.", 0)
	end

	self.multipleHandler = multipleHandler
	self.allowMultiple = true
	(Vars :: any).platform:showFileChooser(self)
end

function FileChooserParams.name(self: FileChooserParams, fileName: string): FileChooserParams
	self.fileName = fileName
	return self
end

function FileChooserParams.extensions(self: FileChooserParams, extensions: { string }): FileChooserParams
	self.extensionsField = extensions
	return self
end

function FileChooserParams.open(self: FileChooserParams, open: boolean): FileChooserParams
	self.openField = open
	return self
end

function FileChooserParams.title(self: FileChooserParams, title: string): FileChooserParams
	self.titleField = title
	return self
end

function FileChooserParams.handleChooseResult(self: FileChooserParams, files: { any })
	if #files == 0 then
		return
	end

	if self.handler ~= nil then
		self.handler(files[1])
	elseif self.multipleHandler ~= nil then
		self.multipleHandler(files)
	end
end

function FileChooser.open(extensions: { string }): FileChooserParams
	return FileChooserParams.new():open(true):extensions(extensions)
end

function FileChooser.save(extensions: { string }): FileChooserParams
	return FileChooserParams.new():open(false):extensions(extensions)
end

-- Runs a step of an export, and shows and logs what it throws.
local function try(run: () -> ())
	local ok, thrown = (pcall :: any)(run)
	if not ok then
		local e = Throwable.of(thrown)
		Vars.ui:showException(e)
		Log.errThrowable(e)
	end
end

function FileChooser.export(name: string, extension: string, writer: (any) -> ())
	if not (Vars :: any).ios then
		FileChooser.save({ extension })
			:name(if string.sub(name, -#extension - 1) == "." .. extension then name else `{name}.{extension}`)
			:submit(function(file)
				Vars.ui:loadAnd(function()
					try(function()
						writer(file)
					end)
				end)
			end)
	else
		Vars.ui:loadAnd(function()
			try(function()
				local result = Core.files:localString(`{name}.{extension}`)
				writer(result);
				(Vars :: any).platform:shareFile(result)
			end)
		end)
	end
end

function FileChooser.createFallbackFileChooser(params: FileChooserParams): any
	-- The dialog needs the interface, which needs this module.
	local FileChooserDialog = (require :: any)("./dialogs/FileChooserDialog")
	return FileChooserDialog.new(
		params.titleField,
		function(file: any): boolean
			for _, extension in params.extensionsField do
				if file:extEquals(extension) then
					return true
				end
			end
			return false
		end,
		params.openField,
		function(file: any)
			if not params.openField then
				params:handleChooseResult({
					file:parent():child(file:nameWithoutExtension() .. "." .. params.extensionsField[1]),
				})
			else
				params:handleChooseResult({ file })
			end
		end
	)
end

function FileChooser.showFallbackFileChooser(params: FileChooserParams)
	FileChooser.createFallbackFileChooser(params):show()
end

return table.freeze(FileChooser)
