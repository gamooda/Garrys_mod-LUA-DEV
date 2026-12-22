include("shared.lua")

local socketMaterial = Material("models/debug/debugwhite")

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
        local padding = Vector(48, 48, 48)
        self:SetRenderBounds(minimum - padding, maximum + padding)
    end

    self:SetNextClientThink(CurTime() + 0.1)
    return true
end

local wireMaterial = Material("cable/cable2")
local glowMaterial = Material("sprites/light_glow02_add")
local coreMaterial = Material("sprites/light_glow02_add")

local bulbPalette = {
    Color(255, 35, 45),
    Color(55, 255, 85),
    Color(55, 125, 255),
    Color(255, 220, 45),
    Color(210, 65, 255)
}

local function catmullRom(p0, p1, p2, p3, t)
    local t2 = t * t
    local t3 = t2 * t
    return (p1 * 2 + (p2 - p0) * t + (p0 * 2 - p1 * 5 + p2 * 4 - p3) * t2 + (-p0 + p1 * 3 - p2 * 3 + p3) * t3) * 0.5
end

local function getBulbColor(index, count, mode, time)
    local base = bulbPalette[(index - 1) % #bulbPalette + 1]
    local intensity = 1

    if mode == 2 then
        base = HSVToColor((time * 48 + index * 19) % 360, 0.95, 1)
    elseif mode == 3 then
        local runner = math.floor(time * 10) % count + 1
        local difference = math.abs(index - runner)
        difference = math.min(difference, count - difference)
        intensity = difference == 0 and 1 or difference == 1 and 0.62 or 0.14
    elseif mode == 4 then
        intensity = 0.3 + 0.7 * (0.5 + 0.5 * math.sin(time * 8 + index * 2.1))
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
        local previous = nodes[math.max(1, index - 1)]:GetPos()
        local first = nodes[index]:GetPos()
        local second = nodes[index + 1]:GetPos()
        local following = nodes[math.min(#nodes, index + 2)]:GetPos()
        local lastPosition = first

        for sample = 1, 6 do
            local fraction = sample / 6
            local position = catmullRom(previous, first, second, following, fraction)
            render.DrawBeam(lastPosition, position, 1.35, 0, 1, Color(24, 22, 20, 255))
            lastPosition = position
        end
    end

    local bulbPositions = {}

    for index = 1, #nodes do
        local node = nodes[index]
        if IsValid(node) then
            bulbPositions[#bulbPositions + 1] = node:GetPos() + Vector(0, 0, 2)

            local nextNode = nodes[index + 1]
            if IsValid(nextNode) then
                bulbPositions[#bulbPositions + 1] = LerpVector(0.5, node:GetPos(), nextNode:GetPos()) + Vector(0, 0, 2)
            end
        end
    end

    local mode = math.Clamp(self:GetMode(), 1, 4)
    local time = CurTime()
    local bulbCount = #bulbPositions
    local colors = {}

    render.SetMaterial(glowMaterial)

    for index, position in ipairs(bulbPositions) do
        local color, intensity = getBulbColor(index, bulbCount, mode, time)
        colors[index] = {color, intensity}
        render.SetMaterial(socketMaterial)
        render.DrawSphere(position - Vector(0, 0, 2), 2, 6, 6, Color(28, 25, 22, 255))
        render.SetMaterial(glowMaterial)
        render.DrawSprite(position, 14, 14, Color(color.r, color.g, color.b, 125))
        render.DrawSprite(position, 7, 7, color)
        render.SetMaterial(coreMaterial)
        render.DrawSprite(position, 3, 3, Color(255, 255, 245, math.floor(230 * intensity)))
        render.SetMaterial(glowMaterial)
    end

    local lightCount = math.min(7, bulbCount)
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
            light.brightness = 1.25 * intensity
            light.decay = 620
            light.size = 190 * math.max(0.25, intensity)
            light.dietime = CurTime() + 0.1
        end
    end
end

function ENT:DrawTranslucent()
    self:Draw()
end