local logoMaterial = Material("vgui/gw/logo_main.png", "smooth")

local function CreatePlayPanel(parent, offsetX, offsetY, modelTable)
    local PlayPanel = vgui.Create("DPanel", parent)
    PlayPanel:SetPos(offsetX, offsetY)
    PlayPanel:SetSize(600, 360)
    function PlayPanel:Paint(w, h)
        draw.RoundedBox(0, 0, 0, w, h, team.GetColor(GW_TEAM_HIDING))
    end

    local PlayModel = vgui.Create("DModelPanel", PlayPanel)
    PlayModel:SetSize(600, 320)
    PlayModel:SetModel(modelTable[math.random(1, #modelTable)])
    PlayModel.Entity:SetAngles(Angle(0, 70, 0))
    local seq, dur = PlayModel.Entity:LookupSequence("gesture_wave")
    PlayModel.Entity:SetSequence(seq)
    timer.Simple(dur - 0.15, function()
        if not PlayModel.Entity then return end
        PlayModel.Entity:SetSequence("idle_all_01")
        PlayModel.Entity:SetAngles(Angle(0, 0, 0))
    end)

    function PlayModel:LayoutEntity(ent)
        self:RunAnimation()
    end

    local PlayButton = vgui.Create("DButton", PlayPanel)
    function PlayButton.DoClick()
        GAMEMODE:HideTeam()
        -- the round rotation hands out the seekers, joining just means taking part
        RunConsoleCommand("changeteam", GW_TEAM_HIDING)
    end
    PlayButton:SetText("")
    PlayButton:SetSize(600, 280)
    function PlayButton:Paint(w, h) return end

    local PlayLabel = vgui.Create("DLabel", PlayPanel)
    PlayLabel:SetSize(600, 40)
    PlayLabel:AlignBottom()
    PlayLabel:SetContentAlignment(5)
    function PlayLabel:Paint(w, h)
        draw.RoundedBox(0, 0, 0, w, h, G_GWColors.grey)
    end
    PlayLabel:SetFont("gw_font_small")
    PlayLabel:SetTextColor(G_GWColors.lightgrey)
    PlayLabel:SetText(GWLANG:Translate("teamselect_buttons_play") .. "(" ..
                          team.NumPlayers(GW_TEAM_HIDING) +
                          team.NumPlayers(GW_TEAM_SEEKING) .. ")")
    function PlayLabel:Think()
        self:SetText(GWLANG:Translate("teamselect_buttons_play") .. "(" ..
                            team.NumPlayers(GW_TEAM_HIDING) +
                            team.NumPlayers(GW_TEAM_SEEKING) .. ")")
    end
end

function GM:ShowTeam()

    if (IsValid(self.TeamSelectFrame)) then return end

    -- Simple team selection box
    local TeamSelectFrame = vgui.Create("DPanel")
    self.TeamSelectFrame = TeamSelectFrame
    TeamSelectFrame:SetPos(0, 0)
    TeamSelectFrame:SetSize(ScrW(), ScrH())
    TeamSelectFrame:Center()
    TeamSelectFrame:MakePopup()
    TeamSelectFrame:SetKeyboardInputEnabled(false)
    TeamSelectFrame.startTime = SysTime()

    function TeamSelectFrame:Paint(w, h)
        Derma_DrawBackgroundBlur(self, self.startTime)
    end

    function TeamSelectFrame:Think()
        if GAMEMODE.GWRound:IsCurrentState(GW_ROUND_NAV_GEN) then
            GAMEMODE:HideTeam()
        end
    end

    local topOffset = 200

    local links = {
        {
            GWLANG:Translate("teamselect_workshop_ref"),
            "http://steamcommunity.com/sharedfiles/filedetails/?id=480998235"
        }, {
            GWLANG:Translate("teamselect_workshop_changelog"),
            "http://steamcommunity.com/sharedfiles/filedetails/changelog/480998235"
        }, {
            GWLANG:Translate("teamselect_workshop_bug"),
            "http://steamcommunity.com/workshop/filedetails/discussion/480998235/523897653307060068/"
        },
        {GAMEMODE.GWConfig.ServerName, GAMEMODE.GWConfig.ServerUrl}
    }

    local linkOffsetY = topOffset

    for _, v in pairs(links) do
        local LinkButton = vgui.Create("DButton", TeamSelectFrame)
        LinkButton:SetPos(ScrW() / 2 - 620, linkOffsetY)
        LinkButton:SetSize(280, 40)
        LinkButton:SetFont("gw_font_small")
        LinkButton:SetText(v[1])
        LinkButton:SetTextColor(G_GWColors.lightgrey)
        function LinkButton.DoClick() gui.OpenURL(v[2]) end
        function LinkButton:Paint(w, h)
            draw.RoundedBox(0, 0, 0, w, h, G_GWColors.grey)
        end
        linkOffsetY = linkOffsetY + 80
    end

    local InfoBox = vgui.Create("DPanel", TeamSelectFrame)
    InfoBox:SetPos(ScrW() / 2 - 620, linkOffsetY)
    InfoBox:SetSize(280, 200)
    function InfoBox:Paint(w, h) draw.RoundedBox(0, 0, 0, w, h, G_GWColors.grey) end

    local InfoTitle = vgui.Create("DLabel", TeamSelectFrame)
    InfoTitle:SetContentAlignment(5)
    InfoTitle:SetPos(ScrW() / 2 - 620, linkOffsetY)
    InfoTitle:SetSize(280, 40)
    InfoTitle:SetFont("gw_font_medium")
    InfoTitle:SetText("News")
    InfoTitle:SetTextColor(G_GWColors.lightgrey)

    local InfoDescription = vgui.Create("DTextEntry", TeamSelectFrame)
    InfoDescription:SetPos(ScrW() / 2 - 620 + 5, linkOffsetY + 40)
    InfoDescription:SetSize(270, 160)
    InfoDescription:SetContentAlignment(5)
    InfoDescription:SetText(GAMEMODE.GWConfig.News)
    InfoDescription:SetPaintBackground(false)
    InfoDescription:SetMultiline(true)
    InfoDescription:SetFont("gw_font_small")
    InfoDescription:SetTextColor(G_GWColors.lightgrey)

    local controls = {}
    if input.LookupBinding("duck") then
        table.insert(controls, {
            string.upper(input.LookupBinding("duck")),
            GWLANG:Translate("teamselect_controls_sit")
        })
    end
    if input.LookupBinding("attack2") then
        table.insert(controls, {
            string.upper(input.LookupBinding("attack2")),
            GWLANG:Translate("teamselect_controls_ability")
        })
    end
    if input.LookupBinding("use") then
        table.insert(controls, {
            string.upper(input.LookupBinding("use")),
            GWLANG:Translate("teamselect_controls_change_model")
        })
    end
    if input.LookupBinding("gm_showhelp") then
        table.insert(controls, {
            string.upper(input.LookupBinding("gm_showhelp")),
            GWLANG:Translate("teamselect_controls_settings")
        })
    end
    if input.LookupBinding("gm_showteam") then
        table.insert(controls, {
            string.upper(input.LookupBinding("gm_showteam")),
            GWLANG:Translate("teamselect_controls_team")
        })
    end
    if input.LookupBinding("gm_showspare2") then
        table.insert(controls, {
            string.upper(input.LookupBinding("gm_showspare2")),
            GWLANG:Translate("teamselect_controls_random")
        })
    end
    if input.LookupBinding("menu") and input.LookupBinding("menu_context") then
        table.insert(controls, {
            string.upper(input.LookupBinding("menu")) .. " / " ..
                string.upper(input.LookupBinding("menu_context")),
            GWLANG:Translate("teamselect_controls_taunts")
        })
    end

    local controlsOffsetY = topOffset

    for _, v in pairs(controls) do
        local ControlKey = vgui.Create("DLabel", TeamSelectFrame)
        ControlKey:SetPos(ScrW() / 2 + 540, controlsOffsetY)
        ControlKey:SetSize(80, 40)
        ControlKey:SetFont("gw_font_smaller")
        ControlKey:SetText(v[1])
        ControlKey:SetTextColor(G_GWColors.lightgrey)
        ControlKey:SetContentAlignment(5)
        function ControlKey:Paint(w, h)
            draw.RoundedBox(0, 0, 0, w, h, G_GWColors.red)
        end

        local ControlDesc = vgui.Create("DLabel", TeamSelectFrame)
        ControlDesc:SetPos(ScrW() / 2 + 340, controlsOffsetY)
        ControlDesc:SetSize(200, 40)
        ControlDesc:SetFont("gw_font_small")
        ControlDesc:SetText(v[2])
        ControlDesc:SetTextColor(G_GWColors.lightgrey)
        ControlDesc:SetContentAlignment(5)
        function ControlDesc:Paint(w, h)
            draw.RoundedBox(0, 0, 0, w, h, G_GWColors.grey)
        end

        controlsOffsetY = controlsOffsetY + 80
    end

    local HeaderImage = vgui.Create("DImage", TeamSelectFrame)
    HeaderImage:SetSize(600, 100)
    HeaderImage:SetPos(0, 40)
    HeaderImage:SetMaterial(logoMaterial)
    HeaderImage:CenterHorizontal()

    -- play panel
    CreatePlayPanel(TeamSelectFrame, ScrW() / 2 - 300, topOffset, GAMEMODE.GWConfig.HidingModels)

    -- spectate button
    local TeamSpectateButton = vgui.Create("DButton", TeamSelectFrame)
    TeamSpectateButton:SetPos(ScrW() / 2 - 300, topOffset + 400)
    TeamSpectateButton:SetSize(600, 40)
    TeamSpectateButton:SetFont("gw_font_small")
    TeamSpectateButton:SetText(GWLANG:Translate("teamselect_buttons_spectate"))
    TeamSpectateButton:SetTextColor(G_GWColors.lightgrey)
    function TeamSpectateButton.DoClick()
        GAMEMODE:HideTeam()
        RunConsoleCommand("changeteam", TEAM_SPECTATOR)
    end
    function TeamSpectateButton:Paint(w, h)
        draw.RoundedBox(0, 0, 0, w, h, G_GWColors.grey)
    end

    local CloseButton = vgui.Create("DButton", TeamSelectFrame)
    CloseButton:SetPos(ScrW() - 80, 40)
    CloseButton:SetSize(40, 40)
    CloseButton:SetFont("gw_font_medium")
    CloseButton:SetText("X")
    CloseButton:SetTextColor(G_GWColors.lightgrey)
    function CloseButton.DoClick() TeamSelectFrame:Remove() end
    function CloseButton:Paint(w, h)
        draw.RoundedBox(0, 0, 0, w, h, G_GWColors.grey)
    end

    local GMVersion = vgui.Create("DLabel", TeamSelectFrame)
    GMVersion:SetPos(ScrW() - 400, ScrH() - 40)
    GMVersion:SetSize(400, 40)
    GMVersion:SetFont("gw_font_medium")
    GMVersion:SetText("Version " .. GAMEMODE.Version)
    GMVersion:SetTextColor(G_GWColors.lightgrey)
    GMVersion:SetContentAlignment(6)
    function GMVersion:Paint(w, h) return end

end

function GM:HideTeam()
    if (IsValid(self.TeamSelectFrame)) then
        self.TeamSelectFrame:Remove()
        self.TeamSelectFrame = nil
    end
end
