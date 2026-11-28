local imgui = vana.imgui;
local C = require('ft_imgui_constants');
local geometry = require('ft_geometry');
local cfg = require('ft_config');
local widgets = require('ft_gui_widgets');
local locale = require('ft_gui_locale');
local pages = require('ft_gui_data').pages;
local select = require('ft_gui_select').new(imgui);
local M = {};
local opened = {false};
local preview, next_preview = {false}, 0;
local combat_preview, next_combat_preview = {false}, 0;
local inputs, editor_targets = {}, {};
local message, pending, changed_at = nil, false, 0;
local font, sized_font, initialized;
local language, scale, current = 'JP', 1, 1;
local previous_scale, window_width, window_height = nil, 1120, 820;
local S, P = widgets.S, widgets.P;
local function tr(value) return locale.text(language, value); end

function M.toggle()
    opened[1] = not opened[1];
    if not opened[1] then select.close(); end
end

-- Called by the load event, never while building the settings window.
function M.initialize()
    if initialized then return; end
    initialized = true;
    -- Use Windows' installed Yu Gothic Bold instead of a VanaCore font copy.
    local windows = os.getenv('WINDIR') or os.getenv('SystemRoot') or 'C:\\Windows';
    local path = windows .. '/Fonts/YuGothB.ttc';
    local ok, result = pcall(imgui.AddFontFromFileTTF, path, 20);
    if ok and result ~= nil and result ~= false then
        font = result;
        local has_size, legacy_size = pcall(function () return font.LegacySize; end);
        sized_font = has_size and legacy_size ~= nil;
    else
        print('[flytext] Cannot load settings font: ' .. path .. '. Using English UI.');
    end
end

local function rgba(argb)
    return {math.floor(argb / 0x10000) % 256 / 255, math.floor(argb / 0x100) % 256 / 255,
        argb % 256 / 255, math.floor(argb / 0x1000000) % 256 / 255};
end
local function argb(value)
    local function channel(i) return math.floor(math.max(0, math.min(1, value[i])) * 255 + .5); end
    return channel(4) * 0x1000000 + channel(1) * 0x10000 + channel(2) * 0x100 + channel(3);
end

local function draw_header(config, commit)
    imgui.Text(tr('UI language'));
    imgui.SameLine();
    select.button('##ft_ui_language', config.guilanguage, {{'JP','JP'},{'EN','EN'}}, S(100),
        function(value) commit('guilanguage',value); end, scale);
    imgui.SameLine();
    local width = imgui.GetContentRegionAvail();
    local x, y = imgui.GetCursorScreenPos();
    imgui.SetCursorScreenPos({x + math.max(0, width - S(340)), y});
    imgui.Text(tr('Window scale'));
    imgui.SameLine();
    local sx, sy = imgui.GetCursorScreenPos();
    local dl = imgui.GetWindowDrawList();
    widgets.rect(dl, sx, sy, S(150), S(32), P.side, S(5));
    local down = widgets.hit('##ft_scale_down', sx, sy, S(32), S(32));
    widgets.text(dl, sx + S(10), sy + S(4), scale > .75 and P.text or P.dim, '<');
    if down then commit('guiscale', math.max(75, config.guiscale - 25)); end
    local up = widgets.hit('##ft_scale_up', sx + S(118), sy, S(32), S(32));
    widgets.text(dl, sx + S(128), sy + S(4), scale < 2 and P.text or P.dim, '>');
    if up then commit('guiscale', math.min(200, config.guiscale + 25)); end
    imgui.SetCursorScreenPos({sx + S(32), sy});
    local scales = {};
    for percent = 75, 200, 25 do scales[#scales+1] = {percent,('%d%%'):format(percent)}; end
    select.button('##ft_ui_scale', config.guiscale, scales, S(86),
        function(value) commit('guiscale',value); end, scale);
    imgui.SetCursorScreenPos({x, y + S(42)});
    imgui.Dummy({S(1), S(1)});
    imgui.Separator();
end

local function draw_row(row, config, commit)
    if row.when and not row.when(config) then return; end
    local x, y = imgui.GetCursorScreenPos();
    local width = imgui.GetContentRegionAvail();
    local right = x + width - S(4);
    local control_width = S(280);
    imgui.PushTextWrapPos(imgui.GetCursorPosX() + width - control_width - S(24));
    imgui.TextWrapped(tr(row.label));
    imgui.PopTextWrapPos();
    local _, label_end = imgui.GetCursorScreenPos();
    local id = '##ft_' .. row.key;
    if row.kind == 'toggle' then
        local changed, value = widgets.switch(id, right - S(46), y + S(2), config[row.key]);
        if changed then commit(row.key, value); end
    elseif row.kind == 'slider' then
        local changed, value = widgets.slider(id, right - control_width, y, control_width,
            config[row.key], (cfg.limits[row.key] or geometry.limits[row.key]), row.format, tr('Drag the slider or edit the number.'));
        if changed then commit(row.key, value); end
    elseif row.kind == 'choice' then
        local options = {};
        for _, option in ipairs(row.options) do options[#options+1] = {option[1],tr(option[2])}; end
        imgui.SetCursorScreenPos({right - control_width, y});
        select.button(id, config[row.key], options, control_width,
            function(value) commit(row.key,value); end, scale);
    elseif row.kind == 'color' or row.kind == 'optional_color' then
        local color_key = row.color_key or row.key;
        if row.kind == 'optional_color' then
            local changed, value = widgets.switch(id, right - S(112), y + S(2), config[row.key]);
            if changed then commit(row.key, value); end
        end
        imgui.SetCursorScreenPos({right - S(46), y});
        local value = rgba(config[color_key]);
        local flags = C.ImGuiColorEditFlags_NoInputs + C.ImGuiColorEditFlags_AlphaBar + C.ImGuiColorEditFlags_AlphaPreviewHalf;
        if imgui.ColorEdit4('##ft_' .. color_key, value, flags) then commit(color_key, argb(value)); end
    elseif row.kind == 'input' then
        local state = inputs[row.key];
        if not state or state.source ~= config[row.key] then
            state = {source = config[row.key], value = {config[row.key]}}; inputs[row.key] = state;
        end
        imgui.SetCursorScreenPos({right - control_width, y});
        imgui.SetNextItemWidth(control_width - S(80));
        imgui.InputText(id, state.value, 256);
        imgui.SameLine();
        if imgui.Button(tr('Apply') .. '###ft_apply_' .. row.key, {S(68), 0}) then
            local value = state.value[1]:match('^%s*(.-)%s*$');
            commit(row.key, value);
        end
        widgets.tooltip(tr('Current: ') .. config[row.key]);
    end
    imgui.SetCursorScreenPos({x, math.max(y + S(54), label_end + S(8))});
    imgui.Dummy({width, S(1)});
end

local function draw_color_editor(editor, config, commit)
    local selected = editor_targets[editor.id] or editor.targets[1].id
    local options, target = {}, editor.targets[1]
    for _,item in ipairs(editor.targets) do
        options[#options+1] = {item.id,item.label}
        if item.id == selected then target = item end
    end
    local key = target.id
    local state = {['editor_'..editor.id]=selected}
    draw_row({kind='choice',key='editor_'..editor.id,label='Text type',options=options}, state,
        function(_,value) editor_targets[editor.id] = value end)
    local enabled = target.enabled or key..'_gradient'
    draw_row({kind='color',key=target.color or key,label='Start color / opacity'},config,commit)
    draw_row({kind='toggle',key=enabled,label='Enable gradient'},config,commit)
    if config[enabled] then
        draw_row({kind='optional_color',key=enabled..'middle',color_key=enabled..'middlecolor',
            label='Use middle color / opacity'},config,commit)
        draw_row({kind='color',key=target.finish or key..'_gradientcolor',label='End color / opacity'},config,commit)
        draw_row({kind='choice',key=target.direction or key..'_gradientdirection',label='Gradient direction',
            options={{'vertical','Top to bottom'},{'horizontal','Left to right'},{'diagonal','Top left to bottom right'}}},config,commit)
    end
end

local function draw_content(config, commit, actions)
    local _, height = imgui.GetContentRegionAvail();
    local body_height = math.max(S(180), height);
    imgui.PushStyleColor(C.ImGuiCol_ChildBg, widgets.rgba(P.side));
    if imgui.BeginChild('##ft_nav', {S(260), body_height}, false) then
        imgui.PushStyleVar(C.ImGuiStyleVar_ItemSpacing, {S(12), S(4)});
        local group;
        for i, page in ipairs(pages) do
            if group ~= page.group then
                if group then imgui.Spacing(); end
                imgui.PushStyleColor(C.ImGuiCol_Text, widgets.rgba(P.teal));
                imgui.Text(tr(page.group));
                imgui.PopStyleColor();
                imgui.Separator();
                group = page.group;
            end
            local x, y = imgui.GetCursorScreenPos();
            local width = imgui.GetContentRegionAvail();
            local dl = imgui.GetWindowDrawList();
            local chosen = i == current;
            local clicked, hovered = widgets.hit('##ft_category_' .. i, x, y, width, S(40));
            if chosen or hovered then widgets.rect(dl, x, y, width, S(40), chosen and P.active or P.hover, S(6)); end
            if chosen then widgets.rect(dl, x, y + S(8), S(3), S(24), P.accent, S(2)); end
            widgets.text(dl, x + S(12), y + S(10), chosen and P.text or P.dim, tr(page.name));
            if clicked then current = i; end
            imgui.SetCursorScreenPos({x, y + S(42)});
            imgui.Dummy({width, S(1)});
        end
        imgui.PopStyleVar();
    end
    imgui.EndChild();
    imgui.PopStyleColor();
    imgui.SameLine();
    local page = pages[current];
    if imgui.BeginChild('##ft_page_' .. current, {0, body_height}, false) then
        imgui.Text(tr(page.group) .. ' / ' .. tr(page.name));
        imgui.PushStyleColor(C.ImGuiCol_Text, widgets.rgba(P.dim));
        imgui.TextWrapped(tr(page.summary));
        imgui.PopStyleColor();
        imgui.Separator();
        for _, section in ipairs(page.sections) do
            if not section.when or section.when(config) then
                imgui.Spacing();
                local x, y = imgui.GetCursorScreenPos();
                local width = imgui.GetContentRegionAvail();
                local tw = imgui.CalcTextSize(tr(section.name));
                widgets.text(imgui.GetWindowDrawList(), x, y + S(4), P.teal, tr(section.name));
                widgets.rect(imgui.GetWindowDrawList(), x + tw + S(18), y + S(16), math.max(S(1), width - tw - S(18)), S(1), P.line);
                imgui.Dummy({width, S(40)});
                for _, row in ipairs(section.rows) do draw_row(row, config, commit); end
                if section.editor then draw_color_editor(section.editor, config, commit); end
                if section.note then
                    imgui.PushStyleColor(C.ImGuiCol_Text, widgets.rgba(P.dim));
                    imgui.TextWrapped(tr(section.note));
                    imgui.PopStyleColor();
                    imgui.Spacing();
                end
            end
        end
        if page.distance_preview then
            imgui.TextWrapped(tr('Base size at camera depth 5 / 10 / 30: %.2fx / %.2fx / %.2fx'):format(
                geometry.scale_at(config, 5), geometry.scale_at(config, 10), geometry.scale_at(config, 30)));
        end
        if page.status_preview then
            imgui.Spacing();
            if imgui.Button(tr('Test all four events') .. '###ft_test') then actions.test(); end
            imgui.SameLine();
            local px, py = imgui.GetCursorScreenPos();
            local changed, value = widgets.switch('##ft_preview', px, py, preview[1]);
            if changed then preview[1], next_preview = value, 0; end
            imgui.SameLine(); imgui.Text(tr('Loop preview'));
            if imgui.Button(tr('Test failed effects') .. '###ft_test_failures') then actions.test_failures(); end
        end
        if page.combat_preview then
            imgui.Spacing();
            if imgui.Button(tr('Test damage / healing') .. '###ft_test_combat') then actions.test_combat(); end
            imgui.SameLine();
            local px, py = imgui.GetCursorScreenPos();
            local changed, value = widgets.switch('##ft_combat_preview', px, py, combat_preview[1]);
            if changed then combat_preview[1], next_combat_preview = value, 0; end
            imgui.SameLine(); imgui.Text(tr('Loop combat preview'));
        end
        if message then imgui.TextWrapped(locale.error(language, message)); end
    end
    imgui.EndChild();
end

function M.draw(config, actions)
    local function save() actions.save(); pending = false; end
    local function commit(key, value)
        local ok, err = actions.apply(key, value);
        if ok then pending, changed_at, message = true, actions.clock(), nil;
        else message = err or 'Could not apply setting.'; end
    end
    if opened[1] then
        select.begin_frame();
        -- Snapshot preferences for the entire frame; changed controls apply next frame.
        language = font and config.guilanguage or 'EN';
        scale = config.guiscale / 100;
        widgets.set_scale(scale);
        if font then
            if sized_font then imgui.PushFont(font, 20 * scale); else imgui.PushFont(font); end
        end
        widgets.push_style();
        if previous_scale ~= scale then
            local ratio = scale / (previous_scale or 1);
            imgui.SetNextWindowSize({window_width * ratio, window_height * ratio}, C.ImGuiCond_Always);
            previous_scale = scale;
        end
        imgui.SetNextWindowSizeConstraints({S(980), S(660)}, {S(1800), S(1400)});
        if imgui.Begin('flytext - ' .. tr('Flytext settings') .. '###flytext_settings', opened) then
            window_width, window_height = imgui.GetWindowSize();
            if not sized_font then imgui.SetWindowFontScale(scale); end
            draw_header(config, commit);
            draw_content(config, commit, actions);
            -- Continue across categories; pause while the window is collapsed or closed.
            if preview[1] and actions.clock() >= next_preview then
                actions.test(); next_preview = actions.clock() + config.duration + .5;
            end
            if combat_preview[1] and actions.clock() >= next_combat_preview then
                actions.test_combat(); next_combat_preview = actions.clock() + config.combat_duration + .5;
            end

        else select.close(); end
        -- Submit popups after both panes, while still in the root window's ID scope.
        if opened[1] then select.finish(); else select.close(); end
        -- End and style/font cleanup also run for a collapsed or titlebar-closed window.
        imgui.End();
        widgets.pop_style();
        if font then imgui.PopFont(); end
    end
    if pending and (not opened[1] or actions.clock() - changed_at >= .6) then save(); end
end
return M;
