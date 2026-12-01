import 'package:flutter/material.dart';
import 'database/app_database.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await AppDatabase.instance.database;
  runApp(const SmartAccountantApp());
}

class SmartAccountantApp extends StatelessWidget {
  const SmartAccountantApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'المحاسب الذكي',
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF123B5D)),
        fontFamily: 'Arial',
      ),
      home: const HomePage(),
    );
  }
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  List<Map<String, Object?>> companies = [];
  bool loading = true;

  @override
  void initState() {
    super.initState();
    _loadCompanies();
  }

  Future<void> _loadCompanies() async {
    final rows = await AppDatabase.instance.getCompanies();
    if (!mounted) return;
    setState(() {
      companies = rows;
      loading = false;
    });
  }

  Future<void> _addCompany() async {
    final nameController = TextEditingController();
    final currencyController = TextEditingController(text: 'YER');
    final formKey = GlobalKey<FormState>();

    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('إضافة شركة', textAlign: TextAlign.right),
        content: Form(
          key: formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: nameController,
                textDirection: TextDirection.rtl,
                decoration: const InputDecoration(labelText: 'اسم الشركة'),
                validator: (v) => (v == null || v.trim().isEmpty)
                    ? 'أدخل اسم الشركة'
                    : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: currencyController,
                textDirection: TextDirection.ltr,
                decoration: const InputDecoration(
                  labelText: 'العملة الأساسية (مثال: YER)',
                ),
                validator: (v) => (v == null || v.trim().isEmpty)
                    ? 'أدخل رمز العملة'
                    : null,
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () {
              if (formKey.currentState!.validate()) {
                Navigator.pop(dialogContext, true);
              }
            },
            child: const Text('حفظ'),
          ),
        ],
      ),
    );

    if (result == true) {
      await AppDatabase.instance.createCompany(
        name: nameController.text.trim(),
        baseCurrency: currencyController.text.trim().toUpperCase(),
      );
      await _loadCompanies();
    }
    nameController.dispose();
    currencyController.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('المحاسب الذكي'),
          centerTitle: true,
        ),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: _addCompany,
          icon: const Icon(Icons.add_business),
          label: const Text('إضافة شركة'),
        ),
        body: loading
            ? const Center(child: CircularProgressIndicator())
            : companies.isEmpty
                ? const _EmptyState()
                : ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      const Text(
                        'الشركات',
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 12),
                      ...companies.map(
                        (company) => Card(
                          child: ListTile(
                            leading: const CircleAvatar(
                              child: Icon(Icons.business),
                            ),
                            title: Text(company['name'] as String),
                            subtitle: Text(
                              'العملة الأساسية: ${company['base_currency']}',
                            ),
                            trailing: const Icon(Icons.chevron_left),
                          ),
                        ),
                      ),
                    ],
                  ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: const [
            Icon(Icons.account_balance, size: 72, color: Colors.blueGrey),
            SizedBox(height: 16),
            Text(
              'مرحباً بك في المحاسب الذكي',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
              textAlign: TextAlign.center,
            ),
            SizedBox(height: 8),
            Text(
              'ابدأ بإضافة أول شركة. ستُحفظ بياناتك على الجهاز ويمكن استخدام التطبيق دون إنترنت.',
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}
