addon.name = 'flytext'
addon.author = 'Codex'
addon.version = '0.10.0'
addon.desc = 'VanaCore floating status and HP result notifications.'
assert(vana and vana.game and vana.settings, 'flytext requires VanaCore.')
local ffi = require('ffi')
local d3d = require('ft_d3d')
local imgui = vana.imgui
local native = require('ft_native')
local settings = require('ft_settings')
local cfg = require('ft_config')
local gui = require('ft_gui')
local geometry = require('ft_geometry')
local anchor = require('ft_nameplate')
local body = require('ft_body')
local text = require('ft_text')
local icons = require('ft_icons')
local runtime = require('ft_runtime')
local packets = require('ft_packets')
local commands = require('ft_commands')
local Tracker = require('ft_tracker')
local Events = require('ft_events')
local Failures = require('ft_failures')
local Shadows = require('ft_shadows')
local Combat = require('ft_combat')
local combat_config = require('ft_combat_config')
local CombatDisplay = require('ft_combat_display')
local debuffs = require('data.debuffs')
local config = settings.load()
local queue, party, snapshots, tracker = {}, {}, nil, Tracker.new()
local zoning, next_poll, warning = false, 0, false
local zone_quiet_until = 0
local zone_quiet_seconds = 5
local combat_display = CombatDisplay.new(nil,function(source,language) return runtime.action_name(source,language) end)
local function now() return vana.time.clock() end
local function emit_combat(id,amount,kind,source,preview,parent)
    if not config.combat_enabled then return end
    local mob = runtime.by_id(id)
    -- Keep lethal hits visible while their target's entity still exists.
    if not mob or (not preview and not mob.monster and not party[id]) then return end
    return combat_display:add(id,amount,kind,source,now(),combat_config.view(config),preview,parent)
end
local combat = Combat.new(function(id,amount,kind,source,parent)
    return emit_combat(id,amount,kind,source,false,parent)
end,now,function(child,parent)
    if combat_display:attach(child,parent) then combat_display:sync(combat_config.view(config),now()) end
end)
local function quiet_self(id)
    if now() >= zone_quiet_until then return false end
    local p = runtime.player()
    return p and p.id == id
end
local function snapshot(id, buffs)
    -- Zone-in can expose an empty/partial list before the existing buffs arrive.
    -- Keep updating the baseline during that interval without emitting changes.
    snapshots:snapshot(id, buffs, quiet_self(id))
end
local function say(s) print('[flytext] ' .. s) end
local function sync_directions(time)
    local changed = false
    for _,v in ipairs(queue) do
        if v.direction ~= config[v.color .. '_direction'] then changed = true; break end
    end
    if not changed then return end
    -- Rebuild each target's two stacks when live direction settings change.
    local lanes = {}
    for _,v in ipairs(queue) do
        v.direction = config[v.color .. '_direction']
        if time-v.started < config.duration then
            lanes[v.id] = lanes[v.id] or {up=0, down=0}
            local target = lanes[v.id]
            v.lane = target[v.direction]
            target[v.direction] = v.lane + 1
        end
    end
end
local function emit(id, effect, gained, preview, failure, shadow_count)
    if not config.visible or (failure and not config.status_failure_enabled) then return end
    if not failure and not shadow_count and (effect <= 0 or effect >= 1023 or effect == 255) then return end
    local mob = runtime.by_id(id)
    if not mob or (not preview and (mob.hp == 0 or (not mob.monster and not party[id]))) then return end
    local color = shadow_count and 'buff_off' or failure and 'status_failure' or (debuffs[effect] and 'debuff_' or 'buff_') .. (gained and 'on' or 'off')
    local direction = config[color .. '_direction']
    local time, lane, occupied = now(), 0, {}
    sync_directions(time)
    for _,v in ipairs(queue) do
        if v.id == id and v.direction == direction and time-v.started < config.duration then
            occupied[v.lane] = true
        end
    end
    while occupied[lane] do lane = lane + 1 end
    local label
    if shadow_count then label = Shadows.label(shadow_count,config.language)
    elseif failure then label = Failures.label(failure,config.status_failure_language)
    else
        local name = native.name('buffs.names', effect, config.language)
        if name == '' then name = '#' .. effect end
        label = (gained and '+ ' or '- ') .. name
    end
    queue[#queue+1] = {id=id, effect=effect, started=time, lane=lane, direction=direction, preview=preview,
        label=label, color=color, failure=failure, shadow_count=shadow_count, no_icon=failure or shadow_count ~= nil}
    while #queue > config.maxevents do table.remove(queue,1) end
end
local failures = Failures.new(function(id,kind)
    if config.status_failure_enabled and not quiet_self(id) then emit(id,nil,nil,false,kind) end
end,now)
local shadows = Shadows.new(function(id,count)
    if not quiet_self(id) then emit(id,nil,false,false,nil,count) end
end,now)
local function clear()
    queue, party, tracker = {}, {}, Tracker.new()
    combat:clear(); combat_display:clear()
    failures:clear(); shadows:clear()
    snapshots = Events.new(emit,now)
    runtime.indices, runtime.missing = {}, {}
    next_poll = 0
end
clear()
local function poll()
    party = runtime.party()
    local p = runtime.player()
    if not p then return end
    local buffs = {}
    for _,id in pairs((vana.game.player() or {}).buffs or {}) do
        if id > 0 and id < 1023 and id ~= 255 then buffs[id] = true end
    end
    snapshot(p.id, buffs)
    -- Seed party effects on load, then keep them current from packet 0x076.
    local raw = native.party_status_data()
    local members = raw and packets.party_buffs(string.rep('\0', 4) .. raw)
    if members then
        for id, current in pairs(members) do
            if id ~= p.id and party[id] then snapshot(id, current) end
        end
    end
    for id in pairs(snapshots.states) do if not party[id] then snapshots:forget(id) end end
    for id in pairs(tracker.buffs) do
        local mob = runtime.by_id(id)
        if not mob or mob.hp == 0 then tracker:forget(id) end
    end
end
local function effect(id, message, param, spell)
    if quiet_self(id) then return end
    local mob = runtime.by_id(id)
    if not mob or mob.hp == 0 or (not mob.monster and not party[id]) then return end
    if mob.pc then
        -- Snapshots cannot detect a successful refresh of the same status ID.
        -- Use successful action messages too, correlating the initial gain.
        local applied = Tracker.application(message,param,spell)
        if applied then snapshots:gain(id,applied) end
        return
    end
    local before = {}
    for buff in pairs(tracker.buffs[id] or {}) do before[buff] = true end
    local applied = tracker:effect(id,message,param,spell)
    local after = tracker.buffs[id]
    -- Death/despawn clears tracking without producing a wall of expiry messages.
    if not after then return end
    for buff in pairs(before) do if not after[buff] then emit(id,buff,false) end end
    if applied then
        if party[id] then snapshots:gain(id,applied) else emit(id,applied,true) end
    end
end
vana.on('packet_in',function(e)
    if e.blocked then return end
    if e.id == 0x00A or e.id == 0x00B then
        clear()
        zoning = e.id == 0x00B
        zone_quiet_until = zoning and 0 or now() + zone_quiet_seconds
        return
    end
    if zoning then return end
    party = runtime.party()
    if e.id == 0x028 then
        local a = packets.action(math.min(e.size,#e.data),function(o,n) return packets.bits(e.data,o,n) end)
        if a then
            shadows:action(a)
            if config.combat_enabled then combat:action(a) end
            if config.status_failure_enabled then failures:action(a) end
            for _,target in ipairs(a.targets) do
                for _,hit in ipairs(target.actions) do
                    effect(target.id,hit.message,hit.param,a.category == 4 and a.param or nil)
                    if hit.additional then effect(target.id,hit.additional.message,hit.additional.param) end
                    if hit.spikes then effect(a.actor,hit.spikes.message,hit.spikes.param) end
                end
            end
        end
    elseif e.id == 0x029 then
        local m = packets.message(e.data)
        if m then
            shadows:message(m)
            effect(m.target,m.message,m.effect)
            if config.combat_enabled then combat:message(m) end
            if config.status_failure_enabled then failures:message(m) end
        end
    elseif e.id == 0x076 then
        local members = packets.party_buffs(e.data)
        if members then for id,buffs in pairs(members) do if party[id] then snapshot(id,buffs) end end end
    elseif e.id == 0x038 and #e.data >= 20 and e.data:sub(13,16) == 'kesu' then
        local id = packets.uint(e.data,4,4)
        tracker:forget(id); snapshots:forget(id)
        combat_display:forget(id)
        for i=#queue,1,-1 do if queue[i].id == id then table.remove(queue,i) end end
    end
end)
local function origin(mob)
    return mob.x,mob.z,mob.y
end
local function head(mob,viewport,projection,layout)
    layout = layout or config
    local kind = mob.monster and 'mob' or (mob.pc and 'pc' or 'npc')
    local x,y,z = anchor.position(native.actor(mob.index),layout.heightmode,layout.heightfactor,kind,
        mob.race)
    if not x and kind == 'npc' then
        x,y,z = geometry.npc_fallback(layout,viewport,projection,origin(mob))
    end
    return x,y,z
end
local function preview_target()
    -- Target data can be unavailable even while the player's entity is valid.
    -- Keep all sample buttons usable without requiring a selected target.
    return runtime.selected_target() or runtime.player()
end
local function test_events()
    if zoning then return end
    local target = preview_target()
    if target then
        emit(target.id,33,true,true); emit(target.id,33,false,true)
        emit(target.id,4,true,true); emit(target.id,4,false,true)
    end
end
local function test_combat()
    if zoning then return end
    local target = preview_target()
    if target then
        emit_combat(target.id,395,'damage',nil,true)
        emit_combat(target.id,554,'damage',{kind='ws',id=32},true)
        emit_combat(target.id,386,'heal',{kind='spell',id=1},true)
        emit_combat(target.id,99999,'damage',{kind='ws',id=225},true)
        emit_combat(target.id,9999,'heal',{kind='spell',id=893},true)
    end
end
local function test_failures()
    if zoning then return end
    local target = preview_target()
    if target then
        for _,kind in ipairs({'resist','trait','complete','no_effect'}) do emit(target.id,nil,nil,true,kind) end
    end
end
local gui_actions = {
    clock = now,
    save = function() settings.save() end,
    test = test_events,
    test_combat = test_combat,
    test_failures = test_failures,
    apply = function(key,value)
        if key == 'font' or key:match('^combat_.*_font$') then
            if not text.font_available(value) then return false,text.status() end
        end
        if key == 'reset' then
            for k,v in pairs(cfg.defaults()) do config[k] = v end
        else config[key] = value end
        cfg.normalize(config)
        if key:match('^combat_') then warning = false end
        if key == 'reset' or key == 'font' or key == 'fontsize' or key == 'outline'
            or key == 'bold' or key == 'italic' or key == 'outlinecolor'
            or key == 'buff_on' or key == 'buff_off' or key == 'debuff_on' or key == 'debuff_off' or key == 'status_failure' then
            text.invalidate(); warning = false
        end
        return true
    end,
}
vana.on('present',function()
    gui.draw(config,gui_actions)
    if zoning then return end
    local time = now()
    if time >= next_poll then poll(); next_poll = time + .1 end
    for i=#queue,1,-1 do
        if time-queue[i].started >= config.duration or (queue[i].failure and not config.status_failure_enabled) then
            table.remove(queue,i)
        end
    end
    local combat_layout = combat_config.view(config)
    combat_display:sync(combat_layout,time)
    if (not config.visible or #queue == 0) and (not config.combat_enabled or #combat_display.queue == 0) then return end
    sync_directions(time)
    local p, device = runtime.player(),d3d.get_device()
    if not p or not device then return end
    text.begin_frame(); body.begin_frame()
    local _,vp = device:GetViewport()
    local _,view = device:GetTransform(2)
    local _,projection = device:GetTransform(3)
    if not vp or not view or not projection or vp.Width == 0 or vp.Height == 0 then return end
    local matrix = geometry.combine(view,projection)
    local px,py,pz = origin(p)
    local pd = geometry.camera_depth(matrix,px,py,pz)
    local hx,hy,hz = head(p,vp,projection)
    local hd = hx and geometry.camera_depth(matrix,hx,hy,hz) or pd
    local cx,cy,cz = head(p,vp,projection,combat_layout)
    local cd = cx and geometry.camera_depth(matrix,cx,cy,cz) or pd
    local draw = imgui.GetBackgroundDrawList()
    if not draw then return end
    local rows = {}
    local function collect(events,layout,is_combat,player_depth)
        for _,v in ipairs(events) do
            local mob = runtime.by_id(v.id)
            if not v.hidden and mob and (is_combat or v.preview or mob.hp > 0) then
                local ox,oy,oz = origin(mob)
                local ax,ay,az = head(mob,vp,projection,layout)
                if ax then
                    local f = layout.anchor_fraction
                    local x,y,depth = geometry.project(matrix,vp,ox+(ax-ox)*f,oy+(ay-oy)*f,oz+(az-oz)*f)
                    local sd = geometry.size_depth(geometry.camera_depth(matrix,ox,oy,oz),pd,player_depth)
                    if x and sd then rows[#rows+1] = {event=v,x=x,y=y,depth=depth,
                        scale=geometry.scale_at(layout,sd),combat=is_combat,order=#rows+1,
                        priority=is_combat and CombatDisplay.priority(v) or 0} end
                end
            end
        end
    end
    if config.visible then collect(queue,config,false,hd) end
    if config.combat_enabled then collect(combat_display.queue,combat_layout,true,cd) end
    table.sort(rows,function(a,b)
        -- ImGui draws later images on top. Keep status rows in their own layer,
        -- then paint complete combat results from smallest to largest amount.
        if a.combat ~= b.combat then return not a.combat end
        if a.combat and a.priority ~= b.priority then return a.priority < b.priority end
        if a.depth ~= b.depth then return a.depth > b.depth end
        return a.order < b.order
    end)
    for _,r in ipairs(rows) do
        local v,s = r.event,r.scale
        if r.combat then
            if s > .01 then
                local name = v.name
                if not CombatDisplay.draw(v,combat_layout,config,time,r.x,r.y,s,draw,text,name) and not warning then
                    say(text.status()); warning = true
                end
            end
        else
            local age = time-v.started
            local alpha = Events.alpha(age,config)
            local value = v.shadow_count and Shadows.label(v.shadow_count,config.language)
                or v.failure and Failures.label(v.failure,config.status_failure_language) or v.label
            local label = text.get(value,cfg.status_style(config,v.color),config[v.color])
            if label and s > .01 then
                local size,gap = v.no_icon and 0 or config.iconsize*s,v.no_icon and 0 or config.icongap*s
                local w,h = label.width*s,label.height*s
                local x = r.x-(w+gap+size)/2
                local direction = v.direction == 'down' and 1 or -1
                local y = r.y+direction*(Events.distance(age,config)+v.lane*config.spacing)*s
                local tint = math.floor(alpha*255)*0x1000000+0xFFFFFF
                draw:AddImage(label.id,{x,y-h/2},{x+w,y+h/2},{0,0},{1,1},tint)
                local icon = not v.no_icon and icons.get(v.effect)
                if icon then
                    local opacity = math.floor(config[v.color]/0x1000000)/255
                    draw:AddImage(tonumber(ffi.cast('uint32_t',icon)),{x+w+gap,y-size/2},{x+w+gap+size,y+size/2},
                        {0,0},{1,1},math.floor(alpha*opacity*255)*0x1000000+0xFFFFFF)
                end
            elseif not label and not warning then say(text.status()); warning = true end
        end
    end
end)
settings.on_change(function(s)
    if s then config = cfg.normalize(s) end
    text.invalidate(); warning = false; clear()
end)
vana.on('load',gui.initialize)
vana.on('unload',function() settings.save(); text.destroy(); icons.destroy() end)
vana.on('command',function(e)
    local args = commands.parse(e.command)
    if not args[1] or args[1]:lower() ~= '/flytext' then return end
    e.blocked = true
    local key,value = args[2] and args[2]:lower(),args[3]
    if not key or key == 'config' then gui.toggle(); return
    elseif key == 'test' then
        test_events(); return
    elseif key == 'testcombat' then
        test_combat(); return
    elseif key == 'testfailures' then
        test_failures(); return
    elseif key == 'reset' then
        for k,v in pairs(cfg.defaults()) do config[k] = v end
    elseif (key == 'font' or (key and combat_config.defaults[key] and key:match('_font$'))) and value then
        value = vana.encoding.from_shift_jis(value)
        if not text.font_available(value) then say(text.status()); return end
        config[key] = value
    elseif (key == 'visible' or key == 'bold' or key == 'italic' or key == 'status_failure_enabled') and (value == 'on' or value == 'off') then
        config[key] = value == 'on'
    elseif (key == 'heightmode' and (value == 'scaled' or value == 'native'))
        or ((key == 'language' or key == 'status_failure_language') and (value == 'ja' or value == 'en')) then config[key] = value
    elseif key and cfg.gradient_keys[key] == 'boolean' and (value == 'on' or value == 'off') then config[key] = value == 'on'
    elseif key and cfg.gradient_keys[key] == 'direction' and (value == 'vertical' or value == 'horizontal' or value == 'diagonal') then config[key] = value
    elseif key and cfg.gradient_keys[key] == 'color' and value and value:match('^%x%x%x%x%x%x%x%x$') then config[key] = tonumber(value,16)
    elseif key and cfg.directions[key] and (value == 'up' or value == 'down') then config[key] = value
    elseif key == 'movement' and (value == 'constant' or value == 'pause' or value == 'ease') then config[key] = value
    elseif key and combat_config.choices[key] and value then
        local valid = false
        for _,option in ipairs(combat_config.choices[key]) do if value == option then valid = true end end
        if not valid then say('Invalid value: ' .. key); return end
        config[key] = value
    elseif key and type(combat_config.defaults[key]) == 'boolean' and (value == 'on' or value == 'off') then
        config[key] = value == 'on'
    elseif key and (cfg.limits[key] or geometry.limits[key]) and tonumber(value) and geometry.finite(tonumber(value)) then
        config[key] = tonumber(value)
    elseif key and (key == 'buff_on' or key == 'buff_off' or key == 'debuff_on' or key == 'debuff_off' or key == 'outlinecolor' or key == 'status_failure')
        and value and value:match('^%x%x%x%x%x%x%x%x$') then config[key] = tonumber(value,16)
    elseif key and combat_config.defaults[key] and key:match('color$')
        and value and value:match('^%x%x%x%x%x%x%x%x$') then config[key] = tonumber(value,16)
    else
        say('/flytext [config] opens settings | <setting> <value> | test | reset')
        say('font "Meiryo" | fontsize | outline | bold/italic on/off | duration | fadein | fadeout | speed')
        say('movement constant/pause/ease')
        say('buff_on/buff_off/debuff_on/debuff_off/outlinecolor AARRGGBB | language ja/en | visible on/off')
        say('buff_on_direction/buff_off_direction/debuff_on_direction/debuff_off_direction up/down')
        say('status_failure_enabled on/off | status_failure_language ja/en | status_failure AARRGGBB | status_failure_direction up/down | testfailures')
        say('testcombat | combat_enabled on/off | combat_hide_unknown on/off | combat_layout stack/random')
        say('combat_number_enabled/combat_skill_enabled on/off')
        say('combat_skill_position before/after | combat_skill_gap <pixels>')
        say('combat_damage_max_scale/combat_heal_max_scale 1-5 | combat_damage_scale_at 0-130000 | combat_heal_scale_at 0-9999')
        say('combat_skill_damage_max_scale/combat_skill_heal_max_scale 1-5 | combat_skill_damage_scale_at 0-130000 | combat_skill_heal_scale_at 0-9999')
        say('combat_language ja/en | combat_damage_direction/combat_heal_direction up/down | combat_speed | combat_duration')
        say('combat_movement constant/pause/ease | combat_fadein | combat_fadeout')
        say('combat_number_/combat_skill_: font, fontsize, bold, italic, color, healcolor, outline, outlinecolor, healoutlinecolor')
        say('<buff_on/buff_off/debuff_on/debuff_off/status_failure>_gradient on/off | _gradientcolor AARRGGBB | _gradientdirection vertical/horizontal/diagonal')
        say('combat_number_gradientdirection/combat_number_healgradientdirection vertical/horizontal/diagonal')
        say('<type>_gradientmiddle on/off | <type>_gradientmiddlecolor AARRGGBB')
        say('combat_number_gradientmiddle/combat_number_healgradientmiddle on/off | append color for AARRGGBB')
        say('combat_skill_gradient/combat_skill_healgradient on/off | append color, direction, middle or middlecolor as for numbers')
        say('combat_number_gradient/combat_number_healgradient on/off | combat_number_gradientcolor/combat_number_healgradientcolor AARRGGBB')
        say('scale | depth | perspective | minscale | maxscale | heightmode scaled/native | heightfactor | anchor_fraction | iconsize | icongap | spacing')
        return
    end
    cfg.normalize(config); text.invalidate(); warning = false; settings.save()
    say('Saved: ' .. (key or 'settings'))
end)
