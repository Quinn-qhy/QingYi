# QingYi

A compact floating translator for Apple silicon Macs. Type or paste text to translate it into Simplified Chinese, then click the speaker to hear the original.

## Features

- Resizable two-line window with a 212 × 62 pt minimum, adjustable opacity and optional always-on-top mode.
- English by default, plus French, German, Italian, Japanese, Korean and Spanish.
- British English pronunciation prioritises Daniel and falls back to the system British English voice.
- Built with SwiftUI, AppKit, Translation and AVFoundation. No third-party API keys required.

## Build and run

Use an Apple silicon Mac with macOS 15 or later and Xcode 16 or later. Run these commands from the project folder.

```bash
bash build.sh
open "build/QingYi.app"
```

The build is signed locally for testing. macOS may ask to download translation languages on first use.

## 使用方法

在上栏输入或粘贴原文，简体中文译文会自动显示在下栏。拖动左侧圆点移动浮窗，拖动右下角调整大小，双击右下角恢复最小尺寸。

| 操作 | 快捷键或入口 |
| --- | --- |
| 替换原文 | ⌘⇧V |
| 朗读或停止 | ⌘R |
| 清空 | ⌘K |
| 调整置顶、透明度和原文语言 | ⋯ 菜单 |
