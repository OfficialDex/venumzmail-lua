local M = {}

local exact_fixes = {
    ["count must be a number"]                                                    = "pass count as an int, e.g. create_inboxes({count=3}) not count='3'",
    ["max 50 inboxes per request"]                                                = "request 50 or fewer inboxes per call, loop if you need more",
    ["count must be at least 1"]                                                  = "count needs to be 1 or higher",
    ["use 'usernames' array when creating multiple inboxes with custom names"]    = "use create_inboxes({usernames={...}}) instead of username= when count > 1",
    ["username is required"]                                                      = "pass a non-empty username, or leave it out for a random one",
    ["username must be at least 3 characters"]                                    = "usernames need to be 3-25 characters",
    ["username must be at most 25 characters"]                                    = "usernames need to be 3-25 characters",
    ["username can only contain letters, numbers, dots, underscores and hyphens"] = "remove spaces or special characters from the username",
    ["username_length must be between 3 and 25"]                                  = "pass a username_length between 3 and 25",
    ["invalid domain"]                                                            = "use one of venumzmail's built-in domains, or a custom domain/subdomain you've already registered",
    ["invalid domain or domain not connected to your account"]                    = "register the domain first with add_domain(), or use a built-in domain",

    ["inbox not found"]       = "check the email is spelled right and belongs to this account/guest ip, or create a new one with create_inbox()",
    ["inbox expired"]         = "call reactivate(email) to extend it, or create a new inbox",
    ["this inbox is private"] = "private inboxes can't be read with email_login()/email_stream(), use get_messages()/stream() with the owner's api key instead",

    ["message not found"]    = "this message id doesn't exist, grab a fresh one from get_messages() instead of reusing an old one",
    ["attachment not found"] = "the attachment id is wrong, or it's from a private inbox you tried with public=true (or vice versa)",
    ["file not found on disk"] = "the attachment record exists but the file is missing on the server, nothing to do client-side",

    ["provide emails array or count"] = "pass delete_inboxes({emails={...}}) or delete_inboxes({count=N})",

    ["unauthorized"]                      = "check the api_key you passed to VMail.new(), it should start with vz-, or you're trying a guest-blocked feature",
    ["custom domains require a paid plan"] = "this feature needs a paid plan (shadow, pulse, or phantom), free plan and guests can't use it",

    ["domain is required"]                           = "pass a domain string, e.g. add_domain('example.com')",
    ["invalid domain format"]                        = "make sure the domain has a valid format like example.com",
    ["this domain is already in our system"]         = "that's already one of venumzmail's built-in domains, you don't need to add it",
    ["you already added this domain"]                = "you've already registered this domain on your account",
    ["this domain is already claimed by another user"] = "pick a different domain, this one is owned by someone else",
    ["domain not found"]                             = "you can only remove a domain you've already added with add_domain()",
    ["MX record not found"]                          = "add an MX record on your domain pointing to mail.venumzmail.xyz with priority 10, then try again",
    ["failed to configure domain on our server"]     = "this is a server-side issue, try again shortly",

    ["label is required"]                                                = "pass a label string, e.g. add_subdomain('team', 'venumzmail.lol')",
    ["base_domain is required"]                                          = "pass a built-in base_domain like 'venumzmail.lol'",
    ["invalid subdomain label, use 2-30 alphanumeric chars or hyphens"] = "labels need to be 2-30 letters/numbers/hyphens",
    ["base_domain must be one of our built-in domains"]                 = "pick a domain from the built-in list, not a custom one",
    ["this subdomain is reserved"]                                       = "pick a different label, this one is reserved",
    ["you already registered this subdomain"]                            = "you've already registered this exact subdomain",
    ["subdomain already taken"]                                          = "pick a different label, someone else registered this one",
    ["failed to configure subdomain on our server"]                      = "this is a server-side issue, try again shortly",
    ["subdomain is required"]                                            = "pass the full subdomain string to remove_subdomain(), e.g. 'team.venumzmail.lol'",
    ["subdomain not found"]                                              = "you can only remove a subdomain you've already registered",

    ["too many requests"]  = "you're sending requests faster than your plan allows, slow down or add a short sleep between calls",
    ["your ip is blocked"] = "your ip has been blocked, contact support if you think this is wrong",
    ["account suspended"]  = "your account has been suspended, contact support",
    ["something went wrong"] = "this is a server-side issue, try again shortly",
}

local function guess_fix(msg)
    msg = (msg or ""):match("^%s*(.-)%s*$")
    if exact_fixes[msg] then
        return exact_fixes[msg]
    end

    local lower = msg:lower()
    if lower:match("^username '") and msg:find(":") then
        return "fix the username mentioned in the error, usernames need to be 3-25 characters with only letters/numbers/dots/underscores/hyphens"
    end
    if lower:find("already exists") then
        return "that username/domain combo is taken, pick a different username or leave it blank for a random one"
    end
    if lower:find("inbox limit reached") then
        return "delete an old inbox with delete_inboxes() first, or upgrade your plan"
    end
    if lower:find("usernames array must have exactly") then
        return "make sure #usernames matches the count you passed"
    end
    return nil
end

local function supports_color()
    local term = os.getenv("TERM") or ""
    local colorterm = os.getenv("COLORTERM") or ""
    return term ~= "dumb" and (term:find("color") or colorterm ~= "")
end

local function fmt_error(kind, msg, fix)
    local out
    if supports_color() then
        local red   = "\27[91m"
        local green = "\27[92m"
        local reset = "\27[0m"
        out = "\n" .. red .. kind .. ":" .. reset .. " " .. msg
        if fix then
            out = out .. "\n" .. green .. "fix:" .. reset .. " " .. fix
        end
    else
        out = "\n" .. kind .. ": " .. msg
        if fix then
            out = out .. "\nfix: " .. fix
        end
    end
    return out
end


local function make_error(kind)
    local cls = {}
    cls.__index = cls
    cls._kind = kind

    function cls.new(msg, status_code)
        local fix = guess_fix(msg)
        return setmetatable({
            message     = msg,
            fix         = fix,
            status_code = status_code,
            _str        = fmt_error(kind, msg, fix),
        }, cls)
    end

    function cls:__tostring()
        return self._str
    end

    return cls
end

M.venumzerror   = make_error("error")
M.authError     = make_error("error")
M.rateLimitError = make_error("error")
M.notFoundError = make_error("error")
M.apiError      = make_error("error")

function M.is_auth(err)       return getmetatable(err) == M.authError end
function M.is_rate_limit(err) return getmetatable(err) == M.rateLimitError end
function M.is_not_found(err)  return getmetatable(err) == M.notFoundError end
function M.is_api_error(err)  return getmetatable(err) == M.apiError end

return M

