-------------------------------------------------------------------------------------------------------
-- Slider
--
-- Label and value on one line, the track underneath. The filled part of the track is a violet
-- gradient with a fine diagonal stripe texture laid over it. The value is editable: click it and type.
-------------------------------------------------------------------------------------------------------
local TRACK_H, THUMB = 8, 16
local STRIPE_GAP, STRIPE_W = 7, 3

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
        Size = UDim2.new(1, -90, 0, 20),
        Text = slider.Text,
        TextTruncate = Enum.TextTruncate.AtEnd,
        Visible = not compact,
        Parent = row,
    })
    local valueBox = Text({
        Class = "TextBox",
        AnchorPoint = Vector2.new(1, 0),
        Position = compact and UDim2.new(1, 0, 0.5, -10) or UDim2.new(1, 0, 0, 0),
        Size = UDim2.fromOffset(compact and 54 or 86, 20),
        Text = "",
        TextSize = 13,
        Weight = "Medium",
        Color = "TextMuted",
        ClearTextOnFocus = false,
        TextXAlignment = Enum.TextXAlignment.Right,
        Parent = row,
    })

    local trackHolder = Box({
        Name = "Track",
        AnchorPoint = Vector2.new(0, 1),
        Position = compact and UDim2.new(0, 0, 0.5, 10) or UDim2.new(0, 0, 1, 0),
        Size = compact and UDim2.new(1, -64, 0, 20) or UDim2.new(1, 0, 0, 18),
        Parent = row,
    })
    local track = Create("Frame", {
        AnchorPoint = Vector2.new(0, 0.5),
        Position = UDim2.new(0, 0, 0.5, 0),
        Size = UDim2.new(1, 0, 0, TRACK_H),
        BorderSizePixel = 0,
        Parent = trackHolder,
    })
    Theme.Bind(track, { BackgroundColor3 = "Elevated" })
    Corner(track, TRACK_H / 2)
    Stroke(track, "Border")
    local fill = Create("Frame", {
        Name = "Fill",
        Size = UDim2.fromScale(0, 1),
        BorderSizePixel = 0,
        BackgroundColor3 = Color3.new(1, 1, 1),
        ClipsDescendants = true,
        Parent = track,
    })
    Corner(fill, TRACK_H / 2)
    local gradient = Create("UIGradient", { Parent = fill })

    -- The texture: thin slanted bars at a fixed pitch. They live in a strip as wide as the whole track,
    -- so the pattern stays put while the fill grows over it instead of stretching.
    local pattern = Box({ Name = "Pattern", Size = UDim2.new(0, 0, 1, 0), Parent = fill })
    local stripes = {}
    local function buildStripes()
        local width = math.floor(track.AbsoluteSize.X / Library.DPIScale + 0.5)
        if width <= 0 then return end
        pattern.Size = UDim2.new(0, width, 1, 0)
        local needed = math.ceil((width + TRACK_H * 2) / STRIPE_GAP) + 1
        for index = #stripes + 1, needed do
            local stripe = Create("Frame", {
                AnchorPoint = Vector2.new(0.5, 0.5),
                Position = UDim2.new(0, (index - 1) * STRIPE_GAP - TRACK_H, 0.5, 0),
                Size = UDim2.fromOffset(STRIPE_W, TRACK_H * 3),
                Rotation = 35,
                BorderSizePixel = 0,
                BackgroundTransparency = 0.8,
                Parent = pattern,
            })
            Theme.Bind(stripe, { BackgroundColor3 = "Pattern" })
            stripes[index] = stripe
        end
        for index, stripe in ipairs(stripes) do stripe.Visible = index <= needed end
    end
    track:GetPropertyChangedSignal("AbsoluteSize"):Connect(buildStripes)
    task.defer(buildStripes)

    -- A sheen across the top half of the fill gives the bar a little depth.
    local sheen = Create("Frame", {
        Size = UDim2.new(1, 0, 0.5, 0),
        BorderSizePixel = 0,
        BackgroundColor3 = Color3.new(1, 1, 1),
        BackgroundTransparency = 0.88,
        Parent = fill,
    })
    sheen.Name = "Sheen"

    local thumb = Create("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0, 0.5),
        Size = UDim2.fromOffset(THUMB, THUMB),
        BorderSizePixel = 0,
        ZIndex = 3,
        Parent = track,
    })
    Theme.Bind(thumb, { BackgroundColor3 = "Knob" })
    Corner(thumb, THUMB / 2)
    -- Soft halo in the gradient's light end.
    local thumbStroke = Create("UIStroke", { Thickness = 4, Transparency = 0.55, Parent = thumb })
    local thumbScale = Create("UIScale", { Scale = 0.9, Parent = thumb })

    local function paintGradient()
        local disabled = slider.Disabled
        local a = Theme.Get(disabled and "BorderStrong" or "SliderStart")
        local b = Theme.Get(disabled and "BorderStrong" or "SliderEnd")
        gradient.Color = ColorSequence.new(a, b)
        thumbStroke.Color = b
        thumbStroke.Transparency = disabled and 1 or 0.55
    end

    slider.Label, slider.Track, slider.ValueBox = label, track, valueBox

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

    local function paint(animate)
        local range = slider.Max - slider.Min
        local alpha = range == 0 and 0 or (slider.Value - slider.Min) / range
        local infoTween = animate and U.Ease.Fast or TweenInfo.new(0)
        Tween(fill, { Size = UDim2.fromScale(alpha, 1) }, infoTween)
        Tween(thumb, { Position = UDim2.fromScale(alpha, 0.5) }, infoTween)
        if not valueBox:IsFocused() then valueBox.Text = displayValue() end
        Theme.Bind(label, { TextColor3 = slider.Disabled and "TextFaint" or "Text" })
        paintGradient()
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
        paint(false)
    end

    -- Dragging ------------------------------------------------------------------------------------
    local hit = Hitbox(trackHolder, 4)
    local dragging = false

    local function fromPoint(x)
        local start = track.AbsolutePosition.X
        local width = track.AbsoluteSize.X
        if width <= 0 then return end
        local alpha = U.Clamp((x - start) / width, 0, 1)
        slider:SetValue(slider.Min + (slider.Max - slider.Min) * alpha)
    end

    hit.InputBegan:Connect(function(input)
        if slider.Disabled or not U.IsPointer(input) then return end
        dragging = true
        Tween(thumbScale, { Scale = 1.12 }, "Fast")
        Theme.Bind(valueBox, { TextColor3 = "Accent" })
        fromPoint(input.Position.X)
    end)
    hit.MouseEnter:Connect(function()
        if not slider.Disabled and not dragging then Tween(thumbScale, { Scale = 1 }, "Fast") end
    end)
    hit.MouseLeave:Connect(function()
        if not dragging then Tween(thumbScale, { Scale = 0.9 }, "Fast") end
    end)
    U.Connect(UserInputService.InputChanged, function(input)
        if dragging and U.IsMove(input) then fromPoint(input.Position.X) end
    end)
    U.Connect(UserInputService.InputEnded, function(input)
        if dragging and U.IsPointer(input) then
            dragging = false
            Tween(thumbScale, { Scale = 0.9 }, "Fast")
            if not valueBox:IsFocused() then Theme.Bind(valueBox, { TextColor3 = "TextMuted" }) end
        end
    end)
    Fable.AttachTooltip(slider, hit)

    -- Typing a value ------------------------------------------------------------------------------
    valueBox.Focused:Connect(function()
        if slider.Disabled then valueBox:ReleaseFocus() return end
        valueBox.Text = U.FormatNumber(slider.Value, slider.Rounding)
        Theme.Bind(valueBox, { TextColor3 = "Accent" })
    end)
    valueBox.FocusLost:Connect(function()
        Theme.Bind(valueBox, { TextColor3 = "TextMuted" })
        local cleaned = valueBox.Text:gsub("[^%d%.%-]", "")
        local number = tonumber(cleaned)
        if number then slider:SetValue(number) end
        valueBox.Text = displayValue()
    end)

    Theme.OnRefresh(function() paint(false) end)
    paint(false)
    if slider.Disabled then slider:SetDisabled(true) end

    if idx then Library.Options[idx] = slider end
    slider.Idx = idx
    return slider
end
