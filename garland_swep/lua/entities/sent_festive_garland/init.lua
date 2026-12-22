AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")
include("shared.lua")

local nodeCount = 20
local segmentLength = 12

function ENT:Initialize()
    self:SetModel("models/hunter/blocks/cube025x025.mdl")
    self:SetMoveType(MOVETYPE_NONE)
    self:SetSolid(SOLID_NONE)
    self:SetRenderBounds(Vector(-320, -320, -320), Vector(320, 320, 320))
    self.Nodes = {}
end

function ENT:BuildChain(startPos, velocity, owner)
    if not SERVER or not IsValid(owner) then return false end

    local direction = velocity:GetNormalized()
    local side = direction:Cross(Vector(0, 0, 1))
    if side:LengthSqr() < 0.001 then
        side = Vector(0, 1, 0)
    else
        side:Normalize()
    end

    local previous
    local created = {}

    for index = 1, nodeCount do
        local fraction = (index - 1) / (nodeCount - 1)
        local sag = math.sin(fraction * math.pi) * 5
        local curve = side * math.sin(fraction * math.pi * 2) * 2
        local position = startPos + direction * ((index - 1) * segmentLength) + Vector(0, 0, -sag) + curve
        local node = ents.Create("sent_festive_garland_node")

        if not IsValid(node) then
            for _, createdNode in ipairs(created) do
                if IsValid(createdNode) then createdNode:Remove() end
            end
            return false
        end

        node:SetPos(position)
        node:SetAngles(velocity:Angle())
        node:SetGarland(self)
        node:SetOwnerPlayer(owner)
        node:SetNodeIndex(index)
        node:Spawn()
        node:Activate()

        local physics = node:GetPhysicsObject()
        if not IsValid(physics) then
            node:Remove()
            for _, createdNode in ipairs(created) do
                if IsValid(createdNode) then createdNode:Remove() end
            end
            return false
        end

        physics:SetMass(0.35)
        physics:SetDamping(0.12, 0.2)
        physics:EnableGravity(true)
        physics:Wake()
        node:SetPhysicsAttacker(owner, 10)

        if IsValid(previous) then
            local jointPosition = (previous:GetPos() + node:GetPos()) * 0.5
            local jointLocalPosition = node:WorldToLocal(jointPosition)
            local joint = constraint.Ballsocket(previous, node, 0, 0, jointLocalPosition, 0, 0, 1)

            if not IsValid(joint) then
                node:Remove()
                for _, createdNode in ipairs(created) do
                    if IsValid(createdNode) then createdNode:Remove() end
                end
                return false
            end
        end

        local speedScale = 0.97 + fraction * 0.03
        physics:SetVelocity(velocity * speedScale + side * math.sin(fraction * math.pi) * 8)
        physics:AddAngleVelocity(VectorRand() * 10)
        created[#created + 1] = node
        previous = node
    end

    self.Nodes = created
    return #created == nodeCount
end

function ENT:OnRemove()
    for _, node in ipairs(ents.FindByClass("sent_festive_garland_node")) do
        if IsValid(node) and node:GetGarland() == self then
            node:Remove()
        end
    end
end