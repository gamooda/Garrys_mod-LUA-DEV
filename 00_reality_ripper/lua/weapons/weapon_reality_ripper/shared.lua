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

function SWEP:Initialize()
    self:SetHoldType(self.HoldType)
end

function SWEP:PrimaryAttack()
    self:SetNextPrimaryFire(CurTime() + 0.45)

    if CLIENT then return end

    local owner = self:GetOwner()
    if not IsValid(owner) then return end

    local startPosition = owner:GetShootPos()
    local endPosition = startPosition + owner:GetAimVector() * 160
    local trace = util.TraceLine({
        start = startPosition,
        endpos = endPosition,
        filter = owner,
        mask = MASK_SOLID
    })

    if not trace.Hit or not trace.HitWorld then
        owner:EmitSound("buttons/button10.wav", 45, 90)
        return
    end

    if not RR_BSP or not RR_BSP.Ready then
        if RR_BSP and not RR_BSP.Loading and RR_BSP.Load then
            RR_BSP.Load()
        end

        if not RR_BSP or not RR_BSP.Ready then
            local state = RR_BSP and RR_BSP.LastError
            owner:ChatPrint("Reality Ripper: BSP ещё не готов. Проверь консоль сервера.")
            if SERVER and state then
                ErrorNoHalt("[Reality Ripper] Weapon blocked because BSP is not ready: " .. tostring(state) .. "\\n")
            end
            return
        end
    end

    if RR_BSP.BreakAtTrace(owner, trace, startPosition, endPosition) then
        owner:SetAnimation(PLAYER_ATTACK1)
        owner:ViewPunch(Angle(-1.2, 0, 0))
    else
        owner:EmitSound("buttons/button10.wav", 45, 90)
    end
end

function SWEP:SecondaryAttack()
    self:SetNextSecondaryFire(CurTime() + 0.2)
end
