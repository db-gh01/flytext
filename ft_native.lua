-- VanaCore's documented bridge supplies raw objects and localized game strings
-- not exposed by vana.game. No Ashita globals or Lua libraries are installed.
local ffi = require('ffi')
local M = {}
local object_type = ffi.typeof('void*')
local vtable_type = ffi.typeof('void***')
local address_type = ffi.typeof('uintptr_t')
local actor_method = ffi.typeof('uintptr_t (__thiscall *)(void*, uint32_t)')
local icons_method = ffi.typeof('void* (__thiscall *)(void*)')
function M.actor(index)
    local raw = vana.ashita.object('entity', 4.30)
    if raw == nil then return nil end
    local object = ffi.cast(object_type, raw)
    if object == nil then return nil end
    -- IEntity::GetActorPointer is slot 32 in the shipped 4.30 SDK.
    local method = ffi.cast(actor_method, ffi.cast(vtable_type, object)[0][32])
    return tonumber(method(object, index))
end
function M.party_status_data()
    local raw = vana.ashita.object('party', 4.30)
    if raw == nil then return nil end
    local object = ffi.cast(object_type, raw)
    if object == nil then return nil end
    -- IParty::GetRawStructureStatusIcons, slot 39. Preserve all 64 high bits.
    local method = ffi.cast(icons_method, ffi.cast(vtable_type, object)[0][39])
    local pointer = method(object)
    if pointer == nil then return nil end
    return vana.memory.read_bytes(tonumber(ffi.cast(address_type, pointer)), 240)
end
function M.name(table_name, index, language)
    local value = vana.ashita.string(table_name, index, language == 'ja' and 1 or 2)
    if type(value) ~= 'string' then return '' end
    return vana.encoding.from_shift_jis(value:gsub('%z.*', ''))
end
return M
