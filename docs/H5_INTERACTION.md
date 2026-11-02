# 宿主交互反馈

`WebPaywallController`、`PaywallFlowController` 和 `PaywallSessionFactory` 提供可选 `void Function(PaywallInteraction)? onInteraction`，通过 `native_paywall.dart` 导出类型。默认不震动，宿主决定是否反馈。

在现有构造参数中加入以下回调；宿主导入 `package:flutter/foundation.dart` 和 `package:flutter/services.dart`：

```dart
onInteraction: (interaction) {
  if (defaultTargetPlatform == TargetPlatform.iOS) {
    HapticFeedback.lightImpact();
  }
},
```

`interaction.action` 使用 `PaywallInteractionAction`，支持区分购买、选项切换等反馈。反馈不能代替交易结果事件。回调应快速返回，不在其中发起交易或切换路由。

临时遮盖路由暂停通知；缓存交接解除旧宿主回调并绑定新宿主。高层会话还验证当前 generation。销毁、退场、预加载和交易期间均不通知。Flutter SDK 不引入额外依赖和宿主框架。

协议见 [INTERACTION.md](../protocol/INTERACTION.md)。
