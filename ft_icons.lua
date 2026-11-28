local ffi = require('ffi')
local d3d = require('ft_d3d')
local status_dat = require('ft_status_dat')
local icons = {}
local icon_error_reported = false
local function upload_icon(image)
    local device = d3d.get_device()
    if device == nil then return nil, 'Direct3D device unavailable.' end
    local hr, tx = device:CreateTexture(image.width, image.height, 1, 0,
        21, 1)
    if hr ~= 0 or tx == nil then
        if tx ~= nil then tx:Release() end
        return nil, 'CreateTexture failed (' .. tostring(hr) .. ').'
    end
    local rect
    hr, rect = tx:LockRect(0, nil, 0)
    if hr ~= 0 or rect == nil then
        tx:Release()
        return nil, 'LockRect failed (' .. tostring(hr) .. ').'
    end
    local ok, reason = pcall(function()
        local stride = image.width * 4
        if rect.pBits == nil or rect.Pitch < stride or #image.pixels ~= stride * image.height then
            error('Invalid status icon pixel buffer.')
        end
        local destination = ffi.cast('uint8_t*', rect.pBits)
        for y = 0, image.height - 1 do
            ffi.copy(destination + y * rect.Pitch,
                image.pixels:sub(y * stride + 1, (y + 1) * stride), stride)
        end
    end)
    local unlocked = tx:UnlockRect(0)
    if not ok or unlocked ~= 0 then
        tx:Release()
        return nil, ok and ('UnlockRect failed (' .. tostring(unlocked) .. ').') or reason
    end
    return tx
end
local function icon(id)
    if icons[id] ~= nil then return icons[id] or nil end
    local image = status_dat.get(id)
    local tx, reason
    if image then tx, reason = upload_icon(image) end
    if reason and not icon_error_reported then
        print('[flytext] Cannot upload status icon ' .. id .. ': ' .. reason)
        icon_error_reported = true
    end
    icons[id] = tx or false
    return tx
end

return {get = icon, destroy = function() for _, tx in pairs(icons) do if tx then tx:Release() end end; icons = {}; status_dat.reset() end}
