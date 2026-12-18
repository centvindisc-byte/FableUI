-------------------------------------------------------------------------------------------------------
-- Toggle and Checkbox
-------------------------------------------------------------------------------------------------------
local SWITCH_W, SWITCH_H, KNOB = 34, 20, 14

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
    local control, knob, check
    local label

    if checkbox then
        control = Create("Frame", {
            Name = "Box",
            AnchorPoint = Vector2.new(0, 0.5),
            Position = UDim2.new(0, 0, 0.5, 0),
            Size = UDim2.fromOffset(18, 18),
            BorderSizePixel = 0,
            Parent = row,
        })
        Corner(control, 5)
        check = U.Check(control)
        label = Text({
            Position = UDim2.fromOffset(28, 0),
            Size = UDim2.new(1, -28, 1, 0),
            Text = toggle.Text,
            TextTruncate = Enum.TextTruncate.AtEnd,
            Parent = row,
        })
        toggle._labelInset = 28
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
        Corner(control, SWITCH_H / 2)
        knob = Create("Frame", {
            Name = "Knob",
            AnchorPoint = Vector2.new(0, 0.5),
            Position = UDim2.new(0, 3, 0.5, 0),
            Size = UDim2.fromOffset(KNOB, KNOB),
            BorderSizePixel = 0,
            Parent = control,
        })
        Corner(knob, KNOB / 2)
        label = Text({
            Size = UDim2.new(1, -(SWITCH_W + 10), 1, 0),
            Text = toggle.Text,
            TextTruncate = Enum.TextTruncate.AtEnd,
            Parent = row,
        })
        Fable.Accessories(toggle, row, label, SWITCH_W + 10)
    end
    local stroke = Stroke(control, "BorderStrong")
    toggle.Label, toggle.Control = label, control

    local hovered = false
    local function paint(animate)
        local on = toggle.Value
        local info = animate and U.Ease.Base or TweenInfo.new(0)
        local labelToken = toggle.Disabled and "TextFaint" or (toggle.Risky and "Danger" or "Text")
        Theme.Bind(label, { TextColor3 = labelToken })
        if on then
            Theme.Unbind(control, "BackgroundColor3")
            Tween(control, { BackgroundColor3 = Theme.Get(toggle.Risky and "Danger" or "Accent") }, info)
            Theme.Bind(stroke, { Color = toggle.Risky and "Danger" or "Accent" })
        else
            Theme.Unbind(control, "BackgroundColor3")
            Tween(control, { BackgroundColor3 = Theme.Get(hovered and not toggle.Disabled and "Hover" or "Elevated") }, info)
            Theme.Bind(stroke, { Color = "BorderStrong" })
        end
        control.BackgroundTransparency = toggle.Disabled and 0.4 or 0
        if knob then
            Theme.Unbind(knob, "BackgroundColor3")
            local x = on and (SWITCH_W - KNOB - 3) or 3
            Tween(knob, {
                Position = UDim2.new(0, x, 0.5, 0),
                BackgroundColor3 = Theme.Get(on and "Knob" or "KnobOff"),
            }, animate and U.Ease.Spring or info)
        end
        if check then
            check.Visible = on
            if on and animate then
                local scale = check:FindFirstChildOfClass("UIScale") or Create("UIScale", { Parent = check })
                scale.Scale = 0.6
                Tween(scale, { Scale = 1 }, "Spring")
            end
        end
    end
    toggle._paint = paint
    Theme.OnRefresh(function() paint(false) end)

    hit.MouseEnter:Connect(function() hovered = true paint(true) end)
    hit.MouseLeave:Connect(function() hovered = false paint(true) end)
    hit.MouseButton1Click:Connect(function()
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
