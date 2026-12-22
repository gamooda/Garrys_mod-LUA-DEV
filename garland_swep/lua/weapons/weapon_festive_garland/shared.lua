SWEP.Base = "weapon_base"
SWEP.PrintName = "Новогодняя гирлянда"
SWEP.Category = "Others"
SWEP.Spawnable = true
SWEP.AdminOnly = false
SWEP.UseHands = false
SWEP.ViewModel = ""
SWEP.WorldModel = ""
SWEP.DrawViewModel = false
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

local modeNames = {
    "Постоянное свечение",
    "Плавное переливание",
    "Бегущие огни",
    "Мерцание"
}

function SWEP:SetupDataTables()
    self:NetworkVar("Int", 0, "GarlandMode")
end

function SWEP:Initialize()
    self:SetHoldType("normal")
    if SERVER and self:GetGarlandMode() == 0 then
        self:SetGarlandMode(1)
    end
    self.Charging = false
end

function SWEP:DrawWorldModel()
end

function SWEP:GetChargeFraction()
    return math.Clamp((CurTime() - (self.ChargeStart or CurTime())) / 1.25, 0, 1)
end

function SWEP:GetLaunchPosition(owner)
    return owner:GetShootPos() + owner:GetAimVector() * 12 + owner:GetRight() * 6 - owner:GetUp() * 4
end

function SWEP:GetThrowVelocity(owner, charge)
    local speed = Lerp(charge, 560, 1380)
    local lift = Lerp(charge, 55, 125)
    return owner:GetAimVector() * speed + Vector(0, 0, lift)
end

function SWEP:LaunchGarland(charge)
    if not SERVER then return end

    local owner = self:GetOwner()
    if not IsValid(owner) then return end

    local owned = {}
    for _, cable in ipairs(ents.FindByClass("sent_festive_garland")) do
        if IsValid(cable) and cable:GetOwnerPlayer() == owner then
            owned[#owned + 1] = cable
        end
    end

    if #owned >= 12 then
        owner:PrintMessage(HUD_PRINTCENTER, "Лимит гирлянд: 12")
        return
    end

    local startPos = self:GetLaunchPosition(owner)
    local velocity = self:GetThrowVelocity(owner, charge)
    local projectile = ents.Create("garland_projectile")
    if not IsValid(projectile) then return end

    projectile:SetPos(startPos)
    projectile:SetAngles(velocity:Angle())
    projectile:Spawn()
    projectile:Activate()
    projectile:SetThrower(owner)

    local cable = ents.Create("sent_festive_garland")
    if not IsValid(cable) then
        projectile:Remove()
        return
    end

    cable:SetPos(startPos)
    cable:Spawn()
    cable:Activate()
    cable:SetStartEntity(owner)
    cable:SetStartOffset(owner:WorldToLocal(startPos))
    cable:SetEndEntity(projectile)
    cable:SetEndOffset(vector_origin)
    cable:SetOwnerPlayer(owner)
    cable:SetFlightEntity(projectile)
    cable:SetMode(math.Clamp(self:GetGarlandMode(), 1, 4))
    cable:SetNWFloat("RestLength", 0)

    projectile:SetCable(cable)

    local physics = projectile:GetPhysicsObject()
    if IsValid(physics) then
        physics:SetMass(1)
        physics:SetDamping(0.02, 0)
        physics:EnableGravity(true)
        physics:SetVelocity(velocity)
        physics:Wake()
    end

    owner:EmitSound("weapons/slam/throw.wav", 68, math.random(96, 104))
    self:SetNextPrimaryFire(CurTime() + 0.4)
    self.NextThrowAllowed = CurTime() + 0.4
end

function SWEP:Think()
    local owner = self:GetOwner()
    if not IsValid(owner) then return end

    local canStart = CurTime() >= (self.NextThrowAllowed or 0) and CurTime() >= self:GetNextPrimaryFire()

    if owner:KeyPressed(IN_ATTACK) and canStart then
        self.ChargeStart = CurTime()
        self.Charging = true
        if SERVER then
            owner:EmitSound("ambient/machines/thumper_dust.wav", 45, 115)
        end
    elseif owner:KeyDown(IN_ATTACK) and not self.Charging and canStart then
        self.ChargeStart = CurTime()
        self.Charging = true
    end

    if self.Charging and (owner:KeyReleased(IN_ATTACK) or not owner:KeyDown(IN_ATTACK)) then
        local charge = self:GetChargeFraction()
        self.Charging = false
        self.NextThrowAllowed = CurTime() + 0.4
        if SERVER then
            self:LaunchGarland(charge)
        end
    end
end

function SWEP:PrimaryAttack()
end

function SWEP:SecondaryAttack()
    if not SERVER then return end

    local owner = self:GetOwner()
    if not IsValid(owner) then return end
    if CurTime() < (self.NextRemoveTime or 0) then return end

    self.NextRemoveTime = CurTime() + 0.35
    self:SetNextSecondaryFire(CurTime() + 0.35)

    local newest
    for _, cable in ipairs(ents.FindByClass("sent_festive_garland")) do
        if IsValid(cable) and cable:GetOwnerPlayer() == owner then
            if not IsValid(newest) or cable:GetCreationTime() > newest:GetCreationTime() then
                newest = cable
            end
        end
    end

    if IsValid(newest) then
        newest:Remove()
        owner:PrintMessage(HUD_PRINTCENTER, "Последняя гирлянда удалена")
        owner:EmitSound("buttons/button19.wav", 55, 100)
    else
        owner:PrintMessage(HUD_PRINTCENTER, "Установленных гирлянд нет")
    end
end

function SWEP:Reload()
    if CurTime() < (self.NextModeChange or 0) then return end
    self.NextModeChange = CurTime() + 0.45

    if not SERVER then return end

    local owner = self:GetOwner()
    if not IsValid(owner) then return end

    local mode = self:GetGarlandMode() % 4 + 1
    self:SetGarlandMode(mode)

    for _, cable in ipairs(ents.FindByClass("sent_festive_garland")) do
        if IsValid(cable) and cable:GetOwnerPlayer() == owner then
            cable:SetMode(mode)
        end
    end

    owner:EmitSound("buttons/lightswitch2.wav", 55, 105)
    owner:PrintMessage(HUD_PRINTCENTER, "Режим гирлянды: " .. modeNames[mode])
end

function SWEP:Holster()
    self.Charging = false
    return true
end

function SWEP:OnRemove()
    self.Charging = false
end