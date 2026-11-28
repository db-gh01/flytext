-- Existing setting keys are retained; these definitions only organize the editor.
local M = {}
local function toggle(key,label) return {kind='toggle',key=key,label=label} end
local function slider(key,label,format) return {kind='slider',key=key,label=label,format=format or '%.2f'} end
local function color(key,label) return {kind='color',key=key,label=label} end
local function choice(key,label,options) return {kind='choice',key=key,label=label,options=options} end
local function direction(key,label) return choice(key,label,{{'up','Up'},{'down','Down'}}) end
local function color_editor(id, targets)
    return {name='Colors and gradient', rows={}, editor={id=id,targets=targets},
        note='Select a text type to edit. Start color is also the solid color when gradient is off. Stroke colors and opacity stay separate.'}
end
local function style_page(part,name,summary)
    local p = 'combat_'..part..'_'
    local rows = {}
    if part ~= 'number' then rows[#rows+1] = toggle(p..'inherit','Use number font settings') end
    rows[#rows+1] = {kind='input',key=p..'font',label='Font family'}
    rows[#rows+1] = slider(p..'fontsize','Font size','%.1f')
    rows[#rows+1] = toggle(p..'bold','Bold')
    rows[#rows+1] = toggle(p..'italic','Italic')
    local page = {group='Damage / healing',name=name,summary=summary,sections={
        {name='Font',rows=rows,note=part ~= 'number' and 'Use number font settings applies to font, colors and stroke. Skill name layout and value-based size remain independent. Your individual settings are retained.' or nil},
        {name='Combat colors',rows={color(p..'color','Damage color / opacity'),color(p..'healcolor','Healing color / opacity')}},
        {name='Stroke',rows={slider(p..'outline','Stroke width (0 = off)','%.1f'),
            color(p..'outlinecolor','Damage stroke color / opacity'),color(p..'healoutlinecolor','Healing stroke color / opacity')}},
    }}
    page.sections[2] = color_editor(part, {
        {id='damage',label='Damage',color=p..'color',enabled=p..'gradient',finish=p..'gradientcolor',direction=p..'gradientdirection'},
        {id='heal',label='Healing',color=p..'healcolor',enabled=p..'healgradient',finish=p..'healgradientcolor',direction=p..'healgradientdirection'}})
    if part == 'skill' then
        page.sections[2].note = 'Skill gradients are independent of number gradients, even with font inheritance. When enabled, the skill start color is used. When disabled, inherited font colors still apply.'
    end
    table.insert(page.sections, 2, part == 'number' and
        {name='Value-based number size',rows={slider('combat_damage_max_scale','Maximum damage number multiplier','%.1fx'),
        slider('combat_damage_scale_at','Damage for maximum multiplier','%.0f'),
        slider('combat_heal_max_scale','Maximum healing number multiplier','%.1fx'),
        slider('combat_heal_scale_at','Healing for maximum multiplier','%.0f')},
        note='The multiplier grows from 1x to the maximum and is rounded to one decimal. Amounts above the threshold use the maximum; threshold 0 always uses the maximum. Gaps and movement are unchanged.'}
        or {name='Value-based skill name size',rows={slider('combat_skill_damage_max_scale','Maximum damage skill name multiplier','%.1fx'),
        slider('combat_skill_damage_scale_at','Damage for maximum skill name multiplier','%.0f'),
        slider('combat_skill_heal_max_scale','Maximum healing skill name multiplier','%.1fx'),
        slider('combat_skill_heal_scale_at','Healing for maximum skill name multiplier','%.0f')},
        note='Skill name multipliers and thresholds are independent of number settings, even when the skill name inherits the number font settings. The same rounding and threshold rules apply.'})
    if part == 'skill' then
        table.insert(page.sections, 1, {name='Skill name layout',rows={
        choice('combat_language','Skill name language',{{'ja','Japanese'},{'en','English'}}),
        choice('combat_skill_position','Skill name position',{{'before','Before value'},{'after','After value'}}),
        slider('combat_skill_gap','Skill name / value gap (px)','%.1f')}})
    end
    return page
end
M.pages = {
    {group='Status changes',name='Display and preview',status_preview=true,summary='Visibility, effect language and event preview.',sections={
        {name='Display',rows={toggle('visible','Show status text'),choice('language','Effect language',{{'ja','Japanese'},{'en','English'}})},
            note='Effect language is independent of the settings UI language.'},
        {name='Resist / no effect',rows={toggle('status_failure_enabled','Show resist / no effect'),
            choice('status_failure_language','Resist / no effect language',{{'ja','Japanese'},{'en','English'}})},
            note='Failed effects use their own shared color and direction. Font, timing, speed and layout use status text settings. These notifications do not change tracked statuses.'},
        {name='Preview',rows={},note='Preview uses your current cursor target, including subtargets, or yourself when no valid target is available. Enable Show status text. Real status effects are not changed. Loop preview continues across categories while the window is open and not collapsed.'},
    }},
    {group='Status changes',name='Text and icons',summary='Font, outline and icons for status text.',sections={
        {name='Font',rows={{kind='input',key='font',label='Font family'},slider('fontsize','Font size','%.1f'),toggle('bold','Bold'),toggle('italic','Italic')},
            note='Enter an installed Windows font family and press Apply. Invalid fonts keep the current font. This font affects flytext only, not this settings window.'},
        {name='Stroke',rows={slider('outline','Stroke width (0 = off)','%.1f'),color('outlinecolor','Stroke color / opacity')}},
        {name='Icons',rows={slider('iconsize','Icon size (px)','%.1f'),slider('icongap','Text / icon gap (px)','%.1f')}},
    }},
    {group='Status changes',name='Status colors',summary='Independent colors for status changes and failed effects.',sections={
        color_editor('status', {
            {id='buff_on',label='Buff gained (+)'}, {id='buff_off',label='Buff lost (-)'},
            {id='debuff_on',label='Debuff gained (+)'}, {id='debuff_off',label='Debuff lost (-)'},
            {id='status_failure',label='Resist / no effect'}}),
    }},
    {group='Status changes',name='Timing and movement',summary='Display timing, movement and direction.',sections={
        {name='Timing',rows={slider('duration','Display duration (seconds)'),slider('fadein','Fade in (seconds)'),slider('fadeout','Fade out (seconds)')},
            note='Duration includes both fades. Zero fade time makes that transition immediate.'},
        {name='Movement pattern',rows={choice('movement','Movement pattern',{{'constant','Constant motion'},{'pause','Pause between fades'},{'ease','Decelerate / pause / accelerate'}})},
            note='Constant motion moves throughout. Other patterns stop between fades. Eased motion slows from the movement speed to zero during fade in, then accelerates back during fade out. Applies to status text and icons, including failed effects and shadows.'},
        {name='Movement',rows={slider('speed','Movement speed (px / second)','%.1f'),
            direction('buff_on_direction','Buff gained direction'),direction('buff_off_direction','Buff lost direction'),
            direction('debuff_on_direction','Debuff gained direction'),direction('debuff_off_direction','Debuff lost direction'),
            direction('status_failure_direction','Resist / no effect direction')},
            note='Each event can move up or down. Movement speed, text, icons and spacing share the distance scale. Paused patterns hold for duration minus both fades. If fades exceed duration, both are shortened proportionally. Zero fade time skips that movement phase.'},
    }},
    {group='Status changes',name='Position and spacing',summary='Starting position, model height, spacing and event limit.',sections={
        {name='Layout',rows={slider('anchor_fraction','Start height (0 = feet, 1 = head)'),slider('spacing','Simultaneous event spacing (px)','%.1f'),slider('maxevents','Maximum events','%.0f')}},
        {name='Model height',rows={choice('heightmode','Model height',{{'scaled','Automatic model height'},{'native','Original name anchor'}}),
            slider('heightfactor','Model height multiplier'),slider('offset','NPC fallback height (px)','%.1f')}},
    }},
    {group='Status changes',name='Size and distance',distance_preview=true,summary='Overall size and perspective scaling for status text.',sections={
        {name='Distance scaling',rows={slider('scale','Overall scale'),slider('depth','Reference camera depth','%.1f'),slider('perspective','Perspective strength'),
            slider('minscale','Minimum distance scale'),slider('maxscale','Maximum distance scale')},
            note='Uses the same height and distance calculation as nameplates. Perspective 0 = fixed size; 1 = normal perspective. Only entities behind your character add distance shrinkage. Window scale does not affect flytext size or movement.'},
    }},
}
M.pages[#M.pages+1] = {group='Damage / healing',name='Display and preview',summary='HP results and skill names, independent of status text.',combat_preview=true,sections={
    {name='Combat display',rows={toggle('combat_enabled','Show damage / healing'),
        toggle('combat_skill_enabled','Show skill names'),toggle('combat_number_enabled','Show numeric values'),
        toggle('combat_hide_unknown','Hide results without a skill name')},
        note='Skill names and numeric values can be shown independently. Hidden parts leave no empty space. With values off, results without a skill name show nothing. Applies to damage, healing and skillchains. Unknown skill results can also be filtered. Only HP results are displayed.'},
    {name='Preview',rows={},note='Preview uses your current target, or yourself when no valid target is available. Enable Show damage / healing. Real HP is not changed. Loop preview continues across categories while the window is open and not collapsed.'},
}}
M.pages[#M.pages+1] = style_page('number','Number appearance','Number font, value-based size, colors, gradient and outline.')
M.pages[#M.pages+1] = style_page('skill','Skill name appearance','Skill name language, layout, font, value-based size and colors.')
M.pages[#M.pages+1] = {group='Damage / healing',name='Timing and movement',summary='Display timing, movement and direction.',sections={
    {name='Timing',rows={slider('combat_duration','Display duration (seconds)'),slider('combat_fadein','Fade in (seconds)'),slider('combat_fadeout','Fade out (seconds)')},
        note='Duration includes both fades. Zero fade time makes that transition immediate.'},
    {name='Movement pattern',rows={choice('combat_movement','Movement pattern',{{'constant','Constant motion'},{'pause','Pause between fades'},{'ease','Decelerate / pause / accelerate'}})},
        note='Combat movement is independent of status text. Constant motion moves throughout. Other patterns stop between fades. Eased motion slows from the movement speed to zero during fade in, then accelerates back during fade out. Numbers, skill names and attached skillchains move and fade together.'},
    {name='Movement',rows={direction('combat_damage_direction','Damage direction'),direction('combat_heal_direction','Healing direction'),
        slider('combat_speed','Movement speed (px / second)','%.1f')},
        note='Paused patterns hold for duration minus both fades. If fades exceed duration, both are shortened proportionally. Zero fade time skips that movement phase. Both placement modes use the same pattern and combat distance scale.'},
}}
M.pages[#M.pages+1] = {group='Damage / healing',name='Position and spacing',summary='Starting position, model height, stacks and random placement.',sections={
    {name='Combat placement',rows={choice('combat_layout','Placement mode',{{'stack','Vertical stack'},{'random','Random origins'}}),
        slider('combat_spacing','Simultaneous event spacing (px)','%.1f'),slider('combat_random_x','Random horizontal range (±px)','%.1f'),
        slider('combat_random_y','Random vertical range (±px)','%.1f'),slider('combat_maxevents','Maximum events','%.0f')},
        note='Stacks are separate from status text and split by movement direction. Random origins stay fixed per result and allow overlaps. Ranges, offsets and movement use combat distance scaling.'},
    {name='Starting position',rows={slider('combat_anchor_fraction','Start height (0 = feet, 1 = head)'),
        slider('combat_x','Horizontal offset (px)','%.1f'),slider('combat_y','Vertical offset (px)','%.1f')}},
    {name='Model height',rows={choice('combat_heightmode','Model height',{{'scaled','Automatic model height'},{'native','Original name anchor'}}),
        slider('combat_heightfactor','Model height multiplier'),slider('combat_offset','NPC fallback height (px)','%.1f')}},
}}
M.pages[#M.pages+1] = {group='Damage / healing',name='Size and distance',summary='Overall size and perspective scaling for damage and healing.',sections={
    {name='Distance scaling',rows={slider('combat_scale','Overall scale'),slider('combat_depth','Reference camera depth','%.1f'),
        slider('combat_perspective','Perspective strength'),slider('combat_minscale','Minimum distance scale'),slider('combat_maxscale','Maximum distance scale')}},
}}
return M
