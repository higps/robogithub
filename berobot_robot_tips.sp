#include <sourcemod>
#include <sdktools>
#pragma newdecls required
#pragma semicolon 1

bool g_CommandListReady[MAXPLAYERS + 1];

public Plugin myinfo =
{
    name = "berobot_robot_tips",
    author = "icebear",
    description = "Shows the Manned Machines command list",
    version = "0.1",
    url = "https://github.com/higps/robogithub"
};

public void OnPluginStart()
{
    LoadTranslations("berobot_robot_tips.phrases");

    RegConsoleCmd("sm_commands", Command_CommandList, "Shows the Manned Machines command list");

    for (int client = 1; client <= MaxClients; client++)
    {
        if (IsClientInGame(client) && !IsFakeClient(client))
        {
            g_CommandListReady[client] = PrepareCommandList(client);
        }
    }
}

public void OnMapStart()
{
    for (int client = 1; client <= MaxClients; client++)
    {
        g_CommandListReady[client] = false;
        if (IsClientInGame(client) && !IsFakeClient(client))
        {
            g_CommandListReady[client] = PrepareCommandList(client);
        }
    }
}

public void OnClientPutInServer(int client)
{
    g_CommandListReady[client] = false;
}

public void OnClientPostAdminCheck(int client)
{
    if (!IsFakeClient(client))
    {
        g_CommandListReady[client] = PrepareCommandList(client);
    }
}

public void OnClientDisconnect_Post(int client)
{
    g_CommandListReady[client] = false;
}

public Action Command_CommandList(int client, int args)
{
    if (client <= 0 || client > MaxClients || !IsClientInGame(client) || IsFakeClient(client))
    {
        return Plugin_Handled;
    }

    bool wasReady = g_CommandListReady[client];
    if (!PrepareCommandList(client))
    {
        PrintToChat(client, "[MM] The command list is currently unavailable.");
        return Plugin_Handled;
    }

    if (!wasReady || !g_CommandListReady[client])
    {
        PrintToChat(client, "[MM] The command list was updated. Please open it again in a moment.");
        g_CommandListReady[client] = true;
        return Plugin_Handled;
    }

    char title[1024];
    Format(title, sizeof(title), "%T", "Command list title", client);
    if (strlen(title) > 192)
    {
        LogError("Command list title exceeds the 192-byte MOTD limit for client %L", client);
        PrintToChat(client, "[MM] The command list is currently unavailable.");
        return Plugin_Handled;
    }

    char key[32];
    Format(key, sizeof(key), "mm_command_list_%d", client);
    ShowMOTDPanel(client, title, key, MOTDPANEL_TYPE_INDEX);
    return Plugin_Handled;
}

bool PrepareCommandList(int client)
{
    char text[4097];
    Format(text, sizeof(text), "%T", "Command list text", client);
    int length = strlen(text);
    if (length == 0 || length > 4095 || text[0] == '<'
        || StrContains(text, "http://", false) == 0 || StrContains(text, "https://", false) == 0)
    {
        LogError("Command list translation must be plain text between 1 and 4095 bytes for client %L", client);
        g_CommandListReady[client] = false;
        return false;
    }

    int table = FindStringTable("InfoPanel");
    if (table == INVALID_STRING_TABLE)
    {
        LogError("Cannot show command list: InfoPanel string table is unavailable");
        g_CommandListReady[client] = false;
        return false;
    }

    char key[32];
    Format(key, sizeof(key), "mm_command_list_%d", client);
    int index = FindStringIndex(table, key);
    if (index != INVALID_STRING_INDEX)
    {
        char existing[4097];
        GetStringTableData(table, index, existing, sizeof(existing));
        if (StrEqual(existing, text))
        {
            return true;
        }
    }
    else if (GetStringTableNumStrings(table) >= GetStringTableMaxStrings(table))
    {
        LogError("Cannot show command list: InfoPanel string table is full");
        g_CommandListReady[client] = false;
        return false;
    }

    bool wasLocked = LockStringTables(false);
    if (index == INVALID_STRING_INDEX)
    {
        AddToStringTable(table, key, text, length + 1);
    }
    else
    {
        SetStringTableData(table, index, text, length + 1);
    }
    LockStringTables(wasLocked);

    g_CommandListReady[client] = false;
    return true;
}

