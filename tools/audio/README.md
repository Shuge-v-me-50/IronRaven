# 铁鸦战记 · 声音制作

两段原创配乐与全部短音效由脚本合成，无外部录音、曲库、乐谱或采样依赖。游戏直接读取随项目提供的 `asset/iron/audio`，运行游戏无需 Python 或编码工具。

- 营地 `camp.ogg` 时长 86.4 秒。六拍分组的拨弦声部与长弓呼应，底层有风声和细碎的篝火声。
- 战场 `battle.ogg` 时长 100.8 秒。低弦与框鼓按四拍分组，穿插弱音鼓边和拨弦。
- 两轨均为 32 kHz 双声道 Vorbis，音符尾音与空间混响环接。22 个短音效为 32 kHz、16 位单声道 PCM。脚步、剑击和受击各有两种变体。
- `score.py` 中的数字表示自编声部的 MIDI 音高，0 为休止。`synthesis.py` 负责拨弦、运弓、鼓面、风声、空间与母带。`foley.py` 负责短音效。

## 接入

```gdscript
var sounds = preload("res://scripts/audio/soundscape.gd").new()
add_child(sounds)
sounds.set_levels(0.55, 0.8)
sounds.music("camp")
sounds.play_sfx("equip")
```

`music` 接受 `camp`、`battle`、`off`，0.9 秒交叉淡化。同一曲目重复选择会继续播放。音量参数依次为音乐和音效，范围 0 到 1。音乐设为零时暂停，音效设为零时停止当前短音。节点不写设置或修改全局总线。

`play_sfx` 接受 `hover`、`click`、`close`、`equip`、`unequip`、`step`、`sword`、`arrow`、`magic`、`heal`、`shield`、`hit`、`death`、`combo`、`turn`、`win`、`lose`、`paint`、`save`。`guard` 也会播放 `shield`。

## 重新渲染与检查

渲染脚本使用 Python 3、NumPy 和本机支持 Vorbis 的 libsndfile。系统库无法自动发现时，可将环境变量 `SNDFILE_LIB` 设为该动态库的绝对路径。重新渲染会覆盖同名音频文件。修改声部或音效后，仅需重新运行对应脚本，再让 Godot 导入更新。

```powershell
python tools/audio/score.py
python tools/audio/foley.py
python tests/audio/check_audio.py
godot --headless --path . --script res://tests/audio/run.gd
```

离线检查验证实际解码帧数、循环接缝、峰值、平均电平及起止样本。Godot 测试覆盖播放、淡化、连续循环、音量、限流、并发优先级和静音恢复。
