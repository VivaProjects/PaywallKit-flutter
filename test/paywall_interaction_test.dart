import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_paywall/native_paywall.dart';
import 'package:webview_flutter_platform_interface/webview_flutter_platform_interface.dart';
import 'paywall_client_test.dart' as config;
import 'support/fake_webview.dart';
import 'web_paywall_session_test.dart' show FakeBridge, settle;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
      'feedback follows visible session, busy state, cache ownership and disposal',
      () async {
    final platform = FakeWebViewPlatform();
    WebViewPlatform.instance = platform;
    final bridge = FakeBridge();
    final first = <PaywallInteraction>[], second = <PaywallInteraction>[];
    WebPaywallController make(void Function(PaywallInteraction) callback) =>
        WebPaywallController(
            document: config
                .parse(config.payload())
                .documentForPlacement('settings')!,
            storefrontGroup: 'settings',
            environment: config.environment,
            bridge: bridge,
            allowsDismiss: true,
            dismiss: () {},
            openLegal: (_) {},
            onInteraction: callback,
            resourceCache: WebPaywallResourceCache(
                directory: () async => throw StateError('remote only')));
    final controller = make(first.add);
    addTearDown(controller.dispose);
    controller.preload();
    await settle();
    final web = platform.controller;
    web.receive({'type': 'ready', 'bridgeVersion': 2});
    await settle();
    final session =
        web.messages.firstWhere((m) => m['type'] == 'bootstrap')['sessionID'];
    final message = <String, dynamic>{
      'type': 'interaction',
      'bridgeVersion': 2,
      'sessionID': session,
      'targetID': 'purchase',
      'action': 'purchase',
      'productRef': 'annual'
    };
    web.receive(message);
    expect(first, isEmpty);
    web.receive({'type': 'bootstrapped', 'sessionID': session});
    await settle();
    web.receive(message);
    expect(first, isEmpty, reason: 'preloaded ready page is hidden');
    controller.attachPresentation();
    web.receive(message);
    await settle();
    expect(first.length, 1);
    expect(first.single.action, PaywallInteractionAction.purchase);
    for (final override in <Map<String, dynamic>>[
      {'sessionID': 'stale'},
      {'sessionID': null},
      {'bridgeVersion': 1},
      {'targetID': ''},
      {'targetID': 42},
      {'action': 'unknown'},
      {'productRef': 'unbound'},
      {'productRef': null},
      {'presentationID': 999},
      {'action': 'select', 'productRef': null}
    ]) {
      web.receive({...message, ...override});
    }
    await settle();
    expect(first.length, 1);
    // 当前展示暂停后不通知；接管缓存只通知新回调。
    controller.detachPresentation();
    expect(controller.onInteraction, isNull);
    web.receive(message);
    final fresh = make(second.add);
    controller.rebind(fresh);
    fresh.dispose();
    controller.attachPresentation();
    web.receive(message);
    await settle();
    expect(first.length, 1);
    expect(second.length, 1);
    bridge.pending = Completer<PaywallPurchaseResult>();
    web.receive({'type': 'purchase', 'productRef': 'annual'});
    await settle();
    web.receive(message);
    expect(second.length, 1, reason: 'transaction in progress');
    bridge.pending!.complete(PaywallPurchaseResult.cancelled);
    await settle();
    // 回调异常不会影响后续关闭或交易。
    controller.onInteraction = (_) => throw StateError('host');
    web.receive(message);
    await settle();
    controller.onInteraction = second.add;
    controller.close();
    web.receive(message);
    expect(second.length, 1);
    controller.dispose();
    expect(controller.onInteraction, isNull);
    web.receive(message);
    expect(second.length, 1);
  });

  test(
      'all known actions parse without requiring feedback support from old pages',
      () {
    for (final action in PaywallInteractionAction.values) {
      final parsed = PaywallInteraction.fromMessage({
        'bridgeVersion': 2,
        'targetID': 'control',
        'action': action.name,
        if (action == PaywallInteractionAction.select) 'productRef': 'annual'
      }, [
        'annual'
      ]);
      expect(parsed?.action, action);
    }
  });
}
