# H5 动态商品请求

支持 `productRequest` 的页面收到 `sessionContext` 后，通过 `productsRequest` 声明实际商店商品 ID。桥版本、会话 ID 和运行环境必须与当前会话匹配，每会话只接受一次请求。动态请求允许清单外商品，旧页面按发布清单查询。

`productRefs` 必须包含 1–100 个互不重复的非空字符串，每个 ID 最长 256 个 UTF-16 代码单元。SDK 和预览按 UTF-8 字节计算整条 JSON 消息长度，`productsRequest` 上限为 160 KiB，其余 H5 出站消息保留 2 KiB 上限。超出消息大小的请求会被忽略。

页面同时声明 `productRequest`、`renderReady` 和 `deferredProducts` 时，宿主先发送空 `products` 的 `bootstrap`，然后以同一会话的 `productsUpdated` 交付查询结果。即使启用 `waitsForProducts`，首屏仍采用此流程。其余页面等查询完成后接收 `bootstrap`。未收到有效商店报价和披露的商品不可购买。

启用 `waitsForProducts` 或宿主要求 `requiresStoreProducts` 时，全量缺货会使会话失败。部分缺货继续交付已匹配报价。

购买和恢复均受宿主的 `allowsStoreActions` 控制。购买还必须命中本会话商店实际返回的商品。旧页面与动态页面都由宿主交易桥执行逐商品限制。宿主可读取点位的 `purchasableProductRefs` 实施名单策略。恢复无需命中商品 ID。

浏览器预览仅返回模拟表中有报价的 ID。页面向预览宿主暴露已发送的能力后，预览可用空 `bootstrap` 和延迟约 800 毫秒的 `productsUpdated` 模拟首屏和报价到达。缺失商品继续省略，模拟恢复与购买不发起商店交易。
