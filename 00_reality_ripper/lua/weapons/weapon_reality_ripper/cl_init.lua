include("shared.lua")

language.Add("weapon_reality_ripper", "Разломщик реальности")

function SWEP:DrawHUD()
    local owner = LocalPlayer()
    if not IsValid(owner) then return end

    local trace = owner:GetEyeTrace()

    if not trace.Hit or not trace.HitWorld then return end
    if owner:GetShootPos():Distance(trace.HitPos) > 160 then return end

    local x = ScrW() * 0.5
    local y = ScrH() * 0.5 + 34

    draw.SimpleTextOutlined("WORLD BSP", "DermaDefaultBold", x, y, Color(205, 155, 255), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER, 1, Color(8, 8, 12, 230))
    draw.SimpleTextOutlined("ЛКМ — ВЫРВАТЬ ФРАГМЕНТ", "DermaDefault", x, y + 16, Color(230, 225, 240), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER, 1, Color(8, 8, 12, 230))
end
