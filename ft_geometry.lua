-- Pure projection/configuration helpers; no game memory or graphics dependency.
local M = {};

-- Height and perspective defaults match nameplates_geometry.lua.
M.defaults = {visible = true, offset = 16, scale = 1, depth = 10,
    font = 'Meiryo', fontsize = 20, outline = 2, bold = true, italic = false,
    outlinecolor = 0xFF181014,
    perspective = 1, minscale = 0, maxscale = 2, heightmode = 'scaled', heightfactor = 1};
M.limits = {offset = {-2000, 2000}, scale = {.1, 5}, depth = {1, 100},
    fontsize = {6, 72}, outline = {0, 8}, perspective = {0, 2},
    minscale = {0, 2}, maxscale = {.1, 5}, heightfactor = {.1, 2}};

function M.finite(n)
    return type(n) == 'number' and n == n and n > -math.huge and n < math.huge;
end

function M.normalize(config)
    for key, range in pairs(M.limits) do
        local n = tonumber(config[key]);
        if not M.finite(n) then n = M.defaults[key]; end
        config[key] = math.max(range[1], math.min(range[2], n));
    end
    if type(config.visible) ~= 'boolean' then config.visible = true; end
    for _, key in ipairs({'bold', 'italic'}) do
        if type(config[key]) ~= 'boolean' then config[key] = M.defaults[key]; end
    end
    if type(config.font) ~= 'string' or config.font == '' or #config.font > 255 then config.font = M.defaults.font; end
    if not M.finite(config.outlinecolor) or config.outlinecolor < 0 or config.outlinecolor > 0xFFFFFFFF then
        config.outlinecolor = M.defaults.outlinecolor;
    end
    config.outlinecolor = math.floor(config.outlinecolor);
    config.minscale = math.min(config.minscale, config.maxscale);
    if config.heightmode ~= 'scaled' and config.heightmode ~= 'native' then config.heightmode = M.defaults.heightmode; end
    return config;
end

-- D3D uses row vectors. Combine view and projection once per frame.
function M.combine(view, projection)
    local result = {};
    for row = 1, 4 do
        for col = 1, 4 do
            local value = 0;
            for k = 1, 4 do
                value = value + view['_' .. row .. k] * projection['_' .. k .. col];
            end
            result[(row - 1) * 4 + col] = value;
        end
    end
    return result;
end

function M.camera_depth(matrix, x, y, z)
    if not M.finite(x) or not M.finite(y) or not M.finite(z) then return nil; end
    local w = x * matrix[4] + y * matrix[8] + z * matrix[12] + matrix[16];
    if not M.finite(w) or w <= .0001 then return nil; end
    return w;
end

function M.project(matrix, viewport, x, y, z)
    -- Reject points behind the camera BEFORE dividing by w.
    local w = M.camera_depth(matrix, x, y, z);
    if w == nil then return nil; end
    local nx = (x * matrix[1] + y * matrix[5] + z * matrix[9] + matrix[13]) / w;
    local ny = (x * matrix[2] + y * matrix[6] + z * matrix[10] + matrix[14]) / w;
    local nz = (x * matrix[3] + y * matrix[7] + z * matrix[11] + matrix[15]) / w;
    if not M.finite(nx) or not M.finite(ny) or not M.finite(nz)
        or nx < -1 or nx > 1 or ny < -1 or ny > 1 or nz < 0 or nz > 1 then return nil; end
    return viewport.X + (nx + 1) * viewport.Width / 2,
        viewport.Y + (1 - ny) * viewport.Height / 2, w;
end

function M.scale_at(config, depth)
    return config.scale * math.max(config.minscale, math.min(config.maxscale, (config.depth / depth) ^ config.perspective));
end

function M.size_depth(origin_depth, player_origin_depth, player_anchor_depth)
    if not M.finite(origin_depth) or not M.finite(player_origin_depth) or not M.finite(player_anchor_depth)
        or origin_depth <= .0001 or player_origin_depth <= .0001 or player_anchor_depth <= .0001 then return nil; end
    -- Preserve the player's current name scale. Compare feet, not model/head
    -- heights, then let only entities behind the player add distance shrinkage.
    return player_anchor_depth + math.max(0, origin_depth - player_origin_depth);
end

-- Interpret fallback pixels as a virtual world height at reference depth.
-- FFXI's vertical world axis points down. Project the raised point normally,
-- including camera pitch, rather than capping its height with the font size.
function M.npc_fallback(config, viewport, projection, x, y, z)
    if not M.finite(x) or not M.finite(y) or not M.finite(z) then return nil; end
    local focal = math.abs(projection._22);
    if not M.finite(focal) or focal < .00001 or not M.finite(viewport.Height) or viewport.Height <= 0 then return nil; end
    local height = config.offset * 2 * config.depth / (viewport.Height * focal);
    return x, y - height, z;
end

return M;
