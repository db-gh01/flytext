-- Circular dilation of a rasterized glyph mask. No font path joins/miter spikes.
local M = {};

-- For each horizontal slice of the disk, find sliding-window maxima in O(w*h).
-- Work runs only when creating a cached name texture, never on each draw frame.
function M.dilate(mask, width, height, radius)
    radius = math.floor(radius + .5);
    local result = {};
    for i = 1, width * height do result[i] = 0; end
    for dy = -radius, radius do
        local span = math.floor(math.sqrt(radius * radius - dy * dy));
        for y = math.max(0, -dy), math.min(height - 1, height - 1 - dy) do
            local source, target = (y + dy) * width, y * width;
            local queue, head, tail, next_x = {}, 1, 0, 0;
            for x = 0, width - 1 do
                while next_x <= math.min(width - 1, x + span) do
                    local value = mask[source + next_x + 1];
                    while head <= tail and mask[source + queue[tail] + 1] <= value do tail = tail - 1; end
                    tail = tail + 1; queue[tail] = next_x; next_x = next_x + 1;
                end
                while head <= tail and queue[head] < x - span do head = head + 1; end
                local i = target + x + 1;
                result[i] = math.max(result[i], mask[source + queue[head] + 1]);
            end
        end
    end
    return result;
end

local function channels(color)
    return {color % 256, math.floor(color / 256) % 256, math.floor(color / 65536) % 256,
        math.floor(color / 16777216) % 256};
end

-- Interpolate straight BGRA, including each endpoint's independent opacity.
local function interpolate(a, b, position, result)
    position = math.max(0, math.min(1, position));
    for i = 1, 4 do result[i] = math.floor(a[i] + (b[i] - a[i]) * position + .5); end
    return result;
end
local function fill_gradient(first, last, middle, position, result)
    if middle then
        if position <= .5 then return interpolate(first, middle, position * 2, result) end
        return interpolate(middle, last, (position - .5) * 2, result)
    end
    return interpolate(first, last, position, result)
end
function M.gradient(top, bottom, position, middlecolor)
    return fill_gradient(channels(top), channels(bottom), middlecolor and channels(middlecolor), position, {});
end

-- Straight-alpha source-over: colored glyph on top of its expanded mask.
function M.pixel(coverage, expanded, foreground, background)
    local fa, ba = coverage * foreground[4] / 255, expanded * background[4] / 255;
    ba = ba * (1 - fa / 255);
    local alpha = fa + ba;
    if alpha == 0 then return 0, 0, 0, 0; end
    return math.floor((foreground[1] * fa + background[1] * ba) / alpha + .5),
        math.floor((foreground[2] * fa + background[2] * ba) / alpha + .5),
        math.floor((foreground[3] * fa + background[3] * ba) / alpha + .5), math.floor(alpha + .5);
end

-- Compose colors directly from the GDI+ pixel buffer before uploading it.
function M.position(direction, x, y, left, top, right, bottom)
    local tx = right > left and (x - left) / (right - left) or 0
    local ty = bottom > top and (y - top) / (bottom - top) or 0
    if direction == 'horizontal' then return tx end
    if direction == 'diagonal' then
        if right == left then return ty end
        if bottom == top then return tx end
        return (tx + ty) / 2
    end
    return ty
end

function M.image(source, radius, fontcolor, outlinecolor, gradientcolor, gradientdirection, gradientmiddlecolor)
    local ffi = require('ffi');
    local pad = radius > 0 and math.ceil(radius) + 1 or 0;
    local sw, sh = source.width, source.height;
    local width, height = sw + 2 * pad, sh + 2 * pad;
    local mask = {};
    local top, bottom, left, right = height, -1, width, -1;
    for i = 1, width * height do mask[i] = 0; end
    for y = 0, sh - 1 do
        for x = 0, sw - 1 do
            local coverage = tonumber(source.pixels[(y * sw + x) * 4 + 3]);
            mask[(y + pad) * width + x + pad + 1] = coverage;
            if coverage > 0 then
                top, bottom = math.min(top, y + pad), math.max(bottom, y + pad);
                left, right = math.min(left, x + pad), math.max(right, x + pad);
            end
        end
    end
    local expanded = radius > 0 and M.dilate(mask, width, height, radius) or nil;
    local pixels = ffi.new('uint8_t[?]', width * height * 4);
    local foreground, background = channels(fontcolor), channels(outlinecolor);
    local endpoint = gradientcolor and channels(gradientcolor);
    local midpoint = endpoint and gradientmiddlecolor and channels(gradientmiddlecolor);
    local fill = endpoint and {} or foreground;
    for y = 0, height - 1 do
        for x = 0, width - 1 do
            -- Reuse channel buffers; long labels must not allocate a table per pixel.
            if endpoint then
                fill_gradient(foreground, endpoint, midpoint,
                    M.position(gradientdirection, x, y, left, top, right, bottom), fill);
            end
            local i, offset = y * width + x + 1, (y * width + x) * 4;
            local b, g, r, a = M.pixel(mask[i], expanded and expanded[i] or 0, fill, background);
            pixels[offset], pixels[offset + 1], pixels[offset + 2], pixels[offset + 3] = b, g, r, a;
        end
    end
    return {pixels = pixels, width = width, height = height};
end

return M;
