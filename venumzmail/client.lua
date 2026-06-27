local json    = require("cjson")
local http    = require("socket.http")
local https   = require("ssl.https")
local ltn12   = require("ltn12")
local errors  = require("venumzmail.errors")
local models  = require("venumzmail.models")
local welcome = require("venumzmail.welcome")

local base_url = "https://api.venumzmail.xyz"

local VMail = {}
VMail.__index = VMail


function VMail.new(api_key, timeout)
    if api_key and not api_key:match("^vz%-") then
        error(errors.authError.new("api key looks wrong, should start with vz-"))
    end

    local self = setmetatable({
        api_key = api_key,
        guest   = api_key == nil,
        timeout = timeout or 15,
    }, VMail)

    welcome.show_welcome_if_first_time()
    return self
end

function VMail.guest(timeout)
    return VMail.new(nil, timeout)
end


local function parse_body(body)
    local ok, data = pcall(json.decode, body)
    if ok then return data end
    return {}
end

function VMail:_request(method, path, payload)
    local url     = base_url .. path
    local body    = payload and json.encode(payload) or nil
    local resp_body = {}

    local headers = {
        ["Content-Type"] = "application/json",
    }
    if self.api_key then
        headers["x-api-key"] = self.api_key
    end
    if body then
        headers["Content-Length"] = #body
    end

    local src = body and ltn12.source.string(body) or nil

    local resp, status = https.request({
        url     = url,
        method  = method,
        headers = headers,
        source  = src,
        sink    = ltn12.sink.table(resp_body),
    })

    if not resp then
        error(errors.apiError.new("request failed: " .. tostring(status)))
    end

    local raw = table.concat(resp_body)
    local data = parse_body(raw)

    if status == 401 then
        error(errors.authError.new("unauthorized, check your api key"))
    end
    if status == 404 then
        error(errors.notFoundError.new(data.error or "not found"))
    end
    if status == 429 then
        error(errors.rateLimitError.new("too many requests for your plan"))
    end
    if status >= 400 then
        local msg = data.error or data.message or raw
        error(errors.apiError.new(msg, status))
    end

    return data
end

function VMail:_require_key(feature)
    if self.guest then
        error(errors.authError.new(feature .. " needs a real api key, guests (no key) can't use this"))
    end
end


function VMail:me()
    return self:_request("GET", "/me")
end


function VMail:create_inbox(opts)
    opts = opts or {}
    local body = {count = 1, type = opts.type or "private"}
    if opts.username       then body.username        = opts.username end
    if opts.domain         then body.domain          = opts.domain end
    if opts.username_length then body.username_length = opts.username_length end

    local data = self:_request("POST", "/create", body)
    return models.inbox.new(data.inboxes[1])
end


function VMail:create_inboxes(opts)
    opts = opts or {}
    local body = {count = opts.count or 1, type = opts.type or "private"}
    if opts.usernames then body.usernames = opts.usernames end
    if opts.domain    then body.domain    = opts.domain end

    local data = self:_request("POST", "/create", body)
    local result = {}
    for _, i in ipairs(data.inboxes or {}) do
        table.insert(result, models.inbox.new(i))
    end
    return result
end


function VMail:list_inboxes()
    local data = self:_request("GET", "/inboxes")
    local result = {}
    for _, i in ipairs(data.inboxes or {}) do
        table.insert(result, models.inbox.new(i))
    end
    return result
end


function VMail:reactivate(email)
    return self:_request("POST", "/reactivate", {email = email})
end


function VMail:delete_inboxes(opts)
    opts = opts or {}
    local body = {}
    if opts.emails then body.emails = opts.emails end
    if opts.count  then body.count  = opts.count end
    return self:_request("DELETE", "/delete-inboxes", body)
end


function VMail:get_messages(email)
    local data = self:_request("GET", "/inbox/" .. email)
    local result = {}
    for _, m in ipairs(data.messages or {}) do
        table.insert(result, models.message.new(m))
    end
    return result
end


function VMail:get_message(message_id)
    local data = self:_request("GET", "/message/" .. message_id)
    return models.message.new(data)
end


function VMail:wait_for_message(email, opts)
    opts = opts or {}
    local timeout         = opts.timeout or 60
    local poll_every      = opts.poll_every or 2
    local subject_contains = opts.subject_contains

    local deadline = os.time() + timeout

    while os.time() < deadline do
        local msgs = self:get_messages(email)
        if #msgs > 0 then
            if not subject_contains then
                return msgs[1]
            end
            for _, m in ipairs(msgs) do
                if m.subject and m.subject:lower():find(subject_contains:lower(), 1, true) then
                    return m
                end
            end
        end
        os.execute("sleep " .. poll_every)
    end

    return nil
end


function VMail:wait_for_otp(email, opts)
    opts = opts or {}
    local timeout    = opts.timeout or 60
    local poll_every = opts.poll_every or 2

    local deadline = os.time() + timeout

    while os.time() < deadline do
        for _, m in ipairs(self:get_messages(email)) do
            if m.otp and m.otp ~= "" then
                return m.otp
            end
        end
        os.execute("sleep " .. poll_every)
    end

    return nil
end


function VMail:stream(email, callback)
    local url = base_url .. "/stream/" .. email
    local headers = {"Content-Type: application/json"}
    if self.api_key then
        table.insert(headers, "x-api-key: " .. self.api_key)
    end

    local header_str = table.concat(headers, "\r\n")
    local cmd = string.format(
        "curl -sN -H %q -H %q %q",
        "Content-Type: application/json",
        self.api_key and ("x-api-key: " .. self.api_key) or "x-dummy: x",
        url
    )

    local handle = io.popen(cmd)
    if not handle then return end

    for line in handle:lines() do
        if line:match("^data:") then
            local payload_str = line:sub(6):match("^%s*(.-)%s*$")
            local ok, payload = pcall(json.decode, payload_str)
            if ok then
                if payload.error then
                    break
                end
                callback(models.message.new(payload))
            end
        end
    end

    handle:close()
end


function VMail:email_login(email)
    local data = self:_request("GET", "/email-login/" .. email)
    local msgs = {}
    for _, m in ipairs(data.messages or {}) do
        table.insert(msgs, models.message.new(m))
    end
    data.messages = msgs
    return data
end


function VMail:email_stream(email, callback)
    local url = base_url .. "/email-stream/" .. email
    local cmd = string.format("curl -sN %q", url)

    local handle = io.popen(cmd)
    if not handle then return end

    for line in handle:lines() do
        if line:match("^data:") then
            local payload_str = line:sub(6):match("^%s*(.-)%s*$")
            local ok, payload = pcall(json.decode, payload_str)
            if ok then
                if payload.error then
                    break
                end
                callback(models.message.new(payload))
            end
        end
    end

    handle:close()
end


function VMail:download_attachment(attachment_id, opts)
    opts = opts or {}
    local public  = opts.public or false
    local save_to = opts.save_to

    if not public then
        self:_require_key("download_attachment() for a private inbox")
    end

    local path = public and ("/public-attachment/" .. attachment_id) or ("/attachment/" .. attachment_id)
    local url  = base_url .. path

    local resp_body = {}
    local headers = {}
    if self.api_key and not public then
        headers["x-api-key"] = self.api_key
    end

    local resp, status = https.request({
        url     = url,
        method  = "GET",
        headers = headers,
        sink    = ltn12.sink.table(resp_body),
    })

    if not resp then
        error(errors.apiError.new("request failed: " .. tostring(status)))
    end
    if status == 404 then
        error(errors.notFoundError.new("attachment not found"))
    end
    if status >= 400 then
        error(errors.apiError.new("download failed", status))
    end

    local data = table.concat(resp_body)

    if save_to then
        local f = io.open(save_to, "wb")
        if not f then error(errors.apiError.new("could not open file: " .. save_to)) end
        f:write(data)
        f:close()
        return save_to
    end

    return data
end


function VMail:add_domain(domain)
    self:_require_key("add_domain()")
    return self:_request("POST", "/domains", {domain = domain})
end

function VMail:list_domains()
    self:_require_key("list_domains()")
    local data = self:_request("GET", "/domains")
    return data.domains or {}
end

function VMail:remove_domain(domain)
    self:_require_key("remove_domain()")
    return self:_request("DELETE", "/domains", {domain = domain})
end


function VMail:add_subdomain(label, base_domain)
    self:_require_key("add_subdomain()")
    return self:_request("POST", "/subdomains", {label = label, base_domain = base_domain})
end

function VMail:list_subdomains()
    self:_require_key("list_subdomains()")
    return self:_request("GET", "/subdomains")
end

function VMail:remove_subdomain(subdomain)
    self:_require_key("remove_subdomain()")
    return self:_request("DELETE", "/subdomains", {subdomain = subdomain})
end


return VMail

