# 一笔缝果

像素果摊上，苹果、梨和橙子被抛到空中。拖动半片水果去找另一半，再把拼好的水果放进篮子。

## 怎么玩

1. 按住半片水果，拖到同种水果的另一半旁边，让切口合在一起。
2. 路线要绕开完整的水果。划到整果会把它切开，这一波就得重来。
3. 拖动拼好的水果放进对应的篮子。后两关还有入篮倒计时，拼好前可以先看准篮子的位置。

三关依次为「单篮练手」「双篮分果」「三篮冲刺」。

## 在电脑上运行

1. 安装 [Dora SSR](https://dora-ssr.net/)。本项目来自 Dora SSR 1.10.2 的导出包，建议使用相同版本。
2. 在 GitHub 点击 **Code → Download ZIP**，解压后找到直接包含 `init.lua` 的文件夹。
3. 把这个文件夹放进 Dora SSR 工作区，命名为 `fruit-stitch`。打开 Dora SSR 的项目列表，选择 `fruit-stitch` 并运行。

macOS 用户也可以在 Dora SSR 工作区打开终端，执行下面的命令。这里假设应用安装在“应用程序”目录。

```sh
'/Applications/Dora.app/Contents/MacOS/Dora' cli run -p fruit-stitch
```

仓库提供 Lua 源码和游戏资源。要在浏览器中玩，可用 Dora SSR 的「导出 HTML」功能生成网页包。

## 代码与素材来源

- `Rules.lua` 定义抛物、拼合和入篮判定，`Front.lua` 负责画面和拖动操作。五段音效由脚本合成。
- 水果改编自 GamerYouTubik 的 [16×16 水果素材](https://opengameart.org/content/16x16-fruits-for-rpg-roguelike-puzzle-sprites)，放大后补绘了切面。木框与按钮改编自 Kenney 的 [UI Pack – Pixel Adventure](https://opengameart.org/content/ui-pack-pixel-adventure)。两套素材均以 [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) 发布。
- `Font/FruitMarket.ttf` 来自 TakWolf 的 [缝合像素字体](https://github.com/TakWolf/fusion-pixel-font) 12px 简体中文比例版。字体按 [SIL OFL 1.1](Font/OFL.txt) 分发。请保留[相关字体许可](Font/LICENSES/)和[素材说明](Art/CREDITS.txt)。
