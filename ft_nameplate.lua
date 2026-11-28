-- Native nameplate anchor, following LibraPlates/core/world_marker_probe.lua
-- (FindNameplateHelper / GetExactNameplateAnchor). Returns D3D axis order.
local ffi = require('ffi');
local geometry = require('ft_geometry');
local body = require('ft_body');
ffi.cdef[[
    typedef struct { float x, y, z; } ft_vector3_t;
    typedef void (__thiscall* ft_nameplate_offset_f)(void* object, int32_t bone, ft_vector3_t* offset);
]];
local M = {};
local helper, searched;
local offset = ffi.new('ft_vector3_t');

local function find_helper()
    if searched then return helper; end
    searched = true;
    local address = vana.memory.find('FFXiMain.dll', 0,
        '83EC40568BF18D4C2404E8????????8B4424488D4E0850E8????????85C05E74', 0, 0);
    if address ~= nil and address ~= 0 then
        helper = ffi.cast('ft_nameplate_offset_f', address);
    end
    return helper;
end

-- Correct reduced actors without extrapolating the helper's name anchor for
-- enlarged actors: that over-corrects models such as the large worms reported
-- in game. This is a bounded correction, not a measured mesh bounding box.
-- 0x6A0 is also used for actor size in LibraPlates/ReadPcSizeScale.
function M.position(actor, mode, heightfactor, kind, race)
    if actor == nil or actor == 0 then return nil; end
    -- The game's helper is not valid for every PC/NPC model. Do not call it
    -- as a fallback, even in native mode: an access violation inside the
    -- game function cannot be made safe by the surrounding Lua pcall.
    if kind == 'pc' or kind == 'npc' then
        local x, y, z = body.position(actor, kind, race, heightfactor);
        if x ~= nil then return x, y, z; end
        return nil; -- Caller can use NPC feet without invoking the helper.
    end
    local ok, x, y, z = pcall(function ()
        local fn = find_helper();
        if fn == nil then return nil; end
        local object = vana.memory.read_uint32(actor + 0x6B8);
        if object == nil or object == 0 then return nil; end
        local bx = vana.memory.read_float(actor + 0x678);
        local by = vana.memory.read_float(actor + 0x67C);
        local bz = vana.memory.read_float(actor + 0x680);
        if not geometry.finite(bx) or not geometry.finite(by) or not geometry.finite(bz) then return nil; end
        offset.x, offset.y, offset.z = 0, 0, 0;
        fn(ffi.cast('void*', object), 2, offset);
        local scale = 1;
        if mode ~= 'native' then
            local actor_scale = vana.memory.read_float(actor + 0x6A0);
            -- Loading actors can temporarily expose zero/invalid scale. Keep
            -- the old anchor in that case; never cache it across model loads.
            if geometry.finite(actor_scale) and actor_scale >= .01 and actor_scale <= 20 then
                scale = math.min(1, actor_scale);
            end
        end
        heightfactor = tonumber(heightfactor) or 1;
        if not geometry.finite(heightfactor) then heightfactor = 1; end
        return bx + offset.x * scale, by + offset.y * scale * heightfactor, bz + offset.z * scale;
    end);
    if not ok then return nil; end
    if not geometry.finite(x) or not geometry.finite(y) or not geometry.finite(z) then return nil; end
    return x, y, z;
end

return M;
