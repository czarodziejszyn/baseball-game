--[[
	A tiny fake Roblox for running the real client UI code (src/client, src/shared) in Lune.
	It records every Instance the UI code creates (with its properties) so render.py can draw it.
	Nothing here is the real engine: no physics, no networking, tweens jump to their end values,
	task.delay never fires, signals only fire when a scene fires them.
]]

local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")

local Runtime = {}

local ROOT = "../.."

----------------------------------------------------------------------
-- Signals
----------------------------------------------------------------------

local Signal = {}
Signal.__index = Signal

function Signal.new()
	return setmetatable({ handlers = {} }, Signal)
end
function Signal:Connect(fn)
	local h = { fn = fn, connected = true }
	table.insert(self.handlers, h)
	return {
		Connected = true,
		Disconnect = function()
			h.connected = false
		end,
	}
end
function Signal:Once(fn)
	local conn
	conn = self:Connect(function(...)
		conn.Disconnect()
		fn(...)
	end)
	return conn
end
function Signal:Wait()
	return nil
end
function Signal:Fire(...)
	for _, h in table.clone(self.handlers) do
		if h.connected then
			h.fn(...)
		end
	end
end

----------------------------------------------------------------------
-- Instances
----------------------------------------------------------------------

local SUPER = {
	Frame = "GuiObject",
	TextLabel = "GuiObject",
	TextButton = "GuiButton",
	ImageLabel = "GuiObject",
	ImageButton = "GuiButton",
	ScrollingFrame = "GuiObject",
	ViewportFrame = "GuiObject",
	CanvasGroup = "GuiObject",
	TextBox = "GuiObject",
	GuiButton = "GuiObject",
	GuiObject = "GuiBase2d",
	ScreenGui = "LayerCollector",
	BillboardGui = "LayerCollector",
	SurfaceGui = "LayerCollector",
	LayerCollector = "GuiBase2d",
	Part = "BasePart",
	MeshPart = "BasePart",
	WedgePart = "BasePart",
	UIListLayout = "UIGridStyleLayout",
	UIGridLayout = "UIGridStyleLayout",
	UIGridStyleLayout = "UILayout",
	UILayout = "UIComponent",
	UICorner = "UIComponent",
	UIStroke = "UIComponent",
	UIGradient = "UIComponent",
	UIPadding = "UIComponent",
	UIScale = "UIComponent",
	UISizeConstraint = "UIConstraint",
	UIAspectRatioConstraint = "UIConstraint",
	UITextSizeConstraint = "UIConstraint",
	UIConstraint = "UIComponent",
	LocalScript = "Script",
	Script = "LuaSourceContainer",
	ModuleScript = "LuaSourceContainer",
}

local EVENTS = {
	Activated = true,
	MouseButton1Down = true,
	MouseButton1Up = true,
	MouseButton1Click = true,
	MouseEnter = true,
	MouseLeave = true,
	InputBegan = true,
	InputEnded = true,
	InputChanged = true,
	Changed = true,
	ChildAdded = true,
	ChildRemoved = true,
	Destroying = true,
	Heartbeat = true,
	RenderStepped = true,
	Stepped = true,
	CharacterAdded = true,
	CharacterRemoving = true,
	Completed = true,
	Ended = true,
	Played = true,
	Loaded = true,
	Touched = true,
	OnClientEvent = true,
	FocusLost = true,
	PlayerAdded = true,
	PlayerRemoving = true,
	TouchTap = true,
	LastInputTypeChanged = true,
	PreSimulation = true,
	PostSimulation = true,
	PreRender = true,
	PreAnimation = true,
	AncestryChanged = true,
	Died = true,
	MouseWheelForward = true,
	MouseWheelBackward = true,
}

local UDim2, UDim, Vector2, Vector3, Color3, CFrame = roblox.UDim2, roblox.UDim, roblox.Vector2, roblox.Vector3, roblox.Color3, roblox.CFrame
local Enum = roblox.Enum

-- Property values read before anything set them (only what the UI code reads).
local DEFAULTS = {
	Visible = true,
	Enabled = true,
	Text = "",
	BackgroundTransparency = 0,
	TextTransparency = 0,
	Transparency = 0,
	Rotation = 0,
	ZIndex = 1,
	LayoutOrder = 0,
	Size = UDim2.new(),
	Position = UDim2.new(),
	AnchorPoint = Vector2.new(),
	BackgroundColor3 = Color3.fromRGB(163, 162, 165),
	TextColor3 = Color3.new(0, 0, 0),
	Scale = 1,
	Volume = 0.5,
	PlaybackSpeed = 1,
	IsPlaying = false,
	TimePosition = 0,
	Looped = false,
	CFrame = CFrame.new(),
	FieldOfView = 70,
	AbsoluteSize = Vector2.new(100, 100),
	AbsolutePosition = Vector2.new(),
}

local Inst = {}
local InstMeta = {}
local created = 0

local function isInstance(v)
	return type(v) == "table" and getmetatable(v) == InstMeta
end

local function fireProp(self, key, value)
	local sigs = rawget(self, "_propSignals")
	if sigs[key] then
		sigs[key]:Fire(value)
	end
	if rawget(self, "_events").Changed then
		rawget(self, "_events").Changed:Fire(key)
	end
end

local function setParent(self, parent)
	local old = rawget(self, "_parent")
	if old == parent then
		return
	end
	if old then
		local kids = rawget(old, "_children")
		local i = table.find(kids, self)
		if i then
			table.remove(kids, i)
		end
	end
	rawset(self, "_parent", parent)
	if parent then
		table.insert(rawget(parent, "_children"), self)
		local ev = rawget(parent, "_events").ChildAdded
		if ev then
			ev:Fire(self)
		end
	end
end

local METHODS = {}

function METHODS.IsA(self, class)
	local c = rawget(self, "_props").ClassName
	while c do
		if c == class or class == "Instance" then
			return true
		end
		c = SUPER[c]
	end
	return false
end
function METHODS.FindFirstChild(self, name)
	for _, c in rawget(self, "_children") do
		if rawget(c, "_props").Name == name then
			return c
		end
	end
	return nil
end
function METHODS.WaitForChild(self, name)
	local c = METHODS.FindFirstChild(self, name)
	if not c then
		error(("WaitForChild: %s has no child %q"):format(rawget(self, "_props").Name, name), 2)
	end
	return c
end
function METHODS.FindFirstChildOfClass(self, class)
	for _, c in rawget(self, "_children") do
		if rawget(c, "_props").ClassName == class then
			return c
		end
	end
	return nil
end
function METHODS.FindFirstChildWhichIsA(self, class)
	for _, c in rawget(self, "_children") do
		if METHODS.IsA(c, class) then
			return c
		end
	end
	return nil
end
function METHODS.FindFirstAncestorOfClass(self, class)
	local p = rawget(self, "_parent")
	while p do
		if rawget(p, "_props").ClassName == class then
			return p
		end
		p = rawget(p, "_parent")
	end
	return nil
end
function METHODS.FindFirstAncestorWhichIsA(self, class)
	local p = rawget(self, "_parent")
	while p do
		if METHODS.IsA(p, class) then
			return p
		end
		p = rawget(p, "_parent")
	end
	return nil
end
function METHODS.IsDescendantOf(self, other)
	local p = rawget(self, "_parent")
	while p do
		if p == other then
			return true
		end
		p = rawget(p, "_parent")
	end
	return false
end
function METHODS.GetChildren(self)
	return table.clone(rawget(self, "_children"))
end
function METHODS.GetDescendants(self)
	local out = {}
	local function walk(i)
		for _, c in rawget(i, "_children") do
			table.insert(out, c)
			walk(c)
		end
	end
	walk(self)
	return out
end
function METHODS.Destroy(self)
	setParent(self, nil)
	rawset(self, "_destroyed", true)
end
function METHODS.Remove(self)
	setParent(self, nil)
end
function METHODS.ClearAllChildren(self)
	for _, c in table.clone(rawget(self, "_children")) do
		METHODS.Destroy(c)
	end
end
function METHODS.Clone(self)
	local copy = Inst.new(rawget(self, "_props").ClassName)
	for k, v in rawget(self, "_props") do
		rawget(copy, "_props")[k] = v
	end
	for _, c in rawget(self, "_children") do
		METHODS.Clone(c).Parent = copy
	end
	return copy
end
function METHODS.GetAttribute(self, name)
	return rawget(self, "_attrs")[name]
end
function METHODS.SetAttribute(self, name, value)
	rawget(self, "_attrs")[name] = value
end
function METHODS.GetAttributes(self)
	return table.clone(rawget(self, "_attrs"))
end
function METHODS.GetAttributeChangedSignal(self, _name)
	return Signal.new()
end
function METHODS.GetPropertyChangedSignal(self, key)
	local sigs = rawget(self, "_propSignals")
	sigs[key] = sigs[key] or Signal.new()
	return sigs[key]
end
function METHODS.GetFullName(self)
	local parts = {}
	local i = self
	while i do
		table.insert(parts, 1, rawget(i, "_props").Name)
		i = rawget(i, "_parent")
	end
	return table.concat(parts, ".")
end
local function noop() end
for _, name in { "Play", "Stop", "Pause", "Resume", "PivotTo", "SetPrimaryPartCFrame", "Cancel", "BreakJoints", "Emit" } do
	METHODS[name] = noop
end
function METHODS.GetPivot()
	return CFrame.new()
end
function METHODS.GetBoundingBox()
	return CFrame.new(), Vector3.new(2, 2, 2)
end
function METHODS.GetExtentsSize()
	return Vector3.new(2, 2, 2)
end

InstMeta.__index = function(self, key)
	local m = METHODS[key]
	if m then
		return m
	end
	local props = rawget(self, "_props")
	local v = props[key]
	if v ~= nil then
		return v
	end
	if key == "Parent" then
		return rawget(self, "_parent")
	end
	if EVENTS[key] then
		local events = rawget(self, "_events")
		events[key] = events[key] or Signal.new()
		return events[key]
	end
	local child = METHODS.FindFirstChild(self, key)
	if child then
		return child
	end
	return DEFAULTS[key]
end

InstMeta.__newindex = function(self, key, value)
	if key == "Parent" then
		setParent(self, value)
		return
	end
	rawget(self, "_props")[key] = value
	fireProp(self, key, value)
end

InstMeta.__tostring = function(self)
	return rawget(self, "_props").Name
end

function Inst.new(className, parent)
	created += 1
	local self = setmetatable({
		_props = { ClassName = className, Name = className },
		_children = {},
		_parent = nil,
		_events = {},
		_propSignals = {},
		_attrs = {},
		_order = created,
	}, InstMeta)
	if parent then
		self.Parent = parent
	end
	return self
end

Runtime.Instance = Inst
Runtime.Signal = Signal
Runtime.isInstance = isInstance

----------------------------------------------------------------------
-- Services & world
----------------------------------------------------------------------

local game = Inst.new("DataModel")
game.Name = "Game"
local services = {}

local function service(name)
	local s = services[name]
	if not s then
		s = Inst.new(name)
		s.Parent = game
		services[name] = s
	end
	return s
end

rawget(game, "_props").GetService = function(_, name)
	return service(name)
end

local workspace = service("Workspace")
local camera = Inst.new("Camera")
camera.Name = "CurrentCamera"
camera.ViewportSize = Vector2.new(1600, 800)
camera.Parent = workspace
workspace.CurrentCamera = camera

local Players = service("Players")
local player = Inst.new("Player")
player.Name = "Tester"
player.DisplayName = "Tester"
player.UserId = 1
player.Parent = Players
local playerGui = Inst.new("PlayerGui")
playerGui.Name = "PlayerGui"
playerGui.Parent = player
Players.LocalPlayer = player
rawget(Players, "_props").GetPlayers = function()
	return { player }
end

local RunService = service("RunService")
rawget(RunService, "_props").IsStudio = function()
	return true
end
rawget(RunService, "_props").IsClient = function()
	return true
end
rawget(RunService, "_props").IsServer = function()
	return false
end

local TweenService = service("TweenService")
-- Tweens jump straight to their goal (previews show the finished state).
rawget(TweenService, "_props").Create = function(_, instance, _info, goal)
	local completed = Signal.new()
	return {
		Completed = completed,
		Play = function()
			for k, v in goal do
				instance[k] = v
			end
			completed:Fire(Enum.PlaybackState.Completed)
		end,
		Cancel = noop,
		Pause = noop,
	}
end

local UserInputService = service("UserInputService")
UserInputService.TouchEnabled = false
UserInputService.KeyboardEnabled = true
UserInputService.MouseEnabled = true
rawget(UserInputService, "_props").GetLastInputType = function()
	return Enum.UserInputType.MouseButton1
end

for _, name in { "ContextActionService", "MarketplaceService", "SoundService", "ContentProvider", "GuiService", "Debris", "Lighting", "HttpService", "ReplicatedStorage", "StarterGui" } do
	service(name)
end
local stubMethods = {
	ContextActionService = { "BindAction", "BindActionAtPriority", "UnbindAction", "SetTitle", "SetPosition" },
	MarketplaceService = { "PromptGamePassPurchase", "PromptProductPurchase" },
	ContentProvider = { "PreloadAsync" },
	Debris = { "AddItem" },
	StarterGui = { "SetCore", "SetCoreGuiEnabled" },
}
for svc, names in stubMethods do
	for _, n in names do
		rawget(services[svc], "_props")[n] = noop
	end
end
rawget(services.HttpService, "_props").GenerateGUID = function()
	created += 1
	return "guid-" .. created
end
rawget(services.GuiService, "_props").GetGuiInset = function()
	return Vector2.new(0, 58), Vector2.new()
end

Runtime.game = game
Runtime.workspace = workspace
Runtime.player = player
Runtime.playerGui = playerGui
Runtime.services = services

function Runtime.setViewport(w: number, h: number, touch: boolean?)
	camera.ViewportSize = Vector2.new(w, h)
	UserInputService.TouchEnabled = touch == true
	UserInputService.KeyboardEnabled = not touch
	UserInputService.MouseEnabled = not touch
end

----------------------------------------------------------------------
-- task / globals
----------------------------------------------------------------------

local taskShim = {
	spawn = function(f, ...)
		if type(f) == "function" then
			f(...)
		end
	end,
	defer = function(f, ...)
		if type(f) == "function" then
			f(...)
		end
	end,
	delay = function() end, -- never fires in previews
	wait = function()
		return 0
	end,
	cancel = function() end,
}

local realTypeof = typeof
local function typeofShim(v)
	if isInstance(v) then
		return "Instance"
	end
	return realTypeof(v)
end

local TweenInfo = {
	new = function(time, style, direction, repeats, reverses, delayTime)
		return { Time = time or 1, EasingStyle = style, EasingDirection = direction, RepeatCount = repeats, Reverses = reverses, DelayTime = delayTime }
	end,
}

----------------------------------------------------------------------
-- Modules: a fake tree that mirrors the Rojo project
----------------------------------------------------------------------

local cache = {}
local stubs = {}

local function moduleScript(name, path, parent, class)
	local m = Inst.new(class or "ModuleScript")
	m.Name = name
	m:SetAttribute("Path", path)
	m.Parent = parent
	return m
end

local function mirror(dir, container)
	for _, entry in fs.readDir(dir) do
		local path = dir .. "/" .. entry
		if fs.isFile(path) and entry:match("%.luau$") and not entry:match("^init%.") then
			local name = entry:gsub("%.server%.luau$", ""):gsub("%.client%.luau$", ""):gsub("%.luau$", "")
			moduleScript(name, path, container)
		elseif fs.isDir(path) then
			local initPath = path .. "/init.luau"
			if fs.isFile(initPath) then
				local m = moduleScript(entry, initPath, container)
				mirror(path, m)
			end
		end
	end
end

local shared = Inst.new("Folder")
shared.Name = "Shared"
shared.Parent = services.ReplicatedStorage
mirror(ROOT .. "/src/shared", shared)

local client = moduleScript("Client", ROOT .. "/src/client/init.client.luau", nil, "LocalScript")
mirror(ROOT .. "/src/client", client)

local require_

local function env(scriptInst)
	return setmetatable({
		script = scriptInst,
		game = game,
		workspace = workspace,
		Workspace = workspace,
		require = function(m)
			return require_(m)
		end,
		Instance = Inst,
		typeof = typeofShim,
		task = taskShim,
		TweenInfo = TweenInfo,
		tick = os.clock,
		wait = taskShim.wait,
		spawn = taskShim.spawn,
		delay = taskShim.delay,
		warn = function(...)
			print("[warn]", ...)
		end,
		print = function() end, -- keep stdout clean for the JSON dump
		UDim2 = UDim2,
		UDim = UDim,
		Vector2 = Vector2,
		Vector3 = Vector3,
		Color3 = Color3,
		CFrame = CFrame,
		Enum = Enum,
		ColorSequence = roblox.ColorSequence,
		ColorSequenceKeypoint = roblox.ColorSequenceKeypoint,
		NumberSequence = roblox.NumberSequence,
		NumberSequenceKeypoint = roblox.NumberSequenceKeypoint,
		NumberRange = roblox.NumberRange,
		Rect = roblox.Rect,
		BrickColor = roblox.BrickColor,
		Font = roblox.Font,
		Random = roblox.Random or {
			new = function()
				return {
					NextNumber = function(_, a, b)
						return (a or 0) + math.random() * ((b or 1) - (a or 0))
					end,
					NextInteger = function(_, a, b)
						return math.random(a, b)
					end,
				}
			end,
		},
	}, { __index = _G })
end

require_ = function(m)
	if not isInstance(m) then
		error("require() of a non-module: " .. tostring(m), 2)
	end
	local path = m:GetAttribute("Path")
	if stubs[m.Name] then
		return stubs[m.Name]
	end
	if cache[path] == nil then
		local source = fs.readFile(path)
		local fn = luau.load(source, { debugName = path, environment = env(m) })
		cache[path] = fn() or true
	end
	return cache[path]
end

-- Replace a module (by name) with a stub table before anything requires it.
function Runtime.stub(name, value)
	stubs[name] = value
end

function Runtime.require(m)
	return require_(m)
end

-- Runs the client entry point (src/client/init.client.luau) like the LocalScript would.
function Runtime.startClient()
	local source = fs.readFile(client:GetAttribute("Path"))
	luau.load(source, { debugName = "init.client", environment = env(client) })()
end

Runtime.client = client
Runtime.shared = shared

----------------------------------------------------------------------
-- Dump
----------------------------------------------------------------------

local function ser(v)
	local t = realTypeof(v)
	if t == "UDim2" then
		return { _t = "UDim2", v = { v.X.Scale, v.X.Offset, v.Y.Scale, v.Y.Offset } }
	elseif t == "UDim" then
		return { _t = "UDim", v = { v.Scale, v.Offset } }
	elseif t == "Vector2" then
		return { _t = "Vector2", v = { v.X, v.Y } }
	elseif t == "Color3" then
		return { _t = "Color3", v = { v.R, v.G, v.B } }
	elseif t == "EnumItem" then
		return { _t = "Enum", v = v.Name }
	elseif t == "ColorSequence" then
		local kps = {}
		for _, k in v.Keypoints do
			table.insert(kps, { k.Time, k.Value.R, k.Value.G, k.Value.B })
		end
		return { _t = "ColorSequence", v = kps }
	elseif t == "NumberSequence" then
		local kps = {}
		for _, k in v.Keypoints do
			table.insert(kps, { k.Time, k.Value })
		end
		return { _t = "NumberSequence", v = kps }
	elseif t == "number" or t == "string" or t == "boolean" then
		return v
	end
	return nil
end

local function dumpInst(i)
	local props = {}
	for k, v in rawget(i, "_props") do
		if k ~= "ClassName" then
			local s = ser(v)
			if s ~= nil then
				props[k] = s
			end
		end
	end
	local attrs = {}
	for k, v in rawget(i, "_attrs") do
		attrs[k] = ser(v)
	end
	local kids = {}
	for _, c in rawget(i, "_children") do
		table.insert(kids, dumpInst(c))
	end
	return { class = rawget(i, "_props").ClassName, order = rawget(i, "_order"), props = props, attrs = attrs, children = kids }
end

function Runtime.dump()
	return dumpInst(playerGui)
end

return Runtime
