# 《真空铁幕》 · 底舱酒吧

月面停火区的四天夜班。以仿生调酒师的视角接待来客，调配饮品，在交易、情报与信任之间作选择。

## 剧情资料（含剧透）

[从序幕读到第四夜](docs/narrative/recap.md) · [科尔和霍尔](docs/narrative/cole.md) · [四桌与七种收场](docs/narrative/branches.md) · [逐场剧本与目录](docs/narrative/README.md) · [单文件合订本](docs/narrative/full.md)

## 在电脑上运行

[下载 develop 工程 ZIP](https://github.com/lutang087-droid/vacuum-iron-curtain/archive/refs/heads/develop.zip)，解压后用 Godot 4.8 导入根目录的 `project.godot`，等待资源导入完成，按 **F5**。操作说明见[试运行指南](docs/README_试运行.md)。

## 从手机发起开发任务

在手机上打开 Codex，若有 **Default environment（默认环境）** 就选它，也可继续原有的云端对话。指定 `lutang087-droid/vacuum-iron-curtain` 和 `develop`。首次验证可以发送以下只读任务。

> 从 GitHub 取出 lutang087-droid/vacuum-iron-curtain 的 develop 分支，读取最新提交和 AGENTS.md，告诉我最新提交短号和主场景路径，运行 python3 tools/check.py，不改文件，不提交。

开发任务示例

> 基于 develop，修复调酒面板的键盘焦点，保留鼠标操作，补充测试。测试通过后提交到 develop，并给我提交链接和电脑验收步骤。

若没有默认环境或希望固定工具版本，可在网页或桌面端为该仓库准备并发布环境，在手机选择它。确认起点包含 `project.godot`。默认分支 main 不含此试玩工程。未提交的修改请回到原任务继续处理。

## 云端检查

Linux 环境需有 Python 3 和 Godot 4.8。运行 `python3 tools/check.py`，也可用环境变量 `GODOT` 指定可执行文件。脚本复制工程，独立导入资源并隔离测试存档。

| 测试 | 检查内容 |
| --- | --- |
| story_regression | 跨日旗标、情报条件、重复结算 |
| cole_regression | 科尔两次报价、拒绝、四桌拾音片、补款与旧存档 |
| ui_regression | 界面开关、调酒、存读档、重启确认 |
| layout_regression | 1280×720 直接加载节点后的对话框边界 |
| shift_check | 从序幕走到第四天结束的一条连续路线 |

无界面测试没有覆盖所有分支，也不能验证 Windows 下的画面、音效和输入体验。
