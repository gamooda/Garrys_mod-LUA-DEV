SWEP.Base = "weapon_base"
SWEP.PrintName = "Разломщик реальности"
SWEP.Category = "Garry's Mod LUA Developer"
SWEP.Spawnable = true
SWEP.AdminOnly = false
SWEP.UseHands = true
SWEP.ViewModel = "models/weapons/c_physcannon.mdl"
SWEP.WorldModel = "models/weapons/w_physics.mdl"
SWEP.DrawViewModel = true
SWEP.DrawWorldModel = true
SWEP.DrawAmmo = false
SWEP.DrawCrosshair = false
SWEP.HoldType = "physgun"
SWEP.Slot = 4
SWEP.SlotPos = 1
SWEP.Primary = {
    ClipSize = -1,
    DefaultClip = -1,
    Automatic = false,
    Ammo = "none"
}
SWEP.Secondary = {
    ClipSize = -1,
    DefaultClip = -1,
    Automatic = false,
    Ammo = "none"
}

local MAX_RANGE = 145
local MAX_PROP_SIZE = 190
local DEBRIS_MODEL = "models/props_debris/concrete_chunk05g.mdl"

local function createImpactEffect(position, normal)
    local effect = EffectData()
    effect:SetOrigin(position)
    effect:SetNormal(normal)
    util.Effect("Sparks", effect, true, true)
end

local function createDebris(owner, target, position, normal)
    local material = target:GetMaterial()
    local color = target:GetColor()
    local skin = target:GetSkin()
    local created = 0

    for i = 1, 10 do
        local fragment = ents.Create("prop_physics")

        if IsValid(fragment) then
            fragment:SetModel(DEBRIS_MODEL)

            if material and material ~= "" then
                fragment:SetMaterial(material)
            end

            fragment:SetColor(color)
            fragment:SetSkin(skin)
            fragment:SetModelScale(math.Rand(0.55, 0.95), 0)
            fragment:SetPos(position + normal * math.Rand(5, 15) + VectorRand() * math.Rand(3, 18))
            fragment:SetAngles(AngleRand())
            fragment:SetCollisionGroup(COLLISION_GROUP_DEBRIS)
            fragment:Spawn()
            fragment:Activate()

            local physics = fragment:GetPhysicsObject()
            if IsValid(physics) then
                physics:SetMass(math.Rand(3, 8))
                physics:Wake()
                physics:ApplyForceCenter(normal * math.Rand(900, 1900) + VectorRand() * math.Rand(500, 1100) + owner:GetVelocity() * 0.35)
                physics:AddAngleVelocity(VectorRand() * math.Rand(80, 220))
            end

            owner:AddCleanup("reality_ripper", fragment)

            timer.Simple(math.Rand(9, 13), function()
                if IsValid(fragment) then
                    fragment:Remove()
                end
            end)

            created = created + 1
        end
    end

    return created
end

function SWEP:Initialize()
    self:SetHoldType(self.HoldType)
end

function SWEP:PrimaryAttack()
    self:SetNextPrimaryFire(CurTime() + 0.85)

    if CLIENT then return end

    local owner = self:GetOwner()
    if not IsValid(owner) then return end

    local startPosition = owner:GetShootPos()
    local endPosition = startPosition + owner:GetAimVector() * MAX_RANGE
    local trace = util.TraceLine({
        start = startPosition,
        endpos = endPosition,
        filter = owner,
        mask = MASK_SHOT
    })

    if not trace.Hit or trace.HitSky or startPosition:Distance(trace.HitPos) > MAX_RANGE then return end

    owner:SetAnimation(PLAYER_ATTACK1)
    createImpactEffect(trace.HitPos, trace.HitNormal)

    if trace.HitWorld then
        owner:EmitSound("buttons/button10.wav", 48, 90)
        return
    end

    local target = trace.Entity
    if not IsValid(target) then return end

    local class = target:GetClass()

    if class == "func_breakable" then
        target:Fire("Break", "", 0, owner, owner)
        owner:EmitSound("physics/concrete/concrete_break2.wav", 78, math.random(94, 106))
        return
    end

    if class == "func_breakable_surf" then
        target:Fire("Shatter", "", 0, owner, owner)
        owner:EmitSound("physics/glass/glass_largesheet_break1.wav", 78, math.random(94, 106))
        return
    end

    if class ~= "prop_physics" and class ~= "prop_physics_multiplayer" then
        owner:EmitSound("buttons/button10.wav", 48, 90)
        return
    end

    local physics = target:GetPhysicsObject()
    if not IsValid(physics) then return end

    local mins = target:OBBMins()
    local maxs = target:OBBMaxs()
    local size = maxs - mins
    local largest = math.max(math.abs(size.x), math.abs(size.y), math.abs(size.z))

    if largest > MAX_PROP_SIZE then
        owner:EmitSound("buttons/button10.wav", 48, 90)
        return
    end

    local debrisCount = createDebris(owner, target, trace.HitPos, trace.HitNormal)
    if debrisCount == 0 then return end

    sound.Play("physics/concrete/concrete_break2.wav", trace.HitPos, 82, math.random(92, 108), 1)
    target:Remove()
end

function SWEP:SecondaryAttack()
    self:SetNextSecondaryFire(CurTime() + 0.2)
end
