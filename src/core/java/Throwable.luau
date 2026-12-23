--!strict
-- Rodustry: original file (GPL-3.0).
-- A stand-in for Java's Throwable, for what Arc's error helpers (Strings' getCauses, getSimpleMessage, getStackTrace,
-- neatError and their kin) read of one: the name of its class, its message, its cause and its stack trace of
-- StackTraceElements. A Luau error is a string, with no class, cause or frames to read, so code that catches one and
-- wants Arc's messages for it makes one of these: Throwable.new("java.lang.RuntimeException", message).
--
-- - className is what Java's e.getClass().getName() gives, and Throwable.simpleName(className) what getSimpleName()
--   gives, read from the name the way javac writes nested ("Outer$Inner"), local ("Outer$1Local") and anonymous
--   ("Outer$1") classes' names.
-- - new(className, message?, cause?) is Java's Throwable(message, cause). Java's Throwable(cause) takes
--   cause.toString() as its message: pass that.
-- - of(thrown) makes one of what pcall caught, and an exception class with members of its own is a table whose metatable
--   is Throwable (SerializationException).
-- - printStackTrace() returns what Java's printStackTrace(PrintWriter) writes, each line ending "\n": toString, "\tat "
--   and each frame, then each cause after "Caused by: ", with the frames it shares with the trace before it cut to
--   "\t... n more", and a cause already printed marked "[CIRCULAR REFERENCE: ...]". Java's suppressed exceptions aren't
--   here, and a StackTraceElement has no module or class loader name, as one Java code makes with its constructor has
--   none.
local Throwable = {}
Throwable.__index = Throwable

local StackTraceElement = {}
StackTraceElement.__index = StackTraceElement
Throwable.StackTraceElement = StackTraceElement

export type StackTraceElement = typeof(setmetatable(
	{} :: { declaringClass: string, methodName: string, fileName: string?, lineNumber: number },
	StackTraceElement
))

export type Throwable = typeof(setmetatable(
	{} :: { className: string, message: string?, cause: Throwable?, stackTrace: { StackTraceElement } },
	Throwable
))

-- Java's new StackTraceElement(declaringClass, methodName, fileName, lineNumber): a line number of -2 marks a native
-- method, and a negative one is unknown.
function StackTraceElement.new(
	declaringClass: string,
	methodName: string,
	fileName: string?,
	lineNumber: number
): StackTraceElement
	return setmetatable({
		declaringClass = declaringClass,
		methodName = methodName,
		fileName = fileName,
		lineNumber = lineNumber,
	}, StackTraceElement)
end

function StackTraceElement.getClassName(self: StackTraceElement): string
	return self.declaringClass
end

function StackTraceElement.getMethodName(self: StackTraceElement): string
	return self.methodName
end

function StackTraceElement.getFileName(self: StackTraceElement): string?
	return self.fileName
end

function StackTraceElement.getLineNumber(self: StackTraceElement): number
	return self.lineNumber
end

function StackTraceElement.isNativeMethod(self: StackTraceElement): boolean
	return self.lineNumber == -2
end

-- "pkg.Class.method(File.java:12)", "(File.java)" with no line, "(Unknown Source)" with no file, "(Native Method)".
function StackTraceElement.toString(self: StackTraceElement): string
	local where
	if self:isNativeMethod() then
		where = "Native Method"
	elseif self.fileName == nil then
		where = "Unknown Source"
	elseif self.lineNumber >= 0 then
		where = `{self.fileName}:{self.lineNumber}`
	else
		where = self.fileName
	end
	return `{self.declaringClass}.{self.methodName}({where})`
end

StackTraceElement.__tostring = StackTraceElement.toString

function StackTraceElement.equals(self: StackTraceElement, other: any): boolean
	return type(other) == "table"
		and getmetatable(other) == StackTraceElement
		and other.declaringClass == self.declaringClass
		and other.methodName == self.methodName
		and other.fileName == self.fileName
		and other.lineNumber == self.lineNumber
end

-- Java's Throwable(message, cause), with an empty stack trace.
function Throwable.new(className: string, message: string?, cause: Throwable?): Throwable
	return setmetatable({ className = className, message = message, cause = cause, stackTrace = {} }, Throwable)
end

-- The exceptions the port raises as strings that aren't java.lang's.
local PACKAGES: { [string]: string } = {
	EOFException = "java.io.",
	FileNotFoundException = "java.io.",
	IOException = "java.io.",
	UncheckedIOException = "java.io.",
	UTFDataFormatException = "java.io.",
	ConcurrentModificationException = "java.util.",
	NoSuchElementException = "java.util.",
	ZipException = "java.util.zip.",
	BufferOverflowException = "java.nio.",
	BufferUnderflowException = "java.nio.",
	NoSuchFileException = "java.nio.file.",
	ArcRuntimeException = "arc.util.",
	DataFormatException = "java.util.zip.",
	JsonParseException = "arc.util.serialization.Jval$",
}

-- What Java's catch(Throwable) would hold for a value pcall caught: a Throwable is itself, the port's
-- "SomeException: message" strings are that exception (java.lang's unless its name says otherwise), and any other
-- error, such as Luau's own, is a RuntimeException with its text.
function Throwable.of(thrown: any): Throwable
	if type(thrown) == "table" and thrown.className ~= nil then
		return thrown
	end
	local text = tostring(thrown)
	-- Without the "path:line: " Luau puts before a message raised at a level.
	local raised = string.match(text, "^[^\n]-:%d+: (.*)$") or text
	local name, message = string.match(raised, "^([%a_][%w_%.%$]*): (.*)$")
	if name == nil then
		name, message = string.match(raised, "^([%a_][%w_%.%$]*)$") :: any, nil
	end
	if
		string.find(raised, "For input string: ", 1, true) == 1
		or string.find(raised, "Value out of range. Value:", 1, true) == 1
	then
		-- Integer.parseInt's and JsonValue's, which name no class.
		name, message = "NumberFormatException", raised
	end
	if name ~= nil and (string.find(name, "Exception$") or string.find(name, "Error$")) then
		local package = if string.find(name, ".", 1, true) then "" else PACKAGES[name] or "java.lang."
		return Throwable.new(package .. name, message)
	end
	return Throwable.new("java.lang.RuntimeException", text)
end

local IO = {
	IOException = true,
	EOFException = true,
	FileNotFoundException = true,
	UTFDataFormatException = true,
	UnsupportedEncodingException = true,
	ZipException = true,
	UnknownHostException = true,
	SocketException = true,
	BindException = true,
	ConnectException = true,
	NoRouteToHostException = true,
	PortUnreachableException = true,
	SocketTimeoutException = true,
	ClosedChannelException = true,
	AsynchronousCloseException = true,
	ClosedByInterruptException = true,
}

-- Whether what pcall caught is a java.io.IOException, one of those the port throws: Java's catch(IOException).
function Throwable.isIOException(thrown: any): boolean
	return IO[Throwable.simpleName(Throwable.of(thrown).className)] == true
end

-- Class.getSimpleName, from a class's name: what follows the package and any enclosing class, and for a local or an
-- anonymous class what follows the number javac puts first ("" for an anonymous one).
function Throwable.simpleName(className: string): string
	local name = string.match(className, "[^.$]*$") :: string
	return (string.gsub(name, "^%d+", ""))
end

function Throwable.getMessage(self: Throwable): string?
	return self.message
end

function Throwable.getLocalizedMessage(self: Throwable): string?
	return self:getMessage()
end

function Throwable.getCause(self: Throwable): Throwable?
	return self.cause
end

-- A copy of the stack trace, as Java's is.
function Throwable.getStackTrace(self: Throwable): { StackTraceElement }
	return table.clone(self.stackTrace)
end

function Throwable.setStackTrace(self: Throwable, stackTrace: { StackTraceElement })
	self.stackTrace = table.clone(stackTrace)
end

-- The class's name, then ": " and the message if there is one.
function Throwable.toString(self: Throwable): string
	local message = self:getLocalizedMessage()
	return if message ~= nil then `{self.className}: {message}` else self.className
end

Throwable.__tostring = Throwable.toString

-- Java's printEnclosedStackTrace: a cause's lines, after the trace of the throwable it caused.
local function printEnclosed(
	self: Throwable,
	lines: { string },
	enclosingTrace: { StackTraceElement },
	seen: { [Throwable]: boolean }
)
	if seen[self] then
		table.insert(lines, `Caused by: [CIRCULAR REFERENCE: {self:toString()}]`)
		return
	end
	seen[self] = true
	local trace = self.stackTrace
	-- The frames at the bottom it shares with the trace before it.
	local m, n = #trace, #enclosingTrace
	while m >= 1 and n >= 1 and trace[m]:equals(enclosingTrace[n]) do
		m -= 1
		n -= 1
	end
	local framesInCommon = #trace - m
	table.insert(lines, `Caused by: {self:toString()}`)
	for i = 1, m do
		table.insert(lines, `\tat {trace[i]:toString()}`)
	end
	if framesInCommon ~= 0 then
		table.insert(lines, `\t... {framesInCommon} more`)
	end
	local cause = self:getCause()
	if cause then
		printEnclosed(cause, lines, trace, seen)
	end
end

function Throwable.printStackTrace(self: Throwable): string
	local lines = { self:toString() }
	for _, element in self.stackTrace do
		table.insert(lines, `\tat {element:toString()}`)
	end
	local cause = self:getCause()
	if cause then
		printEnclosed(cause, lines, self.stackTrace, { [self] = true })
	end
	return table.concat(lines, "\n") .. "\n"
end

return table.freeze(Throwable)
