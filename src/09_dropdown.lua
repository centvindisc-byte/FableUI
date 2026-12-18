-------------------------------------------------------------------------------------------------------
-- Dropdown (single, multi, searchable, player and team lists)
-------------------------------------------------------------------------------------------------------
local ITEM_H, ITEM_GAP, MAX_ITEMS = 28, 2, 8
local DD_FADE = TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local DD_STATE = TweenInfo.new(0.18, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
local DD_STAGGER, DD_STAGGER_COUNT = 0.018, 8

-- Player and team lists. Players show as "DisplayName (@Name)"; the value stays the user name.
local function specialValues(kind, excludeLocal)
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
local function normalizeValues(source)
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
        MaxVisibleDropdownItems = tonumber(info.MaxVisibleDropdownItems) or MAX_ITEMS,
        Visible = info.Visible,
    })
    if dropdown.SpecialType then
        dropdown.Values, dropdown.DisplayNames = specialValues(dropdown.SpecialType, dropdown.ExcludeLocalPlayer)
    else
        dropdown.Values, dropdown.DisplayNames = normalizeValues(info.Values)
    end
    for _, value in ipairs(info.DisabledValues or {}) do dropdown.DisabledValues[value] = true end
    dropdown.Value = dropdown.Multi and {} or nil

    local hasLabel = dropdown.Text ~= nil and dropdown.Text ~= ""
    local row = Fable.NewRow(self, hasLabel and 56 or 32, dropdown)

    local label
    if hasLabel then
        label = Text({ Size = UDim2.new(1, 0, 0, 20), Text = dropdown.Text, TextTruncate = Enum.TextTruncate.AtEnd, Parent = row })
    end
    local field = Create("Frame", {
        Name = "Field",
        AnchorPoint = Vector2.new(0, 1),
        Position = UDim2.fromScale(0, 1),
        Size = UDim2.new(1, 0, 0, 32),
        BorderSizePixel = 0,
        Parent = row,
    })
    Corner(field, 7)
    local fieldStroke = Stroke(field, "Border")
    local display = Text({
        Position = UDim2.fromOffset(11, 0),
        Size = UDim2.new(1, -36, 1, 0),
        Text = "",
        TextSize = 13,
        TextTruncate = Enum.TextTruncate.AtEnd,
        Parent = field,
    })
    local chevron = U.Chevron(field, 8, "TextMuted")
    chevron.AnchorPoint = Vector2.new(1, 0.5)
    chevron.Position = UDim2.new(1, -10, 0.5, 1)
    local hit = Hitbox(field, 2)
    local fill = Fable.HoverTween(field, hit, { "Elevated", "Hover", "Hover" }, function() return not dropdown.Disabled end)
    dropdown.Label, dropdown.Field, dropdown.Display = label, field, display

    -- Popup list --------------------------------------------------------------------------------
    local panel = Fable.Panel({ Name = "DropdownList", Clip = true })
    Theme.Bind(panel, { BackgroundColor3 = "Elevated" })
    Fable.TrackShadow(panel, Fable.OverlayLayer, 18, 99)
    Padding(panel, 4, 4, 4, 4)
    local searchBox
    local listTop = 0
    if dropdown.Searchable then
        local searchFrame = Create("Frame", {
            Size = UDim2.new(1, 0, 0, 30),
            BorderSizePixel = 0,
            ZIndex = 101,
            Parent = panel,
        })
        Theme.Bind(searchFrame, { BackgroundColor3 = "Surface" })
        Corner(searchFrame, 6)
        local searchStroke = Stroke(searchFrame, "Border")
        searchBox = Text({
            Class = "TextBox",
            Position = UDim2.fromOffset(9, 0),
            Size = UDim2.new(1, -18, 1, 0),
            Text = "",
            PlaceholderText = "Search…",
            ClearTextOnFocus = false,
            TextSize = 13,
            ZIndex = 102,
            Parent = searchFrame,
        })
        Theme.Bind(searchBox, { PlaceholderColor3 = "TextFaint" })
        -- Focus ring: the hairline eases to the accent while typing and back when focus leaves.
        searchBox.Focused:Connect(function() Fable.BindTween(searchStroke, { Color = "Accent" }, DD_FADE) end)
        searchBox.FocusLost:Connect(function() Fable.BindTween(searchStroke, { Color = "Border" }, DD_FADE) end)
        listTop = 34
    end
    local list = Create("ScrollingFrame", {
        Position = UDim2.fromOffset(0, listTop),
        Size = UDim2.new(1, 0, 1, -listTop),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        ScrollBarThickness = 2,
        CanvasSize = UDim2.new(),
        AutomaticCanvasSize = Enum.AutomaticSize.Y,
        ZIndex = 101,
        Parent = panel,
    })
    Theme.Bind(list, { ScrollBarImageColor3 = "BorderStrong" })
    List(list, ITEM_GAP)
    local empty = Text({
        Size = UDim2.new(1, 0, 0, ITEM_H),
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
            Fable.BindTween(item.Label, { TextColor3 = token }, DD_FADE)
        end
        -- Hover: the highlight fades in and the label nudges 2 px right.
        if item.Hot ~= hot then
            item.Hot = hot
            Tween(item.Frame, { BackgroundTransparency = hot and 0 or 1 }, DD_FADE)
            if not item.Revealing then
                Tween(item.Label, { Position = UDim2.fromOffset(hot and 12 or 10, 0) }, DD_FADE)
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
                Tween(scale, { Scale = 1 }, DD_STATE)
                for _, bar in ipairs(item.CheckBars) do Tween(bar, { BackgroundTransparency = 0 }, DD_FADE) end
            else
                Tween(scale, { Scale = 0.6 }, DD_FADE)
                for _, bar in ipairs(item.CheckBars) do Tween(bar, { BackgroundTransparency = 1 }, DD_FADE) end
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
            return table.concat(chosen, ", "), true
        end
        if dropdown.Value == nil then return dropdown.Placeholder, false end
        return nameOf(dropdown.Value), true
    end

    local function paint()
        local text, chosen = displayText()
        display.Text = text
        Theme.Bind(display, { TextColor3 = dropdown.Disabled and "TextFaint" or (chosen and "Text" or "TextFaint") })
        if label then Theme.Bind(label, { TextColor3 = dropdown.Disabled and "TextFaint" or "Text" }) end
        Fable.BindTween(fieldStroke, { Color = Fable.Popup.IsOpen(panel) and "Accent"
            or ((fieldHovered and not dropdown.Disabled) and "BorderStrong" or "Border") }, DD_FADE)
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
            local visible = query == "" or string.find(string.lower(nameOf(item.Value)), query, 1, true) ~= nil
                or string.find(string.lower(tostring(item.Value)), query, 1, true) ~= nil
            item.Frame.Visible = visible
            if visible then shown = shown + 1 end
        end
        empty.Visible = shown == 0
        return shown
    end

    local function sizePanel()
        local shown = math.max(1, math.min(filter(), dropdown.MaxVisibleDropdownItems))
        local height = shown * (ITEM_H + ITEM_GAP) - ITEM_GAP + 8 + listTop
        panel.Size = UDim2.fromOffset(field.AbsoluteSize.X / Library.DPIScale, height)
    end

    local function rebuild()
        for _, item in ipairs(items) do item.Frame:Destroy() end
        table.clear(items)
        for index, value in ipairs(dropdown.Values) do
            local frame = Create("Frame", {
                Name = tostring(value),
                Size = UDim2.new(1, 0, 0, ITEM_H),
                BorderSizePixel = 0,
                BackgroundTransparency = 1,
                LayoutOrder = index,
                ZIndex = 102,
                Parent = list,
            })
            Theme.Bind(frame, { BackgroundColor3 = "Hover" })
            Corner(frame, 5)
            local itemLabel = Text({
                Position = UDim2.fromOffset(10, 0),
                Size = UDim2.new(1, -36, 1, 0),
                Text = nameOf(value),
                TextSize = 13,
                TextTruncate = Enum.TextTruncate.AtEnd,
                ZIndex = 103,
                Parent = frame,
            })
            local checkHolder = Box({
                AnchorPoint = Vector2.new(1, 0.5),
                Position = UDim2.new(1, -8, 0.5, 0),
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
        paint()
        if Fable.Popup.IsOpen(panel) then sizePanel() end
    end

    -- Staggered reveal: the first rows fade in and rise 4 px, about 18 ms apart.
    local revealTicket = 0
    local function reveal()
        revealTicket = revealTicket + 1
        local ticket = revealTicket
        local order = 0
        for _, item in ipairs(items) do
            if item.Frame.Visible then
                order = order + 1
                local labelGoal = UDim2.fromOffset(item.Hovered and 12 or 10, 0)
                if order > DD_STAGGER_COUNT then
                    item.Revealing = false
                    item.Label.TextTransparency = 0
                    item.Label.Position = labelGoal
                else
                    item.Revealing = true
                    item.Label.TextTransparency = 1
                    item.Label.Position = UDim2.fromOffset(10, 4)
                    local delay = (order - 1) * DD_STAGGER
                    local function run()
                        if ticket ~= revealTicket or Library.Unloaded then return end
                        item.Revealing = false
                        Tween(item.Label, { TextTransparency = 0, Position = UDim2.fromOffset(item.Hovered and 12 or 10, 0) }, DD_STATE)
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
        sizePanel()
        Fable.Popup.Place(panel, field)
        Fable.Popup.Open(panel, field, function()
            Tween(chevron, { Rotation = 0 }, DD_STATE)
            paint()
        end)
        Tween(chevron, { Rotation = 180 }, DD_STATE)
        reveal()
        paint()
        if searchBox then task.defer(function() searchBox:CaptureFocus() end) end
    end
    hit.MouseButton1Click:Connect(open)
    hit.MouseEnter:Connect(function() fieldHovered = true paint() end)
    hit.MouseLeave:Connect(function() fieldHovered = false paint() end)
    Fable.AttachTooltip(dropdown, hit)
    if searchBox then
        searchBox:GetPropertyChangedSignal("Text"):Connect(function()
            if Fable.Popup.IsOpen(panel) then sizePanel() end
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
                        set[flag] = true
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
        self.Values, self.DisplayNames = normalizeValues(values)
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
        local list, names = normalizeValues(values)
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
        local active = {}
        for _, value in ipairs(self.Values) do
            if self.Value[value] then table.insert(active, value) end
        end
        -- Chosen values the list doesn't hold yet come last.
        local extra = {}
        for value, flag in pairs(self.Value) do
            if flag == true and not U.Find(self.Values, value) then table.insert(extra, value) end
        end
        table.sort(extra, function(a, b) return tostring(a) < tostring(b) end)
        for _, value in ipairs(extra) do table.insert(active, value) end
        return active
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
        if not self.SpecialType then return end
        local values, names = specialValues(self.SpecialType, self.ExcludeLocalPlayer)
        self:SetValues(values)
        self.DisplayNames = names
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

    if dropdown.SpecialType then
        U.Connect(Players.PlayerAdded, function() dropdown:Refresh() end)
        U.Connect(Players.PlayerRemoving, function() task.defer(function() dropdown:Refresh() end) end)
    end

    if dropdown.Disabled then dropdown:SetDisabled(true) end
    if idx then Library.Options[idx] = dropdown end
    dropdown.Idx = idx
    return dropdown
end
