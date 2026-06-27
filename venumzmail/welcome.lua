local M = {}

function M.show_welcome_if_first_time()
    local home = os.getenv("HOME") or os.getenv("USERPROFILE") or ""
    local marker = home .. "/.venumzmail_seen"

    local f = io.open(marker, "r")
    if f then
        f:close()
        return
    end

    print("Thanks for choosing venumzmail! We hope your project will be a success:)")

    f = io.open(marker, "w")
    if f then
        f:write("seen")
        f:close()
    end
end

return M

