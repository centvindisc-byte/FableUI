-------------------------------------------------------------------------------------------------------
-- Slider
--
-- Label and value on one line, the track underneath. The filled part of the track is a violet
-- gradient with fine diagonal hatching over it. Both the gradient and the hatching are laid out at the
-- width of the whole track and revealed by the fill, so neither stretches as the value moves: the
-- colour under any point of the track is always the same. The fill is a CanvasGroup so its rounded
-- ends clip the hatching cleanly. The value is editable: click it and type.
-------------------------------------------------------------------------------------------------------
local TRACK_H, THUMB = 8, 14
local RING_HOVER, RING_DRAG = 24, 26
local STRIPE_PITCH, STRIPE_W, STRIPE_ANGLE = 7, 2, 45
local SLIDE = TweenInfo.new(0.08, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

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
    group.Size = UDim2.fromScale(0, 1)
    group.ZIndex = 1
    group.Parent = parent
    Create("UICorner", { CornerRadius = UDim.new(0.5, 0), Parent = group })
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
    local row = Fable.NewRow(self, compact and 26 or 44, slider)

    local label = Text({
        Size = UDim2.new(1, -96, 0, 20),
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
        Position = compact and UDim2.new(1, 6, 0.5, -11) or UDim2.new(1, 6, 0, -1),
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
    Corner(valueBox, 5)
    Padding(valueBox, 0, 6, 0, 6)

    local trackHolder = Box({
        Name = "Track",
        AnchorPoint = Vector2.new(0, compact and 0.5 or 1),
        Position = compact and UDim2.fromScale(0, 0.5) or UDim2.fromScale(0, 1),
        Size = compact and UDim2.new(1, -68, 0, 20) or UDim2.new(1, 0, 0, 20),
        Parent = row,
    })
    local track = Create("Frame", {
        AnchorPoint = Vector2.new(0, 0.5),
        Position = UDim2.new(0, 0, 0.5, 0),
        Size = UDim2.new(1, 0, 0, TRACK_H),
        BorderSizePixel = 0,
        Parent = trackHolder,
    })
    Theme.Bind(track, { BackgroundColor3 = "SliderTrack" })
    Create("UICorner", { CornerRadius = UDim.new(0.5, 0), Parent = track })
    Stroke(track, "Border")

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

    -- Focus ring behind the thumb: hidden at rest, a soft lilac halo on hover, a little wider on drag.
    local ring = Create("Frame", {
        Name = "Ring",
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0, 0.5),
        Size = UDim2.fromOffset(THUMB, THUMB),
        BorderSizePixel = 0,
        BackgroundTransparency = 1,
        ZIndex = 2,
        Parent = track,
    })
    Theme.Bind(ring, { BackgroundColor3 = "SliderEnd" })
    Create("UICorner", { CornerRadius = UDim.new(0.5, 0), Parent = ring })

    -- The thumb: a solid knob with a 2 px cut-out ring in the surface colour, so it stays crisp against
    -- the light end of the gradient and against the empty track alike.
    local thumb = Create("Frame", {
        Name = "Thumb",
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0, 0.5),
        Size = UDim2.fromOffset(THUMB, THUMB),
        BorderSizePixel = 0,
        ZIndex = 3,
        Parent = track,
    })
    Theme.Bind(thumb, { BackgroundColor3 = "Knob" })
    Create("UICorner", { CornerRadius = UDim.new(0.5, 0), Parent = thumb })
    local thumbStroke = Create("UIStroke", {
        Thickness = 2,
        ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
        Parent = thumb,
    })
    Theme.Bind(thumbStroke, { Color = "Surface" })

    -- Lays the gradient and hatching out at the track's width in local (unscaled) units. The scale is
    -- read off the track's own height so UIScale on the window (DPI, the open animation) is accounted for.
    local function layout()
        local abs = track.AbsoluteSize
        if abs.X <= 0 or abs.Y <= 0 then return end
        local width = math.floor(abs.X * TRACK_H / abs.Y + 0.5)
        base.Size = UDim2.new(0, width, 1, 0)
        pattern.Size = UDim2.new(0, width, 1, 0)
        local needed = math.ceil((width + TRACK_H * 2) / STRIPE_PITCH) + 1
        for index = #stripes + 1, needed do
            local stripe = Create("Frame", {
                AnchorPoint = Vector2.new(0.5, 0.5),
                Position = UDim2.new(0, (index - 1) * STRIPE_PITCH - TRACK_H, 0.5, 0),
                Size = UDim2.fromOffset(STRIPE_W, TRACK_H * 2),
                Rotation = STRIPE_ANGLE,
                BorderSizePixel = 0,
                ZIndex = 2,
                Parent = pattern,
            })
            Theme.Bind(stripe, { BackgroundColor3 = "Pattern", BackgroundTransparency = "PatternTransparency" })
            stripes[index] = stripe
        end
        for index, stripe in ipairs(stripes) do stripe.Visible = index <= needed end
    end
    track:GetPropertyChangedSignal("AbsoluteSize"):Connect(layout)
    task.defer(layout)

    slider.Label, slider.Track, slider.ValueBox = label, track, valueBox
    slider.Fill, slider.Thumb = fill, thumb

    local hovered, dragging = false, false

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
        local valueToken = disabled and "TextFaint" or ((focused or dragging or hovered) and "Text" or "TextMuted")
        Theme.Bind(valueBox, { TextColor3 = valueToken })
        Theme.Bind(label, { TextColor3 = disabled and "TextFaint" or "Text" })
    end

    -- Interaction state: the ring around the thumb, then the text.
    local function paintState(animate)
        local disabled = slider.Disabled
        local active = not disabled and (dragging or hovered)
        local ringSize = (dragging and not disabled) and RING_DRAG or (active and RING_HOVER or THUMB)
        local goal = {
            Size = UDim2.fromOffset(ringSize, ringSize),
            BackgroundTransparency = disabled and 1 or (dragging and 0.78 or (hovered and 0.86 or 1)),
        }
        if animate then
            Tween(ring, goal, "Fast")
        else
            ring.Size, ring.BackgroundTransparency = goal.Size, goal.BackgroundTransparency
        end
        paintText()
    end

    local function paintFill()
        local disabled = slider.Disabled
        local a = Theme.Get(disabled and "TextFaint" or "SliderStart")
        local b = Theme.Get(disabled and "TextFaint" or "SliderEnd")
        gradient.Color = ColorSequence.new(a, b)
        base.BackgroundTransparency = disabled and 0.55 or 0
        pattern.Visible = not disabled
        Theme.Bind(thumb, { BackgroundColor3 = disabled and "KnobOff" or "Knob" })
    end

    local function paint(animate)
        local range = slider.Max - slider.Min
        local alpha = range == 0 and 0 or (slider.Value - slider.Min) / range
        -- The thumb travels from its own radius to the far end minus it, so it never overhangs the row;
        -- the fill ends under the thumb's centre.
        local r = THUMB / 2
        local x = UDim.new(alpha, r - 2 * r * alpha)
        local infoTween = animate and SLIDE or TweenInfo.new(0)
        Tween(fill, { Size = UDim2.new(x, UDim.new(1, 0)) }, infoTween)
        Tween(thumb, { Position = UDim2.new(x, UDim.new(0.5, 0)) }, infoTween)
        Tween(ring, { Position = UDim2.new(x, UDim.new(0.5, 0)) }, infoTween)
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
        if self.Disabled and dragging then
            dragging = false
            thumb.Size = UDim2.fromOffset(THUMB, THUMB)
        end
        paint(false)
        paintState(false)
    end

    -- Dragging ------------------------------------------------------------------------------------
    local hit = Hitbox(trackHolder, 4)

    local function fromPoint(x)
        local width = track.AbsoluteSize.X
        if width <= 0 then return end
        local unit = track.AbsoluteSize.Y / TRACK_H
        if unit <= 0 then unit = Library.DPIScale end
        local inset = (THUMB / 2) * unit
        local span = width - inset * 2
        local alpha = 0
        if span > 0 then alpha = U.Clamp((x - track.AbsolutePosition.X - inset) / span, 0, 1) end
        slider:SetValue(slider.Min + (slider.Max - slider.Min) * alpha)
    end

    hit.InputBegan:Connect(function(input)
        if slider.Disabled or not U.IsPointer(input) then return end
        dragging = true
        Tween(thumb, { Size = UDim2.fromOffset(THUMB + 2, THUMB + 2) }, "Fast")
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
        if dragging and U.IsMove(input) then fromPoint(input.Position.X) end
    end)
    U.Connect(UserInputService.InputEnded, function(input)
        if dragging and U.IsPointer(input) then
            dragging = false
            Tween(thumb, { Size = UDim2.fromOffset(THUMB, THUMB) }, "Fast")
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

    Theme.OnRefresh(function() paint(false) end)
    paint(false)
    if slider.Disabled then slider:SetDisabled(true) end

    if idx then Library.Options[idx] = slider end
    slider.Idx = idx
    return slider
end
