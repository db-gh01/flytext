local imgui = vana.imgui;
local C = require('ft_imgui_constants');
local M = {};
local scale = 1;
function M.set_scale(value) scale = value; end
local function S(n) return n * scale; end
local P = {
    bg = 0xFF221816, side = 0xFF1A1210, line = 0xFF3E2E2A,
    text = 0xFFF1EAE8, dim = 0xFF95807B, accent = 0xFFF7A27A,
    teal = 0xFFB3D35F, off = 0xFF422F2B, knob = 0xFFF8F3F2,
    active = 0xFF40231B, hover = 0xFF34231F,
};
local function rgba(c)
    return { c % 256 / 255, math.floor(c / 256) % 256 / 255,
        math.floor(c / 65536) % 256 / 255, math.floor(c / 16777216) / 255 };
end
function M.push_style()
    local colors = {
        { C.ImGuiCol_Text, P.text }, { C.ImGuiCol_TextDisabled, P.dim },
        { C.ImGuiCol_WindowBg, P.bg }, { C.ImGuiCol_ChildBg, P.bg },
        { C.ImGuiCol_PopupBg, P.side }, { C.ImGuiCol_Border, P.line },
        { C.ImGuiCol_FrameBg, P.side }, { C.ImGuiCol_FrameBgHovered, P.hover },
        { C.ImGuiCol_FrameBgActive, P.active }, { C.ImGuiCol_Button, P.off },
        { C.ImGuiCol_ButtonHovered, P.hover }, { C.ImGuiCol_ButtonActive, P.active },
        { C.ImGuiCol_Header, P.active }, { C.ImGuiCol_HeaderHovered, P.hover },
        { C.ImGuiCol_HeaderActive, P.active }, { C.ImGuiCol_TitleBg, P.side },
        { C.ImGuiCol_TitleBgActive, P.side }, { C.ImGuiCol_Separator, P.line },
        { C.ImGuiCol_ScrollbarBg, P.bg }, { C.ImGuiCol_ScrollbarGrab, P.off },
    };
    for _, c in ipairs(colors) do imgui.PushStyleColor(c[1], rgba(c[2])); end
    imgui.PushStyleVar(C.ImGuiStyleVar_WindowPadding, { S(18), S(16) });
    imgui.PushStyleVar(C.ImGuiStyleVar_FramePadding, { S(10), S(6) });
    imgui.PushStyleVar(C.ImGuiStyleVar_FrameRounding, S(6));
    imgui.PushStyleVar(C.ImGuiStyleVar_WindowRounding, S(9));
    imgui.PushStyleVar(C.ImGuiStyleVar_ScrollbarSize, S(14));
    imgui.PushStyleVar(C.ImGuiStyleVar_ItemSpacing, { S(12), S(10) });
end
function M.pop_style()
    imgui.PopStyleVar(6);
    imgui.PopStyleColor(20);
end

local function text(dl, x, y, color, value)
    dl:AddText({ x, y }, color, value);
end
local function rect(dl, x, y, w, h, color, rounding)
    dl:AddRectFilled({ x, y }, { x + w, y + h }, color, rounding or 0);
end
local function hit(id, x, y, w, h)
    imgui.SetCursorScreenPos({ x, y });
    local clicked = imgui.InvisibleButton(id, { w, h });
    return clicked, imgui.IsItemHovered(), imgui.IsItemActive();
end
local function tooltip(hint)
    if imgui.IsItemHovered() then
        imgui.BeginTooltip();
        imgui.Text(hint);
        imgui.EndTooltip();
    end
end

M.S, M.P, M.rgba = S, P, rgba;
M.text, M.rect, M.hit, M.tooltip = text, rect, hit, tooltip;

function M.switch(id, x, y, value)
    local clicked, hovered = hit(id, x, y, S(46), S(26));
    if clicked then value = not value; end
    local dl = imgui.GetWindowDrawList();
    rect(dl, x, y, S(46), S(26), value and P.accent or (hovered and P.hover or P.off), S(13));
    dl:AddCircleFilled({x + S(value and 33 or 13), y + S(13)}, S(10), P.knob, 24);
    return clicked, value;
end

-- The number box remains editable for precise values, including signed offsets.
function M.slider(id, x, y, width, value, range, format, hint)
    local dl = imgui.GetWindowDrawList();
    local track = width - S(110);
    local _, hovered, active = hit(id, x - S(6), y, track + S(12), S(32));
    local changed = false;
    if active then
        local mx = imgui.GetMousePos();
        local ratio = math.max(0, math.min(1, (mx - x) / track));
        local step = format == '%.0f' and 1 or (format == '%.1f' and 10 or 100);
        local next_value = math.floor((range[1] + ratio * (range[2] - range[1])) * step + .5) / step;
        changed, value = next_value ~= value, next_value;
    end
    tooltip(hint);
    local t = math.max(0, math.min(1, (value - range[1]) / (range[2] - range[1])));
    rect(dl, x, y + S(14), track, S(4), P.off, S(2));
    if t > 0 then rect(dl, x, y + S(14), math.max(S(4), track * t), S(4), P.accent, S(2)); end
    dl:AddCircleFilled({x + track * t, y + S(16)}, S(active and 8 or 7), hovered and P.accent or P.knob, 24);
    imgui.SetCursorScreenPos({x + width - S(94), y});
    imgui.SetNextItemWidth(S(94));
    local number = {value};
    if imgui.InputFloat(id .. '_number', number, 0, 0, format) then
        -- Reject NaN/infinity before the setting reaches game geometry.
        if number[1] == number[1] and number[1] > -math.huge and number[1] < math.huge then
            value = math.max(range[1], math.min(range[2], number[1]));
            changed = true;
        end
    end
    tooltip(hint);
    return changed, value;
end
return M;
