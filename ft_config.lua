local geometry = require('ft_geometry')
local combat = require('ft_combat_config')
local M = {}
M.directions = {buff_on_direction=true, buff_off_direction=true,
    debuff_on_direction=true, debuff_off_direction=true, status_failure_direction=true}
M.status_types = {'buff_on','buff_off','debuff_on','debuff_off','status_failure'}
M.gradient_directions = {'vertical','horizontal','diagonal'}
M.gradient_keys = {}
for _,key in ipairs(M.status_types) do
    M.gradient_keys[key..'_gradient'] = 'boolean'
    M.gradient_keys[key..'_gradientcolor'] = 'color'
    M.gradient_keys[key..'_gradientmiddle'] = 'boolean'
    M.gradient_keys[key..'_gradientmiddlecolor'] = 'color'
    M.gradient_keys[key..'_gradientdirection'] = 'direction'
end
function M.defaults()
    local c = {}
    for k,v in pairs(geometry.defaults) do c[k] = v end
    c.font, c.fontsize = 'Meiryo', 20
    c.duration, c.fadein, c.fadeout = 2.5, .15, .6
    c.movement = 'constant'
    c.speed, c.anchor_fraction, c.spacing = 28, .42, 26
    c.iconsize, c.icongap, c.maxevents = 24, 5, 128
    c.buff_on, c.buff_off = 0xFF80E8FF, 0xCC397D91
    c.debuff_on, c.debuff_off = 0xFFE0A0FF, 0xCC79538F
    c.status_failure_enabled, c.status_failure_language, c.status_failure = true, 'ja', 0xFFFFB060
    for _,key in ipairs(M.status_types) do
        c[key..'_gradient'], c[key..'_gradientcolor'], c[key..'_gradientdirection'] = false, c[key], 'vertical'
        c[key..'_gradientmiddle'], c[key..'_gradientmiddlecolor'] = false, c[key]
    end
    for key in pairs(M.directions) do c[key] = 'up' end
    for key,value in pairs(combat.defaults) do c[key] = value end
    c.language = 'ja'
    c.guilanguage, c.guiscale = 'JP', 100
    return c
end
M.limits = {duration={.1,20}, fadein={0,10}, fadeout={0,10}, speed={0,300},
    anchor_fraction={0,1}, spacing={0,100}, iconsize={8,96}, icongap={0,50}, maxevents={16,512}}
for key,range in pairs(combat.limits) do M.limits[key] = range end
function M.normalize(c)
    geometry.normalize(c)
    combat.normalize(c)
    local defaults = M.defaults()
    c.guilanguage = c.guilanguage == 'EN' and 'EN' or 'JP'
    if c.movement ~= 'pause' and c.movement ~= 'ease' then c.movement = 'constant' end
    local ui_scale = tonumber(c.guiscale)
    if not geometry.finite(ui_scale) then ui_scale = 100 end
    c.guiscale = math.max(75, math.min(200, math.floor(ui_scale / 25 + .5) * 25))
    for k,r in pairs(M.limits) do
        local v = tonumber(c[k]); if not geometry.finite(v) then v = defaults[k] end
        c[k] = math.max(r[1], math.min(r[2], v))
    end
    c.maxevents = math.floor(c.maxevents)
    for _,k in ipairs({'buff_on','buff_off','debuff_on','debuff_off','status_failure'}) do
        if not geometry.finite(c[k]) or c[k] < 0 or c[k] > 0xFFFFFFFF then c[k] = defaults[k] end
        c[k] = math.floor(c[k])
    end
    for key in pairs(M.directions) do
        if c[key] ~= 'down' then c[key] = 'up' end
    end
    for key,kind in pairs(M.gradient_keys) do
        local v = c[key]
        if kind == 'boolean' then
            if type(v) ~= 'boolean' then c[key] = false end
        elseif kind == 'color' then
            if not geometry.finite(v) or v < 0 or v > 0xFFFFFFFF then
                local base = key:gsub('_gradientmiddlecolor$', ''):gsub('_gradientcolor$', '')
                v = c[base]
            end
            c[key] = math.floor(v)
        elseif v ~= 'horizontal' and v ~= 'diagonal' then c[key] = 'vertical' end
    end
    if c.language ~= 'en' then c.language = 'ja' end
    if c.status_failure_language ~= 'en' then c.status_failure_language = 'ja' end
    if type(c.status_failure_enabled) ~= 'boolean' then c.status_failure_enabled = true end
    return c
end
function M.status_style(c, kind)
    local style = {}
    for _,key in ipairs({'font','fontsize','bold','italic','outline','outlinecolor'}) do style[key] = c[key] end
    style.gradient, style.gradientcolor = c[kind..'_gradient'], c[kind..'_gradientcolor']
    style.gradientdirection = c[kind..'_gradientdirection']
    style.gradientmiddle, style.gradientmiddlecolor = c[kind..'_gradientmiddle'], c[kind..'_gradientmiddlecolor']
    return style
end
return M
