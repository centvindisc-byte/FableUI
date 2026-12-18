-------------------------------------------------------------------------------------------------------
-- Slider
--
-- A thick squircle track: label on the left and the value on the right above it, the bar underneath.
-- The filled part is a violet gradient with fine diagonal hatching and a faint top sheen. Gradient and
-- hatching are laid out at the width of the whole track and revealed by the fill, so neither stretches
-- as the value moves. The handle is a slim vertical grip riding just inside the fill's edge. The fill is
-- a CanvasGroup so its rounded ends clip the hatching cleanly. The value is editable: click it and type.
-- Geometry is computed in whole pixels of the track's own (unscaled) width.
-------------------------------------------------------------------------------------------------------
local SLIDER_H, SLIDER_H_COMPACT = 28, 26
local SLIDER_RADIUS = 9
local FILL_MIN = 14          -- the fill never shrinks below this, so the grip always has a seat
local GRIP_W, GRIP_W_DRAG, GRIP_INSET = 4, 6, 7
local STRIPE_PITCH, STRIPE_W, STRIPE_ANGLE = 8, 2, 45
local SHEEN_REST, SHEEN_HOVER, SHEEN_DRAG = 0.9, 0.84, 0.8
local SLIDE = TweenInfo.new(0.14, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
local INSTANT = TweenInfo.new(0)

-- A rounded fill that clips its children to its corners. Falls back to a clipping frame where
-- CanvasGroup is unavailable; the hatching then squares off at the very ends, nothing worse.
local function clippingFill(parent)
    local ok, group = pcall(Instance.new, "CanvasGroup")
    if not ok or not group then
        group = Instance.new("Frame")
        group.ClipsDescendants = true
    end
    group.Name = "Fill"
    group.BackgroundTransparency = 1
    group.BorderSizePixel = 0
    group.Size = UDim2.new(0, FILL_MIN, 1, 0)
    group.ZIndex = 1
    group.Parent = parent
    Create("UICorner", { CornerRadius = UDim.new(0, SLIDER_RADIUS), Parent = group })
    return group
end

function Container:AddSlider(idx, info)
    info = info or {}
    local slider = Fable.Element("Slider", {
        Text = tostring(info.Text or idx or "Slider"),
        Min = tonumber(info.Min) or 0,
        Max = tonumber(info.Max) or 100,
        Rounding = tonumber(info.Rounding) or 0,
        Prefix = info.Prefix or "",
        Suffix = info.Suffix or "",
        Compact = info.Compact == true,
        HideMax = info.HideMax == true,
        Disabled = info.Disabled == true,
        Tooltip = info.Tooltip,
        DisabledTooltip = info.DisabledTooltip,
        Callback = info.Callback,
        FormatDisplayValue = info.FormatDisplayValue,
        Visible = info.Visible,
    })
    if slider.Max < slider.Min then slider.Min, slider.Max = slider.Max, slider.Min end
    local default = tonumber(info.Default) or slider.Min
    slider.Value = U.Clamp(U.Round(default, slider.Rounding), slider.Min, slider.Max)

    local compact = slider.Compact
    local trackH = compact and SLIDER_H_COMPACT or SLIDER_H
    local gripH = trackH - 10
    -- Full: an 18 px caption line, a 6 px gap, then the 28 px bar. Compact: the bar alone, value beside it.
    local row = Fable.NewRow(self, compact and 30 or (18 + 6 + trackH), slider)

    local label = Text({
        Size = UDim2.new(1, -96, 0, 18),
        Text = slider.Text,
        TextTruncate = Enum.TextTruncate.AtEnd,
        Visible = not compact,
        Parent = row,
    })
    -- The value reads as plain text; focused, it becomes a small field. Its padding is pulled out past
    -- the row's edge so at rest the digits line up with the end of the track.
    local valueBox = Text({
        Class = "TextBox",
        AnchorPoint = Vector2.new(1, 0),
        Position = compact and UDim2.new(1, 6, 0.5, -11) or UDim2.new(1, 6, 0, -2),
        Size = UDim2.fromOffset(compact and 60 or 92, 22),
        Text = "",
        TextSize = 13,
        Weight = "Medium",
        Color = "TextMuted",
        ClearTextOnFocus = false,
        TextXAlignment = Enum.TextXAlignment.Right,
        Parent = row,
    })
    Theme.Bind(valueBox, { BackgroundColor3 = "Elevated" })
    Corner(valueBox, 6)
    Padding(valueBox, 0, 6, 0, 6)
    local valueStroke = Stroke(valueBox, "BorderStrong")
    valueStroke.Enabled = false

    local trackHolder = Box({
        Name = "Track",
        AnchorPoint = Vector2.new(0, compact and 0.5 or 1),
        Position = compact and UDim2.fromScale(0, 0.5) or UDim2.fromScale(0, 1),
        Size = compact and UDim2.new(1, -68, 0, trackH) or UDim2.new(1, 0, 0, trackH),
        Parent = row,
    })
    local track = Create("Frame", {
        Size = UDim2.fromScale(1, 1),
        BorderSizePixel = 0,
        Parent = trackHolder,
    })
    Theme.Bind(track, { BackgroundColor3 = "SliderTrack" })
    Corner(track, SLIDER_RADIUS)
    local trackStroke = Stroke(track, "Border")

    local fill = clippingFill(track)
    -- Gradient and hatching are both as wide as the track (sized in layout()), anchored at its left.
    local base = Create("Frame", {
        Name = "Gradient",
        Size = UDim2.new(0, 0, 1, 0),
        BorderSizePixel = 0,
        BackgroundColor3 = Color3.new(1, 1, 1),
        Parent = fill,
    })
    local gradient = Create("UIGradient", { Parent = base })
    local pattern = Box({ Name = "Pattern", Size = UDim2.new(0, 0, 1, 0), ZIndex = 2, Parent = fill })
    local stripes = {}
    -- A faint light from above: white fading out by mid-height. Hover and drag lift it a touch.
    local sheen = Create("Frame", {
        Name = "Sheen",
        Size = UDim2.fromScale(1, 1),
        BorderSizePixel = 0,
        BackgroundColor3 = Color3.new(1, 1, 1),
        BackgroundTransparency = SHEEN_REST,
        ZIndex = 3,
        Parent = fill,
    })
    Create("UIGradient", {
        Rotation = 90,
        Transparency = NumberSequence.new({
            NumberSequenceKeypoint.new(0, 0),
            NumberSequenceKeypoint.new(0.55, 1),
            NumberSequenceKeypoint.new(1, 1),
        }),
        Parent = sheen,
    })

    -- The grip: a slim vertical squircle seated just inside the fill's edge, with a hairline shadow
    -- so it stays crisp against the light end of the gradient.
    local thumb = Create("Frame", {
        Name = "Thumb",
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0, FILL_MIN - GRIP_INSET, 0.5, 0),
        Size = UDim2.fromOffset(GRIP_W, gripH),
        BorderSizePixel = 0,
        ZIndex = 3,
        Parent = track,
    })
    Theme.Bind(thumb, { BackgroundColor3 = "Knob" })
    Corner(thumb, 2)
    local thumbStroke = Create("UIStroke", {
        Thickness = 1,
        Transparency = 0.72,
        ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
        Parent = thumb,
    })
    Theme.Bind(thumbStroke, { Color = "Shadow" })

    -- Track width in local (unscaled) pixels, read off the track's own height so UIScale on the window
    -- (DPI, the open animation) is accounted for. Zero until the track has been laid out.
    local localWidth = 0
    local place

    local function layout()
        local abs = track.AbsoluteSize
        if abs.X <= 0 or abs.Y <= 0 then return end
        local width = math.floor(abs.X * trackH / abs.Y + 0.5)
        localWidth = width
        base.Size = UDim2.new(0, width, 1, 0)
        pattern.Size = UDim2.new(0, width, 1, 0)
        local needed = math.ceil((width + trackH * 2) / STRIPE_PITCH) + 1
        for index = #stripes + 1, needed do
            local stripe = Create("Frame", {
                AnchorPoint = Vector2.new(0.5, 0.5),
                Position = UDim2.new(0, (index - 1) * STRIPE_PITCH - trackH, 0.5, 0),
                Size = UDim2.fromOffset(STRIPE_W, trackH * 2),
                Rotation = STRIPE_ANGLE,
                BorderSizePixel = 0,
                ZIndex = 2,
                Parent = pattern,
            })
            Theme.Bind(stripe, { BackgroundColor3 = "Pattern", BackgroundTransparency = "PatternTransparency" })
            stripes[index] = stripe
        end
        for index, stripe in ipairs(stripes) do stripe.Visible = index <= needed end
        if place then place(false) end
    end
    track:GetPropertyChangedSignal("AbsoluteSize"):Connect(layout)
    task.defer(layout)

    slider.Label, slider.Track, slider.ValueBox = label, track, valueBox
    slider.Fill, slider.Thumb = fill, thumb

    local hovered, dragging, instant = false, false, false

    local function displayValue()
        if slider.FormatDisplayValue then
            local ok, result = pcall(slider.FormatDisplayValue, slider, slider.Value)
            if ok and result ~= nil then return tostring(result) end
        end
        local text = slider.Prefix .. U.FormatNumber(slider.Value, slider.Rounding) .. slider.Suffix
        if slider.HideMax == false and info.ShowMax == true then
            text = text .. " / " .. slider.Prefix .. U.FormatNumber(slider.Max, slider.Rounding) .. slider.Suffix
        end
        return text
    end

    -- Label and value colours, and the focused value field.
    local function paintText()
        local disabled = slider.Disabled
        local focused = valueBox:IsFocused()
        valueBox.BackgroundTransparency = focused and 0 or 1
        valueStroke.Enabled = focused
        local valueToken = disabled and "TextFaint" or ((focused or dragging or hovered) and "Text" or "TextMuted")
        Theme.Bind(valueBox, { TextColor3 = valueToken })
        Theme.Bind(label, { TextColor3 = disabled and "TextFaint" or "Text" })
    end

    -- Interaction state: track brightens and its hairline firms up on hover, the sheen lifts, the grip
    -- widens a little while held.
    local function paintState(animate)
        local disabled = slider.Disabled
        local active = not disabled and (dragging or hovered)
        Theme.Bind(track, { BackgroundColor3 = active and "Hover" or "SliderTrack" })
        Theme.Bind(trackStroke, { Color = active and "BorderStrong" or "Border" })
        local sheenGoal = { BackgroundTransparency = disabled and 1
            or (dragging and SHEEN_DRAG or (hovered and SHEEN_HOVER or SHEEN_REST)) }
        local gripGoal = { Size = UDim2.fromOffset((dragging and not disabled) and GRIP_W_DRAG or GRIP_W, gripH) }
        if animate then
            Tween(sheen, sheenGoal, "Fast")
            Tween(thumb, gripGoal, "Fast")
        else
            sheen.BackgroundTransparency = sheenGoal.BackgroundTransparency
            thumb.Size = gripGoal.Size
        end
        paintText()
    end

    local function paintFill()
        local disabled = slider.Disabled
        local a = Theme.Get(disabled and "TextFaint" or "SliderStart")
        local b = Theme.Get(disabled and "TextFaint" or "SliderEnd")
        gradient.Color = ColorSequence.new(a, b)
        base.BackgroundTransparency = disabled and 0.6 or 0
        pattern.Visible = not disabled
        Theme.Bind(thumb, { BackgroundColor3 = disabled and "KnobOff" or "Knob" })
    end

    -- Places the fill and the grip. The fill runs from FILL_MIN to the full width; the grip's centre
    -- sits GRIP_INSET in from the fill's end, so it travels from GRIP_INSET to width - GRIP_INSET.
    place = function(animate)
        local range = slider.Max - slider.Min
        local alpha = range == 0 and 0 or (slider.Value - slider.Min) / range
        local fillSize, gripPos
        if localWidth > 0 then
            local w = math.floor(FILL_MIN + alpha * (localWidth - FILL_MIN) + 0.5)
            fillSize = UDim2.new(0, w, 1, 0)
            gripPos = UDim2.new(0, w - GRIP_INSET, 0.5, 0)
        else
            local offset = math.floor(FILL_MIN * (1 - alpha) + 0.5)
            fillSize = UDim2.new(alpha, offset, 1, 0)
            gripPos = UDim2.new(alpha, offset - GRIP_INSET, 0.5, 0)
        end
        local tweenInfo = (animate and not instant) and SLIDE or INSTANT
        Tween(fill, { Size = fillSize }, tweenInfo)
        Tween(thumb, { Position = gripPos }, tweenInfo)
        if tweenInfo == INSTANT then
            fill.Size = fillSize
            thumb.Position = gripPos
        end
    end

    local function paint(animate)
        place(animate)
        if not valueBox:IsFocused() then valueBox.Text = displayValue() end
        paintFill()
        paintText()
    end

    function slider:SetValue(value)
        value = tonumber(value)
        if value == nil then return end
        value = U.Clamp(U.Round(value, self.Rounding), self.Min, self.Max)
        if value == self.Value then
            paint(true)
            return
        end
        self.Value = value
        paint(true)
        Fable.Fire(self, value)
    end

    function slider:SetMin(value)
        self.Min = tonumber(value) or self.Min
        if self.Value < self.Min then self:SetValue(self.Min) else paint(false) end
    end

    function slider:SetMax(value)
        self.Max = tonumber(value) or self.Max
        if self.Value > self.Max then self:SetValue(self.Max) else paint(false) end
    end

    function slider:SetPrefix(value) self.Prefix = tostring(value or "") paint(false) end
    function slider:SetSuffix(value) self.Suffix = tostring(value or "") paint(false) end

    function slider:SetText(value)
        self.Text = tostring(value)
        label.Text = self.Text
    end

    function slider:SetDisabled(disabled)
        self.Disabled = disabled == true
        valueBox.TextEditable = not self.Disabled
        if self.Disabled and valueBox:IsFocused() then valueBox:ReleaseFocus() end
        if self.Disabled then dragging = false end
        paint(false)
        paintState(false)
    end

    -- Dragging ------------------------------------------------------------------------------------
    local hit = Hitbox(trackHolder, 4)

    -- Maps the pointer to the grip's centre.
    local function fromPoint(x)
        local width = track.AbsoluteSize.X
        if width <= 0 then return end
        local unit = track.AbsoluteSize.Y / trackH
        if unit <= 0 then unit = Library.DPIScale end
        local span = width - FILL_MIN * unit
        local alpha = 0
        if span > 0 then
            alpha = U.Clamp((x - track.AbsolutePosition.X - GRIP_INSET * unit) / span, 0, 1)
        end
        slider:SetValue(slider.Min + (slider.Max - slider.Min) * alpha)
    end

    hit.InputBegan:Connect(function(input)
        if slider.Disabled or not U.IsPointer(input) then return end
        dragging = true
        paintState(true)
        fromPoint(input.Position.X)
    end)
    hit.MouseEnter:Connect(function()
        hovered = true
        paintState(true)
    end)
    hit.MouseLeave:Connect(function()
        hovered = false
        paintState(true)
    end)
    U.Connect(UserInputService.InputChanged, function(input)
        if dragging and U.IsMove(input) then
            -- While held, the fill and value track the pointer with no easing.
            instant = true
            fromPoint(input.Position.X)
            instant = false
        end
    end)
    U.Connect(UserInputService.InputEnded, function(input)
        if dragging and U.IsPointer(input) then
            dragging = false
            paintState(true)
        end
    end)
    Fable.AttachTooltip(slider, hit)

    -- Typing a value ------------------------------------------------------------------------------
    valueBox.Focused:Connect(function()
        if slider.Disabled then valueBox:ReleaseFocus() return end
        valueBox.Text = U.FormatNumber(slider.Value, slider.Rounding)
        paintText()
    end)
    valueBox.FocusLost:Connect(function()
        local cleaned = valueBox.Text:gsub("[^%d%.%-]", "")
        local number = tonumber(cleaned)
        if number then slider:SetValue(number) end
        valueBox.Text = displayValue()
        paintText()
    end)

    Theme.OnRefresh(function()
        paint(false)
        paintState(false)
    end)
    paint(false)
    paintState(false)
    if slider.Disabled then slider:SetDisabled(true) end

    if idx then Library.Options[idx] = slider end
    slider.Idx = idx
    return slider
end
