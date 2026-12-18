-------------------------------------------------------------------------------------------------------
-- FableUI test harness: a strict mock of the slice of Roblox (and executor) API the library touches.
--
-- Loaded by tests/run.py into a plain Lua 5.1 runtime (lupa). It returns a factory; the factory takes
-- a `host` table of Python helpers (json, repo file access) and returns `M`, the harness API.
--
-- Strictness is the point: unknown properties, wrong value types, unknown enum items, unknown services
-- and unknown globals all raise errors that point at the library line that caused them.
-------------------------------------------------------------------------------------------------------
return function(host)

local M = {
    errors = {},      -- errors raised inside signal handlers / spawned threads (real failures)
    warnings = {},    -- warn() output
    prints = {},      -- print() output
    swallowed = {},   -- errors caught by a pcall inside library code
    lints = {},       -- suspicious-but-legal things (parenting, fractional offsets, ...)
    optionalReads = {},
    httpLog = {},
    deferredEvents = false, -- true = Roblox "Deferred" SignalBehavior
    -- Opt-in fidelity switches (off by default so the main suite keeps its behaviour; tests/edge.lua
    -- turns them on): os.clock follows virtual time, UIScale scales geometry (AbsoluteSize/Position,
    -- hit tests), and a focused TextBox loses focus when it is destroyed or another GUI is pressed.
    virtualClock = false,
    scaleGeometry = false,
    strictFocus = false,
}

local MOCK_SOURCE = "=mock_roblox.lua"
local rawtype = type
local unpack = unpack
local DATA = setmetatable({}, { __mode = "k" })
local TYPE = setmetatable({}, { __mode = "k" })

local function packn(...) return { n = select("#", ...), ... } end

-------------------------------------------------------------------------------------------------------
-- Error helpers: point errors at the first stack frame outside this file.
-------------------------------------------------------------------------------------------------------
local function frames(max, startLevel)
    local out = {}
    local level = startLevel or 3
    while #out < (max or 1) do
        local info = debug.getinfo(level, "Sl")
        if not info then break end
        if info.what ~= "C" and info.source ~= MOCK_SOURCE then
            table.insert(out, (info.short_src or "?") .. ":" .. tostring(info.currentline or 0))
        end
        level = level + 1
    end
    return out
end

local function callerLocation()
    return frames(1, 4)[1] or "?"
end

local function fail(msg)
    error(callerLocation() .. ": " .. msg, 0)
end

local lintSeen = {}
local function lint(kind, msg)
    local trace = frames(4, 3)
    local key = kind .. "|" .. (trace[1] or msg)
    if lintSeen[key] then lintSeen[key].count = lintSeen[key].count + 1 return end
    local entry = { kind = kind, msg = msg, trace = table.concat(trace, " < "), count = 1 }
    lintSeen[key] = entry
    table.insert(M.lints, entry)
end

local function typeof(v)
    local t = rawtype(v)
    if t == "table" or t == "userdata" then return TYPE[v] or t end
    return t
end
M.typeof = typeof

local function num(v, fname, index)
    if v == nil then return 0 end
    if rawtype(v) == "number" then return v end
    if rawtype(v) == "string" and tonumber(v) then return tonumber(v) end
    fail(string.format("invalid argument #%d to '%s' (number expected, got %s)", index, fname, typeof(v)))
end

-------------------------------------------------------------------------------------------------------
-- Datatypes
-------------------------------------------------------------------------------------------------------
local function datatype(name, methods, getters, meta, writable)
    local mt = {}
    mt.__index = function(self, key)
        local d = DATA[self]
        local v = d[key]
        if v ~= nil then return v end
        local m = methods[key]
        if m ~= nil then return m end
        local g = getters[key]
        if g then return g(d, self) end
        fail(tostring(key) .. " is not a valid member of " .. name)
    end
    mt.__newindex = function(self, key, value)
        if writable and writable[key] then
            DATA[self][key] = writable[key](value)
            return
        end
        fail(tostring(key) .. " cannot be assigned to")
    end
    mt.__metatable = "The metatable is locked"
    for k, f in pairs(meta) do mt[k] = f end
    return function(fields)
        local o = setmetatable({}, mt)
        DATA[o] = fields
        TYPE[o] = name
        return o
    end
end

local function expect(v, tname, fname, index)
    if typeof(v) ~= tname then
        fail(string.format("invalid argument #%d to '%s' (%s expected, got %s)", index, fname, tname, typeof(v)))
    end
    return DATA[v]
end

-- Vector2 / Vector3 ------------------------------------------------------------------------------
local Vector2, Vector3 = {}, {}
local newV2, newV3
local v2methods, v3methods = {}, {}
local function v2(x, y) return newV2({ X = x, Y = y }) end
local function v3(x, y, z) return newV3({ X = x, Y = y, Z = z }) end
local function v2arith(op)
    return function(a, b)
        local ta, tb = typeof(a), typeof(b)
        if ta == "Vector2" and tb == "Vector2" then return v2(op(DATA[a].X, DATA[b].X), op(DATA[a].Y, DATA[b].Y)) end
        if ta == "Vector2" and tb == "number" then return v2(op(DATA[a].X, b), op(DATA[a].Y, b)) end
        if ta == "number" and tb == "Vector2" then return v2(op(a, DATA[b].X), op(a, DATA[b].Y)) end
        fail("invalid argument #2 (Vector2 expected, got " .. (ta == "Vector2" and tb or ta) .. ")")
    end
end
newV2 = datatype("Vector2", v2methods, {
    Magnitude = function(d) return math.sqrt(d.X * d.X + d.Y * d.Y) end,
    Unit = function(d) local m = math.sqrt(d.X * d.X + d.Y * d.Y) if m == 0 then return v2(0, 0) end return v2(d.X / m, d.Y / m) end,
}, {
    __add = v2arith(function(a, b) return a + b end),
    __sub = v2arith(function(a, b) return a - b end),
    __mul = v2arith(function(a, b) return a * b end),
    __div = v2arith(function(a, b) return a / b end),
    __unm = function(a) return v2(-DATA[a].X, -DATA[a].Y) end,
    __eq = function(a, b) return DATA[a].X == DATA[b].X and DATA[a].Y == DATA[b].Y end,
    __tostring = function(a) return DATA[a].X .. ", " .. DATA[a].Y end,
})
function Vector2.new(x, y) return v2(num(x, "new", 1), num(y, "new", 2)) end
Vector2.zero, Vector2.one, Vector2.xAxis, Vector2.yAxis = v2(0, 0), v2(1, 1), v2(1, 0), v2(0, 1)
function v2methods.Lerp(self, goal, alpha)
    local a, b = expect(self, "Vector2", "Lerp", 0), expect(goal, "Vector2", "Lerp", 1)
    alpha = num(alpha, "Lerp", 2)
    return v2(a.X + (b.X - a.X) * alpha, a.Y + (b.Y - a.Y) * alpha)
end
function v2methods.Dot(self, other) local a, b = expect(self, "Vector2", "Dot", 0), expect(other, "Vector2", "Dot", 1) return a.X * b.X + a.Y * b.Y end
function v2methods.Abs(self) local a = expect(self, "Vector2", "Abs", 0) return v2(math.abs(a.X), math.abs(a.Y)) end
function v2methods.Max(self, o) local a, b = DATA[self], expect(o, "Vector2", "Max", 1) return v2(math.max(a.X, b.X), math.max(a.Y, b.Y)) end
function v2methods.Min(self, o) local a, b = DATA[self], expect(o, "Vector2", "Min", 1) return v2(math.min(a.X, b.X), math.min(a.Y, b.Y)) end
function v2methods.Floor(self) local a = DATA[self] return v2(math.floor(a.X), math.floor(a.Y)) end
function v2methods.Ceil(self) local a = DATA[self] return v2(math.ceil(a.X), math.ceil(a.Y)) end

local function v3arith(op)
    return function(a, b)
        local ta, tb = typeof(a), typeof(b)
        if ta == "Vector3" and tb == "Vector3" then return v3(op(DATA[a].X, DATA[b].X), op(DATA[a].Y, DATA[b].Y), op(DATA[a].Z, DATA[b].Z)) end
        if ta == "Vector3" and tb == "number" then return v3(op(DATA[a].X, b), op(DATA[a].Y, b), op(DATA[a].Z, b)) end
        if ta == "number" and tb == "Vector3" then return v3(op(a, DATA[b].X), op(a, DATA[b].Y), op(a, DATA[b].Z)) end
        fail("invalid argument #2 (Vector3 expected, got " .. (ta == "Vector3" and tb or ta) .. ")")
    end
end
newV3 = datatype("Vector3", v3methods, {
    Magnitude = function(d) return math.sqrt(d.X * d.X + d.Y * d.Y + d.Z * d.Z) end,
}, {
    __add = v3arith(function(a, b) return a + b end),
    __sub = v3arith(function(a, b) return a - b end),
    __mul = v3arith(function(a, b) return a * b end),
    __div = v3arith(function(a, b) return a / b end),
    __unm = function(a) return v3(-DATA[a].X, -DATA[a].Y, -DATA[a].Z) end,
    __eq = function(a, b) return DATA[a].X == DATA[b].X and DATA[a].Y == DATA[b].Y and DATA[a].Z == DATA[b].Z end,
    __tostring = function(a) return DATA[a].X .. ", " .. DATA[a].Y .. ", " .. DATA[a].Z end,
})
function Vector3.new(x, y, z) return v3(num(x, "new", 1), num(y, "new", 2), num(z, "new", 3)) end
Vector3.zero, Vector3.one = v3(0, 0, 0), v3(1, 1, 1)

-- UDim / UDim2 -----------------------------------------------------------------------------------
local UDim, UDim2 = {}, {}
local newUDim, newUDim2
local function checkOffset(v, fname)
    if v ~= math.floor(v) then
        lint("fractional-offset", string.format("%s offset %s is fractional; Roblox stores UDim offsets as integers", fname, tostring(v)))
    end
    return v
end
local function udim(s, o) return newUDim({ Scale = s, Offset = o }) end
newUDim = datatype("UDim", {}, {}, {
    __add = function(a, b) expect(b, "UDim", "+", 2) return udim(DATA[a].Scale + DATA[b].Scale, DATA[a].Offset + DATA[b].Offset) end,
    __sub = function(a, b) expect(b, "UDim", "-", 2) return udim(DATA[a].Scale - DATA[b].Scale, DATA[a].Offset - DATA[b].Offset) end,
    __unm = function(a) return udim(-DATA[a].Scale, -DATA[a].Offset) end,
    __eq = function(a, b) return DATA[a].Scale == DATA[b].Scale and DATA[a].Offset == DATA[b].Offset end,
    __tostring = function(a) return DATA[a].Scale .. ", " .. DATA[a].Offset end,
})
function UDim.new(s, o) return udim(num(s, "new", 1), checkOffset(num(o, "new", 2), "UDim.new")) end

local udim2methods = {}
local function udim2(xs, xo, ys, yo) return newUDim2({ X = udim(xs, xo), Y = udim(ys, yo) }) end
newUDim2 = datatype("UDim2", udim2methods, {
    Width = function(d) return d.X end,
    Height = function(d) return d.Y end,
}, {
    __add = function(a, b)
        expect(b, "UDim2", "+", 2)
        return newUDim2({ X = DATA[a].X + DATA[b].X, Y = DATA[a].Y + DATA[b].Y })
    end,
    __sub = function(a, b)
        expect(b, "UDim2", "-", 2)
        return newUDim2({ X = DATA[a].X - DATA[b].X, Y = DATA[a].Y - DATA[b].Y })
    end,
    __unm = function(a) return newUDim2({ X = -DATA[a].X, Y = -DATA[a].Y }) end,
    __eq = function(a, b) return DATA[a].X == DATA[b].X and DATA[a].Y == DATA[b].Y end,
    __tostring = function(a) return "{" .. tostring(DATA[a].X) .. "}, {" .. tostring(DATA[a].Y) .. "}" end,
})
function UDim2.new(a, b, c, d)
    if typeof(a) == "UDim" then
        expect(b, "UDim", "new", 2)
        return newUDim2({ X = a, Y = b })
    end
    return udim2(num(a, "new", 1), checkOffset(num(b, "new", 2), "UDim2.new"), num(c, "new", 3), checkOffset(num(d, "new", 4), "UDim2.new"))
end
function UDim2.fromOffset(x, y) return udim2(0, checkOffset(num(x, "fromOffset", 1), "UDim2.fromOffset"), 0, checkOffset(num(y, "fromOffset", 2), "UDim2.fromOffset")) end
function UDim2.fromScale(x, y) return udim2(num(x, "fromScale", 1), 0, num(y, "fromScale", 2), 0) end
function udim2methods.Lerp(self, goal, alpha)
    local a, b = expect(self, "UDim2", "Lerp", 0), expect(goal, "UDim2", "Lerp", 1)
    alpha = num(alpha, "Lerp", 2)
    local function l(x, y) return x + (y - x) * alpha end
    return udim2(l(DATA[a.X].Scale, DATA[b.X].Scale), l(DATA[a.X].Offset, DATA[b.X].Offset),
        l(DATA[a.Y].Scale, DATA[b.Y].Scale), l(DATA[a.Y].Offset, DATA[b.Y].Offset))
end

-- Rect -------------------------------------------------------------------------------------------
local Rect = {}
local newRect = datatype("Rect", {}, {
    Width = function(d) return DATA[d.Max].X - DATA[d.Min].X end,
    Height = function(d) return DATA[d.Max].Y - DATA[d.Min].Y end,
}, {
    __eq = function(a, b) return DATA[a].Min == DATA[b].Min and DATA[a].Max == DATA[b].Max end,
    __tostring = function(a) return tostring(DATA[a].Min) .. ", " .. tostring(DATA[a].Max) end,
})
function Rect.new(a, b, c, d)
    if typeof(a) == "Vector2" then
        expect(b, "Vector2", "new", 2)
        return newRect({ Min = a, Max = b })
    end
    return newRect({ Min = v2(num(a, "new", 1), num(b, "new", 2)), Max = v2(num(c, "new", 3), num(d, "new", 4)) })
end

-- Color3 -----------------------------------------------------------------------------------------
local Color3 = {}
local colorMethods = {}
local newColor = datatype("Color3", colorMethods, {}, {
    __eq = function(a, b) local x, y = DATA[a], DATA[b] return x.R == y.R and x.G == y.G and x.B == y.B end,
    __tostring = function(a) local d = DATA[a] return d.R .. ", " .. d.G .. ", " .. d.B end,
})
local function color(r, g, b) return newColor({ R = r, G = g, B = b }) end
function Color3.new(r, g, b) return color(num(r, "new", 1), num(g, "new", 2), num(b, "new", 3)) end
function Color3.fromRGB(r, g, b) return color(num(r, "fromRGB", 1) / 255, num(g, "fromRGB", 2) / 255, num(b, "fromRGB", 3) / 255) end
local function hsv2rgb(h, s, v)
    h = h % 1
    local i = math.floor(h * 6)
    local f = h * 6 - i
    local p, q, t = v * (1 - s), v * (1 - f * s), v * (1 - (1 - f) * s)
    i = i % 6
    if i == 0 then return v, t, p elseif i == 1 then return q, v, p elseif i == 2 then return p, v, t
    elseif i == 3 then return p, q, v elseif i == 4 then return t, p, v else return v, p, q end
end
local function rgb2hsv(r, g, b)
    local max, min = math.max(r, g, b), math.min(r, g, b)
    local d = max - min
    local h = 0
    if d ~= 0 then
        if max == r then h = ((g - b) / d) % 6
        elseif max == g then h = (b - r) / d + 2
        else h = (r - g) / d + 4 end
        h = h / 6
    end
    local s = max == 0 and 0 or d / max
    return h, s, max
end
function Color3.fromHSV(h, s, v)
    return color(hsv2rgb(num(h, "fromHSV", 1), num(s, "fromHSV", 2), num(v, "fromHSV", 3)))
end
function Color3.toHSV(c) local d = expect(c, "Color3", "toHSV", 1) return rgb2hsv(d.R, d.G, d.B) end
function Color3.fromHex(hex)
    if rawtype(hex) ~= "string" then fail("invalid argument #1 to 'fromHex' (string expected, got " .. typeof(hex) .. ")") end
    local s = hex:gsub("^#", "")
    if #s == 3 then s = s:sub(1, 1):rep(2) .. s:sub(2, 2):rep(2) .. s:sub(3, 3):rep(2) end
    if #s ~= 6 or s:find("[^%x]") then fail("Unable to convert characters to hex value") end
    return color(tonumber(s:sub(1, 2), 16) / 255, tonumber(s:sub(3, 4), 16) / 255, tonumber(s:sub(5, 6), 16) / 255)
end
function colorMethods.Lerp(self, goal, alpha)
    local a, b = expect(self, "Color3", "Lerp", 0), expect(goal, "Color3", "Lerp", 1)
    alpha = num(alpha, "Lerp", 2)
    return color(a.R + (b.R - a.R) * alpha, a.G + (b.G - a.G) * alpha, a.B + (b.B - a.B) * alpha)
end
function colorMethods.ToHSV(self) local d = expect(self, "Color3", "ToHSV", 0) return rgb2hsv(d.R, d.G, d.B) end
function colorMethods.ToHex(self)
    local d = expect(self, "Color3", "ToHex", 0)
    local function c(x) return math.max(0, math.min(255, math.floor(x * 255 + 0.5))) end
    return string.format("%02X%02X%02X", c(d.R), c(d.G), c(d.B))
end

-- ColorSequence / NumberSequence / NumberRange ----------------------------------------------------
local ColorSequence, ColorSequenceKeypoint, NumberSequence, NumberSequenceKeypoint, NumberRange = {}, {}, {}, {}, {}
local newCSK = datatype("ColorSequenceKeypoint", {}, {}, {
    __eq = function(a, b) return DATA[a].Time == DATA[b].Time and DATA[a].Value == DATA[b].Value end,
})
local newNSK = datatype("NumberSequenceKeypoint", {}, {}, {
    __eq = function(a, b) return DATA[a].Time == DATA[b].Time and DATA[a].Value == DATA[b].Value and DATA[a].Envelope == DATA[b].Envelope end,
})
local function seqEq(a, b)
    local x, y = DATA[a].Keypoints, DATA[b].Keypoints
    if #x ~= #y then return false end
    for i = 1, #x do if not (x[i] == y[i]) then return false end end
    return true
end
local newCS = datatype("ColorSequence", {}, {}, { __eq = seqEq })
local newNS = datatype("NumberSequence", {}, {}, { __eq = seqEq })
function ColorSequenceKeypoint.new(t, c)
    expect(c, "Color3", "new", 2)
    return newCSK({ Time = num(t, "new", 1), Value = c })
end
function NumberSequenceKeypoint.new(t, v, e)
    return newNSK({ Time = num(t, "new", 1), Value = num(v, "new", 2), Envelope = num(e, "new", 3) })
end
local function checkKeypoints(list, kind, label)
    if #list < 2 then fail(label .. ": requires at least 2 keypoints") end
    for i, kp in ipairs(list) do
        if typeof(kp) ~= kind then fail(label .. ": keypoint " .. i .. " is a " .. typeof(kp) .. ", expected " .. kind) end
        if i > 1 and DATA[kp].Time < DATA[list[i - 1]].Time then fail(label .. ": keypoints must be ordered by time") end
    end
    if DATA[list[1]].Time ~= 0 then fail(label .. ": first keypoint time must be 0") end
    if DATA[list[#list]].Time ~= 1 then fail(label .. ": last keypoint time must be 1") end
end
function ColorSequence.new(a, b)
    if typeof(a) == "Color3" then
        if b ~= nil then expect(b, "Color3", "new", 2) else b = a end
        return newCS({ Keypoints = { ColorSequenceKeypoint.new(0, a), ColorSequenceKeypoint.new(1, b) } })
    end
    if rawtype(a) ~= "table" or TYPE[a] then fail("ColorSequence.new: expected Color3 or table of ColorSequenceKeypoints, got " .. typeof(a)) end
    checkKeypoints(a, "ColorSequenceKeypoint", "ColorSequence.new")
    local copy = {} for i, k in ipairs(a) do copy[i] = k end
    return newCS({ Keypoints = copy })
end
function NumberSequence.new(a, b)
    if rawtype(a) == "number" then
        if b == nil then b = a end
        return newNS({ Keypoints = { NumberSequenceKeypoint.new(0, a), NumberSequenceKeypoint.new(1, num(b, "new", 2)) } })
    end
    if rawtype(a) ~= "table" or TYPE[a] then fail("NumberSequence.new: expected number or table of NumberSequenceKeypoints, got " .. typeof(a)) end
    checkKeypoints(a, "NumberSequenceKeypoint", "NumberSequence.new")
    local copy = {} for i, k in ipairs(a) do copy[i] = k end
    return newNS({ Keypoints = copy })
end
local newNR = datatype("NumberRange", {}, {}, {
    __eq = function(a, b) return DATA[a].Min == DATA[b].Min and DATA[a].Max == DATA[b].Max end,
})
function NumberRange.new(a, b)
    a = num(a, "new", 1)
    if b == nil then b = a else b = num(b, "new", 2) end
    if b < a then fail("NumberRange.new: invalid range") end
    return newNR({ Min = a, Max = b })
end

-------------------------------------------------------------------------------------------------------
-- Enum
-------------------------------------------------------------------------------------------------------
local ENUMS = {
    AutomaticSize = { "None", "X", "Y", "XY" },
    TextTruncate = { "None", "AtEnd", "SplitWord" },
    TextXAlignment = { "Left", "Right", "Center" },
    TextYAlignment = { "Top", "Center", "Bottom" },
    TextDirection = { "Auto", "LeftToRight", "RightToLeft" },
    EasingDirection = { "In", "Out", "InOut" },
    EasingStyle = { "Linear", "Sine", "Back", "Quad", "Quart", "Quint", "Bounce", "Elastic", "Exponential", "Circular", "Cubic" },
    VerticalAlignment = { "Center", "Top", "Bottom" },
    HorizontalAlignment = { "Center", "Left", "Right" },
    UserInputType = { "MouseButton1", "MouseButton2", "MouseButton3", "MouseWheel", "MouseMovement", "Touch", "Keyboard",
        "Focus", "Accelerometer", "Gyro", "Gamepad1", "Gamepad2", "Gamepad3", "Gamepad4", "TextInput", "InputMethod", "None" },
    UserInputState = { "Begin", "Change", "End", "Cancel", "None" },
    FillDirection = { "Horizontal", "Vertical" },
    FontWeight = { { "Thin", 100 }, { "ExtraLight", 200 }, { "Light", 300 }, { "Regular", 400 }, { "Medium", 500 },
        { "SemiBold", 600 }, { "Bold", 700 }, { "ExtraBold", 800 }, { "Heavy", 900 } },
    FontStyle = { "Normal", "Italic" },
    ZIndexBehavior = { "Global", "Sibling" },
    ThumbnailType = { "HeadShot", "AvatarBust", "AvatarThumbnail" },
    ThumbnailSize = { "Size48x48", "Size180x180", "Size420x420", "Size60x60", "Size100x100", "Size150x150", "Size352x352" },
    SortOrder = { "Name", "Custom", "LayoutOrder" },
    ScrollingDirection = { "X", "Y", "XY" },
    ScaleType = { "Stretch", "Slice", "Tile", "Fit", "Crop" },
    ApplyStrokeMode = { "Contextual", "Border" },
    BorderStrokePosition = { "Outer", "Center", "Inner" },
    LineJoinMode = { "Round", "Bevel", "Miter" },
    PlaybackState = { "Begin", "Delayed", "Playing", "Paused", "Completed", "Cancelled" },
    MouseBehavior = { "Default", "LockCenter", "LockCurrentPosition" },
    SizeConstraint = { "RelativeXY", "RelativeXX", "RelativeYY" },
    ResamplerMode = { "Default", "Pixelated" },
    ElasticBehavior = { "WhenScrollable", "Always", "Never" },
    ScrollBarInset = { "None", "ScrollBar", "Always" },
    VerticalScrollBarPosition = { "Right", "Left" },
    ScreenInsets = { "None", "DeviceSafeInsets", "CoreUISafeInsets", "TopbarSafeInsets" },
    BorderMode = { "Outline", "Middle", "Inset" },
    SignalBehavior = { "Default", "Immediate", "Deferred", "AncestryDeferred" },
    StartCorner = { "TopLeft", "TopRight", "BottomLeft", "BottomRight" },
    Font = { "Legacy", "Arial", "ArialBold", "SourceSans", "SourceSansBold", "SourceSansSemibold", "SourceSansLight",
        "SourceSansItalic", "Bodoni", "Garamond", "Cartoon", "Code", "Highway", "SciFi", "Arcade", "Fantasy", "Antique",
        "Gotham", "GothamMedium", "GothamBold", "GothamBlack", "AmaticSC", "Bangers", "Creepster", "DenkOne", "Fondamento",
        "FredokaOne", "GrenzeGotisch", "IndieFlower", "JosefinSans", "Jura", "Kalam", "LuckiestGuy", "Merriweather",
        "Michroma", "Nunito", "Oswald", "PatrickHand", "PermanentMarker", "Roboto", "RobotoCondensed", "RobotoMono",
        "Sarpanch", "SpecialElite", "TitilliumWeb", "Ubuntu", "BuilderSans", "BuilderSansMedium", "BuilderSansBold",
        "BuilderSansExtraBold", "Arimo", "ArimoBold", "Unknown" },
    KeyCode = {},
}
do
    local keys = { "Unknown", "Backspace", "Tab", "Clear", "Return", "Pause", "Escape", "Space", "QuotedDouble", "Hash",
        "Dollar", "Percent", "Ampersand", "Quote", "LeftParenthesis", "RightParenthesis", "Asterisk", "Plus", "Comma",
        "Minus", "Period", "Slash", "Zero", "One", "Two", "Three", "Four", "Five", "Six", "Seven", "Eight", "Nine", "Colon",
        "Semicolon", "LessThan", "Equals", "GreaterThan", "Question", "At", "LeftBracket", "BackSlash", "RightBracket",
        "Caret", "Underscore", "Backquote" }
    for c = string.byte("A"), string.byte("Z") do table.insert(keys, string.char(c)) end
    for _, k in ipairs({ "LeftCurly", "Pipe", "RightCurly", "Tilde", "Delete", "KeypadZero", "KeypadOne", "KeypadTwo",
        "KeypadThree", "KeypadFour", "KeypadFive", "KeypadSix", "KeypadSeven", "KeypadEight", "KeypadNine", "KeypadPeriod",
        "KeypadDivide", "KeypadMultiply", "KeypadMinus", "KeypadPlus", "KeypadEnter", "KeypadEquals", "Up", "Down", "Right",
        "Left", "Insert", "Home", "End", "PageUp", "PageDown", "LeftShift", "RightShift", "LeftMeta", "RightMeta", "LeftAlt",
        "RightAlt", "LeftControl", "RightControl", "CapsLock", "NumLock", "ScrollLock", "LeftSuper", "RightSuper", "Mode",
        "Compose", "Help", "Print", "SysReq", "Break", "Menu", "Power", "Euro", "Undo" }) do table.insert(keys, k) end
    for i = 1, 15 do table.insert(keys, "F" .. i) end
    for _, k in ipairs({ "ButtonX", "ButtonY", "ButtonA", "ButtonB", "ButtonR1", "ButtonL1", "ButtonR2", "ButtonL2",
        "ButtonR3", "ButtonL3", "ButtonStart", "ButtonSelect", "DPadLeft", "DPadRight", "DPadUp", "DPadDown",
        "Thumbstick1", "Thumbstick2" }) do table.insert(keys, k) end
    ENUMS.KeyCode = keys
end

local EnumTypes = {}
local enumTypeMeta, enumItemMeta = {}, {}
enumItemMeta.__index = function(self, key)
    local d = DATA[self]
    if key == "Name" or key == "Value" or key == "EnumType" then return d[key] end
    if key == "IsA" then return function(item, name) return DATA[DATA[item].EnumType].Name == name end end
    fail(tostring(key) .. " is not a valid member of EnumItem")
end
enumItemMeta.__newindex = function(_, key) fail(tostring(key) .. " cannot be assigned to") end
enumItemMeta.__tostring = function(self) local d = DATA[self] return "Enum." .. DATA[d.EnumType].Name .. "." .. d.Name end
enumItemMeta.__metatable = "The metatable is locked"
enumTypeMeta.__index = function(self, key)
    local d = DATA[self]
    if key == "GetEnumItems" then
        return function() local copy = {} for i, item in ipairs(d.List) do copy[i] = item end return copy end
    end
    if key == "FromName" then return function(_, name) return d.Items[name] end end
    if key == "FromValue" then return function(_, value) for _, item in ipairs(d.List) do if DATA[item].Value == value then return item end end end end
    local item = d.Items[key]
    if item then return item end
    fail(tostring(key) .. " is not a valid member of \"Enum." .. d.Name .. "\"")
end
enumTypeMeta.__newindex = function() fail("Enums cannot be modified") end
enumTypeMeta.__tostring = function(self) return DATA[self].Name end
enumTypeMeta.__metatable = "The metatable is locked"
for name, list in pairs(ENUMS) do
    local et = setmetatable({}, enumTypeMeta)
    TYPE[et] = "Enum"
    local d = { Name = name, Items = {}, List = {} }
    DATA[et] = d
    for index, entry in ipairs(list) do
        local itemName, value = entry, index - 1
        if rawtype(entry) == "table" then itemName, value = entry[1], entry[2] end
        local item = setmetatable({}, enumItemMeta)
        TYPE[item] = "EnumItem"
        DATA[item] = { Name = itemName, Value = value, EnumType = et }
        d.Items[itemName] = item
        table.insert(d.List, item)
    end
    EnumTypes[name] = et
end
local Enum = setmetatable({}, {
    __index = function(_, key)
        if key == "GetEnums" then return function() local out = {} for _, et in pairs(EnumTypes) do table.insert(out, et) end return out end end
        local et = EnumTypes[key]
        if et then return et end
        fail(tostring(key) .. " is not a valid member of \"Enum\"")
    end,
    __newindex = function() fail("Enum cannot be modified") end,
    __metatable = "The metatable is locked",
})
TYPE[Enum] = "Enums"

-- Font -------------------------------------------------------------------------------------------
local Font = {}
local function enumOf(v, typeName)
    return typeof(v) == "EnumItem" and DATA[DATA[v].EnumType].Name == typeName
end
local fontWritable = {
    Family = function(v) if rawtype(v) ~= "string" then fail("Font.Family must be a string") end return v end,
    Weight = function(v) if not enumOf(v, "FontWeight") then fail("Font.Weight must be an Enum.FontWeight") end return v end,
    Style = function(v) if not enumOf(v, "FontStyle") then fail("Font.Style must be an Enum.FontStyle") end return v end,
}
local newFont = datatype("Font", {}, {
    Bold = function(d) return DATA[d.Weight].Value >= 600 end,
}, {
    __eq = function(a, b) local x, y = DATA[a], DATA[b] return x.Family == y.Family and x.Weight == y.Weight and x.Style == y.Style end,
    __tostring = function(a) local d = DATA[a] return "Font { Family = " .. d.Family .. ", Weight = " .. DATA[d.Weight].Name .. " }" end,
}, fontWritable)
function Font.new(family, weight, style)
    if rawtype(family) ~= "string" then fail("invalid argument #1 to 'new' (string expected, got " .. typeof(family) .. ")") end
    if not family:find("^rbxasset://") and not family:find("^rbxassetid://") then
        fail("Font.new: family must be a content id such as rbxasset://fonts/families/X.json, got '" .. family .. "'")
    end
    if weight ~= nil and not enumOf(weight, "FontWeight") then fail("invalid argument #2 to 'new' (Enum.FontWeight expected, got " .. typeof(weight) .. ")") end
    if style ~= nil and not enumOf(style, "FontStyle") then fail("invalid argument #3 to 'new' (Enum.FontStyle expected)") end
    return newFont({ Family = family, Weight = weight or EnumTypes.FontWeight.Regular, Style = style or EnumTypes.FontStyle.Normal })
end
function Font.fromName(name, weight, style)
    if rawtype(name) ~= "string" then fail("invalid argument #1 to 'fromName' (string expected)") end
    return Font.new("rbxasset://fonts/families/" .. name .. ".json", weight, style)
end
function Font.fromId(id, weight, style) return Font.new("rbxassetid://" .. tostring(num(id, "fromId", 1)), weight, style) end
local ENUM_FONT_FAMILY = {
    SourceSans = "SourceSansPro", SourceSansBold = "SourceSansPro", SourceSansSemibold = "SourceSansPro",
    SourceSansLight = "SourceSansPro", SourceSansItalic = "SourceSansPro", Gotham = "GothamSSm", GothamMedium = "GothamSSm",
    GothamBold = "GothamSSm", GothamBlack = "GothamSSm", BuilderSansMedium = "BuilderSans", BuilderSansBold = "BuilderSans",
    BuilderSansExtraBold = "BuilderSans", ArialBold = "Arial", ArimoBold = "Arimo", Code = "Inconsolata", Legacy = "LegacyArial",
}
function Font.fromEnum(item)
    if not enumOf(item, "Font") then fail("invalid argument #1 to 'fromEnum' (Enum.Font expected, got " .. typeof(item) .. ")") end
    local name = DATA[item].Name
    if name == "Unknown" then fail("Font.fromEnum: Enum.Font.Unknown has no font") end
    local weight = EnumTypes.FontWeight.Regular
    if name:find("Bold") then weight = EnumTypes.FontWeight.Bold elseif name:find("Medium") or name:find("Semibold") then weight = EnumTypes.FontWeight.Medium end
    return Font.new("rbxasset://fonts/families/" .. (ENUM_FONT_FAMILY[name] or name) .. ".json", weight)
end

-- TweenInfo --------------------------------------------------------------------------------------
local TweenInfo = {}
local newTweenInfo = datatype("TweenInfo", {}, {}, {
    __eq = function(a, b) local x, y = DATA[a], DATA[b] return x.Time == y.Time and x.EasingStyle == y.EasingStyle and x.EasingDirection == y.EasingDirection end,
})
function TweenInfo.new(t, style, direction, repeatCount, reverses, delayTime)
    if style ~= nil and not enumOf(style, "EasingStyle") then fail("invalid argument #2 to 'new' (Enum.EasingStyle expected, got " .. typeof(style) .. ")") end
    if direction ~= nil and not enumOf(direction, "EasingDirection") then fail("invalid argument #3 to 'new' (Enum.EasingDirection expected, got " .. typeof(direction) .. ")") end
    if reverses ~= nil and rawtype(reverses) ~= "boolean" then fail("invalid argument #5 to 'new' (boolean expected)") end
    return newTweenInfo({
        Time = t == nil and 1 or num(t, "new", 1),
        EasingStyle = style or EnumTypes.EasingStyle.Quad,
        EasingDirection = direction or EnumTypes.EasingDirection.Out,
        RepeatCount = num(repeatCount, "new", 4),
        Reverses = reverses == true,
        DelayTime = num(delayTime, "new", 6),
    })
end

-------------------------------------------------------------------------------------------------------
-- Scheduler: deterministic virtual time
-------------------------------------------------------------------------------------------------------
local S = { now = 0, deferred = {}, timers = {}, seq = 0 }
M.scheduler = S
local CANCELLED = setmetatable({}, { __mode = "k" })
M.current = nil -- the root thread currently being resumed by the harness

local function recordError(kind, message)
    table.insert(M.errors, { kind = kind, msg = message })
end
M.recordError = recordError

local function resume(co, ...)
    if CANCELLED[co] then return true end
    if coroutine.status(co) ~= "suspended" then return true end
    local prev = M.current
    M.current = co
    local res = packn(coroutine.resume(co, ...))
    M.current = prev
    if not res[1] then
        recordError("thread", debug.traceback(co, tostring(res[2])))
    end
    return res[1]
end
M.resume = resume

local function spawnFn(fn, ...)
    local co = rawtype(fn) == "thread" and fn or coroutine.create(fn)
    resume(co, ...)
    return co
end

local function deferFn(fn, ...)
    local co = rawtype(fn) == "thread" and fn or coroutine.create(fn)
    table.insert(S.deferred, { co = co, args = packn(...) })
    return co
end

local function addTimer(at, co, args)
    S.seq = S.seq + 1
    table.insert(S.timers, { at = at, co = co, args = args, seq = S.seq })
end

function M.flush()
    local rounds = 0
    while #S.deferred > 0 do
        rounds = rounds + 1
        if rounds > 200 then
            recordError("scheduler", "deferred work kept re-queueing itself for 200 rounds (infinite task.defer loop?)")
            S.deferred = {}
            return
        end
        local queue = S.deferred
        S.deferred = {}
        for _, job in ipairs(queue) do
            if job.fire then
                job.fire()
            else
                resume(job.co, unpack(job.args, 1, job.args.n))
            end
        end
    end
end

local function runTimers()
    local due = {}
    local keep = {}
    for _, timer in ipairs(S.timers) do
        if timer.at <= S.now + 1e-9 then table.insert(due, timer) else table.insert(keep, timer) end
    end
    S.timers = keep
    table.sort(due, function(a, b) if a.at == b.at then return a.seq < b.seq end return a.at < b.at end)
    for _, timer in ipairs(due) do
        if timer.wait then
            resume(timer.co, S.now - timer.start)
        else
            resume(timer.co, unpack(timer.args, 1, timer.args.n))
        end
    end
end

-------------------------------------------------------------------------------------------------------
-- Signals
-------------------------------------------------------------------------------------------------------
local SignalMeta, ConnMeta = {}, {}
local function newSignal(name, owner)
    local s = setmetatable({}, SignalMeta)
    TYPE[s] = "RBXScriptSignal"
    DATA[s] = { name = name, owner = owner, conns = {}, waiters = {} }
    return s
end

local function disconnect(conn)
    local c = DATA[conn]
    if not c.connected then return end
    c.connected = false
    local list = DATA[c.signal].conns
    for i, other in ipairs(list) do
        if other == conn then table.remove(list, i) break end
    end
end

ConnMeta.__index = function(self, key)
    if key == "Connected" then return DATA[self].connected end
    if key == "Disconnect" then
        return function(conn)
            if typeof(conn) ~= "RBXScriptConnection" then fail("Expected ':' not '.' calling member function Disconnect") end
            disconnect(conn)
        end
    end
    fail(tostring(key) .. " is not a valid member of RBXScriptConnection")
end
ConnMeta.__newindex = function(_, key) fail(tostring(key) .. " cannot be assigned to") end
ConnMeta.__metatable = "The metatable is locked"

local function connect(signal, fn, once)
    if typeof(signal) ~= "RBXScriptSignal" then fail("Expected ':' not '.' calling member function Connect") end
    if rawtype(fn) ~= "function" then fail("Attempt to connect failed: Passed value is not a function") end
    local conn = setmetatable({}, ConnMeta)
    TYPE[conn] = "RBXScriptConnection"
    DATA[conn] = { fn = fn, connected = true, signal = signal, once = once, where = callerLocation() }
    table.insert(DATA[signal].conns, conn)
    return conn
end

SignalMeta.__index = function(self, key)
    if key == "Connect" then return function(s, fn) return connect(s, fn, false) end end
    if key == "Once" then return function(s, fn) return connect(s, fn, true) end end
    if key == "ConnectParallel" then return function(s, fn) return connect(s, fn, false) end end
    if key == "Wait" then
        return function(s)
            local co = M.current
            if not co then fail("Signal:Wait() called outside a scheduled thread") end
            table.insert(DATA[s].waiters, co)
            return coroutine.yield()
        end
    end
    fail(tostring(key) .. " is not a valid member of RBXScriptSignal")
end
SignalMeta.__newindex = function(_, key) fail(tostring(key) .. " cannot be assigned to") end
SignalMeta.__metatable = "The metatable is locked"

local function fireNow(signal, args, snapshot, force)
    local d = DATA[signal]
    if not snapshot then
        snapshot = {}
        for i, conn in ipairs(d.conns) do snapshot[i] = conn end
    end
    for _, conn in ipairs(snapshot) do
        local c = DATA[conn]
        if c.connected or force then
            if c.once then disconnect(conn) end
            local co = coroutine.create(c.fn)
            resume(co, unpack(args, 1, args.n))
        end
    end
    local waiters = d.waiters
    d.waiters = {}
    for _, co in ipairs(waiters) do resume(co, unpack(args, 1, args.n)) end
end

local function fire(signal, ...)
    local args = packn(...)
    if M.deferredEvents then
        table.insert(S.deferred, { fire = function() fireNow(signal, args) end })
    else
        fireNow(signal, args)
    end
end
M.fire = fire

function M.connectionCount(signal) return #DATA[signal].conns end
function M.connectionSites(signal)
    local out = {}
    for _, conn in ipairs(DATA[signal].conns) do table.insert(out, DATA[conn].where) end
    return out
end

-------------------------------------------------------------------------------------------------------
-- Instances
-------------------------------------------------------------------------------------------------------
local Classes = {}
local function P(ptype, default, extra)
    local spec = { type = ptype, default = default }
    if extra then for k, v in pairs(extra) do spec[k] = v end end
    return spec
end
local function RO(ptype, default, get) return P(ptype, default, { ro = true, get = get }) end
local function E(name) return P("enum:" .. name, EnumTypes[name]:GetEnumItems()[1]) end

local function defClass(name, super, def)
    local cls = {
        Name = name,
        Super = super and Classes[super] or nil,
        props = {}, events = {}, methods = {},
        creatable = def.creatable ~= false,
        service = def.service == true,
    }
    if cls.Super then
        for k, v in pairs(cls.Super.props) do cls.props[k] = v end
        for k, v in pairs(cls.Super.events) do cls.events[k] = v end
        for k, v in pairs(cls.Super.methods) do cls.methods[k] = v end
    end
    for k, spec in pairs(def.props or {}) do cls.props[k] = spec end
    for _, e in ipairs(def.events or {}) do cls.events[e] = true end
    for k, f in pairs(def.methods or {}) do cls.methods[k] = f end
    Classes[name] = cls
    return cls
end

local function classIsA(cls, name)
    while cls do
        if cls.Name == name then return true end
        cls = cls.Super
    end
    return false
end

local InstMeta = {}
local nextId = 0
local liveInstances = setmetatable({}, { __mode = "k" })

local function isInstance(v) return TYPE[v] == "Instance" end
M.isInstance = isInstance

local function newInstance(className)
    local cls = Classes[className]
    local obj = setmetatable({}, InstMeta)
    nextId = nextId + 1
    TYPE[obj] = "Instance"
    DATA[obj] = { cls = cls, props = { Name = className }, children = {}, parent = nil, signals = {}, propSignals = {},
        attrs = {}, id = nextId, destroyed = false }
    liveInstances[obj] = true
    return obj
end

local function fullName(obj)
    local parts = {}
    local cur = obj
    while cur do
        local d = DATA[cur]
        if d.cls.Name == "DataModel" then break end
        table.insert(parts, 1, tostring(d.props.Name))
        cur = d.parent
    end
    return table.concat(parts, ".")
end
M.fullName = fullName

local function getSignal(obj, name)
    local d = DATA[obj]
    local s = d.signals[name]
    if not s then
        s = newSignal(name, obj)
        d.signals[name] = s
    end
    return s
end

local function fireEvent(obj, name, ...)
    local s = DATA[obj].signals[name]
    if not s then return end
    if name == "Destroying" and M.deferredEvents then
        -- Destroy() disconnects everything straight away, but Roblox still runs the
        -- Destroying handlers that were connected when it was called.
        local args, snapshot = packn(...), {}
        for i, conn in ipairs(DATA[s].conns) do snapshot[i] = conn end
        table.insert(S.deferred, { fire = function() fireNow(s, args, snapshot, true) end })
        return
    end
    fire(s, ...)
end
M.fireEvent = fireEvent

local function firePropChanged(obj, prop)
    local d = DATA[obj]
    local s = d.propSignals[prop]
    if s then fire(s) end
    if d.signals.Changed then fire(d.signals.Changed, prop) end
end

local function getProp(obj, key)
    local d = DATA[obj]
    if key == "Parent" then return d.parent end
    if key == "ClassName" then return d.cls.Name end
    local spec = d.cls.props[key]
    if spec then
        if spec.get then return spec.get(obj, d) end
        local v = d.props[key]
        if v == nil then v = spec.default end
        return v
    end
    return nil
end

local function findChild(d, name)
    for _, child in ipairs(d.children) do
        if DATA[child].props.Name == name then return child end
    end
    return nil
end

InstMeta.__index = function(obj, key)
    local d = DATA[obj]
    if key == "Parent" then return d.parent end
    if key == "ClassName" then return d.cls.Name end
    local spec = d.cls.props[key]
    if spec then
        if spec.get then return spec.get(obj, d) end
        local v = d.props[key]
        if v == nil then v = spec.default end
        return v
    end
    local m = d.cls.methods[key]
    if m then return m end
    if d.cls.events[key] then return getSignal(obj, key) end
    if rawtype(key) == "string" then
        local child = findChild(d, key)
        if child then return child end
    end
    fail(string.format("%s is not a valid member of %s \"%s\"", tostring(key), d.cls.Name, fullName(obj)))
end

local TWEENABLE = { number = true, UDim2 = true, UDim = true, Vector2 = true, Vector3 = true, Color3 = true, Rect = true, bool = true }

local function coerce(spec, value, key, className)
    local ptype = spec.type
    local function bad()
        fail(string.format("Unable to assign property %s. %s expected, got %s", key, ptype:gsub("^enum:", "EnumItem of type "), typeof(value)))
    end
    if ptype == "any" then return value end
    if ptype == "string" then
        if rawtype(value) == "string" then return value end
        if rawtype(value) == "number" then return tostring(value) end
        bad()
    elseif ptype == "number" or ptype == "int" then
        local n = value
        if rawtype(value) == "string" then n = tonumber(value) end
        if rawtype(n) ~= "number" then bad() end
        if n ~= n then fail("Unable to assign property " .. key .. ". value is NaN") end
        if ptype == "int" and n ~= math.floor(n) then
            lint("fractional-int", string.format("%s.%s set to %s; Roblox stores it as an integer", className, key, tostring(n)))
        end
        return n
    elseif ptype == "bool" then
        if rawtype(value) ~= "boolean" then bad() end
        return value
    elseif ptype == "Instance" then
        if value == nil or isInstance(value) then return value end
        bad()
    elseif ptype:sub(1, 5) == "enum:" then
        local enumName = ptype:sub(6)
        local et = EnumTypes[enumName]
        if typeof(value) == "EnumItem" then
            if DATA[value].EnumType ~= et then bad() end
            return value
        elseif rawtype(value) == "string" then
            local item = DATA[et].Items[value]
            if item then return item end
            fail(string.format("Unable to assign property %s. Invalid value \"%s\" for enum %s", key, value, enumName))
        elseif rawtype(value) == "number" then
            for _, item in ipairs(DATA[et].List) do if DATA[item].Value == value then return item end end
            fail(string.format("Unable to assign property %s. Invalid value %s for enum %s", key, tostring(value), enumName))
        end
        bad()
    else
        if typeof(value) ~= ptype then bad() end
        return value
    end
end

local lintParenting -- forward

local function isDescendantOf(obj, ancestor)
    local cur = DATA[obj].parent
    while cur do
        if cur == ancestor then return true end
        cur = DATA[cur].parent
    end
    return false
end

local function setParent(obj, newParent, internal)
    local d = DATA[obj]
    if not internal then
        if d.destroyed then
            fail(string.format("The Parent property of %s is locked, current parent: NULL, new parent %s", tostring(d.props.Name),
                newParent and tostring(DATA[newParent] and DATA[newParent].props.Name) or "NULL"))
        end
        if d.cls.service or d.cls.Name == "DataModel" or d.locked then
            fail("The Parent property of " .. tostring(d.props.Name) .. " is locked")
        end
        if newParent ~= nil and not isInstance(newParent) then
            fail("Unable to assign property Parent. Instance expected, got " .. typeof(newParent))
        end
        if newParent == obj or (newParent and isDescendantOf(newParent, obj)) then
            fail("Attempt to set parent of " .. fullName(obj) .. " to " .. fullName(newParent) .. " would result in circular reference")
        end
        if newParent and DATA[newParent].destroyed then
            -- legal in Roblox, but almost always a bug
            lint("parent-to-destroyed", d.cls.Name .. " parented to a destroyed " .. DATA[newParent].cls.Name)
        end
    end
    local old = d.parent
    if old == newParent then return end
    if old then
        local list = DATA[old].children
        for i, child in ipairs(list) do
            if child == obj then table.remove(list, i) break end
        end
    end
    d.parent = newParent
    if newParent then
        if not internal then lintParenting(obj, newParent) end
        table.insert(DATA[newParent].children, obj)
    end
    if old then fireEvent(old, "ChildRemoved", obj) end
    if newParent then fireEvent(newParent, "ChildAdded", obj) end
    fireEvent(obj, "AncestryChanged", obj, newParent)
    firePropChanged(obj, "Parent")
end

InstMeta.__newindex = function(obj, key, value)
    local d = DATA[obj]
    if key == "Parent" then return setParent(obj, value) end
    local spec = d.cls.props[key]
    if not spec then
        if key == "ClassName" or d.cls.methods[key] or d.cls.events[key] then
            fail("Unable to assign property " .. tostring(key) .. ". Property is read only")
        end
        fail(string.format("%s is not a valid member of %s \"%s\"", tostring(key), d.cls.Name, fullName(obj)))
    end
    if spec.ro then fail("Unable to assign property " .. key .. ". Property is read only") end
    local v = coerce(spec, value, key, d.cls.Name)
    local old = d.props[key]
    if old == nil then old = spec.default end
    d.props[key] = v
    if spec.onSet then spec.onSet(obj, d, v, old) end
    if not (old == v) then firePropChanged(obj, key) end
end
InstMeta.__tostring = function(obj) return tostring(DATA[obj].props.Name) end
InstMeta.__metatable = "The metatable is locked"

-- Sets a property bypassing read-only (harness use).
function M.setRaw(obj, key, value)
    local d = DATA[obj]
    local old = getProp(obj, key)
    d.props[key] = value
    if not (old == value) then firePropChanged(obj, key) end
end

local function destroy(obj)
    local d = DATA[obj]
    if d.destroyed then return end
    if M.strictFocus and M._onDestroy then M._onDestroy(obj) end
    fireEvent(obj, "Destroying")
    local kids = {}
    for i, c in ipairs(d.children) do kids[i] = c end
    for _, c in ipairs(kids) do destroy(c) end
    setParent(obj, nil, true)
    d.destroyed = true
    for _, s in pairs(d.signals) do
        local conns = {}
        for i, c in ipairs(DATA[s].conns) do conns[i] = c end
        for _, c in ipairs(conns) do disconnect(c) end
    end
    for _, s in pairs(d.propSignals) do
        local conns = {}
        for i, c in ipairs(DATA[s].conns) do conns[i] = c end
        for _, c in ipairs(conns) do disconnect(c) end
    end
    liveInstances[obj] = nil
end
function M.isDestroyed(obj) return DATA[obj].destroyed end

local function method(name, fn)
    return function(self, ...)
        if not isInstance(self) then fail("Expected ':' not '.' calling member function " .. name) end
        return fn(self, ...)
    end
end

local function eachDescendant(obj, fn)
    for _, child in ipairs(DATA[obj].children) do
        fn(child)
        eachDescendant(child, fn)
    end
end
M.eachDescendant = eachDescendant

local InstanceMethods = {
    Destroy = method("Destroy", function(self) destroy(self) end),
    Remove = method("Remove", function(self) setParent(self, nil) end),
    ClearAllChildren = method("ClearAllChildren", function(self)
        local kids = {}
        for i, c in ipairs(DATA[self].children) do kids[i] = c end
        for _, c in ipairs(kids) do destroy(c) end
    end),
    GetChildren = method("GetChildren", function(self)
        local out = {}
        for i, c in ipairs(DATA[self].children) do out[i] = c end
        return out
    end),
    GetDescendants = method("GetDescendants", function(self)
        local out = {}
        eachDescendant(self, function(c) table.insert(out, c) end)
        return out
    end),
    FindFirstChild = method("FindFirstChild", function(self, name, recursive)
        if rawtype(name) ~= "string" then fail("Argument 1 missing or nil") end
        local found = findChild(DATA[self], name)
        if found or not recursive then return found end
        local result
        eachDescendant(self, function(c) if not result and DATA[c].props.Name == name then result = c end end)
        return result
    end),
    FindFirstChildOfClass = method("FindFirstChildOfClass", function(self, className)
        for _, c in ipairs(DATA[self].children) do if DATA[c].cls.Name == className then return c end end
        return nil
    end),
    FindFirstChildWhichIsA = method("FindFirstChildWhichIsA", function(self, className, recursive)
        for _, c in ipairs(DATA[self].children) do if classIsA(DATA[c].cls, className) then return c end end
        if recursive then
            local result
            eachDescendant(self, function(c) if not result and classIsA(DATA[c].cls, className) then result = c end end)
            return result
        end
        return nil
    end),
    FindFirstAncestor = method("FindFirstAncestor", function(self, name)
        local cur = DATA[self].parent
        while cur do if DATA[cur].props.Name == name then return cur end cur = DATA[cur].parent end
    end),
    FindFirstAncestorOfClass = method("FindFirstAncestorOfClass", function(self, className)
        local cur = DATA[self].parent
        while cur do if DATA[cur].cls.Name == className then return cur end cur = DATA[cur].parent end
    end),
    FindFirstAncestorWhichIsA = method("FindFirstAncestorWhichIsA", function(self, className)
        local cur = DATA[self].parent
        while cur do if classIsA(DATA[cur].cls, className) then return cur end cur = DATA[cur].parent end
    end),
    WaitForChild = method("WaitForChild", function(self, name, timeout)
        local found = findChild(DATA[self], name)
        if found then return found end
        if timeout then return nil end
        recordError("WaitForChild", callerLocation() .. ": Infinite yield possible on '" .. fullName(self) .. ":WaitForChild(\"" .. tostring(name) .. "\")'")
        return nil
    end),
    IsA = method("IsA", function(self, className) return classIsA(DATA[self].cls, className) end),
    IsDescendantOf = method("IsDescendantOf", function(self, ancestor) return isDescendantOf(self, ancestor) end),
    IsAncestorOf = method("IsAncestorOf", function(self, descendant) return isDescendantOf(descendant, self) end),
    GetFullName = method("GetFullName", function(self) return fullName(self) end),
    GetPropertyChangedSignal = method("GetPropertyChangedSignal", function(self, prop)
        local d = DATA[self]
        if prop ~= "Parent" and prop ~= "Name" and not d.cls.props[prop] then
            fail(tostring(prop) .. " is not a valid property name.")
        end
        local s = d.propSignals[prop]
        if not s then s = newSignal(prop .. "Changed", self) d.propSignals[prop] = s end
        return s
    end),
    SetAttribute = method("SetAttribute", function(self, name, value)
        DATA[self].attrs[name] = value
        fireEvent(self, "AttributeChanged", name)
    end),
    GetAttribute = method("GetAttribute", function(self, name) return DATA[self].attrs[name] end),
    GetAttributes = method("GetAttributes", function(self)
        local out = {} for k, v in pairs(DATA[self].attrs) do out[k] = v end return out
    end),
    Clone = method("Clone", function(self)
        local function clone(src)
            local sd = DATA[src]
            local copy = newInstance(sd.cls.Name)
            for k, v in pairs(sd.props) do DATA[copy].props[k] = v end
            for _, c in ipairs(sd.children) do setParent(clone(c), copy, true) end
            return copy
        end
        return clone(self)
    end),
}

defClass("Instance", nil, {
    creatable = false,
    props = { Name = P("string", "Instance"), Archivable = P("bool", true) },
    events = { "Changed", "ChildAdded", "ChildRemoved", "DescendantAdded", "DescendantRemoving", "AncestryChanged",
        "Destroying", "AttributeChanged" },
    methods = InstanceMethods,
})

-- Geometry (computed on read) ---------------------------------------------------------------------
M.viewport = v2(1280, 720)
local function udimParts(u) local d = DATA[u] return DATA[d.X].Scale, DATA[d.X].Offset, DATA[d.Y].Scale, DATA[d.Y].Offset end

local function absRect(obj)
    local d = DATA[obj]
    local cls = d.cls
    if classIsA(cls, "LayerCollector") then
        return 0, 0, DATA[M.viewport].X, DATA[M.viewport].Y, 1
    end
    local parent = d.parent
    local px, py, pw, ph, ps = 0, 0, 0, 0, 1
    if parent then
        local pcls = DATA[parent].cls
        if classIsA(pcls, "GuiBase2d") then
            px, py, pw, ph, ps = absRect(parent)
            ps = ps or 1
            if pcls.Name == "ScrollingFrame" then
                local canvas = getProp(parent, "CanvasPosition")
                px, py = px - DATA[canvas].X, py - DATA[canvas].Y
            end
        elseif pcls.Name == "Folder" or pcls.Name == "CoreGui" or pcls.Name == "PlayerGui" then
            px, py, pw, ph = 0, 0, DATA[M.viewport].X, DATA[M.viewport].Y
        end
    end
    if not classIsA(cls, "GuiObject") then return px, py, pw, ph, ps end
    if not M.scaleGeometry then ps = 1 end
    local xs, xo, ys, yo = udimParts(getProp(obj, "Size"))
    local w, h = pw * xs + xo * ps, ph * ys + yo * ps
    for _, child in ipairs(d.children) do
        if DATA[child].cls.Name == "UISizeConstraint" then
            local minS, maxS = getProp(child, "MinSize"), getProp(child, "MaxSize")
            w = math.max(DATA[minS].X, math.min(DATA[maxS].X, w))
            h = math.max(DATA[minS].Y, math.min(DATA[maxS].Y, h))
        end
    end
    local axs, axo, ays, ayo = udimParts(getProp(obj, "Position"))
    local anchor = DATA[getProp(obj, "AnchorPoint")]
    local x = px + pw * axs + axo * ps - anchor.X * w
    local y = py + ph * ays + ayo * ps - anchor.Y * h
    if M.scaleGeometry then
        -- A UIScale child scales the object about its anchor point, and everything inside it.
        for _, child in ipairs(d.children) do
            if DATA[child].cls.Name == "UIScale" and not DATA[child].destroyed then
                local s = getProp(child, "Scale")
                if s ~= 1 then
                    local ax, ay = x + anchor.X * w, y + anchor.Y * h
                    w, h = w * s, h * s
                    x, y = ax - anchor.X * w, ay - anchor.Y * h
                    ps = ps * s
                end
            end
        end
    end
    return x, y, w, h, ps
end
M.absRect = absRect

-- Classes ----------------------------------------------------------------------------------------
defClass("GuiBase2d", "Instance", {
    creatable = false,
    props = {
        AbsolutePosition = RO("Vector2", nil, function(obj) local x, y = absRect(obj) return v2(x, y) end),
        AbsoluteSize = RO("Vector2", nil, function(obj) local _, _, w, h = absRect(obj) return v2(w, h) end),
        AbsoluteRotation = RO("number", 0),
        AutoLocalize = P("bool", true),
        SelectionGroup = P("bool", false),
    },
})

defClass("GuiObject", "GuiBase2d", {
    creatable = false,
    props = {
        Active = P("bool", false), AnchorPoint = P("Vector2", v2(0, 0)), AutomaticSize = E("AutomaticSize"),
        BackgroundColor3 = P("Color3", color(163 / 255, 162 / 255, 165 / 255)), BackgroundTransparency = P("number", 0),
        BorderColor3 = P("Color3", color(27 / 255, 42 / 255, 53 / 255)), BorderMode = E("BorderMode"),
        BorderSizePixel = P("int", 1), ClipsDescendants = P("bool", false), Interactable = P("bool", true),
        LayoutOrder = P("int", 0), Position = P("UDim2", udim2(0, 0, 0, 0)), Rotation = P("number", 0),
        Selectable = P("bool", false), SelectionImageObject = P("Instance", nil), SelectionOrder = P("int", 0),
        Size = P("UDim2", udim2(0, 100, 0, 100)), SizeConstraint = E("SizeConstraint"), Visible = P("bool", true),
        ZIndex = P("int", 1),
    },
    events = { "InputBegan", "InputChanged", "InputEnded", "MouseEnter", "MouseLeave", "MouseMoved", "MouseWheelForward",
        "MouseWheelBackward", "SelectionGained", "SelectionLost", "TouchTap", "TouchLongPress", "TouchPan", "TouchPinch",
        "TouchSwipe", "TouchRotate" },
})

local TEXT_PROPS = {
    Font = P("enum:Font", EnumTypes.Font.Legacy), FontFace = P("Font", nil), LineHeight = P("number", 1),
    MaxVisibleGraphemes = P("int", -1), RichText = P("bool", false), Text = P("string", "Label"),
    TextBounds = RO("Vector2", nil, function(obj)
        local text = tostring(getProp(obj, "Text"))
        local size = getProp(obj, "TextSize")
        return v2(#text * size * 0.5, size)
    end),
    TextColor3 = P("Color3", color(27 / 255, 42 / 255, 53 / 255)), TextScaled = P("bool", false), TextSize = P("number", 14),
    TextStrokeColor3 = P("Color3", color(0, 0, 0)), TextStrokeTransparency = P("number", 1), TextTransparency = P("number", 0),
    TextTruncate = E("TextTruncate"), TextWrapped = P("bool", false), TextXAlignment = P("enum:TextXAlignment", EnumTypes.TextXAlignment.Center),
    TextYAlignment = P("enum:TextYAlignment", EnumTypes.TextYAlignment.Center), TextFits = RO("bool", true),
    ContentText = RO("string", nil, function(obj) return getProp(obj, "Text") end), TextDirection = E("TextDirection"),
    OpenTypeFeatures = P("string", ""),
}
local function withProps(base, extra)
    local out = {}
    for k, v in pairs(base) do out[k] = v end
    for k, v in pairs(extra or {}) do out[k] = v end
    return out
end

defClass("Frame", "GuiObject", { props = { Style = P("any", nil) } })
defClass("CanvasGroup", "GuiObject", {
    props = { GroupTransparency = P("number", 0), GroupColor3 = P("Color3", color(1, 1, 1)) },
})
defClass("ScrollingFrame", "GuiObject", {
    props = {
        AbsoluteCanvasSize = RO("Vector2", v2(0, 0)), AbsoluteWindowSize = RO("Vector2", v2(0, 0)),
        AutomaticCanvasSize = E("AutomaticSize"), BottomImage = P("string", ""), MidImage = P("string", ""),
        TopImage = P("string", ""), CanvasPosition = P("Vector2", v2(0, 0)), CanvasSize = P("UDim2", udim2(0, 0, 2, 0)),
        ElasticBehavior = E("ElasticBehavior"), HorizontalScrollBarInset = E("ScrollBarInset"),
        ScrollBarImageColor3 = P("Color3", color(1, 1, 1)), ScrollBarImageTransparency = P("number", 0),
        ScrollBarThickness = P("int", 12), ScrollingDirection = P("enum:ScrollingDirection", EnumTypes.ScrollingDirection.XY),
        ScrollingEnabled = P("bool", true), VerticalScrollBarInset = E("ScrollBarInset"),
        VerticalScrollBarPosition = E("VerticalScrollBarPosition"),
    },
})
defClass("TextLabel", "GuiObject", { props = withProps(TEXT_PROPS) })
defClass("GuiButton", "GuiObject", {
    creatable = false,
    props = { AutoButtonColor = P("bool", true), Modal = P("bool", false), Selected = P("bool", false), Style = P("any", nil),
        Active = P("bool", true) },
    events = { "MouseButton1Click", "MouseButton1Down", "MouseButton1Up", "MouseButton2Click", "MouseButton2Down",
        "MouseButton2Up", "Activated" },
})
defClass("TextButton", "GuiButton", { props = withProps(TEXT_PROPS, { Text = P("string", "Button") }) })

local IMAGE_PROPS = {
    Image = P("string", ""), ImageColor3 = P("Color3", color(1, 1, 1)), ImageRectOffset = P("Vector2", v2(0, 0)),
    ImageRectSize = P("Vector2", v2(0, 0)), ImageTransparency = P("number", 0), ResampleMode = E("ResamplerMode"),
    ScaleType = E("ScaleType"), SliceCenter = P("Rect", newRect({ Min = v2(0, 0), Max = v2(0, 0) })), SliceScale = P("number", 1),
    TileSize = P("UDim2", udim2(1, 0, 1, 0)), IsLoaded = RO("bool", true),
}
defClass("ImageLabel", "GuiObject", { props = withProps(IMAGE_PROPS) })
defClass("ImageButton", "GuiButton", { props = withProps(IMAGE_PROPS, { HoverImage = P("string", ""), PressedImage = P("string", "") }) })

local focusedBox = nil
local UIS -- service, set later

local function releaseFocus(box, submitted)
    if focusedBox ~= box then return end
    focusedBox = nil
    fireEvent(box, "FocusLost", submitted == true, nil)
    if UIS then fireEvent(UIS, "TextBoxFocusReleased", box) end
end

defClass("TextBox", "GuiObject", {
    props = withProps(TEXT_PROPS, {
        Text = P("string", "TextBox"), Active = P("bool", true), ClearTextOnFocus = P("bool", true), CursorPosition = P("int", 1),
        MultiLine = P("bool", false), PlaceholderColor3 = P("Color3", color(0.7, 0.7, 0.7)), PlaceholderText = P("string", ""),
        SelectionStart = P("int", -1), ShowNativeInput = P("bool", true), TextEditable = P("bool", true),
        TextInputType = P("any", nil),
    }),
    events = { "Focused", "FocusLost", "ReturnPressedFromOnScreenKeyboard" },
    methods = {
        CaptureFocus = method("CaptureFocus", function(self)
            if focusedBox == self then return end
            if focusedBox then releaseFocus(focusedBox, false) end
            focusedBox = self
            if getProp(self, "ClearTextOnFocus") then self.Text = "" end
            fireEvent(self, "Focused")
            if UIS then fireEvent(UIS, "TextBoxFocused", self) end
        end),
        ReleaseFocus = method("ReleaseFocus", function(self, submitted) releaseFocus(self, submitted) end),
        IsFocused = method("IsFocused", function(self) return focusedBox == self end),
    },
})
function M.focusedBox() return focusedBox end
-- strictFocus: Roblox drops focus from a TextBox that is destroyed.
M._onDestroy = function(obj) if focusedBox == obj then releaseFocus(obj, false) end end
-- strictFocus: pressing any other GUI (or empty space) releases the focused TextBox, as in Roblox.
M._pressReleasesFocus = function(target) if focusedBox and focusedBox ~= target then releaseFocus(focusedBox, false) end end

defClass("LayerCollector", "GuiBase2d", {
    creatable = false,
    props = { Enabled = P("bool", true), ResetOnSpawn = P("bool", true), ZIndexBehavior = P("enum:ZIndexBehavior", EnumTypes.ZIndexBehavior.Sibling) },
})
defClass("ScreenGui", "LayerCollector", {
    props = { DisplayOrder = P("int", 0), IgnoreGuiInset = P("bool", false), ScreenInsets = P("enum:ScreenInsets", EnumTypes.ScreenInsets.CoreUISafeInsets),
        ClipToDeviceSafeArea = P("bool", true), SafeAreaCompatibility = P("any", nil) },
})

defClass("UIComponent", "Instance", { creatable = false })
defClass("UICorner", "UIComponent", { props = { CornerRadius = P("UDim", udim(0, 8)) } })
defClass("UIStroke", "UIComponent", {
    props = { ApplyStrokeMode = E("ApplyStrokeMode"), Color = P("Color3", color(0, 0, 0)), Enabled = P("bool", true),
        LineJoinMode = E("LineJoinMode"), Thickness = P("number", 1), Transparency = P("number", 0),
        BorderStrokePosition = E("BorderStrokePosition") },
})
defClass("UIPadding", "UIComponent", {
    props = { PaddingTop = P("UDim", udim(0, 0)), PaddingBottom = P("UDim", udim(0, 0)), PaddingLeft = P("UDim", udim(0, 0)),
        PaddingRight = P("UDim", udim(0, 0)) },
})
defClass("UIGradient", "UIComponent", {
    props = { Color = P("ColorSequence", nil), Enabled = P("bool", true), Offset = P("Vector2", v2(0, 0)), Rotation = P("number", 0),
        Transparency = P("NumberSequence", nil) },
})
defClass("UIScale", "UIComponent", { props = { Scale = P("number", 1) } })
-- Lighting post effects (the window's glass blur).
defClass("PostEffect", "Instance", { creatable = false, props = { Enabled = P("bool", true) } })
defClass("BlurEffect", "PostEffect", { props = { Size = P("number", 24) } })
defClass("UIConstraint", "UIComponent", { creatable = false })
defClass("UISizeConstraint", "UIConstraint", { props = { MaxSize = P("Vector2", v2(math.huge, math.huge)), MinSize = P("Vector2", v2(0, 0)) } })
defClass("UITextSizeConstraint", "UIConstraint", { props = { MaxTextSize = P("int", 100), MinTextSize = P("int", 1) } })
defClass("UIAspectRatioConstraint", "UIConstraint", { props = { AspectRatio = P("number", 1), AspectType = P("any", nil), DominantAxis = P("any", nil) } })
defClass("UIGridStyleLayout", "UIComponent", {
    creatable = false,
    props = { FillDirection = E("FillDirection"), HorizontalAlignment = E("HorizontalAlignment"), VerticalAlignment = E("VerticalAlignment"),
        SortOrder = P("enum:SortOrder", EnumTypes.SortOrder.LayoutOrder), AbsoluteContentSize = RO("Vector2", v2(0, 0)) },
})
defClass("UIListLayout", "UIGridStyleLayout", {
    props = { Padding = P("UDim", udim(0, 0)), Wraps = P("bool", false), HorizontalFlex = P("any", nil), VerticalFlex = P("any", nil),
        ItemLineAlignment = P("any", nil), FillDirection = P("enum:FillDirection", EnumTypes.FillDirection.Vertical) },
})
defClass("UIGridLayout", "UIGridStyleLayout", {
    props = { CellPadding = P("UDim2", udim2(0, 5, 0, 5)), CellSize = P("UDim2", udim2(0, 100, 0, 100)), FillDirectionMaxCells = P("int", 0),
        StartCorner = E("StartCorner") },
})

defClass("Folder", "Instance", {})
defClass("Sound", "Instance", {
    props = { SoundId = P("string", ""), Volume = P("number", 0.5), Looped = P("bool", false), Playing = P("bool", false),
        PlaybackSpeed = P("number", 1), TimePosition = P("number", 0), IsPlaying = RO("bool", nil, function(obj) return getProp(obj, "Playing") end) },
    events = { "Ended", "Played", "Loaded" },
    methods = {
        Play = method("Play", function(self) self.Playing = true end),
        Stop = method("Stop", function(self) self.Playing = false end),
        Pause = method("Pause", function(self) self.Playing = false end),
        Resume = method("Resume", function(self) self.Playing = true end),
    },
})
defClass("GetTextBoundsParams", "Instance", {
    props = { Text = P("string", ""), Size = P("number", 14), Font = P("Font", nil), Width = P("number", math.huge), RichText = P("bool", false) },
})
defClass("Camera", "Instance", { creatable = false, props = { ViewportSize = RO("Vector2", nil, function() return M.viewport end), FieldOfView = P("number", 70) } })
defClass("Player", "Instance", {
    creatable = false,
    props = { DisplayName = P("string", ""), UserId = P("int", 0), Team = P("Instance", nil), Character = P("Instance", nil),
        AccountAge = P("int", 100) },
    methods = {
        Kick = method("Kick", function(self, msg) recordError("Kick", "Player:Kick called: " .. tostring(msg)) end),
        GetMouse = method("GetMouse", function() fail("Player:GetMouse is not mocked") end),
        GetNetworkPing = method("GetNetworkPing", function() return 0.042 end),
    },
})
defClass("BasePlayerGui", "Instance", { creatable = false })
defClass("PlayerGui", "BasePlayerGui", { creatable = false })
defClass("Team", "Instance", { props = { TeamColor = P("any", nil), AutoAssignable = P("bool", true) } })
defClass("InputObject", "Instance", {
    creatable = false,
    props = { UserInputType = E("UserInputType"), UserInputState = E("UserInputState"), KeyCode = P("enum:KeyCode", EnumTypes.KeyCode.Unknown),
        Position = P("Vector3", v3(0, 0, 0)), Delta = P("Vector3", v3(0, 0, 0)) },
    methods = { IsModifierKeyDown = method("IsModifierKeyDown", function() return false end) },
})

-- Tween ------------------------------------------------------------------------------------------
local activeTweens = setmetatable({}, { __mode = "k" }) -- instance -> property -> tween
defClass("TweenBase", "Instance", {
    creatable = false,
    props = { PlaybackState = RO("enum:PlaybackState", EnumTypes.PlaybackState.Begin) },
    events = { "Completed" },
})
local function finishTween(tween, state)
    local d = DATA[tween]
    d.props.PlaybackState = state
    fire(getSignal(tween, "Completed"), state)
end
defClass("Tween", "TweenBase", {
    creatable = false,
    props = { TweenInfo = RO("TweenInfo", nil), Instance = RO("Instance", nil) },
    methods = {
        Play = method("Play", function(self)
            local d = DATA[self]
            local target = d.props.Instance
            d.playId = (d.playId or 0) + 1
            local playId = d.playId
            d.props.PlaybackState = EnumTypes.PlaybackState.Playing
            local map = activeTweens[target]
            if not map then map = {} activeTweens[target] = map end
            for prop, value in pairs(d.goals) do
                local prior = map[prop]
                if prior and prior ~= self and DATA[prior].props.PlaybackState == EnumTypes.PlaybackState.Playing then
                    DATA[prior].playId = (DATA[prior].playId or 0) + 1
                    finishTween(prior, EnumTypes.PlaybackState.Cancelled)
                end
                map[prop] = self
                target[prop] = value
            end
            local function complete()
                if DATA[self].playId ~= playId then return end
                if DATA[self].props.PlaybackState ~= EnumTypes.PlaybackState.Playing then return end
                finishTween(self, EnumTypes.PlaybackState.Completed)
            end
            local info = DATA[d.props.TweenInfo]
            local duration = info.Time + info.DelayTime
            if duration > 0 then
                local co = coroutine.create(complete)
                addTimer(S.now + duration, co, packn())
            else
                deferFn(complete)
            end
        end),
        Cancel = method("Cancel", function(self)
            local d = DATA[self]
            if d.props.PlaybackState == EnumTypes.PlaybackState.Playing then
                d.playId = (d.playId or 0) + 1
                finishTween(self, EnumTypes.PlaybackState.Cancelled)
            end
        end),
        Pause = method("Pause", function(self) DATA[self].props.PlaybackState = EnumTypes.PlaybackState.Paused end),
    },
})

-- Parenting lint ----------------------------------------------------------------------------------
local SINGLETONS = { UICorner = "UICorner", UIPadding = "UIPadding", UIListLayout = "layout", UIGridLayout = "layout",
    UIScale = "UIScale", UIGradient = "UIGradient", UISizeConstraint = "UISizeConstraint", UIAspectRatioConstraint = "UIAspectRatioConstraint" }
lintParenting = function(obj, parent)
    local cls, pcls = DATA[obj].cls, DATA[parent].cls
    local name = cls.Name
    if classIsA(cls, "GuiObject") then
        if not (classIsA(pcls, "GuiBase2d") or pcls.Name == "Folder") then
            lint("parenting", name .. " parented to " .. pcls.Name .. " (GuiObjects only render under a GuiBase2d)")
        end
    elseif classIsA(cls, "UIComponent") then
        local ok = classIsA(pcls, "GuiObject") or (classIsA(pcls, "LayerCollector") and (name == "UIScale" or name == "UIListLayout" or name == "UIPadding" or name == "UIGridLayout"))
        if name == "UIGradient" and pcls.Name == "UIStroke" then ok = true end
        if not ok then lint("parenting", name .. " parented to " .. pcls.Name .. " (has no effect there)") end
        local family = SINGLETONS[name]
        if family then
            for _, sibling in ipairs(DATA[parent].children) do
                if sibling ~= obj and SINGLETONS[DATA[sibling].cls.Name] == family then
                    lint("duplicate", "second " .. name .. " under " .. pcls.Name .. " '" .. tostring(DATA[parent].props.Name) .. "' (Roblox only applies one)")
                    break
                end
            end
        end
    elseif name == "ScreenGui" then
        if not (pcls.Name == "PlayerGui" or pcls.Name == "CoreGui" or pcls.Name == "Folder") then
            lint("parenting", "ScreenGui parented to " .. pcls.Name)
        end
    end
end

-------------------------------------------------------------------------------------------------------
-- Instance.new
-------------------------------------------------------------------------------------------------------
local Instance = {}
function Instance.new(className, parent)
    if rawtype(className) ~= "string" then fail("invalid argument #1 to 'new' (string expected, got " .. typeof(className) .. ")") end
    local cls = Classes[className]
    if not cls or not cls.creatable then fail("Unable to create an Instance of type \"" .. className .. "\"") end
    local obj = newInstance(className)
    if parent ~= nil then obj.Parent = parent end
    return obj
end
M.newInstance = newInstance

-------------------------------------------------------------------------------------------------------
-- Services
-------------------------------------------------------------------------------------------------------
local services = {}
local function defService(name, def)
    def.creatable = false
    def.service = true
    defClass(name, "Instance", def)
end

local FS = { files = {}, folders = {} }
M.FS = FS

defClass("DataModel", "Instance", {
    creatable = false,
    props = { PlaceId = RO("int", 1818), GameId = RO("int", 1), JobId = RO("string", "mock-job"), CreatorId = RO("int", 1),
        PlaceVersion = RO("int", 1), Workspace = RO("Instance", nil, function() return services.Workspace end) },
    events = { "Loaded", "Close" },
    methods = {
        GetService = method("GetService", function(self, name)
            local s = services[name]
            if not s then fail("'" .. tostring(name) .. "' is not a valid Service name") end
            return s
        end),
        FindService = method("FindService", function(self, name) return services[name] end),
        IsLoaded = method("IsLoaded", function() return true end),
        HttpGet = method("HttpGet", function(self, url) return M.httpGet(url) end),
        HttpGetAsync = method("HttpGetAsync", function(self, url) return M.httpGet(url) end),
        BindToClose = method("BindToClose", function() end),
    },
})
local game = newInstance("DataModel")
DATA[game].props.Name = "Game"

defService("Workspace", { props = { CurrentCamera = P("Instance", nil) } })
defService("CoreGui", {})
defService("Players", {
    props = { LocalPlayer = RO("Instance", nil), MaxPlayers = RO("int", 12) },
    events = { "PlayerAdded", "PlayerRemoving" },
    methods = {
        GetPlayers = method("GetPlayers", function(self)
            local out = {}
            for _, c in ipairs(DATA[self].children) do if DATA[c].cls.Name == "Player" then table.insert(out, c) end end
            return out
        end),
        GetPlayerByUserId = method("GetPlayerByUserId", function(self, id)
            for _, c in ipairs(DATA[self].children) do if getProp(c, "UserId") == id then return c end end
        end),
        GetUserThumbnailAsync = method("GetUserThumbnailAsync", function(self, userId, thumbType, thumbSize)
            if rawtype(userId) ~= "number" then fail("GetUserThumbnailAsync: userId must be a number") end
            if not enumOf(thumbType, "ThumbnailType") then fail("GetUserThumbnailAsync: argument #2 must be Enum.ThumbnailType") end
            if not enumOf(thumbSize, "ThumbnailSize") then fail("GetUserThumbnailAsync: argument #3 must be Enum.ThumbnailSize") end
            return "rbxthumb://type=AvatarHeadShot&id=" .. userId .. "&w=48&h=48", true
        end),
    },
})
defService("Teams", {
    methods = {
        GetTeams = method("GetTeams", function(self)
            local out = {}
            for _, c in ipairs(DATA[self].children) do if DATA[c].cls.Name == "Team" then table.insert(out, c) end end
            return out
        end),
    },
})
defService("RunService", {
    events = { "RenderStepped", "Heartbeat", "Stepped", "PreRender", "PreSimulation", "PostSimulation", "PreAnimation" },
    methods = {
        IsStudio = method("IsStudio", function() return false end),
        IsClient = method("IsClient", function() return true end),
        IsServer = method("IsServer", function() return false end),
        IsRunning = method("IsRunning", function() return true end),
        BindToRenderStep = method("BindToRenderStep", function(self, name, priority, fn)
            DATA[self].renderBinds = DATA[self].renderBinds or {}
            DATA[self].renderBinds[name] = fn
        end),
        UnbindFromRenderStep = method("UnbindFromRenderStep", function(self, name)
            if DATA[self].renderBinds then DATA[self].renderBinds[name] = nil end
        end),
    },
})
defService("TweenService", {
    methods = {
        Create = method("Create", function(self, instance, info, goals)
            if not isInstance(instance) then fail("TweenService:Create: argument #1 must be an Instance, got " .. typeof(instance)) end
            if typeof(info) ~= "TweenInfo" then fail("TweenService:Create: argument #2 must be a TweenInfo, got " .. typeof(info)) end
            if rawtype(goals) ~= "table" or TYPE[goals] then fail("TweenService:Create: argument #3 must be a table") end
            local d = DATA[instance]
            local copy = {}
            for prop, value in pairs(goals) do
                local spec = d.cls.props[prop]
                if not spec or spec.ro then
                    fail("TweenService:Create no property named '" .. tostring(prop) .. "' for object '" .. tostring(d.props.Name) .. "'")
                end
                local ptype = spec.type == "int" and "number" or spec.type
                if not TWEENABLE[ptype] then
                    fail("TweenService:Create property named '" .. prop .. "' on object '" .. tostring(d.props.Name) .. "' is not a data type that can be tweened")
                end
                local vtype = typeof(value)
                if vtype == "boolean" then vtype = "bool" end
                if vtype ~= ptype then
                    fail("TweenService:Create property named '" .. prop .. "' cannot be tweened due to type mismatch (property is a '" .. ptype .. "', but given type is '" .. vtype .. "')")
                end
                copy[prop] = value
            end
            local tween = newInstance("Tween")
            DATA[tween].props.TweenInfo = info
            DATA[tween].props.Instance = instance
            DATA[tween].goals = copy
            return tween
        end),
        GetValue = method("GetValue", function(self, alpha) return alpha end),
    },
})
defService("TextService", {
    methods = {
        GetTextSize = method("GetTextSize", function(self, text, size, font, frame)
            if rawtype(text) ~= "string" then fail("GetTextSize: argument #1 must be a string") end
            if rawtype(size) ~= "number" then fail("GetTextSize: argument #2 must be a number") end
            if not enumOf(font, "Font") then fail("GetTextSize: argument #3 must be an Enum.Font") end
            if typeof(frame) ~= "Vector2" then fail("GetTextSize: argument #4 must be a Vector2") end
            return v2(math.min(#text * size * 0.5, DATA[frame].X), size)
        end),
        GetTextBoundsAsync = method("GetTextBoundsAsync", function(self, params)
            if not isInstance(params) or DATA[params].cls.Name ~= "GetTextBoundsParams" then
                fail("GetTextBoundsAsync: argument #1 must be a GetTextBoundsParams")
            end
            if getProp(params, "Font") == nil then fail("GetTextBoundsAsync: params.Font must be set") end
            local text, size = getProp(params, "Text"), getProp(params, "Size")
            return v2(math.min(#text * size * 0.5, getProp(params, "Width")), size)
        end),
    },
})
defService("HttpService", {
    props = { HttpEnabled = P("bool", true) },
    methods = {
        JSONEncode = method("JSONEncode", function(self, value)
            local ok, result = host.json_encode(value, typeof)
            if not ok then fail("JSONEncode: " .. tostring(result)) end
            return result
        end),
        JSONDecode = method("JSONDecode", function(self, text)
            if rawtype(text) ~= "string" then fail("JSONDecode: argument #1 must be a string") end
            local ok, result = host.json_decode(text)
            if not ok then fail("Can't parse JSON: " .. tostring(result)) end
            return result
        end),
        GenerateGUID = method("GenerateGUID", function(self, wrap)
            S.seq = S.seq + 1
            local guid = string.format("00000000-0000-4000-8000-%012d", S.seq)
            if wrap == false then return guid end
            return "{" .. guid .. "}"
        end),
        UrlEncode = method("UrlEncode", function(self, s)
            return (tostring(s):gsub("[^%w%-_%.~]", function(c) return string.format("%%%02X", string.byte(c)) end))
        end),
    },
})
local keysDown, buttonsDown = {}, {}
M.mouse = v2(0, 0)
defService("UserInputService", {
    props = { TouchEnabled = RO("bool", false), KeyboardEnabled = RO("bool", true), MouseEnabled = RO("bool", true),
        GamepadEnabled = RO("bool", false), AccelerometerEnabled = RO("bool", false), GyroscopeEnabled = RO("bool", false),
        VREnabled = RO("bool", false), MouseBehavior = E("MouseBehavior"), MouseIconEnabled = P("bool", true),
        MouseDeltaSensitivity = P("number", 1), OnScreenKeyboardVisible = RO("bool", false), ModalEnabled = P("bool", false) },
    events = { "InputBegan", "InputChanged", "InputEnded", "TextBoxFocused", "TextBoxFocusReleased", "TouchStarted",
        "TouchEnded", "TouchMoved", "TouchTap", "WindowFocused", "WindowFocusReleased", "LastInputTypeChanged", "JumpRequest" },
    methods = {
        GetMouseLocation = method("GetMouseLocation", function() return M.mouse end),
        GetMouseDelta = method("GetMouseDelta", function() return v2(0, 0) end),
        GetFocusedTextBox = method("GetFocusedTextBox", function() return focusedBox end),
        IsKeyDown = method("IsKeyDown", function(self, key)
            if not enumOf(key, "KeyCode") then fail("IsKeyDown: argument #1 must be an Enum.KeyCode, got " .. typeof(key)) end
            return keysDown[DATA[key].Name] == true
        end),
        IsMouseButtonPressed = method("IsMouseButtonPressed", function(self, button)
            if not enumOf(button, "UserInputType") then fail("IsMouseButtonPressed: argument #1 must be an Enum.UserInputType") end
            return buttonsDown[DATA[button].Name] == true
        end),
        GetKeysPressed = method("GetKeysPressed", function() return {} end),
        GetMouseButtonsPressed = method("GetMouseButtonsPressed", function() return {} end),
        GetLastInputType = method("GetLastInputType", function() return EnumTypes.UserInputType.MouseMovement end),
        GetStringForKeyCode = method("GetStringForKeyCode", function(self, key) return DATA[key].Name end),
    },
})
defService("GuiService", { props = { MenuIsOpen = RO("bool", false) }, methods = { GetGuiInset = method("GetGuiInset", function() return v2(0, 58), v2(0, 0) end) } })
defService("StarterGui", { methods = { SetCore = method("SetCore", function() end), GetCore = method("GetCore", function() return nil end) } })
defService("Lighting", {})
defService("ReplicatedStorage", {})
defService("SoundService", {})
defService("ContentProvider", { methods = { PreloadAsync = method("PreloadAsync", function() end) } })
defService("MarketplaceService", { methods = { GetProductInfo = method("GetProductInfo", function(self, id)
    return { Name = "Mock Place", AssetId = id, IconImageAssetId = 0 }
end) } })

for _, name in ipairs({ "Workspace", "CoreGui", "Players", "Teams", "RunService", "TweenService", "TextService", "HttpService",
    "UserInputService", "GuiService", "StarterGui", "Lighting", "ReplicatedStorage", "SoundService", "ContentProvider", "MarketplaceService" }) do
    local s = newInstance(name)
    DATA[s].props.Name = name
    services[name] = s
    setParent(s, game, true)
end
UIS = services.UserInputService
M.services = services
M.game = game

local camera = newInstance("Camera")
DATA[camera].props.Name = "Camera"
setParent(camera, services.Workspace, true)
DATA[services.Workspace].props.CurrentCamera = camera

local hiddenUI = newInstance("Folder")
DATA[hiddenUI].props.Name = "HiddenUI"
DATA[hiddenUI].locked = true
setParent(hiddenUI, services.CoreGui, true)
M.hiddenUI = hiddenUI

local playerCount = 0
function M.addPlayer(name, displayName, local_)
    playerCount = playerCount + 1
    local player = newInstance("Player")
    local d = DATA[player]
    d.props.Name = name
    d.props.DisplayName = displayName or name
    d.props.UserId = 1000 + playerCount
    local gui = newInstance("PlayerGui")
    DATA[gui].props.Name = "PlayerGui"
    setParent(gui, player, true)
    setParent(player, services.Players, true)
    if local_ then DATA[services.Players].props.LocalPlayer = player
    else fireEvent(services.Players, "PlayerAdded", player) end
    return player
end
function M.removePlayer(player)
    fireEvent(services.Players, "PlayerRemoving", player)
    setParent(player, nil, true)
end
M.localPlayer = M.addPlayer("FishyTester", "Fishy", true)

function M.addTeam(name)
    local team = newInstance("Team")
    DATA[team].props.Name = name
    setParent(team, services.Teams, true)
    return team
end

-------------------------------------------------------------------------------------------------------
-- Executor environment: files, HttpGet, loadstring
-------------------------------------------------------------------------------------------------------
local function normPath(path)
    if rawtype(path) ~= "string" then fail("path must be a string, got " .. typeof(path)) end
    path = path:gsub("\\", "/"):gsub("/+", "/"):gsub("/$", "")
    return path
end
local function dirname(path) return path:match("^(.*)/[^/]*$") end

local function writefile(path, content)
    path = normPath(path)
    if rawtype(content) ~= "string" then fail("writefile: content must be a string, got " .. typeof(content)) end
    local dir = dirname(path)
    if dir and not FS.folders[dir] then fail("writefile: folder '" .. dir .. "' does not exist") end
    if FS.folders[path] then fail("writefile: '" .. path .. "' is a folder") end
    FS.files[path] = content
end
local function appendfile(path, content)
    path = normPath(path)
    writefile(path, (FS.files[path] or "") .. tostring(content))
end
local function readfile(path)
    path = normPath(path)
    local content = FS.files[path]
    if content == nil then fail("readfile: file '" .. path .. "' does not exist") end
    return content
end
local function isfile(path) return FS.files[normPath(path)] ~= nil end
local function isfolder(path) return FS.folders[normPath(path)] == true end
local function makefolder(path)
    path = normPath(path)
    local acc = nil
    for part in path:gmatch("[^/]+") do
        acc = acc and (acc .. "/" .. part) or part
        if FS.files[acc] then fail("makefolder: '" .. acc .. "' is a file") end
        FS.folders[acc] = true
    end
end
local function listfiles(path)
    path = normPath(path)
    if not FS.folders[path] then fail("listfiles: folder '" .. path .. "' does not exist") end
    local out = {}
    local prefix = path .. "/"
    for name in pairs(FS.files) do
        if name:sub(1, #prefix) == prefix and not name:sub(#prefix + 1):find("/") then table.insert(out, name) end
    end
    for name in pairs(FS.folders) do
        if name:sub(1, #prefix) == prefix and not name:sub(#prefix + 1):find("/") then table.insert(out, name) end
    end
    table.sort(out)
    return out
end
local function delfile(path)
    path = normPath(path)
    if FS.files[path] == nil then fail("delfile: file '" .. path .. "' does not exist") end
    FS.files[path] = nil
end
local function delfolder(path)
    path = normPath(path)
    if not FS.folders[path] then fail("delfolder: folder '" .. path .. "' does not exist") end
    for name in pairs(FS.files) do if name:sub(1, #path + 1) == path .. "/" then FS.files[name] = nil end end
    for name in pairs(FS.folders) do if name == path or name:sub(1, #path + 1) == path .. "/" then FS.folders[name] = nil end end
end

local CHUNKNAMES = {}
local REPO_PREFIXES = {
    "https://raw.githubusercontent.com/centvindisc-byte/FableUI/main/",
    "https://raw.githubusercontent.com/centvindisc-byte/FableUI/refs/heads/main/",
}
function M.httpGet(url)
    if rawtype(url) ~= "string" then fail("HttpGet: url must be a string, got " .. typeof(url)) end
    for _, prefix in ipairs(REPO_PREFIXES) do
        if url:sub(1, #prefix) == prefix then
            local rel = url:sub(#prefix + 1):gsub("%?.*$", "")
            if rel == "Library.lua" or rel:match("^addons/[%w_]+%.lua$") or rel:match("^examples/[%w_]+%.lua$") then
                local content = host.read_repo_file(rel)
                if content then
                    table.insert(M.httpLog, { url = url, ok = true })
                    CHUNKNAMES[content] = rel
                    return content
                end
            end
        end
    end
    table.insert(M.httpLog, { url = url, ok = false })
    fail("HttpGet failed: HTTP 404 (mock has no network; refused " .. url .. ")")
end

-------------------------------------------------------------------------------------------------------
-- Globals
-------------------------------------------------------------------------------------------------------
-- Luau additions to the standard library.
local xstring = string
xstring.split = xstring.split or function(s, sep)
    if rawtype(s) ~= "string" then fail("invalid argument #1 to 'split' (string expected)") end
    sep = sep or ","
    local out = {}
    if sep == "" then
        for i = 1, #s do out[i] = s:sub(i, i) end
        return out
    end
    local start = 1
    while true do
        local i, j = string.find(s, sep, start, true)
        if not i then table.insert(out, s:sub(start)) break end
        table.insert(out, s:sub(start, i - 1))
        start = j + 1
    end
    return out
end

local xtable = {}
for k, v in pairs(table) do xtable[k] = v end
xtable.unpack = unpack
xtable.pack = function(...) return packn(...) end
xtable.clear = function(t) if rawtype(t) ~= "table" then fail("invalid argument #1 to 'clear' (table expected)") end for k in pairs(t) do t[k] = nil end end
xtable.find = function(t, v, init)
    if rawtype(t) ~= "table" then fail("invalid argument #1 to 'find' (table expected)") end
    for i = init or 1, #t do if t[i] == v then return i end end
    return nil
end
xtable.clone = function(t)
    if rawtype(t) ~= "table" then fail("invalid argument #1 to 'clone' (table expected)") end
    local out = {} for k, v in pairs(t) do out[k] = v end return setmetatable(out, getmetatable(t))
end
xtable.create = function(n, v) local out = {} for i = 1, n do out[i] = v end return out end
xtable.freeze = function(t) return t end
xtable.isfrozen = function() return false end
xtable.move = function(a, f, e, t, b) b = b or a for i = f, e do b[t + i - f] = a[i] end return b end
xtable.getn = nil
xtable.foreach, xtable.foreachi, xtable.maxn = nil, nil, nil

local xmath = {}
for k, v in pairs(math) do xmath[k] = v end
xmath.clamp = function(x, lo, hi)
    x, lo, hi = num(x, "clamp", 1), num(lo, "clamp", 2), num(hi, "clamp", 3)
    if lo > hi then fail("invalid argument #3 to 'clamp' (max must be greater than or equal to min)") end
    if x < lo then return lo end
    if x > hi then return hi end
    return x
end
xmath.round = function(x) x = num(x, "round", 1) if x >= 0 then return math.floor(x + 0.5) end return math.ceil(x - 0.5) end
xmath.sign = function(x) x = num(x, "sign", 1) if x > 0 then return 1 elseif x < 0 then return -1 end return 0 end
xmath.noise = function() return 0 end
xmath.lerp = function(a, b, t) return a + (b - a) * t end
xmath.pow, xmath.ldexp, xmath.frexp, xmath.mod = math.pow, math.ldexp, math.frexp, nil

local xos = { clock = function() if M.virtualClock then return 1000 + S.now end return os.clock() end,
    time = os.time, date = os.date, difftime = os.difftime }

local sandboxTraceback = function(msg, level)
    if rawtype(msg) == "thread" then return debug.traceback(msg, level) end
    return debug.traceback(msg, (level or 1) + 1)
end
local xdebug = {
    traceback = sandboxTraceback,
    info = function(a, b)
        local info = debug.getinfo(rawtype(a) == "number" and a + 1 or a, "Sln")
        if not info then return nil end
        local out = {}
        for c in tostring(b):gmatch(".") do
            if c == "s" then table.insert(out, info.short_src)
            elseif c == "l" then table.insert(out, info.currentline)
            elseif c == "n" then table.insert(out, info.name) end
        end
        return unpack(out)
    end,
    profilebegin = function() end,
    profileend = function() end,
}

-- pcall/xpcall that can yield (as in Luau) and that record what they swallowed.
local function isCFunction(f)
    local info = debug.getinfo(f, "S")
    return info and info.what == "C"
end
local function recordSwallowed(err, co)
    local trace = co and debug.traceback(co, tostring(err)) or tostring(err)
    table.insert(M.swallowed, { msg = tostring(err), trace = trace, at = callerLocation() })
end
local function sandboxPcall(f, ...)
    if rawtype(f) ~= "function" or isCFunction(f) then
        local res = packn(pcall(f, ...))
        if not res[1] then recordSwallowed(res[2], nil) end
        return unpack(res, 1, res.n)
    end
    local co = coroutine.create(f)
    local res = packn(coroutine.resume(co, ...))
    while true do
        if not res[1] then
            recordSwallowed(res[2], co)
            return false, res[2]
        end
        if coroutine.status(co) == "dead" then return unpack(res, 1, res.n) end
        res = packn(coroutine.resume(co, coroutine.yield(unpack(res, 2, res.n))))
    end
end
local function sandboxXpcall(f, handler, ...)
    local args = packn(...)
    local res = packn(sandboxPcall(function() return f(unpack(args, 1, args.n)) end))
    if res[1] then return unpack(res, 1, res.n) end
    if handler == sandboxTraceback then return false, M.swallowed[#M.swallowed].trace end
    return false, handler(res[2])
end

local warnLocation = function() return callerLocation() end
local GENV, SHARED_G, SHARED = {}, {}, {}
M.genv = GENV

local task = {
    spawn = function(fn, ...)
        if rawtype(fn) ~= "function" and rawtype(fn) ~= "thread" then fail("invalid argument #1 to 'spawn' (function or thread expected)") end
        return spawnFn(fn, ...)
    end,
    defer = function(fn, ...)
        if rawtype(fn) ~= "function" and rawtype(fn) ~= "thread" then fail("invalid argument #1 to 'defer' (function or thread expected)") end
        return deferFn(fn, ...)
    end,
    delay = function(t, fn, ...)
        if rawtype(fn) ~= "function" and rawtype(fn) ~= "thread" then fail("invalid argument #2 to 'delay' (function or thread expected)") end
        local co = rawtype(fn) == "thread" and fn or coroutine.create(fn)
        addTimer(S.now + math.max(0, num(t, "delay", 1)), co, packn(...))
        return co
    end,
    wait = function(t)
        local co = M.current
        if not co then fail("task.wait called outside a scheduled thread") end
        t = math.max(num(t, "wait", 1), 1 / 60)
        S.seq = S.seq + 1
        table.insert(S.timers, { at = S.now + t, co = co, wait = true, start = S.now, seq = S.seq })
        return coroutine.yield()
    end,
    cancel = function(co)
        if rawtype(co) ~= "thread" then fail("invalid argument #1 to 'cancel' (thread expected)") end
        CANCELLED[co] = true
    end,
    synchronize = function() end,
    desynchronize = function() end,
}

local BASE = {
    -- Lua / Luau
    assert = assert, error = error, ipairs = ipairs, next = next, pairs = pairs, pcall = sandboxPcall, xpcall = sandboxXpcall,
    rawequal = rawequal, rawget = rawget, rawset = rawset, select = select, setmetatable = setmetatable,
    getmetatable = getmetatable, tonumber = tonumber, tostring = tostring, type = type, unpack = unpack, newproxy = newproxy,
    rawlen = function(t) return #t end,
    string = xstring, table = xtable, math = xmath, os = xos, coroutine = coroutine, debug = xdebug,
    print = function(...)
        local parts = {}
        for i = 1, select("#", ...) do parts[i] = tostring((select(i, ...))) end
        table.insert(M.prints, table.concat(parts, " "))
    end,
    warn = function(...)
        local parts = {}
        for i = 1, select("#", ...) do parts[i] = tostring((select(i, ...))) end
        table.insert(M.warnings, { msg = table.concat(parts, " "), at = warnLocation() })
    end,
    -- Roblox
    typeof = typeof, game = game, Game = game, workspace = services.Workspace, Workspace = services.Workspace,
    Instance = Instance, Enum = Enum, Color3 = Color3, UDim = UDim, UDim2 = UDim2, Vector2 = Vector2, Vector3 = Vector3,
    Rect = Rect, Font = Font, TweenInfo = TweenInfo, ColorSequence = ColorSequence, ColorSequenceKeypoint = ColorSequenceKeypoint,
    NumberSequence = NumberSequence, NumberSequenceKeypoint = NumberSequenceKeypoint, NumberRange = NumberRange,
    task = task,
    wait = function(t) local e = task.wait(t) return e, S.now end,
    delay = function(t, fn) return task.delay(t, fn) end,
    spawn = function(fn) return task.defer(fn) end,
    tick = function() return 1700000000 + S.now end,
    time = function() return S.now end,
    elapsedTime = function() return S.now end,
    _G = SHARED_G, shared = SHARED,
    -- Executor
    getgenv = function() return GENV end,
    gethui = function() return hiddenUI end,
    writefile = writefile, readfile = readfile, appendfile = appendfile, isfile = isfile, isfolder = isfolder,
    makefolder = makefolder, listfiles = listfiles, delfile = delfile, delfolder = delfolder,
}
BASE.loadstring = function(src, chunkname)
    if rawtype(src) ~= "string" then fail("invalid argument #1 to 'loadstring' (string expected, got " .. typeof(src) .. ")") end
    local name = chunkname or ("=" .. (CHUNKNAMES[src] or "loadstring"))
    local fn, err = loadstring(src, name)
    if fn then setfenv(fn, M.env) end
    return fn, err
end
M.base = BASE

-- Feature-detection globals: reading these returns nil (as on an executor that lacks them).
local OPTIONAL = { cloneref = true, syn = true, protectgui = true, setclipboard = true, toclipboard = true, identifyexecutor = true,
    getexecutorname = true, KRNL_LOADED = true, getcustomasset = true, getsynasset = true, request = true, http_request = true,
    script = true, Drawing = true, isrbxactive = true, iswindowactive = true, setfpscap = true, fluxus = true, getrenv = true,
    getsenv = true, hookfunction = true, newcclosure = true, checkcaller = true, getconnections = true, firesignal = true,
    getnamecallmethod = true, getrawmetatable = true, setreadonly = true, isreadonly = true, gethiddenproperty = true,
    sethiddenproperty = true, queue_on_teleport = true, queueonteleport = true, mouse1click = true, fireclickdetector = true }
M.OPTIONAL = OPTIONAL

M.env = setmetatable({}, {
    __index = function(_, key)
        local v = BASE[key]
        if v ~= nil then return v end
        v = GENV[key]
        if v ~= nil then return v end
        if OPTIONAL[key] then
            M.optionalReads[key] = (M.optionalReads[key] or 0) + 1
            return nil
        end
        fail("strict mode: read of unknown global '" .. tostring(key) .. "'")
    end,
    __newindex = function(_, key)
        fail("strict mode: assignment to global '" .. tostring(key) .. "' (missing 'local'?)")
    end,
})

-- The environment the test suite runs in: the same globals, no strictness, plus the harness.
M.testEnv = setmetatable({ M = M }, {
    __index = function(_, key)
        local v = BASE[key]
        if v ~= nil then return v end
        v = GENV[key]
        if v ~= nil then return v end
        return _G[key]
    end,
})

-------------------------------------------------------------------------------------------------------
-- Driving the interface
-------------------------------------------------------------------------------------------------------
function M.advance(seconds, frame)
    frame = frame or (1 / 60)
    local target = S.now + (seconds or frame)
    M.flush()
    while S.now < target - 1e-9 do
        S.now = math.min(target, S.now + frame)
        fireEvent(services.RunService, "PreRender", frame)
        fireEvent(services.RunService, "RenderStepped", frame)
        fireEvent(services.RunService, "Stepped", S.now, frame)
        fireEvent(services.RunService, "Heartbeat", frame)
        runTimers()
        M.flush()
    end
end

-- Fires AbsoluteSize/AbsolutePosition change signals for every instance whose geometry moved.
local lastGeometry = setmetatable({}, { __mode = "k" })
function M.relayout()
    for obj in pairs(liveInstances) do
        local d = DATA[obj]
        if not d.destroyed and classIsA(d.cls, "GuiBase2d") and (d.propSignals.AbsoluteSize or d.propSignals.AbsolutePosition) then
            local x, y, w, h = absRect(obj)
            local last = lastGeometry[obj] or { 0, 0, 0, 0 }
            lastGeometry[obj] = { x, y, w, h }
            if (last[3] ~= w or last[4] ~= h) and d.propSignals.AbsoluteSize then fire(d.propSignals.AbsoluteSize) end
            if (last[1] ~= x or last[2] ~= y) and d.propSignals.AbsolutePosition then fire(d.propSignals.AbsolutePosition) end
        end
    end
    M.flush()
end

-- Is the GuiObject actually on screen (itself and every ancestor visible, inside an enabled ScreenGui
-- that lives in the DataModel)?
function M.isShown(gui)
    local cur = gui
    while cur do
        local d = DATA[cur]
        if d.destroyed then return false, fullName(gui) .. " is destroyed" end
        if classIsA(d.cls, "GuiObject") and getProp(cur, "Visible") == false then
            return false, fullName(cur) .. " is not Visible"
        end
        if classIsA(d.cls, "LayerCollector") then
            if not getProp(cur, "Enabled") then return false, "ScreenGui disabled" end
            local root = d.parent
            while root and DATA[root].cls.Name ~= "DataModel" do root = DATA[root].parent end
            if not root then return false, "ScreenGui is not in the DataModel" end
            return true
        end
        cur = d.parent
    end
    return false, fullName(gui) .. " is not inside a ScreenGui"
end

local function inputObject(kind, state, key, x, y)
    local input = newInstance("InputObject")
    local d = DATA[input]
    d.props.Name = "InputObject"
    d.props.UserInputType = EnumTypes.UserInputType[kind]
    d.props.UserInputState = EnumTypes.UserInputState[state]
    if key then d.props.KeyCode = EnumTypes.KeyCode[key] end
    d.props.Position = v3(x or DATA[M.mouse].X, y or DATA[M.mouse].Y, 0)
    return input
end
M.inputObject = inputObject

local function center(gui)
    local x, y, w, h = absRect(gui)
    return x + w / 2, y + h / 2
end
M.center = center

local function assertShown(gui, action)
    if not isInstance(gui) then error(action .. ": target is not an Instance (" .. typeof(gui) .. ")", 3) end
    local ok, why = M.isShown(gui)
    if not ok then error(action .. " on hidden element: " .. tostring(why), 3) end
    if getProp(gui, "Interactable") == false then error(action .. ": " .. fullName(gui) .. " is not Interactable", 3) end
end

function M.moveMouse(x, y, target)
    M.mouse = v2(x, y)
    local input = inputObject("MouseMovement", "Change", nil, x, y)
    fireEvent(UIS, "InputChanged", input, false)
    if target then fireEvent(target, "InputChanged", input) end
    M.flush()
end

function M.hover(gui)
    assertShown(gui, "hover")
    local x, y = center(gui)
    M.mouse = v2(x, y)
    fireEvent(gui, "MouseEnter", x, y)
    M.flush()
end
function M.leave(gui)
    fireEvent(gui, "MouseLeave", DATA[M.mouse].X, DATA[M.mouse].Y)
    M.flush()
end

-- Mouse down / up on a GUI element at a point (default: its centre).
function M.press(gui, button, x, y)
    button = button or 1
    assertShown(gui, "press")
    if M.strictFocus then M._pressReleasesFocus(gui) end
    if not x then x, y = center(gui) end
    M.mouse = v2(x, y)
    local kind = "MouseButton" .. button
    buttonsDown[kind] = true
    local input = inputObject(kind, "Begin", nil, x, y)
    fireEvent(UIS, "InputBegan", input, true)
    fireEvent(gui, "InputBegan", input)
    if classIsA(DATA[gui].cls, "GuiButton") then fireEvent(gui, "MouseButton" .. button .. "Down", x, y) end
    M.flush()
end
function M.release(gui, button, x, y, click)
    button = button or 1
    if not x then x, y = DATA[M.mouse].X, DATA[M.mouse].Y end
    M.mouse = v2(x, y)
    local kind = "MouseButton" .. button
    buttonsDown[kind] = nil
    local input = inputObject(kind, "End", nil, x, y)
    fireEvent(UIS, "InputEnded", input, true)
    if gui then
        fireEvent(gui, "InputEnded", input)
        if classIsA(DATA[gui].cls, "GuiButton") then
            fireEvent(gui, "MouseButton" .. button .. "Up", x, y)
            if click ~= false then
                fireEvent(gui, "MouseButton" .. button .. "Click")
                if button == 1 then fireEvent(gui, "Activated", input, 1) end
            end
        end
    end
    M.flush()
end
function M.click(gui, button)
    assertShown(gui, "click")
    M.press(gui, button)
    M.release(gui, button)
end
function M.rightClick(gui) M.click(gui, 2) end

-- A click on empty screen space (closes popups).
function M.clickAt(x, y)
    if M.strictFocus then M._pressReleasesFocus(nil) end
    M.mouse = v2(x, y)
    buttonsDown.MouseButton1 = true
    fireEvent(UIS, "InputBegan", inputObject("MouseButton1", "Begin", nil, x, y), false)
    M.flush()
    buttonsDown.MouseButton1 = nil
    fireEvent(UIS, "InputEnded", inputObject("MouseButton1", "End", nil, x, y), false)
    M.flush()
end

-- Press on a GUI element, move in steps, release (globally, as Roblox delivers it).
function M.drag(gui, x1, y1, x2, y2, steps)
    steps = steps or 4
    M.press(gui, 1, x1, y1)
    for i = 1, steps do
        local x = x1 + (x2 - x1) * i / steps
        local y = y1 + (y2 - y1) * i / steps
        M.moveMouse(x, y, gui)
    end
    M.release(gui, 1, x2, y2, false)
end

-- A mouse button pressed / released over the game world (not over any GUI).
function M.mouseDown(button)
    local kind = "MouseButton" .. (button or 1)
    buttonsDown[kind] = true
    fireEvent(UIS, "InputBegan", inputObject(kind, "Begin"), false)
    M.flush()
end
function M.mouseUp(button)
    local kind = "MouseButton" .. (button or 1)
    buttonsDown[kind] = nil
    fireEvent(UIS, "InputEnded", inputObject(kind, "End"), false)
    M.flush()
end

M.notes = {}
function M.note(msg) table.insert(M.notes, tostring(msg)) end

function M.keyDown(name, processed)
    if processed == nil then processed = focusedBox ~= nil end
    keysDown[name] = true
    fireEvent(UIS, "InputBegan", inputObject("Keyboard", "Begin", name), processed)
    M.flush()
end
function M.keyUp(name, processed)
    if processed == nil then processed = focusedBox ~= nil end
    keysDown[name] = nil
    fireEvent(UIS, "InputEnded", inputObject("Keyboard", "End", name), processed)
    M.flush()
end
function M.tapKey(name, processed)
    M.keyDown(name, processed)
    M.keyUp(name, processed)
end

-- Click into a TextBox, type text one character at a time, then leave it (Enter or click away).
function M.type(box, text, opts)
    opts = opts or {}
    assertShown(box, "type")
    if DATA[box].cls.Name ~= "TextBox" then error("type: target is a " .. DATA[box].cls.Name .. ", not a TextBox", 2) end
    box:CaptureFocus()
    M.flush()
    if focusedBox ~= box then return false end -- the box refused focus
    if getProp(box, "TextEditable") then
        local first = 1
        if opts.replace ~= false then
            -- Select all, then type: the first key press replaces the whole text.
            box.Text = text:sub(1, 1)
            M.flush()
            first = 2
        end
        for i = first, #text do
            box.Text = getProp(box, "Text") .. text:sub(i, i)
            M.flush()
        end
    end
    if opts.keepFocus then return true end
    releaseFocus(box, opts.enter ~= false)
    M.flush()
    return true
end

-- Helpers for walking the tree.
function M.find(root, predicate)
    local out = {}
    eachDescendant(root, function(c) if predicate(c, DATA[c].cls.Name) then table.insert(out, c) end end)
    return out
end
function M.childOfClass(obj, className)
    for _, c in ipairs(DATA[obj].children) do if DATA[c].cls.Name == className then return c end end
    return nil
end
function M.classOf(obj) return DATA[obj].cls.Name end
function M.prop(obj, key) return getProp(obj, key) end

-- All live connections on service signals (what an unload must clean up).
function M.serviceConnections()
    local total, detail = 0, {}
    for name, s in pairs(services) do
        local d = DATA[s]
        for signalName, sig in pairs(d.signals) do
            local count = #DATA[sig].conns
            if count > 0 then
                total = total + count
                table.insert(detail, { name = name .. "." .. signalName, count = count, sites = M.connectionSites(sig) })
            end
        end
        for propName, sig in pairs(d.propSignals) do
            local count = #DATA[sig].conns
            if count > 0 then
                total = total + count
                table.insert(detail, { name = name .. ":GetPropertyChangedSignal(" .. propName .. ")", count = count, sites = M.connectionSites(sig) })
            end
        end
    end
    return total, detail
end

function M.liveCount()
    local n = 0
    for obj in pairs(liveInstances) do if not DATA[obj].destroyed then n = n + 1 end end
    return n
end

function M.setTouch(touch)
    DATA[UIS].props.TouchEnabled = touch == true
    DATA[UIS].props.KeyboardEnabled = touch ~= true
end

-- Runs a function as a top-level script thread; returns ok, err (with traceback).
function M.run(fn, ...)
    local co = coroutine.create(fn)
    local prev = M.current
    M.current = co
    local res = packn(coroutine.resume(co, ...))
    M.current = prev
    local ok, err = res[1], nil
    if not ok then err = debug.traceback(co, tostring(res[2])) end
    M.flush()
    if ok and coroutine.status(co) ~= "dead" then
        -- It yielded (task.wait): give it up to 30 virtual seconds.
        local limit = S.now + 30
        while coroutine.status(co) ~= "dead" and S.now < limit do M.advance(1 / 60) end
        if coroutine.status(co) ~= "dead" then ok, err = false, "script still yielding after 30 virtual seconds" end
    end
    return ok, err
end

return M
end
