-------------------------------------------------------------------------------------------------------
-- Accessories, labels, dividers and buttons
-------------------------------------------------------------------------------------------------------

-- A right-aligned strip at the end of a row that holds key pickers and colour pickers. The row's label
-- is narrowed as accessories are added so the two never overlap.
function Fable.Accessories(element, row, label, reserve)
    reserve = reserve or 0
    local strip = Box({
        Name = "Accessories",
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, -reserve, 0.5, 0),
        Size = UDim2.new(0, 0, 0, 22),
        AutomaticSize = Enum.AutomaticSize.X,
        Parent = row,
    })
    local layout = List(strip, 6, Enum.FillDirection.Horizontal, Enum.HorizontalAlignment.Right)
    layout.VerticalAlignment = Enum.VerticalAlignment.Center
    element._strip = strip
    element._accessoryCount = 0

    local function fit()
        if not label then return end
        local width = strip.AbsoluteSize.X / Library.DPIScale
        if width <= 0 then width = element._accessoryCount * 44 end
        local gap = (element._accessoryCount > 0) and 8 or 0
        label.Size = UDim2.new(1, -(reserve + width + gap + (element._labelInset or 0)), label.Size.Y.Scale, label.Size.Y.Offset)
    end
    strip:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
    element._fitLabel = fit

    function element:AddKeyPicker(idx, info)
        self._accessoryCount = self._accessoryCount + 1
        local picker = Fable.KeyPicker(self, strip, idx, info)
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
    local row = Fable.NewRow(self, wrap and 0 or 26, label)
    if wrap then
        row.AutomaticSize = Enum.AutomaticSize.Y
        Padding(row, 2, 0, 4, 0)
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
    if not wrap then Fable.Accessories(label, row, text) end

    function label:SetText(value)
        self.Text = tostring(value)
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
        for _, side in ipairs({ 0, 1 }) do
            local line = Create("Frame", {
                AnchorPoint = Vector2.new(side, 0.5),
                Position = UDim2.fromScale(side, 0.5),
                Size = UDim2.new(0.5, -40, 0, 1),
                BorderSizePixel = 0,
                Parent = row,
            })
            Theme.Bind(line, { BackgroundColor3 = "Border" })
        end
        label:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
            local half = label.AbsoluteSize.X / Library.DPIScale / 2
            for _, child in ipairs(row:GetChildren()) do
                if child:IsA("Frame") then child.Size = UDim2.new(0.5, -half, 0, 1) end
            end
        end)
    else
        local line = Create("Frame", {
            AnchorPoint = Vector2.new(0, 0.5),
            Position = UDim2.fromScale(0, 0.5),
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

local function buildButton(row, info, element)
    local primary = info.Variant == "Primary"
    local frame = Create("Frame", {
        Name = "Button",
        Size = UDim2.fromScale(1, 1),
        BorderSizePixel = 0,
        Parent = row,
    })
    Corner(frame, 7)
    local stroke = Stroke(frame, primary and "Accent" or "Border")
    local label = Text({
        Size = UDim2.new(1, -16, 1, 0),
        Position = UDim2.fromOffset(8, 0),
        Text = element.Text,
        TextSize = 13,
        Weight = "Medium",
        Color = primary and "OnAccent" or (element.Risky and "Danger" or "Text"),
        TextXAlignment = Enum.TextXAlignment.Center,
        TextTruncate = Enum.TextTruncate.AtEnd,
        Parent = frame,
    })
    local hit = Hitbox(frame, 2)
    local fill = U.HoverFill(frame, hit, primary and { "Accent", "AccentHover", "Accent" } or { "Elevated", "Hover", "Pressed" },
        function() return not element.Disabled end)

    element.Frame, element.Label, element.Hit = frame, label, hit
    element._stroke = stroke

    local armed = false
    local function restText()
        label.Text = element.Text
        Theme.Bind(label, { TextColor3 = element.Disabled and "TextFaint" or (primary and "OnAccent" or (element.Risky and "Danger" or "Text")) })
    end
    element._restText = restText

    hit.MouseButton1Click:Connect(function()
        if element.Disabled or Library.Unloaded then return end
        if element.DoubleClick and not armed then
            armed = true
            label.Text = "Click again to confirm"
            Theme.Bind(label, { TextColor3 = "Danger" })
            task.delay(1.6, function()
                if armed then armed = false restText() end
            end)
            return
        end
        armed = false
        restText()
        -- A quick press-in so every click is felt, then the callback.
        frame.Size = UDim2.new(1, -2, 1, -2)
        frame.Position = UDim2.fromOffset(1, 1)
        Tween(frame, { Size = UDim2.fromScale(1, 1), Position = UDim2.new() }, "Fast")
        Library:SafeCallback(element.Func)
        Library:SafeCallback(element.Callback)
    end)
    Fable.AttachTooltip(element, hit)

    function element:SetText(value)
        self.Text = tostring(value)
        label.Text = self.Text
    end

    function element:SetDisabled(disabled)
        self.Disabled = disabled == true
        fill.Paint()
        restText()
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
        local count = #shown
        local gap = 6 * (count - 1) / count
        for _, frame in ipairs(shown) do
            frame.Size = UDim2.new(1 / count, -gap, 1, 0)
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
