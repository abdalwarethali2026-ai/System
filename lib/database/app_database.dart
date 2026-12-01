import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

class AppDatabase {
  AppDatabase._();
  static final AppDatabase instance = AppDatabase._();

  static const _databaseName = 'smart_accountant.db';
  static const _databaseVersion = 2;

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
      onCreate: _createSchema,
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await db.execute('CREATE INDEX IF NOT EXISTS idx_parties_company ON parties(company_id)');
          await db.execute('CREATE INDEX IF NOT EXISTS idx_cashboxes_company ON cashboxes(company_id)');
          await db.execute('CREATE INDEX IF NOT EXISTS idx_journal_status ON journal_entries(company_id, status)');
        }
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

  Future<int> createJournal({required int companyId, required String date, required String description, required List<Map<String, Object?>> lines}) async {
    if (lines.length < 2) throw Exception('القيد يجب أن يحتوي على سطرين على الأقل');
    double debit = 0, credit = 0;
    for (final line in lines) {
      final d = (line['debit'] as num?)?.toDouble() ?? 0;
      final c = (line['credit'] as num?)?.toDouble() ?? 0;
      if (d < 0 || c < 0 || (d > 0 && c > 0) || (d == 0 && c == 0)) throw Exception('تحقق من مبالغ المدين والدائن');
      debit += d; credit += c;
    }
    if ((debit - credit).abs() > 0.000001) throw Exception('القيد غير متوازن: المدين $debit والدائن $credit');
    final db = await database;
    return db.transaction((txn) async {
      final count = Sqflite.firstIntValue(await txn.rawQuery('SELECT COUNT(*) FROM journal_entries WHERE company_id = ?', [companyId])) ?? 0;
      final entryNo = 'JV-${(count + 1).toString().padLeft(6, '0')}';
      final entryId = await txn.insert('journal_entries', {'company_id': companyId, 'entry_no': entryNo, 'entry_date': date, 'description': description, 'status': 'posted', 'created_at': DateTime.now().toIso8601String()});
      for (final line in lines) {
        await txn.insert('journal_lines', {
          'journal_entry_id': entryId, 'account_id': line['account_id'],
          'currency_code': line['currency_code'], 'exchange_rate': line['exchange_rate'] ?? 1,
          'debit': line['debit'] ?? 0, 'credit': line['credit'] ?? 0,
          'debit_base': line['debit'] ?? 0, 'credit_base': line['credit'] ?? 0,
          'description': line['description'] ?? description,
        });
      }
      await txn.insert('audit_log', {'company_id': companyId, 'action': 'ترحيل قيد يومية', 'table_name': 'journal_entries', 'record_id': entryId, 'details': entryNo, 'created_at': DateTime.now().toIso8601String()});
      return entryId;
    });
  }

}
