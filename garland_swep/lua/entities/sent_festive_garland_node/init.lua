AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")
include("shared.lua")

function ENT:Initialize()
    self:SetModel("models/hunter/misc/sphere025x025.mdl")
    self:PhysicsInitSphere(2.8, "rubber")
    self:SetMoveType(MOVETYPE_VPHYSICS)
    self:SetSolid(SOLID_VPHYSICS)
    self:SetCollisionGroup(COLLISION_GROUP_DEBRIS)
    self:SetNoDraw(true)
    self:DrawShadow(false)

    local physics = self:GetPhysicsObject()
    if IsValid(physics) then
        physics:SetMass(0.3)
        physics:SetDamping(0.35, 0.9)
        physics:SetMaterial("rubber")
        physics:EnableGravity(true)
        physics:Wake()
    end
end

function ENT:Think()
    if not IsValid(self:GetGarland()) then
        self:Remove()
        return
    end

    self:NextThink(CurTime() + 1)
    return true
end