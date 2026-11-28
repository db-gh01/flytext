-- The few Direct3D 8 COM calls flytext needs, using the device provided by
-- VanaCore. These bindings do not load Ashita's d3d8/win32types libraries.
local ffi = require('ffi')
ffi.cdef[[
    typedef struct { void** vtable; } ft_device_t;
    typedef struct { void** vtable; } ft_texture_t;
    typedef struct { uint32_t X, Y, Width, Height; float MinZ, MaxZ; } ft_viewport_t;
    typedef struct {
        float _11, _12, _13, _14, _21, _22, _23, _24;
        float _31, _32, _33, _34, _41, _42, _43, _44;
    } ft_matrix_t;
    typedef struct { int32_t Pitch; void* pBits; } ft_locked_rect_t;
]]
local device_type = ffi.typeof('ft_device_t*')
local texture_out = ffi.typeof('ft_texture_t*[1]')
local viewport_type = ffi.typeof('ft_viewport_t[1]')
local matrix_type = ffi.typeof('ft_matrix_t[1]')
local locked_type = ffi.typeof('ft_locked_rect_t[1]')
local create_texture = ffi.typeof('int32_t (__stdcall *)(ft_device_t*, uint32_t, uint32_t, uint32_t, uint32_t, int32_t, int32_t, ft_texture_t**)')
local get_transform = ffi.typeof('int32_t (__stdcall *)(ft_device_t*, int32_t, ft_matrix_t*)')
local get_viewport = ffi.typeof('int32_t (__stdcall *)(ft_device_t*, ft_viewport_t*)')
local release = ffi.typeof('uint32_t (__stdcall *)(ft_texture_t*)')
local lock_rect = ffi.typeof('int32_t (__stdcall *)(ft_texture_t*, uint32_t, ft_locked_rect_t*, const void*, uint32_t)')
local unlock_rect = ffi.typeof('int32_t (__stdcall *)(ft_texture_t*, uint32_t)')
ffi.metatype('ft_device_t', {__index = {
    CreateTexture = function(self, width, height, levels, usage, format, pool)
        local result = ffi.new(texture_out)
        local hr = ffi.cast(create_texture, self.vtable[20])(self, width, height, levels, usage, format, pool, result)
        return hr, result[0]
    end,
    GetTransform = function(self, state)
        local result = ffi.new(matrix_type)
        local hr = ffi.cast(get_transform, self.vtable[38])(self, state, result)
        return hr, hr == 0 and result[0] or nil
    end,
    GetViewport = function(self)
        local result = ffi.new(viewport_type)
        local hr = ffi.cast(get_viewport, self.vtable[41])(self, result)
        return hr, hr == 0 and result[0] or nil
    end,
}})
ffi.metatype('ft_texture_t', {__index = {
    Release = function(self) return ffi.cast(release, self.vtable[2])(self) end,
    LockRect = function(self, level, rect, flags)
        local result = ffi.new(locked_type)
        local hr = ffi.cast(lock_rect, self.vtable[16])(self, level, result, rect, flags)
        return hr, hr == 0 and result[0] or nil
    end,
    UnlockRect = function(self, level) return ffi.cast(unlock_rect, self.vtable[17])(self, level) end,
}})
local M = {}
function M.get_device()
    local raw = vana.ashita.object('device')
    if raw == nil then return nil end
    local device = ffi.cast(device_type, raw)
    if device == nil then return nil end
    return device
end
return M
