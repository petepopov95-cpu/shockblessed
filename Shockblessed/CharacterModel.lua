-------------------------------------------------------------------------------
-- Shockblessed -- CharacterModel.lua
--
-- The 3D model that sits in the middle of the character tab.  Nothing of
-- Blizzard's own character sheet is touched: the frame is ours, and only the
-- unit inside it comes from the client.
--
-- Two routes are tried at run time, in this order:
--
--   1. "playermodel"  our own CreateFrame("PlayerModel") + SetUnit("player")
--   2. "modelscene"   our own CreateFrame("ModelScene") handed to the client's
--                     own ModelSceneUtil.SetUpCharacterSheetScene,
--                     which is exactly how the client's own character sheet
--                     puts the player in its doll (that doll is a ModelScene,
--                     not a PlayerModel - see tools/research/character-sheet-tab.md
--                     section 2.4)
--
-- Every step is a probe.  A client that answers neither leaves M.kind = "none",
-- the caller draws a line of text where the model would be, and nothing raises.
-- The attempt log is kept for /sb debug, because which route runs is the one
-- thing about this tab that only the live client can settle.
--
-- WHY THE MODEL WAS NOT THERE
--   The unit has to be applied while the frame is VISIBLE.  The character tab
--   is built while the guide window is closed, and a model whose unit was set
--   while it was hidden is never built by the client: the frame shows, and
--   there is nothing in it.  So the unit is applied again on every show, and
--   again when the client's UNIT_MODEL_CHANGED says the player changed.
--
-- Dragging the model rotates it, and only on the PlayerModel route: the
-- ModelScene route brings the client's own panning template with it, so it is
-- left to handle its own mouse.  The rotation handler is installed on drag
-- start and removed on drag stop, so nothing runs per frame while idle.
-------------------------------------------------------------------------------
local ADDON_NAME, ns = ...

local UI = ns.UI
local Call = UI and UI.Call
local NewFrame = UI and UI.NewFrame

local M = {}
ns.CharacterModel = M

M.frame = nil
M.kind = "none"          -- "playermodel" | "modelscene" | "none"
M.tries = {}             -- one line per attempt, for /sb debug
M.rotation = false       -- true when drag-to-rotate is wired up

local SCENE_TEMPLATE = "PanningModelSceneMixinTemplate"

-------------------------------------------------------------------------------
-- Reading client objects without raising
-------------------------------------------------------------------------------
local function Probe(obj, method)
    if type(obj) ~= "table" then return nil end
    local ok, fn = pcall(function() return obj[method] end)
    if ok and type(fn) == "function" then return fn end
    return nil
end

local function note(text)
    M.tries[#M.tries + 1] = text
end

-------------------------------------------------------------------------------
-- Drag to rotate (PlayerModel route only)
-------------------------------------------------------------------------------
local function InstallRotation(frame)
    local setRotation = Probe(frame, "SetRotation")
    local cursor = _G.GetCursorPosition
    if not setRotation or type(cursor) ~= "function" then return false end

    local angle = 0
    local lastX = nil
    local moving = false

    Call(frame, "EnableMouse", true)
    Call(frame, "RegisterForDrag", "LeftButton")
    Call(frame, "SetScript", "OnDragStart", function(self)
        moving = true
        lastX = nil
        Call(self, "SetScript", "OnUpdate", function()
            if not moving then return end
            local ok, x = pcall(cursor)
            if not ok or type(x) ~= "number" then return end
            if lastX ~= nil then
                angle = angle + (x - lastX) * 0.01
                pcall(setRotation, frame, angle)
            end
            lastX = x
        end)
    end)
    Call(frame, "SetScript", "OnDragStop", function(self)
        moving = false
        lastX = nil
        Call(self, "SetScript", "OnUpdate", nil)
    end)
    return true
end

-------------------------------------------------------------------------------
-- Applying the model
--
-- Applying is a separate step from creating: a model whose unit is set while
-- its frame is hidden is never built by the client.  Every route therefore
-- exposes an "apply" function, and the frame's OnShow calls it again.
-------------------------------------------------------------------------------

local function ApplyPlayerModel(frame)
    local setUnit = Probe(frame, "SetUnit")
    if not setUnit then return false, "PlayerModel has no SetUnit" end
    local ok, res = pcall(setUnit, frame, "player")
    if not ok then return false, "PlayerModel:SetUnit(\"player\") raised" end
    -- the client answers whether it took the unit.  A plain false means the
    -- model is not there, and the next route has to be tried.
    if res == false then return false, "PlayerModel refused the unit \"player\"" end
    return true, nil
end

local function ApplyModelScene(frame)
    local util = _G.ModelSceneUtil
    local setup = nil
    if type(util) == "table" then
        setup = Probe(util, "SetUpCharacterSheetScene")
    end
    if not setup then
        return false, "ModelSceneUtil.SetUpCharacterSheetScene is not on this client"
    end
    local ok = pcall(setup, frame)
    if not ok then return false, "ModelSceneUtil.SetUpCharacterSheetScene raised" end
    return true, nil
end

-- The client's own doll is a ModelScene with the CharacterModelScene mixin on
-- it (Camelot/PaperDollFrame.xml:609).  A mixin is not a template, so it
-- cannot be handed to CreateFrame - but the client ships a global that copies
-- a mixin onto a frame, and with it the scene behaves like the client's own
-- doll (camera, panning, the model by unit).
local function ApplyMixin(frame, mixinName)
    local mixin = _G.Mixin
    if type(mixin) ~= "function" then return false end
    -- Mixin copies from a table, so the name has to be looked up first
    local source = _G[mixinName]
    if type(source) ~= "table" then return false end
    local ok = pcall(mixin, frame, source)
    return (ok and true) or false
end

-------------------------------------------------------------------------------
-- The two routes
-------------------------------------------------------------------------------
local function TryPlayerModel(parent, width, height)
    local create = _G.CreateFrame
    if type(create) ~= "function" then
        note("CreateFrame is missing: no model")
        return nil
    end
    local ok, frame = pcall(create, "PlayerModel", nil, parent)
    if not ok or type(frame) ~= "table" then
        note("CreateFrame(\"PlayerModel\") failed on this client")
        return nil
    end
    Call(frame, "SetSize", width, height)

    -- A frame type the client does not ship can still be created and then
    -- answer nothing, so the unit setter is what decides whether this is a
    -- model at all.
    if not Probe(frame, "SetUnit") then
        note("PlayerModel has no SetUnit: not a model on this client")
        Call(frame, "Hide")
        return nil
    end
    local applied, why = ApplyPlayerModel(frame)
    if not applied then
        note(why)
        Call(frame, "Hide")
        return nil
    end
    local getUnit = Probe(frame, "GetUnit")
    if getUnit then
        local okGet, unit = pcall(getUnit, frame)
        if okGet and unit ~= nil and unit ~= "player" then
            note("PlayerModel answered unit " .. tostring(unit) .. " instead of player")
            Call(frame, "Hide")
            return nil
        end
    end
    note("PlayerModel + SetUnit(\"player\"): ok")
    return frame
end

local function TryModelScene(parent, width, height)
    local scene = NewFrame("ModelScene", nil, parent, SCENE_TEMPLATE)
    if not scene then
        note("CreateFrame(\"ModelScene\") failed on this client")
        return nil
    end
    Call(scene, "SetSize", width, height)

    -- the mixin first: the client's own doll carries it, and a scene without
    -- it is only half a scene
    if ApplyMixin(scene, "CharacterModelSceneMixin") then
        note("CharacterModelSceneMixin applied")
    else
        note("CharacterModelSceneMixin is not available on this client")
    end

    local applied, why = ApplyModelScene(scene)
    if not applied then
        note(why)
        Call(scene, "Hide")
        return nil
    end
    note("ModelScene + ModelSceneUtil.SetUpCharacterSheetScene: ok")
    return scene
end

-------------------------------------------------------------------------------
-- Public
-------------------------------------------------------------------------------

--- Put the player into the model.  Called again on every show, because a
--- model whose unit was set while it was hidden is never built.
function M:Refresh()
    local frame = M.frame
    if type(frame) ~= "table" then return false end
    local applied, why
    if M.kind == "playermodel" then
        applied, why = ApplyPlayerModel(frame)
    elseif M.kind == "modelscene" then
        applied, why = ApplyModelScene(frame)
    end
    if applied then
        M.applied = (M.applied or 0) + 1
        return true
    end
    if why then note("re-apply failed: " .. tostring(why)) end
    return false
end

-- The frame shows whenever the tab shows, and the unit is applied then: a
-- model set while hidden is empty.
local function InstallShowHook(frame)
    Call(frame, "SetScript", "OnShow", function()
        M:Refresh()
    end)
end

--- Build the model inside `parent`.  Returns the frame and the route used, or
--- nil and "none".  Never raises and never touches Blizzard's own doll.
function M.Create(parent, width, height)
    M.frame = nil
    M.kind = "none"
    M.rotation = false
    M.tries = {}
    M.applied = 0

    if type(parent) ~= "table" then
        note("no page frame: no model created")
        return nil, "none"
    end
    width = tonumber(width) or 300
    height = tonumber(height) or 320

    local frame = TryPlayerModel(parent, width, height)
    if frame then
        M.frame = frame
        M.kind = "playermodel"
        M.rotation = InstallRotation(frame)
        InstallShowHook(frame)
        return frame, "playermodel"
    end

    frame = TryModelScene(parent, width, height)
    if frame then
        M.frame = frame
        M.kind = "modelscene"
        InstallShowHook(frame)
        return frame, "modelscene"
    end

    note("no model route answered: the tab draws text instead")
    return nil, "none"
end

--- Forget the model (the page it lived on is gone).
function M:Release()
    self.frame = nil
    self.kind = "none"
    self.rotation = false
end

function M.dump()
    local out = {
        "character model: route=" .. tostring(M.kind) ..
            "  rotation=" .. tostring(M.rotation and "drag" or "no") ..
            "  applied=" .. tostring(M.applied or 0),
    }
    for i = 1, #M.tries do
        out[#out + 1] = "  " .. M.tries[i]
    end
    return out
end

-- The player's own model changes when the client says so (a transmog, a
-- change of gear): the unit is applied again, or the model keeps the old
-- look.
M.events = {
    UNIT_MODEL_CHANGED = function(_, unit)
        if unit and unit ~= "player" then return end
        M:Refresh()
    end,
}

-- Registered so /sb debug prints which route the live client answered.  Core.lua
-- owns the registry; when it did not load there is nothing to register with.
if type(ns.RegisterModule) == "function" then
    ns:RegisterModule("CharacterModel", M)
end
