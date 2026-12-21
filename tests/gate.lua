-------------------------------------------------------------------------------------------------------
-- FableUI join-gate tests (src/15_gate.lua), run by tests/run.py after the edge-case suite, in a
-- fresh mock. Unlike tests/edge.lua these are real tests: a failure fails the run.
--
-- The gate is the "join our Discord" popup: it shows Delay seconds after the window first opens,
-- comes back every Interval seconds while locked, and is unlocked for UnlockHours by the password,
-- which is saved (signed) to File so the next load skips it.
-------------------------------------------------------------------------------------------------------
return function(M)

M.virtualClock = true
M.scaleGeometry = true
M.strictFocus = true

local T = {}
local FILE = "FableUI/unlock.json"
local INVITE = "discord.gg/fablehub"
local PASSWORD = "Fable2027"
local HOUR = 3600

local function clearFiles()
    for path in pairs(M.FS.files) do
        if path == FILE or path:match("^GateTest/") then M.FS.files[path] = nil end
    end
    M.genv.setclipboard = nil
end

-- Every test starts with no saved unlock and no clipboard function (the test env's pcall would log
-- a failing test's error as "swallowed", so cleanup runs before each test rather than after).
local function test(name, fn)
    table.insert(T, { name = name, fn = function()
        clearFiles()
        fn()
    end })
end

local function check(cond, msg, ...)
    if not cond then error(string.format(msg or "check failed", ...), 2) end
    return cond
end
local function eq(actual, expected, what)
    if actual ~= expected then
        error(string.format("%s: expected %s, got %s", what or "value", tostring(expected), tostring(actual)), 2)
    end
end

local repo = "https://raw.githubusercontent.com/centvindisc-byte/FableUI/main/"
local HttpService = game:GetService("HttpService")

-- A fresh library and window (0.6 s after creation: the window is open, the gate's Delay not yet over).
-- The loader unloads whatever copy is still on screen.
local function fresh(info)
    local fn, err = loadstring(game:HttpGet(repo .. "Library.lua"))
    check(fn, "Library.lua failed to compile: %s", tostring(err))
    local L = fn()
    info = info or {}
    if info.Title == nil then info.Title = "Gate" end
    if info.Center == nil then info.Center = true end
    local W = L:CreateWindow(info)
    M.advance(0.6)
    M.relayout()
    if info.JoinGate ~= false then check(L.JoinGate, "Library.JoinGate is nil (JoinGate = %s)", tostring(info.JoinGate)) end
    return L, W, L.JoinGate
end

local function leftovers()
    local total, detail = M.serviceConnections()
    local lines = {}
    for _, entry in ipairs(detail) do
        table.insert(lines, entry.name .. " x" .. entry.count .. " from " .. table.concat(entry.sites, ", "))
    end
    return total, table.concat(lines, "; ")
end

-- Unloads and insists nothing is left listening on any service.
local function finish(L)
    L:Unload()
    M.flush()
    M.advance(0.5)
    local total, detail = leftovers()
    check(total == 0, "service connections left after Unload: %s", detail)
end

-- Advances in coarse frames (long waits at 1/60 s would take far too long) and settles.
local function wait(seconds)
    if seconds > 2 then M.advance(seconds - 1, 0.25) M.advance(1) else M.advance(seconds) end
    M.relayout()
end

local function shown(gui) return (M.isShown(gui)) end

-- The popup is up: flag set, card and dim on screen.
local function expectShown(G, what)
    what = what or "popup"
    check(G.Visible == true, "%s: JoinGate.Visible is %s", what, tostring(G.Visible))
    local ok, why = M.isShown(G.Frame)
    check(ok, "%s: card not on screen (%s)", what, tostring(why))
    ok, why = M.isShown(G.Dim)
    check(ok, "%s: dim not on screen (%s)", what, tostring(why))
end
-- The popup is down: flag cleared, and neither the card nor the click-eating dim left on screen.
local function expectHidden(G, what)
    what = what or "popup"
    check(G.Visible == false, "%s: JoinGate.Visible is %s", what, tostring(G.Visible))
    check(not shown(G.Frame), "%s: card still on screen", what)
    check(not shown(G.Dim), "%s: dim still on screen over the window", what)
end

-- Waits past the default Delay and expects the popup.
local function awaitGate(G)
    wait(1)
    expectShown(G, "after Delay")
end

local function closeGate(G)
    M.click(G._CloseHit)
    wait(0.6)
    expectHidden(G, "after X")
end

-- Types the password without pressing Enter, then clicks Unlock.
local function enterPassword(G, text)
    check(M.type(G._Box, text, { keepFocus = true }), "password box refused focus")
    M.click(G._UnlockHit)
    wait(0.6)
end

local function readSave(path)
    local text = M.FS.files[path or FILE]
    check(text, "no unlock file at %s (files: %s)", path or FILE, (function()
        local names = {}
        for name in pairs(M.FS.files) do table.insert(names, name) end
        table.sort(names)
        return table.concat(names, ", ")
    end)())
    local ok, data = pcall(function() return HttpService:JSONDecode(text) end)
    check(ok and type(data) == "table", "unlock file is not a JSON object: %s", text)
    return data, text
end

-- The key in the save file that holds the expiry (a number, or a numeric string, equal to UnlockedUntil).
local function expiryKey(data, expiry)
    for key, value in pairs(data) do
        if tonumber(value) and math.abs(tonumber(value) - expiry) < 1 then return key end
    end
    return nil
end

local function centre(gui)
    local x, y, w, h = M.absRect(gui)
    return x + w / 2, y + h / 2, w, h
end

-------------------------------------------------------------------------------------------------------
-- Launch
-------------------------------------------------------------------------------------------------------
test("popup shows Delay seconds after the window opens, over and centred on the window", function()
    local L, W, G = fresh()
    check(G, "Library.JoinGate is nil with the default JoinGate")
    eq(L.Toggled, true, "window open")
    eq(G.Unlocked, false, "Unlocked at launch")
    eq(G:IsUnlocked(), false, "IsUnlocked() at launch")
    eq(G.Visible, false, "Visible before Delay (0.6 s < 0.8 s)")
    check(not shown(G.Frame), "card on screen before Delay")
    awaitGate(G)
    check(G.Frame:IsDescendantOf(W.Root), "card is not inside Window.Root (%s)", M.fullName(G.Frame))
    check(G.Dim:IsDescendantOf(W.Root), "dim is not inside Window.Root (%s)", M.fullName(G.Dim))
    eq(M.classOf(G.Dim), "TextButton", "Dim class")
    eq(M.classOf(G._Box), "TextBox", "_Box class")
    check(G._Box:IsDescendantOf(G.Frame), "password box is not on the card")
    local rx, ry, rw, rh = centre(W.Root)
    local fx, fy, fw, fh = centre(G.Frame)
    check(math.abs(fx - rx) <= 2 and math.abs(fy - ry) <= 2,
        "card not centred on the window: card centre (%.1f, %.1f), window centre (%.1f, %.1f)", fx, fy, rx, ry)
    check(fw < rw and fh < rh, "card (%dx%d) is not smaller than the window (%dx%d)", fw, fh, rw, rh)
    local dx, dy, dw, dh = M.absRect(G.Dim)
    local wx, wy = M.absRect(W.Root)
    check(math.abs(dx - wx) <= 2 and math.abs(dy - wy) <= 2 and dw >= rw - 2 and dh >= rh - 2,
        "dim (%d,%d %dx%d) does not cover the window (%d,%d %dx%d)", dx, dy, dw, dh, wx, wy, rw, rh)
    L:Unload()
end)

test("X closes the popup; it stays closed until Interval (120 s) has passed, then comes back", function()
    local L, W, G = fresh()
    awaitGate(G)
    closeGate(G)
    eq(L.Toggled, true, "window still open after X")
    wait(118)
    expectHidden(G, "118 s after X")
    wait(3)
    expectShown(G, "121 s after X")
    -- Closed again: the next one is Interval after this close, not after the first.
    closeGate(G)
    wait(60)
    expectHidden(G, "60 s after the second X")
    wait(62)
    expectShown(G, "122 s after the second X")
    L:Unload()
end)

-- While the popup shows the script is paused: toggles that were on go off (their callbacks run),
-- toggled key pickers too, key binds are ignored; closing or unlocking puts back exactly what was on.
test("the popup pauses the script's toggles and key binds, and closing it resumes them", function()
    local L, W, G = fresh({ JoinGate = { Interval = 30 } })
    local box = W:AddTab("Main", "house"):AddLeftGroupbox("Stuff")
    local calls = {}
    local on = box:AddToggle("PauseOn", { Text = "on", Default = true, Callback = function(v) table.insert(calls, v) end })
    local off = box:AddToggle("PauseOff", { Text = "off", Default = false })
    local keyed = box:AddToggle("PauseKeyed", { Text = "keyed", Default = false })
    keyed:AddKeyPicker("PauseKey", { Default = "G", Mode = "Toggle", SyncToggleState = true })
    box:AddLabel("loose"):AddKeyPicker("PauseLoose", { Default = "H", Mode = "Toggle" })
    local loose = L.Options.PauseLoose
    M.tapKey("H")
    eq(loose.Toggled, true, "loose key picker toggled on by its key")
    local changes = {}
    L:OnPauseChanged(function(p) table.insert(changes, p) end)
    calls = {}
    awaitGate(G)
    eq(L.Paused, true, "Library.Paused while the popup shows")
    eq(on.Value, false, "a toggle that was on is switched off")
    eq(calls[#calls], false, "its callback ran with false")
    eq(off.Value, false, "a toggle that was off stays off")
    eq(loose.Toggled, false, "a toggled key picker is switched off")
    M.tapKey("G")
    eq(keyed.Value, false, "key binds are ignored while paused")
    eq(changes[1], true, "OnPauseChanged(true)")
    closeGate(G)
    eq(L.Paused, false, "not paused after X")
    eq(on.Value, true, "the toggle is back on after X")
    eq(calls[#calls], true, "its callback ran with true")
    eq(off.Value, false, "the other toggle stays off")
    eq(loose.Toggled, true, "the key picker is back on")
    eq(changes[#changes], false, "OnPauseChanged(false)")
    M.tapKey("G")
    eq(keyed.Value, true, "key binds work again")
    -- Unlocking resumes too.
    keyed:SetValue(false)
    wait(31)
    expectShown(G, "reminder")
    eq(on.Value, false, "paused again at the reminder")
    enterPassword(G, PASSWORD)
    eq(L.Paused, false, "not paused after unlocking")
    eq(on.Value, true, "toggle back on after unlocking")
    L:Unload()
end)

-- Cleanup pass fixes: toggles with no name pause too, changes made while paused (a script, a
-- config load) are kept for when it ends, key states read off while paused, a held key is let go.
test("pause covers unnamed toggles, keeps changes made while paused, and reads key states as off", function()
    local L, W, G = fresh({ JoinGate = { Interval = 30 } })
    local box = W:AddTab("Main", "house"):AddLeftGroupbox("Stuff")
    local unnamed = box:AddToggle(nil, { Text = "unnamed", Default = true })
    local later = box:AddToggle("PauseLater", { Text = "later", Default = false })
    local dropped = box:AddToggle("PauseDropped", { Text = "dropped", Default = true })
    box:AddLabel("always"):AddKeyPicker("PauseAlways", { Default = "J", Mode = "Always" })
    local holdCalls = {}
    box:AddLabel("hold"):AddKeyPicker("PauseHold", { Default = "K", Mode = "Hold",
        Callback = function(v) table.insert(holdCalls, v) end })
    M.keyDown("K")
    eq(holdCalls[#holdCalls], true, "hold key pressed")
    awaitGate(G)
    eq(unnamed.Value, false, "a toggle with no name is paused too")
    eq(holdCalls[#holdCalls], false, "a held key is let go when the popup shows")
    eq(L.Options.PauseAlways:GetState(), false, "key states read off while paused")
    later:SetValue(true)
    dropped:SetValue(false)
    eq(later.Value, false, "a change made while paused waits")
    M.keyUp("K")
    closeGate(G)
    eq(unnamed.Value, true, "the unnamed toggle comes back")
    eq(later.Value, true, "a toggle switched on while paused turns on when the pause ends")
    eq(dropped.Value, false, "a toggle switched off while paused stays off")
    eq(L.Options.PauseAlways:GetState(), true, "key states read normally again")
    L:Unload()
end)

test("unloading while the popup shows ends the pause for listeners", function()
    local L, W, G = fresh()
    local changes = {}
    L:OnPauseChanged(function(p) table.insert(changes, p) end)
    awaitGate(G)
    eq(L.Paused, true, "paused")
    L:Unload()
    M.flush()
    M.advance(0.1)
    eq(L.Paused, false, "Library.Paused is false after Unload")
    eq(changes[#changes], false, "listeners heard the pause end")
end)

test("Destroy removes the gate's frame loop and theme refreshers", function()
    local L, W, G = fresh()
    local F = L.__test_Fable
    local withGate = #F.Theme.Refreshers
    G:Destroy()
    check(#F.Theme.Refreshers < withGate, "refreshers removed (%d -> %d)", withGate, #F.Theme.Refreshers)
    eq(G._beat, nil, "frame loop dropped")
    L:Unload()
end)

test("a reminder that reopened the window waits if the window is hidden again", function()
    local L, W, G = fresh({ JoinGate = { Interval = 30 } })
    awaitGate(G)
    closeGate(G)
    W:Minimize()
    M.advance(1)
    local changes = {}
    L:OnPauseChanged(function(p) table.insert(changes, p) end)
    for _ = 1, 800 do
        if G.Visible then break end
        M.advance(0.05)
    end
    check(G.Visible, "the reminder came")
    -- The popup asked the window to restore; minimise again before it shows.
    W:Minimize()
    M.advance(1)
    eq(#changes, 0, "no pause started")
    eq(L.Paused, false, "not paused")
    L:Unload()
end)

test("UnlockHours = 0 still unlocks for a minute", function()
    local L, W, G = fresh({ JoinGate = { UnlockHours = 0 } })
    check(G.UnlockHours > 0, "UnlockHours clamped (%s)", tostring(G.UnlockHours))
    L:Unload()
end)

test("Close() and Show() work from code; a custom Interval is honoured", function()
    local L, W, G = fresh({ JoinGate = { Interval = 20, Delay = 0.2 } })
    wait(0.5)
    expectShown(G, "after the custom Delay")
    G:Close()
    wait(0.6)
    expectHidden(G, "after Close()")
    wait(18)
    expectHidden(G, "19 s after Close() with Interval 20")
    wait(2)
    expectShown(G, "21 s after Close() with Interval 20")
    G:Close()
    wait(0.6)
    G:Show()
    wait(0.6)
    expectShown(G, "after Show()")
    L:Unload()
end)

-------------------------------------------------------------------------------------------------------
-- Reminders bring the window back
-------------------------------------------------------------------------------------------------------
test("a reminder while the window is hidden opens the window", function()
    local L, W, G = fresh({ JoinGate = { Interval = 30 } })
    awaitGate(G)
    closeGate(G)
    L:Toggle(false)
    wait(1)
    eq(L.Toggled, false, "window hidden")
    check(not shown(W.Root), "window still on screen after Toggle(false)")
    wait(30)
    eq(L.Toggled, true, "Library.Toggled after the reminder")
    expectShown(G, "reminder with the window hidden")
    local ok, why = M.isShown(W.Root)
    check(ok, "window not on screen after the reminder (%s)", tostring(why))
    -- Show() from code does the same.
    closeGate(G)
    L:Toggle(false)
    wait(1)
    G:Show()
    wait(1)
    eq(L.Toggled, true, "Library.Toggled after Show() on a hidden window")
    expectShown(G, "Show() with the window hidden")
    L:Unload()
end)

test("a reminder while the window is minimised restores it", function()
    local L, W, G = fresh({ JoinGate = { Interval = 30 } })
    awaitGate(G)
    closeGate(G)
    W:Minimize()
    wait(2)
    eq(W.Minimized, true, "window minimised")
    check(not shown(W.Root), "window body still on screen after Minimize()")
    wait(30)
    eq(W.Minimized, false, "Window.Minimized after the reminder")
    wait(2)
    local ok, why = M.isShown(W.Root)
    check(ok, "window not on screen after the reminder restored it (%s)", tostring(why))
    expectShown(G, "reminder with the window minimised")
    L:Unload()
end)

-------------------------------------------------------------------------------------------------------
-- Password
-------------------------------------------------------------------------------------------------------
test("a wrong password shows an error and keeps the popup up", function()
    local L, W, G = fresh()
    awaitGate(G)
    eq(G._Error.Text == nil or G._Error.Text == "" or not shown(G._Error), true, "no error shown before a try")
    enterPassword(G, "fable2027")
    expectShown(G, "after a wrong password")
    eq(G.Unlocked, false, "Unlocked after a wrong password")
    check(G._Error.Text ~= "", "error label empty after a wrong password")
    check(shown(G._Error), "error label not on screen after a wrong password")
    eq(G:Unlock("nope"), false, "Unlock('nope')")
    eq(G:Unlock(""), false, "Unlock('')")
    expectShown(G, "after Unlock('nope')")
    check(M.FS.files[FILE] == nil, "a wrong password wrote the unlock file")
    L:Unload()
end)

test("typing the password and clicking Unlock unlocks for 24 h, saves the file, stops reminders", function()
    local L, W, G = fresh({ JoinGate = { Interval = 30 } })
    local now = 1800000000
    G._now = function() return now end
    awaitGate(G)
    enterPassword(G, PASSWORD)
    eq(G.Unlocked, true, "Unlocked")
    eq(G:IsUnlocked(), true, "IsUnlocked()")
    expectHidden(G, "after the right password")
    eq(G.UnlockedUntil, now + 24 * HOUR, "UnlockedUntil")
    local data, text = readSave()
    check(expiryKey(data, G.UnlockedUntil), "unlock file has no field holding the expiry %d: %s", G.UnlockedUntil, text)
    local keys = 0
    for _ in pairs(data) do keys = keys + 1 end
    check(keys >= 2, "unlock file has no signature next to the expiry: %s", text)
    -- No reminders while unlocked, and Show() is a no-op.
    wait(65)
    expectHidden(G, "65 s after unlocking (Interval 30)")
    G:Show()
    wait(0.6)
    expectHidden(G, "Show() while unlocked")
    -- Expiry after UnlockHours.
    now = now + 24 * HOUR - 1
    eq(G:IsUnlocked(), true, "IsUnlocked() one second before expiry")
    now = now + 2
    eq(G:IsUnlocked(), false, "IsUnlocked() one second after expiry")
    L:Unload()
end)

test("Unlock() trims spaces; UnlockHours, Password and File can be overridden", function()
    local L, W, G = fresh({ JoinGate = { Password = "open sesame", UnlockHours = 2, File = "GateTest/u.json" } })
    local now = 1800000000
    G._now = function() return now end
    awaitGate(G)
    eq(G:Unlock(PASSWORD), false, "default password with a custom one set")
    eq(G:Unlock("  open sesame  "), true, "custom password with spaces around it")
    eq(G.UnlockedUntil, now + 2 * HOUR, "UnlockedUntil with UnlockHours = 2")
    readSave("GateTest/u.json")
    check(M.FS.files[FILE] == nil, "default unlock file written although File was overridden")
    wait(0.6)
    expectHidden(G, "after Unlock()")
    L:Unload()
end)

-------------------------------------------------------------------------------------------------------
-- Persistence
-------------------------------------------------------------------------------------------------------
test("a saved unlock is read on the next load: no popup", function()
    local L, W, G = fresh()
    awaitGate(G)
    eq(G:Unlock(PASSWORD), true, "Unlock")
    local until1 = G.UnlockedUntil
    L:Unload()
    local L2, W2, G2 = fresh({ JoinGate = { Interval = 20 } })
    check(G2 and G2 ~= G, "the reload has no JoinGate of its own")
    eq(G2.Unlocked, true, "Unlocked after the reload")
    eq(G2:IsUnlocked(), true, "IsUnlocked() after the reload")
    check(G2.UnlockedUntil and math.abs(G2.UnlockedUntil - until1) < 1,
        "UnlockedUntil after the reload: expected %s, got %s", tostring(until1), tostring(G2.UnlockedUntil))
    wait(45)
    expectHidden(G2, "reload with a saved unlock")
    L2:Unload()
end)

test("an expired save is ignored on the next load", function()
    local L, W, G = fresh()
    local base = os.time()
    G._now = function() return base - 25 * HOUR end -- unlocked 25 h ago: expired an hour ago
    awaitGate(G)
    eq(G:Unlock(PASSWORD), true, "Unlock")
    check(G.UnlockedUntil < base, "UnlockedUntil should be in the past")
    readSave()
    L:Unload()
    local L2, W2, G2 = fresh()
    eq(G2.Unlocked, false, "Unlocked with an expired save")
    eq(G2:IsUnlocked(), false, "IsUnlocked() with an expired save")
    awaitGate(G2)
    L2:Unload()
end)

test("a tampered or corrupt save is ignored", function()
    local L, W, G = fresh()
    awaitGate(G)
    eq(G:Unlock(PASSWORD), true, "Unlock")
    local data, text = readSave()
    local key = check(expiryKey(data, G.UnlockedUntil), "unlock file has no expiry field: %s", text)
    -- Push the expiry a year out without fixing the signature.
    local pushed = tonumber(data[key]) + 365 * 24 * HOUR
    data[key] = type(data[key]) == "string" and tostring(pushed) or pushed
    M.FS.files[FILE] = HttpService:JSONEncode(data)
    L:Unload()
    local L2, W2, G2 = fresh()
    eq(G2.Unlocked, false, "Unlocked with a tampered expiry")
    eq(G2:IsUnlocked(), false, "IsUnlocked() with a tampered expiry")
    awaitGate(G2)
    L2:Unload()
    -- Garbage in the file: no error, just locked.
    M.FS.files[FILE] = "{not json"
    local L3, W3, G3 = fresh()
    eq(G3.Unlocked, false, "Unlocked with a corrupt file")
    awaitGate(G3)
    L3:Unload()
end)

test("Lock() clears the unlock and deletes the file", function()
    local L, W, G = fresh()
    awaitGate(G)
    enterPassword(G, PASSWORD)
    eq(G.Unlocked, true, "Unlocked")
    readSave()
    G:Lock()
    eq(G.Unlocked, false, "Unlocked after Lock()")
    eq(G:IsUnlocked(), false, "IsUnlocked() after Lock()")
    eq(G.UnlockedUntil, nil, "UnlockedUntil after Lock()")
    check(M.FS.files[FILE] == nil, "unlock file still there after Lock()")
    G:Show()
    wait(0.6)
    expectShown(G, "Show() after Lock()")
    L:Unload()
    local L2, W2, G2 = fresh()
    eq(G2.Unlocked, false, "Unlocked on the next load after Lock()")
    awaitGate(G2)
    L2:Unload()
end)

-------------------------------------------------------------------------------------------------------
-- Copy invite, opt-out, unload
-------------------------------------------------------------------------------------------------------
test("the invite is copied automatically each time the popup shows, and again by its button", function()
    local copied = {}
    M.genv.setclipboard = function(text) table.insert(copied, text) end
    local L, W, G = fresh({ JoinGate = { Interval = 20 } })
    eq(#copied, 0, "nothing copied before the popup shows")
    awaitGate(G)
    eq(#copied, 1, "copied when the popup shows")
    check(type(copied[1]) == "string" and copied[1]:find(INVITE, 1, true),
        "copied %q, expected the invite %s", tostring(copied[1]), INVITE)
    local copiedLabel = G.Frame:FindFirstChild("Copied", true)
    check(copiedLabel and copiedLabel.Visible, "the invite button says Copied")
    M.click(G._CopyHit)
    wait(0.3)
    eq(#copied, 2, "copied again by the button")
    expectShown(G, "after Copy")
    closeGate(G)
    wait(21)
    expectShown(G, "reminder")
    eq(#copied, 3, "copied again at the reminder")
    L:Unload()
    local L2, W2, G2 = fresh({ JoinGate = { Invite = "discord.gg/othergang" } })
    awaitGate(G2)
    check(copied[4] and copied[4]:find("discord.gg/othergang", 1, true), "custom invite not copied: %s", tostring(copied[4]))
    L2:Unload()
    -- Without setclipboard nothing errors and the popup still shows.
    M.genv.setclipboard = nil
    local L3, W3, G3 = fresh()
    awaitGate(G3)
    M.click(G3._CopyHit)
    wait(0.3)
    expectShown(G3, "Copy without setclipboard")
    L3:Unload()
end)

test("JoinGate = false: no gate, no popup, no reminders", function()
    local L, W = fresh({ JoinGate = false })
    eq(L.JoinGate, nil, "Library.JoinGate")
    wait(2)
    L:Toggle(false)
    wait(310)
    eq(L.Toggled, false, "window reopened by something with JoinGate = false")
    check(M.FS.files[FILE] == nil, "unlock file written with JoinGate = false")
    finish(L)
end)

test("Unload stops the gate: no service connections, no reminder afterwards", function()
    local L, W, G = fresh({ JoinGate = { Interval = 20 } })
    awaitGate(G)
    finish(L)
    check(not shown(G.Frame) and not shown(G.Dim), "popup still on screen after Unload")
    -- Unloaded while a reminder is pending (closed, not yet due).
    local L2, W2, G2 = fresh({ JoinGate = { Interval = 20 } })
    awaitGate(G2)
    closeGate(G2)
    finish(L2)
    wait(25)
    check(not shown(G2.Frame) and not shown(G2.Dim), "reminder fired after Unload")
    -- Unloaded before the first popup was due.
    local L3, W3, G3 = fresh()
    finish(L3)
    wait(2)
    check(not shown(G3.Frame), "first popup appeared after Unload")
end)

return T
end
