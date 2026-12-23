if SERVER then
    util.AddNetworkString("rr_ripper_break")
    util.AddNetworkString("rr_ripper_sync")
    util.AddNetworkString("rr_ripper_status")
    util.AddNetworkString("rr_ripper_status_request")
    util.AddNetworkString("rr_ripper_chunk")
    print("[Reality Ripper] SERVER LOADER START: " .. game.GetMap())
end

RR_BSP = RR_BSP or {}
RR_BSP.Removed = RR_BSP.Removed or {}
RR_BSP.BrokenChunks = RR_BSP.BrokenChunks or {}
RR_BSP.Holes = RR_BSP.Holes or {}
RR_BSP.PendingHoles = RR_BSP.PendingHoles or {}
RR_BSP.PendingFragments = RR_BSP.PendingFragments or {}
RR_BSP.FragmentEntities = RR_BSP.FragmentEntities or {}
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
    bsp3.LUMP_TEXDATA_STRING_DATA,
    bsp3.LUMP_VERTEXES,
    bsp3.LUMP_EDGES,
    bsp3.LUMP_SURFEDGES,
    bsp3.LUMP_FACES,
    bsp3.LUMP_DISPINFO,
    bsp3.LUMP_DISP_VERTS
}

local holeMaterial

if CLIENT then
    holeMaterial = CreateMaterial("reality_ripper_hole", "UnlitGeneric", {
        ["$basetexture"] = "models/debug/debugwhite",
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

    if RR_BSP.MapName and RR_BSP.MapName ~= mapName then
        RR_BSP.Removed = {}
        RR_BSP.BrokenChunks = {}
        RR_BSP.Holes = {}
        RR_BSP.PendingHoles = {}
        RR_BSP.PendingFragments = {}
    end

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

        parsed.displacements = parsed.displacements or {}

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

                if id and bit.band(brush.contents or 0, CONTENTS_SOLID) ~= 0 then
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

local chunkCapMaterial = "models/props_canal/rock_riverbed01a"

local function buildBrushChunkPlanes(brush, hitPosition, hitNormal, size)
    if not brush or not brush._rrPlanes then return nil end

    local planes = {}

    for _, plane in ipairs(brush._rrPlanes) do
        planes[#planes + 1] = {
            normal = Vector(plane.normal),
            dist = plane.dist,
            side = plane.side
        }
    end

    local axis = math.abs(hitNormal.z) < 0.9 and Vector(0, 0, 1) or Vector(0, 1, 0)
    local tangent = hitNormal:Cross(axis):GetNormalized()
    local bitangent = hitNormal:Cross(tangent):GetNormalized()
    local half = size * 0.5
    local cutPlanes = {
        {normal = tangent, dist = tangent:Dot(hitPosition) + half, cut = true},
        {normal = -tangent, dist = (-tangent):Dot(hitPosition) + half, cut = true},
        {normal = bitangent, dist = bitangent:Dot(hitPosition) + half, cut = true},
        {normal = -bitangent, dist = (-bitangent):Dot(hitPosition) + half, cut = true},
        {normal = hitNormal, dist = hitNormal:Dot(hitPosition) + half * 0.65, cut = true},
        {normal = -hitNormal, dist = (-hitNormal):Dot(hitPosition) + half * 0.65, cut = true}
    }

    for _, plane in ipairs(cutPlanes) do
        planes[#planes + 1] = plane
    end

    return planes
end

local function collectBrushChunkPoints(brush, hitPosition, hitNormal, size)
    local planes = buildBrushChunkPlanes(brush, hitPosition, hitNormal, size)
    if not planes then return nil end

    local entityOrigin = hitPosition + hitNormal * 2
    local points = {}
    local seen = {}

    for _, plane in ipairs(planes) do
        local polygon = buildSidePolygon(plane, planes)

        for _, position in ipairs(polygon) do
            local key = string.format("%.2f:%.2f:%.2f", position.x, position.y, position.z)

            if not seen[key] then
                seen[key] = true
                points[#points + 1] = position - entityOrigin

                if #points >= 32 then
                    return points
                end
            end
        end
    end

    if #points >= 4 then
        return points
    end
end

local function triangleVertex(position, normal, origin, texinfo, texdata, cut, tangent, bitangent)
    local u
    local v

    if not cut and texinfo and texinfo.textureVecs and texdata then
        u, v = texinfo.textureVecs:GetUV(position)
        u = u / math.max(texdata.width or 1, 1)
        v = v / math.max(texdata.height or 1, 1)
    else
        local relative = position - origin
        u = relative:Dot(tangent) / 24
        v = relative:Dot(bitangent) / 24
    end

    return {
        pos = position - origin,
        normal = normal,
        u = u,
        v = v,
        color = Color(255, 255, 255, 255)
    }
end

local function buildMeshGroupsFromPlanes(planes, hitPosition)
    local groups = {}
    local axis = math.abs(planes[#planes].normal.z) < 0.9 and Vector(0, 0, 1) or Vector(0, 1, 0)
    local tangent = planes[#planes].normal:Cross(axis):GetNormalized()
    local bitangent = planes[#planes].normal:Cross(tangent):GetNormalized()

    for _, targetPlane in ipairs(planes) do
        local side = targetPlane.side
        local cut = targetPlane.cut == true

        if cut or (side and not isHiddenMaterial(side) and (side.bevel == nil or side.bevel == 0)) then
            local polygon = buildSidePolygon(targetPlane, planes)

            if #polygon >= 3 then
                local materialName = chunkCapMaterial
                local texinfo
                local texdata

                if not cut and side and side.texinfo and side.texinfo.texdata then
                    texinfo = side.texinfo
                    texdata = texinfo.texdata
                    materialName = texdata.material or chunkCapMaterial
                end

                groups[materialName] = groups[materialName] or {}
                local vertices = groups[materialName]
                local normal = targetPlane.normal

                for index = 2, #polygon - 1 do
                    vertices[#vertices + 1] = triangleVertex(polygon[1], normal, hitPosition, texinfo, texdata, cut, tangent, bitangent)
                    vertices[#vertices + 1] = triangleVertex(polygon[index], normal, hitPosition, texinfo, texdata, cut, tangent, bitangent)
                    vertices[#vertices + 1] = triangleVertex(polygon[index + 1], normal, hitPosition, texinfo, texdata, cut, tangent, bitangent)
                end
            end
        end
    end

    local result = {}

    for materialName, vertices in pairs(groups) do
        if #vertices >= 3 then
            local object = Mesh()
            object:BuildFromTriangles(vertices)
            result[#result + 1] = {
                material = Material(materialName),
                mesh = object
            }
        end
    end

    return result
end

local function buildBrushFragment(brush, hitPosition, hitNormal, size)
    if not CLIENT or not brush or not brush._rrPlanes then return nil end

    local planes = buildBrushChunkPlanes(brush, hitPosition, hitNormal, size)
    if not planes then return nil end

    return buildMeshGroupsFromPlanes(planes, hitPosition)
end

local function buildDisplacementFragment(disp, hitPosition, size)
    if not CLIENT or not disp or not disp.indices or not disp.positions then return nil end

    local face = disp.face
    local texinfo = face and face.texinfo
    local texdata = texinfo and texinfo.texdata
    if not texdata then return nil end

    local materialName = texdata.material or chunkCapMaterial
    local vertices = {}
    local radiusSqr = (size * 0.58) ^ 2
    local nearest
    local nearestDistance = math.huge

    for index = 1, #disp.indices, 3 do
        local a = disp.positions[disp.indices[index]]
        local b = disp.positions[disp.indices[index + 1]]
        local c = disp.positions[disp.indices[index + 2]]

        if a and b and c then
            local center = (a + b + c) / 3
            local distance = center:DistToSqr(hitPosition)

            if distance < nearestDistance then
                nearestDistance = distance
                nearest = {a, b, c}
            end

            if distance <= radiusSqr then
                local normal = (b - a):Cross(c - a):GetNormalized()

                vertices[#vertices + 1] = triangleVertex(a, normal, hitPosition, texinfo, texdata, false, Vector(1, 0, 0), Vector(0, 1, 0))
                vertices[#vertices + 1] = triangleVertex(b, normal, hitPosition, texinfo, texdata, false, Vector(1, 0, 0), Vector(0, 1, 0))
                vertices[#vertices + 1] = triangleVertex(c, normal, hitPosition, texinfo, texdata, false, Vector(1, 0, 0), Vector(0, 1, 0))
            end
        end
    end

    if #vertices == 0 and nearest then
        local normal = (nearest[2] - nearest[1]):Cross(nearest[3] - nearest[1]):GetNormalized()

        for _, position in ipairs(nearest) do
            vertices[#vertices + 1] = triangleVertex(position, normal, hitPosition, texinfo, texdata, false, Vector(1, 0, 0), Vector(0, 1, 0))
        end
    end

    if #vertices < 3 then return nil end

    local object = Mesh()
    object:BuildFromTriangles(vertices)

    return {
        {
            material = Material(materialName),
            mesh = object
        }
    }
end

local function makeMesh(vertices)
    if #vertices < 3 then return nil end
    local object = Mesh()
    object:BuildFromTriangles(vertices)
    return object
end

local function buildHoleMeshes(position, normal, size)
    local axis = math.abs(normal.z) < 0.9 and Vector(0, 0, 1) or Vector(0, 1, 0)
    local tangent = normal:Cross(axis):GetNormalized()
    local bitangent = normal:Cross(tangent):GetNormalized()
    local segments = 14
    local outerRadius = size * 0.46
    local innerRadius = size * 0.34
    local outerCenter = position + normal * 0.9
    local innerCenter = position + normal * 0.72
    local center = position + normal * 0.78
    local outer = {}
    local inner = {}

    for index = 1, segments do
        local angle = (index - 1) / segments * math.pi * 2
        local variation = 0.88 + ((index * 7) % 7) * 0.035
        local direction = tangent * math.cos(angle) + bitangent * math.sin(angle)
        outer[index] = outerCenter + direction * outerRadius * variation
        inner[index] = innerCenter + direction * innerRadius * variation
    end

    local rimVertices = {}
    local centerVertices = {}
    local darkCenter = Color(3, 2, 3, 255)
    local outerColor = Color(91, 82, 71, 255)
    local innerColor = Color(34, 29, 27, 255)

    for index = 1, segments do
        local nextIndex = index % segments + 1
        local a = outer[index]
        local b = outer[nextIndex]
        local c = inner[nextIndex]
        local d = inner[index]

        rimVertices[#rimVertices + 1] = {pos = a, normal = normal, u = 0, v = 0, color = outerColor}
        rimVertices[#rimVertices + 1] = {pos = b, normal = normal, u = 1, v = 0, color = outerColor}
        rimVertices[#rimVertices + 1] = {pos = c, normal = normal, u = 1, v = 1, color = innerColor}
        rimVertices[#rimVertices + 1] = {pos = a, normal = normal, u = 0, v = 0, color = outerColor}
        rimVertices[#rimVertices + 1] = {pos = c, normal = normal, u = 1, v = 1, color = innerColor}
        rimVertices[#rimVertices + 1] = {pos = d, normal = normal, u = 0, v = 1, color = innerColor}

        centerVertices[#centerVertices + 1] = {pos = center, normal = normal, u = 0.5, v = 0.5, color = darkCenter}
        centerVertices[#centerVertices + 1] = {pos = inner[index] + normal * 0.12, normal = normal, u = 0, v = 0, color = darkCenter}
        centerVertices[#centerVertices + 1] = {pos = inner[nextIndex] + normal * 0.12, normal = normal, u = 1, v = 0, color = darkCenter}
    end

    return {
        rim = makeMesh(rimVertices),
        center = makeMesh(centerVertices)
    }
end

local function addHole(isDisplacement, id, position, normal, size)
    if not CLIENT then return end

    if not RR_BSP.Ready then
        RR_BSP.PendingHoles[#RR_BSP.PendingHoles + 1] = {
            isDisplacement = isDisplacement,
            id = id,
            position = position,
            normal = normal,
            size = size
        }
        return
    end

    RR_BSP.Holes[#RR_BSP.Holes + 1] = {
        meshes = buildHoleMeshes(position, normal, size),
        position = position
    }
end

local function buildFragmentForEntity(entity, isDisplacement, id, position, normal, size)
    if not CLIENT or not IsValid(entity) then return false end
    if not RR_BSP.Ready then
        RR_BSP.PendingFragments[#RR_BSP.PendingFragments + 1] = {
            entity = entity,
            isDisplacement = isDisplacement,
            id = id,
            position = position,
            normal = normal,
            size = size
        }
        return false
    end

    local meshes

    if isDisplacement then
        local disp = RR_BSP.Map.displacements and RR_BSP.Map.displacements[id]
        meshes = buildDisplacementFragment(disp, position, size)
    else
        local brush = RR_BSP.Map.brushes and RR_BSP.Map.brushes[id]
        meshes = buildBrushFragment(brush, position, normal, size)
    end

    if meshes and #meshes > 0 then
        entity.RRMeshGroups = meshes
        entity.RRMeshOrigin = position
        entity:SetRenderBounds(Vector(-size * 2, -size * 2, -size * 2), Vector(size * 2, size * 2, size * 2))
        entity:SetNoDraw(true)
        RR_BSP.FragmentEntities[entity] = true
        return true
    end

    print("[Reality Ripper] Fragment mesh could not be built for ID " .. tostring(id))
    return false
end

local function processPendingVisuals()
    if not CLIENT or not RR_BSP.Ready then return end

    local holes = RR_BSP.PendingHoles
    RR_BSP.PendingHoles = {}

    for _, item in ipairs(holes) do
        addHole(item.isDisplacement, item.id, item.position, item.normal, item.size)
    end

    local fragments = RR_BSP.PendingFragments
    RR_BSP.PendingFragments = {}

    for _, item in ipairs(fragments) do
        if IsValid(item.entity) then
            buildFragmentForEntity(item.entity, item.isDisplacement, item.id, item.position, item.normal, item.size)
        else
            RR_BSP.PendingFragments[#RR_BSP.PendingFragments + 1] = item
        end
    end
end

if CLIENT then
    hook.Add("Think", "RealityRipperResolveFragmentEntities", function()
        if not RR_BSP.Ready or #RR_BSP.PendingFragments == 0 then return end

        local pending = RR_BSP.PendingFragments
        RR_BSP.PendingFragments = {}

        for _, item in ipairs(pending) do
            local entity = item.entity

            if not IsValid(entity) and item.entityIndex and item.entityIndex > 0 then
                entity = Entity(item.entityIndex)
            end

            if IsValid(entity) and entity ~= game.GetWorld() then
                buildFragmentForEntity(entity, item.isDisplacement, item.id, item.position, item.normal, item.size)
            elseif (item.expires or CurTime() + 3) > CurTime() then
                item.expires = item.expires or CurTime() + 3
                RR_BSP.PendingFragments[#RR_BSP.PendingFragments + 1] = item
            end
        end
    end)
end

local function rayIntersectsAABB(origin, direction, maxDistance, mins, maxs)
    local minimum = 0
    local maximum = maxDistance

    for axis = 1, 3 do
        local o = origin[axis]
        local d = direction[axis]
        local low = mins[axis]
        local high = maxs[axis]

        if math.abs(d) < 0.000001 then
            if o < low or o > high then return false end
        else
            local first = (low - o) / d
            local second = (high - o) / d

            if first > second then
                first, second = second, first
            end

            minimum = math.max(minimum, first)
            maximum = math.min(maximum, second)

            if minimum > maximum then return false end
        end
    end

    return true
end

local function rayTriangle(origin, direction, a, b, c)
    local edge1 = b - a
    local edge2 = c - a
    local h = direction:Cross(edge2)
    local determinant = edge1:Dot(h)

    if math.abs(determinant) < 0.000001 then return nil end

    local inverse = 1 / determinant
    local s = origin - a
    local u = inverse * s:Dot(h)

    if u < 0 or u > 1 then return nil end

    local q = s:Cross(edge1)
    local v = inverse * direction:Dot(q)

    if v < 0 or u + v > 1 then return nil end

    local distance = inverse * edge2:Dot(q)
    if distance < 0 then return nil end

    local normal = edge1:Cross(edge2):GetNormalized()
    return distance, normal
end

function RR_BSP.FindDisplacementAtTrace(startPosition, endPosition)
    if not RR_BSP.Ready or not RR_BSP.Map.displacements then return nil end

    local delta = endPosition - startPosition
    local length = delta:Length()
    if length <= 0 then return nil end

    local direction = delta / length
    local bestId
    local bestPosition
    local bestNormal
    local bestDistance = length + 1

    for id, disp in ipairs(RR_BSP.Map.displacements) do
        if disp.positions and disp.indices and disp.mins and disp.maxs and rayIntersectsAABB(startPosition, direction, bestDistance, disp.mins, disp.maxs) then
            for index = 1, #disp.indices, 3 do
                local a = disp.positions[disp.indices[index]]
                local b = disp.positions[disp.indices[index + 1]]
                local c = disp.positions[disp.indices[index + 2]]

                if a and b and c then
                    local distance, normal = rayTriangle(startPosition, direction, a, b, c)

                    if distance and distance < bestDistance then
                        bestDistance = distance
                        bestId = id
                        bestPosition = startPosition + direction * distance
                        bestNormal = normal

                        if bestNormal:Dot(direction) > 0 then
                            bestNormal = -bestNormal
                        end
                    end
                end
            end
        end
    end

    if bestId then
        return bestId, bestPosition, bestNormal, bestDistance
    end
end

if CLIENT then
    hook.Add("RealityRipperBSPReady", "RealityRipperProcessPendingVisuals", processPendingVisuals)
end

if SERVER then
    local function isNearBrokenChunk(position, size)
        local radiusSqr = (size * 0.72) ^ 2

        for _, chunk in ipairs(RR_BSP.BrokenChunks) do
            if chunk.position:DistToSqr(position) < radiusSqr then
                return true
            end
        end

        return false
    end

    local function createPhysicalFragment(owner, position, normal, size, brush)
        local fragment = ents.Create("rr_ripper_fragment")
        if not IsValid(fragment) then
            print("[Reality Ripper] Failed to create rr_ripper_fragment")
            return nil
        end

        fragment:SetPos(position + normal * 2)
        fragment:SetAngles(Angle(0, 0, 0))
        fragment:SetNW2Float("RRSize", size)

        if brush then
            fragment.RRChunkPoints = collectBrushChunkPoints(brush, position, normal, size)
        end

        fragment:Spawn()
        fragment:Activate()

        local physics = fragment:GetPhysicsObject()

        if not IsValid(physics) then
            print("[Reality Ripper] Convex fragment has no physics, switching to prop_physics")
            fragment:Remove()

            fragment = ents.Create("prop_physics")
            if not IsValid(fragment) then return nil end

            fragment:SetModel("models/props_debris/concrete_chunk05g.mdl")
            fragment:SetModelScale(0.48, 0)
            fragment:SetPos(position + normal * 2)
            fragment:SetAngles(Angle(0, 0, 0))
            fragment:SetCollisionGroup(COLLISION_GROUP_DEBRIS)
            fragment:Spawn()
            fragment:Activate()
            physics = fragment:GetPhysicsObject()
        end

        if IsValid(physics) then
            physics:EnableMotion(true)
            physics:SetMass(12)
            physics:Wake()
            physics:SetVelocity(normal * math.Rand(300, 420) + VectorRand() * math.Rand(45, 110) + owner:GetVelocity() * 0.4)
            physics:ApplyForceCenter(normal * math.Rand(950, 1350) + VectorRand() * math.Rand(150, 350))
            physics:AddAngleVelocity(VectorRand() * math.Rand(100, 220))
            print("[Reality Ripper] Fragment spawned: ent=" .. tostring(fragment:EntIndex()) .. " physics=" .. tostring(IsValid(physics)) .. " convexPoints=" .. tostring(brush and fragment.RRChunkPoints and #fragment.RRChunkPoints or 0))
        else
            print("[Reality Ripper] Fragment physics initialization failed")
        end

        if IsValid(owner) then
            owner:AddCleanup("reality_ripper", fragment)
        end

        timer.Simple(12, function()
            if IsValid(fragment) then fragment:Remove() end
        end)

        return fragment
    end

    local function breakWorldPiece(owner, isDisplacement, id, position, normal, brush)
        local size = math.Rand(25, 31)

        if isNearBrokenChunk(position, size) then
            owner:ChatPrint("Reality Ripper: здесь уже выбит кусок.")
            return false
        end

        local fragment = createPhysicalFragment(owner, position, normal, size, brush)
        local record = {
            isDisplacement = isDisplacement,
            id = id,
            position = position,
            normal = normal,
            size = size
        }

        RR_BSP.BrokenChunks[#RR_BSP.BrokenChunks + 1] = record

        net.Start("rr_ripper_break")
        net.WriteBool(isDisplacement)
        net.WriteUInt(id, 32)
        net.WriteVector(position)
        net.WriteVector(normal)
        net.WriteFloat(size)
        net.WriteUInt(IsValid(fragment) and fragment:EntIndex() or 0, 16)
        net.Broadcast()

        sound.Play("physics/concrete/concrete_break2.wav", position, 86, math.random(92, 108), 1)

        local effect = EffectData()
        effect:SetOrigin(position)
        effect:SetNormal(normal)
        util.Effect("ManhackSparks", effect, true, true)

        if isDisplacement then
            hook.Run("RealityRipperDisplacementBroken", id, position, owner)
        else
            hook.Run("RealityRipperBrushRemoved", id, position, owner)
        end

        return true
    end

    function RR_BSP.BreakAtTrace(owner, trace, startPosition, endPosition)
        if not RR_BSP.Ready or not IsValid(owner) or not trace or not trace.HitWorld then return false end

        local dispId, dispPosition, dispNormal, dispDistance

        if startPosition and endPosition then
            dispId, dispPosition, dispNormal, dispDistance = RR_BSP.FindDisplacementAtTrace(startPosition, endPosition)
        end

        if dispId and (not trace.HitPos or dispDistance <= startPosition:Distance(trace.HitPos) + 4) then
            return breakWorldPiece(owner, true, dispId, dispPosition, dispNormal)
        end

        local id, brush, side, reason = RR_BSP.FindBrushAtTrace(trace)

        if not id or not brush then
            local detail = tostring(reason or "unknown")
            print("[Reality Ripper] Brush lookup failed at " .. tostring(trace.HitPos) .. ": " .. detail)
            owner:ChatPrint("Reality Ripper: BSP-кисть не найдена (" .. detail .. ")")
            return false
        end

        return breakWorldPiece(owner, false, id, trace.HitPos, trace.HitNormal, brush)
    end

    local function sendRemovedBrushes(ply)
        if not RR_BSP.Ready or not IsValid(ply) then return end

        local count = math.min(#RR_BSP.BrokenChunks, 65535)

        net.Start("rr_ripper_sync")
        net.WriteUInt(count, 16)

        for index = 1, count do
            local chunk = RR_BSP.BrokenChunks[index]
            net.WriteBool(chunk.isDisplacement)
            net.WriteUInt(chunk.id, 32)
            net.WriteVector(chunk.position)
            net.WriteVector(chunk.normal)
            net.WriteFloat(chunk.size)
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
            ErrorNoHalt("[Reality Ripper] SERVER ERROR: " .. err .. "\\n")
        elseif not RR_BSP.ServerWaitingLogged then
            RR_BSP.ServerWaitingLogged = true
            print("[Reality Ripper] SERVER STATUS: BSP is still loading on server")
        end
    end)

    net.Receive("rr_ripper_break", function()
        local isDisplacement = net.ReadBool()
        local id = net.ReadUInt(32)
        local position = net.ReadVector()
        local normal = net.ReadVector()
        local size = net.ReadFloat()
        local entityIndex = net.ReadUInt(16)

        addHole(isDisplacement, id, position, normal, size)

        if entityIndex > 0 then
            RR_BSP.PendingFragments[#RR_BSP.PendingFragments + 1] = {
                entityIndex = entityIndex,
                isDisplacement = isDisplacement,
                id = id,
                position = position,
                normal = normal,
                size = size,
                expires = CurTime() + 5
            }
        end

        local effect = EffectData()
        effect:SetOrigin(position)
        effect:SetNormal(normal)
        util.Effect("Sparks", effect, true, true)
    end)

    net.Receive("rr_ripper_sync", function()
        local count = net.ReadUInt(16)

        for index = 1, count do
            local isDisplacement = net.ReadBool()
            local id = net.ReadUInt(32)
            local position = net.ReadVector()
            local normal = net.ReadVector()
            local size = net.ReadFloat()
            addHole(isDisplacement, id, position, normal, size)
        end
    end)

    timer.Create("RealityRipperServerStatusRequest", 3, 10, function()
        if RR_BSP.ServerStatusReceived then
            timer.Remove("RealityRipperServerStatusRequest")
            return
        end

        net.Start("rr_ripper_status_request")
        net.SendToServer()
    end)

    hook.Add("PostDrawOpaqueRenderables", "RealityRipperDrawHoles", function(depth, sky)
        if sky or #RR_BSP.Holes == 0 then return end

        render.OverrideDepthEnable(true, false)
        render.SetMaterial(holeMaterial)

        for _, hole in ipairs(RR_BSP.Holes) do
            if hole.meshes.rim then
                hole.meshes.rim:Draw()
            end

            if hole.meshes.center then
                hole.meshes.center:Draw()
            end
        end

        render.OverrideDepthEnable(false, false)
    end)

    hook.Add("PostDrawOpaqueRenderables", "RealityRipperDrawFragments", function(depth, sky)
        if sky then return end

        for entity in pairs(RR_BSP.FragmentEntities) do
            if not IsValid(entity) then
                RR_BSP.FragmentEntities[entity] = nil
            elseif entity.RRMeshGroups then
                local matrix = Matrix()
                matrix:SetTranslation(entity:GetPos())
                matrix:SetAngles(entity:GetAngles())

                cam.PushModelMatrix(matrix)

                for _, group in ipairs(entity.RRMeshGroups) do
                    if group.mesh and group.material then
                        render.SetMaterial(group.material)
                        group.mesh:Draw()
                    end
                end

                cam.PopModelMatrix()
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
