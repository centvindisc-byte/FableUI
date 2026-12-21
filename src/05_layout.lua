-------------------------------------------------------------------------------------------------------
-- Tabs, groupboxes, tabboxes, dependency boxes and the warning box
-------------------------------------------------------------------------------------------------------

-- Every container (groupbox, tabbox page, dependency box) shares these methods. Element constructors
-- (AddToggle, AddSlider, ...) are added to it by the element files that follow.
local Container = {}
Container.__index = Container

-- A soft shadow behind a floating surface (popups, toasts). The ScreenGui sorts siblings, so a shadow
-- made inside the surface would paint over it; this one lives in the given layer, just under the
-- surface, and follows its on-screen rectangle.
-- drop (default 4) moves the shadow down by that many pixels, so less of it shows above the surface.
Fable.Shadows = setmetatable({}, { __mode = "k" })
function Fable.TrackShadow(target, layer, spread, zindex, drop)
    spread = spread or 18
    drop = drop or 4
    -- One shadow per surface: a second call (a panel that already got one from Fable.Panel) reuses it.
    local existing = Fable.Shadows[target]
    if existing and existing.Parent then return existing end
    local shadow = U.Shadow(layer, spread, zindex or 0)
    Fable.Shadows[target] = shadow
    shadow.Name = "Shadow"
    shadow.AnchorPoint = Vector2.new(0, 0)
    shadow.Visible = false
    local function sync()
        if target.Parent == nil or shadow.Parent == nil then return end
        local scale = Library.DPIScale
        local pos = (target.AbsolutePosition - layer.AbsolutePosition) / scale
        local size = target.AbsoluteSize / scale
        shadow.Position = UDim2.fromOffset(math.floor(pos.X - spread + 0.5), math.floor(pos.Y - spread + drop + 0.5))
        shadow.Size = UDim2.fromOffset(math.floor(size.X + spread * 2 + 0.5), math.floor(size.Y + spread * 2 + 0.5))
        local shown = target.Visible and size.X > 0 and size.Y > 0
        local parent = target.Parent
        while shown and parent and parent ~= layer and parent:IsA("GuiObject") do
            shown = parent.Visible
            parent = parent.Parent
        end
        shadow.Visible = shown
    end
    for _, property in ipairs({ "AbsolutePosition", "AbsoluteSize", "Visible" }) do
        target:GetPropertyChangedSignal(property):Connect(sync)
    end
    local root = layer.Parent or layer
    local function gone()
        if shadow.Parent then shadow:Destroy() end
    end
    target.Destroying:Connect(gone)
    target.AncestryChanged:Connect(function()
        if not target:IsDescendantOf(root) then gone() else sync() end
    end)
    sync()
    return shadow
end

function Container:NextOrder()
    self._order = (self._order or 0) + 1
    return self._order
end

function Fable.NewContainer(content, tab, parent)
    local container = setmetatable({
        Content = content,
        Tab = tab,
        Parent = parent,
        Elements = {},
        _order = 0,
    }, Container)
    return container
end

-- Shows or hides an element's row, honouring both its own Visible flag and the current search.
function Fable.RefreshElement(element)
    if element.Holder then
        local shown = element.Visible ~= false and not element.SearchHidden
        element.Holder.Visible = shown
        if not shown then Fable.ClosePopupsIn(element.Holder) end
    end
end

-- Closes the open popup (dropdown list, picker, mode menu) when its anchor sits inside gui, so a list
-- never floats on alone after its element was hidden.
function Fable.ClosePopupsIn(gui)
    local current = Fable.Popup.Current
    local anchor = current and current.Anchor
    if anchor and (anchor == gui or anchor:IsDescendantOf(gui)) then Fable.Popup.Close() end
end

-- A full-width row in a container that an element draws into.
function Fable.NewRow(container, height, element)
    local holder = Box({
        Name = element and element.Type or "Row",
        Size = UDim2.new(1, 0, 0, height or 30),
        LayoutOrder = container:NextOrder(),
        Parent = container.Content,
    })
    if element then
        element.Holder = holder
        element.Container = container
        element.Visible = element.Visible ~= false
        table.insert(container.Elements, element)
        Fable.RefreshElement(element)
    end
    return holder
end

-- Shared element methods, mixed into each element type.
local ElementBase = {}
Fable.ElementBase = ElementBase

function ElementBase:SetVisible(visible)
    self.Visible = visible ~= false
    Fable.RefreshElement(self)
    if self.Container and self.Container.Tab then self.Container.Tab:_refreshBoxes() end
end

-- Stores the handler; it runs on the next change (Obsidian behaviour), not straight away.
function ElementBase:OnChanged(fn)
    self.Changed = fn
end

function Fable.Element(kind, fields)
    local element = fields or {}
    element.Type = kind
    for key, fn in pairs(ElementBase) do
        if element[key] == nil then element[key] = fn end
    end
    return element
end

-- Calls an element's callbacks and changed handlers after its value moved.
function Fable.Fire(element, ...)
    Library:SafeCallback(element.Callback, ...)
    Library:SafeCallback(element.Changed, ...)
    Library:UpdateDependencyBoxes()
end

-------------------------------------------------------------------------------------------------------
-- Tab
-------------------------------------------------------------------------------------------------------
local Tab = {}
Tab.__index = Tab

function Fable.NewTab(window, name, icon, description)
    if typeof(name) == "table" then
        icon, description, name = name.Icon, name.Description, name.Name
    end
    name = tostring(name or ("Tab " .. (#window.TabOrder + 1)))

    local tab = setmetatable({
        Name = name,
        Description = description,
        Window = window,
        Groupboxes = {},
        Tabboxes = {},
        Boxes = {},
    }, Tab)

    -- Sidebar button -----------------------------------------------------------------------------
    local button = Create("Frame", {
        Name = name,
        Size = UDim2.new(1, 0, 0, 36),
        BorderSizePixel = 0,
        BackgroundTransparency = 1,
        LayoutOrder = #window.TabOrder + 1,
        Parent = window.TabList,
    })
    Theme.Bind(button, { BackgroundColor3 = "Elevated" })
    Corner(button, 7)
    -- The active row is a small raised card: Elevated fill with the same hairline as the groupboxes.
    local rowStroke = Stroke(button, "Border", 1, 1)

    -- Every tab carries an icon: the one given, or one guessed from its name, or its initial as a
    -- last resort when icons could not be fetched.
    local resolved = Fable.ResolveIcon(icon) or (icon ~= false and Fable.ResolveIcon(Fable.GuessIcon(name))) or nil
    local iconLabel
    local tile = Create("Frame", {
        Name = "Icon",
        AnchorPoint = Vector2.new(0, 0.5),
        Position = UDim2.new(0, 6, 0.5, 0),
        Size = UDim2.fromOffset(26, 26),
        BorderSizePixel = 0,
        BackgroundTransparency = 1,
        Parent = button,
    })
    -- The icon stands on its own: no backing tile. Only its colour marks the active tab.
    if resolved then
        iconLabel = Create("ImageLabel", {
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.fromScale(0.5, 0.5),
            Size = UDim2.fromOffset(16, 16),
            BackgroundTransparency = 1,
            Parent = tile,
        })
        Fable.ApplyIcon(iconLabel, resolved)
        Theme.Bind(iconLabel, { ImageColor3 = "TextMuted" })
    else
        iconLabel = Text({
            Size = UDim2.fromScale(1, 1),
            Text = U.Initial(name),
            TextSize = 13,
            Weight = "SemiBold",
            Color = "TextMuted",
            TextXAlignment = Enum.TextXAlignment.Center,
            Parent = tile,
        })
    end
    local label = Text({
        Position = UDim2.fromOffset(42, 0),
        Size = UDim2.new(1, -50, 1, 0),
        Text = name,
        TextSize = 13,
        Weight = "Medium",
        Color = "TextMuted",
        TextTruncate = Enum.TextTruncate.AtEnd,
        Parent = button,
    })
    local hit = Hitbox(button, 2)
    local hovered, pressed = false, false

    local function paint(animate)
        local active = window.ActiveTab == tab
        local motion = Fable.Motion
        local info = animate and motion.State or motion.Instant
        local textToken = (active or hovered) and "Text" or "TextMuted"
        local iconToken = active and "AccentText" or (hovered and "Text" or "TextMuted")
        local iconProp = iconLabel:IsA("ImageLabel") and "ImageColor3" or "TextColor3"
        if animate then
            Fable.TweenBind(label, { TextColor3 = textToken }, motion.Hover)
            Fable.TweenBind(iconLabel, { [iconProp] = iconToken }, info)
        else
            Theme.Bind(label, { TextColor3 = textToken })
            Theme.Bind(iconLabel, { [iconProp] = iconToken })
        end
        -- Press: the row fills solid for a beat. (A UIScale sink would shrink the row toward its top-left
        -- corner, since the list layout pins rows by that corner.)
        local fill = (active or pressed) and 0 or (hovered and 0.5 or 1)
        local fillToken = (pressed and not active) and "Hover" or "Elevated"
        if animate then Fable.TweenBind(button, { BackgroundColor3 = fillToken }, pressed and motion.Press or motion.Hover)
        else Theme.Bind(button, { BackgroundColor3 = fillToken }) end
        Tween(button, { BackgroundTransparency = fill }, animate and (pressed and motion.Press or motion.Hover) or info)
        Tween(rowStroke, { Transparency = active and 0 or 1 }, info)
        -- The label leans 2 px right on hover, then settles back.
        Tween(label, { Position = UDim2.fromOffset((hovered and not active) and 44 or 42, 0) }, animate and motion.State or info)
    end
    tab._paint = paint
    hit.MouseEnter:Connect(function() hovered = true paint(true) end)
    hit.MouseLeave:Connect(function() hovered = false pressed = false paint(true) end)
    hit.MouseButton1Down:Connect(function() pressed = true paint(true) end)
    hit.MouseButton1Up:Connect(function() pressed = false paint(true) end)
    hit.MouseButton1Click:Connect(function() tab:Show() end)
    -- A name cut short by the sidebar's width shows in full as a tooltip.
    Tooltip.Attach(hit, function()
        local ok, fits = pcall(function() return label.TextFits end)
        if ok and fits == false then return tab.Name end
        return nil
    end)

    -- Page -----------------------------------------------------------------------------------------
    local page = Create("ScrollingFrame", {
        Name = name,
        Size = UDim2.fromScale(1, 1),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        ScrollBarThickness = 2,
        ScrollingDirection = Enum.ScrollingDirection.Y,
        CanvasSize = UDim2.new(),
        AutomaticCanvasSize = Enum.AutomaticSize.Y,
        Visible = false,
        Parent = window.Pages,
    })
    Theme.Bind(page, { ScrollBarImageColor3 = "BorderStrong" })
    Padding(page, 16, 16, 16, 16)
    List(page, 12)

    local warning = Create("Frame", {
        Name = "Warning",
        Size = UDim2.new(1, 0, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        BorderSizePixel = 0,
        Visible = false,
        LayoutOrder = 0,
        Parent = page,
    })
    Theme.Bind(warning, { BackgroundColor3 = "DangerSoft" })
    Corner(warning, 8)
    local warningStroke = Stroke(warning, "Danger", 1, 0.55)
    Padding(warning, 12, 14, 12, 14)
    List(warning, 4)
    local warningTitle = Text({
        Size = UDim2.new(1, 0, 0, 18),
        Text = "Notice",
        TextSize = 13,
        Weight = "SemiBold",
        Color = "Danger",
        TextTruncate = Enum.TextTruncate.AtEnd,
        LayoutOrder = 1,
        Parent = warning,
    })
    local warningText = Text({
        Size = UDim2.new(1, 0, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        Text = "",
        TextSize = 13,
        TextWrapped = true,
        Color = "TextMuted",
        LayoutOrder = 2,
        Parent = warning,
    })

    local columns = Box({
        Name = "Columns",
        Size = UDim2.new(1, 0, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        LayoutOrder = 1,
        Parent = page,
    })
    local function column(side)
        local frame = Box({
            Name = side,
            Position = side == "Left" and UDim2.new() or UDim2.new(0.5, 6, 0, 0),
            Size = UDim2.new(0.5, -6, 0, 0),
            AutomaticSize = Enum.AutomaticSize.Y,
            Parent = columns,
        })
        List(frame, 12)
        return frame
    end
    tab.Left, tab.Right = column("Left"), column("Right")

    tab.Button, tab.Page, tab.Columns = button, page, columns
    tab._warning = { Frame = warning, Title = warningTitle, Text = warningText, Stroke = warningStroke }

    window.Tabs[name] = tab
    table.insert(window.TabOrder, tab)
    if not window.ActiveTab then tab:Show() else paint(false) end
    return tab
end

function Tab:Show()
    local window = self.Window
    local previous = window.ActiveTab
    if previous == self then return end
    Fable.Popup.Close()
    window.ActiveTab = self
    for _, tab in ipairs(window.TabOrder) do tab.Page.Visible = tab == self end
    -- Only the two tab buttons whose state changed need repainting.
    if previous then previous._paint(true) end
    self._paint(true)
    window:_showHeader(self)
    -- The incoming page rises 8 px while its boxes fade in one after another (30 ms apart).
    self.Columns.Position = UDim2.fromOffset(0, 8)
    Tween(self.Columns, { Position = UDim2.new() }, Fable.Motion.PageRise)
    if previous then
        for index, box in ipairs(self.Boxes) do
            if box.Veil then Fable.Reveal(box.Veil, math.min(index - 1, 6) * 0.03, 0.22) end
        end
    end
    -- The search box is shared by every tab, so the page that comes in follows what it holds now,
    -- including a search cleared while another tab was showing.
    local query = window.SearchBox and window.SearchBox.Text or ""
    if query ~= "" or (self._query or "") ~= "" then self:ApplySearch(query) end
end

function Tab:UpdateWarningBox(info)
    info = info or {}
    local w = self._warning
    w.Title.Text = info.Title ~= nil and tostring(info.Title) or "Notice"
    if info.Text ~= nil then w.Text.Text = tostring(info.Text) end
    -- An empty title or body takes no room, so the box never carries a blank line and a stray gap.
    w.Title.Visible = w.Title.Text ~= ""
    w.Text.Visible = w.Text.Text ~= ""
    local normal = info.IsNormal == true
    Theme.Bind(w.Frame, { BackgroundColor3 = normal and "Elevated" or "DangerSoft" })
    Theme.Bind(w.Stroke, { Color = normal and "Border" or "Danger" })
    Theme.Bind(w.Title, { TextColor3 = normal and "Text" or "Danger" })
    w.Stroke.Transparency = normal and 0 or 0.55
    w.Frame.Visible = info.Visible ~= false
end

function Tab:SelectSection(name)
    for _, box in ipairs(self.Boxes) do
        if box.Name == name and box.Frame then
            local offset = box.Frame.AbsolutePosition.Y - self.Page.AbsolutePosition.Y
            self.Page.CanvasPosition = Vector2.new(0, math.max(0, self.Page.CanvasPosition.Y + offset - 16))
            return true
        end
    end
    return false
end

local function elementMatches(element, query)
    local text = element.Text
    if typeof(text) ~= "string" then return false end
    return string.find(string.lower(text), query, 1, true) ~= nil
end

-- Walks a container, marking elements hidden by the search. Returns whether anything matched.
local function searchContainer(container, query)
    local any = false
    for _, element in ipairs(container.Elements) do
        local match
        if element.Type == "DependencyBox" then
            match = searchContainer(element, query)
        else
            match = query == "" or elementMatches(element, query)
        end
        element.SearchHidden = not match
        Fable.RefreshElement(element)
        if match and element.Visible ~= false then any = true end
    end
    return any
end

function Tab:ApplySearch(text)
    local query = string.lower(tostring(text or ""))
    query = query:gsub("^%s+", ""):gsub("%s+$", "")
    self._query = query
    for _, box in ipairs(self.Boxes) do
        if box.IsTabbox then
            local any = false
            for _, page in ipairs(box.Tabs) do
                if searchContainer(page, query) then any = true end
            end
            box.Frame.Visible = not box.Hidden and (query == "" or any)
        else
            local nameMatch = query ~= "" and string.find(string.lower(box.Name or ""), query, 1, true) ~= nil
            local any = searchContainer(box, nameMatch and "" or query)
            -- A box hidden with SetVisible(false) stays hidden whatever the search says.
            box.Frame.Visible = not box.Hidden and (query == "" or any or nameMatch)
        end
    end
end

function Tab:_refreshBoxes()
    if self._query and self._query ~= "" then self:ApplySearch(self._query) end
end

-------------------------------------------------------------------------------------------------------
-- Veil: a cover in the surface colour that fades away, so a box's contents fade in as one piece
-- without touching any element's own transparency. It rests hidden at zero size.
-------------------------------------------------------------------------------------------------------
function Fable.Veil(host, token, radius)
    local veil = Create("Frame", {
        Name = "Veil",
        Size = UDim2.fromOffset(0, 0),
        BorderSizePixel = 0,
        BackgroundTransparency = 1,
        Visible = false,
        ZIndex = 40,
        Parent = host,
    })
    Theme.Bind(veil, { BackgroundColor3 = token or "Surface" })
    if radius and radius > 0 then Corner(veil, radius) end
    return veil
end

local veilTickets = setmetatable({}, { __mode = "k" })
function Fable.Reveal(veil, delay, duration)
    if not veil or veil.Parent == nil or Library.Unloaded then return end
    delay, duration = delay or 0, duration or 0.2
    local ticket = (veilTickets[veil] or 0) + 1
    veilTickets[veil] = ticket
    veil.Size = UDim2.fromScale(1, 1)
    -- Start from the host's own fill so a glass box doesn't flash solid while its rows fade in. A
    -- see-through holder (like a tabbox's body) has no fill of its own, so look past it.
    local host = veil.Parent
    while host and host:IsA("GuiObject") and host.BackgroundTransparency >= 1 do host = host.Parent end
    veil.BackgroundTransparency = (host and host:IsA("GuiObject")) and host.BackgroundTransparency or 0
    veil.Visible = true
    Tween(veil, { BackgroundTransparency = 1 },
        TweenInfo.new(duration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, 0, false, delay))
    task.delay(delay + duration, function()
        if veilTickets[veil] ~= ticket or veil.Parent == nil then return end
        veil.Visible = false
        veil.Size = UDim2.fromOffset(0, 0)
    end)
end

-------------------------------------------------------------------------------------------------------
-- Groupbox
-------------------------------------------------------------------------------------------------------
-- Groupboxes and tabboxes turn to glass with the window (Library:SetGlass): their fill goes
-- translucent so the game shows through, while the hairline and the text stay solid.
Fable.GlassBoxes = setmetatable({}, { __mode = "k" })
Fable.GlassBoxesOn = false
function Fable.PaintGlassBoxes(on)
    Fable.GlassBoxesOn = on and true or false
    local alpha = on and (tonumber(Theme.Get("GlassBoxTransparency")) or 0.42) or 0
    for frame in pairs(Fable.GlassBoxes) do
        if frame.Parent ~= nil then frame.BackgroundTransparency = alpha end
    end
end

local function boxFrame(tab, side, name)
    local frame = Create("Frame", {
        Name = name or "Groupbox",
        Size = UDim2.new(1, 0, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        BorderSizePixel = 0,
        LayoutOrder = #tab.Boxes + 1,
        Parent = side == "Right" and tab.Right or tab.Left,
    })
    Theme.Bind(frame, { BackgroundColor3 = "Surface" })
    Corner(frame, 8)
    Stroke(frame, "Border")
    Fable.GlassBoxes[frame] = true
    if Fable.GlassBoxesOn then
        frame.BackgroundTransparency = tonumber(Theme.Get("GlassBoxTransparency")) or 0.42
    end
    return frame
end

-- A box's control area: 14 px side insets (the same as the header title), 4 px between rows.
local function contentFrame(parent, top, bottom)
    local content = Box({
        Name = "Content",
        Size = UDim2.new(1, 0, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        Parent = parent,
    })
    local padding = Padding(content, top, 14, bottom, 14)
    local layout = List(content, 4)
    -- With no visible rows the padding folds away (and the header rule with it), so an empty box is a
    -- tidy titled card instead of a header over a blank band.
    local function fold(rule)
        local last
        local function update()
            -- Runs on every size change (each frame of the window's open animation); only an empty
            -- box becoming filled, or the reverse, changes anything.
            local empty = layout.AbsoluteContentSize.Y <= 0
            if empty == last then return end
            last = empty
            padding.PaddingTop = UDim.new(0, empty and 0 or top)
            padding.PaddingBottom = UDim.new(0, empty and 0 or bottom)
            if rule then rule.Visible = not empty end
        end
        layout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(update)
        update()
    end
    return content, fold
end

function Tab:AddGroupbox(side, name, icon)
    local frame = boxFrame(self, side, name)
    local inner = Box({ Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, Parent = frame })
    List(inner, 0)

    -- Header: 38 px, a title at the same size as the rows below it (so the box name never reads weaker
    -- than its own controls), and a hairline rule that separates it from them.
    local header = Box({ Name = "Header", Size = UDim2.new(1, 0, 0, 38), LayoutOrder = 1, Parent = inner })
    local headerInner = Box({ Size = UDim2.new(1, 0, 1, -1), Parent = header })
    Padding(headerInner, 0, 14, 0, 14)
    local image = Fable.ResolveIcon(icon)
    if image then
        local iconLabel = Create("ImageLabel", {
            AnchorPoint = Vector2.new(0, 0.5),
            Position = UDim2.new(0, 0, 0.5, 0),
            Size = UDim2.fromOffset(14, 14),
            BackgroundTransparency = 1,
            Parent = headerInner,
        })
        Fable.ApplyIcon(iconLabel, image)
        Theme.Bind(iconLabel, { ImageColor3 = "TextMuted" })
    end
    local title = Text({
        Position = UDim2.fromOffset(image and 22 or 0, 0),
        Size = UDim2.new(1, image and -22 or 0, 1, 0),
        Text = tostring(name or "Groupbox"),
        TextSize = 14,
        Weight = "SemiBold",
        TextTruncate = Enum.TextTruncate.AtEnd,
        Parent = headerInner,
    })
    local rule = Create("Frame", {
        Name = "Rule",
        AnchorPoint = Vector2.new(0, 1),
        Position = UDim2.fromScale(0, 1),
        Size = UDim2.new(1, 0, 0, 1),
        BorderSizePixel = 0,
        Parent = header,
    })
    Theme.Bind(rule, { BackgroundColor3 = "Border" })

    -- 10 px of air between the rule and the first control, 12 px under the last one.
    local content, fold = contentFrame(inner, 10, 12)
    content.LayoutOrder = 2
    fold(rule)

    local box = Fable.NewContainer(content, self)
    box.Name = tostring(name or "Groupbox")
    box.Frame = frame
    box.Veil = Fable.Veil(frame, "Surface", 8)
    box.Title = title
    box.Side = side
    box.Hidden = false
    function box:SetTitle(text)
        self.Name = tostring(text)
        title.Text = self.Name
    end
    function box:SetVisible(visible)
        self.Hidden = visible == false
        frame.Visible = not self.Hidden
        if self.Hidden then Fable.ClosePopupsIn(frame) end
        self.Tab:_refreshBoxes()
    end
    table.insert(self.Boxes, box)
    self.Groupboxes[box.Name] = box
    return box
end

function Tab:AddLeftGroupbox(name, icon) return self:AddGroupbox("Left", name, icon) end
function Tab:AddRightGroupbox(name, icon) return self:AddGroupbox("Right", name, icon) end

-------------------------------------------------------------------------------------------------------
-- Tabbox: a groupbox whose header is a segmented control switching between pages
-------------------------------------------------------------------------------------------------------
function Tab:AddTabbox(side, name)
    local frame = boxFrame(self, side, name)
    List(frame, 0)
    -- 12 px above the segmented control, 12 px below it, and the same 14 px side inset as the controls.
    local top = Box({ Name = "Top", Size = UDim2.new(1, 0, 0, 54), LayoutOrder = 1, Parent = frame })
    local segment = Create("Frame", {
        Name = "Segments",
        Position = UDim2.fromOffset(14, 12),
        Size = UDim2.new(1, -28, 0, 30),
        BorderSizePixel = 0,
        Parent = top,
    })
    Theme.Bind(segment, { BackgroundColor3 = "Background" })
    Corner(segment, 7)
    Stroke(segment, "Border")
    local pill = Create("Frame", {
        Name = "Pill",
        Position = UDim2.fromOffset(3, 3),
        Size = UDim2.new(0, 0, 1, -6),
        BorderSizePixel = 0,
        Parent = segment,
    })
    Theme.Bind(pill, { BackgroundColor3 = "Elevated" })
    Corner(pill, 4)
    Stroke(pill, "BorderStrong")
    local buttons = Box({ Size = UDim2.fromScale(1, 1), ZIndex = 2, Parent = segment })
    local buttonLayout = List(buttons, 0, Enum.FillDirection.Horizontal)
    buttonLayout.VerticalAlignment = Enum.VerticalAlignment.Center

    local body = Box({
        Name = "Body",
        Size = UDim2.new(1, 0, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        LayoutOrder = 2,
        Parent = frame,
    })

    local tabbox = {
        Name = tostring(name or "Tabbox"),
        Frame = frame,
        Tabs = {},
        IsTabbox = true,
        Active = nil,
        Owner = self,
    }

    local function layoutPill(animate)
        local count = #tabbox.Tabs
        if count == 0 then return end
        local active = tabbox.Active
        local index = U.Find(tabbox.Tabs, active) or 1
        local width = 1 / count
        for _, page in ipairs(tabbox.Tabs) do
            page.Button.Size = UDim2.new(width, 0, 1, 0)
            local token = (page == active or page._hovered) and "Text" or "TextMuted"
            if animate then Fable.TweenBind(page.Label, { TextColor3 = token }, Fable.Motion.Hover)
            else Theme.Bind(page.Label, { TextColor3 = token }) end
        end
        local goal = {
            Position = UDim2.new(width * (index - 1), 3, 0, 3),
            Size = UDim2.new(width, -6, 1, -6),
        }
        if animate then
            Tween(pill, goal, Fable.Motion.Slide)
        else
            pill.Position, pill.Size = goal.Position, goal.Size
        end
    end

    function tabbox:AddTab(tabName)
        local content, fold = contentFrame(body, 0, 12)
        fold(nil)
        content.Visible = false
        local page = Fable.NewContainer(content, tabbox.Owner)
        page.Name = tostring(tabName)
        local button = Create("TextButton", {
            Name = page.Name,
            Size = UDim2.fromScale(1, 1),
            BackgroundTransparency = 1,
            Text = "",
            AutoButtonColor = false,
            LayoutOrder = #self.Tabs + 1,
            ZIndex = 3,
            Parent = buttons,
        })
        page.Label = Text({
            Size = UDim2.fromScale(1, 1),
            Text = page.Name,
            TextSize = 13,
            Weight = "Medium",
            Color = "TextMuted",
            TextXAlignment = Enum.TextXAlignment.Center,
            TextTruncate = Enum.TextTruncate.AtEnd,
            ZIndex = 3,
            Parent = button,
        })
        page.Button = button
        function page:Show() tabbox:Select(page) end
        button.MouseButton1Click:Connect(function() tabbox:Select(page) end)
        button.MouseEnter:Connect(function() page._hovered = true layoutPill(true) end)
        button.MouseLeave:Connect(function() page._hovered = false layoutPill(true) end)
        table.insert(self.Tabs, page)
        if not self.Active then self.Active = page content.Visible = true end
        layoutPill(false)
        return page
    end

    function tabbox:Select(page)
        if self.Active == page then return end
        if self.Active then
            self.Active.Content.Visible = false
            Fable.ClosePopupsIn(self.Active.Content)
        end
        self.Active = page
        page.Content.Visible = true
        layoutPill(true)
        Fable.Reveal(tabbox.Veil, 0, 0.18)
    end

    tabbox.Hidden = false
    function tabbox:SetVisible(visible)
        self.Hidden = visible == false
        frame.Visible = not self.Hidden
        if self.Hidden then Fable.ClosePopupsIn(frame) end
        self.Owner:_refreshBoxes()
    end

    tabbox.Veil = Fable.Veil(body, "Surface", 8)
    table.insert(self.Boxes, tabbox)
    self.Tabboxes[tabbox.Name] = tabbox
    return tabbox
end

function Tab:AddLeftTabbox(name) return self:AddTabbox("Left", name) end
function Tab:AddRightTabbox(name) return self:AddTabbox("Right", name) end

-------------------------------------------------------------------------------------------------------
-- Dependency box: a nested container shown only while its conditions hold
-------------------------------------------------------------------------------------------------------
function Container:AddDependencyBox()
    local frame = Box({
        Name = "DependencyBox",
        Size = UDim2.new(1, 0, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        LayoutOrder = self:NextOrder(),
        Parent = self.Content,
    })
    local depLayout = List(frame, 4)

    local box = Fable.NewContainer(frame, self.Tab, self)
    box.Type = "DependencyBox"
    box.Holder = frame
    box.Visible = true
    box.Dependencies = {}
    box.Container = self
    table.insert(self.Elements, box)

    function box:SetupDependencies(dependencies)
        -- A missing element (a typo'd Toggles.X) is skipped with a warning instead of breaking the script.
        local kept = {}
        for index, dependency in ipairs(typeof(dependencies) == "table" and dependencies or {}) do
            if typeof(dependency) ~= "table" or typeof(dependency[1]) ~= "table" then
                warn("[FableUI] SetupDependencies: dependency " .. index .. " has no element, skipped")
            else
                table.insert(kept, dependency)
            end
        end
        self.Dependencies = kept
        self:Update()
    end

    function box:Update()
        local visible = true
        for _, dependency in ipairs(self.Dependencies) do
            local element, wanted = dependency[1], dependency[2]
            local value = element.Value
            if element.Type == "Dropdown" and element.Multi and typeof(value) == "table" then
                if value[wanted] ~= true then visible = false break end
            elseif value ~= wanted then
                visible = false
                break
            end
        end
        -- A parent dependency box that is hidden hides everything nested in it.
        local parent = self.Parent
        if parent and parent.Type == "DependencyBox" and parent.Visible == false then visible = false end
        local was = self.Visible
        if was == visible and self._shown ~= nil then return end
        self.Visible = visible
        self._shown = visible
        Fable.RefreshElement(self)
        self:_motion(was, visible)
        -- Nested boxes depend on this one, so they re-evaluate whenever it flips (a script may set up
        -- the inner box first, while this one still read as shown).
        if was ~= visible then self:_updateNested() end
    end

    function box:_updateNested()
        for _, element in ipairs(self.Elements) do
            if element.Type == "DependencyBox" and element.Update then element:Update() end
        end
    end

    -- Opening a dependency box unfolds it: the height grows from 0 to its contents (clipped meanwhile),
    -- then hands back to automatic sizing. Hiding is immediate so the layout never lags behind.
    local expandTicket = 0
    local function settle()
        frame.AutomaticSize = Enum.AutomaticSize.Y
        frame.ClipsDescendants = false
        frame.Size = UDim2.new(1, 0, 0, 0)
    end
    function box:_motion(was, visible)
        if was == visible then return end
        expandTicket = expandTicket + 1
        if not visible or Library.Unloaded or not frame.Visible then settle() return end
        local ticket = expandTicket
        frame.AutomaticSize = Enum.AutomaticSize.None
        frame.ClipsDescendants = true
        frame.Size = UDim2.new(1, 0, 0, 0)
        -- One frame later the layout has measured the contents. U.Once keeps Library.Signals from
        -- collecting a dead connection every time a box opens.
        U.Once(RunService.Heartbeat, function()
            if ticket ~= expandTicket or Library.Unloaded or frame.Parent == nil then return end
            local height = math.floor(depLayout.AbsoluteContentSize.Y / Library.DPIScale + 0.5)
            if height <= 0 then settle() return end
            Tween(frame, { Size = UDim2.new(1, 0, 0, height) }, Fable.Motion.State)
            task.delay(Fable.Motion.State.Time, function()
                if ticket == expandTicket and frame.Parent then settle() end
            end)
        end)
    end

    function box:SetVisible(visible)
        local was = self.Visible
        self.Visible = visible ~= false
        Fable.RefreshElement(self)
        self:_motion(was, self.Visible)
        if was ~= self.Visible then self:_updateNested() end
    end

    table.insert(Library.DependencyBoxes, box)
    return box
end

function Container:AddDependencyGroupbox()
    return self:AddDependencyBox()
end

function Library:UpdateDependencyBoxes()
    for _, box in ipairs(self.DependencyBoxes) do
        box:Update()
    end
end
