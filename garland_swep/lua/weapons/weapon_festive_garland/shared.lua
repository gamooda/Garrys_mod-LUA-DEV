SWEP.Base = "weapon_base"
SWEP.PrintName = "Новогодняя гирлянда"
SWEP.Category = "#spawnmenu.category.other"
SWEP.Spawnable = true
SWEP.AdminOnly = false
SWEP.UseHands = false
SWEP.ViewModel = ""
SWEP.WorldModel = ""
SWEP.DrawViewModel = false
SWEP.DrawWorldModel = false
SWEP.DrawAmmo = false
SWEP.DrawCrosshair = false
SWEP.HoldType = "normal"
SWEP.Slot = 4
SWEP.SlotPos = 5
SWEP.Primary.ClipSize = -1
SWEP.Primary.DefaultClip = -1
SWEP.Primary.Automatic = false
SWEP.Primary.Ammo = "none"
SWEP.Secondary.ClipSize = -1
SWEP.Secondary.DefaultClip = -1
SWEP.Secondary.Automatic = false
SWEP.Secondary.Ammo = "none"

local function getEndpoint(trace)
    if not trace.Hit or trace.HitSky then return end

    local entity = IsValid(trace.Entity) and trace.Entity or game.GetWorld()
    if not IsValid(entity) or entity:IsPlayer() then return end

    local bone = trace.PhysicsBone or 0
    if not util.IsValidPhysicsObject(entity, bone) then return end

    local physics = entity:GetPhysicsObjectNum(bone)
    if not IsValid(physics) then return end

    local normal = trace.HitNormal
    if normal:LengthSqr() < 0.001 then
        normal = Vector(0, 0, 1)
    else
        normal = normal:GetNormalized()
    end

    local hitPosition = trace.HitPos
    local nodePosition = hitPosition + normal * 3.2

    return {
        entity = entity,
        bone = bone,
        worldPosition = nodePosition,
        worldHitPosition = hitPosition,
        localPosition = entity:IsWorld() and nodePosition or physics:WorldToLocal(nodePosition),
        localHitPosition = entity:IsWorld() and hitPosition or physics:WorldToLocal(hitPosition)
    }
end

local function getEndpointPositions(endpoint)
    if not endpoint or not IsValid(endpoint.entity) then return end

    if endpoint.entity:IsWorld() then
        return endpoint.worldPosition, endpoint.worldHitPosition
    end

    local physics = endpoint.entity:GetPhysicsObjectNum(endpoint.bone)
    if not IsValid(physics) then return end

    return physics:LocalToWorld(endpoint.localPosition), physics:LocalToWorld(endpoint.localHitPosition)
end

function SWEP:Initialize()
    self:SetHoldType("normal")
    self.NextPlaceTime = 0
    self.NextRemoveTime = 0
    self.PendingStart = nil
end

function SWEP:DrawWorldModel()
end

function SWEP:PrimaryAttack()
    if not SERVER then return end

    local owner = self:GetOwner()
    if not IsValid(owner) or CurTime() < self.NextPlaceTime then return end

    self.NextPlaceTime = CurTime() + 0.25
    self:SetNextPrimaryFire(CurTime() + 0.25)

    local endpoint = getEndpoint(owner:GetEyeTrace())
    if not endpoint then return end

    if not self.PendingStart then
        self.PendingStart = endpoint
        owner:EmitSound("buttons/button15.wav", 42, 100)
        return
    end

    local startPosition = getEndpointPositions(self.PendingStart)
    local endPosition = getEndpointPositions(endpoint)

    if not startPosition or not endPosition then
        self.PendingStart = nil
        return
    end

    if startPosition:Distance(endPosition) < 28 then return end

    local owned = 0
    for _, rope in ipairs(ents.FindByClass("sent_festive_garland")) do
        if IsValid(rope) and rope:GetOwnerPlayer() == owner then
            owned = owned + 1
        end
    end

    if owned >= 8 then
        self.PendingStart = nil
        return
    end

    local rope = ents.Create("sent_festive_garland")
    if not IsValid(rope) then
        self.PendingStart = nil
        return
    end

    rope:SetPos((startPosition + endPosition) * 0.5)
    rope:SetOwnerPlayer(owner)
    rope:Spawn()
    rope:Activate()

    local created = rope:BuildChain(self.PendingStart, endpoint, owner)
    self.PendingStart = nil

    if not created then
        rope:Remove()
        return
    end

    owner:EmitSound("buttons/button14.wav", 46, 100)

    undo.Create("Festive Garland Rope")
    undo.AddEntity(rope)
    undo.SetPlayer(owner)
    undo.Finish("Festive Garland Rope")

    owner:AddCleanup("festive_garlands", rope)
end

function SWEP:SecondaryAttack()
    if not SERVER then return end

    local owner = self:GetOwner()
    if not IsValid(owner) or CurTime() < self.NextRemoveTime then return end

    self.NextRemoveTime = CurTime() + 0.35
    self:SetNextSecondaryFire(CurTime() + 0.35)

    if self.PendingStart then
        self.PendingStart = nil
        owner:EmitSound("buttons/button19.wav", 42, 95)
        return
    end

    local newest

    for _, rope in ipairs(ents.FindByClass("sent_festive_garland")) do
        if IsValid(rope) and rope:GetOwnerPlayer() == owner then
            if not IsValid(newest) or rope:GetCreationTime() > newest:GetCreationTime() then
                newest = rope
            end
        end
    end

    if IsValid(newest) then
        newest:Remove()
        owner:EmitSound("buttons/button19.wav", 42, 100)
    end
end

function SWEP:Reload()
    if not SERVER then return end

    if self.PendingStart then
        self.PendingStart = nil
        local owner = self:GetOwner()
        if IsValid(owner) then
            owner:EmitSound("buttons/button19.wav", 42, 95)
        end
    end
end

function SWEP:Holster()
    self.PendingStart = nil
    return true
end

function SWEP:OnRemove()
    self.PendingStart = nil
end