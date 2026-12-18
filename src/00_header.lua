--[[
    FableUI — a clean, modern Roblox UI library by Fishy Studios.

    Target : Roblox client (Luau), any executor. Also previews in Studio.
    API    : Obsidian / Linoria compatible. A script built for either switches over by changing its URL.
    Load   : loadstring(game:HttpGet("https://raw.githubusercontent.com/centvindisc-byte/FableUI/main/Library.lua"))()

    This file is generated from src/ by tools/build.sh. Edit src/, not Library.lua.
]]

local cloneref = (typeof(cloneref) == "function" and cloneref) or function(obj) return obj end
local function service(name) return cloneref(game:GetService(name)) end

local CoreGui = service("CoreGui")
local HttpService = service("HttpService")
local Players = service("Players")
local RunService = service("RunService")
local TextService = service("TextService")
local TweenService = service("TweenService")
local UserInputService = service("UserInputService")
local Teams = service("Teams")

local ENV = (typeof(getgenv) == "function" and getgenv()) or _G
local LocalPlayer = Players.LocalPlayer
local unpackArgs = table.unpack or unpack

-- Re-running the loader replaces the old copy instead of stacking two interfaces on screen.
do
    local prior = ENV.FableLibrary
    if type(prior) == "table" and type(prior.Unload) == "function" then
        pcall(prior.Unload, prior)
    end
end

local Library = {
    Version = "1.4.0",
    Name = "Fable",

    Options = {},
    Toggles = {},
    Labels = {},
    Buttons = {},

    Toggled = false,
    Unloaded = false,
    Window = nil,

    DPIScale = 1,
    NotifySide = "Right",
    ShowCustomCursor = false, -- accepted for Obsidian parity; Fable keeps the system cursor
    ShowToggleFrameInKeybinds = true,
    ForceCheckbox = false,
    IsMobile = false,

    -- FishyUI parity fields.
    LocalPlayer = LocalPlayer,
    CornerRadius = 12,
    Language = "en",
    Cursor = "Default",
    CursorStyles = { "Default" },
    AccentGradient = nil, -- a ColorSequence once SetAccentGradient sets one; nil follows the theme
    ActivityLog = {}, -- newest-first { time, title }

    Signals = {},
    UnloadSignals = {},
    DependencyBoxes = {},
}

ENV.Options = Library.Options
ENV.Toggles = Library.Toggles

-- Shared, private namespace. Everything internal hangs off this one table so the bundled file stays
-- well under Luau's limit on locals in a single scope.
local Fable = {}
