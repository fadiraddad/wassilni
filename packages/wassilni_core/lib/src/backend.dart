import 'package:flutter/foundation.dart';

import 'models.dart';

/// A friendly error shown to the user as-is (Arabic message).
class AppException implements Exception {
  final String message;
  AppException(this.message);
  @override
  String toString() => message;
}

/// The single data layer used by every screen.
///
/// Two implementations:
///  * [DemoBackend]     – runs fully in memory with demo data (no accounts needed).
///  * [SupabaseBackend] – the real thing, talks to Supabase (database + auth).
///
/// The backend is a [ChangeNotifier]: whenever data changes (locally or from
/// the server in real time) it notifies, and screens reload what they show.
abstract class Backend extends ChangeNotifier {
  bool get isDemo;

  // ---------------- auth ----------------
  AppUser? get currentUser;
  Future<void> sendOtp(String phone);
  Future<void> verifyOtp(String phone, String code, {String? fullName});
  Future<void> signOut();
  Future<void> updateMyName(String name);
  /// Name, email (empty clears it) and the offers notifications switch.
  Future<void> updateMyProfile({String? name, String? email, bool? notifyOffers});
  /// Sends a code to the new number; [confirmPhoneChange] finishes the change.
  Future<void> startPhoneChange(String phone);
  Future<void> confirmPhoneChange(String phone, String code);
  /// Customer only: removes personal details and frees the number, then signs out.
  Future<void> deleteMyAccount();

  /// Uploads a photo into the signed-in person's own folder and returns its address.
  Future<String> uploadMyPhoto(Uint8List bytes, {String contentType = 'image/jpeg'});

  /// Sets (or with null removes) the signed-in person's profile photo.
  Future<void> setMyAvatar(String? url);

  /// Store owner or admin: the store's logo shown to customers (null removes it).
  Future<void> storeSetLogo(String storeId, String? url);
  Future<void> storeSetCover(String storeId, String? url);

  /// Saves this phone's push address for the signed-in user (no-op in demo mode).
  Future<void> saveDeviceToken(String token, {String platform = 'android'}) async {}

  // ---------------- shared reads ----------------
  Future<List<Area>> areas({bool includeInactive = false});
  Future<List<DeliveryFee>> deliveryFees();
  Future<List<StoreCategory>> categories();
  Future<PlatformSettings> settings();
  Future<double?> quoteFee(String fromAreaId, String toAreaId, {String vehicle = 'motorcycle'});

  // ---------------- customer ----------------
  Future<List<Store>> stores({String? categorySlug});
  Future<Store> store(String id);
  Future<List<ProductSection>> sections(String storeId);
  Future<List<Product>> products(String storeId);
  /// The store's add-ons (قشطة، كاشو…). Customers see only available ones on products.
  Future<List<StoreAddon>> storeAddons(String storeId);
  Future<List<Offer>> activeOffers();
  Future<List<Address>> myAddresses();
  Future<Address> addAddress(
      {required String areaId, required String label, required String details, double? lat, double? lng});
  Future<void> deleteAddress(String id);
  Future<Order> placeOrder({
    required String storeId,
    required List<CartLine> lines,
    required String fulfillment,
    String? addressId,
    required String customerName,
    required String customerPhone,
    required String paymentMethod,
    String? notes,
    DateTime? scheduledFor,
    String? couponCode,
  });
  /// What a coupon gives on this cart (products after offers, delivery fee after the store's offer).
  Future<CouponQuote> checkCoupon({required String code, required String storeId, required double products, required double fee});

  /// Saves the app language on the account, so notifications come in it (ar / he / en).
  Future<void> setMyLanguage(String lang);

  /// The times a customer may schedule an order for (every half hour, next 7 days, inside the store's hours).
  Future<List<DateTime>> scheduledSlots(String storeId, String fulfillment);
  /// Stores' free / half-price delivery offers (empty while the service is off).
  Future<List<StoreDeliveryOffer>> deliveryOffers();
  Future<Order> createParcel({
    required Place pickup,
    required Place dropoff,
    required String recipientName,
    required String recipientPhone,
    required String description,
    required String size,
    required bool fragile,
    required String customerName,
    required String customerPhone,
    required String feePayer,
    required String paymentMethod,
    String? notes,
  });
  Future<List<Order>> myOrders();
  Future<Order> order(String id);
  Future<Map<String, dynamic>> tracking(String orderId);
  Future<void> cancelMyOrder(String orderId, {String? reason});
  Future<void> confirmParcelPrice(String orderId);
  Future<void> respondToChange(String requestId, bool approve);
  Future<void> rateOrder(String orderId, int courierStars, {int? storeStars, String? comment});
  Future<void> remindWhenOpen(String storeId);
  Future<List<AppNotification>> notifications();
  Future<void> markNotificationsRead();
  Future<void> submitComplaint({required String subject, required String body, String category, String? orderId});
  Future<List<Complaint>> myComplaints();

  // ---------------- admin ----------------
  Future<DashboardStats> dashboardStats();
  Future<List<Order>> allOrders({String? statusGroup, String? search});
  Future<List<AdminAlert>> alerts({bool openOnly = true});
  Future<void> resolveAlert(String alertId, String note);
  Future<void> adminCancelOrder(String orderId, String reason);
  Future<void> adminSetParcelPrice(String orderId, double fee, String vehicle, String reason);
  Future<void> adminProposeChange(String orderId, String description, double? newTotal);
  Future<void> adminRecordPhoneAnswer(String requestId, bool approve);
  Future<void> adminRedispatch(String orderId);
  Future<void> adminAssignCourier(String orderId, String courierId);

  Future<List<Store>> adminStores();
  Future<Store> saveStore(Store store, {String? ownerName, String? ownerPhone});
  // browse sections («أقسام التصفح»)
  Future<StoreCategory> saveCategory(StoreCategory category);
  Future<void> deleteCategory(String categoryId);
  Future<void> reorderCategories(List<String> idsInOrder);
  Future<List<Product>> adminProducts({String? storeId, String? approvalStatus});
  Future<Product> saveProduct(Product product);

  /// Removes a product for good (past orders keep its name and price).
  Future<void> deleteProduct(String productId);
  /// Sizes (empty = one price) and the add-ons offered with this product.
  Future<void> saveProductOptions(String productId, List<ProductSize> sizes, List<String> addonIds);

  /// Uploads a product photo (already resized by the picker) and returns its public address.
  Future<String> uploadProductImage(String storeId, Uint8List bytes, {String contentType = 'image/jpeg'});

  /// Home banners. Customers get the live ones; the admin gets all.
  Future<List<HomeBanner>> homeBanners();
  Future<HomeBanner> saveBanner(HomeBanner banner); // empty id = new
  Future<void> deleteBanner(String id);

  /// Banner or section photo (folder: banners | sections). Returns its public address.
  Future<String> uploadHomeImage(String folder, Uint8List bytes, {String contentType = 'image/jpeg'});
  Future<StoreAddon> saveAddon(StoreAddon addon);
  Future<void> deleteAddon(String addonId);

  /// The store's own size list, in order.
  Future<List<StoreSize>> storeSizes(String storeId);

  /// Replaces the store's size list (names in the given order). Renamed sizes keep
  /// their id so products follow; removed sizes disappear from products.
  Future<void> saveStoreSizes(String storeId, List<StoreSize> sizes);
  Future<void> reviewProduct(String productId, bool approve, {String? reason});
  Future<void> addSection(String storeId, String name);
  Future<void> renameSection(String sectionId, String name);

  /// Only an empty section can be deleted (move or delete its products first).
  Future<void> deleteSection(String sectionId);

  Future<List<Offer>> adminOffers();
  Future<void> reviewOffer(String offerId, bool approve);
  Future<List<Coupon>> adminCoupons();
  Future<void> saveCoupon(Coupon coupon); // empty id = new
  Future<void> deleteCoupon(String id);

  // «ادعُ صاحبك»
  Future<ReferralProgram> referralProgram();
  Future<void> saveReferralProgram(ReferralProgram p); // admin (offers)
  Future<({int invited, int rewarded})> referralStats(); // admin
  Future<MyReferral> myReferral(); // customer
  Future<String> redeemReferral(String code); // customer; returns the gift code
  /// null removes the store's delivery offer.
  Future<void> saveDeliveryOffer(String storeId, StoreDeliveryOffer? offer);

  Future<List<Courier>> couriers();
  Future<void> inviteCourier({
    required String name,
    required String phone,
    required String vehicleType,
    required String vehicleOwner,
    String? plate,
    String? licenseNumber,
    DateTime? licenseExpiry,
  });
  Future<void> updateCourier(Courier courier);

  Future<void> saveArea(Area area);
  Future<void> saveFee(DeliveryFee fee);
  Future<void> saveSettings(PlatformSettings settings);

  Future<List<Complaint>> allComplaints();
  Future<void> updateComplaint(String complaintId, {String? status, String? reply, bool internal = false});

  Future<FinanceReport> financeReport(DateTime from, DateTime to);
  Future<void> recordSettlement(
      {required String partyType, required String partyId, required DateTime from, required DateTime to,
      required double amount, required String method, String? notes});

  /// Captains' cash for one day (float, collected, paid to stores, to hand over).
  Future<List<CourierCash>> courierCash(DateTime day);
  /// Records today's float («عهدة») for a captain (replaces an earlier one today).
  Future<void> giveCourierFloat(String courierId, double amount, {String? notes});
  /// Records the cash a captain handed over for [day]; above the float it settles his balance.
  Future<void> receiveCourierCash(String courierId, DateTime day, double amount, {String method = 'cash', String? notes});

  // ---------------- admin: phase 2 ----------------
  Future<List<StaffMember>> staff();
  Future<void> setStaff({required String phone, required String name, required List<String> permissions});
  Future<void> removeStaff(String userId);
  /// Returns 'deleted' or 'archived' (store had orders).
  Future<String> deleteStore(String storeId);
  Future<PartyStatement> partyStatement(String partyType, String partyId, DateTime from, DateTime to);
  Future<int> creditDailyWages(DateTime day);

  // ---------------- store app ----------------
  Future<List<MyStore>> myStores();
  /// Active orders (new, preparing, ready...) or the history.
  Future<List<Order>> storeOrders(String storeId, {bool history = false});
  Future<Order> storeOrder(String orderId);
  Future<void> storeAccept(String orderId, int prepMinutes);
  Future<void> storeReject(String orderId, String reason);

  /// The store doesn't have some items (or some add-ons of an item): the customer approves
  /// the order without them (new total worked out by the server) or it is cancelled.
  Future<void> storeMarkUnavailable(String orderId, List<String> itemIds,
      {List<({String itemId, String name})> addons = const []});
  Future<void> storeUpdatePrep(String orderId, int minutesFromNow);
  Future<void> storeMarkReady(String orderId);
  Future<void> storeMarkCollected(String orderId);
  Future<void> storeSetOpen(String storeId, bool open);

  /// open | busy (for [minutes]) | closed (until the next opening when hours are set).
  /// Returns when it changes again by itself, if it will.
  Future<DateTime?> storeSetStatus(String storeId, String status, {int? minutes});

  /// The store's weekly hours (days left out are days off).
  Future<List<StoreHours>> storeHours(String storeId);
  /// Upcoming days off (store owner or admin). The store stays closed all day.
  Future<List<DateTime>> storeHolidays(String storeId);
  Future<void> saveStoreHolidays(String storeId, List<DateTime> days);
  /// Delivered orders between two dates, inclusive (store owner or admin).
  Future<SalesReport> storeSalesReport(String storeId, DateTime from, DateTime to);

  /// Saves the week's hours; [enabled] = open and close by itself on them.
  Future<void> saveStoreHours(String storeId, bool enabled, List<StoreHours> hours);
  Future<List<Product>> storeMenu(String storeId);
  Future<void> storeSetProductAvailable(String productId, bool available);
  Future<void> storeSetSizeAvailable(String sizeId, bool available);
  Future<void> storeSetAddonAvailable(String addonId, bool available);
  Future<void> storeRequestCourier({
    required String storeId,
    required Place dropoff,
    required String recipientName,
    required String recipientPhone,
    required String description,
    required String feePayer,
    String? notes,
  });
  Future<StoreAccount> storeAccount(String storeId);

  // ---------------- captain app ----------------
  Future<CourierMe> courierMe();
  Future<void> courierSetOnline(bool online);
  Future<void> courierUpdateLocation(double lat, double lng);
  /// Current offers + assigned tasks (active, or finished with [history]).
  /// [day] limits the history to one day (local time).
  Future<List<CourierTask>> courierTasks({bool history = false, DateTime? day});
  Future<CourierToday> courierToday();
  Future<void> courierAccept(String offerId);
  Future<void> courierDecline(String offerId);
  Future<void> courierPickup(String orderId);
  Future<void> courierDeliver(String orderId);
  Future<void> courierReportIssue(String orderId, String message);
  Future<CourierWallet> courierWallet();
  /// The captain's own cash sheet for today.
  Future<CourierCash> courierMyCash();

  // ---- licence and ID photos ----
  /// The captain's latest sending, or null if he never sent any.
  Future<CourierDocuments?> myCourierDocuments();

  /// Uploads one photo ([kind]: license_front | license_back | id_card); returns its path.
  Future<String> uploadCourierDocument(String kind, Uint8List bytes, {String contentType = 'image/jpeg'});
  Future<void> submitCourierDocuments(
      {required String licenseFront,
      String? licenseBack,
      required String idCard,
      String? licenseNumber,
      required DateTime licenseExpiry,
      String? nationalId});

  /// Admin team: sendings to review (or all of them, newest first).
  Future<List<CourierDocuments>> courierDocumentRequests({bool pendingOnly = true});

  /// A link to show a document photo (private: valid for an hour).
  Future<String> courierDocumentUrl(String path);
  Future<void> reviewCourierDocuments(String id, {required bool approve, String? reason});

  /// Admin team: wipes a suspended (or not approved) captain's photos and licence/ID numbers.
  /// Returns how many sendings were removed.
  Future<int> deleteCourierDocuments(String courierId);
}
