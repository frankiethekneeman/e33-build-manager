-- A lookaside for what costs enough to get that it is got only once while the builds screen
-- is up, the windows further into it included. It is emptied when that screen is opened, left,
-- or changes anything itself, so nothing in it goes stale for longer than a screen.

local lookaside = {}

-- What has been found, by key; nil while nothing is being kept.
local found

--- Starts keeping what is found, from nothing.
function lookaside.open()
    found = {}
end

--- Stops keeping anything.
function lookaside.close()
    found = nil
end

--- Drops what has been found, after something it was found from has been changed.
function lookaside.forget()
    if found then
        found = {}
    end
end

--- What `find` gives, which while things are kept is asked for only once for each key.
---@generic T
---@param key string
---@param find fun(): T
---@return T
function lookaside.remember(key, find)
    if not found then
        return find()
    end
    if found[key] == nil then
        found[key] = find()
    end
    return found[key]
end

return lookaside
