#include <tf2>
#include <sourcemod>
#include <sdktools>
#include <sdkhooks>
#include <berobot_silent_logger>
#include <morecolors>
#include <berobot_constants>
#include <berobot>
#include <tf2_isPlayerInSpawn>


char LOG_TAGS[][] = {"VERBOSE", "INFO", "ERROR"};
enum (<<= 1)
{
    SML_VERBOSE = 1,
    SML_INFO,
    SML_ERROR
}
#include <berobot_core>
#pragma newdecls required
#pragma semicolon 1


public Plugin myinfo =
{
	name = "berobot_volunteer",
	author = "icebear",
	description = "",
	version = "0.1",
	url = "https://github.com/higps/robogithub"
};

methodmap VolunteerState < StringMap
{
    public VolunteerState() {
        return view_as<VolunteerState>(new StringMap());
    }

    property int UserId {
        public get(){ 
            int value;
            this.GetValue("UserId", value);
            return value;
        }
        public set(int value){
            this.SetValue("UserId", value);
        }
    }

    property int QueuePoints {
        public get(){ 
            int value;
            this.GetValue("QueuePoints", value);
            return value;
        }
        public set(int value){
            this.SetValue("QueuePoints", value);
        }
    }

    property bool Admin {
        public get(){ 
            bool value;
            this.GetValue("Admin", value);
            return value;
        }
        public set(bool value){
            this.SetValue("Admin", value);
        }
    }

    property bool Vip {
        public get(){ 
            bool value;
            this.GetValue("Vip", value);
            return value;
        }
        public set(bool value){
            this.SetValue("Vip", value);
        }
    }

    property bool Volunteered {
        public get(){ 
            bool value;
            this.GetValue("Volunteered", value);
            return value;
        }
        public set(bool value){
            this.SetValue("Volunteered", value);
        }
    }

    public void GetUserIdString(char steamId[10]){ 
        this.GetString("UserIdString", steamId, sizeof(steamId));
    }
    public void SetUserIdString(char value[10]){
        this.SetString("UserIdString", value);
    }

    public void GetSteamId(char steamId[64]){ 
        this.GetString("SteamId", steamId, sizeof(steamId));
    }
    public void SetSteamId(char value[64]){
        this.SetString("SteamId", value);
    }
}

ConVar _autoVolunteerTimeoutConVar;
int _autoVolunteerTimeout;
ConVar _autoVolunteerPriaoritizeAdminFlagConVar;
int _autoVolunteerAdminFlag;
ConVar _robocapTeamConVar;
int _robocapTeam;

StringMap _vipSteamIds;
StringMap _temporaryVipSteamIds;
bool _automaticVolunteerVoteIsInProgress;
Handle _countdownTimer;
int _countdownTarget;
Handle _autoVolunteerTimer;
bool _pickedOption[MAXPLAYERS + 1];
bool _volunteered[MAXPLAYERS + 1];

// tracks when the current round started and whether the round's initial robot-selection has already run,
// so later robot-switches this round can lose a smaller, time-decayed % of QP instead of a full reset.
float _roundStartTime;
bool _initialSelectionCompleted;

/**
 *  maps a (char steamId[64]) key to a (int queuePoints) valuelunteerStates
 */
StringMap _queuePoints;
bool g_block_volunteer = false;

bool _showQueuePointsHUD[MAXPLAYERS + 1] = {false, ...};
bool _selectionPhaseActive = false;

public void OnPluginStart()
{
    SMLoggerInit(LOG_TAGS, sizeof(LOG_TAGS), SML_ERROR, SML_FILE);
    SMLogTag(SML_INFO, "berobot_volunteer started at %i", GetTime());

    _autoVolunteerTimeoutConVar = CreateConVar("sm_auto_volunteer_timeout", "20", "duration the automatic volunteer-menu will be shown (in seconds) ('0' to disable)");
    _autoVolunteerTimeoutConVar.AddChangeHook(AutoVolunteerTimeoutCvarChangeHook);
    _autoVolunteerTimeout = GetConVarInt(_autoVolunteerTimeoutConVar);

    int defautlAdminFlag = ADMFLAG_ROOT;
    char defautlAdminFlagString[10];
    IntToString(defautlAdminFlag, defautlAdminFlagString, sizeof(defautlAdminFlagString));
    _autoVolunteerPriaoritizeAdminFlagConVar = CreateConVar("sm_auto_volunteer_prioitize_admin_flag", 
                                                            defautlAdminFlagString, 
                                                            "Users with this admin-flag get prioritized when picking volunteers. set to -1 to disable");
    _autoVolunteerPriaoritizeAdminFlagConVar.AddChangeHook(AutoVolunteerAdminFlagCvarChangeHook);
    _autoVolunteerAdminFlag = GetConVarInt(_autoVolunteerPriaoritizeAdminFlagConVar);

    RegAdminCmd("sm_setvolunteer", Command_SetVolunteer, ADMFLAG_SLAY, "sets the volunteer status to true/enabled");
    RegAdminCmd("sm_unsetvolunteer", Command_UnsetVolunteer, ADMFLAG_SLAY, "sets the volunteer status to false/disabled");
    RegAdminCmd("sm_vip", Command_TemporaryVip, ADMFLAG_SLAY, "temporarily grants VIP priority until the server restarts");
    RegAdminCmd("sm_reload_vip_volunteers", Command_ReloadVipVolunteers, ADMFLAG_SLAY, "reloads VIP-SteamIds from file");
    RegAdminCmd("sm_reload_queuepoints_volunteers", Command_ReloadQueuepointsVolunteers, ADMFLAG_SLAY, "reloads queuepoints from file");

    RegConsoleCmd("sm_queuepoints", Command_OutputQueuepoints, "outputs queuepoints into chat");
    RegConsoleCmd("sm_qp", Command_OutputQueuepoints, "outputs queuepoints into chat");
    RegConsoleCmd("sm_qhud", Command_ToggleQueuepointsHUD, "shows/hides Queue Points HUD (usage: !qhud true|false)");

    RegConsoleCmd("sm_volunteer", Command_Volunteer, "Volunters you to be a giant robot");
    RegConsoleCmd("sm_vlntr", Command_Volunteer, "Volunters you to be a giant robot");
    RegConsoleCmd("sm_join", Command_Volunteer, "Volunters you to be a giant robot");


    HookEvent("teamplay_point_captured", Event_Teamplay_Point_Captured, EventHookMode_Post);
    HookEvent("tf_game_over", Event_Teamplay_TF_Game_Over, EventHookMode_Post);
    HookEvent("teamplay_game_over", Event_Teamplay_TF_Game_Over, EventHookMode_Post);
    HookEvent("teamplay_round_start", Event_Teamplay_Round_Start, EventHookMode_Post);

    _temporaryVipSteamIds = new StringMap();
    LoadVipSteamIds();
    LoadQueuePointsFromFile();

    Reset();
}

public Action Event_Teamplay_Point_Captured(Event event, char[] name, bool dontBroadcast)
{

    UpdateQueuePointsOnCap();

}

public Action Event_Teamplay_TF_Game_Over(Event event, char[] name, bool dontBroadcast)
{
    g_block_volunteer = true;
// PrintToChatAll("GAME OVER");

}

public Action Event_Teamplay_Round_Start(Event event, char[] name, bool dontBroadcast)
{
    _roundStartTime = GetEngineTime();
    _initialSelectionCompleted = false;
}

public void MM_OnRobotSwitched(int client, const char[] oldRobot, const char[] newRobot)
{
    ResetQueuePointsForClient(client);
}


public void OnConfigsExecuted()
{
    _robocapTeamConVar = FindConVar(CONVAR_ROBOCAP_TEAM);
    _robocapTeamConVar.AddChangeHook(RobocapTeamCvarChangeHook);
    _robocapTeam = GetConVarInt(_robocapTeamConVar);
}

// public Action OnPlayerRunCmd(int client, int &buttons, int &impulse, float vel[3], float angles[3], int &weapon, int &subtype, int &cmdnum, int &tickcount, int &seed, int mouse[2])
// {
//     if (IsValidClient(client))
//     {
//         if (_selectionPhaseActive)
//         {
//             DrawQueuePointsHUD(client);
//         }
//         else if (_showQueuePointsHUD[client])
//         {
//             DrawQueuePointsHUD(client);
//         }
//     }
//     return Plugin_Continue;
// }

public void MM_OnClientResetting(int clientId)
{
    SMLogTag(SML_VERBOSE, "resetting volunteer status for client %i", clientId);

    _pickedOption[clientId] = false;
    _volunteered[clientId] = false;
    _showQueuePointsHUD[clientId] = false;
}

public void AutoVolunteerAdminFlagCvarChangeHook(ConVar convar, const char[] sOldValue, const char[] sNewValue)
{
    _autoVolunteerAdminFlag = StringToInt(sNewValue);
}

public void AutoVolunteerTimeoutCvarChangeHook(ConVar convar, const char[] sOldValue, const char[] sNewValue)
{
    _autoVolunteerTimeout = StringToInt(sNewValue);
}

public void RobocapTeamCvarChangeHook(ConVar convar, const char[] sOldValue, const char[] sNewValue)
{
    _robocapTeam = StringToInt(sNewValue);
}

public APLRes AskPluginLoad2(Handle myself, bool late, char[] error, int err_max)
{
    CreateNative("StartAutomaticVolunteerVote", Native_StartAutomaticVolunteerVote);
    CreateNative("AutomaticVolunteerVoteIsInProgress", Native_AutomaticVolunteerVoteIsInProgress);
    CreateNative("GetRandomVolunteer", Native_GetRandomVolunteer);
    return APLRes_Success;
}

public void OnMapStart()
{
    Reset();
    g_block_volunteer = false;
}

void Reset()
{
    _automaticVolunteerVoteIsInProgress = false;
    _selectionPhaseActive = false;
    _roundStartTime = GetEngineTime();
    _initialSelectionCompleted = false;
    for(int i = 0; i <= MAXPLAYERS; i++)
    {
        _volunteered[i] = false;
        _pickedOption[i] = false;
        _showQueuePointsHUD[i] = false;
    }
}

void LoadVipSteamIds()
{
    if (_vipSteamIds)
        delete _vipSteamIds;

    _vipSteamIds = new StringMap();
    File file = OpenFile("mm_volunteer_vip.txt", "r");
    if (file == null)
    {
        SMLogTag(SML_INFO, "VIPs could not be loaded, because file 'mm_volunteer_vip.txt' was not found", _vipSteamIds.Size);
        return;
    }

    while(!file.EndOfFile())
    {
        char steamId[64];
        file.ReadLine(steamId, sizeof(steamId));
        _vipSteamIds.SetValue(steamId, true);
    }
    CloseHandle(file);

    SMLogTag(SML_INFO, "%i VIPs loaded", _vipSteamIds.Size);
}

public Action Command_ReloadVipVolunteers(int client, int args)
{
    LoadVipSteamIds();
}

public Action Command_TemporaryVip(int client, int args)
{
    if (args < 1)
    {
        ReplyToCommand(client, "Usage: sm_vip <player_name or id>");
        return Plugin_Handled;
    }

    char target[MAX_TARGET_LENGTH];
    GetCmdArg(1, target, sizeof(target));

    char targetName[MAX_TARGET_LENGTH];
    int targetList[MAXPLAYERS];
    int targetCount;
    bool targetNameIsML;

    targetCount = ProcessTargetString(
        target,
        client,
        targetList,
        MAXPLAYERS,
        0,
        targetName,
        sizeof(targetName),
        targetNameIsML);

    if (targetCount <= 0)
    {
        ReplyToTargetError(client, targetCount);
        return Plugin_Handled;
    }

    for (int i = 0; i < targetCount; i++)
    {
        int targetClient = targetList[i];
        char steamId[64];
        if (!GetClientAuthId(targetClient, AuthId_Steam2, steamId, sizeof(steamId)))
        {
            ReplyToCommand(client, "Could not read Steam ID for %N.", targetClient);
            continue;
        }

        bool isTemporaryVip = false;
        if (_temporaryVipSteamIds.GetValue(steamId, isTemporaryVip) && isTemporaryVip)
        {
            _temporaryVipSteamIds.Remove(steamId);
            if (client > 0 && IsClientInGame(client))
            {
                char adminMessage[192];
                Format(adminMessage, sizeof(adminMessage), "Removed temporary VIP priority from %N.", targetClient);
                MM_PrintToChat(client, adminMessage);
            }
            else
                ReplyToCommand(client, "Removed temporary VIP priority from %N.", targetClient);

            MM_PrintToChat(targetClient, "Your temporary VIP priority has been removed.");
        }
        else
        {
            _temporaryVipSteamIds.SetValue(steamId, true);
            if (client > 0 && IsClientInGame(client))
            {
                char adminMessage[192];
                Format(adminMessage, sizeof(adminMessage), "%N is temporarily VIP until the server restarts.", targetClient);
                MM_PrintToChat(client, adminMessage);
            }
            else
                ReplyToCommand(client, "%N is temporarily VIP until the server restarts.", targetClient);

            MM_PrintToChat(targetClient, "You have been granted temporary VIP priority until the server restarts.");
        }
    }

    return Plugin_Handled;
}

public Action Command_ReloadQueuepointsVolunteers(int client, int args)
{
    LoadQueuePointsFromFile();
}

public Action Command_SetVolunteer(int client, int args)
{
    if (!IsEnabled())
    {
        MM_PrintToChat(client, "Unable to volunteer, robot-mode is not enabled");
        SMLogTag(SML_VERBOSE, "Command_SetVolunteer canceled for %L, because robot-mode is not enabled", client);
        return Plugin_Handled;
    }

    if (IsYTEnabled())
    {
        MM_PrintToChat(client, "Unable to volunteer, robot-mode is not enabled");
        SMLogTag(SML_VERBOSE, "Command_SetVolunteer cancled for %L, because robot-mode is not enabled", client);
        return Plugin_Handled;
    }

    char target[32];
    if(args < 1)
    {
        target = "";
    }
    else
        GetCmdArg(1, target, sizeof(target));

    VolunteerTargets(client, target, true);

    return Plugin_Handled;
}

public Action Command_UnsetVolunteer(int client, int args)
{
    if (!IsEnabled())
    {
        MM_PrintToChat(client, "Unable to volunteer, robot-mode is not enabled");
        SMLogTag(SML_VERBOSE, "Command_UnsetVolunteer cancled for %L, because robot-mode is not enabled", client);
        return Plugin_Handled;
    }

    char target[32];
    if(args < 1)
    {
        target = "";
    }
    else
        GetCmdArg(1, target, sizeof(target));

    VolunteerTargets(client, target, false);

    return Plugin_Handled;
}

public Action Command_Volunteer(int client, int args)
{
    SMLogTag(SML_VERBOSE, "Command_Volunteer called for %L", client);

    ConVar mode = FindConVar("sm_manned_machines_mode");

    if (mode != null && mode.IntValue == 2)
    {
        PrintCenterText(client, "No need to volunteer");
        return Plugin_Handled;
    }

    if (g_block_volunteer)
    {
        PrintCenterText(client, "Game is over, no need to volunteer");
        return Plugin_Handled;
    }

    if (!IsEnabled())
    {
        MM_PrintToChat(client, "Unable to volunteer, robot-mode is not enabled");
        SMLogTag(SML_VERBOSE, "Command_Volunteer cancled for %L, because robot-mode is not enabled", client);
        return Plugin_Handled;
    }
    //     if (IsYTEnabled())
    // {
    //     MM_PrintToChat(client, "Unable to volunteer, because Youtube mode is active");
    //     SMLogTag(SML_VERBOSE, "Command_Volunteer cancled for %L, because robot-mode is in youtube mode", client);
    //     return Plugin_Handled;
    // }

    // if (AutomaticVolunteerVoteIsInProgress()) 
    // {
    //     MM_PrintToChat(client, "Unable to volunteer, a vote for volunteers is in progress");
    //     return Plugin_Handled;
    // }

    char target[32];
    if(args < 1)
    {
        target = "";
    }
    else
        GetCmdArg(1, target, sizeof(target));


    if (!TF2Spawn_IsClientInSpawn(client) && IsPlayerAlive(client))
    {
        MM_PrintToChat(client, "You can only volunteer when in spawn or dead.");
        
    }else
    {
        VolunteerTargets(client, target, !_volunteered[client]);
    }

    return Plugin_Handled;
}

public Action Command_OutputQueuepoints(int client, int args)
{
    SMLogTag(SML_VERBOSE, "Command_OutputQueuepoints called for %L", client);

    if (args >= 1)
    {
        char arg[32];
        GetCmdArg(1, arg, sizeof(arg));

        if (StrEqual(arg, "hud", false))
        {
            _showQueuePointsHUD[client] = !_showQueuePointsHUD[client];
            if (_showQueuePointsHUD[client])
                MM_PrintToChat(client, "Queue Points HUD {green}ENABLED");
            else
                MM_PrintToChat(client, "Queue Points HUD {red}DISABLED");
            return Plugin_Handled;
        }
    }

    int ignored[1];
    ArrayList queuePointList = CreateSortedVolunteersList(ignored, 0);

    for(int i = 0; i < queuePointList.Length; i++)
    {
        VolunteerState state = queuePointList.Get(i);

        int clientId = GetClientOfUserId(state.UserId);
        PrintToChat(client, "%-64N %i (admin: %i; vip: %i; volunteered: %i)", clientId, state.QueuePoints, state.Admin, state.Vip, state.Volunteered);
    }

    delete queuePointList;
    return Plugin_Handled;
}

public Action Command_ToggleQueuepointsHUD(int client, int args)
{
    if (client <= 0 || !IsClientInGame(client))
    {
        ReplyToCommand(client, "[SM] This command can only be used in-game.");
        return Plugin_Handled;
    }

    if (args < 1)
    {
        _showQueuePointsHUD[client] = !_showQueuePointsHUD[client];
    }
    else
    {
        char arg[16];
        GetCmdArg(1, arg, sizeof(arg));

        if (StrEqual(arg, "true", false) || StrEqual(arg, "1", false) || StrEqual(arg, "on", false) || StrEqual(arg, "enable", false) || StrEqual(arg, "enabled", false))
        {
            _showQueuePointsHUD[client] = true;
        }
        else if (StrEqual(arg, "false", false) || StrEqual(arg, "0", false) || StrEqual(arg, "off", false) || StrEqual(arg, "disable", false) || StrEqual(arg, "disabled", false))
        {
            _showQueuePointsHUD[client] = false;
        }
        else
        {
            MM_PrintToChat(client, "Usage: !qhud true|false");
            return Plugin_Handled;
        }
    }

    if (_showQueuePointsHUD[client])
        MM_PrintToChat(client, "Queue Points HUD {green}ENABLED");
    else
        MM_PrintToChat(client, "Queue Points HUD {red}DISABLED");

    return Plugin_Handled;
}

public void VolunteerTargets(int client, char target[32], bool volunteering)
{
    int targetFilter = 0;
    if(target[0] == '\0')
    {
        target = "@me";
        targetFilter = COMMAND_FILTER_NO_IMMUNITY;
    }

    char target_name[MAX_TARGET_LENGTH];
    int target_list[MAXPLAYERS], target_count;
    bool tn_is_ml;

    if((target_count = ProcessTargetString(
          target,
          client,
          target_list,
          MAXPLAYERS,
          targetFilter,
          target_name,
          sizeof(target_name),
          tn_is_ml)) <= 0)
    {
        ReplyToTargetError(client, target_count);
        return;
    }

    for(int i = 0; i < target_count; i++)
    {
        int targetClientId = target_list[i];
        Volunteer(targetClientId, volunteering);
    }
}

public void Volunteer(int client, bool volunteering)
{
    _volunteered[client] = volunteering;
    _pickedOption[client] = true;


    if (volunteering)
        MM_PrintToChat(client, "You volunteered to be a robot.");
    else
    {
        MM_PrintToChat(client, "You no longer volunteer to be a robot.");
        UnmakeRobot(client);
    }

    EnsureRobotCount();
}

int Native_AutomaticVolunteerVoteIsInProgress(Handle plugin, int numParams)
{
    return _automaticVolunteerVoteIsInProgress;
}

int Native_GetRandomVolunteer(Handle plugin, int numParams)
{
    int length = GetNativeCell(2);
    int[] ignoredUserIds = new int[length];
    GetNativeArray(1, ignoredUserIds, length);
    SMLogTag(SML_VERBOSE, "Native_GetRandomVolunteer read %i ignroedClientIds", length);

    ArrayList pickedVolunteers = PickVolunteers(1, ignoredUserIds, length, false);    
    if (pickedVolunteers.Length <= 0)
    {
        delete pickedVolunteers;
        return -1;
    }

    VolunteerState state = pickedVolunteers.Get(0);
    int clientId = GetClientOfUserId(state.UserId);
    SMLogTag(SML_VERBOSE, "Native_GetRandomVolunteer picked %L", clientId);

    delete pickedVolunteers;

    return clientId;
}

int Native_StartAutomaticVolunteerVote(Handle plugin, int numParams)
{
    _automaticVolunteerVoteIsInProgress = true;
    _selectionPhaseActive = true;
    for(int i = 1; i <= MaxClients; i++)
    {
        if (!IsValidClient(i) || !IsClientInGame(i))
            continue;
        if (_pickedOption[i])
        {
            if (_volunteered[i])
                MM_PrintToChat(i, "You already volunteered to be a robot. type '!join' to cancel your volunteer-state.");
            else
                MM_PrintToChat(i, "You already decided not volunteering to be a robot. type '!join' to volunteer again.");
            continue;
        }

        Menu_AutomaticVolunteer(i);
    }

    _countdownTarget = GetTime() + _autoVolunteerTimeout;
    _autoVolunteerTimer = CreateTimer(float(_autoVolunteerTimeout), Timer_VolunteerAutomaticVolunteers);
    _countdownTimer = CreateTimer(1.0, Timer_Countdown, _, TIMER_REPEAT);
    TriggerTimer(_countdownTimer, true);
}

Action Timer_Countdown(Handle timer)
{
    int remainingSeconds = _countdownTarget - GetTime();
    if (remainingSeconds < 0)
        return Plugin_Stop;
        
    int volunteerCount = CountVolunteers();
    char verb[5];
    if (volunteerCount == 1)
        verb = "has";
    else
        verb = "have";
    PrintCenterTextAll("%i seconds left to vote. %i/%i %s volunteered so far. Random volunteers are picked to be robots.", remainingSeconds, volunteerCount, _robocapTeam, verb);
    
    return Plugin_Continue;
}

Action Timer_VolunteerAutomaticVolunteers(Handle timer)
{
    if (_countdownTimer != null)
    {
        KillTimer(_countdownTimer);
        _countdownTimer = null;
    }
    VolunteerAutomaticVolunteers();
}

int CountVolunteers()
{
    int count = 0;
    for(int i = 0; i <= MaxClients; i++)
    {
        if (!_volunteered[i])
            continue;
        
        count++;
    }

    return count;
}

void VolunteerAutomaticVolunteers()
{
    int[] ignoredUserIds = new int[1];
    ConVar mode = FindConVar("sm_manned_machines_mode");
    bool pickNonvolunteers = mode == null || mode.IntValue != 3;
    ArrayList pickedVolunteers = PickVolunteers(_robocapTeam, ignoredUserIds, 0, pickNonvolunteers);

    int[] volunteerArray = new int[pickedVolunteers.Length];
    for(int i = 0; i < pickedVolunteers.Length; i++)
    {
        VolunteerState state = pickedVolunteers.Get(i);
        volunteerArray[i] = state.UserId;
        SMLogTag(SML_VERBOSE, "setting %L as volunteered", GetClientOfUserId(volunteerArray[i]));
    }
    SetVolunteers(volunteerArray, pickedVolunteers.Length);

    delete pickedVolunteers;

    SMLogTag(SML_VERBOSE, "setting _automaticVolunteerVoteIsInProgress to false");
    _automaticVolunteerVoteIsInProgress = false;
    _selectionPhaseActive = false;

    // any robot switches after this point (mid-round manual picks) use the QP decay formula instead of a full reset.
    _initialSelectionCompleted = true;
}

/**
 * picks volunteers, based on admin-/vip-/volunteer-status 
 * 
 * @param neededVolunteers           amount of needed volunteers
 * @param ignoredUserIds           array of userIds that should be ignored (can't ever get picked)
 * @param ignoredUserIdsLength     length of the ignoredUserIds-array
 * @param pickNonvolunteers          indicates if nonvolunteers should be picked, if not enough people volunteered (default: true)
 * @return                           returns a ArrayList of VolunteerStates
 */
ArrayList PickVolunteers(int neededVolunteers, int[] ignoredUserIds, int ignoredUserIdsLength, bool pickNonvolunteers = true)
{
    ArrayList volunteers = CreateSortedVolunteersList(ignoredUserIds, ignoredUserIdsLength, pickNonvolunteers);
    int selectedCount = neededVolunteers;
    if (selectedCount > volunteers.Length)
        selectedCount = volunteers.Length;

    for(int i = 0; i < selectedCount; i++)
    {
        VolunteerState selectedState = volunteers.Get(i);
        int selectedClient = GetClientOfUserId(selectedState.UserId);
        if (IsValidClient(selectedClient))
        {
            BroadcastQueueDebugToAllConsoles("%N selected for robot with %i queue points (rank %i/%i)", selectedClient, selectedState.QueuePoints, i + 1, volunteers.Length);
        }
    }

    if (volunteers.Length > selectedCount)
    {
        VolunteerState cutoffState = volunteers.Get(selectedCount);
        int cutoffClient = GetClientOfUserId(cutoffState.UserId);
        if (IsValidClient(cutoffClient))
        {
            BroadcastQueueDebugToAllConsoles("Next in line (not selected): %N with %i queue points (rank %i/%i)", cutoffClient, cutoffState.QueuePoints, selectedCount + 1, volunteers.Length);
        }
    }
    
    if (volunteers.Length > neededVolunteers)
    {
        volunteers.SortCustom(VolunteerStateComparision);

        UpdateQueuePoints(volunteers, neededVolunteers);

        volunteers.Resize(neededVolunteers);
    }
    else
    {
        UpdateQueuePoints(volunteers, neededVolunteers);
    }

    for(int volunteerIndex = 0; volunteerIndex < volunteers.Length; volunteerIndex++)
    {
        VolunteerState state = volunteers.Get(volunteerIndex);
        int clientId = GetClientOfUserId(state.UserId);
        SMLogTag(SML_VERBOSE, "%L was picked with %i queuepoints (Admin: %i; Vip: %i; Volunteered: %i)", clientId, state.QueuePoints, state.Admin, state.Vip, state.Volunteered);
    }
    
    return volunteers;
}

ArrayList CreateSortedVolunteersList(int[] ignoredUserIds, int ignoredUserIdsLength, bool pickNonvolunteers = true)
{
    StringMap ignoredUserIdLookup = new StringMap();
    for(int i = 0; i < ignoredUserIdsLength; i++)
    {
        int ignoredUserId = ignoredUserIds[i];
        char str[10];
        IntToString(ignoredUserId, str, 10);

        SMLogTag(SML_VERBOSE, "adding %s for %i to ignored volunteers", str, GetClientOfUserId(ignoredUserId));
        ignoredUserIdLookup.SetValue(str, true);
    }

    ArrayList volunteers = new ArrayList();
    
    for(int i = 0; i <= MaxClients; i++)
    {
        if (!IsValidClient(i))
            continue;
        if (!IsClientInGame(i))
            continue;

        int userId = GetClientUserId(i);
        char str[10];
        IntToString(userId, str, 10);
        bool value;
        if (ignoredUserIdLookup.GetValue(str, value))
        {
            SMLogTag(SML_VERBOSE, "ignoring %L for picking volunteers", i);
            continue;
        }

        VolunteerState state = new VolunteerState();
        state.UserId = userId;

        char steamId[64];
        if (!GetClientAuthId(i, AuthId_Steam2, steamId, sizeof(steamId)))
        {
            SMLogTag(SML_ERROR, "could not read steamid for %L. ignoring queue points", i);
            continue;
        }
        SMLogTag(SML_VERBOSE, "read steamid for %L: %s", i, steamId);

        state.SetSteamId(steamId);
        state.SetUserIdString(str);
        int queuePoints;
        _queuePoints.GetValue(steamId, queuePoints);
        state.QueuePoints = queuePoints;
        SMLogTag(SML_VERBOSE, "%L with steamid %s has %i Queuepoints", i, steamId, queuePoints);

        bool isVip = _vipSteamIds.GetValue(steamId, value);
        if (!isVip)
            isVip = _temporaryVipSteamIds.GetValue(steamId, value);
        if (isVip)
        {
            SMLogTag(SML_VERBOSE, "%L gets prioritized, because they are a vip", i);
            state.Vip = true;
        }

        if (!_volunteered[i])
        {
            SMLogTag(SML_VERBOSE, "%L has not volunteered", i);
            if (pickNonvolunteers)
                volunteers.Push(state);
            continue;
        }

        state.Volunteered = true;
        volunteers.Push(state);

        bool isAdmin = false;
        if (_autoVolunteerAdminFlag >= 0)
        {
            int userflags = GetUserFlagBits(i);
            if (userflags & _autoVolunteerAdminFlag)
            {
                SMLogTag(SML_VERBOSE, "%L has volunteered and gets prioritized, because they have admin-flag %i", i, _autoVolunteerAdminFlag);
                state.Admin = true;
            }
        }

        SMLogTag(SML_VERBOSE, "%L has volunteered", i);
    }

    delete ignoredUserIdLookup;
    volunteers.SortCustom(VolunteerStateComparision);
    
    return volunteers;
}

void UpdateQueuePoints(ArrayList volunteers, int neededVolunteers)
{
    for(int volunteerIndex = 0; volunteerIndex < volunteers.Length; volunteerIndex++)
    {
        VolunteerState state = view_as<VolunteerState>(volunteers.Get(volunteerIndex));

        char steamId[64];
        state.GetSteamId(steamId);

        int clientId = GetClientOfUserId(state.UserId);
        int newQueuepoints;
        if (volunteerIndex < neededVolunteers)
        {
            if (IsAnyRobot(clientId))
            {
                newQueuepoints = 0;
            }else
            {
                 newQueuepoints = state.QueuePoints + 1;
            }
            // PrintToChatAll("%N was robot and got points set to 0!", clientId);
            SMLogTag(SML_VERBOSE, "resetting Queuepoints for %L with steamid %s", clientId, steamId);
        }
        else
        {
            newQueuepoints = state.QueuePoints + 1;
            SMLogTag(SML_VERBOSE, "increasing Queuepoints for %L with steamid %s to %i", clientId, steamId, newQueuepoints);
        }
        
        _queuePoints.SetValue(steamId, newQueuepoints);
    }
    SaveQueuePointsToFile();
}

//This updates all players QP except those playing as robots

void UpdateQueuePointsOnCap()
{
	for(int i = 1; i <= MaxClients; i++)
	{
		if(IsValidClient(i) && !IsAnyRobot(i))
		{


            char steamId[64];
            if (!GetClientAuthId(i, AuthId_Steam2, steamId, sizeof(steamId)))
                continue;
            // int clientId = GetClientOfUserId(i);
            int queuePoints;
            int newQueuepoints;
            _queuePoints.GetValue(steamId, queuePoints);
            
            newQueuepoints = queuePoints + 1;
            _queuePoints.SetValue(steamId, newQueuepoints);
            SMLogTag(SML_VERBOSE, "increasing Queuepoints for %L with steamid %s to %i mid round", i, steamId, newQueuepoints);
            //if (!IsFakeClient(i)) PrintToChatAll("QP for %N was %i steamID: %s\nNew QP %i", i, queuePoints, steamId, newQueuepoints);
        }
    }

    SaveQueuePointsToFile();
}

void ResetQueuePointsForClient(int client)
{
    if (!IsValidClient(client) || !IsClientInGame(client))
        return;

    char steamId[64];
    if (!GetClientAuthId(client, AuthId_Steam2, steamId, sizeof(steamId)))
        return;

    // Re-load first so we do not overwrite newer on-disk values with stale in-memory state.
    LoadQueuePointsFromFile();
    int oldQueuePoints = 0;
    _queuePoints.GetValue(steamId, oldQueuePoints);

    int newQueuePoints;
    if (!_initialSelectionCompleted)
    {
        newQueuePoints = 0;
        _queuePoints.SetValue(steamId, newQueuePoints);
        SaveQueuePointsToFile();

        BroadcastQueueDebugToAllConsoles("%N was a robot with %i amount of points, this was set to 0", client, oldQueuePoints);
        SMLogTag(SML_VERBOSE, "reset Queuepoints for %L with steamid %s to 0 (initial robot selection)", client, steamId);
        return;
    }

    float elapsedSeconds = GetEngineTime() - _roundStartTime;
    float decayPercent = GetQueuePointsDecayPercent(elapsedSeconds);
    int pointsLost = RoundToNearest(oldQueuePoints * (decayPercent / 100.0));
    newQueuePoints = oldQueuePoints - pointsLost;

    _queuePoints.SetValue(steamId, newQueuePoints);
    SaveQueuePointsToFile();

    BroadcastQueueDebugToAllConsoles("%N was a robot with %i amount of points, lost %i points (%.1f%% after %.0fs into the round), now at %i", client, oldQueuePoints, pointsLost, decayPercent, elapsedSeconds, newQueuePoints);
    SMLogTag(SML_VERBOSE, "decayed Queuepoints for %L with steamid %s from %i to %i (%.1f%% loss after %.0fs, robot selected mid-round)", client, steamId, oldQueuePoints, newQueuePoints, decayPercent, elapsedSeconds);
}

/**
 * returns the % of QP that should be deducted, based on elapsed round time.
 * 100% at round start, linearly decreasing to a 5% floor at 15 minutes (900s) and beyond.
 */
float MAX_PERCENT = 100.0;
float MIN_PERCENT = 5.0;
float DECAY_DURATION_SECONDS = 900.0;
float GetQueuePointsDecayPercent(float elapsedSeconds)
{
    
    if (elapsedSeconds <= 0.0)
        return MAX_PERCENT;
    if (elapsedSeconds >= DECAY_DURATION_SECONDS)
        return MIN_PERCENT;

    return MAX_PERCENT - ((MAX_PERCENT - MIN_PERCENT) / DECAY_DURATION_SECONDS) * elapsedSeconds;
}

int VolunteerStateComparision(int index1, int index2, Handle array, Handle hndl)
{
    ArrayList list = view_as<ArrayList>(array); 
    VolunteerState a = view_as<VolunteerState>(list.Get(index1));
    VolunteerState b = view_as<VolunteerState>(list.Get(index2));
    
    // volunteering is required before VIP or admin priority can apply
    if (a.Volunteered && !b.Volunteered)
        return -1;
    if (!a.Volunteered && b.Volunteered)
        return 1;

    if (a.Vip && !b.Vip)
        return -1;
    if (!a.Vip && b.Vip)
        return 1;

    if (a.Admin && !b.Admin)
        return -1;
    if (!a.Admin && b.Admin)
        return 1;

    if (a.QueuePoints < b.QueuePoints)
        return 1;
    if (a.QueuePoints > b.QueuePoints)
        return -1;
    return 0;
}

void SaveQueuePointsToFile()
{
    File file = OpenFile("mm_volunteer_queuepoints.txt", "w+");
    if (file == null)
    {
        SMLogTag(SML_ERROR, "Queuepoints could not be saved, because file 'mm_volunteer_queuepoints.txt' could not be opend for writing.");
        return;
    }

    StringMapSnapshot snapshot = _queuePoints.Snapshot();
    for(int i = 0; i < snapshot.Length; i++)
    {
        char key[64];
        snapshot.GetKey(i, key, sizeof(key));
        int queuePoints;
        _queuePoints.GetValue(key, queuePoints);
        
        bool success = file.WriteLine("%s", key);
        if (!success)
        {
            SMLogTag(SML_ERROR, "could not write steamid line for '%s,%i'", key, queuePoints);
            
            delete snapshot;
            CloseHandle(file);

            return;
        }
        success = file.WriteLine("%i", queuePoints);
        if (!success)
        {
            SMLogTag(SML_ERROR, "could not write queuepoints line for '%s,%i'", key, queuePoints);
            
            delete snapshot;
            CloseHandle(file);

            return;
        }

        file.WriteLine("");
    }
    delete snapshot;

    file.Flush();
    CloseHandle(file);

    SMLogTag(SML_VERBOSE, "%i Queuepoints saved to file 'mm_volunteer_queuepoints.txt'", _queuePoints.Size);
}

void LoadQueuePointsFromFile()
{
    _queuePoints = new StringMap();

    File file = OpenFile("mm_volunteer_queuepoints.txt", "r");
    if (file == null)
    {
        SMLogTag(SML_INFO, "Queuepoints could not be loaded, because file 'mm_volunteer_queuepoints.txt' could not be opend for reading.");
        return;
    }

    int lineNumber = 0;
    while(!file.EndOfFile())
    {
        lineNumber++;

        char steamId[64];
        bool success = file.ReadLine(steamId, sizeof(steamId));
        if (!success)
        {
            SMLogTag(SML_VERBOSE, "could not read steamId line: %i", lineNumber);
            break;
        }
        CutAtNewLine(steamId, sizeof(steamId));
        SMLogTag(SML_VERBOSE, "read steamId %s", steamId);

        lineNumber++;
        char queuepointsString[10];
        success = file.ReadLine(queuepointsString, sizeof(queuepointsString));
        if (!success)
        {
            SMLogTag(SML_ERROR, "could not read queuepoints line: %i", lineNumber);
            break;
        }
        CutAtNewLine(queuepointsString, sizeof(queuepointsString));
        SMLogTag(SML_VERBOSE, "read queuepoints %s", queuepointsString);
        
        lineNumber++;
        char emptyLine[2];
        file.ReadLine(emptyLine, sizeof(emptyLine));
        CutAtNewLine(emptyLine, sizeof(emptyLine));
        SMLogTag(SML_VERBOSE, "read separator %s", emptyLine);
        SMLogTag(SML_VERBOSE, "read steamId %s; queuepoints %s", steamId, queuepointsString);

        int queuepoints = StringToInt(queuepointsString);        
        _queuePoints.SetValue(steamId, queuepoints);
    }

    CloseHandle(file);

    SMLogTag(SML_INFO, "%i Queuepoints loaded from file 'mm_volunteer_queuepoints.txt'", _queuePoints.Size);
}

void CutAtNewLine(char[] str, int length)
{
    for(int i = 0; i < length; i++)
    {
        if (str[i] == '\n' || str[i] == '\r')
        {
            str[i] = '\0';
            return;
        }
    }
}

bool EveryClientAnsweredVote()
{
    for(int i = 1; i <= MaxClients; i++)
    {        
        if (!IsValidClient(i) || !IsClientInGame(i))
            continue;
        if (!_pickedOption[i])
            return false;
    }

    return true;
}

void BroadcastQueueDebugToAllConsoles(const char[] format, any ...)
{
    char message[256];
    VFormat(message, sizeof(message), format, 2);

    for(int i = 1; i <= MaxClients; i++)
    {
        if (!IsValidClient(i) || !IsClientInGame(i))
            continue;

        PrintToConsole(i, "%s", message);
    }
}

Action Menu_AutomaticVolunteer(int client)
{
    Menu menu = new Menu(MenuHandler);

    menu.SetTitle("Do you want to play as a robot?");
    menu.ExitButton = false;

    menu.AddItem(MENU_ANSWER_YES, "Yes");
    menu.AddItem(MENU_ANSWER_NO, "No");

    int timeout = _autoVolunteerTimeout;
    menu.Display(client, timeout);
    SMLogTag(SML_VERBOSE, "AutomaticVolunteer-menu displayed to %L for %i seconds", client, timeout);

    return Plugin_Handled;
}

public int MenuHandler(Menu menu, MenuAction action, int param1, int param2)
{
    /* If an option was selected, tell the client about the item. */
    if(action == MenuAction_Select)
    {
        char answer[32];
        bool found = menu.GetItem(param2, answer, sizeof(answer));
        PrintToConsole(param1, "You selected item: %d (found? %d answer: %s)", param2, found, answer);

        _volunteered[param1] = StrEqual(answer, MENU_ANSWER_YES);
        _pickedOption[param1] = true;
        if (EveryClientAnsweredVote())
        {
            KillTimer(_autoVolunteerTimer);
            if (_countdownTimer != null)
            {
                KillTimer(_countdownTimer);
                _countdownTimer = null;
            }
            VolunteerAutomaticVolunteers();
        }
    }
    /* If the menu was cancelled, print a message to the server about it. */
    else if(action == MenuAction_Cancel)
    {
        _volunteered[param1] = false;
    }

    /* If the menu has ended, destroy it */
    else if(action == MenuAction_End)
    {
        delete menu;
    }
}

// void DrawQueuePointsHUD(int client)
// {
//     char steamId[64];
//     if (!GetClientAuthId(client, AuthId_Steam2, steamId, sizeof(steamId)))
//         return;

//     int myQueuePoints = 0;
//     _queuePoints.GetValue(steamId, myQueuePoints);

//     int currentRobots = GetCurrentRobotCount();
//     int maxRobots = GetRobotCountPerTeam();
//     int availableSlots = maxRobots - currentRobots;

//     char sHUDText[512];
//     Format(sHUDText, sizeof(sHUDText), "Your Queue Points: %i\n", myQueuePoints);
//     Format(sHUDText, sizeof(sHUDText), "%sRobots: %i / %i (Slots Available: %i)\nType !qhud to hide hud\n", sHUDText, currentRobots, maxRobots, availableSlots);

//     int ignored[1];
//     ArrayList sortedList = CreateSortedVolunteersList(ignored, 0);
//     sortedList.SortCustom(VolunteerStateComparision);

//     int myRank = 0;
//     for(int i = 0; i < sortedList.Length; i++)
//     {
//         VolunteerState state = sortedList.Get(i);
//         char stateId[64];
//         state.GetSteamId(stateId);
//         if (StrEqual(steamId, stateId, false))
//         {
//             myRank = i + 1;
//             break;
//         }
//     }

//     if (myRank > 0)
//     {
//         Format(sHUDText, sizeof(sHUDText), "%s\nYour Rank: %i / %i", sHUDText, myRank, sortedList.Length);

//         if (availableSlots <= 0)
//         {
//             Format(sHUDText, sizeof(sHUDText), "%s\nChance: NO (No open robot slots)", sHUDText);
//         }
//         else if (myRank <= availableSlots)
//         {
//             Format(sHUDText, sizeof(sHUDText), "%s\nChance: HIGH (You are in a robot slot)", sHUDText);
//         }
//         else
//         {
//             Format(sHUDText, sizeof(sHUDText), "%s\nChance: LOW (Need %i more slot(s))", sHUDText, myRank - availableSlots);
//         }
//     }
//     else
//     {
//         Format(sHUDText, sizeof(sHUDText), "%s\nYour Rank: Not in queue", sHUDText);
//         Format(sHUDText, sizeof(sHUDText), "%s\nChance: NONE (Use !join to volunteer)", sHUDText);
//     }

//     SetHudTextParams(0.02, 0.05, 0.1, 255, 255, 255, 255);
//     ShowHudText(client, -1, sHUDText);

//     delete sortedList;
// }