# 透明全屏覆盖层

查询接口点位行配置 `"displayModeKey":"overlay"`，直接配置使用 `"presentations":{"offer":"overlay"}`。通过原有 `PaywallPresenter.present` 打开，或用 `PaywallFlowController(presentationOverride: WebPaywallPresentation.overlay, ...)` 固定本次模式。省略配置仍为全屏；旧 SDK 不保证识别 overlay，投放前应先升级宿主。

Presenter 使用宿主提供的 Navigator，创建非 opaque 全屏路由，淡入淡出且不绘制默认 Scaffold 背景。overlay 会话在第一次导航前设置 WebView 透明，预加载身份包含透明配置，禁止复用其他背景模式的会话。Android overlay 不使用常驻的根 Overlay 表面，避免表面越过后续路由。低层 `WebPaywallController` 自行嵌入时可指定 `transparentBackground: true`，外层透明路由和交互隔离由宿主负责。

需要覆盖底部导航和整个页面时，传入包含它们的根 Navigator；嵌套 Navigator 只覆盖自身范围。背景路由继续挂载，暂停视频等行为由宿主通过展示和退场回调处理。透明区域阻止触摸穿透，系统返回继续遵循会话关闭权限和交易门禁。关闭、取消、卸载及后续点位沿用原有回收流程，后续点位等待当前路由完整退场。

H5 的 `html`、`body` 和根节点设置透明，自行绘制全视口的 `rgba(0,0,0,.48)` 遮罩、居中卡片或异形海报。SDK 不添加遮罩，也不默认响应遮罩点击；H5 需要时发送既有 `close` 桥动作，SDK 校验宿主关闭权限。控件避开实际安全区，矮屏内容可滚动，装饰资源保留 alpha 通道。不透明的旧 H5 仍会遮住宿主。

加载和失败仍使用 SDK 的可操作状态层，首屏就绪后显示透明 H5。需要后台准备时沿用 `waitsForReady` / 预加载。价格及披露来自商店，资格由宿主确认，文案从页面 `content.json` 加载；不增加 bootstrap 字段。

运行 `flutter test test/paywall_presentation_parity_test.dart test/paywall_host_controls_test.dart test/paywall_framework_lifecycle_test.dart test/sdk_architecture_test.dart` 验证模式解析、透明路由和表面、触摸隔离、关闭接续、嵌套 Navigator 与回收。Android/iOS 原生 WebView 合成效果、安全区、购买/恢复与法律页需在宿主设备验收。
