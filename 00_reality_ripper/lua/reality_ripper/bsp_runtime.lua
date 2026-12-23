if SERVER then
    util.AddNetworkString("rr_ripper_break")
    util.AddNetworkString("rr_ripper_sync")
    util.AddNetworkString("rr_ripper_status")
    util.AddNetworkString("rr_ripper_status_request")
    print("[Reality Ripper] SERVER LOADER START: " .. game.GetMap())
end

RR_BSP = RR_BSP or {}
RR_BSP.Removed = RR_BSP.Removed or {}
RR_BSP.RemovedMeshes = RR_BSP.RemovedMeshes or {}
RR_BSP.Ready = RR_BSP.Ready or false
RR_BSP.Loading = RR_BSP.Loading or false
RR_BSP.MapName = RR_BSP.MapName or nil
RR_BSP.LastError = RR_BSP.LastError or nil

local function sendServerStatus(target)
    if not SERVER then return end

    net.Start("rr_ripper_status")
    net.WriteBool(RR_BSP.Ready == true)
    net.WriteString(RR_BSP.MapName or game.GetMap())
    net.WriteString(string.sub(tostring(RR_BSP.LastError or ""), 1, 12000))

    if IsValid(target) then
        net.Send(target)
    else
        net.Broadcast()
    end
end

if SERVER then
    net.Receive("rr_ripper_status_request", function(_, ply)
        sendServerStatus(ply)
    end)
end

local requestedLumps = {
    bsp3.LUMP_PLANES,
    bsp3.LUMP_NODES,
    bsp3.LUMP_LEAFS,
    bsp3.LUMP_LEAFBRUSHES,
    bsp3.LUMP_MODELS,
    bsp3.LUMP_BRUSHES,
    bsp3.LUMP_BRUSHSIDES,
    bsp3.LUMP_TEXDATA,
    bsp3.LUMP_TEXINFO,
    bsp3.LUMP_TEXDATA_STRING_DATA
}

local voidMaterial

if CLIENT then
    voidMaterial = CreateMaterial("reality_ripper_bsp_void", "UnlitGeneric", {
        ["$basetexture"] = "effects/tvscreen_noise002a",
        ["$vertexcolor"] = "1",
        ["$vertexalpha"] = "1",
        ["$selfillum"] = "1",
        ["$nocull"] = "1"
    })
end

local function prepareBrushPlanes(map)
    for _, brush in ipairs(map.brushes or {}) do
        brush._rrPlanes = {}

        for _, side in ipairs(brush.sides or {}) do
            local plane = side.plane

            if plane then
                brush._rrPlanes[#brush._rrPlanes + 1] = {
                    normal = Vector(plane.normal),
                    dist = plane.dist,
                    side = side
                }
            end
        end
    end
end

function RR_BSP.Load()
    local mapName = game.GetMap()

    if RR_BSP.Ready and RR_BSP.MapName == mapName then return true end
    if RR_BSP.Loading then return false end

    RR_BSP.Loading = true
    RR_BSP.LastError = nil

    local ok, map = xpcall(function()
        local parsed = bsp3.LoadBSP("maps/" .. mapName .. ".bsp", requestedLumps, "GAME")

        if not parsed then
            error("BSP parser returned no data")
        end

        if not parsed.brushes or #parsed.brushes == 0 then
            error("BSP contains no linked brushes")
        end

        if not parsed.models or not parsed.models[1] then
            error("BSP world model is missing")
        end

        prepareBrushPlanes(parsed)

        local worldModel = parsed.models[1]
        if not worldModel.headnode then
            local headnodeIndex = worldModel.headnodeIndex
            if headnodeIndex ~= nil then
                if headnodeIndex >= 0 then
                    worldModel.headnode = parsed.nodes and parsed.nodes[headnodeIndex + 1] or nil
                else
                    worldModel.headnode = parsed.leafs and parsed.leafs[-headnodeIndex] or nil
                end
            end
        end

        if not worldModel.headnode then
            error("World BSP root node could not be resolved. Raw headnode: " .. tostring(worldModel.headnodeIndex))
        end

        return parsed
    end, function(err)
        return tostring(err) .. "\n" .. debug.traceback()
    end)

    RR_BSP.Loading = false

    if not ok or not map then
        RR_BSP.Ready = false
        RR_BSP.LastError = tostring(map)
        ErrorNoHalt("[Reality Ripper] BSP initialization failed: " .. RR_BSP.LastError .. "\n")

        if SERVER and RR_BSP.ReportedError ~= RR_BSP.LastError then
            RR_BSP.ReportedError = RR_BSP.LastError
            sendServerStatus()
        end

        return false
    end

    RR_BSP.Map = map
    RR_BSP.MapName = mapName
    RR_BSP.Ready = true
    RR_BSP.ReportedError = nil

    hook.Run("RealityRipperBSPReady")

    if SERVER then
        print("[Reality Ripper] SERVER READY: " .. mapName .. " | " .. tostring(#map.brushes) .. " brushes | root " .. tostring(map.models[1].headnode.id or map.models[1].headnodeIndex))
        sendServerStatus()
    else
        print("[Reality Ripper] CLIENT READY: " .. mapName .. " | " .. tostring(#map.brushes) .. " brushes")
    end

    return true
end

local function findWorldLeaf(position)
    local node = RR_BSP.Map.models[1].headnode
    local steps = 0

    while node and not node.is_leaf and steps < 256 do
        local distance = node.plane.normal:Dot(position) - node.plane.dist
        node = node.children[distance > 0 and 1 or 2]
        steps = steps + 1
    end

    if node and node.is_leaf then
        return node
    end
end

local function pointInsideBrush(brush, position, tolerance)
    local planes = brush._rrPlanes
    if not planes or #planes < 4 then return false end

    for _, plane in ipairs(planes) do
        if plane.normal:Dot(position) - plane.dist > tolerance then
            return false
        end
    end

    return true
end

function RR_BSP.FindBrushAtTrace(trace)
    if not RR_BSP.Ready or not trace or not trace.HitWorld then
        return nil, nil, nil, "trace did not hit world"
    end

    local offsets = {0.05, 0.15, 0.35, 0.75, 1.5, 3}
    local bestId
    local bestBrush
    local bestSide
    local bestScore = -math.huge
    local stats = {
        leaves = 0,
        leafBrushes = 0,
        solidBrushes = 0,
        insideBrushes = 0,
        alignedSides = 0
    }

    for _, offset in ipairs(offsets) do
        local sample = trace.HitPos - trace.HitNormal * offset
        local leaf = findWorldLeaf(sample)

        if leaf and leaf.brushes then
            stats.leaves = stats.leaves + 1
            stats.leafBrushes = math.max(stats.leafBrushes, #leaf.brushes)

            for _, brush in ipairs(leaf.brushes) do
                local id = brush.id

                if id and bit.band(brush.contents or 0, CONTENTS_SOLID) ~= 0 and not RR_BSP.Removed[id] then
                    stats.solidBrushes = stats.solidBrushes + 1

                    if pointInsideBrush(brush, sample, 0.45) then
                        stats.insideBrushes = stats.insideBrushes + 1

                        for _, plane in ipairs(brush._rrPlanes or {}) do
                            local distance = math.abs(plane.normal:Dot(trace.HitPos) - plane.dist)
                            local alignment = plane.normal:Dot(trace.HitNormal)

                            if distance <= 5 and alignment > 0.35 then
                                stats.alignedSides = stats.alignedSides + 1
                                local score = alignment * 10 - distance

                                if score > bestScore then
                                    bestId = id
                                    bestBrush = brush
                                    bestSide = plane.side
                                    bestScore = score
                                end
                            end
                        end
                    end
                end
            end
        end
    end

    if bestId then
        return bestId, bestBrush, bestSide
    end

    return nil, nil, nil, string.format(
        "leaves=%d leafBrushes=%d solid=%d inside=%d aligned=%d",
        stats.leaves,
        stats.leafBrushes,
        stats.solidBrushes,
        stats.insideBrushes,
        stats.alignedSides
    )
end

local function clipPolygon(points, normal, dist)
    if #points < 3 then return {} end

    local result = {}
    local previous = points[#points]
    local previousDistance = normal:Dot(previous) - dist
    local previousInside = previousDistance <= 0.05

    for _, current in ipairs(points) do
        local currentDistance = normal:Dot(current) - dist
        local currentInside = currentDistance <= 0.05

        if currentInside ~= previousInside then
            local denominator = previousDistance - currentDistance

            if math.abs(denominator) > 0.00001 then
                local fraction = previousDistance / denominator
                result[#result + 1] = previous + (current - previous) * fraction
            end
        end

        if currentInside then
            result[#result + 1] = current
        end

        previous = current
        previousDistance = currentDistance
        previousInside = currentInside
    end

    return result
end

local function isHiddenMaterial(side)
    local texinfo = side.texinfo
    local texdata = texinfo and texinfo.texdata
    local material = string.upper(texdata and texdata.material or "")

    return string.find(material, "TOOLS/TOOLSNODRAW", 1, true) ~= nil
        or string.find(material, "TOOLS/TOOLSSKYBOX", 1, true) ~= nil
        or string.find(material, "TOOLS/TOOLSTRIGGER", 1, true) ~= nil
end

local function buildSidePolygon(targetPlane, allPlanes)
    local normal = targetPlane.normal
    local axis = math.abs(normal.z) < 0.9 and Vector(0, 0, 1) or Vector(0, 1, 0)
    local tangent = normal:Cross(axis):GetNormalized()
    local bitangent = normal:Cross(tangent):GetNormalized()
    local center = normal * targetPlane.dist
    local extent = 32768

    local points = {
        center - tangent * extent - bitangent * extent,
        center + tangent * extent - bitangent * extent,
        center + tangent * extent + bitangent * extent,
        center - tangent * extent + bitangent * extent
    }

    for _, plane in ipairs(allPlanes) do
        if plane ~= targetPlane then
            points = clipPolygon(points, plane.normal, plane.dist)
            if #points < 3 then return {} end
        end
    end

    return points
end

local function buildBrushMesh(brush)
    if not CLIENT or not brush or not brush._rrPlanes then return nil end

    local vertices = {}

    for _, side in ipairs(brush.sides or {}) do
        if side and not isHiddenMaterial(side) and (side.bevel == nil or side.bevel == 0) then
            local targetPlane

            for _, plane in ipairs(brush._rrPlanes) do
                if plane.side == side then
                    targetPlane = plane
                    break
                end
            end

            if targetPlane then
                local polygon = buildSidePolygon(targetPlane, brush._rrPlanes)

                if #polygon >= 3 then
                    local normal = targetPlane.normal
                    local axis = math.abs(normal.z) < 0.9 and Vector(0, 0, 1) or Vector(0, 1, 0)
                    local tangent = normal:Cross(axis):GetNormalized()
                    local bitangent = normal:Cross(tangent):GetNormalized()

                    for index = 2, #polygon - 1 do
                        for _, position in ipairs({polygon[1], polygon[index], polygon[index + 1]}) do
                            local drawPosition = position + normal * 0.8

                            vertices[#vertices + 1] = {
                                pos = drawPosition,
                                normal = normal,
                                u = drawPosition:Dot(tangent) / 192,
                                v = drawPosition:Dot(bitangent) / 192,
                                color = Color(155, 45, 255, 255)
                            }
                        end
                    end
                end
            end
        end
    end

    if #vertices < 3 then return nil end

    local object = Mesh()
    object:BuildFromTriangles(vertices)
    return object
end

local function buildRemovedMeshes()
    if not CLIENT or not RR_BSP.Ready then return end

    for id in pairs(RR_BSP.Removed) do
        if not RR_BSP.RemovedMeshes[id] then
            local brush = RR_BSP.Map.brushes[id]

            if brush then
                RR_BSP.RemovedMeshes[id] = buildBrushMesh(brush)
            end
        end
    end
end

local function markRemoved(id, hitPosition, hitNormal)
    RR_BSP.Removed[id] = true

    if CLIENT and RR_BSP.Ready then
        local brush = RR_BSP.Map.brushes[id]

        if brush then
            RR_BSP.RemovedMeshes[id] = buildBrushMesh(brush)
        end

        local effect = EffectData()
        effect:SetOrigin(hitPosition)
        effect:SetNormal(hitNormal)
        util.Effect("Sparks", effect, true, true)
    end
end

hook.Add("RealityRipperBSPReady", "RealityRipperBuildRemovedBrushes", buildRemovedMeshes)

if SERVER then
    function RR_BSP.BreakAtTrace(owner, trace)
        if not RR_BSP.Ready or not IsValid(owner) or not trace or not trace.HitWorld then return false end

        local id, brush, side, reason = RR_BSP.FindBrushAtTrace(trace)
        if not id or not brush or RR_BSP.Removed[id] then
            local detail = tostring(reason or "unknown")
            print("[Reality Ripper] Brush lookup failed at " .. tostring(trace.HitPos) .. ": " .. detail)
            if IsValid(owner) then
                owner:ChatPrint("Reality Ripper: BSP-кисть не найдена (" .. detail .. ")")
            end
            return false
        end

        RR_BSP.Removed[id] = true

        net.Start("rr_ripper_break")
        net.WriteUInt(id, 32)
        net.WriteVector(trace.HitPos)
        net.WriteVector(trace.HitNormal)
        net.Broadcast()

        sound.Play("physics/concrete/concrete_break2.wav", trace.HitPos, 86, math.random(92, 108), 1)

        local material
        if side and side.texinfo and side.texinfo.texdata then
            material = side.texinfo.texdata.material
        end

        for index = 1, 7 do
            local fragment = ents.Create("prop_physics")

            if IsValid(fragment) then
                fragment:SetModel("models/props_debris/concrete_chunk05g.mdl")

                if material and material ~= "" and not string.find(string.upper(material), "TOOLS/", 1, true) then
                    fragment:SetMaterial(material)
                end

                fragment:SetPos(trace.HitPos + trace.HitNormal * math.Rand(4, 12) + VectorRand() * math.Rand(2, 12))
                fragment:SetAngles(AngleRand())
                fragment:SetModelScale(math.Rand(0.35, 0.7), 0)
                fragment:SetCollisionGroup(COLLISION_GROUP_DEBRIS)
                fragment:Spawn()
                fragment:Activate()

                local physics = fragment:GetPhysicsObject()

                if IsValid(physics) then
                    physics:SetMass(math.Rand(2, 6))
                    physics:Wake()
                    physics:ApplyForceCenter(trace.HitNormal * math.Rand(850, 1450) + VectorRand() * math.Rand(350, 800) + owner:GetVelocity() * 0.25)
                    physics:AddAngleVelocity(VectorRand() * math.Rand(70, 170))
                end

                owner:AddCleanup("reality_ripper", fragment)

                timer.Simple(math.Rand(6, 9), function()
                    if IsValid(fragment) then fragment:Remove() end
                end)
            end
        end

        hook.Run("RealityRipperBrushRemoved", id, trace.HitPos, owner)
        return true
    end

    local function sendRemovedBrushes(ply)
        if not RR_BSP.Ready or not IsValid(ply) then return end

        local ids = {}
        for id in pairs(RR_BSP.Removed) do
            ids[#ids + 1] = id
        end

        local count = math.min(#ids, 65535)

        net.Start("rr_ripper_sync")
        net.WriteUInt(count, 16)

        for index = 1, count do
            net.WriteUInt(ids[index], 32)
        end

        net.Send(ply)
    end

    hook.Add("PlayerInitialSpawn", "RealityRipperSyncRemovedBrushes", function(ply)
        timer.Simple(10, function()
            sendRemovedBrushes(ply)
        end)
    end)

    hook.Add("RealityRipperBSPReady", "RealityRipperSyncOnlinePlayers", function()
        for _, ply in ipairs(player.GetAll()) do
            sendRemovedBrushes(ply)
        end
    end)
else
    net.Receive("rr_ripper_status", function()
        local ready = net.ReadBool()
        local mapName = net.ReadString()
        local err = net.ReadString()

        if ready then
            RR_BSP.ServerStatusReceived = true
            RR_BSP.ServerWaitingLogged = nil
            print("[Reality Ripper] SERVER READY: " .. mapName)
        elseif err ~= "" then
            RR_BSP.ServerStatusReceived = true
            ErrorNoHalt("[Reality Ripper] SERVER ERROR: " .. err .. "\n")
        elseif not RR_BSP.ServerWaitingLogged then
            RR_BSP.ServerWaitingLogged = true
            print("[Reality Ripper] SERVER STATUS: BSP is still loading on server")
        end
    end)

    net.Receive("rr_ripper_break", function()
        local id = net.ReadUInt(32)
        local position = net.ReadVector()
        local normal = net.ReadVector()
        markRemoved(id, position, normal)
    end)

    net.Receive("rr_ripper_sync", function()
        local count = net.ReadUInt(16)

        for index = 1, count do
            RR_BSP.Removed[net.ReadUInt(32)] = true
        end

        buildRemovedMeshes()
    end)

    timer.Create("RealityRipperServerStatusRequest", 3, 10, function()
        if RR_BSP.ServerStatusReceived then
            timer.Remove("RealityRipperServerStatusRequest")
            return
        end

        net.Start("rr_ripper_status_request")
        net.SendToServer()
    end)

    hook.Add("PostDrawOpaqueRenderables", "RealityRipperDrawRemovedBrushes", function(depth, sky)
        if sky or not RR_BSP.Ready then return end

        render.SetMaterial(voidMaterial)

        for _, object in pairs(RR_BSP.RemovedMeshes) do
            if object then
                object:Draw()
            end
        end
    end)
end

local function startBSPLoad()
    timer.Simple(1, function()
        if not RR_BSP.Ready then
            RR_BSP.Load()
        end
    end)
end

hook.Add("InitPostEntity", "RealityRipperLoadWorldBSP", startBSPLoad)

timer.Simple(2, startBSPLoad)

timer.Create("RealityRipperBSPRetry", 5, 0, function()
    if RR_BSP.Ready then
        timer.Remove("RealityRipperBSPRetry")
        return
    end

    if not RR_BSP.Loading then
        RR_BSP.Load()
    end
end)
