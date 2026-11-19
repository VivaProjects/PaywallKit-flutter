import '../models/paywall_failure.dart';
import '../models/paywall_placement.dart';
import '../../web_paywall/models/web_paywall_configuration.dart';
import 'paywall_client.dart';
import 'paywall_local_package_store.dart';
import '../../web_paywall/services/web_paywall_resource_preparation.dart';

/// 一次展示只向前推进：当前版本、同页旧版、本地更新包、内置包。
class PaywallFallbackContext {
  PaywallFallbackContext(
      {required this.client,
      required this.placement,
      this.replacement,
      this.timeout = const Duration(seconds: 12)})
      : deadline = DateTime.now().add(timeout) {
    store = client.localPackages;
    local = store?.placement == placement;
  }
  final PaywallClient client;
  final String placement;
  final Duration timeout;
  final PaywallPlacement? replacement;
  DateTime deadline;
  PaywallLocalPackageStore? store;
  PaywallPlacement? current;
  PaywallPlacement? selected;
  PaywallFailure? reason;
  bool presentation = true;
  bool local = false, bundledOnly = false, triedPrevious = false;
  bool get usesHistory => client.previousVersionPlacements.contains(placement);
  Duration get remaining => deadline.difference(DateTime.now());

  /// 第一次解析点位，专属本地入口完全绕过配置网络请求。
  Future<PaywallPlacement> resolve(
      {WebPaywallResourcePreparation? preparation}) async {
    await store?.initialize();
    _checkDisabled();
    final staged = replacement;
    if (staged != null) {
      if (!client.acceptsReplacement(staged, placement))
        throw PaywallFailure.configuration;
      local = false;
      return current = selected = staged;
    }
    if (local) {
      await client.restoreQuery(placement: placement, preparation: preparation);
      final launch = client.queryRestore == null
          ? null
          : client.cachedPlacement(placement);
      if (launch != null) {
        // 固定启动版本出错后仍允许退回内置包。
        current = selected = launch;
        local = false;
        return launch;
      }
      return _local(preparation);
    }
    final value =
        await client.resolvePrepared(placement, presentation, preparation);
    store = client.localPackages;
    await store?.initialize();
    _checkDisabled();
    if (value == null) throw PaywallFailure.missingPlacement;
    current = selected = value;
    return value;
  }

  /// 回退不处理取消和资格错误，商店不可用只在显式历史范围内回退。
  Future<PaywallPlacement?> advance(PaywallFailure failure,
      {WebPaywallResourcePreparation? preparation}) async {
    _checkDisabled();
    if (!(failure.permitsFallback ||
            usesHistory && failure == PaywallFailure.productsUnavailable) ||
        store == null) return null;
    reason ??= failure;
    if (!local) {
      if (store!.placement != placement &&
          !store!.fallbackPlacements.contains(placement)) return null;
      if (usesHistory && !triedPrevious && current != null) {
        triedPrevious = true;
        try {
          final previous = await client.previousPlacement(current!,
              preparation: preparation);
          if (previous != null) {
            retryDeadline();
            return selected = _withReason(previous);
          }
        } on PaywallFailure catch (error) {
          if (error == PaywallFailure.disabled) rethrow;
        } catch (_) {/* 损坏历史不阻断最后的内置兜底。 */}
      }
      local = true;
    } else {
      if (bundledOnly || selected?.source != 'update') return null;
      bundledOnly = true;
    }
    retryDeadline();
    return _local(preparation);
  }

  /// 本地包整体替换页面商品绑定，同时保留真实入口用于 H5 与日志。
  Future<PaywallPlacement> _local(
      WebPaywallResourcePreparation? preparation) async {
    _checkDisabled();
    await client.restoreQuery(
        placement: store!.placement, preparation: preparation);
    final launch = client.queryLaunchFallback?.call(store!.placement);
    // 同一个启动包已经失败时直接退内置，禁止在回退链中重复选择。
    if (!bundledOnly &&
        launch != null &&
        selected?.document != launch.document) {
      return selected = PaywallPlacement(
          name: placement,
          document: launch.document,
          environment: launch.environment.forPlacement(placement),
          presentation: launch.presentation,
          clientIdentity: client.identity,
          source: 'update',
          fallbackReason: reason?.name);
    }
    final value = await store!.selection(
        bundledOnly: client.queryRestore == null ? bundledOnly : true,
        preparation: preparation);
    final environment = await client.currentEnvironment();
    if (environment.runtimeEnvironment.name != store!.archive.environment)
      throw PaywallFailure.configuration;
    return selected = PaywallPlacement(
        name: placement,
        document: value.document,
        environment: environment.forPlacement(placement),
        presentation: WebPaywallPresentation.fullScreen,
        clientIdentity: client.identity,
        source: value.source,
        fallbackReason: reason?.name);
  }

  /// 历史保留原配置的权限，不借用当前版本的商品规则。
  PaywallPlacement _withReason(PaywallPlacement value) => PaywallPlacement(
      name: placement,
      document: value.document,
      environment: value.environment,
      presentation: value.presentation,
      sessionPolicy: value.sessionPolicy,
      clientIdentity: client.identity,
      source: value.source,
      fallbackReason: reason?.name);

  /// 每个候选各有总准备期限，手动重试继续当前分支。
  void retryDeadline() {
    deadline = DateTime.now().add(timeout);
  }

  /// 显式关闭始终优先，网络失败不能绕过已生效开关。
  void _checkDisabled() {
    if (client.isPlacementDisabled(placement)) throw PaywallFailure.disabled;
  }
}
