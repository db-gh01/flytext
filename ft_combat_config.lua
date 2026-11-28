-- Independent, flat settings for the native character settings store.
local geometry = require('ft_geometry')
local M = {defaults={}, limits={}, choices={}}
local d, limits = M.defaults, M.limits
for key,value in pairs(geometry.defaults) do
    if key ~= 'font' and key ~= 'fontsize' and key ~= 'outline' and key ~= 'outlinecolor'
        and key ~= 'bold' and key ~= 'italic' and key ~= 'visible' then d['combat_'..key] = value end
end
for key,range in pairs(geometry.limits) do
    if d['combat_'..key] ~= nil then limits['combat_'..key] = range end
end
d.combat_enabled = true
d.combat_number_enabled, d.combat_skill_enabled = true, true
d.combat_language, d.combat_skill_position, d.combat_layout = 'ja', 'before', 'stack'
d.combat_hide_unknown, d.combat_skill_gap = false, 8
limits.combat_skill_gap = {0,200}
d.combat_damage_max_scale, d.combat_damage_scale_at = 1, 99999
d.combat_heal_max_scale, d.combat_heal_scale_at = 1, 9999
limits.combat_damage_max_scale, limits.combat_heal_max_scale = {1,5}, {1,5}
limits.combat_damage_scale_at, limits.combat_heal_scale_at = {0,130000}, {0,9999}
d.combat_skill_damage_max_scale, d.combat_skill_damage_scale_at = 1, 99999
d.combat_skill_heal_max_scale, d.combat_skill_heal_scale_at = 1, 9999
limits.combat_skill_damage_max_scale, limits.combat_skill_heal_max_scale = {1,5}, {1,5}
limits.combat_skill_damage_scale_at, limits.combat_skill_heal_scale_at = {0,130000}, {0,9999}
d.combat_damage_direction, d.combat_heal_direction = 'up', 'up'
d.combat_duration, d.combat_fadein, d.combat_fadeout = 2.5, .05, .6
d.combat_movement = 'constant'
d.combat_speed, d.combat_spacing, d.combat_maxevents = 36, 32, 256
d.combat_anchor_fraction, d.combat_x, d.combat_y = .65, 0, 0
d.combat_random_x, d.combat_random_y = 90, 45
limits.combat_duration, limits.combat_fadein, limits.combat_fadeout = {.1,20}, {0,10}, {0,10}
limits.combat_speed, limits.combat_spacing, limits.combat_maxevents = {0,300}, {0,150}, {16,1024}
limits.combat_anchor_fraction, limits.combat_x, limits.combat_y = {0,1}, {-1000,1000}, {-1000,1000}
limits.combat_random_x, limits.combat_random_y = {0,500}, {0,500}
M.choices = {combat_language={'ja','en'}, combat_skill_position={'before','after'}, combat_layout={'stack','random'},
    combat_movement={'constant','pause','ease'},
    combat_damage_direction={'up','down'}, combat_heal_direction={'up','down'}, combat_heightmode={'scaled','native'}}
M.styles = {'number','skill'}
M.font_fields = {'font','fontsize','bold','italic','outline','outlinecolor','healoutlinecolor','color','healcolor'}
for _,part in ipairs(M.styles) do
    local prefix = 'combat_'..part..'_'
    d[prefix..'font'], d[prefix..'fontsize'] = 'Meiryo', part == 'number' and 28 or 18
    d[prefix..'bold'], d[prefix..'italic'] = true, false
    d[prefix..'outline'], d[prefix..'outlinecolor'] = 2, 0xFF181014
    -- Sentinel survives settings.load's default merge for older saved settings.
    d[prefix..'healoutlinecolor'] = -1
    d[prefix..'color'], d[prefix..'healcolor'] = 0xFFFFFFFF, 0xFF80FF90
    limits[prefix..'fontsize'], limits[prefix..'outline'] = {6,96}, {0,8}
    if part ~= 'number' then d[prefix..'inherit'] = false end
end
for _,part in ipairs(M.styles) do
    local p = 'combat_'..part..'_'
    for _,kind in ipairs({'damage','heal'}) do
        local prefix = p..(kind == 'heal' and 'healgradient' or 'gradient')
        d[prefix], d[prefix..'middle'] = false, false
        d[prefix..'color'] = kind == 'heal' and 0xFF408048 or 0xFF808080
        d[prefix..'middlecolor'] = d[p..(kind == 'heal' and 'healcolor' or 'color')]
        d[prefix..'direction'] = 'vertical'
        M.choices[prefix..'direction'] = {'vertical','horizontal','diagonal'}
    end
end
function M.normalize(c)
    if c.combat_format == 'value_name' and (c.combat_skill_position == nil or c.combat_skill_position == 'before') then
        c.combat_skill_position = 'after'
    end
    c.combat_format = nil
    for key in pairs(c) do if type(key) == 'string' and key:match('^combat_symbol_') then c[key] = nil end end
    for _,part in ipairs(M.styles) do
        local prefix = 'combat_'..part..'_'
        local value = c[prefix..'healoutlinecolor']
        if not geometry.finite(value) or value < 0 or value > 0xFFFFFFFF then
            local previous = c[prefix..'outlinecolor']
            c[prefix..'healoutlinecolor'] = geometry.finite(previous) and previous >= 0 and previous <= 0xFFFFFFFF
                and previous or d[prefix..'outlinecolor']
        end
    end
    for key,default in pairs(d) do
        local value = c[key]
        if limits[key] then
            value = tonumber(value)
            if not geometry.finite(value) then value = default end
            c[key] = math.max(limits[key][1],math.min(limits[key][2],value))
        elseif M.choices[key] then
            local valid = false
            for _,option in ipairs(M.choices[key]) do if value == option then valid = true end end
            if not valid then c[key] = default end
        elseif type(default) == 'boolean' then
            if type(value) ~= 'boolean' then c[key] = default end
        elseif type(default) == 'number' then
            if not geometry.finite(value) or value < 0 or value > 0xFFFFFFFF then value = default end
            c[key] = math.floor(value)
        elseif type(value) ~= 'string' or value == '' or #value > 255 then c[key] = default end
    end
    c.combat_maxevents = math.floor(c.combat_maxevents)
    c.combat_minscale = math.min(c.combat_minscale,c.combat_maxscale)
end
function M.view(c)
    local result = {}
    for key in pairs(d) do result[key:sub(8)] = c[key] end
    return result
end
function M.style(c,part,kind)
    local requested_part = part
    if part ~= 'number' and c['combat_'..part..'_inherit'] then part = 'number' end
    local result, prefix = {}, 'combat_'..part..'_'
    for _,key in ipairs(M.font_fields) do result[key] = c[prefix..key] end
    result.color = kind == 'heal' and result.healcolor or result.color
    result.outlinecolor = kind == 'heal' and result.healoutlinecolor or result.outlinecolor
    -- Gradient settings stay independent even when skill fonts inherit numbers.
    local own_prefix = 'combat_'..requested_part..'_'
    local gradient_prefix = own_prefix..(kind == 'heal' and 'healgradient' or 'gradient')
    result.gradient = c[gradient_prefix] == true
    result.gradientcolor = c[gradient_prefix..'color']
    result.gradientdirection = c[gradient_prefix..'direction']
    result.gradientmiddle = c[gradient_prefix..'middle'] == true
    result.gradientmiddlecolor = c[gradient_prefix..'middlecolor']
    if result.gradient then result.color = c[own_prefix..(kind == 'heal' and 'healcolor' or 'color')] end
    return result
end
return M
