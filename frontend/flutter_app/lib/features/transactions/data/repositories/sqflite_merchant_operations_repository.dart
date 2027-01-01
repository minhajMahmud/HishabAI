import 'dart:convert';
import 'dart:typed_data';

import 'package:sqflite/sqflite.dart';

import '../../../../shared/models/merchant_records.dart';
import '../../../../shared/services/merchant_operations_repository.dart';
import '../../../../shared/services/client_id.dart';
import '../../../../shared/services/merchant_notification_generator.dart';
import '../../../../shared/services/sync_outbox.dart';

/// SQLite-backed, offline-first store. All cross-entity writes use one SQL transaction.
class SqfliteMerchantOperationsRepository
    implements MerchantOperationsRepository, SyncOutbox {
  Future<Database>? _databaseFuture;

  Future<Database> get _database => _databaseFuture ??= _openDatabase();

  Future<Database> _openDatabase() async {
    final directory = await getDatabasesPath();
    return openDatabase(
      '$directory/hishab_ai.db',
      version: 10,
      onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE customers (
            id TEXT PRIMARY KEY, shop_id TEXT NOT NULL, name TEXT NOT NULL,
            phone TEXT NOT NULL DEFAULT '', address TEXT NOT NULL DEFAULT '',
            active INTEGER NOT NULL DEFAULT 1, account_name TEXT NOT NULL DEFAULT ''
          )
        ''');
        await db.execute('''
          CREATE TABLE suppliers (
            id TEXT PRIMARY KEY, shop_id TEXT NOT NULL, name TEXT NOT NULL,
            contact_person TEXT NOT NULL DEFAULT '', phone TEXT NOT NULL DEFAULT '',
            email TEXT NOT NULL DEFAULT '', address TEXT NOT NULL DEFAULT '',
            active INTEGER NOT NULL DEFAULT 1
          )
        ''');
        await db.execute('''
          CREATE TABLE products (
            id TEXT PRIMARY KEY, shop_id TEXT NOT NULL, name TEXT NOT NULL,
            category TEXT NOT NULL, unit TEXT NOT NULL, purchase_price_paisa INTEGER NOT NULL,
            selling_price_paisa INTEGER NOT NULL, minimum_stock REAL NOT NULL,
            active INTEGER NOT NULL DEFAULT 1, created_at TEXT NOT NULL,
            supplier_id TEXT, image_id TEXT, image BLOB,
            base_name TEXT NOT NULL DEFAULT '', variant TEXT NOT NULL DEFAULT '',
            brand TEXT NOT NULL DEFAULT '', pack_unit TEXT NOT NULL DEFAULT '',
            pack_quantity REAL NOT NULL DEFAULT 0,
            pack_selling_price_paisa INTEGER NOT NULL DEFAULT 0,
            unit_config TEXT NOT NULL DEFAULT '{}'
          )
        ''');
        await db.execute('''
          CREATE TABLE transactions (
            id TEXT PRIMARY KEY, shop_id TEXT NOT NULL, kind TEXT NOT NULL,
            party_id TEXT, party_name TEXT, total_paisa INTEGER NOT NULL,
            paid_paisa INTEGER NOT NULL, due_paisa INTEGER NOT NULL,
            occurred_at TEXT NOT NULL, note TEXT NOT NULL DEFAULT '',
            payment_method TEXT NOT NULL DEFAULT 'CASH',
            sync_status TEXT NOT NULL, cancelled INTEGER NOT NULL DEFAULT 0,
            returns_id TEXT
          )
        ''');
        await db.execute('''
          CREATE TABLE transaction_items (
            id TEXT PRIMARY KEY, shop_id TEXT NOT NULL, transaction_id TEXT NOT NULL,
            product_id TEXT NOT NULL, quantity REAL NOT NULL,
            unit_price_paisa INTEGER NOT NULL, total_paisa INTEGER NOT NULL,
            entered_quantity REAL, entered_unit TEXT NOT NULL DEFAULT '', unit_factor REAL,
            entered_price_paisa INTEGER
          )
        ''');
        await db.execute('''
          CREATE TABLE inventory_movements (
            id TEXT PRIMARY KEY, shop_id TEXT NOT NULL, product_id TEXT NOT NULL,
            transaction_id TEXT, quantity_change REAL NOT NULL, reason TEXT NOT NULL,
            note TEXT NOT NULL DEFAULT '', occurred_at TEXT NOT NULL,
            pack_change REAL NOT NULL DEFAULT 0, unit_packs TEXT NOT NULL DEFAULT ''
          )
        ''');
        await db.execute('''
          CREATE TABLE payments (
            id TEXT PRIMARY KEY, shop_id TEXT NOT NULL, direction TEXT NOT NULL,
            party_id TEXT NOT NULL, party_name TEXT NOT NULL, amount_paisa INTEGER NOT NULL,
            method TEXT NOT NULL, reference TEXT NOT NULL DEFAULT '',
            note TEXT NOT NULL DEFAULT '', occurred_at TEXT NOT NULL,
            sync_status TEXT NOT NULL
          )
        ''');
        await db.execute('''
          CREATE TABLE ledger_entries (
            id TEXT PRIMARY KEY, shop_id TEXT NOT NULL, party_type TEXT NOT NULL,
            party_id TEXT NOT NULL, description TEXT NOT NULL, delta_paisa INTEGER NOT NULL,
            occurred_at TEXT NOT NULL, sync_status TEXT NOT NULL
          )
        ''');
        await db.execute('''
          CREATE TABLE price_history (
            id TEXT PRIMARY KEY, shop_id TEXT NOT NULL, product_id TEXT NOT NULL,
            purchase_price_paisa INTEGER NOT NULL, selling_price_paisa INTEGER NOT NULL,
            effective_at TEXT NOT NULL
          )
        ''');
        await db.execute('''
          CREATE TABLE sync_queue (
            id TEXT PRIMARY KEY, shop_id TEXT NOT NULL, entity_type TEXT NOT NULL,
            created_at TEXT NOT NULL, status TEXT NOT NULL DEFAULT 'PENDING'
          )
        ''');
        await _createNotificationsTable(db);
        await _createOutboxTable(db);
        await db.execute(
          'CREATE INDEX idx_customers_shop ON customers(shop_id, name)',
        );
        await db.execute(
          'CREATE INDEX idx_products_shop ON products(shop_id, name)',
        );
        await db.execute(
          'CREATE INDEX idx_transactions_shop ON transactions(shop_id, occurred_at)',
        );
        await db.execute(
          'CREATE INDEX idx_ledger_party ON ledger_entries(shop_id, party_type, party_id)',
        );
        await db.execute(
          'CREATE INDEX idx_queue_shop ON sync_queue(shop_id, created_at)',
        );
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await db.execute(
            "ALTER TABLE transactions ADD COLUMN payment_method TEXT NOT NULL DEFAULT 'UNKNOWN'",
          );
          await _createNotificationsTable(db);
        }
        if (oldVersion < 3) {
          await _createOutboxTable(db);
          await _rebuildOutbox(db);
        }
        if (oldVersion < 4) {
          for (final column in [
            'supplier_id TEXT',
            'image_id TEXT',
            'image BLOB',
          ]) {
            await db.execute('ALTER TABLE products ADD COLUMN $column');
          }
        }
        // v5 meant returns on one branch and product variants on another; v6 adds whatever is missing.
        if (oldVersion < 6) {
          for (final (table, columns) in [
            ('transactions', ['returns_id TEXT']),
            (
              'products',
              [
                "base_name TEXT NOT NULL DEFAULT ''",
                "variant TEXT NOT NULL DEFAULT ''",
                "brand TEXT NOT NULL DEFAULT ''",
                "pack_unit TEXT NOT NULL DEFAULT ''",
                'pack_quantity REAL NOT NULL DEFAULT 0',
              ],
            ),
          ]) {
            final existing = {
              for (final row in await db.rawQuery('PRAGMA table_info($table)'))
                row['name'],
            };
            for (final column in columns) {
              if (!existing.contains(column.split(' ').first)) {
                await db.execute('ALTER TABLE $table ADD COLUMN $column');
              }
            }
          }
        }
        // v7: units as typed on bill lines, sealed packs, pack selling price.
        if (oldVersion < 7) {
          for (final (table, column) in [
            ('transaction_items', 'entered_quantity REAL'),
            ('transaction_items', "entered_unit TEXT NOT NULL DEFAULT ''"),
            ('transaction_items', 'unit_factor REAL'),
            ('inventory_movements', 'pack_change REAL NOT NULL DEFAULT 0'),
            ('products', 'pack_selling_price_paisa INTEGER NOT NULL DEFAULT 0'),
          ]) {
            await db.execute('ALTER TABLE $table ADD COLUMN $column');
          }
        }
        // v8: owner-defined units per product, line price per typed unit.
        if (oldVersion < 8) {
          await db.execute(
            "ALTER TABLE products ADD COLUMN unit_config TEXT NOT NULL DEFAULT '{}'",
          );
          await db.execute(
            'ALTER TABLE transaction_items ADD COLUMN entered_price_paisa INTEGER',
          );
        }
        // v9: closed counts per owner pack size (বস্তা ১০ / ২৫ / ৪০ কেজি).
        if (oldVersion < 9) {
          await db.execute(
            "ALTER TABLE inventory_movements ADD COLUMN unit_packs TEXT NOT NULL DEFAULT ''",
          );
        }
        // v10: the customer's verified account name, from the server snapshot.
        if (oldVersion < 10) {
          await db.execute(
            "ALTER TABLE customers ADD COLUMN account_name TEXT NOT NULL DEFAULT ''",
          );
        }
      },
    );
  }

  @override
  Future<List<Customer>> customers(String shopId) async {
    final db = await _database;
    final rows = await db.rawQuery(
      '''
      SELECT c.*,
        COALESCE((SELECT SUM(delta_paisa) FROM ledger_entries l
          WHERE l.shop_id = c.shop_id AND l.party_type = 'customer' AND l.party_id = c.id), 0) due_paisa
      FROM customers c WHERE c.shop_id = ? ORDER BY c.name COLLATE NOCASE
    ''',
      [shopId],
    );
    return rows
        .map(
          (row) => Customer(
            id: row['id']! as String,
            name: row['name']! as String,
            phone: row['phone']! as String,
            address: row['address']! as String,
            duePaisa: row['due_paisa']! as int,
            isActive: row['active'] == 1,
            accountName: row['account_name'] as String? ?? '',
          ),
        )
        .toList();
  }

  @override
  Future<Customer> saveCustomer(
    String shopId,
    Customer customer, {
    int openingDuePaisa = 0,
  }) async {
    if (customer.name.trim().isEmpty || openingDuePaisa < 0) {
      throw ArgumentError(
        'Customer name and a non-negative opening due are required.',
      );
    }
    final db = await _database;
    final id = customer.id.isEmpty ? _newId() : customer.id;
    final now = DateTime.now();
    await db.transaction((txn) async {
      final existing = await txn.query(
        'customers',
        where: 'id = ? AND shop_id = ?',
        whereArgs: [id, shopId],
      );
      await txn.insert('customers', {
        'id': id,
        'shop_id': shopId,
        'name': customer.name.trim(),
        'phone': customer.phone.trim(),
        'address': customer.address.trim(),
        'active': customer.isActive ? 1 : 0,
        'account_name': existing.isEmpty ? '' : existing.first['account_name'],
      }, conflictAlgorithm: ConflictAlgorithm.replace);
      if (existing.isEmpty && openingDuePaisa > 0) {
        await _insertLedger(
          txn,
          shopId,
          'customer',
          id,
          'Opening due',
          openingDuePaisa,
          now,
        );
      }
      await _enqueue(txn, shopId, 'customer.upsert', id, {
        'id': id,
        'name': customer.name.trim(),
        'phone': customer.phone.trim(),
        'address': customer.address.trim(),
        'active': customer.isActive,
        'opening_due_paisa': existing.isEmpty ? openingDuePaisa : 0,
      });
    });
    final due = customer.id.isEmpty ? openingDuePaisa : customer.duePaisa;
    return Customer(
      id: id,
      name: customer.name.trim(),
      phone: customer.phone.trim(),
      address: customer.address.trim(),
      duePaisa: due,
      isActive: customer.isActive,
    );
  }

  @override
  Future<void> setCustomerActive(
    String shopId,
    String customerId,
    bool active,
  ) async {
    final db = await _database;
    await db.transaction((txn) async {
      final due = await _balance(txn, shopId, 'customer', customerId);
      if (!active && due > 0) {
        throw StateError(
          'A customer with outstanding due cannot be deactivated.',
        );
      }
      final changed = await txn.update(
        'customers',
        {'active': active ? 1 : 0},
        where: 'id = ? AND shop_id = ?',
        whereArgs: [customerId, shopId],
      );
      if (changed == 0) throw StateError('Customer not found.');
      await _enqueue(txn, shopId, 'customer.set_active', customerId, {
        'id': customerId,
        'active': active,
      });
    });
  }

  @override
  Future<List<Supplier>> suppliers(String shopId) async {
    final db = await _database;
    final rows = await db.rawQuery(
      '''
      SELECT s.*,
        COALESCE((SELECT SUM(delta_paisa) FROM ledger_entries l
          WHERE l.shop_id = s.shop_id AND l.party_type = 'supplier' AND l.party_id = s.id), 0) outstanding_paisa
      FROM suppliers s WHERE s.shop_id = ? ORDER BY s.name COLLATE NOCASE
    ''',
      [shopId],
    );
    return rows
        .map(
          (row) => Supplier(
            id: row['id']! as String,
            name: row['name']! as String,
            contactPerson: row['contact_person']! as String,
            phone: row['phone']! as String,
            email: row['email']! as String,
            address: row['address']! as String,
            outstandingPaisa: row['outstanding_paisa']! as int,
            isActive: row['active'] == 1,
          ),
        )
        .toList();
  }

  @override
  Future<Supplier> saveSupplier(String shopId, Supplier supplier) async {
    if (supplier.name.trim().isEmpty) {
      throw ArgumentError('Supplier name is required.');
    }
    final db = await _database;
    final id = supplier.id.isEmpty ? _newId() : supplier.id;
    // Same rule as the server (ERR-SUP-006): one name per shop, or voice entry cannot tell them apart.
    final key = supplierNameKey(supplier.name);
    final others = await db.query(
      'suppliers',
      columns: ['name'],
      where: 'shop_id = ? AND id != ?',
      whereArgs: [shopId, id],
    );
    if (others.any((r) => supplierNameKey(r['name'] as String) == key)) {
      throw ArgumentError('ERR-SUP-006');
    }
    await db.transaction((txn) async {
      await txn.insert('suppliers', {
        'id': id,
        'shop_id': shopId,
        'name': supplier.name.trim(),
        'contact_person': supplier.contactPerson.trim(),
        'phone': supplier.phone.trim(),
        'email': supplier.email.trim(),
        'address': supplier.address.trim(),
        'active': supplier.isActive ? 1 : 0,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
      await _enqueue(txn, shopId, 'supplier.upsert', id, {
        'id': id,
        'name': supplier.name.trim(),
        'contact_person': supplier.contactPerson.trim(),
        'phone': supplier.phone.trim(),
        'email': supplier.email.trim(),
        'address': supplier.address.trim(),
        'active': supplier.isActive,
      });
    });
    return Supplier(
      id: id,
      name: supplier.name.trim(),
      contactPerson: supplier.contactPerson.trim(),
      phone: supplier.phone.trim(),
      email: supplier.email.trim(),
      address: supplier.address.trim(),
      outstandingPaisa: supplier.outstandingPaisa,
      isActive: supplier.isActive,
    );
  }

  @override
  Future<List<Product>> products(String shopId) async {
    final db = await _database;
    final rows = await db.rawQuery(
      '''
      SELECT p.*, COALESCE(SUM(m.quantity_change), 0) stock,
        COALESCE(SUM(m.pack_change), 0) packs
      FROM products p LEFT JOIN inventory_movements m
        ON m.shop_id = p.shop_id AND m.product_id = p.id
      WHERE p.shop_id = ? GROUP BY p.id ORDER BY p.name COLLATE NOCASE
    ''',
      [shopId],
    );
    final counts = await _packCounts(db, shopId);
    return rows
        .map(
          (row) => _withPacks(Product(
            id: row['id']! as String,
            name: row['name']! as String,
            category: row['category']! as String,
            unit: row['unit']! as String,
            purchasePricePaisa: row['purchase_price_paisa']! as int,
            sellingPricePaisa: row['selling_price_paisa']! as int,
            minimumStock: (row['minimum_stock']! as num).toDouble(),
            stock: (row['stock']! as num).toDouble(),
            isActive: row['active'] == 1,
            createdAt: DateTime.parse(row['created_at']! as String),
            supplierId: row['supplier_id'] as String?,
            imageId: row['image_id'] as String?,
            image: row['image'] as Uint8List?,
            baseName: row['base_name'] as String? ?? '',
            variant: row['variant'] as String? ?? '',
            brand: row['brand'] as String? ?? '',
            packUnit: row['pack_unit'] as String? ?? '',
            packQuantity: (row['pack_quantity'] as num? ?? 0).toDouble(),
            packSellingPricePaisa: row['pack_selling_price_paisa'] as int? ?? 0,
            unitConfig: UnitConfig.fromJson(row['unit_config']),
          ), counts[row['id']] ?? const {}),
        )
        .toList();
  }

  @override
  Future<List<ProductPriceChange>> priceHistory(
    String shopId,
    String productId,
  ) async {
    final db = await _database;
    final rows = await db.query(
      'price_history',
      where: 'shop_id = ? AND product_id = ?',
      whereArgs: [shopId, productId],
      orderBy: 'effective_at DESC',
    );
    return rows
        .map(
          (row) => ProductPriceChange(
            purchasePricePaisa: row['purchase_price_paisa']! as int,
            sellingPricePaisa: row['selling_price_paisa']! as int,
            effectiveAt: DateTime.parse(row['effective_at']! as String),
          ),
        )
        .toList();
  }

  @override
  Future<List<InventoryMovement>> inventoryMovements(
    String shopId,
    String productId,
  ) async {
    final db = await _database;
    // Oldest first to carry the running stock; a bill line's typed quantity comes from its item.
    final rows = await db.rawQuery(
      '''
      SELECT m.* FROM inventory_movements m
      WHERE m.shop_id = ? AND m.product_id = ?
      ORDER BY m.occurred_at, m.rowid
    ''',
      [shopId, productId],
    );
    // One movement per bill line, in line order (1 ডজন + 2 হালি = two); a cancellation reuses them.
    final items = <String, List<Map<String, Object?>>>{};
    for (final i in await db.query(
      'transaction_items',
      where: 'shop_id = ? AND product_id = ?',
      whereArgs: [shopId, productId],
      orderBy: 'rowid',
    )) {
      items.putIfAbsent(i['transaction_id']! as String, () => []).add(i);
    }
    final queues = <String, List<Map<String, Object?>>>{};
    Map<String, Object?>? itemFor(Map<String, Object?> m) {
      final tx = m['transaction_id'] as String?;
      final reason = m['reason']! as String;
      if (tx == null || reason.startsWith('Return')) return null;
      final queue = queues.putIfAbsent(
        '$tx ${reason.startsWith('Cancellation')}',
        () => [...?items[tx]],
      );
      return queue.isEmpty ? null : queue.removeAt(0);
    }

    var running = 0.0;
    return [
      for (final (row, item) in [for (final r in rows) (r, itemFor(r))])
        InventoryMovement(
          quantityChange: (row['quantity_change']! as num).toDouble(),
          reason: row['reason']! as String,
          note: row['note']! as String,
          occurredAt: DateTime.parse(row['occurred_at']! as String),
          packChange: (row['pack_change'] as num? ?? 0).toDouble(),
          unitPacks: _movementPacks({...row, 'pack_change': 0}),
          enteredQuantity: (item?['entered_quantity'] as num?)?.toDouble(),
          enteredUnit: item?['entered_unit'] as String? ?? '',
          stockAfter: running += (row['quantity_change']! as num).toDouble(),
        ),
    ].reversed.toList();
  }

  @override
  Future<Product> saveProduct(
    String shopId,
    Product product, {
    double openingStock = 0,
    Packs openingPacks = const {},
  }) async {
    if (product.name.trim().isEmpty ||
        product.category.trim().isEmpty ||
        product.unit.trim().isEmpty ||
        product.sellingPricePaisa <= 0 ||
        openingStock < 0) {
      throw ArgumentError(
        'Enter valid product details and non-negative opening stock.',
      );
    }
    final db = await _database;
    final id = product.id.isEmpty ? _newId() : product.id;
    final now = DateTime.now();
    await db.transaction((txn) async {
      final oldRows = await txn.query(
        'products',
        where: 'id = ? AND shop_id = ?',
        whereArgs: [id, shopId],
      );
      final old = oldRows.isEmpty ? null : oldRows.first;
      await txn.insert('products', {
        'id': id,
        'shop_id': shopId,
        'name': product.name.trim(),
        'category': product.category.trim(),
        'unit': product.unit.trim(),
        'purchase_price_paisa': product.purchasePricePaisa,
        'selling_price_paisa': product.sellingPricePaisa,
        'minimum_stock': product.minimumStock,
        'active': product.isActive ? 1 : 0,
        'created_at': old?['created_at'] ?? now.toIso8601String(),
        'supplier_id': product.supplierId,
        'image_id': product.imageId,
        'image': product.image,
        ..._variantColumns(product),
      }, conflictAlgorithm: ConflictAlgorithm.replace);
      if (old == null ||
          old['purchase_price_paisa'] != product.purchasePricePaisa ||
          old['selling_price_paisa'] != product.sellingPricePaisa) {
        await txn.insert('price_history', {
          'id': _newId(),
          'shop_id': shopId,
          'product_id': id,
          'purchase_price_paisa': product.purchasePricePaisa,
          'selling_price_paisa': product.sellingPricePaisa,
          'effective_at': now.toIso8601String(),
        });
      }
      if (old == null && openingStock > 0) {
        await _insertMovement(
          txn,
          shopId,
          id,
          null,
          openingStock,
          'Opening stock',
          '',
          now,
          typed: openingPacks,
        );
      }
      await _enqueue(txn, shopId, 'product.upsert', id, {
        'id': id,
        'name': product.name.trim(),
        'category': product.category.trim(),
        'unit': product.unit.trim(),
        'purchase_price_paisa': product.purchasePricePaisa,
        'selling_price_paisa': product.sellingPricePaisa,
        'minimum_stock': product.minimumStock,
        'active': product.isActive,
        'opening_stock': old == null ? openingStock : 0,
        if (old == null && openingPacks.isNotEmpty) 'opening_packs': openingPacks,
        'supplier_id': product.supplierId,
        ..._variantColumns(product),
        'unit_config': product.unitConfig.toJson(),
        // A photo is uploaded only when it changed.
        if (old?['image_id'] != product.imageId) ...{
          'image': product.image == null ? null : base64Encode(product.image!),
          'image_id': product.imageId,
        },
      });
    });
    return Product(
      id: id,
      name: product.name.trim(),
      category: product.category.trim(),
      unit: product.unit.trim(),
      purchasePricePaisa: product.purchasePricePaisa,
      sellingPricePaisa: product.sellingPricePaisa,
      minimumStock: product.minimumStock,
      stock: product.id.isEmpty ? openingStock : product.stock,
      isActive: product.isActive,
      createdAt: product.createdAt ?? now,
      supplierId: product.supplierId,
      imageId: product.imageId,
      image: product.image,
      baseName: product.baseName.trim(),
      variant: product.variant.trim(),
      brand: product.brand.trim(),
      packUnit: product.hasPack ? product.packUnit.trim() : '',
      packQuantity: product.hasPack ? product.packQuantity : 0,
      packSellingPricePaisa: product.hasPack
          ? product.packSellingPricePaisa
          : 0,
      sealedPacks: product.sealedPacks,
      unitConfig: product.unitConfig,
    );
  }

  /// Same names in the local table and in the product.upsert payload (backend ProductIn).
  static Map<String, Object> _variantColumns(Product product) => {
    'base_name': product.baseName.trim(),
    'variant': product.variant.trim(),
    'brand': product.brand.trim(),
    // Half a pack (name without size) is dropped, as the server does.
    'pack_unit': product.hasPack ? product.packUnit.trim() : '',
    'pack_quantity': product.hasPack ? product.packQuantity : 0,
    'pack_selling_price_paisa': product.hasPack
        ? product.packSellingPricePaisa
        : 0,
    // Local column as JSON text; the upsert payload sends the object instead.
    'unit_config': jsonEncode(product.unitConfig.toJson()),
  };

  @override
  Future<void> adjustStock(
    String shopId,
    String productId, {
    required double actualStock,
    required String reason,
    required String note,
  }) async {
    if (actualStock < 0 || reason.trim().isEmpty) {
      throw ArgumentError(
        'A non-negative counted stock and adjustment reason are required.',
      );
    }
    final db = await _database;
    await db.transaction((txn) async {
      final product = await txn.query(
        'products',
        where: 'id = ? AND shop_id = ? AND active = 1',
        whereArgs: [productId, shopId],
      );
      if (product.isEmpty) throw StateError('Product not found or inactive.');
      final current = await _stock(txn, shopId, productId);
      // Nothing to record; the server refuses a zero change (ERR-INV-013), so never queue one.
      if ((actualStock - current).abs() < 0.0005) return;
      final now = DateTime.now();
      final movementId = await _insertMovement(
        txn,
        shopId,
        productId,
        null,
        actualStock - current,
        reason.trim(),
        note.trim(),
        now,
      );
      // The signed change replays exactly what happened on this device.
      await _enqueue(txn, shopId, 'stock.adjust', productId, {
        'id': movementId,
        'product_id': productId,
        'quantity_change': actualStock - current,
        'reason': reason.trim(),
        'note': note.trim(),
        'occurred_at': _utc(now),
      });
    });
  }

  @override
  Future<void> openPack(
    String shopId,
    String productId,
    int packs, {
    String unit = '',
  }) async {
    // Negative = repack loose stock into whole packs.
    if (packs == 0) throw ArgumentError('Open at least one pack.');
    final db = await _database;
    await db.transaction((txn) async {
      final rows = await txn.query(
        'products',
        where: 'id = ? AND shop_id = ? AND active = 1',
        whereArgs: [productId, shopId],
      );
      if (rows.isEmpty) throw StateError('Product not found or inactive.');
      final product = _productOf(rows.first);
      final sizes = product.packSizes;
      final name = packNameFor(
        product.packUnit,
        sizes,
        product.unitConfig,
        unit.isEmpty ? product.packUnit : unit,
      );
      if (name == null) throw ArgumentError('This product has no such pack.');
      final stock = await _stock(txn, shopId, productId);
      final raw = await _sealed(txn, shopId, productId);
      final closed = onHandPacksFor(sizes, stock, raw);
      final sealed = closed[name] ?? 0;
      var loose = stock;
      closed.forEach((k, n) => loose -= n * sizes[k]!);
      if (packs > sealed) throw StateError('Not that many sealed packs.');
      if (packs < 0 && -packs * sizes[name]! > loose + 1e-9) {
        throw StateError(
          'There is not enough loose stock to make these packs.',
        );
      }
      final now = DateTime.now();
      final id = await _insertMovement(
        txn,
        shopId,
        productId,
        null,
        0,
        packs > 0 ? 'Pack opened' : 'Repacked',
        '',
        now,
        // From what is really sealed, as the server does.
        packs: {name: sealed - (raw[name] ?? 0) - packs},
      );
      await _enqueue(txn, shopId, 'stock.openPack', productId, {
        'id': id,
        'product_id': productId,
        'packs': packs,
        if (name != product.packUnit) 'unit': name,
        'occurred_at': _utc(now),
      });
    });
  }

  @override
  Future<List<TransactionRecord>> transactions(String shopId) async {
    final db = await _database;
    final rows = await db.query(
      'transactions',
      where: 'shop_id = ?',
      whereArgs: [shopId],
      orderBy: 'occurred_at DESC',
    );
    final result = <TransactionRecord>[];
    for (final row in rows) {
      final itemRows = await db.query(
        'transaction_items',
        where: 'transaction_id = ? AND shop_id = ?',
        whereArgs: [row['id'], shopId],
      );
      result.add(
        TransactionRecord(
          id: row['id']! as String,
          kind: TransactionKind.values.byName(row['kind']! as String),
          totalPaisa: row['total_paisa']! as int,
          paidPaisa: row['paid_paisa']! as int,
          duePaisa: row['due_paisa']! as int,
          paymentMethod: row['payment_method']! as String,
          occurredAt: DateTime.parse(row['occurred_at']! as String),
          syncStatus: row['sync_status']! as String,
          items: itemRows
              .map(
                (item) => TransactionItemDraft(
                  productId: item['product_id']! as String,
                  quantity: (item['quantity']! as num).toDouble(),
                  unitPricePaisa: item['unit_price_paisa']! as int,
                  enteredQuantity: (item['entered_quantity'] as num?)
                      ?.toDouble(),
                  enteredUnit: item['entered_unit'] as String? ?? '',
                  unitFactor: (item['unit_factor'] as num?)?.toDouble(),
                  enteredPricePaisa: item['entered_price_paisa'] as int?,
                ),
              )
              .toList(),
          partyId: row['party_id'] as String?,
          partyName: row['party_name'] as String?,
          note: row['note']! as String,
          isCancelled: row['cancelled'] == 1,
          returnsId: row['returns_id'] as String?,
        ),
      );
    }
    return result;
  }

  @override
  Future<TransactionRecord> createTransaction(
    String shopId,
    TransactionDraft draft,
  ) async {
    _validateDraft(draft);
    final db = await _database;
    final id = draft.clientId.isEmpty ? newClientId() : draft.clientId;
    final existing = await db.query(
      'transactions',
      where: 'id = ? AND shop_id = ?',
      whereArgs: [id, shopId],
    );
    if (existing.isNotEmpty) {
      for (final record in await transactions(shopId)) {
        if (record.id == id) return record;
      }
      throw StateError('The existing transaction could not be loaded.');
    }
    final now = draft.occurredAt ?? DateTime.now();
    final total = draft.totalPaisa;
    final due = total - draft.paidPaisa;
    final partyType = switch (draft.kind) {
      TransactionKind.sale => 'customer',
      TransactionKind.purchase => 'supplier',
      TransactionKind.expense => null,
      TransactionKind.saleReturn || TransactionKind.purchaseReturn =>
        throw ArgumentError('Use returnTransaction for returns.'),
    };
    final partyId = draft.customerId ?? draft.supplierId;
    String? partyName;

    await db.transaction((txn) async {
      if (partyType != null && partyId != null) {
        final table = partyType == 'customer' ? 'customers' : 'suppliers';
        final party = await txn.query(
          table,
          where: 'id = ? AND shop_id = ? AND active = 1',
          whereArgs: [partyId, shopId],
        );
        if (party.isEmpty) {
          throw StateError('Selected customer or supplier is unavailable.');
        }
        partyName = party.first['name']! as String;
      }

      await txn.insert('transactions', {
        'id': id,
        'shop_id': shopId,
        'kind': draft.kind.name,
        'party_id': partyId,
        'party_name': partyName,
        'total_paisa': total,
        'paid_paisa': draft.paidPaisa,
        'due_paisa': due,
        'payment_method': draft.paymentMethod,
        'occurred_at': now.toIso8601String(),
        'note': draft.kind == TransactionKind.expense
            ? '${draft.expenseCategory}: ${draft.note}'.trim()
            : draft.note.trim(),
        'sync_status': 'PENDING',
        'cancelled': 0,
      });

      for (final item in draft.items) {
        final productRows = await txn.query(
          'products',
          where: 'id = ? AND shop_id = ?',
          whereArgs: [item.productId, shopId],
        );
        if (productRows.isEmpty) {
          throw StateError('A selected product is unavailable.');
        }
        if (productRows.first['active'] != 1) {
          // Off for sale; buying it again puts it back (the server does the same on sync).
          if (draft.kind != TransactionKind.purchase) {
            throw StateError('This product is turned off for sale.');
          }
          await txn.update(
            'products',
            {'active': 1},
            where: 'id = ? AND shop_id = ?',
            whereArgs: [item.productId, shopId],
          );
        }
        final stock = await _stock(txn, shopId, item.productId);
        final quantityChange = draft.kind == TransactionKind.sale
            ? -item.quantity
            : item.quantity;
        if (stock + quantityChange < 0) {
          throw StateError('The transaction would make stock negative.');
        }

        await txn.insert('transaction_items', {
          'id': _newId(),
          'shop_id': shopId,
          'transaction_id': id,
          'product_id': item.productId,
          'quantity': item.quantity,
          'unit_price_paisa': item.unitPricePaisa,
          'total_paisa': item.totalPaisa,
          'entered_quantity': item.enteredQuantity,
          'entered_unit': item.enteredUnit,
          'unit_factor': item.unitFactor,
          'entered_price_paisa': item.enteredPricePaisa,
        });
        final product = _productOf(productRows.first);
        final pack = packNameFor(
          product.packUnit,
          product.packSizes,
          product.unitConfig,
          item.enteredUnit,
        );
        await _insertMovement(
          txn,
          shopId,
          item.productId,
          id,
          quantityChange,
          draft.kind.name,
          '',
          now,
          typed: pack == null || item.enteredQuantity == null
              ? const {}
              : {pack: item.enteredQuantity!},
        );
        if (draft.kind == TransactionKind.purchase &&
            item.sellingPricePaisa != null) {
          final product = productRows.first;
          final purchasePrice = product['purchase_price_paisa']! as int;
          final sellingPrice = product['selling_price_paisa']! as int;
          if (purchasePrice != item.unitPricePaisa ||
              sellingPrice != item.sellingPricePaisa) {
            await txn.update(
              'products',
              {
                'purchase_price_paisa': item.unitPricePaisa,
                'selling_price_paisa': item.sellingPricePaisa,
              },
              where: 'id = ? AND shop_id = ?',
              whereArgs: [item.productId, shopId],
            );
            await txn.insert('price_history', {
              'id': _newId(),
              'shop_id': shopId,
              'product_id': item.productId,
              'purchase_price_paisa': item.unitPricePaisa,
              'selling_price_paisa': item.sellingPricePaisa,
              'effective_at': now.toIso8601String(),
            });
          }
        }
      }

      if (due > 0 && partyType != null && partyId != null) {
        await _insertLedger(
          txn,
          shopId,
          partyType,
          partyId,
          draft.kind.name,
          due,
          now,
        );
      }
      await _enqueue(txn, shopId, 'transaction.create', id, {
        'id': id,
        'kind': draft.kind.name,
        'customer_id': draft.customerId,
        'supplier_id': draft.supplierId,
        'items': [
          for (final item in draft.items)
            {
              'product_id': item.productId,
              'quantity': item.quantity,
              'unit_price_paisa': item.unitPricePaisa,
              'selling_price_paisa': item.sellingPricePaisa,
              if (item.enteredQuantity != null && item.unitFactor != null) ...{
                'entered_quantity': item.enteredQuantity,
                'entered_unit': item.enteredUnit,
                'unit_factor': item.unitFactor,
                if (item.enteredPricePaisa != null)
                  'entered_price_paisa': item.enteredPricePaisa,
              },
            },
        ],
        'paid_paisa': draft.paidPaisa,
        'discount_paisa': draft.discountPaisa,
        'tax_paisa': draft.taxPaisa,
        'charges_paisa': draft.chargesPaisa,
        'payment_method': draft.paymentMethod,
        'expense_category': draft.expenseCategory.trim(),
        'expense_amount_paisa': draft.expenseAmountPaisa,
        'note': draft.note.trim(),
        'occurred_at': _utc(now),
      });
    });

    return TransactionRecord(
      id: id,
      kind: draft.kind,
      totalPaisa: total,
      paidPaisa: draft.paidPaisa,
      duePaisa: due,
      paymentMethod: draft.paymentMethod,
      occurredAt: now,
      syncStatus: 'PENDING',
      items: draft.items,
      partyId: partyId,
      partyName: partyName,
      note: draft.note,
    );
  }

  @override
  Future<void> cancelTransaction(
    String shopId,
    String transactionId, {
    required String reason,
  }) async {
    if (reason.trim().isEmpty) {
      throw ArgumentError('A cancellation reason is required.');
    }
    final db = await _database;
    await db.transaction((txn) async {
      final rows = await txn.query(
        'transactions',
        where: 'id = ? AND shop_id = ?',
        whereArgs: [transactionId, shopId],
      );
      if (rows.isEmpty) throw StateError('Transaction not found.');
      final transaction = rows.first;
      if (transaction['cancelled'] == 1) return;
      final kind = TransactionKind.values.byName(
        transaction['kind']! as String,
      );
      final returns = await txn.query(
        'transactions',
        where: 'returns_id = ? AND shop_id = ? AND cancelled = 0',
        whereArgs: [transactionId, shopId],
      );
      if (returns.isNotEmpty) {
        throw StateError(
          'This transaction has returns. Cancel the returns first.',
        );
      }
      final itemRows = await txn.query(
        'transaction_items',
        where: 'transaction_id = ? AND shop_id = ?',
        whereArgs: [transactionId, shopId],
      );
      // Sealed packs the transaction moved, per product, so the cancellation moves them back.
      final moved = <String, Packs>{};
      for (final m in await txn.rawQuery(
        'SELECT m.*, p.pack_unit FROM inventory_movements m '
        'JOIN products p ON p.id = m.product_id '
        'WHERE m.transaction_id = ? AND m.shop_id = ?',
        [transactionId, shopId],
      )) {
        final into = moved.putIfAbsent(m['product_id']! as String, () => {});
        _movementPacks(m).forEach((k, n) => into[k] = (into[k] ?? 0) + n);
      }
      for (final item in itemRows) {
        final productId = item['product_id']! as String;
        final quantity = (item['quantity']! as num).toDouble();
        final reverse = -_stockSign(kind) * quantity;
        if (await _stock(txn, shopId, productId) + reverse < 0) {
          throw StateError(
            'This transaction cannot be cancelled because stock would become negative.',
          );
        }
        // Packs the sale took go back closed; packs a purchase brought in leave.
        final back = moved.remove(productId) ?? const {};
        final gained = {...back}..removeWhere((_, v) => v <= 0);
        await _insertMovement(
          txn,
          shopId,
          productId,
          transactionId,
          reverse,
          'Cancellation: ${reason.trim()}',
          '',
          DateTime.now(),
          packs: gained.isEmpty
              ? {
                  for (final e in back.entries)
                    if (e.value < 0) e.key: -e.value,
                }
              : null,
          typed: gained,
        );
      }
      final due = transaction['due_paisa']! as int;
      final partyId = transaction['party_id'] as String?;
      if (due > 0 && partyId != null) {
        final partyType = kind.base == TransactionKind.sale
            ? 'customer'
            : 'supplier';
        await _insertLedger(
          txn,
          shopId,
          partyType,
          partyId,
          'Transaction cancellation: ${reason.trim()}',
          kind.isReturn ? due : -due,
          DateTime.now(),
        );
      }
      await txn.update(
        'transactions',
        {
          'cancelled': 1,
          'note': '${transaction['note']} | Cancelled: ${reason.trim()}',
        },
        where: 'id = ? AND shop_id = ?',
        whereArgs: [transactionId, shopId],
      );
      // Queued after the create operation, so the server replays create then cancel.
      await _enqueue(txn, shopId, 'transaction.cancel', transactionId, {
        'id': transactionId,
        'reason': reason.trim(),
      });
    });
  }

  /// Stock direction per kind (+1 adds stock), the same table as the server.
  static int _stockSign(TransactionKind kind) => switch (kind) {
    TransactionKind.sale || TransactionKind.purchaseReturn => -1,
    TransactionKind.purchase || TransactionKind.saleReturn => 1,
    TransactionKind.expense => 0,
  };

  @override
  Future<TransactionRecord> returnTransaction(
    String shopId,
    String transactionId, {
    required Map<String, double> quantities,
    required int refundPaisa,
    required String paymentMethod,
    required String reason,
  }) async {
    final asked = {
      for (final e in quantities.entries)
        if (e.value > 0) e.key: e.value,
    };
    if (reason.trim().isEmpty || asked.isEmpty || refundPaisa < 0) {
      throw ArgumentError('A reason, items and a valid refund are required.');
    }
    final db = await _database;
    final id = newClientId();
    final now = DateTime.now();
    late TransactionRecord stored;
    await db.transaction((txn) async {
      final rows = await txn.query(
        'transactions',
        where: 'id = ? AND shop_id = ?',
        whereArgs: [transactionId, shopId],
      );
      if (rows.isEmpty) throw StateError('Transaction not found.');
      final original = rows.first;
      final originalKind = TransactionKind.values.byName(
        original['kind']! as String,
      );
      if (original['cancelled'] == 1 ||
          originalKind.isReturn ||
          originalKind == TransactionKind.expense) {
        throw StateError('This transaction cannot be returned.');
      }
      final kind = originalKind == TransactionKind.sale
          ? TransactionKind.saleReturn
          : TransactionKind.purchaseReturn;
      final left = await _returnable(txn, shopId, transactionId);
      final bought = <String, double>{};
      final valueOf = <String, int>{};
      for (final item in await txn.query(
        'transaction_items',
        where: 'transaction_id = ? AND shop_id = ?',
        whereArgs: [transactionId, shopId],
      )) {
        final pid = item['product_id']! as String;
        bought[pid] =
            (bought[pid] ?? 0) + (item['quantity']! as num).toDouble();
        valueOf[pid] = (valueOf[pid] ?? 0) + (item['total_paisa']! as int);
      }
      for (final e in asked.entries) {
        if (e.value > (left[e.key] ?? 0) + 1e-9) {
          throw StateError('The return quantity is more than what is left.');
        }
      }
      final originalTotal = original['total_paisa']! as int;
      final itemsTotal = valueOf.values.fold(0, (a, b) => a + b);
      final earlier = await txn.rawQuery(
        'SELECT COALESCE(SUM(total_paisa), 0) v FROM transactions '
        'WHERE returns_id = ? AND shop_id = ? AND cancelled = 0',
        [transactionId, shopId],
      );
      final remaining = originalTotal - (earlier.first['v']! as int);
      final full = bought.keys.every(
        (pid) => ((left[pid] ?? 0) - (asked[pid] ?? 0)).abs() < 1e-9,
      );
      // Same rule as the server: original prices scaled by the memo's discount/VAT/charges.
      // shortcut: double math may differ from the server's Decimal by 1 paisa on a .5 tie; the next snapshot
      // replaces the row with the server's value. Use integer math if exact offline totals are required.
      final exact = asked.entries.fold<double>(
        0,
        (sum, e) => sum + valueOf[e.key]! * e.value / bought[e.key]!,
      );
      var total = full
          ? remaining
          : (exact * originalTotal / itemsTotal).round();
      if (total > remaining) total = remaining;
      if (total <= 0 || refundPaisa > total) {
        throw StateError('The refund cannot exceed the value of the return.');
      }
      final credit = total - refundPaisa;
      final partyId = original['party_id'] as String?;
      if (credit > 0 && partyId == null) {
        throw StateError('A walk-in return must be refunded in full.');
      }
      final sorted = asked.keys.toList()..sort();
      final items = [
        for (final pid in sorted)
          TransactionItemDraft(
            productId: pid,
            quantity: asked[pid]!,
            unitPricePaisa: (valueOf[pid]! / bought[pid]!).round(),
          ),
      ];
      await txn.insert('transactions', {
        'id': id,
        'shop_id': shopId,
        'kind': kind.name,
        'party_id': partyId,
        'party_name': original['party_name'],
        'total_paisa': total,
        'paid_paisa': refundPaisa,
        'due_paisa': credit,
        'payment_method': paymentMethod,
        'occurred_at': now.toIso8601String(),
        'note': reason.trim(),
        'sync_status': 'PENDING',
        'cancelled': 0,
        'returns_id': transactionId,
      });
      for (final item in items) {
        final change = _stockSign(kind) * item.quantity;
        if (await _stock(txn, shopId, item.productId) + change < 0) {
          throw StateError('The return would make stock negative.');
        }
        await txn.insert('transaction_items', {
          'id': _newId(),
          'shop_id': shopId,
          'transaction_id': id,
          'product_id': item.productId,
          'quantity': item.quantity,
          'unit_price_paisa': item.unitPricePaisa,
          'total_paisa': item.totalPaisa,
        });
        await _insertMovement(
          txn,
          shopId,
          item.productId,
          id,
          change,
          'Return: ${reason.trim()}',
          '',
          now,
        );
      }
      if (credit > 0) {
        // _insertLedger refuses a negative balance: more than is owed must be refunded instead.
        await _insertLedger(
          txn,
          shopId,
          kind == TransactionKind.saleReturn ? 'customer' : 'supplier',
          partyId!,
          kind.name,
          -credit,
          now,
        );
      }
      await _enqueue(txn, shopId, 'transaction.return', id, {
        'id': id,
        'transaction_id': transactionId,
        'items': [
          for (final item in items)
            {'product_id': item.productId, 'quantity': item.quantity},
        ],
        'refund_paisa': refundPaisa,
        'payment_method': paymentMethod,
        'reason': reason.trim(),
        'occurred_at': _utc(now),
      });
      stored = TransactionRecord(
        id: id,
        kind: kind,
        totalPaisa: total,
        paidPaisa: refundPaisa,
        duePaisa: credit,
        paymentMethod: paymentMethod,
        occurredAt: now,
        syncStatus: 'PENDING',
        items: items,
        partyId: partyId,
        partyName: original['party_name'] as String?,
        note: reason.trim(),
        returnsId: transactionId,
      );
    });
    return stored;
  }

  /// Quantity per product still returnable on [transactionId] (bought minus active returns).
  static Future<Map<String, double>> _returnable(
    DatabaseExecutor db,
    String shopId,
    String transactionId,
  ) async {
    final rows = await db.rawQuery(
      'SELECT i.product_id pid, SUM(CASE WHEN i.transaction_id = ? THEN i.quantity '
      'ELSE -i.quantity END) q FROM transaction_items i '
      'JOIN transactions t ON t.id = i.transaction_id '
      'WHERE i.shop_id = ? AND (t.id = ? OR (t.returns_id = ? AND t.cancelled = 0)) '
      'GROUP BY i.product_id',
      [transactionId, shopId, transactionId, transactionId],
    );
    return {
      for (final r in rows) r['pid']! as String: (r['q']! as num).toDouble(),
    };
  }

  @override
  Future<List<PaymentRecord>> payments(String shopId) async {
    final db = await _database;
    final rows = await db.query(
      'payments',
      where: 'shop_id = ?',
      whereArgs: [shopId],
      orderBy: 'occurred_at DESC',
    );
    return rows
        .map(
          (row) => PaymentRecord(
            id: row['id']! as String,
            direction: PaymentDirection.values.byName(
              row['direction']! as String,
            ),
            partyId: row['party_id']! as String,
            partyName: row['party_name']! as String,
            amountPaisa: row['amount_paisa']! as int,
            method: row['method']! as String,
            occurredAt: DateTime.parse(row['occurred_at']! as String),
            syncStatus: row['sync_status']! as String,
            reference: row['reference']! as String,
            note: row['note']! as String,
          ),
        )
        .toList();
  }

  @override
  Future<PaymentRecord> recordPayment(
    String shopId, {
    required PaymentDirection direction,
    required String partyId,
    required int amountPaisa,
    required String method,
    required String reference,
    required String note,
  }) async {
    if (amountPaisa <= 0 || method.trim().isEmpty) {
      throw ArgumentError('Enter a positive amount and method.');
    }
    final db = await _database;
    final id = _newId();
    final now = DateTime.now();
    final partyType = direction == PaymentDirection.customerReceipt
        ? 'customer'
        : 'supplier';
    String partyName = '';
    await db.transaction((txn) async {
      final table = partyType == 'customer' ? 'customers' : 'suppliers';
      final rows = await txn.query(
        table,
        where: 'id = ? AND shop_id = ? AND active = 1',
        whereArgs: [partyId, shopId],
      );
      if (rows.isEmpty) {
        throw StateError('Selected customer or supplier is unavailable.');
      }
      partyName = rows.first['name']! as String;
      final due = await _balance(txn, shopId, partyType, partyId);
      if (amountPaisa > due) {
        throw StateError('Payment cannot exceed the current outstanding due.');
      }
      await txn.insert('payments', {
        'id': id,
        'shop_id': shopId,
        'direction': direction.name,
        'party_id': partyId,
        'party_name': partyName,
        'amount_paisa': amountPaisa,
        'method': method,
        'reference': reference.trim(),
        'note': note.trim(),
        'occurred_at': now.toIso8601String(),
        'sync_status': 'PENDING',
      });
      await _insertLedger(
        txn,
        shopId,
        partyType,
        partyId,
        direction.name,
        -amountPaisa,
        now,
      );
      await _enqueue(txn, shopId, 'payment.create', id, {
        'id': id,
        'direction': direction.name,
        'party_id': partyId,
        'amount_paisa': amountPaisa,
        'method': method,
        'reference': reference.trim(),
        'note': note.trim(),
        'occurred_at': _utc(now),
      });
    });
    return PaymentRecord(
      id: id,
      direction: direction,
      partyId: partyId,
      partyName: partyName,
      amountPaisa: amountPaisa,
      method: method,
      occurredAt: now,
      syncStatus: 'PENDING',
      reference: reference.trim(),
      note: note.trim(),
    );
  }

  @override
  Future<void> adjustDue(
    String shopId,
    String partyId, {
    required int deltaPaisa,
    required String reason,
    String partyType = 'customer',
  }) async {
    if (deltaPaisa == 0 || reason.trim().isEmpty) {
      throw ArgumentError('Enter a non-zero adjustment and reason.');
    }
    if (partyType != 'customer' && partyType != 'supplier') {
      throw ArgumentError('Unknown party type.');
    }
    final db = await _database;
    await db.transaction((txn) async {
      final due = await _balance(txn, shopId, partyType, partyId);
      if (due + deltaPaisa < 0) {
        throw StateError('Adjustment cannot make the due negative.');
      }
      final party = await txn.query(
        partyType == 'customer' ? 'customers' : 'suppliers',
        where: 'id = ? AND shop_id = ?',
        whereArgs: [partyId, shopId],
      );
      if (party.isEmpty) throw StateError('Party not found.');
      final now = DateTime.now();
      final entryId = await _insertLedger(
        txn,
        shopId,
        partyType,
        partyId,
        'Adjustment: ${reason.trim()}',
        deltaPaisa,
        now,
      );
      await _enqueue(txn, shopId, 'due.adjust', partyId, {
        'id': entryId,
        'party_type': partyType,
        'party_id': partyId,
        'delta_paisa': deltaPaisa,
        'reason': reason.trim(),
        'occurred_at': _utc(now),
      });
    });
  }

  @override
  Future<List<LedgerEntry>> ledger(
    String shopId, {
    required String partyType,
    required String partyId,
  }) async {
    final db = await _database;
    final rows = await db.query(
      'ledger_entries',
      where: 'shop_id = ? AND party_type = ? AND party_id = ?',
      whereArgs: [shopId, partyType, partyId],
      orderBy: 'occurred_at ASC, rowid ASC',
    );
    var balance = 0;
    return rows.map((row) {
      final delta = row['delta_paisa']! as int;
      balance += delta;
      return LedgerEntry(
        id: row['id']! as String,
        description: row['description']! as String,
        deltaPaisa: delta,
        balancePaisa: balance,
        occurredAt: DateTime.parse(row['occurred_at']! as String),
        syncStatus: row['sync_status']! as String,
      );
    }).toList();
  }

  @override
  Future<List<PendingSyncItem>> pendingSyncItems(String shopId) async {
    final db = await _database;
    final rows = await db.query(
      'sync_outbox',
      where: "shop_id = ? AND status <> 'SYNCED'",
      whereArgs: [shopId],
      orderBy: 'rowid ASC',
    );
    return rows
        .map(
          (row) => PendingSyncItem(
            id: row['op_id']! as String,
            entityType: row['op_type']! as String,
            createdAt: DateTime.parse(row['created_at']! as String).toLocal(),
            status: row['status']! as String,
          ),
        )
        .toList();
  }

  @override
  Future<void> refreshNotifications(String shopId) async {
    final active = MerchantNotificationGenerator.generate(
      products: await products(shopId),
      customers: await customers(shopId),
      suppliers: await suppliers(shopId),
    );
    final db = await _database;
    await db.transaction((txn) async {
      final retainedIds = active.map((item) => item.id).toSet();
      for (final item in active) {
        await txn.insert('notifications', {
          'id': item.id,
          'shop_id': shopId,
          'type': item.type.name,
          'target_id': item.targetId,
          'target_name': item.targetName,
          'created_at': item.createdAt.toIso8601String(),
        }, conflictAlgorithm: ConflictAlgorithm.ignore);
        await txn.update(
          'notifications',
          {'target_name': item.targetName},
          where: 'id = ? AND shop_id = ?',
          whereArgs: [item.id, shopId],
        );
      }
      final rows = await txn.query(
        'notifications',
        columns: ['id'],
        where: 'shop_id = ?',
        whereArgs: [shopId],
      );
      for (final row in rows) {
        final id = row['id']! as String;
        if (!retainedIds.contains(id)) {
          await txn.delete(
            'notifications',
            where: 'id = ? AND shop_id = ?',
            whereArgs: [id, shopId],
          );
        }
      }
    });
  }

  @override
  Future<List<MerchantNotification>> notifications(String shopId) async {
    final db = await _database;
    final rows = await db.query(
      'notifications',
      where: 'shop_id = ?',
      whereArgs: [shopId],
      orderBy: 'created_at DESC',
    );
    return rows
        .map(
          (row) => MerchantNotification(
            id: row['id']! as String,
            type: MerchantNotificationType.values.byName(
              row['type']! as String,
            ),
            targetId: row['target_id']! as String,
            targetName: row['target_name']! as String,
            createdAt: DateTime.parse(row['created_at']! as String),
            readAt: row['read_at'] == null
                ? null
                : DateTime.parse(row['read_at']! as String),
          ),
        )
        .toList();
  }

  @override
  Future<void> markNotificationRead(
    String shopId,
    String notificationId,
  ) async {
    final db = await _database;
    await db.update(
      'notifications',
      {'read_at': DateTime.now().toIso8601String()},
      where: 'id = ? AND shop_id = ? AND read_at IS NULL',
      whereArgs: [notificationId, shopId],
    );
  }

  @override
  Future<int> localStorageBytes(String shopId) async {
    final db = await _database;
    final pageCount = await db.rawQuery('PRAGMA page_count');
    final pageSize = await db.rawQuery('PRAGMA page_size');
    return (pageCount.first.values.first as num).toInt() *
        (pageSize.first.values.first as num).toInt();
  }

  Future<String> _insertLedger(
    Transaction txn,
    String shopId,
    String partyType,
    String partyId,
    String description,
    int deltaPaisa,
    DateTime occurredAt,
  ) async {
    final balance = await _balance(txn, shopId, partyType, partyId);
    if (balance + deltaPaisa < 0) {
      throw StateError('Ledger balance cannot be negative.');
    }
    final id = _newId();
    await txn.insert('ledger_entries', {
      'id': id,
      'shop_id': shopId,
      'party_type': partyType,
      'party_id': partyId,
      'description': description,
      'delta_paisa': deltaPaisa,
      'occurred_at': occurredAt.toIso8601String(),
      'sync_status': 'PENDING',
    });
    return id;
  }

  Future<int> _balance(
    Transaction txn,
    String shopId,
    String partyType,
    String partyId,
  ) async {
    final rows = await txn.rawQuery(
      'SELECT COALESCE(SUM(delta_paisa), 0) balance FROM ledger_entries '
      'WHERE shop_id = ? AND party_type = ? AND party_id = ?',
      [shopId, partyType, partyId],
    );
    return rows.first['balance']! as int;
  }

  Future<double> _stock(
    Transaction txn,
    String shopId,
    String productId,
  ) async {
    final rows = await txn.rawQuery(
      'SELECT COALESCE(SUM(quantity_change), 0) stock FROM inventory_movements '
      'WHERE shop_id = ? AND product_id = ?',
      [shopId, productId],
    );
    return (rows.first['stock']! as num).toDouble();
  }

  /// A movement's closed-pack changes: the pack's under its name, sized packs from their JSON.
  static Packs _movementPacks(Map<String, Object?> m) {
    final raw = m['unit_packs'] as String? ?? '';
    final packs = <String, double>{
      if (raw.isNotEmpty)
        for (final e in (jsonDecode(raw) as Map).entries)
          e.key as String: double.parse('${e.value}'),
    };
    final legacy = m['pack_unit'] as String? ?? '';
    final change = (m['pack_change'] as num? ?? 0).toDouble();
    if (legacy.isNotEmpty && change != 0) {
      packs[legacy] = (packs[legacy] ?? 0) + change;
    }
    return packs;
  }

  /// Raw closed-pack sums per product (may be stale: see [onHandPacksFor]).
  static Future<Map<String, Packs>> _packCounts(
    DatabaseExecutor db,
    String shopId, [
    String? productId,
  ]) async {
    final rows = await db.rawQuery(
      'SELECT m.product_id, m.pack_change, m.unit_packs, p.pack_unit '
      'FROM inventory_movements m JOIN products p ON p.id = m.product_id '
      "WHERE m.shop_id = ? AND (m.pack_change != 0 OR m.unit_packs != '')"
      '${productId == null ? '' : ' AND m.product_id = ?'}',
      [shopId, ?productId],
    );
    final totals = <String, Packs>{};
    for (final m in rows) {
      final into = totals.putIfAbsent(m['product_id']! as String, () => {});
      _movementPacks(m).forEach((k, n) => into[k] = (into[k] ?? 0) + n);
    }
    return totals;
  }

  Future<Packs> _sealed(
    Transaction txn,
    String shopId,
    String productId,
  ) async => (await _packCounts(txn, shopId, productId))[productId] ?? {};

  /// The product with its closed packs on hand, split into its pack and its sized packs.
  static Product _withPacks(Product p, Packs counts) {
    final closed = onHandPacksFor(p.packSizes, p.stock, counts);
    return Product(
      id: p.id,
      name: p.name,
      category: p.category,
      unit: p.unit,
      purchasePricePaisa: p.purchasePricePaisa,
      sellingPricePaisa: p.sellingPricePaisa,
      minimumStock: p.minimumStock,
      stock: p.stock,
      isActive: p.isActive,
      createdAt: p.createdAt,
      supplierId: p.supplierId,
      imageId: p.imageId,
      image: p.image,
      baseName: p.baseName,
      variant: p.variant,
      brand: p.brand,
      packUnit: p.packUnit,
      packQuantity: p.packQuantity,
      packSellingPricePaisa: p.packSellingPricePaisa,
      unitConfig: p.unitConfig,
      sealedPacks: p.hasPack ? closed.remove(p.packUnit) ?? 0 : 0,
      sealedUnits: closed,
    );
  }

  /// Just what the pack rules need from a products row.
  static Product _productOf(Map<String, Object?> row) => Product(
    name: '',
    category: '',
    unit: '',
    purchasePricePaisa: 0,
    sellingPricePaisa: 0,
    minimumStock: 0,
    packUnit: row['pack_unit'] as String? ?? '',
    packQuantity: (row['pack_quantity'] as num? ?? 0).toDouble(),
    unitConfig: UnitConfig.fromJson(row['unit_config']),
  );

  Future<String> _insertMovement(
    Transaction txn,
    String shopId,
    String productId,
    String? transactionId,
    double quantityChange,
    String reason,
    String note,
    DateTime occurredAt, {
    Packs? packs,
    Packs typed = const {},
  }) async {
    final id = _newId();
    final rows = await txn.query(
      'products',
      where: 'id = ? AND shop_id = ?',
      whereArgs: [productId, shopId],
    );
    final product = rows.isEmpty ? null : _productOf(rows.first);
    final sizes = product?.packSizes ?? const {};
    final plan = sizes.isEmpty
        ? const <String, double>{}
        : packs ??
              packPlanFor(
                sizes,
                await _stock(txn, shopId, productId),
                await _sealed(txn, shopId, productId),
                quantityChange,
                typed: typed,
              );
    final legacy = product != null && product.hasPack ? product.packUnit : '';
    final rest = {...plan}..remove(legacy);
    await txn.insert('inventory_movements', {
      'pack_change': plan[legacy] ?? 0,
      'unit_packs': rest.isEmpty ? '' : jsonEncode(rest),
      'id': id,
      'shop_id': shopId,
      'product_id': productId,
      'transaction_id': transactionId,
      'quantity_change': quantityChange,
      'reason': reason,
      'note': note,
      'occurred_at': occurredAt.toIso8601String(),
    });
    return id;
  }

  Future<void> _enqueue(
    Transaction txn,
    String shopId,
    String opType,
    String entityId,
    Map<String, Object?> payload,
  ) => _insertOperation(txn, shopId, opType, entityId, payload, DateTime.now());

  static Future<void> _insertOperation(
    DatabaseExecutor db,
    String shopId,
    String opType,
    String entityId,
    Map<String, Object?> payload,
    DateTime createdAt,
  ) => db.insert('sync_outbox', {
    'op_id': newClientId(),
    'shop_id': shopId,
    'op_type': opType,
    'entity_id': entityId,
    'payload': jsonEncode(payload),
    'created_at': _utc(createdAt),
    'status': 'PENDING',
  });

  /// Server timestamps are UTC; local rows keep device-local time.
  static String _utc(DateTime value) => value.toUtc().toIso8601String();

  @override
  Future<List<OutboxOperation>> pendingOperations(
    String shopId, {
    int limit = 100,
  }) async {
    final db = await _database;
    final rows = await db.query(
      'sync_outbox',
      where: "shop_id = ? AND status = 'PENDING'",
      whereArgs: [shopId],
      orderBy: 'rowid ASC',
      limit: limit,
    );
    return rows
        .map(
          (row) => OutboxOperation(
            opId: row['op_id']! as String,
            type: row['op_type']! as String,
            payload: (jsonDecode(row['payload']! as String) as Map)
                .cast<String, Object?>(),
            createdAt: DateTime.parse(row['created_at']! as String),
          ),
        )
        .toList();
  }

  @override
  Future<void> recordOutcomes(
    String shopId,
    List<OutboxOutcome> outcomes,
  ) async {
    final db = await _database;
    await db.transaction((txn) async {
      for (final outcome in outcomes) {
        await txn.rawUpdate(
          'UPDATE sync_outbox SET status = ?, last_error = ?, attempts = attempts + 1 '
          'WHERE op_id = ? AND shop_id = ?',
          [outcome.status, outcome.errorId, outcome.opId, shopId],
        );
        if (outcome.status != 'SYNCED') continue;
        final rows = await txn.query(
          'sync_outbox',
          columns: ['op_type', 'entity_id'],
          where: 'op_id = ?',
          whereArgs: [outcome.opId],
        );
        if (rows.isEmpty) continue;
        final table = switch (rows.first['op_type']) {
          'transaction.create' => 'transactions',
          'payment.create' => 'payments',
          _ => null,
        };
        if (table != null) {
          await txn.update(
            table,
            {'sync_status': 'SYNCED'},
            where: 'id = ? AND shop_id = ?',
            whereArgs: [rows.first['entity_id'], shopId],
          );
        }
      }
    });
  }

  @override
  Future<List<String>> productsMissingPhoto(String shopId) async {
    final rows = await (await _database).query(
      'products',
      columns: ['id'],
      where: 'shop_id = ? AND image_id IS NOT NULL AND image IS NULL',
      whereArgs: [shopId],
    );
    return [for (final row in rows) row['id']! as String];
  }

  @override
  Future<void> savePhoto(
    String shopId,
    String productId,
    String imageId,
    Uint8List image,
  ) async {
    await (await _database).update(
      'products',
      {'image': image},
      where: 'shop_id = ? AND id = ? AND image_id = ?',
      whereArgs: [shopId, productId, imageId],
    );
  }

  @override
  Future<bool> applySnapshot(
    String shopId,
    Map<String, dynamic> snapshot,
  ) async {
    final db = await _database;
    // Server times are UTC; stored like local writes (local ISO) so ordering by text stays correct.
    String local(Object? iso) =>
        DateTime.parse(iso! as String).toLocal().toIso8601String();
    List<Map<String, dynamic>> rows(String key) =>
        (snapshot[key] as List? ?? const []).cast<Map<String, dynamic>>();
    final since = local(snapshot['since']);
    return db.transaction((txn) async {
      // Only entries still waiting to upload block the download. One the server refused for good (FAILED)
      // stays in the outbox with its payload, but no longer freezes this device on old data forever.
      final unsent = Sqflite.firstIntValue(
        await txn.rawQuery(
          "SELECT COUNT(*) FROM sync_outbox WHERE shop_id = ? AND status = 'PENDING'",
          [shopId],
        ),
      );
      if ((unsent ?? 0) > 0) return false;
      // Snapshots carry only photo ids; photos already on this device are kept.
      final photos = {
        for (final row in await txn.query(
          'products',
          columns: ['image_id', 'image'],
          where: 'shop_id = ? AND image IS NOT NULL',
          whereArgs: [shopId],
        ))
          row['image_id']: row['image'],
      };
      for (final table in [
        'customers',
        'suppliers',
        'products',
        'price_history',
        'transactions',
        'transaction_items',
        'inventory_movements',
        'payments',
        'ledger_entries',
      ]) {
        await txn.delete(table, where: 'shop_id = ?', whereArgs: [shopId]);
      }
      Future<void> put(String table, Map<String, Object?> values) => txn.insert(
        table,
        {'shop_id': shopId, ...values},
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
      for (final c in rows('customers')) {
        await put('customers', {
          'id': c['id'],
          'name': c['name'],
          'phone': c['phone'] ?? '',
          'address': c['address'] ?? '',
          'active': c['active'] == true ? 1 : 0,
          'account_name': c['account_name'] ?? '',
        });
      }
      for (final x in rows('suppliers')) {
        await put('suppliers', {
          'id': x['id'],
          'name': x['name'],
          'contact_person': x['contact_person'] ?? '',
          'phone': x['phone'] ?? '',
          'email': x['email'] ?? '',
          'address': x['address'] ?? '',
          'active': x['active'] == true ? 1 : 0,
        });
      }
      for (final p in rows('products')) {
        await put('products', {
          'id': p['id'],
          'name': p['name'],
          'category': p['category'],
          'unit': p['unit'],
          'purchase_price_paisa': p['purchase_price_paisa'],
          'selling_price_paisa': p['selling_price_paisa'],
          'minimum_stock': p['minimum_stock'],
          'active': p['active'] == true ? 1 : 0,
          'created_at': local(p['created_at']),
          'supplier_id': p['supplier_id'],
          'image_id': p['image_id'],
          'image': photos[p['image_id']],
          'base_name': p['base_name'] ?? '',
          'variant': p['variant'] ?? '',
          'brand': p['brand'] ?? '',
          'pack_unit': p['pack_unit'] ?? '',
          'pack_quantity': p['pack_quantity'] ?? 0,
          'pack_selling_price_paisa': p['pack_selling_price_paisa'] ?? 0,
          'unit_config': jsonEncode(p['unit_config'] ?? const {}),
        });
      }
      for (final h in rows('price_history')) {
        await put('price_history', {
          'id': h['id'],
          'product_id': h['product_id'],
          'purchase_price_paisa': h['purchase_price_paisa'],
          'selling_price_paisa': h['selling_price_paisa'],
          'effective_at': local(h['effective_at']),
        });
      }
      // History before the window arrives folded into one opening row per party or product.
      for (final b in rows('opening_balances')) {
        await put('ledger_entries', {
          'id': 'opening-${b['party_type']}-${b['party_id']}',
          'party_type': b['party_type'],
          'party_id': b['party_id'],
          'description': 'Balance brought forward',
          'delta_paisa': b['delta_paisa'],
          'occurred_at': since,
          'sync_status': 'SYNCED',
        });
      }
      for (final b in rows('opening_stock')) {
        await put('inventory_movements', {
          'id': 'opening-${b['product_id']}',
          'product_id': b['product_id'],
          'quantity_change': b['quantity'],
          'pack_change': b['packs'] ?? 0,
          'unit_packs': (b['unit_packs'] as Map? ?? const {}).isEmpty
              ? ''
              : jsonEncode(b['unit_packs']),
          'reason': 'Balance brought forward',
          'occurred_at': since,
        });
      }
      for (final e in rows('ledger_entries')) {
        await put('ledger_entries', {
          'id': e['id'],
          'party_type': e['party_type'],
          'party_id': e['party_id'],
          'description': e['description'],
          'delta_paisa': e['delta_paisa'],
          'occurred_at': local(e['occurred_at']),
          'sync_status': 'SYNCED',
        });
      }
      for (final m in rows('inventory_movements')) {
        await put('inventory_movements', {
          'id': m['id'],
          'product_id': m['product_id'],
          'transaction_id': m['transaction_id'],
          'quantity_change': m['quantity_change'],
          'pack_change': m['pack_change'] ?? 0,
          'unit_packs': m['unit_packs'] ?? '',
          'reason': m['reason'],
          'note': m['note'] ?? '',
          'occurred_at': local(m['occurred_at']),
        });
      }
      for (final t in rows('transactions')) {
        await put('transactions', {
          'id': t['id'],
          'kind': t['kind'],
          'party_id': t['party_id'],
          'party_name': t['party_name'],
          'total_paisa': t['total_paisa'],
          'paid_paisa': t['paid_paisa'],
          'due_paisa': t['due_paisa'],
          'occurred_at': local(t['occurred_at']),
          'note': t['note'] ?? '',
          'payment_method': t['payment_method'],
          'sync_status': 'SYNCED',
          'cancelled': t['cancelled'] == true ? 1 : 0,
          'returns_id': t['returns_id'],
        });
        for (final i in (t['items'] as List).cast<Map<String, dynamic>>()) {
          await put('transaction_items', {
            'id': i['id'],
            'transaction_id': t['id'],
            'product_id': i['product_id'],
            'quantity': i['quantity'],
            'unit_price_paisa': i['unit_price_paisa'],
            'total_paisa': i['total_paisa'],
            'entered_quantity': i['entered_quantity'],
            'entered_unit': i['entered_unit'] ?? '',
            'unit_factor': i['unit_factor'],
            'entered_price_paisa': i['entered_price_paisa'],
          });
        }
      }
      for (final p in rows('payments')) {
        await put('payments', {
          'id': p['id'],
          'direction': p['direction'],
          'party_id': p['party_id'],
          'party_name': p['party_name'],
          'amount_paisa': p['amount_paisa'],
          'method': p['method'],
          'reference': p['reference'] ?? '',
          'note': p['note'] ?? '',
          'occurred_at': local(p['occurred_at']),
          'sync_status': 'SYNCED',
        });
      }
      return true;
    });
  }

  static Future<void> _createOutboxTable(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE sync_outbox (
        op_id TEXT PRIMARY KEY, shop_id TEXT NOT NULL, op_type TEXT NOT NULL,
        entity_id TEXT NOT NULL, payload TEXT NOT NULL, created_at TEXT NOT NULL,
        status TEXT NOT NULL DEFAULT 'PENDING', attempts INTEGER NOT NULL DEFAULT 0,
        last_error TEXT
      )
    ''');
    await db.execute(
      'CREATE INDEX idx_outbox_shop ON sync_outbox(shop_id, status)',
    );
  }

  /// Schema v3: the v2 sync_queue kept one row per entity (later edits replaced earlier ones), so it
  /// cannot be replayed. No data has ever been uploaded, so rebuild the outbox from all local records,
  /// oldest first. The old sync_queue table is left untouched.
  static Future<void> _rebuildOutbox(DatabaseExecutor db) async {
    DateTime at(Object? value) => DateTime.parse(value! as String);
    final events = <(DateTime, String, String, String, Map<String, Object?>)>[];
    final firstStamp = DateTime.fromMillisecondsSinceEpoch(0);

    for (final c in await db.query('customers')) {
      final opening = await db.rawQuery(
        "SELECT COALESCE(SUM(delta_paisa), 0) v FROM ledger_entries WHERE party_id = ? AND party_type = 'customer' AND description = 'Opening due'",
        [c['id']],
      );
      // Inactive customers are created active and deactivated last, after their dues settle.
      events.add((
        firstStamp,
        c['shop_id']! as String,
        'customer.upsert',
        c['id']! as String,
        {
          'id': c['id'],
          'name': c['name'],
          'phone': c['phone'],
          'address': c['address'],
          'active': true,
          'opening_due_paisa': opening.first['v'],
        },
      ));
      if (c['active'] != 1) {
        events.add((
          DateTime(9999),
          c['shop_id']! as String,
          'customer.set_active',
          c['id']! as String,
          {'id': c['id'], 'active': false},
        ));
      }
    }
    for (final s in await db.query('suppliers')) {
      events.add((
        firstStamp,
        s['shop_id']! as String,
        'supplier.upsert',
        s['id']! as String,
        {
          'id': s['id'],
          'name': s['name'],
          'contact_person': s['contact_person'],
          'phone': s['phone'],
          'email': s['email'],
          'address': s['address'],
          'active': s['active'] == 1,
        },
      ));
    }
    for (final p in await db.query('products')) {
      final opening = await db.rawQuery(
        "SELECT COALESCE(SUM(quantity_change), 0) v FROM inventory_movements WHERE product_id = ? AND reason = 'Opening stock'",
        [p['id']],
      );
      events.add((
        at(p['created_at']),
        p['shop_id']! as String,
        'product.upsert',
        p['id']! as String,
        {
          'id': p['id'],
          'name': p['name'],
          'category': p['category'],
          'unit': p['unit'],
          'purchase_price_paisa': p['purchase_price_paisa'],
          'selling_price_paisa': p['selling_price_paisa'],
          'minimum_stock': p['minimum_stock'],
          'active': p['active'] == 1,
          'opening_stock': opening.first['v'],
        },
      ));
    }
    for (final t in await db.query('transactions')) {
      final items = await db.query(
        'transaction_items',
        where: 'transaction_id = ?',
        whereArgs: [t['id']],
      );
      final kind = t['kind']! as String;
      final note = t['note']! as String;
      final cancelMark = note.indexOf(' | Cancelled: ');
      final baseNote = cancelMark < 0 ? note : note.substring(0, cancelMark);
      final category = kind == 'expense' ? baseNote.split(': ').first : '';
      events.add((
        at(t['occurred_at']),
        t['shop_id']! as String,
        'transaction.create',
        t['id']! as String,
        {
          'id': t['id'],
          'kind': kind,
          'customer_id': kind == 'sale' ? t['party_id'] : null,
          'supplier_id': kind == 'purchase' ? t['party_id'] : null,
          'items': [
            for (final i in items)
              {
                'product_id': i['product_id'],
                'quantity': i['quantity'],
                'unit_price_paisa': i['unit_price_paisa'],
              },
          ],
          'paid_paisa': t['paid_paisa'],
          'payment_method': t['payment_method'],
          'expense_category': category,
          'expense_amount_paisa': kind == 'expense' ? t['total_paisa'] : 0,
          'note': kind == 'expense'
              ? baseNote.substring(category.length).replaceFirst(': ', '')
              : baseNote,
          'occurred_at': _utc(at(t['occurred_at'])),
        },
      ));
      if (t['cancelled'] == 1) {
        final when = await db.rawQuery(
          "SELECT MAX(occurred_at) v FROM inventory_movements WHERE transaction_id = ? AND reason LIKE 'Cancellation:%'",
          [t['id']],
        );
        final cancelledAt = when.first['v'] == null
            ? at(t['occurred_at']).add(const Duration(milliseconds: 1))
            : at(when.first['v']);
        events.add((
          cancelledAt,
          t['shop_id']! as String,
          'transaction.cancel',
          t['id']! as String,
          {
            'id': t['id'],
            'reason': cancelMark < 0
                ? 'Cancelled'
                : note.substring(cancelMark + 14),
          },
        ));
      }
    }
    for (final p in await db.query('payments')) {
      events.add((
        at(p['occurred_at']),
        p['shop_id']! as String,
        'payment.create',
        p['id']! as String,
        {
          'id': p['id'],
          'direction': p['direction'],
          'party_id': p['party_id'],
          'amount_paisa': p['amount_paisa'],
          'method': p['method'],
          'reference': p['reference'],
          'note': p['note'],
          'occurred_at': _utc(at(p['occurred_at'])),
        },
      ));
    }
    for (final m in await db.query(
      'inventory_movements',
      where: "transaction_id IS NULL AND reason <> 'Opening stock'",
    )) {
      events.add((
        at(m['occurred_at']),
        m['shop_id']! as String,
        'stock.adjust',
        m['product_id']! as String,
        {
          'id': m['id'],
          'product_id': m['product_id'],
          'quantity_change': m['quantity_change'],
          'reason': m['reason'],
          'note': m['note'],
          'occurred_at': _utc(at(m['occurred_at'])),
        },
      ));
    }
    for (final l in await db.query(
      'ledger_entries',
      where: "description LIKE 'Adjustment: %'",
    )) {
      events.add((
        at(l['occurred_at']),
        l['shop_id']! as String,
        'due.adjust',
        l['party_id']! as String,
        {
          'id': l['id'],
          'party_type': l['party_type'],
          'party_id': l['party_id'],
          'delta_paisa': l['delta_paisa'],
          'reason': (l['description']! as String).substring(
            'Adjustment: '.length,
          ),
          'occurred_at': _utc(at(l['occurred_at'])),
        },
      ));
    }
    // Stable sort keeps master data (same first timestamp) in insertion order.
    final ordered = [for (var i = 0; i < events.length; i++) (i, events[i])]
      ..sort((a, b) {
        final byTime = a.$2.$1.compareTo(b.$2.$1);
        return byTime != 0 ? byTime : a.$1.compareTo(b.$1);
      });
    for (final (_, e) in ordered) {
      await _insertOperation(db, e.$2, e.$3, e.$4, e.$5, DateTime.now());
    }
  }

  void _validateDraft(TransactionDraft draft) {
    if (!const {
      'CASH',
      'BANK',
      'MOBILE_BANKING',
      'OTHER',
    }.contains(draft.paymentMethod)) {
      throw ArgumentError('Choose a valid payment method.');
    }
    if (draft.kind == TransactionKind.expense) {
      if (draft.items.isNotEmpty ||
          draft.expenseAmountPaisa <= 0 ||
          draft.expenseCategory.trim().isEmpty) {
        throw ArgumentError(
          'Expense requires a positive amount and category, not product items.',
        );
      }
    } else if (draft.items.isEmpty ||
        draft.items.any(
          (item) => item.quantity <= 0 || item.unitPricePaisa < 0,
        )) {
      throw ArgumentError(
        'A sale or purchase requires valid product quantities and prices.',
      );
    }
    if (draft.paidPaisa < 0 || draft.paidPaisa > draft.totalPaisa) {
      throw ArgumentError(
        'Paid amount must be between zero and transaction total.',
      );
    }
    if ((draft.kind == TransactionKind.expense && draft.duePaisa > 0) ||
        (draft.kind == TransactionKind.sale &&
            draft.duePaisa > 0 &&
            draft.customerId == null) ||
        (draft.kind == TransactionKind.purchase && draft.supplierId == null)) {
      throw ArgumentError(
        'Expenses must be paid in full; purchases require a supplier, and credit sales require a customer.',
      );
    }
  }

  String _newId() => newClientId();

  Future<void> _createNotificationsTable(DatabaseExecutor db) => db.execute('''
    CREATE TABLE notifications (
      id TEXT PRIMARY KEY, shop_id TEXT NOT NULL, type TEXT NOT NULL,
      target_id TEXT NOT NULL, target_name TEXT NOT NULL,
      created_at TEXT NOT NULL, read_at TEXT
    )
  ''');
}
