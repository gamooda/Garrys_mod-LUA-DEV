include("shared.lua")

function ENT:Initialize()
    self:DrawShadow(false)
    self:SetNextClientThink(CurTime())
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
    self.NextNodeScan = CurTime() + 0.15
    return nodes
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
        local padding = Vector(24, 24, 24)
        self:SetRenderBounds(minimum - padding, maximum + padding)
    end

    self:SetNextClientThink(CurTime() + 0.1)
    return true
end

local ropeMaterial = Material("cable/cable2")
local ropeColor = Color(25, 35, 25, 255)

function ENT:Draw()
    local nodes = self:GetGarlandNodes()
    if #nodes < 2 then return end

    render.SetMaterial(ropeMaterial)
    render.StartBeam(#nodes)

    local textureCoordinate = 0
    local previousPosition

    for index, node in ipairs(nodes) do
        if IsValid(node) then
            local position = node:GetPos()
            if previousPosition then
                textureCoordinate = textureCoordinate + previousPosition:Distance(position) / 12
            end

            render.AddBeam(position, 1.2, textureCoordinate, ropeColor)
            previousPosition = position
        end
    end

    render.EndBeam()
end

function ENT:DrawTranslucent()
    self:Draw()
end