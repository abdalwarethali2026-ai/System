import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

class AppDatabase {
  AppDatabase._();
  static final AppDatabase instance = AppDatabase._();

  static const _databaseName = 'smart_accountant.db';
  static const _databaseVersion = 1;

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
}
