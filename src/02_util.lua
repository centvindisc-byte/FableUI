-------------------------------------------------------------------------------------------------------
-- Utilities: instance construction, fonts, motion, text measurement
-------------------------------------------------------------------------------------------------------
local U = {}
Fable.U = U

-- Builder Sans is Roblox's own UI typeface: neutral, tight and very legible at small sizes.
local BUILDER = "rbxasset://fonts/families/BuilderSans.json"
Fable.Fonts = {
    Family = BUILDER,
    -- Every weight renders Bold: the owner wants all text bold and easy to read.
    Regular = Font.new(BUILDER, Enum.FontWeight.Bold),
    Medium = Font.new(BUILDER, Enum.FontWeight.Bold),
    SemiBold = Font.new(BUILDER, Enum.FontWeight.Bold),
    Bold = Font.new(BUILDER, Enum.FontWeight.Bold),
    Mono = Font.fromEnum(Enum.Font.RobotoMono),
}
-- Every label records which weight it uses so Library:SetFont can re-skin the whole interface.
Fable.FontRegistry = setmetatable({}, { __mode = "k" })
-- Called after Library:SetFont, for layouts that depend on text width.
Fable.FontListeners = {}

function U.SetFamily(family)
    local fonts = Fable.Fonts
    fonts.Family = family
    fonts.Regular = Font.new(family, Enum.FontWeight.Bold)
    fonts.Medium = Font.new(family, Enum.FontWeight.Bold)
    fonts.SemiBold = Font.new(family, Enum.FontWeight.Bold)
    fonts.Bold = Font.new(family, Enum.FontWeight.Bold)
    for label, weight in pairs(Fable.FontRegistry) do
        if label.Parent ~= nil and weight ~= "Mono" then
            label.FontFace = fonts[weight]
        end
    end
end

-- Create("Frame", { Size = ..., Parent = ... }, { children }). Parent is applied last so the instance
-- is fully configured before it enters the tree.
function U.Create(class, props, children)
    local instance = Instance.new(class)
    local parent
    if props then
        for key, value in pairs(props) do
            if key == "Parent" then
                parent = value
            else
                instance[key] = value
            end
        end
    end
    if children then
        for _, child in ipairs(children) do child.Parent = instance end
    end
    if parent then instance.Parent = parent end
    return instance
end

-- A frame with no fill and no border: the building block for layout-only containers.
function U.Box(props)
    props = props or {}
    if props.BackgroundTransparency == nil then props.BackgroundTransparency = 1 end
    if props.BorderSizePixel == nil then props.BorderSizePixel = 0 end
    return U.Create("Frame", props)
end

function U.Corner(parent, radius)
    return U.Create("UICorner", { CornerRadius = UDim.new(0, radius or 6), Parent = parent })
end

function U.Stroke(parent, token, thickness, transparency)
    local stroke = U.Create("UIStroke", {
        Thickness = thickness or 1,
        Transparency = transparency or 0,
        ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
        Parent = parent,
    })
    Theme.Bind(stroke, { Color = token or "Border" })
    return stroke
end

function U.Padding(parent, top, right, bottom, left)
    right = right or top
    bottom = bottom or top
    left = left or right
    return U.Create("UIPadding", {
        PaddingTop = UDim.new(0, top), PaddingRight = UDim.new(0, right),
        PaddingBottom = UDim.new(0, bottom), PaddingLeft = UDim.new(0, left),
        Parent = parent,
    })
end

function U.List(parent, padding, direction, align)
    return U.Create("UIListLayout", {
        Padding = UDim.new(0, padding or 0),
        FillDirection = direction or Enum.FillDirection.Vertical,
        HorizontalAlignment = align or Enum.HorizontalAlignment.Left,
        SortOrder = Enum.SortOrder.LayoutOrder,
        Parent = parent,
    })
end

-- A text label bound to the theme and the font registry.
function U.Text(props)
    local weight = props.Weight or "Regular"
    local token = props.Color or "Text"
    props.Weight = nil
    props.Color = nil
    if props.BackgroundTransparency == nil then props.BackgroundTransparency = 1 end
    if props.BorderSizePixel == nil then props.BorderSizePixel = 0 end
    props.FontFace = Fable.Fonts[weight]
    -- One size up from the design sizes so text reads clearly in game.
    props.TextSize = (props.TextSize or 14) + 1
    if props.TextXAlignment == nil then props.TextXAlignment = Enum.TextXAlignment.Left end
    if props.RichText == nil then props.RichText = true end
    local class = props.Class or "TextLabel"
    props.Class = nil
    local label = U.Create(class, props)
    Fable.FontRegistry[label] = weight
    Theme.Bind(label, { TextColor3 = token })
    return label
end

-- An invisible button laid over a region: input without any default Roblox button visuals.
function U.Hitbox(parent, zindex)
    return U.Create("TextButton", {
        Size = UDim2.fromScale(1, 1),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        Text = "",
        AutoButtonColor = false,
        ZIndex = zindex or 1,
        Parent = parent,
    })
end

local EASE = {
    Fast = TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
    Base = TweenInfo.new(0.2, Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
}
U.Ease = EASE

function U.Tween(instance, goals, info)
    if typeof(info) == "string" then info = EASE[info] end
    local tween = TweenService:Create(instance, info or EASE.Base, goals)
    tween:Play()
    return tween
end

-- Measured widths are kept (GetTextBoundsAsync can yield), keyed by text, size and font; the cache
-- starts over once it holds a few hundred entries.
local widthCache, widthCount = {}, 0
function U.TextWidth(text, size, font)
    font = font or Fable.Fonts.Medium
    local key
    pcall(function() key = tostring(text) .. "\0" .. tostring(size) .. "\0" .. font.Family .. "\0" .. tostring(font.Weight) .. "\0" .. tostring(font.Style) end)
    if key and widthCache[key] then return widthCache[key] end
    local width, measured = U.MeasureText(text, size, font)
    -- Only a real measurement is kept, never the rough fallback.
    if key and measured then
        if widthCount >= 400 then widthCache, widthCount = {}, 0 end
        widthCache[key] = width
        widthCount = widthCount + 1
    end
    return width
end

function U.MeasureText(text, size, font)
    local ok, bounds = pcall(function()
        local params = Instance.new("GetTextBoundsParams")
        params.Text = text
        params.Size = size
        params.Font = font or Fable.Fonts.Medium
        params.Width = 10000
        return TextService:GetTextBoundsAsync(params)
    end)
    if ok and bounds then return bounds.X, true end
    return #tostring(text) * size * 0.52, false
end

function U.Round(value, places)
    local mult = 10 ^ (places or 0)
    return math.floor(value * mult + 0.5) / mult
end

function U.Clamp(value, low, high)
    if value < low then return low end
    if value > high then return high end
    return value
end

function U.FormatNumber(value, places)
    places = places or 0
    if places <= 0 then return tostring(math.floor(value + 0.5)) end
    local text = string.format("%." .. places .. "f", value)
    return text
end

function U.Find(list, value)
    for index, item in ipairs(list) do
        if item == value then return index end
    end
    return nil
end

function U.Connect(signal, fn)
    local connection = signal:Connect(fn)
    table.insert(Library.Signals, connection)
    return connection
end

-- Connects fn for a single firing. The connection is tracked (so Unload still cuts it if it never
-- fires) and drops out of Library.Signals once it has run, so repeated use never piles up.
-- Disconnects a tracked connection and takes it out of Library.Signals.
function U.Drop(connection)
    if not connection then return end
    connection:Disconnect()
    local index = U.Find(Library.Signals, connection)
    if index then table.remove(Library.Signals, index) end
end

function U.Once(signal, fn)
    local connection
    connection = signal:Connect(function(...)
        U.Drop(connection)
        fn(...)
    end)
    table.insert(Library.Signals, connection)
    return connection
end

function U.MouseLocation()
    return UserInputService:GetMouseLocation()
end

function U.IsPointer(input)
    return input.UserInputType == Enum.UserInputType.MouseButton1
        or input.UserInputType == Enum.UserInputType.Touch
end

-- The first character of text, whole (a letter like "É" or an emoji is several bytes), upper-cased
-- when it is a plain ASCII letter. Used for the one-letter badges.
function U.Initial(text)
    local first = string.match(tostring(text or ""), "^[%z\1-\127\194-\244][\128-\191]*") or ""
    if #first == 1 then first = string.upper(first) end
    return first
end

-- During a drag only the finger that started it counts (a thumb on the movement stick must not
-- move or end it); a mouse always counts. first is the InputObject that began the drag.
function U.SameTouch(first, input)
    return input.UserInputType ~= Enum.UserInputType.Touch or input == first
end

function U.IsMove(input)
    return input.UserInputType == Enum.UserInputType.MouseMovement
        or input.UserInputType == Enum.UserInputType.Touch
end

-- True when the point (screen pixels) lies inside a GuiObject's on-screen rectangle.
function U.Inside(gui, point)
    local pos, size = gui.AbsolutePosition, gui.AbsoluteSize
    return point.X >= pos.X and point.X <= pos.X + size.X and point.Y >= pos.Y and point.Y <= pos.Y + size.Y
end

-- Hover/press feedback for a filled control: background fades between three theme tokens (0.12 s for
-- hover, 0.08 s for press). The first paint snaps, so a control never fades in on creation.
function U.HoverFill(target, hitbox, tokens, isEnabled)
    tokens = tokens or {}
    local rest, hover, pressed = tokens[1] or "Elevated", tokens[2] or "Hover", tokens[3] or "Pressed"
    local state = { Hovered = false, Pressed = false }
    local function paint(animate)
        local token = rest
        if not isEnabled or isEnabled() then
            if state.Pressed then token = pressed elseif state.Hovered then token = hover end
        end
        if animate and Fable.TweenBind and Fable.Motion then
            Fable.TweenBind(target, { BackgroundColor3 = token }, state.Pressed and Fable.Motion.Press or Fable.Motion.Hover)
        else
            Theme.Bind(target, { BackgroundColor3 = token })
        end
    end
    hitbox.MouseEnter:Connect(function() state.Hovered = true paint(true) end)
    hitbox.MouseLeave:Connect(function() state.Hovered = false state.Pressed = false paint(true) end)
    hitbox.MouseButton1Down:Connect(function() state.Pressed = true paint(true) end)
    hitbox.MouseButton1Up:Connect(function() state.Pressed = false paint(true) end)
    paint(false)
    state.Paint = function() paint(false) end
    return state
end

-- Chevron drawn from two thin rotated bars, so it never depends on an image asset loading.
function U.Chevron(parent, size, token)
    size = size or 8
    local holder = U.Box({ Size = UDim2.fromOffset(size + 2, size + 2), Parent = parent })
    local length = math.floor(size * 0.72 + 0.5)
    for index, rotation in ipairs({ 45, -45 }) do
        local bar = U.Create("Frame", {
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.new(0.5, (index == 1 and -1 or 1) * math.floor(length * 0.34 + 0.5), 0.5, 0),
            Size = UDim2.fromOffset(length, 2),
            Rotation = rotation,
            BorderSizePixel = 0,
            Parent = holder,
        })
        U.Corner(bar, 1)
        Theme.Bind(bar, { BackgroundColor3 = token or "TextMuted" })
    end
    return holder
end

-- Check mark drawn from two bars, as above. The tick runs (1,5) -> (5,9) -> (11,1) inside a 12x10 box;
-- both legs are centred on whole pixels with even lengths, so every offset is a whole number and the
-- mark renders crisp. The long leg runs 1 px past the joint to close the elbow without a notch.
function U.Check(parent, token)
    local holder = U.Box({
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5),
        Size = UDim2.fromOffset(12, 10),
        Parent = parent,
    })
    local short = U.Create("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromOffset(3, 7),
        Size = UDim2.fromOffset(6, 2),
        Rotation = 45,
        BorderSizePixel = 0,
        Parent = holder,
    })
    local long = U.Create("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromOffset(8, 5),
        Size = UDim2.fromOffset(12, 2),
        Rotation = -53,
        BorderSizePixel = 0,
        Parent = holder,
    })
    U.Corner(short, 1)
    U.Corner(long, 1)
    Theme.Bind(short, { BackgroundColor3 = token or "OnAccent" })
    Theme.Bind(long, { BackgroundColor3 = token or "OnAccent" })
    return holder
end

-- Soft drop shadow: a blurred 9-slice image behind a panel. Purely cosmetic; if the asset is
-- unavailable the panel simply has no shadow.
local SHADOW_IMAGE = "rbxassetid://6014261993"
function U.Shadow(parent, spread, zindex)
    spread = spread or 28
    local shadow = U.Create("ImageLabel", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0.5, 0, 0.5, 6),
        Size = UDim2.new(1, spread * 2, 1, spread * 2),
        BackgroundTransparency = 1,
        Image = SHADOW_IMAGE,
        ScaleType = Enum.ScaleType.Slice,
        SliceCenter = Rect.new(49, 49, 450, 450),
        ImageTransparency = Theme.Tokens.ShadowTransparency,
        ZIndex = zindex or 0,
        Parent = parent,
    })
    Theme.Bind(shadow, { ImageColor3 = "Shadow", ImageTransparency = "ShadowTransparency" })
    return shadow
end

-- Drag a frame by a handle. Positions are kept in offset so the window stays where it was put.
function U.Draggable(frame, handle, onMove)
    local dragging, startPoint, startPos, first
    handle.InputBegan:Connect(function(input)
        if not U.IsPointer(input) then return end
        dragging, first = true, input
        startPoint = Vector2.new(input.Position.X, input.Position.Y)
        startPos = frame.Position
    end)
    U.Connect(UserInputService.InputChanged, function(input)
        if not dragging or not U.IsMove(input) or not U.SameTouch(first, input) then return end
        local scale = Library.DPIScale
        local delta = (Vector2.new(input.Position.X, input.Position.Y) - startPoint) / scale
        -- Whole-pixel offsets only: a fractional position blurs every label inside the frame.
        frame.Position = UDim2.new(startPos.X.Scale, math.floor(startPos.X.Offset + delta.X + 0.5),
            startPos.Y.Scale, math.floor(startPos.Y.Offset + delta.Y + 0.5))
        if onMove then onMove() end
    end)
    U.Connect(UserInputService.InputEnded, function(input)
        if U.IsPointer(input) and U.SameTouch(first, input) then dragging, first = false, nil end
    end)
end
