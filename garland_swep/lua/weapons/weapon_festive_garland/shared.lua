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
    self:NetworkVar("Int", 0, "GarlandMode")
end

function SWEP:Initialize()
    self:SetHoldType("normal")
    self.Charging = false
    self.NextThrowAllowed = 0
    self.NextModeChange = 0
    self.NextRemoveTime = 0

    if SERVER then
        self:SetGarlandMode(1)
    end
end

function SWEP:DrawWorldModel()
end

function SWEP:GetChargeFraction()
    return math.Clamp((CurTime() - (self.ChargeStart or CurTime())) / 1.5, 0, 1)
end

function SWEP:GetLaunchPosition(owner)
    return owner:GetShootPos() + owner:GetAimVector() * 14 + owner:GetRight() * 5 - owner:GetUp() * 5
end

function SWEP:GetThrowVelocity(owner, charge)
    local speed = Lerp(charge, 620, 1220)
    local lift = Lerp(charge, 105, 190)
    return owner:GetAimVector() * speed + Vector(0, 0, lift)
end

function SWEP:LaunchGarland(charge)
    if not SERVER then return end

    local owner = self:GetOwner()
    if not IsValid(owner) then return end

    local owned = {}
    for _, garland in ipairs(ents.FindByClass("sent_festive_garland")) do
        if IsValid(garland) and garland:GetOwnerPlayer() == owner then
            owned[#owned + 1] = garland
        end
    end

    if #owned >= 12 then return end

    local startPos = self:GetLaunchPosition(owner)
    local velocity = self:GetThrowVelocity(owner, charge)
    local garland = ents.Create("sent_festive_garland")
    if not IsValid(garland) then return end

    garland:SetPos(startPos)
    garland:SetOwnerPlayer(owner)
    garland:SetMode(math.Clamp(self:GetGarlandMode(), 1, 4))
    garland:Spawn()
    garland:Activate()

    if not garland:BuildChain(startPos, velocity, owner) then
        garland:Remove()
        return
    end

    owner:EmitSound("weapons/slam/throw.wav", 64, math.random(96, 104))
    self:SetNextPrimaryFire(CurTime() + 0.55)
    self.NextThrowAllowed = CurTime() + 0.55
end

function SWEP:Think()
    if not SERVER then return end

    local owner = self:GetOwner()
    if not IsValid(owner) then return end

    if not self.Charging and owner:KeyPressed(IN_ATTACK) and CurTime() >= self.NextThrowAllowed then
        self.ChargeStart = CurTime()
        self.Charging = true
    end

    if self.Charging and (owner:KeyReleased(IN_ATTACK) or not owner:KeyDown(IN_ATTACK)) then
        local charge = self:GetChargeFraction()
        self.Charging = false
        self:LaunchGarland(charge)
    end
end

function SWEP:PrimaryAttack()
end

function SWEP:SecondaryAttack()
    if not SERVER then return end

    local owner = self:GetOwner()
    if not IsValid(owner) or CurTime() < self.NextRemoveTime then return end

    self.NextRemoveTime = CurTime() + 0.35
    self:SetNextSecondaryFire(CurTime() + 0.35)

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
        owner:EmitSound("buttons/button19.wav", 48, 100)
    end
end

function SWEP:Reload()
    if not SERVER or CurTime() < self.NextModeChange then return end

    local owner = self:GetOwner()
    if not IsValid(owner) then return end

    self.NextModeChange = CurTime() + 0.45
    local mode = self:GetGarlandMode() % 4 + 1
    self:SetGarlandMode(mode)

    for _, garland in ipairs(ents.FindByClass("sent_festive_garland")) do
        if IsValid(garland) and garland:GetOwnerPlayer() == owner then
            garland:SetMode(mode)
        end
    end

    owner:EmitSound("buttons/lightswitch2.wav", 42, 100)
end

function SWEP:Holster()
    self.Charging = false
    return true
end

function SWEP:OnRemove()
    self.Charging = false
end