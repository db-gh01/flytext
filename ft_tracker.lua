local effects = require('data.spell_effects')
local M = {}; M.__index = M
local function set(values) local r = {}; for _, v in ipairs(values) do r[v] = true end; return r end
local on = set{160,164,166,186,194,203,205,230,236,266,267,268,269,237,271,272,277,278,279,280,319,320,375,412,645,754,755,804}
local off = set{64,159,168,204,206,321,322,341,342,343,344,350,378,531,647,805,806}
local dead = set{6,20,97,113,406,605,646}
local damage = set{2,252,264,265}
local no_effect = set{75,156,323}
function M.new() return setmetatable({buffs = {}}, M) end
function M:forget(id)
    self.buffs[id] = nil
end
function M:apply(id, effect, spell)
    if not effect or effect <= 0 or effect >= 1023 or effect == 255 then return end
    local buffs = self.buffs[id] or {}; self.buffs[id] = buffs
    local new = effects[spell] or {}
    for buff, old in pairs(buffs) do
        local prev = effects[old.spell] or {}
        for _, overwritten in ipairs(prev.overwrites or {}) do if overwritten == spell then return end end
        for _, overwritten in ipairs(new.overwrites or {}) do if overwritten == old.spell then buffs[buff] = nil; break end end
    end
    buffs[effect] = {spell = spell}
    return effect
end
function M.application(msg, param, spell)
    local effect
    if on[msg] or msg == 270 then effect = param
    elseif damage[msg] and effects[spell] then effect = effects[spell].status end
    if effect and effect > 0 and effect < 1023 and effect ~= 255 then return effect end
end
function M:effect(id, msg, param, spell)
    if dead[msg] then self:forget(id); return end
    if no_effect[msg] then return end
    if off[msg] then
        if self.buffs[id] then
            self.buffs[id][param] = nil
            if param == 2 then self.buffs[id][19], self.buffs[id][193] = nil, nil end
        end
    elseif on[msg] or msg == 270 then return self:apply(id, param, spell)
    elseif damage[msg] and effects[spell] then return self:apply(id, effects[spell].status, spell) end
end
return M
