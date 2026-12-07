--[[
	Aurora UI Library
	Version 1.0.0

	A themed, draggable UI library for Roblox (Luau).
	Host this file on GitHub (or use it as a ModuleScript) and keep your own
	scripts short:

		local Window = Aurora:NewWindow("Aurora")
		local Tab = Window:NewTab("Main")
		Tab:NewToggle("Enable Feature", "Toggle on or off", function(state) end)

	Components:
		Tab:NewSection(name)
		Tab:NewLabel(text)
		Tab:NewButton(name, desc, callback, buttonText)
		Tab:NewToggle(name, desc, callback, default)
		Tab:NewTextbox(name, desc, callback, placeholder)
		Tab:NewSlider(name, desc, min, max, default, callback, step)
		Tab:NewDropdown(name, desc, options, callback, default)
		Tab:NewKeybind(name, desc, defaultKey, callback)
		Tab:NewColorPicker(name, desc, defaultColor, callback)
		Tab:NewCode(title, code)

	Window methods:
		Window:NewTab(name, iconAssetId)
		Window:Notify(title, text, duration, kind)   -- kind: "info" | "success" | "error"
		Window:SetTheme(name)
		Window:Toggle()
		Window:SetMinimized(bool)
		Window:Destroy()

	Library methods:
		Aurora:NewWindow(options | title)
		Aurora:AddTheme(name, accentColor, backgroundColor)
]]

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Aurora = {}
Aurora.__index = Aurora
Aurora.Version = "1.0.0"

local Window = {}
Window.__index = Window

local Tab = {}
Tab.__index = Tab

----------------------------------------------------------------------
-- Themes
----------------------------------------------------------------------

local WHITE = Color3.new(1, 1, 1)

local function BuildTheme(accent, bg)
	return {
		Background = bg,
		Topbar = bg:Lerp(WHITE, 0.04),
		Sidebar = bg:Lerp(WHITE, 0.02),
		Row = bg:Lerp(WHITE, 0.06),
		Input = bg,
		Stroke = bg:Lerp(WHITE, 0.12),
		Accent = accent,
		AccentSoft = bg:Lerp(accent, 0.22),
		OnAccent = bg,
		Text = Color3.fromRGB(228, 237, 240),
		SubText = Color3.fromRGB(125, 148, 156),
		Success = Color3.fromRGB(74, 222, 128),
		Danger = Color3.fromRGB(248, 113, 113),
		Knob = Color3.fromRGB(228, 237, 240),
	}
end

local Themes = {
	Midnight = BuildTheme(Color3.fromRGB(45, 212, 191), Color3.fromRGB(13, 18, 22)),
	Ocean = BuildTheme(Color3.fromRGB(59, 130, 246), Color3.fromRGB(12, 16, 26)),
	Violet = BuildTheme(Color3.fromRGB(167, 139, 250), Color3.fromRGB(17, 14, 26)),
	Rose = BuildTheme(Color3.fromRGB(244, 114, 182), Color3.fromRGB(24, 13, 19)),
	Amber = BuildTheme(Color3.fromRGB(251, 191, 36), Color3.fromRGB(22, 18, 12)),
}

local ThemeOrder = { "Midnight", "Ocean", "Violet", "Rose", "Amber" }

----------------------------------------------------------------------
-- Utilities
----------------------------------------------------------------------

local function Create(className, props, children)
	local inst = Instance.new(className)
	local parent
	for key, value in pairs(props or {}) do
		if key == "Parent" then
			parent = value
		else
			inst[key] = value
		end
	end
	for _, child in ipairs(children or {}) do
		child.Parent = inst
	end
	if parent then
		inst.Parent = parent
	end
	return inst
end

local function Tween(inst, props, duration, style, direction)
	local tween = TweenService:Create(
		inst,
		TweenInfo.new(duration or 0.18, style or Enum.EasingStyle.Quad, direction or Enum.EasingDirection.Out),
		props
	)
	tween:Play()
	return tween
end

local function Safe(callback, ...)
	if type(callback) ~= "function" then
		return
	end
	local ok, err = pcall(callback, ...)
	if not ok then
		warn("[Aurora] callback error: " .. tostring(err))
	end
end

local function Corner(parent, radius)
	return Create("UICorner", { CornerRadius = UDim.new(0, radius), Parent = parent })
end

local function Padding(parent, left, top, right, bottom)
	return Create("UIPadding", {
		PaddingLeft = UDim.new(0, left),
		PaddingTop = UDim.new(0, top),
		PaddingRight = UDim.new(0, right),
		PaddingBottom = UDim.new(0, bottom),
		Parent = parent,
	})
end

local function Fmt(n)
	return tostring(math.floor(n * 1000 + 0.5) / 1000)
end

local function GetParent()
	local player = Players.LocalPlayer
	if player then
		local playerGui = player:FindFirstChildOfClass("PlayerGui") or player:WaitForChild("PlayerGui", 5)
		if playerGui then
			return playerGui
		end
	end
	return game:GetService("CoreGui")
end

----------------------------------------------------------------------
-- Window: theming helpers
----------------------------------------------------------------------

function Window:_resolve(resolver)
	if type(resolver) == "function" then
		return resolver(self.Theme)
	end
	return self.Theme[resolver]
end

function Window:_paint(inst, prop, resolver)
	table.insert(self._paints, { inst, prop, resolver })
	inst[prop] = self:_resolve(resolver)
end

function Window:_tween(inst, prop, resolver, duration)
	return Tween(inst, { [prop] = self:_resolve(resolver) }, duration or 0.18)
end

function Window:_connect(signal, callback)
	local connection = signal:Connect(callback)
	table.insert(self._connections, connection)
	return connection
end

function Window:_label(parent, props, colorKey)
	props.BackgroundTransparency = 1
	props.Font = props.Font or Enum.Font.Gotham
	props.TextSize = props.TextSize or 13
	props.TextXAlignment = props.TextXAlignment or Enum.TextXAlignment.Left
	props.Parent = parent
	local label = Create("TextLabel", props)
	self:_paint(label, "TextColor3", colorKey or "Text")
	return label
end

function Window:_stroke(parent, colorKey, thickness)
	local stroke = Create("UIStroke", {
		Thickness = thickness or 1,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		Parent = parent,
	})
	self:_paint(stroke, "Color", colorKey or "Stroke")
	return stroke
end

function Window:SetTheme(name)
	local theme = Themes[name]
	if not theme then
		return
	end
	self.Theme = theme
	self.ThemeName = name
	if self._themeButton then
		self._themeButton.Text = "Theme: " .. name
	end
	for i = #self._paints, 1, -1 do
		local entry = self._paints[i]
		if entry[1].Parent == nil then
			table.remove(self._paints, i)
		else
			Tween(entry[1], { [entry[2]] = self:_resolve(entry[3]) }, 0.25)
		end
	end
end

----------------------------------------------------------------------
-- Slider builder (shared by Slider and ColorPicker)
----------------------------------------------------------------------

local function BuildSlider(window, parent, cfg)
	local min, max = cfg.Min, cfg.Max
	local step = cfg.Step or 1
	local value = math.clamp(cfg.Value or min, min, max)

	local hit = Create("TextButton", {
		Name = "Slider",
		AnchorPoint = cfg.AnchorPoint or Vector2.new(0, 0),
		Position = cfg.Position,
		Size = cfg.Size,
		BackgroundTransparency = 1,
		Text = "",
		AutoButtonColor = false,
		Parent = parent,
	})

	local track = Create("Frame", {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 0, 0.5, 0),
		Size = UDim2.new(1, 0, 0, 6),
		BorderSizePixel = 0,
		Parent = hit,
	})
	window:_paint(track, "BackgroundColor3", "Stroke")
	Corner(track, 3)

	local fill = Create("Frame", {
		Size = UDim2.fromScale(0, 1),
		BorderSizePixel = 0,
		Parent = track,
	})
	window:_paint(fill, "BackgroundColor3", "Accent")
	Corner(fill, 3)

	local knob = Create("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0, 0.5),
		Size = UDim2.fromOffset(14, 14),
		BorderSizePixel = 0,
		Parent = track,
	})
	window:_paint(knob, "BackgroundColor3", "Knob")
	Corner(knob, 7)
	window:_stroke(knob, "Accent", 2)

	local api = { Instance = hit }

	local function render()
		local alpha = 0
		if max > min then
			alpha = (value - min) / (max - min)
		end
		fill.Size = UDim2.new(alpha, 0, 1, 0)
		knob.Position = UDim2.new(alpha, 0, 0.5, 0)
	end

	local function setFromX(x)
		local width = track.AbsoluteSize.X
		if width <= 0 then
			return
		end
		local alpha = math.clamp((x - track.AbsolutePosition.X) / width, 0, 1)
		local raw = min + (max - min) * alpha
		local snapped = math.floor(raw / step + 0.5) * step
		snapped = tonumber(string.format("%.4f", math.clamp(snapped, min, max)))
		if snapped ~= value then
			value = snapped
			render()
			cfg.OnChange(value, false)
		end
	end

	local dragging = false

	hit.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging = true
			setFromX(input.Position.X)
		end
	end)

	window:_connect(UserInputService.InputChanged, function(input)
		if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
			setFromX(input.Position.X)
		end
	end)

	window:_connect(UserInputService.InputEnded, function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging = false
		end
	end)

	function api.Set(newValue, silent)
		value = math.clamp(newValue, min, max)
		render()
		cfg.OnChange(value, silent == true)
	end

	function api.Get()
		return value
	end

	render()
	return api
end

----------------------------------------------------------------------
-- Library: create a window
----------------------------------------------------------------------

function Aurora:AddTheme(name, accent, background)
	Themes[name] = BuildTheme(accent, background)
	if not table.find(ThemeOrder, name) then
		table.insert(ThemeOrder, name)
	end
end

function Aurora:NewWindow(options)
	if type(options) == "string" then
		options = { Title = options }
	end
	options = options or {}

	local self = setmetatable({}, Window)
	self.Title = options.Title or "Aurora"
	self.Subtitle = options.Subtitle or ("Aurora UI v" .. Aurora.Version)
	self.ThemeName = Themes[options.Theme] and options.Theme or "Midnight"
	self.Theme = Themes[self.ThemeName]
	self.ToggleKey = options.ToggleKey or Enum.KeyCode.RightShift
	self.Minimized = false
	self.Destroyed = false
	self._paints = {}
	self._connections = {}
	self._tabs = {}
	self._toastCount = 0

	local parent = GetParent()
	local old = parent:FindFirstChild("AuroraUI")
	if old then
		old:Destroy()
	end

	local gui = Create("ScreenGui", {
		Name = "AuroraUI",
		ResetOnSpawn = false,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		DisplayOrder = 100,
		Parent = parent,
	})
	self._gui = gui

	local camera = workspace.CurrentCamera
	local viewport = camera and camera.ViewportSize or Vector2.new(1280, 720)
	local size = options.Size or UDim2.fromOffset(math.min(640, viewport.X - 24), math.min(420, viewport.Y - 24))
	self._size = size

	-- Main frame
	local main = Create("Frame", {
		Name = "Main",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = size,
		BorderSizePixel = 0,
		ClipsDescendants = true,
		Parent = gui,
	})
	self:_paint(main, "BackgroundColor3", "Background")
	Corner(main, 12)
	self:_stroke(main, "Stroke")
	self._main = main

	-- Top bar
	local topbar = Create("Frame", {
		Name = "Topbar",
		Size = UDim2.new(1, 0, 0, 46),
		BorderSizePixel = 0,
		Parent = main,
	})
	self:_paint(topbar, "BackgroundColor3", "Topbar")
	Corner(topbar, 12)

	local topFill = Create("Frame", {
		Position = UDim2.new(0, 0, 1, -12),
		Size = UDim2.new(1, 0, 0, 12),
		BorderSizePixel = 0,
		Parent = topbar,
	})
	self:_paint(topFill, "BackgroundColor3", "Topbar")

	local divider = Create("Frame", {
		Position = UDim2.new(0, 0, 1, -1),
		Size = UDim2.new(1, 0, 0, 1),
		BorderSizePixel = 0,
		ZIndex = 2,
		Parent = topbar,
	})
	self:_paint(divider, "BackgroundColor3", "Stroke")

	local logo = Create("Frame", {
		Position = UDim2.fromOffset(12, 9),
		Size = UDim2.fromOffset(28, 28),
		BorderSizePixel = 0,
		Parent = topbar,
	})
	self:_paint(logo, "BackgroundColor3", "AccentSoft")
	Corner(logo, 8)
	self:_stroke(logo, "Accent")
	self:_label(logo, {
		Size = UDim2.fromScale(1, 1),
		Text = string.upper(string.sub(self.Title, 1, 1)),
		Font = Enum.Font.GothamBold,
		TextSize = 14,
		TextXAlignment = Enum.TextXAlignment.Center,
	}, "Accent")

	self:_label(topbar, {
		Position = UDim2.fromOffset(50, 7),
		Size = UDim2.new(0.4, 0, 0, 18),
		Text = self.Title,
		Font = Enum.Font.GothamMedium,
		TextSize = 14,
		TextTruncate = Enum.TextTruncate.AtEnd,
	})
	self:_label(topbar, {
		Position = UDim2.fromOffset(50, 25),
		Size = UDim2.new(0.4, 0, 0, 14),
		Text = self.Subtitle,
		TextSize = 11,
		TextTruncate = Enum.TextTruncate.AtEnd,
	}, "SubText")

	local function TopButton(text, offsetX)
		local button = Create("TextButton", {
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, offsetX, 0.5, 0),
			Size = UDim2.fromOffset(28, 28),
			Text = text,
			Font = Enum.Font.GothamMedium,
			TextSize = 16,
			AutoButtonColor = false,
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			Parent = topbar,
		})
		self:_paint(button, "TextColor3", "SubText")
		self:_paint(button, "BackgroundColor3", "AccentSoft")
		Corner(button, 8)
		button.MouseEnter:Connect(function()
			Tween(button, { BackgroundTransparency = 0 }, 0.12)
		end)
		button.MouseLeave:Connect(function()
			Tween(button, { BackgroundTransparency = 1 }, 0.12)
		end)
		return button
	end

	local closeButton = TopButton("×", -10)
	local minimizeButton = TopButton("-", -42)

	local themeButton = Create("TextButton", {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -78, 0.5, 0),
		Size = UDim2.fromOffset(112, 28),
		Text = "Theme: " .. self.ThemeName,
		Font = Enum.Font.Gotham,
		TextSize = 12,
		AutoButtonColor = false,
		BorderSizePixel = 0,
		Parent = topbar,
	})
	self:_paint(themeButton, "BackgroundColor3", "Input")
	self:_paint(themeButton, "TextColor3", "Text")
	Corner(themeButton, 8)
	self:_stroke(themeButton, "Stroke")
	self._themeButton = themeButton

	themeButton.MouseButton1Click:Connect(function()
		local index = table.find(ThemeOrder, self.ThemeName) or 1
		index = index % #ThemeOrder + 1
		self:SetTheme(ThemeOrder[index])
	end)

	closeButton.MouseButton1Click:Connect(function()
		self:Destroy()
	end)
	minimizeButton.MouseButton1Click:Connect(function()
		self:SetMinimized(not self.Minimized)
	end)

	-- Dragging
	local dragging, dragStart, startPos = false, nil, nil
	topbar.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging = true
			dragStart = input.Position
			startPos = main.Position
			input.Changed:Connect(function()
				if input.UserInputState == Enum.UserInputState.End then
					dragging = false
				end
			end)
		end
	end)
	self:_connect(UserInputService.InputChanged, function(input)
		if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
			local delta = input.Position - dragStart
			main.Position = UDim2.new(
				startPos.X.Scale,
				startPos.X.Offset + delta.X,
				startPos.Y.Scale,
				startPos.Y.Offset + delta.Y
			)
		end
	end)

	-- Body
	local body = Create("Frame", {
		Name = "Body",
		Position = UDim2.fromOffset(0, 46),
		Size = UDim2.new(1, 0, 1, -46),
		BackgroundTransparency = 1,
		Parent = main,
	})
	self._body = body

	local sidebar = Create("Frame", {
		Name = "Sidebar",
		Size = UDim2.new(0, 140, 1, 0),
		BorderSizePixel = 0,
		Parent = body,
	})
	self:_paint(sidebar, "BackgroundColor3", "Sidebar")
	Corner(sidebar, 12)

	local sideTopFill = Create("Frame", {
		Size = UDim2.new(1, 0, 0, 12),
		BorderSizePixel = 0,
		Parent = sidebar,
	})
	self:_paint(sideTopFill, "BackgroundColor3", "Sidebar")

	local sideRightFill = Create("Frame", {
		Position = UDim2.new(1, -12, 0, 0),
		Size = UDim2.new(0, 12, 1, 0),
		BorderSizePixel = 0,
		Parent = sidebar,
	})
	self:_paint(sideRightFill, "BackgroundColor3", "Sidebar")

	local sideDivider = Create("Frame", {
		Position = UDim2.new(1, -1, 0, 0),
		Size = UDim2.new(0, 1, 1, 0),
		BorderSizePixel = 0,
		ZIndex = 2,
		Parent = sidebar,
	})
	self:_paint(sideDivider, "BackgroundColor3", "Stroke")

	local tabList = Create("ScrollingFrame", {
		Name = "Tabs",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 0,
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		CanvasSize = UDim2.new(),
		ZIndex = 3,
		Parent = sidebar,
	})
	Create("UIListLayout", {
		Padding = UDim.new(0, 4),
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = tabList,
	})
	Padding(tabList, 8, 10, 8, 10)
	self._tabList = tabList

	local pages = Create("Frame", {
		Name = "Pages",
		Position = UDim2.fromOffset(140, 0),
		Size = UDim2.new(1, -140, 1, 0),
		BackgroundTransparency = 1,
		ClipsDescendants = true,
		Parent = body,
	})
	self._pages = pages

	-- Notifications
	local toasts = Create("Frame", {
		Name = "Toasts",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -16, 0, 16),
		Size = UDim2.new(0, 290, 1, -32),
		BackgroundTransparency = 1,
		Parent = gui,
	})
	Create("UIListLayout", {
		Padding = UDim.new(0, 8),
		SortOrder = Enum.SortOrder.LayoutOrder,
		VerticalAlignment = Enum.VerticalAlignment.Bottom,
		HorizontalAlignment = Enum.HorizontalAlignment.Right,
		Parent = toasts,
	})
	self._toasts = toasts

	-- Keyboard toggle
	self:_connect(UserInputService.InputBegan, function(input, processed)
		if processed or self.Destroyed then
			return
		end
		if input.KeyCode == self.ToggleKey then
			self:Toggle()
		end
	end)

	-- Floating button for touch devices (no keyboard to reopen the window)
	if options.MobileButton ~= false and UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled then
		local fab = Create("TextButton", {
			Name = "MobileToggle",
			Position = UDim2.fromOffset(12, 12),
			Size = UDim2.fromOffset(42, 42),
			Text = string.upper(string.sub(self.Title, 1, 1)),
			Font = Enum.Font.GothamBold,
			TextSize = 16,
			AutoButtonColor = false,
			BorderSizePixel = 0,
			Parent = gui,
		})
		self:_paint(fab, "BackgroundColor3", "AccentSoft")
		self:_paint(fab, "TextColor3", "Accent")
		Corner(fab, 21)
		self:_stroke(fab, "Accent")
		fab.MouseButton1Click:Connect(function()
			self:Toggle()
		end)
	end

	return self
end

----------------------------------------------------------------------
-- Window methods
----------------------------------------------------------------------

function Window:Toggle()
	if self.Destroyed then
		return
	end
	self._main.Visible = not self._main.Visible
end

function Window:SetMinimized(state)
	if self.Destroyed or self.Minimized == state then
		return
	end
	self.Minimized = state
	if state then
		self._body.Visible = false
		Tween(self._main, { Size = UDim2.new(self._size.X.Scale, self._size.X.Offset, 0, 46) }, 0.2)
	else
		Tween(self._main, { Size = self._size }, 0.2)
		task.delay(0.15, function()
			if not self.Destroyed and not self.Minimized then
				self._body.Visible = true
			end
		end)
	end
end

function Window:Destroy()
	if self.Destroyed then
		return
	end
	self.Destroyed = true
	for _, connection in ipairs(self._connections) do
		connection:Disconnect()
	end
	self._connections = {}
	self._gui:Destroy()
end

function Window:Notify(title, text, duration, kind)
	if self.Destroyed then
		return
	end
	duration = duration or 4
	self._toastCount = self._toastCount + 1

	local wrap = Create("Frame", {
		Size = UDim2.new(1, 0, 0, 60),
		BackgroundTransparency = 1,
		LayoutOrder = self._toastCount,
		Parent = self._toasts,
	})
	local toast = Create("Frame", {
		Position = UDim2.new(1.2, 0, 0, 0),
		Size = UDim2.fromScale(1, 1),
		BorderSizePixel = 0,
		Parent = wrap,
	})
	self:_paint(toast, "BackgroundColor3", "Row")
	Corner(toast, 10)
	self:_stroke(toast, "Stroke")

	local bar = Create("Frame", {
		Position = UDim2.fromOffset(8, 10),
		Size = UDim2.new(0, 3, 1, -20),
		BorderSizePixel = 0,
		Parent = toast,
	})
	self:_paint(bar, "BackgroundColor3", function(theme)
		if kind == "success" then
			return theme.Success
		elseif kind == "error" then
			return theme.Danger
		end
		return theme.Accent
	end)
	Corner(bar, 2)

	self:_label(toast, {
		Position = UDim2.fromOffset(22, 8),
		Size = UDim2.new(1, -34, 0, 18),
		Text = tostring(title or ""),
		Font = Enum.Font.GothamMedium,
		TextTruncate = Enum.TextTruncate.AtEnd,
	})
	self:_label(toast, {
		Position = UDim2.fromOffset(22, 27),
		Size = UDim2.new(1, -34, 0, 26),
		Text = tostring(text or ""),
		TextSize = 12,
		TextWrapped = true,
		TextYAlignment = Enum.TextYAlignment.Top,
	}, "SubText")

	Tween(toast, { Position = UDim2.new(0, 0, 0, 0) }, 0.3, Enum.EasingStyle.Back)

	task.delay(duration, function()
		if wrap.Parent == nil then
			return
		end
		Tween(toast, { Position = UDim2.new(1.2, 0, 0, 0) }, 0.25)
		task.wait(0.3)
		if wrap.Parent then
			wrap:Destroy()
		end
	end)
end

----------------------------------------------------------------------
-- Tabs
----------------------------------------------------------------------

function Window:NewTab(name, icon)
	local window = self
	name = tostring(name or "Tab")

	local tab = setmetatable({}, Tab)
	tab._window = window
	tab._order = 0
	tab.Name = name
	tab.Active = false

	local button = Create("TextButton", {
		Name = name,
		Size = UDim2.new(1, 0, 0, 34),
		BackgroundTransparency = 1,
		Text = "",
		AutoButtonColor = false,
		BorderSizePixel = 0,
		LayoutOrder = #window._tabs + 1,
		Parent = window._tabList,
	})
	window:_paint(button, "BackgroundColor3", "AccentSoft")
	Corner(button, 8)

	local bar = Create("Frame", {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 0, 0.5, 0),
		Size = UDim2.fromOffset(3, 16),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Parent = button,
	})
	window:_paint(bar, "BackgroundColor3", "Accent")
	Corner(bar, 2)

	local labelResolver = function(theme)
		return tab.Active and theme.Accent or theme.SubText
	end

	local textX = 12
	if icon then
		local image = Create("ImageLabel", {
			Position = UDim2.fromOffset(10, 9),
			Size = UDim2.fromOffset(16, 16),
			BackgroundTransparency = 1,
			Image = tostring(icon),
			Parent = button,
		})
		window:_paint(image, "ImageColor3", labelResolver)
		textX = 34
	end

	local label = window:_label(button, {
		Position = UDim2.fromOffset(textX, 0),
		Size = UDim2.new(1, -textX - 6, 1, 0),
		Text = name,
		Font = Enum.Font.GothamMedium,
		TextTruncate = Enum.TextTruncate.AtEnd,
	}, labelResolver)

	local page = Create("ScrollingFrame", {
		Name = name,
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 3,
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		CanvasSize = UDim2.new(),
		Visible = false,
		Parent = window._pages,
	})
	window:_paint(page, "ScrollBarImageColor3", "SubText")
	Create("UIListLayout", {
		Padding = UDim.new(0, 8),
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = page,
	})
	Padding(page, 14, 12, 14, 14)
	tab._page = page

	local function setActive(active)
		tab.Active = active
		page.Visible = active
		Tween(button, { BackgroundTransparency = active and 0 or 1 }, 0.15)
		Tween(bar, { BackgroundTransparency = active and 0 or 1 }, 0.15)
		window:_tween(label, "TextColor3", labelResolver, 0.15)
	end

	function tab:Select()
		for _, other in ipairs(window._tabs) do
			if other ~= tab then
				other._setActive(false)
			end
		end
		setActive(true)
	end
	tab._setActive = setActive

	button.MouseButton1Click:Connect(function()
		tab:Select()
	end)
	button.MouseEnter:Connect(function()
		if not tab.Active then
			Tween(button, { BackgroundTransparency = 0.6 }, 0.12)
		end
	end)
	button.MouseLeave:Connect(function()
		if not tab.Active then
			Tween(button, { BackgroundTransparency = 1 }, 0.12)
		end
	end)

	table.insert(window._tabs, tab)
	if #window._tabs == 1 then
		tab:Select()
	end

	return tab
end

----------------------------------------------------------------------
-- Tab: shared row builder
----------------------------------------------------------------------

function Tab:_nextOrder()
	self._order = self._order + 1
	return self._order
end

function Tab:_row(title, desc, opts)
	opts = opts or {}
	local window = self._window
	local hasDesc = type(desc) == "string" and desc ~= ""
	local height = opts.Height or (hasDesc and 52 or 42)
	local titleScale = opts.TitleScale or 0.55

	local row = Create("Frame", {
		Name = tostring(title),
		Size = UDim2.new(1, 0, 0, height),
		BorderSizePixel = 0,
		ClipsDescendants = true,
		LayoutOrder = self:_nextOrder(),
		Parent = self._page,
	})
	window:_paint(row, "BackgroundColor3", "Row")
	Corner(row, 10)
	window:_stroke(row, "Stroke")

	window:_label(row, {
		Name = "Title",
		Position = UDim2.fromOffset(14, hasDesc and 8 or 0),
		Size = UDim2.new(titleScale, -14, 0, hasDesc and 18 or height),
		Text = tostring(title),
		Font = Enum.Font.GothamMedium,
		TextTruncate = Enum.TextTruncate.AtEnd,
	})

	if hasDesc then
		window:_label(row, {
			Name = "Description",
			Position = UDim2.fromOffset(14, 27),
			Size = UDim2.new(titleScale, -14, 0, 16),
			Text = desc,
			TextSize = 11,
			TextTruncate = Enum.TextTruncate.AtEnd,
		}, "SubText")
	end

	return row, height
end

----------------------------------------------------------------------
-- Tab: Section / Label
----------------------------------------------------------------------

function Tab:NewSection(name)
	local window = self._window
	local label = window:_label(self._page, {
		Name = "Section",
		Size = UDim2.new(1, 0, 0, 22),
		Text = tostring(name),
		Font = Enum.Font.GothamMedium,
		TextSize = 12,
		LayoutOrder = self:_nextOrder(),
	}, "SubText")
	return {
		Instance = label,
		Set = function(text)
			label.Text = tostring(text)
		end,
	}
end

function Tab:NewLabel(text)
	local window = self._window
	local label = window:_label(self._page, {
		Name = "Label",
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Text = tostring(text),
		TextSize = 12,
		TextWrapped = true,
		LayoutOrder = self:_nextOrder(),
	}, "SubText")
	return {
		Instance = label,
		Set = function(newText)
			label.Text = tostring(newText)
		end,
	}
end

----------------------------------------------------------------------
-- Tab: Button
----------------------------------------------------------------------

function Tab:NewButton(title, desc, callback, buttonText)
	local window = self._window
	local row, h = self:_row(title, desc)

	local button = Create("TextButton", {
		Name = "Action",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -12, 0, h / 2),
		Size = UDim2.fromOffset(76, 28),
		Text = buttonText or "Run",
		Font = Enum.Font.GothamMedium,
		TextSize = 12,
		AutoButtonColor = false,
		BorderSizePixel = 0,
		Parent = row,
	})
	window:_paint(button, "BackgroundColor3", "Accent")
	window:_paint(button, "TextColor3", "OnAccent")
	Corner(button, 8)

	button.MouseEnter:Connect(function()
		Tween(button, { BackgroundColor3 = window.Theme.Accent:Lerp(WHITE, 0.18) }, 0.12)
	end)
	button.MouseLeave:Connect(function()
		window:_tween(button, "BackgroundColor3", "Accent", 0.12)
	end)

	local function fire()
		Tween(button, { Size = UDim2.fromOffset(72, 26) }, 0.06)
		task.delay(0.06, function()
			if button.Parent then
				Tween(button, { Size = UDim2.fromOffset(76, 28) }, 0.1)
			end
		end)
		Safe(callback)
	end
	button.MouseButton1Click:Connect(fire)

	return {
		Instance = row,
		Fire = fire,
		SetText = function(text)
			button.Text = tostring(text)
		end,
	}
end

----------------------------------------------------------------------
-- Tab: Toggle
----------------------------------------------------------------------

function Tab:NewToggle(title, desc, callback, default)
	local window = self._window
	local row, h = self:_row(title, desc)
	local state = default == true

	local track = Create("Frame", {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -14, 0, h / 2),
		Size = UDim2.fromOffset(40, 22),
		BorderSizePixel = 0,
		Parent = row,
	})
	local trackResolver = function(theme)
		return state and theme.Accent or theme.Stroke
	end
	window:_paint(track, "BackgroundColor3", trackResolver)
	Corner(track, 11)

	local knob = Create("Frame", {
		AnchorPoint = Vector2.new(0, 0.5),
		Size = UDim2.fromOffset(16, 16),
		BorderSizePixel = 0,
		Parent = track,
	})
	local knobResolver = function(theme)
		return state and theme.OnAccent or theme.SubText
	end
	window:_paint(knob, "BackgroundColor3", knobResolver)
	Corner(knob, 8)

	local function render(animate)
		local position = state and UDim2.new(1, -19, 0.5, 0) or UDim2.new(0, 3, 0.5, 0)
		if animate then
			Tween(knob, { Position = position }, 0.16)
			window:_tween(track, "BackgroundColor3", trackResolver, 0.16)
			window:_tween(knob, "BackgroundColor3", knobResolver, 0.16)
		else
			knob.Position = position
			track.BackgroundColor3 = window:_resolve(trackResolver)
			knob.BackgroundColor3 = window:_resolve(knobResolver)
		end
	end
	render(false)

	local hit = Create("TextButton", {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Text = "",
		AutoButtonColor = false,
		Parent = row,
	})

	local api = { Instance = row }

	function api.Set(value, silent)
		state = value == true
		render(true)
		if not silent then
			Safe(callback, state)
		end
	end

	function api.Get()
		return state
	end

	hit.MouseButton1Click:Connect(function()
		api.Set(not state)
	end)

	return api
end

----------------------------------------------------------------------
-- Tab: Textbox
----------------------------------------------------------------------

function Tab:NewTextbox(title, desc, callback, placeholder)
	local window = self._window
	local row, h = self:_row(title, desc)

	local box = Create("TextBox", {
		Name = "Input",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -12, 0, h / 2),
		Size = UDim2.fromOffset(140, 28),
		Text = "",
		PlaceholderText = placeholder or "Enter value",
		ClearTextOnFocus = false,
		Font = Enum.Font.Gotham,
		TextSize = 12,
		BorderSizePixel = 0,
		Parent = row,
	})
	window:_paint(box, "BackgroundColor3", "Input")
	window:_paint(box, "TextColor3", "Text")
	window:_paint(box, "PlaceholderColor3", "SubText")
	Corner(box, 8)
	local stroke = window:_stroke(box, "Stroke")
	Padding(box, 8, 0, 8, 0)

	box.Focused:Connect(function()
		Tween(stroke, { Color = window.Theme.Accent }, 0.12)
	end)
	box.FocusLost:Connect(function(enterPressed)
		window:_tween(stroke, "Color", "Stroke", 0.12)
		Safe(callback, box.Text, enterPressed)
	end)

	return {
		Instance = row,
		Set = function(text)
			box.Text = tostring(text)
		end,
		Get = function()
			return box.Text
		end,
	}
end

----------------------------------------------------------------------
-- Tab: Slider
----------------------------------------------------------------------

function Tab:NewSlider(title, desc, min, max, default, callback, step)
	local window = self._window
	min = min or 0
	max = max or 100
	local row, h = self:_row(title, desc, { TitleScale = 0.36 })

	local valueBox = Create("TextBox", {
		Name = "Value",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -12, 0, h / 2),
		Size = UDim2.fromOffset(46, 26),
		Text = Fmt(default or min),
		ClearTextOnFocus = false,
		Font = Enum.Font.Gotham,
		TextSize = 12,
		BorderSizePixel = 0,
		Parent = row,
	})
	window:_paint(valueBox, "BackgroundColor3", "Input")
	window:_paint(valueBox, "TextColor3", "Text")
	Corner(valueBox, 8)
	window:_stroke(valueBox, "Stroke")

	local slider
	slider = BuildSlider(window, row, {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -68, 0, h / 2),
		Size = UDim2.new(0.6, -90, 0, 20),
		Min = min,
		Max = max,
		Step = step or 1,
		Value = default or min,
		OnChange = function(value, silent)
			valueBox.Text = Fmt(value)
			if not silent then
				Safe(callback, value)
			end
		end,
	})

	valueBox.FocusLost:Connect(function()
		local number = tonumber(valueBox.Text)
		if number then
			slider.Set(number)
		else
			valueBox.Text = Fmt(slider.Get())
		end
	end)

	return {
		Instance = row,
		Set = slider.Set,
		Get = slider.Get,
	}
end

----------------------------------------------------------------------
-- Tab: Dropdown
----------------------------------------------------------------------

function Tab:NewDropdown(title, desc, options, callback, default)
	local window = self._window
	options = options or {}
	local row, h = self:_row(title, desc)
	local selected = default or options[1]
	local open = false

	local header = Create("TextButton", {
		Name = "Header",
		Size = UDim2.new(1, 0, 0, h),
		BackgroundTransparency = 1,
		Text = "",
		AutoButtonColor = false,
		Parent = row,
	})

	local current = Create("TextButton", {
		Name = "Current",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -12, 0, h / 2),
		Size = UDim2.fromOffset(140, 28),
		Text = "",
		AutoButtonColor = false,
		BorderSizePixel = 0,
		Parent = row,
	})
	window:_paint(current, "BackgroundColor3", "Input")
	Corner(current, 8)
	window:_stroke(current, "Stroke")

	local currentLabel = window:_label(current, {
		Position = UDim2.fromOffset(10, 0),
		Size = UDim2.new(1, -30, 1, 0),
		Text = tostring(selected or "Select"),
		TextSize = 12,
		TextTruncate = Enum.TextTruncate.AtEnd,
	})
	local arrow = window:_label(current, {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -8, 0.5, 0),
		Size = UDim2.fromOffset(14, 14),
		Text = "v",
		TextSize = 11,
		TextXAlignment = Enum.TextXAlignment.Center,
	}, "SubText")

	local list = Create("ScrollingFrame", {
		Name = "List",
		Position = UDim2.new(0, 10, 0, h + 2),
		Size = UDim2.new(1, -20, 0, 0),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 3,
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		CanvasSize = UDim2.new(),
		Parent = row,
	})
	window:_paint(list, "ScrollBarImageColor3", "SubText")
	Create("UIListLayout", {
		Padding = UDim.new(0, 4),
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = list,
	})

	local entries = {}

	local function listHeight()
		local count = math.min(#options, 5)
		return count * 28 + math.max(count - 1, 0) * 4
	end

	local function resize()
		list.Size = UDim2.new(1, -20, 0, listHeight())
		local target = open and (h + 2 + listHeight() + 10) or h
		Tween(row, { Size = UDim2.new(1, 0, 0, target) }, 0.2)
		Tween(arrow, { Rotation = open and 180 or 0 }, 0.2)
	end

	local api = { Instance = row }

	local function select(option, silent)
		selected = option
		currentLabel.Text = tostring(option)
		for _, entry in ipairs(entries) do
			window:_tween(entry.button, "BackgroundColor3", entry.bg, 0.12)
			window:_tween(entry.button, "TextColor3", entry.fg, 0.12)
		end
		if not silent then
			Safe(callback, option)
		end
	end

	local function rebuild()
		for _, entry in ipairs(entries) do
			entry.button:Destroy()
		end
		entries = {}
		for index, option in ipairs(options) do
			local button = Create("TextButton", {
				Name = tostring(option),
				Size = UDim2.new(1, -6, 0, 28),
				Text = tostring(option),
				Font = Enum.Font.Gotham,
				TextSize = 12,
				TextXAlignment = Enum.TextXAlignment.Left,
				AutoButtonColor = false,
				BorderSizePixel = 0,
				LayoutOrder = index,
				Parent = list,
			})
			Padding(button, 10, 0, 6, 0)
			Corner(button, 6)
			local bg = function(theme)
				return selected == option and theme.AccentSoft or theme.Input
			end
			local fg = function(theme)
				return selected == option and theme.Accent or theme.Text
			end
			window:_paint(button, "BackgroundColor3", bg)
			window:_paint(button, "TextColor3", fg)
			table.insert(entries, { button = button, bg = bg, fg = fg })
			button.MouseButton1Click:Connect(function()
				select(option)
				open = false
				resize()
			end)
		end
	end
	rebuild()

	local function toggle()
		open = not open
		resize()
	end
	header.MouseButton1Click:Connect(toggle)
	current.MouseButton1Click:Connect(toggle)

	function api.Set(option, silent)
		select(option, silent)
	end

	function api.Get()
		return selected
	end

	function api.SetOptions(newOptions, keepSelection)
		options = newOptions or {}
		if not (keepSelection and table.find(options, selected)) then
			selected = options[1]
			currentLabel.Text = tostring(selected or "Select")
		end
		rebuild()
		if open then
			resize()
		end
	end

	return api
end

----------------------------------------------------------------------
-- Tab: Keybind
----------------------------------------------------------------------

function Tab:NewKeybind(title, desc, default, callback)
	local window = self._window
	local row, h = self:_row(title, desc)
	local key = default or Enum.KeyCode.F
	local listening = false

	local button = Create("TextButton", {
		Name = "Key",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -12, 0, h / 2),
		Size = UDim2.fromOffset(96, 28),
		Text = key.Name,
		Font = Enum.Font.GothamMedium,
		TextSize = 12,
		AutoButtonColor = false,
		BorderSizePixel = 0,
		Parent = row,
	})
	window:_paint(button, "BackgroundColor3", "Input")
	window:_paint(button, "TextColor3", function(theme)
		return listening and theme.Accent or theme.Text
	end)
	Corner(button, 8)
	local stroke = window:_stroke(button, "Stroke")

	button.MouseButton1Click:Connect(function()
		listening = true
		button.Text = "..."
		Tween(stroke, { Color = window.Theme.Accent }, 0.12)
		window:_tween(button, "TextColor3", function(theme)
			return theme.Accent
		end, 0.12)
	end)

	local function stopListening()
		listening = false
		button.Text = key.Name
		window:_tween(stroke, "Color", "Stroke", 0.12)
		window:_tween(button, "TextColor3", "Text", 0.12)
	end

	window:_connect(UserInputService.InputBegan, function(input, processed)
		if listening then
			if input.UserInputType == Enum.UserInputType.Keyboard then
				if input.KeyCode ~= Enum.KeyCode.Escape then
					key = input.KeyCode
				end
				stopListening()
			end
			return
		end
		if not processed and input.UserInputType == Enum.UserInputType.Keyboard and input.KeyCode == key then
			Safe(callback, key)
		end
	end)

	return {
		Instance = row,
		Set = function(newKey)
			key = newKey
			button.Text = key.Name
		end,
		Get = function()
			return key
		end,
	}
end

----------------------------------------------------------------------
-- Tab: Color picker
----------------------------------------------------------------------

function Tab:NewColorPicker(title, desc, default, callback)
	local window = self._window
	local color = default or Color3.fromRGB(45, 212, 191)
	local hue, sat, val = color:ToHSV()
	local row, h = self:_row(title, desc)
	local open = false

	local header = Create("TextButton", {
		Name = "Header",
		Size = UDim2.new(1, 0, 0, h),
		BackgroundTransparency = 1,
		Text = "",
		AutoButtonColor = false,
		Parent = row,
	})

	local hex = window:_label(row, {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -58, 0, h / 2),
		Size = UDim2.fromOffset(70, 18),
		Text = "#" .. color:ToHex(),
		TextSize = 11,
		TextXAlignment = Enum.TextXAlignment.Right,
	}, "SubText")

	local preview = Create("TextButton", {
		Name = "Preview",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -12, 0, h / 2),
		Size = UDim2.fromOffset(36, 22),
		Text = "",
		AutoButtonColor = false,
		BackgroundColor3 = color,
		BorderSizePixel = 0,
		Parent = row,
	})
	Corner(preview, 6)
	window:_stroke(preview, "Stroke")

	local panel = Create("Frame", {
		Name = "Panel",
		Position = UDim2.new(0, 14, 0, h + 4),
		Size = UDim2.new(1, -28, 0, 78),
		BackgroundTransparency = 1,
		Parent = row,
	})

	local function update(fromUser)
		color = Color3.fromHSV(hue, sat, val)
		preview.BackgroundColor3 = color
		hex.Text = "#" .. color:ToHex()
		if fromUser then
			Safe(callback, color)
		end
	end

	local sliders = {}
	local names = { "H", "S", "V" }
	for index, letter in ipairs(names) do
		window:_label(panel, {
			Position = UDim2.fromOffset(0, (index - 1) * 26),
			Size = UDim2.fromOffset(18, 22),
			Text = letter,
			TextSize = 12,
		}, "SubText")

		local initial = hue
		if index == 2 then
			initial = sat
		elseif index == 3 then
			initial = val
		end

		sliders[letter] = BuildSlider(window, panel, {
			Position = UDim2.fromOffset(26, (index - 1) * 26),
			Size = UDim2.new(1, -26, 0, 22),
			Min = 0,
			Max = 1,
			Step = 0.01,
			Value = initial,
			OnChange = function(value, silent)
				if index == 1 then
					hue = value
				elseif index == 2 then
					sat = value
				else
					val = value
				end
				update(not silent)
			end,
		})
	end

	local function toggle()
		open = not open
		Tween(row, { Size = UDim2.new(1, 0, 0, open and (h + 92) or h) }, 0.2)
	end
	header.MouseButton1Click:Connect(toggle)
	preview.MouseButton1Click:Connect(toggle)

	local api = { Instance = row }

	function api.Set(newColor, silent)
		hue, sat, val = newColor:ToHSV()
		sliders.H.Set(hue, true)
		sliders.S.Set(sat, true)
		sliders.V.Set(val, true)
		update(false)
		if not silent then
			Safe(callback, color)
		end
	end

	function api.Get()
		return color
	end

	return api
end

----------------------------------------------------------------------
-- Tab: Code block
----------------------------------------------------------------------

function Tab:NewCode(title, code)
	local window = self._window
	code = tostring(code or "")

	local frame = Create("Frame", {
		Name = "Code",
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BorderSizePixel = 0,
		LayoutOrder = self:_nextOrder(),
		Parent = self._page,
	})
	window:_paint(frame, "BackgroundColor3", "Input")
	Corner(frame, 10)
	window:_stroke(frame, "Stroke")
	Create("UIListLayout", {
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = frame,
	})

	local header = Create("Frame", {
		Name = "Header",
		Size = UDim2.new(1, 0, 0, 32),
		BorderSizePixel = 0,
		LayoutOrder = 1,
		Parent = frame,
	})
	window:_paint(header, "BackgroundColor3", "Topbar")
	Corner(header, 10)

	local headerFill = Create("Frame", {
		Position = UDim2.new(0, 0, 1, -10),
		Size = UDim2.new(1, 0, 0, 10),
		BorderSizePixel = 0,
		Parent = header,
	})
	window:_paint(headerFill, "BackgroundColor3", "Topbar")

	local dotColors = {
		Color3.fromRGB(248, 113, 113),
		Color3.fromRGB(251, 191, 36),
		Color3.fromRGB(74, 222, 128),
	}
	for index, dotColor in ipairs(dotColors) do
		local dot = Create("Frame", {
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(0, 12 + (index - 1) * 14, 0.5, 0),
			Size = UDim2.fromOffset(8, 8),
			BackgroundColor3 = dotColor,
			BorderSizePixel = 0,
			ZIndex = 2,
			Parent = header,
		})
		Corner(dot, 4)
	end

	window:_label(header, {
		Position = UDim2.fromOffset(58, 0),
		Size = UDim2.new(1, -140, 1, 0),
		Text = tostring(title or "Code"),
		TextSize = 12,
		ZIndex = 2,
		TextTruncate = Enum.TextTruncate.AtEnd,
	}, "SubText")

	local copy = Create("TextButton", {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -10, 0.5, 0),
		Size = UDim2.fromOffset(60, 22),
		BackgroundTransparency = 1,
		Text = "Copy",
		Font = Enum.Font.GothamMedium,
		TextSize = 12,
		AutoButtonColor = false,
		ZIndex = 2,
		Parent = header,
	})
	window:_paint(copy, "TextColor3", "Accent")

	local body = Create("TextLabel", {
		Name = "Body",
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		Text = code,
		Font = Enum.Font.Code,
		TextSize = 12,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		LayoutOrder = 2,
		Parent = frame,
	})
	window:_paint(body, "TextColor3", "Text")
	Padding(body, 12, 10, 12, 12)

	copy.MouseButton1Click:Connect(function()
		local ok = pcall(function()
			setclipboard(code)
		end)
		if ok then
			copy.Text = "Copied"
			task.delay(1.5, function()
				if copy.Parent then
					copy.Text = "Copy"
				end
			end)
		else
			window:Notify("Copy", "Clipboard is not available here.", 3, "error")
		end
	end)

	return {
		Instance = frame,
		Set = function(newCode)
			code = tostring(newCode)
			body.Text = code
		end,
	}
end

----------------------------------------------------------------------

Aurora.new = function(options)
	return Aurora:NewWindow(options)
end

return Aurora
