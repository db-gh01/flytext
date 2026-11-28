-- VanaCore character settings; preferences are stored only in JSON.
local cfg = require('ft_config')
local M = {}
local store, changed
local function normalize(data)
    -- Discard the obsolete import marker from existing JSON preferences.
    data._legacy_imported = nil
    return cfg.normalize(data)
end
function M.load()
    store = vana.settings.register({scope = 'character', defaults = cfg.defaults(), changed = function(data)
        normalize(data)
        if changed then changed(data) end
    end})
    return normalize(store.data)
end
function M.on_change(callback) changed = callback end
function M.save()
    if not store or not store.ready then return nil, 'no character is logged in' end
    return store:save()
end
return M
