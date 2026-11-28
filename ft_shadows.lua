-- Shadow consumption is a notification, not a tracked buff gain/loss or HP result.
local M = {}; M.__index = M
local completed = {[1]=true,[2]=true,[3]=true,[4]=true,[5]=true,[6]=true,
    [11]=true,[13]=true,[14]=true,[15]=true}
function M.label(count, language)
    return (language == 'en' and 'Shadow' or '幻影') .. (' - %d'):format(count)
end
function M.new(emit, clock) return setmetatable({emit=emit,clock=clock,recent={}}, M) end
function M:clear() self.recent = {} end
function M:result(actor, target, message, count, stream)
    if message ~= 31 or type(count) ~= 'number' or count <= 0 or count >= math.huge
        or count ~= math.floor(count) then return end
    local time = self.clock()
    for i=#self.recent,1,-1 do
        if time-self.recent[i].time > .5 then table.remove(self.recent,i) end
    end
    -- Pair copies across packet types, retaining every real hit in either stream.
    for i,v in ipairs(self.recent) do
        if v.stream ~= stream and v.actor == actor and v.target == target and v.count == count then
            table.remove(self.recent,i); return
        end
    end
    self.recent[#self.recent+1] = {actor=actor,target=target,count=count,stream=stream,time=time}
    if #self.recent > 2048 then table.remove(self.recent,1) end
    self.emit(target,count)
end
function M:action(a)
    if not completed[a.category] then return end
    for _,target in ipairs(a.targets) do
        for _,hit in ipairs(target.actions) do
            self:result(a.actor,target.id,hit.message,hit.param,'action')
            if hit.additional then
                self:result(a.actor,target.id,hit.additional.message,hit.additional.param,'action')
            end
            if hit.spikes then self:result(target.id,a.actor,hit.spikes.message,hit.spikes.param,'action') end
        end
    end
end
function M:message(m) self:result(m.actor,m.target,m.message,m.param1,'message') end
return M
