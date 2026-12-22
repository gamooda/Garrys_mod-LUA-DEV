AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")
include("shared.lua")

function ENT:Initialize()
    self:SetModel("models/hunter/blocks/cube025x025.mdl")
    self:SetMoveType(MOVETYPE_NONE)
    self:SetSolid(SOLID_NONE)
    self:SetCollisionGroup(COLLISION_GROUP_IN_VEHICLE)
    self:SetRenderMode(RENDERMODE_TRANSALPHA)
    self:SetColor(Color(255, 255, 255, 0))
    self:SetNWFloat("RestLength", 0)
end

function ENT:Think()
    if not IsValid(self:GetStartEntity()) or not IsValid(self:GetEndEntity()) then
        self:Remove()
        return
    end

    self:NextThink(CurTime() + 0.25)
    return true
end

function ENT:OnRemove()
    local projectile = self:GetFlightEntity()
    if IsValid(projectile) then
        projectile:SetCable(NULL)
        projectile:Remove()
    end
end