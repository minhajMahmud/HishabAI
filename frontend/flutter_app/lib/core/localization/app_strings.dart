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

  /// Bangla for the app's own English validation messages; any other text is returned unchanged.
  String localMessage(String message) {
    final m = message.startsWith('Exception: ') ? message.substring(11) : message;
    return isBn ? (_localMessages[m] ?? m) : m;
  }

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
  String get shopProfile => _t('শপ প্রোফাইল', 'Shop profile');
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
  String get saleReturn => _t('বিক্রি ফেরত', 'Sale return');
  String get purchaseReturn => _t('কেনা ফেরত', 'Purchase return');
  String get returnItems => _t('মাল ফেরত', 'Return items');
  String get returnReason => _t('ফেরতের কারণ', 'Reason for return');
  String get refundNow => _t('এখন টাকা ফেরত', 'Refund now');
  String get returnValue => _t('ফেরতের মূল্য', 'Return value');
  String get returnRestOffDue => _t(
    'বাকি অংশ হিসাবের বাকি থেকে কমবে',
    'The rest comes off the account due',
  );
  String get walkInRefundFull => _t(
    'সাধারণ বিক্রিতে পুরো টাকা ফেরত দিতে হবে',
    'A walk-in return must be refunded in full',
  );
  String returnLeft(String qty) => _t('সর্বোচ্চ $qty', 'Up to $qty');
  String get returnOf => _t('যে লেনদেনের ফেরত', 'Return of');
  String get customerDue => _t('বাকি', 'Customer due');
  String get inventory => _t('স্টক', 'Inventory');
  String get suppliers => _t('সাপ্লায়ার', 'Suppliers');
  String get paymentHistory => _t('পেমেন্ট ইতিহাস', 'Payment history');
  String get syncStatus => _t('সিঙ্ক অবস্থা', 'Sync status');
  String get addCustomer => _t('কাস্টমার যোগ করুন', 'Add customer');
  String get editCustomer => _t('কাস্টমার সম্পাদনা', 'Edit customer');
  String get customerName => _t('কাস্টমারের নাম', 'Customer name');
  String get address => _t('ঠিকানা', 'Address');
  String get phoneOptional => _t('মোবাইল (ঐচ্ছিক)', 'Phone (optional)');
  String get openingDue => _t('প্রারম্ভিক বাকি', 'Opening due');
  String get currentDue => _t('বর্তমান বাকি', 'Current due');
  String get totalDue => _t('মোট বাকি', 'Total due');
  String get customerDetails => _t('কাস্টমারের তথ্য', 'Customer details');
  String get ledger => _t('খাতা', 'Ledger');
  String get noCustomers => _t('কোনো কাস্টমার নেই', 'No customers yet');
  String get addSupplier => _t('সাপ্লায়ার যোগ করুন', 'Add supplier');
  String get editSupplier => _t('সাপ্লায়ার সম্পাদনা', 'Edit supplier');
  String get supplierName => _t('সাপ্লায়ারের নাম', 'Supplier name');
  String get contactPerson =>
      _t('যোগাযোগের ব্যক্তি (ঐচ্ছিক)', 'Contact person (optional)');
  String get contactPersonHint => _t(
    'যার সাথে কথা বলেন, যেমন কোম্পানির বিক্রয় প্রতিনিধি',
    'Whom you deal with, e.g. the company\'s sales rep',
  );
  String get outstanding => _t('বকেয়া', 'Outstanding');
  String get noSuppliers => _t('কোনো সাপ্লায়ার নেই', 'No suppliers yet');
  String get addProduct => _t('পণ্য যোগ করুন', 'Add product');
  String get products => _t('পণ্য', 'Products');
  String get noProducts => _t('কোনো পণ্য নেই', 'No products yet');
  String get lowStock => _t('কম স্টক', 'Low stock');
  String get deadStock => _t('অচল পণ্য', 'Dead stock');
  String stockAfterAdding(String stock) =>
      _t('যোগের পর মোট: $stock', 'Stock after adding: $stock');
  String stockChangeBy(String change) =>
      _t('পরিবর্তন: $change', 'Change: $change');
  String get productOff => _t('বিক্রি বন্ধ', 'Off sale');
  String get turnOffProduct => _t('বিক্রি বন্ধ করুন', 'Turn off for sale');
  String get turnOnProduct => _t('আবার চালু করুন', 'Turn back on');
  String get turnOffBody => _t(
    'পণ্যটি বিক্রি ও ভয়েসের তালিকায় বিক্রির জন্য থাকবে না। স্টক ও হিসাব থেকে যাবে। আবার চালু করলে বা সাপ্লায়ার থেকে কিনলে ফিরে আসবে।',
    'The product leaves the sale lists. Its stock and history stay. Turning it on, or buying it from a supplier, brings it back.',
  );
  String get productOffForSale => _t(
    'এই পণ্যের বিক্রি বন্ধ আছে। স্টক থেকে চালু করুন, বা সাপ্লায়ার থেকে কিনলে নিজে থেকে চালু হবে।',
    'This product is turned off for sale. Turn it on in stock, or it turns on when you buy it from a supplier.',
  );
  String get turnsOnWhenBought => _t(
    'পণ্যটি বন্ধ ছিল। কেনা সেভ করলে আবার চালু হবে এবং কেনা পরিমাণ স্টকে যোগ হবে।',
    'This product was off. Saving the purchase turns it back on and adds the quantity to stock.',
  );
  String get stockUnchanged => _t(
    'স্টক আগের মতোই। গুনে পাওয়া মোট স্টক লিখুন, বা যোগ করতে "স্টক যোগ করুন" ব্যবহার করুন।',
    'Stock is unchanged. Enter the counted total, or use "Add stock" to add.',
  );
  // Customer financial overview and direct bKash/Nagad payments.
  String get financialOverview =>
      _t('আপনার আর্থিক সারসংক্ষেপ', 'Here is your financial overview.');
  String get totalBaki => _t('মোট বাকি', 'Total due');
  String get totalPaidAllTime => _t('মোট পরিশোধ (সব সময়)', 'Total paid (all time)');
  String get activeShops => _t('যুক্ত দোকান', 'Connected shops');
  String get transactionsAllTime => _t('লেনদেন (সব সময়)', 'Transactions (all time)');
  String get myShops => _t('আমার দোকানসমূহ', 'My shops');
  String get myTotalDue => _t('আমার মোট বাকি (সব দোকান)', 'My total due (all shops)');
  String get totalCreditPurchases => _t('মোট বাকির কেনাকাটা', 'Total credit purchases');
  String shopTotals(String bought, String paid) =>
      _t('মোট কেনা: $bought · পরিশোধ: $paid', 'Bought: $bought · Paid: $paid');
  String lastPurchaseOn(String day) => _t('শেষ কেনাকাটা: $day', 'Last purchase: $day');
  String get viewKhata => _t('খাতা', 'Khata');
  String get allShops => _t('সব দোকান', 'All shops');
  String get combinedKhata => _t('সব দোকানের খাতা একসাথে', 'All shops in one khata');
  String totalAfter(String amount) => _t('সব দোকানে মোট: $amount', 'All shops: $amount');
  String shopBalance(String amount) => _t('এই দোকানে বাকি: $amount', 'Due at this shop: $amount');
  String get filterCredit => _t('বাকিতে', 'On credit');
  String get filterFullyPaid => _t('নগদ / পুরো পরিশোধ', 'Cash / fully paid');
  String get filterPartial => _t('আংশিক পরিশোধ', 'Partly paid');
  String get filterUnpaid => _t('কিছুই দেওয়া হয়নি', 'Nothing paid');
  String get returnLabel => _t('ফেরত', 'Return');
  String paidSoFar(String amount) => _t('পরিশোধ: $amount', 'Paid: $amount');
  String get payNow => _t('পেমেন্ট করুন', 'Pay now');
  String get noPaymentMethod => _t(
    'এই দোকান কোনো পেমেন্ট মাধ্যম যোগ করেনি। দোকানে পরিশোধ করুন।',
    'No payment method has been configured by this shop. Please pay at the shop.',
  );
  String payTo(String shop) => _t('$shop-কে পেমেন্ট', 'Pay to $shop');
  String get amountToSend => _t('কত টাকা পাঠাবেন', 'Amount to send');
  String get payFullDue => _t('পুরো বাকি', 'Full due');
  String get sendToNumber => _t('যে নম্বরে পাঠাবেন', 'Send to this number');
  String accountHolder(String name) => _t('অ্যাকাউন্টের নাম: $name', 'Account name: $name');
  String accountTypeLabel(String type) => switch (type) {
    'merchant' => _t('মার্চেন্ট', 'Merchant'),
    'agent' => _t('এজেন্ট', 'Agent'),
    _ => _t('পার্সোনাল', 'Personal'),
  };
  /// Steps differ by account type: Send Money to personal, Payment to merchant, Cash In at an agent.
  List<String> paySteps(String app, String type, String amount, String number) => [
    _t('$app অ্যাপ খুলুন।', 'Open your $app app.'),
    switch (type) {
      'merchant' => _t('"পেমেন্ট" বাছুন।', 'Choose "Payment".'),
      'agent' => _t('এজেন্ট নম্বরে "ক্যাশ ইন" করতে দোকানে বলুন।', 'Ask the shop to "Cash In" from this agent number.'),
      _ => _t('"সেন্ড মানি" বাছুন।', 'Choose "Send Money".'),
    },
    _t('$number নম্বরে $amount পাঠান।', 'Send $amount to $number.'),
    _t('মেসেজে পাওয়া ট্রানজেকশন আইডি নিচে লিখে জমা দিন।', 'Enter the transaction ID from the message below and submit.'),
  ];
  String get transactionIdLabel => _t('ট্রানজেকশন আইডি (TrxID)', 'Transaction ID (TrxID)');
  String get senderNumberOptional =>
      _t('যে নম্বর থেকে পাঠিয়েছেন (ঐচ্ছিক)', 'Number you sent from (optional)');
  String get submitForVerification =>
      _t('যাচাইয়ের জন্য জমা দিন', 'Submit payment for verification');
  String get paymentSubmitted => _t(
    'পেমেন্টের তথ্য জমা হয়েছে। দোকানদার যাচাই করলে বাকি কমবে।',
    'Your payment information has been submitted. The shopkeeper will verify the transaction.',
  );
  String get myPaymentSubmissions => _t('আমার পেমেন্ট জমা', 'My payment submissions');
  String paymentStatus(String status) => switch (status) {
    'verified' => _t('যাচাই হয়েছে', 'Verified'),
    'rejected' => _t('বাতিল', 'Rejected'),
    'cancelled' => _t('প্রত্যাহার', 'Cancelled'),
    _ => _t('যাচাইয়ের অপেক্ষায়', 'Pending verification'),
  };
  String rejectedBecause(String reason) => _t('কারণ: $reason', 'Reason: $reason');
  String get withdraw => _t('প্রত্যাহার করুন', 'Withdraw');
  String paymentVerifiedFrom(String shop) =>
      _t('$shop আপনার পেমেন্ট গ্রহণ করেছে', '$shop accepted your payment');
  String paymentRejectedFrom(String shop) =>
      _t('$shop আপনার পেমেন্ট বাতিল করেছে', '$shop rejected your payment');
  String get paymentMethodsTitle => _t('পেমেন্ট মাধ্যম', 'Payment methods');
  String get paymentMethodsSubtitle => _t(
    'কাস্টমার যে বিকাশ/নগদ নম্বরে টাকা পাঠাবেন। পিন বা পাসওয়ার্ড কখনো দেবেন না।',
    'The bKash/Nagad numbers customers send money to. Never enter a PIN or password.',
  );
  String acceptVia(String app) => _t('$app-এ টাকা নিন', 'Accept $app');
  String get accountNumber => _t('অ্যাকাউন্ট নম্বর', 'Account number');
  String get holderNameOptional => _t('অ্যাকাউন্টের নাম (ঐচ্ছিক)', 'Account holder name (optional)');
  String get instructionsOptional => _t('বিশেষ নির্দেশনা (ঐচ্ছিক)', 'Payment instructions (optional)');
  String get confirmNumberChange => _t(
    'কাস্টমাররা এখন থেকে এই নম্বরে টাকা পাঠাবেন। নম্বর ঠিক আছে তো?',
    'Customers will send money to these numbers from now on. Are the numbers correct?',
  );
  String get paymentRequestsTitle => _t('পেমেন্ট যাচাই', 'Payment requests');
  String get noPaymentRequests => _t('যাচাইয়ের অপেক্ষায় কোনো পেমেন্ট নেই', 'No payments waiting for verification');
  String pendingPaymentRequests(int n) =>
      _t('$n টি পেমেন্ট যাচাইয়ের অপেক্ষায়', '$n payments waiting for verification');
  String get verifyPayment => _t('গ্রহণ করুন', 'Verify');
  String get rejectPayment => _t('বাতিল করুন', 'Reject');
  String confirmVerifyPayment(String amount, String app, String txn) => _t(
    'আপনার $app স্টেটমেন্টে $amount (TrxID $txn) এসেছে কি? গ্রহণ করলে এটি পরিশোধ হিসেবে খাতায় উঠবে।',
    'Did $amount (TrxID $txn) arrive in your $app statement? Verifying records it as a payment.',
  );
  String get rejectReason => _t('বাতিলের কারণ', 'Reason for rejecting');
  String paymentRequestLine(String app, String txn, String date) =>
      _t('$app · TrxID $txn · $date', '$app · TrxID $txn · $date');
  String get onShopRecord => _t('দোকানে সংরক্ষিত নাম', 'Name saved by the shop');
  String get noChanges => _t('কোনো পরিবর্তন করা হয়নি', 'Nothing was changed');
  String get stockOut => _t('স্টক শেষ', 'Out of stock');
  String get productDetails => _t('পণ্যের তথ্য', 'Product details');
  String get allProducts => _t('সব পণ্য', 'All products');
  String get priceHistory => _t('মূল্যের ইতিহাস', 'Price history');
  String get damaged => _t('নষ্ট', 'Damaged');
  String get expired => _t('মেয়াদোত্তীর্ণ', 'Expired');
  String get lost => _t('হারানো', 'Lost');
  String get restockReason => _t('নতুন মাল এসেছে', 'New stock arrived');
  String get quantityToAdd => _t('কত যোগ করবেন', 'Quantity to add');
  String get countCorrection => _t('গণনা সংশোধন', 'Count correction');
  String get other => _t('অন্যান্য', 'Other');
  String get productName => _t('পণ্যের নাম', 'Product name');
  String get category => _t('ক্যাটাগরি', 'Category');
  String get unit => _t('একক', 'Unit');
  String get totalNotWritten => _t(
    'মেমোতে এই লাইনের মোট লেখা নেই: পরিমাণ × দর হিসাব করা হয়েছে।',
    'No line total on the memo: quantity × price was worked out.',
  );
  String memoAmountDiffers(String written, String calculated) => _t(
    'মেমোতে লেখা $written, কিন্তু পরিমাণ × দর = $calculated। কোনটি ঠিক, দেখে নিন।',
    'The memo says $written, but quantity × rate = $calculated. Check which is right.',
  );
  String memoUnitUnknown(String written, String unit) => _t(
    'মেমোতে "$written" লেখা, কিন্তু এই পণ্যে "$written" থেকে $unit হিসাব জানা নেই। একক বেছে নিন বা পণ্যে একক যোগ করুন।',
    'The memo says "$written", but this product has no way to turn "$written" into $unit. Choose a unit or add it to the product.',
  );
  String get purchasePrice => _t('ক্রয় মূল্য', 'Purchase price');
  String get sellingPrice => _t('বিক্রয় মূল্য', 'Selling price');
  String get checkPricesHint => _t(
    'আগের দাম বসানো আছে — কেনা বা বেচার দাম বদলে থাকলে ঠিক করুন',
    'Last prices filled in — change them if the buying or selling price changed',
  );
  String get minimumStock => _t('সর্বনিম্ন স্টক', 'Minimum stock');
  String get currentStock => _t('বর্তমান স্টক', 'Current stock');
  String get openingStock => _t('প্রারম্ভিক স্টক', 'Opening stock');
  String get adjustStock => _t('স্টক সমন্বয়', 'Adjust stock');
  String get adjustmentReason => _t('সমন্বয়ের কারণ', 'Adjustment reason');
  String get addTransaction => _t('লেনদেন যোগ করুন', 'Add transaction');
  String get transactionType => _t('লেনদেনের ধরন', 'Transaction type');
  String get customer => _t('কাস্টমার', 'Customer');
  String get supplier => _t('সাপ্লায়ার', 'Supplier');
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
  String get paySupplier => _t('সাপ্লায়ারকে পেমেন্ট', 'Pay supplier');
  String get paymentMethod => _t('পেমেন্ট পদ্ধতি', 'Payment method');
  String get cash => _t('নগদ', 'Cash');
  String get changeToReturn => _t('ফেরত দিন', 'Change to return');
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
  String get cashReceived => _t('নগদ প্রাপ্তি', 'Cash received');
  String get creditSales => _t('বাকি বিক্রি', 'Credit sales');
  String get customerDues => _t('কাস্টমারের বাকি', 'Outstanding customer dues');
  String get cashBalance =>
      _t('বর্তমান ক্যাশ ব্যালেন্স', 'Current cash balance');
  String get supplierPayments =>
      _t('সাপ্লায়ার পাওনা', 'Upcoming supplier payments');
  String get noDataYet => _t(
    'এখনো কোনো লেনদেন নেই। হিসাব শুরু করলে এখানে দেখা যাবে।',
    'No transactions yet. Figures appear here once you start recording.',
  );
  String get latestInsight => _t('এআই পরামর্শ', 'Latest insight');
  String get insights => _t('এআই পরামর্শ', 'Business insights');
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
    'কাস্টমার মেলেনি। তালিকা থেকে কাস্টমার বাছুন।',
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
  String get choosePdfOrFile =>
      _t('PDF বা ফাইল থেকে নিন', 'Choose a PDF or file');
  String get documentTypeLabel => _t('কাগজের ধরন', 'Document type');
  String documentTypeName(String code) => switch (code) {
    'PURCHASE_INVOICE' => _t('ক্রয়ের চালান', 'Purchase invoice'),
    'SALES_INVOICE' => _t(
      'বিক্রয়ের চালান (আপনার দেওয়া)',
      'Sales invoice (yours)',
    ),
    'QUOTATION' => _t('কোটেশন / দরপত্র', 'Quotation'),
    'PURCHASE_ORDER' => _t('ক্রয় আদেশ', 'Purchase order'),
    'SALES_ORDER' => _t('বিক্রয় আদেশ', 'Sales order'),
    'DELIVERY_CHALLAN' => _t('ডেলিভারি চালান', 'Delivery challan'),
    'CREDIT_NOTE' => _t('ক্রেডিট নোট', 'Credit note'),
    'DEBIT_NOTE' => _t('ডেবিট নোট', 'Debit note'),
    'RETURN_DOCUMENT' => _t('ফেরত কাগজ', 'Return document'),
    'BANK_STATEMENT' => _t('ব্যাংক স্টেটমেন্ট', 'Bank statement'),
    'MOBILE_FINANCIAL_STATEMENT' => _t(
      'বিকাশ/নগদ স্টেটমেন্ট',
      'Mobile wallet statement',
    ),
    'PAYMENT_RECEIPT' => _t('টাকা জমার রসিদ', 'Payment receipt'),
    'EXPENSE_RECEIPT' => _t('খরচের রসিদ', 'Expense receipt'),
    _ => _t('অজানা', 'Unknown'),
  };
  String get showOnPage => _t('কাগজে কোথায় দেখুন', 'Show on the page');
  String get itemsTotal => _t('পণ্যের মোট', 'Items total');
  String get discount => _t('ছাড়', 'Discount');
  String get vatTax => _t('ভ্যাট / ট্যাক্স', 'VAT / tax');
  String get otherCharges => _t(
    'অন্যান্য চার্জ (ডেলিভারি, লেবার)',
    'Other charges (delivery, labour)',
  );
  String get memoGrandTotal => _t('চালানের সর্বমোট', 'Memo grand total');
  String memoTotalDiffers(String memo) => _t(
    'আপনার হিসাবের মোট চালানের সর্বমোট ($memo) থেকে আলাদা। ছাড়/ভ্যাট/চার্জ মিলিয়ে নিন।',
    'Your total differs from the memo grand total ($memo). Check discount/VAT/charges.',
  );
  String get checkThisValue => _t(
    'অস্পষ্ট পড়া — কাগজে মিলিয়ে নিন',
    'Unclear read — check on the page',
  );
  String readFromLine(String text) =>
      _t('যেখান থেকে পড়া: "$text"', 'Read from: "$text"');
  String get explainByVoice => _t('মুখে বলে বুঝিয়ে দিন', 'Explain by voice');
  String get explainHint => _t(
    'যেমন: ২০ হাজার দিলাম, বাকি পরে দেব',
    'e.g. I paid 20,000, the rest later',
  );
  String get explainSend => _t('মিলিয়ে দেখুন', 'Check against document');
  String voiceConflict(String field, String document, String voice) {
    final name = switch (field) {
      'total_paisa' => _t('মোট', 'Total'),
      'paid_paisa' => _t('জমা', 'Paid'),
      'paid_exceeds_total' => _t('জমা মোটের চেয়ে বেশি', 'Paid above total'),
      'supplier' => _t('সরবরাহকারী', 'Supplier'),
      'document_type' => _t('কাগজের ধরন', 'Document type'),
      _ => field,
    };
    return _t(
      '$name মেলেনি — কাগজে: $document, আপনি বললেন: $voice। কোনটি ঠিক, নিজে বসান।',
      '$name differs — document: $document, you said: $voice. Enter the right one.',
    );
  }

  String get forecastEstimateNotice => _t(
    'গত ৩০ দিনের লেনদেনের গড় থেকে অনুমান। এটি নিশ্চিত নয়।',
    'Estimated from your last 30 days of recorded cash flow. This is not a guarantee.',
  );
  String get sectionShop => _t('দোকানের প্রোফাইল', 'Shop profile');
  String optionCount(int n) => _t('$nটি অপশন', '$n options');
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
    'suppliers' => _t('সাপ্লায়ার', 'Suppliers'),
    'inventory' => _t('স্টক', 'Inventory'),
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
      'সাপ্লায়ার যোগ ও তথ্য বদলাতে পারবেন।',
      'Add suppliers and edit their details.',
    ),
    'inventory' => _t(
      'পণ্য যোগ, দাম বদল ও স্টক সমন্বয় করতে পারবেন।',
      'Add and edit products and adjust stock.',
    ),
    'payments' => _t(
      'ক্রেতার কাছ থেকে টাকা নেওয়া ও সাপ্লায়ারকে টাকা দেওয়া লিখতে পারবেন।',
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
      'আজকের হিসাব ও বিক্রি/স্টক রিপোর্ট দেখতে পারবেন।',
      "See today's figures and sales and stock reports.",
    ),
    'notifications' => _t(
      'কম স্টক ও বাকির নোটিফিকেশন দেখতে পারবেন।',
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
    PermissionGroup.inventory => _t('স্টক', 'Inventory'),
    PermissionGroup.suppliers => _t(
      'ক্রয় ও সাপ্লায়ার',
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
      'স্টক সহকারী',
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
      'supplier' => _t('সাপ্লায়ার', 'supplier'),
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
      'adjust_stock' => _t('স্টক সমন্বয়', 'Stock movement recorded'),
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
  String get booksClosedUntil => _t('হিসাব বন্ধের তারিখ', 'Books closed up to');
  String get booksOpen => _t('খোলা: যেকোনো তারিখে এন্ট্রি দেওয়া যায়', 'Open: entries can use any date');
  String get booksClosedHelp => _t(
    'এই তারিখ পর্যন্ত নতুন এন্ট্রি দেওয়া যাবে না',
    'no entries on or before this date',
  );
  String get reopenBooks => _t('হিসাব আবার খুলুন', 'Reopen the books');
  String get shopSuspended => _t('স্থগিত', 'Suspended');
  String get shopSuspendedNotice => _t(
    'এই দোকানটি হিসাব এআই স্থগিত করেছে। আগের হিসাব দেখতে পারবেন, তবে দোকান এখন নতুন লেনদেন লিখতে পারবে না।',
    'HishabAI has suspended this shop. You can still see past records, but the shop cannot record anything new.',
  );
  String shopLine(String address, bool suspended) =>
      suspended ? (address.isEmpty ? shopSuspended : '$shopSuspended · $address') : address;
  String get shopOwesYou => _t('দোকানের কাছে আপনার পাওনা', 'This shop owes you');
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
  String get changeToGive => _t('ফেরত দিন', 'Change to give');
  String get negativeCash => _t('নগদ মাইনাসে', 'Cash is below zero');
  String get negativeCashBody => _t(
    'খাতায় যত নগদ এসেছে তার চেয়ে বেশি দেওয়া হয়েছে। দোকানের প্রোফাইলে শুরুর নগদ (প্রারম্ভিক নগদ) দিন, অথবা বাদ পড়া বিক্রি/জমা লিখুন।',
    'More cash was paid out than recorded in. Enter the opening cash in the shop profile, or record missing sales or receipts.',
  );
  String dueInAllShops(int n) =>
      _t('$n দোকানে মোট বাকি', 'Total owed in $n shops');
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

  /// Ledger rows store fixed codes shared with the server, so they are translated only for display.
  String ledgerDescription(String stored) {
    const adjustment = 'Adjustment: ';
    const cancellation = 'Transaction cancellation: ';
    if (stored.startsWith(adjustment)) {
      return '${_t('সমন্বয়', 'Adjustment')}: ${stored.substring(adjustment.length)}';
    }
    if (stored.startsWith(cancellation)) {
      return '${_t('লেনদেন বাতিল', 'Cancelled entry')}: ${stored.substring(cancellation.length)}';
    }
    return switch (stored) {
      'sale' => _t('বাকিতে বিক্রি', 'Credit sale'),
      'purchase' => _t('বাকিতে কেনা', 'Credit purchase'),
      'customerReceipt' => _t('পেমেন্ট পেয়েছি', 'Payment received'),
      'supplierPayment' => _t('পেমেন্ট দিয়েছি', 'Payment made'),
      'Opening due' => openingDue,
      'Balance brought forward' => _t('আগের জের', 'Balance brought forward'),
      _ => stored,
    };
  }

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
  String get chooseSupplier => _t('সাপ্লায়ার বাছুন', 'Choose a supplier');
  String get chooseProduct => _t('পণ্য বাছুন', 'Choose a product');
  String get invoicePaidAmount => _t('এখন পরিশোধ', 'Paid now');
  String get demoInsightsNotice => _t(
    'ডেমো উদাহরণ: এগুলো আপনার দোকানের তথ্য থেকে তৈরি নয়।',
    'Demonstration examples—not generated from your shop data.',
  );
  String get salesInsights => _t('বিক্রি', 'Sales');
  String get stockInsights => _t('স্টক', 'Stock');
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
      _t('সম্ভাব্য সাপ্লায়ার পেমেন্ট', 'Expected supplier payments');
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
  String get totalDueForInvoice => _t('সাপ্লায়ারের বাকি', 'Supplier due');
  String get customerDueForMemo => _t('কাস্টমারের বাকি', 'Customer due');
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
  String get grossProfit => _t('মোট মুনাফা', 'Gross profit');
  String get netProfit => _t('নিট মুনাফা', 'Net profit');
  String get expenses => _t('খরচ', 'Expenses');
  String get expensesAndPurchases =>
      _t('খরচ ও কেনাকাটা', 'Expenses & purchases');
  String get inventoryReport => _t('স্টকের রিপোর্ট', 'Inventory report');
  String get customerDueReport => _t('কাস্টমারের বাকি', 'Customer dues');
  String get supplierOutstandingReport =>
      _t('সাপ্লায়ারের বকেয়া', 'Supplier outstanding');
  String get salesReport => _t('বিক্রির রিপোর্ট', 'Sales report');
  String get totalSales => _t('মোট বিক্রি', 'Total sales');
  String get stockStatus => _t('স্টকের অবস্থা', 'Stock status');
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
  String get businessNotifications => _t('ব্যবসা', 'Business');
  String get stockNotifications => _t('স্টক', 'Stock');
  String get dueNotifications => _t('কাস্টমারের বাকি', 'Dues');
  String get supplierNotifications => _t('সাপ্লায়ার', 'Supplier');
  String get markAllRead => _t('সব পড়া হয়েছে', 'Mark all read');
  String get noNotifications => _t('কোনো নোটিফিকেশন নেই', 'No notifications');
  String notificationTitle(String type) => switch (type) {
    'lowStock' => _t('কম স্টকের সতর্কতা', 'Low-stock alert'),
    'customerDue' => _t('কাস্টমারের বাকি', 'Customer due reminder'),
    'supplierOutstanding' => _t('সাপ্লায়ারের বকেয়া', 'Supplier outstanding'),
    _ => _t('ব্যবসার সতর্কতা', 'Business alert'),
  };
  String notificationDetail(String type, String target, String amount) =>
      switch (type) {
        'lowStock' => _t(
          '$target-এর স্টক সর্বনিম্ন সীমায় বা তার নিচে।',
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
  String get driveBackup => _t('গুগল ড্রাইভ ব্যাকআপ', 'Google Drive backup');
  String get driveNotConfigured => _t(
    'এই সার্ভারে গুগল ড্রাইভ ব্যাকআপ চালু করা হয়নি। সার্ভার পরিচালককে বলুন।',
    'Google Drive backup is not set up on this server. Ask the server administrator.',
  );
  String get driveOffline => _t(
    'ব্যাকআপ দেখতে সার্ভারের সাথে সংযোগ লাগবে।',
    'Backup needs a connection to the server.',
  );
  String get driveLeavesLan => _t(
    'ব্যাকআপ আপনার পাসওয়ার্ড দিয়ে এনক্রিপ্ট হয়ে আপনার গুগল ড্রাইভে যায়। গুগলও এটি পড়তে পারে না।',
    'Backups go to your Google Drive encrypted with your password. Not even Google can read them.',
  );
  String get googleAccount => _t('গুগল অ্যাকাউন্ট', 'Google account');
  String get notConnected => _t('যুক্ত নেই', 'Not connected');
  String get connectGoogle => _t('গুগল অ্যাকাউন্ট যুক্ত করুন', 'Connect Google account');
  String get disconnectGoogle => _t('সংযোগ বিচ্ছিন্ন করুন', 'Disconnect');
  String get disconnectGoogleBody => _t(
    'নির্ধারিত ব্যাকআপ বন্ধ হবে। ড্রাইভের ব্যাকআপ ফাইল থেকে যাবে।',
    'Scheduled backups stop. The backup files stay in your Drive.',
  );
  String get openGoogleLink => _t(
    'এই লিংকটি ব্রাউজারে খুলে গুগলে সম্মতি দিন, তারপর এখানে ফিরে "হালনাগাদ" চাপুন।',
    'Open this link in a browser and allow access in Google, then come back and tap "Refresh".',
  );
  String get googleTabOpened => _t(
    'গুগলের পাতা নতুন ট্যাবে খুলেছে। সম্মতি দিয়ে এখানে ফিরে "হালনাগাদ" চাপুন।',
    'Google opened in a new tab. Allow access, then come back and tap "Refresh".',
  );
  String get copyLink => _t('লিংক কপি করুন', 'Copy link');
  String get linkCopied => _t('লিংক কপি হয়েছে', 'Link copied');
  String get refresh => _t('হালনাগাদ', 'Refresh');
  String get backupPassword => _t('ব্যাকআপ পাসওয়ার্ড', 'Backup password');
  String get setBackupPassword => _t('ব্যাকআপ পাসওয়ার্ড দিন', 'Set backup password');
  String get changeBackupPassword => _t('পাসওয়ার্ড বদলান', 'Change password');
  String get currentBackupPassword => _t('বর্তমান পাসওয়ার্ড', 'Current password');
  String get newBackupPassword => _t('নতুন পাসওয়ার্ড (কমপক্ষে ৮ অক্ষর)', 'New password (at least 8 characters)');
  String get backupPasswordWarning => _t(
    'এই পাসওয়ার্ড হারালে কেউ ব্যাকআপ খুলতে পারবে না, আমরাও না। লিখে নিরাপদে রাখুন।',
    'If you lose this password, nobody can open the backups, not even us. Write it down and keep it safe.',
  );
  String get passwordIsSet => _t('দেওয়া আছে', 'Set');
  String get passwordNotSet => _t('দেওয়া হয়নি', 'Not set');
  String get autoBackup => _t('স্বয়ংক্রিয় ব্যাকআপ', 'Automatic backup');
  String get backupFrequency => _t('কত দিন পরপর', 'How often');
  String get backupNow => _t('এখনই ব্যাকআপ নিন', 'Back up now');
  String get nextBackup => _t('পরের ব্যাকআপ', 'Next backup');
  String get never => _t('কখনো না', 'Never');
  String get driveStorage => _t('ড্রাইভের জায়গা', 'Drive storage');
  String get backupHistory => _t('ব্যাকআপের ইতিহাস', 'Backup history');
  String get noBackupsYet => _t('এখনো কোনো ব্যাকআপ নেই', 'No backups yet');
  String get restoreBackup => _t('ব্যাকআপ থেকে ফেরত আনুন', 'Restore from backup');
  String get restoreBody => _t(
    'শুধু যে রেকর্ড নেই সেগুলো যোগ হবে। কোনো রেকর্ড বদলাবে বা মুছবে না।',
    'Only missing records are added. Nothing here is changed or deleted.',
  );
  String get chooseBackup => _t('ব্যাকআপ বাছুন', 'Choose a backup');
  String get otherShopBackup => _t('অন্য দোকানের', 'Another shop');
  String get checkBackup => _t('যাচাই করুন', 'Check');
  String get restoreNow => _t('ফেরত আনুন', 'Restore');
  String get restored => _t('ব্যাকআপ থেকে তথ্য ফেরত এসেছে', 'Records restored from the backup');
  String restorePreview(int add, int same, int conflict) => _t(
    'নতুন যোগ হবে: $add, আগে থেকেই আছে: $same, অমিল: $conflict',
    'To add: $add, already here: $same, different: $conflict',
  );
  String backupStatusText(String status) => switch (status) {
    'queued' => _t('অপেক্ষায়', 'Waiting'),
    'running' => _t('চলছে', 'Running'),
    'succeeded' => _t('সফল', 'Done'),
    'skipped' => _t('নতুন কিছু নেই', 'Nothing new'),
    'failed' => _t('ব্যর্থ', 'Failed'),
    'connected' => _t('যুক্ত', 'Connected'),
    'pending' => _t('সম্মতির অপেক্ষায়', 'Waiting for Google'),
    'revoked' => _t('অনুমতি বাতিল, আবার যুক্ত করুন', 'Access revoked, connect again'),
    'error' => _t('সমস্যা, আবার যুক্ত করুন', 'Problem, connect again'),
    _ => _t('যুক্ত নেই', 'Not connected'),
  };
  String backupStage(String stage) => switch (stage) {
    'preparing' => _t('প্রস্তুতি', 'Preparing'),
    'collecting' => _t('তথ্য সংগ্রহ', 'Collecting records'),
    'encrypting' => _t('এনক্রিপ্ট করা হচ্ছে', 'Encrypting'),
    'uploading' => _t('আপলোড হচ্ছে', 'Uploading'),
    'verifying' => _t('যাচাই হচ্ছে', 'Verifying'),
    _ => '',
  };
  String backupKind(String kind) =>
      kind == 'full' ? _t('সম্পূর্ণ', 'Full') : _t('শুধু পরিবর্তন', 'Changes only');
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

  // Figma screen copy
  String timeGreeting(DateTime now) => now.hour < 12
      ? _t('শুভ সকাল', 'Good morning')
      : now.hour < 17
      ? _t('শুভ দুপুর', 'Good afternoon')
      : _t('শুভ সন্ধ্যা', 'Good evening');
  String relativeDay(DateTime when, DateTime now) {
    final days = DateTime(
      now.year,
      now.month,
      now.day,
    ).difference(DateTime(when.year, when.month, when.day)).inDays;
    return switch (days) {
      <= 0 => _t('আজ', 'Today'),
      1 => _t('গতকাল', 'Yesterday'),
      _ => _t('$days দিন আগে', '$days days ago'),
    };
  }

  String get deactivate => _t('ডিঅ্যাক্টিভেট করুন', 'Deactivate');
  String get activate => _t('সক্রিয় করুন', 'Activate');
  String get deactivateTitle =>
      _t('অ্যাকাউন্ট ডিঅ্যাক্টিভেট করবেন?', 'Deactivate this account?');
  String get deactivateBody => _t(
    'ডিঅ্যাক্টিভেট করলে এই কাস্টমারের তথ্য ও লেনদেন আর সক্রিয় তালিকায় দেখা যাবে না। আপনি কি নিশ্চিত?',
    'Their details and transactions will no longer show in the active list. Are you sure?',
  );
  String get confirmAction => _t('নিশ্চিত করুন', 'Confirm');
  String get deactivated =>
      _t('অ্যাকাউন্ট ডিঅ্যাক্টিভেট হয়েছে', 'Account deactivated');
  String get deactivateNeedsZeroDue => _t(
    'বকেয়া শূন্য হলে তবেই ডিঅ্যাক্টিভেট করা যাবে।',
    'Clear the due before deactivating.',
  );
  String reminderMessage(String name, String amount) => _t(
    'প্রিয় $name, আপনার বকেয়া $amount। সুবিধামতো সময়ে পরিশোধ করুন। ধন্যবাদ।',
    'Dear $name, your due is $amount. Please pay at your convenience. Thank you.',
  );
  String get reminderSent => _t(
    'তাগাদা কাস্টমারের অ্যাপে পাঠানো হয়েছে',
    'Reminder sent to the customer\'s app',
  );
  String get reminderWaiting => _t(
    'তাগাদা রাখা হয়েছে; কাস্টমার এই নম্বরে অ্যাপ খুললে দেখবেন। বার্তাটি কপিও হয়েছে — চাইলে SMS করুন',
    'Reminder saved; the customer sees it once they open the app with this number. The text is also copied for SMS',
  );
  String reminderFrom(String shop) =>
      _t('$shop থেকে বকেয়ার তাগাদা', 'Due reminder from $shop');
  String reminderBody(String amount, String when) => _t(
    'বকেয়া $amount। সুবিধামতো সময়ে পরিশোধ করুন। ($when)',
    'Due $amount. Please pay at your convenience. ($when)',
  );
  String get reminderCopied => _t(
    'তাগাদার বার্তা কপি হয়েছে — SMS বা WhatsApp-এ পেস্ট করে পাঠান',
    'Reminder copied — paste it into SMS or WhatsApp',
  );
  String get supplierDetails => _t('সাপ্লায়ার বিস্তারিত', 'Supplier details');
  String get ledgerSummary => _t('লেজার সারাংশ', 'Ledger summary');
  String get payableNow => _t('এখন পরিশোধযোগ্য', 'Payable now');
  String get cancelAction => _t('বাতিল করুন', 'Cancel');
  String get saveCustomer => _t('কাস্টমার সংরক্ষণ করুন', 'Save customer');
  String get saveSupplier => _t('সাপ্লায়ার সংরক্ষণ করুন', 'Save supplier');
  String get mobileNumber => _t('মোবাইল নম্বর', 'Mobile number');
  String get addressOptional => _t('ঠিকানা (ঐচ্ছিক)', 'Address (optional)');
  String get accountStart => _t('হিসাবের শুরু', 'Opening balance');
  String get openingDueNote => _t(
    'এখানে শুধু আগের বকেয়া লিখুন। নতুন লেনদেন যোগ করলে বাকি নিজে থেকেই আপডেট হবে।',
    'Enter only the old due here. New transactions update the due automatically.',
  );
  String get openingDueLabel => _t('শুরুর বাকি', 'Opening due');
  String get namePlaceholder => _t('যেমন রহিম মিয়া', 'e.g. Rahim Mia');
  String get addressPlaceholder =>
      _t('দোকান বা বাসার ঠিকানা লিখুন', 'Shop or home address');
  String get yourItems => _t('আপনার মালের তালিকা', 'Your items');
  String buySell(String buy, String sell) =>
      _t('কেনা $buy · বিক্রি $sell', 'Buy $buy · Sell $sell');
  String profitPer(String amount, String unit) =>
      _t('লাভ $amount প্রতি $unit', 'Profit $amount per $unit');
  String get low => _t('কম', 'Low');
  String todaySalesSummary(int count, String total) => _t(
    'আজ $countটি বিক্রি • মোট $total',
    '$count sales today • total $total',
  );
  String get priceChangeTitle => _t('দাম পরিবর্তন', 'Change prices');
  String get priceChangeHint => _t(
    'যে পণ্যের দাম বদলাতে চান, তার পাশে "দাম বদলান" চাপুন।',
    'Tap "Change price" next to the product you want to update.',
  );
  String get changePrice => _t('দাম বদলান', 'Change price');
  String get fixHighlightedFields =>
      _t('লাল চিহ্নিত ঘরগুলো ঠিক করুন', 'Fix the fields marked in red');
  String inStockNow(String qty) =>
      _t('এখন স্টকে আছে: $qty', 'In stock now: $qty');
  String currentPricePer(String unit) =>
      _t('এখনকার দাম (প্রতি $unit)', 'Current price (per $unit)');
  String get buyPrice => _t('কেনা দাম', 'Buy price');
  String get sellPrice => _t('বিক্রির দাম', 'Sell price');
  String get enterNewPrice => _t('নতুন দাম লিখুন', 'Enter new price');
  String newBuyPricePer(String unit) =>
      _t('নতুন কেনা দাম (প্রতি $unit)', 'New buy price (per $unit)');
  String newSellPricePer(String unit) =>
      _t('নতুন বিক্রির দাম (প্রতি $unit)', 'New sell price (per $unit)');
  String profitPreview(String unit, String amount) => _t(
    'প্রতি $unit-এ আপনার লাভ হবে $amount',
    'You will make $amount per $unit',
  );
  String get lossWarning => _t(
    'বিক্রয় মূল্য থেকে ক্রয় মূল্য বেশি হলে লাভ হবে না — খেয়াল রাখুন',
    'If the buy price is above the sell price you make no profit — take care',
  );
  String get priceUpdated => _t('দাম আপডেট হয়েছে', 'Price updated');
  String get priceUpdatedTitle => _t('দাম আপডেট', 'Price update');
  String get priceUpdatedBody => _t(
    'নতুন দাম এখন থেকে বিক্রি ও লাভের হিসাবে ব্যবহার হবে।',
    'The new price is used for sales and profit from now on.',
  );
  String get changeMorePrices =>
      _t('আরও পণ্যের দাম বদলান', 'Change more prices');
  String get backToStock => _t('স্টকে ফিরে যান', 'Back to stock');
  String get addNewProduct => _t('নতুন পণ্য যোগ করুন', 'Add new product');
  String get productNameHint => _t('যেমনঃ মিনিকেট চাল', 'e.g. Miniket rice');
  String get quantityLabel => _t('পরিমাণ', 'Quantity');
  String purchasePricePer(String unit) =>
      _t('ক্রয় মূল্য (প্রতি $unit)', 'Purchase price (per $unit)');
  String sellingPricePer(String unit) =>
      _t('বিক্রয় মূল্য (প্রতি $unit)', 'Selling price (per $unit)');
  String newCustomerWillBeAdded(String name) =>
      _t('নতুন গ্রাহক যোগ হবে: $name', 'New customer will be added: $name');
  String newSupplierWillBeAdded(String name) =>
      _t('নতুন সাপ্লায়ার যোগ হবে: $name', 'New supplier will be added: $name');
  String unitMismatch(String stockUnit, String unit) => _t(
    'এই পণ্য $stockUnit-এ গোনা হয়; $unit থেকে বদলানো যায় না',
    'This product is counted in $stockUnit; $unit cannot be converted',
  );
  String itemsInBill(int n) => _t('বিলে $n টি পণ্য', '$n products in the bill');
  String newWillBeAdded(String name) =>
      _t('নতুন: $name (যোগ হবে)', 'New: $name (will be added)');
  String newProductWillBeAdded(String name) =>
      _t('নতুন পণ্য যোগ হবে: $name', 'New product will be added: $name');
  List<String> get unitChoices => isBn
      ? const ['বস্তা', 'কেজি', 'লিটার', 'পিস']
      : const ['sack', 'kg', 'litre', 'piece'];
  String get speechUnclear =>
      _t('কথা স্পষ্ট শোনা যায়নি', 'Could not hear clearly');
  String get speechUnclearBody => _t(
    'মাইক চেপে লেনদেনের কথাটি আবার বলুন।',
    'Tap the mic and say the transaction again.',
  );
  String get nothingSaved => _t('কোনো লেনদেন সেভ হয়নি', 'Nothing was saved');
  String get nothingSavedBody => _t(
    'অস্পষ্ট কথার ভিত্তিতে খাতায় কিছু যোগ করা হয়নি।',
    'Nothing was added to the khata from unclear speech.',
  );
  String get speakTipsTitle =>
      _t('স্পষ্টভাবে বলার পরামর্শ', 'Tips for speaking clearly');
  String get speakTips => _t(
    '• শান্ত জায়গায়, মাইকের কাছে কথা বলুন।\n• কাস্টমার, পণ্য ও পরিমাণ ধীরে বলুন।\n• নগদ কত দিলেন, তা পরিষ্কার করে বলুন।',
    '• Speak close to the mic in a quiet place.\n• Say customer, product and quantity slowly.\n• Say clearly how much cash was paid.',
  );
  String get orType => _t('অথবা লিখে দিন', 'Or type it');
  String youSaid(int percent) =>
      _t('আপনি বলেছেন (এআই নিশ্চিত $percent%)', 'You said (AI $percent% sure)');
  String get aiNotSure =>
      _t('এআই নিশ্চিতভাবে বুঝতে পারেনি', 'The AI is not sure');
  String get aiNotSureBody => _t(
    'লেনদেন সেভ হয়নি। আবার বলুন অথবা নিজে তথ্য ঠিক করুন।',
    'Nothing is saved. Say it again or correct the details yourself.',
  );
  String get productNotFound =>
      _t('পণ্যটি খুঁজে পাওয়া যায়নি', 'Product not found');
  String get customerNotFound =>
      _t('কাস্টমারকে খুঁজে পাওয়া যায়নি', 'Customer not found');
  String get notSavedPick => _t(
    'লেনদেন সেভ হয়নি। তালিকা থেকে সঠিকটি বেছে নিন অথবা আবার বলুন।',
    'Nothing is saved. Pick the right one from the list or say it again.',
  );
  String get chooseRightCustomer =>
      _t('সঠিক কাস্টমার বেছে নিন', 'Choose the right customer');

  /// Invoice OCR findings (backend `InvoiceOut.warnings`).
  String ocrWarning(String code) => switch (code) {
    'lines_total_mismatch' => _t(
      'পণ্যের দামের যোগফল চালানের মোটের সাথে মেলেনি। প্রতিটি লাইন মিলিয়ে দেখুন।',
      'The item lines do not add up to the invoice total. Check each line.',
    ),
    'line_arithmetic_mismatch' => _t(
      'কোনো লাইনে পরিমাণ × দর ≠ মোট, তাই সেটি বাদ পড়েছে। নিজে যোগ করুন।',
      'A line where quantity × rate ≠ amount was left out. Add it yourself.',
    ),
    'only_subtotal_found' => _t(
      'শুধু উপমোট পাওয়া গেছে, সর্বমোট নয়। ভ্যাট/ছাড় দেখে মোট দিন।',
      'Only a subtotal was found, not the grand total. Check VAT/discount.',
    ),
    'paid_exceeds_total' => _t(
      'জমা টাকা মোটের চেয়ে বেশি দেখা যাচ্ছে।',
      'The paid amount is more than the total.',
    ),
    'due_mismatch' => _t(
      'জমা + বাকি চালানের মোটের সমান নয়।',
      'Paid plus due does not equal the total.',
    ),
    'lines_from_ai' => _t(
      'পণ্যের লাইনগুলো এআই পড়েছে। প্রতিটি সংখ্যা চালানের সাথে মিলিয়ে নিন।',
      'The item lines were read by AI. Check every number against the invoice.',
    ),
    'date_from_ai' => _t(
      'তারিখটি এআই পড়েছে। চালানের তারিখ মিলিয়ে নিন।',
      'The date was read by AI. Check it against the invoice.',
    ),
    'ai_value_not_in_document' => _t(
      'এআই এমন কিছু মান দিয়েছে যা চালানে নেই; সেগুলো বাদ দেওয়া হয়েছে।',
      'AI suggested values not printed on the invoice; they were left out.',
    ),
    'duplicate_file' => _t(
      'এই একই ফাইল আগে আপলোড হয়েছে। দুবার হিসাব করবেন না।',
      'This exact file was uploaded before. Do not record it twice.',
    ),
    'duplicate_invoice_number' => _t(
      'এই চালান নম্বর আগেই হিসাবে আছে। আবার তুলছেন কি না নিশ্চিত হোন।',
      'This invoice number is already recorded. Make sure this is not a repeat.',
    ),
    'uncertain_value' => _t(
      'কিছু সংখ্যা পরিষ্কার পড়া যায়নি; সেগুলো খালি রাখা হয়েছে। কাগজ দেখে বসান।',
      'Some numbers were unclear and were left empty. Enter them from the paper.',
    ),
    'read_by_vision_ai' => _t(
      'লেখা হাতে লেখা/অস্পষ্ট, তাই স্থানীয় এআই পড়েছে। প্রতিটি মান মিলিয়ে নিন।',
      'Handwritten or unclear page read by the local AI. Check every value.',
    ),
    'image_blurry' => _t(
      'ছবি ঝাপসা। ভুল পড়া হতে পারে।',
      'The photo is blurry; values may be misread.',
    ),
    'image_too_dark' => _t(
      'ছবি অন্ধকার। ভুল পড়া হতে পারে।',
      'The photo is dark; values may be misread.',
    ),
    'image_too_small' => _t(
      'ছবি খুব ছোট। ভুল পড়া হতে পারে।',
      'The photo is small; values may be misread.',
    ),
    'image_low_contrast' || 'image_blank' => _t(
      'ছবির লেখা ফিকে। ভুল পড়া হতে পারে।',
      'The text in the photo is faint; values may be misread.',
    ),
    'grand_total_mismatch' => _t(
      'উপমোট − ছাড় + ভ্যাট + চার্জ চালানের সর্বমোটের সমান নয়।',
      'Subtotal − discount + VAT + charges does not equal the grand total.',
    ),
    'rate_not_amount' => _t(
      'ছাড়/ভ্যাট শতাংশে লেখা, টাকার অঙ্ক নেই। নিজে হিসাব করে বসান।',
      'Discount/VAT is a percentage with no amount. Work it out yourself.',
    ),
    'previous_balance_on_memo' => _t(
      'চালানে আগের বাকি লেখা আছে। এটি এই কেনার অংশ নয়।',
      'The memo shows an earlier balance. It is not part of this purchase.',
    ),
    'due_includes_previous_balance' => _t(
      'লেখা বাকির মধ্যে আগের বাকিও ধরা আছে।',
      'The printed due includes the earlier balance.',
    ),
    'mixed_payment_methods' => _t(
      'একাধিক পেমেন্ট মাধ্যম লেখা। প্রতিটি আলাদা করে লিখুন।',
      'Several payment methods are printed. Record each one separately.',
    ),
    'foreign_currency' => _t(
      'অন্য দেশের মুদ্রা লেখা। টাকায় রূপান্তর না করে হিসাবে তুলবেন না।',
      'A foreign currency is printed. Convert to taka before recording.',
    ),
    'multiple_documents' => _t(
      'ছবিতে একাধিক চালান মনে হচ্ছে। প্রতিটির আলাদা ছবি দিন।',
      'This image seems to hold several memos. Upload each one separately.',
    ),
    'duplicate_payment_reference' => _t(
      'এই লেনদেন নম্বর (TrxID/রেফারেন্স) আগের এক চালানে আছে।',
      'This payment reference (TrxID) appears on an earlier memo.',
    ),
    'low_confidence_field' => _t(
      'কিছু ঘর অস্পষ্ট পড়া হয়েছে (⚠ চিহ্ন)। কাগজে মিলিয়ে নিন।',
      'Some fields were read unclearly (⚠ mark). Check them on the page.',
    ),
    'payment_promised_not_paid' => _t(
      'আপনি টাকা দেওয়ার কথা বলেছেন, দেননি — জমা হিসেবে ধরা হয়নি।',
      'You said you will pay later; it was not counted as paid.',
    ),
    'total_from_voice_only' => _t(
      'মোট শুধু আপনার কথা থেকে, কাগজে নেই।',
      'The total comes only from your words, not the paper.',
    ),
    _ => _t('চালানের তথ্য মিলিয়ে দেখুন।', 'Check the invoice details.'),
  };
  String spokenDate(String day) => _t(
    'লেনদেনের তারিখ: $day (আপনার কথা থেকে)',
    'Transaction date: $day (from your words)',
  );
  String sameNameCustomers(int n) => _t(
    'একই নামে $n জন কাস্টমার আছেন। আইডি ও মোবাইল নম্বর মিলিয়ে একজন বেছে নিন।',
    '$n customers share this name. Match the ID and mobile to pick one.',
  );
  String get fixYourself => _t('নিজে ঠিক করুন', 'Fix it yourself');
  String get reverify => _t('পুনরায় যাচাই করুন', 'Re-verify text');
  String get type => _t('ধরন', 'Type');
  String get cashPaid => _t('নগদ পরিশোধ', 'Cash paid');
  String get transactionHistoryTitle =>
      _t('লেনদেনের ইতিহাস', 'Transaction history');
  String get transactionDetails =>
      _t('লেনদেনের বিস্তারিত', 'Transaction details');
  String get last7Days => _t('গত ৭ দিন', 'Last 7 days');
  String get todayShort => _t('আজ', 'Today');
  String countItems(int n) => _t('$nটি', '$n');
  String itemsCount(int n) => _t('$nটি পণ্য', '$n items');
  String get viewDetails => _t('বিস্তারিত দেখুন', 'View details');
  String get cashSale => _t('নগদ বিক্রি', 'Cash sale');
  String get fullyPaid => _t('সম্পূর্ণ পরিশোধিত', 'Fully paid');
  String get partlyPaid => _t('আংশিক পরিশোধিত', 'Partly paid');
  String get unpaid => _t('অপরিশোধিত', 'Unpaid');
  String dueAmount(String amount) => _t('বাকি $amount', 'Due $amount');
  String get allShown => _t(
    'এই সময়ের সব লেনদেন দেখানো হয়েছে',
    'All transactions for this period are shown',
  );
  String transactionNo(String id) =>
      _t('লেনদেন নং: $id', 'Transaction no: $id');
  String get customerAccountTxn =>
      _t('কাস্টমার অ্যাকাউন্টের লেনদেন', 'Customer account transaction');
  String get generalTransaction => _t('সাধারণ লেনদেন', 'General transaction');
  String get generalTransactionBody => _t(
    'কাস্টমার অ্যাকাউন্ট নেই। কোনো ব্যক্তির নাম সংরক্ষণ করা হয়নি।',
    'No customer account. No person was recorded.',
  );
  String get productDetailsTitle => _t('পণ্যের বিবরণ', 'Items');
  String get paymentBreakdown => _t('পরিশোধের হিসাব', 'Payment breakdown');
  String get totalPrice => _t('মোট মূল্য', 'Total price');
  String get thisTxnDue => _t('এই লেনদেনের বাকি', 'Due on this transaction');
  String get dueAddedToKhata =>
      _t('বাকি খাতায় যোগ হয়েছে।', 'The due was added to the khata.');
  String get paidInFull =>
      _t('সম্পূর্ণ টাকা গ্রহণ করা হয়েছে।', 'The full amount was received.');
  String get currentKhataDue =>
      _t('খাতায় বর্তমান মোট বাকি', 'Current total due in khata');
  String get backToHistory =>
      _t('লেনদেনের ইতিহাসে ফিরুন', 'Back to transaction history');
  String get cancelled => _t('বাতিল', 'Cancelled');
  String get newTransaction => _t('নতুন লেনদেন', 'New transaction');
  String get verifyAction => _t('যাচাই করুন', 'Review');
  String get transactionSaved =>
      _t('লেনদেন সংরক্ষিত হয়েছে', 'Transaction saved');
  String get ownerRole => _t('মালিক', 'Owner');
  String get employeeRole => _t('কর্মচারী', 'Employee');
  String get customerRole => _t('কাস্টমার', 'Customer');
  String get forgotReset =>
      _t('পাসওয়ার্ড ভুলে গেছেন? রিসেট করুন', 'Forgot password? Reset it');
  String get employeeJoinNote => _t(
    'কর্মচারী? মালিকের দেওয়া শপ কোড দিয়ে যোগ দিন',
    'Employee? Join with the shop code from your owner',
  );
  String get alreadyHaveAccount => _t(
    'ইতিমধ্যে অ্যাকাউন্ট আছে? লগইন করুন',
    'Already have an account? Log in',
  );
  String get welcomeBack => _t('হিসাব এআই', 'HishabAI');
  String get signInSubtitle => _t(
    'আপনার হিসাব এআই অ্যাকাউন্টে লগইন করুন',
    'Sign in to continue to your HishabAI account',
  );
  String get signIn => _t('লগইন করুন', 'Sign in');
  String get noAccountCreate =>
      _t('অ্যাকাউন্ট নেই? নতুন অ্যাকাউন্ট খুলুন', "Don't have an account? Create one");
  String get createAccountTitle =>
      _t('আপনার অ্যাকাউন্ট খুলুন', 'Create your account');
  String get createAccountSubtitle => _t(
    'হিসাব এআই দিয়ে আপনার ব্যবসা বা লেনদেন সহজে সামলান',
    'Join HishabAI and manage your business or transactions intelligently',
  );
  String get selectAccountType =>
      _t('অ্যাকাউন্টের ধরন বেছে নিন', 'Select your account type');
  String get shopKeeperRole => _t('দোকানদার', 'Shop Keeper');
  String get merchantRole => _t('সাপ্লায়ার / মার্চেন্ট', 'Supplier / Merchant');
  String get customerRoleDesc => _t(
    'আপনার কেনাকাটা, লেনদেন, পরিশোধ ও যুক্ত দোকান দেখুন',
    'Manage your purchases, transactions, payment records and connected shops',
  );
  String get shopKeeperRoleDesc => _t(
    'দোকান, স্টক, বিক্রি, কেনা, কাস্টমার ও ব্যবসার হিসাব সামলান',
    'Manage your shop, inventory, sales, purchases, customers and business finances',
  );
  String get merchantRoleDesc => _t(
    'যে দোকানগুলো আপনার কাছ থেকে মাল কেনে, তাদের কেনা, পরিশোধ ও আপনার পাওনা দেখুন',
    'See what shops bought from you, what they paid and what they still owe you',
  );
  String get chooseAccountType =>
      _t('অ্যাকাউন্টের ধরন বেছে নিন', 'Choose an account type');
  String get custom => _t('কাস্টম', 'Custom');
  String profitLossSummary(String period) =>
      _t('লাভ-ক্ষতি সারাংশ ($period)', 'Profit & loss ($period)');
  String get salesRevenue => _t('বিক্রয়', 'Sales');
  String get goodsCost => _t('পণ্যের খরচ', 'Cost of goods');
  String get otherExpenses => _t('অন্যান্য খরচ', 'Other expenses');
  String get frameHint => _t(
    'চালানটি ফ্রেমের ভেতরে রাখুন, আলো ভালো রাখুন',
    'Keep the invoice inside the frame, in good light',
  );
  String get readingInvoiceTitle => _t('চালান পড়ছি', 'Reading invoice');
  String get aiReadingInvoice =>
      _t('AI আপনার চালান পড়ছে…', 'AI is reading your invoice…');
  String get aiReadingWait => _t(
    'একটু অপেক্ষা করুন — চালান থেকে আইটেম ও দাম আলাদা করা হচ্ছে',
    'Please wait — items and prices are being separated',
  );
  String get stepPhotoReceived => _t('ছবি পাওয়া গেছে', 'Photo received');
  String get stepReadingText => _t('লেখা পড়া হচ্ছে…', 'Reading the text…');
  String get stepMatching =>
      _t('আইটেম ও দাম মেলানো হবে', 'Items and prices will be matched');
  String aiReadThis(int percent) => _t(
    'AI এই তথ্য পড়েছে (নিশ্চিত $percent%)। ভুল থাকলে ঠিক করে নিন।',
    'AI read this ($percent% sure). Correct anything that is wrong.',
  );
  String productNumber(int n) => _t('পণ্য $n', 'Item $n');
  String get addItem => _t('+ আইটেম যোগ করুন', '+ Add item');
  String get confirmToStock =>
      _t('নিশ্চিত করে স্টকে যোগ করুন', 'Confirm and add to stock');
  // Customer memo (sale) mode of the scan review.
  String get confirmSale => _t(
    'বিক্রি নিশ্চিত করুন (স্টক থেকে বাদ)',
    'Confirm sale (take from stock)',
  );
  String get confirmSaleNote => _t(
    'নিশ্চিত করলে স্টক কমবে ও কাস্টমারের বাকি খাতায় যোগ হবে',
    'Confirming takes the items from stock and adds any due to the customer\'s khata',
  );
  String get chooseCustomer => _t(
    'কাস্টমার বাছুন, অথবা পুরো টাকা পেলে সাধারণ বিক্রি',
    'Choose a customer, or walk-in if fully paid',
  );
  String get unitPrice => _t('দর (মেমোর দাম)', 'Price (as on the memo)');
  String addCustomerNamed(String name) =>
      _t('+ "$name" কাস্টমার যোগ করুন', '+ Add customer "$name"');
  String notEnoughStock(String qty) => _t(
    'স্টকে মাত্র $qty আছে, বিক্রি হবে না',
    'Only $qty in stock: the sale will be refused',
  );
  String memoOldBalance(String memo, String khata) => _t(
    'মেমোতে আগের বাকি $memo, খাতায় বাকি $khata। আগের বাকি আবার যোগ হবে না।',
    'Memo shows an old balance of $memo; the khata says $khata. The old balance is not added again.',
  );
  String get customerFromPhone => _t(
    'মোবাইল নম্বর মিলেছে, নাম মিলিয়ে দেখুন',
    'Matched by mobile number: check the name',
  );
  String get confirmUpdatesNote => _t(
    'নিশ্চিত করলে স্টক ও সাপ্লায়ারের পাওনা আপডেট হবে',
    'Confirming updates stock and the supplier balance',
  );
  String get invoiceInfo => _t('চালানের তথ্য', 'Invoice details');
  String get recentTransactions =>
      _t('সাম্প্রতিক লেনদেন', 'Recent transactions');
  String get voiceEntry => _t('ভয়েস এন্ট্রি', 'Voice entry');
  String get manualEntry => _t('ম্যানুয়াল এন্ট্রি', 'Manual entry');
  String get viewTransactions => _t('লেনদেন দেখুন', 'View transactions');
  String get aiTipBody => _t(
    'বিক্রি, বাকি ও ক্যাশের ভিত্তিতে পরামর্শ দেখুন',
    'See tips based on sales, dues and cash',
  );
  String get lastTransaction => _t('শেষ লেনদেন', 'Last transaction');
  String get addNewCustomer => _t('নতুন কাস্টমার যোগ করুন', 'Add new customer');
  String get addNewSupplier =>
      _t('নতুন সাপ্লায়ার যোগ করুন', 'Add new supplier');
  String get customerKhata => _t('কাস্টমার খাতা', 'Customer khata');
  String get supplierKhata => _t('সাপ্লায়ার খাতা', 'Supplier khata');
  String get searchNameOrMobile =>
      _t('নাম বা মোবাইল দিয়ে খুঁজুন', 'Search by name or mobile');
  String get totalOutstanding => _t('মোট বকেয়া', 'Total outstanding');
  String get totalTransacted => _t('মোট লেনদেন', 'Total transactions');
  String get totalPaid => _t('পরিশোধ', 'Paid');
  String get takePayment => _t('পেমেন্ট নিন', 'Take payment');
  String get sendReminder => _t('তাগাদা পাঠান', 'Send reminder');
  String get transactionHistory => _t('লেনদেনের ইতিহাস', 'Transaction history');
  String get stockTitle => _t('স্টক (মজুদ মাল)', 'Stock');
  String get searchProduct =>
      _t('পণ্যের নাম দিয়ে খুঁজুন', 'Search by product name');
  String get newProduct => _t('নতুন পণ্য যোগ', 'Add product');
  String get updatePrices => _t('দাম পরিবর্তন করুন', 'Update prices');
  String get unsold => _t('অবিক্রীত', 'Unsold');
  String get all => _t('সব', 'All');
  String get byCategory => _t('ক্যাটাগরি অনুযায়ী দেখুন', 'Browse by category');
  String productCount(int n) => _t('$nটি পণ্য', '$n products');
  String get recentSales => _t('সাম্প্রতিক বিক্রি', 'Recent sales');
  String lowStockTitle(String name) =>
      _t('$name প্রায় শেষ', '$name is running out');
  String lowStockBody(String qty) =>
      _t('আছে মাত্র $qty। এখনই কিনে রাখুন।', 'Only $qty left. Restock soon.');
  String deadStockTitle(String name) =>
      _t('$name বিক্রি হচ্ছে না', '$name is not selling');
  String get deadStockBody => _t(
    'অনেক দিন বিক্রি হয়নি। নতুন কেনার আগে দেখুন।',
    'Not sold for a while. Check before buying more.',
  );
  String get offlineMode => _t('অফলাইন মোড', 'Offline mode');
  String get dataBackup => _t('ডেটা ব্যাকআপ', 'Data backup');
  String get reportsAnalytics =>
      _t('রিপোর্ট ও অ্যানালিটিক্স', 'Reports & analytics');
  String get example => _t('উদাহরণ', 'Example');
  String get voiceExample => _t(
    '“রহিম ভাই ২ বস্তা মিনিকেট চাল নিলেন, নগদ দিলেন ৫০০ টাকা।”',
    '“Rahim took 2 sacks of rice and paid 500 taka cash.”',
  );
  String get pressMicSpeak =>
      _t('মাইক চেপে বাংলায় বলুন', 'Tap the mic and speak in Bangla');
  String get listeningSpeak => _t('শুনছি… বলুন', 'Listening… speak now');
  String get processingDots => _t('প্রক্রিয়া করা হচ্ছে…', 'Processing…');
  String get voiceRules => _t('ভয়েস এন্ট্রির নিয়ম', 'Voice entry rules');
  String get voiceRule1 => _t(
    'অস্পষ্ট হলে আবার বলতে বলা হবে।',
    'If the voice is unclear, you will be asked to say it again',
  );
  String get voiceRule2 => _t(
    'এআই নিশ্চিত না হলে লেনদেন সেভ হবে না।',
    'If the AI is not sure, the transaction is not saved',
  );
  String get voiceRule3 => _t(
    'পণ্য বা গ্রাহক ভুল হলে সতর্ক করা হবে।',
    'If the product or customer is wrong, you will be warned',
  );

  // Wording of the phone designs (2026-12).
  String get customerAccount => _t('কাস্টমারের হিসাব', 'Customer account');
  String get newCustomer => _t('নতুন কাস্টমার', 'New customer');
  String get customerAdded => _t('কাস্টমার যোগ হয়েছে', 'Customer added');
  String get noCustomersYet => _t('এখনো কোনো কাস্টমার নেই', 'No customers yet');
  String get noCustomersBody => _t(
    'বাকির হিসাব রাখতে কাস্টমার যোগ করুন।',
    'Add a customer to keep track of dues.',
  );
  String customerCount(int n) => _t('$n জন কাস্টমার', '$n customers');
  String get viewAccount => _t('হিসাব দেখুন', 'View account');
  String lastTransactionOn(String day) =>
      _t('শেষ লেনদেন $day', 'Last transaction $day');
  String get selectCustomer =>
      _t('কাস্টমার নির্বাচন করুন', 'Select a customer');
  String get selectSupplier =>
      _t('সাপ্লায়ার নির্বাচন করুন', 'Select a supplier');
  String get selectProduct => _t('পণ্য নির্বাচন করুন', 'Select a product');
  String get noSupplier => _t('কোনো সাপ্লায়ার নয়', 'No supplier');
  String get expenseAmount => _t('খরচের পরিমাণ', 'Expense amount');
  String get expenseCategoryHint =>
      _t('খরচের খাত লিখুন', 'Write the expense category');
  String get noteHint => _t('নোট লিখুন', 'Write a note');
  String get referenceHint => _t('রেফারেন্স লিখুন', 'Write a reference');
  String get fullAmount => _t('পুরো টাকা', 'Full amount');
  String get dueAfterPayment => _t('পেমেন্টের পর বাকি', 'Due after payment');
  String get productPhoto => _t('পণ্যের ছবি', 'Product photo');
  String get fromGallery => _t('গ্যালারি থেকে নিন', 'Choose from gallery');
  String get removePhoto => _t('ছবি সরান', 'Remove photo');
  String get productList => _t('পণ্যের তালিকা', 'Product list');
  String get buyShort => _t('কেনা', 'Buy');
  String get sellShort => _t('বিক্রি', 'Sell');
  String get topProductToday =>
      _t('আজকের সর্বাধিক বিক্রীত পণ্য', "Today's best seller");
  String get noSalesToday => _t('আজ কোনো বিক্রি হয়নি।', 'No sales today.');
  String outOfStockTitle(String name) =>
      _t('$name: স্টক শেষ', '$name is out of stock');
  String stockLeft(String qty) => _t('মজুত $qty', 'In stock: $qty');
  String get chooseCategory => _t('আগের ক্যাটাগরি', 'Existing categories');
  String get categoryHint => _t('যেমন: চাল', 'e.g. Rice');
  String get scanProductPhotoError =>
      _t('ছবি নেওয়া যায়নি।', 'Could not get the photo.');
  String get addStock => _t('স্টক যোগ করুন', 'Add stock');
  String get showBalance => _t('টাকা দেখান', 'Show amounts');
  String get hideBalance => _t('টাকা লুকান', 'Hide amounts');
  String stepsLeft(int n) => _t('$nটি ধাপ বাকি', '$n steps left');
  String get noTransactionsYet =>
      _t('এখনো কোনো লেনদেন নেই।', 'No transactions yet.');
  String get writeHere =>
      _t('এখানে লেনদেন লিখুন', 'Write the transaction here');
  String get nothingSavedUntilConfirm => _t(
    'আপনি নিশ্চিত না করা পর্যন্ত কিছু সেভ হবে না।',
    'Nothing is saved until you confirm.',
  );
  String get workerList => _t('কর্মীর তালিকা', 'Worker list');
  String get workerCodeHint => _t(
    'কর্মীকে এককালীন কোড দিন। তিনি নিজের পাসওয়ার্ড দিয়ে যোগ দেবেন।',
    'Give the worker a one-time code. They join with a password of their own.',
  );
  String get ownerOnlyNote => _t(
    'বাকি সমন্বয়, দোকানের সেটিংস ও কর্মী ব্যবস্থাপনা শুধু মালিকের।',
    'Due adjustments, shop settings and worker management stay with the owner.',
  );
  String get searchNameOrNumber =>
      _t('নাম বা নম্বর দিয়ে খুঁজুন', 'Search by name or number');

  // Product variants, packs and the multi-item bill.
  String get baseProduct => _t('মূল পণ্য', 'Base product');
  String get newBaseProduct => _t('নতুন মূল পণ্য', 'New base product');
  String get baseProductHint => _t('যেমন: চাল', 'e.g. Rice');
  String get variantField => _t('ধরন / উপপণ্য', 'Variant');
  String get variantHint => _t('যেমন: মিনিকেট', 'e.g. Miniket');
  String get newVariant => _t('নতুন ধরন', 'New variant');
  String get newVariantName => _t('নতুন ধরনের নাম', 'New variant name');
  String get brandOptional => _t('ব্র্যান্ড (ঐচ্ছিক)', 'Brand (optional)');
  String get brandHint => _t('ব্র্যান্ডের নাম লিখুন', 'Brand name');
  String get packSizeOptional =>
      _t('প্যাকের সাইজ (ঐচ্ছিক)', 'Pack size (optional)');
  String packHowMany(String unit) => _t('কত $unit', 'How many $unit');
  String get noPack => _t('প্যাক নেই', 'No pack');
  List<String> get packUnitChoices => isBn
      ? const ['বস্তা', 'কার্টন', 'প্যাকেট', 'বক্স', 'ডজন']
      : const ['sack', 'carton', 'packet', 'box', 'dozen'];
  String packSummary(String pack, String qty, String unit) =>
      _t('১ $pack = $qty $unit', '1 $pack = $qty $unit');
  String unitConversion(
    String qty,
    String unit,
    String base,
    String baseUnit,
    bool adds,
  ) => _t(
    '$qty $unit = $base $baseUnit · ${adds ? 'মজুদে যোগ হবে' : 'মজুদ থেকে কমবে'}',
    '$qty $unit = $base $baseUnit · ${adds ? 'added to stock' : 'taken from stock'}',
  );
  String get packWord => _t('প্যাক', 'packs');
  String get inPacksOnly => _t('বস্তা/প্যাকে আছে', 'In sacks/packs');
  String get sealedPackLabel => _t(
    'বন্ধ বস্তা/প্যাক: কয়টা আছে হিসাব রাখো',
    'Closed sack/pack: keep count of how many',
  );
  String get looseStockLabel => _t('খোলা মাল', 'Loose stock');
  String closedPacksOf(String pack) => _t('কয়টা $pack', 'How many $pack');
  String totalStockIs(String qty) => _t('মোট মজুদ: $qty', 'Total stock: $qty');
  String closedNow(String n, String pack) =>
      _t('বন্ধ $pack আছে: $n টি', 'Closed $pack in stock: $n');
  String get insightsFromYourData => _t(
    'আপনার দোকানের আসল হিসাব (সিঙ্ক করা বিক্রি, খরচ, বাকি, মজুদ) বিশ্লেষণ করে বানানো। কোনো ডেমো তথ্য নেই।',
    'Built from your shop\'s real records (synced sales, expenses, dues, stock). No demo data.',
  );
  String get insightsSyncFailed => _t(
    'সব নতুন হিসাব সার্ভারে যায়নি; পরামর্শ শেষ সিঙ্ক করা তথ্য থেকে।',
    'Not every new record reached the server; advice uses the last synced data.',
  );
  String get wholeOnly =>
      _t('এই এককে শুধু পুরো সংখ্যা চলে', 'Whole numbers only in this unit');
  String get calculatedPrice => _t(
    'এই এককের দাম ঠিক করা নেই: দাম হিসাব করে দেওয়া হয়েছে',
    'No price set for this unit: the price was calculated',
  );
  String get addOtherUnit =>
      _t('একই পণ্য অন্য এককে যোগ করুন', 'Add the same item in another unit');
  String get sameStockAs => _t('একই মজুদ', 'Same stock');
  String get unitOff => _t('বন্ধ', 'off');
  String get calculated => _t('হিসাব করা', 'calculated');
  String get soldByUnit => _t('কোন এককে কত বিক্রি', 'Sold by unit');
  String repack(String pack) => _t('খোলা মাল $pack-এ ভরুন', 'Repack into $pack');
  String get unitsAndPackaging => _t('একক ও প্যাকেজিং', 'Units & packaging');
  String get unitsAndPackagingHint =>
      _t('হালি, ডজন, ট্রে, কার্টন... নিজের একক', 'Hali, dozen, tray, carton... your own units');
  String wholeOnlyLabel(String unit) =>
      _t('$unit শুধু পুরো সংখ্যায় (অর্ধেক নয়)', '$unit in whole numbers only (no halves)');
  String get fractionAllowed => _t('ভগ্নাংশ চলে', 'Fractions allowed');
  String get notForPurchase => _t('কেনায় নয়', 'not for buying');
  String get notForSale => _t('বিক্রিতে নয়', 'not for selling');
  String get forPurchase => _t('কেনায় ব্যবহার', 'Use when buying');
  String get forSale => _t('বিক্রিতে ব্যবহার', 'Use when selling');
  String get unitActive => _t('চালু', 'Active');
  String get addUnit => _t('নতুন একক', 'Add unit');
  String get editUnit => _t('একক বদলান', 'Edit unit');
  String get displayAs => _t('মজুদ দেখাও', 'Show stock as');
  String get defaultSaleUnit => _t('বিক্রির একক', 'Default sale unit');
  String get defaultPurchaseUnit => _t('কেনার একক', 'Default purchase unit');
  String get unitNameTaken =>
      _t('এই নামে একক আগেই আছে', 'A unit with this name already exists');
  String get unitNameHint => _t('এককের নাম (Hali)', 'Unit name (Hali)');
  String get unitNameBnHint => _t('বাংলা নাম (হালি)', 'Bangla name (হালি)');
  String get unitPriceHint =>
      _t('১টির বিক্রয়মূল্য (ঐচ্ছিক)', 'Selling price of one (optional)');
  String stockAfterSale(String qty) =>
      _t('বিক্রির পর মজুদ: $qty', 'Stock after sale: $qty');
  String sealedLoose(String packs, String pack, String loose, String unit) =>
      _t(
        '$packs $pack বন্ধ + $loose $unit খোলা',
        '$packs $pack sealed + $loose $unit loose',
      );
  String get openPack => _t('প্যাকেট খুলুন', 'Open pack');
  String get journal => _t('জমা-খরচ খাতা (জার্নাল)', 'Journal (double entry)');
  String get journalNote => _t(
    'আপনার লেনদেন, পেমেন্ট ও স্টক থেকে সার্ভার নিজে হিসাব করে দেখায়; আলাদা করে কিছু লিখতে হয় না। ইন্টারনেট লাগে।',
    'Built by the server from your transactions, payments and stock; nothing extra is entered. Needs internet.',
  );
  String get trialBalance => _t('রেওয়ামিল (ট্রায়াল ব্যালান্স)', 'Trial balance');
  String get journalEntries => _t('জার্নাল এন্ট্রি', 'Journal entries');
  String get debit => _t('ডেবিট', 'Dr');
  String get credit => _t('ক্রেডিট', 'Cr');
  String get journalBalanced =>
      _t('ডেবিট = ক্রেডিট, হিসাব মিলেছে', 'Debits equal credits');
  String get journalNotBalanced =>
      _t('ডেবিট ও ক্রেডিট মেলেনি', 'Debits and credits do not match');
  String journalKind(String kind) => switch (kind) {
    'sale' => _t('বিক্রি', 'Sale'),
    'saleReturn' => _t('বিক্রি ফেরত', 'Sale return'),
    'purchase' => _t('কেনা', 'Purchase'),
    'purchaseReturn' => _t('কেনা ফেরত', 'Purchase return'),
    'expense' => _t('খরচ', 'Expense'),
    'payment' => _t('পেমেন্ট', 'Payment'),
    'opening' => _t('শুরুর হিসাব', 'Opening balance'),
    'adjustment' => _t('সমন্বয়', 'Adjustment'),
    _ => kind,
  };
  String get stockValueAtCost =>
      _t('মজুদের মূল্য (কেনা দামে)', 'Stock value (at cost)');
  String openPackHelp(String pack, String size, String unit) => _t(
    'একটি $pack খুললে $size $unit খোলা মজুদ হয়। মোট মজুদ একই থাকে, নতুন মজুদ তৈরি হয় না।',
    'Opening one $pack makes $size $unit loose stock. Total stock stays the same; no new stock is created.',
  );
  String howManyPacks(String pack, String max) => _t(
    'কয়টি $pack খুলবেন? (সর্বোচ্চ $max)',
    'How many $pack to open? (up to $max)',
  );
  String packSellingPrice(String pack) => _t(
    'প্রতি $pack বিক্রয়মূল্য (ঐচ্ছিক)',
    'Selling price per $pack (optional)',
  );
  String typedAs(String qty, String unit) =>
      _t('লেখা হয়েছিল: $qty $unit', 'Entered as: $qty $unit');
  String stockBeforeAfter(String before, String after) =>
      _t('মজুদ $before থেকে $after', 'Stock $before to $after');
  String packsChanged(String packs, String pack) =>
      _t('বন্ধ $pack: $packs', 'Sealed $pack: $packs');
  String packConversion(String pack, String qty, String unit, String total) =>
      _t(
        '১ $pack = $qty $unit · যোগ হবে $total $unit',
        '1 $pack = $qty $unit · adds $total $unit',
      );
  String get addAnotherVariant =>
      _t('আরও একটি ধরন যোগ করব', 'Add another variant after this');
  String get saveProductAction => _t('পণ্য সংরক্ষণ করুন', 'Save product');
  String buyPriceSlash(String unit) =>
      _t('ক্রয়মূল্য / $unit', 'Buy price / $unit');
  String sellPriceSlash(String unit) =>
      _t('বিক্রয়মূল্য / $unit', 'Sell price / $unit');
  String variantCount(int n) => _t('$n ধরন', '$n variants');
  String totalStockOf(String qty) => _t('মোট স্টক: $qty', 'Total stock: $qty');
  String get addVariantToGroup => _t('নতুন ধরন যোগ করুন', 'Add a variant');
  String get allProductsAndVariants =>
      _t('সবগুলো পণ্য ও ধরন', 'Every product and variant');
  String get searchProductOrVariant =>
      _t('পণ্য বা ধরন খুঁজুন', 'Search product or variant');
  String get currentSellPrice =>
      _t('বর্তমান বিক্রয়মূল্য', 'Current selling price');
  String newSellPriceSlash(String unit) =>
      _t('নতুন বিক্রয়মূল্য / $unit', 'New sell price / $unit');
  String profitEach(String amount, String unit) =>
      _t('লাভ $amount প্রতি $unit', 'Profit $amount per $unit');
  String onlyThisChanges(String name) =>
      _t('শুধু $name-এর দাম বদলাবে।', 'Only $name changes price.');
  String get addMoreProducts => _t('আরও পণ্য যোগ করুন', 'Add more products');
  String addNProducts(int n) => _t('$nটি পণ্য যোগ করুন', 'Add $n products');
  String get addProductToBill => _t('পণ্য যোগ করুন', 'Add product');
  String get pickProductsTitle => _t('পণ্য নির্বাচন করুন', 'Select products');
  String get inListTab => _t('তালিকায় আছে', 'In list');
  String get newProductTab => _t('নতুন পণ্য', 'New product');
  String get stockUnit => _t('স্টকের একক', 'Stock unit');
  String get buyUnit => _t('কেনার একক', 'Buying unit');
  String get addToBill => _t('বিলে যোগ করুন', 'Add to bill');
  String get variantIsNew =>
      _t('এই ধরনটি আগে যোগ করা হয়নি।', 'This variant is new.');
  String get variantExists =>
      _t('এই ধরনটি আগে থেকেই আছে।', 'This variant already exists.');
  String get addedBefore => _t('আগে যোগ করা', 'Existing');
  String pricePerUnit(String unit) => _t('প্রতি $unit', 'Per $unit');
  String get unitPriceLabel => _t('একক মূল্য', 'Unit price');
  String get noItemsYet =>
      _t('বিলে এখনো কোনো পণ্য নেই', 'No products on the bill yet');
  String get removeItem => _t('পণ্য মুছুন', 'Remove product');
}

/// SRS Error Message Mapping Matrix. English is the SRS text, except where AMB-06/07
/// aligned it with the SRS field-table limits.
const _errors = <String, (String, String)>{
  'ERR-BAK-001': (
    'এই সার্ভারে গুগল ড্রাইভ ব্যাকআপ চালু করা হয়নি।',
    'Google Drive backup is not set up on this server.',
  ),
  'ERR-BAK-002': (
    'আগে একটি গুগল অ্যাকাউন্ট যুক্ত করুন।',
    'Connect a Google account first.',
  ),
  'ERR-BAK-003': (
    'গুগলে সাইন-ইন হয়নি বা অনুমতি বাতিল হয়েছে। আবার যুক্ত করুন।',
    'Google sign-in failed or was revoked. Connect the Google account again.',
  ),
  'ERR-BAK-004': (
    'আগে কমপক্ষে ৮ অক্ষরের ব্যাকআপ পাসওয়ার্ড দিন।',
    'Set a backup password of at least 8 characters first.',
  ),
  'ERR-BAK-005': (
    'ব্যাকআপ পাসওয়ার্ড ভুল।',
    'The backup password is wrong.',
  ),
  'ERR-BAK-006': (
    'এই ব্যাকআপ ফাইল নষ্ট বা এই অ্যাকাউন্টের নয়।',
    'This backup file is damaged or does not belong to this account.',
  ),
  'ERR-BAK-007': (
    'এই ব্যাকআপ নতুন সংস্করণে তৈরি। আগে সার্ভার হালনাগাদ করুন।',
    'This backup was made by a newer HishabAI. Update the server first.',
  ),
  'ERR-BAK-008': (
    'ব্যাকআপ অসম্পূর্ণ: এর একটি অংশ ড্রাইভে নেই।',
    'This backup is incomplete: a part of it is missing from Google Drive.',
  ),
  'ERR-BAK-009': (
    'অন্য দোকানের ব্যাকআপ শুধু খালি দোকানে ফেরত আনা যায়।',
    'Another shop\'s backup can only be restored into a shop with no records yet.',
  ),
  'ERR-BAK-010': (
    'গুগল ড্রাইভে জায়গা নেই।',
    'Google Drive is full.',
  ),
  'ERR-BAK-012': (
    'গুগল ড্রাইভে পৌঁছানো যায়নি। পরে আবার চেষ্টা করুন।',
    'Google Drive could not be reached. Try again later.',
  ),
  'ERR-BAK-013': (
    'ব্যাকআপের কিছু রেকর্ড এখানকার রেকর্ড থেকে আলাদা। কিছুই বদলানো হয়নি।',
    'Some records in the backup differ from records already here. Nothing was changed.',
  ),
  'ERR-BAK-014': (
    'ফেরত আনা মজুদ বা বাকি ব্যাকআপের সাথে মেলেনি। কিছুই বদলানো হয়নি।',
    'The restored stock or balances did not match the backup. Nothing was changed.',
  ),
  'ERR-INV-017': (
    'পণ্যের ছবি JPG, PNG বা WEBP হতে হবে এবং ৩০০ KB-র বেশি নয়।',
    'The product photo must be a JPG, PNG or WEBP image of at most 300 KB.',
  ),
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
    'আমন্ত্রণ কোডটি ভুল, মেয়াদোত্তীর্ণ বা আগেই ব্যবহার হয়েছে। আগে পাসওয়ার্ড সেট করে থাকলে মোবাইল ও পাসওয়ার্ড দিয়ে লগইন করুন; না হলে মালিকের কাছে নতুন কোড চান।',
    'The invitation code is wrong, expired or already used. If you already set a password, log in with your mobile and password; otherwise ask the owner for a new code.',
  ),
  'ERR-API-429': (
    'অনেকবার চেষ্টা হয়েছে। ১৫ মিনিট পর আবার চেষ্টা করুন।',
    'Too many attempts. Please wait 15 minutes and try again.',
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
  'ERR-TRANS-024': (
    'এই পণ্যের বিক্রি বন্ধ আছে। স্টক থেকে চালু করুন, বা সাপ্লায়ার থেকে কিনলে নিজে থেকে চালু হবে।',
    'This product is turned off for sale. Turn it on in stock, or buy it from a supplier.',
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
  'ERR-BOOK-001': (
    'এই তারিখের হিসাব বন্ধ করা আছে। মালিককে খুলতে বলুন, অথবা পরের তারিখ দিন।',
    'The books are closed for this date. Ask the owner to reopen them, or use a later date.',
  ),
  'ERR-BOOK-002': (
    'হিসাব শুধু গতকাল পর্যন্ত বন্ধ করা যায়।',
    'The books can only be closed up to yesterday.',
  ),
  'ERR-SHOP-009': ('ব্যবসার ধরন বাছুন।', 'Please select a business type.'),
  'ERR-SUP-006': (
    'এই নাম বা মোবাইল নম্বরে একজন সাপ্লায়ার আগেই আছে।',
    'A supplier with this name or mobile number already exists.',
  ),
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
    'কাস্টমার মেলেনি। বিদ্যমান কাস্টমার বাছুন।',
    'The customer was not matched. Choose an existing customer.',
  ),
  'ERR-VOICE-009': (
    'লেনদেনের তথ্য সঠিকভাবে পূরণ করুন।',
    'Enter valid transaction details.',
  ),
  'ERR-VOICE-010': (
    'এটি ভবিষ্যতের কথা মনে হচ্ছে, সম্পন্ন লেনদেন নয়। যা হয়েছে তা বলুন।',
    'This sounds like a future promise, not a completed transaction. Say what actually happened.',
  ),
  'ERR-VOICE-011': (
    'একাধিক মিল পাওয়া গেছে। সঠিকটি বেছে নিন।',
    'Several records match. Choose the right one.',
  ),
  'ERR-VOICE-012': (
    'রেকর্ডিং খুব ছোট। আবার বলুন।',
    'The recording is too short. Please say it again.',
  ),
  'ERR-VOICE-013': (
    'কোনো কথা শোনা যায়নি। মাইকের কাছে আবার বলুন।',
    'No speech was heard. Please speak closer to the microphone.',
  ),
  'ERR-VOICE-014': (
    'রেকর্ডিং খুব লম্বা। একবারে একটি লেনদেন বলুন।',
    'The recording is too long. Please say one transaction at a time.',
  ),
  'ERR-VOICE-015': (
    'তারিখ পরিষ্কার নয়। লেনদেনের দিনটি নিশ্চিত করুন।',
    'The date is unclear. Please confirm the day of the transaction.',
  ),
  'ERR-VOICE-016': (
    'একাধিক পেমেন্ট মাধ্যম বলা হয়েছে। প্রতিটি আলাদা লেনদেন হিসেবে লিখুন।',
    'More than one payment method was mentioned. Record each one separately.',
  ),
  'ERR-VOICE-017': (
    'ফাইলটি চালানো যায় এমন অডিও নয়। আবার রেকর্ড করুন বা ঠিক অডিও ফাইল দিন।',
    'This file is not playable audio. Record again or choose a working audio file.',
  ),
  'ERR-OCR-001': (
    'একটি চালানের ছবি বা PDF বাছুন।',
    'Please select an invoice image or PDF.',
  ),
  'ERR-OCR-002': (
    'JPG, JPEG, PNG, WEBP ছবি বা PDF ব্যবহার করুন।',
    'Choose a JPG, JPEG, PNG or WEBP image, or a PDF.',
  ),
  'ERR-OCR-003': (
    'ফাইলের আকার ১০ MB-এর বেশি হতে পারবে না।',
    'The file must not exceed 10 MB.',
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
  'ERR-OCR-013': (
    'এই সাপ্লায়ারের এই চালান নম্বর আগেই হিসাবে তোলা হয়েছে।',
    'This invoice number from this supplier is already recorded.',
  ),
  'ERR-OCR-014': (
    'PDF-টি পাসওয়ার্ড দিয়ে লক করা। লক খোলা কপি দিন।',
    'The PDF is password-protected. Upload an unlocked copy.',
  ),
  'ERR-OCR-015': (
    'PDF-এ পাতা অনেক বেশি। সর্বোচ্চ ১০ পাতা দিন।',
    'The PDF has too many pages. Upload at most 10 pages.',
  ),
  'ERR-OCR-016': (
    'এটি ক্রয়ের চালান মনে হচ্ছে না। ধরন "ক্রয়ের চালান" বাছলে তবেই হিসাবে উঠবে।',
    'This does not look like a purchase invoice. Choose "Purchase invoice" to record it.',
  ),
  'ERR-OCR-017': (
    'ছবি ঝাপসা, পড়া যায়নি। স্থির হাতে আবার তুলুন।',
    'The photo is too blurry to read. Hold still and retake it.',
  ),
  'ERR-OCR-018': (
    'ছবি খুব ছোট। কাছ থেকে পুরো চালানের ছবি তুলুন।',
    'The photo is too small. Take it closer, with the whole invoice in frame.',
  ),
  'ERR-OCR-019': (
    'ছবি অন্ধকার বা ফিকে। আলোতে আবার তুলুন।',
    'The photo is too dark or faint. Retake it in good light.',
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
  'ERR-PAYREQ-001': (
    'এই দোকানে এই পেমেন্ট মাধ্যম নেই।',
    'This payment method is not available for this shop.',
  ),
  'ERR-PAYREQ-002': (
    'এই ট্রানজেকশন আইডি আগেই এই দোকানে জমা হয়েছে।',
    'This transaction ID was already submitted to this shop.',
  ),
  'ERR-PAYREQ-003': (
    'সঠিক মোবাইল নম্বর লিখুন (01XXXXXXXXX)।',
    'Enter a valid Bangladesh mobile number (01XXXXXXXXX).',
  ),
  'ERR-PAYREQ-004': (
    'এই পেমেন্ট আগেই নিষ্পত্তি হয়েছে।',
    'This payment request was already handled.',
  ),
  'ERR-PAYREQ-005': (
    'বিকাশ/নগদের মেসেজে পাওয়া ট্রানজেকশন আইডি লিখুন।',
    'Enter the transaction ID from your bKash or Nagad message.',
  ),
  'ERR-PAYREQ-006': ('পেমেন্টের তারিখ সঠিক নয়।', 'The payment date is not valid.'),
  'ERR-PAYREQ-007': (
    'এই দোকান এখন পেমেন্ট নিতে পারছে না।',
    'This shop cannot accept payments right now.',
  ),
  'ERR-PAYREQ-008': ('বাতিলের কারণ লিখুন।', 'Write why the payment is rejected.'),
  'ERR-NOTIF-005': (
    'এই কাস্টমারের কোনো বকেয়া নেই।',
    'This customer has no due to remind about.',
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

const _localMessages = <String, String>{
  'Each unit needs its own name and a size greater than 0.':
      'প্রতিটি এককের আলাদা নাম ও ০-এর বেশি মাপ লাগবে।',
  'There is not enough loose stock to make these packs.':
      'এত প্যাক ভরার মতো খোলা মাল নেই।',
  'This unit is sold only in whole numbers.':
      'এই এককে শুধু পুরো সংখ্যায় বিক্রি হয়।',
  'A cancellation reason is required.':
      'বাতিলের কারণ লিখুন।',
  'A customer with outstanding due cannot be deactivated.':
      'বাকি থাকা কাস্টমারকে বন্ধ করা যাবে না।',
  'A non-negative counted stock and adjustment reason are required.':
      'গণনা করা স্টক (শূন্য বা বেশি) ও সমন্বয়ের কারণ দিন।',
  'A reason, items and a valid refund are required.':
      'কারণ, পণ্য ও সঠিক ফেরতের টাকা দিন।',
  'A sale or purchase requires valid product quantities and prices.':
      'বিক্রি বা কেনায় সঠিক পরিমাণ ও দাম দিন।',
  'A selected product is unavailable.':
      'বাছাই করা একটি পণ্য আর পাওয়া যাচ্ছে না।',
  'This product is turned off for sale.':
      'এই পণ্যের বিক্রি বন্ধ আছে। স্টক থেকে চালু করুন, বা সাপ্লায়ার থেকে কিনলে নিজে থেকে চালু হবে।',
  'A walk-in return must be refunded in full.':
      'অচেনা কাস্টমারের ফেরতে পুরো টাকা ফেরত দিতে হবে।',
  'Add valid products and quantities.':
      'সঠিক পণ্য ও পরিমাণ দিন।',
  'Adjustment cannot make the due negative.':
      'সমন্বয়ে বাকি শূন্যের নিচে যেতে পারবে না।',
  'Choose a customer or supplier for an unpaid balance.':
      'বাকি রাখতে হলে কাস্টমার বা সাপ্লায়ার বাছাই করুন।',
  'Choose a supplier for a purchase.':
      'কেনার জন্য সাপ্লায়ার বাছাই করুন।',
  'Choose a valid payment method.':
      'সঠিক পেমেন্ট পদ্ধতি বাছাই করুন।',
  'Customer name and a non-negative opening due are required.':
      'কাস্টমারের নাম ও শুরুর বাকি (শূন্য বা বেশি) দিন।',
  'Customer not found.':
      'কাস্টমার পাওয়া যায়নি।',
  'Discount, VAT and charges apply to sales and purchases only and must leave a positive total.':
      'ছাড়, ভ্যাট ও চার্জ শুধু বিক্রি ও কেনায় চলে, আর মোট শূন্যের বেশি থাকতে হবে।',
  'Enter a non-zero adjustment and reason.':
      'শূন্য ছাড়া সমন্বয়ের পরিমাণ ও কারণ দিন।',
  'Enter a positive amount and method.':
      'শূন্যের বেশি টাকা ও পদ্ধতি দিন।',
  'Enter an expense amount and category.':
      'খরচের টাকা ও ধরন দিন।',
  'Enter valid product details and non-negative opening stock.':
      'পণ্যের সঠিক তথ্য ও শুরুর স্টক (শূন্য বা বেশি) দিন।',
  'Expense requires a positive amount and category, not product items.':
      'খরচে পণ্য নয়, টাকা ও ধরন দিন।',
  'Expenses must be paid in full.':
      'খরচ পুরোটা পরিশোধ করতে হবে।',
  'Expenses must be paid in full; purchases require a supplier, and credit sales require a customer.':
      'খরচ পুরো পরিশোধ করতে হবে; কেনায় সাপ্লায়ার আর বাকি বিক্রিতে কাস্টমার লাগবে।',
  'Ledger balance cannot be negative.':
      'খাতার ব্যালেন্স শূন্যের নিচে যেতে পারবে না।',
  'Merchant data has not been loaded.':
      'দোকানের তথ্য এখনো লোড হয়নি।',
  'Paid amount must be between zero and the total.':
      'পরিশোধ শূন্য থেকে মোটের মধ্যে হতে হবে।',
  'Paid amount must be between zero and transaction total.':
      'পরিশোধ শূন্য থেকে মোটের মধ্যে হতে হবে।',
  'Payment cannot exceed the current outstanding due.':
      'পেমেন্ট বর্তমান বাকির বেশি হতে পারবে না।',
  'Product not found or inactive.':
      'পণ্য পাওয়া যায়নি বা বন্ধ আছে।',
  'Selected customer or supplier is unavailable.':
      'বাছাই করা কাস্টমার বা সাপ্লায়ার পাওয়া যাচ্ছে না।',
  'Supplier name is required.':
      'সাপ্লায়ারের নাম দিন।',
  'The existing transaction could not be loaded.':
      'লেনদেনটি লোড করা যায়নি।',
  'The refund cannot exceed the value of the return.':
      'ফেরতের টাকা ফেরত পণ্যের দামের বেশি হতে পারবে না।',
  'The return quantity is more than what is left.':
      'ফেরতের পরিমাণ বাকি পরিমাণের বেশি।',
  'The return would make stock negative.':
      'এই ফেরতে স্টক শূন্যের নিচে চলে যাবে।',
  'The transaction would make stock negative.':
      'এই লেনদেনে স্টক শূন্যের নিচে চলে যাবে।',
  'This transaction cannot be cancelled because stock would become negative.':
      'স্টক শূন্যের নিচে যাবে, তাই এই লেনদেন বাতিল করা যাবে না।',
  'This transaction cannot be returned.':
      'এই লেনদেন ফেরত নেওয়া যাবে না।',
  'This transaction has returns. Cancel the returns first.':
      'এই লেনদেনে ফেরত আছে। আগে ফেরতগুলো বাতিল করুন।',
  'Transaction not found.':
      'লেনদেন পাওয়া যায়নি।',
};
