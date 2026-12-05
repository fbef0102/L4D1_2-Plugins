# Description | 內容
Forces survivors and infected to spectate if they're AFK after certain time

* Apply to | 適用於
    ```
    L4D1
    L4D2
    ```

* Image | 圖示
    *  Warn time and spec (AFK警告提示並強制旁觀)
    <br/>![L4DVSAutoSpectateOnAFK_1](image/L4DVSAutoSpectateOnAFK_1.jpg)
    *  Warn time and kick while on spec (旁觀區AFK警告提示並踢出伺服器)
    <br/>![L4DVSAutoSpectateOnAFK_2](image/L4DVSAutoSpectateOnAFK_2.jpg)

* Require | 必要安裝
	1. [left4dhooks](https://forums.alliedmods.net/showthread.php?t=321696)
	2. [[INC] Multi Colors](https://github.com/fbef0102/L4D1_2-Plugins/releases/tag/Multi-Colors)

* Directory Structure | 檔案結構
	```php
    /
    ├── plugins/
    │   └── L4DVSAutoSpectateOnAFK.smx            # Compiled plugin | 已編譯的插件
    ├── scripting/
    │   └── L4DVSAutoSpectateOnAFK.sp             # Source code | 源碼
    └── translations/
        └── L4DVSAutoSpectateOnAFK.phrases.txt    # Multi-language translation | 翻譯多國語言
    ```

* <details><summary>Related Plugin | 相關插件</summary>

	1. [l4d_afk_commands](/l4d_afk_commands): Adds commands to let the player spectate and join team. (!afk, !join, etc.), but no change team abuse.
		> 提供多種命令轉換隊伍陣營 (譬如: !afk, !join), 但不可濫用.
</details>

* <details><summary>ConVar | 指令</summary>

	* cfg/sourcemod/L4DVSAutoSpectateOnAFK.cfg
        ```php
        // AFK detection: A warning prompt appears after X seconds before moving the player to spectator.
        l4d_specafk_warnspectime "20"

        // The player is forced into spectator X seconds later if they remain AFK (after warn)
        l4d_specafk_spectime "15"

        // AFK detection: A warning prompt appears after X seconds before kicking the spectator.
        l4d_specafk_warnkicktime "60"

        // The player is kicked X seconds later if they remain AFK while on spec (after warn)
        l4d_specafk_kicktime "30"

        // Check AFK/Warn time interval
        l4d_specafk_checkinterval "1"

        // If 1, kick enabled on afk while on spec
        l4d_specafk_kickenabled "1"

        // If 1, player will still be forced to spectate and kicked whether surviros leave saferoom or not.
        l4d_specafk_saferoom_ignore "0"

        // Players with these flags have immune to be kicked while spec. (Empty = Everyone, -1: Nobody)
        l4d_specafk_immune_access_flag "z"

        // If 1, Reset time when player types words in chatbox.
        l4d_specafk_say_reset "1"

        // Reset detection timer if the player moves beyond this distance. (Every _specafk_checkinterval interval)
        l4d_specafk_move_distance "80.0"

        // If 1, Display "You're spectating. Join any team to play." message to afk spectator
        l4d_specafk_join_hint_msg "1"
        ```
</details>

* <details><summary>Changelog | 版本日誌</summary>

    * v2.7 (2026-12-5)
        * Minimum distance a player must move to reset the AFK timer.
        * Update cvars

    * v2.6 (2025-2-12)
        * Stop timer when game is paused
        
    * v2.5 (2024-6-27)
    * v2.4 (2023-3-20)
        * Update cvars

    * v2.3 (2023-3-9)
        * Improve afk detection
        * Add more Translation
        * Add multicolors 

    * v2.2
        * [AlliedModders Post](https://forums.alliedmods.net/showpost.php?p=2728816&postcount=98)
        * Add more hints
        * Fixed wrong timer
        * Remake code, convert code to latest syntax
        * Fix warnings when compiling on SourceMod 1.11.
        * Optimize code and improve performance
        * Translation Support

    * v1.3.1
        * [Original plugin from djromero](https://forums.alliedmods.net/showthread.php?p=761203)
</details>

- - - -
# 中文說明
當有玩家AFK一段時間，強制將玩家旁觀並踢出伺服器

* 原理
	* 如果玩家不動則一段時間後強制旁觀
        * 倒地、掛邊、被特感抓、打字聊天則忽略
    * 如果玩家在旁觀區不下來玩則一段時間後強制踢出伺服器
        * 管理員不受影響

* 用意在哪?
    * 惡意玩家進來伺服器掛機佔位子，不用等隊友投票踢出遊戲
    * 強制玩家進來旁觀必須得遊玩，不得到旁觀區
    * 空出伺服器位子讓給其他玩家

* <details><summary>指令中文介紹 (點我展開)</summary>

	* cfg/sourcemod/L4DVSAutoSpectateOnAFK.cfg
        ```php
        // 在遊戲中偵測AFK 20秒後開始出現警告提示
        l4d_specafk_warnspectime "20"

        // 15秒後強制旁觀 (當已經出現警告提示)
        l4d_specafk_spectime "15"

        // 在旁觀區偵測AFK 60秒後開始出現警告提示
        l4d_specafk_warnkicktime "60"

        // 30秒後踢出伺服器 (當已經出現警告提示)
        l4d_specafk_kicktime "30"

        // 每隔1秒檢查所有玩家AFK狀態
        l4d_specafk_checkinterval "1"

        // 為1時，啟動旁觀者AFK踢出伺服器
        l4d_specafk_kickenabled "1"

        // 為1時，即使玩家在安全區域內依然強制旁觀並踢出伺服器
        l4d_specafk_saferoom_ignore "0"

        // 擁有這權限的玩家在旁觀區不會被踢出伺服器 (留白 = 任何人都有權限, -1: 任何人都沒權限)
        l4d_specafk_immune_access_flag "z"

        // 為1時，玩家聊天打字視為不是AFK掛機狀態
        l4d_specafk_say_reset "1"

        // 玩家移動超過此距離時重置AFK計時器 (每隔 _specafk_checkinterval 秒檢查一次)
        l4d_specafk_move_distance "80.0"

        // 為1時，顯示 "你正在旁觀，輸入 !join 加入遊戲..." 訊息給AFK旁觀者
        l4d_specafk_join_hint_msg "1"
        ```
</details>

