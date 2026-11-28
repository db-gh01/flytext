-- Validate fonts via GDI+ with explicit FontFamily ownership.
-- The text module initializes the rasterizer's GDI+ lifetime before calling here.
local ffi = require('ffi');
ffi.cdef[[
    int __stdcall MultiByteToWideChar(uint32_t codepage, uint32_t flags, const char* text,
        int length, wchar_t* result, int capacity);
    int __stdcall GdipCreateFontFamilyFromName(const wchar_t* name, void* collection, void** family);
    int __stdcall GdipDeleteFontFamily(void* family);
]];
local M = {};
local kernel, gdi;
local available_fonts = {};

function M.available(font)
    if available_fonts[font] ~= nil then
        local available = available_fonts[font];
        if available then return true; end
        return false, 'Font family not found: ' .. font;
    end
    local ok, available, reason = pcall(function ()
        kernel = kernel or ffi.load('kernel32');
        gdi = gdi or ffi.load('gdiplus');
        local length = kernel.MultiByteToWideChar(65001, 8, font, -1, nil, 0);
        if length <= 0 then return nil, 'Font name is not valid UTF-8.'; end
        local wide = ffi.new('wchar_t[?]', length);
        if kernel.MultiByteToWideChar(65001, 8, font, -1, wide, length) ~= length then
            return nil, 'Font name conversion failed.';
        end
        local family = ffi.new('void*[1]');
        local status = gdi.GdipCreateFontFamilyFromName(wide, nil, family);
        local released = 0;
        if family[0] ~= nil then released = gdi.GdipDeleteFontFamily(family[0]); end
        if released ~= 0 then return nil, 'Font family cleanup failed (GDI+ status ' .. released .. ').'; end
        if status == 0 then
            available_fonts[font] = true;
            return true;
        elseif status == 14 then -- FontFamilyNotFound; other errors are not missing fonts.
            available_fonts[font] = false;
            return false, 'Font family not found: ' .. font;
        end
        return nil, 'Font validation failed (GDI+ status ' .. status .. '); font installation is undetermined.';
    end);
    if not ok then return nil, 'Font validation failed: ' .. tostring(available); end
    return available, reason;
end

return M;
