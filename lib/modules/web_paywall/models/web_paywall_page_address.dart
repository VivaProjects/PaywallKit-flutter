import 'dart:convert';

/// 页面入口的查询字段只供会话使用，不参与下载、清单校验或资源身份。
class WebPaywallPageAddress {
  WebPaywallPageAddress._(this.address, this.parameters);
  final String address;
  final Map<String, String> parameters;

  static const _reserved = {
    'os',
    'isPad',
    'language',
    'deviceModel',
    'country',
    'appVersion',
    'runtimeEnvironment',
    'placement',
    'entryPlacement',
    'isNormal',
    'isPurchased',
    'isEligibleForFreeTrial',
    'eligibleTrial',
    'products',
    'productRef',
    'productRefs',
    'initialProductRef',
    'productId',
    'price',
    'displayPrice',
    'disclosure',
    'subscriptionPricing',
    'content',
    'custom',
    'environment',
    'bridgeVersion',
    'sessionID',
    'type',
    'capabilities',
    'allowsStoreActions',
    '__proto__',
    'prototype',
    'constructor'
  };

  factory WebPaywallPageAddress.parse(String raw) {
    if (raw.contains('#'))
      throw const FormatException('Invalid package fragment');
    final index = raw.indexOf('?');
    if (index == 0) throw const FormatException('Missing page URL');
    if (index < 0) return WebPaywallPageAddress._(raw, const {});
    final query = raw.substring(index + 1);
    if (utf8.encode(query).length > 16384) {
      throw const FormatException('Page query too large');
    }
    final result = <String, String>{};
    try {
      for (final pair in query.split('&')) {
        final separator = pair.indexOf('=');
        final key = Uri.decodeQueryComponent(
            separator < 0 ? pair : pair.substring(0, separator));
        final value = separator < 0
            ? ''
            : Uri.decodeQueryComponent(pair.substring(separator + 1));
        if (key.isNotEmpty && !_reserved.contains(key)) result[key] = value;
      }
    } on ArgumentError {
      throw const FormatException('Invalid page query encoding');
    }
    return WebPaywallPageAddress._(raw.substring(0, index), validate(result));
  }

  static Map<String, String> validate(Map<String, String> values) {
    if (values.length > 16 ||
        values.entries.any((entry) =>
            entry.key.isEmpty ||
            _reserved.contains(entry.key) ||
            utf8.encode(entry.key).length > 64 ||
            utf8.encode(entry.value).length > 256) ||
        utf8.encode(jsonEncode(values)).length > 16384) {
      throw const FormatException('Invalid page parameters');
    }
    return Map<String, String>.unmodifiable(values);
  }
}
