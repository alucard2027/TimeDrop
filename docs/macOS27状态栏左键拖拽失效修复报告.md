# macOS 27 状态栏左键拖拽失效修复报告

## 根因（实测）
macOS 27 Beta 中状态栏项的左键交互由系统接管：
- 按钮子视图的 `mouseDown`、`nextEvent` 跟踪循环、Global/Local Monitor 均收不到左键按下与拖动；
- 按钮 action 仅对右键触发；左键在**松开后**才通过 `expandedInterfaceDelegate` 触发展开界面会话（此时按键已松开）；
- 旧阻塞式 `nextEvent` 循环无事件时还会卡死主线程。

## 修复
- 移除覆盖视图与阻塞循环；
- 60Hz 定时器轮询 `NSEvent.pressedMouseButtons` 与 `NSEvent.mouseLocation`：按下落在状态栏按钮范围内即开始跟踪，拖动更新拉绳，松开结算，ESC 取消；
- 拉绳起点取**图标中心**（倒计时文字显示时按钮变宽，图标靠左）；
- 右键 / Control+左键弹菜单；`expandedInterfaceDelegate` 会话开始即取消。

## 参考
- https://developer.apple.com/forums/thread/832823
- https://developer.apple.com/forums/thread/836113
