/**
 * Sourcemod 1.7 Plugin Template
 */
#pragma semicolon 1
#include <sourcemod>

#include <tf2>
#include <sdkhooks>
#include <sdktools>

#pragma newdecls required

#include <tf2utils>
#include <tf_custom_attributes>

#define TF2LoadoutSlot_Primary 0
#define TF2LoadoutSlot_Melee 2
#define CHARGE_JUMP_ATTRIBUTE "demo jump while charge"
#define BASE_JUMPER_ITEM_INDEX 1101

bool g_bPlayerIsCharging[MAXPLAYERS + 1];
bool g_bAppliedChargeJump[MAXPLAYERS + 1];

public void OnMapStart() {
	for (int i = 1; i <= MaxClients; i++) {
		if (IsClientInGame(i)) {
			g_bPlayerIsCharging[i] = false;
			g_bAppliedChargeJump[i] = false;
		}
	}
	PrecacheSound("items/para_close.wav");
	PrecacheSound("items/para_open.wav");
}

public void TF2_OnConditionAdded(int client, TFCond condition) {
	if (condition != TFCond_Charging) {
		return;
	}

	g_bPlayerIsCharging[client] = HasChargeJumpAttribute(client);
}

public void TF2_OnConditionRemoved(int client, TFCond condition) {
	if (condition != TFCond_Charging) {
		return;
	}

	g_bPlayerIsCharging[client] = false;
}

bool HasChargeJumpAttribute(int client) {
	return WeaponHasChargeJumpAttribute(TF2Util_GetPlayerLoadoutEntity(client, TF2LoadoutSlot_Primary))
			|| WeaponHasChargeJumpAttribute(TF2Util_GetPlayerLoadoutEntity(client, TF2LoadoutSlot_Melee));
}

bool WeaponHasChargeJumpAttribute(int weapon) {
	if (!IsValidEntity(weapon) || !HasEntProp(weapon, Prop_Send, "m_AttributeList")) {
		return false;
	}

	char attr[16];
	if (!TF2CustAttr_GetString(weapon, CHARGE_JUMP_ATTRIBUTE, attr, sizeof(attr))) {
		return false;
	}

	return StringToInt(attr) != 0;
}

bool HasBaseJumperEquipped(int client) {
	int count = GetEntPropArraySize(client, Prop_Send, "m_hMyWeapons");
	for (int i = 0; i < count; i++) {
		int weapon = GetEntPropEnt(client, Prop_Send, "m_hMyWeapons", i);
		if (IsValidEntity(weapon) && GetEntProp(weapon, Prop_Send, "m_iItemDefinitionIndex") == BASE_JUMPER_ITEM_INDEX) {
			return true;
		}
	}
	return false;
}

public Action OnPlayerRunCmd(int client, int& buttons, int& impulse, float vel[3], float angles[3], int& weapon, int& subtype, int& cmdnum, int& tickcount, int& seed, int mouse[2]) {
    if (buttons & IN_JUMP) {
		if(g_bPlayerIsCharging[client] && !g_bAppliedChargeJump[client]) {
			if(GetEntityFlags(client) & FL_ONGROUND == 1) {
				float vec[3];
				GetEntPropVector(client, Prop_Data, "m_vecBaseVelocity", vec);
				vec[2] += 277.77;
				SetEntPropVector(client, Prop_Data, "m_vecBaseVelocity", vec);
			} else if (HasBaseJumperEquipped(client)) {
				if(TF2_IsPlayerInCondition(client, TFCond_Parachute)) {
					TF2_RemoveCondition(client, TFCond_Parachute);
					
					EmitSoundToAll("items/para_close.wav", client, SNDCHAN_WEAPON, SNDLEVEL_NORMAL, 0, 0.3);
				} else {
					TF2_AddCondition(client, TFCond_Parachute);
					
					EmitSoundToAll("items/para_open.wav", client, SNDCHAN_WEAPON, SNDLEVEL_NORMAL, 0, 1.0);
				}
			}
		}
		g_bAppliedChargeJump[client] = true;
		return Plugin_Changed;
    } else {
		g_bAppliedChargeJump[client] = false;
	}
    return Plugin_Continue;
}  
