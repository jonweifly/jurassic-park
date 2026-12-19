# 听见雨林

[同步试听](../../godot/captures/soundscape/compare.html) · [旧版录音](../../godot/captures/soundscape/before.wav) · [新版录音](../../godot/captures/soundscape/after.wav) · [macOS 内部试玩包](../../godot/builds/soundscape/LostIsle-macOS-Internal-Preview.zip)

本机试听页内嵌两段录音。先调低耳机音量，按 A 或 B 可在同一位置切换。勾选「匹配整段平均电平」会将整段均方根较高的一版调低，保留各段原有的动态变化。

| 起点 | 试听重点 |
| --- | --- |
| 0 秒 | 草地、海岸沙土、浅水。脚步跟随动画落脚，随速度与搬运状态调整。 |
| 6.5 秒 | 砍木、卸货、锤击、采矿。入库时能听到木料滚动。 |
| 10 秒 | 迅猛龙从右侧接近，随后响起反击的枪声。 |
| 15 秒 | 暴君从左侧走进雨幕，鸟虫声减弱。听重踏、长吼和停下后的呼吸。 |

新开普通单人局，往西岸、草地和浅滩移动。将镜头移向岸边或溪流可以听到水声渐强。选「突围演练」能较快遇到追击的恐龙。音量可在游戏设置中分别调整。只有当前视野内的恐龙会触发近身声音，旋翼和营地警报保留原有远程提示规则。声音不改变 AI 听觉、视野、移动或存档。

## 复验与复录

使用 Godot 4.4.1 的原生音频驱动。在仓库根目录运行以下命令。音效生成脚本及授权见[音频目录](../../godot/assets/audio/README.md)。

```sh
python3 scripts/test-core.py --only soundscape,audio,environment_audio,airlift_audio
sh scripts/godot.sh --max-fps 100 --disable-render-loop --script res://tools/capture_soundscape.gd -- --cinematic-art
python3 scripts/compare-soundscape.py
```

两段录音均从游戏主总线采集，使用同一脚本指定行动、镜头焦点、可见格、昼夜和天气。它们是 26 秒的受控演示。旧版来自本轮改动前保留的本地工程。在旧工程中运行同一采集脚本并追加 `--out=/绝对路径/before.wav` 即可另存基线。比较脚本依赖 NumPy，并要求两段录音在 `godot/captures/soundscape/` 下。录音、试听页和安装包为本地生成文件。
