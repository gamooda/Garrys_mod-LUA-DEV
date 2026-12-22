AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")
include("shared.lua")

function ENT:Initialize()
    self:SetModel("models/hunter/misc/sphere025x025.mdl")
    self:PhysicsInitSphere(3, "metal_bouncy")
    self:SetMoveType(MOVETYPE_VPHYSICS)
    self:SetSolid(SOLID_VPHYSICS)
    self:SetCollisionGroup(COLLISION_GROUP_PROJECTILE)
    self:SetTrigger(false)
    self:SetUseType(SIMPLE_USE)

    local physics = self:GetPhysicsObject()
    if IsValid(physics) then
        physics:SetMass(1)
        physics:SetDamping(0.02, 0)
        physics:EnableGravity(true)
        physics:Wake()
    end

    self.RemoveAt = CurTime() + 14
    self.Attached = false
end

function ENT:PhysicsCollide(data, physics)
    if self.Attached then return end

    local thrower = self:GetThrower()
    if IsValid(thrower) and data.HitEntity == thrower then return end

    self.Attached = true

    local cable = self:GetCable()
    if data.HitSky then
        if IsValid(cable) then
            cable:SetFlightEntity(NULL)
            cable:Remove()
        end
        self:SetCable(NULL)
        self:Remove()
        return
    end

    if not IsValid(cable) then
        self:Remove()
        return
    end

    local target = data.HitEntity
    if not IsValid(target) then
        target = game.GetWorld()
    end

    if not IsValid(target) then
        cable:Remove()
        self:SetCable(NULL)
        self:Remove()
        return
    end

    local hitPos = data.HitPos
    local offset = target:IsWorld() and hitPos or target:WorldToLocal(hitPos)

    cable:SetEndEntity(target)
    cable:SetEndOffset(offset)
    cable:SetFlightEntity(NULL)

    local startPos = cable:GetAnchorPosition(true)
    local length = startPos:Distance(hitPos)
    cable:SetNWFloat("RestLength", math.max(length + 55, length * 1.14))

    if IsValid(thrower) then
        thrower:EmitSound("buttons/button14.wav", 62, math.random(105, 115))
        thrower:PrintMessage(HUD_PRINTCENTER, "Гирлянда закреплена")
    end

    self:SetCable(NULL)
    self:Remove()
end

function ENT:Think()
    if CurTime() >= self.RemoveAt then
        self:Remove()
        return
    end

    self:NextThink(CurTime() + 0.2)
    return true
end

function ENT:OnRemove()
    local cable = self:GetCable()
    if IsValid(cable) then
        cable:SetFlightEntity(NULL)
        cable:Remove()
    end
end