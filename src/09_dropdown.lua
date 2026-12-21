-------------------------------------------------------------------------------------------------------
-- Dropdown (single, multi, searchable, player and team lists)
-------------------------------------------------------------------------------------------------------
-- One table for the constants and helpers: the bundle shares a single scope capped at 200 locals.
local DD = {
    ITEM_H = 28, ITEM_GAP = 2, MAX_ITEMS = 8,
    DD_FADE = TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
    DD_STATE = TweenInfo.new(0.18, Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
    DD_STAGGER = 0.018, DD_STAGGER_COUNT = 8,
}

-- Synchronous width of a line of bold UI text (Builder Sans Bold), for fitting text without yielding.
-- Falls back to an estimate where TextService can't measure.
function Fable.MeasureText(text, size)
    local ok, bounds = pcall(function()
        return TextService:GetTextSize(text, size, Enum.Font.BuilderSansBold, Vector2.new(10000, 200))
    end)
    if ok and typeof(bounds) == "Vector2" then return bounds.X end
    return #text * size * 0.55
end

-- Closes the open popup once its anchor is no longer on screen: a dependency box, SetVisible or a
-- collapsed parent hid the control it belongs to, so the list must not float on by itself.
function Fable.CloseIfAnchorHidden()
    local current = Fable.Popup.Current
    local anchor = current and current.Anchor
    if anchor and (anchor.Parent == nil or not Fable.Shown(anchor)) then Fable.Popup.Close() end
end
do
    local updateBoxes = Library.UpdateDependencyBoxes
    function Library:UpdateDependencyBoxes(...)
        -- A config load sets many values at once and runs this once at the end instead.
        if self._Batching then return end
        updateBoxes(self, ...)
        Fable.CloseIfAnchorHidden()
    end
    -- Anything else that hides an anchor (a groupbox hidden from a script) is caught within 0.2 s.
    local nextCheck = 0
    U.Connect(RunService.Heartbeat, function()
        if Library.Unloaded or not Fable.Popup.Current then return end
        local now = os.clock()
        if now < nextCheck then return end
        nextCheck = now + 0.2
        Fable.CloseIfAnchorHidden()
    end)
end

-- Keeps an open popup attached to its anchor: when the anchor moves (page scroll, window drag, DPI
-- change) the popup is placed again; when the anchor leaves the screen the popup closes.
function Fable.FollowAnchor(panel, anchor, place)
    local function follow()
        if Library.Unloaded or not Fable.Popup.IsOpen(panel) then return end
        if not Fable.Shown(anchor) then Fable.Popup.Close() return end
        place()
    end
    anchor:GetPropertyChangedSignal("AbsolutePosition"):Connect(follow)
    anchor:GetPropertyChangedSignal("AbsoluteSize"):Connect(follow)
end

-- Player and team lists. Players show as "DisplayName (@Name)"; the value stays the user name.
function DD.specialValues(kind, excludeLocal)
    local values, names = {}, {}
    if kind == "Player" then
        for _, player in ipairs(Players:GetPlayers()) do
            if not (excludeLocal and player == LocalPlayer) then
                table.insert(values, player.Name)
                local display = player.DisplayName
                if typeof(display) == "string" and display ~= "" and display ~= player.Name then
                    names[player.Name] = display .. " (@" .. player.Name .. ")"
                else
                    names[player.Name] = "@" .. player.Name
                end
            end
        end
    elseif kind == "Team" then
        for _, team in ipairs(Teams:GetTeams()) do table.insert(values, team.Name) end
    end
    table.sort(values, function(a, b) return string.lower(names[a] or a) < string.lower(names[b] or b) end)
    return values, names
end

-- Values may be a list or a dictionary of value -> display text (sorted by its display text).
function DD.normalizeValues(source)
    local values, names = {}, {}
    if typeof(source) ~= "table" then return values, names end
    if #source > 0 or next(source) == nil then
        for _, value in ipairs(source) do table.insert(values, value) end
        return values, names
    end
    for key, display in pairs(source) do
        table.insert(values, key)
        names[key] = tostring(display)
    end
    table.sort(values, function(a, b) return string.lower(names[a]) < string.lower(names[b]) end)
    return values, names
end

function Container:AddDropdown(idx, info)
    info = info or {}
    local dropdown = Fable.Element("Dropdown", {
        Text = info.Text and tostring(info.Text) or nil,
        Values = {},
        DisplayNames = {},
        DisabledValues = {},
        Placeholder = info.Placeholder ~= nil and tostring(info.Placeholder) or "Select…",
        ExcludeLocalPlayer = info.ExcludeLocalPlayer == true,
        Multi = info.Multi == true,
        AllowNull = info.AllowNull == true,
        Searchable = info.Searchable == true,
        SpecialType = info.SpecialType,
        Disabled = info.Disabled == true,
        Tooltip = info.Tooltip,
        DisabledTooltip = info.DisabledTooltip,
        Callback = info.Callback,
        FormatDisplayValue = info.FormatDisplayValue,
        MaxVisibleDropdownItems = tonumber(info.MaxVisibleDropdownItems) or DD.MAX_ITEMS,
        Visible = info.Visible,
    })
    if dropdown.SpecialType then
        dropdown.Values, dropdown.DisplayNames = DD.specialValues(dropdown.SpecialType, dropdown.ExcludeLocalPlayer)
    else
        dropdown.Values, dropdown.DisplayNames = DD.normalizeValues(info.Values)
    end
    for _, value in ipairs(info.DisabledValues or {}) do dropdown.DisabledValues[value] = true end
    dropdown.Value = dropdown.Multi and {} or nil

    -- Same geometry as the slider: an 18 px caption, 6 px gap, then a 28 px field with radius 9.
    -- Without a caption the field sits centred in a standard 30 px row.
    local G = Fable.Metrics
    local hasLabel = dropdown.Text ~= nil and dropdown.Text ~= ""
    local row = Fable.NewRow(self, hasLabel and (G.Caption + G.CaptionGap + G.Field) or G.Row, dropdown)

    local label
    if hasLabel then
        label = Text({
            Size = UDim2.new(1, 0, 0, G.Caption),
            Text = dropdown.Text,
            TextTruncate = Enum.TextTruncate.AtEnd,
            RichText = false,
            Parent = row,
        })
    end
    local field = Create("Frame", {
        Name = "Field",
        AnchorPoint = Vector2.new(0, hasLabel and 1 or 0.5),
        Position = UDim2.fromScale(0, hasLabel and 1 or 0.5),
        Size = UDim2.new(1, 0, 0, G.Field),
        BorderSizePixel = 0,
        Parent = row,
    })
    Corner(field, G.FieldRadius)
    local fieldStroke = Stroke(field, "Border")
    -- Open state: the same soft 2 px accent ring the text input shows while focused (radius 2 px larger,
    -- so the curves stay concentric).
    local halo = Create("Frame", {
        Name = "FocusRing",
        AnchorPoint = field.AnchorPoint,
        Position = UDim2.new(0, -2, field.Position.Y.Scale, hasLabel and 2 or 0),
        Size = UDim2.new(1, 4, 0, G.Field + 4),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        Parent = row,
    })
    Corner(halo, G.FieldRadius + 2)
    local haloStroke = Stroke(halo, "Accent", 2, 1)
    -- Values are user data, so they render as plain text (an "&" or "<" never turns into markup).
    local display = Text({
        Position = UDim2.fromOffset(G.FieldInset, 0),
        Size = UDim2.new(1, -(G.FieldInset + 30), 1, 0),
        Text = "",
        TextSize = 13,
        TextTruncate = Enum.TextTruncate.AtEnd,
        RichText = false,
        Parent = field,
    })
    local chevron = U.Chevron(field, 8, "TextMuted")
    chevron.AnchorPoint = Vector2.new(1, 0.5)
    chevron.Position = UDim2.new(1, -12, 0.5, 0)
    local hit = Hitbox(field, 2)
    local fill = Fable.HoverTween(field, hit, { "Elevated", "Hover", "Pressed" }, function() return not dropdown.Disabled end)
    dropdown.Label, dropdown.Field, dropdown.Display = label, field, display

    -- Popup list --------------------------------------------------------------------------------
    local panel = Fable.Panel({ Name = "DropdownList", Clip = true })
    Theme.Bind(panel, { BackgroundColor3 = "Elevated" })
    Fable.TrackShadow(panel, Fable.OverlayLayer, 18, 99)
    -- 4 px inside a radius 9 panel: rows and the search box use radius 5 so the corners stay concentric,
    -- and their text starts 8 px in, landing exactly under the field's own text (4 + 8 = 12).
    Padding(panel, 4, 4, 4, 4)
    local searchBox
    local listTop = 0
    if dropdown.Searchable then
        local searchFrame = Create("Frame", {
            Size = UDim2.new(1, 0, 0, DD.ITEM_H),
            BorderSizePixel = 0,
            ZIndex = 101,
            Parent = panel,
        })
        Theme.Bind(searchFrame, { BackgroundColor3 = "Surface" })
        Corner(searchFrame, 5)
        local searchStroke = Stroke(searchFrame, "Border")
        searchBox = Text({
            Class = "TextBox",
            Position = UDim2.fromOffset(8, 0),
            Size = UDim2.new(1, -16, 1, 0),
            Text = "",
            PlaceholderText = "Search…",
            ClearTextOnFocus = false,
            TextSize = 13,
            RichText = false,
            ClipsDescendants = true,
            ZIndex = 102,
            Parent = searchFrame,
        })
        Theme.Bind(searchBox, { PlaceholderColor3 = "TextFaint" })
        -- Focus ring: the hairline eases to the accent while typing and back when focus leaves.
        searchBox.Focused:Connect(function() Fable.BindTween(searchStroke, { Color = "Accent" }, DD.DD_FADE) end)
        searchBox.FocusLost:Connect(function() Fable.BindTween(searchStroke, { Color = "Border" }, DD.DD_FADE) end)
        listTop = DD.ITEM_H + 4
    end
    local list = Create("ScrollingFrame", {
        Position = UDim2.fromOffset(0, listTop),
        Size = UDim2.new(1, 0, 1, -listTop),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        ScrollBarThickness = 3,
        ScrollingDirection = Enum.ScrollingDirection.Y,
        -- The bar takes its own lane instead of painting over the rows' check marks.
        VerticalScrollBarInset = Enum.ScrollBarInset.ScrollBar,
        CanvasSize = UDim2.new(),
        AutomaticCanvasSize = Enum.AutomaticSize.Y,
        ZIndex = 101,
        Parent = panel,
    })
    Theme.Bind(list, { ScrollBarImageColor3 = "BorderStrong" })
    List(list, DD.ITEM_GAP)
    local empty = Text({
        Size = UDim2.new(1, 0, 0, DD.ITEM_H),
        Text = "No results",
        TextSize = 13,
        Color = "TextFaint",
        TextXAlignment = Enum.TextXAlignment.Center,
        Visible = false,
        ZIndex = 102,
        LayoutOrder = 100000,
        Parent = list,
    })

    local items = {}
    local fieldHovered = false

    local function nameOf(value)
        return dropdown.DisplayNames[value] or tostring(value)
    end

    local function isSelected(value)
        if dropdown.Multi then return dropdown.Value[value] == true end
        return dropdown.Value == value
    end

    local function paintItem(item)
        local selected = isSelected(item.Value)
        local disabled = dropdown.DisabledValues[item.Value] == true
        local hot = item.Hovered and not disabled
        -- Only start tweens when something changed: paint() runs over every row.
        local token = disabled and "TextFaint" or (selected and "AccentText" or "Text")
        if item.Token ~= token then
            item.Token = token
            Fable.BindTween(item.Label, { TextColor3 = token }, DD.DD_FADE)
        end
        -- Hover: the highlight fades in and the label nudges 2 px right.
        if item.Hot ~= hot then
            item.Hot = hot
            Tween(item.Frame, { BackgroundTransparency = hot and 0 or 1 }, DD.DD_FADE)
            if not item.Revealing then
                Tween(item.Label, { Position = UDim2.fromOffset(hot and 10 or 8, 0) }, DD.DD_FADE)
            end
        end
        -- Selection: the check pops in (scale + fade) or fades out.
        local check, scale = item.Check, item.CheckScale
        if item.Selected == nil then
            check.Visible = selected
        elseif selected ~= item.Selected then
            item.CheckTicket = (item.CheckTicket or 0) + 1
            local ticket = item.CheckTicket
            if selected then
                check.Visible = true
                scale.Scale = 0.5
                for _, bar in ipairs(item.CheckBars) do bar.BackgroundTransparency = 1 end
                Tween(scale, { Scale = 1 }, DD.DD_STATE)
                for _, bar in ipairs(item.CheckBars) do Tween(bar, { BackgroundTransparency = 0 }, DD.DD_FADE) end
            else
                Tween(scale, { Scale = 0.6 }, DD.DD_FADE)
                for _, bar in ipairs(item.CheckBars) do Tween(bar, { BackgroundTransparency = 1 }, DD.DD_FADE) end
                task.delay(0.12, function()
                    if item.CheckTicket ~= ticket or Library.Unloaded then return end
                    check.Visible = false
                    scale.Scale = 1
                    for _, bar in ipairs(item.CheckBars) do bar.BackgroundTransparency = 0 end
                end)
            end
        end
        item.Selected = selected
    end

    local function displayText()
        if dropdown.FormatDisplayValue then
            local ok, result = pcall(dropdown.FormatDisplayValue, dropdown, dropdown.Value)
            if ok and result ~= nil then return tostring(result), true end
        end
        if dropdown.Multi then
            local chosen = {}
            for _, value in ipairs(dropdown:GetActiveValues()) do table.insert(chosen, nameOf(value)) end
            if #chosen == 0 then return dropdown.Placeholder, false end
            -- Too many to show: as many names as fit, then a count ("Trees, Water  +3").
            local full = table.concat(chosen, ", ")
            local width = display.AbsoluteSize.X / Library.DPIScale
            if #chosen < 2 or width <= 0 then return full, true end
            local size = display.TextSize
            if Fable.MeasureText(full, size) <= width then return full, true end
            for count = #chosen - 1, 1, -1 do
                local text = table.concat(chosen, ", ", 1, count) .. "  +" .. (#chosen - count)
                if count == 1 or Fable.MeasureText(text, size) <= width then return text, true end
            end
            return full, true
        end
        if dropdown.Value == nil then return dropdown.Placeholder, false end
        return nameOf(dropdown.Value), true
    end

    local function paintDisplay()
        local text, chosen = displayText()
        display.Text = text
        Theme.Bind(display, { TextColor3 = dropdown.Disabled and "TextFaint" or (chosen and "Text" or "TextFaint") })
    end

    -- The field alone (its border and dimming): all a hover changes, so the rows are left alone.
    local fieldState -- open, hovered and disabled as last painted (the theme repaints bound colours)
    local function paintField()
        local isOpen = Fable.Popup.IsOpen(panel)
        local state = (isOpen and "o" or "-") .. (fieldHovered and "h" or "-") .. (dropdown.Disabled and "d" or "-")
        if state == fieldState then return end
        fieldState = state
        Fable.BindTween(fieldStroke, { Color = isOpen and "Accent"
            or ((fieldHovered and not dropdown.Disabled) and "BorderStrong" or "Border") }, DD.DD_FADE)
        Tween(haloStroke, { Transparency = isOpen and 0.78 or 1 }, DD.DD_STATE)
        -- Disabled fields dim like a disabled toggle's track.
        Tween(field, { BackgroundTransparency = dropdown.Disabled and 0.45 or 0 }, DD.DD_FADE)
        Tween(fieldStroke, { Transparency = dropdown.Disabled and 0.5 or 0 }, DD.DD_FADE)
    end

    local function paint()
        paintDisplay()
        if label then Theme.Bind(label, { TextColor3 = dropdown.Disabled and "TextFaint" or "Text" }) end
        for _, bar in ipairs(chevron:GetChildren()) do
            Theme.Bind(bar, { BackgroundColor3 = dropdown.Disabled and "TextFaint" or "TextMuted" })
        end
        paintField()
        for _, item in ipairs(items) do paintItem(item) end
    end

    local function select(value)
        if dropdown.DisabledValues[value] then return end
        if dropdown.Multi then
            local nextValue = {}
            for key, flag in pairs(dropdown.Value) do nextValue[key] = flag end
            if nextValue[value] then nextValue[value] = nil else nextValue[value] = true end
            dropdown:SetValue(nextValue)
        else
            if dropdown.Value == value then
                if dropdown.AllowNull then dropdown:SetValue(nil) end
            else
                dropdown:SetValue(value)
            end
            Fable.Popup.Close()
        end
    end

    local function filter()
        local query = searchBox and string.lower(searchBox.Text) or ""
        local shown = 0
        for _, item in ipairs(items) do
            local visible = query == ""
            if not visible then
                -- The lowered names are kept on the row and redone only when its name changes.
                local name = nameOf(item.Value)
                if item.SearchName ~= name then
                    item.SearchName = name
                    item.SearchText = string.lower(name) .. "\0" .. string.lower(tostring(item.Value))
                end
                visible = string.find(item.SearchText, query, 1, true) ~= nil
            end
            item.Frame.Visible = visible
            if visible then shown = shown + 1 end
        end
        empty.Text = (query ~= "") and "No results" or "No options"
        empty.Visible = shown == 0
        return shown
    end

    local shownCount = 0
    local function sizePanel()
        shownCount = filter()
        local rows = math.max(1, math.min(shownCount, math.max(1, math.floor(dropdown.MaxVisibleDropdownItems))))
        local height = rows * (DD.ITEM_H + DD.ITEM_GAP) - DD.ITEM_GAP + 8 + listTop
        panel.Size = UDim2.fromOffset(math.floor(field.AbsoluteSize.X / Library.DPIScale + 0.5), height)
        return rows
    end

    -- Opens scrolled so the chosen value sits in view (centred when the list is long), else at the top.
    -- Returns the position of the first row in view, so the reveal staggers the rows actually seen.
    local function scrollToSelection(rows)
        local pitch = DD.ITEM_H + DD.ITEM_GAP
        local target = 0
        if not dropdown.Multi and dropdown.Value ~= nil and shownCount > rows then
            local order = 0
            for _, item in ipairs(items) do
                if item.Frame.Visible then
                    order = order + 1
                    if item.Value == dropdown.Value then
                        local first = U.Clamp(order - math.floor((rows - 1) / 2), 1, shownCount - rows + 1)
                        target = (first - 1) * pitch
                        break
                    end
                end
            end
        end
        list.CanvasPosition = Vector2.new(0, target)
        -- The canvas may only grow on the next layout pass, which would clamp the first assignment.
        if target > 0 then
            task.defer(function()
                if Fable.Popup.IsOpen(panel) then list.CanvasPosition = Vector2.new(0, target) end
            end)
        end
        return math.floor(target / pitch) + 1
    end

    local function place()
        sizePanel()
        Fable.Popup.Place(panel, field)
    end

    -- Rows are kept by value: a new list reuses the rows of values it still has (renamed and
    -- reordered), makes rows only for new values and removes the rest, so refreshing a long list
    -- (players joining, a config saved) doesn't rebuild every row.
    local function rebuild()
        local spare = {}
        for _, item in ipairs(items) do
            local pool = spare[item.Value]
            if not pool then pool = {} spare[item.Value] = pool end
            table.insert(pool, item)
        end
        table.clear(items)
        for index, value in ipairs(dropdown.Values) do
            local pool = spare[value]
            local reused = pool and table.remove(pool, 1)
            if reused then
                reused.Frame.Name = tostring(value)
                reused.Frame.LayoutOrder = index
                reused.Label.Text = nameOf(value)
                table.insert(items, reused)
            else
                local frame = Create("Frame", {
                    Name = tostring(value),
                    Size = UDim2.new(1, 0, 0, DD.ITEM_H),
                    BorderSizePixel = 0,
                    BackgroundTransparency = 1,
                    LayoutOrder = index,
                    ZIndex = 102,
                    Parent = list,
                })
                Theme.Bind(frame, { BackgroundColor3 = "Hover" })
                Corner(frame, 5)
                local itemLabel = Text({
                    Position = UDim2.fromOffset(8, 0),
                    Size = UDim2.new(1, -38, 1, 0),
                    Text = nameOf(value),
                    TextSize = 13,
                    TextTruncate = Enum.TextTruncate.AtEnd,
                    RichText = false,
                    ZIndex = 103,
                    Parent = frame,
                })
                -- The check's centre lines up with the field's chevron above it.
                local checkHolder = Box({
                    AnchorPoint = Vector2.new(1, 0.5),
                    Position = UDim2.new(1, -6, 0.5, 0),
                    Size = UDim2.fromOffset(14, 14),
                    ZIndex = 103,
                    Parent = frame,
                })
                local check = U.Check(checkHolder, "AccentText")
                local bars = {}
                for _, bar in ipairs(check:GetChildren()) do
                    bar.ZIndex = 104
                    table.insert(bars, bar)
                end
                local checkScale = Create("UIScale", { Parent = check })
                local itemHit = Hitbox(frame, 105)
                local item = { Value = value, Frame = frame, Label = itemLabel, Check = check, Hovered = false,
                    CheckBars = bars, CheckScale = checkScale }
                itemHit.MouseEnter:Connect(function() item.Hovered = true paintItem(item) end)
                itemHit.MouseLeave:Connect(function() item.Hovered = false paintItem(item) end)
                itemHit.MouseButton1Click:Connect(function() select(value) end)
                table.insert(items, item)
            end
        end
        for _, pool in pairs(spare) do
            for _, item in ipairs(pool) do item.Frame:Destroy() end
        end
        paint()
        if Fable.Popup.IsOpen(panel) then place() end
    end

    -- Staggered reveal: the first rows fade in and rise 4 px, about 18 ms apart.
    local revealTicket = 0
    local function reveal(firstInView)
        revealTicket = revealTicket + 1
        local ticket = revealTicket
        local order = 0
        local skip = (firstInView or 1) - 1
        for _, item in ipairs(items) do
            if item.Frame.Visible then
                order = order + 1
                local labelGoal = UDim2.fromOffset(item.Hovered and 10 or 8, 0)
                if order <= skip or order > skip + DD.DD_STAGGER_COUNT then
                    item.Revealing = false
                    item.Label.TextTransparency = 0
                    item.Label.Position = labelGoal
                else
                    item.Revealing = true
                    item.Label.TextTransparency = 1
                    item.Label.Position = UDim2.fromOffset(8, 4)
                    local delay = (order - skip - 1) * DD.DD_STAGGER
                    local function run()
                        if ticket ~= revealTicket or Library.Unloaded then return end
                        item.Revealing = false
                        Tween(item.Label, { TextTransparency = 0, Position = UDim2.fromOffset(item.Hovered and 10 or 8, 0) }, DD.DD_STATE)
                    end
                    if delay <= 0 then run() else task.delay(delay, run) end
                end
            end
        end
    end

    local function open()
        if dropdown.Disabled then return end
        if Fable.Popup.IsOpen(panel) then Fable.Popup.Close() return end
        if searchBox then searchBox.Text = "" end
        local rows = sizePanel()
        Fable.Popup.Place(panel, field)
        Fable.Popup.Open(panel, field, function()
            Tween(chevron, { Rotation = 0 }, DD.DD_STATE)
            paint()
        end)
        Tween(chevron, { Rotation = 180 }, DD.DD_STATE)
        reveal(scrollToSelection(rows))
        paint()
        -- On a phone or tablet, focusing it would put the on-screen keyboard over the list.
        local touchOnly = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
        if searchBox and not touchOnly then task.defer(function() searchBox:CaptureFocus() end) end
    end
    hit.MouseButton1Click:Connect(open)
    hit.MouseEnter:Connect(function() fieldHovered = true paintField() end)
    hit.MouseLeave:Connect(function() fieldHovered = false paintField() end)
    Fable.AttachTooltip(dropdown, hit)
    Fable.FollowAnchor(panel, field, place)
    -- A narrower or wider field refits the multi-select summary.
    -- The window's open and minimise animations scale it, changing this size every frame; measuring
    -- once it settles keeps the "+N" count from flickering and saves a text measure per frame.
    local sizeTicket = 0
    display:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
        if not dropdown.Multi then return end
        sizeTicket = sizeTicket + 1
        local ticket = sizeTicket
        task.delay(0.05, function()
            if ticket == sizeTicket and not Library.Unloaded then paintDisplay() end
        end)
    end)
    if searchBox then
        -- Filtering changes the list's height; placing it again keeps a list that opened upward
        -- pinned to the field instead of leaving a gap.
        searchBox:GetPropertyChangedSignal("Text"):Connect(function()
            if Fable.Popup.IsOpen(panel) then
                place()
                list.CanvasPosition = Vector2.new(0, 0)
            end
        end)
    end

    -- API ----------------------------------------------------------------------------------------
    function dropdown:SetValue(value)
        if self.Multi then
            local set = {}
            if typeof(value) == "table" then
                -- Accept both { "A", "B" } and { A = true, B = true }. Values not in the list yet are kept,
                -- since a config often loads before a script fills the list.
                for key, flag in pairs(value) do
                    if typeof(key) == "number" then
                        -- { [1] = true } is a set of numeric values; { "A" } is a list.
                        if flag == true then set[key] = true elseif flag ~= false then set[flag] = true end
                    elseif flag == true then
                        set[key] = true
                    end
                end
            end
            self.Value = set
        else
            if value == nil and not self.AllowNull and #self.Values > 0 and self.Value ~= nil and U.Find(self.Values, self.Value) then
                -- A single dropdown that may not be empty keeps its value instead of clearing it.
                paint()
                return
            end
            self.Value = value
        end
        paint()
        -- Fires even when the value is unchanged, as Obsidian and FishyUI do.
        Fable.Fire(self, self.Value)
    end

    function dropdown:SetValues(values)
        self.Values, self.DisplayNames = DD.normalizeValues(values)
        if self.Multi then
            for key in pairs(self.Value) do
                if not U.Find(self.Values, key) then self.Value[key] = nil end
            end
        elseif self.Value ~= nil and not U.Find(self.Values, self.Value) then
            self.Value = nil
        end
        rebuild()
    end

    function dropdown:AddValues(values)
        if typeof(values) ~= "table" then values = { values } end
        local list, names = DD.normalizeValues(values)
        for _, value in ipairs(list) do
            if not U.Find(self.Values, value) then table.insert(self.Values, value) end
            if names[value] then self.DisplayNames[value] = names[value] end
        end
        rebuild()
    end

    function dropdown:SetDisabledValues(values)
        self.DisabledValues = {}
        for _, value in ipairs(values or {}) do self.DisabledValues[value] = true end
        paint()
    end

    function dropdown:GetActiveValues()
        if not self.Multi then return self.Value ~= nil and 1 or 0 end
        local active, listed = {}, {}
        for _, value in ipairs(self.Values) do
            listed[value] = true
            if self.Value[value] then table.insert(active, value) end
        end
        -- Chosen values the list doesn't hold yet come last.
        local extra = {}
        for value, flag in pairs(self.Value) do
            if flag == true and not listed[value] then table.insert(extra, value) end
        end
        table.sort(extra, function(a, b) return tostring(a) < tostring(b) end)
        for _, value in ipairs(extra) do table.insert(active, value) end
        return active
    end

    function dropdown:SetVisible(visible)
        Fable.ElementBase.SetVisible(self, visible)
        if self.Visible == false and Fable.Popup.IsOpen(panel) then Fable.Popup.Close() end
    end

    function dropdown:SetText(value)
        self.Text = tostring(value)
        if label then label.Text = self.Text end
    end

    function dropdown:SetDisabled(disabled)
        self.Disabled = disabled == true
        if self.Disabled and Fable.Popup.IsOpen(panel) then Fable.Popup.Close() end
        fill.Paint()
        paint()
    end

    function dropdown:Refresh()
        if not self.SpecialType or Library.Unloaded then return end
        local values, names = DD.specialValues(self.SpecialType, self.ExcludeLocalPlayer)
        self.Values, self.DisplayNames = values, names
        if self.Multi then
            for key in pairs(self.Value) do
                if not U.Find(values, key) then self.Value[key] = nil end
            end
        elseif self.Value ~= nil and not U.Find(values, self.Value) then
            self.Value = nil
        end
        rebuild()
    end

    rebuild()

    -- Defaults: an index into Values, a value, or (multi) a list or set of values.
    local default = info.Default
    if dropdown.Multi then
        if typeof(default) == "table" then
            local set = {}
            for key, flag in pairs(default) do
                if typeof(key) == "number" then
                    local value = typeof(flag) == "number" and dropdown.Values[flag] or flag
                    if flag == true then value = key elseif flag == false then value = nil end
                    if value ~= nil then set[value] = true end
                elseif flag == true then
                    set[key] = true
                end
            end
            dropdown.Value = set
        end
    else
        if typeof(default) == "number" and dropdown.Values[default] ~= nil and not U.Find(dropdown.Values, default) then
            dropdown.Value = dropdown.Values[default]
        elseif default ~= nil then
            -- Kept even when the list doesn't hold it yet.
            dropdown.Value = default
        end
    end
    paint()
    Theme.OnRefresh(function() paint() end)

    if dropdown.SpecialType == "Player" then
        U.Connect(Players.PlayerAdded, function() dropdown:Refresh() end)
        U.Connect(Players.PlayerRemoving, function() task.defer(function() dropdown:Refresh() end) end)
    elseif dropdown.SpecialType == "Team" then
        -- Teams list themselves as they are added and removed, like players do.
        pcall(function()
            U.Connect(Teams.ChildAdded, function() task.defer(function() dropdown:Refresh() end) end)
            U.Connect(Teams.ChildRemoved, function() task.defer(function() dropdown:Refresh() end) end)
        end)
    end

    if dropdown.Disabled then dropdown:SetDisabled(true) end
    if idx then Library.Options[idx] = dropdown end
    dropdown.Idx = idx
    return dropdown
end
