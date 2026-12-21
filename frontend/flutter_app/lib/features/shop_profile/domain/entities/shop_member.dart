/// Shop-level permissions an owner can grant a worker (srs_amendment_roles.md AR-PERM-01; same list as the
/// backend `WORKER_PERMISSIONS`). The owner holds all of them. UI uses them only to hide actions; the server
/// checks every request.
abstract final class ShopPermission {
  static const sales = 'sales';
  static const purchases = 'purchases';
  static const customers = 'customers';
  static const suppliers = 'suppliers';
  static const inventory = 'inventory';
  static const payments = 'payments';
  static const voice = 'voice';
  static const invoices = 'invoices';
  static const reports = 'reports';
  static const notifications = 'notifications';

  /// Cancel or correct a recorded transaction (the server keeps the original and its reversal).
  static const corrections = 'corrections';

  /// Profit and loss, cash flow and the finance summary.
  static const finance = 'finance';

  /// AI business insights.
  static const insights = 'insights';

  static const all = [
    sales,
    purchases,
    customers,
    suppliers,
    inventory,
    payments,
    voice,
    invoices,
    reports,
    notifications,
    corrections,
    finance,
    insights,
  ];

  /// Least privilege suggested for a new worker; the owner changes it before inviting.
  static const defaults = [sales, customers, payments];

  /// Every worker has these, like the owner (backend `WORKER_ALWAYS`); voice only makes drafts, and saving one
  /// still needs sales/purchases.
  static const alwaysGranted = {voice, notifications};

  /// Not offered as toggles: always granted, or owner-only (invoice scan).
  static const notToggled = {...alwaysGranted, invoices};

  /// Grouping for the permission editor; every permission appears exactly once.
  static const groups = <PermissionGroup, List<String>>{
    PermissionGroup.transactions: [sales, purchases, corrections],
    PermissionGroup.customers: [customers],
    PermissionGroup.inventory: [inventory],
    PermissionGroup.suppliers: [suppliers],
    PermissionGroup.finance: [payments, finance],
    PermissionGroup.reports: [reports, notifications],
    PermissionGroup.ai: [voice, invoices, insights],
  };

  /// Changing money history or seeing the whole business's money: the owner confirms before granting.
  static const sensitive = {corrections, finance, payments};

  /// Presets the owner starts from and can change; they are not roles and the server stores only the list.
  static const templates = <PermissionTemplate, List<String>>{
    PermissionTemplate.cashier: [sales, customers, payments],
    PermissionTemplate.salesAssistant: [sales, customers],
    PermissionTemplate.inventoryAssistant: [inventory, purchases, suppliers],
    PermissionTemplate.accountant: [
      payments,
      purchases,
      suppliers,
      reports,
      finance,
    ],
  };
}

enum PermissionGroup {
  transactions,
  customers,
  inventory,
  suppliers,
  finance,
  reports,
  ai,
}

enum PermissionTemplate {
  cashier,
  salesAssistant,
  inventoryAssistant,
  accountant,
}

enum MemberStatus { invited, active, inactive }

/// A worker account linked to the owner's shop.
class ShopMember {
  const ShopMember({
    required this.userId,
    required this.fullName,
    required this.mobile,
    this.status = MemberStatus.active,
    this.permissions = const {},
    this.inviteCode,
    this.email,
    this.designation,
    this.employeeCode,
    this.lastActiveAt,
  });

  final String userId;
  final String fullName;
  final String mobile;
  final MemberStatus status;
  final Set<String> permissions;
  final String? email;

  /// Job title the owner keeps for this worker (e.g. Cashier); grants nothing by itself.
  final String? designation;
  final String? employeeCode;

  /// Latest action the worker recorded in this shop, from the server's audit log.
  final DateTime? lastActiveAt;

  /// One-time code returned only when an invitation is created or renewed; shown to the owner once.
  final String? inviteCode;
}

/// One audited action in the shop (server audit log). Read-only; never holds passwords or invitation codes.
class MemberActivity {
  const MemberActivity({
    required this.id,
    required this.action,
    required this.entityType,
    required this.createdAt,
    this.userId,
    this.actorName,
    this.entityId,
    this.details = const {},
  });

  final String id;
  final String? userId;
  final String? actorName;
  final String action;
  final String entityType;
  final String? entityId;
  final Map<String, dynamic> details;
  final DateTime createdAt;
}
