local M = {}


local inbox = {}
inbox.__index = inbox

function inbox.new(data)
    return setmetatable({
        email      = data.email,
        domain     = data.domain,
        encrypted  = data.encrypted or false,
        expires_at = data.expires_at,
        id         = data.id,
        active     = data.active,
        created_at = data.created_at,
        _raw       = data,
    }, inbox)
end

function inbox:__tostring()
    return "<inbox " .. (self.email or "") .. ">"
end


local attachment = {}
attachment.__index = attachment

function attachment.new(data)
    return setmetatable({
        id           = data.id,
        filename     = data.filename,
        size         = data.size,
        content_type = data.content_type,
        _raw         = data,
    }, attachment)
end

function attachment:__tostring()
    return "<attachment " .. (self.filename or "") .. ">"
end


local message = {}
message.__index = message

function message.new(data)
    local attachments = {}
    for _, a in ipairs(data.attachments or {}) do
        table.insert(attachments, attachment.new(a))
    end

    return setmetatable({
        id          = data.id,
        sender      = data.sender,
        subject     = data.subject,
        body        = data.body,
        body_html   = data.body_html,
        otp         = data.otp,
        received_at = data.received_at,
        attachments = attachments,
        _raw        = data,
    }, message)
end

function message:__tostring()
    return "<message from=" .. (self.sender or "") .. " subject=" .. (self.subject or "") .. ">"
end


M.inbox      = inbox
M.message    = message
M.attachment = attachment

return M

