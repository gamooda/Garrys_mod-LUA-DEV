include("shared.lua")

function ENT:Draw()
    if not self.RRMeshGroups then
        self:DrawModel()
        return
    end

    local matrix = Matrix()
    matrix:SetTranslation(self:GetPos())
    matrix:SetAngles(self:GetAngles())

    cam.PushModelMatrix(matrix)

    for _, group in ipairs(self.RRMeshGroups) do
        if group.mesh and group.material then
            render.SetMaterial(group.material)
            group.mesh:Draw()
        end
    end

    cam.PopModelMatrix()
end