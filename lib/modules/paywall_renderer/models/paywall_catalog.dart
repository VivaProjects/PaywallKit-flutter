/// 由宿主固定商店引用，配置不包含实际商店交易参数。
class PaywallCatalog {
  PaywallCatalog(
      {required List<String> productRefs,
      required this.recommendedRef,
      this.allowsDocumentProducts = false})
      : productRefs = List.unmodifiable(productRefs);
  final List<String> productRefs;
  final String recommendedRef;

  /// 显式允许远端文档新增商品；默认维持旧宿主固定目录校验。
  final bool allowsDocumentProducts;
}
