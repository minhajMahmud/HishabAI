import 'package:material_ui/material_ui.dart';

import '../../features/shop_profile/domain/entities/shop_member.dart';

/// Bangla (default) and English UI strings, kept side by side per entry.
// shortcut: hand-written instead of gen-l10n, whose output imports flutter_localizations and
// clashes with material_ui (ADR-006); switch once gen-l10n supports material_ui.
class AppStrings {
  const AppStrings._(this.isBn);
  final bool isBn;

  static const bn = AppStrings._(true);
  static const en = AppStrings._(false);
  static const supportedLocales = [Locale('bn'), Locale('en')];

  static AppStrings of(BuildContext context) =>
      Localizations.localeOf(context).languageCode == 'en' ? en : bn;

  String _t(String bn, String en) => isBn ? bn : en;

  /// Message for an SRS error ID; returns the ID itself if unmapped.
  String error(String id) {
    final e = _errors[id];
    return e == null ? id : _t(e.$1, e.$2);
  }

  String? errorOrNull(String? id) => id == null ? null : error(id);

  // App
  String get appTitle => _t('হিসাব এআই', 'HishabAI');
  String get appTagline =>
      _t('আপনার দোকানের ডিজিটাল হিসাব', 'Digital bookkeeping for your shop');
  String get cancel => _t('বাতিল', 'Cancel');
  String get saved => _t('সংরক্ষণ হয়েছে', 'Saved');
  String get comingSoon =>
      _t('এই অংশটি শীঘ্রই আসছে।', 'This section is coming soon.');

  // Authentication
  String get login => _t('লগইন', 'Log in');
  String get mobileOrEmail =>
      _t('মোবাইল নম্বর বা ইমেইল', 'Mobile number or email');
  String get password => _t('পাসওয়ার্ড', 'Password');
  String get showPassword => _t('পাসওয়ার্ড দেখুন', 'Show password');
  String get hidePassword => _t('পাসওয়ার্ড লুকান', 'Hide password');
  String get forgotPassword => _t('পাসওয়ার্ড ভুলে গেছেন?', 'Forgot password?');
  String get createAccount => _t('নতুন অ্যাকাউন্ট খুলুন', 'Create account');
  String get haveAccount => _t(
    'আগে থেকেই অ্যাকাউন্ট আছে? লগইন করুন',
    'Already have an account? Log in',
  );
  String get register => _t('নিবন্ধন করুন', 'Register');
  String get fullName => _t('পূর্ণ নাম', 'Full name');
  String get mobile => _t('মোবাইল নম্বর', 'Mobile number');
  String get emailOptional => _t('ইমেইল (ঐচ্ছিক)', 'Email (optional)');
  String get confirmPassword =>
      _t('পাসওয়ার্ড নিশ্চিত করুন', 'Confirm password');
  String get passwordHint => _t(
    '৮–১২৮ অক্ষর: বড় ও ছোট হাতের অক্ষর, সংখ্যা ও বিশেষ চিহ্ন থাকতে হবে',
    '8–128 characters with upper and lower case letters, a number and a special character',
  );
  String get recoverPassword => _t('পাসওয়ার্ড পুনরুদ্ধার', 'Recover password');
  String get recoverIntro => _t(
    'আপনার মোবাইল নম্বর বা ইমেইল দিন। আমরা একটি যাচাই কোড পাঠাব।',
    'Enter your mobile number or email. We will send you a verification code.',
  );
  String get sendCode => _t('কোড পাঠান', 'Send code');
  String get newPassword => _t('নতুন পাসওয়ার্ড', 'New password');
  String get verificationCode => _t('যাচাই কোড', 'Verification code');
  String codeSentTo(String id) =>
      _t('$id-এ কোড পাঠানো হয়েছে', 'Code sent to $id');
  String get resetPassword => _t('পাসওয়ার্ড পরিবর্তন করুন', 'Reset password');
  String get passwordResetDone => _t(
    'পাসওয়ার্ড পরিবর্তন হয়েছে। নতুন পাসওয়ার্ড দিয়ে লগইন করুন।',
    'Password changed. Log in with your new password.',
  );
  String get codeRequired =>
      _t('যাচাই কোড লিখুন।', 'Please enter the verification code.');

  // Shop profile
  String get shopSetupTitle => _t('দোকানের তথ্য দিন', 'Set up your shop');
  String get shopProfile => _t('দোকানের প্রোফাইল', 'Shop profile');
  String get sectionBasic => _t('মৌলিক তথ্য', 'Basic information');
  String get sectionContact => _t('যোগাযোগ', 'Contact');
  String get sectionHours => _t('ব্যবসার সময়', 'Business hours');
  String get shopName => _t('দোকানের নাম', 'Shop name');
  String get ownerName => _t('মালিকের নাম', 'Owner name');
  String get shopAddress => _t('দোকানের ঠিকানা', 'Shop address');
  String get businessType => _t('ব্যবসার ধরন', 'Business type');
  String get openingTime => _t('খোলার সময়', 'Opening time');
  String get closingTime => _t('বন্ধের সময়', 'Closing time');
  String get descriptionOptional =>
      _t('দোকানের বিবরণ (ঐচ্ছিক)', 'Shop description (optional)');
  String get saveAndContinue =>
      _t('সংরক্ষণ করে এগিয়ে যান', 'Save and continue');
  String get saveChanges => _t('পরিবর্তন সংরক্ষণ করুন', 'Save changes');

  // Shop onboarding wizard (Part 03)
  String get stepShopDetails => _t('দোকানের তথ্য', 'Shop details');
  String get stepBusinessSetup => _t('ব্যবসার সেটিং', 'Business settings');
  String get stepReview => _t('যাচাই', 'Review');
  String get next => _t('পরবর্তী', 'Next');
  String get back => _t('পেছনে', 'Back');
  String get edit => _t('সম্পাদনা', 'Edit');
  String get districtOptional => _t('জেলা (ঐচ্ছিক)', 'District (optional)');
  String get areaOptional =>
      _t('উপজেলা বা এলাকা (ঐচ্ছিক)', 'Upazila or area (optional)');
  String get currencyBdt =>
      _t('মুদ্রা: বাংলাদেশি টাকা (৳)', 'Currency: Bangladeshi Taka (৳)');
  String get yourAccount => _t('আপনার অ্যাকাউন্ট', 'Your account');
  String get reviewHelp => _t(
    'তথ্যগুলো দেখে নিন। পরে দোকানের প্রোফাইল থেকে বদলানো যাবে।',
    'Check the details. You can change them later in Shop profile.',
  );
  String get createShop => _t('দোকান তৈরি করুন', 'Create shop');
  String get leaveSetupTitle => _t('সেটআপ শেষ হয়নি', 'Setup is not finished');
  String get leaveSetupMessage => _t(
    'দোকান এখনো তৈরি হয়নি। লগআউট করলে দেওয়া তথ্য মুছে যাবে।',
    'Your shop is not created yet. If you log out, the details you entered are lost.',
  );
  String welcomeTitle(String shop) =>
      _t('স্বাগতম! $shop তৈরি হয়েছে', 'Welcome! $shop is ready');
  String get welcomeHelp => _t(
    'আপনি এই দোকানের মালিক। শুরু করতে নিচের ধাপগুলো সম্পন্ন করুন।',
    'You are the owner of this shop. Start with these steps.',
  );
  String get gettingStarted => _t('শুরু করার ধাপ', 'Getting started');
  String get recordFirstSale =>
      _t('প্রথম বিক্রি লিখুন', 'Record your first sale');
  String get goToDashboard => _t('ড্যাশবোর্ডে যান', 'Go to dashboard');
  String get acceptTerms => _t(
    'আমি ব্যবহারের শর্ত ও গোপনীয়তা নীতিতে সম্মত',
    'I agree to the Terms of Use and Privacy Policy',
  );
  String get termsRequired => _t(
    'নিবন্ধনের জন্য শর্তে সম্মতি দিন।',
    'Please accept the terms to register.',
  );
  String businessTypeLabel(String key) => switch (key) {
    'grocery' => _t('মুদি দোকান', 'Grocery'),
    'pharmacy' => _t('ফার্মেসি', 'Pharmacy'),
    'clothing' => _t('কাপড়ের দোকান', 'Clothing'),
    'electronics' => _t('ইলেকট্রনিক্স', 'Electronics'),
    'hardware' => _t('হার্ডওয়্যার', 'Hardware'),
    'stationery' => _t('স্টেশনারি', 'Stationery'),
    'restaurant' => _t('রেস্তোরাঁ', 'Restaurant'),
    _ => _t('অন্যান্য', 'Other'),
  };

  // Shell & dashboard
  String get home => _t('হোম', 'Home');
  String get transactions => _t('লেনদেন', 'Transactions');
  String get voice => _t('ভয়েস', 'Voice');
  String get khata => _t('খাতা', 'Khata');
  String get more => _t('আরও', 'More');
  String get notifications => _t('নোটিফিকেশন', 'Notifications');
  String get sale => _t('বিক্রি', 'Sale');
  String get purchase => _t('কেনা', 'Purchase');
  String get expense => _t('খরচ', 'Expense');
  String get customerDue => _t('বাকি', 'Customer due');
  String get inventory => _t('মজুদ', 'Inventory');
  String get suppliers => _t('সরবরাহকারী', 'Suppliers');
  String get paymentHistory => _t('পেমেন্ট ইতিহাস', 'Payment history');
  String get syncStatus => _t('সিঙ্ক অবস্থা', 'Sync status');
  String get addCustomer => _t('গ্রাহক যোগ করুন', 'Add customer');
  String get editCustomer => _t('গ্রাহক সম্পাদনা', 'Edit customer');
  String get customerName => _t('গ্রাহকের নাম', 'Customer name');
  String get address => _t('ঠিকানা', 'Address');
  String get phoneOptional => _t('মোবাইল (ঐচ্ছিক)', 'Phone (optional)');
  String get openingDue => _t('প্রারম্ভিক বাকি', 'Opening due');
  String get currentDue => _t('বর্তমান বাকি', 'Current due');
  String get totalDue => _t('মোট বাকি', 'Total due');
  String get customerDetails => _t('গ্রাহকের তথ্য', 'Customer details');
  String get ledger => _t('খাতা', 'Ledger');
  String get noCustomers => _t('কোনো গ্রাহক নেই', 'No customers yet');
  String get addSupplier => _t('সরবরাহকারী যোগ করুন', 'Add supplier');
  String get editSupplier => _t('সরবরাহকারী সম্পাদনা', 'Edit supplier');
  String get supplierName => _t('সরবরাহকারীর নাম', 'Supplier name');
  String get contactPerson => _t('যোগাযোগের ব্যক্তি', 'Contact person');
  String get outstanding => _t('বকেয়া', 'Outstanding');
  String get noSuppliers => _t('কোনো সরবরাহকারী নেই', 'No suppliers yet');
  String get addProduct => _t('পণ্য যোগ করুন', 'Add product');
  String get products => _t('পণ্য', 'Products');
  String get noProducts => _t('কোনো পণ্য নেই', 'No products yet');
  String get lowStock => _t('কম মজুদ', 'Low stock');
  String get deadStock => _t('অচল পণ্য', 'Dead stock');
  String get productDetails => _t('পণ্যের তথ্য', 'Product details');
  String get allProducts => _t('সব পণ্য', 'All products');
  String get priceHistory => _t('মূল্যের ইতিহাস', 'Price history');
  String get damaged => _t('নষ্ট', 'Damaged');
  String get expired => _t('মেয়াদোত্তীর্ণ', 'Expired');
  String get lost => _t('হারানো', 'Lost');
  String get countCorrection => _t('গণনা সংশোধন', 'Count correction');
  String get other => _t('অন্যান্য', 'Other');
  String get productName => _t('পণ্যের নাম', 'Product name');
  String get category => _t('ক্যাটাগরি', 'Category');
  String get unit => _t('একক', 'Unit');
  String get purchasePrice => _t('ক্রয় মূল্য', 'Purchase price');
  String get sellingPrice => _t('বিক্রয় মূল্য', 'Selling price');
  String get minimumStock => _t('সর্বনিম্ন মজুদ', 'Minimum stock');
  String get currentStock => _t('বর্তমান মজুদ', 'Current stock');
  String get openingStock => _t('প্রারম্ভিক মজুদ', 'Opening stock');
  String get adjustStock => _t('মজুদ সমন্বয়', 'Adjust stock');
  String get adjustmentReason => _t('সমন্বয়ের কারণ', 'Adjustment reason');
  String get addTransaction => _t('লেনদেন যোগ করুন', 'Add transaction');
  String get transactionType => _t('লেনদেনের ধরন', 'Transaction type');
  String get customer => _t('গ্রাহক', 'Customer');
  String get supplier => _t('সরবরাহকারী', 'Supplier');
  String get walkInSale => _t('সাধারণ বিক্রি', 'Walk-in sale');
  String get quantity => _t('পরিমাণ', 'Quantity');
  String get amount => _t('পরিমাণ', 'Amount');
  String get total => _t('মোট', 'Total');
  String get paid => _t('পরিশোধিত', 'Paid');
  String get due => _t('বাকি', 'Due');
  String get noteOptional => _t('নোট (ঐচ্ছিক)', 'Note (optional)');
  String get expenseCategory => _t('খরচের খাত', 'Expense category');
  String get confirmTransaction =>
      _t('লেনদেন নিশ্চিত করুন', 'Confirm transaction');
  String get saveTransaction => _t('লেনদেন সংরক্ষণ করুন', 'Save transaction');
  String get noTransactions => _t('কোনো লেনদেন নেই', 'No transactions yet');
  String get allTransactions => _t('সব লেনদেন', 'All transaction types');
  String get dateRange => _t('তারিখের সীমা', 'Date range');
  String get clearFilters => _t('ফিল্টার মুছুন', 'Clear filters');
  String get receivePayment => _t('পেমেন্ট গ্রহণ', 'Receive payment');
  String get paySupplier => _t('সরবরাহকারীকে পেমেন্ট', 'Pay supplier');
  String get paymentMethod => _t('পেমেন্ট পদ্ধতি', 'Payment method');
  String get cash => _t('নগদ', 'Cash');
  String get bank => _t('ব্যাংক', 'Bank');
  String get mobileBanking => _t('মোবাইল ব্যাংকিং', 'Mobile banking');
  String paymentMethodLabel(String method) => switch (method) {
    'CASH' => cash,
    'BANK' => bank,
    'MOBILE_BANKING' => mobileBanking,
    'OTHER' => other,
    _ => _t('অজানা', 'Unknown'),
  };
  String get referenceOptional =>
      _t('রেফারেন্স (ঐচ্ছিক)', 'Reference (optional)');
  String get recordPayment => _t('পেমেন্ট রেকর্ড করুন', 'Record payment');
  String get noPayments => _t('কোনো পেমেন্ট নেই', 'No payments yet');
  String get adjustDue => _t('বাকি সমন্বয়', 'Adjust due');
  // Khata wording: credit sale and payment received, as on a paper khata.
  String get gaveOnCredit => _t('বাকিতে দিলাম', 'Gave on credit');
  String get gotPayment => _t('টাকা পেলাম', 'Got payment');
  String get gaveColumn => _t('দিলাম', 'Gave');
  String get gotColumn => _t('পেলাম', 'Got');
  String get moreActions => _t('আরও কাজ', 'More actions');
  String get sortBy => _t('সাজান', 'Sort');
  String get sortByDue => _t('বেশি বাকি আগে', 'Highest due first');
  String get sortByName => _t('নাম অনুযায়ী', 'By name');
  String get dailySalesChart => _t('দৈনিক বিক্রি', 'Daily sales');
  String chartSummary(String total, String best, String day) => _t(
    'দৈনিক বিক্রি, মোট $total; সর্বোচ্চ $best, $day',
    'Daily sales, total $total; highest $best on $day',
  );
  String get typeTransaction => _t('কী লেনদেন হলো লিখুন', 'Type what happened');
  String get typeTransactionHint => _t(
    'যেমন: রহিমকে ২ কেজি চাল ১৫০ টাকা দরে দিলাম',
    'e.g. Sold 2 kg rice to Rahim at 150 taka',
  );
  String get typeTransactionRequired =>
      _t('লেনদেনের কথা লিখুন।', 'Please type the transaction.');
  String get startRecording => _t('বলা শুরু করুন', 'Start speaking');
  String get transcribing =>
      _t('কথা লেখায় রূপান্তর হচ্ছে…', 'Turning speech into text…');
  String get micPermissionDenied => _t(
    'মাইক্রোফোনের অনুমতি নেই। সেটিংসে অনুমতি দিন অথবা লিখে দিন।',
    'Microphone access is off. Allow it in Settings, or type the transaction.',
  );
  String get makeDraft => _t('খসড়া তৈরি করুন', 'Make draft');
  String get aiDraftNotice => _t(
    'এআই শুধু খসড়া বানায়। আপনি নিশ্চিত না করা পর্যন্ত কিছু সংরক্ষণ হয় না।',
    'AI only makes a draft. Nothing is saved until you confirm.',
  );
  String get withDueOnly => _t('শুধু বাকি আছে', 'With due only');
  String get increase => _t('বাড়ান', 'Increase');
  String get decrease => _t('কমান', 'Decrease');
  String get reenterPassword =>
      _t('পাসওয়ার্ড দিয়ে নিশ্চিত করুন', 'Confirm with password');
  String get pendingSync => _t('সিঙ্কের অপেক্ষায়', 'Pending sync');
  String get noPendingSync =>
      _t('সব তথ্য সিঙ্ক হয়েছে', 'Everything is synced');
  String get localOnlyNotice => _t(
    'তথ্য এই ডিভাইসে সংরক্ষিত। সার্ভার সিঙ্ক P06-এ যুক্ত হবে।',
    'Records are saved on this device. Server synchronization will be added in P06.',
  );
  String get inactive => _t('নিষ্ক্রিয়', 'Inactive');
  String get active => _t('সক্রিয়', 'Active');
  String get confirmCancelTransaction =>
      _t('লেনদেন বাতিল করবেন?', 'Cancel this transaction?');
  String get correctTransaction =>
      _t('সংশোধনের জন্য নতুন লেনদেন', 'Create correction transaction');
  String get cancelReason => _t('বাতিলের কারণ', 'Reason for cancellation');
  String get search => _t('খুঁজুন', 'Search');
  String get save => _t('সংরক্ষণ', 'Save');
  String get continueLabel => _t('এগিয়ে যান', 'Continue');
  String get retry => _t('আবার চেষ্টা করুন', 'Retry');
  String get viewReports => _t('রিপোর্ট দেখুন', 'View reports');
  String get yourBusiness => _t('আপনার ব্যবসা', 'Your business');
  String get receivableLabel => _t('মোট পাবো', 'Receivable');
  String get payableLabel => _t('মোট দেবো', 'Payable');
  String get syncedShort => _t('সিঙ্ক সম্পন্ন', 'Synced');
  String pendingShort(int n) => _t('$n টি অপেক্ষায়', '$n pending');
  String get switchLanguage => _t('ভাষা বদলান', 'Switch language');
  String get quickTryPrompts => _t('উদাহরণ থেকে বাছুন', 'Try an example');
  String get today => _t('আজকের হিসাব', 'Today');
  String get todaySales => _t('আজকের বিক্রি', "Today's sales");
  String get todayExpenses => _t('আজকের খরচ', "Today's expenses");
  String get todayPurchases => _t('আজকের কেনা', "Today's purchases");
  String get addSale => _t('বিক্রি যোগ', 'Add sale');
  String get addPurchase => _t('কেনা যোগ', 'Add purchase');
  String get addExpense => _t('খরচ যোগ', 'Add expense');
  String offlineBanner(int pending) => _t(
    'সার্ভারে সংযোগ নেই। $pending টি এন্ট্রি এই ফোনে জমা আছে, সংযোগ ফিরলে পাঠানো হবে।',
    'No connection to the server. $pending entries are kept on this phone and will be sent when it is back.',
  );
  String get syncProblemBanner => _t(
    'কিছু এন্ট্রি সার্ভারে পাঠানো যায়নি। সিঙ্ক অবস্থা দেখুন।',
    'Some entries could not be sent to the server. Check sync status.',
  );
  String get cashReceived => _t('নগদ গ্রহণ', 'Cash received');
  String get creditSales => _t('বাকিতে বিক্রি', 'Credit sales');
  String get customerDues =>
      _t('গ্রাহকের মোট বাকি', 'Outstanding customer dues');
  String get cashBalance => _t('নগদ ব্যালেন্স', 'Current cash balance');
  String get supplierPayments =>
      _t('আসন্ন সরবরাহকারী পেমেন্ট', 'Upcoming supplier payments');
  String get noDataYet => _t(
    'এখনো কোনো লেনদেন নেই। হিসাব শুরু করলে এখানে দেখা যাবে।',
    'No transactions yet. Figures appear here once you start recording.',
  );
  String get latestInsight => _t('সর্বশেষ অন্তর্দৃষ্টি', 'Latest insight');
  String get insights => _t('ব্যবসার অন্তর্দৃষ্টি', 'Business insights');
  String get scanInvoice => _t('চালান স্ক্যান', 'Scan invoice');
  String get cashFlowForecast =>
      _t('নগদ প্রবাহের পূর্বাভাস', 'Cash-flow estimate');
  String get startDemoRecording =>
      _t('নমুনা রেকর্ডিং শুরু করুন', 'Start demo recording');
  String get voiceReady =>
      _t('ভয়েস লেনদেনের জন্য প্রস্তুত', 'Ready for a voice transaction');
  String get stopRecording => _t('রেকর্ডিং থামান', 'Stop recording');
  String get recordingInProgress =>
      _t('রেকর্ডিং চলছে…', 'Recording in progress…');
  String get processing => _t('প্রক্রিয়াকরণ হচ্ছে…', 'Processing…');
  String get transcript => _t('কথার লেখা', 'Transcript');
  String get voiceReview => _t('লেনদেন যাচাই করুন', 'Review transaction');
  String get sayAgain => _t('আবার বলুন', 'Say again');
  String get enterManually => _t('হাতে লিখুন', 'Enter manually');
  String get confidence => _t('নিশ্চয়তার মাত্রা', 'Confidence');
  String get clarifyMissing =>
      _t('এই তথ্যটি পূরণ করুন:', 'Please clarify this field:');
  String get lowConfidenceReview => _t(
    'তথ্যটি নিজে যাচাই করেছি',
    'I have reviewed this low-confidence information',
  );
  String get unknownCustomer => _t(
    'গ্রাহক মেলেনি। তালিকা থেকে গ্রাহক বাছুন।',
    'Customer not matched. Choose a customer from the list.',
  );
  String get unknownProduct => _t(
    'পণ্য মেলেনি। তালিকা থেকে পণ্য বাছুন।',
    'Product not matched. Choose a product from the list.',
  );
  String get demoAiNotice => _t(
    'ডেমো মাত্র: কোনো মাইক্রোফোন, এআই বা দোকানের তথ্য ব্যবহার করা হচ্ছে না।',
    'Demonstration only: no microphone, AI, or shop data is being used.',
  );
  String get demoExtractionNotice => _t(
    'ডেমো তথ্য—এই চালান থেকে কোনো তথ্য পড়া হয়নি। নিশ্চিত করার আগে সব তথ্য যাচাই করুন।',
    'Demonstration data—not read from this invoice. Verify every field before confirming.',
  );
  String get takePhoto => _t('ছবি তুলুন', 'Take photo');
  String get chooseFromGallery =>
      _t('গ্যালারি থেকে নিন', 'Choose from gallery');
  String get selectedInvoice => _t('চালানের ছবি', 'Invoice image');
  String get readInvoice => _t('চালান পড়ুন', 'Read invoice');
  String get forecastEstimateNotice => _t(
    'গত ৩০ দিনের লেনদেনের গড় থেকে অনুমান। এটি নিশ্চিত নয়।',
    'Estimated from your last 30 days of recorded cash flow. This is not a guarantee.',
  );
  String get sectionBusiness => _t('ব্যবসা পরিচালনা', 'Run your business');
  String get sectionAnalysis => _t('হিসাব ও বিশ্লেষণ', 'Accounts & analysis');
  String get sectionAccount => _t('তথ্য ও অ্যাকাউন্ট', 'Data & account');
  String get clear => _t('মুছুন', 'Clear');
  // Customer portal (approved target; panel_architecture.md §2.6).
  String get accountType => _t('অ্যাকাউন্টের ধরন', 'Account type');
  String get iRunAShop => _t('আমি দোকান চালাই', 'I run a shop');
  // Shop workers (srs_amendment_roles.md AR-WORK / AR-PERM).
  String get workers => _t('কর্মী', 'Workers');
  String get addWorker => _t('কর্মী যোগ করুন', 'Add worker');
  String get workerName => _t('কর্মীর নাম', "Worker's name");
  String get workerMobile =>
      _t('কর্মীর মোবাইল নম্বর', "Worker's mobile number");
  String get workerHelp => _t(
    'নতুন কর্মীর নাম ও নম্বর দিন, তিনি কী কী করতে পারবেন তা বেছে নিন। একটি এককালীন কোড পাবেন—কোডটি কর্মীকে দিন, তিনি নিজের পাসওয়ার্ড দিয়ে যোগ দেবেন। বাকি সমন্বয়, দোকানের সেটিংস ও কর্মী ব্যবস্থাপনা শুধু মালিকের।',
    "Enter the new worker's name and number and choose what they may do. You get a one-time code: give it to the worker, who joins with a password of their own. Due adjustments, shop settings and worker management stay with the owner.",
  );
  String get noWorkers => _t('এখনো কোনো কর্মী নেই', 'No workers yet');
  String get workerAdded => _t('কর্মী যোগ হয়েছে', 'Worker added');
  String get workerUpdated => _t('পরিবর্তন সংরক্ষিত', 'Changes saved');
  String get inviteCodeTitle => _t('আমন্ত্রণ কোড', 'Invitation code');
  String inviteCodeMessage(String mobile) => _t(
    'কোডটি $mobile নম্বরের কর্মীকে দিন। ৭২ ঘণ্টার মধ্যে "আমন্ত্রণ কোড আছে?" থেকে যোগ দিতে হবে। কোডটি আর দেখানো হবে না।',
    'Give this code to the worker at $mobile. They join within 72 hours from "Have an invitation code?". It will not be shown again.',
  );
  String get done => _t('ঠিক আছে', 'Done');
  String get permissionsLabel => _t('অনুমতি', 'Permissions');
  String permissionLabel(String permission) => switch (permission) {
    'sales' => _t('বিক্রি', 'Sales'),
    'purchases' => _t('ক্রয় ও খরচ', 'Purchases & expenses'),
    'customers' => _t('ক্রেতা', 'Customers'),
    'suppliers' => _t('সরবরাহকারী', 'Suppliers'),
    'inventory' => _t('মজুদ', 'Inventory'),
    'payments' => _t('টাকা গ্রহণ/প্রদান', 'Payments'),
    'voice' => _t('ভয়েস এন্ট্রি', 'Voice entry'),
    'invoices' => _t('চালান স্ক্যান', 'Invoice scan'),
    'reports' => _t('রিপোর্ট', 'Reports'),
    'notifications' => _t('নোটিফিকেশন', 'Notifications'),
    'corrections' => _t('লেনদেন সংশোধন/বাতিল', 'Correct or cancel entries'),
    'finance' => _t('লাভ-ক্ষতি ও ক্যাশ ফ্লো', 'Profit, loss & cash flow'),
    'insights' => _t('এআই পরামর্শ', 'AI insights'),
    _ => permission,
  };
  String permissionHelp(String permission) => switch (permission) {
    'sales' => _t('নতুন বিক্রি লিখতে পারবেন।', 'Record new sales.'),
    'purchases' => _t(
      'ক্রয় ও খরচ লিখতে পারবেন।',
      'Record purchases and expenses.',
    ),
    'customers' => _t(
      'ক্রেতা যোগ ও তথ্য বদলাতে পারবেন।',
      'Add customers and edit their details.',
    ),
    'suppliers' => _t(
      'সরবরাহকারী যোগ ও তথ্য বদলাতে পারবেন।',
      'Add suppliers and edit their details.',
    ),
    'inventory' => _t(
      'পণ্য যোগ, দাম বদল ও মজুদ সমন্বয় করতে পারবেন।',
      'Add and edit products and adjust stock.',
    ),
    'payments' => _t(
      'ক্রেতার কাছ থেকে টাকা নেওয়া ও সরবরাহকারীকে টাকা দেওয়া লিখতে পারবেন।',
      'Record money received from customers and paid to suppliers.',
    ),
    'voice' => _t(
      'কথা বলে লেনদেন লিখতে পারবেন; সংরক্ষণের আগে যাচাই করতে হবে।',
      'Record entries by voice; they check each one before saving.',
    ),
    'invoices' => _t(
      'চালানের ছবি স্ক্যান করতে পারবেন; সংরক্ষণের আগে যাচাই করতে হবে।',
      'Scan invoice photos; they check each one before saving.',
    ),
    'reports' => _t(
      'আজকের হিসাব ও বিক্রি/মজুদ রিপোর্ট দেখতে পারবেন।',
      "See today's figures and sales and stock reports.",
    ),
    'notifications' => _t(
      'কম মজুদ ও বাকির নোটিফিকেশন দেখতে পারবেন।',
      'See low-stock and due reminders.',
    ),
    'corrections' => _t(
      'লেখা লেনদেন বাতিল বা সংশোধন করতে পারবেন। আগের রেকর্ড মুছে যায় না।',
      'Cancel or correct a recorded entry. The original stays on record.',
    ),
    'finance' => _t(
      'পুরো দোকানের লাভ-ক্ষতি, ক্যাশ ফ্লো ও আর্থিক সারাংশ দেখতে পারবেন।',
      "See the whole shop's profit and loss, cash flow and money summary.",
    ),
    'insights' => _t(
      'এআই ব্যবসায়িক পরামর্শ দেখতে পারবেন।',
      'See AI business insights.',
    ),
    _ => '',
  };
  String permissionGroupLabel(PermissionGroup group) => switch (group) {
    PermissionGroup.transactions => _t('লেনদেন', 'Transactions'),
    PermissionGroup.customers => _t('ক্রেতা', 'Customers'),
    PermissionGroup.inventory => _t('মজুদ', 'Inventory'),
    PermissionGroup.suppliers => _t(
      'ক্রয় ও সরবরাহকারী',
      'Purchases & suppliers',
    ),
    PermissionGroup.finance => _t('টাকা ও হিসাব', 'Finance'),
    PermissionGroup.reports => _t('রিপোর্ট', 'Reports'),
    PermissionGroup.ai => _t('এআই', 'AI'),
  };
  String templateLabel(PermissionTemplate? template) => switch (template) {
    PermissionTemplate.cashier => _t('ক্যাশিয়ার', 'Cashier'),
    PermissionTemplate.salesAssistant => _t(
      'বিক্রয় সহকারী',
      'Sales assistant',
    ),
    PermissionTemplate.inventoryAssistant => _t(
      'মজুদ সহকারী',
      'Inventory assistant',
    ),
    PermissionTemplate.accountant => _t('হিসাবরক্ষক', 'Accountant'),
    null => _t('নিজের মতো', 'Custom'),
  };
  String get permissionReadNote => _t(
    'সক্রিয় সব কর্মী দোকানের ক্রেতা, পণ্য ও লেনদেনের তালিকা দেখতে পারেন, কারণ এন্ট্রি লিখতে এগুলো লাগে।',
    'Every active worker can see the shop\'s customer, product and entry lists, because recording entries needs them.',
  );
  String get startFrom => _t('শুরু করুন', 'Start from');
  String get selectAll => _t('সব বেছে নিন', 'Select all');
  String get resetToRecommended =>
      _t('প্রস্তাবিত অনুমতিতে ফেরান', 'Reset to recommended');
  String get sensitivePermissionsTitle =>
      _t('সংবেদনশীল অনুমতি', 'Sensitive permissions');
  String sensitivePermissionsMessage(String name, String permissions) => _t(
    '$name কে এগুলো দিচ্ছেন: $permissions। এতে তিনি টাকার হিসাব দেখতে বা বদলাতে পারবেন। নিশ্চিত?',
    'You are giving $name: $permissions. They will be able to see or change money records. Continue?',
  );
  String get grant => _t('অনুমতি দিন', 'Grant');
  String get designation => _t('পদবি', 'Designation');
  String get designationOptional =>
      _t('পদবি (ঐচ্ছিক)', 'Designation (optional)');
  String get employeeCodeOptional =>
      _t('কর্মী নম্বর (ঐচ্ছিক)', 'Employee ID (optional)');
  String get employeeCode => _t('কর্মী নম্বর', 'Employee ID');
  String get searchWorkers => _t(
    'নাম, নম্বর বা পদবি দিয়ে খুঁজুন',
    'Search name, number or designation',
  );
  String get allStatuses => _t('সব', 'All');
  String get allDesignations => _t('সব পদবি', 'All designations');
  String lastActive(String when) => _t('শেষ কাজ: $when', 'Last active: $when');
  String get neverActive => _t('এখনো কোনো কাজ নেই', 'No activity yet');
  String get workerProfile => _t('কর্মীর তথ্য', 'Worker profile');
  String get workerActivity => _t('কর্মীদের কাজ', 'Worker activity');
  String get activityHistory => _t('কাজের ইতিহাস', 'Activity history');
  String get noActivity => _t('এখনো কোনো কাজ নেই', 'No activity yet');
  String get accessLabel => _t('প্রবেশ', 'Access');
  String get saveProfile => _t('তথ্য সংরক্ষণ', 'Save details');
  String get savePermissions => _t('অনুমতি সংরক্ষণ', 'Save permissions');
  String get noMatchingWorkers =>
      _t('মিলে যায় এমন কর্মী নেই', 'No matching workers');
  String activityLabel(String action, String entityType) {
    final entity = switch (entityType) {
      'transaction' => _t('লেনদেন', 'transaction'),
      'customer' => _t('ক্রেতা', 'customer'),
      'supplier' => _t('সরবরাহকারী', 'supplier'),
      'product' => _t('পণ্য', 'product'),
      'payment' => _t('পেমেন্ট', 'payment'),
      'invoice' => _t('চালান', 'invoice'),
      'shop' => _t('দোকান', 'shop'),
      _ => entityType,
    };
    return switch (action) {
      'member.add' => _t('কর্মী যোগ/আমন্ত্রণ', 'Worker invited'),
      'member.accept' => _t(
        'আমন্ত্রণ গ্রহণ করে যোগ দিয়েছেন',
        'Accepted invitation and joined',
      ),
      'member.update' => _t(
        'কর্মীর অনুমতি/তথ্য বদল',
        'Worker access or details changed',
      ),
      'member.invite' => _t('নতুন আমন্ত্রণ কোড', 'New invitation code'),
      'member.remove' => _t('কর্মী সরানো হয়েছে', 'Worker removed'),
      'create' when entityType == 'payment' => _t(
        'পেমেন্ট লেখা',
        'Payment recorded',
      ),
      'create' => _t('$entity তৈরি', 'Created $entity'),
      'update' => _t('$entity বদল', 'Updated $entity'),
      'cancel' => _t('$entity বাতিল', 'Cancelled $entity'),
      'correct' => _t('$entity সংশোধন', 'Corrected $entity'),
      'adjust_stock' => _t('মজুদ সমন্বয়', 'Stock movement recorded'),
      'adjust_due' => _t('বাকি সমন্বয়', 'Due adjusted'),
      'confirm' => _t('চালান নিশ্চিত', 'Invoice confirmed'),
      'reject' => _t('চালান বাতিল', 'Invoice rejected'),
      _ => '$action · $entity',
    };
  }

  String get invitedStatus => _t('আমন্ত্রিত', 'Invited');
  String get accessOff => _t('প্রবেশ বন্ধ', 'Access off');
  String get turnOffAccess => _t('প্রবেশ বন্ধ করুন', 'Turn off access');
  String get turnOnAccess => _t('প্রবেশ চালু করুন', 'Turn on access');
  String get newInviteCode => _t('নতুন কোড', 'New code');
  String get editPermissions => _t('অনুমতি বদলান', 'Change permissions');
  String removeWorkerConfirm(String name) => _t(
    '$name কে সরাবেন? তিনি আর এই দোকানে প্রবেশ করতে পারবেন না।',
    'Remove $name? They will lose access to this shop.',
  );
  String get remove => _t('সরান', 'Remove');
  String waitingForOwner(String mobile) => _t(
    'এই অ্যাকাউন্ট ($mobile) এখন কোনো দোকানে যুক্ত নেই, বা মালিক প্রবেশ বন্ধ রেখেছেন। দোকানের মালিকের সাথে কথা বলে আবার চেষ্টা করুন।',
    'This account ($mobile) is not linked to a shop right now, or the owner turned its access off. Talk to the shop owner, then try again.',
  );
  String get haveInviteCode =>
      _t('আমন্ত্রণ কোড আছে?', 'Have an invitation code?');
  String get joinShop => _t('দোকানে যোগ দিন', 'Join a shop');
  String get joinShopHelp => _t(
    'দোকানের মালিক যে নম্বরে আমন্ত্রণ পাঠিয়েছেন সেটি, মালিকের দেওয়া কোড এবং আপনার নতুন পাসওয়ার্ড দিন।',
    'Enter the number the shop owner invited, the code they gave you, and a new password of your own.',
  );
  String get inviteCode => _t('আমন্ত্রণ কোড', 'Invitation code');
  // Admin Portal (AR-ADM).
  String get adminPortal => _t('অ্যাডমিন', 'Admin');
  String get overview => _t('সারসংক্ষেপ', 'Overview');
  String get users => _t('ব্যবহারকারী', 'Users');
  String get shops => _t('দোকান', 'Shops');
  String get auditLog => _t('অডিট লগ', 'Audit log');
  String get totalUsers => _t('মোট ব্যবহারকারী', 'Total users');
  String get activeUsers => _t('সক্রিয়', 'Active');
  String get suspendedUsers => _t('স্থগিত', 'Suspended');
  String get shopOwners => _t('দোকান মালিক', 'Shop owners');
  String get customersLabel => _t('ক্রেতা', 'Customers');
  String get totalShops => _t('মোট দোকান', 'Total shops');
  String get suspendedShops => _t('স্থগিত দোকান', 'Suspended shops');
  String get newMerchants30d =>
      _t('নতুন মার্চেন্ট (৩০ দিন)', 'New merchants (30 days)');
  String get shopRegistrations =>
      _t('দোকান নিবন্ধন (৬ মাস)', 'Shop registrations (6 months)');
  String get searchUsers => _t('নাম, মোবাইল বা ইমেইল', 'Name, mobile or email');
  String get searchShops => _t('দোকানের নাম বা মোবাইল', 'Shop name or mobile');
  String get allRoles => _t('সব ধরন', 'All types');
  String roleLabel(String role) => switch (role) {
    'owner' => _t('দোকান মালিক', 'Shop owner'),
    'worker' => _t('কর্মী', 'Worker'),
    'customer' => _t('ক্রেতা', 'Customer'),
    'admin' => _t('অ্যাডমিন', 'Admin'),
    _ => role,
  };
  String get suspend => _t('স্থগিত করুন', 'Suspend');
  String get reactivate => _t('আবার চালু করুন', 'Reactivate');
  String get reasonLabel => _t('কারণ', 'Reason');
  String get reasonRequired => _t('কারণ লিখুন', 'Please enter a reason');
  String get statusSuspended => _t('স্থগিত', 'Suspended');
  String get accountActivity => _t('অ্যাকাউন্ট কার্যকলাপ', 'Account activity');
  String get lastLogin => _t('শেষ লগইন', 'Last login');
  String get registeredOn => _t('নিবন্ধন', 'Registered');
  String get workerCount => _t('কর্মী সংখ্যা', 'Workers');
  String get noResults => _t('কিছু পাওয়া যায়নি', 'Nothing found');
  String get system => _t('সিস্টেম', 'System');
  String get previousPage => _t('আগের', 'Previous');
  String pageNumber(int n) => _t('পাতা $n', 'Page $n');
  String get userRegistrations =>
      _t('নতুন ব্যবহারকারী (৬ মাস)', 'New users (6 months)');
  String get shopActivity => _t('দোকানের কার্যকলাপ', 'Shop activity');
  String checkedAt(String when) => _t('যাচাই: $when', 'Checked $when');
  String lastSuccess(String when) => _t('শেষ সফল: $when', 'Last success $when');
  String serviceName(String name) => switch (name) {
    'database' => _t('ডাটাবেস', 'Database'),
    'ocr' => _t('ইনভয়েস স্ক্যান (OCR)', 'Invoice scan (OCR)'),
    'voice' => _t('ভয়েস থেকে লেখা', 'Speech to text'),
    'voice_parse' => _t('ভয়েস লেনদেন বিশ্লেষণ', 'Voice entry parsing'),
    'insights' => _t('ব্যবসার পরামর্শ', 'Business insights'),
    _ => name,
  };
  String healthStatus(String status) => switch (status) {
    'ok' => _t('চালু', 'Up'),
    'down' => _t('বন্ধ', 'Down'),
    'available' => _t('প্রস্তুত', 'Ready'),
    'unavailable' => _t('অনুপলব্ধ', 'Unavailable'),
    _ => status,
  };
  String get healthNote => _t(
    'এই অনুরোধের সময় সার্ভারে সরাসরি যাচাই। "প্রস্তুত" মানে প্রয়োজনীয় সফটওয়্যার আছে; ব্যর্থ এআই কাজ এখানে গোনা হয় না।',
    'Checked live on the server for this request. "Ready" means the required software is installed; failed AI jobs are not counted here.',
  );
  String get adminNoFinanceNote => _t(
    'অ্যাডমিন শুধু অ্যাকাউন্ট ও দোকানের প্রোফাইল দেখেন; দোকানের লেনদেন বা হিসাব দেখানো হয় না।',
    "Admins see accounts and shop profiles only; shops' transactions and finances are not shown.",
  );
  String get iAmACustomer => _t('আমি ক্রেতা', "I'm a customer");
  String get verifyPhoneTitle =>
      _t('মোবাইল নম্বর যাচাই', 'Verify your mobile number');
  String verifyPhoneWhy(String mobile) => _t(
    'দোকানগুলো আপনার হিসাব মোবাইল নম্বর ($mobile) দিয়ে খোঁজে। তাই আগে নম্বরটি যাচাই করুন।',
    'Shops find your records by your mobile number ($mobile), so please verify it first.',
  );
  String get resendCode => _t('আবার কোড পাঠান', 'Send the code again');
  String get codeSent => _t('কোড পাঠানো হয়েছে', 'Code sent');
  String get verify => _t('যাচাই করুন', 'Verify');
  String get purchases => _t('কেনাকাটা', 'Purchases');
  String get myLedger => _t('আমার খাতা', 'My ledger');
  String get profile => _t('প্রোফাইল', 'Profile');
  String greeting(String name) => _t('স্বাগতম, $name', 'Welcome, $name');
  String get yourDue => _t('আপনার বাকি', 'You owe');
  String get nothingDue => _t('কোনো বাকি নেই', 'Nothing due');
  String get lastPayment => _t('সর্বশেষ পরিশোধ', 'Last payment');
  String get notYet => _t('এখনো নেই', 'None yet');
  String get payOnline => _t('অনলাইনে পরিশোধ', 'Pay online');
  String get payOnlineSoon => _t(
    'শীঘ্রই আসছে। আপাতত দোকানে পরিশোধ করুন।',
    'Coming soon. For now, please pay at the shop.',
  );
  String get recentPurchases => _t('সাম্প্রতিক কেনাকাটা', 'Recent purchases');
  String get viewAll => _t('সব দেখুন', 'View all');
  String get noPurchasesYet =>
      _t('এই দোকানে এখনো কোনো কেনাকাটা নেই।', 'No purchases at this shop yet.');
  String noLinkedShops(String mobile) => _t(
    'আপনার নম্বরে ($mobile) কোনো দোকানের হিসাব পাওয়া যায়নি। দোকানদারকে এই নম্বর দিয়ে আপনার হিসাব খুলতে বলুন।',
    'No shop has records under your number ($mobile) yet. Ask the shopkeeper to save you with this number.',
  );
  String get chooseShop => _t('দোকান বেছে নিন', 'Choose a shop');
  String get purchaseDetails => _t('কেনাকাটার বিবরণ', 'Purchase details');
  String get cancelledPurchase => _t('বাতিল', 'Cancelled');
  String itemCount(int n) => _t('$n টি পণ্য', n == 1 ? '1 item' : '$n items');
  String get noLedgerEntries =>
      _t('এখনো কোনো হিসাব নেই।', 'No ledger entries yet.');
  String get noPaymentsYet => _t('এখনো কোনো পরিশোধ নেই।', 'No payments yet.');
  String get verifiedNumber => _t('যাচাইকৃত', 'Verified');
  String get linkedShops => _t('যুক্ত দোকান', 'Linked shops');
  String ledgerKindLabel(String kind) => switch (kind) {
    'opening' => _t('প্রারম্ভিক বাকি', 'Opening due'),
    'transaction' => _t('কেনাকাটা', 'Purchase'),
    'payment' => _t('পরিশোধ', 'Payment'),
    'adjustment' => _t('সমন্বয়', 'Adjustment'),
    'cancellation' => _t('বাতিল কেনাকাটা', 'Cancelled purchase'),
    _ => kind,
  };
  String get portalNotAvailable => _t(
    'এই অ্যাকাউন্টের জন্য প্যানেলটি এখনো চালু হয়নি।',
    'This portal is not available for your account yet.',
  );
  String get quickActions => _t('দ্রুত কাজ', 'Quick actions');
  String get todayOverview => _t('আজকের সারসংক্ষেপ', "Today's overview");
  String get businessOverview => _t('ব্যবসার অবস্থা', 'Business position');

  /// Sync state shown to merchants instead of the stored code.
  String syncStatusLabel(String status) => switch (status) {
    'SYNCED' => _t('সিঙ্ক হয়েছে', 'Synced'),
    'FAILED' => _t('সিঙ্ক ব্যর্থ', 'Sync failed'),
    _ => _t('সিঙ্কের অপেক্ষায়', 'Waiting to sync'),
  };
  String get syncNow => _t('এখন সিঙ্ক করুন', 'Sync now');
  String get syncComplete =>
      _t('সিঙ্ক সম্পন্ন হয়েছে', 'Synchronization complete');
  String get serverSyncNotice => _t(
    'ইন্টারনেট থাকলে অপেক্ষমাণ তথ্য সার্ভারে পাঠানো হয়।',
    'Pending records are uploaded to the server when you are online.',
  );
  String get showDemoExtraction =>
      _t('ডেমো যাচাই দেখুন', 'Show demonstration review');
  String get invoiceReview =>
      _t('চালানের তথ্য যাচাই', 'Verify invoice details');
  String get invoiceNumber => _t('চালান নম্বর', 'Invoice number');
  String get invoiceDate => _t('চালানের তারিখ', 'Invoice date');
  String get invoiceLines => _t('পণ্যের তালিকা', 'Invoice items');
  String get confirmPurchase => _t('কেনা নিশ্চিত করুন', 'Confirm purchase');
  String get rejectInvoice => _t('চালান বাতিল', 'Reject invoice');
  String get chooseSupplier => _t('সরবরাহকারী বাছুন', 'Choose a supplier');
  String get chooseProduct => _t('পণ্য বাছুন', 'Choose a product');
  String get invoicePaidAmount => _t('এখন পরিশোধ', 'Paid now');
  String get demoInsightsNotice => _t(
    'ডেমো উদাহরণ: এগুলো আপনার দোকানের তথ্য থেকে তৈরি নয়।',
    'Demonstration examples—not generated from your shop data.',
  );
  String get salesInsights => _t('বিক্রি', 'Sales');
  String get stockInsights => _t('মজুদ', 'Stock');
  String get dueInsights => _t('বাকি', 'Dues');
  String get cashFlowInsights => _t('নগদ প্রবাহ', 'Cash flow');
  String get insightExplanation => _t('কেন দেখানো হচ্ছে', 'Why this insight');
  String get recommendation => _t('পরামর্শ', 'Recommendation');
  String get supportingData => _t('সহায়ক তথ্য', 'Supporting information');
  String get priority => _t('অগ্রাধিকার', 'Priority');
  String get lowPriority => _t('কম', 'Low');
  String get mediumPriority => _t('মাঝারি', 'Medium');
  String get highPriority => _t('উচ্চ', 'High');
  String get estimateLabel => _t('আনুমানিক', 'Estimate');
  String get demoEstimateNotice => _t(
    'ডেমো অনুমান—এটি আপনার ব্যবসার পূর্বাভাস নয়।',
    'Demonstration estimate—not a forecast for your business.',
  );
  String get expectedCollections =>
      _t('সম্ভাব্য আদায়', 'Expected collections');
  String get expectedSupplierPayments =>
      _t('সম্ভাব্য সরবরাহকারী পেমেন্ট', 'Expected supplier payments');
  String get expectedRequirement =>
      _t('সম্ভাব্য নগদ প্রয়োজন', 'Expected cash requirement');
  String get availableCash => _t('বর্তমান নগদ', 'Available cash');
  String get estimatedShortfall => _t('সম্ভাব্য ঘাটতি', 'Estimated shortfall');
  String periodDays(int days) => _t('$days দিনের সময়কাল', '$days-day period');
  String get forecastExplanation => _t(
    'প্রকৃত হিসাবের জন্য সংযুক্ত পূর্বাভাস সেবা প্রয়োজন।',
    'A connected forecasting service is required for a real estimate.',
  );
  String get noInsights =>
      _t('এখনো কোনো অন্তর্দৃষ্টি নেই', 'No insights available');
  String get generatedAt => _t('তৈরির সময়', 'Generated');
  String get noForecast =>
      _t('এখনো কোনো পূর্বাভাস নেই', 'No forecast is available yet');
  String get reopenCamera => _t('আবার ছবি তুলুন', 'Retake photo');
  String get enterInvoiceDateHint => _t('YYYY-MM-DD', 'YYYY-MM-DD');
  String get totalDueForInvoice => _t('সরবরাহকারীর বাকি', 'Supplier due');
  String get selectExistingEntity =>
      _t('বিদ্যমান তালিকা থেকে মিলিয়ে নিন', 'Match an existing record');
  String get reviewBeforeSave => _t(
    'যাচাই না করে কোনো তথ্য সংরক্ষণ হবে না।',
    'Nothing is saved until you review and confirm.',
  );

  // Owner-level finance and reports
  String get finance => _t('অর্থ বিভাগ', 'Finance');
  String get profitLoss => _t('লাভ-ক্ষতি', 'Profit & loss');
  String get reports => _t('রিপোর্ট', 'Reports');
  String get businessAnalytics => _t('ব্যবসার বিশ্লেষণ', 'Business analytics');
  String get revenue => _t('আয়', 'Revenue');
  String get costOfGoodsSold =>
      _t('বিক্রিত পণ্যের ক্রয়মূল্য', 'Cost of goods sold');
  String get grossProfit => _t('মোট লাভ', 'Gross profit');
  String get netProfit => _t('নিট লাভ', 'Net profit');
  String get expenses => _t('খরচ', 'Expenses');
  String get expensesAndPurchases =>
      _t('খরচ ও কেনাকাটা', 'Expenses & purchases');
  String get inventoryReport => _t('মজুদের রিপোর্ট', 'Inventory report');
  String get customerDueReport => _t('গ্রাহকের বাকি', 'Customer dues');
  String get supplierOutstandingReport =>
      _t('সরবরাহকারীর বকেয়া', 'Supplier outstanding');
  String get salesReport => _t('বিক্রির রিপোর্ট', 'Sales report');
  String get totalSales => _t('মোট বিক্রি', 'Total sales');
  String get stockStatus => _t('মজুদের অবস্থা', 'Stock status');
  String get normalStock => _t('স্বাভাবিক', 'Normal');
  String get daily => _t('দৈনিক', 'Daily');
  String get weekly => _t('সাপ্তাহিক', 'Weekly');
  String get monthly => _t('মাসিক', 'Monthly');
  String get customPeriod => _t('নিজস্ব সময়', 'Custom period');
  String get currentPeriod => _t('বর্তমান সময়', 'Selected period');
  String get previousPeriod => _t('আগের সময়', 'Previous period');
  String get noReportData =>
      _t('এই সময়ে কোনো তথ্য নেই', 'No data for this period');
  String get provisionalFigures => _t(
    'স্থানীয় তথ্যের ভিত্তিতে সাময়িক হিসাব',
    'Provisional figures from local records',
  );
  String get historicalCostUnavailable => _t(
    'কিছু পণ্যের ঐতিহাসিক ক্রয়মূল্য নেই; লাভ-ক্ষতি সম্পূর্ণ নয়।',
    'Historical purchase prices are missing for some items; profit and loss is incomplete.',
  );
  String get cashHistoryIncomplete => _t(
    'পুরোনো লেনদেনে পেমেন্ট পদ্ধতি ছিল না; নগদ হিসাব অসম্পূর্ণ।',
    'Older transactions have no recorded payment method; cash figures are incomplete.',
  );
  String get openingCash => _t('প্রারম্ভিক নগদ', 'Opening cash balance');
  String get openingCashDescription => _t(
    'নগদ ব্যালেন্সের হিসাবের জন্য ঐচ্ছিক প্রারম্ভিক পরিমাণ',
    'Optional starting amount used to calculate the cash balance',
  );
  String get selectDateRange => _t('তারিখ বাছুন', 'Choose date range');
  String get openReport => _t('রিপোর্ট খুলুন', 'Open report');

  // Notifications and data status
  String get allNotifications => _t('সব', 'All');
  String get stockNotifications => _t('মজুদ', 'Stock');
  String get dueNotifications => _t('গ্রাহকের বাকি', 'Dues');
  String get supplierNotifications => _t('সরবরাহকারী', 'Supplier');
  String get businessNotifications => _t('ব্যবসা', 'Business');
  String get markAllRead => _t('সব পড়া হয়েছে', 'Mark all read');
  String get noNotifications => _t('কোনো নোটিফিকেশন নেই', 'No notifications');
  String notificationTitle(String type) => switch (type) {
    'lowStock' => _t('কম মজুদের সতর্কতা', 'Low-stock alert'),
    'customerDue' => _t('গ্রাহকের বাকি', 'Customer due reminder'),
    'supplierOutstanding' => _t('সরবরাহকারীর বকেয়া', 'Supplier outstanding'),
    _ => _t('ব্যবসার সতর্কতা', 'Business alert'),
  };
  String notificationDetail(String type, String target, String amount) =>
      switch (type) {
        'lowStock' => _t(
          '$target-এর মজুদ সর্বনিম্ন সীমায় বা তার নিচে।',
          '$target is at or below its minimum stock level.',
        ),
        'customerDue' => _t(
          '$target-এর বাকি $amount',
          '$target has an outstanding balance of $amount',
        ),
        'supplierOutstanding' => _t(
          '$target-কে $amount পরিশোধ বাকি',
          '$amount is outstanding to $target',
        ),
        _ => target,
      };
  String get dataAndBackup => _t('তথ্য ও ব্যাকআপ', 'Data & backup');
  String get lastBackup => _t('সর্বশেষ ব্যাকআপ', 'Last backup');
  String get backupUnavailable => _t(
    'সার্ভার ব্যাকআপের অবস্থা এখনো পাওয়া যায়নি।',
    'Server backup status is not available yet.',
  );
  String get localStorageUsage => _t('স্থানীয় স্টোরেজ', 'Local storage usage');
  String get pendingRecords =>
      _t('সিঙ্ক অপেক্ষমাণ রেকর্ড', 'Records pending sync');
  String get openSyncStatus => _t('সিঙ্ক অবস্থা খুলুন', 'Open sync status');
  String get dataReadError => _t(
    'স্থানীয় স্টোরেজের তথ্য পড়া যায়নি।',
    'Local storage information could not be read.',
  );
  String get markNotificationRead => _t('পড়া হয়েছে', 'Mark as read');

  // Settings
  String get settings => _t('সেটিংস', 'Settings');
  String get language => _t('ভাষা', 'Language');
  String get privacy => _t('গোপনীয়তা', 'Privacy');
  String get aiConsent =>
      _t('বাহ্যিক এআই ব্যবহারে সম্মতি', 'Allow external AI processing');
  String get aiConsentDescription => _t(
    'এআই বৈশিষ্ট্য চালু হলে প্রয়োজনীয় তথ্য বাহ্যিক এআই সেবায় পাঠানো যাবে।',
    'When AI features are enabled, required information may be sent to external AI services.',
  );
  String get account => _t('অ্যাকাউন্ট', 'Account');
  String get accountMobile => _t('অ্যাকাউন্ট মোবাইল', 'Account mobile');
  String get logout => _t('লগআউট', 'Log out');
  String get sessionExpired => _t(
    'নিষ্ক্রিয়তার কারণে সেশন শেষ হয়েছে। আবার লগইন করুন।',
    'Session ended after inactivity. Please log in again.',
  );
  String get logoutConfirm =>
      _t('আপনি কি লগআউট করতে চান?', 'Do you want to log out?');
  String get logoutPendingSync => _t(
    'কিছু তথ্য সিঙ্কের অপেক্ষায় আছে। লগআউট করলে স্থানীয় তথ্য মুছবে না।',
    'Some records are pending sync. Logging out will not remove local data.',
  );
}

/// SRS Error Message Mapping Matrix. English is the SRS text, except where AMB-06/07
/// aligned it with the SRS field-table limits.
const _errors = <String, (String, String)>{
  'ERR-MEMBER-001': (
    'এই নম্বরের অ্যাকাউন্টকে কর্মী হিসেবে যোগ করা যাবে না।',
    'This mobile number belongs to an account that cannot be added as a worker.',
  ),
  'ERR-MEMBER-002': (
    'এই কর্মী অন্য একটি দোকানে যুক্ত আছেন।',
    'This worker already works in a shop.',
  ),
  'ERR-MEMBER-003': ('কর্মীর নাম লিখুন।', "Please enter the worker's name."),
  'ERR-MEMBER-005': ('অজানা অনুমতি।', 'Unknown worker permission.'),
  'ERR-MEMBER-006': (
    'এই কর্মী এখনো আমন্ত্রণ গ্রহণ করেননি।',
    'This worker has not accepted the invitation yet.',
  ),
  'ERR-MEMBER-007': (
    'এই কর্মী দোকানে এন্ট্রি লিখেছেন। সরানোর বদলে প্রবেশ বন্ধ করুন।',
    'This worker has recorded entries in your shop. Turn their access off instead of removing them.',
  ),
  'ERR-MEMBER-404': (
    'এই কর্মী আপনার দোকানে নেই।',
    'This worker is not part of your shop.',
  ),
  'ERR-INVITE-001': (
    'আমন্ত্রণ কোডটি ভুল বা মেয়াদোত্তীর্ণ। মালিকের কাছে নতুন কোড চান।',
    'The invitation code is invalid or has expired. Ask the shop owner for a new code.',
  ),
  'ERR-SHOP-409': (
    'এই অ্যাকাউন্টে আগেই একটি দোকান আছে।',
    'This account already has a shop.',
  ),
  'ERR-SHOP-016': (
    'জেলা বা এলাকা ৬০ অক্ষরের মধ্যে লিখুন।',
    'Keep district and area to 60 characters or fewer.',
  ),
  'ERR-SHOP-403': (
    'এই দোকানটি স্থগিত আছে। HishabAI সহায়তায় যোগাযোগ করুন।',
    'This shop is suspended. Please contact HishabAI support.',
  ),
  'ERR-ADMIN-001': (
    'অ্যাডমিন অ্যাকাউন্ট এখান থেকে বদলানো যায় না।',
    'Administrator accounts cannot be changed here.',
  ),
  'ERR-ADMIN-002': ('কারণ লিখুন।', 'Please enter a reason.'),
  'ERR-ADMIN-404': (
    'অ্যাকাউন্ট বা দোকানটি পাওয়া যায়নি।',
    'The account or shop could not be found.',
  ),
  'ERR-AUTH-001': ('আপনার নাম লিখুন।', 'Please enter your name.'),
  'ERR-AUTH-002': ('সঠিক নাম লিখুন।', 'Please enter a valid name.'),
  'ERR-AUTH-003': (
    'আপনার মোবাইল নম্বর লিখুন।',
    'Please enter your mobile number.',
  ),
  'ERR-AUTH-004': (
    '১১ সংখ্যার সঠিক বাংলাদেশি মোবাইল নম্বর লিখুন।',
    'Please enter a valid 11-digit Bangladesh mobile number.',
  ),
  'ERR-AUTH-005': (
    'এই মোবাইল নম্বরটি আগেই নিবন্ধিত।',
    'This mobile number is already registered.',
  ),
  'ERR-AUTH-006': (
    'সঠিক ইমেইল ঠিকানা লিখুন।',
    'Please enter a valid email address.',
  ),
  'ERR-AUTH-007': (
    'এই ইমেইলটি আগেই নিবন্ধিত।',
    'This email address is already registered.',
  ),
  'ERR-AUTH-008': ('আপনার পাসওয়ার্ড লিখুন।', 'Please enter your password.'),
  'ERR-AUTH-009': (
    'পাসওয়ার্ডে কমপক্ষে ৮টি অক্ষর থাকতে হবে।',
    'Password must contain at least 8 characters.',
  ),
  'ERR-AUTH-010': (
    'পাসওয়ার্ড ৮–১২৮ অক্ষরের হতে হবে এবং বড় হাতের, ছোট হাতের অক্ষর, সংখ্যা ও বিশেষ চিহ্ন থাকতে হবে।',
    'Password must be 8–128 characters and contain uppercase, lowercase, number and special character.',
  ),
  'ERR-AUTH-011': ('পাসওয়ার্ড মিলছে না।', 'Passwords do not match.'),
  'ERR-AUTH-012': (
    'মোবাইল/ইমেইল বা পাসওয়ার্ড ভুল।',
    'Incorrect mobile/email or password.',
  ),
  'ERR-AUTH-013': (
    'এই তথ্য দিয়ে কোনো অ্যাকাউন্ট পাওয়া যায়নি।',
    'No account was found with the provided credentials.',
  ),
  'ERR-AUTH-014': (
    'এই মোবাইল নম্বর বা ইমেইলের সাথে কোনো অ্যাকাউন্ট নেই।',
    'No account is associated with this mobile number or email.',
  ),
  'ERR-AUTH-015': (
    'পাসওয়ার্ড পরিবর্তনের অনুরোধটি সঠিক নয় বা মেয়াদ শেষ।',
    'The password reset request is invalid or has expired.',
  ),
  'ERR-SHOP-001': ('দোকানের নাম লিখুন।', 'Please enter your shop name.'),
  'ERR-SHOP-002': (
    'সঠিক দোকানের নাম লিখুন।',
    'Please enter a valid shop name.',
  ),
  'ERR-SHOP-003': (
    'দোকানের নাম ১০০ অক্ষরের বেশি হতে পারবে না।',
    'Shop name cannot exceed 100 characters.',
  ),
  'ERR-SHOP-004': ('মালিকের নাম লিখুন।', "Please enter the owner's name."),
  'ERR-SHOP-005': (
    'সঠিক মোবাইল নম্বর লিখুন।',
    'Please enter a valid mobile number.',
  ),
  'ERR-SHOP-006': (
    'সঠিক ইমেইল ঠিকানা লিখুন।',
    'Please enter a valid email address.',
  ),
  'ERR-SHOP-007': ('দোকানের ঠিকানা লিখুন।', 'Please enter the shop address.'),
  'ERR-SHOP-008': (
    'দোকানের ঠিকানা ২৫৫ অক্ষরের বেশি হতে পারবে না।',
    'Shop address cannot exceed 255 characters.',
  ),
  'ERR-SHOP-009': ('ব্যবসার ধরন বাছুন।', 'Please select a business type.'),
  'ERR-SHOP-012': (
    'সঠিক খোলার সময় দিন।',
    'Please enter a valid opening time.',
  ),
  'ERR-SHOP-013': (
    'সঠিক বন্ধের সময় দিন।',
    'Please enter a valid closing time.',
  ),
  'ERR-SHOP-014': (
    'বন্ধের সময় খোলার সময়ের পরে হতে হবে।',
    'Closing time must be later than opening time.',
  ),
  'ERR-SHOP-015': (
    'দোকানের বিবরণ ৫০০ অক্ষরের বেশি হতে পারবে না।',
    'Shop description cannot exceed 500 characters.',
  ),
  'ERR-SYNC-002': (
    'ইন্টারনেট সংযোগ নেই। সংযোগ ফিরলে তথ্য সিঙ্ক হবে।',
    'Internet connection is unavailable. Data will be synchronized when the connection is restored.',
  ),
  'ERR-SYNC-003': (
    'সিঙ্ক ব্যর্থ হয়েছে। পরে আবার চেষ্টা করা হবে।',
    'Data synchronization failed. The data will be retried later.',
  ),
  'ERR-SYNC-006': (
    'সার্ভার কিছু তথ্য অবৈধ হিসেবে প্রত্যাখ্যান করেছে।',
    'The server rejected some records because the data is invalid.',
  ),
  'ERR-PHONE-001': (
    'আপনার হিসাব দেখতে মোবাইল নম্বর যাচাই করুন।',
    'Verify your mobile number to see your shop records.',
  ),
  'ERR-PHONE-002': (
    'যাচাই কোডটি সঠিক নয় বা মেয়াদ শেষ।',
    'The verification code is invalid or has expired.',
  ),
  'ERR-SEC-002': (
    'এই কাজের অনুমতি আপনার নেই।',
    'You are not authorized to perform this action.',
  ),
  'ERR-SEC-005': (
    'তথ্য সংরক্ষণ করা যায়নি। আবার চেষ্টা করুন।',
    'The data could not be saved. Please try again.',
  ),
  'ERR-REPORT-001': ('শুরুর তারিখ বাছুন।', 'Please select a start date.'),
  'ERR-REPORT-002': ('শেষের তারিখ বাছুন।', 'Please select an end date.'),
  'ERR-REPORT-003': (
    'শেষের তারিখ শুরুর তারিখের আগে হতে পারবে না।',
    'The end date must be on or after the start date.',
  ),
  'ERR-REPORT-005': (
    'এই সময়ে কোনো তথ্য নেই।',
    'No data is available for this period.',
  ),
  'ERR-REPORT-006': (
    'রিপোর্টের তথ্য লোড করা যায়নি।',
    'Report data could not be loaded.',
  ),
  'ERR-FIN-001': (
    'আর্থিক সারাংশ লোড করা যায়নি।',
    'The financial summary could not be loaded.',
  ),
  'ERR-FIN-002': (
    'লাভ-ক্ষতির হিসাব সম্পূর্ণ করা যায়নি।',
    'The profit and loss could not be calculated.',
  ),
  'ERR-FIN-004': (
    'পূর্বাভাসের জন্য পর্যাপ্ত তথ্য নেই।',
    'There is not enough data to estimate cash flow.',
  ),
  'ERR-FIN-005': (
    'নগদ প্রবাহের অনুমান লোড করা যায়নি।',
    'The cash-flow estimate could not be loaded.',
  ),
  'ERR-VOICE-001': (
    'কোনো অডিও পাওয়া যায়নি। আবার চেষ্টা করুন।',
    'No audio was received. Please try again.',
  ),
  'ERR-VOICE-002': (
    'কথা স্পষ্ট ছিল না। আবার বলুন।',
    'The speech was unclear. Please say it again.',
  ),
  'ERR-VOICE-003': (
    'ভয়েস সেবা এখন উপলভ্য নয়। হাতে লিখুন।',
    'Voice processing is unavailable. Enter the transaction manually.',
  ),
  'ERR-VOICE-004': (
    'লেনদেনের খসড়া তৈরি করা যায়নি। আবার বলুন।',
    'The transaction draft could not be prepared. Please try again.',
  ),
  'ERR-VOICE-005': (
    'প্রয়োজনীয় তথ্যটি পূরণ করুন।',
    'Please provide the missing required information.',
  ),
  'ERR-VOICE-006': (
    'তথ্যটি যাচাই না করা পর্যন্ত এগোনো যাবে না।',
    'Review the low-confidence information before continuing.',
  ),
  'ERR-VOICE-007': (
    'পণ্য মেলেনি। বিদ্যমান পণ্য বাছুন।',
    'The product was not matched. Choose an existing product.',
  ),
  'ERR-VOICE-008': (
    'গ্রাহক মেলেনি। বিদ্যমান গ্রাহক বাছুন।',
    'The customer was not matched. Choose an existing customer.',
  ),
  'ERR-VOICE-009': (
    'লেনদেনের তথ্য সঠিকভাবে পূরণ করুন।',
    'Enter valid transaction details.',
  ),
  'ERR-OCR-001': ('একটি চালানের ছবি বাছুন।', 'Please select an invoice image.'),
  'ERR-OCR-002': (
    'JPG, JPEG, PNG বা WEBP ছবি ব্যবহার করুন।',
    'Choose a JPG, JPEG, PNG, or WEBP image.',
  ),
  'ERR-OCR-003': (
    'ছবির আকার ১০ MB-এর বেশি হতে পারবে না।',
    'The image must not exceed 10 MB.',
  ),
  'ERR-OCR-004': (
    'চালান পড়া যায়নি। তথ্য হাতে লিখুন।',
    'The invoice could not be read. Enter the details manually.',
  ),
  'ERR-OCR-005': (
    'চালান সেবা এখন উপলভ্য নয়।',
    'Invoice processing is unavailable.',
  ),
  'ERR-OCR-006': ('চালান নম্বর লিখুন।', 'Enter an invoice number.'),
  'ERR-OCR-007': ('সঠিক চালানের তারিখ লিখুন।', 'Enter a valid invoice date.'),
  'ERR-OCR-008': (
    'প্রতিটি পণ্যের সাথে বিদ্যমান পণ্য মিলিয়ে নিন।',
    'Match every invoice line to an existing product.',
  ),
  'ERR-OCR-009': (
    'পণ্যের সঠিক পরিমাণ লিখুন।',
    'Enter a valid quantity for each item.',
  ),
  'ERR-OCR-010': (
    'ক্রয় ও বিক্রয় মূল্য সঠিকভাবে লিখুন।',
    'Enter valid purchase and selling prices.',
  ),
  'ERR-OCR-011': (
    'চালানের সব প্রয়োজনীয় তথ্য পূরণ করুন।',
    'Complete all required invoice details.',
  ),
  'ERR-OCR-012': (
    'চালান বাতিল হয়েছে; কোনো তথ্য সংরক্ষণ করা হয়নি।',
    'Invoice rejected; no data was saved.',
  ),
  'ERR-AI-001': (
    'অন্তর্দৃষ্টি লোড করা যায়নি।',
    'Insights could not be loaded.',
  ),
  'ERR-AI-002': (
    'অন্তর্দৃষ্টির জন্য পর্যাপ্ত তথ্য নেই।',
    'There is not enough data for insights.',
  ),
  'ERR-AI-003': (
    'অন্তর্দৃষ্টি সেবা এখন উপলভ্য নয়।',
    'The insights service is unavailable.',
  ),
  'ERR-AI-004': (
    'এই পরামর্শের ব্যাখ্যা পাওয়া যায়নি।',
    'No explanation is available for this recommendation.',
  ),
  'ERR-AI-005': (
    'বিক্রির প্রবণতা নির্ণয় করা যায়নি।',
    'A sales trend could not be determined.',
  ),
  'ERR-NOTIF-001': (
    'নোটিফিকেশন লোড করা যায়নি।',
    'Notifications could not be loaded.',
  ),
  'ERR-SEC-007': (
    'ব্যাকআপের অবস্থা পাওয়া যায়নি।',
    'Backup status is unavailable.',
  ),
};
