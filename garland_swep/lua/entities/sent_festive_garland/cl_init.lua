include("shared.lua")

function ENT:Initialize()
    self:DrawShadow(false)
    self:SetNextClientThink(CurTime())
end

function ENT:Think()
    local nodes = self:GetGarlandNodes()
    local minimum
    local maximum

    for _, node in ipairs(nodes) do
        if IsValid(node) then
            local position = self:WorldToLocal(node:GetPos())
            if not minimum then
                minimum = Vector(position.x, position.y, position.z)
                maximum = Vector(position.x, position.y, position.z)
            else
                minimum.x = math.min(minimum.x, position.x)
                minimum.y = math.min(minimum.y, position.y)
                minimum.z = math.min(minimum.z, position.z)
                maximum.x = math.max(maximum.x, position.x)
                maximum.y = math.max(maximum.y, position.y)
                maximum.z = math.max(maximum.z, position.z)
            end
        end
    end

    if minimum then
        local padding = Vector(36, 36, 36)
        self:SetRenderBounds(minimum - padding, maximum + padding)
    end

    self:SetNextClientThink(CurTime() + 0.1)
    return true
end

local wireMaterial = Material("cable/cable2")
local glowMaterial = Material("sprites/light_glow02_add")
local socketMaterial = Material("models/debug/debugwhite")

local bulbPalette = {
    Color(255, 48, 42),
    Color(255, 190, 72),
    Color(72, 225, 104),
    Color(76, 145, 255)
}

local wireColor = Color(25, 35, 25, 255)
local socketColor = Color(35, 31, 25, 255)

local function catmullRom(p0, p1, p2, p3, t)
    local t2 = t * t
    local t3 = t2 * t
    return (p1 * 2 + (p2 - p0) * t + (p0 * 2 - p1 * 5 + p2 * 4 - p3) * t2 + (-p0 + p1 * 3 - p2 * 3 + p3) * t3) * 0.5
end

local function mixColor(first, second, fraction)
    return Color(
        Lerp(fraction, first.r, second.r),
        Lerp(fraction, first.g, second.g),
        Lerp(fraction, first.b, second.b),
        255
    )
end

local function getBulbColor(index, mode, time)
    local base = bulbPalette[(index - 1) % #bulbPalette + 1]
    local intensity = 1

    if mode == 2 then
        local nextColor = bulbPalette[index % #bulbPalette + 1]
        base = mixColor(base, nextColor, (math.sin(time * 0.8) + 1) * 0.5)
    elseif mode == 3 then
        intensity = 0.74 + 0.26 * (0.5 + 0.5 * math.sin(time * 2.4 - index * 0.65))
    elseif mode == 4 then
        intensity = 0.76 + 0.24 * (0.5 + 0.5 * math.sin(time * 1.25))
    end

    return Color(
        math.floor(base.r * intensity),
        math.floor(base.g * intensity),
        math.floor(base.b * intensity),
        255
    ), intensity
end

function ENT:GetGarlandNodes()
    if self.NodeCache and CurTime() < (self.NextNodeScan or 0) then
        return self.NodeCache
    end

    local nodes = {}
    for _, node in ipairs(ents.FindByClass("sent_festive_garland_node")) do
        if IsValid(node) and node:GetGarland() == self then
            nodes[#nodes + 1] = node
        end
    end

    table.sort(nodes, function(first, second)
        return first:GetNodeIndex() < second:GetNodeIndex()
    end)

    self.NodeCache = nodes
    self.NextNodeScan = CurTime() + 0.2
    return nodes
end

function ENT:Draw()
    local nodes = self:GetGarlandNodes()
    if #nodes < 2 then return end

    render.SetMaterial(wireMaterial)

    for index = 1, #nodes - 1 do
        local previousNode = nodes[math.max(1, index - 1)]
        local firstNode = nodes[index]
        local secondNode = nodes[index + 1]
        local followingNode = nodes[math.min(#nodes, index + 2)]

        if IsValid(previousNode) and IsValid(firstNode) and IsValid(secondNode) and IsValid(followingNode) then
            local previous = previousNode:GetPos()
            local first = firstNode:GetPos()
            local second = secondNode:GetPos()
            local following = followingNode:GetPos()
            local lastPosition = first

            for sample = 1, 6 do
                local position = catmullRom(previous, first, second, following, sample / 6)
                render.DrawBeam(lastPosition, position, 1.0, 0, 1, wireColor)
                lastPosition = position
            end
        end
    end

    local bulbPositions = {}

    for index = 1, #nodes, 2 do
        local node = nodes[index]
        if IsValid(node) then
            bulbPositions[#bulbPositions + 1] = node:GetPos() + Vector(0, 0, 2)
        end
    end

    local mode = math.Clamp(self:GetMode(), 1, 4)
    local time = CurTime()
    local bulbCount = #bulbPositions
    local colors = {}

    render.SetMaterial(socketMaterial)

    for index, position in ipairs(bulbPositions) do
        local color, intensity = getBulbColor(index, mode, time)
        colors[index] = {color, intensity}

        render.DrawSprite(position - Vector(0, 0, 1), 2.8, 2.8, socketColor)
        render.SetMaterial(glowMaterial)
        render.DrawSprite(position, 7.5, 7.5, Color(color.r, color.g, color.b, 105))
        render.DrawSprite(position, 5.5, 5.5, Color(color.r, color.g, color.b, 235))
        render.DrawSprite(position, 2.5, 2.5, Color(255, 250, 232, math.floor(210 * intensity)))
        render.SetMaterial(socketMaterial)
    end

    local lightCount = math.min(5, bulbCount)

    for index = 1, lightCount do
        local bulbIndex = math.Clamp(math.floor((index - 0.5) * bulbCount / lightCount) + 1, 1, bulbCount)
        local position = bulbPositions[bulbIndex]
        local color = colors[bulbIndex][1]
        local intensity = colors[bulbIndex][2]
        local light = DynamicLight(self:EntIndex() * 8 + index)

        if light then
            light.pos = position
            light.r = color.r
            light.g = color.g
            light.b = color.b
            light.brightness = 1.5 * intensity
            light.decay = 480
            light.size = 120
            light.dietime = CurTime() + 0.1
        end
    end
end

function ENT:DrawTranslucent()
    self:Draw()
end