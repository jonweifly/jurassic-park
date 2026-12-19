# 幸存者动作试玩

[本机同步回放](../../godot/captures/stride/compare.html)可以切换原速、半速和四分之一速，也能按动作定位或逐帧查看。两组各 120 帧来自原生 Godot 窗口，使用同一条固定路线和近景相机，隐藏游戏界面。每秒 60 次物理更新，每 3 次拍一张。截图与试玩包是本机构建产物。

双击「启动游戏.command」或打开[本机 macOS 试玩包](../../godot/builds/stride/LostIsle-macOS-Internal-Preview.zip)，新建普通单人局。在西岸空地拉近镜头，右键移动并在途中换方向。建帐篷后派人砍树，观察空手和抱木材返程时的步幅。进入突围演练可观察遭遇恐龙时的双手持枪。

步态按实际水平位移推进，脚部落点以原有腿长与地面高度为约束。起步前倾，急停时收脚，负重时缩短步幅。瞄准时以握把和枪管方向求两手的位置。帽带、领巾、肩带和背包卷毯跟随原模型的头部和躯干骨骼。

[Godot 第三人称示例](https://github.com/godotengine/tps-demo/blob/a82f15448e9b015440d3bbdf5e10801b260c4e9f/player/player.gd)展示了移动与瞄准分层。[GDQuest 控制器](https://github.com/gdquest-demos/godot-4-3d-third-person-controller/blob/b3bd6e81084f568be8aa44a69a0c2b1e52e806b3/player/player.gd)根据水平速度混合走跑。这里使用项目原有角色和动画，按本作的骨骼和移动方式独立实现，未引入示例代码或美术资产。

复拍可执行 `sh scripts/godot.sh --script res://tools/capture_stride.gd -- --cinematic-art`。在地貌版工程复拍基线时使用同一脚本并追加 `--baseline`。脚踝连续两帧相对角色根节点的高度都低于 0.171 米，计入一次近地水平位移。对比第 45 到 95 个物理帧的直线跑动，[上版](../../godot/captures/stride/before-metrics.json)为 56 次、均值 2.35 厘米，[本版](../../godot/captures/stride/metrics.json)为 34 次、均值 0.34 厘米。高抬脚减少了符合条件的帧数。该数据不能代表所有坡面、转向或鞋底接触。
