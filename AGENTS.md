# 项目规则

## 构建、测试与交付

- 只有用户明确要求构建或运行测试时，才执行对应操作。会触发构建或测试的打包、校验及发布脚本同样遵守此规则。
- 交付时按任务范围说明静态检查、构建、测试及运行验证的实际状态。涉及打包机同步、后台发布或线上生效时，分别报告各自的验证结果。

## 原生与 H5 的数据和文案边界

- H5 负责商品声明、页面展示、交互和桥接动作。页面文案由 H5 从所属包的 `content.json` 加载并校验。原生负责点位路由、商店查询、优惠资格、购买、恢复、验单及关闭和法律链接等宿主动作。H5 文案和选中态不得决定真实价格、资格或交易结果。
- 原生用于展示的商品信息限于商店价格与披露和宿主确认的资格，页面需求特别说明的情况除外。正式页必须等待有效商店价格与披露，缺失时不得开放购买。仅未取得原生注入数据的浏览器预览可用美元演示价格和披露。
- `bootstrap` 限于商店价格与披露、宿主确认的资格、必要协议元数据、会话适配数据和受限的 `custom`。适配字段限定为 `os`（`iOS` / `Android`）、`isPad`（布尔值）、`language`、`deviceModel`、`country`、`appVersion`、`runtimeEnvironment` 和 `placement`。原生不得注入其他页面数据或文案。`custom` 不得覆盖商店价格、披露或文案。远端页面自行读取 `content.json`，iOS 离线包可将同一份内容编入页面脚本。
- `country` 仅取商店账户国家，使用 ISO 3166-1 alpha-3 大写代码，缺失传空字符串并由 H5 使用默认展示。设备型号只传机型，应用版本使用面向用户的版本号。宿主可按会话配置适配数据和环境，未配置的 iOS 字段沿用 SDK 当前值。外部配置遵守相同边界，变化后不得复用旧 WebView 会话。
- 点位可自由关联 H5。支持 `productRequest` 的页面收到 `sessionContext` 后通过 `productsRequest` 声明真实商店 ID，清单和原点位商品组合不限制动态请求集合。旧页面按 `page.json` / 发布清单查询，其展示绑定须与清单一致。H5 按 `productRef` 精确匹配，不得按数组位置、原点位商品组合或 A/B、X/Y 业务规则替换。购买限于本会话请求或按清单查询、实际返回且通过宿主交易策略的商品，缺失商品不得借用其他商品或演示价格。
- `runtimeEnvironment` 由宿主显式配置为 `test` 或 `production`，默认 `test`，非法值报错。配置请求、商品绑定、注入和缓存身份须使用同一环境，禁止从编译模式、商店 Sandbox 或地区推断环境，禁止跨环境商品回退。`environment.placement` 由高层入口注入实际点位，未指定传空字符串，不得从文档 ID、页面路径或商品分组推断，且须参与会话缓存身份。

- 字段、时序与兼容细节见本仓库的[桥协议](docs/PROTOCOL.md)、[动态商品](protocol/DYNAMIC_PRODUCTS.md)、[会话与设备](protocol/SESSION_DEVICE.md)、[价格披露](protocol/SUBSCRIPTION_PRICING.md)和[宿主接入](docs/INTEGRATION.md)。修改桥接时核对 H5、iOS、Flutter、预览、协议快照和接入文档，交付时说明各端影响及需要同步的内容。

## 独立仓库

- 当前目录是独立 SDK Git 仓库，包入口位于根目录；禁止依赖父目录、另一个 SDK 或业务项目。
- 协议快照在本仓库 `protocol/`，修改桥接仍需评估其他实现兼容性，但本仓库可以独立构建和发布。
- 本仓库独立维护版本、CHANGELOG.md 和标准 `X.Y.Z` 标签；发布流程见 `docs/RELEASING.md`。

## SDK 框架独立性（强制）

- Flutter SDK 禁止直接或间接引入 GetX，以及宿主级状态管理、路由或依赖注入框架（如 Provider、Riverpod、Bloc、GetIt、go_router、auto_route）；不得以换包或自建全局服务定位器绕过此规则。
- SDK 公共 API、示例和测试不得要求 GetMaterialApp、GetPage、Binding、全局容器或宿主采用特定应用架构。宿主自行使用这些框架不受限制，但 SDK 不依赖它们。
- 使用普通 Dart 对象和构造参数注入依赖；状态使用 Flutter 标准 ValueNotifier/ChangeNotifier/Listenable，异步结果使用 Future、Stream 或类型明确的回调；导航必须使用宿主显式提供的 BuildContext/NavigatorState。
- 每个会话、控制器、监听、定时器和预加载句柄必须有明确所有者与释放时机。缓存交接、取消、宿主卸载、嵌套 Navigator 和真实路由退场必须覆盖回归测试。
- 通用 Flutter/GetX 技能或宿主业务项目规范不能覆盖以上 SDK 边界；不得为遵循应用层习惯而重新引入框架。
- 增加运行时依赖必须说明它承载的 SDK 必需能力并审查依赖树。依赖白名单与框架禁用检查位于 `test/sdk_architecture_test.dart`，不得为方便引入框架而放宽或删除检查。
