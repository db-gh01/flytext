-- Pure state transitions; the initial snapshot establishes a silent baseline.
local M = {}; M.__index = M
-- Correlate action messages and snapshots in either arrival order. Successful
-- applications are events even when the status ID remains unchanged (refresh).
local window = 2
function M.new(emit, clock)
    return setmetatable({states={}, pending={}, recent={}, emit=emit, clock=clock or os.clock}, M)
end
function M:forget(id)
    self.states[id], self.pending[id], self.recent[id] = nil, nil, nil
end
function M:gain(id, effect)
    local time = self.clock()
    local recent = self.recent[id]
    if recent and recent[effect] then
        local seen = recent[effect]
        recent[effect] = nil
        if time-seen <= window then return end -- snapshot already displayed this gain
    end
    self.emit(id,effect,true)
    if not (self.states[id] and self.states[id][effect]) then
        self.pending[id] = self.pending[id] or {}
        self.pending[id][effect] = time
    end
end
function M:snapshot(id, current, silent)
    local old, time = self.states[id], self.clock()
    self.states[id] = current
    if silent then
        self.pending[id], self.recent[id] = nil, nil
        return
    end
    local pending = self.pending[id] or {}
    local recent = self.recent[id] or {}
    self.recent[id] = recent
    for effect, seen in pairs(recent) do
        if time-seen > window or not current[effect] then recent[effect] = nil end
    end
    if old then
        for effect in pairs(old) do if not current[effect] then self.emit(id,effect,false) end end
        for effect in pairs(current) do
            if not old[effect] and not (pending[effect] and time-pending[effect] <= window) then
                self.emit(id,effect,true)
                recent[effect] = time
            end
        end
    end
    for effect, seen in pairs(pending) do
        if current[effect] or time-seen > window then pending[effect] = nil end
    end
end
-- Paused patterns need distinct entry/hold/exit phases. Fit oversized fades
-- into the lifetime proportionally; retain the legacy envelope for constant motion.
local function fade_times(c)
    local fi, fo = c.fadein, c.fadeout
    if (c.movement == 'pause' or c.movement == 'ease') and fi+fo > c.duration then
        local scale = c.duration/(fi+fo)
        fi, fo = fi*scale, fo*scale
    end
    return fi, fo
end
function M.distance(age, c)
    age = math.max(0, age)
    if c.movement ~= 'pause' and c.movement ~= 'ease' then return age*c.speed end
    local fi, fo = fade_times(c)
    local entry = math.min(age, fi)
    local exit = math.max(0, math.min(age, c.duration)-(c.duration-fo))
    if c.movement == 'ease' then
        -- Integrate a linear velocity ramp: speed -> 0 on entry, 0 -> speed on exit.
        entry = fi > 0 and entry-entry*entry/(2*fi) or 0
        exit = fo > 0 and exit*exit/(2*fo) or 0
    end
    return (entry+exit)*c.speed
end
function M.alpha(age, c)
    if age < 0 or age >= c.duration then return 0 end
    local fi, fo = fade_times(c)
    return math.min(1, fi > 0 and age/fi or 1,
        fo > 0 and (c.duration-age)/fo or 1)
end
return M
