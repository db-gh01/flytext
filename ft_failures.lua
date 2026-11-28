-- Completed action result IDs verified against simplelog/Windower action messages.
-- These notifications never update tracked status state.
local M = {}; M.__index = M
local kinds = {[85]='resist',[284]='trait',[655]='complete',[656]='complete',
    [653]='resist',[654]='resist', -- Immunobreak is still a failed application.
    [75]='no_effect',[283]='no_effect',[156]='no_effect',[323]='no_effect',
    [189]='no_effect',[422]='no_effect',[423]='no_effect',[425]='no_effect'}
local labels = {resist={'レジスト','Resist'},trait={'レジスト','Resist!'},
    complete={'完全レジスト','Completely Resist!'},no_effect={'効果なし','No effect'}}
local categories = {[3]=true,[4]=true,[6]=true,[11]=true,[13]=true,[14]=true,[15]=true}
local named_spell = {[75]=true,[85]=true,[653]=true,[655]=true}
local named_ability = {[156]=true,[323]=true,[422]=true,[425]=true}
function M.label(kind,language)
    local value = labels[kind]
    return value and value[language == 'en' and 2 or 1] or ''
end
function M.new(emit,clock) return setmetatable({emit=emit,clock=clock,recent={}},M) end
function M:clear() self.recent = {} end
function M:result(actor,target,message,stream,source)
    local kind = kinds[message]
    if not kind then return end
    local time = self.clock()
    for i=#self.recent,1,-1 do
        if time-self.recent[i].time > .5 then table.remove(self.recent,i) end
    end
    -- Consume copies across streams one-for-one. Repeated real failures in the
    -- same packet/stream must remain visible, just like successful refreshes.
    for i,v in ipairs(self.recent) do
        local same = not source or not v.source or (source.kind == v.source.kind and source.id == v.source.id)
        if v.stream ~= stream and v.actor == actor and v.target == target and v.message == message and same then
            table.remove(self.recent,i); return
        end
    end
    self.recent[#self.recent+1] = {actor=actor,target=target,message=message,stream=stream,source=source,time=time}
    if #self.recent > 2048 then table.remove(self.recent,1) end
    self.emit(target,kind)
end
function M:action(a)
    if not categories[a.category] then return end
    for _,target in ipairs(a.targets) do
        for _,hit in ipairs(target.actions) do
            local kind = a.category == 4 and 'spell'
                or (a.category == 6 or a.category == 14 or a.category == 15 or named_ability[hit.message]) and 'ability' or 'ws'
            local source = {kind=kind,id=a.param}
            self:result(a.actor,target.id,hit.message,'action',source)
            if hit.additional then self:result(a.actor,target.id,hit.additional.message,'action') end
            if hit.spikes then self:result(target.id,a.actor,hit.spikes.message,'action') end
        end
    end
end
function M:message(m)
    local source
    if named_spell[m.message] then source = {kind='spell',id=m.param1}
    elseif named_ability[m.message] then source = {kind='ability',id=m.param1}
    elseif m.message == 189 then source = {kind='ws',id=m.param1} end
    self:result(m.actor,m.target,m.message,'message',source)
end
return M
