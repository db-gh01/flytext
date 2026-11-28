-- Submit dropdown fields in their panes, then open/draw their native popups
-- in the settings root after EndChild. Child-owned popups can render behind
-- the settings background in VanaCore (see speechbubble/sb_select.lua).
local C = require('ft_imgui_constants')
local widgets = require('ft_gui_widgets')
local P = widgets.P
local M = {}
function M.new(imgui)
    local self = {}
    local active, cancelled, requests
    function self.begin_frame() requests = {} end
    function self.close() if active then cancelled = true end end
    function self.button(id, value, options, width, choose, scale)
        local s = scale or 1
        local label, list_width = tostring(value), width
        for _,option in ipairs(options) do
            if option[1] == value then label = option[2] end
            list_width = math.max(list_width, math.min(420*s, imgui.CalcTextSize(option[2])+36*s))
        end
        local clicked = imgui.Button('###'..id:gsub('^#+',''), {width,imgui.GetFrameHeight()})
        local x,y = imgui.GetItemRectMin()
        local right,bottom = imgui.GetItemRectMax()
        local dl = imgui.GetWindowDrawList()
        local _,text_h = imgui.CalcTextSize(label)
        dl:PushClipRect({x+8*s,y}, {right-28*s,bottom}, true)
        dl:AddText({x+8*s,(y+bottom-text_h)/2}, P.text, label)
        dl:PopClipRect()
        local cx,cy = right-14*s,(y+bottom)/2
        local direction = active and active.id == id and not cancelled and -1 or 1
        dl:AddLine({cx-4*s,cy-2*s*direction}, {cx,cy+2*s*direction}, P.dim, 1.5*s)
        dl:AddLine({cx,cy+2*s*direction}, {cx+4*s,cy-2*s*direction}, P.dim, 1.5*s)
        requests[#requests+1] = {id=id,value=value,options=options,width=list_width,
            choose=choose,scale=s,x=x,y=y,bottom=bottom,clicked=clicked}
    end
    function self.finish()
        local current
        for _,request in ipairs(requests) do
            if active and request.id == active.id then current = request end
            if request.clicked then
                -- OpenPopup and BeginPopup must use the same root ID scope.
                imgui.OpenPopup(request.id..'.list')
                active,cancelled,current = request,false,request
                break
            end
        end
        if not active then return end
        if not current then cancelled = true else active = current end
        local popup = active.id..'.list'
        if not imgui.IsPopupOpen(popup) then active,cancelled = nil,false; return end
        local s,x,y,bottom = active.scale,active.x,active.y,active.bottom
        local top,up = bottom+2*s,false
        local max_h = math.min(420*s,(#active.options*34+16)*s)
        local ok,io = pcall(imgui.GetIO)
        if ok and io and io.DisplaySize and io.DisplaySize.y > 0 then
            local below,above = io.DisplaySize.y-top-10*s,y-12*s
            up = below < max_h and above > below
            max_h = math.max(1,math.min(max_h,up and above or below))
        end
        imgui.SetNextWindowPos({x,up and y-2*s or top},0,{0,up and 1 or 0})
        imgui.SetNextWindowSizeConstraints({active.width,0},{active.width,max_h})
        imgui.PushStyleVar(C.ImGuiStyleVar_WindowPadding,{10*s,8*s})
        imgui.PushStyleVar(C.ImGuiStyleVar_ItemSpacing,{8*s,8*s})
        if imgui.BeginPopup(popup) then
            if cancelled then
                imgui.CloseCurrentPopup(); active,cancelled = nil,false
            else
                for index,option in ipairs(active.options) do
                    if imgui.Selectable(option[2]..'##ft_option_'..index,option[1] == active.value,0,{0,26*s}) then
                        local choose,changed = active.choose,option[1] ~= active.value
                        imgui.CloseCurrentPopup(); active,cancelled = nil,false
                        if changed then choose(option[1]) end
                        break
                    end
                end
            end
            imgui.EndPopup()
        end
        imgui.PopStyleVar(2)
    end
    return self
end
return M
