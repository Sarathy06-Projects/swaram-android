import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import '../../app/providers.dart';
import '../../core/config/app_config.dart';
import '../../core/errors/app_exception.dart';
import '../../core/network/api_client.dart';
import '../usage/usage_controller.dart';

bool hasSubscriptionAccess(Map<String, dynamic> result, DateTime now) {
  final entitled = result['isEntitled'];
  if (entitled is bool) return entitled;
  final subscription = result['subscription'];
  if (subscription is! Map) return false;
  final expires = DateTime.tryParse(subscription['expiresAt']?.toString() ?? '');
  return expires != null &&
      expires.isAfter(now) &&
      const {'active', 'canceled', 'in_grace_period'}.contains(subscription['status']);
}

class BillingState {
  const BillingState({
    this.isAvailable = false,
    this.isLoading = false,
    this.products = const [],
    this.statusMessage,
    this.errorMessage,
  });

  final bool isAvailable;
  final bool isLoading;
  final List<ProductDetails> products;
  final String? statusMessage;
  final String? errorMessage;

  BillingState copyWith({
    bool? isAvailable,
    bool? isLoading,
    List<ProductDetails>? products,
    String? statusMessage,
    String? errorMessage,
  }) {
    return BillingState(
      isAvailable: isAvailable ?? this.isAvailable,
      isLoading: isLoading ?? this.isLoading,
      products: products ?? this.products,
      statusMessage: statusMessage,
      errorMessage: errorMessage,
    );
  }
}

class BillingController extends StateNotifier<BillingState> {
  BillingController(this._ref, {InAppPurchase? iap})
      : _iap = iap ?? InAppPurchase.instance,
        _api = _ref.read(apiClientProvider),
        super(const BillingState()) {
    _purchaseSub = _iap.purchaseStream.listen(
      _onPurchaseUpdates,
      onError: (Object _) => _showError('Google Play could not load purchase updates.'),
    );
    initialize();
  }

  final Ref _ref;
  final InAppPurchase _iap;
  final ApiClient _api;
  StreamSubscription<List<PurchaseDetails>>? _purchaseSub;

  Future<void> initialize() async {
    state = state.copyWith(isLoading: true);
    try {
      final available = await _iap.isAvailable();
      if (!available) {
        state = state.copyWith(
          isAvailable: false,
          isLoading: false,
          errorMessage: 'Google Play Billing is unavailable on this device.',
        );
        return;
      }

      final response = await _iap.queryProductDetails({AppConfig.proMonthlyProductId});
      state = state.copyWith(
        isAvailable: true,
        isLoading: false,
        products: response.productDetails,
      );
    } catch (_) {
      state = state.copyWith(
        isLoading: false,
        errorMessage: 'Unable to query Google Play products.',
      );
    }
  }

  void _showError(String message) {
    if (mounted) state = state.copyWith(isLoading: false, errorMessage: message);
  }

  Future<void> purchasePro() async {
    if (state.products.isEmpty) {
      state = state.copyWith(
        errorMessage: 'Pro plan product is not yet configured in Google Play Console.',
      );
      return;
    }

    final product = state.products.first;
    final param = PurchaseParam(productDetails: product);
    try {
      if (!await _iap.buyNonConsumable(purchaseParam: param)) {
        _showError('Google Play could not start the purchase.');
      }
    } catch (_) {
      _showError('Could not open Google Play. Try again.');
    }
  }

  Future<void> restorePurchases() async {
    state = state.copyWith(isLoading: true);
    try {
      await _iap.restorePurchases();
      if (mounted && state.isLoading) state = state.copyWith(isLoading: false);
    } catch (_) {
      _showError('Could not restore purchases. Try again.');
    }
  }

  Future<void> _onPurchaseUpdates(List<PurchaseDetails> purchases) async {
    for (final purchase in purchases) {
      if (!mounted) return;
      switch (purchase.status) {
        case PurchaseStatus.purchased:
        case PurchaseStatus.restored:
          await _verifyWithBackend(purchase);
        case PurchaseStatus.error:
          _showError(purchase.error?.message ?? 'Purchase failed.');
        case PurchaseStatus.pending:
          state = state.copyWith(isLoading: false, statusMessage: 'Payment pending.');
        case PurchaseStatus.canceled:
          state = state.copyWith(isLoading: false, statusMessage: 'Purchase canceled.');
      }
    }
  }

  Future<void> _verifyWithBackend(PurchaseDetails purchase) async {
    try {
      final result = await _api.post('/api/subscriptions/verify', data: {
        'productId': purchase.productID,
        'purchaseToken': purchase.verificationData.serverVerificationData,
        if (purchase.purchaseID != null) 'orderId': purchase.purchaseID,
      });
      if (!mounted) return;
      _ref.invalidate(usageSummaryProvider);
      // Older servers return the subscription status and expiration only.
      if (!hasSubscriptionAccess(result, DateTime.now())) {
        _showError('Google Play has not confirmed an active subscription.');
        return;
      }
      if (purchase.pendingCompletePurchase) {
        await _iap.completePurchase(purchase);
      }
      if (!mounted) return;
      state = state.copyWith(
        isLoading: false,
        statusMessage: 'Subscription verified and activated.',
      );
    } on AppException catch (e) {
      _showError(e.message);
    } catch (_) {
      _showError('Could not confirm your subscription. Try Restore purchases.');
    }
  }

  @override
  void dispose() {
    _purchaseSub?.cancel();
    super.dispose();
  }
}

final billingControllerProvider =
    StateNotifierProvider<BillingController, BillingState>((ref) {
  return BillingController(ref);
});
