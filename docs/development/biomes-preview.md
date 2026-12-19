# 原始荒岛 · 西岸、雨林与河谷

双击根目录的「启动游戏.command」，或解压本机 [macOS 试玩包](../../godot/builds/biomes/LostIsle-macOS-Internal-Preview.zip)。新开普通 25 分钟单人局，开局从西岸登陆。建议先用中或高画质，向西看沙滩，向东北进入林间空地，向岛中央探索溪流。移动角色能揭开视野。想快速检查战斗和撤离，可以从菜单启动[突围演练](airlift-preview.md)。

[六组同机位画面对照](../../godot/captures/biomes/compare.html)以本轮开始前的突围演练版为基线。西岸、雨林、河谷三组镜头隐藏界面、角色和迷雾，登陆、涉水、交战三组保留游戏视野与界面。使用 Godot 原生窗口，固定地图、相机与时间。战斗为脚本布置的场景，动画相位可能有差异。图片、对比页和试玩包仅保存在本机。

本轮借鉴 [Terrace Lab](https://github.com/XiaoQiGe7/godot-lowpoly-terrain) 对自然分区和植被分层的处理，在 Godot 4.4.1 中独立实现。原有岛屿高度、河道、木材储量、通路和建筑用地继续决定对局。程序按到海面与溪流的距离布置湿沙、泥岸与植物，生成的椰树、树蕨、矮蕨和香蒲使用原创网格。生长于木材格的树木可采伐，阻挡区沙滩上的椰树仅作装饰。低画质关闭额外地表植被。整岛随机生成留待后续评估。

复拍新版使用 `sh scripts/godot.sh --script res://tools/capture_biomes.gd -- --cinematic-art`。只有在基线工程中才追加 `--baseline`。对比性能可用 `sh scripts/godot.sh --script res://tools/profile_environment.gd -- --cinematic-art`，查看[基线](../../godot/captures/biomes/before-performance.json)与[本轮数据](../../godot/captures/biomes/performance.json)。该工具在暴雨、42 只恐龙的场景下采集 180 次，迭代时间包含强制绘制和等待，受后台负载影响。
