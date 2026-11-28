-- Estimate humanoid height from skeleton generators instead of the native
-- name anchor, which includes model-specific overhead. Layout matches
-- LibraPlates/core/entities.lua:GetBone and world_marker_probe:GetBoneBounds.
local geometry = require('ft_geometry');
local M = {};
local cache = {};
local humanoid_counts = {[93] = true, [94] = true, [97] = true, [99] = true, [107] = true, [108] = true};

function M.begin_frame()
    local now = vana.time.clock();
    for actor, entry in pairs(cache) do
        if now - entry.used > 2 then cache[actor] = nil; end
    end
end

function M.position(actor, kind, race, factor)
    if actor == nil or actor == 0 or (kind ~= 'pc' and kind ~= 'npc') then return nil; end
    local ok, x, y, z = pcall(function ()
        local object = vana.memory.read_uint32(actor + 0x6B8);
        if object == nil or object == 0 then return nil; end
        local indirect = vana.memory.read_uint32(object + 0x0C);
        if indirect == nil or indirect == 0 then return nil; end
        local skeleton = vana.memory.read_uint32(indirect);
        if skeleton == nil or skeleton == 0 then return nil; end
        local count = tonumber(vana.memory.read_uint16(skeleton + 0x32));
        if not geometry.finite(count) or count < 3 or count > 256 then return nil; end
        local human_race = type(race) == 'number' and race >= 1 and race <= 8;
        -- Avoid interpreting arbitrary NPC objects/monsters as human bodies.
        if kind == 'npc' and not human_race and not humanoid_counts[count] then return nil; end
        local now = vana.time.clock();
        local entry = cache[actor];
        if entry == nil or entry.object ~= object or entry.skeleton ~= skeleton
            or entry.count ~= count or now - entry.sampled >= .25 then
            local generators = skeleton + 0x30 + 4 + count * 0x1E + 4;
            local top = 0;
            -- The body generators precede late attachment/weapon generators.
            -- Match the bounded scan used in LibraPlates rather than following
            -- unrestricted counts/offsets from an unready skeleton.
            for bone = 0, math.min(count, 96) - 1 do
                local vertical = vana.memory.read_float(generators + bone * 0x1A + 0x0E + 4);
                if not geometry.finite(vertical) or math.abs(vertical) > 30 then return nil; end
                top = math.min(top, vertical); -- FFXI vertical axis: negative is up.
            end
            if top > -.05 or top < -15 then return nil; end
            entry = {object = object, skeleton = skeleton, count = count, top = top, sampled = now};
            cache[actor] = entry;
        end
        entry.used = now;
        local size = vana.memory.read_float(actor + 0x6A0);
        if not geometry.finite(size) or size < .01 or size > 20 then return nil; end
        local bx = vana.memory.read_float(actor + 0x678);
        local by = vana.memory.read_float(actor + 0x67C);
        local bz = vana.memory.read_float(actor + 0x680);
        factor = tonumber(factor) or 1;
        if not geometry.finite(factor) then factor = 1; end
        -- Anchor over the body origin, not an outstretched limb. A small
        -- model-relative allowance covers the surface above the top joint.
        return bx, by + (entry.top - .08) * size * factor, bz;
    end);
    if not ok or not geometry.finite(x) or not geometry.finite(y) or not geometry.finite(z) then return nil; end
    return x, y, z;
end

return M;
