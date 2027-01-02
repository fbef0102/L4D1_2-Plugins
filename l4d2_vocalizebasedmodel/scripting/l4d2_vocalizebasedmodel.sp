/**
 * 修正玩家在遊戲中切換模組之後角色語音錯亂，配合會在遊戲轉換角色模組的插件，依照目前模組判定是一二代倖存者則給予相對應的角色語音
 * 譬如!csm插件: https://forums.alliedmods.net/showthread.php?p=969651，選擇模組導致自己角色講不出話
 * 譬如Survivor Bot Holdout插件: https://forums.alliedmods.net/showthread.php?t=188966，在一代地圖上使用二代NPC，二代的NPC語音卻是一代的角色語音
 * 
 * 副作用: 导致三方图的机关需要語音互动觸發而卡关
 * 譬如 https://steamcommunity.com/sharedfiles/filedetails/?id=3420955785 （map2）
 * -如果是用一代角色可觸發救援機關的對話->vscript腳本檢測到對話->繼續救援關卡
 * -如果是用二代角色則無法觸發救援機關的對話->vscript腳本沒有檢測->卡關
 * 
 * 2026年修復
 * 三方图的机关需要語音互动時，暫時將玩家角色變回地圖預設的角色
 * 觸發地圖機關語音互動之後，再變回原本的角色
 */

#pragma semicolon 1
#pragma newdecls required

#include <sourcemod>  
#include <sdkhooks>
#include <sdktools>
#include <dhooks>
#include <left4dhooks>

public Plugin myinfo = 
{
	name = "Voice based on model",
	author = "TBK Duy, Harry",
	description = "Survivors will vocalize based on their model + Fixes conversation stucks when playing with l4d1+2 survivor models in custom maps",
	version = "1.0h-2026/1/27",
	url = "https://steamcommunity.com/profiles/76561198026784913/"
}

bool bLate;
public APLRes AskPluginLoad2(Handle myself, bool late, char[] error, int err_max)
{
	EngineVersion test = GetEngineVersion();

	if( test != Engine_Left4Dead2 )
	{
		strcopy(error, err_max, "Plugin only supports Left 4 Dead 2.");
		return APLRes_SilentFailure;
	}

	bLate = late;
	return APLRes_Success;
}

#define GAMEDATA_FILE           "l4d2_vocalizebasedmodel"

#define     L4D1_NICK     		4
#define     L4D1_ROCHELLE    	5
#define     L4D1_COACH     		6
#define     L4D1_ELLIS     		7
#define     L4D1_BILL     		0
#define     L4D1_ZOEY     		1
#define     L4D1_LOUIS     		2
#define     L4D1_FRANCIS     	3

#define     L4D2_NICK     		0
#define     L4D2_ROCHELLE    	1
#define     L4D2_COACH     		2
#define     L4D2_ELLIS     		3
#define     L4D2_BILL     		4
#define     L4D2_ZOEY     		5
#define     L4D2_FRANCIS     	6
#define     L4D2_LOUIS     		7

#define     SPEAK_TIME     		3.0
#define     LOAD_TIME     		0.08 // seconds per frame spent on reading talker files, the last step has to fit under 0.1 too

enum
{
	L4D2_SurvivorSet_Default = 0,
	L4D2_SurvivorSet_L4D1,
	L4D2_SurvivorSet_L4D2,
}

DynamicHook 
	g_hAcceptInput;

bool 
	g_bMapIsL4D1Set;

StringMap
	g_smDirect,   // "concept" or "concept@map" -> bits (1 << L4D2_*) of the survivors with a line for it
	g_smOrator,   // concept -> bits of the survivors who can answer the orator on this map, -1 = unknown
	g_smThen,     // response group -> " concept concept " said next ("then any concept")
	g_smCriteria; // criterion -> 'c' + concept, 'w' + speaker, 'm' + map, 'd' = depends on who did it

ArrayList
	g_aOrator,  // concept, response group, depends on who triggered it, map, concept, ...
	g_aTalkers, // open talker files (file, size, where to continue), the last one is being read
	g_aAddons,  // VPKs left to read
	g_aScripts; // scripts in the VPK being read (offset, length)

File
	g_hAddon; // VPK being read

int
	g_iAddonLevel, // 0 = extension, 1 = folder, 2 = file name is next
	g_iAddonData,  // where the file contents start
	g_iPos,        // next byte in g_sBuffer
	g_iEnd,        // end of the data in g_sBuffer
	g_iLeft,       // bytes that still have to be read from the file
	g_iRules;

bool
	g_bReady; // everything is read

char
	g_sMap[64],
	g_sBuffer[32768]; // files are read in blocks of this size

ConVar
	g_hCvarDebug;

int
	g_iTrying; // survivor the game is finding a line for right now

bool
	g_bSpoke; // that survivor started a line

char
	g_sTrying[256]; // concept they were given

Handle
	g_hSpeakResponseConceptFromEntityTimer[MAXPLAYERS+1];

public void OnPluginStart()
{
	GameData hConfig = new GameData(GAMEDATA_FILE);
	
	if (hConfig == INVALID_HANDLE)
	{
		SetFailState("Could not find gamedata file: %s.txt", GAMEDATA_FILE);
	}
	
	int offset = hConfig.GetOffset("AcceptInput");
	
	if (offset == -1)
	{
		SetFailState("Failed to find AcceptInput offset");
	}
	
	delete hConfig;

	g_hCvarDebug = CreateConVar("l4d2_vocalizebasedmodel_debug", "0", "1=Log every concept and why the character was swapped or not.", _, true, 0.0, true, 1.0);

	// DHooks.
	// "AcceptInput"
	g_hAcceptInput = new DynamicHook(offset, HookType_Entity, ReturnType_Bool, ThisPointer_CBaseEntity);
	g_hAcceptInput.AddParam(HookParamType_CharPtr);
	g_hAcceptInput.AddParam(HookParamType_CBaseEntity);
	g_hAcceptInput.AddParam(HookParamType_CBaseEntity);
	g_hAcceptInput.AddParam(HookParamType_Object, 20, DHookPass_ByVal|DHookPass_ODTOR|DHookPass_OCTOR|DHookPass_OASSIGNOP); // variant_t, Linux passes it by pointer
	g_hAcceptInput.AddParam(HookParamType_Int);

	if(bLate)
	{
		for(int i = 1; i <= MaxClients; i++)
		{
			if(IsClientInGame(i)) OnClientPutInServer(i);
		}
	}

	LoadTalkers();
}

// sourcemod api----

public void OnMapStart()
{
    CreateTimer(1.0, Timer_OnMapStart, _, TIMER_FLAG_NO_MAPCHANGE);
    GetCurrentMap(g_sMap, sizeof(g_sMap));
    StringToLower(g_sMap);
    if(g_bReady) ResolveOrators();
}

public void OnClientPutInServer(int client)
{
	SDKHook(client, SDKHook_PostThinkPost, Hook_OnPostThinkPost);
	g_hAcceptInput.HookEntity(Hook_Pre, client, Hook_AcceptInput_SpeakConcept);
	g_hAcceptInput.HookEntity(Hook_Post, client, Hook_AcceptInput_SpeakConcept_Post);
}

public void OnClientDisconnect(int client)
{
	delete g_hSpeakResponseConceptFromEntityTimer[client];
}

public void OnEntityCreated(int entity, const char[] classname)
{
	switch (classname[0])
	{
		case 'f':
		{
			if (strncmp(classname, "func_orator", 11, false) == 0)
			{
				g_hAcceptInput.HookEntity(Hook_Pre, entity, Hook_AcceptInput_SpeakConcept);
			}
		}
		case 'i':
		{
			if (g_iTrying && strcmp(classname, "instanced_scripted_scene") == 0) g_bSpoke = true;
		}
	}
}

// SDKHooks------------

void Hook_OnPostThinkPost(int client)
{
	if(!IsPlayerAlive(client)) 
		return;

	if(g_hSpeakResponseConceptFromEntityTimer[client] != null)
		return;

	if(GetClientTeam(client) == 2)
	{
		VoiceModel(client);
	}
}	

// dhooks------

// Survivors and func_orator. 1 = input, 2 = activator, 4 = input value (the concept)
MRESReturn Hook_AcceptInput_SpeakConcept(int pThis, DHookReturn hReturn, DHookParam hParams)
{
	static char sCommand[64];
	hParams.GetString(1, sCommand, sizeof(sCommand));
	if(strcmp(sCommand, "SpeakResponseConcept", false) != 0) return MRES_Ignored;

	// The survivor who speaks, or the one who triggered the orator
	int client = pThis;
	if(pThis > MaxClients) client = hParams.IsNull(2) ? 0 : hParams.Get(2);
	if(client < 1 || client > MaxClients || !IsClientInGame(client) || !IsPlayerAlive(client)
		|| GetClientTeam(client) != L4D_TEAM_SURVIVOR) return MRES_Ignored;

	if(g_hSpeakResponseConceptFromEntityTimer[client] != null) return MRES_Ignored; // swapped right now

	int current = GetModelCharacter(client);
	int intended = GetMapCharacter(current);
	if(current == intended) return MRES_Ignored; // already belongs to this map

	static char sFull[256];
	sFull[0] = '\0';
	if(hParams.GetObjectVar(4, 16, ObjectValueType_Int) == 2) // variant_t::fieldType == FIELD_STRING
		hParams.GetObjectVarString(4, 0, ObjectValueType_String, sFull, sizeof(sFull));

	// Map events are sent by an entity (button, trigger, relay...), VScript by nobody or by the survivor themself
	// Orators always get the normal check: their caller can be empty on map events too
	int caller = hParams.IsNull(3) ? client : hParams.Get(3);
	bool bScript = pThis == client && caller == client;

	int bits;
	bool bKnown = GetAnswers(sFull, bits);

	if(pThis == client && caller != client && caller > 0 && caller <= MaxClients)
	{
		DebugConcept(client, pThis, sFull, "sent by another player, no swap");
	}
	else if(bScript && (bKnown || !g_bReady) && IsAutomaticLine(sFull))
	{
		DebugConcept(client, pThis, sFull, "automatic line, no swap");
	}
	else if(bScript)
	{
		// A custom map may be waiting for this line: always swap
		DebugConcept(client, pThis, sFull, "sent by a script, swap");
		TryToFixMapFlow_ByVoice(client);
	}
	else if(bKnown && current != -1 && bits & (1 << current))
	{
		DebugConcept(client, pThis, sFull, "has a line, no swap");
	}
	else if(bKnown && !(bits & (1 << intended)))
	{
		DebugConcept(client, pThis, sFull, "the map's character has no line either, no swap");
	}
	else if(pThis == client && sFull[0])
	{
		// Let the game try the current character first, see Hook_AcceptInput_SpeakConcept_Post
		g_iTrying = client;
		g_bSpoke = false;
		strcopy(g_sTrying, sizeof(g_sTrying), sFull);
	}
	else
	{
		DebugConcept(client, pThis, sFull, "no known line, swap");
		TryToFixMapFlow_ByVoice(client);
	}

	return MRES_Ignored;
}

MRESReturn Hook_AcceptInput_SpeakConcept_Post(int pThis, DHookReturn hReturn, DHookParam hParams)
{
	if(g_iTrying != pThis) return MRES_Ignored;

	static char sCommand[64];
	hParams.GetString(1, sCommand, sizeof(sCommand));
	if(strcmp(sCommand, "SpeakResponseConcept", false) != 0) return MRES_Ignored;

	g_iTrying = 0;
	if(g_bSpoke)
	{
		DebugConcept(pThis, pThis, g_sTrying, "spoke, no swap");
		return MRES_Ignored;
	}

	TryToFixMapFlow_ByVoice(pThis);
	if(g_hSpeakResponseConceptFromEntityTimer[pThis] == null) return MRES_Ignored; // already the map's character

	// Nothing was said: repeat it as the map's character
	DebugConcept(pThis, pThis, g_sTrying, "stayed silent, swap and repeat");
	int activator = hParams.IsNull(2) ? -1 : hParams.Get(2);
	int caller = hParams.IsNull(3) ? -1 : hParams.Get(3);
	g_iTrying = -1; // only watch if something is said
	SetVariantString(g_sTrying);
	AcceptEntityInput(pThis, "SpeakResponseConcept", activator, caller);
	g_iTrying = 0;

	if(!g_bSpoke && g_hSpeakResponseConceptFromEntityTimer[pThis] != null)
	{
		DebugConcept(pThis, pThis, g_sTrying, "still silent, swap back now");
		TriggerTimer(g_hSpeakResponseConceptFromEntityTimer[pThis]);
	}

	return MRES_Ignored;
}

void DebugConcept(int client, int speaker, const char[] sConcept, const char[] sResult)
{
	if(g_hCvarDebug.BoolValue) LogMessage("\"%s\" %N%s: %s", sConcept, client, speaker == client ? "" : " via orator", sResult);
}

// timer & Frame---

Action Timer_OnMapStart(Handle timer)
{
    if( L4D_GetPointer(POINTER_MISSIONINFO) != Address_Null )
    {
        g_bMapIsL4D1Set = L4D2_GetSurvivorSetMap() == L4D2_SurvivorSet_L4D1 ? true : false;
    }
    else
    {
        g_bMapIsL4D1Set = true;
    }
    
    return Plugin_Continue;
}

Action Timer_RestoreCharacterVoice(Handle timer, DataPack hPack)
{
	hPack.Reset();
	int index = hPack.ReadCell();
	int client = GetClientOfUserId(hPack.ReadCell());
	int character = hPack.ReadCell();

	g_hSpeakResponseConceptFromEntityTimer[index] = null;
	if(!client || !IsClientInGame(client) || GetClientTeam(client) != 2) return Plugin_Continue;
	if(GetEntProp(client, Prop_Send, "m_survivorCharacter") == character) return Plugin_Continue;

	SetEntProp(client, Prop_Send, "m_survivorCharacter", character);

	return Plugin_Continue;
}

// functions---

void TryToFixMapFlow_ByVoice (int client)
{
	if(g_hSpeakResponseConceptFromEntityTimer[client] != null) return;

	int SurCharacter = GetEntProp(client, Prop_Send, "m_survivorCharacter");
	static char sModel[31];
	GetEntPropString(client, Prop_Data, "m_ModelName", sModel, sizeof(sModel));

	//PrintToChatAll("try to restore original character voice");
	DataPack hPack;
	switch(sModel[29])
	{
		case 'c'://coach
		{
			if(g_bMapIsL4D1Set)
			{
				SetEntProp(client, Prop_Send, "m_survivorCharacter", L4D1_LOUIS);
				LouisVoice(client);
			}
			else
			{
				return;
			}
		}
		case 'b'://nick
		{
			if(g_bMapIsL4D1Set)
			{
				SetEntProp(client, Prop_Send, "m_survivorCharacter", L4D1_BILL);
				BillVoice(client);
			}
			else
			{
				return;
			}
		}
		case 'd'://rochelle
		{
			if(g_bMapIsL4D1Set)
			{
				SetEntProp(client, Prop_Send, "m_survivorCharacter", L4D1_ZOEY);
				ZoeyVoice(client);
			}
			else
			{
				return;
			}
		}
		case 'h'://ellis
		{
			if(g_bMapIsL4D1Set)
			{
				SetEntProp(client, Prop_Send, "m_survivorCharacter", L4D1_FRANCIS);
				FrancisVoice(client);
			}
			else
			{
				return;
			}
		}
		case 'v'://bill
		{
			if(g_bMapIsL4D1Set)
			{
				return;
			}
			else
			{
				SetEntProp(client, Prop_Send, "m_survivorCharacter", L4D2_NICK);
				NickVoice(client);
			}
		}
		case 'n'://zoey
		{
			if(g_bMapIsL4D1Set)
			{
				return;
			}
			else
			{
				SetEntProp(client, Prop_Send, "m_survivorCharacter", L4D2_ROCHELLE);
				RochelleVoice(client);
			}
		}
		case 'e'://francis
		{
			if(g_bMapIsL4D1Set)
			{
				return;
			}
			else
			{
				SetEntProp(client, Prop_Send, "m_survivorCharacter", L4D2_COACH);
				CoachVoice(client);
			}
		}
		case 'a'://louis
		{
			if(g_bMapIsL4D1Set)
			{
				return;
			}
			else
			{
				SetEntProp(client, Prop_Send, "m_survivorCharacter", L4D2_ELLIS);
				EllisVoice(client);
			}
		}
		default:
		{
			if(g_bMapIsL4D1Set)
			{
				SetEntProp(client, Prop_Send, "m_survivorCharacter", L4D1_BILL);
				BillVoice(client);
			}
			else
			{
				SetEntProp(client, Prop_Send, "m_survivorCharacter", L4D2_NICK);
				NickVoice(client);
			}
		}
	}

	g_hSpeakResponseConceptFromEntityTimer[client] = CreateDataTimer(SPEAK_TIME, Timer_RestoreCharacterVoice, hPack);
	hPack.WriteCell(client);
	hPack.WriteCell(GetClientUserId(client));
	hPack.WriteCell(SurCharacter);
}

void BillVoice(int client)  
{
	SetVariantString("who:NamVet:0");
	//DispatchKeyValue(client, "targetname", "NamVet");
	AcceptEntityInput(client, "AddContext");
}

void ZoeyVoice(int client)  
{
	SetVariantString("who:TeenGirl:0");
	//DispatchKeyValue(client, "targetname", "TeenGirl");
	AcceptEntityInput(client, "AddContext");
}

void LouisVoice(int client)  
{
	SetVariantString("who:Manager:0");
	//DispatchKeyValue(client, "targetname", "Manager");
	AcceptEntityInput(client, "AddContext");
}

void FrancisVoice(int client)  
{
	SetVariantString("who:Biker:0");
	//DispatchKeyValue(client, "targetname", "Biker");
	AcceptEntityInput(client, "AddContext");
}

void NickVoice(int client)  
{
	SetVariantString("who:Gambler:0");
	//DispatchKeyValue(client, "targetname", "Gambler");
	AcceptEntityInput(client, "AddContext");
}

void RochelleVoice(int client)  
{
	SetVariantString("who:Producer:0");
	//DispatchKeyValue(client, "targetname", "Producer");
	AcceptEntityInput(client, "AddContext");
}

void CoachVoice(int client)  
{
	SetVariantString("who:Coach:0");
	//DispatchKeyValue(client, "targetname", "Coach");
	AcceptEntityInput(client, "AddContext");
}

void EllisVoice(int client)  
{
	SetVariantString("who:Mechanic:0");
	//DispatchKeyValue(client, "targetname", "Mechanic");
	AcceptEntityInput(client, "AddContext");
}
	
void VoiceModel(int client)
{
	static char sModel[31];
	GetEntPropString(client, Prop_Data, "m_ModelName", sModel, sizeof(sModel));
	switch(sModel[29])
	{
		case 'c'://coach
		{
			CoachVoice(client);
		}
		case 'b'://nick
		{
			NickVoice(client);
		}
		case 'd'://rochelle
		{
			RochelleVoice(client);
		}
		case 'h'://ellis
		{
			EllisVoice(client);
		}
		case 'v'://bill
		{
			BillVoice(client);
		}
		case 'n'://zoey
		{
			ZoeyVoice(client);
		}
		case 'e'://francis
		{
			FrancisVoice(client);
		}
		case 'a'://louis
		{
			LouisVoice(client);
		}
	}
}

// talker scripts---

// Survivor (L4D2_*) by model, -1 if unknown
int GetModelCharacter(int client)
{
	static char sModel[31];
	GetEntPropString(client, Prop_Data, "m_ModelName", sModel, sizeof(sModel));

	switch(sModel[29])
	{
		case 'b': return L4D2_NICK;
		case 'd': return L4D2_ROCHELLE;
		case 'c': return L4D2_COACH;
		case 'h': return L4D2_ELLIS;
		case 'v': return L4D2_BILL;
		case 'n': return L4D2_ZOEY;
		case 'e': return L4D2_FRANCIS;
		case 'a': return L4D2_LOUIS;
	}
	return -1;
}

// Survivor that TryToFixMapFlow_ByVoice() would swap to, or the same one if they belong to this map
int GetMapCharacter(int character)
{
	if(g_bMapIsL4D1Set)
	{
		switch(character)
		{
			case L4D2_BILL, L4D2_ZOEY, L4D2_FRANCIS, L4D2_LOUIS: return character;
			case L4D2_ROCHELLE: return L4D2_ZOEY;
			case L4D2_COACH: return L4D2_LOUIS;
			case L4D2_ELLIS: return L4D2_FRANCIS;
		}
		return L4D2_BILL;
	}

	switch(character)
	{
		case L4D2_NICK, L4D2_ROCHELLE, L4D2_COACH, L4D2_ELLIS: return character;
		case L4D2_ZOEY: return L4D2_ROCHELLE;
		case L4D2_FRANCIS: return L4D2_COACH;
		case L4D2_LOUIS: return L4D2_ELLIS;
	}
	return L4D2_NICK;
}

// Lines the game says by itself: pounces, reloading, healing, warnings...
bool IsAutomaticLine(const char[] sConcept)
{
	static const char sNames[][] = {
		"player", "survivor", "scream", "revive", "friendneedshelp", "chargerpound", "pain", "gooedbyspitter", "witch",
		"warnspitter", "commentjockey", "killedzombie", "teamkill", "eatpills", "useadrenaline", "threwgrenade",
		"chainsawused", "relaxedsigh", "respondaffirmative", "youarewelcome", "tlk_"
	};
	for(int i = 0; i < sizeof(sNames); i++)
	{
		if(strncmp(sConcept, sNames[i], strlen(sNames[i]), false) == 0) return true;
	}
	return false;
}

// Who has a line for this concept on this map. False if the concept isn't in any file.
bool GetAnswers(const char[] sFull, int &bits)
{
	bits = 0;
	if(!g_bReady) return false;

	static char sConcept[256];
	int i, value;
	for(; sFull[i] && sFull[i] != ' ' && sFull[i] != ','; i++) sConcept[i] = sFull[i]; // "concept context:value"
	sConcept[i] = '\0';
	StringToLower(sConcept);

	bool bKnown;
	if(g_smOrator.GetValue(sConcept, value))
	{
		if(value == -1) return false;
		bits |= value;
		bKnown = true;
	}
	if(g_smDirect.GetValue(sConcept, value))
	{
		bits |= value;
		bKnown = true;
	}
	Format(sConcept, sizeof(sConcept), "%s@%s", sConcept, g_sMap);
	if(g_smDirect.GetValue(sConcept, value))
	{
		bits |= value;
		bKnown = true;
	}
	return bKnown;
}

// Plugin start: read the files once, LOAD_TIME every frame
void LoadTalkers()
{
	g_smDirect = new StringMap();
	g_smThen = new StringMap();
	g_smCriteria = new StringMap();
	g_aOrator = new ArrayList(ByteCountToCells(128));
	g_aTalkers = new ArrayList(3);
	g_aAddons = new ArrayList(ByteCountToCells(PLATFORM_MAX_PATH));
	g_aScripts = new ArrayList(2);

	OpenTalkerFile("scripts/talker/terror_player.txt");
	ListAddons();
	Frame_LoadTalkers();
}

void Frame_LoadTalkers()
{
	float end = GetEngineTime() + LOAD_TIME;
	while(GetEngineTime() < end)
	{
		if(g_aTalkers.Length) ReadTalkerLine();
		else if(g_hAddon != null)
		{
			if(g_iAddonLevel != -1) ReadAddonEntry();
			else if(g_aScripts.Length) ReadScriptLine();
			else delete g_hAddon;
		}
		else if(g_aAddons.Length) OpenAddon();
		else
		{
			g_bReady = true;
			delete g_smCriteria;
			delete g_aTalkers;
			delete g_aAddons;
			delete g_aScripts;
			ResolveOrators();
			if(g_hCvarDebug.BoolValue) LogMessage("Talker files read: %d concepts, %d rules in addon scripts", g_smDirect.Size, g_iRules);
			return;
		}
	}
	RequestFrame(Frame_LoadTalkers);
}

// Orators hand over to survivors, so look at who can answer the follow-up (or the one after it) on this map
void ResolveOrators()
{
	delete g_smOrator;
	g_smOrator = new StringMap();

	char sConcept[128], sWord[128], sThen[512];
	int bits, count = g_aOrator.Length;
	for(int n = 0; n < count * 4; n += 4) // 3 passes, then mark the unknown ones
	{
		int i = n % count;
		g_aOrator.GetString(i + 3, sWord, sizeof(sWord));
		if(sWord[0] && strcmp(sWord, g_sMap) != 0) continue; // another map

		g_aOrator.GetString(i, sConcept, sizeof(sConcept));
		g_aOrator.GetString(i + 1, sWord, sizeof(sWord));
		if(!g_smThen.GetString(sWord, sThen, sizeof(sThen)))
		{
			if(!g_aOrator.Get(i + 2)) AddBits(g_smOrator, sConcept, 0); // only the orator speaks, whoever triggered it
			continue;
		}

		if(n >= count * 3) // a follow-up that no file answers may be answered by a script: unknown, not "nobody"
		{
			if(GetAnswers(sConcept, bits) && !bits) g_smOrator.SetValue(sConcept, -1);
			continue;
		}

		for(int pos = 0, next = 0; next != -1; pos += next)
		{
			next = BreakString(sThen[pos], sWord, sizeof(sWord));
			if(GetAnswers(sWord, bits) && bits) AddBits(g_smOrator, sConcept, bits);
		}
	}
}

void ListAddons()
{
	KeyValues kv = new KeyValues("AddonList"); // "name.vpk" "0" = turned off
	kv.ImportFromFile("addonlist.txt");

	char sFile[PLATFORM_MAX_PATH], sPath[PLATFORM_MAX_PATH];
	for(int i = 0; i < 2; i++)
	{
		DirectoryListing hDir = OpenDirectory(i ? "addons/workshop" : "addons");
		if(hDir == null) continue;

		while(hDir.GetNext(sFile, sizeof(sFile)))
		{
			int len = strlen(sFile);
			if(len < 5 || strcmp(sFile[len - 4], ".vpk", false) != 0) continue;
			FormatEx(sPath, sizeof(sPath), "%s%s", i ? "workshop\\" : "", sFile);
			if(!kv.GetNum(sPath, 1)) continue;

			FormatEx(sPath, sizeof(sPath), "%s/%s", i ? "addons/workshop" : "addons", sFile);
			g_aAddons.PushString(sPath);
		}
		delete hDir;
	}
	delete kv;
}

// Scripts are read from the VPK itself: addons share file names, so the game's file system only shows one of them
void OpenAddon()
{
	char sPath[PLATFORM_MAX_PATH];
	g_aAddons.GetString(0, sPath, sizeof(sPath));
	g_aAddons.Erase(0);

	g_hAddon = OpenFile(sPath, "rb");
	if(g_hAddon == null) return;

	int signature, version, tree;
	g_hAddon.ReadInt32(signature);
	g_hAddon.ReadInt32(version);
	g_hAddon.ReadInt32(tree);
	if(signature != 0x55AA1234)
	{
		delete g_hAddon;
		return;
	}
	int header = version == 2 ? 28 : 12;
	g_iAddonData = header + tree;
	g_iAddonLevel = 0;
	StartReading(g_hAddon, header, tree);
}

// List of files: extension, folder, file names, "", folder, ... "", extension, ... ""
void ReadAddonEntry()
{
	static bool bScripts, bFolder;

	FillBuffer(g_hAddon);
	int pos = g_iPos;
	bool bEnd = pos >= g_iEnd || !g_sBuffer[pos];
	g_iPos += strlen(g_sBuffer[pos]) + 1;
	switch(g_iAddonLevel)
	{
		case 0:
		{
			bScripts = strcmp(g_sBuffer[pos], "nut", false) == 0;
			g_iAddonLevel = 1;
			if(!bEnd) return;

			g_iAddonLevel = -1; // end of the list, now read the scripts
			if(g_aScripts.Length) StartReading(g_hAddon, g_aScripts.Get(0), g_aScripts.Get(0, 1));
		}
		case 1:
		{
			bFolder = strncmp(g_sBuffer[pos], "scripts/vscripts", 16, false) == 0;
			g_iAddonLevel = bEnd ? 0 : 2;
		}
		case 2:
		{
			if(bEnd)
			{
				g_iAddonLevel = 1;
				return;
			}

			pos = g_iPos; // CRC (4 bytes), preload size (2), archive (2), offset (4), length (4), end of entry (2)
			g_iPos += 18 + GetShort(pos + 4);
			if(!bScripts || !bFolder || GetShort(pos + 6) != 0x7FFF) return;

			int length = GetShort(pos + 12) | (GetShort(pos + 14) << 16);
			if(length <= 0) return;
			int i = g_aScripts.Push(g_iAddonData + (GetShort(pos + 8) | (GetShort(pos + 10) << 16)));
			g_aScripts.Set(i, length, 1);
		}
	}
}

int GetShort(int pos)
{
	return g_sBuffer[pos] | (g_sBuffer[pos + 1] << 8);
}

void StartReading(File hFile, int pos, int length)
{
	hFile.Seek(pos, SEEK_SET);
	g_iLeft = length;
	g_iPos = g_iEnd = 0;
}

// Keep at least 1 KB ready: one read per block is much faster than reading every byte or line from the file
void FillBuffer(File hFile)
{
	int ready = g_iEnd - g_iPos;
	if(ready >= 1024 || (ready >= 0 && g_iLeft <= 0)) return;

	if(ready < 0) // skipped more than there was
	{
		hFile.Seek(-ready, SEEK_CUR);
		g_iLeft += ready;
		ready = 0;
	}
	for(int i = 0; i < ready; i++) g_sBuffer[i] = g_sBuffer[g_iPos + i];
	g_iPos = 0;
	g_iEnd = ready;

	int count = sizeof(g_sBuffer) - 32 - ready; // room for a cut off file entry
	if(count > g_iLeft) count = g_iLeft;
	if(count > 0 && hFile.ReadString(g_sBuffer[ready], count, count) == count)
	{
		g_iEnd += count;
		g_iLeft -= count;
	}
	else g_iLeft = 0;
	g_sBuffer[g_iEnd] = '\0';
}

bool ReadBufferLine(File hFile, char[] sLine, int size)
{
	FillBuffer(hFile);
	if(g_iPos >= g_iEnd) return false;

	int len;
	while(len < size - 1 && g_iPos < g_iEnd)
	{
		sLine[len] = g_sBuffer[g_iPos++];
		if(sLine[len++] == '\n') break;
	}
	sLine[len] = '\0';
	return true;
}

// VScript rules: g_rr.rr_ProcessRules([ { criteria = [ ["concept", "X"], ["who", "NamVet"] ], responses = [ ... ] } ])
void ReadScriptLine()
{
	static char sLine[1024], sWord[128], sKey[16], sConcept[128], sThen[512], sMap[64];
	static int bits, then; // then: 1 = RThen's target is next, 2 = its concept is next
	static bool bStarted, bComment;

	if(!bStarted)
	{
		sKey[0] = sConcept[0] = sThen[0] = sMap[0] = '\0';
		bits = then = 0;
		bComment = false;
		bStarted = true;
	}

	if(!ReadBufferLine(g_hAddon, sLine, sizeof(sLine)))
	{
		AddScriptRule(sConcept, bits, sMap, sThen);
		bStarted = false;
		g_aScripts.Erase(0);
		if(g_aScripts.Length) StartReading(g_hAddon, g_aScripts.Get(0), g_aScripts.Get(0, 1));
		return;
	}

	for(int i = 0; sLine[i];)
	{
		if(bComment || (sLine[i] == '/' && sLine[i + 1] == '*'))
		{
			bComment = !(sLine[i] == '*' && sLine[i + 1] == '/');
			i += bComment ? 1 : 2;
			continue;
		}
		if(sLine[i] == '/' && sLine[i + 1] == '/') break;

		bool bString = sLine[i] == '"';
		if(!bString && !IsWordChar(sLine[i])) { i++; continue; }

		int n;
		if(bString) i++;
		while(sLine[i] && (bString ? sLine[i] != '"' : IsWordChar(sLine[i])))
		{
			if(n < sizeof(sWord) - 1) sWord[n++] = sLine[i];
			i++;
		}
		if(bString && sLine[i]) i++;
		sWord[n] = '\0';
		StringToLower(sWord);

		if(!bString)
		{
			sKey[0] = '\0';
			then = strcmp(sWord, "rthen") == 0 || strcmp(sWord, "then") == 0 ? 1 : 0;
			if(strcmp(sWord, "criteria") == 0) // next rule
			{
				AddScriptRule(sConcept, bits, sMap, sThen);
				sConcept[0] = sThen[0] = sMap[0] = '\0';
				bits = 0;
			}
		}
		else if(then == 1) then = 2;
		else if(then == 2)
		{
			then = 0;
			Format(sThen, sizeof(sThen), "%s %s", sThen, sWord);
		}
		else if(!sKey[0])
		{
			if(strcmp(sWord, "concept") == 0 || strcmp(sWord, "who") == 0 || strcmp(sWord, "map") == 0) strcopy(sKey, sizeof(sKey), sWord);
		}
		else
		{
			switch(sKey[0])
			{
				case 'c': strcopy(sConcept, sizeof(sConcept), sWord);
				case 'w': bits |= GetSpeakerBit(sWord);
				case 'm': strcopy(sMap, sizeof(sMap), sWord);
			}
			sKey[0] = '\0';
		}
	}
}

void AddScriptRule(const char[] sConcept, int bits, const char[] sMap, const char[] sThen)
{
	if(!sConcept[0]) return;

	g_iRules++;
	if(bits) AddDirect(sConcept, sMap, bits);
	else if(sThen[0])
	{
		char sGroup[16];
		FormatEx(sGroup, sizeof(sGroup), "#%d", g_aOrator.Length);
		g_smThen.SetString(sGroup, sThen);
		AddOrator(sConcept, sGroup, true, sMap);
	}
}

bool IsWordChar(int c)
{
	return (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9') || c == '_';
}

void OpenTalkerFile(const char[] sPath)
{
	if(g_aTalkers.Length >= 16) return; // files including each other

	File hFile = OpenFile(sPath, "rb", true, "GAME"); // also reads VPKs, same search order as the game
	if(hFile == null) return;

	int i = g_aTalkers.Length - 1;
	if(i != -1) g_aTalkers.Set(i, g_aTalkers.Get(i, 1) - g_iLeft - (g_iEnd - g_iPos), 2); // continue here after this file

	hFile.Seek(0, SEEK_END);
	int size = hFile.Position;
	i = g_aTalkers.Push(hFile);
	g_aTalkers.Set(i, size, 1);
	StartReading(hFile, 0, size);
}

void ReadTalkerLine()
{
	static char sLine[1024], sWord[128], sName[128], sConcept[128], sMap[64], sGroups[512];
	static int bits;
	static bool bOpen, bRule, bSpeaker, bDepends;

	int next, pos = g_aTalkers.Length - 1;
	File hFile = g_aTalkers.Get(pos);
	if(!ReadBufferLine(hFile, sLine, sizeof(sLine)))
	{
		delete hFile;
		g_aTalkers.Erase(pos--);
		bOpen = false;
		if(pos != -1) StartReading(g_aTalkers.Get(pos), g_aTalkers.Get(pos, 2), g_aTalkers.Get(pos, 1) - g_aTalkers.Get(pos, 2));
		return;
	}
	if(bOpen && !bRule && StrContains(sLine, "then ", false) == -1 && StrContains(sLine, "}") == -1) return; // line without a follow-up

	pos = StrContains(sLine, "//");
	if(pos != -1) sLine[pos] = '\0';

	pos = BreakString(sLine, sWord, sizeof(sWord));
	if(!sWord[0]) return;

	if(pos != -1 && strcmp(sWord, "#include", false) == 0) // "talker/file.txt"
	{
		BreakString(sLine[pos], sWord, sizeof(sWord));
		Format(sWord, sizeof(sWord), "scripts/%s", sWord);
		OpenTalkerFile(sWord); // read it first, then continue here
		return;
	}

	StringToLower(sWord);
	StringToLower(sLine);

	if(pos != -1 && !bOpen && strcmp(sWord, "criterion") == 0) // criterion "name" "key" "value"
	{
		pos += BreakString(sLine[pos], sName, sizeof(sName));
		next = BreakString(sLine[pos], sWord, sizeof(sWord));
		if(next == -1) return;
		BreakString(sLine[pos + next], sConcept, sizeof(sConcept));

		if(strcmp(sWord, "concept") == 0) Format(sConcept, sizeof(sConcept), "c%s", sConcept);
		else if(strcmp(sWord, "who") == 0) Format(sConcept, sizeof(sConcept), "w%s", sConcept);
		else if(StrContains(sWord, "who") != -1) sConcept = "d"; // WhoDidIt, worldWhoPutCola
		else if(strcmp(sWord, "map") == 0 && sConcept[0] != '!') Format(sConcept, sizeof(sConcept), "m%s", sConcept);
		else return;
		g_smCriteria.SetString(sName, sConcept);
		return;
	}

	if(pos != -1 && !bOpen && (strcmp(sWord, "rule") == 0 || strcmp(sWord, "response") == 0)) // new block
	{
		bRule = sWord[1] == 'u';
		BreakString(sLine[pos], sName, sizeof(sName));
		sConcept[0] = sGroups[0] = sMap[0] = '\0';
		bSpeaker = bDepends = false;
		bits = 0;
	}
	else if(pos != -1 && bOpen && bRule && strcmp(sWord, "criteria") == 0)
	{
		for(next = 0; next != -1; pos += next)
		{
			next = BreakString(sLine[pos], sWord, sizeof(sWord));
			if(!g_smCriteria.GetString(sWord, sWord, sizeof(sWord))) continue;
			switch(sWord[0])
			{
				case 'c': strcopy(sConcept, sizeof(sConcept), sWord[1]);
				case 'w': { bSpeaker = true; bits |= GetSpeakerBit(sWord[1]); }
				case 'd': bDepends = true;
				case 'm': strcopy(sMap, sizeof(sMap), sWord[1]);
			}
		}
	}
	else if(pos != -1 && bOpen && bRule && strcmp(sWord, "response") == 0)
	{
		Format(sGroups, sizeof(sGroups), "%s %s", sGroups, sLine[pos]);
	}
	else if(pos != -1 && bOpen && !bRule && StrContains(sLine, "then ") != -1) // scene "x.vcd" then any concept
	{
		for(next = 0; next != -1 && strcmp(sWord, "then") != 0; pos += next)
		{
			next = BreakString(sLine[pos], sWord, sizeof(sWord));
		}
		if(next == -1) return;
		next = BreakString(sLine[pos], sWord, sizeof(sWord));
		if(next == -1) return;
		BreakString(sLine[pos + next], sWord, sizeof(sWord));
		Format(sWord, sizeof(sWord), " %s ", sWord);
		if(StrContains(sGroups, sWord) == -1) StrCat(sGroups, sizeof(sGroups), sWord);
	}

	if(StrContains(sLine, "{") != -1) bOpen = true;
	if(StrContains(sLine, "}") == -1) return;

	bOpen = false;
	if(!bRule)
	{
		if(sGroups[0]) g_smThen.SetString(sName, sGroups);
	}
	else if(sConcept[0])
	{
		if(bSpeaker) AddDirect(sConcept, sMap, bits);
		else for(pos = 0, next = 0; next != -1; pos += next)
		{
			next = BreakString(sGroups[pos], sWord, sizeof(sWord));
			AddOrator(sConcept, sWord, bDepends, sMap);
		}
	}
}

void AddOrator(const char[] sConcept, const char[] sGroup, bool bDepends, const char[] sMap)
{
	g_aOrator.PushString(sConcept);
	g_aOrator.PushString(sGroup);
	g_aOrator.Push(bDepends);
	g_aOrator.PushString(sMap);
}

void AddDirect(const char[] sConcept, const char[] sMap, int bits)
{
	char sKey[256];
	FormatEx(sKey, sizeof(sKey), "%s%s%s", sConcept, sMap[0] ? "@" : "", sMap);
	AddBits(g_smDirect, sKey, bits);
}

void AddBits(StringMap smMap, const char[] sKey, int bits)
{
	int old;
	smMap.GetValue(sKey, old);
	smMap.SetValue(sKey, old | bits);
}

int GetSpeakerBit(const char[] sWho)
{
	static const char sNames[][] = { "gambler", "producer", "coach", "mechanic", "namvet", "teengirl", "biker", "manager" }; // L4D2_* order
	for(int i = 0; i < sizeof(sNames); i++)
	{
		if(strcmp(sWho, sNames[i]) == 0) return 1 << i;
	}
	return 0;
}

void StringToLower(char[] sText)
{
	for(int i = 0; sText[i]; i++)
	{
		if(sText[i] >= 'A' && sText[i] <= 'Z') sText[i] += 32;
	}
}
