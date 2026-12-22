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

function SWEP:SetupDataTables()
    self:NetworkVar("Bool", 0, "PendingRopeStart")
    self:NetworkVar("Entity", 0, "PendingEntity")
    self:NetworkVar("Vector", 0, "PendingOffset")
    self:NetworkVar("Int", 0, "PendingBone")
    self:NetworkVar("Int", 1, "PendingPatternSeed")
end

local function getEndpoint(trace)
    if not trace.Hit or trace.HitSky then return end

    local entity = IsValid(trace.Entity) and trace.Entity or game.GetWorld()
    if not IsValid(entity) or entity:IsPlayer() then return end

    local bone = trace.PhysicsBone or 0
    local normal = trace.HitNormal
    if normal:LengthSqr() < 0.001 then
        normal = Vector(0, 0, 1)
    else
        normal = normal:GetNormalized()
    end

    local position = trace.HitPos + normal * 2.4
    local offset = position

    if not entity:IsWorld() then
        if not util.IsValidPhysicsObject(entity, bone) then return end
        local physics = entity:GetPhysicsObjectNum(bone)
        if not IsValid(physics) then return end
        offset = physics:WorldToLocal(position)
    end

    return {
        entity = entity,
        bone = bone,
        offset = offset
    }
end

function SWEP:ClearPendingStart()
    self:SetPendingRopeStart(false)
    self:SetPendingEntity(NULL)
    self:SetPendingOffset(vector_origin)
    self:SetPendingBone(0)
    self:SetPendingPatternSeed(0)
end

function SWEP:Initialize()
    self:SetHoldType("normal")
    self.NextPlaceTime = 0
    self.NextRemoveTime = 0
    self:ClearPendingStart()
end

function SWEP:DrawWorldModel()
end

function SWEP:PrimaryAttack()
    if not SERVER then return end

    local owner = self:GetOwner()
    if not IsValid(owner) or CurTime() < self.NextPlaceTime then return end

    self.NextPlaceTime = CurTime() + 0.2
    self:SetNextPrimaryFire(CurTime() + 0.2)

    local endpoint = getEndpoint(owner:GetEyeTrace())
    if not endpoint then return end

    if not self:GetPendingRopeStart() then
        self:SetPendingEntity(endpoint.entity)
        self:SetPendingOffset(endpoint.offset)
        self:SetPendingBone(endpoint.bone)
        self:SetPendingPatternSeed(math.random(100000, 2147483000))
        self:SetPendingRopeStart(true)
        owner:EmitSound("buttons/button15.wav", 42, 100)
        return
    end

    local startEntity = self:GetPendingEntity()
    if not IsValid(startEntity) then
        self:ClearPendingStart()
        return
    end

    local owned = 0
    for _, rope in ipairs(ents.FindByClass("sent_festive_garland")) do
        if IsValid(rope) and rope:GetOwnerPlayer() == owner then
            owned = owned + 1
        end
    end

    if owned >= 10 then
        self:ClearPendingStart()
        return
    end

    local rope = ents.Create("sent_festive_garland")
    if not IsValid(rope) then
        self:ClearPendingStart()
        return
    end

    rope:SetOwnerPlayer(owner)
    rope:Spawn()
    rope:Activate()

    local startEndpoint = {
        entity = startEntity,
        bone = self:GetPendingBone(),
        offset = self:GetPendingOffset()
    }

    local endEndpoint = {
        entity = endpoint.entity,
        bone = endpoint.bone,
        offset = endpoint.offset
    }

    local seed = self:GetPendingPatternSeed()
    self:ClearPendingStart()

    if not rope:BuildRope(startEndpoint, endEndpoint, seed, owner) then
        rope:Remove()
        return
    end

    owner:EmitSound("buttons/button14.wav", 46, 100)

    undo.Create("Festive Garland Cord")
    undo.AddEntity(rope)
    undo.SetPlayer(owner)
    undo.Finish("Festive Garland Cord")

    owner:AddCleanup("festive_garlands", rope)
end

function SWEP:SecondaryAttack()
    if not SERVER then return end

    local owner = self:GetOwner()
    if not IsValid(owner) or CurTime() < self.NextRemoveTime then return end

    self.NextRemoveTime = CurTime() + 0.35
    self:SetNextSecondaryFire(CurTime() + 0.35)

    if self:GetPendingRopeStart() then
        self:ClearPendingStart()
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
    if not self:GetPendingRopeStart() then return end

    self:ClearPendingStart()

    local owner = self:GetOwner()
    if IsValid(owner) then
        owner:EmitSound("buttons/button19.wav", 42, 95)
    end
end

function SWEP:Holster()
    if SERVER then
        self:ClearPendingStart()
    end
    return true
end

function SWEP:OnRemove()
    if SERVER then
        self:ClearPendingStart()
    end
end