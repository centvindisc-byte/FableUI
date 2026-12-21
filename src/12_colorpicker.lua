-------------------------------------------------------------------------------------------------------
-- Colour picker: a swatch on the row, a popover with saturation/value field, hue and alpha bars, hex
-------------------------------------------------------------------------------------------------------
-- Popover layout (whole pixels, 12 px padding): an 18 px title, 8 px gap, the 150 px field, 12 px gap,
-- 12 px hue bar (and an alpha bar 8 px under it), 12 px gap, then a 28 px footer (preview + hex field).
local CP = { PICKER_W = 236, FIELD_H = 150, BAR_H = 12, KNOB = 16, FOOT_H = 28, PAD = 12 }

-- Transparency and HSV channels arrive from scripts and hand-edited configs: keep them in 0..1.
function CP.unit(value, fallback)
    value = tonumber(value)
    if value == nil or value ~= value then return fallback end
    return U.Clamp(value, 0, 1)
end
CP.CP_EASE = {
    Move = TweenInfo.new(0.18, Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
    Fade = TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
    Press = TweenInfo.new(0.08, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
}

function CP.hueSequence()
    local points = {}
    for index = 0, 6 do
        local alpha = index / 6
        table.insert(points, ColorSequenceKeypoint.new(alpha, Color3.fromHSV(alpha == 1 and 0.999 or alpha, 1, 1)))
    end
    return ColorSequence.new(points)
end

function CP.toHex(color)
    return string.format("#%02X%02X%02X",
        math.floor(color.R * 255 + 0.5), math.floor(color.G * 255 + 0.5), math.floor(color.B * 255 + 0.5))
end

function Fable.ColorPicker(parent, strip, idx, info)
    info = info or {}
    local default = typeof(info.Default) == "Color3" and info.Default or Color3.new(1, 1, 1)
    local picker = {
        Type = "ColorPicker",
        Title = tostring(info.Title or info.Text or parent.Text or "Colour"),
        Value = default,
        Transparency = CP.unit(info.Transparency, 0),
        HasAlpha = info.Transparency ~= nil,
        Callback = info.Callback,
        Parent = parent,
        Idx = idx,
    }
    picker.Hue, picker.Sat, picker.Vib = default:ToHSV()
    if parent.Addons then table.insert(parent.Addons, picker) end

    -- Swatch -------------------------------------------------------------------------------------
    -- Same 24 px height and radius 8 as the keycaps and the switch beside it.
    local swatch = Create("Frame", {
        Name = "ColorPicker",
        Size = UDim2.fromOffset(Fable.Metrics.Accessory, Fable.Metrics.Accessory),
        BorderSizePixel = 0,
        LayoutOrder = 2,
        BackgroundColor3 = default,
        Parent = strip,
    })
    Corner(swatch, Fable.Metrics.AccessoryRadius)
    -- Hover lifts the swatch a touch (scale 1.06), pressing dips it; the hairline eases to the accent.
    local swatchScale = Create("UIScale", { Parent = swatch })
    local swatchStroke = Stroke(swatch, "BorderStrong")
    local swatchHit = Hitbox(swatch, 3)
    local swatchHot, swatchDown = false, false
    local panel
    local function paintSwatch()
        local scale = swatchDown and 0.94 or (swatchHot and 1.06 or 1)
        Tween(swatchScale, { Scale = scale }, swatchDown and CP.CP_EASE.Press or CP.CP_EASE.Fade)
        local openNow = Fable.Popup.IsOpen(panel)
        Fable.BindTween(swatchStroke, { Color = (openNow or swatchHot) and "Accent" or "BorderStrong" }, CP.CP_EASE.Fade)
    end
    swatchHit.MouseEnter:Connect(function() swatchHot = true paintSwatch() end)
    swatchHit.MouseLeave:Connect(function() swatchHot = false swatchDown = false paintSwatch() end)
    swatchHit.MouseButton1Down:Connect(function() swatchDown = true paintSwatch() end)
    swatchHit.MouseButton1Up:Connect(function() swatchDown = false paintSwatch() end)

    -- Popover ------------------------------------------------------------------------------------
    local hueY = 18 + 8 + CP.FIELD_H + 12
    local footerY = hueY + CP.BAR_H + (picker.HasAlpha and (8 + CP.BAR_H) or 0) + 12
    local height = CP.PAD + footerY + CP.FOOT_H + CP.PAD
    panel = Fable.Panel({ Name = "ColorPicker", Size = UDim2.fromOffset(CP.PICKER_W, height) })
    Theme.Bind(panel, { BackgroundColor3 = "Elevated" })
    Fable.TrackShadow(panel, Fable.OverlayLayer, 18, 99)
    Padding(panel, CP.PAD, CP.PAD, CP.PAD, CP.PAD)

    Text({
        Size = UDim2.new(1, 0, 0, 18),
        Text = picker.Title,
        TextSize = 13,
        Weight = "SemiBold",
        TextTruncate = Enum.TextTruncate.AtEnd,
        RichText = false,
        ZIndex = 101,
        Parent = panel,
    })

    local field = Create("Frame", {
        Position = UDim2.fromOffset(0, 26),
        Size = UDim2.new(1, 0, 0, CP.FIELD_H),
        BorderSizePixel = 0,
        ZIndex = 101,
        Parent = panel,
    })
    Corner(field, 6)
    local whiteLayer = Create("Frame", {
        Size = UDim2.fromScale(1, 1),
        BackgroundColor3 = Color3.new(1, 1, 1),
        BorderSizePixel = 0,
        ZIndex = 102,
        Parent = field,
    })
    Corner(whiteLayer, 6)
    Create("UIGradient", {
        Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(1, 1) }),
        Parent = whiteLayer,
    })
    local blackLayer = Create("Frame", {
        Size = UDim2.fromScale(1, 1),
        BackgroundColor3 = Color3.new(0, 0, 0),
        BorderSizePixel = 0,
        ZIndex = 103,
        Parent = field,
    })
    Corner(blackLayer, 6)
    Create("UIGradient", {
        Rotation = 90,
        Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(1, 0) }),
        Parent = blackLayer,
    })
    -- A white ring with a faint dark outline, so it reads on white and on black alike.
    local fieldCursor = Create("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Size = UDim2.fromOffset(14, 14),
        BackgroundTransparency = 1,
        ZIndex = 105,
        Parent = field,
    })
    Corner(fieldCursor, 7)
    Create("UIStroke", { Color = Color3.new(1, 1, 1), Thickness = 2, Parent = fieldCursor })
    local cursorRim = Create("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5),
        Size = UDim2.fromOffset(18, 18),
        BackgroundTransparency = 1,
        ZIndex = 104,
        Parent = fieldCursor,
    })
    Corner(cursorRim, 9)
    Create("UIStroke", { Color = Color3.new(0, 0, 0), Thickness = 1, Transparency = 0.7, Parent = cursorRim })
    local fieldHit = Hitbox(field, 106)

    -- A bar is a full pill (radius = half its height); its knob is a white disc 2 px taller each side,
    -- filled with the colour under it and ringed in white.
    local function bar(y, name)
        local frame = Create("Frame", {
            Name = name,
            Position = UDim2.fromOffset(0, y),
            Size = UDim2.new(1, 0, 0, CP.BAR_H),
            BackgroundColor3 = Color3.new(1, 1, 1),
            BorderSizePixel = 0,
            ZIndex = 101,
            Parent = panel,
        })
        Corner(frame, CP.BAR_H / 2)
        local cursor = Create("Frame", {
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.fromScale(0, 0.5),
            Size = UDim2.fromOffset(CP.KNOB, CP.KNOB),
            BackgroundColor3 = Color3.new(1, 1, 1),
            BorderSizePixel = 0,
            ZIndex = 103,
            Parent = frame,
        })
        Corner(cursor, CP.KNOB / 2)
        Create("UIStroke", { Color = Color3.new(1, 1, 1), Thickness = 2, Parent = cursor })
        local rim = Create("Frame", {
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.fromScale(0.5, 0.5),
            Size = UDim2.fromOffset(CP.KNOB + 4, CP.KNOB + 4),
            BackgroundTransparency = 1,
            ZIndex = 102,
            Parent = cursor,
        })
        Corner(rim, CP.KNOB / 2 + 2)
        Create("UIStroke", { Color = Color3.new(0, 0, 0), Thickness = 1, Transparency = 0.7, Parent = rim })
        return frame, cursor, Hitbox(frame, 104)
    end

    local hueBar, hueCursor, hueHit = bar(hueY, "Hue")
    Create("UIGradient", { Color = CP.hueSequence(), Parent = hueBar })

    local alphaBar, alphaCursor, alphaHit
    if picker.HasAlpha then
        alphaBar, alphaCursor, alphaHit = bar(hueY + CP.BAR_H + 8, "Alpha")
        Create("UIGradient", {
            Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(1, 1) }),
            Parent = alphaBar,
        })
    end

    local preview = Create("Frame", {
        Position = UDim2.fromOffset(0, footerY),
        Size = UDim2.fromOffset(CP.FOOT_H, CP.FOOT_H),
        BorderSizePixel = 0,
        ZIndex = 101,
        Parent = panel,
    })
    Corner(preview, 6)
    Stroke(preview, "BorderStrong")
    local hexFrame = Create("Frame", {
        Position = UDim2.fromOffset(CP.FOOT_H + 8, footerY),
        Size = UDim2.new(1, -(CP.FOOT_H + 8), 0, CP.FOOT_H),
        BorderSizePixel = 0,
        ZIndex = 101,
        Parent = panel,
    })
    Theme.Bind(hexFrame, { BackgroundColor3 = "Surface" })
    Corner(hexFrame, 6)
    local hexStroke = Stroke(hexFrame, "Border")
    local hexBox = Text({
        Class = "TextBox",
        Position = UDim2.fromOffset(10, 0),
        Size = UDim2.new(1, -20, 1, 0),
        Text = "",
        TextSize = 13,
        Weight = "Mono",
        ClearTextOnFocus = false,
        RichText = false,
        ZIndex = 102,
        Parent = hexFrame,
    })
    hexBox.FontFace = Fable.Fonts.Mono

    -- animate: cursors glide and colours cross-fade (hex entry, SetValue). While dragging everything
    -- follows the pointer directly.
    local function paint(animate)
        local color = Color3.fromHSV(picker.Hue, picker.Sat, picker.Vib)
        local pure = Color3.fromHSV(picker.Hue, 1, 1)
        picker.Value = color
        local function set(instance, goals)
            if animate then
                Tween(instance, goals, CP.CP_EASE.Move)
            else
                for key, value in pairs(goals) do instance[key] = value end
            end
        end
        set(swatch, { BackgroundColor3 = color, BackgroundTransparency = picker.Transparency })
        set(field, { BackgroundColor3 = pure })
        set(fieldCursor, { Position = UDim2.fromScale(picker.Sat, 1 - picker.Vib) })
        set(hueCursor, { Position = UDim2.fromScale(picker.Hue, 0.5), BackgroundColor3 = pure })
        set(preview, { BackgroundColor3 = color, BackgroundTransparency = picker.Transparency })
        if alphaBar then
            set(alphaBar, { BackgroundColor3 = color })
            set(alphaCursor, { Position = UDim2.fromScale(picker.Transparency, 0.5) })
        end
        if not hexBox:IsFocused() then
            local text = CP.toHex(color)
            if picker.HasAlpha then text = text .. "  " .. math.floor((1 - picker.Transparency) * 100 + 0.5) .. "%" end
            hexBox.Text = text
        end
    end

    local dragging, dragInput = nil, nil
    local function changed()
        paint(dragging == nil)
        Fable.Fire(picker, picker.Value, picker.Transparency)
    end

    -- Dragging on the field and bars.
    local function update(point)
        if dragging == "field" then
            local pos, size = field.AbsolutePosition, field.AbsoluteSize
            picker.Sat = U.Clamp((point.X - pos.X) / size.X, 0, 1)
            picker.Vib = 1 - U.Clamp((point.Y - pos.Y) / size.Y, 0, 1)
        elseif dragging == "hue" then
            local pos, size = hueBar.AbsolutePosition, hueBar.AbsoluteSize
            picker.Hue = U.Clamp((point.X - pos.X) / size.X, 0, 0.999)
        elseif dragging == "alpha" then
            local pos, size = alphaBar.AbsolutePosition, alphaBar.AbsoluteSize
            picker.Transparency = U.Round(U.Clamp((point.X - pos.X) / size.X, 0, 1), 2)
        else
            return
        end
        changed()
    end
    local function begin(kind)
        return function(input)
            if not U.IsPointer(input) then return end
            dragging, dragInput = kind, input
            picker.Dragging = true
            -- Screen point with the top bar counted, like AbsolutePosition (the GUI ignores the inset).
            update(Fable.PointerPoint(input))
        end
    end
    fieldHit.InputBegan:Connect(begin("field"))
    hueHit.InputBegan:Connect(begin("hue"))
    if alphaHit then alphaHit.InputBegan:Connect(begin("alpha")) end
    U.Connect(UserInputService.InputChanged, function(input)
        if dragging and U.IsMove(input) and U.SameTouch(dragInput, input) then update(Fable.PointerPoint(input)) end
    end)
    U.Connect(UserInputService.InputEnded, function(input)
        if U.IsPointer(input) and U.SameTouch(dragInput, input) then
            dragging, dragInput = nil, nil
            picker.Dragging = false
        end
    end)

    hexBox.Focused:Connect(function() Fable.BindTween(hexStroke, { Color = "Accent" }, CP.CP_EASE.Fade) end)
    hexBox.FocusLost:Connect(function()
        Fable.BindTween(hexStroke, { Color = "Border" }, CP.CP_EASE.Fade)
        local text = hexBox.Text
        -- "#RRGGBB", "RGB" shorthand, and with an alpha bar an opacity such as "#FF0000 80%".
        local code = string.match(text, "#?(%x%x%x%x%x%x)")
        if not code then
            local short = string.match(text, "^%s*#?(%x%x%x)%s*$") or string.match(text, "^%s*#?(%x%x%x)%s")
            if short then code = short:gsub("(%x)", "%1%1") end
        end
        local opacity = picker.HasAlpha and tonumber(string.match(text, "(%d+%.?%d*)%s*%%")) or nil
        local moved = false
        if code then
            local ok, color = pcall(Color3.fromHex, code)
            if ok and color then
                picker.Hue, picker.Sat, picker.Vib = color:ToHSV()
                moved = true
            end
        end
        if opacity then
            picker.Transparency = U.Round(1 - U.Clamp(opacity, 0, 100) / 100, 2)
            moved = true
        end
        if moved then changed() return end
        paint()
    end)

    local function open()
        if Fable.Popup.IsOpen(panel) then Fable.Popup.Close() return end
        Fable.Popup.Place(panel, swatch, CP.PICKER_W)
        Fable.Popup.Open(panel, swatch, paintSwatch)
        paintSwatch()
    end
    swatchHit.MouseButton1Click:Connect(open)
    Fable.FollowAnchor(panel, swatch, function() Fable.Popup.Place(panel, swatch, CP.PICKER_W) end)
    Tooltip.Attach(swatchHit, function() return CP.toHex(picker.Value) end)

    -- API ----------------------------------------------------------------------------------------
    -- SetValue takes an HSV table { h, s, v } (Linoria/Obsidian) or a Color3, plus an optional transparency.
    function picker:SetValue(value, transparency)
        if typeof(value) == "Color3" then
            self.Hue, self.Sat, self.Vib = value:ToHSV()
        elseif typeof(value) == "table" then
            self.Hue, self.Sat, self.Vib = CP.unit(value[1], self.Hue), CP.unit(value[2], self.Sat), CP.unit(value[3], self.Vib)
        end
        self.Transparency = CP.unit(transparency, self.Transparency)
        changed()
    end

    function picker:SetValueRGB(color, transparency)
        self:SetValue(color, transparency)
    end

    -- Stores the handler; it runs on the next change (Obsidian behaviour), not straight away.
    function picker:OnChanged(fn)
        self.Changed = fn
    end

    function picker:Open()
        if not Fable.Popup.IsOpen(panel) then open() end
    end

    -- Moves the picker to a colour without firing its callbacks (used to follow the theme's accent).
    function picker:_sync(color)
        if typeof(color) ~= "Color3" then return end
        self.Hue, self.Sat, self.Vib = color:ToHSV()
        paint()
    end

    function picker:SetVisible(visible)
        self.Visible = visible ~= false
        swatch.Visible = self.Visible
    end

    paint()
    if idx then Library.Options[idx] = picker end
    return picker
end

-------------------------------------------------------------------------------------------------------
-- Palette: a labelled row whose colour picker edits the accent itself (FishyUI's AddPalette)
-------------------------------------------------------------------------------------------------------
function Container:AddPalette(idx, info)
    if typeof(idx) == "table" then idx, info = idx.Idx, idx end
    info = info or {}
    local palette = Fable.Element("Palette", {
        Text = tostring(info.Text or "Accent"),
        Tooltip = info.Tooltip,
        Callback = info.Callback,
        Value = Theme.Tokens.Accent,
        Visible = info.Visible,
        Idx = idx,
    })
    local row = Fable.NewRow(self, Fable.Metrics.Row, palette)
    local label = Text({
        Size = UDim2.new(1, -(Fable.Metrics.Accessory + 8), 1, 0),
        Text = palette.Text,
        TextTruncate = Enum.TextTruncate.AtEnd,
        Parent = row,
    })
    palette.TextLabel = label
    local strip = Box({
        Name = "Accessories",
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, 0, 0.5, 0),
        Size = UDim2.new(0, 0, 0, 22),
        AutomaticSize = Enum.AutomaticSize.X,
        Parent = row,
    })
    local layout = List(strip, 6, Enum.FillDirection.Horizontal, Enum.HorizontalAlignment.Right)
    layout.VerticalAlignment = Enum.VerticalAlignment.Center

    local picker = Fable.ColorPicker(palette, strip, nil, {
        Title = info.Title or palette.Text,
        Default = Theme.Tokens.Accent,
        Callback = function(color)
            palette.Value = color
            Fable.QueueAccent(color)
            Library:SafeCallback(palette.Callback, color)
            Library:SafeCallback(palette.Changed, color)
        end,
    })
    palette.Picker = picker
    if info.Tooltip then Fable.AttachTooltip(palette, label) end

    -- Follows the accent when a theme or another call changes it.
    Theme.OnRefresh(function()
        -- Mid-drag the picker leads; a re-theme catching up must not pull it back.
        if picker.Dragging then return end
        local accent = Theme.Tokens.Accent
        palette.Value = accent
        local current = picker.Value
        if math.abs(current.R - accent.R) + math.abs(current.G - accent.G) + math.abs(current.B - accent.B) > 3 / 255 then
            -- _sync only repaints; it does not run the callback.
            picker:_sync(accent)
        end
    end)

    function palette:SetValue(color)
        if typeof(color) ~= "Color3" then return end
        picker:SetValue(color)
    end
    function palette:Open() picker:Open() end
    function palette:SetText(value)
        self.Text = tostring(value)
        label.Text = self.Text
    end

    if idx then Library.Options[idx] = palette end
    return palette
end
