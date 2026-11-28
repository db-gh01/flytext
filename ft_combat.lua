-- Decode only HP result messages. Start/interruption, MP/TP and status results
-- never turn into damage. Resource categories follow battlemodj get_spell.
local messages = require('data.combat_messages')
local ability_messages = require('data.ability_messages')
local skillchain = require('ft_skillchain')
local M = {}; M.__index = M
local completed = {[1]=true,[2]=true,[3]=true,[4]=true,[5]=true,[6]=true,[11]=true,[13]=true,[14]=true,[15]=true}
local burst_abilities = {[344]=true,[368]=true} -- Swipe / Lunge (unshifted action IDs).
function M.source(category,id,message)
    local chain = skillchain.source(message)
    if chain then return chain end
    if message == 800 then return end -- Status procs don't identify the parent skill.
    if category == 4 then return {kind='spell',id=id} end
    if category == 6 or category == 14 or category == 15 then return {kind='ability',id=id} end
    if category == 3 or category == 11 or category == 13 then
        return {kind=ability_messages[message] and 'ability' or (id < 256 and 'ws' or 'monster'),id=id}
    end
    if category == 2 then
        if message == 77 then return {kind='ability',id=171} end -- Sange
        if message == 157 then return {kind='ability',id=60} end -- Barrage
    end
end
function M.new(emit,clock,link)
    return setmetatable({emit=emit,clock=clock,link=link,recent={},parents={}},M)
end
function M:clear() self.recent, self.parents = {}, {} end
function M:result(actor,target,hit,source,stream,parent)
    local spec = messages[hit.message]
    if not spec or type(hit.param) ~= 'number' or hit.param < 0 then return end
    source = skillchain.source(hit.message) or source
    -- The 31-bit field after the message carries 0x04 for Swipe/Lunge MBs.
    -- Other bits include Cover and Immunobreak; they are not MB indicators.
    local ability_burst = source and source.kind == 'ability' and burst_abilities[source.id]
        and math.floor((hit.flags or 0)/4)%2 == 1
    if source and (source.kind == 'spell' or source.kind == 'ability') and (spec.magic_burst or ability_burst) then
        source = {kind=source.kind,id=source.id,magic_burst=true}
    end
    local time, recent = self.clock(), self.recent
    for i=#recent,1,-1 do if time-recent[i].time > .5 then table.remove(recent,i) end end
    for i=#self.parents,1,-1 do if time-self.parents[i].time > .5 then table.remove(self.parents,i) end end
    if source and source.kind == 'skillchain' and not parent and stream == 'message' then
        for i=#self.parents,1,-1 do
            local candidate = self.parents[i]
            if candidate.actor == actor and candidate.target == target then parent = candidate; break end
        end
    end
    -- Match copies across packet types one-for-one; identical multi-hits within
    -- one stream are all retained. No stale actor action is used as a skill name.
    for i,v in ipairs(recent) do
        local same_source = not source or not v.source or (source.kind == v.source.kind and source.id == v.source.id)
        if v.stream ~= stream and v.actor == actor and v.target == target
            and v.message == hit.message and v.amount == hit.param and same_source then
            -- A 0x029 copy can arrive before the 0x028 carrying the MB flag.
            -- Upgrade the existing display instead of emitting it a second time.
            if source and source.magic_burst then
                if v.source then v.source.magic_burst = true
                else
                    v.source = source
                    if type(v.handle) == 'table' then v.handle.source = source end
                end
            end
            if parent and self.link and v.handle and parent.handle then self.link(v.handle,parent.handle) end
            table.remove(recent,i); return v
        end
    end
    local record = {actor=actor,target=target,message=hit.message,amount=hit.param,stream=stream,time=time,source=source}
    recent[#recent+1] = record
    if #recent > 2048 then table.remove(recent,1) end
    local recipient = spec.recipient == 'actor' and actor or target
    if spec.kind == 'drain' then
        record.handle = self.emit(recipient,hit.param,'damage',source,parent and parent.handle)
        self.emit(recipient == actor and target or actor,hit.param,'heal',source)
    else record.handle = self.emit(recipient,hit.param,spec.kind,source,parent and parent.handle) end
    if source and source.kind == 'ws' then
        self.parents[#self.parents+1] = record
        if #self.parents > 2048 then table.remove(self.parents,1) end
    end
    return record
end
function M:action(a)
    if not completed[a.category] then return end
    for _,target in ipairs(a.targets) do
        for _,hit in ipairs(target.actions) do
            local source = M.source(a.category,a.param,hit.message)
            -- Additional results resolve their own chain name, not the parent skill.
            local parent = self:result(a.actor,target.id,hit,source,'action')
            if hit.additional then
                local ws = source and source.kind == 'ws' and parent or nil
                self:result(a.actor,target.id,hit.additional,nil,'action',ws)
            end
            if hit.spikes then self:result(a.actor,target.id,hit.spikes,nil,'action') end
        end
    end
end
function M:message(m)
    local spec = messages[m.message]
    if not spec then return end
    local source
    if spec.source then
        local kind = spec.source
        if kind == 'weapon_skill' then kind = m.param1 < 256 and 'ws' or 'monster' end
        source = {kind=kind,id=m.param1}
    elseif m.message == 77 then source = {kind='ability',id=171}
    elseif m.message == 157 then source = {kind='ability',id=60} end
    self:result(m.actor,m.target,{message=m.message,param=spec.amount == 2 and m.param2 or m.param1},source,'message')
end
return M
