-------------------------------------------------------------------------------------------------------
-- Key picker and the keybind list
-------------------------------------------------------------------------------------------------------
local KP = {}
KP.MOUSE_KEYS = {
    MB1 = Enum.UserInputType.MouseButton1,
    MB2 = Enum.UserInputType.MouseButton2,
    MB3 = Enum.UserInputType.MouseButton3,
}

KP.SHORT_NAMES = {
    LeftShift = "LShift", RightShift = "RShift", LeftControl = "LCtrl", RightControl = "RCtrl",
    LeftAlt = "LAlt", RightAlt = "RAlt", LeftSuper = "LSuper", RightSuper = "RSuper",
    Return = "Enter", Backspace = "Back", CapsLock = "Caps", PageUp = "PgUp", PageDown = "PgDn",
    One = "1", Two = "2", Three = "3", Four = "4", Five = "5", Six = "6", Seven = "7", Eight = "8",
    Nine = "9", Zero = "0", Minus = "-", Equals = "=", LeftBracket = "[", RightBracket = "]",
    Semicolon = ";", Quote = "'", Comma = ",", Period = ".", Slash = "/", BackSlash = "\\",
    Backquote = "`", Insert = "Ins", Delete = "Del",
}

function Fable.KeyName(key)
    if key == nil or key == "" then return "None" end
    if typeof(key) == "EnumItem" then
        if key.EnumType == Enum.UserInputType then
            for name, kind in pairs(KP.MOUSE_KEYS) do
                if kind == key then return name end
            end
            return "None"
        end
        return key.Name
    end
    return tostring(key)
end

function Fable.KeyDisplay(name)
    return KP.SHORT_NAMES[name] or name
end

function Fable.KeyMatches(input, name)
    if name == nil or name == "None" then return false end
    local mouse = KP.MOUSE_KEYS[name]
    if mouse then return input.UserInputType == mouse end
    return input.UserInputType == Enum.UserInputType.Keyboard and input.KeyCode.Name == name
end

function KP.keyFromInput(input)
    for name, kind in pairs(KP.MOUSE_KEYS) do
        if input.UserInputType == kind then return name end
    end
    if input.UserInputType == Enum.UserInputType.Keyboard then return input.KeyCode.Name end
    return nil
end

function KP.isHeld(name)
    local mouse = KP.MOUSE_KEYS[name]
    if mouse then return UserInputService:IsMouseButtonPressed(mouse) end
    local ok, code = pcall(function() return Enum.KeyCode[name] end)
    return ok and code ~= nil and UserInputService:IsKeyDown(code)
end

Fable.KeyPickers = {}

-------------------------------------------------------------------------------------------------------
-- Keycap drawing helpers (kept on Fable so they add no top-level locals).
-------------------------------------------------------------------------------------------------------

-- Re-binds a themed property and eases from the old colour to the new one. No-op when unchanged.
function Fable.KeyShade(instance, property, token)
    local entry = Theme.Registry[instance]
    if entry and entry[property] == token then return end
    local old = instance[property]
    Theme.Bind(instance, { [property] = token })
    if entry and old ~= nil then
        instance[property] = old
        Tween(instance, { [property] = Theme.Get(token) }, "Fast")
    end
end

-- A physical-looking keycap: a hairline-stroked base whose darker bottom lip peeks out under the face.
--   cap   (the lip colour, stroke, min size)
--   face  (the key's top surface, 2 px shorter than the cap)
--   label (key text, centred on the face; direct child of cap)
-- The cap's width comes from an invisible copy of the text plus padding, while the visible label spans
-- the whole cap, so a one-letter key is centred on a min-width cap instead of sitting 2 px left.
function Fable.KeyCap(props)
    local height = props.Height or 24
    local minWidth = props.MinWidth or 32
    local radius = props.Radius or 8
    local lip = props.Lip or 2
    local cap = Create("Frame", {
        Name = props.Name or "KeyCap",
        Size = UDim2.fromOffset(minWidth, height),
        AutomaticSize = Enum.AutomaticSize.X,
        BorderSizePixel = 0,
        LayoutOrder = props.LayoutOrder or 1,
        Visible = props.Visible ~= false,
        Parent = props.Parent,
    })
    Theme.Bind(cap, { BackgroundColor3 = "Background" })
    Corner(cap, radius)
    local stroke = Stroke(cap, "Border")
    Create("UISizeConstraint", { MinSize = Vector2.new(minWidth, height), Parent = cap })
    local face = Create("Frame", {
        Name = "Face",
        Size = UDim2.new(1, 0, 1, -lip),
        BorderSizePixel = 0,
        ZIndex = 1,
        Parent = cap,
    })
    Theme.Bind(face, { BackgroundColor3 = "Elevated" })
    Corner(face, radius)
    local label = Text({
        Name = "Key",
        Size = UDim2.new(1, 0, 1, -lip),
        Text = props.Text or "",
        TextSize = props.TextSize or 12,
        Weight = "SemiBold",
        Color = "TextMuted",
        TextXAlignment = Enum.TextXAlignment.Center,
        RichText = false,
        ZIndex = 2,
        Parent = cap,
    })
    local pad = props.PadX or 10
    local sizer = Box({ Name = "Sizer", Size = UDim2.fromOffset(0, height - lip), AutomaticSize = Enum.AutomaticSize.X, Parent = cap })
    local measure = Text({
        Size = UDim2.new(0, 0, 1, 0),
        AutomaticSize = Enum.AutomaticSize.X,
        Text = label.Text,
        TextSize = props.TextSize or 12,
        Weight = "SemiBold",
        RichText = false,
        TextTransparency = 1,
        Parent = sizer,
    })
    Padding(measure, 0, pad, 0, pad)
    label:GetPropertyChangedSignal("Text"):Connect(function() measure.Text = label.Text end)
    return cap, face, label, stroke
end

-------------------------------------------------------------------------------------------------------
-- Keybind list: a floating card listing every bound key; active binds are highlighted.
-------------------------------------------------------------------------------------------------------
do
    local SPREAD = 22
    -- The shadow is a sibling under the card (not a child), so it never paints over the card itself.
    local shadow = U.Shadow(Fable.OverlayLayer, SPREAD, 39)
    shadow.Name = "KeybindsShadow"
    shadow.AnchorPoint = Vector2.new(0, 0)
    shadow.Visible = false

    local frame = Create("Frame", {
        Name = "Keybinds",
        Position = UDim2.fromOffset(18, 260),
        Size = UDim2.fromOffset(232, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        BorderSizePixel = 0,
        Visible = false,
        ZIndex = 40,
        Parent = Fable.OverlayLayer,
    })
    Theme.Bind(frame, { BackgroundColor3 = "Surface" })
    Corner(frame, 10)
    Stroke(frame, "Border")
    List(frame, 0)

    local head = Box({ Name = "Header", Size = UDim2.new(1, 0, 0, 34), LayoutOrder = 1, Parent = frame })
    Padding(head, 0, 12, 0, 14)
    Text({
        Size = UDim2.new(1, -40, 1, 0),
        Text = "Keybinds",
        TextSize = 12,
        Weight = "SemiBold",
        Color = "Text",
        Parent = head,
    })
    local count = Text({
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.fromScale(1, 0),
        Size = UDim2.new(0, 40, 1, 0),
        Text = "",
        TextSize = 11,
        Weight = "Medium",
        Color = "TextFaint",
        TextXAlignment = Enum.TextXAlignment.Right,
        Parent = head,
    })
    local rule = Create("Frame", { Size = UDim2.new(1, 0, 0, 1), BorderSizePixel = 0, LayoutOrder = 2, Parent = frame })
    Theme.Bind(rule, { BackgroundColor3 = "Border" })
    -- The body grows with its rows up to eight of them (6 + 8 x 30 - 2 + 6 = 250 px), then scrolls, so a
    -- script with many binds never pushes the card off the screen.
    local body = Create("ScrollingFrame", {
        Name = "Body",
        Size = UDim2.new(1, 0, 0, 40),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        ScrollBarThickness = 2,
        ScrollingDirection = Enum.ScrollingDirection.Y,
        CanvasSize = UDim2.new(),
        AutomaticCanvasSize = Enum.AutomaticSize.Y,
        LayoutOrder = 3,
        Parent = frame,
    })
    Theme.Bind(body, { ScrollBarImageColor3 = "BorderStrong" })
    Padding(body, 6, 6, 6, 6)
    local bodyLayout = List(body, 2)
    local function fitBody()
        local content = math.floor(bodyLayout.AbsoluteContentSize.Y / (Library.DPIScale or 1) + 0.5)
        body.Size = UDim2.new(1, 0, 0, math.min(math.max(content, 28) + 12, 250))
    end
    bodyLayout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(fitBody)
    fitBody()
    local none = Text({
        Size = UDim2.new(1, 0, 0, 28),
        Text = "No keybinds",
        TextSize = 12,
        Color = "TextFaint",
        LayoutOrder = 100000,
        Parent = body,
    })
    Padding(none, 0, 8, 0, 8)
    U.Draggable(frame, Hitbox(head, 2))

    local function syncShadow()
        shadow.Visible = frame.Visible and frame.Parent ~= nil
        if not shadow.Visible then return end
        local scale = Library.DPIScale or 1
        local pos = Fable.ToOverlay(frame.AbsolutePosition)
        local size = frame.AbsoluteSize / scale
        shadow.Position = UDim2.fromOffset(math.floor(pos.X - SPREAD + 0.5), math.floor(pos.Y - SPREAD + 4 + 0.5))
        shadow.Size = UDim2.fromOffset(math.floor(size.X + SPREAD * 2 + 0.5), math.floor(size.Y + SPREAD * 2 + 0.5))
    end
    frame:GetPropertyChangedSignal("Visible"):Connect(syncShadow)
    frame:GetPropertyChangedSignal("AbsolutePosition"):Connect(syncShadow)
    frame:GetPropertyChangedSignal("AbsoluteSize"):Connect(syncShadow)

    Library.KeybindFrame = frame
    Library.KeybindContainer = body
    Fable.KeybindNone = none
    Fable.KeybindCount = count
    Fable.KeybindShadowSync = syncShadow
end

Fable.KeyEase = {
    Press = TweenInfo.new(0.08, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
    State = TweenInfo.new(0.18, Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
    Fade = TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
}

-- Keybind list rows grow in (height 0 -> 28, contents fade and slide 6 px from the left) when a bind
-- appears, and collapse out when it goes; the card's automatic height follows, so it resizes smoothly.
-- While the card is hidden, rows change instantly.
function Fable.KeyRowShow(picker, show)
    local row = picker._listRow
    if picker._listShown == show then return end
    picker._listShown = show
    picker._listTicket = (picker._listTicket or 0) + 1
    local ticket = picker._listTicket
    local ease = Fable.KeyEase
    local texts = { picker._listName, picker._listMode, picker._listKey }
    local animate = Fable.Shown(Library.KeybindFrame)
    if not animate then
        row.Visible = show
        if not show then
            picker._listOn = nil
            row.BackgroundTransparency = 1
        end
        row.Size = UDim2.new(1, 0, 0, 28)
        for _, label in ipairs(texts) do label.TextTransparency = 0 end
        picker._listCap.BackgroundTransparency = 0
        picker._listFace.BackgroundTransparency = 0
        picker._listCapStroke.Transparency = 0
        picker._listName.Position = UDim2.fromOffset(8, 0)
        return
    end
    if show then
        row.Visible = true
        row.Size = UDim2.new(1, 0, 0, 0)
        for _, label in ipairs(texts) do label.TextTransparency = 1 end
        picker._listCap.BackgroundTransparency = 1
        picker._listFace.BackgroundTransparency = 1
        picker._listCapStroke.Transparency = 1
        picker._listName.Position = UDim2.fromOffset(2, 0)
        Tween(row, { Size = UDim2.new(1, 0, 0, 28) }, ease.State)
        Tween(picker._listName, { Position = UDim2.fromOffset(8, 0) }, ease.State)
        task.delay(0.04, function()
            if ticket ~= picker._listTicket or Library.Unloaded then return end
            for _, label in ipairs(texts) do Tween(label, { TextTransparency = 0 }, ease.State) end
            Tween(picker._listCap, { BackgroundTransparency = 0 }, ease.State)
            Tween(picker._listFace, { BackgroundTransparency = 0 }, ease.State)
            Tween(picker._listCapStroke, { Transparency = 0 }, ease.State)
        end)
    else
        picker._listOn = nil
        for _, label in ipairs(texts) do Tween(label, { TextTransparency = 1 }, ease.Fade) end
        Tween(picker._listCap, { BackgroundTransparency = 1 }, ease.Fade)
        Tween(picker._listFace, { BackgroundTransparency = 1 }, ease.Fade)
        Tween(picker._listCapStroke, { Transparency = 1 }, ease.Fade)
        Tween(row, { BackgroundTransparency = 1 }, ease.Fade)
        Tween(row, { Size = UDim2.new(1, 0, 0, 0) }, ease.State)
        task.delay(0.18, function()
            if ticket ~= picker._listTicket or Library.Unloaded then return end
            row.Visible = false
            row.Size = UDim2.new(1, 0, 0, 28)
        end)
    end
end

local function keyRowShown(picker)
    if not picker._listRow or picker.NoUI or picker.Value == "None" or picker.Value == nil then return false end
    if picker.Mode == "Toggle" and picker.SyncToggleState and not Library.ShowToggleFrameInKeybinds then return false end
    return true
end

-- One picker: its chip and its row in the keybind list.
function Fable.UpdateKeyRow(picker)
    if picker._paint then picker._paint() end
    local row = picker._listRow
    if not row then return end
    local show = keyRowShown(picker)
    Fable.KeyRowShow(picker, show)
    if not show then return end
    local on = picker:GetState()
    row.Name = picker.Text
    picker._listName.Text = picker.Text
    picker._listKey.Text = Fable.KeyDisplay(picker.Value)
    picker._listMode.Text = picker.Mode
    Fable.KeyShade(picker._listName, "TextColor3", on and "Text" or "TextMuted")
    Fable.KeyShade(picker._listKey, "TextColor3", on and "AccentText" or "TextMuted")
    Fable.KeyShade(picker._listFace, "BackgroundColor3", on and "AccentSoft" or "Elevated")
    Fable.KeyShade(picker._listMode, "TextColor3", on and "TextMuted" or "TextFaint")
    if not picker._listBound then
        picker._listBound = true
        Theme.Bind(row, { BackgroundColor3 = "Hover" })
    end
    -- Active rows ease their highlight in and out.
    if picker._listOn ~= on then
        picker._listOn = on
        Tween(row, { BackgroundTransparency = on and 0 or 1 }, Fable.KeyEase.State)
    end
end

-- Repaints the keybind list. With a picker, only that picker's chip and row are repainted (a key
-- press or a rebind changes nothing else); the header count and the empty note always follow.
function Library:UpdateKeybindFrame(only)
    if self._Batching then return end
    if only then
        Fable.UpdateKeyRow(only)
    else
        for _, picker in ipairs(Fable.KeyPickers) do Fable.UpdateKeyRow(picker) end
    end
    local any, active = false, 0
    for _, picker in ipairs(Fable.KeyPickers) do
        if keyRowShown(picker) then
            any = true
            if picker:GetState() then active = active + 1 end
        end
    end
    Fable.KeybindNone.Visible = not any
    Fable.KeybindCount.Text = (active > 0) and (tostring(active) .. " on") or ""
    Fable.KeybindShadowSync()
end

-------------------------------------------------------------------------------------------------------
-- KeyPicker: attached to a toggle or label row via :AddKeyPicker(idx, info)
-------------------------------------------------------------------------------------------------------
function Fable.KeyPicker(parent, strip, idx, info)
    info = info or {}
    local picker = {
        Type = "KeyPicker",
        Text = tostring(info.Text or parent.Text or idx or "Keybind"),
        Value = Fable.KeyName(info.Default),
        Mode = info.Mode or "Toggle",
        Modes = info.Modes or { "Always", "Toggle", "Hold" },
        SyncToggleState = info.SyncToggleState == true and parent.Type == "Toggle",
        NoUI = info.NoUI == true,
        Callback = info.Callback,
        ChangedCallback = info.ChangedCallback,
        Clicked = info.Clicked,
        Toggled = false,
        Parent = parent,
        Idx = idx,
    }
    if picker.SyncToggleState then picker.Toggled = parent.Value == true end
    if parent.Addons then table.insert(parent.Addons, picker) end

    -- Keycap chip -------------------------------------------------------------------------------
    local chip, chipFace, chipLabel, chipStroke = Fable.KeyCap({
        Name = "KeyPicker",
        Height = Fable.Metrics.Accessory,
        MinWidth = 32,
        Radius = Fable.Metrics.AccessoryRadius,
        TextSize = 12,
        PadX = 10,
        Visible = not picker.NoUI,
        Parent = strip,
    })
    local chipHit = Hitbox(chip, 3)
    picker._ChipHit = chipHit
    local hovered, pressed = false, false

    -- Mode menu (right click) -------------------------------------------------------------------
    local ROW_H, CAPTION_H = 28, 22
    local menu = Fable.Panel({ Name = "KeyModes", Size = UDim2.fromOffset(136, 8 + CAPTION_H + #picker.Modes * ROW_H) })
    Padding(menu, 4, 4, 4, 4)
    List(menu, 0)
    local caption = Text({
        Name = "Caption",
        Size = UDim2.new(1, 0, 0, CAPTION_H),
        Text = "Activation",
        TextSize = 11,
        Weight = "Medium",
        Color = "TextFaint",
        LayoutOrder = 0,
        ZIndex = 101,
        Parent = menu,
    })
    Padding(caption, 0, 8, 0, 8)
    local modeRows = {}
    for index, mode in ipairs(picker.Modes) do
        local option = Create("Frame", {
            Name = mode,
            Size = UDim2.new(1, 0, 0, ROW_H),
            BackgroundTransparency = 1,
            BorderSizePixel = 0,
            LayoutOrder = index,
            ZIndex = 101,
            Parent = menu,
        })
        Theme.Bind(option, { BackgroundColor3 = "Hover" })
        Corner(option, 6)
        local optionLabel = Text({
            Position = UDim2.fromOffset(8, 0),
            Size = UDim2.new(1, -34, 1, 0),
            Text = mode,
            TextSize = 13,
            Weight = "Medium",
            ZIndex = 102,
            Parent = option,
        })
        local markHolder = Box({
            AnchorPoint = Vector2.new(1, 0.5),
            Position = UDim2.new(1, -8, 0.5, 0),
            Size = UDim2.fromOffset(12, 12),
            ZIndex = 102,
            Visible = false,
            Parent = option,
        })
        U.Check(markHolder, "AccentText")
        local markScale = Create("UIScale", { Parent = markHolder })
        local optionHit = Hitbox(option, 103)
        optionHit.MouseEnter:Connect(function()
            Tween(option, { BackgroundTransparency = 0 }, "Fast")
            Tween(optionLabel, { Position = UDim2.fromOffset(10, 0) }, "Fast")
        end)
        optionHit.MouseLeave:Connect(function()
            Tween(option, { BackgroundTransparency = 1 }, "Fast")
            Tween(optionLabel, { Position = UDim2.fromOffset(8, 0) }, "Fast")
        end)
        optionHit.MouseButton1Click:Connect(function()
            picker:SetValue({ picker.Value, mode })
            Fable.Popup.Close()
        end)
        modeRows[mode] = { Label = optionLabel, Mark = markHolder, Scale = markScale }
    end

    -- Keybind list row --------------------------------------------------------------------------
    if not picker.NoUI then
        local listRow = Create("Frame", {
            Name = picker.Text,
            Size = UDim2.new(1, 0, 0, 28),
            BackgroundTransparency = 1,
            BorderSizePixel = 0,
            Visible = false,
            ClipsDescendants = true,
            Parent = Library.KeybindContainer,
        })
        Theme.Bind(listRow, { BackgroundColor3 = "Hover" })
        Corner(listRow, 6)
        picker._listName = Text({
            Position = UDim2.fromOffset(8, 0),
            Size = UDim2.new(1, -112, 1, 0),
            Text = picker.Text,
            TextSize = 13,
            Weight = "Medium",
            Color = "TextMuted",
            TextTruncate = Enum.TextTruncate.AtEnd,
            RichText = false,
            Parent = listRow,
        })
        -- Right edge 6 px in, so with the body padding the keycaps end 12 px from the card's edge,
        -- under the header's count; the names start at 14 px, under the header's title.
        local right = Box({
            Name = "Right",
            AnchorPoint = Vector2.new(1, 0.5),
            Position = UDim2.new(1, -6, 0.5, 0),
            Size = UDim2.fromOffset(0, 20),
            AutomaticSize = Enum.AutomaticSize.X,
            Parent = listRow,
        })
        local rightLayout = List(right, 6, Enum.FillDirection.Horizontal, Enum.HorizontalAlignment.Right)
        rightLayout.VerticalAlignment = Enum.VerticalAlignment.Center
        picker._listMode = Text({
            Size = UDim2.fromScale(0, 1),
            AutomaticSize = Enum.AutomaticSize.X,
            Text = picker.Mode,
            TextSize = 11,
            Weight = "Medium",
            Color = "TextFaint",
            LayoutOrder = 1,
            Parent = right,
        })
        local listCap, listFace, listKey, listCapStroke = Fable.KeyCap({
            Name = "Key",
            Height = 20,
            MinWidth = 26,
            Radius = 7,
            TextSize = 11,
            PadX = 7,
            LayoutOrder = 2,
            Parent = right,
        })
        -- The name takes whatever the mode and keycap leave (8 px gap), so long key names never overlap it.
        local function fitName()
            local width = right.AbsoluteSize.X / (Library.DPIScale or 1)
            if width <= 0 then width = 98 end
            picker._listName.Size = UDim2.new(1, -(8 + 8 + 6 + math.floor(width + 0.5)), 1, 0)
        end
        right:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitName)
        fitName()
        picker._listKey = listKey
        picker._listFace = listFace
        picker._listCap = listCap
        picker._listCapStroke = listCapStroke
        picker._listRow = listRow
    end

    local listening = false
    local listenStart = 0
    local listenConn, pulseConn
    local consumedAt = -1
    local boundInput = nil

    local sinkTarget = 0
    local function paint()
        local display = Fable.KeyDisplay(picker.Value)
        local active = picker.Value ~= "None" and picker.Mode ~= "Always" and picker:GetState()
        local textToken, faceToken, strokeToken, strokeAlpha
        if listening then
            chipLabel.Text = "···"
            textToken, faceToken, strokeToken, strokeAlpha = "AccentText", hovered and "Hover" or "Elevated", "Accent", 0
        elseif active then
            chipLabel.Text = display
            textToken, faceToken, strokeToken, strokeAlpha = "AccentText", "AccentSoft", "Accent", 0.45
        else
            chipLabel.Text = display
            if picker.Value == "None" then textToken = "TextFaint" elseif hovered then textToken = "Text" else textToken = "TextMuted" end
            faceToken = (pressed and "Pressed") or (hovered and "Hover") or "Elevated"
            strokeToken, strokeAlpha = hovered and "BorderStrong" or "Border", 0
        end
        Fable.KeyShade(chipLabel, "TextColor3", textToken)
        Fable.KeyShade(chipFace, "BackgroundColor3", faceToken)
        Fable.KeyShade(chipStroke, "Color", strokeToken)
        -- While listening the pulse loop owns the stroke's transparency.
        if not listening and chipStroke.Transparency ~= strokeAlpha then Tween(chipStroke, { Transparency = strokeAlpha }, "Fast") end
        -- Pressing sinks the face onto its lip (eased, 80 ms).
        local sink = (pressed and not listening) and 1 or 0
        if sinkTarget ~= sink then
            sinkTarget = sink
            Tween(chipFace, { Position = UDim2.fromOffset(0, sink) }, Fable.KeyEase.Press)
            Tween(chipLabel, { Position = UDim2.fromOffset(0, sink) }, Fable.KeyEase.Press)
        end
        for mode, rowParts in pairs(modeRows) do
            local selected = mode == picker.Mode
            Fable.KeyShade(rowParts.Label, "TextColor3", selected and "AccentText" or "Text")
            if rowParts.Mark.Visible ~= selected then
                rowParts.Mark.Visible = selected
                if selected then
                    rowParts.Scale.Scale = 0.5
                    Tween(rowParts.Scale, { Scale = 1 }, Fable.KeyEase.State)
                end
            end
        end
    end
    picker._paint = paint

    local function stopListening()
        listening = false
        U.Drop(listenConn) listenConn = nil
        U.Drop(pulseConn) pulseConn = nil
        chipLabel.TextTransparency = 0
        paint()
    end

    function picker:GetState()
        -- Nothing runs while the join popup pauses the script.
        if Library.Paused then return false end
        if self.Mode == "Always" then return true end
        if self.Mode == "Hold" then
            if self.Value == "None" then return false end
            return KP.isHeld(self.Value)
        end
        return self.Toggled
    end

    function picker:SetValue(data)
        local key, mode = data, nil
        if typeof(data) == "table" then key, mode = data[1], data[2] end
        local name = Fable.KeyName(key)
        local changed = name ~= self.Value
        self.Value = name
        if mode and U.Find(self.Modes, mode) and mode ~= self.Mode then
            self.Mode = mode
            -- A new mode starts from a clean state (a synced toggle keeps following its toggle).
            if self.SyncToggleState then self.Toggled = parent.Value == true else self.Toggled = false end
        end
        Library:UpdateKeybindFrame(self)
        if changed then
            Library:SafeCallback(self.ChangedCallback, name)
            Library:SafeCallback(self.Changed, name)
        end
    end

    function picker:OnClick(fn) self.Clicked = fn end
    function picker:OnChanged(fn) self.Changed = fn end
    function picker:SetText(value)
        self.Text = tostring(value)
        Library:UpdateKeybindFrame(self)
    end

    local function startListening()
        if listening or Library.Unloaded then return end
        listening = true
        listenStart = tick()
        paint()
        -- Gentle breathing on the "···" and the accent ring while waiting for a key (sine-eased, 1.2 s
        -- cycle). Skipped while the chip is off screen; Unload disconnects it.
        local t0 = tick()
        pulseConn = RunService.RenderStepped:Connect(function()
            if Library.Unloaded or not Fable.Shown(chip) then return end
            local wave = 0.5 - 0.5 * math.cos((tick() - t0) * math.pi * 2 / 1.2)
            chipLabel.TextTransparency = wave * 0.6
            chipStroke.Transparency = wave * 0.55
        end)
        table.insert(Library.Signals, pulseConn)
        -- Defer so the click that started listening is not taken as the new key.
        task.defer(function()
            if not listening then return end
            listenConn = UserInputService.InputBegan:Connect(function(input)
                if not listening then return end
                if input.UserInputType == Enum.UserInputType.Touch then
                    stopListening()
                    return
                end
                local name = KP.keyFromInput(input)
                if not name then return end
                if name == "MB1" then
                    -- A left click elsewhere cancels; on the chip itself it binds MB1 once the
                    -- first click has clearly finished (guards against a fast double click).
                    if not U.Inside(chip, U.MouseLocation()) then
                        stopListening()
                        return
                    end
                    if tick() - listenStart < 0.25 then return end
                end
                if name == "MB1" or name == "MB2" then consumedAt = tick() end
                if input.KeyCode == Enum.KeyCode.Escape then
                    stopListening()
                    return
                end
                if input.KeyCode == Enum.KeyCode.Backspace then name = "None" end
                boundInput = input
                task.defer(function() boundInput = nil end)
                stopListening()
                picker:SetValue({ name, picker.Mode })
            end)
            table.insert(Library.Signals, listenConn)
        end)
    end

    -- The press that finished a rebind must not start a new one (or open the menu) on release.
    local function swallowed()
        if tick() - consumedAt < 0.6 then
            consumedAt = -1
            return true
        end
        return false
    end

    chipHit.MouseEnter:Connect(function() hovered = true paint() end)
    chipHit.MouseLeave:Connect(function() hovered = false pressed = false paint() end)
    chipHit.MouseButton1Down:Connect(function() if not listening then pressed = true paint() end end)
    chipHit.MouseButton1Up:Connect(function() pressed = false paint() end)
    local longPressed = false
    chipHit.MouseButton1Click:Connect(function()
        pressed = false
        -- The release that ends a long press (which opened the mode menu) is not a click.
        if longPressed then longPressed = false paint() return end
        if swallowed() then paint() return end
        startListening()
    end)
    local function toggleMenu()
        if swallowed() or listening then return end
        if Fable.Popup.IsOpen(menu) then Fable.Popup.Close() return end
        Fable.Popup.Place(menu, chip, 136)
        Fable.Popup.Open(menu, chip)
        paint()
    end
    chipHit.MouseButton2Click:Connect(toggleMenu)
    -- Touch has no right click: a long press opens the mode menu.
    chipHit.TouchLongPress:Connect(function(_, state)
        if state ~= nil and state ~= Enum.UserInputState.Begin then return end
        longPressed = true
        pressed = false
        toggleMenu()
    end)
    Tooltip.Attach(chipHit, function() return UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
        and "Tap to rebind  ·  hold for mode" or "Click to rebind  ·  right-click for mode" end)
    Fable.FollowAnchor(menu, chip, function() Fable.Popup.Place(menu, chip, 136) end)

    -- Global input: run the bound behaviour.
    U.Connect(UserInputService.InputBegan, function(input, processed)
        if Library.Unloaded or listening or input == boundInput then return end
        -- The join popup pauses the script: key binds wait until it closes.
        if Library.Paused then return end
        if not Fable.KeyMatches(input, picker.Value) then return end
        if processed and UserInputService:GetFocusedTextBox() then return end
        if picker.Mode == "Toggle" then
            if picker.SyncToggleState then
                -- A disabled toggle stays put, whether it is clicked or its key is pressed.
                if parent.Disabled then return end
                parent:SetValue(not parent.Value)
                picker.Toggled = parent.Value
            else
                picker.Toggled = not picker.Toggled
            end
            Library:SafeCallback(picker.Callback, picker.Toggled)
            Library:SafeCallback(picker.Clicked, picker.Toggled)
        elseif picker.Mode == "Hold" then
            Library:SafeCallback(picker.Callback, true)
            Library:SafeCallback(picker.Clicked, true)
        else
            Library:SafeCallback(picker.Clicked, picker.Toggled)
        end
        Library:UpdateKeybindFrame(picker)
    end)
    U.Connect(UserInputService.InputEnded, function(input)
        if Library.Unloaded or Library.Paused or picker.Mode ~= "Hold" or input == boundInput then return end
        if Fable.KeyMatches(input, picker.Value) then
            Library:SafeCallback(picker.Callback, false)
            Library:SafeCallback(picker.Clicked, false)
            Library:UpdateKeybindFrame(picker)
        end
    end)

    table.insert(Fable.KeyPickers, picker)
    Library:UpdateKeybindFrame(picker)
    if idx then Library.Options[idx] = picker end
    return picker
end
