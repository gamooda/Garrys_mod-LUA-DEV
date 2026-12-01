function EFFECT:Init(data)
    self.Ent = data:GetEntity()
    local light = DynamicLight(self.Ent:EntIndex())
    if light and IsValid(self.Ent) then
        light.Pos = self.Ent:GetPos()
        light.r = 255
        light.g = 93
        light.b = 0
        light.Brightness = math.random(0, 1)
        light.Decay = math.random(512, 1024)
        light.Size = math.random(128, 256)
        light.DieTime = CurTime() + 0.1
    end
end

function EFFECT:Think()
    return false
end

function EFFECT:Render()
    return false
end