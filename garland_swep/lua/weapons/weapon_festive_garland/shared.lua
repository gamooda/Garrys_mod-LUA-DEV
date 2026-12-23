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
SWEP.HoldType = "grenade"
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

function SWEP:Initialize()
    self:SetHoldType("grenade")
    self.NextThrowTime = 0
    self.NextRemoveTime = 0
end

function SWEP:DrawWorldModel()
end

local function countOwnedGarlands(owner)
    local count = 0

    for _, garland in ipairs(ents.FindByClass("sent_festive_garland")) do
        if IsValid(garland) and garland:GetOwnerPlayer() == owner then
            count = count + 1
        end
    end

    return count
end

function SWEP:PrimaryAttack()
    if not SERVER then return end

    local owner = self:GetOwner()
    if not IsValid(owner) or CurTime() < self.NextThrowTime then return end

    self.NextThrowTime = CurTime() + 0.45
    self:SetNextPrimaryFire(CurTime() + 0.45)

    if countOwnedGarlands(owner) >= 10 then return end

    local aim = owner:GetAimVector():GetNormalized()
    local origin = owner:GetShootPos() + aim * 13 + owner:GetRight() * 7 - owner:GetUp() * 8
    local garland = ents.Create("sent_festive_garland")

    if not IsValid(garland) then return end

    garland:SetOwnerPlayer(owner)
    garland:Spawn()
    garland:Activate()

    if not garland:StartThrow(origin, aim, owner:GetVelocity(), owner) then
        garland:Remove()
        return
    end

    owner:SetAnimation(PLAYER_ATTACK1)
    owner:EmitSound("weapons/slam/throw.wav", 62, math.random(94, 106))
    owner:ViewPunch(Angle(-1.1, 0, 0))

    undo.Create("Новогодняя гирлянда")
    undo.AddEntity(garland)
    undo.SetPlayer(owner)
    undo.Finish("Новогодняя гирлянда")

    owner:AddCleanup("festive_garlands", garland)
end

function SWEP:SecondaryAttack()
    if not SERVER then return end

    local owner = self:GetOwner()
    if not IsValid(owner) or CurTime() < self.NextRemoveTime then return end

    self.NextRemoveTime = CurTime() + 0.3
    self:SetNextSecondaryFire(CurTime() + 0.3)

    local newest

    for _, garland in ipairs(ents.FindByClass("sent_festive_garland")) do
        if IsValid(garland) and garland:GetOwnerPlayer() == owner then
            if not IsValid(newest) or garland:GetCreationTime() > newest:GetCreationTime() then
                newest = garland
            end
        end
    end

    if IsValid(newest) then
        newest:Remove()
        owner:EmitSound("buttons/button19.wav", 42, 100)
    end
end