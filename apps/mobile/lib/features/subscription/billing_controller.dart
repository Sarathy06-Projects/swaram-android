import 'dart:async';
import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:in_app_purchase_android/in_app_purchase_android.dart';
import 'package:in_app_purchase_android/billing_client_wrappers.dart'
    show RecurrenceMode;
import '../authentication/auth_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import '../../app/providers.dart';
import '../../core/errors/app_exception.dart';
import '../../core/network/api_client.dart';
import '../usage/usage_controller.dart';

bool hasSubscriptionAccess(Map<String, dynamic> result, DateTime now) {
  final entitled = result['isEntitled'];
  if (entitled is bool) return entitled;
  final subscription = result['subscription'];
  if (subscription is! Map) return false;
  final expires =
      DateTime.tryParse(subscription['expiresAt']?.toString() ?? '');
  return expires != null &&
      expires.isAfter(now) &&
      const {'active', 'canceled', 'in_grace_period'}
          .contains(subscription['status']);
}

// Only display a single, recurring base price. Introductory offers require
// separate disclosure of each phase and must not be shown as renewal prices.
bool matchesPlan(ProductDetails product, StorePlan plan) {
  if (product is! GooglePlayProductDetails || product.id != plan.id) {
    return false;
  }
  final index = product.subscriptionIndex;
  final offers = product.productDetails.subscriptionOfferDetails;
  if (index == null || offers == null || index < 0 || index >= offers.length) {
    return false;
  }
  final offer = offers[index];
  if (offer.offerId != null ||
      offer.pricingPhases.length != 1 ||
      offer.offerIdToken.isEmpty) {
    return false;
  }
  final phase = offer.pricingPhases.single;
  return phase.recurrenceMode == RecurrenceMode.infiniteRecurring &&
      phase.priceAmountMicros > 0 &&
      phase.billingPeriod == (plan.period == 'yearly' ? 'P1Y' : 'P1M');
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

  ProductDetails? productFor(StorePlan? plan) {
    if (plan == null) return null;
    final matches = products.where((p) => matchesPlan(p, plan));
    return matches.length == 1 ? matches.single : null;
  }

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
      onError: (Object _) =>
          _showError('Google Play could not load purchase updates.'),
    );
    initialize();
  }

  final Ref _ref;
  final InAppPurchase _iap;
  final ApiClient _api;
  StreamSubscription<List<PurchaseDetails>>? _purchaseSub;

  final _verifying = <String>{};
  bool _restoring = false;

  Future<void> initialize() async {
    state = state.copyWith(isLoading: true);
    try {
      final available = await _iap.isAvailable();
      if (!mounted) return;
      if (!available) {
        state = state.copyWith(
          isAvailable: false,
          isLoading: false,
          errorMessage: 'Google Play Billing is unavailable on this device.',
        );
        return;
      }

      final usage = await _ref.read(usageSummaryProvider.future);
      if (!mounted) return;
      final ids = usage.plans.values
          .where((p) => p.name != 'Free')
          .map((p) => p.id)
          .toSet();
      if (ids.isEmpty) {
        _showError(
            'Plans are temporarily unavailable. Please try again later.');
        return;
      }
      final response = await _iap.queryProductDetails(ids);
      if (!mounted) return;
      state = state.copyWith(
        isAvailable: true,
        isLoading: false,
        products: response.productDetails,
        errorMessage: response.error != null || response.productDetails.isEmpty
            ? 'Unable to load prices from Google Play.'
            : null,
      );
      if (_ref.read(authControllerProvider).session != null &&
          response.productDetails.isNotEmpty) {
        await restorePurchases();
      }
    } catch (_) {
      if (!mounted) return;
      state = state.copyWith(
        isLoading: false,
        errorMessage: 'Unable to query Google Play products.',
      );
    }
  }

  void _showError(String message) {
    if (mounted) {
      state = state.copyWith(isLoading: false, errorMessage: message);
    }
  }

  Future<void> purchase(String planName) async {
    if (state.isLoading || _verifying.isNotEmpty || !state.isAvailable) return;
    final usage = _ref.read(usageSummaryProvider).valueOrNull;
    final userId = _ref.read(authControllerProvider).session?.userId;
    if (usage == null || usage.isPaid || userId == null) return;
    final product = state.productFor(usage.plans[planName]);
    if (product is! GooglePlayProductDetails) return;
    state = state.copyWith(isLoading: true);
    final param = GooglePlayPurchaseParam(
      productDetails: product,
      offerToken: product.offerToken,
      applicationUserName: sha256.convert(utf8.encode(userId)).toString(),
    );
    try {
      if (!await _iap.buyNonConsumable(purchaseParam: param)) {
        _showError('Google Play could not start the purchase.');
      }
    } catch (_) {
      _showError('Could not open Google Play. Try again.');
    }
  }

  Future<void> restorePurchases() async {
    if (_restoring || !state.isAvailable || state.isLoading) return;
    _restoring = true;
    state = state.copyWith(isLoading: true);
    try {
      await _iap.restorePurchases();
      if (mounted && state.isLoading && _verifying.isEmpty) {
        state = state.copyWith(isLoading: false);
      }
    } catch (_) {
      _showError('Could not restore purchases. Try again.');
    } finally {
      _restoring = false;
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
          state = state.copyWith(
              isLoading: false, statusMessage: 'Payment pending.');
        case PurchaseStatus.canceled:
          state = state.copyWith(
              isLoading: false, statusMessage: 'Purchase canceled.');
      }
    }
  }

  Future<void> _verifyWithBackend(PurchaseDetails purchase) async {
    final token = purchase.verificationData.serverVerificationData;
    if (token.isEmpty || purchase.verificationData.source != 'google_play') {
      _showError('Google Play could not verify this purchase.');
      return;
    }
    if (!_verifying.add(token)) return;
    state = state.copyWith(isLoading: true);
    try {
      final result = await _api.post('/api/subscriptions/verify', data: {
        'productId': purchase.productID,
        'purchaseToken': purchase.verificationData.serverVerificationData,
      });
      if (!mounted) return;
      _ref.invalidate(usageSummaryProvider);
      _ref.invalidate(transcriptHistoryProvider);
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
    } finally {
      _verifying.remove(token);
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
  ref.watch(authControllerProvider.select((auth) => auth.session?.userId));
  return BillingController(ref);
});
