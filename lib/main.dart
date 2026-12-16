import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'models/remote_key.dart';
import 'services/samsung_tv_service.dart';
import 'updater.dart';

void main() {
  runApp(
    ChangeNotifierProvider(
      create: (_) => SamsungTvService()..loadSavedConnection(),
      child: const TvRemoteApp(),
    ),
  );
}

class TvRemoteApp extends StatelessWidget {
  const TvRemoteApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'ريموت سامسونج',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark(useMaterial3: true).copyWith(
        colorScheme: const ColorScheme.dark(
          primary: Colors.deepPurpleAccent,
          surface: Color(0xFF14101F),
        ),
        scaffoldBackgroundColor: const Color(0xFF0D0A16),
      ),
      builder: (context, child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child!,
      ),
      home: const HomeScreen(),
    );
  }
}

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final service = context.watch<SamsungTvService>();
    return Scaffold(
      appBar: AppBar(
        title: const Text('ريموت تلفزيون سامسونج'),
        actions: [
          IconButton(
            icon: const Icon(Icons.system_update),
            tooltip: 'فحص التحديثات (إصدار $appVersion)',
            onPressed: () => runUpdateCheck(context, manual: true),
          ),
          IconButton(
            icon: const Icon(Icons.link_off),
            tooltip: 'قطع الاتصال',
            onPressed: () async {
              await service.disconnect();
              await service.clearSavedConnection();
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('اتمسح الاقتران القديم، والـIP محفوظ. دوس اتصال ووافق على الشاشة.')),
                );
              }
            },
          ),
        ],
      ),
      body: service.state == TvConnectionState.connected
          ? const RemoteScreen()
          : const ConnectScreen(),
    );
  }
}

class ConnectScreen extends StatefulWidget {
  const ConnectScreen({super.key});

  @override
  State<ConnectScreen> createState() => _ConnectScreenState();
}

class _ConnectScreenState extends State<ConnectScreen> {
  final _ipController = TextEditingController();

  Future<void> _checkUpdate() => runUpdateCheck(context);


  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final service = context.read<SamsungTvService>();
      await service.loadSavedConnection();
      final saved = service.connection;
      if (saved != null && saved.ip.isNotEmpty) {
        _ipController.text = saved.ip;
        // Auto-connect to the saved TV so the IP is typed only once.
        service.connect(saved.ip);
      }
      _checkUpdate();
    });
  }

  @override
  Widget build(BuildContext context) {
    final service = context.watch<SamsungTvService>();
    final busy = service.state == TvConnectionState.connecting ||
        service.state == TvConnectionState.waitingForApproval;
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Icon(Icons.tv, size: 72, color: Colors.deepPurpleAccent),
          const SizedBox(height: 16),
          const Text(
            'اكتب عنوان IP بتاع التلفزيون\n(هتلاقيه في إعدادات التلفزيون ← الشبكة ← حالة الشبكة)',
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 20),
          TextField(
            controller: _ipController,
            onChanged: (v) => context.read<SamsungTvService>().saveIp(v),
            keyboardType: TextInputType.number,
            textDirection: TextDirection.ltr,
            decoration: const InputDecoration(
              labelText: 'TV IP',
              hintText: '192.168.1.10',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: busy
                ? null
                : () => service.connect(_ipController.text.trim()),
            icon: busy
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.wifi),
            label: Text(busy ? 'جاري الاتصال...' : 'اتصال'),
          ),
          const SizedBox(height: 16),
          if (service.state == TvConnectionState.waitingForApproval)
            const Text(
              'وافق على رسالة الاقتران اللي ظهرت على التلفزيون',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.amber),
            ),
          if (service.state == TvConnectionState.error)
            Text(
              service.errorMessage ?? 'حدث خطأ',
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.redAccent),
            ),
          const SizedBox(height: 24),
          const Text(
            'لازم الموبايل والتلفزيون يكونوا على نفس شبكة الواي فاي.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.white54),
          ),
          const SizedBox(height: 8),
          const Text(
            'إصدار $appVersion',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.white38, fontSize: 12),
          ),
        ],
      ),
    );
  }
}

/// Checks GitHub Releases and, if newer, downloads with a progress dialog
/// then opens the installer. Safe to call from any screen.
Future<void> runUpdateCheck(BuildContext context, {bool manual = false}) async {
  final update = await checkForUpdate();
  if (!context.mounted) return;
  if (update == null) {
    if (manual) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('أنت على أحدث إصدار ($appVersion)')),
      );
    }
    return;
  }
  final ok = await showDialog<bool>(
    context: context,
    builder: (_) => AlertDialog(
      title: const Text('في تحديث جديد'),
      content: Text('إصدار ${update.version} متاح. تحدّث دلوقتي؟'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('بعدين')),
        FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('حدّث')),
      ],
    ),
  );
  if (ok != true || !context.mounted) return;
  final progress = ValueNotifier<double>(0);
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => AlertDialog(
      title: const Text('بينزّل التحديث'),
      content: ValueListenableBuilder<double>(
        valueListenable: progress,
        builder: (_, v, __) => Column(mainAxisSize: MainAxisSize.min, children: [
          LinearProgressIndicator(value: v > 0 ? v : null),
          const SizedBox(height: 12),
          Text('${(v * 100).round()}%'),
        ]),
      ),
    ),
  );
  try {
    await downloadAndInstall(update, onProgress: (v) => progress.value = v);
  } catch (e) {
    if (!context.mounted) return;
    Navigator.pop(context);
    showDialog<void>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('التحديث ما كملش'),
        content: Text('حصلت مشكلة: $e'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('تمام')),
        ],
      ),
    );
    return;
  }
  if (context.mounted) Navigator.pop(context);
}

class RemoteScreen extends StatefulWidget {
  const RemoteScreen({super.key});

  @override
  State<RemoteScreen> createState() => _RemoteScreenState();
}

class _RemoteScreenState extends State<RemoteScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => runUpdateCheck(context));
  }

  @override
  Widget build(BuildContext context) {
    final service = context.read<SamsungTvService>();
    void key(String k) => service.sendKey(k);

    Widget btn(String label, String k, {IconData? icon}) {
      return Expanded(
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: FilledButton(
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(56),
              textStyle: const TextStyle(fontSize: 17),
            ),
            onPressed: () => key(k),
            child: icon != null ? Icon(icon, size: 26) : Text(label),
          ),
        ),
      );
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 40, 16, 16),
      child: Column(
        children: [
          Row(children: [
            btn('باور', RemoteKey.power, icon: Icons.power_settings_new),
            btn('المصدر', RemoteKey.source, icon: Icons.input),
            btn('القائمة', RemoteKey.menu, icon: Icons.menu),
          ]),
          Row(children: [
            btn('1', RemoteKey.num1),
            btn('2', RemoteKey.num2),
            btn('3', RemoteKey.num3),
          ]),
          Row(children: [
            btn('4', RemoteKey.num4),
            btn('5', RemoteKey.num5),
            btn('6', RemoteKey.num6),
          ]),
          Row(children: [
            btn('7', RemoteKey.num7),
            btn('8', RemoteKey.num8),
            btn('9', RemoteKey.num9),
          ]),
          Row(children: [
            btn('رجوع', RemoteKey.back, icon: Icons.arrow_back),
            btn('0', RemoteKey.num0),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(56),
                    backgroundColor: const Color(0xFFCC0000),
                    foregroundColor: Colors.white,
                    textStyle: const TextStyle(fontSize: 17),
                  ),
                  onPressed: service.launchYouTube,
                  icon: const Icon(Icons.play_arrow, size: 26),
                  label: const Text('يوتيوب'),
                ),
              ),
            ),
          ]),
          const SizedBox(height: 12),
          Row(children: [
            btn('الصوت +', RemoteKey.volumeUp, icon: Icons.volume_up),
            btn('الرئيسية', RemoteKey.home, icon: Icons.home),
            btn('القناة +', RemoteKey.channelUp, icon: Icons.arrow_upward),
          ]),
          Row(children: [
            btn('الصوت -', RemoteKey.volumeDown, icon: Icons.volume_down),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(56),
                    textStyle: const TextStyle(fontSize: 17),
                  ),
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const ShortcutsScreen()),
                  ),
                  icon: const Icon(Icons.apps, size: 26),
                  label: const Text('اختصارات'),
                ),
              ),
            ),
            btn('القناة -', RemoteKey.channelDown,
                icon: Icons.arrow_downward),
          ]),
          Row(children: [
            btn('فلاش ⚡️', RemoteKey.exit, icon: Icons.flash_on),
          ]),
          const SizedBox(height: 12),
          // D-pad
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            SizedBox(
              width: 100,
              height: 60,
              child: FilledButton(
                onPressed: () => key(RemoteKey.up),
                child: const Icon(Icons.keyboard_arrow_up),
              ),
            ),
          ]),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            SizedBox(
              width: 100,
              height: 60,
              child: FilledButton(
                onPressed: () => key(RemoteKey.right),
                child: const Icon(Icons.keyboard_arrow_right),
              ),
            ),
            SizedBox(
              width: 100,
              height: 60,
              child: FilledButton.tonal(
                onPressed: () => key(RemoteKey.enter),
                child: const Text('موافق', style: TextStyle(fontSize: 17)),
              ),
            ),
            SizedBox(
              width: 100,
              height: 60,
              child: FilledButton(
                onPressed: () => key(RemoteKey.left),
                child: const Icon(Icons.keyboard_arrow_left),
              ),
            ),
          ]),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            SizedBox(
              width: 100,
              height: 60,
              child: FilledButton(
                onPressed: () => key(RemoteKey.down),
                child: const Icon(Icons.keyboard_arrow_down),
              ),
            ),
          ]),
        ],
      ),
    );
  }
}


class ShortcutsScreen extends StatelessWidget {
  const ShortcutsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final service = context.read<SamsungTvService>();
    Widget item(String label, IconData icon, VoidCallback onTap) {
      return Padding(
        padding: const EdgeInsets.all(4),
        child: FilledButton.icon(
          style: FilledButton.styleFrom(
            minimumSize: const Size.fromHeight(64),
            textStyle: const TextStyle(fontSize: 18),
          ),
          onPressed: () {
            onTap();
            Navigator.of(context).pop();
          },
          icon: Icon(icon, size: 26),
          label: Text(label),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text('اختصارات')),
      body: GridView.count(
        crossAxisCount: 2,
        padding: const EdgeInsets.all(16),
        childAspectRatio: 2.2,
        children: [
          item('تردد', Icons.settings_input_antenna, service.openManualTuning),
          item('فلاش ⚡️', Icons.flash_on, () => service.sendKey(RemoteKey.exit)),
          item('يوتيوب', Icons.play_arrow, service.launchYouTube),
          item('القائمة', RemoteKey.menu == '' ? Icons.menu : Icons.menu,
              () => service.sendKey(RemoteKey.menu)),
          item('المصدر', Icons.input, () => service.sendKey(RemoteKey.source)),
          item('الرئيسية', Icons.home, () => service.sendKey(RemoteKey.home)),
        ],
      ),
    );
  }
}
