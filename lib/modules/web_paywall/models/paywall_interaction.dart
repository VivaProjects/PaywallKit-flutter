/// 交互意图只用于宿主反馈，不代表交易或选中结果。
enum PaywallInteractionAction {
  purchase,
  restore,
  close,
  terms,
  privacy,
  select,
  toggle,
  dismissDetails
}

/// 经过会话门禁校验的 H5 交互，不携带文案或价格。
class PaywallInteraction {
  const PaywallInteraction(
      {required this.targetID, required this.action, this.productRef});
  final String targetID;
  final PaywallInteractionAction action;
  final String? productRef;

  /// 拒绝未知动作、空目标和当前报价之外的商品。
  static PaywallInteraction? fromMessage(
      Map<String, dynamic> message, Iterable<String> productRefs) {
    final target = message['targetID'],
        rawAction = message['action'],
        ref = message['productRef'];
    if (message['bridgeVersion'] != 2 ||
        target is! String ||
        target.trim().isEmpty ||
        target.length > 160) return null;
    final actions = PaywallInteractionAction.values
        .where((value) => value.name == rawAction);
    if (actions.isEmpty) return null;
    if (message.containsKey('productRef') &&
        (ref is! String || !productRefs.contains(ref))) return null;
    if (actions.first == PaywallInteractionAction.select && ref == null)
      return null;
    return PaywallInteraction(
        targetID: target, action: actions.first, productRef: ref as String?);
  }
}
