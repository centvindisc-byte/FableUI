-------------------------------------------------------------------------------------------------------
-- Input (text box)
-------------------------------------------------------------------------------------------------------
local IN = {
    IN_FADE = TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
    IN_STATE = TweenInfo.new(0.18, Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
    IN_SHAKE = TweenInfo.new(0.04, Enum.EasingStyle.Sine, Enum.EasingDirection.Out),
}

function Container:AddInput(idx, info)
    info = info or {}
    local input = Fable.Element("Input", {
        Text = info.Text and tostring(info.Text) or nil,
        Value = tostring(info.Default or ""),
        Numeric = info.Numeric == true,
        Finished = info.Finished == true,
        AllowEmpty = info.AllowEmpty ~= false,
        EmptyReset = info.EmptyReset,
        MaxLength = tonumber(info.MaxLength),
        Placeholder = info.Placeholder or "",
        Disabled = info.Disabled == true,
        Tooltip = info.Tooltip,
        DisabledTooltip = info.DisabledTooltip,
        Callback = info.Callback,
        Visible = info.Visible,
    })

    local hasLabel = input.Text ~= nil and input.Text ~= ""
    local row = Fable.NewRow(self, hasLabel and 56 or 32, input)
    local label
    if hasLabel then
        label = Text({ Size = UDim2.new(1, 0, 0, 20), Text = input.Text, TextTruncate = Enum.TextTruncate.AtEnd, Parent = row })
    end
    local field = Create("Frame", {
        Name = "Field",
        AnchorPoint = Vector2.new(0, 1),
        Position = UDim2.fromScale(0, 1),
        Size = UDim2.new(1, 0, 0, 32),
        BorderSizePixel = 0,
        ClipsDescendants = true,
        Parent = row,
    })
    Theme.Bind(field, { BackgroundColor3 = "Elevated" })
    Corner(field, 7)
    local stroke = Stroke(field, "Border")
    -- Focus halo: a soft 2 px accent ring just outside the field (a sibling, since the field clips).
    local halo = Create("Frame", {
        Name = "FocusRing",
        AnchorPoint = Vector2.new(0, 1),
        Position = UDim2.new(0, -2, 1, 2),
        Size = UDim2.new(1, 4, 0, 36),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        Parent = row,
    })
    Corner(halo, 9)
    local haloStroke = Stroke(halo, "Accent", 2, 1)
    local box = Text({
        Class = "TextBox",
        Position = UDim2.fromOffset(11, 0),
        Size = UDim2.new(1, -22, 1, 0),
        Text = input.Value,
        PlaceholderText = input.Placeholder,
        ClearTextOnFocus = info.ClearTextOnFocus == true,
        TextSize = 13,
        TextTruncate = Enum.TextTruncate.None,
        Parent = field,
    })
    Theme.Bind(box, { PlaceholderColor3 = "TextFaint" })
    input.Label, input.Box, input.Field = label, box, field

    local focused, hovered = false, false
    local function paintField()
        local hot = hovered and not input.Disabled
        Fable.BindTween(field, { BackgroundColor3 = (hot and not focused) and "Hover" or "Elevated" }, IN.IN_FADE)
        Fable.BindTween(stroke, { Color = focused and "Accent" or (hot and "BorderStrong" or "Border") }, IN.IN_STATE)
        Tween(haloStroke, { Transparency = focused and 0.78 or 1 }, IN.IN_STATE)
        -- The placeholder dims while the box has focus, so the caret reads first.
        Fable.BindTween(box, { PlaceholderColor3 = focused and "BorderStrong" or "TextFaint" }, IN.IN_STATE)
    end
    field.MouseEnter:Connect(function() hovered = true paintField() end)
    field.MouseLeave:Connect(function() hovered = false paintField() end)

    -- A quick 3 px side-to-side shake when a numeric box rejects a character.
    local shakeTicket = 0
    local function shake()
        shakeTicket = shakeTicket + 1
        local ticket = shakeTicket
        local steps = { 3, -3, 2, -1, 0 }
        local function stepAt(i)
            if ticket ~= shakeTicket or Library.Unloaded then return end
            Tween(field, { Position = UDim2.new(0, steps[i], 1, 0) }, IN.IN_SHAKE)
            if i < #steps then task.delay(0.04, function() stepAt(i + 1) end) end
        end
        stepAt(1)
    end

    -- Reset (EmptyReset or the previous value): the restored text fades in and drops 4 px into place.
    local function playReset()
        box.TextTransparency = 1
        box.Position = UDim2.fromOffset(11, -4)
        Tween(box, { TextTransparency = 0, Position = UDim2.fromOffset(11, 0) }, IN.IN_STATE)
    end

    local function clean(text)
        if input.Numeric then
            -- Keep one leading minus and one decimal point.
            local sign = string.sub(text, 1, 1) == "-" and "-" or ""
            local digits = text:gsub("[^%d%.]", "")
            local first = string.find(digits, ".", 1, true)
            if first then
                digits = string.sub(digits, 1, first) .. string.gsub(string.sub(digits, first + 1), "%.", "")
            end
            text = sign .. digits
        end
        if input.MaxLength and #text > input.MaxLength then
            text = string.sub(text, 1, input.MaxLength)
        end
        return text
    end

    local function commit(text)
        text = clean(text)
        local reset = false
        if text == "" and not input.AllowEmpty then
            text = input.EmptyReset ~= nil and tostring(input.EmptyReset) or input.Value
            reset = text ~= ""
        end
        box.Text = text
        if reset then playReset() end
        if text == input.Value then return end
        input.Value = text
        Fable.Fire(input, text)
    end

    local editing = false
    box:GetPropertyChangedSignal("Text"):Connect(function()
        local cleaned = clean(box.Text)
        if cleaned ~= box.Text then
            if editing and input.Numeric then shake() end
            box.Text = cleaned
            return
        end
        if editing and not input.Finished then
            -- An emptied box resets on FocusLost, not mid-edit, so the user can retype.
            if box.Text == "" and not input.AllowEmpty then return end
            commit(box.Text)
        end
    end)
    box.Focused:Connect(function()
        if input.Disabled then box:ReleaseFocus() return end
        editing = true
        focused = true
        paintField()
    end)
    box.FocusLost:Connect(function(enterPressed)
        editing = false
        focused = false
        paintField()
        if input.Finished then
            if enterPressed then commit(box.Text) else box.Text = input.Value end
        else
            commit(box.Text)
        end
    end)
    Fable.AttachTooltip(input, field)

    function input:SetValue(value)
        value = clean(tostring(value or ""))
        box.Text = value
        if value == self.Value then return end
        self.Value = value
        Fable.Fire(self, value)
    end

    function input:SetText(value)
        self.Text = tostring(value)
        if label then label.Text = self.Text end
    end

    function input:SetPlaceholder(value)
        self.Placeholder = tostring(value)
        box.PlaceholderText = self.Placeholder
    end

    function input:SetDisabled(disabled)
        self.Disabled = disabled == true
        box.TextEditable = not self.Disabled
        Fable.BindTween(box, { TextColor3 = self.Disabled and "TextFaint" or "Text" }, IN.IN_STATE)
        if label then Fable.BindTween(label, { TextColor3 = self.Disabled and "TextFaint" or "Text" }, IN.IN_STATE) end
        paintField()
        if self.Disabled and box:IsFocused() then box:ReleaseFocus() end
    end

    if input.Disabled then input:SetDisabled(true) end
    if idx then Library.Options[idx] = input end
    input.Idx = idx
    return input
end
