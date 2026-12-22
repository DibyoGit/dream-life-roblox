-- BangkokFX: the floating-market boat deliveries on the player's screen:
-- an order card with a countdown, a tall glowing marker over the house to deliver to,
-- and a guide beam from you to the marker so it's easy to find your way round the canals.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local player = Players.LocalPlayer
local V, C = Vector3.new, Color3.fromRGB
local FONT = Enum.Font.GothamBold

local BK = {}
local gui = nil
local card, title, sub = nil, nil, nil
local marker, a0 = nil, nil
local active = false
local endsAt = 0

local function clearMarker()
	if marker then
		marker:Destroy()
		marker = nil
	end
	if a0 then
		a0:Destroy()
		a0 = nil
	end
end

local function makeCard()
	if card or not gui then
		return
	end
	card = Instance.new("Frame")
	card.AnchorPoint = Vector2.new(0.5, 0)
	card.Position = UDim2.new(0.5, 0, 0, 78)
	card.Size = UDim2.fromOffset(500, 70)
	card.BackgroundColor3 = C(40, 30, 20)
	card.BackgroundTransparency = 0.15
	card.Visible = false
	card.Parent = gui
	local cr = Instance.new("UICorner")
	cr.CornerRadius = UDim.new(0, 12)
	cr.Parent = card
	local st = Instance.new("UIStroke")
	st.Color = C(240, 190, 80)
	st.Thickness = 2
	st.Parent = card
	title = Instance.new("TextLabel")
	title.BackgroundTransparency = 1
	title.Position = UDim2.fromOffset(12, 6)
	title.Size = UDim2.new(1, -24, 0, 32)
	title.Font = FONT
	title.TextScaled = true
	title.TextColor3 = C(255, 235, 180)
	title.Parent = card
	sub = Instance.new("TextLabel")
	sub.BackgroundTransparency = 1
	sub.Position = UDim2.fromOffset(12, 40)
	sub.Size = UDim2.new(1, -24, 0, 24)
	sub.Font = FONT
	sub.TextScaled = true
	sub.TextColor3 = C(200, 230, 255)
	sub.Parent = card
end

local function attachBeam()
	local ch = player.Character
	local hrp = ch and ch:FindFirstChild("HumanoidRootPart")
	if not (marker and hrp) then
		return
	end
	if a0 then
		a0:Destroy()
	end
	a0 = Instance.new("Attachment")
	a0.Name = "DeliveryBeam"
	a0.Parent = hrp
	local beam = marker:FindFirstChildOfClass("Beam")
	if beam then
		beam.Attachment0 = a0
	end
end

local function makeMarker(pos, house, item, tag)
	clearMarker()
	marker = Instance.new("Part")
	marker.Name = "DeliveryMarker"
	marker.Anchored, marker.CanCollide, marker.CanQuery, marker.CanTouch = true, false, false, false
	marker.Shape = Enum.PartType.Cylinder
	marker.Size = V(60, 7, 7)
	marker.CFrame = CFrame.new(pos + V(0, 30, 0)) * CFrame.Angles(0, 0, math.rad(90))
	marker.Material = Enum.Material.Neon
	marker.Color = C(255, 200, 70)
	marker.Transparency = 0.55
	marker.CastShadow = false
	local ring = Instance.new("Part")
	ring.Anchored, ring.CanCollide, ring.CanQuery, ring.CanTouch = true, false, false, false
	ring.Shape = Enum.PartType.Cylinder
	ring.Size = V(0.4, 30, 30)
	ring.CFrame = CFrame.new(pos + V(0, 0.5, 0)) * CFrame.Angles(0, 0, math.rad(90))
	ring.Material = Enum.Material.Neon
	ring.Color = C(255, 220, 120)
	ring.Transparency = 0.7
	ring.CastShadow = false
	ring.Parent = marker
	local a1 = Instance.new("Attachment")
	a1.Position = V(-28, 0, 0) -- the bottom of the column (the cylinder's X axis points up)
	a1.Parent = marker
	local beam = Instance.new("Beam")
	beam.Attachment1 = a1
	beam.FaceCamera = true
	beam.Width0, beam.Width1 = 0.8, 2.4
	beam.Color = ColorSequence.new(C(255, 210, 90))
	beam.Transparency = NumberSequence.new(0.35)
	beam.LightEmission = 0.6
	beam.Segments = 1
	beam.Parent = marker
	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.fromOffset(240, 54)
	bb.StudsOffset = V(0, 0, 0)
	bb.AlwaysOnTop = true
	bb.LightInfluence = 0
	local t = Instance.new("TextLabel")
	t.Size = UDim2.fromScale(1, 1)
	t.BackgroundTransparency = 1
	t.Text = tag and tostring(tag) or ("🏠 " .. tostring(house) .. " · " .. tostring(item))
	t.TextScaled = true
	t.Font = FONT
	t.TextColor3 = C(255, 240, 190)
	t.TextStrokeTransparency = 0.3
	t.Parent = bb
	bb.Parent = marker
	marker.Parent = workspace
	attachBeam()
end

function BK.deliver(info)
	if typeof(info) ~= "table" then
		return
	end
	makeCard()
	if not card then
		return
	end
	if info.done then
		active = false
		clearMarker()
		card.Visible = true
		if info.doneTitle then
			title.Text = tostring(info.doneTitle)
			sub.Text = tostring(info.doneSub or "")
		elseif info.ok then
			title.Text = "🏆 All deliveries done! +$" .. tostring(info.cash or 0)
			sub.Text = "⏱️ " .. tostring(info.secs or 0) .. " seconds — can you beat it?"
		else
			title.Text = "🛶 Deliveries over: " .. tostring(info.delivered or 0) .. " delivered"
			sub.Text = "Come back to the delivery office to try again"
		end
		task.delay(6, function()
			if not active and card then
				card.Visible = false
			end
		end)
		return
	end
	active = true
	endsAt = os.clock() + (tonumber(info.timeLeft) or 300)
	card.Visible = true
	title.Text = info.title and tostring(info.title) or "📦 " .. tostring(info.i) .. "/" .. tostring(info.n) .. " · Take " .. tostring(info.item) .. " to house " .. tostring(info.house)
	if typeof(info.stop) == "Vector3" then
		makeMarker(info.stop, info.house, info.item, info.tag)
	end
end

function BK.init(g)
	gui = g
	local acc = 0
	RunService.Heartbeat:Connect(function(dt)
		if not active then
			return
		end
		acc += dt
		if acc < 0.2 then
			return
		end
		acc = 0
		local left = math.max(0, math.floor(endsAt - os.clock()))
		if sub then
			sub.Text = string.format("⏱️ %d:%02d left · follow the golden beam 🛶", math.floor(left / 60), left % 60)
		end
		-- after a respawn the beam needs hooking up to the new character
		if marker and (not a0 or not a0.Parent or not a0.Parent.Parent) then
			attachBeam()
		end
	end)
end

return BK
