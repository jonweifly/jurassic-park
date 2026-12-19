# 幸存者近景与状态动作

[打开本机同步对比](../../godot/captures/survivor-states/compare.html)或[下载本机 macOS 试玩包](../../godot/builds/survivor-states/LostIsle-macOS-Internal-Preview.zip)。回放可按动作定位，支持半速、逐帧和单段循环。两版均使用上一轮跑步与射击动作，本轮在原有骨架上更新了面部、手套、服装与人物反应。

在西岸新开一局，建好帐篷后连续采集木材，停步观察呼吸变化。主菜单的「突围演练」可以快速体验遇险转头与撤离动作。遇见视野内的近处恐龙，角色会朝它看并降低重心。受伤时先收身，血量偏低时会用左手护住侧腹，搬运、挥动工具和举枪时优先保持握姿。治疗后逐渐恢复。点击「前往 H 撤离点」会出现更明显的冲刺姿态。喘息与冲刺只改变动作，移动速度、体力和采集规则保持原样。

回放从 Godot 4.4.1 原生窗口以近景相机采集，隐藏界面。前后两版都按固定时机放置恐龙、调整血量、设置搬运与撤离状态，便于对照。每秒 60 次物理更新，每 4 次采集一张，8 秒共 120 对画面。运行 `sh scripts/godot.sh --script res://tools/capture_survivor_states.gd -- --cinematic-art` 可复拍本轮。仅在上一轮工程复拍基线时追加 `--baseline`。对比页、回放帧、位置记录与试玩包保存在本机，未纳入 Git。

相关回归可执行 `python3 scripts/test-core.py --only survivor_reactions,survivor_motion,contact,production_assets,motion_camera_regression,polish,save_reload,harvest_approach,airlift_input,coop_rules`。
