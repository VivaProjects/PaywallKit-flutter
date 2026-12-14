import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_paywall/native_paywall.dart';
import 'package:webview_flutter_platform_interface/webview_flutter_platform_interface.dart';
import 'paywall_client_test.dart' as config;
import 'support/fake_webview.dart';
import 'web_paywall_session_test.dart' show FakeBridge, settle;

class ControlledBridge extends FakeBridge implements PaywallStoreActionPolicy {
  final productsResult = Completer<List<PaywallStoreProduct>>();
  List<PaywallStoreProduct>? refreshedProducts;
  @override
  bool requiresStoreProducts = true;
  @override
  bool allowsStoreActions = true;
  @override
  Future<List<PaywallStoreProduct>> products(List<String> refs, String group) =>
      refreshedProducts == null
          ? productsResult.future
          : Future.value(refreshedProducts);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('logging override is independent from runtime environment', () {
    addTearDown(() => PaywallLogging.mode = PaywallLoggingMode.automatic);
    PaywallLogging.mode = PaywallLoggingMode.automatic;
    expect(PaywallLogging.isEnabled('test'), isFalse);
    expect(PaywallLogging.isEnabled('production'), isFalse);
    PaywallLogging.mode = PaywallLoggingMode.enabled;
    expect(PaywallLogging.isEnabled('production'), isTrue);
    PaywallLogging.mode = PaywallLoggingMode.disabled;
    expect(PaywallLogging.isEnabled('test'), isFalse);
  });
  test('URL defaults and host custom are frozen for both bridge messages',
      () async {
    final platform = FakeWebViewPlatform();
    WebViewPlatform.instance = platform;
    final configuration = config.parse(config.payload());
    final doc = configuration.documentForPlacement('settings')!;
    final bridge = FakeBridge()..available = ['outside'];
    WebPaywallController create(String value) => WebPaywallController(
        document: doc.withUrlParameters({'yearly79': value, 'flag': 'server'}),
        storefrontGroup: 'settings',
        environment: config.environment,
        sessionPolicy: configuration.sessions['settings'],
        custom: {'flag': 'host', 'isNormal': true},
        bridge: bridge,
        allowsDismiss: true,
        dismiss: () {},
        openLegal: (_) {},
        resourceCache: WebPaywallResourceCache(
            directory: () async => throw StateError('remote')));
    final controller = create('trial14'), other = create('other');
    addTearDown(controller.dispose);
    addTearDown(other.dispose);
    expect(controller.sessionIdentity, isNot(other.sessionIdentity));
    controller.start();
    await settle();
    platform.controller.receive({
      'type': 'ready',
      'bridgeVersion': 2,
      'capabilities': ['productRequest']
    });
    await settle();
    final context = platform.controller.messages.single;
    expect(context['type'], 'sessionContext');
    expect(context['custom']['yearly79'], 'trial14');
    expect(context['custom']['flag'], 'host');
    expect(context['custom']['isNormal'], isTrue);
    platform.controller.receive({
      'type': 'productsRequest',
      'bridgeVersion': 2,
      'sessionID': context['sessionID'],
      'runtimeEnvironment': 'test',
      'productRefs': ['annual', 'outside']
    });
    await settle();
    expect(
        platform.controller.messages
            .singleWhere((m) => m['type'] == 'bootstrap')['custom'],
        context['custom']);
    platform.controller.receive({'type': 'bootstrapped'});
    await settle();
    platform.controller.receive({'type': 'purchase', 'productRef': 'outside'});
    await settle();
    expect(bridge.purchases, 1);
  });
  for (final deferred in [false, true]) {
    test(
        'deferred=$deferred preserves requested IDs and presentation lifecycle',
        () async {
      final platform = FakeWebViewPlatform();
      WebViewPlatform.instance = platform;
      final bridge = ControlledBridge();
      final controller = WebPaywallController(
          document:
              config.parse(config.payload()).documentForPlacement('settings')!,
          storefrontGroup: 'settings',
          environment: config.environment,
          bridge: bridge,
          allowsDismiss: true,
          dismiss: () {},
          openLegal: (_) {},
          resourceCache: WebPaywallResourceCache(
              directory: () async => throw StateError('remote')));
      addTearDown(controller.dispose);
      controller.preload();
      await settle();
      platform.controller.receive({
        'type': 'ready',
        'bridgeVersion': 2,
        'capabilities': [
          'productRequest',
          'renderReady',
          if (deferred) 'deferredProducts'
        ]
      });
      await settle();
      final session = platform.controller.messages.single['sessionID'];
      platform.controller.receive({
        'type': 'productsRequest',
        'bridgeVersion': 2,
        'sessionID': session,
        'runtimeEnvironment': 'test',
        'productRefs': ['compare', 'annual']
      });
      await settle();
      expect(controller.requestedProductRefs, ['compare', 'annual']);
      if (deferred) {
        expect(
            platform.controller.messages
                .lastWhere((m) => m['type'] == 'bootstrap')['type'],
            'bootstrap');
        expect(
            platform.controller.messages
                .lastWhere((m) => m['type'] == 'bootstrap')['products'],
            isEmpty);
        platform.controller
            .receive({'type': 'bootstrapped', 'sessionID': session});
        platform.controller
            .receive({'type': 'renderReady', 'sessionID': session});
        await settle();
        expect(controller.ready.value, isTrue);
        expect(
            platform.controller.messages
                .any((m) => m['type'] == 'presentationState'),
            isTrue);
        expect(platform.controller.messages.last['visible'], isFalse);
        controller.attachPresentation();
        await settle();
        expect(platform.controller.messages.last['visible'], isTrue);
        platform.controller
            .receive({'type': 'purchase', 'productRef': 'annual'});
        await settle();
        expect(platform.controller.messages.last['result'], 'failed');
      } else {
        expect(platform.controller.messages, hasLength(1));
      }
      bridge.productsResult.complete([
        PaywallStoreProduct(
            productRef: 'annual',
            storeProductId: 'annual',
            title: 'ignored',
            displayPrice: r'$10',
            disclosure: 'per year',
            subscriptionPricing: PaywallSubscriptionPricing(phases: [
              PaywallPricingPhase.fromGooglePlay(
                  priceAmountMicros: 10000000,
                  priceCurrencyCode: 'USD',
                  formattedPrice: r'$10',
                  billingPeriod: 'P1Y',
                  billingCycleCount: 0,
                  recurrenceMode: 1),
            ]))
      ]);
      await settle();
      final productMessage = platform.controller.messages.lastWhere(
          (m) => m['type'] == (deferred ? 'productsUpdated' : 'bootstrap'));
      expect(productMessage['products'], hasLength(1));
      final quote = (productMessage['products'] as List).single as Map;
      expect(quote['subscriptionPricing']['phases'][0]['priceAmount'],
          '10.000000');
      expect(quote.containsKey('title'), isFalse);
      if (!deferred) {
        platform.controller
            .receive({'type': 'bootstrapped', 'sessionID': session});
        platform.controller
            .receive({'type': 'renderReady', 'sessionID': session});
        await settle();
        controller.attachPresentation();
      }
      controller.pausePresentation();
      await settle();
      expect(platform.controller.messages.last['visible'], isFalse);
      controller.attachPresentation();
      await settle();
      expect(platform.controller.messages.last['visible'], isTrue);
      expect(controller.requestedProductRefs, ['compare', 'annual']);
      expect(await controller.validateRetainedProducts(), isTrue);
      // 原生名称不注入 H5，名称变化不能销毁已渲染页面或改变购买门禁。
      final original = (await bridge.productsResult.future).single;
      bridge.refreshedProducts = [
        PaywallStoreProduct(
          productRef: original.productRef,
          storeProductId: original.storeProductId,
          title: 'Updated native title',
          displayPrice: original.displayPrice,
          disclosure: original.disclosure,
          subscriptionPricing: original.subscriptionPricing,
        )
      ];
      expect(await controller.validateRetainedProducts(), isTrue);
      expect(controller.ready.value, isTrue);
      // 旧展示字段不变，仅结构化周期变化也必须阻止旧报价复用。
      bridge.refreshedProducts = [
        PaywallStoreProduct(
          productRef: 'annual',
          storeProductId: 'annual',
          title: 'ignored',
          displayPrice: r'$10',
          disclosure: 'per year',
          subscriptionPricing: PaywallSubscriptionPricing(phases: [
            PaywallPricingPhase.fromGooglePlay(
                priceAmountMicros: 10000000,
                priceCurrencyCode: 'USD',
                formattedPrice: r'$10',
                billingPeriod: 'P1M',
                billingCycleCount: 0,
                recurrenceMode: 1),
          ]),
        )
      ];
      expect(await controller.validateRetainedProducts(), isFalse);
    });
  }
  test(
      'display-only bridge allows empty products and rejects store actions explicitly',
      () async {
    final platform = FakeWebViewPlatform();
    WebViewPlatform.instance = platform;
    final bridge = ControlledBridge()
      ..requiresStoreProducts = false
      ..allowsStoreActions = false;
    final controller = WebPaywallController(
        document:
            config.parse(config.payload()).documentForPlacement('settings')!,
        storefrontGroup: 'settings',
        environment: config.environment,
        bridge: bridge,
        allowsDismiss: true,
        dismiss: () {},
        openLegal: (_) {},
        resourceCache: WebPaywallResourceCache(
            directory: () async => throw StateError('remote')));
    addTearDown(controller.dispose);
    controller.start();
    await settle();
    platform.controller.receive({'type': 'ready', 'bridgeVersion': 2});
    bridge.productsResult.complete([]);
    await settle();
    expect(
        platform.controller.messages
            .singleWhere((m) => m['type'] == 'bootstrap')['products'],
        isEmpty);
    platform.controller.receive({'type': 'bootstrapped'});
    await settle();
    expect(controller.ready.value, isTrue);
    expect(controller.requestedProductRefs, isEmpty);
    platform.controller.receive({'type': 'restore'});
    await settle();
    expect(platform.controller.messages.last,
        {'type': 'restoreResult', 'result': 'failed'});
    expect(controller.failed.value, isFalse);
  });
}
