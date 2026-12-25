import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import 'backend.dart';
import 'i18n.dart';
import 'models.dart';
import 'theme.dart';
import 'widgets.dart';

/// An update the admin asks this phone to install.
class AppUpdate {
  const AppUpdate({required this.build, required this.url, required this.required});
  final int build;
  final String url;
  final bool required;

  /// The update for a phone running [installed], or null when there is nothing to ask.
  static AppUpdate? check(PlatformSettings s, {required TargetPlatform platform, required int? installed}) {
    final (min, url) = switch (platform) {
      TargetPlatform.android => (s.customerMinBuildAndroid, s.customerUpdateUrlAndroid),
      TargetPlatform.iOS => (s.customerMinBuildIos, s.customerUpdateUrlIos),
      _ => (0, ''),
    };
    if (installed == null || installed >= min || url.isEmpty) return null;
    return AppUpdate(build: min, url: url, required: s.customerUpdateRequired);
  }
}

/// Shows «في نسخة جديدة من التطبيق» above the whole customer app when the admin asks for a newer
/// version. Checks when the app opens and when the customer comes back to it. If the check fails
/// (no internet), the app opens as usual. The web app is always the latest, so it never asks;
/// the demo shows the message with ?update=1 or ?update=required.
class UpdateGate extends StatefulWidget {
  const UpdateGate({super.key, required this.child});
  final Widget child;
  @override
  State<UpdateGate> createState() => _UpdateGateState();
}

class _UpdateGateState extends State<UpdateGate> with WidgetsBindingObserver {
  static const _laterKey = 'update_later'; // «build|time» of the last «لاحقًا»
  static const _remindAfter = Duration(days: 3);
  static const _checkEvery = Duration(hours: 1);
  static const _openingAnimation = Duration(milliseconds: 2800);

  AppUpdate? _update;
  DateTime? _checkedAt;
  bool _checking = false;
  bool _linkFailed = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_check(wait: _openingAnimation));
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    // while the message is up, ask again every time: the admin may have changed it
    final last = _checkedAt;
    if (_update != null || last == null || DateTime.now().difference(last) > _checkEvery) unawaited(_check());
  }

  Future<void> _check({Duration wait = Duration.zero}) async {
    if (_checking) return;
    _checking = true;
    try {
      final backend = BackendScope.read(context);
      final (update, _) = await (_find(backend), Future<void>.delayed(wait)).wait;
      if (!mounted) return;
      _checkedAt = DateTime.now();
      if (update != null && _update == null) FocusManager.instance.primaryFocus?.unfocus();
      setState(() => _update = update);
    } catch (_) {
      // offline or the server is down: never keep the customer out because of this check
    } finally {
      _checking = false;
    }
  }

  Future<AppUpdate?> _find(Backend b) async {
    if (b.isDemo) {
      final ask = Uri.base.queryParameters['update'];
      if (ask == null) return null;
      return AppUpdate(build: 1, url: 'https://play.google.com/store', required: ask == 'required');
    }
    if (kIsWeb) return null;
    final installed = int.tryParse((await PackageInfo.fromPlatform()).buildNumber);
    final update = AppUpdate.check(await b.settings(), platform: defaultTargetPlatform, installed: installed);
    if (update == null || update.required) return update;
    final later = (await SharedPreferences.getInstance()).getString(_laterKey)?.split('|');
    if (later != null && later.length == 2 && later[0] == '${update.build}') {
      final at = DateTime.tryParse(later[1]);
      if (at != null && DateTime.now().difference(at) < _remindAfter) return null;
    }
    return update;
  }

  Future<void> _later() async {
    final build = _update?.build;
    setState(() => _update = null);
    try {
      await (await SharedPreferences.getInstance()).setString(_laterKey, '$build|${DateTime.now().toIso8601String()}');
    } catch (_) {}
  }

  Future<void> _open(String url) async {
    var ok = false;
    try {
      ok = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    } catch (_) {}
    if (mounted) setState(() => _linkFailed = !ok);
  }

  @override
  Widget build(BuildContext context) {
    final u = _update;
    return Stack(fit: StackFit.expand, children: [
      ExcludeFocus(excluding: u != null, child: ExcludeSemantics(excluding: u != null, child: widget.child)),
      if (u != null) ...[
        ModalBarrier(dismissible: false, color: u.required ? context.card : Colors.black54),
        _message(context, u),
      ],
    ]);
  }

  Widget _message(BuildContext context, AppUpdate u) {
    final content = Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Center(
        child: Container(
          width: 88,
          height: 88,
          decoration: const BoxDecoration(color: Brand.orange, shape: BoxShape.circle),
          child: const Icon(Icons.system_update, size: 46, color: Colors.white),
        ),
      ),
      const SizedBox(height: 20),
      Text(tr('في نسخة جديدة من التطبيق'),
          textAlign: TextAlign.center, style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w900)),
      const SizedBox(height: 8),
      Text(
          u.required
              ? tr('لازم تحدّث التطبيق عشان تقدر تكمّل وتطلب.')
              : tr('حدّث التطبيق عشان توصلك آخر التحسينات.'),
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 15.5, color: Brand.grey)),
      if (_linkFailed) ...[
        const SizedBox(height: 12),
        Text(tr('ما قدرنا نفتح رابط التحديث. جرّب مرة ثانية.'),
            textAlign: TextAlign.center, style: const TextStyle(color: Brand.danger)),
      ],
      const SizedBox(height: 24),
      FilledButton(
        style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52), shape: const StadiumBorder()),
        onPressed: () => _open(u.url),
        child: Text(tr('حدّث الآن')),
      ),
      if (!u.required) TextButton(onPressed: _later, child: Text(tr('لاحقًا'))),
    ]);
    return SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(28),
          child: Material(
            color: context.card,
            borderRadius: BorderRadius.circular(24),
            child: Padding(padding: const EdgeInsets.fromLTRB(24, 28, 24, 16), child: content),
          ),
        ),
      ),
    );
  }
}

/// «النسخة 0.1.0 (57)»: the number in brackets is the one the admin writes in «تحديث تطبيق الزبون».
class AppVersionLine extends StatefulWidget {
  const AppVersionLine({super.key});
  @override
  State<AppVersionLine> createState() => _AppVersionLineState();
}

class _AppVersionLineState extends State<AppVersionLine> {
  late final Future<PackageInfo> _info = PackageInfo.fromPlatform();
  @override
  Widget build(BuildContext context) => FutureBuilder<PackageInfo>(
        future: _info,
        builder: (context, snap) {
          final i = snap.data;
          if (i == null || i.version.isEmpty) return const SizedBox.shrink();
          final number = i.buildNumber.isEmpty ? i.version : '${i.version} (${i.buildNumber})';
          // keep the number left-to-right inside Arabic and Hebrew text
          return Text(tr('النسخة {0}', ['\u2066$number\u2069']),
              textAlign: TextAlign.center, style: const TextStyle(color: Brand.grey, fontSize: 13));
        },
      );
}
