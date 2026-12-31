# 真空铁幕（剧情 + UI 整改）
用 Godot 4.8 导入本目录 project.godot，F6 不同于 F5：请按 F5 运行主场景。
首次启动从序幕开始，未覆盖旧版工程；建议先使用新的测试存档。
- 顶部：存档、读档、重新开始（确认）、关系、预览 [F]（仅动画，不结算）。
- Tab：隐藏/恢复 HUD 与对白、关系浮层；Esc：关闭调酒/成长/暗格面板或恢复隐藏界面。
- Space / Enter：在可继续时推进；F11 全屏；F1 / F2 / F3 和 Shift+F 为重置式试读，均提示确认。
- 调酒：点击同一原料可再次取消；清空会复位加料、原料和附加动作；卡座显示自由调配说明。
- Day04 试玩结束保留当前状态，可存档；Day05 尚未制作。
- Windows 导出：在 Godot 编辑器安装相同版本官方导出模板，选择 Windows Desktop 预设。此次云端无 Windows 模板，未提供未经验证的 exe。
测试脚本：tests/shift_check.gd, story_regression.gd, cole_regression.gd, ui_regression.gd, layout_regression.gd。用独立 XDG_DATA_HOME / 测试存档避免污染已有进度。
