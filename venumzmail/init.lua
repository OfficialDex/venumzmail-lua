local VMail  = require("venumzmail.client")
local errors = require("venumzmail.errors")
local models = require("venumzmail.models")

return {
    VMail        = VMail,
    venumzerror  = errors.venumzerror,
    authError    = errors.authError,
    rateLimitError = errors.rateLimitError,
    notFoundError = errors.notFoundError,
    apiError     = errors.apiError,
    is_auth      = errors.is_auth,
    is_rate_limit = errors.is_rate_limit,
    is_not_found = errors.is_not_found,
    is_api_error = errors.is_api_error,
    inbox        = models.inbox,
    message      = models.message,
    attachment   = models.attachment,
}

