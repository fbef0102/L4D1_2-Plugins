#pragma semicolon 1
#pragma newdecls required
#include <sourcemod>
#include <sdktools>
#include <sdkhooks>
#include <left4dhooks>

#define PLUGIN_VERSION			"2.2h-2026/12/19"
#define PLUGIN_NAME			    "l4d2_cs_kill_hud"
#define DEBUG 0

public Plugin myinfo =
{
	name = "[L4D2] CS Kill Hud",
	author = "Miuwiki, Harry",
	description = "HUD with cs kill info list.",
	version = PLUGIN_VERSION,
	url = "https://steamcommunity.com/profiles/76561198026784913/"
}

int ZC_TANK;
public APLRes AskPluginLoad2(Handle myself, bool late, char[] error, int err_max)
{
	EngineVersion test = GetEngineVersion();

	if( test != Engine_Left4Dead2 )
	{
		strcopy(error, err_max, "Plugin only supports Left 4 Dead 2.");
		return APLRes_SilentFailure;
	}

	ZC_TANK = 8;
	return APLRes_Success;
}

#define DATA_FILE		        "data/" ... PLUGIN_NAME ... ".cfg"

#define CVAR_FLAGS                    FCVAR_NOTIFY
#define CVAR_FLAGS_PLUGIN_VERSION     FCVAR_NOTIFY|FCVAR_DONTRECORD|FCVAR_SPONLY

#define TEAM_SURVIVOR		2
#define TEAM_INFECTED		3

#define CLASSNAME_INFECTED            "infected"
#define CLASSNAME_WITCH               "witch"
#define MAXENTITIES 2048

//	#define HUD_LEFT_TOP	0
//	#define HUD_LEFT_BOT	1
//	#define HUD_MID_TOP		2
//	#define HUD_MID_BOT		3
//	#define HUD_RIGHT_TOP	4
//	#define HUD_RIGHT_BOT	5
//	#define HUD_TICKER		6
//	#define HUD_FAR_LEFT	7
//	#define HUD_FAR_RIGHT	8
//	#define HUD_MID_BOX		9	<-- 此插件占用
//	#define HUD_SCORE_TITLE	10	<-- 此插件占用
//	#define HUD_SCORE_1		11	<-- 此插件占用
//	#define HUD_SCORE_2		12	<-- 此插件占用
//	#define HUD_SCORE_3		13	<-- 此插件占用
//	#define HUD_SCORE_4		14	<-- 此插件占用

#define MAX_SIZE_HUD	15

// custom flags for background, time, alignment, which team, pre or postfix, etc
#define HUD_FLAG_PRESTR			(1<<0)	//	do you want a string/value pair to start(pre) or end(post) with the static string (default is PRE)
#define HUD_FLAG_POSTSTR		(1<<1)	//	ditto
#define HUD_FLAG_BEEP			(1<<2)	//	Makes a countdown timer blink
#define HUD_FLAG_BLINK			(1<<3)  //	do you want this field to be blinking
#define HUD_FLAG_AS_TIME		(1<<4)	//	to do..
#define HUD_FLAG_COUNTDOWN_WARN	(1<<5)	//	auto blink when the timer gets under 10 seconds
#define HUD_FLAG_NOBG			(1<<6) 	//	dont draw the background box for this UI element
#define HUD_FLAG_ALLOWNEGTIMER	(1<<7) 	//	by default Timers stop on 0:00 to avoid briefly going negative over network, this keeps that from happening
#define HUD_FLAG_ALIGN_LEFT		(1<<8) 	//	Left justify this text
#define HUD_FLAG_ALIGN_CENTER	(1<<9)	//	Center justify this text
#define HUD_FLAG_ALIGN_RIGHT	(3<<8)	//	Right justify this text
#define HUD_FLAG_TEAM_SURVIVORS	(1<<10) //	only show to the survivor team
#define HUD_FLAG_TEAM_INFECTED	(1<<11) //	only show to the special infected team
#define HUD_FLAG_TEAM_MASK		(3<<10) //	link HUD_FLAG_TEAM_SURVIVORS and HUD_FLAG_TEAM_INFECTED
#define HUD_FLAG_UNKNOWN1		(1<<12)	//	?
#define HUD_FLAG_TEXT			(1<<13)	//	?
#define HUD_FLAG_NOTVISIBLE		(1<<14) //	if you want to keep the slot data but keep it from displaying

ConVar g_hCvarEnable, g_hCvarKillInfoNumber, g_hCvarHudDecrease, g_hCvarBlockMessage, 
	g_hCvar_HUD_X, g_hCvar_HUD_Y, g_hCvar_HUD_Width, g_hCvar_HUD_Height, g_hCvar_HUD_TextAlign, g_hCvar_HUD_Team, g_hCvarHUDBlink, g_hCvarHUDBackground;
bool g_bCvarEnable, g_bCvarBlockMessage, g_bCvarHUDBlink, g_bCvarHUDBackground;
int g_iCvarKillInfoNumber, g_iCvar_HUD_TextAlign, g_iCvar_HUD_Team;
float g_fCvarHudDecrease, g_fCvar_HUD_X, g_fCvar_HUD_Y, g_fCvar_HUD_Width, g_fCvar_HUD_Height;

enum EKillType
{
	eKillType_None,

	eKillType_melee,
	eKillType_pistol,
	eKillType_smg,
	eKillType_rifle,
	eKillType_shotgun,
	eKillType_sniper,
	eKillType_bomb,
	eKillType_burn,
	eKillType_fireworkcrate,
	eKillType_M60,
	eKillType_grenade_launcher_projectile,
	eKillType_sur_m2_melee,
	eKillType_mini_gun,
	eKillType_world,
	eKillType_special_infected,
	eKillType_witch,
	eKillType_common_infected,
	eKillType_chainsaw,

	eKillType_behind_wall,
	eKillType_headshot,
	eKillType_jumpshot,
	eKillType_ladder,
	eKillType_Scope,
	eKillType_falling,
	eKillType_SYSTEM,
	eKillType_Unknown,

	eKillType_Max,
}

char g_kill_type[eKillType_Max][64];

#define KILL_HUD_BASE 9
#define KILL_INFO_MAX 6
#define HITGROUP_HEAD        1

static float g_HUDpos[][] =
{
	//{x, y, 寬, 高}
    {0.00,0.00,0.00,0.00}, // 0
    {0.00,0.00,0.00,0.00},
    {0.00,0.00,0.00,0.00},
    {0.00,0.00,0.00,0.00},
    {0.00,0.00,0.00,0.00},
    {0.00,0.00,0.00,0.00},
    {0.00,0.00,0.00,0.00},
    {0.00,0.00,0.00,0.00},
	{0.00,0.00,0.00,0.00},

    // kill list
	// {x, y, 寬, 高} <= 會根據插件指令改變
    {0.50,0.10,0.49,0.04}, // 9
    {0.50,0.14,0.49,0.04}, // 10
    {0.50,0.18,0.49,0.04},
    {0.50,0.22,0.49,0.04},
    {0.50,0.26,0.49,0.04},
    {0.50,0.30,0.49,0.04}, // 14
};

enum struct HUD
{
	int slot;
	int flag;
	float pos[4];
	char info[128];
	void Place()
	{
		HUDSetLayout(this.slot, HUD_FLAG_TEXT|this.flag, this.info);
		HUDPlace(this.slot, this.pos[0], this.pos[1], this.pos[2], this.pos[3]);
	}
}

StringMap 
	g_smWeaponNameToSymbol,
	g_smIgnoreHeadShot,
	g_smIgnoreWall,
	g_smIgnoreJumpShot,
	g_smIgnoreLadder,
	g_smIgnoreScope,
	g_smShotgunList;

ArrayList 
	g_ahud_killinfo;

bool
	ge_bInvalidTrace[MAXENTITIES+1];

int 
	g_iHUDFlags;

enum EEntity_Type
{
	EEntity_Unknown,

	EEntity_Infected,
	EEntity_Witch,
}

EEntity_Type 
	g_iEntityType[MAXENTITIES+1];

Handle
	g_hKillHUDDecreaseTimer,
    g_hShotGunHSTimer[MAXPLAYERS+1][MAXENTITIES+1];

public void OnPluginStart()
{
	g_hCvarEnable 			= CreateConVar( PLUGIN_NAME ... "_enable",        				"1",   	"0=Plugin off, 1=Plugin on.", CVAR_FLAGS, true, 0.0, true, 1.0);
	g_hCvarKillInfoNumber 	= CreateConVar( PLUGIN_NAME ... "_number",        				"5",   	"Numbers of kill list on hud (Default: 5, MAX: 6)", CVAR_FLAGS, true, 1.0, true, 6.0);
	g_hCvarHudDecrease 		= CreateConVar( PLUGIN_NAME ... "_notice_time",   				"7.0", 	"Time in seconds to erase kill list on hud.", CVAR_FLAGS, true, 1.0);
	g_hCvarBlockMessage 	= CreateConVar( PLUGIN_NAME ... "_disable_standard_message", 	"1",   	"If 1, disable offical player death message (the red font of kill info)", CVAR_FLAGS, true, 0.0, true, 1.0);
	g_hCvar_HUD_X           = CreateConVar( PLUGIN_NAME ... "_x",             				"0.60",  "X (horizontal) position of the kill list.\nNote: setting it to less than 0.0 may cut/hide the text at screen.", CVAR_FLAGS, true, -1.0, true, 1.0);
	g_hCvar_HUD_Y           = CreateConVar( PLUGIN_NAME ... "_y",             				"0.10",  "Y (vertical) position of the kill list.\nNote: setting it to less than 0.0 may cut/hide the text at screen.", CVAR_FLAGS, true, -1.0, true, 1.0);
	g_hCvar_HUD_Width       = CreateConVar( PLUGIN_NAME ... "_width",         				"0.39", "Text area Width.", CVAR_FLAGS, true, 0.0, true, 2.0);
	g_hCvar_HUD_Height      = CreateConVar( PLUGIN_NAME ... "_height",        				"0.04",	"Text area Height.", CVAR_FLAGS, true, 0.0, true, 2.0);
	g_hCvar_HUD_TextAlign   = CreateConVar( PLUGIN_NAME ... "_text_align",    				"3",    "Aligns the text horizontally.\n1 = LEFT, 2 = CENTER, 3 = RIGHT.", CVAR_FLAGS, true, 1.0, true, 3.0);
	g_hCvar_HUD_Team        = CreateConVar( PLUGIN_NAME ... "_team",          				"0",    "Which team should see the text.\n0 = ALL, 1 = SURVIVOR, 2 = INFECTED.", CVAR_FLAGS, true, 0.0, true, 2.0);
	g_hCvarHUDBlink         = CreateConVar( PLUGIN_NAME ... "_blink", 						"0",   	"If 1, Makes the text blink from white to red.", CVAR_FLAGS, true, 0.0, true, 1.0);
	g_hCvarHUDBackground    = CreateConVar( PLUGIN_NAME ... "_background", 					"1",   	"If 1, Shows the text inside a black transparent background.\nNote: the background may not draw properly when initialized as \"0\", start the map with \"1\" to render properly.\n", CVAR_FLAGS, true, 0.0, true, 1.0);
	CreateConVar(                       	PLUGIN_NAME ... "_version",       PLUGIN_VERSION, PLUGIN_NAME ... " Plugin Version", CVAR_FLAGS_PLUGIN_VERSION);
	AutoExecConfig(true,                	PLUGIN_NAME);

	GetCvars();
	g_hCvarEnable.AddChangeHook(ConVarChanged_Cvars);
	g_hCvarKillInfoNumber.AddChangeHook(ConVarChanged_Cvars);
	g_hCvarHudDecrease.AddChangeHook(ConVarChanged_Cvars);
	g_hCvarBlockMessage.AddChangeHook(ConVarChanged_Cvars);
	g_hCvar_HUD_X.AddChangeHook(ConVarChanged_Cvars);
	g_hCvar_HUD_Y.AddChangeHook(ConVarChanged_Cvars);
	g_hCvar_HUD_Width.AddChangeHook(ConVarChanged_Cvars);
	g_hCvar_HUD_Height.AddChangeHook(ConVarChanged_Cvars);
	g_hCvar_HUD_TextAlign.AddChangeHook(ConVarChanged_Cvars);
	g_hCvar_HUD_Team.AddChangeHook(ConVarChanged_Cvars);
	g_hCvarHUDBlink.AddChangeHook(ConVarChanged_Cvars);
	g_hCvarHUDBackground.AddChangeHook(ConVarChanged_Cvars);

	HookEvent("player_hurt", 		Event_PlayerHurt);
	HookEvent("player_death",Event_PlayerDeathInfo_Pre, EventHookMode_Pre);
	HookEvent("player_death",Event_PlayerDeathInfo_Post);

	HookEvent("round_start",            Event_RoundStart, 	EventHookMode_PostNoCopy);

	g_ahud_killinfo = new ArrayList(ByteCountToCells(128));
}

//Cvars-------------------------------

void ConVarChanged_Cvars(ConVar convar, const char[] oldValue, const char[] newValue)
{
	GetCvars();
}

void GetCvars()
{
	g_bCvarEnable = g_hCvarEnable.BoolValue;
	g_iCvarKillInfoNumber = g_hCvarKillInfoNumber.IntValue;
	g_fCvarHudDecrease = g_hCvarHudDecrease.FloatValue;
	g_bCvarBlockMessage = g_hCvarBlockMessage.BoolValue;
	g_fCvar_HUD_X = g_hCvar_HUD_X.FloatValue;
	g_fCvar_HUD_Y = g_hCvar_HUD_Y.FloatValue;
	g_fCvar_HUD_Width = g_hCvar_HUD_Width.FloatValue;
	g_fCvar_HUD_Height = g_hCvar_HUD_Height.FloatValue;
	g_iCvar_HUD_TextAlign = g_hCvar_HUD_TextAlign.IntValue;
	g_iCvar_HUD_Team = g_hCvar_HUD_Team.IntValue;
	g_bCvarHUDBlink = g_hCvarHUDBlink.BoolValue;
	g_bCvarHUDBackground = g_hCvarHUDBackground.BoolValue;

	g_iHUDFlags = HUD_FLAG_TEXT;

	switch (g_iCvar_HUD_TextAlign)
	{
		case 1: g_iHUDFlags |= HUD_FLAG_ALIGN_LEFT;
		case 2: g_iHUDFlags |= HUD_FLAG_ALIGN_CENTER;
		case 3: g_iHUDFlags |= HUD_FLAG_ALIGN_RIGHT;
	}

	switch (g_iCvar_HUD_Team)
	{
		case 1: g_iHUDFlags |= HUD_FLAG_TEAM_SURVIVORS;
		case 2: g_iHUDFlags |= HUD_FLAG_TEAM_INFECTED;
	}

	if(!g_bCvarHUDBackground)
		g_iHUDFlags |= HUD_FLAG_NOBG;

	if(g_bCvarHUDBlink)
		g_iHUDFlags |= HUD_FLAG_BLINK;

	for (int slot = KILL_HUD_BASE; slot < MAX_SIZE_HUD; slot++)
	{
		g_HUDpos[slot][0] = g_fCvar_HUD_X ;
		g_HUDpos[slot][1] = g_fCvar_HUD_Y + (slot-KILL_HUD_BASE) * 0.04;
		g_HUDpos[slot][2] = g_fCvar_HUD_Width;
		g_HUDpos[slot][3] = g_fCvar_HUD_Height;
	}
}

//Sourcemod API Forward-------------------------------

public void OnMapStart()
{
	/**
	 * 启用HUD绘制.
	 * 在OnMapStart()函数内部启用即可.	
	 */
	GameRules_SetProp("m_bChallengeModeActive", true, _, _, true);

	LoadData();
	InitialStringMap();
}

public void OnMapEnd()
{
	delete g_ahud_killinfo;
	g_ahud_killinfo = new ArrayList(ByteCountToCells(128));

	delete g_hKillHUDDecreaseTimer;
}

public void OnEntityCreated(int entity, const char[] classname)
{
	if (!IsValidEntityIndex(entity))
		return;
		
	g_iEntityType[entity] = EEntity_Unknown;
	ge_bInvalidTrace[entity] = false;

	switch (classname[0])
	{
		case 't':
		{
			if (StrEqual(classname, "tank_rock"))
				ge_bInvalidTrace[entity] = true;
		}
		case 'i':
		{
			if (StrEqual(classname, "infected"))
			{
				g_iEntityType[entity] = EEntity_Infected;
				ge_bInvalidTrace[entity] = true;
			}
		}
		case 'w':
		{
			if (StrEqual(classname, "witch"))
			{
				ge_bInvalidTrace[entity] = true;
				g_iEntityType[entity] = EEntity_Witch;
			}
		}
		case 'e':
		{
			if (StrEqual(classname, "env_physics_blocker") 
				|| StrEqual(classname, "env_player_blocker"))
				ge_bInvalidTrace[entity] = true;
		}
	}
}

// Data------------

void LoadData()
{
	char sPath[PLATFORM_MAX_PATH];
	BuildPath(Path_SM, sPath, sizeof(sPath), DATA_FILE);

	if( !FileExists(sPath) )
	{
		SetFailState("File Not Found: %s", sPath);
		return;
	}

	// Load config
	KeyValues hFile = new KeyValues(PLUGIN_NAME);
	if( !hFile.ImportFromFile(sPath) )
	{
		SetFailState("File Format Not Correct: %s", sPath);
		delete hFile;
		return;
	}

	hFile.GetString("melee", g_kill_type[eKillType_melee], sizeof g_kill_type[], "Unset");
	hFile.GetString("pistol", g_kill_type[eKillType_pistol], sizeof g_kill_type[], "Unset");
	hFile.GetString("smg", g_kill_type[eKillType_smg], sizeof g_kill_type[], "Unset");
	hFile.GetString("rifle", g_kill_type[eKillType_rifle], sizeof g_kill_type[], "Unset");
	hFile.GetString("shotgun", g_kill_type[eKillType_shotgun], sizeof g_kill_type[], "Unset");
	hFile.GetString("sniper", g_kill_type[eKillType_sniper], sizeof g_kill_type[], "Unset");
	hFile.GetString("bomb", g_kill_type[eKillType_bomb], sizeof g_kill_type[], "Unset");
	hFile.GetString("burn", g_kill_type[eKillType_burn], sizeof g_kill_type[], "Unset");
	hFile.GetString("fireworkcrate", g_kill_type[eKillType_fireworkcrate], sizeof g_kill_type[], "Unset");
	hFile.GetString("M60", g_kill_type[eKillType_M60], sizeof g_kill_type[], "Unset");
	hFile.GetString("grenade_launcher_projectile", g_kill_type[eKillType_grenade_launcher_projectile], sizeof g_kill_type[], "Unset");
	hFile.GetString("sur_m2_melee", g_kill_type[eKillType_sur_m2_melee], sizeof g_kill_type[], "Unset");
	hFile.GetString("mini_gun", g_kill_type[eKillType_mini_gun], sizeof g_kill_type[], "Unset");
	hFile.GetString("world", g_kill_type[eKillType_world], sizeof g_kill_type[], "Unset");
	hFile.GetString("special_infected", g_kill_type[eKillType_special_infected], sizeof g_kill_type[], "Unset");
	hFile.GetString("witch", g_kill_type[eKillType_witch], sizeof g_kill_type[], "Unset");
	hFile.GetString("common_infected", g_kill_type[eKillType_common_infected], sizeof g_kill_type[], "Unset");
	hFile.GetString("chainsaw", g_kill_type[eKillType_chainsaw], sizeof g_kill_type[], "Unset");
	hFile.GetString("behind_wall", g_kill_type[eKillType_behind_wall], sizeof g_kill_type[], "Unset");
	hFile.GetString("headshot", g_kill_type[eKillType_headshot], sizeof g_kill_type[], "Unset");
	hFile.GetString("jumpshot", g_kill_type[eKillType_jumpshot], sizeof g_kill_type[], "Unset");
	hFile.GetString("ladder", g_kill_type[eKillType_ladder], sizeof g_kill_type[], "Unset");
	hFile.GetString("scope", g_kill_type[eKillType_Scope], sizeof g_kill_type[], "Unset");
	hFile.GetString("falling", g_kill_type[eKillType_falling], sizeof g_kill_type[], "Unset");
	hFile.GetString("SYSTEM", g_kill_type[eKillType_SYSTEM], sizeof g_kill_type[], "Unset");
	hFile.GetString("Unknown", g_kill_type[eKillType_Unknown], sizeof g_kill_type[], "Unset");
	
	delete hFile;
}

//Event-------------------------------

void Event_PlayerHurt(Event event, char[] name, bool dontBroadcast)
{
    if(!g_bCvarEnable) return;

    int attackerUserId = event.GetInt("attacker");
    int attacker = GetClientOfUserId(attackerUserId);
    int victim = GetClientOfUserId(event.GetInt("userid"));
    if (attacker && IsClientInGame(attacker) && GetClientTeam(attacker) == TEAM_SURVIVOR && 
    victim && IsClientInGame(victim) && GetClientTeam(victim) == TEAM_INFECTED)
    {
        if(event.GetInt("health") <= 0) return;

        if(event.GetInt("hitgroup") == HITGROUP_HEAD && event.GetInt("type") & DMG_BULLET )
        {
            if(g_hShotGunHSTimer[attacker][victim] != null) return;
            
            static char weaponname[32];
            event.GetString("weapon", weaponname, sizeof(weaponname));
            if(g_smShotgunList.ContainsKey(weaponname)) //散彈槍觸發多次
            {
                DataPack hPack;
                // "player_death" 檢測不到散彈槍爆頭死亡
                delete g_hShotGunHSTimer[attacker][victim];
                g_hShotGunHSTimer[attacker][victim] = CreateDataTimer(0.05, Timer_SIHurtByShotgun, hPack);
                hPack.WriteCell(attacker);
                hPack.WriteCell(victim);

                return;
            }
        }
    }
}

void Event_PlayerDeathInfo_Pre(Event event, const char[] name, bool dontBroadcast)
{
	if( !g_bCvarEnable )
		return;

	if(g_bCvarBlockMessage) event.BroadcastDisabled = true; // by prehook, set this to prevent the red font of kill info.
}

void Event_PlayerDeathInfo_Post(Event event, const char[] name, bool dontBroadcast)
{
	if( !g_bCvarEnable )
		return;

	if(event.GetBool("abort"))
	{
		//A玩家的tank移交控制權給其他真人玩家會觸發"abort" (victim: A玩家)
		//使用L4D_OnReplaceTank接替AI tank時會觸發 (victim: AI Tank)
		//使用L4D_OnReplaceTank接替B真人玩家時會觸發 (victim: B玩家)
		return;
	}

	int victim = GetClientOfUserId( event.GetInt("userid") );
	bool bIsVictimPlayer = true;
	if( victim <= 0 || victim > MaxClients || !IsClientInGame(victim) )
		bIsVictimPlayer = false;

	int attacker = GetClientOfUserId( event.GetInt("attacker") );
	bool bIsAttackerPlayer = true;
	if( attacker <= 0 || attacker > MaxClients || !IsClientInGame(attacker) ) // because attacker = 0 mean it is world.
		bIsAttackerPlayer = false;

	int entityid = event.GetInt("entityid");
	bool headshot = event.GetBool("headshot");
	int damagetype = event.GetInt("type");

	//調整受害者人名
	static char victim_name[64];
	if(bIsVictimPlayer)
	{
		if( IsFakeClient(victim) )
		{
			FormatEx(victim_name,sizeof(victim_name),"%N",victim);
			int index = StrContains(victim_name,")");
			if( index != -1 )
				FormatEx(victim_name,sizeof(victim_name),"%s",victim_name[index + 1]);
		}
		else
		{
			FormatEx(victim_name,sizeof(victim_name),"%N",victim);
		}
	}
	else
	{
		if(g_iEntityType[entityid] == EEntity_Witch)
		{
			FormatEx(victim_name,sizeof(victim_name),"Witch");
		}
		else
		{
			return;
		}
	}

	//某個東西殺死了玩家
	static char killinfo[128];
	if( bIsAttackerPlayer == false)
	{
		if(bIsVictimPlayer == true) // something killed player
		{
			int attackid = event.GetInt("attackerentid");
			if(g_iEntityType[attackid] == EEntity_Witch)
			{
				FormatEx(killinfo,sizeof(killinfo),"    %s  %s",g_kill_type[eKillType_witch],victim_name);
			}
			else if(g_iEntityType[attackid] == EEntity_Infected)
			{
				FormatEx(killinfo,sizeof(killinfo),"    %s  %s",g_kill_type[eKillType_common_infected],victim_name);
			}
			else if(damagetype & DMG_BURN)
			{
				FormatEx(killinfo,sizeof(killinfo),"    %s  %s",g_kill_type[eKillType_burn],victim_name);
			}
			else if(damagetype & DMG_FALL)
			{
				FormatEx(killinfo,sizeof(killinfo),"    %s  %s",g_kill_type[eKillType_falling],victim_name);
			}
			else if(damagetype & DMG_BLAST)
			{
				FormatEx(killinfo,sizeof(killinfo),"    %s  %s",g_kill_type[eKillType_bomb],victim_name);
			}
			else 
			{
				FormatEx(killinfo,sizeof(killinfo),"    %s  %s",g_kill_type[eKillType_world],victim_name);
			}
			
			DisplayKillList(killinfo);
		}

		return;
	}

	int victimTeam, attackerTeam;
	if(bIsVictimPlayer) victimTeam = GetClientTeam(victim);
	if(bIsAttackerPlayer) attackerTeam = GetClientTeam(attacker);

	static char sWeapon[64];
	event.GetString("weapon", sWeapon,sizeof(sWeapon));
	//PrintToChatAll("weapon: %s", sWeapon);

	// 受害者玩家被系統處死判斷
	if(bIsAttackerPlayer && bIsVictimPlayer && attacker == victim)
	{
		switch(victimTeam)
		{
			case TEAM_SURVIVOR:
			{
				if(damagetype == (DMG_PREVENT_PHYSICS_FORCE + DMG_NEVERGIB) && strcmp(sWeapon, "world", false) == 0) // 傷害類型: 6144, 武器: world, 原因: ForcePlayerSuicide
				{
					FormatEx(killinfo,sizeof(killinfo),"    %s  %s",g_kill_type[eKillType_SYSTEM],victim_name);
					DisplayKillList(killinfo);
					return;
				}
			}
			case TEAM_INFECTED:
			{
				int zombie = GetEntProp(victim, Prop_Send, "m_zombieClass");
				if(damagetype & DMG_FALL) // 特感墬樓傷害自己死掉
				{
					FormatEx(killinfo,sizeof(killinfo),"    %s  %s",g_kill_type[eKillType_falling],victim_name);
					DisplayKillList(killinfo);
					return;
				}
				else if(damagetype == (DMG_PREVENT_PHYSICS_FORCE + DMG_NEVERGIB) && strcmp(sWeapon, "world", false) == 0) // 傷害類型: 6144, 武器: world, 原因: ForcePlayerSuicide 或 特感自動被導演處死
				{
					FormatEx(killinfo,sizeof(killinfo),"    %s  %s",g_kill_type[eKillType_SYSTEM],victim_name);
					DisplayKillList(killinfo);
					return;
				}
				else if(zombie == ZC_TANK && damagetype == DMG_BULLET && strcmp(sWeapon, "tank_claw", false) == 0) // 傷害類型: 2, 武器: tank_claw, 原因: Tank卡住自動被處死
				{
					FormatEx(killinfo,sizeof(killinfo),"    %s  %s",g_kill_type[eKillType_SYSTEM],victim_name);
					DisplayKillList(killinfo);
					return;
				}
				else if(zombie == ZC_TANK && victim == attacker && strcmp(sWeapon, "world", false) == 0 && damagetype == DMG_NEVERGIB) // 傷害類型: 2048, 武器: world, 受害者與攻擊者: tank自己, 原因: 真人A玩家失去tank控制權給真人B玩家時會觸發此涵式
				{
					return;
				}
			}
		}
	}

	// 特感殺死人類 或 特感殺死特感
	if( (bIsAttackerPlayer && attackerTeam == TEAM_INFECTED 
		&& bIsVictimPlayer && victimTeam == TEAM_SURVIVOR)
		|| 
		(bIsAttackerPlayer && attackerTeam == TEAM_INFECTED 
		&& bIsVictimPlayer && victimTeam == TEAM_INFECTED) )
	{
		static char attacker_name[64];
		if( IsFakeClient(attacker) )
		{
			FormatEx(attacker_name, sizeof(attacker_name), "%N", attacker);
			int index = StrContains(attacker_name,")");
			if( index != -1 )
				FormatEx(attacker_name,sizeof(attacker_name),"%s", attacker_name[index + 1]);
		}
		else
		{
			FormatEx(attacker_name, sizeof(attacker_name), "%N", attacker);
		}

		FormatEx(killinfo,sizeof(killinfo),"%s  %s  %s",attacker_name,g_kill_type[eKillType_special_infected],victim_name);
		DisplayKillList(killinfo);
		return;
	}

	// 取得武器圖案
	if( strncmp(sWeapon, "world", 5, false) == 0 || // "world", "worldspawn" (倒地流血死亡或其他自然死亡)
		strncmp(sWeapon, "trigger_hurt", 12, false) == 0 ) // "trigger_hurt", "trigger_hurt_ghost" (地圖上的即死傷害)
	{
		FormatEx(killinfo,sizeof(killinfo),"    %s  %s",g_kill_type[eKillType_world],victim_name);
		DisplayKillList(killinfo);
		return;
	}

	if(!bIsAttackerPlayer) return;

	// 人類殺死特感
	// 人類殺死Witch
		
	static char sWeaponType[64];
	if(g_smWeaponNameToSymbol.GetString(sWeapon, sWeaponType, sizeof(sWeaponType)) == false)
	{
		// Unknown weapons
		FormatEx(sWeaponType, sizeof(sWeaponType), "%s", g_kill_type[eKillType_Unknown]);
	}

	//PrintToChatAll("sWeaponType: %s", sWeaponType);


	static char sExtraSymbol_1[64];
	sExtraSymbol_1[0] = '\0';
	if(GetEntityMoveType(attacker) == MOVETYPE_LADDER)
	{
		if(!g_smIgnoreLadder.ContainsKey(sWeaponType) )
		{
			Format(sExtraSymbol_1, sizeof(sExtraSymbol_1), "%s%s", sExtraSymbol_1, g_kill_type[eKillType_ladder]);
		}
	}
	else
	{
		if(!g_smIgnoreJumpShot.ContainsKey(sWeaponType) )
		{
			if((GetEntProp(attacker, Prop_Send, "m_fFlags") & FL_ONGROUND) == 0 ) Format(sExtraSymbol_1, sizeof(sExtraSymbol_1), "%s%s", sExtraSymbol_1, g_kill_type[eKillType_jumpshot]);
		}
	}

	static char sExtraSymbol_2[64];
	sExtraSymbol_2[0] = '\0';
	if(!g_smIgnoreScope.ContainsKey(sWeaponType) )
	{
		if( GetEntPropEnt(attacker, Prop_Send, "m_hZoomOwner") != -1 ) Format(sExtraSymbol_2, sizeof(sExtraSymbol_2), "%s%s", sExtraSymbol_2, g_kill_type[eKillType_Scope]);
	}

	if(!g_smIgnoreWall.ContainsKey(sWeaponType) )
	{
		if(bIsVictimPlayer)
		{
			if(IsPlayerKilledBehindWall(attacker, victim)) Format(sExtraSymbol_2, sizeof(sExtraSymbol_2), "%s%s", sExtraSymbol_2, g_kill_type[eKillType_behind_wall]);
		}
		else
		{
			if(IsEntityKilledBehindWall(attacker, entityid)) Format(sExtraSymbol_2, sizeof(sExtraSymbol_2), "%s%s", sExtraSymbol_2, g_kill_type[eKillType_behind_wall]);
		}
	}

	if(!g_smIgnoreHeadShot.ContainsKey(sWeaponType) )
	{
		if( headshot || (g_smShotgunList.ContainsKey(sWeapon) && g_hShotGunHSTimer[attacker][victim] != null) ) 
			Format(sExtraSymbol_2, sizeof(sExtraSymbol_2), "%s%s", sExtraSymbol_2, g_kill_type[eKillType_headshot]);
	}

	FormatEx(killinfo, sizeof(killinfo), "%N %s%s%s %s", attacker, 
		sExtraSymbol_1, 
		sWeaponType, 
		sExtraSymbol_2, 
		victim_name);

	DisplayKillList(killinfo);
}

void Event_RoundStart(Event event, const char[] name, bool dontBroadcast) 
{
	for (int slot = KILL_HUD_BASE; slot < MAX_SIZE_HUD; slot++)
		RemoveHUD(slot);

	delete g_ahud_killinfo;
	g_ahud_killinfo = new ArrayList(ByteCountToCells(128));

	delete g_hKillHUDDecreaseTimer;
}

//Timer-------------------------------

Action Timer_KillHUDDecrease(Handle timer)
{
	if( g_ahud_killinfo.Length == 0 )
	{
		g_hKillHUDDecreaseTimer = null;
		return Plugin_Stop;
	}

	g_ahud_killinfo.Erase(0);

	HUD kill_list;
	int index;
	for(index = 0; index < KILL_INFO_MAX && index < g_ahud_killinfo.Length; index++)
	{
		g_ahud_killinfo.GetString(index, kill_list.info, sizeof(kill_list.info));
		kill_list.slot = index + KILL_HUD_BASE;
		kill_list.flag = g_iHUDFlags;
		kill_list.pos  = g_HUDpos[kill_list.slot];
		kill_list.Place();
	}

	while(index < KILL_INFO_MAX)
	{
		RemoveHUD(index + KILL_HUD_BASE);
		index++;
	}

	return Plugin_Continue;
}

Action Timer_SIHurtByShotgun(Handle Timer, DataPack hPack)
{
    hPack.Reset();
    int attackerIndex = hPack.ReadCell();
    int victimIndex = hPack.ReadCell();
    g_hShotGunHSTimer[attackerIndex][victimIndex] = null;

    return Plugin_Continue;
}

//Function-------------------------------

void DisplayKillList(const char[] info)
{
	HUD kill_list;
	FormatEx(kill_list.info, sizeof(kill_list.info), "%s", info);
	g_ahud_killinfo.PushString(info);

	if( g_ahud_killinfo.Length <= g_iCvarKillInfoNumber )
	{
		kill_list.slot = g_ahud_killinfo.Length-1 + KILL_HUD_BASE;
		kill_list.flag = g_iHUDFlags;
		kill_list.pos  = g_HUDpos[kill_list.slot];
		kill_list.Place();
	}
	else
	{
		g_ahud_killinfo.Erase(0);
		for(int index = 0; index < KILL_INFO_MAX && index < g_ahud_killinfo.Length; index++)
		{
			g_ahud_killinfo.GetString(index, kill_list.info, sizeof(kill_list.info));
			kill_list.slot = index+KILL_HUD_BASE;
			kill_list.flag = g_iHUDFlags;
			kill_list.pos  = g_HUDpos[kill_list.slot];
			kill_list.Place();
		}
	}

	delete g_hKillHUDDecreaseTimer;
	g_hKillHUDDecreaseTimer = CreateTimer(g_fCvarHudDecrease, Timer_KillHUDDecrease, _, TIMER_REPEAT);
}

bool IsPlayerKilledBehindWall(int attacker, int client)
{
	float vPos_a[3],vPos_c[3];
	GetClientEyePosition(attacker, vPos_a);
	GetClientEyePosition(client, vPos_c);

	if(L4D2_IsVisibleToPlayer(attacker, L4D_TEAM_SURVIVOR, 0, 0, vPos_c) == false)
	{
		return true;
	}

	/*Handle hTrace = TR_TraceRayFilterEx(vPos_a, vPos_c,MASK_PLAYERSOLID, RayType_EndPoint,TraceRayNoPlayers,client);
	if( hTrace != null )
	{
		if( TR_DidHit(hTrace) )
		{
			delete hTrace;
			return true;
		}
	}
	delete hTrace;*/

	return false;
}

/*bool TraceRayNoPlayers(int entity, int mask, any data)
{
    if( entity == data || (entity >= 1 && entity <= MaxClients) )
    {
        return false;
    }
    return true;
}*/

bool IsEntityKilledBehindWall(int attacker, int entity)
{
	/*float vClientEyePos[3];
	GetClientEyePosition(attacker, vClientEyePos);*/

	float vTargetPos[3], vTargetAngle[3];
	if(g_iEntityType[entity] == EEntity_Witch)
	{
		GetAttachment(entity, LookupAttachment(entity, "forward"), vTargetPos, vTargetAngle);
	}
	else
	{
		GetEntPropVector(entity, Prop_Data, "m_vecOrigin", vTargetPos);
	}
	
	//get endpoint for teleport
	/*Handle hTrace = TR_TraceRayFilterEx(vClientEyePos, vTargetPos, MASK_VISIBLE, RayType_EndPoint, TraceFilter_VisibleToEntity, entity);
	
	if (TR_DidHit(hTrace))
	{
		delete hTrace;
		return true;
	}

	delete hTrace;
	return false;*/

	return !L4D2_IsVisibleToPlayer(attacker, L4D_TEAM_SURVIVOR, 0, 0, vTargetPos);
}

/*bool TraceFilter_VisibleToEntity(int entity, int contentsMask, int witch)
{
	if (entity == 0)
		return true;

	if (entity == witch)
		return false;

	if (1 <= entity <= MaxClients)
		return false;

	return ge_bInvalidTrace[entity] ? false : true;
}*/

void InitialStringMap()
{
	delete g_smWeaponNameToSymbol;
	g_smWeaponNameToSymbol = new StringMap();

	g_smWeaponNameToSymbol.SetString("melee",g_kill_type[eKillType_melee]);

	g_smWeaponNameToSymbol.SetString("pistol",g_kill_type[eKillType_pistol]);
	g_smWeaponNameToSymbol.SetString("pistol_magnum",g_kill_type[eKillType_pistol]);
	g_smWeaponNameToSymbol.SetString("dual_pistols",g_kill_type[eKillType_pistol]);

	g_smWeaponNameToSymbol.SetString("smg",g_kill_type[eKillType_smg]);
	g_smWeaponNameToSymbol.SetString("smg_silenced",g_kill_type[eKillType_smg]);
	g_smWeaponNameToSymbol.SetString("smg_mp5",g_kill_type[eKillType_smg]);

	g_smWeaponNameToSymbol.SetString("rifle",g_kill_type[eKillType_rifle]);
	g_smWeaponNameToSymbol.SetString("rifle_ak47",g_kill_type[eKillType_rifle]);
	g_smWeaponNameToSymbol.SetString("rifle_sg552",g_kill_type[eKillType_rifle]);
	g_smWeaponNameToSymbol.SetString("rifle_desert",g_kill_type[eKillType_rifle]);

	g_smWeaponNameToSymbol.SetString("pumpshotgun",g_kill_type[eKillType_shotgun]);
	g_smWeaponNameToSymbol.SetString("shotgun_chrome",g_kill_type[eKillType_shotgun]);
	g_smWeaponNameToSymbol.SetString("autoshotgun",g_kill_type[eKillType_shotgun]);
	g_smWeaponNameToSymbol.SetString("shotgun_spas",g_kill_type[eKillType_shotgun]);

	g_smWeaponNameToSymbol.SetString("hunting_rifle",g_kill_type[eKillType_sniper]);
	g_smWeaponNameToSymbol.SetString("sniper_military",g_kill_type[eKillType_sniper]);
	g_smWeaponNameToSymbol.SetString("sniper_scout",g_kill_type[eKillType_sniper]);
	g_smWeaponNameToSymbol.SetString("sniper_awp",g_kill_type[eKillType_sniper]);

	// explode
	g_smWeaponNameToSymbol.SetString("pipe_bomb",g_kill_type[eKillType_bomb]);
	g_smWeaponNameToSymbol.SetString("env_explosion",g_kill_type[eKillType_bomb]);

	// fire
	g_smWeaponNameToSymbol.SetString("inferno",g_kill_type[eKillType_burn]);
	g_smWeaponNameToSymbol.SetString("entityflame",g_kill_type[eKillType_burn]);

	// fireworkcrate
	g_smWeaponNameToSymbol.SetString("fire_cracker_blast",g_kill_type[eKillType_fireworkcrate]);

	g_smWeaponNameToSymbol.SetString("rifle_m60",g_kill_type[eKillType_M60]);

	g_smWeaponNameToSymbol.SetString("grenade_launcher_projectile",g_kill_type[eKillType_grenade_launcher_projectile]);

	// boomer/player killed by push
	g_smWeaponNameToSymbol.SetString("boomer",g_kill_type[eKillType_sur_m2_melee]);
	g_smWeaponNameToSymbol.SetString("player",g_kill_type[eKillType_sur_m2_melee]);

	g_smWeaponNameToSymbol.SetString("prop_minigun_l4d1",g_kill_type[eKillType_mini_gun]);
	g_smWeaponNameToSymbol.SetString("prop_minigun",g_kill_type[eKillType_mini_gun]);

	// killed by map
	g_smWeaponNameToSymbol.SetString("world",g_kill_type[eKillType_world]);
	g_smWeaponNameToSymbol.SetString("worldspawn",g_kill_type[eKillType_world]);
	g_smWeaponNameToSymbol.SetString("trigger_hurt",g_kill_type[eKillType_world]);

	g_smWeaponNameToSymbol.SetString("chainsaw",g_kill_type[eKillType_chainsaw]);

	// 不需要爆頭提示
	delete g_smIgnoreHeadShot;
	g_smIgnoreHeadShot = new StringMap();
	g_smIgnoreHeadShot.SetValue(g_kill_type[eKillType_bomb], true);
	g_smIgnoreHeadShot.SetValue(g_kill_type[eKillType_burn], true);
	g_smIgnoreHeadShot.SetValue(g_kill_type[eKillType_fireworkcrate], true);
	g_smIgnoreHeadShot.SetValue(g_kill_type[eKillType_grenade_launcher_projectile], true);
	g_smIgnoreHeadShot.SetValue(g_kill_type[eKillType_sur_m2_melee], true);
	g_smIgnoreHeadShot.SetValue(g_kill_type[eKillType_Unknown], true);

	// 不需要穿牆提示
	delete g_smIgnoreWall;
	g_smIgnoreWall = new StringMap();
	g_smIgnoreWall.SetValue(g_kill_type[eKillType_melee], true);
	g_smIgnoreWall.SetValue(g_kill_type[eKillType_chainsaw], true);
	g_smIgnoreWall.SetValue(g_kill_type[eKillType_bomb], true);
	g_smIgnoreWall.SetValue(g_kill_type[eKillType_burn], true);
	g_smIgnoreWall.SetValue(g_kill_type[eKillType_fireworkcrate], true);
	g_smIgnoreWall.SetValue(g_kill_type[eKillType_grenade_launcher_projectile], true);
	g_smIgnoreWall.SetValue(g_kill_type[eKillType_sur_m2_melee], true);
	g_smIgnoreWall.SetValue(g_kill_type[eKillType_Unknown], true);

	// 不需要空中擊殺提示
	delete g_smIgnoreJumpShot;
	g_smIgnoreJumpShot = new StringMap();
	g_smIgnoreJumpShot.SetValue(g_kill_type[eKillType_bomb], true);
	g_smIgnoreJumpShot.SetValue(g_kill_type[eKillType_burn], true);
	g_smIgnoreJumpShot.SetValue(g_kill_type[eKillType_fireworkcrate], true);
	g_smIgnoreJumpShot.SetValue(g_kill_type[eKillType_grenade_launcher_projectile], true);
	g_smIgnoreJumpShot.SetValue(g_kill_type[eKillType_mini_gun], true);

	// 不需要爬梯擊殺提示
	delete g_smIgnoreLadder;
	g_smIgnoreLadder = new StringMap();
	g_smIgnoreLadder.SetValue(g_kill_type[eKillType_bomb], true);
	g_smIgnoreLadder.SetValue(g_kill_type[eKillType_burn], true);
	g_smIgnoreLadder.SetValue(g_kill_type[eKillType_fireworkcrate], true);
	g_smIgnoreLadder.SetValue(g_kill_type[eKillType_grenade_launcher_projectile], true);
	g_smIgnoreLadder.SetValue(g_kill_type[eKillType_mini_gun], true);

	// 不需要狙擊鏡開著提示
	delete g_smIgnoreScope;
	g_smIgnoreScope = new StringMap();
	g_smIgnoreScope.SetValue(g_kill_type[eKillType_melee], true);
	g_smIgnoreScope.SetValue(g_kill_type[eKillType_bomb], true);
	g_smIgnoreScope.SetValue(g_kill_type[eKillType_burn], true);
	g_smIgnoreScope.SetValue(g_kill_type[eKillType_fireworkcrate], true);
	g_smIgnoreScope.SetValue(g_kill_type[eKillType_grenade_launcher_projectile], true);
	g_smIgnoreScope.SetValue(g_kill_type[eKillType_sur_m2_melee], true);
	g_smIgnoreScope.SetValue(g_kill_type[eKillType_mini_gun], true);

	//散彈槍武器
    g_smShotgunList = new StringMap();
    g_smShotgunList.SetValue("shotgun_chrome", true);
    g_smShotgunList.SetValue("pumpshotgun", true);
    g_smShotgunList.SetValue("shotgun_spas", true);
    g_smShotgunList.SetValue("autoshotgun", true);
}

bool IsValidEntityIndex(int entity)
{
	return (MaxClients + 1 <= entity <= GetMaxEntities());
}

// HUD-------------------------------

/**
 * Passes a table that defines your in-game HUD to the engine.
 * From there on, you can modify the table to cause changes.
 * Though often you wont, you will instead use a dataval entry to define a simple lambda that
 * returns the up-to-date value to the HUD system.
*/
/**
 * Passes a table that defines your in-game HUD to the engine.
 *
 * @param slot			HUD slot.
 * @param flags			flags(出于某些未知原因需要添加HUD_FLAG_TEXT falg才能正常绘制)..
 * @param dataval		used for data of destination string buffer.
 * @param ...			Variable number of format parameters.
 * @noreturn
 * @error				Invalid HUD slot.
 */
void HUDSetLayout(int slot, int flags, const char[] dataval, any ...) {
	static char str[128];
	VFormat(str, sizeof str, dataval, 4);

	GameRules_SetProp("m_iScriptedHUDFlags", flags, _, slot, true);
	GameRules_SetPropString("m_szScriptedHUDStringSet", str, true, slot);
}

/**
 * Note:HUDPlace(slot,x,y,w,h): moves the given HUD slot to the XY position specified, with new W and H.
 * This is for doing occasional highlight/make a point type things,
 * or small changes to layout w/o having to build a new .res to put in a VPK.
 * We suspect if you want to do a super fancy HUD you will want to create your own hudscriptedmode.res file,
 * just making sure to use the same element naming conventions so you can still talk to them from script.
 * x,y,w,h are all 0.0-1.0 screen relative coordinates (actually, a bit smaller than the screen, but anyway).
 * So a box near middle might be set as (0.4,0.45,0.2,0.1) or so.
 */
/**
 * Place a slot in game.
 *
 * @param slot			HUD slot.
 * @param x				screen x position.
 * @param y				screen y position.
 * @param width			screen slot width.
 * @param height		screen slot height.
 * @noreturn
 * @error				Invalid HUD slot.
 */
void HUDPlace(int slot, float x, float y, float width, float height) {
	GameRules_SetPropFloat("m_fScriptedHUDPosX", x, slot, true);
	GameRules_SetPropFloat("m_fScriptedHUDPosY", y, slot, true);
	GameRules_SetPropFloat("m_fScriptedHUDWidth", width, slot, true);
	GameRules_SetPropFloat("m_fScriptedHUDHeight", height, slot, true);
}

/**
 * Removes a slot from game.
 *
 * @param slot			HUD slot.
 * @noreturn
 * @error				Invalid HUD slot.
 */
void RemoveHUD(int slot) {
	GameRules_SetProp("m_iScriptedHUDInts", 0, _, slot, true);
	GameRules_SetPropFloat("m_fScriptedHUDFloats", 0.0, slot, true);
	GameRules_SetProp("m_iScriptedHUDFlags", HUD_FLAG_NOTVISIBLE, _, slot, true);
	GameRules_SetPropFloat("m_fScriptedHUDPosX", 0.0, slot, true);
	GameRules_SetPropFloat("m_fScriptedHUDPosY", 0.0, slot, true);
	GameRules_SetPropFloat("m_fScriptedHUDWidth", 0.0, slot, true);
	GameRules_SetPropFloat("m_fScriptedHUDHeight", 0.0, slot, true);
	GameRules_SetPropString("m_szScriptedHUDStringSet", "", true, slot);
}
