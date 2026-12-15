import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import '../../app/providers.dart';
import '../../core/config/app_config.dart';
import '../../core/errors/app_exception.dart';
import '../../core/network/api_client.dart';
import '../usage/usage_controller.dart';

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
    _purchaseSub = _iap.purchaseStream.listen(_onPurchaseUpdates);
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

  Future<void> purchasePro() async {
    if (state.products.isEmpty) {
      state = state.copyWith(
        errorMessage: 'Pro plan product is not yet configured in Google Play Console.',
      );
      return;
    }

    final product = state.products.first;
    final param = PurchaseParam(productDetails: product);
    await _iap.buyNonConsumable(purchaseParam: param);
  }

  Future<void> restorePurchases() async {
    state = state.copyWith(isLoading: true);
    await _iap.restorePurchases();
    state = state.copyWith(isLoading: false);
  }

  Future<void> _onPurchaseUpdates(List<PurchaseDetails> purchases) async {
    for (final purchase in purchases) {
      if (purchase.status == PurchaseStatus.purchased ||
          purchase.status == PurchaseStatus.restored) {
        await _verifyWithBackend(purchase);
      } else if (purchase.status == PurchaseStatus.error) {
        state = state.copyWith(
          isLoading: false,
          errorMessage: purchase.error?.message ?? 'Purchase failed.',
        );
      }

      if (purchase.pendingCompletePurchase) {
        await _iap.completePurchase(purchase);
      }
    }
  }

  Future<void> _verifyWithBackend(PurchaseDetails purchase) async {
    try {
      final token = purchase.verificationData.serverVerificationData;
      await _api.post('/api/subscriptions/verify', data: {
        'productId': purchase.productID,
        'purchaseToken': token,
        if (purchase.purchaseID != null) 'orderId': purchase.purchaseID,
      });
      _ref.invalidate(usageSummaryProvider);
      state = state.copyWith(
        isLoading: false,
        statusMessage: 'Subscription verified and activated.',
      );
    } on AppException catch (e) {
      state = state.copyWith(isLoading: false, errorMessage: e.message);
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
