--!nocheck
-- ClientMain (LocalScript)
-- HUD, phone apps, travel cutscenes, driving/flying controls, haircut job, GameStation.

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local UIS = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Lighting = game:GetService("Lighting")
local GuiService = game:GetService("GuiService")

-- controller (PlayStation / Xbox) helpers
local function padDown(...)
	for _, k in ipairs({ ... }) do
		local ok, down = pcall(function()
			return UIS:IsGamepadButtonDown(Enum.UserInputType.Gamepad1, k)
		end)
		if ok and down then
			return true
		end
	end
	return false
end
local function usingPad()
	local t = UIS:GetLastInputType()
	return t == Enum.UserInputType.Gamepad1 or t == Enum.UserInputType.Gamepad2
end

local player = Players.LocalPlayer
local Remotes = RS:WaitForChild("Remotes")
local Action = Remotes:WaitForChild("Action")
local ToClient = Remotes:WaitForChild("ToClient")
local Football = require(script.Parent:WaitForChild("FootballGame"))
local Prog = require(script.Parent:WaitForChild("Progression"))
local MatchSim = require(script.Parent:WaitForChild("MatchSim"))
MatchSim.init()
local AmazonTour = require(script.Parent:WaitForChild("AmazonTour"))
local WaterSports = require(script.Parent:WaitForChild("WaterSports"))
local Camels = require(script.Parent:WaitForChild("Camels"))
local DubaiGames = require(script.Parent:WaitForChild("DubaiGames"))
local CityLife = require(script.Parent:WaitForChild("CityLife"))
local MapView = require(script.Parent:WaitForChild("MapView"))
local Scenery = require(script.Parent:WaitForChild("Scenery"))
local Wrestling = require(script.Parent:WaitForChild("Wrestling"))
local JupiterFX = require(script.Parent:WaitForChild("JupiterFX"))
local SkyCapsule = require(script.Parent:WaitForChild("SkyCapsule"))
local LondonFX = require(script.Parent:WaitForChild("LondonFX"))
local Restaurant = require(script.Parent:WaitForChild("Restaurant"))
local DubaiFX = require(script.Parent:WaitForChild("DubaiFX"))
local BarcelonaFX = require(script.Parent:WaitForChild("BarcelonaFX"))
local JungleTrek = require(script.Parent:WaitForChild("JungleTrek"))
local BeijingFX = require(script.Parent:WaitForChild("BeijingFX"))
local SingaporeFX = require(script.Parent:WaitForChild("SingaporeFX"))
local BangkokFX = require(script.Parent:WaitForChild("BangkokFX"))
local NairobiFX = require(script.Parent:WaitForChild("NairobiFX"))
local RomeFX = require(script.Parent:WaitForChild("RomeFX"))
local SeoulFX = require(script.Parent:WaitForChild("SeoulFX"))
Scenery.init()

local state = { cash = 0, followers = 0, subs = 0, cars = {}, autographs = {}, channel = "", zone = "home", totalViews = 0, videos = 0 }
local catalog = nil
local feed = {}

------------------------------------------------------------------
-- UI helpers
------------------------------------------------------------------
local FONT = Enum.Font.FredokaOne
local BODY = Enum.Font.Gotham
local WHITE = Color3.new(1, 1, 1)
local ACCENT = Color3.fromRGB(80, 110, 255)
local DARK = Color3.fromRGB(28, 30, 42)

local function new(class, props, children)
	local o = Instance.new(class)
	local parent
	for k, v in pairs(props or {}) do
		if k == "Parent" then
			parent = v
		else
			o[k] = v
		end
	end
	for _, c in ipairs(children or {}) do
		c.Parent = o
	end
	if parent then
		o.Parent = parent
	end
	return o
end
local function corner(r)
	return new("UICorner", { CornerRadius = UDim.new(0, r or 12) })
end
local function stroke(color, t)
	return new("UIStroke", { Color = color or Color3.fromRGB(70, 70, 90), Thickness = t or 2, ApplyStrokeMode = Enum.ApplyStrokeMode.Border })
end
local function fmt(n)
	local s = tostring(math.floor(n or 0))
	local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
	if out:sub(1, 1) == "," then
		out = out:sub(2)
	end
	return out
end
local function autoScale(frame, w, h)
	local sc = new("UIScale", { Parent = frame })
	local function upd()
		local vp = workspace.CurrentCamera.ViewportSize
		sc.Scale = math.clamp(math.min((vp.X - 20) / w, (vp.Y - 80) / h), 0.45, 1)
	end
	upd()
	workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(upd)
	return sc
end

local gui = new("ScreenGui", { Name = "WorldHopperUI", ResetOnSpawn = false, ZIndexBehavior = Enum.ZIndexBehavior.Sibling, Parent = player:WaitForChild("PlayerGui") })
local overlayGui = new("ScreenGui", { Name = "Overlay", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 10, Parent = player.PlayerGui })

------------------------------------------------------------------
-- ⏳ LOADING SCREEN: a brand-new server first builds all the cities. Until the world (and your phone's
-- menus) are ready, you wait here and your character is held still, so you don't land in a half-built world.
------------------------------------------------------------------
do
	local loadGui = new("ScreenGui", { Name = "Loading", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 100, Parent = player.PlayerGui })
	local bg = new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.fromRGB(16, 26, 54), Parent = loadGui }, {
		new("UIGradient", { Color = ColorSequence.new(Color3.fromRGB(34, 62, 120), Color3.fromRGB(10, 14, 32)), Rotation = 90 }),
	})
	local title = new("TextLabel", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.36), Size = UDim2.new(0.9, 0, 0, 90), BackgroundTransparency = 1, Text = "🌍 DREAMLIFE", Font = FONT, TextScaled = true, TextColor3 = WHITE, Parent = bg })
	local sub = new("TextLabel", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(0.9, 0, 0, 34), BackgroundTransparency = 1, Text = "Getting the world ready…", Font = FONT, TextSize = 26, TextColor3 = Color3.fromRGB(205, 222, 255), Parent = bg })
	local bar = new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.57), Size = UDim2.new(0.5, 0, 0, 16), BackgroundColor3 = Color3.fromRGB(40, 52, 86), Parent = bg }, { corner(8) })
	local fill = new("Frame", { Size = UDim2.fromScale(0.03, 1), BackgroundColor3 = Color3.fromRGB(255, 200, 60), Parent = bar }, { corner(8) })
	local tip = new("TextLabel", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.68), Size = UDim2.new(0.85, 0, 0, 64), BackgroundTransparency = 1, TextWrapped = true, Text = "", Font = FONT, TextSize = 22, TextColor3 = Color3.fromRGB(255, 236, 190), Parent = bg })
	local TIPS = {
		"📱 Open your phone with M — or △ / Y on a controller",
		"✈️ Fly to 20 cities from any airport — or hire a private jet!",
		"🛂 Collect passport stamps at famous places in every city",
		"📍 The Places app takes a taxi anywhere in the city",
		"☀️ Switch day and night with T — or ▶ on the D-pad",
		"🦕 A life-size dinosaur lives in the Dubai Grand Mall",
		"⛲ Watch the fountain shows in Dubai and Barcelona",
		"🐘 Spot wild animals on safari in Nairobi",
	}
	task.spawn(function()
		local t0 = os.clock()
		local held = nil
		local tipAt, ti = -10, math.random(#TIPS)
		while true do
			-- wait for EVERY city (not just the first one), so nothing is still being built while you play
			local worldReady = workspace:GetAttribute("WorldReady") == true
			local allReady = workspace:GetAttribute("AllCitiesReady") == true
			if worldReady and allReady and catalog ~= nil then
				break
			end
			if os.clock() - t0 > 600 then
				break -- never keep anyone here for ever
			end
			local p = math.clamp(workspace:GetAttribute("WorldProgress") or 0, 0, 1)
			local city = workspace:GetAttribute("WorldBuilding")
			if worldReady and allReady then
				sub.Text = "Almost there… loading your phone"
				p = 1
			elseif p > 0 then
				sub.Text = "Building " .. (city and (city .. "… ") or "the cities… ") .. math.floor(p * 100 + 0.5) .. "%"
			end
			fill.Size = UDim2.fromScale(math.max(0.03, p * 0.95), 1)
			if os.clock() - tipAt > 5 then
				tipAt = os.clock()
				ti = ti % #TIPS + 1
				tip.Text = TIPS[ti]
			end
			-- hold your character still meanwhile
			local hrp = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
			if hrp and not hrp.Anchored then
				hrp.Anchored = true
				held = hrp
			end
			task.wait(0.2)
		end
		sub.Text = "Ready! ✨ Have fun!"
		fill.Size = UDim2.fromScale(1, 1)
		task.wait(1.5) -- let the last parts of the world arrive
		if held and held.Parent then
			held.Anchored = false
		end
		local ti2 = TweenInfo.new(0.8)
		TweenService:Create(bg, ti2, { BackgroundTransparency = 1 }):Play()
		for _, l in ipairs({ title, sub, tip }) do
			TweenService:Create(l, ti2, { TextTransparency = 1 }):Play()
		end
		TweenService:Create(bar, ti2, { BackgroundTransparency = 1 }):Play()
		TweenService:Create(fill, ti2, { BackgroundTransparency = 1 }):Play()
		task.wait(0.85)
		loadGui:Destroy()
	end)
end

------------------------------------------------------------------
-- HUD
------------------------------------------------------------------
local hud = new("Frame", {
	AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -10, 0, 6), Size = UDim2.fromOffset(600, 40),
	BackgroundColor3 = Color3.fromRGB(20, 20, 30), BackgroundTransparency = 0.2, Parent = gui,
}, { corner(14), new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Center, VerticalAlignment = Enum.VerticalAlignment.Center, Padding = UDim.new(0, 6) }) })
autoScale(hud, 640, 300)
local function hudLabel(w, color)
	return new("TextLabel", { Size = UDim2.new(0, w, 1, 0), BackgroundTransparency = 1, Font = FONT, TextSize = 19, TextColor3 = color, Text = "", Parent = hud })
end
local cashL = hudLabel(150, Color3.fromRGB(120, 255, 140))
local folL = hudLabel(110, Color3.fromRGB(120, 200, 255))
local subL = hudLabel(110, Color3.fromRGB(255, 110, 110))
local zoneL = hudLabel(205, Color3.fromRGB(255, 225, 120))

------------------------------------------------------------------
-- Notifications
------------------------------------------------------------------
local toasts = new("Frame", {
	AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -206, 0, 96), Size = UDim2.fromOffset(460, 400),
	BackgroundTransparency = 1, Parent = gui,
}, { new("UIListLayout", { Padding = UDim.new(0, 6), HorizontalAlignment = Enum.HorizontalAlignment.Center }) })
autoScale(toasts, 540, 300)

local function notify(text, kind)
	local col = kind == "good" and Color3.fromRGB(30, 120, 60) or kind == "bad" and Color3.fromRGB(150, 40, 50) or Color3.fromRGB(35, 40, 70)
	local t = new("TextLabel", {
		Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundColor3 = col, BackgroundTransparency = 0.1,
		Text = text, TextWrapped = true, TextSize = 18, Font = FONT, TextColor3 = WHITE, Parent = toasts,
	}, { corner(10), new("UIPadding", { PaddingTop = UDim.new(0, 8), PaddingBottom = UDim.new(0, 8), PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 10) }) })
	local kids = {}
	for _, c in ipairs(toasts:GetChildren()) do
		if c:IsA("TextLabel") then
			table.insert(kids, c)
		end
	end
	if #kids > 5 then
		kids[1]:Destroy()
	end
	task.delay(4.5, function()
		if t.Parent then
			TweenService:Create(t, TweenInfo.new(0.5), { BackgroundTransparency = 1, TextTransparency = 1 }):Play()
			task.wait(0.5)
			t:Destroy()
		end
	end)
end

Prog.init({ gui = gui, overlay = overlayGui, Action = Action, notify = notify, fmt = fmt })
require(script.Parent:WaitForChild("Music")).init(gui)

------------------------------------------------------------------
-- Phone
------------------------------------------------------------------
local phoneBtn = new("TextButton", {
	AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 12, 0.5, 0), Size = UDim2.fromOffset(72, 72),
	BackgroundColor3 = Color3.fromRGB(25, 25, 35), Text = "📱", TextSize = 38, Font = FONT, TextColor3 = WHITE, Parent = gui,
}, { corner(20), stroke(ACCENT, 3) })
local phoneLbl = new("TextLabel", { Size = UDim2.new(1, 0, 0, 16), Position = UDim2.new(0, 0, 1, 2), BackgroundTransparency = 1, Text = "Phone (M)", Font = FONT, TextSize = 14, TextColor3 = WHITE, TextStrokeTransparency = 0.3, Parent = phoneBtn })
-- on a controller: a △ / Y badge on the phone button, and the label says which button to press
local padBadge = new("ImageLabel", {
	AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(1, -4, 0, 4), Size = UDim2.fromOffset(30, 30),
	BackgroundTransparency = 1, Image = "", Visible = false, ZIndex = 3, Parent = phoneBtn,
})
local function padGlyph()
	local ok, img = pcall(function()
		return UIS:GetImageForKeyCode(Enum.KeyCode.ButtonY)
	end)
	return ok and img or ""
end
local function phoneHintText()
	-- PlayStation calls it Triangle, Xbox calls it Y
	local ok, str = pcall(function()
		return UIS:GetStringForKeyCode(Enum.KeyCode.ButtonY)
	end)
	str = ok and str or ""
	if str == "" or str == "ButtonY" then
		return "△ / Y"
	end
	return str
end
local function refreshPhoneLabel()
	local pad = UIS:GetLastInputType().Name:find("Gamepad") ~= nil
	local img = pad and padGlyph() or ""
	padBadge.Image = img
	padBadge.Visible = pad and img ~= ""
	phoneLbl.Text = pad and ("Phone (" .. phoneHintText() .. ")") or "Phone (M)"
end
refreshPhoneLabel()
UIS.LastInputTypeChanged:Connect(refreshPhoneLabel)
-- the first time you use a controller, a bubble points at the phone and tells you which button opens it
local phoneHintShown = false
local function showPhoneHint()
	if phoneHintShown then
		return
	end
	phoneHintShown = true
	local img = padGlyph()
	local bubble = new("Frame", {
		AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 96, 0.5, 0), Size = UDim2.fromOffset(300, 64),
		BackgroundColor3 = Color3.fromRGB(255, 215, 60), Parent = gui,
	}, { corner(16) })
	new("TextLabel", {
		Position = UDim2.fromOffset(img ~= "" and 60 or 14, 0), Size = UDim2.new(1, img ~= "" and -70 or -24, 1, 0), BackgroundTransparency = 1,
		Text = img ~= "" and "◀ Press this button to open your phone 📱" or ("◀ Press " .. phoneHintText() .. " to open your phone 📱"),
		Font = FONT, TextScaled = true, TextWrapped = true, TextColor3 = Color3.fromRGB(30, 30, 40), Parent = bubble,
	})
	if img ~= "" then
		new("ImageLabel", { Position = UDim2.fromOffset(10, 10), Size = UDim2.fromOffset(44, 44), BackgroundTransparency = 1, Image = img, Parent = bubble })
	end
	task.spawn(function()
		for _ = 1, 6 do
			TweenService:Create(phoneBtn, TweenInfo.new(0.35), { Size = UDim2.fromOffset(84, 84) }):Play()
			task.wait(0.4)
			TweenService:Create(phoneBtn, TweenInfo.new(0.35), { Size = UDim2.fromOffset(72, 72) }):Play()
			task.wait(0.4)
			if not bubble.Parent then
				break
			end
		end
		task.wait(4)
		bubble:Destroy()
	end)
end
task.spawn(function()
	task.wait(8)
	while not phoneHintShown do
		if UIS:GetLastInputType().Name:find("Gamepad") or (UIS.GamepadEnabled and not UIS.KeyboardEnabled) then
			showPhoneHint()
		end
		task.wait(2)
	end
end)

local phone = new("Frame", {
	AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 96, 0.5, 0), Size = UDim2.fromOffset(330, 590),
	BackgroundColor3 = Color3.fromRGB(12, 12, 16), Visible = false, Parent = gui,
}, { corner(30), stroke(Color3.fromRGB(70, 70, 85), 4) })
local phoneScale = autoScale(phone, 340, 600)

local screen = new("Frame", { Position = UDim2.fromOffset(10, 38), Size = UDim2.new(1, -20, 1, -96), BackgroundColor3 = DARK, Parent = phone }, { corner(18) })
local appTitle = new("TextLabel", { Position = UDim2.fromOffset(20, 6), Size = UDim2.new(1, -40, 0, 28), BackgroundTransparency = 1, Font = FONT, TextSize = 18, TextColor3 = WHITE, Text = "📱 WorldPhone", TextXAlignment = Enum.TextXAlignment.Left, Parent = phone })
local closeBtn = new("TextButton", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -14, 0, 6), Size = UDim2.fromOffset(28, 26), BackgroundColor3 = Color3.fromRGB(200, 60, 70), Text = "✕", Font = FONT, TextSize = 16, TextColor3 = WHITE, Parent = phone }, { corner(8) })
local homeBtn = new("TextButton", { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -10), Size = UDim2.fromOffset(120, 40), BackgroundColor3 = Color3.fromRGB(45, 45, 60), Text = "⌂ Home", Font = FONT, TextSize = 18, TextColor3 = WHITE, Parent = phone }, { corner(20) })

local content = new("ScrollingFrame", {
	Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 5,
	CanvasSize = UDim2.new(0, 0, 0, 0), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollingDirection = Enum.ScrollingDirection.Y, Parent = screen,
}, {
	new("UIListLayout", { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }),
	new("UIPadding", { PaddingTop = UDim.new(0, 10), PaddingBottom = UDim.new(0, 10), PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 14) }),
})

local currentApp = "home"
local passportCity = nil -- the city page open in the 🛂 Passport app
local hairUnlocked = false
local closetUnlocked = false
local busy = false
local order = 0

local function add(inst)
	order += 1
	inst.LayoutOrder = order
	inst.Parent = content
	return inst
end
local function T(text, size, color, bold, align)
	return add(new("TextLabel", {
		Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, Text = text, RichText = true,
		TextWrapped = true, TextSize = size or 16, Font = bold and FONT or BODY, TextColor3 = color or Color3.fromRGB(225, 225, 235),
		TextXAlignment = align or Enum.TextXAlignment.Left,
	}))
end
local function B(text, color, cb, h)
	local b = add(new("TextButton", {
		Size = UDim2.new(1, 0, 0, h or 44), BackgroundColor3 = color or ACCENT, Text = text, TextColor3 = WHITE,
		Font = FONT, TextSize = 17, TextWrapped = true, AutoButtonColor = true,
	}, { corner(10) }))
	b.Activated:Connect(cb)
	return b
end
local function Card(h, color)
	return add(new("Frame", { Size = UDim2.new(1, 0, 0, h), BackgroundColor3 = color or Color3.fromRGB(40, 43, 60) }, { corner(12) }))
end

local renderers = {}
local function clearContent()
	for _, c in ipairs(content:GetChildren()) do
		if not (c:IsA("UIListLayout") or c:IsA("UIPadding")) then
			c:Destroy()
		end
	end
	order = 0
end
local function render()
	clearContent()
	local r = renderers[currentApp] or renderers.home
	-- an app that can't show yet (e.g. its menu hasn't arrived from the server) says so instead of going blank
	local ok, err = pcall(r)
	if not ok then
		warn("[Phone] " .. tostring(currentApp) .. ": " .. tostring(err))
		clearContent()
		T("⏳ Still loading… try again in a few seconds.", 16)
		if not catalog then
			Action:FireServer("ready")
		end
	end
end

local APPS = {
	{ id = "travel", icon = "✈️", name = "Travel", color = Color3.fromRGB(40, 140, 255) },
	{ id = "garage", icon = "🏎️", name = "Garage", color = Color3.fromRGB(255, 170, 0) },
	{ id = "house", icon = "🏠", name = "Home", color = Color3.fromRGB(80, 200, 120) },
	{ id = "taxi", icon = "📍", name = "Places", color = Color3.fromRGB(235, 175, 20) },
	{ id = "passport", icon = "🛂", name = "Passport", color = Color3.fromRGB(150, 40, 60) },
	{ id = "space", icon = "🚀", name = "Space", color = Color3.fromRGB(70, 40, 140) },
	{ id = "tube", icon = "▶️", name = "TubeStar", color = Color3.fromRGB(235, 50, 50) },
	{ id = "chirp", icon = "🐦", name = "Chirp", color = Color3.fromRGB(30, 170, 240) },
	{ id = "gs", icon = "🎮", name = "GameStation", color = Color3.fromRGB(40, 60, 160) },
	{ id = "hair", icon = "💈", name = "Barber", color = Color3.fromRGB(220, 80, 120) },
	{ id = "pets", icon = "🐾", name = "Pets", color = Color3.fromRGB(240, 150, 50) },
	{ id = "closet", icon = "👕", name = "Closet", color = Color3.fromRGB(160, 80, 220) },
	{ id = "me", icon = "⭐", name = "Profile", color = Color3.fromRGB(150, 90, 230) },
	{ id = "help", icon = "❓", name = "Guide", color = Color3.fromRGB(90, 90, 110) },
}
local appNames = { home = "📱 WorldPhone" }
for _, a in ipairs(APPS) do
	appNames[a.id] = a.icon .. " " .. a.name
end

local function openApp(id)
	currentApp = id
	phone.Visible = true
	appTitle.Text = appNames[id] or "📱 WorldPhone"
	render()
	content.CanvasPosition = Vector2.zero
	if usingPad() then
		task.defer(function()
			for _, d in ipairs(content:GetDescendants()) do
				if d:IsA("GuiButton") and d.Visible then
					GuiService.SelectedObject = d
					return
				end
			end
			GuiService.SelectedObject = closeBtn
		end)
	end
end
local function closePhone()
	phone.Visible = false
	if GuiService.SelectedObject and GuiService.SelectedObject:IsDescendantOf(phone) then
		GuiService.SelectedObject = nil
	end
	hairUnlocked = false
	closetUnlocked = false
end
-- PS5 / Xbox controller scrolling in the phone:
-- * the list always scrolls so the highlighted button stays in view
-- * HOLD the D-pad up/down to keep moving fast through a long list
-- * R2 / L2 jump 5 places down / up
do
	local function phoneButtons()
		local list = {}
		for _, d in ipairs(content:GetDescendants()) do
			if d:IsA("GuiButton") and d.Visible and d.Selectable then
				table.insert(list, d)
			end
		end
		table.sort(list, function(a, b)
			if math.abs(a.AbsolutePosition.Y - b.AbsolutePosition.Y) > 2 then
				return a.AbsolutePosition.Y < b.AbsolutePosition.Y
			end
			return a.AbsolutePosition.X < b.AbsolutePosition.X
		end)
		return list
	end
	local function keepInView(obj)
		if not (obj and phone.Visible and obj:IsDescendantOf(content)) then
			return
		end
		local sc = phoneScale.Scale
		if sc <= 0 then
			return
		end
		local top = (obj.AbsolutePosition.Y - content.AbsolutePosition.Y) / sc
		local bottom = top + obj.AbsoluteSize.Y / sc
		local view = content.AbsoluteWindowSize.Y / sc
		local margin = 50
		local y = content.CanvasPosition.Y
		if top < margin then
			y += top - margin
		elseif bottom > view - margin then
			y += bottom - (view - margin)
		else
			return
		end
		local maxY = math.max(0, content.AbsoluteCanvasSize.Y / sc - view)
		content.CanvasPosition = Vector2.new(0, math.clamp(y, 0, maxY))
	end
	GuiService:GetPropertyChangedSignal("SelectedObject"):Connect(function()
		keepInView(GuiService.SelectedObject)
	end)
	local function stepSelection(n)
		local list = phoneButtons()
		if #list == 0 then
			return
		end
		local cur = table.find(list, GuiService.SelectedObject)
		local i = cur and math.clamp(cur + n, 1, #list) or (n > 0 and 1 or #list)
		GuiService.SelectedObject = list[i]
	end
	local holdDir, holdStart = 0, 0
	UIS.InputBegan:Connect(function(input)
		if not phone.Visible then
			return
		end
		local k = input.KeyCode
		if k == Enum.KeyCode.DPadDown then
			holdDir, holdStart = 1, os.clock()
		elseif k == Enum.KeyCode.DPadUp then
			holdDir, holdStart = -1, os.clock()
		elseif k == Enum.KeyCode.ButtonR2 then
			stepSelection(5)
		elseif k == Enum.KeyCode.ButtonL2 then
			stepSelection(-5)
		end
	end)
	UIS.InputEnded:Connect(function(input)
		if input.KeyCode == Enum.KeyCode.DPadDown or input.KeyCode == Enum.KeyCode.DPadUp then
			holdDir = 0
		end
	end)
	task.spawn(function()
		while true do
			task.wait(0.1)
			if holdDir ~= 0 and phone.Visible and os.clock() - holdStart > 0.45 then
				stepSelection(holdDir)
			end
		end
	end)
	-- keep the D-pad inside the list (it used to jump out of the phone at the top or bottom)
	content.SelectionGroup = true
	content.SelectionBehaviorUp = Enum.SelectionBehavior.Stop
	content.SelectionBehaviorDown = Enum.SelectionBehavior.Stop
end

phoneBtn.Activated:Connect(function()
	if phone.Visible then
		closePhone()
	else
		openApp("home")
	end
end)
closeBtn.Activated:Connect(closePhone)
homeBtn.Activated:Connect(function()
	openApp("home")
end)
UIS.InputBegan:Connect(function(input, gp)
	-- △ / Y works even while a menu button is selected with the controller
	if gp and input.KeyCode ~= Enum.KeyCode.ButtonY then
		return
	end
	if input.KeyCode == Enum.KeyCode.M or input.KeyCode == Enum.KeyCode.ButtonY then
		if phone.Visible then
			closePhone()
		else
			openApp("home")
		end
	end
end)

------------------------------------------------------------------
-- Phone apps
------------------------------------------------------------------
renderers.home = function()
	local grid = add(new("Frame", { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1 }, {
		new("UIGridLayout", { CellSize = UDim2.fromOffset(86, 100), CellPadding = UDim2.fromOffset(10, 10), SortOrder = Enum.SortOrder.LayoutOrder }),
	}))
	for i, a in ipairs(APPS) do
		local b = new("TextButton", { BackgroundTransparency = 1, Text = "", LayoutOrder = i, Parent = grid })
		new("TextLabel", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 0), Size = UDim2.fromOffset(66, 66), BackgroundColor3 = a.color, Text = a.icon, TextSize = 34, Font = FONT, TextColor3 = WHITE, Parent = b }, { corner(18) })
		new("TextLabel", { Position = UDim2.new(0, 0, 0, 70), Size = UDim2.new(1, 0, 0, 22), BackgroundTransparency = 1, Text = a.name, TextSize = 14, Font = FONT, TextColor3 = WHITE, Parent = b })
		b.Activated:Connect(function()
			openApp(a.id)
		end)
	end
	T("💵 $" .. fmt(state.cash) .. "   👥 " .. fmt(state.followers) .. " followers", 16, Color3.fromRGB(180, 255, 190), true, Enum.TextXAlignment.Center)
end

renderers.travel = function()
	if not catalog then
		T("⏳ Loading destinations... try again in a few seconds.", 16)
		Action:FireServer("ready")
		return
	end
	if state.zone == "space" then
		T("🚀 Your rocket back to Earth is <b>FREE</b>. Pick a destination!", 16)
	elseif state.jet then
		T("🛩️ You own a <b>Private Jet</b> — fly anywhere for FREE, from anywhere!", 16, Color3.fromRGB(255, 225, 130))
	else
		T("✈️ Flights cost <b>$" .. catalog.prices.flight .. "</b>. You must be at an <b>airport</b> check-in desk. (Tip: buy a Private Jet to fly from anywhere for free!)", 15)
		if catalog.taxi and catalog.taxi[state.zone] then
			B("🚕 Not at the airport? Take a TAXI there ($" .. (catalog.taxiFare or 20) .. ")", Color3.fromRGB(225, 160, 10), function()
				closePhone()
				Action:FireServer("taxi", 1)
			end, 44)
		end
	end
	-- 🏠 home city: where you start when you join
	local homeId = state.homeCity or "home"
	local homeName = "Sunny City"
	for _, z in ipairs(catalog.zones) do
		if z.id == homeId then
			homeName = z.emoji .. " " .. z.name
		end
	end
	T("🏠 Your home city: <b>" .. homeName .. "</b> — you start here when you join.", 14, Color3.fromRGB(170, 240, 190))
	if state.zone ~= "space" and state.zone ~= homeId then
		B("🏠 Make the city I'm in my home city", Color3.fromRGB(40, 150, 90), function()
			Action:FireServer("setHome", state.zone)
			task.delay(0.5, function()
				if phone.Visible and currentApp == "travel" then
					render()
				end
			end)
		end, 44)
	end
	for _, z in ipairs(catalog.zones) do
		if z.id ~= state.zone then
			local price
			if state.zone == "space" then
				price = "FREE"
			elseif z.id == "space" then
				price = state.ship and "FREE 🛸" or ("$" .. fmt(catalog.prices.moon) .. " 🚀 from the Space Center")
			elseif state.jet then
				price = "FREE 🛩️"
			else
				price = "$" .. catalog.prices.flight
			end
			local col = z.id == "space" and Color3.fromRGB(70, 40, 140) or Color3.fromRGB(45, 95, 200)
			B(z.emoji .. "  " .. z.name .. "\n<font size=\"13\">" .. price .. "</font>", col, function()
				Action:FireServer("travel", z.id)
			end, 54).RichText = true
		end
	end
end

-- 🚀 SPACE: astronaut mode + spaceship to the planets
renderers.space = function()
	local astro = state.astro == true
	T(astro and "👨‍🚀 <b>Astronaut Mode is ON</b> — you're wearing your space suit!" or "👨‍🚀 Put on your <b>space suit</b> to become an astronaut.", 16)
	B(astro and "👕 Take the suit off" or "👨‍🚀 Turn ON Astronaut Mode", astro and Color3.fromRGB(90, 90, 110) or Color3.fromRGB(240, 120, 30), function()
		Action:FireServer("astronaut", not astro)
		task.delay(0.4, function()
			if phone.Visible and currentApp == "space" then
				render()
			end
		end)
	end, 50)
	T("🛸 <b>Spaceship</b> — pick where to fly:", 17)
	if state.zone ~= "space" then
		T(state.ship and "You own a spaceship — fly from anywhere for FREE!" or ("Board at the 🚀 SPACE CENTER in Sunny City. Ticket <b>$" .. fmt(catalog and catalog.prices.moon or 2000) .. "</b> (trips between planets are free)."), 14)
	else
		T("Flying between planets is <b>FREE</b>.", 14)
	end
	local here = state.zone == "space" and (player:GetAttribute("Planet") or "moon") or "earth"
	local dests = {
		{ "moon", "🌙 The Moon", "Moon base, buggy, craters and moon rocks", Color3.fromRGB(110, 110, 140) },
		{ "mars", "🔴 Mars", "Red dunes, a giant volcano and Mars Base", Color3.fromRGB(190, 80, 45) },
		{ "jupiter", "🪐 Jupiter", "Floating station above the giant storms", Color3.fromRGB(200, 140, 80) },
		{ "earth", "🌍 Back to Earth", "Land in your home city", Color3.fromRGB(40, 120, 200) },
	}
	for _, dst in ipairs(dests) do
		if dst[1] ~= here and not (dst[1] == "earth" and state.zone ~= "space") then
			B(dst[2] .. "\n<font size=\"12\">" .. dst[3] .. (astro and "" or "  (astronauts only)") .. "</font>", astro and dst[4] or Color3.fromRGB(70, 70, 80), function()
				if not astro then
					Action:FireServer("spaceFlight", dst[1]) -- the server explains what to do
					return
				end
				closePhone()
				Action:FireServer("spaceFlight", dst[1])
			end, 56).RichText = true
		end
	end
end

-- 🛂 World Passport: a page per city, a stamp per famous place, plus today's 3 challenges
renderers.passport = function()
	if not catalog then
		T("⏳ Loading your passport... try again in a few seconds.", 16)
		Action:FireServer("ready")
		return
	end
	local stamps, badges = state.stamps or {}, state.badges or {}
	local GOLDC = Color3.fromRGB(255, 215, 90)
	if passportCity then
		local z
		for _, zz in ipairs(catalog.zones) do
			if zz.id == passportCity then
				z = zz
			end
		end
		local list = catalog.taxi and catalog.taxi[passportCity] or {}
		local book = stamps[passportCity] or {}
		B("⬅ All cities", Color3.fromRGB(70, 75, 100), function()
			passportCity = nil
			render()
		end, 38)
		T((z and (z.emoji .. " <b>" .. z.name .. "</b>") or passportCity) .. (badges[passportCity] and "   🏅 COMPLETE!" or ""), 20)
		local here = passportCity == state.zone
		T(here and "Walk up to a place to get its stamp — or tap a missing one to take a taxi there." or "✈️ Fly here to collect these stamps.", 13, Color3.fromRGB(190, 200, 230))
		for i = 2, #list do
			local p = list[i]
			if book[p.name] then
				T("✅ " .. p.name, 16, GOLDC, true)
			elseif here then
				B("⬜ " .. p.name .. "\n<font size=\"12\">🚕 Taxi there ($" .. (catalog.taxiFare or 20) .. ")</font>", Color3.fromRGB(150, 110, 30), function()
					closePhone()
					Action:FireServer("taxi", i)
				end, 52).RichText = true
			else
				T("⬜ " .. p.name, 15, Color3.fromRGB(160, 165, 185))
			end
		end
		return
	end
	-- today's challenges
	T("📅 <b>Today's challenges</b>", 18)
	local daily = state.daily
	if type(daily) == "table" and type(daily.list) == "table" then
		for _, c in ipairs(daily.list) do
			T((c.done and "✅ " or "⬜ ") .. c.text .. "   <b>" .. (c.got or 0) .. "/" .. c.need .. "</b>", 15, c.done and Color3.fromRGB(150, 255, 170) or WHITE)
		end
		T(daily.bonus and "🌟 All done! New challenges tomorrow." or "💵 $500 + XP each · finish all 3 for a $1,500 bonus", 13, GOLDC)
	else
		T("⏳ Your challenges arrive in a moment...", 14)
	end
	-- the passport book
	local total, got, cities = 0, 0, 0
	for _, z in ipairs(catalog.zones) do
		local list = catalog.taxi and catalog.taxi[z.id] or {}
		local book = stamps[z.id] or {}
		total += math.max(0, #list - 1)
		for i = 2, #list do
			if book[list[i].name] then
				got += 1
			end
		end
		if badges[z.id] then
			cities += 1
		end
	end
	T("🛂 <b>World Passport</b>   " .. got .. "/" .. total .. " stamps · 🏅 " .. cities .. " cities", 18)
	T("Visit famous places to collect stamps ($100 each). Get every stamp in a city for a 🏅 badge and $2,000. 🎁 3 badges: World Explorer outfit · 6 badges: Globetrotter Jacket.", 13, Color3.fromRGB(190, 200, 230))
	for _, z in ipairs(catalog.zones) do
		local list = catalog.taxi and catalog.taxi[z.id]
		if list and #list > 1 then
			local book, n = stamps[z.id] or {}, 0
			for i = 2, #list do
				if book[list[i].name] then
					n += 1
				end
			end
			local col = badges[z.id] and Color3.fromRGB(170, 130, 30) or (z.id == state.zone and Color3.fromRGB(40, 120, 200) or Color3.fromRGB(55, 62, 95))
			B(z.emoji .. "  " .. z.name .. "   " .. n .. "/" .. (#list - 1) .. (badges[z.id] and "  🏅" or "") .. (z.id == state.zone and "  📍 you're here" or ""), col, function()
				passportCity = z.id
				render()
				content.CanvasPosition = Vector2.zero
			end, 44)
		end
	end
end

renderers.taxi = function()
	if not catalog then
		T("⏳ Loading places... try again in a few seconds.", 16)
		Action:FireServer("ready")
		return
	end
	local zoneName = state.zone
	for _, z in ipairs(catalog.zones) do
		if z.id == state.zone then
			zoneName = z.emoji .. " " .. z.name
		end
	end
	T("📍 <b>Places to visit</b> in " .. zoneName, 18)
	if usingPad() then
		T("🎮 Hold ⬇ / ⬆ to scroll fast · R2 / L2 jump 5 places", 13, Color3.fromRGB(170, 200, 255))
	end
	local list = catalog.taxi and catalog.taxi[state.zone]
	if list then
		T(state.zone == "space" and "🛻 The moon rover is FREE — tap a place to go there." or ("🚕 A taxi takes you there for <b>$" .. (catalog.taxiFare or 20) .. "</b>."), 14)
		for i, p in ipairs(list) do
			B(p.name .. "\n<font size=\"12\">" .. (p.desc or "") .. "</font>", Color3.fromRGB(215, 150, 10), function()
				closePhone()
				Action:FireServer("taxi", i)
			end, 56).RichText = true
		end
	end
	T("✈️ <b>Other cities</b> — tap to open Travel", 16)
	for _, z in ipairs(catalog.zones) do
		if z.id ~= state.zone then
			local sights = {}
			for k, p in ipairs(catalog.taxi and catalog.taxi[z.id] or {}) do
				if k > 1 and #sights < 3 then
					table.insert(sights, p.name)
				end
			end
			B(z.emoji .. "  " .. z.name .. "\n<font size=\"12\">" .. table.concat(sights, "   ") .. "</font>", Color3.fromRGB(45, 95, 200), function()
				openApp("travel")
			end, 56).RichText = true
		end
	end
end

renderers.garage = function()
	if not catalog then
		return
	end
	local any = false
	for _, car in ipairs(catalog.cars) do
		if table.find(state.cars, car.id) then
			any = true
			B("🏎️ Spawn " .. car.name .. "  (top speed " .. car.speed .. ")", car.color:Lerp(Color3.new(0, 0, 0), 0.35), function()
				Action:FireServer("spawnVehicle", car.id)
				closePhone()
			end, 50)
		end
	end
	if state.jet then
		any = true
		B("🛩️ Spawn Private Jet (you can fly it!)", Color3.fromRGB(150, 120, 30), function()
			Action:FireServer("spawnVehicle", "jet")
			closePhone()
		end, 50)
	end
	if not any then
		T("You don't own any vehicles yet.\n\n🏎️ Visit the <b>SUPERCAR DEALER</b> in Sunny City to buy a car (from $2,000) or a <b>Toro Furioso</b> supercar!\n\n🛩️ Private jets are sold next to the Sunny City airport.", 16)
	else
		B("🧹 Put my vehicle away", Color3.fromRGB(80, 80, 95), function()
			Action:FireServer("despawnVehicle")
		end)
	end
	T("<b>Controls</b>\nW / S = gas & brake\nA / D = steer\nJet: E = fly up, Q = fly down\nSpace = jump out", 15, Color3.fromRGB(190, 190, 210))
end

renderers.house = function()
	if state.house then
		T("🏠 You own a house in Sunny City with a pool, a sofa and a GameStation spot!", 16)
		B("🏠 Go Home", Color3.fromRGB(60, 170, 100), function()
			Action:FireServer("goHome")
			closePhone()
		end, 50)
	else
		T("You don't have a house yet.\n\n🏡 Houses cost <b>$" .. fmt(catalog and catalog.prices.house or 50000) .. "</b>. Look for the <b>FOR SALE</b> signs in the east neighbourhood of Sunny City.", 16)
	end
end

local lastVideo = nil
renderers.tube = function()
	if state.channel == "" then
		T("▶️ <b>TubeStar</b>\nStart your own channel, record videos, get subscribers and earn ad money!", 16)
		local tb = add(new("TextBox", {
			Size = UDim2.new(1, 0, 0, 44), BackgroundColor3 = Color3.fromRGB(50, 52, 70), PlaceholderText = "Channel name...", Text = "",
			ClearTextOnFocus = false, TextColor3 = WHITE, Font = FONT, TextSize = 17,
		}, { corner(10) }))
		B("Create Channel", Color3.fromRGB(235, 50, 50), function()
			Action:FireServer("createChannel", tb.Text)
		end)
		return
	end
	local card = Card(96, Color3.fromRGB(60, 25, 30))
	new("TextLabel", {
		Size = UDim2.new(1, -16, 1, -8), Position = UDim2.fromOffset(8, 4), BackgroundTransparency = 1, RichText = true, TextWrapped = true,
		Text = "<b>" .. state.channel .. "</b>\n🔴 " .. fmt(state.subs) .. " subscribers\n👁 " .. fmt(state.totalViews) .. " views • 🎬 " .. fmt(state.videos) .. " videos",
		Font = FONT, TextSize = 17, TextColor3 = WHITE, TextXAlignment = Enum.TextXAlignment.Left, Parent = card,
	})
	if lastVideo then
		T("Last video: <b>" .. lastVideo.topic .. "</b> → " .. fmt(lastVideo.views) .. " views, +" .. fmt(lastVideo.subs) .. " subs, +$" .. fmt(lastVideo.cash) .. (lastVideo.reason and (" (" .. lastVideo.reason .. ")") or ""), 14, Color3.fromRGB(255, 200, 200))
	end
	T("🎬 Record a video about:", 16, WHITE, true)
	local bar = Card(16, Color3.fromRGB(50, 50, 60))
	local fill = new("Frame", { Size = UDim2.fromScale(0, 1), BackgroundColor3 = Color3.fromRGB(235, 50, 50), Parent = bar }, { corner(8) })
	for _, topic in ipairs(catalog.topics) do
		B(topic, Color3.fromRGB(150, 35, 40), function()
			if busy then
				return
			end
			busy = true
			local tw = TweenService:Create(fill, TweenInfo.new(3.5, Enum.EasingStyle.Linear), { Size = UDim2.fromScale(1, 1) })
			tw:Play()
			notify("🎬 Recording \"" .. topic .. "\"...")
			tw.Completed:Wait()
			Action:FireServer("recordVideo", topic)
			task.wait(0.6)
			busy = false
			if currentApp == "tube" and phone.Visible then
				render()
			end
		end, 40)
	end
	T("💡 Tips: Travel videos do better abroad, Space videos on the Moon, Football videos at the Barcelona stadium, Car reviews if you own a supercar!", 13, Color3.fromRGB(180, 180, 200))
end

local feedFrame
local function renderFeed()
	if not (feedFrame and feedFrame.Parent) then
		return
	end
	for _, c in ipairs(feedFrame:GetChildren()) do
		if c:IsA("Frame") then
			c:Destroy()
		end
	end
	for i, p in ipairs(feed) do
		local f = new("Frame", { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundColor3 = Color3.fromRGB(40, 45, 65), LayoutOrder = i, Parent = feedFrame }, {
			corner(10), new("UIPadding", { PaddingTop = UDim.new(0, 6), PaddingBottom = UDim.new(0, 36), PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8) }),
		})
		new("TextLabel", {
			Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, RichText = true, TextWrapped = true,
			Text = "<b>@" .. p.author .. "</b>  <font size=\"12\" color=\"#9aa\">📍 " .. (p.place or "") .. "</font>\n" .. p.text,
			Font = BODY, TextSize = 15, TextColor3 = WHITE, TextXAlignment = Enum.TextXAlignment.Left, Parent = f,
		})
		local like = new("TextButton", { AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 0, 1, 30), Size = UDim2.fromOffset(90, 26), BackgroundColor3 = Color3.fromRGB(200, 60, 100), Text = "❤ " .. fmt(p.likes), Font = FONT, TextSize = 15, TextColor3 = WHITE, Parent = f }, { corner(13) })
		like.Activated:Connect(function()
			Action:FireServer("likePost", p.id)
		end)
	end
end

renderers.chirp = function()
	T("🐦 <b>Chirp</b> — post to everyone in the server! More followers = more likes.", 15)
	local tb = add(new("TextBox", {
		Size = UDim2.new(1, 0, 0, 64), BackgroundColor3 = Color3.fromRGB(50, 52, 70), PlaceholderText = "What's happening? (140 chars)", Text = "",
		ClearTextOnFocus = false, TextWrapped = true, MultiLine = false, TextColor3 = WHITE, Font = BODY, TextSize = 16,
		TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top,
	}, { corner(10), new("UIPadding", { PaddingLeft = UDim.new(0, 6), PaddingTop = UDim.new(0, 6) }) }))
	B("📤 Post", Color3.fromRGB(30, 160, 240), function()
		if #tb.Text > 0 then
			Action:FireServer("post", tb.Text:sub(1, 140))
			tb.Text = ""
		end
	end)
	feedFrame = add(new("Frame", { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1 }, {
		new("UIListLayout", { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }),
	}))
	renderFeed()
end

-- stop the character from walking/jumping while a mini-game is open
local frozen = nil
-- taxi ride cutscene: screen fades to a night road, the taxi drives, then you arrive
local function taxiRide(info)
	local fr = Instance.new("Frame")
	fr.Size = UDim2.fromScale(1, 1)
	fr.BackgroundColor3 = Color3.fromRGB(18, 20, 28)
	fr.BackgroundTransparency = 1
	fr.ZIndex = 60
	fr.Parent = gui
	local road = Instance.new("Frame")
	road.AnchorPoint = Vector2.new(0, 0.5)
	road.Position = UDim2.fromScale(0, 0.62)
	road.Size = UDim2.new(1, 0, 0, 90)
	road.BackgroundColor3 = Color3.fromRGB(45, 47, 52)
	road.BorderSizePixel = 0
	road.BackgroundTransparency = 1
	road.ZIndex = 61
	road.Parent = fr
	local dashes = {}
	for i = 0, 9 do
		local d = Instance.new("Frame")
		d.Size = UDim2.new(0.06, 0, 0, 6)
		d.Position = UDim2.new(i * 0.12, 0, 0.5, -3)
		d.BackgroundColor3 = Color3.fromRGB(240, 240, 240)
		d.BorderSizePixel = 0
		d.BackgroundTransparency = 1
		d.ZIndex = 62
		d.Parent = road
		table.insert(dashes, d)
	end
	local car = Instance.new("TextLabel")
	car.AnchorPoint = Vector2.new(0.5, 1)
	car.Position = UDim2.fromScale(0.5, 0.6)
	car.Size = UDim2.fromOffset(160, 120)
	car.BackgroundTransparency = 1
	car.Text = info and info.moon and "🛻" or (info and info.plane and "🛩️" or "🚕")
	car.TextSize = 110
	car.TextTransparency = 1
	car.ZIndex = 63
	car.Parent = fr
	local txt = Instance.new("TextLabel")
	txt.AnchorPoint = Vector2.new(0.5, 0)
	txt.Position = UDim2.fromScale(0.5, 0.25)
	txt.Size = UDim2.new(0.8, 0, 0, 44)
	txt.BackgroundTransparency = 1
	txt.Font = FONT
	txt.TextSize = 34
	txt.TextColor3 = Color3.fromRGB(255, 215, 60)
	txt.TextTransparency = 1
	txt.Text = (info and info.moon and "🛻 Moon rover to " or (info and info.plane and "🛩️ Flying to " or "🚕 Taxi to ")) .. tostring(info and info.name or "...")
	txt.ZIndex = 63
	txt.Parent = fr
	local ti = TweenInfo.new(0.5)
	TweenService:Create(fr, ti, { BackgroundTransparency = 0.05 }):Play()
	TweenService:Create(road, ti, { BackgroundTransparency = 0 }):Play()
	TweenService:Create(car, ti, { TextTransparency = 0 }):Play()
	TweenService:Create(txt, ti, { TextTransparency = 0 }):Play()
	for _, d in ipairs(dashes) do
		TweenService:Create(d, ti, { BackgroundTransparency = 0 }):Play()
	end
	local t0 = os.clock()
	local conn
	conn = RunService.RenderStepped:Connect(function()
		local t = os.clock() - t0
		for i, d in ipairs(dashes) do
			local x = ((i - 1) * 0.12 - t * 0.9) % 1.2 - 0.1
			d.Position = UDim2.new(x, 0, 0.5, -3)
		end
		car.Position = UDim2.new(0.5, 0, 0.6, math.sin(t * 18) * 2)
	end)
	task.delay(3.5, function()
		local to = TweenInfo.new(0.6)
		TweenService:Create(fr, to, { BackgroundTransparency = 1 }):Play()
		TweenService:Create(road, to, { BackgroundTransparency = 1 }):Play()
		TweenService:Create(car, to, { TextTransparency = 1 }):Play()
		TweenService:Create(txt, to, { TextTransparency = 1 }):Play()
		for _, d in ipairs(dashes) do
			TweenService:Create(d, to, { BackgroundTransparency = 1 }):Play()
		end
		task.wait(0.7)
		conn:Disconnect()
		fr:Destroy()
	end)
end

local function freeze(on)
	if on then
		if frozen then
			return
		end
		local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		if hum then
			frozen = { hum, hum.WalkSpeed, hum.JumpPower, hum.JumpHeight }
			hum.WalkSpeed, hum.JumpPower, hum.JumpHeight = 0, 0, 0
		end
	else
		if frozen and frozen[1].Parent then
			frozen[1].WalkSpeed, frozen[1].JumpPower, frozen[1].JumpHeight = frozen[2], frozen[3], frozen[4]
		end
		frozen = nil
	end
end

local function startFootball()
	closePhone()
	freeze(true)
	Action:FireServer("footballStart")
	Football.play(gui, function(my, ai)
		freeze(false)
		if my then
			Action:FireServer("footballResult", my, ai)
		end
	end)
end

-- a centered mini-game window
local function gameWindow(title, color, w, h)
	local f = new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.55), Size = UDim2.fromOffset(w, h),
		BackgroundColor3 = Color3.fromRGB(22, 24, 38), Parent = gui,
	}, { corner(18), stroke(color, 3) })
	autoScale(f, w + 20, h + 20)
	new("TextLabel", { Position = UDim2.fromOffset(0, 8), Size = UDim2.new(1, 0, 0, 34), BackgroundTransparency = 1, Text = title, Font = FONT, TextSize = 26, TextColor3 = color, Parent = f })
	return f
end
local function holdButton(btn)
	local held = false
	btn.InputBegan:Connect(function(i)
		if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
			held = true
		end
	end)
	btn.InputEnded:Connect(function(i)
		if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
			held = false
		end
	end)
	return function()
		return held
	end
end

------------------------------------------------------------------
-- PILOT JOB: keep the plane inside the green flight path
------------------------------------------------------------------
local function pilotJob(info)
	closePhone()
	freeze(true)
	local f = gameWindow("👨‍✈️ PILOT JOB → " .. info.name .. " " .. info.emoji, Color3.fromRGB(255, 210, 90), 520, 420)
	new("TextLabel", { Position = UDim2.fromOffset(20, 44), Size = UDim2.new(1, -40, 0, 40), BackgroundTransparency = 1, TextWrapped = true, Text = "Keep the plane in the GREEN flight path! Hold W / ↑ / CLIMB to go up, let go to go down.", Font = BODY, TextSize = 15, TextColor3 = WHITE, Parent = f })
	local sky = new("Frame", { Position = UDim2.fromOffset(20, 90), Size = UDim2.new(1, -40, 0, 240), BackgroundColor3 = Color3.fromRGB(90, 170, 255), ClipsDescendants = true, Parent = f }, { corner(12), new("UIGradient", { Rotation = 90, Color = ColorSequence.new(Color3.fromRGB(60, 120, 230), Color3.fromRGB(190, 225, 255)) }) })
	local band = new("Frame", { Size = UDim2.new(1, 0, 0.3, 0), BackgroundColor3 = Color3.fromRGB(60, 220, 100), BackgroundTransparency = 0.55, BorderSizePixel = 0, Parent = sky })
	local plane = new("TextLabel", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.25, 0, 0.5, 0), Size = UDim2.fromOffset(60, 60), BackgroundTransparency = 1, Text = "✈️", TextSize = 50, Parent = sky })
	local status = new("TextLabel", { Position = UDim2.fromOffset(20, 336), Size = UDim2.new(1, -200, 0, 30), BackgroundTransparency = 1, Text = "", Font = FONT, TextSize = 18, TextColor3 = WHITE, TextXAlignment = Enum.TextXAlignment.Left, Parent = f })
	local climbBtn = new("TextButton", { Position = UDim2.new(1, -170, 0, 336), Size = UDim2.fromOffset(150, 70), BackgroundColor3 = Color3.fromRGB(40, 110, 230), Text = "▲ CLIMB", Font = FONT, TextSize = 22, TextColor3 = WHITE, Parent = f }, { corner(14) })
	local quit = new("TextButton", { Position = UDim2.fromOffset(20, 372), Size = UDim2.fromOffset(110, 34), BackgroundColor3 = Color3.fromRGB(110, 50, 60), Text = "Quit job", Font = FONT, TextSize = 16, TextColor3 = WHITE, Parent = f }, { corner(10) })
	local climbHeld = holdButton(climbBtn)
	local DURATION = 20
	local t, inTime, y, vy = 0, 0, 0.5, 0
	local phase = math.random() * 6
	local conn
	local function stop()
		if conn then
			conn:Disconnect()
		end
		f:Destroy()
		freeze(false)
	end
	quit.Activated:Connect(function()
		Action:FireServer("pilotCancel")
		stop()
	end)
	conn = RunService.RenderStepped:Connect(function(dt)
		dt = math.min(dt, 1 / 20)
		t += dt
		local center = 0.5 + 0.28 * math.sin(t * 0.55 + phase) + 0.08 * math.sin(t * 1.7)
		band.Position = UDim2.fromScale(0, center - 0.15)
		local climbing = UIS:IsKeyDown(Enum.KeyCode.W) or UIS:IsKeyDown(Enum.KeyCode.Up) or climbHeld() or padDown(Enum.KeyCode.ButtonA, Enum.KeyCode.ButtonR2)
		vy += (climbing and -1.5 or 1.0) * dt + (math.random() - 0.5) * dt * 1.5
		vy = math.clamp(vy * (1 - 0.6 * dt), -0.5, 0.5)
		y += vy * dt
		if y < 0.04 or y > 0.96 then
			y = math.clamp(y, 0.04, 0.96)
			vy = 0
		end
		plane.Position = UDim2.new(0.25, 0, y, 0)
		plane.Rotation = vy * 60
		local ok = math.abs(y - center) < 0.15
		if ok then
			inTime += dt
		end
		band.BackgroundColor3 = ok and Color3.fromRGB(60, 220, 100) or Color3.fromRGB(240, 80, 80)
		status.Text = string.format("⏱ %d   Smooth flying: %d%%", math.max(0, math.ceil(DURATION - t)), math.floor(inTime / math.max(t, 0.01) * 100))
		if t >= DURATION then
			Action:FireServer("pilotResult", inTime / DURATION)
			stop()
		end
	end)
end

------------------------------------------------------------------
-- FOOTBALLER JOB: perfect-touch timing training
------------------------------------------------------------------
local function trainJob()
	closePhone()
	freeze(true)
	local f = gameWindow("⚽ TRAINING with Coach Marco", Color3.fromRGB(120, 255, 140), 500, 340)
	new("TextLabel", { Position = UDim2.fromOffset(20, 44), Size = UDim2.new(1, -40, 0, 40), BackgroundTransparency = 1, TextWrapped = true, Text = "Press SPACE or KICK when the ball is in the GREEN zone! 10 touches.", Font = BODY, TextSize = 15, TextColor3 = WHITE, Parent = f })
	local bar = new("Frame", { Position = UDim2.fromOffset(30, 110), Size = UDim2.new(1, -60, 0, 50), BackgroundColor3 = Color3.fromRGB(50, 55, 70), Parent = f }, { corner(12) })
	local zone = new("Frame", { Size = UDim2.fromScale(0.3, 1), BackgroundColor3 = Color3.fromRGB(60, 210, 100), Parent = bar }, { corner(12) })
	local ballL = new("TextLabel", { AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(46, 46), BackgroundTransparency = 1, Text = "⚽", TextSize = 38, Position = UDim2.fromScale(0, 0.5), ZIndex = 3, Parent = bar })
	local status = new("TextLabel", { Position = UDim2.fromOffset(20, 172), Size = UDim2.new(1, -40, 0, 30), BackgroundTransparency = 1, Text = "Touch 1/10 • Perfect: 0", Font = FONT, TextSize = 20, TextColor3 = WHITE, Parent = f })
	local kickBtn = new("TextButton", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 210), Size = UDim2.fromOffset(180, 70), BackgroundColor3 = Color3.fromRGB(40, 160, 80), Text = "⚽ KICK", Font = FONT, TextSize = 26, TextColor3 = WHITE, Parent = f }, { corner(16) })
	local quit = new("TextButton", { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -10), Size = UDim2.fromOffset(110, 30), BackgroundColor3 = Color3.fromRGB(110, 50, 60), Text = "Quit job", Font = FONT, TextSize = 15, TextColor3 = WHITE, Parent = f }, { corner(10) })
	local round, hits, pos, dir, speed = 1, 0, 0, 1, 0.7
	local zoneW, zoneX = 0.3, 0.35
	local cooldown = false
	local conns = {}
	local finished = false
	local function stop()
		finished = true
		for _, c in ipairs(conns) do
			c:Disconnect()
		end
		f:Destroy()
		freeze(false)
	end
	local function newZone()
		zoneW = math.max(0.1, 0.3 - round * 0.02)
		zoneX = math.random() * (1 - zoneW)
		zone.Position = UDim2.fromScale(zoneX, 0)
		zone.Size = UDim2.fromScale(zoneW, 1)
		speed = 0.7 + round * 0.09
	end
	newZone()
	local function kick()
		if cooldown or finished then
			return
		end
		cooldown = true
		local good = pos >= zoneX and pos <= zoneX + zoneW
		if good then
			hits += 1
		end
		status.Text = (good and "✅ Perfect touch!" or "❌ Miss!") .. "   (" .. hits .. "/" .. round .. ")"
		status.TextColor3 = good and Color3.fromRGB(120, 255, 140) or Color3.fromRGB(255, 120, 120)
		round += 1
		if round > 10 then
			task.wait(0.6)
			Action:FireServer("trainResult", hits)
			stop()
			return
		end
		newZone()
		task.wait(0.3)
		cooldown = false
	end
	table.insert(conns, kickBtn.Activated:Connect(kick))
	table.insert(conns, UIS.InputBegan:Connect(function(i)
		if i.KeyCode == Enum.KeyCode.Space or i.KeyCode == Enum.KeyCode.ButtonA or i.KeyCode == Enum.KeyCode.ButtonR2 then
			kick()
		end
	end))
	table.insert(conns, quit.Activated:Connect(function()
		Action:FireServer("trainCancel")
		stop()
	end))
	table.insert(conns, RunService.RenderStepped:Connect(function(dt)
		pos += dir * speed * dt
		if pos > 1 then
			pos, dir = 1, -1
		elseif pos < 0 then
			pos, dir = 0, 1
		end
		ballL.Position = UDim2.fromScale(pos, 0.5)
		ballL.Rotation += dir * dt * 400
	end))
end

------------------------------------------------------------------
-- PENALTY SHOOTOUT UI (the shots happen in the real stadium)
------------------------------------------------------------------
local penFrame, penInfo, penButtons, penReady
local function setPenButtons(on)
	penReady = on
	for _, b in ipairs(penButtons or {}) do
		b.BackgroundTransparency = on and 0.25 or 0.75
	end
end
local function penaltyStart(info)
	closePhone()
	freeze(true)
	if penFrame then
		penFrame:Destroy()
	end
	penFrame = new("Frame", {
		AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -16), Size = UDim2.fromOffset(420, 250),
		BackgroundColor3 = Color3.fromRGB(20, 30, 50), BackgroundTransparency = 0.1, Parent = gui,
	}, { corner(16), stroke(Color3.fromRGB(255, 220, 80), 3) })
	autoScale(penFrame, 440, 600)
	new("TextLabel", { Position = UDim2.fromOffset(0, 6), Size = UDim2.new(1, 0, 0, 28), BackgroundTransparency = 1, Text = "🥅 PENALTIES vs ⭐ " .. info.star, Font = FONT, TextSize = 22, TextColor3 = Color3.fromRGB(255, 220, 80), Parent = penFrame })
	penInfo = new("TextLabel", { Position = UDim2.fromOffset(0, 34), Size = UDim2.new(1, 0, 0, 24), BackgroundTransparency = 1, Text = "Shot 1/5 • Goals 0 — pick where to shoot! (score 3 to win)", Font = BODY, TextSize = 15, TextColor3 = WHITE, Parent = penFrame })
	local goal = new("Frame", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 64), Size = UDim2.fromOffset(360, 130), BackgroundColor3 = Color3.fromRGB(240, 240, 240), BackgroundTransparency = 0.85, Parent = penFrame }, {
		stroke(Color3.new(1, 1, 1), 4),
		new("UIGridLayout", { CellSize = UDim2.new(1 / 3, -6, 0.5, -6), CellPadding = UDim2.fromOffset(6, 6), SortOrder = Enum.SortOrder.LayoutOrder }),
		new("UIPadding", { PaddingTop = UDim.new(0, 4), PaddingLeft = UDim.new(0, 4) }),
	})
	local labels = { "↖ Top left", "⬆ Top", "↗ Top right", "↙ Low left", "⬇ Low", "↘ Low right" }
	penButtons = {}
	for i, txt in ipairs(labels) do
		local b = new("TextButton", { LayoutOrder = i, BackgroundColor3 = Color3.fromRGB(50, 180, 90), BackgroundTransparency = 0.25, Text = txt, Font = FONT, TextSize = 16, TextColor3 = WHITE, Parent = goal }, { corner(8) })
		b.Activated:Connect(function()
			if penReady then
				setPenButtons(false)
				Action:FireServer("penaltyShot", i)
			end
		end)
		table.insert(penButtons, b)
	end
	local quit = new("TextButton", { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -8), Size = UDim2.fromOffset(120, 32), BackgroundColor3 = Color3.fromRGB(110, 50, 60), Text = "Give up", Font = FONT, TextSize = 15, TextColor3 = WHITE, Parent = penFrame }, { corner(10) })
	quit.Activated:Connect(function()
		Action:FireServer("penaltyQuit")
	end)
	setPenButtons(true)
end

renderers.gs = function()
	if state.gs then
		T("🎮 <b>GameStation 5</b>\n⚽ <b>FOOTBALL 27</b> — 60 second match vs the CPU.\nWin: $250+ • Draw: $75 • Loss: $20", 16)
		B("⚽ PLAY FOOTBALL 27", Color3.fromRGB(40, 60, 200), startFootball, 56)
		T("Controls: W A S D / arrows to run, SPACE to shoot. On mobile: tap where to run + SHOOT button.\n🏆 Wins: " .. (state.footballWins or 0), 14, Color3.fromRGB(190, 190, 210))
	else
		T("You don't own a GameStation 5 yet.\n\n🛒 Buy one at <b>TECH WORLD</b> in Sunny City for <b>$" .. (catalog and catalog.prices.gs or 500) .. "</b>.", 16)
	end
end

local selStyle, selColor = nil, "Brown"
renderers.hair = function()
	if not hairUnlocked then
		T("💈 Visit <b>FRESH CUTS BARBER</b> in Sunny City and sit in the red chair to change your hairstyle!\n\n✂ You can also <b>work</b> there: cut customers' hair to earn money.", 16)
		return
	end
	selStyle = selStyle or catalog.hairstyles[1]
	T("Choose a style ($" .. catalog.prices.haircut .. "):", 16, WHITE, true)
	local g = add(new("Frame", { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1 }, {
		new("UIGridLayout", { CellSize = UDim2.fromOffset(134, 38), CellPadding = UDim2.fromOffset(8, 8), SortOrder = Enum.SortOrder.LayoutOrder }),
	}))
	for i, st in ipairs(catalog.hairstyles) do
		local b = new("TextButton", { LayoutOrder = i, BackgroundColor3 = (st == selStyle) and Color3.fromRGB(220, 80, 120) or Color3.fromRGB(55, 55, 75), Text = st, Font = FONT, TextSize = 16, TextColor3 = WHITE, Parent = g }, { corner(8) })
		b.Activated:Connect(function()
			selStyle = st
			render()
		end)
	end
	T("Hair colour:", 16, WHITE, true)
	local cg = add(new("Frame", { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1 }, {
		new("UIGridLayout", { CellSize = UDim2.fromOffset(62, 40), CellPadding = UDim2.fromOffset(6, 6), SortOrder = Enum.SortOrder.Name }),
	}))
	for name, col in pairs(catalog.hairColors) do
		local b = new("TextButton", { Name = name, BackgroundColor3 = col, Text = (name == selColor) and "✔" or "", Font = FONT, TextSize = 20, TextColor3 = (col.R + col.G + col.B > 1.8) and Color3.new(0, 0, 0) or WHITE, Parent = cg }, { corner(8), stroke(name == selColor and WHITE or Color3.fromRGB(60, 60, 70), 2) })
		b.Activated:Connect(function()
			selColor = name
			render()
		end)
	end
	B("💈 Get " .. selStyle .. " (" .. selColor .. ") — $" .. catalog.prices.haircut, Color3.fromRGB(220, 80, 120), function()
		Action:FireServer("buyHaircut", selStyle, selColor)
	end, 50)
	B("↩ Back to my original hair (free)", Color3.fromRGB(80, 80, 95), function()
		Action:FireServer("buyHaircut", "Default", selColor)
	end)
end

renderers.me = function()
	local owned = {}
	if catalog then
		for _, c in ipairs(catalog.cars) do
			if table.find(state.cars, c.id) then
				table.insert(owned, "🏎️ " .. c.name)
			end
		end
	end
	if state.jet then table.insert(owned, "🛩️ Private Jet") end
	if state.ship then table.insert(owned, "🛸 Spaceship") end
	if state.house then table.insert(owned, "🏠 House") end
	if state.gs then table.insert(owned, "🎮 GameStation 5") end
	T("<b>" .. player.DisplayName .. "</b>\n" .. (state.title or "") .. "  ·  Level " .. (state.level or 1), 22, WHITE, true)
	T("⭐ XP: " .. fmt(state.xpInto or 0) .. " / " .. fmt(state.xpNeed or 100) .. " to next level\n🔥 Daily streak: " .. (state.streak or 0) .. " days\n🏁 Best street race: " .. ((state.bestRace or 0) > 0 and string.format("%.2fs", state.bestRace) or "not raced yet") .. "  (" .. (state.races or 0) .. " races)", 16, Color3.fromRGB(150, 220, 255))
	if state.dailyReady then
		B("🎁 Claim your daily reward!", Color3.fromRGB(60, 170, 90), function()
			closePhone()
			Prog.openDaily()
		end, 46)
	end
	T("💵 Cash: $" .. fmt(state.cash) .. "\n👥 Chirp followers: " .. fmt(state.followers) .. "\n🔴 TubeStar subs: " .. fmt(state.subs) .. "\n💈 Hair: " .. (state.hair or "Default") .. "\n✂ Haircuts given: " .. (state.haircutsDone or 0) .. "\n⚽ Football 27 wins: " .. (state.footballWins or 0), 16)
	T("<b>My stuff</b>\n" .. (#owned > 0 and table.concat(owned, "\n") or "Nothing yet — go earn some money!"), 16)
	local auto = {}
	for _, a in ipairs(state.autographs or {}) do
		table.insert(auto, "⭐ " .. a)
	end
	T("<b>Superstar autographs (" .. #auto .. "/3)</b>\n" .. (#auto > 0 and table.concat(auto, "\n") or "Meet the superstars at Barcelona Grand Stadium!"), 16, Color3.fromRGB(255, 225, 130))
end

renderers.pets = function()
	if not catalog then
		return
	end
	local any = false
	for _, p in ipairs(catalog.pets) do
		if table.find(state.pets or {}, p.id) then
			any = true
			local active = state.pet == p.id
			B((active and "✅ " .. p.name .. " (following you — tap to send home)") or ("🐾 Bring " .. p.name), active and Color3.fromRGB(60, 160, 90) or Color3.fromRGB(200, 120, 40), function()
				Action:FireServer("equipPet", active and "" or p.id)
			end, 50)
		end
	end
	if not any then
		T("You don't have a pet yet! 🐾\n\nVisit <b>PAWS PET SHOP</b> in Sunny City (west side of the main road). Puppies and kitties from $1,000 — or a flying <b>Baby Dragon</b> or <b>Rainbow Unicorn</b>!", 16)
	end
	T("💡 Pets make your Chirp posts get 50% more likes and unlock <b>Pet Vlog</b> videos on TubeStar!", 14, Color3.fromRGB(190, 190, 210))
end

renderers.closet = function()
	if not catalog then
		return
	end
	T(closetUnlocked and "🛍 You're at <b>DRIP FASHION</b> — buy and wear new looks!" or "👕 Your wardrobe. Buy new clothes & bling at <b>DRIP FASHION</b> in Sunny City.", 15)
	T("Outfits", 18, WHITE, true)
	for _, o in ipairs(catalog.outfits) do
		local owned = table.find(state.outfits or {}, o.id)
		local col = o.shirt and o.shirt:Lerp(Color3.new(0, 0, 0), 0.3) or Color3.fromRGB(80, 80, 95)
		if owned then
			local wearing = state.outfit == o.id
			B((wearing and "✅ Wearing: " or "👕 Wear ") .. o.name, col, function()
				Action:FireServer("wearOutfit", o.id)
			end)
		elseif o.passport then
			T("🔒 " .. o.name .. " — get " .. o.passport .. " city badges in your 🛂 Passport", 14, Color3.fromRGB(200, 190, 150))
		elseif closetUnlocked then
			B("🛒 Buy " .. o.name .. " — $" .. fmt(o.price), col, function()
				Action:FireServer("buyOutfit", o.id)
			end)
		end
	end
	T("Bling", 18, WHITE, true)
	for _, a in ipairs(catalog.accessories) do
		local owned = table.find(state.accs or {}, a.id)
		if owned then
			local on = table.find(state.accOn or {}, a.id)
			B((on and "✅ " .. a.name .. " (tap to take off)") or ("✨ Put on " .. a.name), on and Color3.fromRGB(170, 130, 30) or Color3.fromRGB(90, 80, 60), function()
				Action:FireServer("toggleAcc", a.id)
			end)
		elseif closetUnlocked then
			B("🛒 Buy " .. a.name .. " — $" .. fmt(a.price), Color3.fromRGB(120, 95, 30), function()
				Action:FireServer("buyAcc", a.id)
			end)
		end
	end
end

renderers.help = function()
	if catalog and catalog.isStudio then
		B("🧪 STUDIO TEST: +$1,000,000", Color3.fromRGB(30, 140, 80), function()
			Action:FireServer("devMoney")
		end)
	end
	T("<b>How to get rich 💰</b>\n• ✂ Barber job (Sunny City)\n• 👨‍✈️ Pilot job — desk at every airport\n• ⚽ Footballer job — Coach Marco at the Barcelona stadium\n• 🥅 Penalty shootout vs superstars (press F near a star)\n• ▶️ Record TubeStar videos\n• 🎮 Win Football 27 on your GameStation\n• 💵 Payday every minute", 15)
	T("<b>🛂 World Passport</b>\n• Walk up to famous places to collect stamps ($100 each)\n• Every stamp in a city = 🏅 badge + $2,000\n• 3 badges: World Explorer outfit · 6 badges: Globetrotter Jacket\n• 📅 3 new daily challenges every day — $500 each, $1,500 bonus for all 3", 15, Color3.fromRGB(255, 215, 90))
	T("<b>Where is everything? 🗺</b>\n• Spawn → Sunny City plaza\n• West side of main road: Barber, Tech World, Pet Shop, Drip Fashion\n• East side: Supercar Dealer, houses\n• South: Airport + Jet Sales\n• North-west: Space Center 🚀\n• Countries: Barcelona, New York, Tokyo, Paris, Dubai, Rio, London, Cairo, Agra + the Moon", 15)
	T("<b>Prices</b>\nFlight $100 • Moon trip $2,000\nGameStation 5 $500 • Haircut $25\nPets $1,000 – $50,000 • Clothes $300 – $25,000\nCars $2,000 – $75,000\nHouse $50,000 • Jet $100,000\nSpaceship $250,000", 15, Color3.fromRGB(190, 220, 255))
end

------------------------------------------------------------------
-- HUD refresh
------------------------------------------------------------------
local function zoneName(id)
	if catalog then
		for _, z in ipairs(catalog.zones) do
			if z.id == id then
				return z.emoji .. " " .. z.name
			end
		end
	end
	return id
end
local function refreshHud()
	cashL.Text = "💵 $" .. fmt(state.cash)
	folL.Text = "👥 " .. fmt(state.followers)
	subL.Text = "🔴 " .. fmt(state.subs)
	zoneL.Text = "📍 " .. zoneName(state.zone)
end

------------------------------------------------------------------
-- Travel cutscene
------------------------------------------------------------------
local function playTravel(info)
	closePhone()
	local space = info.mode == "rocket" or info.mode == "ship"
	local f = new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = space and Color3.fromRGB(5, 5, 20) or Color3.fromRGB(90, 170, 255), BackgroundTransparency = 1, ZIndex = 50, Parent = overlayGui })
	if not space then
		new("UIGradient", { Rotation = 90, Color = ColorSequence.new(Color3.fromRGB(70, 140, 255), Color3.fromRGB(200, 230, 255)), Parent = f })
		for i = 1, 6 do
			new("TextLabel", { BackgroundTransparency = 1, Text = "☁️", TextSize = 70 + i * 6, Position = UDim2.fromScale(math.random(), 0.15 + math.random() * 0.6), ZIndex = 51, TextTransparency = 0.2, Parent = f })
		end
	else
		for i = 1, 40 do
			new("Frame", { BackgroundColor3 = WHITE, Size = UDim2.fromOffset(3, 3), Position = UDim2.fromScale(math.random(), math.random()), ZIndex = 51, Parent = f })
		end
	end
	local icon = ({ plane = "✈️", jet = "🛩️", rocket = "🚀", ship = "🛸" })[info.mode] or "✈️"
	local mover = new("TextLabel", { AnchorPoint = Vector2.new(0.5, 0.5), BackgroundTransparency = 1, Text = icon, TextSize = 110, Position = UDim2.fromScale(-0.15, 0.55), ZIndex = 52, Parent = f })
	local title = new("TextLabel", {
		AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0.18), Size = UDim2.new(0.9, 0, 0, 60), BackgroundTransparency = 1,
		Text = (space and "🚀 Launching to " or (info.mode == "jet" and "🛩️ Private jet to " or "✈️ Flying to ")) .. info.name .. " " .. info.emoji,
		TextScaled = true, Font = FONT, TextColor3 = WHITE, TextStrokeTransparency = 0.3, ZIndex = 53, Parent = f,
	})
	TweenService:Create(f, TweenInfo.new(0.4), { BackgroundTransparency = 0 }):Play()
	if space and info.mode == "ship" then
		local planet = new("TextLabel", { AnchorPoint = Vector2.new(0.5, 0.5), BackgroundTransparency = 1, Text = info.emoji or "🌙", TextSize = 20, Position = UDim2.fromScale(0.5, 0.42), ZIndex = 51, Parent = f })
		TweenService:Create(planet, TweenInfo.new(3.3, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { TextSize = 260 }):Play()
		title.Text = "🛸 Spaceship to " .. info.name .. " " .. (info.emoji or "")
	end
	if space then
		mover.Position = UDim2.fromScale(0.5, 1.1)
		TweenService:Create(mover, TweenInfo.new(3.2, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Position = UDim2.fromScale(0.5, -0.2) }):Play()
	else
		TweenService:Create(mover, TweenInfo.new(3.2, Enum.EasingStyle.Sine), { Position = UDim2.fromScale(1.15, 0.45) }):Play()
	end
	task.delay(3.4, function()
		TweenService:Create(f, TweenInfo.new(0.6), { BackgroundTransparency = 1 }):Play()
		TweenService:Create(title, TweenInfo.new(0.6), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
		for _, c in ipairs(f:GetDescendants()) do
			if c:IsA("TextLabel") then
				TweenService:Create(c, TweenInfo.new(0.6), { TextTransparency = 1 }):Play()
			elseif c:IsA("Frame") then
				TweenService:Create(c, TweenInfo.new(0.6), { BackgroundTransparency = 1 }):Play()
			end
		end
		task.wait(0.7)
		f:Destroy()
	end)
end

-- camera flash for selfies
local function selfieFlash(starName)
	local f = new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = WHITE, BackgroundTransparency = 0, ZIndex = 60, Parent = overlayGui })
	new("TextLabel", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(500, 80), BackgroundTransparency = 1, Text = "📸 Selfie with " .. starName .. "!", TextScaled = true, Font = FONT, TextColor3 = Color3.fromRGB(30, 30, 40), ZIndex = 61, Parent = f })
	TweenService:Create(f, TweenInfo.new(1.2), { BackgroundTransparency = 1 }):Play()
	task.delay(1.2, function()
		f:Destroy()
	end)
end

------------------------------------------------------------------
-- Haircut job mini-game
------------------------------------------------------------------
local jobFrame
local function haircutJob(info)
	closePhone()
	if jobFrame then
		jobFrame:Destroy()
	end
	jobFrame = new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.55), Size = UDim2.fromOffset(440, 400),
		BackgroundColor3 = Color3.fromRGB(30, 25, 40), Parent = gui,
	}, { corner(18), stroke(Color3.fromRGB(220, 80, 120), 3) })
	autoScale(jobFrame, 460, 420)
	local frame = jobFrame
	new("TextLabel", { Position = UDim2.fromOffset(0, 10), Size = UDim2.new(1, 0, 0, 34), BackgroundTransparency = 1, Text = "✂ HAIRCUT JOB", Font = FONT, TextSize = 28, TextColor3 = Color3.fromRGB(255, 150, 190), Parent = frame })
	local info1 = new("TextLabel", { Position = UDim2.fromOffset(20, 48), Size = UDim2.new(1, -40, 0, 50), BackgroundTransparency = 1, RichText = true, TextWrapped = true,
		Text = info.customer .. " wants: <b><font color=\"#FFD84D\">" .. info.wanted .. "</font></b>\nStep 1: pick the right style!", Font = FONT, TextSize = 19, TextColor3 = WHITE, Parent = frame })
	local area = new("Frame", { Position = UDim2.fromOffset(20, 108), Size = UDim2.new(1, -40, 0, 230), BackgroundTransparency = 1, Parent = frame })
	local function finish(style)
		Action:FireServer("finishHaircutJob", style)
		frame:Destroy()
	end
	local grid = new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Parent = area }, {
		new("UIGridLayout", { CellSize = UDim2.fromOffset(190, 46), CellPadding = UDim2.fromOffset(10, 10) }),
	})
	for _, st in ipairs(catalog.hairstyles) do
		local b = new("TextButton", { BackgroundColor3 = Color3.fromRGB(70, 55, 95), Text = st, Font = FONT, TextSize = 18, TextColor3 = WHITE, Parent = grid }, { corner(10) })
		b.Activated:Connect(function()
			grid:Destroy()
			info1.Text = "You chose <b>" .. st .. "</b>.\nStep 2: SNIP SNIP! Click the scissors fast!"
			local snips, need = 0, 12
			local bar = new("Frame", { Position = UDim2.fromOffset(0, 160), Size = UDim2.new(1, 0, 0, 20), BackgroundColor3 = Color3.fromRGB(60, 60, 70), Parent = area }, { corner(10) })
			local fill = new("Frame", { Size = UDim2.fromScale(0, 1), BackgroundColor3 = Color3.fromRGB(255, 120, 170), Parent = bar }, { corner(10) })
			local snip = new("TextButton", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 10), Size = UDim2.fromOffset(150, 130), BackgroundColor3 = Color3.fromRGB(220, 80, 120), Text = "✂️", TextSize = 80, Font = FONT, TextColor3 = WHITE, Parent = area }, { corner(30) })
			local cd = false
			snip.Activated:Connect(function()
				if cd then
					return
				end
				cd = true
				snips += 1
				fill.Size = UDim2.fromScale(snips / need, 1)
				snip.Rotation = (snips % 2 == 0) and 15 or -15
				if snips >= need then
					finish(st)
					return
				end
				task.wait(0.22)
				cd = false
			end)
		end)
	end
	local cancel = new("TextButton", { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -12), Size = UDim2.fromOffset(140, 36), BackgroundColor3 = Color3.fromRGB(80, 80, 95), Text = "Quit job", Font = FONT, TextSize = 16, TextColor3 = WHITE, Parent = frame }, { corner(10) })
	cancel.Activated:Connect(function()
		Action:FireServer("cancelHaircutJob")
		frame:Destroy()
	end)
end

------------------------------------------------------------------
-- Driving / flying (client controls the vehicle it sits in)
------------------------------------------------------------------
local driveUI = new("Frame", { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -20), Size = UDim2.fromOffset(330, 60), BackgroundTransparency = 1, Visible = false, Parent = gui })
local speedL = new("TextLabel", { Size = UDim2.fromOffset(150, 60), BackgroundColor3 = Color3.fromRGB(20, 20, 30), BackgroundTransparency = 0.2, Text = "0 km/h", Font = FONT, TextSize = 24, TextColor3 = WHITE, Parent = driveUI }, { corner(14) })
local upBtn = new("TextButton", { Position = UDim2.fromOffset(160, 0), Size = UDim2.fromOffset(80, 60), BackgroundColor3 = Color3.fromRGB(60, 140, 255), Text = "▲ E", Font = FONT, TextSize = 22, TextColor3 = WHITE, Parent = driveUI }, { corner(14) })
local downBtn = new("TextButton", { Position = UDim2.fromOffset(250, 0), Size = UDim2.fromOffset(80, 60), BackgroundColor3 = Color3.fromRGB(60, 140, 255), Text = "▼ Q", Font = FONT, TextSize = 22, TextColor3 = WHITE, Parent = driveUI }, { corner(14) })
local holdUp, holdDown = false, false
local function holdable(btn, set)
	btn.InputBegan:Connect(function(i)
		if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
			set(true)
		end
	end)
	btn.InputEnded:Connect(function(i)
		if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
			set(false)
		end
	end)
end
holdable(upBtn, function(v) holdUp = v end)
holdable(downBtn, function(v) holdDown = v end)

local speed = 0
-- ✈️ jets: roll down the runway, lift off by themselves at take-off speed, bank into turns, land when low and slow
local jet = nil -- { model, air, rest, climb }
local jetParams = RaycastParams.new()
jetParams.FilterType = Enum.RaycastFilterType.Exclude
jetParams.IgnoreWater = false
jetParams.RespectCanCollide = true
local jetHint = new("TextLabel", { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -88), Size = UDim2.fromOffset(560, 34), BackgroundColor3 = Color3.fromRGB(20, 20, 30), BackgroundTransparency = 0.25, Text = "", Font = FONT, TextSize = 18, TextColor3 = Color3.fromRGB(255, 230, 150), Visible = false, Parent = gui }, { corner(10) })
-- speedboats: stay on the water surface, bounce off land, piers and the big ships
local waterParams = RaycastParams.new()
waterParams.FilterType = Enum.RaycastFilterType.Include
waterParams.FilterDescendantsInstances = { workspace.Terrain }
waterParams.IgnoreWater = false
local hitParams = RaycastParams.new()
hitParams.FilterType = Enum.RaycastFilterType.Exclude
hitParams.IgnoreWater = true
hitParams.RespectCanCollide = true
local shipBoxes = {} -- [model] = offset of its bounding box from its pivot, and its size
local lastBoat = nil
local function waterAt(pos)
	local hit = workspace:Raycast(pos + Vector3.new(0, 25, 0), Vector3.new(0, -60, 0), waterParams)
	if hit and hit.Material == Enum.Material.Water then
		return hit.Position.Y
	end
	return nil
end
local function hitsShip(pos)
	local world = workspace:FindFirstChild("World")
	local zf = world and world:FindFirstChild(player:GetAttribute("Zone") or "")
	local ships = zf and zf:FindFirstChild("SeaShips")
	if not ships then
		return false
	end
	for _, m in ipairs(ships:GetChildren()) do
		if m:IsA("Model") then
			local piv = m:GetPivot()
			if (piv.Position - pos).Magnitude < 160 then
				local info = shipBoxes[m]
				if not info then
					local bb, size = m:GetBoundingBox()
					info = { piv:ToObjectSpace(bb), size }
					shipBoxes[m] = info
				end
				local rel = (piv * info[1]):PointToObjectSpace(pos)
				if math.abs(rel.X) < info[2].X / 2 + 3 and math.abs(rel.Z) < info[2].Z / 2 + 3 then
					return true
				end
			end
		end
	end
	return false
end
local function boatEffects(model, spd)
	local root = model.PrimaryPart
	local engine = root and root:FindFirstChild("Engine")
	if engine then
		if not engine.IsPlaying then
			engine:Play()
		end
		engine.PlaybackSpeed = 0.8 + math.abs(spd) / 60
		engine.Volume = 0.2 + math.abs(spd) / 160
	end
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("ParticleEmitter") then
			if d.Name == "Wake" then
				d.Rate = math.abs(spd) > 4 and math.abs(spd) * 1.2 or 0
			elseif d.Name == "Spray" then
				d.Rate = spd > 25 and (spd - 20) * 1.5 or 0
			end
		end
	end
end
local function stopBoatEffects(model)
	if not (model and model.Parent) then
		return
	end
	local root = model.PrimaryPart
	local engine = root and root:FindFirstChild("Engine")
	if engine then
		engine:Stop()
	end
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("ParticleEmitter") then
			d.Rate = 0
		end
	end
end
local shipCheckT = 0
local shipBlocked = false
-- 🚤 jump ramps out at sea (Dubai): drive onto one fast and the boat flies, then SPLASHES down
local CollectionService = game:GetService("CollectionService")
local boatAir = nil -- { model, vy, t }
local function onRamp(pos, flat, spd)
	if spd < 12 then
		return nil
	end
	for _, r in ipairs(CollectionService:GetTagged("BoatRamp")) do
		if r:IsA("BasePart") and (r.Position - pos).Magnitude < 30 then
			local rel = r.CFrame:PointToObjectSpace(pos)
			local up = -r.CFrame.LookVector -- the wedge rises toward its +Z
			if math.abs(rel.X) < r.Size.X / 2 + 1 and math.abs(rel.Z) < r.Size.Z / 2 + 2 and flat:Dot(Vector3.new(up.X, 0, up.Z).Unit) > 0.5 then
				return r
			end
		end
	end
	return nil
end
local function bigSplash(pos, size)
	local p = Instance.new("Part")
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.Transparency = true, false, false, false, 1
	p.Size = Vector3.new(1, 1, 1)
	p.CFrame = CFrame.new(pos)
	p.Parent = workspace
	local e = Instance.new("ParticleEmitter")
	e.Texture = "rbxasset://textures/particles/smoke_main.dds"
	e.Color = ColorSequence.new(Color3.fromRGB(235, 248, 255))
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.5 * size), NumberSequenceKeypoint.new(1, 4 * size) })
	e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(1, 1) })
	e.Lifetime = NumberRange.new(0.6, 1.2)
	e.Speed = NumberRange.new(14 * size, 30 * size)
	e.SpreadAngle = Vector2.new(60, 60)
	e.Acceleration = Vector3.new(0, -50, 0)
	e.EmissionDirection = Enum.NormalId.Top
	e.Rate = 0
	e.Parent = p
	e:Emit(math.floor(45 * size))
	local snd = Instance.new("Sound")
	snd.SoundId = "rbxasset://sounds/impact_water.mp3"
	snd.Volume = 0.8
	snd.Parent = p
	snd:Play()
	task.delay(3, function()
		p:Destroy()
	end)
end
RunService.Heartbeat:Connect(function(dt)
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local seat = hum and hum.SeatPart
	if not (seat and seat:IsA("VehicleSeat") and seat:GetAttribute("MaxSpeed")) then
		speed = 0
		driveUI.Visible = false
		jetHint.Visible = false
		jet = nil
		boatAir = nil
		if lastBoat then
			stopBoatEffects(lastBoat)
			lastBoat = nil
		end
		return
	end
	local root = seat.Parent and seat.Parent.PrimaryPart
	local lv = root and root:FindFirstChild("Drive")
	local av = root and root:FindFirstChild("Turn")
	if not (lv and av) then
		return
	end
	local flying = seat:GetAttribute("Flying")
	driveUI.Visible = true
	upBtn.Visible, downBtn.Visible = flying, flying
	local maxS = seat:GetAttribute("MaxSpeed")
	local throttle, steer = seat.ThrottleFloat, seat.SteerFloat
	local target = throttle >= 0 and throttle * maxS or throttle * maxS * 0.4
	if flying then
		-- a jet speeds up steadily: it needs a long run down the runway before it can fly
		local rate = target > speed and ((jet and jet.air) and 30 or 16) or 26
		speed += math.clamp(target - speed, -rate * dt, rate * dt)
	else
		speed += (target - speed) * math.min(1, dt * (throttle == 0 and 1.2 or 0.9))
	end
	local tilt = Vector3.zero
	local look = root.CFrame.LookVector
	local flat = Vector3.new(look.X, 0, look.Z)
	flat = flat.Magnitude > 0.01 and flat.Unit or Vector3.new(0, 0, -1)
	if seat:GetAttribute("Boat") then
		local model = seat.Parent
		lastBoat = model
		local pos = root.Position
		if boatAir and boatAir.model ~= model then
			boatAir = nil
		end
		if not boatAir then
			local ramp = onRamp(pos, flat, speed)
			if ramp then
				boatAir = { model = model, vy = math.clamp(speed * 0.6, 12, 45), t = 0 }
				speed = math.max(speed, 30)
				bigSplash(pos - Vector3.new(0, 1, 0), 0.6)
			end
		end
	end
	if seat:GetAttribute("Boat") and boatAir then
		-- ✈️ airborne: fly forward on a nice arc, then land with a big splash
		local model = seat.Parent
		local pos = root.Position
		boatAir.vy -= 55 * dt
		boatAir.t += dt
		local wy = waterAt(pos)
		local below = workspace:Raycast(pos, Vector3.new(0, -3, 0), hitParams)
		if boatAir.vy < 0 and ((wy and pos.Y <= wy + 0.6) or below or boatAir.t > 6) then
			if wy and pos.Y <= wy + 2 then
				bigSplash(Vector3.new(pos.X, wy, pos.Z), 1.2)
			end
			boatAir = nil
			speed *= 0.75
			lv.VectorVelocity = flat * speed
		else
			lv.VectorVelocity = flat * speed + Vector3.new(0, boatAir.vy, 0)
		end
		boatEffects(model, 0)
	elseif seat:GetAttribute("Boat") then
		local model = seat.Parent
		local pos = root.Position
		-- bow check: is there still water (and nothing solid) just ahead?
		local dirSign = speed >= 0 and 1 or -1
		local reach = 11 + math.abs(speed) * 0.2
		local ahead = pos + flat * dirSign * reach
		hitParams.FilterDescendantsInstances = { char, model }
		local blocked = math.abs(speed) > 0.5 and (waterAt(ahead) == nil
			or workspace:Raycast(pos + Vector3.new(0, 0.5, 0), flat * dirSign * reach, hitParams) ~= nil)
		shipCheckT -= dt
		if shipCheckT <= 0 then
			shipCheckT = 0.2
			shipBlocked = math.abs(speed) > 0.5 and hitsShip(ahead)
		end
		if blocked or shipBlocked then
			speed = -speed * 0.3 -- bump!
			shipBlocked = false
		end
		-- float on the surface with a gentle bob; lean back a little when going fast
		local wy = waterAt(pos)
		local vy = 0
		if wy then
			local bob = math.sin(os.clock() * 2.1) * 0.18 + math.clamp(math.abs(speed) / 60, 0, 1) * 0.35
			vy = math.clamp((wy + bob - (pos.Y - 0.2)) * 6, -25, 25)
		else
			vy = -6
		end
		lv.VectorVelocity = flat * speed + Vector3.new(0, vy, 0)
		boatEffects(model, speed)
	elseif flying then
		local vert = 0
		if UIS:IsKeyDown(Enum.KeyCode.E) or holdUp or padDown(Enum.KeyCode.ButtonR1) then
			vert = 1
		elseif UIS:IsKeyDown(Enum.KeyCode.Q) or holdDown or padDown(Enum.KeyCode.ButtonL1) then
			vert = -1
		end
		if seat:GetAttribute("Heli") then
			-- 🚁 helicopter: goes straight up and down, no runway needed
			jet = nil
			jetHint.Text = "🚁 E / R1 up · Q / L1 down · W / S forward & back · A / D turn"
			jetHint.Visible = true
			lv.VectorVelocity = flat * speed + Vector3.new(0, vert * 26, 0)
			local cf = root.CFrame
			local pitchT = -math.rad(10) * math.clamp(speed / maxS, -1, 1) -- nose dips when flying forward
			local bankT = steer * math.rad(12)
			local curPitch = math.asin(math.clamp(cf.LookVector.Y, -1, 1))
			local curBank = math.asin(math.clamp(-cf.RightVector.Y, -1, 1))
			tilt = cf.RightVector * (pitchT - curPitch) * 3 + cf.LookVector * (bankT - curBank) * 3
		else
		local model = seat.Parent
		jetParams.FilterDescendantsInstances = { char, model }
		local hit = workspace:Raycast(root.Position, Vector3.new(0, -800, 0), jetParams)
		local dist = hit and (root.Position.Y - hit.Position.Y) or 999
		if not jet or jet.model ~= model then
			jet = { model = model, climb = 0 }
			if dist < 25 then
				jet.rest, jet.air = dist, false -- parked on the ground
			else
				jet.rest, jet.air = 4, true -- already up in the air
				speed = math.max(speed, maxS * 0.6)
			end
		end
		local alt = dist - jet.rest
		local VR = maxS * 0.55 -- take-off speed
		local vy = 0
		if not jet.air then
			vy = math.clamp(-alt * 6, -30, 30) -- wheels on the ground
			upBtn.Visible, downBtn.Visible = false, false
			if speed >= VR and throttle > 0 then
				jet.air, jet.climb = true, 3
				jetHint.Text = "🛫 LIFT OFF! You're flying!"
			elseif speed < 5 then
				jetHint.Text = "Hold W (or R2) to race down the runway — it lifts off by itself at " .. math.floor(VR * 1.6) .. " km/h"
			else
				jetHint.Text = "Faster! " .. math.floor(math.abs(speed) * 1.6) .. " / " .. math.floor(VR * 1.6) .. " km/h to take off 🛫"
			end
		else
			if jet.climb > 0 then
				jet.climb -= dt
				vy = math.max(24, vert * 40) -- climbing away after take-off
			elseif speed < VR * 0.7 then
				vy = -16 -- too slow to fly: the jet sinks down
				jetHint.Text = "⚠️ Too slow — the jet is sinking! Press W to speed up"
			else
				vy = vert * 40
				jetHint.Text = "✈️ E / R1 climb · Q / L1 dive · A / D turn · slow down low over the ground to land"
			end
			if alt < 1.5 and vy <= 0 and jet.climb <= 0 then
				jet.air = false
				jetHint.Text = "🛬 Touchdown! Press S to brake"
			end
		end
		jetHint.Visible = true
		lv.VectorVelocity = flat * speed + Vector3.new(0, vy, 0)
		-- lean the plane: nose up when climbing, wings tilted into turns
		local pitchT = jet.air and math.rad(16) * math.clamp(vy / 40, -0.6, 0.8) or 0
		local bankT = jet.air and steer * math.rad(28) or 0
		local cf = root.CFrame
		local curPitch = math.asin(math.clamp(cf.LookVector.Y, -1, 1))
		local curBank = math.asin(math.clamp(-cf.RightVector.Y, -1, 1))
		tilt = cf.RightVector * (pitchT - curPitch) * 3 + cf.LookVector * (bankT - curBank) * 3
		end
	else
		lv.PlaneVelocity = Vector2.new(flat.X * speed, flat.Z * speed)
	end
	local turnFactor = seat:GetAttribute("Heli") and 1 or math.clamp(speed / 15, -1, 1) -- (a helicopter can turn on the spot)
	av.AngularVelocity = Vector3.new(0, -steer * (flying and 1.1 or 1.8) * turnFactor, 0) + tilt
	speedL.Text = math.floor(math.abs(speed) * 1.6) .. " km/h"
end)

------------------------------------------------------------------
-- Pets follow their owners (every client animates every pet)
------------------------------------------------------------------
task.spawn(function()
	local petsFolder = workspace:WaitForChild("Pets", 60)
	if not petsFolder then
		return
	end
	RunService.RenderStepped:Connect(function(dt)
		local t = os.clock()
		for _, pet in ipairs(petsFolder:GetChildren()) do
			local owner = Players:GetPlayerByUserId(pet:GetAttribute("Owner") or 0)
			local hrp = owner and owner.Character and owner.Character:FindFirstChild("HumanoidRootPart")
			local hum = owner and owner.Character and owner.Character:FindFirstChildOfClass("Humanoid")
			if hrp and hum and pet.PrimaryPart then
				local float = pet:GetAttribute("Float")
				local groundOffset = -(hum.HipHeight + hrp.Size.Y / 2)
				local bob = float and (2.5 + math.sin(t * 2.5) * 0.6) or (hum.MoveDirection.Magnitude > 0 and math.abs(math.sin(t * 10)) * 0.4 or 0)
				local pos = (hrp.CFrame * CFrame.new(3.5, groundOffset + bob, 3.5)).Position
				local target = CFrame.new(pos) * hrp.CFrame.Rotation
				local cur = pet:GetPivot()
				if (cur.Position - pos).Magnitude > 60 then
					pet:PivotTo(target)
				else
					pet:PivotTo(cur:Lerp(target, math.min(1, dt * 7)))
				end
			end
		end
	end)
end)

------------------------------------------------------------------
-- Zone effects (low gravity + night sky on the Moon)
------------------------------------------------------------------
local atmo = Lighting:FindFirstChildOfClass("Atmosphere")
-- every city has its own sky, light and air, so you can tell where you are at a glance
local RGB = Color3.fromRGB
local SKY = {
	home = { clock = 14.5, density = 0.32, haze = 1.4, color = RGB(200, 210, 225), decay = RGB(110, 125, 150), tint = RGB(255, 251, 246), sat = 0.08, cover = 0.5 },
	spain = { clock = 13.5, density = 0.24, haze = 0.9, color = RGB(205, 215, 232), decay = RGB(120, 145, 180), tint = RGB(255, 247, 232), sat = 0.2, cover = 0.25 },
	usa = { clock = 16, density = 0.3, haze = 1.0, color = RGB(200, 210, 228), decay = RGB(100, 115, 145), tint = RGB(244, 248, 255), sat = 0.05, cover = 0.5 },
	-- Tokyo: a clear spring late afternoon (warm sun, soft haze, crisp shadows; not washed out)
	japan = { clock = 16.4, density = 0.24, haze = 0.9, color = RGB(232, 214, 196), decay = RGB(170, 130, 120), tint = RGB(255, 244, 240), sat = 0.15, cover = 0.3, ambient = RGB(116, 112, 114), bright = 2.6 },
	france = { clock = 17.2, density = 0.3, haze = 1.6, color = RGB(240, 215, 190), decay = RGB(175, 130, 110), tint = RGB(255, 238, 215), sat = 0.1, cover = 0.4 },
	-- Dubai in summer: hot, golden afternoon sun, warm sandy haze, almost no clouds
	dubai = { clock = 15.9, density = 0.36, haze = 2.4, color = RGB(250, 214, 160), decay = RGB(228, 150, 80), tint = RGB(255, 233, 200), sat = 0.2, cover = 0.04, ambient = RGB(165, 132, 100), bright = 3.4 },
	brazil = { clock = 12.5, density = 0.2, haze = 0.5, color = RGB(190, 215, 240), decay = RGB(90, 130, 175), tint = RGB(248, 255, 252), sat = 0.3, cover = 0.4 },
	london = { clock = 12, density = 0.42, haze = 2.3, color = RGB(188, 193, 203), decay = RGB(115, 120, 132), tint = RGB(232, 238, 250), sat = -0.12, cover = 0.9 },
	-- clear blue sky over the desert, warm golden light on the stone
	egypt = { clock = 15.2, density = 0.26, haze = 1.0, color = RGB(222, 214, 200), decay = RGB(205, 165, 115), tint = RGB(255, 240, 214), sat = 0.22, cover = 0.3 },
	-- Delhi: a warm, golden late afternoon — soft haze, long shadows on red sandstone, white marble that doesn't glare
	delhi = { clock = 16.2, density = 0.26, haze = 1.0, color = RGB(236, 214, 186), decay = RGB(190, 140, 100), tint = RGB(255, 244, 228), sat = 0.18, cover = 0.2, ambient = RGB(120, 112, 104), bright = 2.6 },
	-- Agra: warm, bright late-morning sun so the Taj's white marble glows (clear air, rich colours)
	india = { clock = 10.2, density = 0.3, haze = 1.4, color = RGB(236, 220, 200), decay = RGB(200, 160, 120), tint = RGB(255, 244, 228), sat = 0.22, cover = 0.25 },
	-- Beijing: soft hazy morning light over the mountains; Sydney: bright clear harbour sky
	china = { clock = 10.5, density = 0.36, haze = 1.9, color = RGB(226, 220, 204), decay = RGB(170, 150, 118), tint = RGB(255, 246, 232), sat = 0.1, cover = 0.4 },
	-- Sydney: a bright, clear harbour afternoon — crisp shadows, blue water, white sails that don't glare
	australia = { clock = 15, density = 0.2, haze = 0.5, color = RGB(196, 214, 236), decay = RGB(110, 140, 180), tint = RGB(255, 250, 244), sat = 0.2, cover = 0.25, ambient = RGB(118, 116, 114), bright = 2.5 },
	-- Singapore: warm tropical evening — golden sky, the city lights and the Supertrees just coming on
	-- Kolkata: a warm, humid afternoon by the river — soft haze, golden light, never glaring
	kolkata = { clock = 16.6, density = 0.3, haze = 1.3, color = RGB(232, 216, 196), decay = RGB(180, 140, 110), tint = RGB(255, 242, 226), sat = 0.16, cover = 0.35, ambient = RGB(120, 114, 108), bright = 2.6 },
	korea = { clock = 15.8, density = 0.2, haze = 0.6, color = RGB(222, 216, 206), decay = RGB(160, 140, 120), tint = RGB(250, 246, 240), sat = 0.15, cover = 0.3, ambient = RGB(115, 112, 110), bright = 2.5 },
	italy = { clock = 17.0, density = 0.22, haze = 0.9, color = RGB(238, 210, 172), decay = RGB(186, 130, 92), tint = RGB(255, 240, 222), sat = 0.2, cover = 0.25, ambient = RGB(120, 110, 100), bright = 2.6 },
	mexico = { clock = 15.6, density = 0.24, haze = 1.1, color = RGB(225, 210, 190), decay = RGB(150, 120, 100), tint = RGB(255, 245, 232), sat = 0.2, cover = 0.35, ambient = RGB(118, 112, 108), bright = 2.7 },
	kenya = { clock = 16.9, density = 0.22, haze = 0.9, color = RGB(240, 206, 160), decay = RGB(180, 120, 80), tint = RGB(255, 240, 220), sat = 0.22, cover = 0.3, ambient = RGB(120, 112, 104), bright = 2.8 },
	thailand = { clock = 16.3, density = 0.26, haze = 1.1, color = RGB(236, 212, 178), decay = RGB(170, 125, 95), tint = RGB(255, 243, 226), sat = 0.2, cover = 0.4, ambient = RGB(122, 114, 108), bright = 2.7 },
	singapore = { clock = 18.05, density = 0.3, haze = 1.5, color = RGB(242, 200, 170), decay = RGB(150, 100, 120), tint = RGB(255, 242, 230), sat = 0.18, cover = 0.35, ambient = RGB(128, 118, 132), bright = 2.6 },
	-- the Night Zoo (inside Singapore): moonlit night in the rainforest, dark but never black
	nightzoo = { always = true, clock = 20.3, density = 0.38, haze = 1.1, color = RGB(70, 82, 110), decay = RGB(30, 40, 70), tint = RGB(225, 232, 255), sat = 0.05, cover = 0.3, ambient = RGB(78, 86, 112), bright = 1.4 },
	saudi = { clock = 15.6, density = 0.4, haze = 2.8, color = RGB(242, 214, 176), decay = RGB(212, 150, 98), tint = RGB(255, 240, 220), sat = 0.06, cover = 0.05 },
	-- the Amazon rainforest (inside the Brazil zone): humid morning mist, green light, brown river
	amazon = { clock = 9.4, density = 0.46, haze = 2.4, color = RGB(186, 205, 186), decay = RGB(92, 120, 92), tint = RGB(238, 255, 236), sat = 0.18, cover = 0.75 },
}
-- the colour of the sea / river in each city: { colour, transparency, wave size }
-- { colour, transparency, wave size, wave speed, reflectance }
local WATER = {
	-- reflectance kept low: very shiny water looks like polished stone, especially on lower graphics settings
	-- like Kolkata's river: nearly opaque water with gentle ripples and a soft sky reflection reads as real water;
	-- see-through water shows the sand underneath and looks like blue glass
	home = { RGB(26, 108, 138), 0.2, 0.13, 7, 0.28 }, spain = { RGB(24, 102, 140), 0.2, 0.14, 7, 0.28 },
	brazil = { RGB(26, 116, 132), 0.2, 0.14, 7, 0.28 }, dubai = { RGB(34, 128, 138), 0.22, 0.12, 6, 0.28 },
	usa = { RGB(30, 74, 98), 0.15, 0.22, 9, 0.28 }, -- the open Atlantic: deep navy with bigger waves
	india = { RGB(84, 108, 92), 0.14, 0.08, 4, 0.3 }, -- the calm green-grey Yamuna mirrors the Taj
	delhi = { RGB(80, 104, 88), 0.14, 0.08, 4, 0.3 }, -- the Yamuna again, and the long canals of Kartavya Path
	london = { RGB(70, 84, 72), 0.14, 0.1, 5, 0.28 },
	egypt = { RGB(66, 100, 84), 0.14, 0.08, 5, 0.3 }, -- the Nile: green-blue, slow and a little murky
	-- the Yellow River: thick yellow-brown mud water; Sydney harbour: deep blue
	china = { RGB(170, 134, 66), 0.05, 0.12, 6, 0.25 }, australia = { RGB(22, 104, 140), 0.2, 0.14, 7, 0.28 },
	singapore = { RGB(38, 108, 112), 0.16, 0.1, 6, 0.28 },
	thailand = { RGB(118, 104, 66), 0.06, 0.1, 5, 0.3 },
	kenya = { RGB(96, 92, 62), 0.08, 0.12, 4, 0.25 }, -- the muddy hippo pool
	mexico = { RGB(70, 98, 66), 0.1, 0.1, 3, 0.2 }, -- the green canals of Xochimilco and the Chapultepec lake -- the Chao Phraya and the canals: muddy green-brown -- Marina Bay: green-blue, calm
	kolkata = { RGB(108, 104, 80), 0.12, 0.1, 5, 0.28 }, -- the Hooghly: wide, slow and silty brown-green
	korea = { RGB(62, 98, 100), 0.14, 0.1, 5, 0.28 }, -- the Han River: green-blue grey
	japan = { RGB(58, 94, 98), 0.14, 0.1, 5, 0.28 }, -- the Sumida River and the palace moat
	-- murky Amazon: dark tea-brown, gentle ripples, a little reflective
	amazon = { RGB(104, 80, 46), 0.06, 0.1, 5, 0.45 }, -- café-au-lait, murky: you can't see the bottom
}
local defaultWater = { RGB(26, 108, 138), 0.2, 0.13, 7, 0.28 }
local function inAmazon()
	local c = workspace:GetAttribute("AmazonCenter")
	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	return player:GetAttribute("Zone") == "brazil" and typeof(c) == "Vector3" and hrp ~= nil and (hrp.Position - c).Magnitude < 800
end
-- inside Singapore's Night Zoo it is always night
local function inNightZoo()
	local c, r = workspace:GetAttribute("NightZooCenter"), workspace:GetAttribute("NightZooR") or 240
	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	return player:GetAttribute("Zone") == "singapore" and typeof(c) == "Vector3" and hrp ~= nil and Vector3.new(hrp.Position.X - c.X, 0, hrp.Position.Z - c.Z).Magnitude < r
end
local currentSky = SKY.home
-- day / night: "day" uses each city's own daytime, "night" is late evening with city lights, "cycle" runs a full day in 12 minutes
local timeMode = "day"
local cycleClock = 12
local function cityClock(sky)
	if sky.always then
		return sky.clock -- (the Night Zoo stays dark whatever the time mode)
	end
	if timeMode == "night" then
		return 21.2
	elseif timeMode == "cycle" then
		return cycleClock
	end
	return sky.clock
end

local function applyZone()
	local z = player:GetAttribute("Zone")
	atmo = atmo or Lighting:FindFirstChildOfClass("Atmosphere")
	local clouds = workspace.Terrain:FindFirstChildOfClass("Clouds")
	local cc = Lighting:FindFirstChildOfClass("ColorCorrectionEffect")
	-- the sky: Earth's Moon only shows on Earth; from Mars the Sun looks smaller, from Jupiter it's a tiny far-away dot
	local sky = Lighting:FindFirstChildOfClass("Sky")
	if not sky then
		sky = Instance.new("Sky")
		sky.Parent = Lighting
	end
	local pl = z == "space" and (player:GetAttribute("Planet") or "moon") or nil
	sky.CelestialBodiesShown = true
	sky.MoonAngularSize = pl and 0 or 11
	sky.SunAngularSize = pl == "jupiter" and 4 or (pl == "mars" and 14 or 21)
	sky.StarCount = pl and 5000 or 3000
	if z == "space" and player:GetAttribute("Planet") == "mars" then
		-- Mars: daylight through a dusty butterscotch sky, 38% of Earth's gravity
		workspace.Gravity = 75
		Lighting.ClockTime = 13.5
		Lighting.OutdoorAmbient = Color3.fromRGB(150, 110, 90)
		Lighting.Brightness = 2.6
		if atmo then
			atmo.Density, atmo.Haze, atmo.Color, atmo.Decay = 0.42, 2.6, Color3.fromRGB(215, 150, 105), Color3.fromRGB(160, 85, 55)
		end
		if cc then
			cc.TintColor, cc.Saturation = Color3.fromRGB(255, 232, 215), 0.1
		end
		if clouds then clouds.Enabled = false end
	elseif z == "space" and player:GetAttribute("Planet") == "jupiter" then
		-- Jupiter: dim, far-away sun low on the horizon, thick amber haze over endless storm clouds;
		-- 2.5x Earth's gravity, so you feel heavy and can't jump very high
		workspace.Gravity = 300
		Lighting.ClockTime = 6.15
		Lighting.OutdoorAmbient = Color3.fromRGB(120, 88, 66)
		Lighting.Brightness = 1.1
		if atmo then
			atmo.Density, atmo.Haze, atmo.Color, atmo.Decay = 0.3, 1.8, Color3.fromRGB(190, 125, 75), Color3.fromRGB(90, 45, 25)
		end
		if cc then
			cc.TintColor, cc.Saturation = Color3.fromRGB(255, 226, 196), 0.12
		end
		if clouds then clouds.Enabled = false end
	elseif z == "space" then
		-- the Moon: black sky full of stars
		workspace.Gravity = 35
		Lighting.ClockTime = 0
		Lighting.OutdoorAmbient = Color3.fromRGB(150, 150, 160)
		Lighting.Brightness = 3
		if atmo then
			atmo.Density, atmo.Haze, atmo.Color, atmo.Decay = 0.12, 0, Color3.new(0, 0, 0), Color3.new(0, 0, 0)
		end
		if cc then
			cc.TintColor, cc.Saturation = Color3.fromRGB(255, 255, 255), 0.05
		end
		if clouds then clouds.Enabled = false end
	else
		workspace.Gravity = 196.2
		Lighting.OutdoorAmbient = Color3.fromRGB(125, 128, 138)
		Lighting.Brightness = 3
		local jungle = inAmazon()
		local zoo = not jungle and inNightZoo()
		local sky = jungle and SKY.amazon or (zoo and SKY.nightzoo) or SKY[z] or SKY.home
		currentSky = sky
		local terr = workspace.Terrain
		local w = WATER[jungle and "amazon" or z] or defaultWater
		pcall(function()
			terr.WaterColor, terr.WaterTransparency, terr.WaterWaveSize = w[1], w[2], w[3]
			terr.WaterWaveSpeed, terr.WaterReflectance = w[4], w[5]
		end)
		-- light shafts through the rainforest canopy
		local rays = Lighting:FindFirstChildOfClass("SunRaysEffect")
		if rays then
			rays.Intensity = jungle and 0.22 or 0.05
			rays.Spread = 0.6
		end
		Lighting.ClockTime = cityClock(sky)
		if sky.ambient then
			Lighting.OutdoorAmbient = sky.ambient
		end
		if sky.bright then
			Lighting.Brightness = sky.bright
		end
		local ti = TweenInfo.new(1.5)
		if atmo then
			TweenService:Create(atmo, ti, { Density = sky.density, Haze = sky.haze, Color = sky.color, Decay = sky.decay }):Play()
		end
		if cc then
			TweenService:Create(cc, ti, { TintColor = sky.tint, Saturation = sky.sat }):Play()
		end
		if clouds then
			clouds.Enabled = true
			TweenService:Create(clouds, ti, { Cover = sky.cover }):Play()
		end
	end
end
player:GetAttributeChangedSignal("Zone"):Connect(applyZone)
player:GetAttributeChangedSignal("Planet"):Connect(applyZone)
-- entering / leaving the Amazon changes the sky and the colour of the river
task.spawn(function()
	local was = 0
	while true do
		task.wait(1.5)
		local now = inAmazon() and 1 or (inNightZoo() and 2 or 0)
		if now ~= was then
			was = now
			applyZone()
		end
	end
end)

-- quick buttons under the music button: 📍 Places and ☀️ Day / 🌙 Night / 🔄 Auto
local function sideButton(y, icon, caption)
	local b = new("TextButton", {
		AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 22, 0.5, y), Size = UDim2.fromOffset(52, 52),
		BackgroundColor3 = Color3.fromRGB(25, 25, 35), Text = icon, TextSize = 26, Font = FONT, TextColor3 = WHITE, Parent = gui,
	}, { corner(16) })
	local cap = new("TextLabel", { Size = UDim2.new(1, 20, 0, 14), Position = UDim2.new(0, -10, 1, 2), BackgroundTransparency = 1, Text = caption, Font = FONT, TextSize = 12, TextColor3 = WHITE, TextStrokeTransparency = 0.3, Parent = b })
	return b, cap
end
local placesBtn = sideButton(150, "📍", "Places (P)")
placesBtn.Activated:Connect(function()
	openApp("taxi")
end)
local timeBtn, timeCap = sideButton(222, "☀️", "Day (T)")
local TIME_MODES = { day = { "☀️", "Day (T)", "night" }, night = { "🌙", "Night (T)", "cycle" }, cycle = { "🔄", "Day+Night (T)", "day" } }
-- 🎮 on a controller the captions show the D-pad arrows instead of keyboard keys
local function usingPad()
	return UIS:GetLastInputType().Name:find("Gamepad") ~= nil
end
local function refreshSideCaps()
	local pad = usingPad()
	local cap = TIME_MODES[timeMode] and TIME_MODES[timeMode][2] or "Day (T)"
	timeCap.Text = pad and cap:gsub("%(T%)", "(▶)") or cap
	placesBtn:FindFirstChildOfClass("TextLabel").Text = pad and "Places (◀)" or "Places (P)"
end
UIS.LastInputTypeChanged:Connect(refreshSideCaps)
task.defer(refreshSideCaps)
local function setTimeMode(mode)
	timeMode = mode
	timeBtn.Text = TIME_MODES[mode][1]
	timeCap.Text = TIME_MODES[mode][2]
	refreshSideCaps()
	if mode == "cycle" then
		cycleClock = Lighting.ClockTime
	end
	applyZone()
	notify(mode == "day" and "☀️ Daytime" or (mode == "night" and "🌙 Night time — see the city lights!" or "🔄 Day and night now change by themselves"))
end
timeBtn.Activated:Connect(function()
	setTimeMode(TIME_MODES[timeMode][3])
end)
UIS.InputBegan:Connect(function(input, gp)
	if gp then
		return
	end
	local k = input.KeyCode
	-- D-pad ◀ / ▶ only while you walk about freely (not in a car, a tour, a mini-game or a menu)
	if k == Enum.KeyCode.DPadLeft or k == Enum.KeyCode.DPadRight then
		local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		if not hum or hum.SeatPart or hum.Sit or hum.WalkSpeed <= 0 or phone.Visible or GuiService.SelectedObject then
			return
		end
	end
	if k == Enum.KeyCode.T or k == Enum.KeyCode.DPadRight then
		setTimeMode(TIME_MODES[timeMode][3])
	elseif k == Enum.KeyCode.P or k == Enum.KeyCode.DPadLeft then
		if phone.Visible and currentApp == "taxi" then
			closePhone()
		else
			openApp("taxi")
		end
	end
end)
-- ⚡ the day/night clock moves slowly, so the sky is only updated 4 times a second (not every frame)
local clockAcc = 0
RunService.Heartbeat:Connect(function(dt)
	if timeMode == "cycle" and player:GetAttribute("Zone") ~= "space" and not currentSky.always and not AmazonTour.lightingBusy() and not WaterSports.lightingBusy() then
		cycleClock = (cycleClock + dt * 24 / 720) % 24
		clockAcc += dt
		if clockAcc >= 0.25 then
			clockAcc = 0
			Lighting.ClockTime = cycleClock
		end
	end
end)

-- zoo animals wander around their enclosures (only animated when you are near the zoo)
task.spawn(function()
	local pens = {}
	local function scan()
		local world = workspace:FindFirstChild("World")
		local all = world and CollectionService:GetTagged("Scan_AnimalPen") or {}
		for _, pf in ipairs(all) do
			if pf:IsA("Folder") and pf.Name == "AnimalPen" and not pens[pf] and pf:GetAttribute("Center") then
				local pen = { zone = pf:GetAttribute("Zone") or "home", center = pf:GetAttribute("Center"), hx = pf:GetAttribute("HX") or 20, hz = pf:GetAttribute("HZ") or 20, speed = pf:GetAttribute("Speed") or 2, animals = {} }
				for _, a in ipairs(pf:GetChildren()) do
					if a:IsA("Model") then
						local cf = a:GetPivot()
						local _, yaw = cf:ToOrientation()
						-- legs, head and tail that move (tagged by the server)
						local legs, heads, tails = {}, {}, {}
						for _, p in ipairs(a:GetDescendants()) do
							if p:IsA("BasePart") then
								local rest = cf:ToObjectSpace(p.CFrame)
								if p:GetAttribute("Leg") then
									table.insert(legs, { p = p, rest = rest, hip = p:GetAttribute("Hip") or Vector3.zero, g = p:GetAttribute("Leg") })
								elseif p:GetAttribute("Head") then
									table.insert(heads, { p = p, rest = rest })
								elseif p:GetAttribute("Tail") then
									table.insert(tails, { p = p, rest = rest })
								end
							end
						end
						table.insert(pen.animals, {
							model = a, pos = cf.Position, yaw = yaw, wait = math.random() * 4, phase = math.random() * 6,
							legs = legs, heads = heads, tails = tails, neck = a:GetAttribute("NeckPivot"), tailP = a:GetAttribute("TailPivot"),
							look = math.random() * 6,
						})
					end
				end
				pens[pf] = pen
			end
		end
	end
	task.wait(15)
	scan()
	local lastScan = os.clock()
	RunService.Heartbeat:Connect(function(dt)
		if os.clock() - lastScan > 20 and time() < 300 then
			lastScan = os.clock()
			scan()
		end
		local cam = workspace.CurrentCamera
		if not cam then
			return
		end
		local myZone = player:GetAttribute("Zone")
		dt = math.min(dt, 0.1)
		for _, pen in pairs(pens) do
			if pen.zone == myZone and (cam.CFrame.Position - pen.center).Magnitude < 450 then
				for _, a in ipairs(pen.animals) do
					if a.wait > 0 then
						a.wait -= dt
						if a.wait <= 0 then
							a.target = pen.center + Vector3.new((math.random() * 2 - 1) * pen.hx, 0, (math.random() * 2 - 1) * pen.hz)
						end
					elseif a.target then
						local d = Vector3.new(a.target.X - a.pos.X, 0, a.target.Z - a.pos.Z)
						local dist = d.Magnitude
						if dist < 0.5 then
							a.target = nil
							a.wait = 2 + math.random() * 6
						else
							local want = math.atan2(-d.X, -d.Z)
							local diff = (want - a.yaw + math.pi) % (2 * math.pi) - math.pi
							a.yaw += diff * math.min(1, dt * 2.5)
							if math.abs(diff) < 0.6 then
								a.pos += d.Unit * math.min(dist, pen.speed * dt)
							end
						end
					end
					a.phase += dt * pen.speed * 2.2
					local moving = a.target ~= nil and a.wait <= 0
					local bob = moving and math.abs(math.sin(a.phase)) * 0.06 or 0
					local sway = moving and math.sin(a.phase) * 0.015 or 0
					local base = CFrame.new(a.pos + Vector3.new(0, bob, 0)) * CFrame.Angles(0, a.yaw, sway)
					a.model:PivotTo(base)
					-- walking legs
					a.swing = (a.swing or 0) + ((moving and math.sin(a.phase) * 0.42 or 0) - (a.swing or 0)) * math.min(1, dt * 8)
					if math.abs(a.swing) > 0.003 then
						for _, l in ipairs(a.legs) do
							l.p.CFrame = base * CFrame.new(l.hip) * CFrame.Angles(a.swing * l.g, 0, 0) * CFrame.new(-l.hip) * l.rest
						end
					end
					-- looking around when standing still, nodding a little when walking
					a.look += dt
					if a.neck and #a.heads > 0 then
						local turn = moving and 0 or math.sin(a.look * 0.45) * 0.45
						local nod = moving and math.sin(a.phase * 2) * 0.04 or math.sin(a.look * 0.3) * 0.06
						local neck = base * CFrame.new(a.neck) * CFrame.Angles(0, turn, 0) * CFrame.Angles(nod, 0, 0) * CFrame.new(-a.neck)
						for _, h in ipairs(a.heads) do
							h.p.CFrame = neck * h.rest
						end
					end
					if a.tailP and #a.tails > 0 then
						local tp = base * CFrame.new(a.tailP) * CFrame.Angles(0, math.sin(a.look * 2.2) * 0.35, 0) * CFrame.new(-a.tailP)
						for _, tl in ipairs(a.tails) do
							tl.p.CFrame = tp * tl.rest
						end
					end
				end
			end
		end
	end)
end)

-- jump pads (on the Moon): step on one and you fly high in the low gravity
task.spawn(function()
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local lastJump = 0
	while true do
		task.wait(0.1)
		local char = player.Character
		local hrp = char and char:FindFirstChild("HumanoidRootPart")
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		if hrp and hum and not hum.SeatPart and os.clock() - lastJump > 1.2 then
			params.FilterDescendantsInstances = { char }
			local hit = workspace:Raycast(hrp.Position, Vector3.new(0, -5, 0), params)
			if hit and hit.Instance.Name == "JumpPad" then
				lastJump = os.clock()
				local boost = hit.Instance:GetAttribute("Boost") or 120
				local fwd = hrp.CFrame.LookVector * 25
				hrp.AssemblyLinearVelocity = Vector3.new(fwd.X, boost, fwd.Z)
				notify("🚀 WHOOSH! Low-gravity super jump!", "good")
			end
		end
	end
end)

-- clearer air high up (e.g. on the Burj Sky Deck) so you can see the whole city and desert
task.spawn(function()
	local high = false
	while true do
		task.wait(1)
		local char = player.Character
		local hrp = char and char:FindFirstChild("HumanoidRootPart")
		local atmo = Lighting:FindFirstChildOfClass("Atmosphere")
		if hrp and atmo and player:GetAttribute("Zone") ~= "space" then
			local nowHigh = hrp.Position.Y > 150
			if nowHigh ~= high then
				high = nowHigh
				TweenService:Create(atmo, TweenInfo.new(2), { Density = currentSky.density * (high and 0.55 or 1), Haze = currentSky.haze * (high and 0.4 or 1) }):Play()
			end
		end
	end
end)

------------------------------------------------------------------
-- City traffic: cars drive along the roads of the city you are in
------------------------------------------------------------------
task.spawn(function()
	local trafficFolder = workspace:WaitForChild("Traffic", 120)
	if not trafficFolder then
		return
	end
	-- each car remembers how far along its road it is and how fast it goes,
	-- so it can brake for people / cars in front and then drive on again
	local carState = {}
	trafficFolder.ChildRemoved:Connect(function(c)
		carState[c] = nil
	end)
	local STOP_AHEAD, LANE_HALF = 24, 5.5
	local crashCheckT, pendingCrash, nextCrash = 0, nil, os.clock() + math.random(45, 90)
	-- ground check ignores cars, people and pets
	local groundParams = RaycastParams.new()
	groundParams.FilterType = Enum.RaycastFilterType.Exclude
	local function refreshFilter()
		local list = { trafficFolder }
		for _, plr in ipairs(Players:GetPlayers()) do
			if plr.Character then
				table.insert(list, plr.Character)
			end
		end
		local pets = workspace:FindFirstChild("Pets")
		if pets then
			table.insert(list, pets)
		end
		for _, m in ipairs(workspace:GetChildren()) do
			if m:IsA("Model") and string.sub(m.Name, -8) == "_Vehicle" then
				table.insert(list, m)
			end
		end
		groundParams.FilterDescendantsInstances = list
	end
	refreshFilter()
	task.spawn(function()
		while true do
			task.wait(2)
			refreshFilter()
		end
	end)
	-- ⚡ the list of cars in your city (and their lanes) is worked out once, not every frame
	local cars, lanes, carsZone, carsDirty, carsAt = {}, {}, nil, true, 0
	trafficFolder.ChildAdded:Connect(function()
		carsDirty = true
	end)
	trafficFolder.ChildRemoved:Connect(function()
		carsDirty = true
	end)
	local function rebuildCars(zone, t)
		cars, lanes, carsZone, carsDirty, carsAt = {}, {}, zone, false, t
		for _, car in ipairs(trafficFolder:GetChildren()) do
			if car:GetAttribute("Zone") == zone and car.PrimaryPart then
				local a, b = car:GetAttribute("A"), car:GetAttribute("B")
				local spd, off = car:GetAttribute("Speed"), car:GetAttribute("Offset")
				if a and b and spd then
					local delta = b - a
					local len = delta.Magnitude
					local st = carState[car]
					if not st then
						st = { s = (t * spd + (off or 0)) % len, v = spd }
						carState[car] = st
					end
					st.a, st.dir, st.len, st.spd = a, delta / len, len, spd
					local key = tostring(a) .. "|" .. tostring(b)
					lanes[key] = lanes[key] or {}
					table.insert(lanes[key], st)
					table.insert(cars, { car, st, lanes[key] })
				end
			end
		end
	end
	-- player vehicles (only looked for a couple of times a second)
	local vehicles, vehiclesAt = {}, -1
	RunService.Heartbeat:Connect(function(dt)
		dt = math.min(dt, 0.1)
		local zone = player:GetAttribute("Zone")
		local t = os.clock()
		if carsDirty or zone ~= carsZone or t - carsAt > 6 then
			rebuildCars(zone, t)
		end
		if #cars == 0 then
			return
		end
		if t - vehiclesAt > 0.5 then
			vehiclesAt = t
			vehicles = {}
			for _, m in ipairs(workspace:GetChildren()) do
				if m:IsA("Model") and string.sub(m.Name, -8) == "_Vehicle" then
					table.insert(vehicles, m)
				end
			end
		end
		local cam = workspace.CurrentCamera
		local camPos = cam and cam.CFrame.Position or Vector3.zero
		-- things traffic must not drive through: every player + every player vehicle
		local obstacles = {}
		for _, plr in ipairs(Players:GetPlayers()) do
			local ch = plr.Character
			local hrp = ch and ch:FindFirstChild("HumanoidRootPart")
			if hrp then
				table.insert(obstacles, hrp.Position)
			end
		end
		for _, m in ipairs(vehicles) do
			if m.Parent and m.PrimaryPart then
				local cf, size = m:GetBoundingBox()
				table.insert(obstacles, cf.Position)
				-- also the front and back of long vehicles
				local look = m.PrimaryPart.CFrame.LookVector
				local half = math.min(size.Z, 30) / 2
				table.insert(obstacles, cf.Position + look * half)
				table.insert(obstacles, cf.Position - look * half)
			end
		end
		for _, q in ipairs(CityLife.obstacles()) do
			table.insert(obstacles, q)
		end
		-- 💥 crashes only happen when YOU drive into a car: then it smokes and burns, and the fire truck and police come
		crashCheckT -= dt
		local myHum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		local mySeat = myHum and myHum.SeatPart
		if mySeat and mySeat:IsA("VehicleSeat") and crashCheckT <= 0 and zone ~= "space" and not CityLife.crashBusy() then
			local vel = mySeat.AssemblyLinearVelocity
			local mySpeed = Vector3.new(vel.X, 0, vel.Z).Magnitude
			if mySpeed > 22 then
				local seatPos = mySeat.Position
				for _, item in ipairs(cars) do
					local car, st = item[1], item[2]
					if not st.wreck and car.Parent then
						local cf = car:GetPivot()
						local rel = cf:PointToObjectSpace(seatPos)
						local _, size = car:GetBoundingBox()
						if math.abs(rel.X) < size.X / 2 + 4 and math.abs(rel.Z) < math.min(size.Z, 26) / 2 + 5 and math.abs(rel.Y) < 9 then
							-- 💥 IMPACT: the car you hit is knocked sideways and stops
							crashCheckT = 25
							st.wreck, st.v = true, 0
							local push = Vector3.new(vel.X, 0, vel.Z).Unit
							local side = cf.RightVector:Dot(push) >= 0 and 1 or -1
							st.wreckCf = cf * CFrame.new(side * 2.5, 0, 0) * CFrame.Angles(0, math.rad(-side * math.random(14, 28)), math.rad(side * 2))
							local pa = cf.Position
							local road = nil
							for _, laneList in pairs(lanes) do
								local o2 = laneList[1]
								if o2 and o2.dir:Dot(st.dir) < -0.95 then
									local relA = pa - o2.a
									local along = relA:Dot(o2.dir)
									local perp = relA - o2.dir * along
									if Vector3.new(perp.X, 0, perp.Z).Magnitude < 16 and along > 30 and along < o2.len then
										road = { a = o2.a, dir = o2.dir }
										break
									end
								end
							end
							if not road then
								local right = st.dir:Cross(Vector3.new(0, 1, 0))
								road = { a = pa + st.dir * 240 - right * 11, dir = -st.dir }
							end
							CityLife.startCrash({
								cars = { car }, extraSpot = seatPos + Vector3.new(0, 1.5, 0) + push * 3, byPlayer = true,
								at = (pa + seatPos) / 2, dir = st.dir, road = road,
								done = function()
									st.wreck, st.wreckCf, st.crashBrake, st.noBrake = nil, nil, nil, nil
									st.s = (st.s + st.len * 0.5) % st.len
									st.v = st.spd
								end,
							})
							break
						end
					end
				end
			end
		end
		for _, item in ipairs(cars) do
			local car, st, lane = item[1], item[2], item[3]
			if st.wreck then
				car:PivotTo(st.wreckCf)
				continue
			end
			local pos = st.a + st.dir * st.s
			local blocked = false
			for _, q in ipairs(obstacles) do
				local rel = q - pos
				local along = rel:Dot(st.dir)
				if along > -2 and along < STOP_AHEAD and math.abs(rel.Y) < 12 then
					local side = rel - st.dir * along
					if Vector3.new(side.X, 0, side.Z).Magnitude < LANE_HALF then
						blocked = true
						break
					end
				end
			end
			if not blocked then
				for _, other in ipairs(lane) do
					if other ~= st then
						local gap = (other.s - st.s) % st.len
						if gap > 0 and gap < 18 then
							blocked = true
							break
						end
					end
				end
			end
			if st.crashBrake then
				blocked = true
			end
			local pc = pendingCrash
			if st.noBrake and pc and pc.B == st then
				blocked = false
				local gap = (pc.A.s - st.s) % st.len
				if gap < pc.contact then
					-- 💥 IMPACT
					pendingCrash = nil
					local A, B = pc.A, st
					local posA, posB = pc.carA:GetPivot(), pc.carB:GetPivot()
					A.wreck, B.wreck = true, true
					A.v, B.v = 0, 0
					local side = math.random() < 0.5 and -1 or 1
					A.wreckCf = posA * CFrame.new(0, 0, -1.8) * CFrame.Angles(0, math.rad(side * math.random(6, 14)), 0)
					B.wreckCf = posB * CFrame.Angles(math.rad(-2), math.rad(-side * math.random(5, 12)), math.rad(side * 2))
					-- the rescue comes along the lane going the other way (or, if there isn't one, from ahead)
					local road = nil
					local pa = posA.Position
					for _, laneList in pairs(lanes) do
						local o2 = laneList[1]
						if o2 and o2.dir:Dot(A.dir) < -0.95 then
							local rel = pa - o2.a
							local along = rel:Dot(o2.dir)
							local perp = rel - o2.dir * along
							if Vector3.new(perp.X, 0, perp.Z).Magnitude < 16 and along > 30 and along < o2.len then
								road = { a = o2.a, dir = o2.dir }
								break
							end
						end
					end
					if not road then
						local right = A.dir:Cross(Vector3.new(0, 1, 0))
						road = { a = pa + A.dir * 240 - right * 11, dir = -A.dir }
					end
					CityLife.startCrash({
						cars = { pc.carA, pc.carB }, at = (pa + posB.Position) / 2, dir = A.dir, road = road,
						done = function()
							for _, q in ipairs({ A, B }) do
								q.wreck, q.wreckCf, q.crashBrake, q.noBrake = nil, nil, nil, nil
								q.s = (q.s + q.len * 0.5) % q.len
								q.v = q.spd
							end
							B.s = (B.s - 25) % B.len
						end,
					})
					nextCrash = os.clock() + math.random(90, 170)
				end
			end
			local target = blocked and 0 or st.spd
			local rate = (blocked and st.crashBrake) and 14 or (blocked and 8 or 1.5)
			st.v += (target - st.v) * math.min(1, dt * rate)
			if st.v < 0.3 and blocked then
				st.v = 0
			end
			st.s = (st.s + st.v * dt) % st.len
			local p = st.a + st.dir * st.s
			-- ⚡ far-away cars are tiny: move them a few times a second instead of every frame
			local far = (p - camPos).Magnitude
			if far > 420 then
				st.drawT = (st.drawT or 0) - dt
				if st.drawT > 0 and st.groundY then
					continue
				end
				st.drawT = far > 900 and 0.3 or 0.1
			end
			-- put the wheels exactly on whatever is under the car (road or ground)
			st.groundT = (st.groundT or 0) - dt
			if st.groundT <= 0 or not st.groundY then
				st.groundT = 0.3
				local hit = workspace:Raycast(p + Vector3.new(0, 6, 0), Vector3.new(0, -14, 0), groundParams)
				st.groundY = hit and hit.Position.Y or (p.Y + (workspace:GetAttribute("RoadTop") or 0.25))
			end
			p = Vector3.new(p.X, st.groundY + 0.6, p.Z)
			car:PivotTo(CFrame.lookAt(p, p + st.dir))
		end
	end)
end)

------------------------------------------------------------------
-- Server messages
------------------------------------------------------------------
------------------------------------------------------------------
-- School class quiz 📚
------------------------------------------------------------------
local quizUI = nil
local function closeQuiz()
	if quizUI then
		quizUI:Destroy()
		quizUI = nil
	end
	GuiService.SelectedObject = nil
end
local BN_DIGITS = { "০", "১", "২", "৩", "৪", "৫", "৬", "৭", "৮", "৯" }
local function bnNum(n)
	return (string.gsub(tostring(n), "%d", function(dg)
		return BN_DIGITS[tonumber(dg) + 1]
	end))
end
local function showQuestion(q)
	local frame = quizUI
	if not frame then
		return
	end
	if frame:GetAttribute("Bn") then
		frame.Q.Text = "প্রশ্ন " .. bnNum(q.n) .. " / " .. bnNum(q.total) .. "\n" .. q.q
	else
		frame.Q.Text = "Question " .. q.n .. " of " .. q.total .. "\n" .. q.q
	end
	for _, b in ipairs(frame.Opts:GetChildren()) do
		if b:IsA("TextButton") then
			b:Destroy()
		end
	end
	local first
	for i, opt in ipairs(q.options) do
		local btn = new("TextButton", { Name = "Opt" .. i, LayoutOrder = i, Size = UDim2.new(1, 0, 0, 46), BackgroundColor3 = Color3.fromRGB(60, 110, 200), Text = opt, Font = FONT, TextSize = 22, TextColor3 = WHITE, Parent = frame.Opts }, { corner(10) })
		btn.Activated:Connect(function()
			if frame:GetAttribute("Locked") then
				return
			end
			frame:SetAttribute("Locked", true)
			frame:SetAttribute("Picked", i)
			btn.BackgroundColor3 = Color3.fromRGB(120, 120, 140)
			Action:FireServer("schoolAnswer", i)
		end)
		first = first or btn
	end
	frame:SetAttribute("Locked", false)
	if UIS.GamepadEnabled and first then
		GuiService.SelectedObject = first
	end
end
local function schoolQuiz(data)
	closeQuiz()
	local frame = new("Frame", { Name = "SchoolQuiz", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(460, 400), BackgroundColor3 = Color3.fromRGB(28, 52, 40), Parent = gui }, { corner(18), stroke(Color3.fromRGB(240, 220, 150), 3) })
	new("TextLabel", { Name = "Title", Size = UDim2.new(1, -60, 0, 40), Position = UDim2.fromOffset(12, 8), BackgroundTransparency = 1, Text = "📚 " .. (data.title or data.school), Font = FONT, TextScaled = true, TextColor3 = Color3.fromRGB(255, 230, 150), Parent = frame })
	new("TextLabel", { Name = "Q", Size = UDim2.new(1, -24, 0, 84), Position = UDim2.fromOffset(12, 52), BackgroundTransparency = 1, Text = "", Font = FONT, TextScaled = true, TextWrapped = true, TextColor3 = WHITE, Parent = frame })
	new("Frame", { Name = "Opts", Size = UDim2.new(1, -40, 0, 220), Position = UDim2.fromOffset(20, 146), BackgroundTransparency = 1, Parent = frame }, { new("UIListLayout", { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }) })
	local quit = new("TextButton", { Name = "Quit", AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -8, 0, 8), Size = UDim2.fromOffset(36, 36), BackgroundColor3 = Color3.fromRGB(150, 50, 50), Text = "✕", Font = FONT, TextSize = 20, TextColor3 = WHITE, Parent = frame }, { corner(18) })
	quit.Activated:Connect(function()
		Action:FireServer("schoolQuit")
		closeQuiz()
	end)
	quizUI = frame
	frame:SetAttribute("Bn", data.bn == true)
	showQuestion({ n = data.n, total = data.total, q = data.q, options = data.options })
end
-- choose your grade and subject before class starts
local function schoolPick(data)
	closeQuiz()
	local frame = new("Frame", { Name = "SchoolQuiz", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(520, 420), BackgroundColor3 = Color3.fromRGB(28, 52, 40), Parent = gui }, { corner(18), stroke(Color3.fromRGB(240, 220, 150), 3) })
	new("TextLabel", { Size = UDim2.new(1, -60, 0, 36), Position = UDim2.fromOffset(12, 8), BackgroundTransparency = 1, Text = "📚 " .. data.school, Font = FONT, TextScaled = true, TextColor3 = Color3.fromRGB(255, 230, 150), Parent = frame })
	local quit = new("TextButton", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -8, 0, 8), Size = UDim2.fromOffset(36, 36), BackgroundColor3 = Color3.fromRGB(150, 50, 50), Text = "✕", Font = FONT, TextSize = 20, TextColor3 = WHITE, Parent = frame }, { corner(18) })
	quit.Activated:Connect(function()
		Action:FireServer("schoolQuit")
		closeQuiz()
	end)
	new("TextLabel", { Size = UDim2.new(1, -24, 0, 28), Position = UDim2.fromOffset(12, 52), BackgroundTransparency = 1, Text = "1️⃣  Pick your grade", Font = FONT, TextSize = 22, TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = WHITE, Parent = frame })
	local gradeRow = new("Frame", { Size = UDim2.new(1, -24, 0, 54), Position = UDim2.fromOffset(12, 84), BackgroundTransparency = 1, Parent = frame }, { new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }) })
	new("TextLabel", { Size = UDim2.new(1, -24, 0, 28), Position = UDim2.fromOffset(12, 150), BackgroundTransparency = 1, Text = "2️⃣  Pick a subject — 5 questions, all right = ⭐ gold star", Font = FONT, TextSize = 20, TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = WHITE, Parent = frame })
	local subjGrid = new("Frame", { Size = UDim2.new(1, -24, 0, 220), Position = UDim2.fromOffset(12, 184), BackgroundTransparency = 1, Parent = frame }, { new("UIGridLayout", { CellSize = UDim2.new(0.5, -6, 0, 100), CellPadding = UDim2.fromOffset(12, 12), SortOrder = Enum.SortOrder.LayoutOrder }) })
	local grade = math.clamp(tonumber(data.grade) or 1, 1, 6)
	local stars = data.stars or {}
	local gradeBtns, subjBtns = {}, {}
	local SUBJ = { { "maths", "➗ Maths", Color3.fromRGB(220, 90, 60) }, { "english", "📖 English", Color3.fromRGB(70, 120, 220) }, { "science", "🔬 Science", Color3.fromRGB(60, 170, 110) }, { "world", "🌍 World", Color3.fromRGB(200, 150, 40) } }
	local function refresh()
		for g, b in pairs(gradeBtns) do
			b.BackgroundColor3 = g == grade and Color3.fromRGB(255, 200, 60) or Color3.fromRGB(60, 90, 75)
			b.TextColor3 = g == grade and Color3.fromRGB(30, 30, 30) or WHITE
		end
		for _, sb in ipairs(subjBtns) do
			sb[1].Text = sb[2] .. "\nGrade " .. grade .. (stars[grade .. "_" .. sb[3]] and "  ⭐" or "")
		end
	end
	for g = 1, 6 do
		local b = new("TextButton", { LayoutOrder = g, Size = UDim2.fromOffset(74, 54), Text = "Grade\n" .. g, Font = FONT, TextSize = 18, Parent = gradeRow }, { corner(12) })
		b.Activated:Connect(function()
			grade = g
			refresh()
		end)
		gradeBtns[g] = b
	end
	for i, sj in ipairs(SUBJ) do
		local b = new("TextButton", { LayoutOrder = i, BackgroundColor3 = sj[3], Text = sj[2], Font = FONT, TextSize = 24, TextColor3 = WHITE, Parent = subjGrid }, { corner(14) })
		b.Activated:Connect(function()
			if quizUI == frame then
				Action:FireServer("schoolStart", grade, sj[1])
			end
		end)
		table.insert(subjBtns, { b, sj[2], sj[1] })
	end
	refresh()
	quizUI = frame
	if UIS.GamepadEnabled then
		GuiService.SelectedObject = gradeBtns[grade]
	end
end
local function schoolResult(r)
	local frame = quizUI
	if not frame then
		return
	end
	local picked = frame:GetAttribute("Picked")
	for _, b in ipairs(frame.Opts:GetChildren()) do
		if b:IsA("TextButton") then
			local i = tonumber(string.sub(b.Name, 4))
			if i == r.right then
				b.BackgroundColor3 = Color3.fromRGB(60, 170, 80)
			elseif i == picked then
				b.BackgroundColor3 = Color3.fromRGB(200, 60, 60)
			end
		end
	end
	local bn = frame:GetAttribute("Bn")
	if bn then
		frame.Q.Text = r.ok and "✅ ঠিক! দারুণ!" or "❌ হলো না — সবুজটা ঠিক।"
	else
		frame.Q.Text = r.ok and "✅ Correct! Well done!" or "❌ Not quite — the green one is right."
	end
	task.delay(1.5, function()
		if quizUI ~= frame then
			return
		end
		if r.nextQ then
			showQuestion(r.nextQ)
		elseif r.done then
			for _, b in ipairs(frame.Opts:GetChildren()) do
				if b:IsA("TextButton") then
					b:Destroy()
				end
			end
			if bn then
				frame.Q.Text = (r.done.star and "⭐ দারুণ! সব ঠিক! ⭐\n" or "পড়া শেষ!\n") .. bnNum(r.done.score) .. " / " .. bnNum(r.done.total or 5) .. " ঠিক  •  +$" .. bnNum(r.done.cash) .. (r.done.newStar and "\n🌟 নতুন সোনার তারা!" or "")
			else
				frame.Q.Text = (r.done.star and "⭐ STAR STUDENT! ⭐\n" or "Class finished!\n") .. r.done.score .. " / " .. (r.done.total or 3) .. " correct  •  +$" .. r.done.cash .. (r.done.newStar and "\n🌟 New gold star!" or "")
			end
			task.delay(3.5, function()
				if quizUI == frame then
					closeQuiz()
				end
			end)
		end
	end)
end

-- trampolines and the pool diving board (parts with a "Bounce" attribute)
do
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local lastB = 0
	RunService.Heartbeat:Connect(function()
		local char = player.Character
		local hrp = char and char:FindFirstChild("HumanoidRootPart")
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		if not (hrp and hum) or os.clock() - lastB < 0.3 or hum.FloorMaterial == Enum.Material.Air or hum.SeatPart then
			return
		end
		params.FilterDescendantsInstances = { char }
		local hit = workspace:Raycast(hrp.Position, Vector3.new(0, -(hum.HipHeight + hrp.Size.Y / 2 + 1.5), 0), params)
		local b = hit and hit.Instance:GetAttribute("Bounce")
		if b then
			lastB = os.clock()
			local v = hrp.AssemblyLinearVelocity
			hrp.AssemblyLinearVelocity = Vector3.new(v.X, b, v.Z)
		end
	end)
end

------------------------------------------------------------------
-- La Granja Football Academy drills ⚽ (dribbling slalom, shooting practice)
------------------------------------------------------------------
local drillUI = nil
local function endDrill()
	if drillUI then
		drillUI.cleanup()
		drillUI = nil
	end
end
local function drillPart(size, cf, color, mat, shape)
	local p = Instance.new("Part")
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.Size, p.CFrame, p.Color = size, cf, color
	p.Material = mat or Enum.Material.SmoothPlastic
	if shape then
		p.Shape = shape
	end
	p.Parent = workspace
	return p
end
local function academyDrill(d)
	endDrill()
	local parts, conns = {}, {}
	local frame = new("Frame", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 72), Size = UDim2.fromOffset(380, 70), BackgroundColor3 = Color3.fromRGB(120, 28, 55), BackgroundTransparency = 0.08, Parent = gui }, { corner(14) })
	local label = new("TextLabel", { Size = UDim2.new(1, -64, 1, -8), Position = UDim2.fromOffset(12, 4), BackgroundTransparency = 1, Text = "", Font = FONT, TextScaled = true, TextColor3 = WHITE, Parent = frame })
	local quit = new("TextButton", { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -10, 0.5, 0), Size = UDim2.fromOffset(42, 42), BackgroundColor3 = Color3.fromRGB(60, 60, 70), Text = "✕", Font = FONT, TextSize = 20, TextColor3 = WHITE, Parent = frame }, { corner(21) })
	local st = {}
	st.cleanup = function()
		for _, c in ipairs(conns) do
			c:Disconnect()
		end
		for _, q in ipairs(parts) do
			q:Destroy()
		end
		frame:Destroy()
	end
	drillUI = st
	quit.Activated:Connect(function()
		Action:FireServer("academyDrillQuit")
		endDrill()
	end)
	local function finish(result, text)
		Action:FireServer("academyDrillDone", result)
		label.Text = text
		task.delay(2.5, function()
			if drillUI == st then
				endDrill()
			end
		end)
	end

	if d.kind == "dribble" then
		-- glowing gates between the cones, a ball at your feet, beat the clock
		local rings = {}
		for i, g in ipairs(d.gates) do
			local r = drillPart(Vector3.new(0.3, 7, 7), CFrame.new(g + Vector3.new(0, 0.55, 0)) * CFrame.Angles(0, 0, math.pi / 2), WHITE, Enum.Material.Neon, Enum.PartType.Cylinder)
			table.insert(parts, r)
			rings[i] = r
		end
		local ballP = drillPart(Vector3.new(1.4, 1.4, 1.4), CFrame.new(), Color3.new(1, 1, 1), Enum.Material.SmoothPlastic, Enum.PartType.Ball)
		table.insert(parts, ballP)
		local patch = drillPart(Vector3.new(0.5, 0.5, 0.5), CFrame.new(), Color3.fromRGB(20, 20, 20), Enum.Material.SmoothPlastic, Enum.PartType.Ball)
		table.insert(parts, patch)
		local nextI, t0, roll, done = 1, os.clock(), 0, false
		local function paint()
			for i, r in ipairs(rings) do
				if i < nextI then
					r.Transparency = 1
				elseif i == nextI then
					r.Color = Color3.fromRGB(80, 255, 120)
					r.Transparency = 0.2
				else
					r.Color = WHITE
					r.Transparency = 0.7
				end
			end
		end
		paint()
		table.insert(conns, RunService.Heartbeat:Connect(function(dt)
			if done then
				return
			end
			local char = player.Character
			local hrp = char and char:FindFirstChild("HumanoidRootPart")
			local hum = char and char:FindFirstChildOfClass("Humanoid")
			if not (hrp and hum) then
				return
			end
			local el = os.clock() - t0
			local look = hrp.CFrame.LookVector
			local flat = Vector3.new(look.X, 0, look.Z)
			flat = flat.Magnitude > 0.01 and flat.Unit or Vector3.new(0, 0, -1)
			roll += Vector3.new(hrp.AssemblyLinearVelocity.X, 0, hrp.AssemblyLinearVelocity.Z).Magnitude * dt / 0.7
			local footY = hrp.Position.Y - hum.HipHeight - hrp.Size.Y / 2
			local bc = CFrame.lookAt(Vector3.new(hrp.Position.X, footY + 0.7, hrp.Position.Z) + flat * 2.4, Vector3.new(hrp.Position.X, footY + 0.7, hrp.Position.Z) + flat * 3.4) * CFrame.Angles(-roll, 0, 0)
			ballP.CFrame = bc
			patch.CFrame = bc * CFrame.new(0, 0.5, 0)
			label.Text = "⚽ Gate " .. math.min(nextI, #rings) .. " / " .. #rings .. "    ⏱ " .. string.format("%.1f", el) .. " s"
			local g = d.gates[nextI]
			if g and (Vector3.new(hrp.Position.X, 0, hrp.Position.Z) - Vector3.new(g.X, 0, g.Z)).Magnitude < 5 then
				nextI += 1
				paint()
				if nextI > #rings then
					done = true
					finish(el, "🏁 Slalom done in " .. string.format("%.1f", el) .. " s!")
				end
			elseif el > (d.limit or 90) then
				done = true
				Action:FireServer("academyDrillQuit")
				label.Text = "⏱ Time's up! Try again."
				task.delay(2, function()
					if drillUI == st then
						endDrill()
					end
				end)
			end
		end))
		notify("⚽ Run through the GREEN gates with the ball — as fast as you can!", "good")
	else
		-- shooting practice: stop the moving marker in the green zone, beat the keeper
		local right = d.right
		local goal = d.goal
		local toGoal = Vector3.new(goal.X - d.ball.X, 0, goal.Z - d.ball.Z).Unit
		local ballP = drillPart(Vector3.new(1.4, 1.4, 1.4), CFrame.new(d.ball + Vector3.new(0, 0.7, 0)), Color3.new(1, 1, 1), Enum.Material.SmoothPlastic, Enum.PartType.Ball)
		table.insert(parts, ballP)
		-- the goalkeeper
		local keeperBase = CFrame.lookAt(goal - toGoal * 1 + Vector3.new(0, 2.6, 0), goal - toGoal * 10 + Vector3.new(0, 2.6, 0))
		local kBody = drillPart(Vector3.new(2.4, 3.2, 1.2), keeperBase, Color3.fromRGB(240, 200, 30))
		local kHead = drillPart(Vector3.new(1.4, 1.4, 1.4), keeperBase * CFrame.new(0, 2.4, 0), Color3.fromRGB(230, 190, 150), nil, Enum.PartType.Ball)
		local kLegs = drillPart(Vector3.new(2, 2, 1), keeperBase * CFrame.new(0, -2.6, 0), Color3.fromRGB(30, 30, 35))
		local kArms = drillPart(Vector3.new(5.6, 0.8, 0.8), keeperBase * CFrame.new(0, 1.2, 0), Color3.fromRGB(240, 200, 30))
		for _, q in ipairs({ kBody, kHead, kLegs, kArms }) do
			table.insert(parts, q)
		end
		local function placeKeeper(off, tilt)
			local base = keeperBase * CFrame.new(-off, 0, 0) * CFrame.Angles(0, 0, tilt)
			kBody.CFrame = base
			kHead.CFrame = base * CFrame.new(0, 2.4, 0)
			kLegs.CFrame = base * CFrame.new(0, -2.6, 0)
			kArms.CFrame = base * CFrame.new(0, 1.2, 0)
		end
		-- timing bar
		local bar = new("Frame", { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -110), Size = UDim2.fromOffset(420, 34), BackgroundColor3 = Color3.fromRGB(40, 40, 50), Parent = frame.Parent }, { corner(10) })
		local green = new("Frame", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0), Size = UDim2.fromScale(0.5, 1), BackgroundColor3 = Color3.fromRGB(70, 190, 90), Parent = bar }, { corner(10) })
		local sweet = new("Frame", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0), Size = UDim2.fromScale(0.16, 1), BackgroundColor3 = Color3.fromRGB(150, 255, 150), BackgroundTransparency = 0.3, Parent = bar })
		local marker = new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0, 0.5), Size = UDim2.fromOffset(8, 46), BackgroundColor3 = WHITE, Parent = bar }, { corner(4) })
		local shootBtn = new("TextButton", { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -40), Size = UDim2.fromOffset(200, 58), BackgroundColor3 = Color3.fromRGB(220, 60, 60), Text = "⚽ SHOOT! (F)", Font = FONT, TextSize = 26, TextColor3 = WHITE, Parent = frame.Parent }, { corner(14) })
		local oldCleanup = st.cleanup
		st.cleanup = function()
			bar:Destroy()
			shootBtn:Destroy()
			oldCleanup()
		end
		local shots, goals, busy, t0 = 0, 0, false, os.clock()
		local speed = 1.2
		local function update()
			label.Text = "🥅 Shot " .. math.min(shots + 1, d.shots) .. " / " .. d.shots .. "    ⚽ Goals: " .. goals
		end
		update()
		local function shoot()
			if busy or shots >= d.shots or drillUI ~= st then
				return
			end
			busy = true
			shots += 1
			local m = marker.Position.X.Scale -- 0..1
			local aim = (m - 0.5) * 2 -- -1 (left) .. 1 (right)
			local xoff = aim * 8 -- the goal is 12 wide (±6)
			local h = 1 + math.random() * 4.5
			local inSweet = math.abs(aim) < 0.16
			-- the keeper guesses a side; he can't reach shots in the sweet zone corners
			local guess = (math.random() < 0.5 and -1 or 1) * (2 + math.random() * 3)
			local result
			if math.abs(xoff) > 6 then
				result = "wide"
			elseif not inSweet and math.abs(guess - xoff) < 2.6 then
				result = "saved"
			else
				result = "goal"
			end
			if inSweet then -- a perfect strike goes into the top corner away from the keeper
				xoff = (guess > 0 and -1 or 1) * 5
				h = 5
			end
			local from = d.ball + Vector3.new(0, 0.7, 0)
			local target = goal - right * xoff + Vector3.new(0, h, 0) -- (the shooter faces the goal, so their right is -right) + toGoal * (result == "saved" and -1 or 2)
			local tStart = os.clock()
			local dur = 0.55
			local conn
			conn = RunService.RenderStepped:Connect(function()
				local u = math.clamp((os.clock() - tStart) / dur, 0, 1)
				local pos = from:Lerp(target, u) + Vector3.new(0, math.sin(u * math.pi) * 2.2, 0)
				ballP.CFrame = CFrame.new(pos) * CFrame.Angles(u * 20, 0, 0)
				placeKeeper(guess * math.min(1, u * 1.6), -math.sign(guess) * math.min(1, u * 1.6) * 1.1)
				if u >= 1 then
					conn:Disconnect()
				end
			end)
			table.insert(conns, conn)
			task.delay(dur + 0.1, function()
				if drillUI ~= st then
					return
				end
				if result == "goal" then
					goals += 1
					notify("⚽ GOOOAL!", "good")
				elseif result == "saved" then
					notify("🧤 SAVED by the keeper!", "bad")
				else
					notify("❌ Wide! Aim for the green zone.", "bad")
				end
				update()
				task.wait(1.1)
				if drillUI ~= st then
					return
				end
				ballP.CFrame = CFrame.new(d.ball + Vector3.new(0, 0.7, 0))
				placeKeeper(0, 0)
				speed += 0.25
				busy = false
				if shots >= d.shots then
					bar.Visible, shootBtn.Visible = false, false
					finish(goals, "🥅 " .. goals .. " / " .. d.shots .. " goals!")
				end
			end)
		end
		shootBtn.Activated:Connect(shoot)
		table.insert(conns, UIS.InputBegan:Connect(function(input, gp)
			if gp then
				return
			end
			if input.KeyCode == Enum.KeyCode.F or input.KeyCode == Enum.KeyCode.ButtonR2 or input.KeyCode == Enum.KeyCode.ButtonX then
				shoot()
			end
		end))
		table.insert(conns, RunService.RenderStepped:Connect(function()
			if not busy then
				local x = (math.sin((os.clock() - t0) * speed * 2) + 1) / 2
				marker.Position = UDim2.fromScale(x, 0.5)
			end
		end))
		notify("🥅 Stop the marker in the GREEN zone and press SHOOT (F / R2). Bright green = top corner!", "good")
	end
end

ToClient.OnClientEvent:Connect(function(kind, a, b, c, e)
	if Prog.onEvent(kind, a, b, c) then
		return
	end
	if kind == "init" then
		catalog = a
		refreshHud()
	elseif kind == "state" then
		state = a
		refreshHud()
		Prog.onState(a)
		if phone.Visible and not busy and currentApp ~= "chirp" and not UIS:GetFocusedTextBox() then
			render()
		end
	elseif kind == "notify" then
		notify(a, b)
	elseif kind == "stamp" then
		-- 🛂 a big passport stamp thumps onto the screen
		notify("🛂 Passport stamp: " .. tostring(a) .. "  (" .. tostring(c) .. "/" .. tostring(e) .. " in " .. tostring(b) .. ")  +$100", "good")
		local st = new("TextLabel", {
			AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.38), Size = UDim2.fromOffset(330, 120), Rotation = -8,
			BackgroundColor3 = Color3.fromRGB(255, 246, 225), BackgroundTransparency = 0.05, TextColor3 = Color3.fromRGB(170, 30, 50),
			Font = FONT, TextSize = 22, TextWrapped = true, Text = "🛂 STAMPED!\n" .. tostring(a), Parent = overlayGui,
		}, { corner(16), new("UIStroke", { Color = Color3.fromRGB(170, 30, 50), Thickness = 4, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }) })
		local sc = new("UIScale", { Scale = 2.2, Parent = st })
		TweenService:Create(sc, TweenInfo.new(0.25, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
		task.delay(2.2, function()
			TweenService:Create(st, TweenInfo.new(0.5), { BackgroundTransparency = 1, TextTransparency = 1 }):Play()
			task.wait(0.55)
			st:Destroy()
		end)
	elseif kind == "openApp" then
		if a == "hair" then
			hairUnlocked = true
		elseif a == "closet" then
			closetUnlocked = true
		end
		openApp(a)
	elseif kind == "wrestleShow" then
		closePhone()
		task.spawn(Wrestling.play, a)
	elseif kind == "stormDive" then
		closePhone()
		task.spawn(JupiterFX.dive)
	elseif kind == "capsuleMenu" then
		closePhone()
		SkyCapsule.menu(a)
	elseif kind == "capsuleRide" then
		closePhone()
		task.spawn(SkyCapsule.ride, a)
	elseif kind == "capsuleShow" then
		SkyCapsule.show(a)
	elseif kind == "duneRide" then
		closePhone()
		task.spawn(DubaiFX.duneRide, a)
	elseif kind == "cableRide" then
		closePhone()
		task.spawn(BarcelonaFX.ride, a)
	elseif kind == "raftRide" then
		closePhone()
		task.spawn(JungleTrek.raft, a)
	elseif kind == "koFlash" then
		SeoulFX.flash()
	elseif kind == "romeHunt" then
		RomeFX.hunt(a)
	elseif kind == "treviCoin" then
		RomeFX.trevi(a)
	elseif kind == "passport" then
		NairobiFX.passport(a)
	elseif kind == "giraffeFeed" then
		NairobiFX.feed(a)
	elseif kind == "bkDeliver" then
		BangkokFX.deliver(a)
	elseif kind == "bjRide" then
		closePhone()
		task.spawn(BeijingFX.ride, a)
	elseif kind == "wheelRide" then
		closePhone()
		task.spawn(LondonFX.wheelRide, a)
	elseif kind == "pilotJob" then
		pilotJob(a)
	elseif kind == "trainJob" then
		trainJob()
	elseif kind == "penaltyStart" then
		MatchSim.setPaused(true)
		penaltyStart(a)
	elseif kind == "penaltyShotResult" then
		if penInfo then
			local head = a.result == "goal" and "⚽ GOAL!" or (a.result == "saved" and "🧤 SAVED!" or "😬 MISSED!")
			penInfo.Text = head .. "   Shot " .. a.shots .. "/5 • Goals " .. a.goals
		end
	elseif kind == "penaltyReady" then
		if penInfo then
			setPenButtons(true)
		end
	elseif kind == "penaltyEnd" then
		if penFrame then
			penFrame:Destroy()
			penFrame, penInfo, penButtons = nil, nil, nil
		end
		freeze(false)
		MatchSim.setPaused(false)
	elseif kind == "travel" then
		playTravel(a)
	elseif kind == "arrival" then
		task.spawn(CityLife.arrival, a, Action)
	elseif kind == "taxiRide" then
		taxiRide(a)
	elseif kind == "amazonTour" then
		closePhone()
		AmazonTour.start(a)
	elseif kind == "schoolQuiz" then
		closePhone()
		schoolQuiz(a)
	elseif kind == "schoolPick" then
		closePhone()
		schoolPick(a)
	elseif kind == "schoolResult" then
		schoolResult(a)
	elseif kind == "academyDrill" then
		closePhone()
		academyDrill(a)
	elseif kind == "parasail" then
		closePhone()
		WaterSports.start(a)
	elseif kind == "camelRide" then
		closePhone()
		Camels.start(a)
	elseif kind == "camelOff" then
		Camels.stop()
	elseif kind == "goldShop" then
		if a and a.open then
			closePhone()
		end
		DubaiGames.gold(a)
	elseif kind == "catchGame" then
		closePhone()
		DubaiGames.catchStart(a)
	elseif kind == "haircutJob" then
		if catalog then
			haircutJob(a)
		end
	elseif kind == "openFootball" then
		startFootball()
	elseif kind == "selfie" then
		selfieFlash(a)
	elseif kind == "videoResult" then
		lastVideo = a
		notify("▶️ Your " .. a.topic .. " video got " .. fmt(a.views) .. " views! +" .. fmt(a.subs) .. " subs, +$" .. fmt(a.cash), "good")
	elseif kind == "feed" then
		feed = a
		renderFeed()
	elseif kind == "newPost" then
		table.insert(feed, 1, a)
		while #feed > 30 do
			table.remove(feed)
		end
		renderFeed()
	elseif kind == "postUpdate" then
		for _, p in ipairs(feed) do
			if p.id == a then
				p.likes = b
			end
		end
		renderFeed()
	end
end)

AmazonTour.init(gui, Action)
WaterSports.init(gui, Action)
Camels.init(gui, Action)
DubaiGames.init(gui, Action)
CityLife.init(gui, inAmazon)
JupiterFX.init(gui)
SkyCapsule.init(gui, Action)
LondonFX.init(gui, Action)
Restaurant.init(gui, Action)
DubaiFX.init(gui, Action)
BarcelonaFX.init(gui, Action)
JungleTrek.init(gui, Action)
BeijingFX.init(gui, Action)
SingaporeFX.init()
BangkokFX.init(gui)
NairobiFX.init(gui, Action)
RomeFX.init(gui, Action)
SeoulFX.init(gui)
MapView.init(gui, Action, function()
	return catalog
end)
Action:FireServer("ready")
-- safety net: a new server may still be building the world, so keep asking until the phone's menus arrive
task.spawn(function()
	while not catalog do
		task.wait(3)
		if catalog then
			return
		end
		Action:FireServer("ready")
	end
end)
applyZone()
task.delay(2, function()
	notify("👋 Welcome to DREAMLIFE! Open your 📱 phone to explore.", "good")
end)
