-------------------------------------------------------------------------------------------------------
-- Toggle and Checkbox
-------------------------------------------------------------------------------------------------------
-- Switch: a squircle track (not a full pill) that matches the thick slider. Off it is an Elevated well
-- with a hairline border and a muted knob; on it fills with the SliderStart -> SliderEnd gradient and a
-- near-white rounded-square knob slides across. All offsets are whole pixels.
local SWITCH_W, SWITCH_H, SWITCH_R = 42, 24, 8
local KNOB, KNOB_R, KNOB_PAD, KNOB_PRESS = 18, 6, 3, 4
local BOX, BOX_R = 18, 5
local TOGGLE_EASE = TweenInfo.new(0.16, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)

local function toggleCommon(container, idx, info, style)
    info = info or {}
    local toggle = Fable.Element("Toggle", {
        Text = tostring(info.Text or idx or "Toggle"),
        Value = info.Default == true,
        Risky = info.Risky == true,
        Disabled = info.Disabled == true,
        Tooltip = info.Tooltip,
        DisabledTooltip = info.DisabledTooltip,
        Callback = info.Callback,
        Visible = info.Visible,
        Style = style,
        Addons = {},
    })
    local row = Fable.NewRow(container, 30, toggle)
    local hit = Hitbox(row, 1)

    local checkbox = style == "Checkbox"
    local control, knob, check, label
    local radius = checkbox and BOX_R or SWITCH_R

    if checkbox then
        control = Create("Frame", {
            Name = "Box",
            AnchorPoint = Vector2.new(0, 0.5),
            Position = UDim2.new(0, 0, 0.5, 0),
            Size = UDim2.fromOffset(BOX, BOX),
            BorderSizePixel = 0,
            Parent = row,
        })
        label = Text({
            Position = UDim2.fromOffset(BOX + 10, 0),
            Size = UDim2.new(1, -(BOX + 10), 1, 0),
            Text = toggle.Text,
            TextTruncate = Enum.TextTruncate.AtEnd,
            Parent = row,
        })
        toggle._labelInset = BOX + 10
        Fable.Accessories(toggle, row, label, 0)
    else
        control = Create("Frame", {
            Name = "Switch",
            AnchorPoint = Vector2.new(1, 0.5),
            Position = UDim2.new(1, 0, 0.5, 0),
            Size = UDim2.fromOffset(SWITCH_W, SWITCH_H),
            BorderSizePixel = 0,
            Parent = row,
        })
        label = Text({
            Size = UDim2.new(1, -(SWITCH_W + 12), 1, 0),
            Text = toggle.Text,
            TextTruncate = Enum.TextTruncate.AtEnd,
            Parent = row,
        })
        Fable.Accessories(toggle, row, label, SWITCH_W + 12)
    end
    Corner(control, radius)
    local stroke = Stroke(control, "Border")

    -- Gradient fill for the on state: a white frame tinted by a UIGradient, faded in and out.
    local fill = Create("Frame", {
        Name = "Fill",
        Size = UDim2.fromScale(1, 1),
        BorderSizePixel = 0,
        BackgroundColor3 = Color3.new(1, 1, 1),
        BackgroundTransparency = 1,
        ZIndex = 1,
        Parent = control,
    })
    Corner(fill, radius)
    local gradient = Create("UIGradient", { Rotation = 0, Parent = fill })

    if checkbox then
        -- Crisp 2 px check mark on whole-pixel centres, drawn above the gradient.
        check = Box({
            Name = "Check",
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.fromScale(0.5, 0.5),
            Size = UDim2.fromOffset(12, 12),
            ZIndex = 2,
            Parent = control,
        })
        for _, seg in ipairs({ { 3, 7, 6, 45 }, { 8, 6, 10, -45 } }) do
            local part = Create("Frame", {
                AnchorPoint = Vector2.new(0.5, 0.5),
                Position = UDim2.fromOffset(seg[1], seg[2]),
                Size = UDim2.fromOffset(seg[3], 2),
                Rotation = seg[4],
                BorderSizePixel = 0,
                ZIndex = 2,
                Parent = check,
            })
            Corner(part, 1)
            Theme.Bind(part, { BackgroundColor3 = "OnAccent" })
        end
    else
        knob = Create("Frame", {
            Name = "Knob",
            AnchorPoint = Vector2.new(0, 0.5),
            Position = UDim2.new(0, KNOB_PAD, 0.5, 0),
            Size = UDim2.fromOffset(KNOB, KNOB),
            BorderSizePixel = 0,
            ZIndex = 2,
            Parent = control,
        })
        Corner(knob, KNOB_R)
        -- A faint dark hairline keeps the knob crisp against the light end of the gradient.
        Stroke(knob, "Shadow", 1, 0.82)
    end
    toggle.Label, toggle.Control = label, control

    local hovered, pressed = false, false
    local function paint(animate)
        local on = toggle.Value
        local disabled = toggle.Disabled
        local tw = animate and TOGGLE_EASE or TweenInfo.new(0)
        local labelToken = disabled and "TextFaint" or (toggle.Risky and "Danger" or "Text")
        Theme.Bind(label, { TextColor3 = labelToken })

        -- Track / box base.
        local hot = hovered and not disabled
        Theme.Unbind(control, "BackgroundColor3")
        Tween(control, {
            BackgroundColor3 = Theme.Get(hot and not on and "Hover" or "Elevated"),
            BackgroundTransparency = disabled and 0.45 or 0,
        }, tw)

        -- Gradient fill.
        local a, b
        if toggle.Risky then
            local danger = Theme.Get("Danger")
            a, b = danger:Lerp(Color3.new(0, 0, 0), 0.18), danger:Lerp(Color3.new(1, 1, 1), 0.22)
        else
            a, b = Theme.Get("SliderStart"), Theme.Get("SliderEnd")
        end
        gradient.Color = ColorSequence.new(a, b)
        Tween(fill, { BackgroundTransparency = on and (disabled and 0.55 or 0) or 1 }, tw)

        -- Hairline border: brightens a touch on hover.
        if on then
            Theme.Bind(stroke, { Color = toggle.Risky and "Danger" or "SliderStart" })
            Tween(stroke, { Transparency = disabled and 0.7 or (hot and 0.15 or 0.45) }, tw)
        else
            Theme.Bind(stroke, { Color = hot and "BorderStrong" or "Border" })
            Tween(stroke, { Transparency = disabled and 0.5 or 0 }, tw)
        end

        if knob then
            Theme.Unbind(knob, "BackgroundColor3")
            local w = KNOB + ((pressed and not disabled) and KNOB_PRESS or 0)
            local x = on and (SWITCH_W - KNOB_PAD - w) or KNOB_PAD
            Tween(knob, {
                Position = UDim2.new(0, x, 0.5, 0),
                Size = UDim2.fromOffset(w, KNOB),
                BackgroundColor3 = Theme.Get((on and not disabled) and "Knob" or "KnobOff"),
                BackgroundTransparency = disabled and 0.35 or 0,
            }, tw)
        end
        if check then
            local wasVisible = check.Visible
            check.Visible = on
            if on and animate and not wasVisible then
                local scale = check:FindFirstChildOfClass("UIScale") or Create("UIScale", { Parent = check })
                scale.Scale = 0.6
                Tween(scale, { Scale = 1 }, TOGGLE_EASE)
            end
        end
    end
    toggle._paint = paint
    Theme.OnRefresh(function() paint(false) end)

    hit.MouseEnter:Connect(function() hovered = true paint(true) end)
    hit.MouseLeave:Connect(function()
        hovered = false
        pressed = false
        paint(true)
    end)
    hit.MouseButton1Down:Connect(function()
        if toggle.Disabled or Library.Unloaded then return end
        pressed = true
        paint(true)
    end)
    hit.MouseButton1Up:Connect(function()
        if not pressed then return end
        pressed = false
        paint(true)
    end)
    hit.MouseButton1Click:Connect(function()
        pressed = false
        if toggle.Disabled or Library.Unloaded then return end
        toggle:SetValue(not toggle.Value)
    end)
    Fable.AttachTooltip(toggle, hit)

    function toggle:SetValue(value)
        value = value == true
        if self.Value == value then
            paint(true)
            return
        end
        self.Value = value
        paint(true)
        -- Key pickers bound with SyncToggleState follow the toggle's state.
        for _, addon in ipairs(self.Addons) do
            if addon.Type == "KeyPicker" and addon.SyncToggleState then
                addon.Toggled = value
                Library:UpdateKeybindFrame()
            end
        end
        Fable.Fire(self, value)
    end

    function toggle:SetText(value)
        self.Text = tostring(value)
        label.Text = self.Text
    end

    function toggle:SetDisabled(disabled)
        self.Disabled = disabled == true
        if self.Disabled then pressed = false end
        paint(true)
    end

    function toggle:SetRisky(risky)
        self.Risky = risky == true
        paint(true)
    end

    paint(false)
    if idx then Library.Toggles[idx] = toggle end
    toggle.Idx = idx
    return toggle
end

function Container:AddToggle(idx, info)
    local style = (Library.ForceCheckbox or (info and info.Checkbox == true)) and "Checkbox" or "Switch"
    return toggleCommon(self, idx, info, style)
end

function Container:AddCheckbox(idx, info)
    return toggleCommon(self, idx, info, "Checkbox")
end
