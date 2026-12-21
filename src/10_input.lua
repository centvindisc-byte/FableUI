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

    -- Same geometry as the dropdown and the slider: an 18 px caption, 6 px gap, a 28 px field with
    -- radius 9; without a caption the field sits centred in a standard 30 px row.
    local G = Fable.Metrics
    local hasLabel = input.Text ~= nil and input.Text ~= ""
    local row = Fable.NewRow(self, hasLabel and (G.Caption + G.CaptionGap + G.Field) or G.Row, input)
    local label
    if hasLabel then
        label = Text({
            Size = UDim2.new(1, 0, 0, G.Caption),
            Text = input.Text,
            TextTruncate = Enum.TextTruncate.AtEnd,
            RichText = false,
            Parent = row,
        })
    end
    local anchorY = hasLabel and 1 or 0.5
    local function fieldAt(x, grow)
        grow = grow or 0
        return UDim2.new(0, x - grow, anchorY, hasLabel and grow or 0)
    end
    local field = Create("Frame", {
        Name = "Field",
        AnchorPoint = Vector2.new(0, anchorY),
        Position = fieldAt(0),
        Size = UDim2.new(1, 0, 0, G.Field),
        BorderSizePixel = 0,
        ClipsDescendants = true,
        Parent = row,
    })
    Theme.Bind(field, { BackgroundColor3 = "Elevated" })
    Corner(field, G.FieldRadius)
    local stroke = Stroke(field, "Border")
    -- Focus halo: a soft 2 px accent ring just outside the field (a sibling, since the field clips),
    -- its radius 2 px larger so the two curves stay concentric.
    local halo = Create("Frame", {
        Name = "FocusRing",
        AnchorPoint = Vector2.new(0, anchorY),
        Position = fieldAt(0, 2),
        Size = UDim2.new(1, 4, 0, G.Field + 4),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        Parent = row,
    })
    Corner(halo, G.FieldRadius + 2)
    local haloStroke = Stroke(halo, "Accent", 2, 1)
    -- Typed text is plain text (RichText off, so "<b>" stays "<b>") and clips at the box's own edge,
    -- keeping the same 12 px inset on the right; at rest long text ends in "…".
    local box = Text({
        Class = "TextBox",
        Position = UDim2.fromOffset(G.FieldInset, 0),
        Size = UDim2.new(1, -2 * G.FieldInset, 1, 0),
        Text = input.Value,
        PlaceholderText = input.Placeholder,
        ClearTextOnFocus = info.ClearTextOnFocus == true,
        TextSize = 13,
        RichText = false,
        ClipsDescendants = true,
        TextTruncate = Enum.TextTruncate.AtEnd,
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
        -- Disabled fields dim like a disabled toggle's track.
        Tween(field, { BackgroundTransparency = input.Disabled and 0.45 or 0 }, IN.IN_FADE)
        Tween(stroke, { Transparency = input.Disabled and 0.5 or 0 }, IN.IN_FADE)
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
            Tween(field, { Position = fieldAt(steps[i]) }, IN.IN_SHAKE)
            Tween(halo, { Position = fieldAt(steps[i], 2) }, IN.IN_SHAKE)
            if i < #steps then task.delay(0.04, function() stepAt(i + 1) end) end
        end
        stepAt(1)
    end

    -- Reset (EmptyReset or the previous value): the restored text fades in and drops 4 px into place.
    local function playReset()
        box.TextTransparency = 1
        box.Position = UDim2.fromOffset(G.FieldInset, -4)
        Tween(box, { TextTransparency = 0, Position = UDim2.fromOffset(G.FieldInset, 0) }, IN.IN_STATE)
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
            -- Count characters, not bytes, so a letter like "é" or an emoji is never cut in half.
            local count, cut = 0, #text
            for index = 1, #text do
                local byte = string.byte(text, index)
                if byte < 0x80 or byte >= 0xC0 then
                    count = count + 1
                    if count > input.MaxLength then cut = index - 1 break end
                end
            end
            text = string.sub(text, 1, cut)
        end
        return text
    end

    -- The default goes through the same cleaner as typed text (Numeric, MaxLength).
    input.Value = clean(input.Value)
    box.Text = input.Value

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
            -- Keep the caret where it was, less the characters taken out (writing Text moves it).
            local caret, removed = box.CursorPosition, #box.Text - #cleaned
            box.Text = cleaned
            if caret and caret > 0 then box.CursorPosition = math.max(1, math.min(#cleaned + 1, caret - removed)) end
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
        -- While typing the caret needs the whole line, so the "…" comes off.
        box.TextTruncate = Enum.TextTruncate.None
        paintField()
    end)
    box.FocusLost:Connect(function(enterPressed)
        editing = false
        focused = false
        box.TextTruncate = Enum.TextTruncate.AtEnd
        paintField()
        -- A Finished input commits when typing ends, by Enter or by clicking away, so text typed and
        -- then followed by a button press (e.g. naming a config, then Create) is never lost.
        commit(box.Text)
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
