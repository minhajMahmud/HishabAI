import 'package:material_ui/material_ui.dart';

/// Payment method codes shared with the backend, in the order they are offered.
const paymentMethods = ['CASH', 'BANK', 'MOBILE_BANKING', 'OTHER'];

IconData paymentMethodIcon(String method) => switch (method) {
  'CASH' => Icons.payments_outlined,
  'BANK' => Icons.account_balance_outlined,
  'MOBILE_BANKING' => Icons.smartphone,
  _ => Icons.more_horiz,
};
