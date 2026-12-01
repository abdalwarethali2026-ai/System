import 'dart:convert';
import 'dart:math';
import 'package:cryptography/cryptography.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

class AppDatabase {
  AppDatabase._();
  static final AppDatabase instance = AppDatabase._();

  static const _databaseName = 'smart_accountant.db';
  static const _databaseVersion = 3;

  Database? _db;

  Future<Database> get database async {
    if (_db != null) return _db!;
    final dbPath = await getDatabasesPath();
    final path = p.join(dbPath, _databaseName);
    _db = await openDatabase(
      path,
      version: _databaseVersion,
      onConfigure: (db) async {
        await db.execute('PRAGMA foreign_keys = ON');
      },
      onCreate: (db, version) async {
        await _createSchema(db, version);
        await _createAuthTables(db);
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await db.execute('CREATE INDEX IF NOT EXISTS idx_parties_company ON parties(company_id)');
          await db.execute('CREATE INDEX IF NOT EXISTS idx_cashboxes_company ON cashboxes(company_id)');
          await db.execute('CREATE INDEX IF NOT EXISTS idx_journal_status ON journal_entries(company_id, status)');
        }
        if (oldVersion < 3) {
          await db.execute('''
            CREATE TABLE exchange_rates (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              company_id INTEGER NOT NULL,
              currency_code TEXT NOT NULL,
              rate REAL NOT NULL CHECK(rate > 0),
              effective_date TEXT NOT NULL,
              created_at TEXT NOT NULL,
              UNIQUE(company_id, currency_code, effective_date),
              FOREIGN KEY(company_id) REFERENCES companies(id) ON DELETE CASCADE
            )
          ''');
        }
        await _createAuthTables(db);
      },
    );
    return _db!;
  }

  Future<void> _createSchema(Database db, int version) async {
    await db.execute('''
      CREATE TABLE companies (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        base_currency TEXT NOT NULL,
        address TEXT,
        phone TEXT,
        tax_number TEXT,
        created_at TEXT NOT NULL,
        is_active INTEGER NOT NULL DEFAULT 1
      )
    ''');

    await db.execute('''
      CREATE TABLE fiscal_years (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        company_id INTEGER NOT NULL,
        name TEXT NOT NULL,
        start_date TEXT NOT NULL,
        end_date TEXT NOT NULL,
        is_closed INTEGER NOT NULL DEFAULT 0,
        FOREIGN KEY(company_id) REFERENCES companies(id) ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE TABLE currencies (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        company_id INTEGER NOT NULL,
        code TEXT NOT NULL,
        name TEXT NOT NULL,
        decimal_places INTEGER NOT NULL DEFAULT 2,
        is_base INTEGER NOT NULL DEFAULT 0,
        UNIQUE(company_id, code),
        FOREIGN KEY(company_id) REFERENCES companies(id) ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE TABLE exchange_rates (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        company_id INTEGER NOT NULL,
        currency_code TEXT NOT NULL,
        rate REAL NOT NULL CHECK(rate > 0),
        effective_date TEXT NOT NULL,
        created_at TEXT NOT NULL,
        UNIQUE(company_id, currency_code, effective_date),
        FOREIGN KEY(company_id) REFERENCES companies(id) ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE TABLE accounts (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        company_id INTEGER NOT NULL,
        parent_id INTEGER,
        account_code TEXT NOT NULL,
        account_name TEXT NOT NULL,
        account_type TEXT NOT NULL,
        normal_balance TEXT NOT NULL,
        is_postable INTEGER NOT NULL DEFAULT 1,
        is_active INTEGER NOT NULL DEFAULT 1,
        UNIQUE(company_id, account_code),
        FOREIGN KEY(company_id) REFERENCES companies(id) ON DELETE CASCADE,
        FOREIGN KEY(parent_id) REFERENCES accounts(id)
      )
    ''');

    await db.execute('''
      CREATE TABLE parties (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        company_id INTEGER NOT NULL,
        party_type TEXT NOT NULL,
        name TEXT NOT NULL,
        phone TEXT,
        address TEXT,
        opening_balance REAL NOT NULL DEFAULT 0,
        currency_code TEXT,
        FOREIGN KEY(company_id) REFERENCES companies(id) ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE TABLE cashboxes (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        company_id INTEGER NOT NULL,
        account_id INTEGER,
        name TEXT NOT NULL,
        currency_code TEXT NOT NULL,
        opening_balance REAL NOT NULL DEFAULT 0,
        is_active INTEGER NOT NULL DEFAULT 1,
        FOREIGN KEY(company_id) REFERENCES companies(id) ON DELETE CASCADE,
        FOREIGN KEY(account_id) REFERENCES accounts(id)
      )
    ''');

    await db.execute('''
      CREATE TABLE vouchers (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        company_id INTEGER NOT NULL,
        voucher_type TEXT NOT NULL,
        voucher_no TEXT NOT NULL,
        voucher_date TEXT NOT NULL,
        currency_code TEXT NOT NULL,
        exchange_rate REAL NOT NULL DEFAULT 1,
        party_id INTEGER,
        cashbox_id INTEGER,
        description TEXT,
        total_amount REAL NOT NULL,
        status TEXT NOT NULL DEFAULT 'draft',
        created_at TEXT NOT NULL,
        UNIQUE(company_id, voucher_type, voucher_no),
        FOREIGN KEY(company_id) REFERENCES companies(id) ON DELETE CASCADE,
        FOREIGN KEY(party_id) REFERENCES parties(id),
        FOREIGN KEY(cashbox_id) REFERENCES cashboxes(id)
      )
    ''');

    await db.execute('''
      CREATE TABLE journal_entries (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        company_id INTEGER NOT NULL,
        entry_no TEXT NOT NULL,
        entry_date TEXT NOT NULL,
        description TEXT,
        source_type TEXT,
        source_id INTEGER,
        status TEXT NOT NULL DEFAULT 'draft',
        created_at TEXT NOT NULL,
        UNIQUE(company_id, entry_no),
        FOREIGN KEY(company_id) REFERENCES companies(id) ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE TABLE journal_lines (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        journal_entry_id INTEGER NOT NULL,
        account_id INTEGER NOT NULL,
        party_id INTEGER,
        currency_code TEXT NOT NULL,
        exchange_rate REAL NOT NULL DEFAULT 1,
        debit REAL NOT NULL DEFAULT 0,
        credit REAL NOT NULL DEFAULT 0,
        debit_base REAL NOT NULL DEFAULT 0,
        credit_base REAL NOT NULL DEFAULT 0,
        description TEXT,
        FOREIGN KEY(journal_entry_id) REFERENCES journal_entries(id) ON DELETE CASCADE,
        FOREIGN KEY(account_id) REFERENCES accounts(id),
        FOREIGN KEY(party_id) REFERENCES parties(id),
        CHECK(debit >= 0 AND credit >= 0),
        CHECK(NOT (debit > 0 AND credit > 0))
      )
    ''');

    await db.execute('''
      CREATE TABLE app_sequences (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        company_id INTEGER NOT NULL,
        sequence_type TEXT NOT NULL,
        last_number INTEGER NOT NULL DEFAULT 0,
        UNIQUE(company_id, sequence_type),
        FOREIGN KEY(company_id) REFERENCES companies(id) ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE TABLE audit_log (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        company_id INTEGER NOT NULL,
        action TEXT NOT NULL,
        table_name TEXT NOT NULL,
        record_id INTEGER,
        details TEXT,
        created_at TEXT NOT NULL,
        FOREIGN KEY(company_id) REFERENCES companies(id) ON DELETE CASCADE
      )
    ''');

    await db.execute(
      'CREATE INDEX idx_accounts_company ON accounts(company_id)',
    );
    await db.execute(
      'CREATE INDEX idx_vouchers_company_date ON vouchers(company_id, voucher_date)',
    );
    await db.execute(
      'CREATE INDEX idx_journal_company_date ON journal_entries(company_id, entry_date)',
    );
    await db.execute(
      'CREATE INDEX idx_journal_lines_entry ON journal_lines(journal_entry_id)',
    );
    await _createAuthTables(db);
  }

  Future<void> _createAuthTables(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS users (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        username TEXT NOT NULL UNIQUE,
        full_name TEXT NOT NULL,
        password_hash TEXT NOT NULL,
        password_salt TEXT NOT NULL,
        role TEXT NOT NULL,
        is_active INTEGER NOT NULL DEFAULT 1,
        created_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS user_companies (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        user_id INTEGER NOT NULL,
        company_id INTEGER NOT NULL,
        UNIQUE(user_id, company_id),
        FOREIGN KEY(user_id) REFERENCES users(id) ON DELETE CASCADE,
        FOREIGN KEY(company_id) REFERENCES companies(id) ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS permissions (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        role TEXT NOT NULL,
        module TEXT NOT NULL,
        can_view INTEGER NOT NULL DEFAULT 0,
        can_add INTEGER NOT NULL DEFAULT 0,
        can_edit INTEGER NOT NULL DEFAULT 0,
        can_delete INTEGER NOT NULL DEFAULT 0,
        can_approve INTEGER NOT NULL DEFAULT 0,
        can_post INTEGER NOT NULL DEFAULT 0,
        can_print INTEGER NOT NULL DEFAULT 0,
        can_export INTEGER NOT NULL DEFAULT 0,
        UNIQUE(role, module)
      )
    ''');
  }

  final Pbkdf2 _passwordHasher = Pbkdf2(
    macAlgorithm: Hmac.sha256(),
    iterations: 100000,
    bits: 256,
  );

  Future<String> _hashPassword(String password, String salt) async {
    final key = await _passwordHasher.deriveKey(
      secretKey: SecretKey(utf8.encode(password)),
      nonce: base64Decode(salt),
    );
    return base64Encode(await key.extractBytes());
  }

  Future<int> createFirstAdmin({
    required String username,
    required String fullName,
    required String password,
  }) async {
    if (username.trim().isEmpty ||
        fullName.trim().isEmpty ||
        password.length < 10) {
      throw Exception('تحقق من البيانات واجعل كلمة المرور 10 أحرف على الأقل');
    }

    final db = await database;
    final salt = base64Encode(
      List<int>.generate(16, (_) => Random.secure().nextInt(256)),
    );
    final hash = await _hashPassword(password, salt);

    return db.transaction((txn) async {
      final count = Sqflite.firstIntValue(
        await txn.rawQuery('SELECT COUNT(*) FROM users'),
      ) ?? 0;

      if (count > 0) {
        throw Exception('يوجد مستخدم مسجل مسبقاً');
      }

      return txn.insert('users', {
        'username': username.trim(),
        'full_name': fullName.trim(),
        'password_hash': hash,
        'password_salt': salt,
        'role': 'admin',
        'is_active': 1,
        'created_at': DateTime.now().toIso8601String(),
      });
    });
  }

  Future<Map<String, Object?>?> login({
    required String username,
    required String password,
  }) async {
    final db = await database;
    final rows = await db.query(
      'users',
      where: 'username = ? AND is_active = 1',
      whereArgs: [username.trim()],
      limit: 1,
    );

    if (rows.isEmpty) return null;

    final user = rows.first;
    final hash = await _hashPassword(
      password,
      user['password_salt'] as String,
    );

    if (hash != user['password_hash']) return null;

    return {
      'id': user['id'],
      'username': user['username'],
      'full_name': user['full_name'],
      'role': user['role'],
    };
  }

  Future<int> createCompany({
    required String name,
    required String baseCurrency,
  }) async {
    final db = await database;
    return db.transaction((txn) async {
      final now = DateTime.now().toIso8601String();
      final companyId = await txn.insert('companies', {
        'name': name,
        'base_currency': baseCurrency,
        'created_at': now,
      });
      await txn.insert('currencies', {
        'company_id': companyId,
        'code': baseCurrency,
        'name': baseCurrency,
        'decimal_places': 2,
        'is_base': 1,
      });
      return companyId;
    });
  }


  Future<int> addCurrency({
    required int companyId,
    required String code,
    required String name,
    int decimalPlaces = 2,
  }) async {
    final currencyCode = code.trim().toUpperCase();
    final currencyName = name.trim();

    if (currencyCode.isEmpty || currencyName.isEmpty) {
      throw Exception('أدخل رمز العملة واسمها');
    }
    if (decimalPlaces < 0 || decimalPlaces > 6) {
      throw Exception('عدد الخانات العشرية غير صحيح');
    }

    final db = await database;
    final company = await db.query(
      'companies',
      columns: ['id'],
      where: 'id = ?',
      whereArgs: [companyId],
      limit: 1,
    );
    if (company.isEmpty) throw Exception('الشركة غير موجودة');

    final existing = await db.query(
      'currencies',
      columns: ['id'],
      where: 'company_id = ? AND code = ?',
      whereArgs: [companyId, currencyCode],
      limit: 1,
    );
    if (existing.isNotEmpty) throw Exception('العملة مسجلة مسبقاً');

    return db.insert('currencies', {
      'company_id': companyId,
      'code': currencyCode,
      'name': currencyName,
      'decimal_places': decimalPlaces,
      'is_base': 0,
    });
  }

  Future<List<Map<String, Object?>>> getCompanies() async {
    final db = await database;
    return db.query(
      'companies',
      where: 'is_active = 1',
      orderBy: 'name COLLATE NOCASE',
    );
  }

  Future<List<Map<String, Object?>>> getRows(String table, int companyId) async {
    final db = await database;
    return db.query(table, where: 'company_id = ?', whereArgs: [companyId], orderBy: 'id DESC');
  }

  Future<int> addAccount({required int companyId, required String code, required String name, required String type, required String normalBalance, int? parentId}) async {
    final db = await database;
    return db.transaction((txn) async {
      final id = await txn.insert('accounts', {
        'company_id': companyId, 'parent_id': parentId, 'account_code': code,
        'account_name': name, 'account_type': type, 'normal_balance': normalBalance,
        'is_postable': 1, 'is_active': 1,
      });
      await txn.insert('audit_log', {'company_id': companyId, 'action': 'إضافة حساب', 'table_name': 'accounts', 'record_id': id, 'details': '$code - $name', 'created_at': DateTime.now().toIso8601String()});
      return id;
    });
  }

  Future<int> addParty({required int companyId, required String type, required String name, String? phone, String? address}) async {
    final db = await database;
    return db.insert('parties', {'company_id': companyId, 'party_type': type, 'name': name, 'phone': phone, 'address': address});
  }

  Future<int> addCashbox({required int companyId, required String name, required String currency}) async {
    final db = await database;
    return db.insert('cashboxes', {'company_id': companyId, 'name': name, 'currency_code': currency, 'opening_balance': 0, 'is_active': 1});
  }


  Future<int> saveExchangeRate({
    required int companyId,
    required String currencyCode,
    required double rate,
    required String effectiveDate,
  }) async {
    if (rate <= 0) {
      throw Exception('سعر الصرف يجب أن يكون أكبر من صفر');
    }

    final db = await database;
    final code = currencyCode.trim().toUpperCase();

    final company = await db.query(
      'companies',
      columns: ['base_currency'],
      where: 'id = ?',
      whereArgs: [companyId],
      limit: 1,
    );
    if (company.isEmpty) throw Exception('الشركة غير موجودة');

    if (code == company.first['base_currency']) {
      if (rate != 1) throw Exception('سعر العملة الأساسية يجب أن يساوي 1');
      return 0;
    }

    final currency = await db.query(
      'currencies',
      columns: ['id'],
      where: 'company_id = ? AND code = ?',
      whereArgs: [companyId, code],
      limit: 1,
    );
    if (currency.isEmpty) throw Exception('العملة غير معرفة لهذه الشركة');

    return db.insert(
      'exchange_rates',
      {
        'company_id': companyId,
        'currency_code': code,
        'rate': rate,
        'effective_date': effectiveDate,
        'created_at': DateTime.now().toIso8601String(),
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<double> getExchangeRate({
    required int companyId,
    required String currencyCode,
    required String date,
  }) async {
    final db = await database;
    final code = currencyCode.trim().toUpperCase();

    final company = await db.query(
      'companies',
      columns: ['base_currency'],
      where: 'id = ?',
      whereArgs: [companyId],
      limit: 1,
    );
    if (company.isEmpty) throw Exception('الشركة غير موجودة');

    if (code == company.first['base_currency']) return 1;

    final rows = await db.query(
      'exchange_rates',
      columns: ['rate'],
      where: 'company_id = ? AND currency_code = ? AND effective_date <= ?',
      whereArgs: [companyId, code, date],
      orderBy: 'effective_date DESC, id DESC',
      limit: 1,
    );

    if (rows.isEmpty) {
      throw Exception('لا يوجد سعر صرف مسجل للعملة $code بتاريخ $date');
    }

    return (rows.first['rate'] as num).toDouble();
  }

  Future<int> createJournal({
    required int companyId,
    required String date,
    required String description,
    required List<Map<String, Object?>> lines,
  }) async {
    if (lines.length < 2) {
      throw Exception('القيد يجب أن يحتوي على سطرين على الأقل');
    }

    final db = await database;

    return db.transaction((txn) async {
      final companies = await txn.query(
        'companies',
        columns: ['base_currency'],
        where: 'id = ?',
        whereArgs: [companyId],
        limit: 1,
      );

      if (companies.isEmpty) throw Exception('الشركة غير موجودة');

      final baseCurrency =
          (companies.first['base_currency'] as String).toUpperCase();

      double totalDebitBase = 0;
      double totalCreditBase = 0;
      final preparedLines = <Map<String, Object?>>[];

      for (final line in lines) {
        final accountId = line['account_id'];
        final currencyCode =
            (line['currency_code'] as String?)?.trim().toUpperCase();

        final debit = (line['debit'] as num?)?.toDouble() ?? 0;
        final credit = (line['credit'] as num?)?.toDouble() ?? 0;

        if (accountId == null || currencyCode == null || currencyCode.isEmpty) {
          throw Exception('بيانات الحساب أو العملة ناقصة');
        }

        if (debit < 0 || credit < 0 ||
            (debit > 0 && credit > 0) ||
            (debit == 0 && credit == 0)) {
          throw Exception('تحقق من مبالغ المدين والدائن');
        }

        final accounts = await txn.query(
          'accounts',
          columns: ['id'],
          where: 'id = ? AND company_id = ? AND is_active = 1 AND is_postable = 1',
          whereArgs: [accountId, companyId],
          limit: 1,
        );

        if (accounts.isEmpty) {
          throw Exception('الحساب غير موجود أو غير نشط أو غير قابل للترحيل');
        }

        final currencies = await txn.query(
          'currencies',
          columns: ['id'],
          where: 'company_id = ? AND code = ?',
          whereArgs: [companyId, currencyCode],
          limit: 1,
        );

        if (currencies.isEmpty) {
          throw Exception('العملة $currencyCode غير معرفة لهذه الشركة');
        }

        double rate = 1;

        if (currencyCode != baseCurrency) {
          final rates = await txn.query(
            'exchange_rates',
            columns: ['rate'],
            where: 'company_id = ? AND currency_code = ? AND effective_date <= ?',
            whereArgs: [companyId, currencyCode, date],
            orderBy: 'effective_date DESC, id DESC',
            limit: 1,
          );

          if (rates.isEmpty) {
            throw Exception('لا يوجد سعر صرف للعملة $currencyCode بتاريخ $date');
          }

          rate = (rates.first['rate'] as num).toDouble();
          if (rate <= 0) throw Exception('سعر الصرف غير صحيح');
        }

        final debitBase = debit * rate;
        final creditBase = credit * rate;

        totalDebitBase += debitBase;
        totalCreditBase += creditBase;

        preparedLines.add({
          'account_id': accountId,
          'currency_code': currencyCode,
          'exchange_rate': rate,
          'debit': debit,
          'credit': credit,
          'debit_base': debitBase,
          'credit_base': creditBase,
          'description': line['description'] ?? description,
        });
      }

      if ((totalDebitBase - totalCreditBase).abs() > 0.000001) {
        throw Exception(
          'القيد غير متوازن بالعملة الأساسية: '
          'المدين $totalDebitBase والدائن $totalCreditBase',
        );
      }

      final count = Sqflite.firstIntValue(
            await txn.rawQuery(
              'SELECT COUNT(*) FROM journal_entries WHERE company_id = ?',
              [companyId],
            ),
          ) ??
          0;

      final entryNo = 'JV-${(count + 1).toString().padLeft(6, '0')}';

      final entryId = await txn.insert('journal_entries', {
        'company_id': companyId,
        'entry_no': entryNo,
        'entry_date': date,
        'description': description,
        'status': 'draft',
        'created_at': DateTime.now().toIso8601String(),
      });

      for (final line in preparedLines) {
        await txn.insert('journal_lines', {
          'journal_entry_id': entryId,
          ...line,
        });
      }

      await txn.insert('audit_log', {
        'company_id': companyId,
        'action': 'إنشاء قيد يومية - مسودة',
        'table_name': 'journal_entries',
        'record_id': entryId,
        'details': entryNo,
        'created_at': DateTime.now().toIso8601String(),
      });

      return entryId;
    });
  }

}
