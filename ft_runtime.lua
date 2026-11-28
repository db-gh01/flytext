local bit = require('bit')
local native = require('ft_native')
local skillchain = require('ft_skillchain')
local target_reader = require('ft_target')
local M = {indices = {}, missing = {}}
function M.entity(index)
    if not index or index <= 0 or index >= vana.game.entity_count() then return end
    local e = vana.game.entity(index)
    if not e or not e.id or e.id == 0 or bit.band(e.render_flags, 0x200) == 0
        or bit.band(e.render_flags, 0x4000) ~= 0 then return end
    M.indices[e.id] = index
    e.hp = e.hpp
    e.monster, e.pc = bit.band(e.spawn_flags, 0x10) ~= 0, bit.band(e.spawn_flags, 1) ~= 0
    return e
end
function M.by_id(id)
    if not id or id == 0 then return end
    local index = M.indices[id] or (id % 4096)
    local e = M.entity(index)
    if e and e.id == id then return e end
    local time = vana.time.clock()
    if M.missing[id] and time < M.missing[id] then return end
    M.indices[id] = nil
    -- PC server ids do not encode their entity index.
    for i = 1, vana.game.entity_count() - 1 do
        local entity = vana.game.entity(i)
        if entity and entity.id == id then M.missing[id] = nil; return M.entity(i) end
    end
    M.missing[id] = time + .5
end
function M.player()
    local party = vana.game.party()
    local me = party and party.members[1]
    if me and me.active then return M.entity(me.target_index) end
end
function M.party()
    local party, members = vana.game.party(), {}
    for slot = 1, 6 do
        local m = party and party.members[slot]
        if m and m.id and m.id ~= 0 and (slot == 1 or m.active) then
            members[m.id] = true
            local e = m.target_index and vana.game.entity(m.target_index)
            if e and e.id == m.id then M.indices[m.id] = m.target_index end
        end
    end
    return members
end
function M.selected_target()
    local index, id = target_reader.read()
    local entity = M.entity(index)
    -- A stale or malformed target snapshot must not select an unrelated entity.
    if entity and (id == nil or entity.id == id) then return entity end
end
function M.action_name(a, language)
    if not a then return '' end
    if a.kind == 'skillchain' then return skillchain.name(a.id, language) end
    local table_name, index
    if a.kind == 'spell' then table_name, index = 'spells.names', a.id
    elseif a.kind == 'ability' then table_name, index = 'abilities.names', a.id + 512
    elseif a.kind == 'ws' or (a.kind == 'monster' and a.id <= 240) then table_name, index = 'abilities.names', a.id
    elseif a.kind == 'monster' and a.id >= 256 then table_name, index = 'monsters.abilities', a.id - 256 end
    if not table_name then return '' end
    local text = native.name(table_name, index, language)
    if text == '.' then return '' end
    return text
end
return M
