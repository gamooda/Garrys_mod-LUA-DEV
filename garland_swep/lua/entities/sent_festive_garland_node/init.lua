AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")
include("shared.lua")

function ENT:Initialize()
    self:SetModel("models/hunter/misc/sphere025x025.mdl")
    self:PhysicsInitSphere(3, "metal_bouncy")
    self:SetMoveType(MOVETYPE_VPHYSICS)
    self:SetSolid(SOLID_VPHYSICS)
    self:SetCollisionGroup(COLLISION_GROUP_DEBRIS)
    self:SetRenderMode(RENDERMODE_TRANSALPHA)
    self:SetColor(Color(255, 255, 255, 0))
    self:SetUseType(SIMPLE_USE)

    local physics = self:GetPhysicsObject()
    if IsValid(physics) then
        physics:SetMass(0.35)
        physics:SetDamping(0.12, 0.2)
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