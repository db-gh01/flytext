-- Japanese status icons: fixed 0x1800-byte records, image DIB at 0x295.
-- Read-only; always use the Japanese icon DAT from the running installation.
local M = {}
local RECORD, DIB = 0x1800, 0x295
local data, attempted, warned
local function uint(s, offset, bytes)
    if offset + bytes > #s then return nil end
    local n = 0
    for i = bytes - 1, 0, -1 do n = n * 256 + s:byte(offset + i + 1) end
    return n
end
function M.decode(record)
    if type(record) ~= 'string' or #record ~= RECORD then return nil, 'Truncated status icon record.' end
    if uint(record, DIB, 4) ~= 40 or uint(record, DIB + 12, 2) ~= 1 then
        return nil, 'Unsupported status icon bitmap header.'
    end
    local w, h = uint(record, DIB + 4, 4), uint(record, DIB + 8, 4)
    local top_down = h >= 0x80000000
    if top_down then h = 0x100000000 - h end
    local depth, compression = uint(record, DIB + 14, 2), uint(record, DIB + 16, 4)
    if w < 1 or w > 256 or h < 1 or h > 256 or compression ~= 0
        or (depth ~= 8 and depth ~= 24 and depth ~= 32) then
        return nil, 'Unsupported status icon bitmap format.'
    end
    local palette = 0
    if depth == 8 then
        palette = uint(record, DIB + 32, 4)
        if palette == 0 then palette = 256 end
        if palette > 256 then return nil, 'Invalid status icon palette.' end
    end
    local pixel_offset = 40 + palette * 4
    local pixels = math.floor((w * depth + 31) / 32) * 4 * h
    local size = pixel_offset + pixels
    if DIB + size > #record then return nil, 'Status icon pixels exceed their record.' end
    -- BI_RGB BMP loaders may discard the fourth channel (and palette alpha).
    -- Expand into explicit BGRA pixels instead. Native DATs use 0x80 for opaque;
    -- clamp higher values used by replacement DATs, retaining fractional edges.
    local rows = {}
    local stride = math.floor((w * depth + 31) / 32) * 4
    for y = 0, h - 1 do
        local source_y = top_down and y or (h - 1 - y)
        local row = {}
        for x = 0, w - 1 do
            local offset = DIB + pixel_offset + source_y * stride + x * depth / 8
            local blue, green, red, alpha
            if depth == 8 then
                local index = record:byte(offset + 1)
                if index >= palette then return nil, 'Status icon palette index out of range.' end
                offset = DIB + 40 + index * 4
                blue, green, red, alpha = record:byte(offset + 1, offset + 4)
            elseif depth == 32 then
                blue, green, red, alpha = record:byte(offset + 1, offset + 4)
            else
                blue, green, red = record:byte(offset + 1, offset + 3)
                -- Only 24-bit data lacks alpha; keep its legacy black key.
                alpha = (blue == 0 and green == 0 and red == 0) and 0 or 128
            end
            alpha = math.min(255, alpha * 2)
            row[#row + 1] = string.char(blue, green, red, alpha)
        end
        rows[#rows + 1] = table.concat(row)
    end
    return {width = w, height = h, pixels = table.concat(rows)}
end
function M.path()
    local root = vana.paths.game
    if not root or root == '' then return nil end
    return root:gsub('[/\\]+$', '') .. '/ROM/0/12.DAT'
end
local function warn(message)
    if not warned then
        print('[flytext] Japanese status icons: ' .. message .. ' Reload flytext after correcting the DAT/path.')
        warned = true
    end
end
function M.get(id)
    if type(id) ~= 'number' or id < 0 or id ~= math.floor(id) or id > 2047 then return nil end
    if not attempted then
        attempted = true
        local path = M.path()
        local file = path and io.open(path, 'rb')
        if not file then warn('Cannot open ' .. (path or 'FFXI installation/ROM/0/12.DAT') .. '.'); return nil end
        local raw = file:read(RECORD * 2048 + 1); file:close()
        if not raw or #raw == 0 or #raw > RECORD * 2048 or #raw % RECORD ~= 0 then
            warn('Invalid size for ' .. path .. '.'); return nil
        end
        data = raw
    end
    if not data or (id + 1) * RECORD > #data then return nil end
    local image, reason = M.decode(data:sub(id * RECORD + 1, (id + 1) * RECORD))
    if not image then warn(reason) end
    return image
end
function M.reset() data, attempted, warned = nil, nil, nil end
return M
