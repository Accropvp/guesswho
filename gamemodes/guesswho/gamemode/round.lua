local GWRound = {}

GM.GWRound = GWRound

-- A round needs at least one seeker and one hider
GW_MIN_PLAYERS = 2

hook.Add("InitPostEntity", "gw_InitPostEntity", function()
    GAMEMODE.GWRound.Roster = {}
    GAMEMODE.GWRound.PlayerPoints = {}
    GAMEMODE.GWRound.PlayerPointsTotal = 0
    GAMEMODE.GWRound:UpdateSettings()
    GAMEMODE.GWRound:RoundPreGame()
    GAMEMODE.GWRound.GeneratedSpawnPointCount = 0
end)

hook.Add("PlayerDisconnected", "gw_PlayerDisconnected", function(ply)
    if GAMEMODE.GWRound then GAMEMODE.GWRound:DropFromRotation(ply) end
end)

-- a player who steps out to spectate (or back to unassigned) leaves this round too
hook.Add("OnPlayerChangedTeam", "gw_PlayerChangedTeam", function(ply, oldTeam, newTeam)
    if newTeam ~= TEAM_SPECTATOR and newTeam ~= TEAM_UNASSIGNED then return end
    if GAMEMODE.GWRound then GAMEMODE.GWRound:DropFromRotation(ply) end
end)

-- Take a player out of the rotation bookkeeping: the roster of the running round and
-- the weighted seeker draw, so neither touches someone who stopped taking part
function GWRound:DropFromRotation(ply)
    if not self.Roster then return end

    for i = #self.Roster, 1, -1 do
        if self.Roster[i] == ply then table.remove(self.Roster, i) end
    end

    if not self.PlayerPoints or not self.PlayerPointsTotal then return end

    local points = self.PlayerPoints[ply]
    if points == nil then return end

    -- keep the total in sync with what is left in the table
    self.PlayerPointsTotal = math.max(0, self.PlayerPointsTotal - points)
    self.PlayerPoints[ply] = nil
end

function GWRound:RoundPreGame()
    self:SetRoundState(GW_ROUND_PRE_GAME)
    hook.Run("GWPreGame")
    self:SetEndTime(CurTime() + self.PreGameDuration)
    timer.Create("gwPreGameTimer", self.PreGameDuration, 1,
                 function() self:RoundWaitForPlayers() end)
    timer.Simple(1, function() self:MeshController() end)
end

function GWRound:RoundWaitForPlayers()
    self:GetTeamRoster()

    -- do not start a round without enough players: the seeker rotation needs at least
    -- one seeker and one hider, and the configured minimum player count
    if #self.Roster < math.max(self.MinPlayer, GW_MIN_PLAYERS) then
        -- check again after half a second second
        timer.Simple(0.5, function() self:RoundWaitForPlayers() end)
        -- clear remaning npcs to save recources
        for k, v in pairs(ents.FindByClass(GW_WALKER_CLASS)) do v:Remove() end
        self:SetEndTime(CurTime() + 1)
        self:SetRoundState(GW_ROUND_WAITING_PLAYERS)
        return
    end

    -- hand out this round's seekers before anyone can spawn
    self:AssignSeekerRotation()

    self:RoundCreateWalkers()

end

function GWRound:RoundCreateWalkers()

    self:SetRoundState(GW_ROUND_CREATING_NPCS)
    hook.Run("GWCreating")

    self:UpdateSpawnPoints()

    local wave = 1
    local playerCount = player.GetCount()

    self.WalkerCount = 0
    self.MaxWalkers = self.BaseWalkers + (playerCount * self.WalkerPerPly)

    if #self.SpawnPoints > self.MaxWalkers then
        self:SpawnNPCWave()
        MsgN("GW Spawned ", self.WalkerCount, " NPCs in 1 wave.")
    else
        local wpw
        for w = 0, math.ceil(self.MaxWalkers / #self.SpawnPoints) - 1, 1 do
            wave = wave + 1
            timer.Simple(w * 5, function()
                wpw = self.WalkerCount
                self:SpawnNPCWave()
                MsgN("GW Spawned ", self.WalkerCount - wpw, " NPCs in wave ",
                     w + 1, ".")
            end)
        end
        wave = wave - 1
    end

    timer.Simple(5 * wave, function()
        self:SetRoundState(GW_ROUND_HIDE)
        hook.Run("GWHide")
        for _, v in pairs(team.GetPlayers(GW_TEAM_HIDING)) do v:Spawn() end
    end)

    timer.Simple(5 + (5 * wave), function()
        for _, v in pairs(team.GetPlayers(GW_TEAM_SEEKING)) do
            v:Spawn()
            v:SetPos(v:GetPos() + Vector(2, 2, 2)) -- move them a little bit to make avoid players work
            v:Freeze(true)
            v:GodEnable()
            v:SetAvoidPlayers(true)
        end
    end)
    timer.Simple(self.HideDuration + (5 * wave),
                 function() self:RoundStart() end)
    self:SetEndTime(CurTime() + self.HideDuration + (5 * wave))

    if self.MaxRounds > 0 then
        PrintMessage(HUD_PRINTTALK,
                     "Map will change in " .. self.MaxRounds -
                         GetGlobalInt("RoundNumber", 0) .. " rounds.")
    end
end

function GWRound:RoundStart()
    for _, v in pairs(team.GetPlayers(GW_TEAM_SEEKING)) do
        v:Freeze(false)
        v:SetAvoidPlayers(false)
        v:GodDisable()
    end

    timer.Create("RoundThink", 1, self.RoundDuration,
                 function() self:RoundThink() end)
    self.RoundTime = 1
    self:SetEndTime(CurTime() + self.RoundDuration)
    SetGlobalInt("RoundNumber", GetGlobalInt("RoundNumber", 0) + 1)

    self:SetRoundState(GW_ROUND_SEEK)
    hook.Run("GWSeek")
end

-- will be called every second
function GWRound:RoundThink()
    -- end conditions
    self.RoundTime = self.RoundTime + 1

    if self.RoundTime == self.RoundDuration then self:RoundEnd(false) end

    if team.NumPlayers(GW_TEAM_HIDING) < self.MinHiding or
        team.NumPlayers(GW_TEAM_SEEKING) < self.MinSeeking then self:RoundEnd() end

    local seekersWin = true
    for k, v in pairs(team.GetPlayers(GW_TEAM_HIDING)) do
        if v:Alive() then seekersWin = false end
    end

    local hidingWin = true
    for k, v in pairs(team.GetPlayers(GW_TEAM_SEEKING)) do
        if v:Alive() then hidingWin = false end
    end

    if seekersWin then self:RoundEnd(true) end

    if hidingWin then self:RoundEnd(false) end
end

function GWRound:RoundEnd(caught)
    hook.Run("GWOnRoundEnd", caught)

    if timer.Exists("RoundThink") then timer.Remove("RoundThink") end
    -- choose winner and stuff

    local postRoundDelay = 8

    if caught then
        GWNotifications:Add("gwVictory" .. team.GetName(GW_TEAM_SEEKING), "<font=gw_font_normal>" .. team.GetName(GW_TEAM_SEEKING) .. " Victory" .. "</font>", "", postRoundDelay)
        for _, v in pairs(team.GetPlayers(GW_TEAM_SEEKING)) do
            v:GWPlayTauntOnClients(ACT_GMOD_TAUNT_CHEER)
        end
        team.AddScore(GW_TEAM_SEEKING, 1)
    else
        GWNotifications:Add("gwVictory" .. team.GetName(GW_TEAM_HIDING), "<font=gw_font_normal>" .. team.GetName(GW_TEAM_HIDING) .. " Victory" .. "</font>", "", postRoundDelay)
        for _, v in pairs(team.GetPlayers(GW_TEAM_HIDING)) do
            v:GWPlayTauntOnClients(ACT_GMOD_TAUNT_CHEER)
            if v:Alive() then v:AddFrags(1) end -- if still alive as hiding after round give them one point (frag)
        end
        team.AddScore(GW_TEAM_HIDING, 1)
    end

    -- reset reroll protections and funcs
    for _, v in pairs(team.GetPlayers(GW_TEAM_HIDING)) do
        v:SetGWDiedInPrep(false)
        v:SetGWReRolledAbility(false)
    end

    timer.Create("gwPostRoundDelayTimer", postRoundDelay, 1, function() self:PostRound() end)
end

function GWRound:PostRound()

    if GetGlobalInt("RoundNumber", 0) >= self.MaxRounds and self.MaxRounds > 0 then
        MsgN("GW Round cap reached changing map..")
        if MapVote then
            MsgN("GW Mapvote detected starting vote!")
            MapVote.Start()
            return
        end
        game.LoadNextMap()
    end

    -- cleanup everythiung except generated spawn points
    game.CleanUpMap(false, {"info_player_start"})

    for _, walker in pairs(ents.FindByClass(GW_WALKER_CLASS)) do walker:Remove() end

    -- Remove some HL2 entities
    local hl2EntClasses = {
        "weapon_357",
        "weapon_pistol",
        "weapon_bugbait",
        "weapon_crossbow",
        "weapon_crowbar",
        "weapon_frag",
        "weapon_physcannon",
        "weapon_ar2",
        "weapon_rpg",
        "weapon_slam",
        "weapon_shotgun",
        "weapon_smg1",
        "weapon_stunstick"
    }

    for _, hl2EntClass in pairs(hl2EntClasses) do
        for _, hl2Ent in pairs(ents.FindByClass(hl2EntClass)) do hl2Ent:Remove() end
    end

    timer.Simple(self.PostRoundDuration,
                 function() self:RoundWaitForPlayers() end)
    self:SetEndTime(CurTime() + self.PostRoundDuration)
    self:SetRoundState(GW_ROUND_POST)
    hook.Run("GWPostRound")

    self:UpdateSettings()

    for _, v in pairs(self.Roster) do
        v:KillSilent()
    end
    -- teams are not swapped here any more: the seeker rotation assigns them when the
    -- next round starts (see AssignSeekerRotation)
end

local function BotToHider(ply)
    if ply:IsBot() then
        ply:SetTeam(GW_TEAM_HIDING)
    end
end

--Setup the seeker rotation by giving each player a point value and picking seekers by weighted random selection
function GWRound:SetSeekerByProbability()
    local seekerIndex = math.random(self.PlayerPointsTotal)
    local startIndex = 1
    for ply, points in pairs(self.PlayerPoints) do
        if seekerIndex < startIndex + points then
            self.PlayerPointsTotal = self.PlayerPointsTotal - self.PlayerPoints[ply]
            self.PlayerPoints[ply] = 0
            ply:SetTeam(GW_TEAM_SEEKING)
            return true
        end
        startIndex = startIndex + points
    end
    return false
end

-- Add points to all players in the roster and update the total points
function GWRound:AddPointsToPlayers(points)
    for _, ply in ipairs(self.Roster) do
        if self.PlayerPoints[ply] == nil then
            self.PlayerPoints[ply] = 0
        end
        self.PlayerPointsTotal = self.PlayerPointsTotal + points
        self.PlayerPoints[ply] = self.PlayerPoints[ply] + points
        -- print("GW Player " .. ply:Nick() .. " now has " .. self.PlayerPoints[ply] .. " points.")
    end
end

-- Players currently taking part in the game, ordered by a stable key so the rotation
-- is not at the mercy of join order
function GWRound:GetTeamRoster()
    local roster = {}

    for _, ply in pairs(player.GetAll()) do
        BotToHider(ply)
        local plyTeam = ply:Team()
        if plyTeam == GW_TEAM_HIDING or plyTeam == GW_TEAM_SEEKING then
            table.insert(roster, ply)
        end
    end
    self.Roster = roster
end

-- Pick this round's seekers out by weighted random selection and put every
-- other player on the hiding team
function GWRound:AssignSeekerRotation()
    self:GetTeamRoster()
    local playerCount = #self.Roster

    if playerCount < GW_MIN_PLAYERS then
        MsgN("GW Seeker swap skipped, not enough players taking part.")
        return false
    end

    for _, ply in ipairs(self.Roster) do ply:SetTeam(GW_TEAM_HIDING) end

    self:AddPointsToPlayers(1)

    -- someone always has to hide, so the seeker slots can never take the whole server
    local seekerCount = math.Clamp(self.SeekerCount, 1, playerCount - 1)
    for i = 1, seekerCount do
        self:SetSeekerByProbability()
    end
    return true
end

function GWRound:IsRoundActive()
    return self:IsCurrentState(GW_ROUND_CREATING_NPCS) or self:IsCurrentState(GW_ROUND_HIDE) or
               self:IsCurrentState(GW_ROUND_SEEK)
end

function GWRound:SpawnNPCWave()

    for _, v in pairs(self.SpawnPoints) do
        if self.WalkerCount >= self.MaxWalkers then break end

        local occupied = false
        for _, ent in pairs(ents.FindInBox(v:GetPos() + Vector(-16, -16, 0),
                                           v:GetPos() + Vector(16, 16, 72))) do
            if ent:GetClass() == GW_WALKER_CLASS then occupied = true end
        end

        if not occupied then
            local walker = ents.Create(GW_WALKER_CLASS)
            if not IsValid(walker) then break end
            walker:SetPos(v:GetPos())
            walker:Spawn()
            walker:Activate()
            self.WalkerCount = self.WalkerCount + 1
        end

    end

end

function GWRound:UpdateSettings()

    self.BaseWalkers = GetConVar("gw_basewalkeramount"):GetInt()
    self.WalkerPerPly = GetConVar("gw_walkerperplayer"):GetFloat()
    self.PreGameDuration = GetConVar("gw_pregameduration"):GetInt()
    self.RoundDuration = GetConVar("gw_roundduration"):GetInt()
    self.HideDuration = GetConVar("gw_hideduration"):GetInt()
    self.PostRoundDuration = GetConVar("gw_postroundduration"):GetInt()
    self.MaxRounds = GetConVar("gw_maxrounds"):GetInt()
    self.MinPlayer = GetConVar("gw_minplayer"):GetInt()
    self.SeekerCount = math.max(1, GetConVar("gw_seekercount"):GetInt())

    -- the seeker slots per round are fixed by gw_seekercount and handed out by the
    -- rotation, so a playable round just needs one player left on each team
    self.MinHiding = 1
    self.MinSeeking = 1
end

function GWRound:MeshController()
    if navmesh.IsLoaded() then
        MsgN("GW Navmesh loaded waiting for game to start.")
    else
        timer.Remove("gwPreGameTimer")
        self:SetRoundState(GW_ROUND_NAV_GEN)
        navmesh.BeginGeneration()
        -- force generate
        if not navmesh.IsGenerating() then
            self:UpdateSpawnPoints()

            local tr = util.TraceLine({
                start = self.SpawnPoints[1]:GetPos(),
                endpos = self.SpawnPoints[1]:GetPos() - Vector(0, 0, 100),
                filter = self.SpawnPoints[1]
            })

            local ent = ents.Create("info_player_start")
            ent:SetPos(tr.HitPos)
            ent:Spawn()
            navmesh.BeginGeneration()
        end

        if not navmesh.IsGenerating() then
            PrintMessage(HUD_PRINTCENTER,
                         "Guess Who Navmesh generation failed, try to reload the map a few times.\nIf it still fails try a diffrent map!")
        else
            timer.Create("gwNavmeshGen", 1, 0, function()
                PrintMessage(HUD_PRINTCENTER,
                             "Generating navmesh, this will take some time!\nUp to 10min (worst case) depending on map size and your system.\nYou will only need to do this once.")
            end)
        end
    end
end

function GWRound:UpdateSpawnPoints()
    self.SpawnPoints = ents.FindByClass("info_player_start")
    self.SpawnPoints = table.Add(self.SpawnPoints,
                                    ents.FindByClass("info_player_deathmatch"))
    self.SpawnPoints = table.Add(self.SpawnPoints,
                                    ents.FindByClass("info_player_combine"))
    self.SpawnPoints = table.Add(self.SpawnPoints,
                                    ents.FindByClass("info_player_rebel"))

    -- CS Maps
    self.SpawnPoints = table.Add(self.SpawnPoints, ents.FindByClass(
                                        "info_player_counterterrorist"))
    self.SpawnPoints = table.Add(self.SpawnPoints,
                                    ents.FindByClass("info_player_terrorist"))

    -- DOD Maps
    self.SpawnPoints = table.Add(self.SpawnPoints,
                                    ents.FindByClass("info_player_axis"))
    self.SpawnPoints = table.Add(self.SpawnPoints,
                                    ents.FindByClass("info_player_allies"))

    -- (Old) GMod Maps
    self.SpawnPoints = table.Add(self.SpawnPoints,
                                    ents.FindByClass("gmod_player_start"))

    -- TF Maps
    self.SpawnPoints = table.Add(self.SpawnPoints,
                                    ents.FindByClass("info_player_teamspawn"))

    -- INS Maps
    self.SpawnPoints = table.Add(self.SpawnPoints,
                                    ents.FindByClass("ins_spawnpoint"))

    -- AOC Maps
    self.SpawnPoints = table.Add(self.SpawnPoints,
                                    ents.FindByClass("aoc_spawnpoint"))

    -- Dystopia Maps
    self.SpawnPoints = table.Add(self.SpawnPoints,
                                    ents.FindByClass("dys_spawn_point"))

    -- PVKII Maps
    self.SpawnPoints = table.Add(self.SpawnPoints,
                                    ents.FindByClass("info_player_pirate"))
    self.SpawnPoints = table.Add(self.SpawnPoints,
                                    ents.FindByClass("info_player_viking"))
    self.SpawnPoints = table.Add(self.SpawnPoints,
                                    ents.FindByClass("info_player_knight"))

    -- DIPRIP Maps
    self.SpawnPoints = table.Add(self.SpawnPoints,
                                    ents.FindByClass("diprip_start_team_blue"))
    self.SpawnPoints = table.Add(self.SpawnPoints,
                                    ents.FindByClass("diprip_start_team_red"))

    -- OB Maps
    self.SpawnPoints = table.Add(self.SpawnPoints,
                                    ents.FindByClass("info_player_red"))
    self.SpawnPoints = table.Add(self.SpawnPoints,
                                    ents.FindByClass("info_player_blue"))

    -- SYN Maps
    self.SpawnPoints = table.Add(self.SpawnPoints,
                                    ents.FindByClass("info_player_coop"))

    -- ZPS Maps
    self.SpawnPoints = table.Add(self.SpawnPoints,
                                    ents.FindByClass("info_player_human"))
    self.SpawnPoints = table.Add(self.SpawnPoints,
                                    ents.FindByClass("info_player_zombie"))

    -- ZM Maps
    self.SpawnPoints = table.Add(self.SpawnPoints,
                                    ents.FindByClass("info_player_deathmatch"))
    self.SpawnPoints = table.Add(self.SpawnPoints, ents.FindByClass(
                                        "info_player_zombiemaster"))

    -- FOF Maps
    self.SpawnPoints = table.Add( self.SpawnPoints, ents.FindByClass("info_player_fof"))
    self.SpawnPoints = table.Add( self.SpawnPoints, ents.FindByClass("info_player_desperado"))
    self.SpawnPoints = table.Add( self.SpawnPoints, ents.FindByClass("info_player_vigilante"))

    -- L4D Maps
    self.SpawnPoints = table.Add( self.SpawnPoints, ents.FindByClass("info_survivor_rescue"))

    -- try to create more spawnpoints if we dont have enough
    if #self.SpawnPoints < 5 then
        local locations = {
            Vector(48, 0, 2),
            Vector(-48, 0, 2),
            Vector(0, 48, 2),
            Vector(0, -48, 2),
            Vector(48, 48, 2),
            Vector(48, -48, 2),
            Vector(-48, 48, 2),
            Vector(-48, -48, 2),
            Vector(96, 0, 2),
            Vector(-96, 0, 2),
            Vector(0, 96, 2),
            Vector(0, -96, 2),
            Vector(96, 96, 2),
            Vector(96, -96, 2),
            Vector(-96, 96, 2),
            Vector(-96, -96, 2),
        }

        for _, spawnPoint in pairs(self.SpawnPoints) do
            for _, locationOffset in pairs(locations) do
                local location = spawnPoint:GetPos() + locationOffset

                local tr = util.TraceHull({
                    start = location,
                    endpos = location,
                    maxs = Vector(16, 16, 72),
                    mins = Vector(-16, -16, 0),
                })

                if self.GeneratedSpawnPointCount < 16 and not tr.Hit then
                    local newSpawnPoint = ents.Create("info_player_start")
                    if not IsValid(newSpawnPoint) then break end
                    newSpawnPoint:SetPos(location)
                    newSpawnPoint:Spawn()
                    newSpawnPoint:Activate()
                    table.insert(self.SpawnPoints, newSpawnPoint)
                    self.GeneratedSpawnPointCount = self.GeneratedSpawnPointCount + 1
                end

            end
        end
    end

    local rand = math.random
    local n = #self.SpawnPoints

    while n > 2 do

        local k = rand(n) -- 1 <= k <= n

        self.SpawnPoints[n], self.SpawnPoints[k] = self.SpawnPoints[k],
                                                   self.SpawnPoints[n]
        n = n - 1
    end
end

function GWRound:SetRoundState(state)

    self.RoundState = state

    self:SendRoundState(state)

end

function GWRound:GetRoundState() return self.RoundState end

function GWRound:IsCurrentState(state) return self.RoundState == state end

function GWRound:SendRoundState(state, ply)

    net.Start("gwRoundState")
    net.WriteUInt(state, 8)
    return ply and net.Send(ply) or net.Broadcast()

end

function GWRound:SetEndTime(time) SetGlobalFloat("gwEndTime", time) end
