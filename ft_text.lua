-- GDI+ winding-fill glyph textures with an addon-owned GDI+ lifetime.
-- Render at a fixed resolution and scale the cached texture with the bar.
local ffi = require('ffi');
local fontcheck = require('ft_fontcheck');
local outline = require('ft_outline');
local rasterizer;
local M = {};
local cache, count, clock = {}, 0, 0;
local error_message;
local frame, invalid = 0, false;

local function initialize()
    local ok, err = pcall(function ()
        rasterizer = rasterizer or require('ft_rasterizer');
        rasterizer.initialize();
    end);
    if not ok then error_message = tostring(err); end
    return ok;
end

local function release(entry)
    if entry.texture ~= nil then entry.texture:Release(); entry.texture = nil; end
end

function M.clear()
    for _, entry in pairs(cache) do release(entry); end
    cache, count = {}, 0;
end

function M.invalidate() invalid = true; end

function M.begin_frame()
    frame = frame + 1;
    if invalid then M.clear(); invalid = false; end
    while count > 256 do
        local oldest_key, oldest;
        for key, entry in pairs(cache) do
            if oldest == nil or entry.used < oldest then oldest_key, oldest = key, entry.used; end
        end
        release(cache[oldest_key]); cache[oldest_key] = nil; count = count - 1;
    end
end

function M.destroy()
    M.clear();
    if rasterizer then rasterizer.destroy(); end
    error_message = nil;
end

function M.font_available(font)
    if not initialize() then return false; end
    local available, reason = fontcheck.available(font);
    if available ~= true then error_message = reason; return false; end
    error_message = nil;
    return true;
end

function M.get(text, config, namecolor)
    if text == nil or text == '' or not initialize() then return nil; end
    -- Retain the existing text and family length limits.
    text = tostring(text):sub(1, 4095);
    local family = config.font:sub(1, 255);
    local gradient = config.gradient == true and config.gradientcolor ~= nil;
    local middle = gradient and config.gradientmiddle == true and config.gradientmiddlecolor or nil;
    local key = table.concat({text, family, config.fontsize, config.outline, tostring(config.bold), tostring(config.italic),
        namecolor, config.outlinecolor, tostring(gradient), gradient and config.gradientcolor or namecolor,
        gradient and (config.gradientdirection or 'vertical') or 'vertical',
        middle ~= nil and middle or 'none'}, '\1');
    clock = clock + 1;
    if cache[key] ~= nil then cache[key].used = clock; cache[key].frame = frame; return cache[key]; end
    if not M.font_available(family) then return nil; end
    local ok, result = pcall(function ()
        -- 2x rasterization keeps small fonts and perspective scaling smooth.
        -- Preserve glyph coverage independently of fill colors/opacity.
        local image, err = rasterizer.create({font_family = family, text = text,
            font_height = config.fontsize * 2,
            font_flags = (config.bold and 1 or 0) + (config.italic and 2 or 0),
            font_color = (config.outline > 0 or gradient) and 0xFFFFFFFF or namecolor});
        if image == nil then error(err or 'Glyph rasterization failed.'); end
        if config.outline > 0 or gradient then
            image = outline.image(image, config.outline * 2, namecolor, config.outlinecolor,
                gradient and config.gradientcolor or nil, config.gradientdirection, middle);
        end
        return rasterizer.upload(image);
    end);
    if not ok then error_message = tostring(result); return nil; end
    if result.Texture == nil or result.Width <= 0 or result.Height <= 0 then
        if result.Texture ~= nil then result.Texture:Release(); end
        error_message = 'Text texture creation failed.'; return nil;
    end
    -- Limit cache memory in zones with many different names. The raw COM
    -- reference is owned here and released exactly once on eviction/unload.
    if count >= 256 then
        local oldest_key, oldest;
        for k, entry in pairs(cache) do
            -- ImGui retains texture IDs until the draw list is submitted.
            -- Never evict a texture used earlier in this frame.
            if entry.frame ~= frame and (oldest == nil or entry.used < oldest) then oldest_key, oldest = k, entry.used; end
        end
        if oldest_key ~= nil then release(cache[oldest_key]); cache[oldest_key] = nil; count = count - 1; end
    end
    local entry = {texture = result.Texture, id = tonumber(ffi.cast('uint32_t', result.Texture)),
        width = result.Width / 2, height = result.Height / 2, used = clock, frame = frame};
    cache[key], count = entry, count + 1;
    error_message = nil;
    return entry;
end

function M.status() return error_message or 'ready'; end
return M;
