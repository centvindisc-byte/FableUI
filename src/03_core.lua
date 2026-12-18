-------------------------------------------------------------------------------------------------------
-- Core runtime: the ScreenGui, its layers, callbacks, tooltips and popups
-------------------------------------------------------------------------------------------------------
local Create, Box, Corner, Stroke, Padding, List, Text, Hitbox, Tween =
    U.Create, U.Box, U.Corner, U.Stroke, U.Padding, U.List, U.Text, U.Hitbox, U.Tween

function Library:SafeCallback(fn, ...)
    if typeof(fn) ~= "function" then return end
    local results = { pcall(fn, ...) }
    if not results[1] then
        local message = tostring(results[2])
        warn("[FableUI] callback error: " .. message)
        if self.NotifyOnError then
            self:Notify({ Title = "Callback error", Description = message, Time = 5 })
        end
        return
    end
    return unpackArgs(results, 2)
end

function Library:GiveSignal(connection)
    table.insert(self.Signals, connection)
    return connection
end

function Library:OnUnload(callback)
    table.insert(self.UnloadSignals, callback)
end

-- Where the interface lives: the executor's hidden container if it has one, CoreGui if it can be
-- reached, otherwise the player's own PlayerGui (which is also what Studio uses).
local function mountTarget()
    if typeof(gethui) == "function" then
        local ok, container = pcall(gethui)
        if ok and container then return container end
    end
    local ok = pcall(function() return CoreGui:GetChildren() end)
    if ok and not RunService:IsStudio() then return CoreGui end
    if LocalPlayer then
        return LocalPlayer:FindFirstChildOfClass("PlayerGui") or LocalPlayer:WaitForChild("PlayerGui", 5)
    end
    return CoreGui
end

local ScreenGui = Create("ScreenGui", {
    Name = "FableUI",
    ResetOnSpawn = false,
    IgnoreGuiInset = true,
    ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
    DisplayOrder = 9999,
})
pcall(function() ScreenGui.Parent = mountTarget() end)
if ScreenGui.Parent == nil then ScreenGui.Parent = CoreGui end
Library.ScreenGui = ScreenGui

local function layer(name, zindex)
    local frame = Box({ Name = name, Size = UDim2.fromScale(1, 1), ZIndex = zindex, Parent = ScreenGui })
    local scale = Create("UIScale", { Scale = Library.DPIScale, Parent = frame })
    return frame, scale
end

-- Windows, then anything that floats above them (dropdowns, pickers, tooltips), then toasts.
Fable.WindowLayer, Fable.WindowScale = layer("Windows", 10)
Fable.OverlayLayer, Fable.OverlayScale = layer("Overlay", 50)
Fable.NotifyLayer, Fable.NotifyScale = layer("Notifications", 80)

-- Converts a screen-space point into the overlay layer's local, unscaled offset space.
function Fable.ToOverlay(point)
    local origin = Fable.OverlayLayer.AbsolutePosition
    return (point - origin) / Library.DPIScale
end

-------------------------------------------------------------------------------------------------------
-- Tooltip
-------------------------------------------------------------------------------------------------------
local Tooltip = {}
Fable.Tooltip = Tooltip

do
    local frame = Create("Frame", {
        Name = "Tooltip",
        AutomaticSize = Enum.AutomaticSize.XY,
        BorderSizePixel = 0,
        Visible = false,
        ZIndex = 200,
        Parent = Fable.OverlayLayer,
    })
    Theme.Bind(frame, { BackgroundColor3 = "Elevated" })
    Corner(frame, 6)
    Stroke(frame, "BorderStrong")
    Padding(frame, 6, 9, 6, 9)
    Create("UISizeConstraint", { MaxSize = Vector2.new(260, 400), Parent = frame })
    local label = Text({
        AutomaticSize = Enum.AutomaticSize.XY,
        Size = UDim2.fromOffset(0, 0),
        TextSize = 13,
        TextWrapped = true,
        Color = "TextMuted",
        ZIndex = 201,
        Parent = frame,
    })
    Tooltip.Frame, Tooltip.Label = frame, label

    local owner, pending = nil, 0
    function Tooltip.Attach(gui, getText)
        gui.MouseEnter:Connect(function()
            local text = getText()
            if not text or text == "" then return end
            owner = gui
            pending = pending + 1
            local ticket = pending
            task.delay(0.35, function()
                if owner ~= gui or ticket ~= pending or Library.Unloaded then return end
                label.Text = text
                frame.Visible = true
            end)
        end)
        gui.MouseLeave:Connect(function()
            if owner == gui then
                owner = nil
                frame.Visible = false
            end
        end)
    end

    U.Connect(RunService.RenderStepped, function()
        if not frame.Visible then return end
        local point = Fable.ToOverlay(U.MouseLocation())
        frame.Position = UDim2.fromOffset(point.X + 14, point.Y + 18)
    end)
end

-------------------------------------------------------------------------------------------------------
-- Popups: one floating panel at a time (dropdown list, colour picker, keybind mode menu).
-- Clicking anywhere outside the open popup and its anchor closes it.
-------------------------------------------------------------------------------------------------------
local Popup = { Current = nil }
Fable.Popup = Popup

function Popup.Open(panel, anchor, onClose)
    if Popup.Current and Popup.Current.Panel ~= panel then Popup.Close() end
    Popup.Current = { Panel = panel, Anchor = anchor, OnClose = onClose }
    panel.Visible = true
end

function Popup.Close()
    local current = Popup.Current
    if not current then return end
    Popup.Current = nil
    current.Panel.Visible = false
    if current.OnClose then Library:SafeCallback(current.OnClose) end
end

function Popup.IsOpen(panel)
    return Popup.Current ~= nil and Popup.Current.Panel == panel
end

-- Places a panel directly under (or above, if there is no room below) an anchor element.
function Popup.Place(panel, anchor, width, gap)
    gap = gap or 6
    local scale = Library.DPIScale
    local topLeft = Fable.ToOverlay(anchor.AbsolutePosition)
    local anchorSize = anchor.AbsoluteSize / scale
    local layerSize = Fable.OverlayLayer.AbsoluteSize / scale
    local w = width or anchorSize.X
    local h = panel.AbsoluteSize.Y / scale
    if h <= 0 then h = panel.Size.Y.Offset end
    local x = U.Clamp(topLeft.X + anchorSize.X - w, 6, math.max(6, layerSize.X - w - 6))
    if width == nil then x = topLeft.X end
    local y = topLeft.Y + anchorSize.Y + gap
    if y + h > layerSize.Y - 6 then
        y = math.max(6, topLeft.Y - h - gap)
    end
    panel.Position = UDim2.fromOffset(x, y)
    if width then panel.Size = UDim2.fromOffset(w, panel.Size.Y.Offset) end
end

U.Connect(UserInputService.InputBegan, function(input)
    local current = Popup.Current
    if not current then return end
    if input.UserInputType ~= Enum.UserInputType.MouseButton1 and input.UserInputType ~= Enum.UserInputType.Touch
        and input.UserInputType ~= Enum.UserInputType.MouseButton2 then
        return
    end
    local point = U.MouseLocation()
    if input.UserInputType == Enum.UserInputType.Touch then
        point = Vector2.new(input.Position.X, input.Position.Y)
    end
    if U.Inside(current.Panel, point) then return end
    if current.Anchor and U.Inside(current.Anchor, point) then return end
    Popup.Close()
end)

-- A floating panel in the overlay layer, styled like every other surface.
function Fable.Panel(props)
    local panel = Create("Frame", {
        Name = props.Name or "Panel",
        Size = props.Size or UDim2.fromOffset(200, 100),
        BorderSizePixel = 0,
        Visible = false,
        ZIndex = 100,
        ClipsDescendants = props.Clip == true,
        Parent = Fable.OverlayLayer,
    })
    Theme.Bind(panel, { BackgroundColor3 = "Surface" })
    Corner(panel, 8)
    Stroke(panel, "BorderStrong")
    return panel
end
