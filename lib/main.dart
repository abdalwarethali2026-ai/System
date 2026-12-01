import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'database/app_database.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await AppDatabase.instance.database;
  runApp(const SmartAccountantApp());
}

class SmartAccountantApp extends StatelessWidget {
  const SmartAccountantApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    title: 'المحاسب الذكي',
    theme: ThemeData(useMaterial3: true, colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF123B5D)), fontFamily: 'Arial'),
    home: const HomePage(),
  );
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  List<Map<String,Object?>> companies=[];
  Map<String,Object?>? selected;
  bool loading=true;
  @override
  void initState(){super.initState(); load();}
  Future<void> load() async { final x=await AppDatabase.instance.getCompanies(); if(!mounted)return; setState((){companies=x; loading=false; if(selected!=null){final oldId=selected!['id']; final matches=x.where((e)=>e['id']==oldId); selected=matches.isEmpty?null:matches.first;}}); }
  Future<void> addCompany() async {
    final n=TextEditingController(), c=TextEditingController(text:'YER');
    final ok=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(title:const Text('إضافة شركة'),content:Column(mainAxisSize:MainAxisSize.min,children:[TextField(controller:n,decoration:const InputDecoration(labelText:'اسم الشركة')),TextField(controller:c,decoration:const InputDecoration(labelText:'رمز العملة الأساسية'))]),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('إلغاء')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('حفظ'))]));
    if(ok==true && n.text.trim().isNotEmpty && c.text.trim().isNotEmpty){final id=await AppDatabase.instance.createCompany(name:n.text.trim(),baseCurrency:c.text.trim().toUpperCase()); await load(); setState(()=>selected=companies.firstWhere((e)=>e['id']==id));}
    n.dispose();c.dispose();
  }
  @override
  Widget build(BuildContext context){
    final companyId=selected?['id'] as int?;
    return Directionality(textDirection:ui.TextDirection.rtl,child:Scaffold(
      appBar:AppBar(title:const Text('المحاسب الذكي'),centerTitle:true,actions:[IconButton(onPressed:load,icon:const Icon(Icons.refresh))]),
      floatingActionButton:FloatingActionButton.extended(onPressed:addCompany,icon:const Icon(Icons.add_business),label:const Text('إضافة شركة')),
      body:loading?const Center(child:CircularProgressIndicator()):companies.isEmpty?const Center(child:Text('ابدأ بإضافة شركتك الأولى')):ListView(padding:const EdgeInsets.all(16),children:[
        const Text('الشركات',style:TextStyle(fontSize:21,fontWeight:FontWeight.bold)),const SizedBox(height:8),
        DropdownButtonFormField<int>(value:companyId,decoration:const InputDecoration(labelText:'الشركة النشطة',border:OutlineInputBorder()),items:companies.map((e)=>DropdownMenuItem(value:e['id'] as int,child:Text('${e['name']} — ${e['base_currency']}'))).toList(),onChanged:(v)=>setState(()=>selected=companies.firstWhere((e)=>e['id']==v))),
        const SizedBox(height:18), if(companyId!=null) ...[
          const Text('الوحدات المحاسبية',style:TextStyle(fontSize:20,fontWeight:FontWeight.bold)),const SizedBox(height:10),
          _tile(Icons.account_tree,'دليل الحسابات','الحسابات الرئيسية والفرعية',()=>openModule('accounts')),
          _tile(Icons.people_alt,'العملاء والموردون','إدارة الأطراف وأرقام التواصل',()=>openModule('parties')),
          _tile(Icons.point_of_sale,'الصناديق','تعريف الصناديق والعملات',()=>openModule('cashboxes')),
          _tile(Icons.menu_book,'القيود اليومية','قيد مزدوج والتحقق من توازن المدين والدائن',()=>openModule('journals')),
          _tile(Icons.currency_exchange,'العملات','إدارة العملات وأسعار الصرف',()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>CurrencyPage(company:selected!)))),
          _tile(Icons.inventory_2,'المخزون','الأصناف والمستودعات — قيد التطوير',()=>notice('وحدة المخزون ستضاف بعد اختبار الأساس المحاسبي')),
          _tile(Icons.shopping_cart,'المبيعات والمشتريات','الفواتير والمردودات — قيد التطوير',()=>notice('وحدتا المبيعات والمشتريات ضمن المرحلة التالية')),
        ],
      ]),
    ));
  }
  Widget _tile(IconData icon,String title,String sub,VoidCallback tap)=>Card(child:ListTile(leading:CircleAvatar(child:Icon(icon)),title:Text(title,style:const TextStyle(fontWeight:FontWeight.bold)),subtitle:Text(sub),trailing:const Icon(Icons.chevron_left),onTap:tap));
  void notice(String s)=>showDialog(context:context,builder:(c)=>AlertDialog(content:Text(s),actions:[TextButton(onPressed:()=>Navigator.pop(c),child:const Text('حسناً'))]));
  void openModule(String key){Navigator.push(context,MaterialPageRoute(builder:(_)=>ModulePage(company:selected!,module:key)));}
}


class CurrencyPage extends StatefulWidget {
  final Map<String, Object?> company;
  const CurrencyPage({super.key, required this.company});

  @override
  State<CurrencyPage> createState() => _CurrencyPageState();
}

class _CurrencyPageState extends State<CurrencyPage> {
  List<Map<String, Object?>> currencies = [];
  bool busy = true;

  int get cid => widget.company['id'] as int;
  String get base => (widget.company['base_currency'] as String).toUpperCase();

  @override
  void initState() {
    super.initState();
    refresh();
  }

  Future<void> refresh() async {
    final rows = await AppDatabase.instance.getRows('currencies', cid);
    if (!mounted) return;
    setState(() {
      currencies = rows;
      busy = false;
    });
  }

  Future<void> addCurrency() async {
    final code = TextEditingController();
    final name = TextEditingController();
    final decimals = TextEditingController(text: '2');

    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('إضافة عملة'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: code, decoration: const InputDecoration(labelText: 'رمز العملة مثل USD')),
              TextField(controller: name, decoration: const InputDecoration(labelText: 'اسم العملة')),
              TextField(controller: decimals, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'الخانات العشرية')),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('حفظ')),
        ],
      ),
    );

    if (ok == true) {
      try {
        await AppDatabase.instance.addCurrency(
          companyId: cid,
          code: code.text,
          name: name.text,
          decimalPlaces: int.parse(decimals.text),
        );
        await refresh();
      } catch (e) {
        showMessage(e.toString());
      }
    }

    code.dispose();
    name.dispose();
    decimals.dispose();
  }

  Future<void> addRate() async {
    final foreign = currencies.where((e) => e['code'] != base).toList();
    if (foreign.isEmpty) {
      showMessage('أضف عملة أجنبية أولاً.');
      return;
    }

    String selectedCode = foreign.first['code'] as String;
    final rate = TextEditingController();
    final date = TextEditingController(text: DateFormat('yyyy-MM-dd').format(DateTime.now()));

    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, setDialog) => AlertDialog(
          title: const Text('تسجيل سعر صرف'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                value: selectedCode,
                decoration: const InputDecoration(labelText: 'العملة الأجنبية'),
                items: foreign.map((e) => DropdownMenuItem(
                  value: e['code'] as String,
                  child: Text('${e['code']} - ${e['name']}'),
                )).toList(),
                onChanged: (v) => setDialog(() => selectedCode = v!),
              ),
              TextField(
                controller: rate,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(labelText: 'كم ${base} مقابل وحدة واحدة؟'),
              ),
              TextField(
                controller: date,
                decoration: const InputDecoration(labelText: 'تاريخ السريان YYYY-MM-DD'),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('إلغاء')),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('حفظ السعر')),
          ],
        ),
      ),
    );

    if (ok == true) {
      try {
        final value = double.parse(rate.text);
        final parsedDate = DateTime.parse(date.text);
        if (parsedDate.toIso8601String().substring(0, 10) != date.text) {
          throw Exception('صيغة التاريخ يجب أن تكون YYYY-MM-DD');
        }

        await AppDatabase.instance.saveExchangeRate(
          companyId: cid,
          currencyCode: selectedCode,
          rate: value,
          effectiveDate: date.text,
        );
        showMessage('تم حفظ سعر الصرف.');
      } catch (e) {
        showMessage(e.toString());
      }
    }

    rate.dispose();
    date.dispose();
  }

  void showMessage(String message) {
    if (!mounted) return;
    showDialog(
      context: context,
      builder: (c) => AlertDialog(
        content: Text(message),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('حسناً')),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: ui.TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('إدارة العملات وأسعار الصرف'),
          actions: [
            IconButton(onPressed: refresh, icon: const Icon(Icons.refresh)),
          ],
        ),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: addCurrency,
          icon: const Icon(Icons.add),
          label: const Text('إضافة عملة'),
        ),
        body: busy
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Card(
                    child: ListTile(
                      leading: const Icon(Icons.account_balance),
                      title: const Text('العملة الأساسية'),
                      subtitle: Text(base),
                    ),
                  ),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: addRate,
                    icon: const Icon(Icons.currency_exchange),
                    label: const Text('تسجيل سعر صرف'),
                  ),
                  const SizedBox(height: 12),
                  const Text('العملات المسجلة', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                  ...currencies.map((e) => Card(
                    child: ListTile(
                      leading: const Icon(Icons.monetization_on),
                      title: Text('${e['code']} — ${e['name']}'),
                      subtitle: Text(e['code'] == base ? 'عملة أساسية' : 'عملة أجنبية • الخانات العشرية: ${e['decimal_places']}'),
                    ),
                  )),
                ],
              ),
      ),
    );
  }
}

class ModulePage extends StatefulWidget {
  final Map<String,Object?> company; final String module;
  const ModulePage({super.key,required this.company,required this.module});
  @override State<ModulePage> createState()=>_ModulePageState();
}
class _ModulePageState extends State<ModulePage>{
  List<Map<String,Object?>> rows=[]; bool busy=true;
  int get cid=>widget.company['id'] as int;
  String get table=>widget.module=='accounts'?'accounts':widget.module=='parties'?'parties':widget.module=='cashboxes'?'cashboxes':'journal_entries';
  String get title=>{'accounts':'دليل الحسابات','parties':'العملاء والموردون','cashboxes':'الصناديق','journals':'القيود اليومية'}[widget.module]!;
  @override void initState(){super.initState();refresh();}
  Future<void> refresh()async{final r=await AppDatabase.instance.getRows(table,cid);if(!mounted)return;setState((){rows=r;busy=false;});}
  Future<void> add()async{if(widget.module=='accounts')return addAccount();if(widget.module=='parties')return addParty();if(widget.module=='cashboxes')return addCashbox();return addJournal();}
  Future<void> addAccount()async{
    final code=TextEditingController(),name=TextEditingController();String type='asset';
    final ok=await showDialog<bool>(context:context,builder:(c)=>StatefulBuilder(builder:(c,set)=>AlertDialog(title:const Text('حساب جديد'),content:Column(mainAxisSize:MainAxisSize.min,children:[TextField(controller:code,decoration:const InputDecoration(labelText:'رمز الحساب')),TextField(controller:name,decoration:const InputDecoration(labelText:'اسم الحساب')),DropdownButtonFormField<String>(value:type,decoration:const InputDecoration(labelText:'نوع الحساب'),items:const [DropdownMenuItem(value:'asset',child:Text('أصول')),DropdownMenuItem(value:'liability',child:Text('خصوم')),DropdownMenuItem(value:'equity',child:Text('حقوق ملكية')),DropdownMenuItem(value:'revenue',child:Text('إيرادات')),DropdownMenuItem(value:'expense',child:Text('مصروفات'))],onChanged:(v)=>set(()=>type=v!))]),actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('إلغاء')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('حفظ'))])));
    if(ok==true&&code.text.trim().isNotEmpty&&name.text.trim().isNotEmpty){try{await AppDatabase.instance.addAccount(companyId:cid,code:code.text.trim(),name:name.text.trim(),type:type,normalBalance:['asset','expense'].contains(type)?'debit':'credit');await refresh();}catch(e){msg(e.toString());}}code.dispose();name.dispose();
  }
  Future<void> addParty()async{
    final n=TextEditingController(),p=TextEditingController();String type='customer';
    final ok=await showDialog<bool>(context:context,builder:(c)=>StatefulBuilder(builder:(c,set)=>AlertDialog(title:const Text('إضافة طرف'),content:Column(mainAxisSize:MainAxisSize.min,children:[DropdownButtonFormField<String>(value:type,items:const [DropdownMenuItem(value:'customer',child:Text('عميل')),DropdownMenuItem(value:'supplier',child:Text('مورد'))],onChanged:(v)=>set(()=>type=v!)),TextField(controller:n,decoration:const InputDecoration(labelText:'الاسم')),TextField(controller:p,keyboardType:TextInputType.phone,decoration:const InputDecoration(labelText:'الهاتف'))]),actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('إلغاء')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('حفظ'))])));
    if(ok==true&&n.text.trim().isNotEmpty){await AppDatabase.instance.addParty(companyId:cid,type:type,name:n.text.trim(),phone:p.text.trim());await refresh();}n.dispose();p.dispose();
  }
  Future<void> addCashbox()async{final n=TextEditingController(),cur=TextEditingController(text:widget.company['base_currency'] as String);final ok=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(title:const Text('إضافة صندوق'),content:Column(mainAxisSize:MainAxisSize.min,children:[TextField(controller:n,decoration:const InputDecoration(labelText:'اسم الصندوق')),TextField(controller:cur,decoration:const InputDecoration(labelText:'رمز العملة'))]),actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('إلغاء')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('حفظ'))]));if(ok==true&&n.text.trim().isNotEmpty){await AppDatabase.instance.addCashbox(companyId:cid,name:n.text.trim(),currency:cur.text.trim().toUpperCase());await refresh();}n.dispose();cur.dispose();}
  Future<void> addJournal()async{
    final accounts=await AppDatabase.instance.getRows('accounts',cid);if(accounts.length<2){msg('أضف حسابين على الأقل قبل إنشاء القيد.');return;}
    int debitId=accounts.first['id'] as int,creditId=accounts.last['id'] as int;final amount=TextEditingController(),desc=TextEditingController();
    final ok=await showDialog<bool>(context:context,builder:(c)=>StatefulBuilder(builder:(c,set)=>AlertDialog(title:const Text('قيد يومية مبسط'),content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[TextField(controller:desc,decoration:const InputDecoration(labelText:'البيان')),DropdownButtonFormField<int>(value:debitId,decoration:const InputDecoration(labelText:'الحساب المدين'),items:accounts.map((a)=>DropdownMenuItem(value:a['id'] as int,child:Text('${a['account_code']} - ${a['account_name']}'))).toList(),onChanged:(v)=>set(()=>debitId=v!)),DropdownButtonFormField<int>(value:creditId,decoration:const InputDecoration(labelText:'الحساب الدائن'),items:accounts.map((a)=>DropdownMenuItem(value:a['id'] as int,child:Text('${a['account_code']} - ${a['account_name']}'))).toList(),onChanged:(v)=>set(()=>creditId=v!)),TextField(controller:amount,keyboardType:const TextInputType.numberWithOptions(decimal:true),decoration:const InputDecoration(labelText:'المبلغ'))])),actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('إلغاء')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('ترحيل القيد'))])));
    if(ok==true){final a=double.tryParse(amount.text)??0;if(a<=0||debitId==creditId){msg('أدخل مبلغاً صحيحاً واختر حسابين مختلفين.');}else{try{await AppDatabase.instance.createJournal(companyId:cid,date:DateFormat('yyyy-MM-dd').format(DateTime.now()),description:desc.text.trim(),lines:[{'account_id':debitId,'currency_code':widget.company['base_currency'],'debit':a,'credit':0},{'account_id':creditId,'currency_code':widget.company['base_currency'],'debit':0,'credit':a}]);await refresh();}catch(e){msg(e.toString());}}}amount.dispose();desc.dispose();
  }
  void msg(String s)=>showDialog(context:context,builder:(c)=>AlertDialog(content:Text(s),actions:[TextButton(onPressed:()=>Navigator.pop(c),child:const Text('حسناً'))]));
  @override Widget build(BuildContext context)=>Directionality(textDirection:ui.TextDirection.rtl,child:Scaffold(appBar:AppBar(title:Text(title)),floatingActionButton:FloatingActionButton.extended(onPressed:add,icon:const Icon(Icons.add),label:Text(widget.module=='journals'?'قيد جديد':'إضافة')),body:busy?const Center(child:CircularProgressIndicator()):rows.isEmpty?Center(child:Text('لا توجد بيانات في $title')):ListView.builder(padding:const EdgeInsets.all(12),itemCount:rows.length,itemBuilder:(c,i){final r=rows[i];String primary,secondary;if(widget.module=='accounts'){primary='${r['account_code']} — ${r['account_name']}';secondary='${r['account_type']}';}else if(widget.module=='parties'){primary='${r['name']}';secondary='${r['party_type']=='customer'?'عميل':'مورد'} • ${r['phone']??''}';}else if(widget.module=='cashboxes'){primary='${r['name']}';secondary='العملة: ${r['currency_code']}';}else{primary='${r['entry_no']}';secondary='${r['entry_date']} • ${r['description']??''} • ${r['status']}';}return Card(child:ListTile(leading:const Icon(Icons.receipt_long),title:Text(primary),subtitle:Text(secondary)));})));}
