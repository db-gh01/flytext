-- Bounded packet decoding. Offsets include the four-byte packet header.
-- Action bit fields use little-endian bit order within the packet stream.
local M = {}
function M.uint(data, offset, bytes)
    if type(data) ~= 'string' or offset < 0 or offset + bytes > #data then return nil end
    local v = 0
    for i = bytes - 1, 0, -1 do v = v * 256 + data:byte(offset + i + 1) end
    return v
end
function M.bits(data, offset, count)
    if type(data) ~= 'string' or offset < 0 or count < 0 or offset + count > #data * 8 then return nil end
    local value, shift = 0, 0
    while count > 0 do
        local bit = offset % 8
        local take = math.min(count, 8 - bit)
        local byte = data:byte(math.floor(offset / 8) + 1)
        value = value + (math.floor(byte / 2 ^ bit) % 2 ^ take) * 2 ^ shift
        offset, count, shift = offset + take, count - take, shift + take
    end
    return math.floor(value)
end
function M.action(size, read)
    local offset, valid = 40, true
    local function take(n)
        if not valid or offset + n > size * 8 then valid = false; return 0 end
        local v = read(offset, n); offset = offset + n; return v
    end
    local a = {actor = take(32), targets = {}}
    local count = take(6); take(4)
    a.category, a.param = take(4), take(16)
    take(16); take(32)
    if count == 0 then return nil end
    for _ = 1, count do
        local t = {id = take(32), actions = {}}
        local n = take(4)
        if n == 0 then return nil end
        for _ = 1, n do
            take(5); take(12); take(7); take(3)
            local hit = {param = take(17), message = take(10), flags = take(31)}
            if take(1) == 1 then
                take(10); hit.additional = {param = take(17), message = take(10)}
            end
            if take(1) == 1 then
                take(10); hit.spikes = {param = take(14), message = take(10)}
            end
            t.actions[#t.actions + 1] = hit
        end
        a.targets[#a.targets + 1] = t
    end
    if valid and a.actor ~= 0 then return a end
end
function M.message(data)
    if #data < 28 then return end
    return {actor = M.uint(data, 4, 4), target = M.uint(data, 8, 4),
        effect = M.uint(data, 12, 4), param1 = M.uint(data, 12, 4), param2 = M.uint(data, 16, 4),
        message = M.uint(data, 24, 2) % 32768}
end
function M.party_buffs(data)
    if #data < 244 then return end
    local members = {}
    for k = 0, 4 do
        local base = 4 + k * 48
        local id = M.uint(data, base, 4)
        if id ~= 0 then
            local buffs = {}
            for i = 0, 31 do
                local hi = math.floor(data:byte(base + 9 + math.floor(i / 4)) / 4 ^ (i % 4)) % 4
                local effect = data:byte(base + 17 + i) + 256 * hi
                if effect == 255 or effect == 1023 then break end
                if effect ~= 0 then buffs[effect] = true end
            end
            members[id] = buffs
        end
    end
    return members
end
return M
