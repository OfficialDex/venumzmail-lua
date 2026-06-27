# venumzmail docs

[VenumzMail](https://venumzmail.xyz)'s Official Lua SDK and CLI tool. Create inboxes, read messages, extract OTPs, stream live mail, manage custom domains etc.. Everything which is possible through our API!

---

## Contents

- [Install](#install)
- [Auth](#auth)
- [SDK](#sdk)
  - [VMail](#vmail)
  - [create_inbox](#create_inbox)
  - [create_inboxes](#create_inboxes)
  - [list_inboxes](#list_inboxes)
  - [reactivate](#reactivate)
  - [delete_inboxes](#delete_inboxes)
  - [get_messages](#get_messages)
  - [get_message](#get_message)
  - [wait_for_message](#wait_for_message)
  - [wait_for_otp](#wait_for_otp)
  - [stream](#stream)
  - [email_login](#email_login)
  - [email_stream](#email_stream)
  - [download_attachment](#download_attachment)
  - [me](#me)
  - [Domains](#domains)
  - [Subdomains](#subdomains)
  - [Objects](#objects)
  - [Errors](#errors)
- [CLI](#cli)

---

## Install

```bash
luarocks install venumzmail
```

Or manually install dependencies:

```bash
sudo luarocks install luasocket
sudo luarocks install luasec
sudo luarocks install lua-cjson
```

---

## Auth

Pass your API key when creating a `VMail` instance. Keys always start with `vz-`.

```lua
local VMail = require("venumzmail.client")

local m = VMail.new("vz-yourkey")
```

No key = **guest mode** — tracked by IP, limited to public inboxes and basic creation. Most features require a key.

```lua
local g = VMail.guest()  -- guest
```

---

## SDK

### VMail

```lua
VMail.new(api_key, timeout)
VMail.guest(timeout)
```

| param | type | default | description |
|-------|------|---------|-------------|
| `api_key` | string | `nil` | your API key, must start with `vz-` |
| `timeout` | number | 15 | request timeout in seconds |

```lua
local m = VMail.new("vz-yourkey")
local m = VMail.new("vz-yourkey", 30)
local g = VMail.guest()  -- guest mode
```

---

### create_inbox

Create a single inbox.

```lua
m:create_inbox(opts)
```

| field | type | default | description |
|-------|------|---------|-------------|
| `username` | string | `nil` | custom username, random if omitted |
| `domain` | string | `nil` | domain to use, random built-in if omitted |
| `type` | string | `"private"` | `"private"` or `"public"` |
| `username_length` | number | `nil` | length of random username (3–25) |

Returns an `inbox` object.

```lua
local box = m:create_inbox()
local box = m:create_inbox({username="myinbox", domain="bomboclato.store"})
local box = m:create_inbox({type="public"})
local box = m:create_inbox({username_length=15})

print(box.email)      -- myinbox@bomboclato.store
print(box.expires_at) -- 2026-06-20T10:30:00Z
print(box.active)     -- true
```

---

### create_inboxes

Create multiple inboxes in one call (up to 50).

```lua
m:create_inboxes(opts)
```

| field | type | default | description |
|-------|------|---------|-------------|
| `count` | number | required | how many inboxes to create |
| `usernames` | table | `nil` | custom usernames, must match `count` if passed |
| `domain` | string | `nil` | domain for all inboxes |
| `type` | string | `"private"` | `"private"` or `"public"` |

Returns a table of `inbox` objects.

```lua
local boxes = m:create_inboxes({count=5})

local boxes = m:create_inboxes({
    count     = 3,
    usernames = {"alice", "bob", "carol"},
    domain    = "bomboclato.store",
})

for _, box in ipairs(boxes) do
    print(box.email)
end
```

---

### list_inboxes

List all inboxes on your account.

```lua
m:list_inboxes()
```

Returns a table of `inbox` objects.

```lua
local boxes = m:list_inboxes()
for _, box in ipairs(boxes) do
    print(box.email, box.active)
end
```

---

### reactivate

Extend an inbox's expiry.

```lua
m:reactivate(email)
```

Returns a table with the new `expires_at`.

```lua
local res = m:reactivate("myinbox@bomboclato.store")
print(res.expires_at)
```

---

### delete_inboxes

Delete inboxes by email list or wipe the oldest N.

```lua
m:delete_inboxes(opts)
```

Pass one of `emails` or `count` — not both.

```lua
m:delete_inboxes({emails={"a@bomboclato.store", "b@bomboclato.store"}})
m:delete_inboxes({count=3})  -- deletes 3 oldest
```

---

### get_messages

Get all messages in an inbox.

```lua
m:get_messages(email)
```

Returns a table of `message` objects (empty table if no mail yet).

```lua
local msgs = m:get_messages("myinbox@bomboclato.store")
for _, msg in ipairs(msgs) do
    print(msg.sender, msg.subject, msg.otp)
end
```

---

### get_message

Get a single message by its ID.

```lua
m:get_message(message_id)
```

Returns a `message` object. Raises `notFoundError` if ID doesn't exist.

```lua
local msg = m:get_message("48f732e8-c2e0-477e-9073-03a33d89f2cc")
print(msg.body)
print(msg.body_html)
```

---

### wait_for_message

Poll an inbox until a message arrives or timeout is hit.

```lua
m:wait_for_message(email, opts)
```

| field | type | default | description |
|-------|------|---------|-------------|
| `timeout` | number | 60 | seconds before giving up |
| `poll_every` | number | 2 | seconds between checks |
| `subject_contains` | string | `nil` | only match messages with this in the subject |

Returns a `message` object or `nil` if timed out.

```lua
local msg = m:wait_for_message("myinbox@bomboclato.store")

local msg = m:wait_for_message("myinbox@bomboclato.store", {
    timeout          = 120,
    poll_every       = 3,
    subject_contains = "welcome",
})

if msg then
    print(msg.sender, msg.subject)
else
    print("timed out")
end
```

---

### wait_for_otp

Poll an inbox until a message with an OTP is found.

```lua
m:wait_for_otp(email, opts)
```

| field | type | default | description |
|-------|------|---------|-------------|
| `timeout` | number | 60 | seconds before giving up |
| `poll_every` | number | 2 | seconds between checks |

Returns the OTP as a plain string, or `nil` if timed out.

```lua
local otp = m:wait_for_otp("myinbox@bomboclato.store")
print(otp)  -- "482910"
```

---

### stream

Live stream incoming messages for one of your own inboxes via SSE. Takes a callback function called for each message.

```lua
m:stream(email, callback)
```

```lua
m:stream("myinbox@bomboclato.store", function(msg)
    print(msg.sender, msg.subject, msg.otp)
end)
```

---

### email_login

Read a **public** inbox without an API key.

```lua
g:email_login(email)
```

Returns a table with inbox info and a `messages` key containing a list of `message` objects.

```lua
local g = VMail.guest()
local data = g:email_login("public-inbox@bomboclato.store")

print(data.email)
print(data.active)
print(data.expires_at)
for _, msg in ipairs(data.messages) do
    print(msg.sender, msg.subject)
end
```

---

### email_stream

Live stream a **public** inbox without an API key. Takes a callback function.

```lua
g:email_stream(email, callback)
```

```lua
local g = VMail.guest()
g:email_stream("public-inbox@bomboclato.store", function(msg)
    print(msg.sender, msg.subject)
end)
```

---

### download_attachment

Download an attachment by its ID.

```lua
m:download_attachment(attachment_id, opts)
```

| field | type | default | description |
|-------|------|---------|-------------|
| `save_to` | string | `nil` | file path to save to, returns path if given |
| `public` | bool | false | set true for attachments from public inboxes |

Returns the save path if `save_to` is given, otherwise raw bytes as a string.

```lua
-- save to file
local path = m:download_attachment("uuid-here", {save_to="./invoice.pdf"})

-- get bytes
local data = m:download_attachment("uuid-here")

-- public inbox attachment, no key needed
local g = VMail.guest()
g:download_attachment("uuid-here", {save_to="file.pdf", public=true})
```

---

### me

Get account info for the current API key.

```lua
m:me()
```

Returns a raw table.

```lua
local info = m:me()
print(info.email, info.plan)
-- you@example.com  shadow
```

---

### Domains

Manage custom domains on your account. Requires a paid plan.

```lua
m:add_domain(domain)
m:list_domains()
m:remove_domain(domain)
```

Before `add_domain` works, you need to add an MX record on your domain:

```
Type: MX
Host: @
Value: mail.venumzmail.xyz
Priority: 10
```

```lua
m:add_domain("example.com")

local domains = m:list_domains()
for _, d in ipairs(domains) do
    print(d.domain, d.status)
end

m:remove_domain("example.com")
```

---

### Subdomains

Create subdomains on venumzmail's built-in base domains. Requires a registered account.

```lua
m:add_subdomain(label, base_domain)   -- e.g. "team", "venumzmail.lol" → team.venumzmail.lol
m:list_subdomains()
m:remove_subdomain(subdomain)         -- full subdomain e.g. "team.venumzmail.lol"
```

```lua
m:add_subdomain("team", "venumzmail.lol")

local res = m:list_subdomains()
print(res)

-- create an inbox on your subdomain
local box = m:create_inbox({domain="team.venumzmail.lol"})
print(box.email)  -- something@team.venumzmail.lol

m:remove_subdomain("team.venumzmail.lol")
```

---

### Objects

#### inbox

| field | type | description |
|-------|------|-------------|
| `email` | string | full email address |
| `domain` | string | domain part |
| `id` | string | unique inbox ID |
| `active` | bool | whether inbox is active |
| `encrypted` | bool | whether inbox is encrypted |
| `expires_at` | string | ISO 8601 expiry timestamp |
| `created_at` | string | ISO 8601 creation timestamp |

#### message

| field | type | description |
|-------|------|-------------|
| `id` | string | unique message ID |
| `sender` | string | sender email |
| `subject` | string | subject line |
| `body` | string | plain text body |
| `body_html` | string | HTML body |
| `otp` | string or nil | extracted OTP if found, else nil |
| `received_at` | string | ISO 8601 timestamp |
| `attachments` | table | list of attachment objects |

#### attachment

| field | type | description |
|-------|------|-------------|
| `id` | string | attachment ID (use with `download_attachment`) |
| `filename` | string | original filename |
| `size` | number | size in bytes |
| `content_type` | string | MIME type e.g. `application/pdf` |

---

### Errors

All errors print a colored `error:` + `fix:` hint automatically. Use `pcall` to catch them and the `errors.is_*` helpers to check the type.

| helper | when |
|--------|------|
| `errors.is_auth(err)` | bad/missing key, guest trying a restricted feature |
| `errors.is_rate_limit(err)` | too many requests for your plan |
| `errors.is_not_found(err)` | inbox, message, or attachment doesn't exist |
| `errors.is_api_error(err)` | any other 4xx/5xx — has `.status_code` |

```lua
local errors = require("venumzmail.errors")

local ok, err = pcall(function()
    return m:get_message("bad-id")
end)

if not ok then
    if errors.is_not_found(err) then
        print(tostring(err))  -- prints error + fix hint
    elseif errors.is_rate_limit(err) then
        os.execute("sleep 2")
        -- retry
    elseif errors.is_auth(err) then
        print("check your key")
    elseif errors.is_api_error(err) then
        print(err.status_code)
    end
end
```

---

## CLI

### Install

```bash
sudo luarocks install luasocket
sudo luarocks install luasec
sudo luarocks install lua-cjson
```

Then add an alias:
```bash
echo "alias vmail='lua /path/to/cli.lua'" >> ~/.bashrc
source ~/.bashrc
```

### Auth

```bash
# inline
lua cli.lua -k vz-yourkey <command>

# or set once
export x-api-key=vz-yourkey
lua cli.lua <command>
```

No key = guest mode.

---

### Commands

#### `help`
Show all commands.
```bash
lua cli.lua help
```

#### `me`
Get account info.
```bash
lua cli.lua me
```

#### `create`
Create one or more inboxes.

```bash
lua cli.lua create                                              # random
lua cli.lua create -u myinbox -d bomboclato.store              # custom username + domain
lua cli.lua create -t public                                   # public inbox
lua cli.lua create -l 15                                       # random 15-char username
lua cli.lua create -n 5                                        # bulk, 5 random inboxes
lua cli.lua create -n 3 --usernames alice bob carol -d bomboclato.store
```

| flag | short | description |
|------|-------|-------------|
| `--username` | `-u` | custom username |
| `--domain` | `-d` | domain |
| `--type` | `-t` | `private` (default) or `public` |
| `--length` | `-l` | random username length |
| `--count` | `-n` | number of inboxes |
| `--usernames` | | space-separated names for bulk |

#### `list`
List all inboxes.
```bash
lua cli.lua list
```

#### `reactivate`
Extend inbox expiry.
```bash
lua cli.lua reactivate myinbox@bomboclato.store
```

#### `delete`
Delete inboxes.
```bash
lua cli.lua delete --emails a@bomboclato.store b@bomboclato.store
lua cli.lua delete --count 3   # deletes 3 oldest
```

#### `messages`
List messages in an inbox.
```bash
lua cli.lua messages myinbox@bomboclato.store
lua cli.lua messages myinbox@bomboclato.store --body   # include body preview
```

Output per message:
```
[id]  from=sender@x.com  subject='Hello'  otp=  at=2026-06-20T09:00:00Z
```

#### `message`
Get a single message in full.
```bash
lua cli.lua message <message-id>
```

#### `wait`
Block until a message arrives.
```bash
lua cli.lua wait myinbox@bomboclato.store
lua cli.lua wait myinbox@bomboclato.store --otp                        # return just the OTP
lua cli.lua wait myinbox@bomboclato.store --subject "verify"           # filter by subject
lua cli.lua wait myinbox@bomboclato.store --timeout 120 --poll 5
```

| flag | default | description |
|------|---------|-------------|
| `--otp` | off | extract and print just the OTP |
| `--subject` | none | only match messages containing this text in subject |
| `--timeout` | 60 | seconds before giving up |
| `--poll` | 2 | seconds between checks |

#### `stream`
Live stream messages as they arrive. Ctrl+C to stop.
```bash
lua cli.lua stream myinbox@bomboclato.store
lua cli.lua stream public-inbox@bomboclato.store --public   # public inbox, no key needed
```

#### `download`
Download an attachment.
```bash
lua cli.lua download <attachment-id> -o ./invoice.pdf
lua cli.lua download <attachment-id>                  # prints byte count, doesn't save
lua cli.lua download <attachment-id> --public         # public inbox attachment
```

#### `login`
Read a public inbox without a key.
```bash
lua cli.lua login public-inbox@bomboclato.store
```

#### `domains`
Manage custom domains (paid plan only).
```bash
lua cli.lua domains                        # list
lua cli.lua domains --add example.com
lua cli.lua domains --remove example.com
```

#### `subdomains`
Manage subdomains on built-in base domains.
```bash
lua cli.lua subdomains                                  # list
lua cli.lua subdomains --add team venumzmail.lol        # creates team.venumzmail.lol
lua cli.lua subdomains --remove team.venumzmail.lol
```

#### `test`
Run the full feature test suite.
```bash
lua cli.lua test
lua cli.lua -k vz-yourkey test
```


```
// 2026 venumzmail, Inc. All rights reserved.
// Lua SDK by @blaze - https://blazedev.lol
// version 0.1.0
// https://github.com/OfficialDex/venumzmail-go
// This file is part of the venumzmail SDK, licensed under the MIT License.
// last modified: 2026-06-27 00:55 UTC

// Lua version of https://pypi.org/project/venumzmail/, also by @blaze
```
