-------------------------------------------------------------------------------------------------------
-- FableUI demo, by Fishy Studios
--
-- One of every element, the tab icons, themes and configs. Nothing here touches the game: each
-- control only reports what it did. Run it in an executor:
--
--   loadstring(game:HttpGet("https://raw.githubusercontent.com/centvindisc-byte/FableUI/main/examples/demo.lua"))()
-------------------------------------------------------------------------------------------------------
local repo = "https://raw.githubusercontent.com/centvindisc-byte/FableUI/main/"
-- The "?t=" suffix skips GitHub's five-minute cache, so every run gets the newest push.
local function fetch(path)
    return game:HttpGet(repo .. path .. "?t=" .. tostring(os.time()))
end
local Library = loadstring(fetch("Library.lua"))()
local ThemeManager = loadstring(fetch("addons/ThemeManager.lua"))()
local SaveManager = loadstring(fetch("addons/SaveManager.lua"))()

local Options, Toggles = Library.Options, Library.Toggles

-- Turns any element value into a short line for a notification.
local function describe(value)
    if typeof(value) == "table" then
        local parts = {}
        for key, flag in pairs(value) do
            if flag == true then table.insert(parts, tostring(key)) end
        end
        table.sort(parts)
        return #parts > 0 and table.concat(parts, ", ") or "none"
    elseif typeof(value) == "Color3" then
        return "#" .. value:ToHex()
    end
    return tostring(value)
end

local function report(what)
    return function(value)
        Library:Notify({ Title = what, Description = describe(value), Time = 2 })
    end
end

local Window = Library:CreateWindow({
    Title = "Fable",
    -- The brand corner shows the Fable logo with discord.gg/fablehub under it, and the footer shows the
    -- game being played. Discord = "..." changes that line (false hides it).
    Center = true,
    AutoShow = true,
    ToggleKeybind = Enum.KeyCode.RightControl,
})

-- Tab icons: any Lucide name or an rbxassetid. "Misc" has none, so FableUI picks one from its name.
local Tabs = {
    Main = Window:AddTab("Main", "house", "Toggles, sliders and buttons"),
    Combat = Window:AddTab("Combat", "swords", "Dependency boxes and tabboxes"),
    Visuals = Window:AddTab("Visuals", "eye", "Colour pickers and labels"),
    Misc = Window:AddTab("Misc", nil, "Inputs and dropdowns"),
    Settings = Window:AddTab("Settings", "settings", "Menu, themes and configs"),
}

-------------------------------------------------------------------------------------------------------
-- Main: toggles, checkboxes, sliders, buttons, labels
-------------------------------------------------------------------------------------------------------
local Movement = Tabs.Main:AddLeftGroupbox("Movement", "footprints")

Movement:AddToggle("Speed", {
    Text = "Speed boost",
    Default = false,
    Tooltip = "Press F to flip it from anywhere",
    Callback = report("Speed boost"),
}):AddKeyPicker("SpeedKey", { Default = "F", Mode = "Toggle", Text = "Speed boost", SyncToggleState = true })

Movement:AddSlider("WalkSpeed", { Text = "Walk speed", Default = 16, Min = 0, Max = 120, Rounding = 0, Suffix = " st/s" })
Movement:AddSlider("JumpPower", { Text = "Jump power", Default = 50, Min = 0, Max = 200, Rounding = 1 })
Movement:AddSlider("Gravity", { Text = "Gravity", Default = 196.2, Min = 0, Max = 400, Rounding = 1, Compact = true })
Movement:AddCheckbox("InfJump", { Text = "Infinite jump", Default = false, Callback = report("Infinite jump") })
Movement:AddToggle("Noclip", { Text = "Noclip", Risky = true, Tooltip = "Risky draws the label in red" })
Movement:AddToggle("Fly", {
    Text = "Fly",
    Disabled = true,
    DisabledTooltip = "Disabled elements explain themselves on hover",
})

local Actions = Tabs.Main:AddRightGroupbox("Actions", "zap")
Actions:AddButton({
    Text = "Reset character",
    Variant = "Primary",
    Func = function() Library:Notify({ Title = "Fable", Description = "Character reset", Time = 3 }) end,
}):AddButton({
    Text = "Rejoin",
    Risky = true,
    DoubleClick = true,
    Tooltip = "Click twice to confirm",
    Func = function() Library:Notify("Rejoin confirmed", 3) end,
})
Actions:AddButton("Plain button", function() Library:Notify("Plain button pressed", 2) end)
Actions:AddDivider()
local SpeedState = Actions:AddLabel("Speed boost is off")
Toggles.Speed:OnChanged(function(on)
    SpeedState:SetText(on and "Speed boost is on" or "Speed boost is off")
end)
Actions:AddLabel("Labels can wrap. Pass true as the second argument and a long line becomes a paragraph that grows with its groupbox.", true)

-------------------------------------------------------------------------------------------------------
-- Combat: dependency box, hold keybind, tabbox, warning box
-------------------------------------------------------------------------------------------------------
Tabs.Combat:UpdateWarningBox({
    Visible = true,
    IsNormal = true,
    Title = "Dependency boxes",
    Text = "Turn on Aim assist and its settings appear underneath.",
})

local Aim = Tabs.Combat:AddLeftGroupbox("Aim assist", "crosshair")
local AimState = nil
Aim:AddToggle("AimEnabled", { Text = "Enabled", Default = false })
    :AddKeyPicker("AimKey", {
        Default = "MB2",
        Mode = "Hold",
        Text = "Aim (hold)",
        Callback = function(held)
            if AimState then AimState:SetText(held and "Aiming" or "Not aiming") end
        end,
    })
local AimBox = Aim:AddDependencyBox()
AimBox:AddSlider("AimFov", { Text = "Field of view", Default = 120, Min = 10, Max = 360, Rounding = 0, Suffix = "°" })
AimBox:AddSlider("AimSmooth", { Text = "Smoothness", Default = 0.35, Min = 0, Max = 1, Rounding = 2 })
AimBox:AddDropdown("AimPart", { Text = "Target part", Values = { "Head", "Torso", "Closest" }, Default = 1 })
AimState = AimBox:AddLabel("Not aiming")
AimBox:SetupDependencies({ { Toggles.AimEnabled, true } })

local Targets = Tabs.Combat:AddRightTabbox()
local PlayersPage = Targets:AddTab("Players")
PlayersPage:AddDropdown("TargetPlayer", {
    Text = "Target",
    SpecialType = "Player",
    ExcludeLocalPlayer = true,
    AllowNull = true,
    Callback = report("Target"),
})
PlayersPage:AddToggle("SkipFriends", { Text = "Skip friends", Default = true })
local TeamsPage = Targets:AddTab("Teams")
TeamsPage:AddDropdown("TargetTeam", { Text = "Team", SpecialType = "Team", AllowNull = true })
TeamsPage:AddToggle("TeamCheck", { Text = "Ignore teammates", Default = true })

-------------------------------------------------------------------------------------------------------
-- Visuals: colour pickers on toggles and labels
-------------------------------------------------------------------------------------------------------
local Esp = Tabs.Visuals:AddLeftGroupbox("ESP", "scan-eye")
Esp:AddToggle("EspBoxes", { Text = "Boxes", Default = true })
    :AddColorPicker("EspBoxColor", { Default = Color3.fromRGB(139, 92, 246), Title = "Box colour" })
Esp:AddToggle("EspNames", { Text = "Names", Default = true })
    :AddColorPicker("EspNameColor", { Default = Color3.fromRGB(242, 242, 244), Title = "Name colour" })
Esp:AddToggle("EspTracers", { Text = "Tracers", Default = false })
    :AddColorPicker("EspTracerColor", { Default = Color3.fromRGB(192, 132, 252), Transparency = 0.25, Title = "Tracer colour" })
Esp:AddSlider("EspDistance", { Text = "Max distance", Default = 500, Min = 50, Max = 2000, Rounding = 0, Suffix = " st" })

local World = Tabs.Visuals:AddRightGroupbox("World", "globe")
World:AddLabel("Fog colour"):AddColorPicker("FogColor", {
    Default = Color3.fromRGB(20, 20, 28),
    Title = "Fog colour",
    Callback = report("Fog colour"),
})
World:AddDropdown("TimeOfDay", { Text = "Time of day", Values = { "Morning", "Noon", "Evening", "Night" }, Default = "Noon" })
World:AddToggle("Fullbright", { Text = "Fullbright", Default = false })

-------------------------------------------------------------------------------------------------------
-- Misc: inputs and every kind of dropdown
-------------------------------------------------------------------------------------------------------
local Fields = Tabs.Misc:AddLeftGroupbox("Inputs", "keyboard")
Fields:AddInput("Message", {
    Text = "Chat message",
    Placeholder = "Type, then press Enter",
    Finished = true,
    Callback = report("Message"),
})
Fields:AddInput("Amount", { Text = "Amount", Placeholder = "Numbers only", Numeric = true, MaxLength = 6 })
Fields:AddInput("Live", { Text = "Live input", Placeholder = "Updates as you type" })

local Lists = Tabs.Misc:AddRightGroupbox("Dropdowns", "list")
Lists:AddDropdown("Mode", { Text = "Mode", Values = { "Legit", "Balanced", "Rage" }, Default = 1, Callback = report("Mode") })
Lists:AddDropdown("Hide", {
    Text = "Hide objects",
    Values = { "Trees", "Grass", "Water", "Clouds" },
    Multi = true,
    Default = { "Clouds" },
    Callback = report("Hide objects"),
})
Lists:AddDropdown("Weapon", {
    Text = "Weapon (searchable)",
    Values = { "Sword", "Bow", "Staff", "Dagger", "Axe", "Spear", "Hammer", "Scythe", "Wand", "Shield" },
    Searchable = true,
    AllowNull = true,
})

-------------------------------------------------------------------------------------------------------
-- Settings: menu keybind, keybind list, watermark, scale, themes, configs
-------------------------------------------------------------------------------------------------------
local Menu = Tabs.Settings:AddLeftGroupbox("Menu", "wrench")
Menu:AddLabel("Menu keybind"):AddKeyPicker("MenuKeybind", { Default = "RightControl", NoUI = true, Text = "Menu keybind" })
Library.ToggleKeybind = Options.MenuKeybind

Menu:AddToggle("ShowKeybinds", {
    Text = "Keybind list",
    Default = false,
    Callback = function(on) Library.KeybindFrame.Visible = on end,
})

Menu:AddToggle("Watermark", {
    Text = "Watermark",
    Default = true,
    Callback = function(on) Library:SetWatermarkVisibility(on) end,
})
Library:SetWatermark("Fable")
Library:SetWatermarkVisibility(true)
local frames, since = 0, os.clock()
Library:GiveSignal(game:GetService("RunService").RenderStepped:Connect(function()
    frames = frames + 1
    if os.clock() - since >= 1 then
        Library:SetWatermark(string.format("Fable  ·  %d fps  ·  %s", frames, os.date("%H:%M")))
        frames, since = 0, os.clock()
    end
end))

Menu:AddDropdown("DPI", {
    Text = "Interface scale",
    Values = { "75%", "90%", "100%", "110%", "125%" },
    Default = "100%",
    Callback = function(value) Library:SetDPIScale(tonumber((value:gsub("%%", "")))) end,
})
Menu:AddDropdown("NotifySide", {
    Text = "Notification side",
    Values = { "Left", "Right" },
    Default = "Right",
    Callback = function(value) Library:SetNotifySide(value) end,
})
Menu:AddButton({ Text = "Test notification", Func = function()
    Library:Notify({ Title = "Hello", Description = "Notifications stack and fade on their own.", Time = 4 })
end }):AddButton({ Text = "Unload", Risky = true, Func = function() Library:Unload() end })

Library:OnUnload(function() print("[FableUI demo] unloaded") end)

ThemeManager:SetLibrary(Library)
SaveManager:SetLibrary(Library)
SaveManager:IgnoreThemeSettings()
SaveManager:SetIgnoreIndexes({ "MenuKeybind", "DPI", "NotifySide" })
ThemeManager:SetFolder("FableDemo")
SaveManager:SetFolder("FableDemo/configs")
SaveManager:BuildConfigSection(Tabs.Settings)
ThemeManager:ApplyToTab(Tabs.Settings)
SaveManager:LoadAutoloadConfig()

Library:Notify({ Title = "FableUI loaded", Description = "Right Ctrl hides and shows the menu.", Time = 5 })
