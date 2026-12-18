-------------------------------------------------------------------------------------------------------
-- Input (text box)
-------------------------------------------------------------------------------------------------------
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
        if text == "" and not input.AllowEmpty then
            text = input.EmptyReset ~= nil and tostring(input.EmptyReset) or input.Value
        end
        box.Text = text
        if text == input.Value then return end
        input.Value = text
        Fable.Fire(input, text)
    end

    local editing = false
    box:GetPropertyChangedSignal("Text"):Connect(function()
        local cleaned = clean(box.Text)
        if cleaned ~= box.Text then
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
        Theme.Bind(stroke, { Color = "Accent" })
    end)
    box.FocusLost:Connect(function(enterPressed)
        editing = false
        Theme.Bind(stroke, { Color = "Border" })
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
        Theme.Bind(box, { TextColor3 = self.Disabled and "TextFaint" or "Text" })
        if label then Theme.Bind(label, { TextColor3 = self.Disabled and "TextFaint" or "Text" }) end
        if self.Disabled and box:IsFocused() then box:ReleaseFocus() end
    end

    if input.Disabled then input:SetDisabled(true) end
    if idx then Library.Options[idx] = input end
    input.Idx = idx
    return input
end
