--!strict
-- Rodustry: derived from Arc arc-core/src/arc/util/Http.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: a host's transport sends the requests.

-- Utility class for making HTTP requests.
--
-- How a request reaches the web is the host's: Http.transport(request, respond, fail). It gets the whole HttpRequest, whose
-- url has a GET's content on it, and calls respond(code, body, headers) once, or fail(throwable) when nothing answered. It
-- can do so before it returns or later. Upstream's own checks of what came are here. Without a transport, no host can be found.
--
-- get(url) and get(url, callback, error?) are one, as are post(url, content?) and post(url, callback). content(InputStream)
-- is contentFrom. A request's method, url, timeout, headers and content are fields with a method's name: methodField,
-- urlField, timeoutField and contentField. Upstream answers on a thread of its own, so a callback that changes the game
-- posts to Core.app; submit and block differ only in whose what the handlers throw is.
local ByteArrayInputStream = require("../../java/ByteArrayInputStream")
local JavaEnum = require("../../java/JavaEnum")
local Log = require("./Log")
local ObjectMap = require("../struct/ObjectMap")
local Seq = require("../struct/Seq")
local Streams = require("./io/Streams")
local Throwable = require("../../java/Throwable")

local Http = {}

-- The host's: sends a request. headers are { { name, value } }, in the order they came.
export type Transport = (
	request: any,
	respond: (code: number, body: buffer, headers: { { string } }?) -> (),
	fail: (thrown: any) -> ()
) -> ()

Http.transport = nil :: Transport?

-- Provides all HTTP methods to use when creating a HttpRequest.
Http.HttpMethod = table.freeze({
	GET = JavaEnum.value("GET", 0),
	POST = JavaEnum.value("POST", 1),
	PUT = JavaEnum.value("PUT", 2),
	DELETE = JavaEnum.value("DELETE", 3),
	HEAD = JavaEnum.value("HEAD", 4),
	CONNECT = JavaEnum.value("CONNECT", 5),
	OPTIONS = JavaEnum.value("OPTIONS", 6),
	TRACE = JavaEnum.value("TRACE", 7),
})
local HttpMethod = Http.HttpMethod

export type HttpStatus = { name: string, ordinal: number, code: number }

local function status(name: string, ordinal: number, code: number): HttpStatus
	return table.freeze({ name = name, ordinal = ordinal, code = code })
end

-- Defines the status of an HTTP request.
Http.HttpStatus = table.freeze({
	UNKNOWN_STATUS = status("UNKNOWN_STATUS", 0, -1),

	-- 1xx - informational
	CONTINUE = status("CONTINUE", 1, 100),
	SWITCHING_PROTOCOLS = status("SWITCHING_PROTOCOLS", 2, 101),
	PROCESSING = status("PROCESSING", 3, 102),
	EARLY_HINTS = status("EARLY_HINTS", 4, 103),

	-- 2xx - success
	OK = status("OK", 5, 200),
	CREATED = status("CREATED", 6, 201),
	ACCEPTED = status("ACCEPTED", 7, 202),
	NON_AUTHORITATIVE_INFORMATION = status("NON_AUTHORITATIVE_INFORMATION", 8, 203),
	NO_CONTENT = status("NO_CONTENT", 9, 204),
	RESET_CONTENT = status("RESET_CONTENT", 10, 205),
	PARTIAL_CONTENT = status("PARTIAL_CONTENT", 11, 206),
	MULTI_STATUS = status("MULTI_STATUS", 12, 207),
	ALREADY_REPORTED = status("ALREADY_REPORTED", 13, 208),
	IM_USED = status("IM_USED", 14, 226),

	-- 3xx - redirects
	MULTIPLE_CHOICES = status("MULTIPLE_CHOICES", 15, 300),
	MOVED_PERMANENTLY = status("MOVED_PERMANENTLY", 16, 301),
	MOVED_TEMPORARILY = status("MOVED_TEMPORARILY", 17, 302),
	SEE_OTHER = status("SEE_OTHER", 18, 303),
	NOT_MODIFIED = status("NOT_MODIFIED", 19, 304),
	USE_PROXY = status("USE_PROXY", 20, 305),
	SWITCH_PROXY = status("SWITCH_PROXY", 21, 306),
	TEMPORARY_REDIRECT = status("TEMPORARY_REDIRECT", 22, 307),
	PERMANENT_REDIRECT = status("PERMANENT_REDIRECT", 23, 308),

	-- 4xx - client error
	BAD_REQUEST = status("BAD_REQUEST", 24, 400),
	UNAUTHORIZED = status("UNAUTHORIZED", 25, 401),
	PAYMENT_REQUIRED = status("PAYMENT_REQUIRED", 26, 402),
	FORBIDDEN = status("FORBIDDEN", 27, 403),
	NOT_FOUND = status("NOT_FOUND", 28, 404),
	METHOD_NOT_ALLOWED = status("METHOD_NOT_ALLOWED", 29, 405),
	NOT_ACCEPTABLE = status("NOT_ACCEPTABLE", 30, 406),
	PROXY_AUTHENTICATION_REQUIRED = status("PROXY_AUTHENTICATION_REQUIRED", 31, 407),
	REQUEST_TIMEOUT = status("REQUEST_TIMEOUT", 32, 408),
	CONFLICT = status("CONFLICT", 33, 409),
	GONE = status("GONE", 34, 410),
	LENGTH_REQUIRED = status("LENGTH_REQUIRED", 35, 411),
	PRECONDITION_FAILED = status("PRECONDITION_FAILED", 36, 412),
	REQUEST_TOO_LONG = status("REQUEST_TOO_LONG", 37, 413),
	REQUEST_URI_TOO_LONG = status("REQUEST_URI_TOO_LONG", 38, 414),
	UNSUPPORTED_MEDIA_TYPE = status("UNSUPPORTED_MEDIA_TYPE", 39, 415),
	REQUESTED_RANGE_NOT_SATISFIABLE = status("REQUESTED_RANGE_NOT_SATISFIABLE", 40, 416),
	EXPECTATION_FAILED = status("EXPECTATION_FAILED", 41, 417),
	IM_A_TEAPOT = status("IM_A_TEAPOT", 42, 418),
	INSUFFICIENT_SPACE_ON_RESOURCE = status("INSUFFICIENT_SPACE_ON_RESOURCE", 43, 419),
	METHOD_FAILURE = status("METHOD_FAILURE", 44, 420),
	MISDIRECTED_REQUEST = status("MISDIRECTED_REQUEST", 45, 421),
	UNPROCESSABLE_ENTITY = status("UNPROCESSABLE_ENTITY", 46, 422),
	LOCKED = status("LOCKED", 47, 423),
	FAILED_DEPENDENCY = status("FAILED_DEPENDENCY", 48, 424),
	TOO_EARLY = status("TOO_EARLY", 49, 425),
	UPGRADE_REQUIRED = status("UPGRADE_REQUIRED", 50, 426),
	PRECONDITION_REQUIRED = status("PRECONDITION_REQUIRED", 51, 428),
	TOO_MANY_REQUESTS = status("TOO_MANY_REQUESTS", 52, 429),
	REQUEST_HEADER_FIELDS_TOO_LARGE = status("REQUEST_HEADER_FIELDS_TOO_LARGE", 53, 431),
	UNAVAILABLE_FOR_LEGAL_REASONS = status("UNAVAILABLE_FOR_LEGAL_REASONS", 54, 451),

	-- 5xx - server error
	INTERNAL_SERVER_ERROR = status("INTERNAL_SERVER_ERROR", 55, 500),
	NOT_IMPLEMENTED = status("NOT_IMPLEMENTED", 56, 501),
	BAD_GATEWAY = status("BAD_GATEWAY", 57, 502),
	SERVICE_UNAVAILABLE = status("SERVICE_UNAVAILABLE", 58, 503),
	GATEWAY_TIMEOUT = status("GATEWAY_TIMEOUT", 59, 504),
	HTTP_VERSION_NOT_SUPPORTED = status("HTTP_VERSION_NOT_SUPPORTED", 60, 505),
	VARIANT_ALSO_NEGOTIATES = status("VARIANT_ALSO_NEGOTIATES", 61, 506),
	INSUFFICIENT_STORAGE = status("INSUFFICIENT_STORAGE", 62, 507),
	LOOP_DETECTED = status("LOOP_DETECTED", 63, 508),
	NOT_EXTENDED = status("NOT_EXTENDED", 64, 510),
	NETWORK_AUTHENTICATION_REQUIRED = status("NETWORK_AUTHENTICATION_REQUIRED", 65, 511),
})
local HttpStatus = Http.HttpStatus

local byCode: { [number]: HttpStatus } = {}
for _, value in JavaEnum.values(HttpStatus :: any) do
	byCode[(value :: any).code] = value :: any
end

-- HttpStatus.byCode: finds an HTTP status enum by code.
function Http.byCode(code: number): HttpStatus
	return byCode[code] or HttpStatus.UNKNOWN_STATUS
end

local HttpResponse = {}
HttpResponse.__index = HttpResponse
Http.HttpResponse = HttpResponse

export type HttpResponse = typeof(setmetatable(
	{} :: { status: HttpStatus, body: buffer, headers: { { string } } },
	HttpResponse
))

local function newResponse(code: number, body: buffer, headers: { { string } }?): HttpResponse
	return setmetatable({ status = Http.byCode(code), body = body, headers = headers or {} }, HttpResponse)
end

-- Returns the length of received content in bytes, as the headers have it: -1 if they don't.
function HttpResponse.getContentLength(self: HttpResponse): number
	local length = self:getHeader("content-length")
	return if length == nil then -1 else tonumber(length) or -1
end

-- Returns the data of the HTTP response as bytes.
function HttpResponse.getResult(self: HttpResponse): buffer
	return Streams.copyBytes(self:getResultAsStream(), buffer.len(self.body))
end

-- Returns the data of the HTTP response as a string.
function HttpResponse.getResultAsString(self: HttpResponse): string
	return Streams.copyString(self:getResultAsStream(), buffer.len(self.body))
end

-- Returns the data of the HTTP response as an InputStream.
function HttpResponse.getResultAsStream(self: HttpResponse): any
	return ByteArrayInputStream.new(self.body)
end

-- Returns the HttpStatus containing the statusCode of the HTTP response.
function HttpResponse.getStatus(self: HttpResponse): HttpStatus
	return self.status
end

-- Returns the value of the header with the given name in any case, the last if it came more than once, or nil.
function HttpResponse.getHeader(self: HttpResponse, name: string): string?
	for i = #self.headers, 1, -1 do
		if string.lower(self.headers[i][1]) == string.lower(name) then
			return self.headers[i][2]
		end
	end
	return nil
end

-- Returns a Map of the headers: each name's values, in a Seq.
function HttpResponse.getHeaders(self: HttpResponse): ObjectMap.ObjectMap
	local out = ObjectMap.new()
	for _, header in self.headers do
		if not out:containsKey(header[1]) then
			out:put(header[1], Seq.new())
		end
		out:get(header[1]):add(header[2])
	end
	return out
end

-- Exception returned when a 4xx or 5xx error is encountered: status is the error code, and response came with it.
local HttpStatusException: { [string]: any } = setmetatable({}, Throwable) :: any
HttpStatusException.__index = HttpStatusException
Http.HttpStatusException = HttpStatusException

function HttpStatusException.new(message: string, code: HttpStatus, response: HttpResponse): any
	local self: any = Throwable.new("arc.util.Http$HttpStatusException", message)
	self.status = code
	self.response = response
	return setmetatable(self, HttpStatusException :: any)
end

local HttpRequest = {}
HttpRequest.__index = HttpRequest
Http.HttpRequest = HttpRequest

type Fields = {
	methodField: JavaEnum.Value,
	-- The URL to send this request to.
	urlField: string?,
	headers: ObjectMap.ObjectMap,
	-- The time to wait for the HTTP request to be processed, use 0 to block until it is done. The timeout is used for both
	-- the timeout when establishing TCP connection, and the timeout until the first byte of data is received.
	timeoutField: number,
	-- The content to be used in the HTTP request: a GET's query string, or the data that a POST sends.
	contentField: string?,
	-- The content as a stream to be used for a POST for example, to transmit custom data.
	contentStream: any?,
	-- Sets whether 301 and 302 redirects are followed. By default true.
	followRedirects: boolean,
	-- Whether a cross-origin request will include credentials. Default: false
	includeCredentials: boolean,
	-- Handler for 4xx + 5xx errors, as well as exceptions thrown during connection.
	errorHandler: (any) -> (),
}
export type HttpRequest = typeof(setmetatable({} :: Fields, HttpRequest))

function HttpRequest.new(method: JavaEnum.Value?): HttpRequest
	return setmetatable(
		{
			methodField = method or HttpMethod.GET,
			headers = ObjectMap.new(),
			timeoutField = 8000,
			followRedirects = true,
			includeCredentials = false,
			errorHandler = Log.errThrowable :: any,
		} :: Fields,
		HttpRequest
	)
end

function HttpRequest.error(self: HttpRequest, failed: (any) -> ()): HttpRequest
	self.errorHandler = failed
	return self
end

function HttpRequest.method(self: HttpRequest, method: JavaEnum.Value): HttpRequest
	self.methodField = method
	return self
end

function HttpRequest.url(self: HttpRequest, url: string): HttpRequest
	self.urlField = url
	return self
end

function HttpRequest.timeout(self: HttpRequest, timeout: number): HttpRequest
	self.timeoutField = timeout
	return self
end

function HttpRequest.redirects(self: HttpRequest, followRedirects: boolean): HttpRequest
	self.followRedirects = followRedirects
	return self
end

function HttpRequest.credentials(self: HttpRequest, includeCredentials: boolean): HttpRequest
	self.includeCredentials = includeCredentials
	return self
end

function HttpRequest.header(self: HttpRequest, name: string, value: string): HttpRequest
	self.headers:put(name, value)
	return self
end

function HttpRequest.content(self: HttpRequest, content: string?): HttpRequest
	self.contentField = content
	return self
end

function HttpRequest.contentFrom(self: HttpRequest, contentStream: any): HttpRequest
	self.contentStream = contentStream
	return self
end

-- Without a transport, what Java throws where there is no network.
local function unknown(request: HttpRequest, _respond: any, fail: (any) -> ())
	local url = request.urlField :: string
	fail(Throwable.new("java.net.UnknownHostException", string.match(url, "^%w+://([^/:?]*)") or url))
end

-- Sends the request, and gives what comes to success or the error handler. What the handler throws of its own error is
-- lost with the thread that submit runs on, and block's to throw.
local function send(self: HttpRequest, success: (HttpResponse) -> (), blocks: boolean)
	local url = self.urlField
	if url == nil then
		self.errorHandler(Throwable.new("arc.util.ArcRuntimeException", "can't process a HTTP request without URL set"))
		return
	end

	-- As upstream's catches: one around the connection, and one around it all, so a handler that throws is told of that.
	local answered = false
	local function fail(thrown: any)
		answered = true
		local ok, again: any = (pcall :: any)(self.errorHandler, Throwable.of(thrown))
		if not ok then
			local told, lost: any = (pcall :: any)(self.errorHandler, Throwable.of(again))
			if not told and blocks then
				error(lost, 0)
			end
		end
	end

	local request = setmetatable(table.clone(self) :: any, HttpRequest) :: HttpRequest
	if self.methodField == HttpMethod.GET and self.contentField ~= nil and self.contentField ~= "" then
		request.urlField = `{url}?{self.contentField}`
	end

	local transport: any = Http.transport or unknown
	local ok, thrown: any = (pcall :: any)(
		transport,
		request,
		function(code: number, body: buffer, headers: { { string } }?)
			answered = true
			local response = newResponse(code, body, headers)
			local handled, failure = pcall(function()
				--4xx or 5xx error
				if code >= 400 then
					local is = response.status
					self.errorHandler(
						HttpStatusException.new(
							`HTTP request failed with error: {code} ({is.name}, URL = {request.urlField})`,
							is,
							response
						)
					)
				else
					success(response)
				end
			end)
			if not handled then
				fail(failure)
			end
		end,
		fail
	)
	if not ok then
		if answered then
			-- the handlers' own
			error(thrown, 0)
		end
		fail(thrown)
	end
end

-- Submits this request asynchronously.
function HttpRequest.submit(self: HttpRequest, success: (HttpResponse) -> ())
	send(self, success, false)
end

-- Blocks until this request is done.
function HttpRequest.block(self: HttpRequest, success: (HttpResponse) -> ())
	send(self, success, true)
end

local function checked(url: string?): string
	if url == nil then
		error(Throwable.new("java.lang.NullPointerException", "url cannot be null."), 0)
	end
	return url
end

-- Returns a new HttpRequest that must be configured & submitted.
function Http.request(method: JavaEnum.Value, url: string): HttpRequest
	return HttpRequest.new(method):url(checked(url))
end

-- get(url) returns a new GET HttpRequest that must be configured & submitted. With a callback, it is submitted, with an
-- error handler or without.
function Http.get(url: string, callback: ((HttpResponse) -> ())?, failed: ((any) -> ())?): HttpRequest
	local request = Http.request(HttpMethod.GET, url)
	if failed ~= nil then
		request:error(failed)
	end
	if callback ~= nil then
		request:submit(callback)
	end
	return request
end

-- post(url) and post(url, content) return a new POST HttpRequest that must be configured & submitted. post(url, callback)
-- submits it.
function Http.post(url: string, a: (string | ((HttpResponse) -> ()))?): HttpRequest
	local request = Http.request(HttpMethod.POST, url)
	if type(a) == "function" then
		request:submit(a)
	else
		request:content(a :: string?)
	end
	return request
end

return Http
