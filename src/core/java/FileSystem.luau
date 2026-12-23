--!strict
-- Rodustry: original file (GPL-3.0).
-- The files java.io.File works on. The pure core reads no disk, so a FileSystem is a table of functions, the type
-- FileSystem below, and FileSystem.current is the one in use. It starts as FileSystem.memory(), which keeps files in
-- tables and starts with "/" and "/tmp". A host that keeps files somewhere sets current to its own, once, as it starts;
-- tools and tests can too.
--
-- A path is absolute, "/"-separated, without ".", ".." or a slash at its end: File works that out, and checks what Java
-- and Linux check (whether a parent exists, whether a directory is empty), so each function does one plain thing.
local FileSystem = {}

export type FileSystem = {
	-- "file" or "directory", its length in bytes and its last change in milliseconds; or nil if there is none.
	stat: (path: string) -> (string?, number, number),
	-- The names in a directory, in an order that never varies for the same files.
	list: (path: string) -> { string },
	-- A file's bytes, the caller's to keep.
	read: (path: string) -> buffer,
	-- Makes a file of these bytes, in place of the one there. They're the file system's to keep.
	write: (path: string, data: buffer) -> (),
	mkdir: (path: string) -> (),
	-- Removes a file or an empty directory.
	delete: (path: string) -> (),
	-- Moves a file, or a directory and all in it, to a path where nothing is.
	rename: (from: string, to: string) -> (),
	-- The bytes of a file on the classpath, what Java's getResourceAsStream("/" + path) reads: a host's own assets. Nil
	-- if there is none.
	resource: (path: string) -> buffer?,
	-- Whether there is such a file, for a host whose resources take long to come. Without it, resource says.
	hasResource: ((path: string) -> boolean)?,
	-- Where a relative path starts (the property user.dir), and where temporary files go (java.io.tmpdir).
	workingDirectory: string,
	temporaryDirectory: string,
}

type Node = { data: buffer?, modified: number, names: { [string]: true } }

local EMPTY = buffer.create(0)

local function split(path: string): (string, string)
	local parent, name = string.match(path, "^(.*)/([^/]*)$")
	return if parent == "" then "/" else parent :: string, name :: string
end

local function copyOf(data: buffer): buffer
	local copy = buffer.create(buffer.len(data))
	buffer.copy(copy, 0, data)
	return copy
end

-- System.currentTimeMillis() for the files in memory. arc/files/Fi sets it to Time.millis, the simulation's.
FileSystem.clock = function(): number
	return 0
end

-- A file system in memory. clock gives the time files change at, in milliseconds, FileSystem.clock's without one.
-- resources are the classpath's files, by path.
function FileSystem.memory(clock: (() -> number)?, resources: { [string]: buffer }?): FileSystem
	local function now(): number
		return (clock or FileSystem.clock)()
	end
	local nodes: { [string]: Node } = { ["/"] = { data = nil, modified = now(), names = {} } }

	local function add(path: string, node: Node)
		local parent, name = split(path)
		nodes[path] = node
		nodes[parent].names[name] = true
		nodes[parent].modified = now()
	end

	local function remove(path: string)
		local parent, name = split(path)
		nodes[path] = nil
		nodes[parent].names[name] = nil
		nodes[parent].modified = now()
	end

	local function list(path: string): { string }
		local names = {}
		for name in nodes[path].names do
			table.insert(names, name)
		end
		table.sort(names)
		return names
	end

	local function mkdir(path: string)
		add(path, { data = nil, modified = now(), names = {} })
	end

	local function rename(from: string, to: string)
		local node = nodes[from]
		local moved: { [string]: Node } = {}
		for path, child in nodes do
			if string.sub(path, 1, #from + 1) == from .. "/" then
				moved[path] = child
			end
		end
		for path, child in moved do
			nodes[path] = nil
			nodes[to .. string.sub(path, #from + 1)] = child
		end
		remove(from)
		add(to, node)
	end

	mkdir("/tmp")

	return {
		stat = function(path)
			local node = nodes[path]
			if node == nil then
				return nil, 0, 0
			elseif node.data == nil then
				return "directory", 0, node.modified
			end
			return "file", buffer.len(node.data), node.modified
		end,
		list = list,
		read = function(path)
			return copyOf(nodes[path].data or EMPTY)
		end,
		write = function(path, data)
			local node = nodes[path]
			if node == nil then
				add(path, { data = data, modified = now(), names = {} })
			else
				node.data = data
				node.modified = now()
			end
		end,
		mkdir = mkdir,
		delete = remove,
		rename = rename,
		resource = function(path)
			local data = resources and resources[path]
			return if data then copyOf(data) else nil
		end,
		workingDirectory = "/",
		temporaryDirectory = "/tmp",
	}
end

FileSystem.current = FileSystem.memory()

return FileSystem
