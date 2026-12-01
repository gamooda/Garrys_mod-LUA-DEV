local flickering_fire = CreateClientConVar("cl_flickering_fire", "1")
hook.Add("Tick", "MModFlickeringFire", function()
    if not flickering_fire:GetBool() then return end
    for _, ent in pairs(ents.GetAll()) do
        if ent:IsOnFire() or ent:GetClass() == "_firesmoke" then
            local effectdata = EffectData()
            effectdata:SetEntity(ent)
            util.Effect("mmod_flickering_fire", effectdata, true, true)
        end
    end
end)