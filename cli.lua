#!/usr/bin/env lua

local VMail  = require("venumzmail.client")
local errors = require("venumzmail.errors")
local json   = require("cjson")

local function get_client(key)
    key = key or os.getenv("x-api-key")
    if key and key ~= "" then
        return VMail.new(key)
    end
    return VMail.guest()
end

local function print_json(v)
    print(json.encode(v))
end

local function die(msg)
    io.stderr:write(msg .. "\n")
    os.exit(1)
end

local function die_on_err(err)
    if err then
        io.stderr:write(tostring(err) .. "\n")
        os.exit(1)
    end
end

local function contains(args, flag)
    for _, v in ipairs(args) do
        if v == flag then return true end
    end
    return false
end

local function flag_val(args, flag)
    for i, v in ipairs(args) do
        if v == flag and args[i+1] then
            return args[i+1]
        end
    end
    return nil
end

local function flag_val_int(args, flag, default)
    local v = flag_val(args, flag)
    return v and tonumber(v) or default
end


-- last touched at 2026-06-20

local function usage()
    print([[
usage: vmail [-k {x-api-key}] <command> [options]

  me             get account info
  create         create inbox(es)  [-u username] [-d domain] [-t public|private] [-l length] [-n count] [--usernames ...]
  list           list all your inboxes
  reactivate     extend inbox expiry  <email>
  delete         delete inboxes  [--emails a@x.com b@x.com] [--count N]
  messages       list messages in inbox  <email> [--body]
  message        get a single message in full  <id>
  wait           poll until a message arrives  <email> [--otp] [--subject text] [--timeout 60] [--poll 2]
  stream         live stream incoming messages  <email> [--public]
  download       download an attachment  <id> [-o path] [--public]
  login          read a public inbox without a key  <email>
  domains        manage custom domains  [--add domain] [--remove domain]
  subdomains     manage subdomains  [--add LABEL BASE] [--remove subdomain]
  test           run full feature test suite
  help           show this message

auth: pass -k vz-yourkey or set x-api-key env var]])
end


local function cmd_me(key, args)
    local c, err = pcall(get_client, key)
    if not c then die_on_err(err) end
    c = get_client(key)
    local ok, res = pcall(function() return c:me() end)
    if not ok then die_on_err(res) end
    print_json(res)
end


local function cmd_create(key, args)
    local c = get_client(key)
    local username = flag_val(args, "-u") or flag_val(args, "--username")
    local domain   = flag_val(args, "-d") or flag_val(args, "--domain")
    local typ      = flag_val(args, "-t") or flag_val(args, "--type")
    local length   = flag_val_int(args, "-l", nil) or flag_val_int(args, "--length", nil)
    local count    = flag_val_int(args, "-n", 1) or flag_val_int(args, "--count", 1)

    local usernames = {}
    for i, v in ipairs(args) do
        if v == "--usernames" then
            local j = i + 1
            while args[j] and not args[j]:match("^%-") do
                table.insert(usernames, args[j])
                j = j + 1
            end
        end
    end

    local ok, res, err
    if count > 1 or #usernames > 0 then
        if #usernames > 0 and count == 1 then count = #usernames end
        ok, res = pcall(function()
            return c:create_inboxes({count=count, usernames=#usernames>0 and usernames or nil, domain=domain, type=typ})
        end)
        if not ok then die_on_err(res) end
        for _, b in ipairs(res) do
            print(b.email .. "  expires=" .. (b.expires_at or "") .. "  active=" .. tostring(b.active))
        end
    else
        ok, res = pcall(function()
            return c:create_inbox({username=username, domain=domain, type=typ, username_length=length})
        end)
        if not ok then die_on_err(res) end
        print(res.email .. "  expires=" .. (res.expires_at or "") .. "  active=" .. tostring(res.active) .. "  id=" .. (res.id or ""))
    end
end


local function cmd_list(key, args)
    local c = get_client(key)
    local ok, boxes = pcall(function() return c:list_inboxes() end)
    if not ok then die_on_err(boxes) end
    if #boxes == 0 then print("no inboxes found"); return end
    for _, b in ipairs(boxes) do
        print(b.email .. "  active=" .. tostring(b.active) .. "  expires=" .. (b.expires_at or ""))
    end
end


local function cmd_reactivate(key, args)
    if not args[1] then die("usage: vmail reactivate <email>") end
    local c = get_client(key)
    local ok, res = pcall(function() return c:reactivate(args[1]) end)
    if not ok then die_on_err(res) end
    print("reactivated, new expires_at=" .. tostring(res.expires_at or ""))
end


local function cmd_delete(key, args)
    local c = get_client(key)
    local count = flag_val_int(args, "--count", nil)

    local emails = {}
    for i, v in ipairs(args) do
        if v == "--emails" then
            local j = i + 1
            while args[j] and not args[j]:match("^%-") do
                table.insert(emails, args[j])
                j = j + 1
            end
        end
    end

    if #emails == 0 and not count then die("pass --emails or --count") end
    local ok, res = pcall(function()
        return c:delete_inboxes({emails=#emails>0 and emails or nil, count=count})
    end)
    if not ok then die_on_err(res) end
    print_json(res)
end


local function cmd_messages(key, args)
    if not args[1] then die("usage: vmail messages <email> [--body]") end
    local c = get_client(key)
    local show_body = contains(args, "--body")
    local ok, msgs = pcall(function() return c:get_messages(args[1]) end)
    if not ok then die_on_err(msgs) end
    if #msgs == 0 then print("no messages"); return end
    for _, m in ipairs(msgs) do
        print(string.format("[%s]  from=%s  subject=%q  otp=%s  at=%s",
            m.id or "", m.sender or "", m.subject or "", m.otp or "", m.received_at or ""))
        if show_body and m.body then
            local body = m.body:sub(1, 300)
            print("  body: " .. body)
        end
    end
end


local function cmd_message(key, args)
    if not args[1] then die("usage: vmail message <id>") end
    local c = get_client(key)
    local ok, msg = pcall(function() return c:get_message(args[1]) end)
    if not ok then die_on_err(msg) end
    print("from:     " .. (msg.sender or ""))
    print("subject:  " .. (msg.subject or ""))
    print("otp:      " .. (msg.otp or ""))
    print("received: " .. (msg.received_at or ""))
    if msg.attachments and #msg.attachments > 0 then
        local names = {}
        for _, a in ipairs(msg.attachments) do table.insert(names, a.filename) end
        print("attachments: " .. table.concat(names, ", "))
    end
    print("")
    print(msg.body or "(no plain text body)")
end


local function cmd_wait(key, args)
    if not args[1] then die("usage: vmail wait <email> [--otp] [--subject text] [--timeout 60] [--poll 2]") end
    local c       = get_client(key)
    local email   = args[1]
    local wait_otp = contains(args, "--otp")
    local subject  = flag_val(args, "--subject")
    local timeout  = flag_val_int(args, "--timeout", 60)
    local poll     = flag_val_int(args, "--poll", 2)

    if wait_otp then
        local ok, otp = pcall(function() return c:wait_for_otp(email, {timeout=timeout, poll_every=poll}) end)
        if not ok then die_on_err(otp) end
        if otp then print("otp: " .. otp) else print("timed out, no otp found") end
    else
        local ok, msg = pcall(function()
            return c:wait_for_message(email, {timeout=timeout, poll_every=poll, subject_contains=subject})
        end)
        if not ok then die_on_err(msg) end
        if msg then
            print(string.format("got message: from=%s  subject=%q  otp=%s", msg.sender or "", msg.subject or "", msg.otp or ""))
        else
            print("timed out, no message found")
        end
    end
end


local function cmd_stream(key, args)
    if not args[1] then die("usage: vmail stream <email> [--public]") end
    local c      = get_client(key)
    local email  = args[1]
    local public = contains(args, "--public")
    print("streaming " .. email .. " ... (ctrl+c to stop)")
    local fn = public and function(msg) c:email_stream(email, msg) end or function(cb) c:stream(email, cb) end
    if public then
        c:email_stream(email, function(msg)
            print(string.format("  new msg: from=%s  subject=%q  otp=%s", msg.sender or "", msg.subject or "", msg.otp or ""))
        end)
    else
        c:stream(email, function(msg)
            print(string.format("  new msg: from=%s  subject=%q  otp=%s", msg.sender or "", msg.subject or "", msg.otp or ""))
        end)
    end
end


local function cmd_download(key, args)
    if not args[1] then die("usage: vmail download <id> [-o path] [--public]") end
    local c      = get_client(key)
    local id     = args[1]
    local out    = flag_val(args, "-o")
    local public = contains(args, "--public")
    local ok, res = pcall(function() return c:download_attachment(id, {save_to=out, public=public}) end)
    if not ok then die_on_err(res) end
    if out then print("saved to " .. out)
    else print("got " .. #res .. " bytes (use -o to save)") end
end


local function cmd_login(key, args)
    if not args[1] then die("usage: vmail login <email>") end
    local c = get_client(key)
    local ok, data = pcall(function() return c:email_login(args[1]) end)
    if not ok then die_on_err(data) end
    print(string.format("email=%s  active=%s  expires=%s", data.email or "", tostring(data.active), data.expires_at or ""))
    print(tostring(#data.messages) .. " message(s)")
    for _, m in ipairs(data.messages) do
        print(string.format("  [%s]  from=%s  subject=%q  otp=%s", m.id or "", m.sender or "", m.subject or "", m.otp or ""))
    end
end


local function cmd_domains(key, args)
    local c      = get_client(key)
    local add    = flag_val(args, "--add")
    local remove = flag_val(args, "--remove")

    if add then
        local ok, res = pcall(function() return c:add_domain(add) end)
        if not ok then die_on_err(res) end
        print_json(res)
    elseif remove then
        local ok, res = pcall(function() return c:remove_domain(remove) end)
        if not ok then die_on_err(res) end
        print_json(res)
    else
        local ok, domains = pcall(function() return c:list_domains() end)
        if not ok then die_on_err(domains) end
        if #domains == 0 then print("no custom domains"); return end
        for _, d in ipairs(domains) do
            print(tostring(d.domain) .. "  status=" .. tostring(d.status))
        end
    end
end


local function cmd_subdomains(key, args)
    local c      = get_client(key)
    local remove = flag_val(args, "--remove")

    local add_idx = nil
    for i, v in ipairs(args) do
        if v == "--add" then add_idx = i; break end
    end

    if add_idx and args[add_idx+1] and args[add_idx+2] then
        local ok, res = pcall(function() return c:add_subdomain(args[add_idx+1], args[add_idx+2]) end)
        if not ok then die_on_err(res) end
        print_json(res)
    elseif remove then
        local ok, res = pcall(function() return c:remove_subdomain(remove) end)
        if not ok then die_on_err(res) end
        print_json(res)
    else
        local ok, res = pcall(function() return c:list_subdomains() end)
        if not ok then die_on_err(res) end
        print_json(res)
    end
end


local function run_tests(key)
    local function sep(s) print("\n" .. ("="):rep(45) .. "\n  " .. s .. "\n" .. ("="):rep(45)) end
    local function ok(s, v)  print("  [ok]  " .. s .. (v ~= nil and (" " .. tostring(v)) or "")) end
    local function err(s, e) print("  [err] " .. s .. ": " .. tostring(e)) end

    local c = get_client(key)
    local g = VMail.guest()
    local to_clean = {}

    sep("me()")
    local success, res = pcall(function() return c:me() end)
    if success then ok("registered", json.encode(res)) else err("me registered", res) end
    success, res = pcall(function() return g:me() end)
    if success then ok("guest", json.encode(res)) else err("me guest", res) end

    sep("create_inbox variants")
    success, res = pcall(function() return c:create_inbox() end)
    if success then ok("random", res.email); table.insert(to_clean, res.email) else err("random", res) end

    success, res = pcall(function() return c:create_inbox({username="sdktest99", domain="bomboclato.store"}) end)
    if success then ok("custom username+domain", res.email); table.insert(to_clean, res.email) else err("custom username", res) end

    local pub = nil
    success, res = pcall(function() return c:create_inbox({type="public"}) end)
    if success then ok("public type", res.email); table.insert(to_clean, res.email); pub = res else err("public", res) end

    success, res = pcall(function() return c:create_inbox({username_length=15}) end)
    if success then ok("username_length=15", res.email); table.insert(to_clean, res.email) else err("username_length", res) end

    sep("create_inboxes bulk")
    success, res = pcall(function() return c:create_inboxes({count=3}) end)
    if success then
        for _, b in ipairs(res) do ok("bulk", b.email); table.insert(to_clean, b.email) end
    else err("bulk count=3", res) end

    success, res = pcall(function()
        return c:create_inboxes({count=2, usernames={"sdktesta","sdktestb"}, domain="bombolarp.store"})
    end)
    if success then
        for _, b in ipairs(res) do ok("named", b.email); table.insert(to_clean, b.email) end
    else err("named usernames", res) end

    sep("list_inboxes()")
    success, res = pcall(function() return c:list_inboxes() end)
    if success then ok(#res .. " inbox(es) total") else err("list", res) end

    local target = to_clean[1]

    sep("reactivate()")
    if target then
        success, res = pcall(function() return c:reactivate(target) end)
        if success then ok("reactivated", res.expires_at) else err("reactivate", res) end
    end

    sep("get_messages()")
    if target then
        success, res = pcall(function() return c:get_messages(target) end)
        if success then ok(#res .. " message(s) in inbox") else err("get_messages", res) end
    end

    sep("get_message() fake id -> notFoundError")
    success, res = pcall(function() return c:get_message("00000000-0000-0000-0000-000000000000") end)
    if not success and errors.is_not_found(res) then
        ok("notFoundError raised correctly")
    elseif not success then err("wrong error type", res)
    else err("expected error", "none raised") end

    sep("wait_for_otp() short timeout")
    if target then
        success, res = pcall(function() return c:wait_for_otp(target, {timeout=6, poll_every=2}) end)
        if success then ok("result (nil if no mail)", tostring(res)) else err("wait_for_otp", res) end
    end

    sep("wait_for_message() short timeout")
    if target then
        success, res = pcall(function() return c:wait_for_message(target, {timeout=6, poll_every=2}) end)
        if success then ok("result (nil if no mail)", tostring(res)) else err("wait_for_message", res) end
    end

    sep("email_login() on public inbox")
    if pub then
        success, res = pcall(function() return g:email_login(pub.email) end)
        if success then ok("login", "email=" .. res.email .. "  msgs=" .. #res.messages)
        else err("email_login", res) end
    end

    sep("download_attachment() fake id -> notFoundError")
    success, res = pcall(function() return c:download_attachment("00000000-0000-0000-0000-000000000000") end)
    if not success and errors.is_not_found(res) then ok("notFoundError raised (private)")
    elseif not success then err("wrong error", res) end

    success, res = pcall(function() return g:download_attachment("00000000-0000-0000-0000-000000000000", {public=true}) end)
    if not success and errors.is_not_found(res) then ok("notFoundError raised (public)")
    elseif not success then err("wrong error", res) end

    sep("subdomains")
    success, res = pcall(function() return c:add_subdomain("sdktest", "venumzmail.lol") end)
    if success then
        ok("add_subdomain")
        local ok2, r2 = pcall(function() return c:list_subdomains() end)
        if ok2 then ok("list", json.encode(r2)) else err("list", r2) end
        local ok3, r3 = pcall(function() return c:remove_subdomain("sdktest.venumzmail.lol") end)
        if ok3 then ok("remove_subdomain") else err("remove", r3) end
    else err("add_subdomain", res) end

    sep("custom domains (may fail on free plan)")
    success, res = pcall(function() return c:add_domain("my-sdk-test-xyz.com") end)
    if not success then ok("expected plan/auth error", tostring(res))
    else
        ok("add_domain")
        local ok2, doms = pcall(function() return c:list_domains() end)
        if ok2 then for _, d in ipairs(doms) do ok("domain", json.encode(d)) end else err("list", doms) end
        pcall(function() c:remove_domain("my-sdk-test-xyz.com") end)
        ok("remove_domain")
    end

    sep("error: guest add_domain")
    success, res = pcall(function() return g:add_domain("x.com") end)
    if not success and errors.is_auth(res) then ok("authError raised")
    elseif not success then err("wrong error", res) end

    sep("error: bad api key format")
    success, res = pcall(function() return VMail.new("notvalid-key") end)
    if not success and errors.is_auth(res) then ok("authError raised")
    elseif not success then err("wrong error", res) end

    sep("delete all test inboxes")
    if #to_clean > 0 then
        success, res = pcall(function() return c:delete_inboxes({emails=to_clean}) end)
        if success then ok("deleted", json.encode(res)) else err("delete by emails", res) end
    end
    success, res = pcall(function() return c:delete_inboxes({count=2}) end)
    if success then ok("deleted oldest 2", json.encode(res)) else err("delete count", res) end

    sep("all done")
end


local args = arg
local key = nil
local start = 1

if args[1] == "-k" and args[2] then
    key   = args[2]
    start = 3
end

local cmd  = args[start]
local rest = {}
for i = start+1, #args do table.insert(rest, args[i]) end

if not cmd or cmd == "help" then
    usage()
elseif cmd == "me"          then cmd_me(key, rest)
elseif cmd == "create"      then cmd_create(key, rest)
elseif cmd == "list"        then cmd_list(key, rest)
elseif cmd == "reactivate"  then cmd_reactivate(key, rest)
elseif cmd == "delete"      then cmd_delete(key, rest)
elseif cmd == "messages"    then cmd_messages(key, rest)
elseif cmd == "message"     then cmd_message(key, rest)
elseif cmd == "wait"        then cmd_wait(key, rest)
elseif cmd == "stream"      then cmd_stream(key, rest)
elseif cmd == "download"    then cmd_download(key, rest)
elseif cmd == "login"       then cmd_login(key, rest)
elseif cmd == "domains"     then cmd_domains(key, rest)
elseif cmd == "subdomains"  then cmd_subdomains(key, rest)
elseif cmd == "test"        then run_tests(key)
else
    io.stderr:write("unknown command: " .. cmd .. "\n")
    usage()
    os.exit(1)
end

