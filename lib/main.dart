import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';
import 'store.dart';

const green = Color(0xff183c32);
const cream = Color(0xfff6f3eb);
const gold = Color(0xffedd398);
const points = {
  'presence': 15,
  'dress': 15,
  'participation': 15,
  'prayer': 15,
  'extra': 50,
  'deduction': 25,
};
const labels = {
  'presence': 'الحضور',
  'dress': 'اللباس',
  'participation': 'المشاركة',
  'prayer': 'الدعاء',
  'extra': 'مكافأة',
  'deduction': 'خصم',
  'lesson': 'ملخّص الدرس',
  'homework': 'وظيفة',
  'activity': 'نشاط',
};
String dateText(DateTime date) => date.toIso8601String().substring(0, 10);
String damascusToday() =>
    dateText(DateTime.now().toUtc().add(const Duration(hours: 3)));
bool validDay(String value) {
  final date = DateTime.tryParse(value);
  return date != null && dateText(date) == value;
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final store = HalaqatStore(await SharedPreferences.getInstance());
  runApp(
    MaterialApp(
      title: 'أترجة · إدارة الحلقات',
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: green),
        scaffoldBackgroundColor: cream,
        useMaterial3: true,
        inputDecorationTheme: InputDecorationTheme(
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(13)),
          filled: true,
          fillColor: Colors.white,
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
        ),
      ),
      home: Home(store),
    ),
  );
}

class Home extends StatefulWidget {
  final HalaqatStore store;
  const Home(this.store, {super.key});
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  late final login = TextEditingController();
  late final code = TextEditingController();
  late final endpoint = TextEditingController(text: store.endpoint);
  late String day = damascusToday();
  bool busy = false;
  int page = 0;
  String scope = '';
  HalaqatStore get store => widget.store;
  RowData get state => store.state ?? {};
  bool get admin => state['user']?['role'] == 'admin';
  List<RowData> get students => rows(state['students']);
  List<RowData> get circles => rows(state['circles']);
  List<RowData> get events {
    final byId = {for (final row in rows(state['events'])) row['id']: row};
    for (final row in store.pending) {
      byId.putIfAbsent(row['id'], () => row);
    }
    return byId.values.toList();
  }

  Iterable<RowData> get daily => events.where((row) => row['day'] == day);
  List<RowData> get goals {
    final current = <String, RowData>{};
    for (final event in events.where((row) => row['kind'] == 'goal')) {
      current[event['goalId'] as String] = event;
    }
    return current.values.toList();
  }

  @override
  void dispose() {
    login.dispose();
    code.dispose();
    endpoint.dispose();
    super.dispose();
  }

  void notice(String text) {
    if (mounted)
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> run(Future<void> Function() task) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await task();
    } catch (error) {
      notice(error is ServiceFault ? error.message : 'تعذّر إتمام العملية.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> save(List<RowData> items) async {
    await run(() async {
      await store.save(
        items
            .map(
              (item) => {
                'id': const Uuid().v4(),
                'day': day,
                'circle': state['user']['scope'],
                ...item,
              },
            )
            .toList(),
      );
      notice('حُفظت العملية على الجهاز. اضغط «مزامنة» لإرسالها.');
    });
  }

  Future<void> sync() async {
    try {
      await store.sync();
      notice('اكتملت المزامنة.');
    } on ServiceFault catch (error) {
      if (error.code == 401) {
        final user = store.login;
        await store.logout();
        login.text = user;
        notice('انتهت الجلسة. ادخل بالحساب نفسه لاستكمال المزامنة.');
      } else {
        rethrow;
      }
    }
  }

  Widget hero(String label, String title, String description) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(24),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(23),
      gradient: const LinearGradient(colors: [green, Color(0xff2a6250)]),
      border: Border.all(color: gold.withValues(alpha: .58)),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(color: gold, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 6),
        Text(
          title,
          style: const TextStyle(
            fontSize: 29,
            height: 1.35,
            fontWeight: FontWeight.w800,
            color: Colors.white,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          description,
          style: const TextStyle(color: Colors.white70, height: 1.6),
        ),
      ],
    ),
  );

  Widget content(List<Widget> children) => Align(
    alignment: Alignment.topCenter,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 720),
      child: ListView(padding: const EdgeInsets.all(16), children: children),
    ),
  );

  @override
  Widget build(BuildContext context) {
    if (store.state == null)
      return Scaffold(
        appBar: AppBar(title: const Text('أُتْرُجَّة')),
        body: content([
          hero(
            'إدارة الحلقات القرآنية',
            'تسجيل الدخول',
            'يدخل المعلّم أو الإداري بحسابه الصادر من لوحة الإدارة.',
          ),
          const SizedBox(height: 16),
          TextField(
            controller: endpoint,
            textDirection: TextDirection.ltr,
            keyboardType: TextInputType.url,
            decoration: const InputDecoration(
              labelText: 'رابط نشر Apps Script',
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: login,
            textDirection: TextDirection.ltr,
            decoration: const InputDecoration(labelText: 'اسم المستخدم'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: code,
            obscureText: true,
            textDirection: TextDirection.ltr,
            decoration: const InputDecoration(labelText: 'رمز الدخول'),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: busy
                ? null
                : () => run(() async {
                    final url = endpoint.text.trim();
                    if (!HalaqatStore.validEndpoint(url))
                      throw const ServiceFault(
                        'أدخل رابط نشر Google Apps Script المنتهي بـ /exec.',
                        400,
                      );
                    await store.startSession(
                      url,
                      login.text.trim(),
                      code.text.trim(),
                    );
                    code.clear();
                    page = 0;
                    scope = '';
                  }),
            child: Text(busy ? 'جارٍ الاتصال…' : 'دخول'),
          ),
        ]),
      );
    return Scaffold(
      appBar: AppBar(
        title: const Text('أُتْرُجَّة'),
        actions: [
          IconButton(
            onPressed: busy ? null : () => run(sync),
            tooltip: 'مزامنة',
            icon: const Icon(Icons.sync),
          ),
          IconButton(
            onPressed: busy ? null : () => run(store.logout),
            tooltip: 'تسجيل الخروج',
            icon: const Icon(Icons.logout),
          ),
        ],
      ),
      bottomNavigationBar: admin
          ? null
          : NavigationBar(
              selectedIndex: page,
              onDestinationSelected: busy
                  ? null
                  : (index) => setState(() => page = index),
              destinations: const [
                NavigationDestination(
                  icon: Icon(Icons.fact_check_outlined),
                  label: 'الجلسة',
                ),
                NavigationDestination(
                  icon: Icon(Icons.groups_outlined),
                  label: 'الخطط',
                ),
                NavigationDestination(
                  icon: Icon(Icons.campaign_outlined),
                  label: 'المنشورات',
                ),
              ],
            ),
      body: SafeArea(
        child: Column(
          children: [
            if (busy) const LinearProgressIndicator(),
            if (!admin && store.pending.isNotEmpty)
              ListTile(
                leading: const Icon(Icons.cloud_upload_outlined),
                title: Text('${store.pending.length} عملية بانتظار المزامنة'),
                trailing: TextButton(
                  onPressed: busy ? null : () => run(sync),
                  child: const Text('مزامنة'),
                ),
              ),
            Expanded(
              child: admin
                  ? administration()
                  : switch (page) {
                      1 => planning(),
                      2 => announcements(),
                      _ => session(),
                    },
            ),
          ],
        ),
      ),
    );
  }

  bool present(String id) => daily.any(
    (r) =>
        r['student'] == id &&
        r['kind'] == 'point' &&
        r['category'] == 'presence',
  );
  int score(String id) {
    final list = daily.where((r) => r['student'] == id);
    final recitations = list
        .where((r) => r['kind'] == 'recitation' && r['mode'] == 'new')
        .toList();
    final manual = list
        .where((r) => r['kind'] == 'point')
        .fold<int>(
          0,
          (value, r) =>
              value +
              (r['category'] == 'deduction' ? -1 : 1) * (r['value'] as int),
        );
    final reviews =
        list.any((r) => r['kind'] == 'recitation' && r['mode'] == 'review')
        ? 10
        : 0;
    return manual +
        reviews +
        (recitations.isEmpty ? 0 : recitations.last['score'] as int);
  }

  Widget session() => content([
    hero(
      circles.isEmpty ? 'حلقتي' : '${circles.first['name']}',
      'جلسة الحلقة',
      'سجّل الحضور والنقاط والتسميع من قائمة الطلاب.',
    ),
    const SizedBox(height: 12),
    Wrap(
      spacing: 8,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        OutlinedButton.icon(
          onPressed: busy
              ? null
              : () async {
                  final selected = await showDatePicker(
                    context: context,
                    initialDate: DateTime.parse(day),
                    firstDate: DateTime(2020),
                    lastDate: DateTime(2100),
                  );
                  if (selected != null && mounted)
                    setState(() => day = dateText(selected));
                },
          icon: const Icon(Icons.calendar_today),
          label: Text(day),
        ),
        FilledButton.icon(
          onPressed: busy ? null : grantPoints,
          icon: const Icon(Icons.checklist),
          label: const Text('الحضور والنقاط'),
        ),
        OutlinedButton.icon(
          onPressed: busy ? null : publish,
          icon: const Icon(Icons.campaign),
          label: const Text('نشر تحديث'),
        ),
      ],
    ),
    const SizedBox(height: 12),
    if (students.isEmpty)
      const Card(
        child: ListTile(title: Text('أضف طلاب الحلقة من حساب الإدارة.')),
      ),
    for (final student in students)
      Card(
        child: ListTile(
          leading: const CircleAvatar(child: Icon(Icons.person_outline)),
          title: Text('${student['name']}'),
          subtitle: Text(
            '${present(student['id'] as String) ? 'حضر' : 'الحضور غير مسجّل'} · ${score(student['id'] as String)} نقطة',
          ),
          trailing: const Icon(Icons.navigate_next),
          onTap: busy ? null : () => recite(student),
        ),
      ),
  ]);

  Widget planning() => content([
    hero(
      'المتابعة',
      'خطط الطلاب',
      'حدّد هدفاً لكل طالب واعتمده عند تأكيد إتقان المقطع.',
    ),
    for (final student in students)
      Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ListTile(
                title: Text('${student['name']}'),
                trailing: TextButton(
                  onPressed: busy ? null : () => newGoal(student),
                  child: const Text('إضافة هدف'),
                ),
              ),
              for (final goal in goals.where(
                (row) => row['student'] == student['id'],
              ))
                ListTile(
                  title: Text('${goal['title']}'),
                  subtitle: Text(
                    '${goal['due']} · ${goal['mastered'] == true ? 'إنجاز معتمد' : 'قيد المتابعة'}',
                  ),
                  trailing: goal['mastered'] == true
                      ? const Icon(Icons.verified)
                      : TextButton(
                          onPressed: busy ? null : () => confirmGoal(goal),
                          child: const Text('أتقن المقطع'),
                        ),
                ),
            ],
          ),
        ),
      ),
  ]);

  Widget announcements() => content([
    hero('التواصل مع الأسرة', 'المنشورات', 'الوظائف والأنشطة وملخّصات الدروس.'),
    const SizedBox(height: 12),
    FilledButton.icon(
      onPressed: busy ? null : publish,
      icon: const Icon(Icons.add),
      label: const Text('نشر تحديث'),
    ),
    for (final post in events.reversed.where((row) => row['kind'] == 'post'))
      Card(
        child: ListTile(
          title: Text('${post['title']}'),
          subtitle: Text(
            '${labels[post['category']]} · ${post['day']}\n${post['detail']}',
          ),
        ),
      ),
  ]);

  Widget administration() {
    final shown = circles
        .where((circle) => scope.isEmpty || circle['id'] == scope)
        .toList();
    return content([
      hero(
        'لوحة الإدارة',
        'متابعة الدورة',
        'راجع تسجيلات الحلقات واعتماد الأهداف الفردية.',
      ),
      const SizedBox(height: 12),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          FilledButton(
            onPressed: busy ? null : () => manage(true),
            child: const Text('إضافة حلقة ومعلّم'),
          ),
          OutlinedButton(
            onPressed: busy || circles.isEmpty ? null : () => manage(false),
            child: const Text('إضافة طالب وحساب أسرة'),
          ),
        ],
      ),
      const SizedBox(height: 12),
      DropdownButtonFormField<String>(
        initialValue: scope,
        decoration: const InputDecoration(labelText: 'عرض الحلقة'),
        items: [
          const DropdownMenuItem(value: '', child: Text('كل الحلقات')),
          for (final circle in circles)
            DropdownMenuItem(
              value: circle['id'] as String,
              child: Text('${circle['name']}'),
            ),
        ],
        onChanged: busy ? null : (value) => setState(() => scope = value ?? ''),
      ),
      for (final circle in shown)
        Card(
          child: ExpansionTile(
            initiallyExpanded: shown.length == 1,
            title: Text('${circle['name']}'),
            subtitle: Text(
              '${students.where((s) => s['circle'] == circle['id']).length} طالب · ${goals.where((g) => g['circle'] == circle['id'] && g['mastered'] == true).length} هدف معتمد',
            ),
            children: [
              for (final student in students.where(
                (s) => s['circle'] == circle['id'],
              ))
                ListTile(
                  title: Text('${student['name']}'),
                  subtitle: Text(
                    [
                      'حضور ${events.where((r) => r['student'] == student['id'] && r['category'] == 'presence').length}',
                      'تسميع ${events.where((r) => r['student'] == student['id'] && r['mode'] == 'new').length}',
                      'مراجعة ${events.where((r) => r['student'] == student['id'] && r['mode'] == 'review').length}',
                      for (final goal in goals.where(
                        (g) => g['student'] == student['id'],
                      ))
                        '${goal['title']} · ${goal['mastered'] == true
                            ? 'معتمد'
                            : (goal['due'] as String).compareTo(damascusToday()) < 0
                            ? 'يحتاج متابعة'
                            : 'قيد التنفيذ'}',
                    ].join('\n'),
                  ),
                ),
            ],
          ),
        ),
    ]);
  }

  Future<List<String>?> fields(
    String title,
    List<String> names,
    List<String> initial, {
    String? Function(List<String>)? validate,
  }) async {
    final controllers = initial
        .map((value) => TextEditingController(text: value))
        .toList();
    String? error;
    final result = await showDialog<List<String>>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, local) => AlertDialog(
          title: Text(title),
          scrollable: true,
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < names.length; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: TextField(
                    controller: controllers[i],
                    decoration: InputDecoration(labelText: names[i]),
                  ),
                ),
              if (error != null)
                Text(
                  error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () {
                final values = controllers.map((c) => c.text.trim()).toList();
                final problem = validate?.call(values);
                if (problem == null)
                  Navigator.pop(ctx, values);
                else
                  local(() => error = problem);
              },
              child: const Text('حفظ'),
            ),
          ],
        ),
      ),
    );
    for (final controller in controllers) {
      controller.dispose();
    }
    return result;
  }

  Future<String?> choose(String title, Map<String, String> values) =>
      showDialog<String>(
        context: context,
        builder: (ctx) => SimpleDialog(
          title: Text(title),
          children: [
            for (final entry in values.entries)
              SimpleDialogOption(
                onPressed: () => Navigator.pop(ctx, entry.key),
                child: Text(entry.value),
              ),
          ],
        ),
      );

  Future<Set<String>?> chooseStudents(
    String title,
    Iterable<RowData> roster, {
    bool optional = false,
  }) async {
    final selected = <String>{};
    return showDialog<Set<String>>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, local) => AlertDialog(
          title: Text(title),
          scrollable: true,
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (optional)
                const Text('اترك الاختيار فارغاً لإرسال التحديث للحلقة كلها.'),
              if (roster.isEmpty)
                const Text('لا يوجد طلاب متاحون لهذا التسجيل.'),
              for (final student in roster)
                CheckboxListTile(
                  title: Text('${student['name']}'),
                  value: selected.contains(student['id']),
                  onChanged: (checked) => local(() {
                    if (checked == true)
                      selected.add(student['id'] as String);
                    else
                      selected.remove(student['id']);
                  }),
                ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: selected.isNotEmpty || optional
                  ? () => Navigator.pop(ctx, selected)
                  : null,
              child: const Text('متابعة'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> grantPoints() async {
    final category = await choose('اختر بند النقاط', {
      for (final key in points.keys) key: labels[key]!,
    });
    if (category == null || !mounted) return;
    final single = !['extra', 'deduction'].contains(category);
    final roster = students.where(
      (student) =>
          !single ||
          !daily.any(
            (r) =>
                r['student'] == student['id'] &&
                r['kind'] == 'point' &&
                r['category'] == category,
          ),
    );
    final selected = await chooseStudents('الطلاب المستحقّون', roster);
    if (selected == null || !mounted) return;
    final cap = points[category]!;
    final values = await fields(
      'نقاط ${labels[category]}',
      ['الدرجة', 'ملاحظة داخلية'],
      [single ? '$cap' : '5', ''],
      validate: (v) {
        final value = int.tryParse(v[0]);
        return value == null || value < 1 || value > cap || v[1].length > 500
            ? 'أدخل درجة من 1 إلى $cap وملاحظة لا تتجاوز 500 حرف.'
            : null;
      },
    );
    if (values == null) return;
    await save([
      for (final id in selected)
        {
          'kind': 'point',
          'student': id,
          'category': category,
          'value': int.parse(values[0]),
          'note': values[1],
        },
    ]);
  }

  Future<void> recite(RowData student) async {
    final mode = await choose('متابعة ${student['name']}', {
      'new': 'تسميع',
      'review': 'مراجعة',
    });
    if (mode == null || !mounted) return;
    final review = mode == 'review';
    final last = events
        .where(
          (r) =>
              r['student'] == student['id'] &&
              r['kind'] == 'recitation' &&
              r['mode'] == 'new' &&
              (r['day'] as String).compareTo(day) <= 0,
        )
        .lastOrNull;
    final nextVerse = !review && last != null && (last['to'] as int) < 286
        ? (last['to'] as int) + 1
        : null;
    final lastSurah = !review && last != null ? last['surah'] as String : '';
    final fromHint = nextVerse == null
        ? 'من الآية'
        : 'انتقل من الآية $nextVerse أو غيّر المقطع';
    final values = await fields(
      review ? 'المراجعة · 10 نقاط مرة واحدة في الجلسة' : 'تسجيل التسميع',
      [
        'السورة',
        fromHint,
        'إلى الآية',
        if (!review) 'الدرجة من 20',
        'ملاحظة يراها وليّ الأمر',
      ],
      [lastSurah, nextVerse?.toString() ?? '', '', if (!review) '', ''],
      validate: (v) {
        final from = int.tryParse(v[1]),
            to = int.tryParse(v[2]),
            grade = review ? 0 : int.tryParse(v[3]);
        if (v[0].isEmpty ||
            v[0].length > 80 ||
            from == null ||
            to == null ||
            from < 1 ||
            to < from ||
            to > 286)
          return 'أدخل اسم السورة ونطاق الآيات الصحيح.';
        if (grade == null || grade < 0 || grade > 20)
          return 'درجة التسميع من 0 إلى 20.';
        if (v.last.length > 500) return 'الملاحظة لا تتجاوز 500 حرف.';
        return null;
      },
    );
    if (values == null) return;
    await save([
      {
        'kind': 'recitation',
        'student': student['id'],
        'mode': mode,
        'surah': values[0],
        'from': int.parse(values[1]),
        'to': int.parse(values[2]),
        'score': review ? null : int.parse(values[3]),
        'note': values.last,
      },
    ]);
  }

  Future<void> publish() async {
    final kind = await choose('نوع المنشور', {
      'homework': 'وظيفة',
      'activity': 'نشاط',
      'lesson': 'ملخّص الدرس',
    });
    if (kind == null || !mounted) return;
    final recipients = kind == 'lesson'
        ? <String>{}
        : await chooseStudents('الطلاب المعنيون', students, optional: true);
    if (recipients == null || !mounted) return;
    final values = await fields(
      'نشر ${labels[kind]}',
      ['العنوان', 'التفاصيل', 'الموعد YYYY-MM-DD (اختياري)'],
      ['', '', ''],
      validate: (v) =>
          v[0].isEmpty ||
              v[0].length > 200 ||
              v[1].isEmpty ||
              v[1].length > 2000 ||
              (v[2].isNotEmpty && !validDay(v[2]))
          ? 'أدخل عنواناً وتفاصيل وموعداً صالحاً عند الحاجة.'
          : null,
    );
    if (values == null) return;
    await save([
      {
        'kind': 'post',
        'category': kind,
        'title': values[0],
        'detail': values[1],
        'due': values[2],
        'recipients': recipients.toList(),
      },
    ]);
  }

  Future<void> newGoal(RowData student) async {
    final values = await fields(
      'هدف ${student['name']}',
      ['الهدف الفردي', 'موعد الهدف YYYY-MM-DD'],
      ['', day],
      validate: (v) => v[0].isEmpty || v[0].length > 300 || !validDay(v[1])
          ? 'أدخل هدفاً وموعداً صالحاً.'
          : null,
    );
    if (values == null) return;
    await save([
      {
        'kind': 'goal',
        'goalId': const Uuid().v4(),
        'student': student['id'],
        'title': values[0],
        'due': values[1],
        'mastered': false,
      },
    ]);
  }

  Future<void> confirmGoal(RowData goal) async {
    final approved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('تأكيد إتقان المقطع'),
        content: Text('${goal['title']}'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('اعتماد الإتقان'),
          ),
        ],
      ),
    );
    if (approved != true) return;
    await save([
      {
        'kind': 'goal',
        'goalId': goal['goalId'],
        'student': goal['student'],
        'title': goal['title'],
        'due': goal['due'],
        'mastered': true,
      },
    ]);
  }

  Future<void> manage(bool newCircle) async {
    final circle = newCircle
        ? ''
        : await choose('اختر الحلقة', {
            for (final item in circles)
              item['id'] as String: item['name'] as String,
          });
    if (circle == null || !mounted) return;
    final values = await fields(
      newCircle ? 'إضافة حلقة ومعلّم' : 'إضافة طالب وحساب أسرة',
      [newCircle ? 'اسم الحلقة' : 'اسم الطالب', 'اسم المستخدم باللاتينية'],
      ['', ''],
      validate: (v) =>
          v[0].isEmpty ||
              v[0].length > 200 ||
              !RegExp(r'^[a-zA-Z0-9][a-zA-Z0-9._-]{1,59}$').hasMatch(v[1])
          ? 'أدخل الاسم واسم مستخدم صالحاً من حرفين أو أكثر.'
          : null,
    );
    if (values == null) return;
    await run(() async {
      final result = await store.call('manage', {
        'kind': newCircle ? 'circle' : 'student',
        'name': values[0],
        'login': values[1],
        'circle': circle,
      });
      await store.adopt(result);
      if (!mounted) return;
      final access = '${values[1]}\n${result['code']}';
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('بيانات الدخول الجديدة'),
          content: SelectableText(access, textDirection: TextDirection.ltr),
          actions: [
            TextButton(
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: access));
                notice('تم النسخ.');
              },
              child: const Text('نسخ'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('تم'),
            ),
          ],
        ),
      );
    });
  }
}
