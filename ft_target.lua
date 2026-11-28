-- Cursor selection via the native API, with a validated native-memory fallback.
local M = {}
local searched, operand = false, nil
local signature = 'A1 ?? ?? ?? ?? 85 C0 74 20 8D 48 28 E8 ?? ?? ?? ?? 3B C6 74 0F 8B 0D ?? ?? ?? ??'

local function valid_index(index)
    return type(index) == 'number' and index == math.floor(index)
        and index >= 0 and index < vana.game.entity_count()
end
local function valid_slot(index, id, active)
    if not valid_index(index) or type(active) ~= 'boolean' then return false end
    if not active then return true end
    if index == 0 then return false end
    local entity = vana.game.entity(index)
    return entity ~= nil and entity.id ~= 0 and (id == nil or entity.id == id)
end
local function api_target()
    local t = vana.game.target()
    if not t then return true end
    local sub_active = t.sub_active
    if sub_active == nil then sub_active = false end
    if type(t.is_sub_target) ~= 'boolean'
        or not valid_slot(t.index, t.id, t.active)
        or not valid_slot(t.sub_index or 0, t.sub_id, sub_active) then
        return false
    end
    if t.is_sub_target then
        if t.sub_active then return true, t.sub_index, t.sub_id end
    elseif t.active then return true, t.index, t.id end
    return true
end
local function memory_target()
    local memory = vana.memory
    if not searched then
        -- Cache the global's address, not its current structure pointer.
        local match = memory.find('FFXiMain.dll', 0, signature, 0, 0)
        searched = true
        if not match or match == 0 then return end
        local first, second = memory.read_uint32(match + 1), memory.read_uint32(match + 23)
        if first and first ~= 0 and first == second then operand = first end
    end
    if not operand then return end
    local address = memory.read_uint32(operand)
    if not address or address == 0 then return end
    local sub = memory.read_uint8(address + 0x52)
    if sub ~= 0 and sub ~= 1 then return end
    local cursor_index, cursor_id, cursor_active
    for slot = 0, 1 do
        local entry = address + slot * 0x28
        local index, id = memory.read_uint32(entry), memory.read_uint32(entry + 4)
        local active = memory.read_uint8(entry + 0x20)
        if active ~= 0 and active ~= 1 then return end
        if not valid_slot(index, id, active == 1) then return end
        if slot == 0 then cursor_index, cursor_id, cursor_active = index, id, active end
    end
    -- Slot 0 follows the cursor. In subtarget mode slot 1 saves the main target.
    if cursor_active == 1 then return cursor_index, cursor_id end
end
function M.read()
    local ok, valid, index, id = pcall(api_target)
    if ok and valid then return index, id end
    local read, fallback_index, fallback_id = pcall(memory_target)
    if read then return fallback_index, fallback_id end
end
return M
