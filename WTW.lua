--[[ JANGAN DI UBAH WOK!, BAGIAN NAMA PEMBUATNYA, SERTA CODE CODE NYA ]]--
--[[ Jangan di jual wok!, kasian gw bikin susah susah malah SC ni di jual, GAK RESPECT BANGET WOK!! ]]--

MythicalFist_enabled = false
MythicalFist_targetItemId = 242
MythicalFist_scanInterval = 1000
MythicalFist_moveDelay = 50
MythicalFist_useSimplePath = true
MythicalFist_doorId = 858
MythicalFist_dropBgId = 0
MythicalFist_dropAmount = 1
MythicalFist_dropDelay = 500
MythicalFist_doorDelay = 1000

MythicalFist_isMoving = false
MythicalFist_currentTarget = nil
MythicalFist_queue = {}
MythicalFist_processedOids = {}
MythicalFist_lastScanTime = 0
MythicalFist_status = "Idle"
MythicalFist_logs = {}
MythicalFist_itemCountBefore = 0
MythicalFist_worldItems = {}
MythicalFist_inWorld1 = true
MythicalFist_dropping = false
MythicalFist_needToDrop = false
MythicalFist_doorPosWorld1 = nil
MythicalFist_doorPosWorld2 = nil
MythicalFist_MAX_LOG = 100
MythicalFist_lastOutOfStockNotif = 0

local notifQueue = {}
local currentNotif = nil
local notifStart = 0

function callNotif(title, text, duration)
    if title == 1 then title = "STATUS!"
    elseif title == 2 then title = "Try again"
    elseif title == 3 then title = "Success"
    end
    table.insert(notifQueue, {
        title = title or "Notif",
        text = text or "",
        duration = duration or 3
    })
end

AddHook("OnDraw", "Notif", function()
    if not currentNotif and #notifQueue > 0 then
        currentNotif = table.remove(notifQueue, 1)
        notifStart = os.clock()
    end
    if not currentNotif then return end
    if os.clock() - notifStart > currentNotif.duration then
        currentNotif = nil
        return
    end
    local extraHeight = math.floor(#currentNotif.text / 20) * 15
    local windowHeight = 110 + extraHeight
    ImGui.SetNextWindowPos(ImVec2(20, 15), ImGui.Cond.Always)
    ImGui.SetNextWindowSize(ImVec2(520, windowHeight), ImGui.Cond.Always)
    if ImGui.Begin("NotifWindow", nil, ImGui.WindowFlags.NoTitleBar + ImGui.WindowFlags.NoResize) then
        if ImGui.BeginChild("NotifChild", ImVec2(0, 0), true) then
            ImGui.Text(currentNotif.title)
            ImGui.Separator()
            ImGui.TextWrapped(currentNotif.text)
            ImGui.EndChild()
        end
        ImGui.End()
    end
end)

local COLORS = {
    white  = ImVec4(1,1,1,1),
    cyan   = ImVec4(0,1,1,1),
    green  = ImVec4(0,1,0,1),
    red    = ImVec4(1,0,0,1),
    yellow = ImVec4(1,1,0,1),
    blue   = ImVec4(0.5,0.8,1,1),
    gray   = ImVec4(0.5,0.5,0.5,1),
}

local function getItemName(itemId)
    local info = GetItemInfo(itemId)
    if info then return info.name else return "Unknown" end
end

local function addLog(text, color)
    color = color or COLORS.white
    local time = os.date("%H:%M:%S")
    table.insert(MythicalFist_logs, 1, {text = string.format("[%s] %s", time, text), color = color})
    if #MythicalFist_logs > MythicalFist_MAX_LOG then table.remove(MythicalFist_logs) end
end

local function getItemCount(itemId)
    local inv = GetInventory()
    if not inv then addLog("Failed to get inventory", COLORS.red); callNotif(2, "Please Check In LOG There Is A Problem!", 1); return 0 end
    for _, item in pairs(inv) do
        if item.id == itemId then
            return item.amount
        end
    end
    return 0
end

local function getWorldItemTotal(itemId)
    local objects = GetObjectList()
    if not objects then return 0 end
    local total = 0
    for _, obj in pairs(objects) do
        if obj.id == itemId then
            total = total + obj.amount
        end
    end
    return total
end

local function moveStep(x, y)
    if not GetWorld() then return end
    SendPacketRaw(false, {
        type = 3, state = 1, value = 0,
        px = x, py = y,
        x = x * 32, y = y * 32
    })
    local localPlayer = GetLocal()
    if localPlayer then
        SendVariantList({[0] = "OnSetPos", [1] = {x = x*32, y = y*32}}, localPlayer.netid)
    end
end

local function simpleMoveTo(tx, ty)
    local player = GetLocal()
    if not player then addLog("Local player not found", COLORS.red); callNotif(2, "Please Check In LOG There Is A Problem!", 1); return false end
    local cx = math.floor(player.pos.x / 32)
    local cy = math.floor(player.pos.y / 32)
    addLog(string.format("Moving from (%d,%d) to (%d,%d)", cx, cy, tx, ty), COLORS.cyan)
    local maxSteps = 1000
    local steps = 0
    while cy ~= ty and steps < maxSteps do
        if cy < ty then cy = cy + 1 else cy = cy - 1 end
        moveStep(cx, cy)
        Sleep(MythicalFist_moveDelay)
        steps = steps + 1
    end
    while cx ~= tx and steps < maxSteps do
        if cx < tx then cx = cx + 1 else cx = cx - 1 end
        moveStep(cx, cy)
        Sleep(MythicalFist_moveDelay)
        steps = steps + 1
    end
    moveStep(tx, ty)
    Sleep(100)
    addLog("Arrived at destination", COLORS.green)
    return true
end

local function findPathTo(tx, ty)
    if MythicalFist_useSimplePath then
        return simpleMoveTo(tx, ty)
    else
        if FindPath then
            addLog("Using FindPath API", COLORS.blue)
            FindPath(tx, ty)
            return true
        else
            return simpleMoveTo(tx, ty)
        end
    end
end

local function findDoorInCurrentWorld()
    local tiles = GetTiles()
    if not tiles then return nil end
    for _, tile in ipairs(tiles) do
        if tile.fg == MythicalFist_doorId then
            return {x = tile.x, y = tile.y}
        end
    end
    return nil
end

local function useDoor()
    local doorPos
    if MythicalFist_inWorld1 then
        if not MythicalFist_doorPosWorld1 then
            MythicalFist_doorPosWorld1 = findDoorInCurrentWorld()
        end
        doorPos = MythicalFist_doorPosWorld1
        callNotif(1, "Enter door 1", 1)
    else
        if not MythicalFist_doorPosWorld2 then
            MythicalFist_doorPosWorld2 = findDoorInCurrentWorld()
        end
        doorPos = MythicalFist_doorPosWorld2
        callNotif(1, "Enter door 2", 1)
    end
    if not doorPos then
        addLog("Door not found in this world! Make sure ID is correct and door exists.", COLORS.red)
        callNotif(2, "Please Check In LOG There Is A Problem!", 1)
        return false
    end
    addLog(string.format("Moving to door at (%d,%d)", doorPos.x, doorPos.y), COLORS.cyan)
    local success = findPathTo(doorPos.x, doorPos.y)
    if not success then
        addLog("Failed to reach door", COLORS.red)
        callNotif(2, "Please Check In LOG There Is A Problem!", 1)
        return false
    end
    addLog("Reached door, using door", COLORS.yellow)
    local px = doorPos.x * 32
    local py = doorPos.y * 32
    SendPacketRaw(false, {type=0, state=48, x=px, y=py+2, px=-1, py=-1})
    Sleep(100)
    SendPacketRaw(false, {type=0, state=48, x=px, y=py+2, px=-1, py=-1})
    Sleep(100)
    SendPacketRaw(false, {type=0, state=20, x=px, y=py, px=-1, py=-1})
    Sleep(100)
    SendPacketRaw(false, {type=7, state=0, x=0, y=0, px=doorPos.x, py=doorPos.y})
    Sleep(MythicalFist_doorDelay)
    local wait = 0
    while wait < 50 and not GetWorld() do
        Sleep(100)
        wait = wait + 1
    end
    addLog("Door usage completed", COLORS.green)
    local world = GetWorld()
    local worldName = world and world.name or "Unknown"
    if MythicalFist_inWorld1 then
        callNotif(3, "Entered world " .. worldName, 1)
    else
        callNotif(3, "Entered world " .. worldName, 1)
    end
    return true
end

local function findTileByBg(bgId)
    local tiles = GetTiles()
    if not tiles then return nil end
    for _, tile in ipairs(tiles) do
        if tile.bg == bgId then
            return {x = tile.x, y = tile.y}
        end
    end
    return nil
end

local function dropItems()
    local itemName = getItemName(MythicalFist_targetItemId)
    local available = getItemCount(MythicalFist_targetItemId)
    if available <= 0 then
        addLog(string.format("No %s (ID %d) in inventory", itemName, MythicalFist_targetItemId), COLORS.red)
        callNotif(2, "Please Check In LOG There Is A Problem!", 1)
        return false
    end
    local toDrop = math.min(available, MythicalFist_dropAmount)
    addLog(string.format("Dropping %d %s (ID %d)", toDrop, itemName, MythicalFist_targetItemId), COLORS.yellow)
    local spot = findTileByBg(MythicalFist_dropBgId)
    if not spot then
        addLog("Drop spot not found! Check Background ID.", COLORS.red)
        callNotif(2, "Please Check In LOG There Is A Problem!", 1)
        return false
    end
    addLog(string.format("Moving to drop spot (%d,%d)", spot.x, spot.y), COLORS.cyan)
    local success = findPathTo(spot.x, spot.y)
    if not success then
        addLog("Failed to reach drop spot", COLORS.red)
        callNotif(2, "Please Check In LOG There Is A Problem!", 1)
        return false
    end
    Sleep(500)
    SendPacket(2, string.format("action|dialog_return\ndialog_name|drop\nitem_drop|%d|\nitem_count|%d", MythicalFist_targetItemId, toDrop))
    Sleep(MythicalFist_dropDelay)
    addLog("Drop completed", COLORS.green)
    return true
end

local function scanItems()
    if not MythicalFist_inWorld1 or MythicalFist_dropping then return end
    local objects = GetObjectList()
    if not objects then
        addLog("GetObjectList() returned nil", COLORS.red)
        callNotif(2, "Please Check In LOG There Is A Problem!", 1)
        return
    end
    local count = 0
    for _ in pairs(objects) do count = count + 1 end
    addLog(string.format("Scanning objects, found %d objects", count), COLORS.blue)
    MythicalFist_worldItems = {}
    for _, obj in pairs(objects) do
        local x = math.floor(obj.pos.x / 32)
        local y = math.floor(obj.pos.y / 32)
        table.insert(MythicalFist_worldItems, {id = obj.id, x = x, y = y, oid = obj.oid, amount = obj.amount})
        addLog(string.format("Object: ID %d, pos (%d,%d), amount %d, oid %d", obj.id, x, y, obj.amount, obj.oid), COLORS.white)
        if obj.id == MythicalFist_targetItemId then
            if not MythicalFist_processedOids[obj.oid] then
                addLog(string.format("Target item %d found at (%d,%d) oid=%d", obj.id, x, y, obj.oid), COLORS.green)
                table.insert(MythicalFist_queue, {oid = obj.oid, x = x, y = y})
                MythicalFist_processedOids[obj.oid] = true
            else
                addLog(string.format("Target item %d already processed (oid=%d)", obj.id, obj.oid), COLORS.yellow)
            end
        end
    end
    if #MythicalFist_worldItems == 0 then
        addLog("No objects in world", COLORS.yellow)
    else
        addLog(string.format("Total objects in world: %d", #MythicalFist_worldItems), COLORS.blue)
    end
end

local function processQueue()
    if MythicalFist_isMoving or MythicalFist_dropping then return end
    if #MythicalFist_queue == 0 then return end

    MythicalFist_isMoving = true
    local target = table.remove(MythicalFist_queue, 1)
    MythicalFist_currentTarget = target
    MythicalFist_status = string.format("Moving to (%d,%d)", target.x, target.y)
    addLog(string.format("Processing target: (%d,%d)", target.x, target.y), COLORS.blue)
    callNotif(1, "Take item", 1)

    MythicalFist_itemCountBefore = getItemCount(MythicalFist_targetItemId)
    addLog(string.format("Item count before: %d", MythicalFist_itemCountBefore), COLORS.white)

    local success = findPathTo(target.x, target.y)
    if not success then
        addLog("Failed to reach target", COLORS.red)
        callNotif(2, "Please Check In LOG There Is A Problem!", 1)
        MythicalFist_status = "Move failed"
        MythicalFist_isMoving = false
        return
    end

    addLog("Reached target, waiting 1 second", COLORS.yellow)
    Sleep(1000)

    local objects = GetObjectList()
    local stillThere = false
    if objects then
        for _, obj in pairs(objects) do
            if obj.oid == target.oid then
                stillThere = true
                break
            end
        end
    end
    if stillThere then
        addLog("Object still there, punching", COLORS.cyan)
        SendPacketRaw(false, {type = 3, value = 32, x = target.x*32, y = target.y*32, px = target.x, py = target.y})
        Sleep(500)
    else
        addLog("Object already gone", COLORS.yellow)
    end

    local after = getItemCount(MythicalFist_targetItemId)
    addLog(string.format("Item count after: %d", after), COLORS.white)
    if after > MythicalFist_itemCountBefore then
        addLog(string.format("Item taken, new count: %d (+%d)", after, after - MythicalFist_itemCountBefore), COLORS.green)
        MythicalFist_status = "Item taken"
        MythicalFist_needToDrop = true
    else
        addLog("Failed to take item (maybe taken by someone else)", COLORS.red)
        callNotif(2, "Please Check In LOG There Is A Problem!", 1)
        MythicalFist_status = "Take failed"
    end

    MythicalFist_isMoving = false
    MythicalFist_currentTarget = nil
end

RunThread(function()
    while true do
        if MythicalFist_enabled then
            if MythicalFist_inWorld1 and not MythicalFist_dropping then
                local now = os.clock() * 1000
                if now - MythicalFist_lastScanTime > MythicalFist_scanInterval then
                    addLog("Starting scan...", COLORS.blue)
                    scanItems()
                    MythicalFist_lastScanTime = now
                end
                processQueue()
            end

            if MythicalFist_inWorld1 and not MythicalFist_dropping and not MythicalFist_isMoving and #MythicalFist_queue == 0 then
                local worldTotal = getWorldItemTotal(MythicalFist_targetItemId)
                if worldTotal == 0 then
                    local now = os.clock()
                    if now - MythicalFist_lastOutOfStockNotif > 1 then
                        callNotif(2, "Sorry, the item is out of stock!", 1)
                        MythicalFist_lastOutOfStockNotif = now
                    end
                end
            end

            if MythicalFist_needToDrop and not MythicalFist_isMoving and not MythicalFist_dropping then
                MythicalFist_needToDrop = false
                MythicalFist_dropping = true
                MythicalFist_inWorld1 = false
                addLog("Moving to world2 for drop", COLORS.yellow)
                if useDoor() then
                    if dropItems() then
                        addLog("Drop successful, returning to world1", COLORS.green)
                    else
                        addLog("Drop failed, still returning to world1", COLORS.red)
                    end
                    MythicalFist_inWorld1 = true
                    useDoor()
                else
                    addLog("Failed to move to world2, stopping script", COLORS.red)
                    MythicalFist_enabled = false
                end
                MythicalFist_dropping = false
            end
        end
        Sleep(100)
    end
end)

AddHook("OnDraw", "ItemCollectorGUI", function()
    if ImGui.Begin("World To World | WTW", true) then
        if ImGui.BeginTabBar("CollectorTabs") then
            if ImGui.BeginTabItem("Information") then
                ImGui.TextColored(COLORS.blue, "Information")
                ImGui.Separator()
                if ImGui.Button("Discord Community", ImVec2(-1, 50)) then
                    callNotif(1, "Discord link: https://discord.gg/wKFtNs3ZBY You can Download All Scripts for Free!", 20)
                end
                ImGui.Separator()
                local blink = math.floor(os.clock() * 350) % 2  == 0
                if blink then
                    ImGui.TextColored(COLORS.gray, "Source Notification Made In: (User404#5457), [@user404_1]")
                else
                    ImGui.Text("")
                end
                ImGui.EndTabItem()
            end
            if ImGui.BeginTabItem("Setting") then
                ImGui.TextColored(COLORS.blue, "Main Settings")
                ImGui.Separator()
                local changed, newId = ImGui.InputInt("Target Item ID", MythicalFist_targetItemId)
                if changed then MythicalFist_targetItemId = newId end
                local changedInt, newInt = ImGui.SliderInt("Scan Interval (ms)", MythicalFist_scanInterval, 500, 5000)
                if changedInt then MythicalFist_scanInterval = newInt end
                local changedDelay, newDelay = ImGui.SliderInt("Move Delay (ms)", MythicalFist_moveDelay, 10, 200)
                if changedDelay then MythicalFist_moveDelay = newDelay end
                local changedPath, newPath = ImGui.Checkbox("Use Simple Path", MythicalFist_useSimplePath)
                if changedPath then MythicalFist_useSimplePath = newPath end
                ImGui.Separator()
                
                ImGui.Separator()
                if not MythicalFist_enabled then
                    if ImGui.Button("START", ImVec2(-1, 40)) then
                        MythicalFist_enabled = true
                        MythicalFist_status = "Started"
                        addLog("Script started", COLORS.green)
                        local world = GetWorld()
                        local worldName = world and world.name or "Unknown"
                        callNotif(3, "Entered world " .. worldName, 1)
                    end
                else
                    if ImGui.Button("STOP", ImVec2(-1, 40)) then
                        MythicalFist_enabled = false
                        MythicalFist_status = "Stopped"
                        addLog("Script stopped", COLORS.red)              
                    end
                end
                ImGui.EndTabItem()
            end
            if ImGui.BeginTabItem("Settings Drop") then
                ImGui.TextColored(COLORS.blue, "Drop & Door Settings")
                ImGui.Separator()
                local changedDoorId, newDoorId = ImGui.InputInt("Door ID", MythicalFist_doorId)
                if changedDoorId then MythicalFist_doorId = newDoorId end
                local changedBg, newBg = ImGui.InputInt("Drop Spot Background ID", MythicalFist_dropBgId)
                if changedBg then MythicalFist_dropBgId = newBg end
                local changedAmt, newAmt = ImGui.InputInt("Drop Amount", MythicalFist_dropAmount)
                if changedAmt then MythicalFist_dropAmount = math.max(1, newAmt) end
                local changedDropDelay, newDropDelay = ImGui.SliderInt("Drop Delay (ms)", MythicalFist_dropDelay, 100, 2000)
                if changedDropDelay then MythicalFist_dropDelay = newDropDelay end
                local changedDoorDelay, newDoorDelay = ImGui.SliderInt("Door Delay (ms)", MythicalFist_doorDelay, 500, 5000)
                if changedDoorDelay then MythicalFist_doorDelay = newDoorDelay end
                ImGui.EndTabItem()
            end
            if ImGui.BeginTabItem("Status") then
                ImGui.TextColored(COLORS.blue, "Information")
                ImGui.Separator()
                ImGui.Text("Status: " .. MythicalFist_status)
                ImGui.Text("Current world: " .. (MythicalFist_inWorld1 and "World 1" or "World 2"))
                ImGui.Text("Queue: " .. #MythicalFist_queue)
                if MythicalFist_currentTarget then
                    ImGui.Text("Target: (" .. MythicalFist_currentTarget.x .. "," .. MythicalFist_currentTarget.y .. ")")
                end
                local count = getItemCount(MythicalFist_targetItemId)
                ImGui.Text("Items in inventory: " .. count)
                ImGui.EndTabItem()
            end
            if ImGui.BeginTabItem("World Items") then
                ImGui.TextColored(COLORS.blue, "Items in Current World")
                ImGui.Separator()
                if ImGui.Button("Refresh Now") then
                    scanItems()
                end
                local worldTotal = getWorldItemTotal(MythicalFist_targetItemId)
                ImGui.TextColored(COLORS.yellow, string.format("Total target items in world: %d", worldTotal))
                if ImGui.BeginChild("WorldItems", ImVec2(0, 300), true) then
                    if #MythicalFist_worldItems == 0 then
                        ImGui.Text("No items in world.")
                    else
                        for _, item in ipairs(MythicalFist_worldItems) do
                            local marker = (item.id == MythicalFist_targetItemId) and " [TARGET]" or ""
                            ImGui.Text(string.format("ID %d: (%d,%d) amount %d%s", item.id, item.x, item.y, item.amount, marker))
                        end
                    end
                    ImGui.EndChild()
                end
                ImGui.EndTabItem()
            end
            if ImGui.BeginTabItem("Log") then
                ImGui.TextColored(COLORS.blue, "Activity Log")
                ImGui.Separator()
                if ImGui.Button("Clear Log", ImVec2(-1, 30)) then
                    MythicalFist_logs = {}
                end
                if ImGui.BeginChild("LogScroll", ImVec2(0, 300), true) then
                    for _, log in ipairs(MythicalFist_logs) do
                        ImGui.TextColored(log.color, log.text)
                    end
                    if #MythicalFist_logs > 0 then ImGui.SetScrollHereY(1.0) end
                    ImGui.EndChild()
                end
                ImGui.EndTabItem()
            end
            ImGui.EndTabBar()
        end
        ImGui.End()
    end
end)

AddHook("OnInput", "StopCollector", function(key)
    if key == string.byte('q') then
        MythicalFist_enabled = false
        RemoveHooks()
        LogToConsole("`4Auto WTW stopped.")
        return true
    end
    return false
end)
LogToConsole("`4Script Auto WTW `c| Build : MythicalFist |") 
