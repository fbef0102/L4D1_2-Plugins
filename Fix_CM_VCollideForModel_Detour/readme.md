Author: [Dragokas](https://github.com/dragokas)

# Description | 內容
Fixed server crash caused by zero pointer of model_t passed to ```CM_VCollideForModel``` function

* Apply to | 適用於
	```
	L4D1 windows/linux
	```
	
* Require | 必要安裝
	1. [[INC] MemoryEx](https://github.com/dragokas/Memory-Extended)

* How does it fix?
	* More details in [crash_data](crash_data/) folder
	* L4D1's CM_VCollideForModel reads model->type with no NULL check (L4D2 has one).
		* A func_* spawned SOLID_VPHYSICS or SOLID_BSP with `no "model"` key gets model index 0 and a NULL model_t, so the first trace that touches it (a common's path check, a hull trace, a bullet) segfaults the server crash
		* Ported L4D2 maps carry the trap because L4D2 never crashed on it
	* Linux
		```c
		engine.so!CM_VCollideForModel(int, model_t const*) + 0x19
		engine.so!CEngineTrace::ClipRayToVPhysics(Ray_t const&, unsigned int, ICollideable*, studiohdr_t*, CGameTrace*) + 0x11d
		engine.so!CEngineTrace::ClipRayToCollideable(Ray_t const&, unsigned int, ICollideable*, CGameTrace*) + 0xe9
		```
	* [Other useful fixes to prevent crashes](https://github.com/fbef0102/Game-Private_Plugin/tree/main/Tutorial_%E6%95%99%E5%AD%B8%E5%8D%80/English/Server/Install_Fix)
	
* <details><summary>Changelog | 版本日誌</summary>

	* v1.2 (2025-10-27)
		* Private to public release
	
	* Original & Credit
		* [All codes and signature by Dragokas](https://github.com/dragokas)
</details>

- - - -
# 中文說明
修復崩潰: 傳給```CM_VCollideForModel``` 涵式內的zero pointer

* 原理
	* 想看更多細節查看資料夾: [crash_data](crash_data/)
	* 因 L4D1 Engine 內 CM_VCollideForModel 未做 NULL 判斷，無 model 鍵值的 func_* 實體（SOLID_VPHYSICS / SOLID_BSP）在被任何 Trace 射線擊中時會引發 segfault 崩潰
		* L4D2 無此問題，故移植二代地圖常包含此漏洞
	* Linux 崩潰推疊
		```c
		engine.so!CM_VCollideForModel(int, model_t const*) + 0x19
		engine.so!CEngineTrace::ClipRayToVPhysics(Ray_t const&, unsigned int, ICollideable*, studiohdr_t*, CGameTrace*) + 0x11d
		engine.so!CEngineTrace::ClipRayToCollideable(Ray_t const&, unsigned int, ICollideable*, CGameTrace*) + 0xe9
		```
	* [安裝其他實用的修復崩潰列表](https://github.com/fbef0102/Game-Private_Plugin/tree/main/Tutorial_教學區/Chinese_繁體中文/Server/安裝實用的修復)