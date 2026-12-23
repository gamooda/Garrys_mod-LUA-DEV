AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")
include("shared.lua")

function ENT:Initialize()
    self:SetModel("models/props_debris/concrete_chunk05g.mdl")

    local size = math.Clamp(self:GetNW2Float("RRSize", 28), 16, 36)
    local half = size * 0.5

    self:PhysicsInitBox(Vector(-half, -half, -half), Vector(half, half, half))
    self:SetMoveType(MOVETYPE_VPHYSICS)
    self:SetSolid(SOLID_VPHYSICS)
    self:SetCollisionGroup(COLLISION_GROUP_DEBRIS)
    self:DrawShadow(true)

    local physics = self:GetPhysicsObject()

    if IsValid(physics) then
        physics:SetMass(12)
        physics:Wake()
    end
end