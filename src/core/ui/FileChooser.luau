--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/ui/FileChooser.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: a FileWriter is a function.

-- Asks the player for a file, through the host's Vars.platform: showFileChooser(params) gives params the files that were
-- chosen (handleChooseResult), and shareFile(file) is iOS's.
--
-- The translation:
-- - The fields open, title and extensions of the params have a method's name, and take a Field suffix.
-- - extensions is an array, as Java's varargs are, and so are the files of handleChooseResult: open({ "js" }).
-- - A FileWriter is a function of the file, which can throw.
local Core = require("../arc/Core") :: any
local Log = require("../arc/util/Log")
local Strings = require("../arc/util/Strings")
local Throwable = require("../java/Throwable")
local Vars = require("../Vars") :: any

local FileChooser = {}

local FileChooserParams: any = {}
FileChooserParams.__index = FileChooserParams
FileChooser.FileChooserParams = FileChooserParams

export type FileChooserParams = any

function FileChooserParams.new(): FileChooserParams
	return setmetatable({
		openField = false,
		allowMultiple = false,
		titleField = nil,
		fileName = nil,
		extensionsField = nil,
		handler = nil,
		multipleHandler = nil,
	}, FileChooserParams)
end

local function checkParams(self: FileChooserParams)
	local extensions = self.extensionsField
	if extensions == nil or #extensions == 0 then
		error("IllegalArgumentException: Extension types must be defined.", 0)
	end

	local title = self.titleField
	if title == nil then
		self.titleField = Core.bundle:get(if self.openField then "open" else "save")
	elseif string.sub(title, 1, 1) == "@" then
		self.titleField = Core.bundle:get(string.sub(title, 2))
	end

	self.fileName = Strings.sanitizeFilename(self.fileName or `file.{extensions[1]}`)
end

-- Submits the request to handle a single file.
function FileChooserParams.submit(self: FileChooserParams, handler: (any) -> ())
	checkParams(self)
	self.handler = handler
	Vars.platform:showFileChooser(self)
end

-- Submits the request to handle multiple files.
function FileChooserParams.submitMulti(self: FileChooserParams, multipleHandler: ({ any }) -> ())
	checkParams(self)
	if not self.openField then
		error("IllegalArgumentException: Saving in a file chooser with multiple choices does not make sense.", 0)
	end

	self.multipleHandler = multipleHandler
	self.allowMultiple = true
	Vars.platform:showFileChooser(self)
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

-- Runs with the loading screen up. What it throws is shown.
local function load(run: () -> ())
	Vars.ui:loadAnd(function()
		local ok, thrown = pcall(run :: any)
		if not ok then
			local e = Throwable.of(thrown)
			Vars.ui:showException(e :: any)
			Log.errThrowable(e)
		end
	end)
end

function FileChooser.export(name: string, extension: string, writer: (any) -> ())
	local suffix = "." .. extension
	if not Vars.ios then
		local named = if string.sub(name, -#suffix) == suffix then name else name .. suffix
		FileChooser.save({ extension }):name(named):submit(function(file: any)
			load(function()
				writer(file)
			end)
		end)
	else
		load(function()
			local result = Core.files:localString(name .. suffix)
			writer(result)
			Vars.platform:shareFile(result)
		end)
	end
end

-- The game's own chooser.
function FileChooser.createFallbackFileChooser(params: FileChooserParams): any
	local extensions: { string } = params.extensionsField
	return (require :: any)("./dialogs/FileChooserDialog").new(
		params.titleField,
		function(file: any): boolean
			for _, extension in extensions do
				if file:extEquals(extension) then
					return true
				end
			end
			return false
		end,
		params.openField,
		function(file: any)
			if not params.openField then
				params:handleChooseResult({ file:parent():child(`{file:nameWithoutExtension()}.{extensions[1]}`) })
			else
				params:handleChooseResult({ file })
			end
		end
	)
end

function FileChooser.showFallbackFileChooser(params: FileChooserParams)
	FileChooser.createFallbackFileChooser(params):show()
end

return FileChooser
