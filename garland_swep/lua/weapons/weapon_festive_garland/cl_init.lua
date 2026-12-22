include("shared.lua")

SWEP.PrintName = "Новогодняя гирлянда"
SWEP.Slot = 4
SWEP.SlotPos = 5

local modeNames = {
    "ПОСТОЯННОЕ СВЕЧЕНИЕ",
    "ПЕРЕЛИВАНИЕ",
    "БЕГУЩИЕ ОГНИ",
    "МЕРЦАНИЕ"
}

local trajectoryMaterial = Material("cable/blue_elec")
local glowMaterial = Material("sprites/light_glow02_add")

function SWEP:DrawHUD()
    local mode = math.Clamp(self:GetGarlandMode(), 1, 4)
    local width = 210
    local x = ScrW() * 0.5
    local y = ScrH() - 92

    draw.SimpleText("R  ·  " .. modeNames[mode], "DermaDefaultBold", x, y, Color(255, 226, 160), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    draw.SimpleText("ЛКМ — бросить гирлянду    ПКМ — убрать последнюю", "DermaDefault", x, y + 20, Color(235, 235, 235), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)

    if self.Charging then
        local charge = self:GetChargeFraction()
        local barX = x - width * 0.5
        local barY = y - 29
        draw.RoundedBox(4, barX, barY, width, 8, Color(18, 18, 22, 220))
        draw.RoundedBox(4, barX, barY, width * charge, 8, Color(255, 190, 70, 245))
        draw.SimpleText("СИЛА БРОСКА  " .. math.floor(charge * 100) .. "%", "DermaDefaultBold", x, barY - 8, Color(255, 239, 205), TEXT_ALIGN_CENTER, TEXT_ALIGN_BOTTOM)
    end
end

hook.Add("PostDrawTranslucentRenderables", "FestiveGarlandTrajectory", function(depth, skybox)
    if skybox then return end

    local owner = LocalPlayer()
    if not IsValid(owner) then return end

    local weapon = owner:GetActiveWeapon()
    if not IsValid(weapon) or weapon:GetClass() ~= "weapon_festive_garland" or not weapon.Charging then return end

    local startPos = weapon:GetLaunchPosition(owner)
    local velocity = weapon:GetThrowVelocity(owner, weapon:GetChargeFraction())
    local previous = startPos
    local gravity = Vector(0, 0, -600)
    local hitPos

    render.SetMaterial(trajectoryMaterial)

    for step = 1, 80 do
        local time = step * 0.05
        local nextPos = startPos + velocity * time + gravity * (0.5 * time * time)
        local trace = util.TraceLine({
            start = previous,
            endpos = nextPos,
            filter = owner,
            mask = MASK_SOLID
        })

        render.DrawBeam(previous, trace.HitPos, 2.2, 0, 1, Color(255, 220, 130, 220))
        previous = trace.HitPos

        if trace.Hit then
            hitPos = trace.HitPos
            break
        end
    end

    if hitPos then
        render.SetMaterial(glowMaterial)
        render.DrawSprite(hitPos, 18, 18, Color(255, 210, 120, 230))
    end
end)

local hiddenBoneNames = {
    "ValveBiped.Bip01_L_Forearm",
    "ValveBiped.Bip01_R_Forearm",
    "ValveBiped.Bip01_L_Hand",
    "ValveBiped.Bip01_R_Hand"
}

hook.Add("PrePlayerDraw", "FestiveGarlandHideHands", function(owner)
    local weapon = owner:GetActiveWeapon()
    if not IsValid(weapon) or weapon:GetClass() ~= "weapon_festive_garland" then return end

    local saved = {}
    for _, name in ipairs(hiddenBoneNames) do
        local bone = owner:LookupBone(name)
        if bone then
            saved[#saved + 1] = {bone, owner:GetManipulateBoneScale(bone)}
            owner:ManipulateBoneScale(bone, vector_origin)
        end
    end
    owner.FestiveGarlandBoneScales = saved
end)

hook.Add("PostPlayerDraw", "FestiveGarlandRestoreHands", function(owner)
    local saved = owner.FestiveGarlandBoneScales
    if not saved then return end

    for _, item in ipairs(saved) do
        owner:ManipulateBoneScale(item[1], item[2])
    end
    owner.FestiveGarlandBoneScales = nil
end)