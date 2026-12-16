/********************************************************************************************
* Plugin	: L4DVSAutoSpectateOnAFK
* Game		: Left 4 Dead 1/2
* Purpose	: This plugins forces AFK players to spectate, and later it kicks them. Admins 
* 			  are inmune to kick.
*********************************************************************************************/
#pragma semicolon 1
#pragma newdecls required
#include <sourcemod>
#include <sdktools>
#include <left4dhooks>
#include <multicolors>
#define PLUGIN_VERSION "2.7-2026/12/5"

public Plugin myinfo = 
{
	name = "[L4D1/2] VS Auto-spectate on AFK",
	author = "djromero (SkyDavid, David Romero) & Harry",
	description = "Auto-spectate for AFK players on VS mode",
	version = PLUGIN_VERSION,
	url = "https://steamcommunity.com/profiles/76561198026784913/"
}

bool g_bLate, g_bL4D2Version;
public APLRes AskPluginLoad2(Handle myself, bool late, char[] error, int err_max) 
{
	// Checks to see if the game is a L4D game. If it is, check if its the sequel. L4DVersion is L4D if false, L4D2 if true.
	EngineVersion test = GetEngineVersion();
	if( test == Engine_Left4Dead)
		g_bL4D2Version = false;
	else if (test == Engine_Left4Dead2 )
		g_bL4D2Version = true;
	else
	{
		strcopy(error, err_max, "Plugin only supports Left 4 Dead 1 & 2.");
		return APLRes_SilentFailure;
	}

	g_bLate = late;
	return APLRes_Success;
}

// For cvars
ConVar g_hAfkWarnSpecTime, g_hAfkSpecTime, g_hAfkWarnKickTime, g_hAfkKickTime,
 	g_hAfkCheckInterval, g_hAfkKickEnabled, g_hAfkSaferoomIgnore, 
	g_hImmuneAccess, g_hSayResetTime, g_hMoveDistance, g_hSpecAfkMsgEnable;

int afkWarnSpecTime, afkSpecTime, afkWarnKickTime, 
	afkKickTime, afkCheckInterval;
bool afkKickEnabled, bAfkSaferoomIgnore, g_bSayResetTime, g_bSpecAfkMsgEnable;
float g_fMoveDistance;

// work variables
int afkPlayerTimeLeftWarn[MAXPLAYERS + 1];
int afkPlayerTimeLeftAction[MAXPLAYERS + 1];
float afkPlayerLastPos[MAXPLAYERS + 1][3];
float afkPlayerLastEyes[MAXPLAYERS + 1][3];
bool g_bLeftSafeRoom;
char g_sAccesslvl[AdminFlags_TOTAL];
int g_iPlayerSpawn, g_iRoundStart;
Handle afkCheckThreadTimer;

public void OnPluginStart()
{
	LoadTranslations("L4DVSAutoSpectateOnAFK.phrases");

	AddCommandListener(Command_Say, "say");
    AddCommandListener(Command_Say, "say_team");
	
	// Changed teams
	HookEvent("player_team", afkChangedTeam);
	
	// Player actions
	HookEvent("player_hurt_concise", afkPlayerAction);
	
	// For roundstart and roundend..
	HookEvent("round_start", 			Event_RoundStart, 	EventHookMode_PostNoCopy);
	HookEvent("round_end", 				Event_RoundEnd,		EventHookMode_PostNoCopy);
	HookEvent("finale_win", 			Event_RoundEnd,		EventHookMode_PostNoCopy);
	HookEvent("mission_lost", 			Event_RoundEnd,		EventHookMode_PostNoCopy);
	HookEvent("map_transition", 		Event_RoundEnd,		EventHookMode_PostNoCopy);
	HookEvent("player_spawn",			Event_PlayerSpawn);

	g_hAfkWarnSpecTime 		= CreateConVar("l4d_specafk_warnspectime", 			"20", 	"AFK detection: A warning prompt appears after X seconds before moving the player to spectator.", FCVAR_NOTIFY, true, 0.0);
	g_hAfkSpecTime 			= CreateConVar("l4d_specafk_spectime", 				"15", 	"The player is forced into spectator X seconds later if they remain AFK (after warn)", FCVAR_NOTIFY, true, 0.0);
	g_hAfkWarnKickTime	 	= CreateConVar("l4d_specafk_warnkicktime", 			"60", 	"AFK detection: A warning prompt appears after X seconds before kicking the spectator.", FCVAR_NOTIFY, true, 0.0);
	g_hAfkKickTime 			= CreateConVar("l4d_specafk_kicktime", 				"30", 	"The player is kicked X seconds later if they remain AFK (after warn)", FCVAR_NOTIFY, true, 0.0);
	g_hAfkCheckInterval 	= CreateConVar("l4d_specafk_checkinterval", 		"1", 	"Check AFK/Warn time interval", FCVAR_NOTIFY, true, 0.0, true, 1.0);
	g_hAfkKickEnabled 		= CreateConVar("l4d_specafk_kickenabled", 			"1", 	"If 1, kick enabled on afk while on spec", FCVAR_NOTIFY, true, 0.0, true, 1.0);
	g_hAfkSaferoomIgnore 	= CreateConVar("l4d_specafk_saferoom_ignore", 		"0", 	"If 1, player will still be forced to spectate and kicked whether surviros leave saferoom or not.", FCVAR_NOTIFY, true, 0.0, true, 1.0);
	g_hImmuneAccess 		= CreateConVar("l4d_specafk_immune_access_flag", 	"z", 	"Players with these flags have immune to be kicked while spec. (Empty = Everyone, -1: Nobody)", FCVAR_NOTIFY);
	g_hSayResetTime 		= CreateConVar("l4d_specafk_say_reset", 			"1", 	"If 1, Reset detection timer when the player types words in chatbox.", FCVAR_NOTIFY, true, 0.0, true, 1.0);
	g_hMoveDistance 		= CreateConVar("l4d_specafk_move_distance", 		"80.0", "Reset detection timer if the player moves beyond this distance. (Every _specafk_checkinterval interval)", FCVAR_NOTIFY, true, 0.0);
	g_hSpecAfkMsgEnable 	= CreateConVar("l4d_specafk_join_hint_msg", 		"1", 	"If 1, Display \"You're spectating. Join any team to play.\" message to afk spectator", FCVAR_NOTIFY, true, 0.0, true, 1.0);
	CreateConVar("l4d_specafk_version", PLUGIN_VERSION, "Version of L4D VS Auto spectate on AFK", FCVAR_DONTRECORD|FCVAR_NOTIFY);
	AutoExecConfig(true, "L4DVSAutoSpectateOnAFK");
	

	ReadCvars();
	g_hAfkWarnSpecTime.AddChangeHook(ConVarChanged);
	g_hAfkSpecTime.AddChangeHook(ConVarChanged);
	g_hAfkWarnKickTime.AddChangeHook(ConVarChanged);
	g_hAfkKickTime.AddChangeHook(ConVarChanged);
	g_hAfkCheckInterval.AddChangeHook(ConVarChanged);
	g_hAfkKickEnabled.AddChangeHook(ConVarChanged);
	g_hAfkSaferoomIgnore.AddChangeHook(ConVarChanged);
	g_hImmuneAccess.AddChangeHook(ConVarChanged);
	g_hSayResetTime.AddChangeHook(ConVarChanged);
	g_hMoveDistance.AddChangeHook(ConVarChanged);
	g_hSpecAfkMsgEnable.AddChangeHook(ConVarChanged);

	if(g_bLate)
	{
		CreateTimer(3.0, tmrStart, _, TIMER_FLAG_NO_MAPCHANGE);
	}
}

public void OnPluginEnd()
{
	ResetPlugin();
	ResetTimer();
}

void ReadCvars()
{
	// first we read all the variables ...
	afkWarnSpecTime = g_hAfkWarnSpecTime.IntValue;
	afkSpecTime = g_hAfkSpecTime.IntValue;
	afkWarnKickTime = g_hAfkWarnKickTime.IntValue;
	afkKickTime = g_hAfkKickTime.IntValue;
	afkCheckInterval = g_hAfkCheckInterval.IntValue;
	afkKickEnabled = g_hAfkKickEnabled.BoolValue;
	bAfkSaferoomIgnore = g_hAfkSaferoomIgnore.BoolValue;
	g_hImmuneAccess.GetString(g_sAccesslvl,sizeof(g_sAccesslvl));
	g_fMoveDistance = g_hMoveDistance.FloatValue;
	g_bSayResetTime = g_hSayResetTime.BoolValue;
	g_bSpecAfkMsgEnable = g_hSpecAfkMsgEnable.BoolValue;
}

void ConVarChanged(ConVar convar, const char[] oldValue, const char[] newValue)
{
	ReadCvars();
}

bool g_bFirstMap;
public void OnMapStart()
{
	g_bFirstMap = L4D_IsFirstMapInScenario();
}

public void OnMapEnd()
{
	ResetPlugin();
	ResetTimer();
}

public void OnClientPutInServer(int client)
{
	if(IsFakeClient(client)) return;
	
	afkPlayerTimeLeftWarn[client] = afkWarnKickTime;
	afkPlayerTimeLeftAction[client] = afkKickTime;
}

bool HasAccess(int client, char[] sAcclvl)
{
	// no permissions set
	if (strlen(sAcclvl) == 0)
		return true;

	else if (StrEqual(sAcclvl, "-1"))
		return false;

	// check permissions
	int flag = GetUserFlagBits(client);
	if ( flag & ReadFlagString(sAcclvl) || flag & ADMFLAG_ROOT )
	{
		return true;
	}

	return false;
}

// A lot of these are fired automatically by the engine like vocalize, choose_opendoor, jointeam, vote, etc. but a few can be used to tell the player is not AFK.
public Action OnClientCommand(int client, int args)
{
    if(g_bSayResetTime && client && IsClientInGame(client) && !IsFakeClient(client))
	{
		char command[8];
		GetCmdArg(0, command, sizeof(command));
		switch (command[0])
		{
			case 'm':
			{
				if (strncmp(command,"menu",4,false)!=0) return Plugin_Continue; // menuselect
			}
			case 's':
			{
				if (strncmp(command,"sm_",3,false)!=0) return Plugin_Continue; // sm_* commands, like sm_admin etc.
			}
			default:
			{
				return Plugin_Continue;
			}
		}
		afkResetTimers(client);
	}
	return Plugin_Continue;
}

Action Command_Say(int client, const char[] command, int argc)
{
    if(g_bSayResetTime && client && IsClientInGame(client) && !IsFakeClient(client))
		afkResetTimers(client);
	return Plugin_Continue;
}

void Event_RoundStart (Event event, const char[] name, bool dontBroadcast)
{
	g_bLeftSafeRoom = false;
	if( g_iPlayerSpawn == 1 && g_iRoundStart == 0 )
		CreateTimer(3.0, tmrStart, _, TIMER_FLAG_NO_MAPCHANGE);
	g_iRoundStart = 1;
}

void Event_PlayerSpawn(Event event, const char[] name, bool dontBroadcast)
{
	if( g_iPlayerSpawn == 0 && g_iRoundStart == 1 )
		CreateTimer(3.0, tmrStart, _, TIMER_FLAG_NO_MAPCHANGE);
	g_iPlayerSpawn = 1;

	int client = GetClientOfUserId(event.GetInt("userid"));
	if (!client || !IsClientInGame(client) || IsFakeClient(client) || GetClientTeam(client) <= 1) return;

	SDKUnhook(client, SDKHook_PostThink, OnPostThink);
	SDKHook(client, SDKHook_PostThink, 	OnPostThink);
}

void OnPostThink(int client)
{
	if (GetClientTeam(client) <= 1 || !IsPlayerAlive(client)) 
	{
		SDKUnhook(client, SDKHook_PostThink, OnPostThink);
		return;
	}

	if(GetClientButtons(client) > 0)
	{
		//PrintToChatAll("pressed a button: %d", GetClientButtons(client));
		afkResetTimers(client);
	}
}

Action tmrStart(Handle timer)
{
	ResetPlugin();

	for (int client=1;client<=MaxClients;client++)
	{
		if(IsClientInGame(client) && !IsFakeClient(client))
		{
	// If client is not on spec team
			if (GetClientTeam(client)!=1)
			{
				afkPlayerTimeLeftWarn[client] = (g_bFirstMap) ? afkWarnSpecTime * 2 : afkWarnSpecTime;
				afkPlayerTimeLeftAction[client] = afkSpecTime;
			}
			else // if player is on spectators
			{
				afkPlayerTimeLeftWarn[client] = (g_bFirstMap) ? afkWarnKickTime * 2 : afkWarnKickTime;
				afkPlayerTimeLeftAction[client] = afkKickTime;
			}
			
			GetClientAbsOrigin(client, afkPlayerLastPos[client]);
			GetClientEyeAngles(client, afkPlayerLastEyes[client]);
		}
		else
		{
			afkPlayerTimeLeftWarn[client] = (g_bFirstMap) ? afkWarnSpecTime * 2 : afkWarnSpecTime;
			afkPlayerTimeLeftAction[client] = afkSpecTime;
		}
	}

	delete afkCheckThreadTimer;
	afkCheckThreadTimer = CreateTimer(float(afkCheckInterval), afkCheckThread, _, TIMER_REPEAT);

	return Plugin_Continue;
}


void Event_RoundEnd (Event event, const char[] name, bool dontBroadcast)
{
	ResetPlugin();
	ResetTimer();
}

void afkPlayerAction (Event event, const char[] name, bool dontBroadcast)
{
	int client = GetClientOfUserId(event.GetInt("attacker"));
	
	// resets his timers
	if (client > 0 && client <= MaxClients && IsClientInGame(client) && !IsFakeClient(client))
		afkResetTimers(client);
}

void afkChangedTeam (Event event, const char[] name, bool dontBroadcast)
{
	// we get the victim
	CreateTimer(0.5, ClientReallyChangeTeam, event.GetInt("userid"), TIMER_FLAG_NO_MAPCHANGE); // check delay
}

Action ClientReallyChangeTeam(Handle timer, int victim)
{
	victim = GetClientOfUserId(victim);

	if( victim <= 0 || victim > MaxClients || !IsClientInGame(victim) || IsFakeClient(victim)) return Plugin_Continue;
	
	// Reset his afk status
	afkResetTimers(victim);
	
	return Plugin_Continue;
}

Action afkJoinHint (Handle Timer, int client)
{
	if(!g_bSpecAfkMsgEnable) return Plugin_Stop;

	client = GetClientOfUserId(client);
	// If player is valid
	if (client && IsClientInGame(client) && afkPlayerTimeLeftWarn[client] > 0)
	{
		// If player is still on spectators ...
		if (GetClientTeam(client) == 1)
		{
			// We send him a hint text ...
			PrintHintText(client, "%T", "You're spectating. Join any team to play.", client);
			
			return Plugin_Continue;
		}
	}
	
	return Plugin_Stop;
}

void afkResetTimers (int client)
{
	// If client is not on spec team
	if (GetClientTeam(client)!=1)
	{
		afkPlayerTimeLeftWarn[client] = afkWarnSpecTime;
		afkPlayerTimeLeftAction[client] = afkSpecTime;
	}
	else // if player is on spectators
	{
		afkPlayerTimeLeftWarn[client] = afkWarnKickTime;
		afkPlayerTimeLeftAction[client] = afkKickTime;
	}
	
	GetClientAbsOrigin(client, afkPlayerLastPos[client]);
	GetClientEyeAngles(client, afkPlayerLastEyes[client]);
}

int g_iLastTick;
Action afkCheckThread(Handle timer)
{
	//時間被暫停
	if(g_iLastTick == GetGameTickCount()) return Plugin_Continue;
	g_iLastTick = GetGameTickCount();

	float pos[3];
	float eyes[3];
	bool isAFK;
	// we check all connected (and alive) clients ...
	for (int i=1;i<=MaxClients;i++)
	{
		if (IsClientInGame(i) && !IsFakeClient(i))
		{
			// If player is not on spectators team ...
			if (GetClientTeam(i) > 1)
			{
				// If client is alive 
				if (IsPlayerAlive(i))
				{
					// we get his current coordinates and eyes
					GetClientAbsOrigin(i, pos);
					GetClientEyeAngles(i, eyes);
					
					isAFK = true;
					
					if(GetVectorDistance(pos, afkPlayerLastPos[i]) > g_fMoveDistance)
					{
						isAFK = false;
					}
					
					if(isAFK)
					{
						if(eyes[0] != afkPlayerLastEyes[i][0] && 
							eyes[1] != afkPlayerLastEyes[i][1]) 
						{
							isAFK = false;
						}
					}

					// if he hasn't moved ..
					if (isAFK)
					{
						// if the player is not trapped (incapacitated, pounced, etc)
						if (my_GetInfectedAttacker(i) == -1)
						{
							// If player has not been warned ...
							if (afkPlayerTimeLeftWarn[i] > 0) // warn time ...
							{
								// we reduce his warn time ...
								afkPlayerTimeLeftWarn[i] = afkPlayerTimeLeftWarn[i] - afkCheckInterval;
								
								// if his warn time reached 0 ....
								if (afkPlayerTimeLeftWarn[i] <= 0)
								{
									// we set his time left to spectate
									afkPlayerTimeLeftAction[i] = afkSpecTime;
									
									// We warn the player ....
									PrintHintText(i, "%T", "[AFK] Inactivity detected! 1", i, afkPlayerTimeLeftAction[i]);
								}
							}
							else // player warn timeout reached ...
							{
								// we reduce his action time
								afkPlayerTimeLeftAction[i] = afkPlayerTimeLeftAction[i] - afkCheckInterval;
								
								// if his action time reached 0 ...
								if (afkPlayerTimeLeftAction[i] <= 0)
								{
									// If players leaved safe room we force him to spectate
									if (g_bLeftSafeRoom || bAfkSaferoomIgnore)
									{
										afkForceSpectate(i, true);
									}
									else // if players haven't leaved safe room ... we warn this player that he will be forced to spectate as soon as a player leaves
									{
										PrintHintText(i, "%T", "[AFK] Inactivity detected! 2", i);
									}
								}
								else // we just warn him ...
									PrintHintText(i, "%T", "[AFK] Inactivity detected! 1", i, afkPlayerTimeLeftAction[i]);
								
							}
						} // player is not trapped
						else // player is trapped
						{
							afkResetTimers(i);
						}
					} // player hasn't moved ...
					else // player moved ...
					{
						afkResetTimers(i);
					}
				} // player is alive or is infected
			} // player is not on spectators ...
			else if (afkKickEnabled)  // if player is on spectators and kick on spectators is enabled ...
			{
				// If the player is not registered ...
				if (HasAccess(i, g_sAccesslvl) == false)
				{
					// If player has not been warned ...
					if (afkPlayerTimeLeftWarn[i] > 0) // warn time ...
					{
						// we reduce his warn time ...
						afkPlayerTimeLeftWarn[i] = afkPlayerTimeLeftWarn[i] - afkCheckInterval;
						
						// if his warn time reached 0 ....
						if (afkPlayerTimeLeftWarn[i] <= 0)
						{
							// We warn the player ....
							PrintHintText(i, "%T", "[AFK] Inactivity detected! 3", i, afkPlayerTimeLeftAction[i]);
						}
					}
					else // player warn timeout reached ...
					{
						// we reduce his action time
						afkPlayerTimeLeftAction[i] = afkPlayerTimeLeftAction[i] - afkCheckInterval;
						
						// if his action time reached 0 ...
						if (afkPlayerTimeLeftAction[i] <=  0)
						{
							// If players haven't leaved the safe room ..
							if (g_bLeftSafeRoom || bAfkSaferoomIgnore)
							{
								// we kick the player
								afkKickClient(i);
							}
							else // We warn him that he will be kicked ...
							{
								PrintHintText(i, "%T", "[AFK] Inactivity detected! 4", i);
							}
						}
						else // we just warn him ...
							PrintHintText(i, "%T", "[AFK] Inactivity detected! 3", i, afkPlayerTimeLeftAction[i]);	
					}			
				} // player is not admin
			} // player is on spectators
		} // player is connected and in-game
	}
	
	// We continue with the timer
	return Plugin_Continue;
}


void afkForceSpectate (int client, bool advertise)
{
	// We force him to spectate
	ChangeClientTeam(client, 1);
	
	// We send him a hint message 5 seconds later, in case he hasn't joined any team
	CreateTimer(5.0, afkJoinHint, GetClientUserId(client), TIMER_REPEAT | TIMER_FLAG_NO_MAPCHANGE);
	
	// Print forced info
	if (advertise)
	{
		CPrintToChat(client, "%T", "afkForceSpectate", client);
	}
}

void afkKickClient (int client)
{
	if (IsFakeClient(client))
		return;
	
	KickClient(client, "[AFK] You've been kicked due to inactivity.");
	
	// Print forced info
	CPrintToChatAll("%t", "have been kicked from server due to inactivity", client);
}

public void L4D_OnFirstSurvivorLeftSafeArea_Post(int client)
{
	g_bLeftSafeRoom = true;
}

int my_GetInfectedAttacker(int client)
{
	int attacker = L4D_GetPinnedInfected(client);

	if(attacker > 0)
	{
		return attacker;
	}

	if(g_bL4D2Version)
	{
		attacker = L4D2_GetQueuedPummelAttacker(client);
		if(attacker > 0)
		{
			return attacker;
		}
	}

	return -1;
}

void ResetPlugin()
{
	g_iRoundStart = 0;
	g_iPlayerSpawn = 0;
}

void ResetTimer()
{
	delete afkCheckThreadTimer;
}
