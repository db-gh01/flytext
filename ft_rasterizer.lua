-- Rasterize the full glyph path, including bearings, using nonzero winding fill, via Windows GDI+.
-- Own GDI+ startup/shutdown independently of other addons.
local ffi = require('ffi')
local d3d = require('ft_d3d')
ffi.cdef[[
    typedef struct { uint32_t version; void* callback; int background; int codecs; } FlytextGdiStartup;
    int __stdcall GdiplusStartup(uintptr_t*, const FlytextGdiStartup*, void*);
    void __stdcall GdiplusShutdown(uintptr_t);
    int __stdcall MultiByteToWideChar(uint32_t, uint32_t, const char*, int, wchar_t*, int);
    typedef struct { float X, Y, Width, Height; } FlytextRectF;
    int __stdcall GdipCreateFontFamilyFromName(const wchar_t*, void*, void**);
    int __stdcall GdipDeleteFontFamily(void*);
    int __stdcall GdipCreatePath(int, void**);
    int __stdcall GdipDeletePath(void*);
    int __stdcall GdipStringFormatGetGenericTypographic(void**);
    int __stdcall GdipSetStringFormatFlags(void*, int);
    int __stdcall GdipDeleteStringFormat(void*);
    int __stdcall GdipAddPathString(void*, const wchar_t*, int, const void*, int, float, const FlytextRectF*, const void*);
    int __stdcall GdipGetPathWorldBounds(void*, FlytextRectF*, const void*, const void*);
    int __stdcall GdipCreateMatrix2(float, float, float, float, float, float, void**);
    int __stdcall GdipTransformPath(void*, void*);
    int __stdcall GdipDeleteMatrix(void*);
    int __stdcall GdipCreateBitmapFromScan0(int, int, int, int, unsigned char*, void**);
    int __stdcall GdipDisposeImage(void*);
    int __stdcall GdipGetImageGraphicsContext(void*, void**);
    int __stdcall GdipDeleteGraphics(void*);
    int __stdcall GdipSetSmoothingMode(void*, int);
    int __stdcall GdipSetPixelOffsetMode(void*, int);
    int __stdcall GdipCreateSolidFill(uint32_t, void**);
    int __stdcall GdipDeleteBrush(void*);
    int __stdcall GdipFillPath(void*, void*, void*);
    int __stdcall GdipFlush(void*, int);
]]
local gdip = ffi.load('gdiplus')
local kernel = ffi.load('kernel32')
local M = {}
local token

function M.initialize()
    if token then return end
    local input = ffi.new('FlytextGdiStartup'); input.version = 1
    local output = ffi.new('uintptr_t[1]')
    local status = gdip.GdiplusStartup(output, input, nil)
    if status ~= 0 then error('Cannot initialize GDI+: ' .. tostring(status)) end
    token = output[0]
end

function M.destroy()
    if token then gdip.GdiplusShutdown(token); token = nil end
end

local unpack = unpack or table.unpack

local function check(status)
    if status ~= 0 then error('GDI+ error ' .. tostring(status)) end
end

local function wide(text)
    -- Keep the UTF-8 input buffer alive through both Windows conversion calls.
    local source = ffi.new('char[?]', #text + 1)
    ffi.copy(source, text, #text)
    local count = kernel.MultiByteToWideChar(65001, 0, source, -1, nil, 0)
    if count == 0 then error('Cannot convert font text to UTF-16.') end
    local buffer = ffi.new('wchar_t[?]', count)
    if kernel.MultiByteToWideChar(65001, 0, source, -1, buffer, count) == 0 then
        error('Cannot convert font text to UTF-16.')
    end
    return buffer, count - 1
end

function M.create(settings)
    M.initialize()
    local cleanup = {}
    local function handle(create, destroy, ...)
        local out = ffi.new('void*[1]')
        local args, count = { ... }, select('#', ...)
        args[count + 1] = out
        check(create(unpack(args, 1, count + 1)))
        local value = out[0]
        cleanup[#cleanup + 1] = function()
            destroy(value)
            -- Retain all constructor arguments through disposal. In particular,
            -- a GDI+ bitmap borrows the Lua-owned scan buffer instead of copying it.
            args[count + 1] = nil
        end
        return value
    end
    local ok, result = pcall(function()
        local family_name = wide(settings.font_family)
        local text, length = wide(settings.text)
        local family = handle(gdip.GdipCreateFontFamilyFromName, gdip.GdipDeleteFontFamily, family_name, nil)
        local path = handle(gdip.GdipCreatePath, gdip.GdipDeletePath, 1) -- FillModeWinding: overlapping glyph contours remain filled.
        local format = handle(gdip.GdipStringFormatGetGenericTypographic, gdip.GdipDeleteStringFormat)
        -- NoWrap | NoClip: names are single lines, without a fixed 2048px layout box.
        check(gdip.GdipSetStringFormatFlags(format, 0x1000 + 0x4000))
        local origin = ffi.new('FlytextRectF')
        check(gdip.GdipAddPathString(path, text, length, family, settings.font_flags,
            settings.font_height, origin, format))
        local bounds = ffi.new('FlytextRectF')
        check(gdip.GdipGetPathWorldBounds(path, bounds, nil, nil))
        -- Translate the actual path origin before rasterizing. Using only Width/Height
        -- discards the positive Y bearing and clips large capitals at the bottom.
        local width, height = math.ceil(bounds.Width) + 4, math.ceil(bounds.Height) + 4
        if width < 5 or height < 5 then return nil end
        if width > 16384 or height > 16384 or width * height > 16777216 then
            error('Font texture exceeds the supported size.')
        end
        local matrix = handle(gdip.GdipCreateMatrix2, gdip.GdipDeleteMatrix,
            1, 0, 0, 1, 2 - bounds.X, 2 - bounds.Y)
        check(gdip.GdipTransformPath(path, matrix))
        local pixels = ffi.new('uint8_t[?]', width * height * 4)
        local bitmap = handle(gdip.GdipCreateBitmapFromScan0, gdip.GdipDisposeImage,
            width, height, width * 4, 0x26200A, pixels) -- PixelFormat32bppARGB.
        local graphics = handle(gdip.GdipGetImageGraphicsContext, gdip.GdipDeleteGraphics, bitmap)
        check(gdip.GdipSetSmoothingMode(graphics, 4))
        check(gdip.GdipSetPixelOffsetMode(graphics, 4))
        if math.floor(settings.font_color / 0x1000000) > 0 then
            local brush = handle(gdip.GdipCreateSolidFill, gdip.GdipDeleteBrush, settings.font_color)
            check(gdip.GdipFillPath(graphics, brush, path))
        end
        check(gdip.GdipFlush(graphics, 1)) -- FlushIntentionSync before reading the pixels.
        return {pixels = pixels, width = width, height = height}
    end)
    for index = #cleanup, 1, -1 do cleanup[index]() end
    if not ok then return nil, result end
    return result
end

-- Upload only the completed, colored image. A white glyph mask never becomes
-- a device texture, so first-use uploads do not need a GPU readback.
function M.upload(image)
    local device = d3d.get_device()
    if device == nil then error('Direct3D device unavailable.') end
    local hr, texture = device:CreateTexture(image.width, image.height, 1, 0, 21, 1)
    if hr ~= 0 or texture == nil then
        if texture ~= nil then texture:Release() end
        error('Cannot allocate font texture.')
    end
    local locked = false
    local ok, err = pcall(function()
        local status, rect = texture:LockRect(0, nil, 0)
        if status ~= 0 or rect == nil then error('Cannot write font texture.') end
        locked = true
        local stride = image.width * 4
        if rect.pBits == nil or rect.Pitch < stride then error('Invalid font texture buffer.') end
        local destination = ffi.cast('uint8_t*', rect.pBits)
        for y = 0, image.height - 1 do
            ffi.copy(destination + y * rect.Pitch, image.pixels + y * stride, stride)
        end
    end)
    if locked then
        local status = texture:UnlockRect(0)
        if status ~= 0 and ok then ok, err = false, 'Cannot finish font texture upload.' end
    end
    if not ok then texture:Release(); error(err) end
    return {Texture = texture, Width = image.width, Height = image.height}
end

return M
