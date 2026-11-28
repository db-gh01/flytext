-- Persistent positions and independent lanes for combat notifications.
local config = require('ft_combat_config')
local Events = require('ft_events')
local M = {}; M.__index = M
local function displayable(c,name)
    local known = name ~= nil and name ~= ''
    if c.hide_unknown and not known then return false end
    return c.number_enabled ~= false or (c.skill_enabled ~= false and known)
end
function M.new(random,resolve) return setmetatable({queue={},random=random or math.random,resolve=resolve},M) end
function M:clear() self.queue, self.restack = {}, false end
function M:forget(id)
    for i=#self.queue,1,-1 do if self.queue[i].id == id then table.remove(self.queue,i) end end
end
function M:sync(c,time)
    local changed = self.restack or false
    self.restack = false
    for _,v in ipairs(self.queue) do
        if self.resolve then v.name = self.resolve(v.source,c.language) end
        local hidden = not displayable(c,v.name)
        for _,child in ipairs(v.children or {}) do
            if self.resolve then child.name = self.resolve(child.source,c.language) end
            child.hidden = not displayable(c,child.name)
            if not child.hidden then hidden = false end
        end
        if v.hidden ~= hidden or v.direction ~= c[v.kind..'_direction'] then changed = true end
        v.hidden = hidden
    end
    local lanes = {}
    for i=#self.queue,1,-1 do
        if time-self.queue[i].started >= c.duration then table.remove(self.queue,i) end
    end
    if changed then
        for _,v in ipairs(self.queue) do
            v.direction = c[v.kind..'_direction']
            if not v.hidden then
                lanes[v.id] = lanes[v.id] or {up=0,down=0}
                v.lane = lanes[v.id][v.direction]
                lanes[v.id][v.direction] = v.lane+1
            end
        end
    end
    while #self.queue > c.maxevents do table.remove(self.queue,1) end
end
function M:attach(child,parent)
    if child == parent or child.id ~= parent.id or not child.source or child.source.kind ~= 'skillchain' then return false end
    if child.parent == parent then return true end
    if child.parent then return false end
    local present = false
    for _,v in ipairs(self.queue) do if v == parent then present = true; break end end
    if not present then return false end
    for i,v in ipairs(self.queue) do if v == child then table.remove(self.queue,i); break end end
    child.parent = parent
    parent.children = parent.children or {}
    parent.children[#parent.children+1] = child
    self.restack = true
    return true
end
function M:add(id,amount,kind,source,time,c,preview,parent)
    self:sync(c,time)
    local name = self.resolve and self.resolve(source,c.language) or nil
    if c.hide_unknown and (not name or name == '') then return end
    local direction, occupied, lane = c[kind..'_direction'], {}, 0
    for _,v in ipairs(self.queue) do
        if not v.hidden and v.id == id and v.direction == direction then occupied[v.lane] = true end
    end
    while occupied[lane] do lane = lane+1 end
    local event = {id=id,amount=amount,kind=kind,source=source,started=time,lane=lane,
        direction=direction,rx=self.random()*2-1,ry=self.random()*2-1,preview=preview,name=name,hidden=not displayable(c,name)}
    self.queue[#self.queue+1] = event
    if parent and self:attach(event,parent) then self:sync(c,time) end
    while #self.queue > c.maxevents do table.remove(self.queue,1) end
    return event
end
function M.priority(v)
    local amount = v.amount
    for _,child in ipairs(v.children or {}) do if not child.hidden then amount = math.max(amount,child.amount) end end
    return amount
end
function M.offset(v,c,time)
    local direction = v.direction == 'down' and 1 or -1
    local x,y = c.x,c.y+direction*Events.distance(time-v.started,c)
    if c.layout == 'random' then
        x,y = x+v.rx*c.random_x,y+v.ry*c.random_y
    else y = y+direction*v.lane*c.spacing end
    return x,y
end
function M.parts(v,c,name)
    if not displayable(c,name) then return {} end
    local parts = {}
    if c.skill_enabled ~= false and name and name ~= '' then
        if v.kind == 'damage' and v.source and v.source.magic_burst then name = 'MB'..name end
        parts[1] = {part='skill',text=name}
    end
    if c.number_enabled ~= false then
        local number = {part='number',text=tostring(v.amount)}
        if c.skill_position == 'after' then table.insert(parts,1,number)
        else parts[#parts+1] = number end
    end
    return parts
end
function M.amount_scale(v,c,part)
    local prefix = (part == 'skill' and 'skill_' or '')..v.kind
    local maximum, threshold = c[prefix..'_max_scale'], c[prefix..'_scale_at']
    local ratio = threshold > 0 and math.max(0,math.min(1,v.amount/threshold)) or 1
    return math.floor((1+(maximum-1)*ratio)*10+.5)/10
end
function M.draw(v,c,settings,time,x,y,scale,draw,text,name)
    local parts, width = {}, 0
    local function append(event,event_name)
        for i,part in ipairs(M.parts(event,c,event_name)) do
            part.event = event
            part.gap = #parts == 0 and 0 or (i == 1 and math.max(8,c.skill_gap) or c.skill_gap)
            parts[#parts+1] = part
        end
    end
    append(v,name)
    for _,child in ipairs(v.children or {}) do if not child.hidden then append(child,child.name) end end
    if #parts == 0 then return true end
    for _,part in ipairs(parts) do
        local style = config.style(settings,part.part,part.event.kind)
        style.fontsize = style.fontsize*M.amount_scale(part.event,c,part.part)
        part.label = text.get(part.text,style,style.color)
        if not part.label then return false end
        width = width+(part.gap+part.label.width)*scale
    end
    local dx,dy = M.offset(v,c,time)
    x,y = x+dx*scale-width/2,y+dy*scale
    local tint = math.floor(Events.alpha(time-v.started,c)*255)*0x1000000+0xFFFFFF
    for _,part in ipairs(parts) do
        local label = part.label
        local w,h = label.width*scale,label.height*scale
        x = x+part.gap*scale
        draw:AddImage(label.id,{x,y-h/2},{x+w,y+h/2},{0,0},{1,1},tint)
        x = x+w
    end
    return true
end
return M
