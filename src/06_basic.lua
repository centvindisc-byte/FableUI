-------------------------------------------------------------------------------------------------------
-- Accessories, labels, dividers and buttons
-------------------------------------------------------------------------------------------------------

-- A right-aligned strip at the end of a row that holds key pickers and colour pickers. The row's label
-- is narrowed as accessories are added so the two never overlap.
-- top = true pins the strip to the first line instead of the row's centre (for wrapped labels).
function Fable.Accessories(element, row, label, reserve, top)
    reserve = reserve or 0
    local strip = Box({
        Name = "Accessories",
        AnchorPoint = Vector2.new(1, top and 0 or 0.5),
        Position = top and UDim2.new(1, -reserve, 0, -2) or UDim2.new(1, -reserve, 0.5, 0),
        Size = UDim2.new(0, 0, 0, 24),
        AutomaticSize = Enum.AutomaticSize.X,
        Parent = row,
    })
    local layout = List(strip, 6, Enum.FillDirection.Horizontal, Enum.HorizontalAlignment.Right)
    layout.VerticalAlignment = Enum.VerticalAlignment.Center
    element._strip = strip
    element._accessoryCount = 0

    local fitted
    local function fit()
        if not label then return end
        local width = math.ceil(strip.AbsoluteSize.X / Library.DPIScale)
        if width <= 0 then width = element._accessoryCount * 44 end
        local gap = (element._accessoryCount > 0) and 8 or 0
        local inset = reserve + width + gap + (element._labelInset or 0)
        if inset == fitted then return end
        fitted = inset
        label.Size = UDim2.new(1, -inset, label.Size.Y.Scale, label.Size.Y.Offset)
    end
    strip:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)

    function element:AddKeyPicker(idx, info)
        self._accessoryCount = self._accessoryCount + 1
        Fable.KeyPicker(self, strip, idx, info)
        fit()
        return self
    end

    function element:AddColorPicker(idx, info)
        self._accessoryCount = self._accessoryCount + 1
        Fable.ColorPicker(self, strip, idx, info)
        fit()
        return self
    end
end

-- Hover text for an element, switching to its DisabledTooltip while it is disabled.
function Fable.AttachTooltip(element, gui)
    Tooltip.Attach(gui, function()
        if element.Disabled then return element.DisabledTooltip or element.Tooltip end
        return element.Tooltip
    end)
end

-------------------------------------------------------------------------------------------------------
-- Label
-------------------------------------------------------------------------------------------------------
function Container:AddLabel(a, b)
    local idx, info
    if typeof(a) == "table" then
        info = a
    elseif typeof(b) == "table" then
        idx, info = a, b
    else
        info = { Text = a, DoesWrap = b }
    end
    info = info or {}
    local wrap = info.DoesWrap == true or info.Wrap == true

    local label = Fable.Element("Label", {
        Text = tostring(info.Text or ""),
        DoesWrap = wrap,
        Visible = info.Visible,
    })
    -- 28 px: room for a 24 px keycap or swatch beside the text with 2 px to spare top and bottom.
    local row = Fable.NewRow(self, wrap and 0 or 28, label)
    if wrap then
        row.AutomaticSize = Enum.AutomaticSize.Y
        Padding(row, 3, 0, 3, 0)
    end

    local text = Text({
        Size = wrap and UDim2.new(1, 0, 0, 0) or UDim2.fromScale(1, 1),
        AutomaticSize = wrap and Enum.AutomaticSize.Y or Enum.AutomaticSize.None,
        Text = label.Text,
        TextSize = info.Size or 14,
        TextWrapped = wrap,
        Color = wrap and "TextMuted" or "Text",
        TextTruncate = wrap and Enum.TextTruncate.None or Enum.TextTruncate.AtEnd,
        Parent = row,
    })
    label.TextLabel = text
    -- Wrapped labels take key and colour pickers too; the strip sits level with the first line.
    Fable.Accessories(label, row, text, 0, wrap)

    function label:SetText(value)
        self.Text = tostring(value == nil and "" or value)
        text.Text = self.Text
    end

    local key = idx or info.Idx
    if key then
        Library.Options[key] = label
        Library.Labels[key] = label
    end
    return label
end

-------------------------------------------------------------------------------------------------------
-- Divider
-------------------------------------------------------------------------------------------------------
function Container:AddDivider(info)
    local caption = typeof(info) == "string" and info or (typeof(info) == "table" and info.Text) or nil
    local divider = Fable.Element("Divider", { Text = caption })
    -- Plain: a 13 px row with the hairline on its 6th pixel (6 px above, 6 below). Captioned: a 24 px row
    -- with the hairlines on pixel 12, level with the caption's centre. Whole pixels, so the line is crisp.
    local row = Fable.NewRow(self, caption and 24 or 13, divider)
    if caption then
        local label = Text({
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.fromScale(0.5, 0.5),
            Size = UDim2.fromOffset(0, 16),
            AutomaticSize = Enum.AutomaticSize.X,
            Text = caption,
            TextSize = 12,
            Weight = "Medium",
            Color = "TextFaint",
            Parent = row,
        })
        Padding(label, 0, 8, 0, 8)
        local lines = {}
        for _, side in ipairs({ 0, 1 }) do
            local line = Create("Frame", {
                AnchorPoint = Vector2.new(side, 0),
                Position = UDim2.new(side, 0, 0, 12),
                Size = UDim2.new(0.5, -40, 0, 1),
                BorderSizePixel = 0,
                Parent = row,
            })
            Theme.Bind(line, { BackgroundColor3 = "Border" })
            table.insert(lines, line)
        end
        local lastHalf
        local function fitLines()
            local half = math.ceil(label.AbsoluteSize.X / Library.DPIScale / 2)
            if half <= 0 or half == lastHalf then return end
            lastHalf = half
            for _, line in ipairs(lines) do line.Size = UDim2.new(0.5, -half, 0, 1) end
        end
        label:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitLines)
        fitLines()
    else
        local line = Create("Frame", {
            Position = UDim2.fromOffset(0, 6),
            Size = UDim2.new(1, 0, 0, 1),
            BorderSizePixel = 0,
            Parent = row,
        })
        Theme.Bind(line, { BackgroundColor3 = "Border" })
    end
    return divider
end

-------------------------------------------------------------------------------------------------------
-- Button
-------------------------------------------------------------------------------------------------------
local BUTTON_HEIGHT = 32

local SHEEN = NumberSequence.new({
    NumberSequenceKeypoint.new(0, 1),
    NumberSequenceKeypoint.new(0.38, 1),
    NumberSequenceKeypoint.new(0.5, 0.78),
    NumberSequenceKeypoint.new(0.62, 1),
    NumberSequenceKeypoint.new(1, 1),
})

local function buildButton(row, info, element)
    local primary = info.Variant == "Primary"
    local motion = Fable.Motion
    -- Anchored at its centre so the press scale sinks it in place rather than toward its top-left.
    local frame = Create("Frame", {
        Name = "Button",
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5),
        Size = UDim2.fromScale(1, 1),
        BorderSizePixel = 0,
        Parent = row,
    })
    -- 7 px corners: the same radius as every 32 px field (dropdowns, inputs), so a row of controls
    -- reads as one family.
    Corner(frame, 7)
    local stroke = Stroke(frame, primary and "SliderEnd" or "Border", 1, primary and 0.55 or 0)
    -- Press feedback: the button scales to 0.97 while held and springs back on release.
    local press = Create("UIScale", { Parent = frame })

    -- Primary buttons are filled with the purple slider gradient (a white frame tinted by a UIGradient)
    -- and catch a soft diagonal sheen that sweeps across on hover.
    local gradient, glaze, sheen, sheenGradient
    if primary then
        frame.BackgroundColor3 = Color3.new(1, 1, 1)
        gradient = Create("UIGradient", { Rotation = 0, Parent = frame })
        glaze = Create("Frame", {
            Name = "Glaze",
            Size = UDim2.fromScale(1, 1),
            BackgroundColor3 = Color3.new(1, 1, 1),
            BackgroundTransparency = 1,
            BorderSizePixel = 0,
            ZIndex = 1,
            Parent = frame,
        })
        Corner(glaze, 7)
        sheen = Create("Frame", {
            Name = "Sheen",
            Size = UDim2.fromScale(1, 1),
            BackgroundColor3 = Color3.new(1, 1, 1),
            BorderSizePixel = 0,
            ZIndex = 2,
            Parent = frame,
        })
        Corner(sheen, 7)
        sheenGradient = Create("UIGradient", { Transparency = SHEEN, Rotation = 18, Offset = Vector2.new(-1, 0), Parent = sheen })
    end

    local label = Text({
        Size = UDim2.new(1, -16, 1, 0),
        Position = UDim2.fromOffset(8, 0),
        Text = element.Text,
        TextSize = 13,
        Weight = "Medium",
        Color = primary and "OnAccent" or (element.Risky and "Danger" or "Text"),
        TextXAlignment = Enum.TextXAlignment.Center,
        TextTruncate = Enum.TextTruncate.AtEnd,
        ZIndex = 3,
        Parent = frame,
    })
    -- DoubleClick: a thin bar that drains while the button waits for the confirming click.
    local fuse = Create("Frame", {
        Name = "Fuse",
        AnchorPoint = Vector2.new(0.5, 1),
        Position = UDim2.new(0.5, 0, 1, -3),
        Size = UDim2.new(1, -20, 0, 2),
        BorderSizePixel = 0,
        Visible = false,
        ZIndex = 3,
        Parent = frame,
    })
    Corner(fuse, 1)
    Theme.Bind(fuse, { BackgroundColor3 = "Danger" })
    local hit = Hitbox(frame, 4)

    element.Frame, element.Label, element.Hit = frame, label, hit
    element._stroke = stroke

    local hovered, held, armed = false, false, false
    local function paintGradient()
        if not gradient then return end
        local a, b
        if element.Disabled then
            a, b = Theme.Get("Elevated"), Theme.Get("Elevated")
        else
            a, b = Theme.Get("SliderStart"), Theme.Get("SliderEnd")
        end
        gradient.Color = ColorSequence.new(a, b)
    end
    if gradient then Theme.OnRefresh(paintGradient) end

    local function paint(animate)
        local live = not element.Disabled
        local info = animate and motion.Hover or motion.Instant
        local strokeToken = primary and "SliderEnd" or "Border"
        local strokeAlpha = primary and 0.55 or 0
        -- A disabled Primary drops its violet edge with its gradient, so it reads as plainly off.
        if primary and not live then strokeToken, strokeAlpha = "Border", 0 end
        if armed then
            strokeToken, strokeAlpha = "Danger", 0.2
        elseif live and hovered then
            strokeToken = primary and "SliderEnd" or "BorderStrong"
            strokeAlpha = primary and 0.15 or 0
        end
        Fable.TweenBind(stroke, { Color = strokeToken }, info)
        Tween(stroke, { Transparency = strokeAlpha }, info)
        if primary then
            paintGradient()
            local glow = 1
            if live and held then glow = 0.94 elseif live and hovered then glow = 0.88 end
            Tween(glaze, { BackgroundTransparency = glow }, info)
        else
            local token = "Elevated"
            if armed then token = "DangerSoft"
            elseif live and held then token = "Pressed"
            elseif live and hovered then token = "Hover" end
            Fable.TweenBind(frame, { BackgroundColor3 = token }, info)
        end
        Tween(press, { Scale = (live and held) and 0.97 or 1 }, held and motion.Press or motion.State)
    end

    local function restText(animate)
        label.Text = element.Text
        local token = element.Disabled and "TextFaint" or (primary and "OnAccent" or (element.Risky and "Danger" or "Text"))
        if animate then Fable.TweenBind(label, { TextColor3 = token }, motion.Hover) else Theme.Bind(label, { TextColor3 = token }) end
    end
    element._restText = restText
    paint(false)

    -- Swaps the caption with a quick fade so a text change reads as motion, not a jump.
    local function swapText(text, token)
        label.Text = text
        label.TextTransparency = 1
        Tween(label, { TextTransparency = 0 }, motion.State)
        Fable.TweenBind(label, { TextColor3 = token }, motion.Hover)
    end

    local armTicket = 0
    local function disarm(animate)
        if not armed then return end
        armed = false
        armTicket = armTicket + 1
        fuse.Visible = false
        if animate then swapText(element.Text, element.Disabled and "TextFaint" or (primary and "OnAccent" or (element.Risky and "Danger" or "Text")))
        else restText(false) end
        paint(animate)
    end

    hit.MouseEnter:Connect(function()
        hovered = true
        paint(true)
        if sheenGradient and not element.Disabled then
            sheenGradient.Offset = Vector2.new(-1, 0)
            Tween(sheenGradient, { Offset = Vector2.new(1, 0) }, Fable.Motion.Sheen)
        end
    end)
    hit.MouseLeave:Connect(function() hovered = false held = false paint(true) end)
    hit.MouseButton1Down:Connect(function() held = true paint(true) end)
    hit.MouseButton1Up:Connect(function() held = false paint(true) end)

    hit.MouseButton1Click:Connect(function()
        if element.Disabled or Library.Unloaded then return end
        if element.DoubleClick and not armed then
            armed = true
            armTicket = armTicket + 1
            local ticket = armTicket
            swapText("Click again to confirm", "Danger")
            fuse.Size = UDim2.new(1, -20, 0, 2)
            fuse.Visible = true
            Tween(fuse, { Size = UDim2.new(0, 0, 0, 2) }, TweenInfo.new(1.6, Enum.EasingStyle.Linear))
            paint(true)
            task.delay(1.6, function()
                if armed and ticket == armTicket and not Library.Unloaded then disarm(true) end
            end)
            return
        end
        if armed then disarm(true) else restText(false) end
        Library:SafeCallback(element.Func)
        Library:SafeCallback(element.Callback)
    end)
    Fable.AttachTooltip(element, hit)

    function element:SetText(value)
        self.Text = tostring(value)
        -- While armed the caption reads "Click again to confirm"; the new text shows once it disarms.
        if not armed then label.Text = self.Text end
    end

    function element:SetDisabled(disabled)
        self.Disabled = disabled == true
        if self.Disabled then disarm(false) end
        paint(false)
        restText(false)
    end

    function element:SetVisible(visible)
        self.Visible = visible ~= false
        if self.IsSub then
            frame.Visible = self.Visible
            if self._relayout then self._relayout() end
        else
            Fable.RefreshElement(self)
        end
    end

    if element.Disabled then element:SetDisabled(true) end
    return element
end

-- AddButton accepts ({ Text, Func, ... }), ("Text", func) and (idx, { Text, Func, ... }).
local function buttonInfo(a, b)
    if typeof(a) == "table" then return a end
    if typeof(b) == "table" then
        local info = {}
        for key, value in pairs(b) do info[key] = value end
        if info.Idx == nil then info.Idx = a end
        if info.Text == nil then info.Text = a end
        return info
    end
    return { Text = a, Func = b }
end

function Container:AddButton(a, b)
    local info = buttonInfo(a, b)
    local button = Fable.Element("Button", {
        Text = tostring(info.Text or "Button"),
        Func = info.Func or info.Callback,
        DoubleClick = info.DoubleClick == true,
        Tooltip = info.Tooltip,
        DisabledTooltip = info.DisabledTooltip,
        Risky = info.Risky == true,
        Disabled = info.Disabled == true,
        Visible = info.Visible,
    })
    local row = Fable.NewRow(self, BUTTON_HEIGHT, button)
    local strip = Box({ Size = UDim2.fromScale(1, 1), Parent = row })
    local layout = List(strip, 6, Enum.FillDirection.Horizontal)
    layout.VerticalAlignment = Enum.VerticalAlignment.Center

    local slot = Box({ Size = UDim2.fromScale(1, 1), LayoutOrder = 1, Parent = strip })
    buildButton(slot, info, button)
    button.Slot = slot
    button.Subs = {}

    local function relayout()
        local shown = { slot }
        for _, sub in ipairs(button.Subs) do
            if sub.Visible ~= false then table.insert(shown, sub.Slot) end
            sub.Slot.Visible = sub.Visible ~= false
        end
        -- Every slot gives up a whole-pixel share of the 6 px gaps; the first slots take any remainder.
        local count = #shown
        local total = 6 * (count - 1)
        local share = math.floor(total / count)
        local extra = total - share * count
        for index, frame in ipairs(shown) do
            frame.Size = UDim2.new(1 / count, -(share + (index <= extra and 1 or 0)), 1, 0)
        end
    end

    -- Chaining :AddButton puts another button beside this one, splitting the row evenly.
    function button:AddButton(c, d)
        local subInfo = buttonInfo(c, d)
        local sub = Fable.Element("Button", {
            Text = tostring(subInfo.Text or "Button"),
            Func = subInfo.Func or subInfo.Callback,
            DoubleClick = subInfo.DoubleClick == true,
            Tooltip = subInfo.Tooltip,
            DisabledTooltip = subInfo.DisabledTooltip,
            Risky = subInfo.Risky == true,
            Disabled = subInfo.Disabled == true,
            IsSub = true,
            Visible = subInfo.Visible,
        })
        local subSlot = Box({ Size = UDim2.fromScale(1, 1), LayoutOrder = #button.Subs + 2, Parent = strip })
        sub.Slot = subSlot
        sub._relayout = relayout
        buildButton(subSlot, subInfo, sub)
        -- A sub-button chains too, so Button:AddButton(...):AddButton(...) fills one row.
        function sub:AddButton(e, f) return button:AddButton(e, f) end
        table.insert(button.Subs, sub)
        relayout()
        if subInfo.Idx then Library.Buttons[subInfo.Idx] = sub end
        return sub
    end

    if info.Idx then Library.Buttons[info.Idx] = button end
    return button
end
