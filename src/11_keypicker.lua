-------------------------------------------------------------------------------------------------------
-- Key picker and the keybind list
-------------------------------------------------------------------------------------------------------
local MOUSE_KEYS = {
    MB1 = Enum.UserInputType.MouseButton1,
    MB2 = Enum.UserInputType.MouseButton2,
    MB3 = Enum.UserInputType.MouseButton3,
}

local SHORT_NAMES = {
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
            for name, kind in pairs(MOUSE_KEYS) do
                if kind == key then return name end
            end
            return "None"
        end
        return key.Name
    end
    return tostring(key)
end

function Fable.KeyDisplay(name)
    return SHORT_NAMES[name] or name
end

function Fable.KeyMatches(input, name)
    if name == nil or name == "None" then return false end
    local mouse = MOUSE_KEYS[name]
    if mouse then return input.UserInputType == mouse end
    return input.UserInputType == Enum.UserInputType.Keyboard and input.KeyCode.Name == name
end

local function keyFromInput(input)
    for name, kind in pairs(MOUSE_KEYS) do
        if input.UserInputType == kind then return name end
    end
    if input.UserInputType == Enum.UserInputType.Keyboard then return input.KeyCode.Name end
    return nil
end

local function isHeld(name)
    local mouse = MOUSE_KEYS[name]
    if mouse then return UserInputService:IsMouseButtonPressed(mouse) end
    local ok, code = pcall(function() return Enum.KeyCode[name] end)
    return ok and code ~= nil and UserInputService:IsKeyDown(code)
end

Fable.KeyPickers = {}

-------------------------------------------------------------------------------------------------------
-- Keybind list: a small floating panel listing every bound key and whether it is active.
-------------------------------------------------------------------------------------------------------
do
    local frame = Create("Frame", {
        Name = "Keybinds",
        Position = UDim2.fromOffset(18, 260),
        Size = UDim2.fromOffset(210, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        BorderSizePixel = 0,
        Visible = false,
        ZIndex = 40,
        Parent = Fable.OverlayLayer,
    })
    Theme.Bind(frame, { BackgroundColor3 = "Surface" })
    Corner(frame, 8)
    Stroke(frame, "Border")
    List(frame, 0)
    local head = Box({ Size = UDim2.new(1, 0, 0, 34), LayoutOrder = 1, Parent = frame })
    Padding(head, 0, 12, 0, 12)
    local dot = Create("Frame", {
        AnchorPoint = Vector2.new(0, 0.5),
        Position = UDim2.new(0, 0, 0.5, 0),
        Size = UDim2.fromOffset(6, 6),
        BorderSizePixel = 0,
        Parent = head,
    })
    Theme.Bind(dot, { BackgroundColor3 = "Accent" })
    Corner(dot, 3)
    Text({
        Position = UDim2.fromOffset(14, 0),
        Size = UDim2.new(1, -14, 1, 0),
        Text = "Keybinds",
        TextSize = 13,
        Weight = "SemiBold",
        Parent = head,
    })
    local rule = Create("Frame", { Size = UDim2.new(1, 0, 0, 1), BorderSizePixel = 0, LayoutOrder = 2, Parent = frame })
    Theme.Bind(rule, { BackgroundColor3 = "Border" })
    local body = Box({ Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 3, Parent = frame })
    Padding(body, 6, 12, 8, 12)
    List(body, 2)
    local none = Text({
        Size = UDim2.new(1, 0, 0, 22),
        Text = "No keybinds",
        TextSize = 12,
        Color = "TextFaint",
        LayoutOrder = 100000,
        Parent = body,
    })
    U.Draggable(frame, Hitbox(head, 2))

    Library.KeybindFrame = frame
    Library.KeybindContainer = body
    Fable.KeybindNone = none
end

function Library:UpdateKeybindFrame()
    local any = false
    for _, picker in ipairs(Fable.KeyPickers) do
        local row = picker._listRow
        if row then
            local show = not picker.NoUI and picker.Value ~= "None" and picker.Value ~= nil
            if picker.Mode == "Toggle" and picker.SyncToggleState and not self.ShowToggleFrameInKeybinds then show = false end
            row.Visible = show
            if show then
                any = true
                local active = picker:GetState()
                row.Name = picker.Text
                picker._listName.Text = picker.Text
                picker._listKey.Text = Fable.KeyDisplay(picker.Value) .. "  ·  " .. string.lower(picker.Mode)
                Theme.Bind(picker._listName, { TextColor3 = active and "Text" or "TextMuted" })
                Theme.Bind(picker._listKey, { TextColor3 = active and "Accent" or "TextFaint" })
            end
        end
    end
    Fable.KeybindNone.Visible = not any
end

-------------------------------------------------------------------------------------------------------
-- KeyPicker: attached to a toggle or label row via :AddKeyPicker(idx, info)
-------------------------------------------------------------------------------------------------------
function Fable.KeyPicker(parent, strip, idx, info)
    info = info or {}
    local picker = {
        Type = "KeyPicker",
        Text = tostring(info.Text or parent.Text or idx or "Keybind"),
        Value = Fable.KeyName(info.Default) ,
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

    -- Chip ---------------------------------------------------------------------------------------
    local chip = Create("Frame", {
        Name = "KeyPicker",
        Size = UDim2.fromOffset(32, 22),
        AutomaticSize = Enum.AutomaticSize.X,
        BorderSizePixel = 0,
        LayoutOrder = 1,
        Visible = not picker.NoUI,
        Parent = strip,
    })
    Corner(chip, 6)
    local chipStroke = Stroke(chip, "Border")
    Create("UISizeConstraint", { MinSize = Vector2.new(32, 22), Parent = chip })
    local chipLabel = Text({
        Size = UDim2.fromScale(0, 1),
        AutomaticSize = Enum.AutomaticSize.X,
        Text = "",
        TextSize = 12,
        Weight = "Mono",
        Color = "TextMuted",
        TextXAlignment = Enum.TextXAlignment.Center,
        Parent = chip,
    })
    chipLabel.FontFace = Fable.Fonts.Mono
    Padding(chipLabel, 0, 8, 0, 8)
    local chipHit = Hitbox(chip, 3)
    local fill = U.HoverFill(chip, chipHit, { "Elevated", "Hover", "Pressed" })

    -- Mode menu (right click) -------------------------------------------------------------------
    local menu = Fable.Panel({ Name = "KeyModes", Size = UDim2.fromOffset(120, 8 + #picker.Modes * 28) })
    Padding(menu, 4, 4, 4, 4)
    List(menu, 0)
    local modeRows = {}
    for index, mode in ipairs(picker.Modes) do
        local option = Create("Frame", {
            Name = mode,
            Size = UDim2.new(1, 0, 0, 28),
            BackgroundTransparency = 1,
            BorderSizePixel = 0,
            LayoutOrder = index,
            ZIndex = 101,
            Parent = menu,
        })
        Theme.Bind(option, { BackgroundColor3 = "Elevated" })
        Corner(option, 5)
        local optionLabel = Text({
            Position = UDim2.fromOffset(10, 0),
            Size = UDim2.new(1, -20, 1, 0),
            Text = mode,
            TextSize = 13,
            ZIndex = 102,
            Parent = option,
        })
        local optionHit = Hitbox(option, 103)
        optionHit.MouseEnter:Connect(function() option.BackgroundTransparency = 0 end)
        optionHit.MouseLeave:Connect(function() option.BackgroundTransparency = 1 end)
        optionHit.MouseButton1Click:Connect(function()
            picker:SetValue({ picker.Value, mode })
            Fable.Popup.Close()
        end)
        modeRows[mode] = optionLabel
    end

    -- Keybind list row --------------------------------------------------------------------------
    if not picker.NoUI then
        local listRow = Box({ Size = UDim2.new(1, 0, 0, 22), Visible = false, Parent = Library.KeybindContainer })
        picker._listName = Text({
            Size = UDim2.new(1, -86, 1, 0),
            Text = picker.Text,
            TextSize = 13,
            Color = "TextMuted",
            TextTruncate = Enum.TextTruncate.AtEnd,
            Parent = listRow,
        })
        picker._listKey = Text({
            AnchorPoint = Vector2.new(1, 0),
            Position = UDim2.fromScale(1, 0),
            Size = UDim2.new(0, 84, 1, 0),
            Text = "",
            TextSize = 12,
            Color = "TextFaint",
            TextXAlignment = Enum.TextXAlignment.Right,
            Parent = listRow,
        })
        picker._listRow = listRow
    end

    local listening = false

    local function paint()
        chipLabel.Text = listening and "···" or Fable.KeyDisplay(picker.Value)
        Theme.Bind(chipStroke, { Color = listening and "Accent" or "Border" })
        Theme.Bind(chipLabel, { TextColor3 = listening and "Accent" or "TextMuted" })
        for mode, rowLabel in pairs(modeRows) do
            Theme.Bind(rowLabel, { TextColor3 = mode == picker.Mode and "Accent" or "Text" })
        end
    end

    function picker:GetState()
        if self.Mode == "Always" then return true end
        if self.Mode == "Hold" then
            if self.Value == "None" then return false end
            return isHeld(self.Value)
        end
        return self.Toggled
    end

    function picker:SetValue(data)
        local key, mode = data, nil
        if typeof(data) == "table" then key, mode = data[1], data[2] end
        local name = Fable.KeyName(key)
        local changed = name ~= self.Value
        self.Value = name
        if mode and U.Find(self.Modes, mode) then self.Mode = mode end
        paint()
        Library:UpdateKeybindFrame()
        if changed then
            Library:SafeCallback(self.ChangedCallback, name)
            Library:SafeCallback(self.Changed, name)
        end
    end

    function picker:OnClick(fn) self.Clicked = fn end
    function picker:OnChanged(fn) self.Changed = fn end
    function picker:SetText(value)
        self.Text = tostring(value)
        Library:UpdateKeybindFrame()
    end

    chipHit.MouseButton1Click:Connect(function()
        if listening or Library.Unloaded then return end
        listening = true
        paint()
        -- Defer so the click that started listening is not taken as the new key.
        task.defer(function()
            local connection
            connection = UserInputService.InputBegan:Connect(function(input)
                local name = keyFromInput(input)
                if not name then return end
                connection:Disconnect()
                listening = false
                if input.KeyCode == Enum.KeyCode.Escape then
                    paint()
                    return
                end
                if input.KeyCode == Enum.KeyCode.Backspace then name = "None" end
                picker:SetValue({ name, picker.Mode })
            end)
            table.insert(Library.Signals, connection)
        end)
    end)
    chipHit.MouseButton2Click:Connect(function()
        if Fable.Popup.IsOpen(menu) then Fable.Popup.Close() return end
        Fable.Popup.Place(menu, chip, 120)
        Fable.Popup.Open(menu, chip)
        paint()
    end)
    Tooltip.Attach(chipHit, function() return "Click to rebind  ·  right-click for mode" end)

    -- Global input: run the bound behaviour.
    U.Connect(UserInputService.InputBegan, function(input, processed)
        if Library.Unloaded or listening then return end
        if not Fable.KeyMatches(input, picker.Value) then return end
        if processed and UserInputService:GetFocusedTextBox() then return end
        if picker.Mode == "Toggle" then
            if picker.SyncToggleState then
                parent:SetValue(not parent.Value)
                picker.Toggled = parent.Value
            else
                picker.Toggled = not picker.Toggled
            end
            Library:SafeCallback(picker.Callback, picker.Toggled)
        elseif picker.Mode == "Hold" then
            Library:SafeCallback(picker.Callback, true)
        end
        Library:SafeCallback(picker.Clicked, picker.Toggled)
        Library:UpdateKeybindFrame()
    end)
    U.Connect(UserInputService.InputEnded, function(input)
        if Library.Unloaded or picker.Mode ~= "Hold" then return end
        if Fable.KeyMatches(input, picker.Value) then
            Library:SafeCallback(picker.Callback, false)
            Library:UpdateKeybindFrame()
        end
    end)

    paint()
    table.insert(Fable.KeyPickers, picker)
    Library:UpdateKeybindFrame()
    if idx then Library.Options[idx] = picker end
    return picker
end
