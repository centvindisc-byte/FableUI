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

-- The top-bar inset. Touch InputObject positions are measured below it, while this ScreenGui (which
-- ignores the inset) and GetMouseLocation measure from the very top of the screen.
function Fable.GuiInset()
    local ok, inset = pcall(function() return game:GetService("GuiService"):GetGuiInset() end)
    if ok and typeof(inset) == "Vector2" then return inset end
    return Vector2.new(0, 0)
end

-- Roblox's top bar (menu, chat and backpack buttons) covers the top of the screen, and this ScreenGui
-- draws over it. The floating layer (watermark, keybind list, popups, tooltips) starts just below the
-- bar, so a dark chip or panel never lands on top of Roblox's own buttons as a black strip. Every
-- placement in that layer goes through Fable.ToOverlay, so nothing else changes. Re-fitted whenever
-- the menu is shown, in case a game hides or shows the top bar.
function Fable.TopInset()
    return math.max(0, math.floor(Fable.GuiInset().Y + 0.5))
end

function Fable.FitOverlay()
    local top = Fable.TopInset()
    local layer = Fable.OverlayLayer
    if layer.Position.Y.Offset ~= top then
        layer.Position = UDim2.fromOffset(0, top)
        layer.Size = UDim2.new(1, 0, 1, -top)
    end
    return top
end
Fable.FitOverlay()

-- Screen point of a pointer input, in the same space as AbsolutePosition.
function Fable.PointerPoint(input)
    if input and input.UserInputType == Enum.UserInputType.Touch then
        return Vector2.new(input.Position.X, input.Position.Y) + Fable.GuiInset()
    end
    return U.MouseLocation()
end

-------------------------------------------------------------------------------------------------------
-- Tooltip
-------------------------------------------------------------------------------------------------------
local Tooltip = {}
Fable.Tooltip = Tooltip

-- Motion presets shared by the structural pieces (popups, tabs, buttons, toasts).
Fable.Motion = {
    -- Zero length: takes over from any tween still running on the same property. Shared, not made per paint.
    Instant = TweenInfo.new(0),
    PageRise = TweenInfo.new(0.24, Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
    Slide = TweenInfo.new(0.22, Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
    Sheen = TweenInfo.new(0.7, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut),
    HeaderLag = TweenInfo.new(0.18, Enum.EasingStyle.Quint, Enum.EasingDirection.Out, 0, false, 0.03),
    Hover = TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
    Press = TweenInfo.new(0.08, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
    State = TweenInfo.new(0.18, Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
    Open = TweenInfo.new(0.16, Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
    Close = TweenInfo.new(0.1, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
}

-- Re-binds a property to a theme token, but glides there from the current value instead of jumping.
-- The registry still holds the token, so theme switches repaint it as usual.
function Fable.TweenBind(instance, map, info)
    local goals, from = {}, {}
    for property, token in pairs(map) do from[property] = instance[property] end
    Theme.Bind(instance, map)
    for property, token in pairs(map) do
        goals[property] = Theme.Get(token)
        instance[property] = from[property]
    end
    return Tween(instance, goals, info or Fable.Motion.State)
end

-- Draws a UIStroke inside its frame's edge where the engine supports it, so a CanvasGroup (which
-- clips to its own bounds) never cuts its border off.
function Fable.InnerStroke(stroke)
    pcall(function() stroke.BorderStrokePosition = Enum.BorderStrokePosition.Inner end)
    return stroke
end

-- A group that can fade as one piece (children included). Falls back to a plain Frame.
function Fable.FadeGroup(props)
    local ok, group = pcall(Create, "CanvasGroup", props)
    if ok and group then return group end
    return Create("Frame", props)
end

do
    local frame = Fable.FadeGroup({
        Name = "Tooltip",
        -- Sized by its text alone: without an explicit zero size the frame keeps Roblox's default
        -- 100 x 100 as a minimum and every tip shows as a large dark square.
        Size = UDim2.fromOffset(0, 0),
        AutomaticSize = Enum.AutomaticSize.XY,
        BorderSizePixel = 0,
        Visible = false,
        ZIndex = 200,
        Parent = Fable.OverlayLayer,
    })
    Theme.Bind(frame, { BackgroundColor3 = "Elevated" })
    Corner(frame, 7)
    Fable.InnerStroke(Stroke(frame, "BorderStrong"))
    Padding(frame, 7, 10, 7, 10)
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
    -- The label wraps at 240 px (the frame's 260 less its padding); without this a long tip would grow
    -- past the frame instead of wrapping inside it.
    Create("UISizeConstraint", { MaxSize = Vector2.new(240, 400), Parent = label })
    Tooltip.Frame, Tooltip.Label = frame, label

    local owner, pending, shownAt = nil, 0, 0
    local canFade = frame:IsA("CanvasGroup")
    function Tooltip.Attach(gui, getText)
        gui.MouseEnter:Connect(function()
            local text = getText()
            if not text or text == "" then return end
            owner = gui
            pending = pending + 1
            local ticket = pending
            task.delay(0.35, function()
                if owner ~= gui or ticket ~= pending or Library.Unloaded then return end
                -- The element may have been hidden (tab switch, closed window) while the delay ran.
                if Fable.Shown and not Fable.Shown(gui) then owner = nil return end
                label.Text = text
                shownAt = os.clock()
                -- Fades in while rising a few pixels toward the pointer offset.
                if canFade then
                    frame.GroupTransparency = 1
                    Tween(frame, { GroupTransparency = 0 }, Fable.Motion.Open)
                end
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

    local nextCheck, lastX, lastY = 0, nil, nil
    U.Connect(RunService.RenderStepped, function()
        if not frame.Visible then return end
        -- MouseLeave never fires for an element that is hidden under the pointer, so check here
        -- (four times a second: walking the ancestors every frame adds nothing you could see).
        local now = os.clock()
        if owner == nil or (now >= nextCheck and (owner.Parent == nil or (Fable.Shown and not Fable.Shown(owner)))) then
            owner = nil
            frame.Visible = false
            return
        end
        if now >= nextCheck then nextCheck = now + 0.25 end
        local scale = Library.DPIScale
        local point = Fable.ToOverlay(U.MouseLocation())
        local layerSize = Fable.OverlayLayer.AbsoluteSize / scale
        local size = frame.AbsoluteSize / scale
        local t = U.Clamp((os.clock() - shownAt) / 0.16, 0, 1)
        local rise = math.floor(5 * (1 - t) * (1 - t) + 0.5)
        -- Below and right of the pointer; flipped to the other side when it would leave the screen.
        local x, y = point.X + 14, point.Y + 18
        if layerSize.X > 0 and x + size.X > layerSize.X - 8 then x = point.X - size.X - 10 end
        if layerSize.Y > 0 and y + size.Y > layerSize.Y - 8 then y = point.Y - size.Y - 10 end
        x, y = math.max(8, x), math.max(8, y)
        x, y = math.floor(x + 0.5), math.floor(y + rise + 0.5)
        -- A still pointer leaves the tooltip where it is: no write.
        if x == lastX and y == lastY then return end
        lastX, lastY = x, y
        frame.Position = UDim2.fromOffset(x, y)
    end)
end

-------------------------------------------------------------------------------------------------------
-- Popups: one floating panel at a time (dropdown list, colour picker, keybind mode menu).
-- Clicking anywhere outside the open popup and its anchor closes it. Panels open with a short fade,
-- a 0.96 -> 1 scale and a 4 px slide away from their anchor, and close a little faster.
-------------------------------------------------------------------------------------------------------
local Popup = { Current = nil, Motion = setmetatable({}, { __mode = "k" }) }
Fable.Popup = Popup

local function motionOf(panel)
    local state = Popup.Motion[panel]
    if not state then
        state = {
            Scale = panel:FindFirstChildOfClass("UIScale") or Create("UIScale", { Name = "PopScale", Parent = panel }),
            Ticket = 0,
        }
        Popup.Motion[panel] = state
    end
    return state
end

local function shadowOf(panel)
    local shadow = Fable.Shadows and Fable.Shadows[panel]
    if shadow and shadow.Parent then return shadow end
    return nil
end

local function animateIn(panel, anchor)
    local state = motionOf(panel)
    state.Ticket = state.Ticket + 1
    local target = panel.Position
    local below = true
    if anchor and anchor.Parent then
        local top = Fable.ToOverlay(anchor.AbsolutePosition)
        below = target.Y.Offset >= top.Y
    end
    local w = panel.Size.X.Offset
    local h = panel.Size.Y.Offset
    if h <= 0 then h = panel.AbsoluteSize.Y / Library.DPIScale end
    local s0 = 0.96
    local dx = math.floor(w * (1 - s0) / 2 + 0.5)
    local dy = below and -4 or (math.floor(h * (1 - s0) + 0.5) + 4)
    local info = Fable.Motion.Open
    panel.Position = UDim2.new(target.X.Scale, target.X.Offset + dx, target.Y.Scale, target.Y.Offset + dy)
    state.Scale.Scale = s0
    if panel:IsA("CanvasGroup") then panel.GroupTransparency = 1 end
    local shadow = shadowOf(panel)
    -- The shadow fades with the panel; its theme binding is lifted for the motion and restored after.
    if shadow then Theme.Unbind(shadow, "ImageTransparency") shadow.ImageTransparency = 1 end
    panel.Visible = true
    Tween(state.Scale, { Scale = 1 }, info)
    state.PositionTween = Tween(panel, { Position = target }, info)
    if panel:IsA("CanvasGroup") then Tween(panel, { GroupTransparency = 0 }, info) end
    if shadow then
        Tween(shadow, { ImageTransparency = Theme.Get("ShadowTransparency") }, info)
        local ticket = state.Ticket
        task.delay(info.Time, function()
            if state.Ticket ~= ticket or shadow.Parent == nil then return end
            Theme.Bind(shadow, { ImageTransparency = "ShadowTransparency" })
        end)
    end
end

local function animateOut(panel)
    local state = motionOf(panel)
    state.Ticket = state.Ticket + 1
    local ticket = state.Ticket
    if state.PositionTween then state.PositionTween:Cancel() state.PositionTween = nil end
    if not panel:IsA("CanvasGroup") or Library.Unloaded then
        panel.Visible = false
        state.Scale.Scale = 1
        local shadow = shadowOf(panel)
        if shadow then Theme.Bind(shadow, { ImageTransparency = "ShadowTransparency" }) end
        return
    end
    local info = Fable.Motion.Close
    Tween(state.Scale, { Scale = 0.98 }, info)
    Tween(panel, { GroupTransparency = 1 }, info)
    local shadow = shadowOf(panel)
    if shadow then Theme.Unbind(shadow, "ImageTransparency") Tween(shadow, { ImageTransparency = 1 }, info) end
    task.delay(info.Time, function()
        if state.Ticket ~= ticket or Library.Unloaded or panel.Parent == nil then return end
        if Popup.IsOpen(panel) then return end
        panel.Visible = false
        state.Scale.Scale = 1
        panel.GroupTransparency = 0
        if shadow and shadow.Parent then Theme.Bind(shadow, { ImageTransparency = "ShadowTransparency" }) end
    end)
end

function Popup.Open(panel, anchor, onClose)
    if Popup.Current and Popup.Current.Panel ~= panel then Popup.Close() end
    local reopen = Popup.Current and Popup.Current.Panel == panel
    Popup.Current = { Panel = panel, Anchor = anchor, OnClose = onClose }
    if reopen and panel.Visible then return end
    animateIn(panel, anchor)
end

function Popup.Close()
    local current = Popup.Current
    if not current then return end
    Popup.Current = nil
    animateOut(current.Panel)
    if current.OnClose then Library:SafeCallback(current.OnClose) end
end

function Popup.IsOpen(panel)
    return Popup.Current ~= nil and Popup.Current.Panel == panel
end

-- Places a panel directly under (or above, if there is no room below) an anchor element.
function Popup.Place(panel, anchor, width, gap)
    gap = gap or 6
    local scale = Library.DPIScale
    local state = Popup.Motion[panel]
    -- A placement while the open motion runs wins over the motion's own target.
    if state and state.PositionTween then state.PositionTween:Cancel() state.PositionTween = nil end
    local popScale = (state and state.Scale.Scale > 0) and state.Scale.Scale or 1
    local topLeft = Fable.ToOverlay(anchor.AbsolutePosition)
    local anchorSize = anchor.AbsoluteSize / scale
    local layerSize = Fable.OverlayLayer.AbsoluteSize / scale
    local w = width or anchorSize.X
    local h = panel.AbsoluteSize.Y / scale / popScale
    if h <= 0 then h = panel.Size.Y.Offset end
    -- A given width right-aligns the panel to its anchor; otherwise it starts at the anchor's left edge.
    -- Either way it stays 6 px inside the screen.
    local x = width and (topLeft.X + anchorSize.X - w) or topLeft.X
    x = U.Clamp(x, 6, math.max(6, layerSize.X - w - 6))
    local y = topLeft.Y + anchorSize.Y + gap
    if y + h > layerSize.Y - 6 then
        y = math.max(6, topLeft.Y - h - gap)
    end
    panel.Position = UDim2.fromOffset(math.floor(x + 0.5), math.floor(y + 0.5))
    if width then panel.Size = UDim2.fromOffset(math.floor(w + 0.5), panel.Size.Y.Offset) end
end

U.Connect(UserInputService.InputBegan, function(input)
    local current = Popup.Current
    if not current then return end
    if input.UserInputType ~= Enum.UserInputType.MouseButton1 and input.UserInputType ~= Enum.UserInputType.Touch
        and input.UserInputType ~= Enum.UserInputType.MouseButton2 then
        return
    end
    local point = Fable.PointerPoint(input)
    if U.Inside(current.Panel, point) then return end
    if current.Anchor and U.Inside(current.Anchor, point) then return end
    Popup.Close()
end)

-- A floating panel in the overlay layer, styled like every other surface. It is a CanvasGroup so the
-- whole panel fades as one piece, and it carries a soft shadow that sits just under it in the layer.
function Fable.Panel(props)
    local panel = Fable.FadeGroup({
        Name = props.Name or "Panel",
        Size = props.Size or UDim2.fromOffset(200, 100),
        BorderSizePixel = 0,
        Visible = false,
        ZIndex = 100,
        ClipsDescendants = props.Clip == true,
        Parent = Fable.OverlayLayer,
    })
    Theme.Bind(panel, { BackgroundColor3 = "Surface" })
    Corner(panel, 9)
    Fable.InnerStroke(Stroke(panel, "BorderStrong"))
    if Fable.TrackShadow then Fable.TrackShadow(panel, Fable.OverlayLayer, 18, 99) end
    return panel
end
