import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:wassilni_core/wassilni_core.dart';

import 'account_tab.dart';
import 'history_tab.dart';
import 'idle_map.dart';
import 'notifications_screen.dart';
import 'task_view.dart';
import 'today_card.dart';
import 'wallet_tab.dart';

class CourierHome extends StatefulWidget {
  const CourierHome({super.key});
  @override
  State<CourierHome> createState() => _CourierHomeState();
}

class _CourierHomeState extends State<CourierHome> {
  int _tab = 0;
  Backend? _b;
  String? _lastOffer;
  StreamSubscription<Position>? _gps;
  DateTime _gpsSentAt = DateTime(2000);
  int _gpsRun = 0;
  bool _tracking = false;
  bool _muted = false;

  @override
  void initState() {
    super.initState();
    DevicePrefs.getBool('courier_offer_muted').then((v) {
      if (mounted) setState(() => _muted = v);
    });
  }

  Future<void> _toggleMute() async {
    await OrderAlarm.instance.unlock(); // a tap: lets the browser play sound later
    setState(() => _muted = !_muted);
    await DevicePrefs.setBool('courier_offer_muted', _muted);
    if (mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(_muted ? 'صوت الطلبات مكتوم، بيضل في اهتزاز' : 'صوت الطلبات شغّال')));
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final b = BackendScope.read(context);
    if (b != _b) {
      _b?.removeListener(_watch);
      _b = b..addListener(_watch);
    }
  }

  @override
  void dispose() {
    _gps?.cancel();
    _b?.removeListener(_watch);
    super.dispose();
  }

  /// New offer → sound (unless muted) + vibration.
  Future<void> _watch() async {
    try {
      final tasks = await _b!.courierTasks();
      final offer = tasks.where((t) => t.isOffer).firstOrNull;
      if (offer != null && offer.offerId != _lastOffer) {
        if (!_muted) OrderAlarm.instance.playCaptainOffer();
        HapticFeedback.heavyImpact();
        if (mounted && _tab != 0) setState(() => _tab = 0);
      }
      _lastOffer = offer?.offerId;
    } catch (_) {}
  }

  /// While online, send the captain's position about every 10 seconds (real
  /// backend only), so the customer sees him move on the map. On Android this
  /// runs as a foreground service with a fixed notification, so it keeps going
  /// when the screen is locked or another app is open.
  void _trackLocation(bool online) {
    _gps?.cancel();
    _gps = null;
    final run = ++_gpsRun;
    _tracking = online;
    if (!online || _b!.isDemo) return;
    () async {
      try {
        var p = await Geolocator.checkPermission();
        if (p == LocationPermission.denied) p = await Geolocator.requestPermission();
        if (p == LocationPermission.denied || p == LocationPermission.deniedForever) return;
      } catch (_) {
        return;
      }
      if (!mounted || run != _gpsRun) return; // went offline meanwhile
      final LocationSettings settings = defaultTargetPlatform == TargetPlatform.android
          ? AndroidSettings(
              accuracy: LocationAccuracy.high,
              distanceFilter: 0,
              intervalDuration: const Duration(seconds: 10),
              foregroundNotificationConfig: const ForegroundNotificationConfig(
                notificationTitle: '${Brand.name}: أنت متاح للتوصيل',
                notificationText: 'موقعك بيوصل للزبون حتى لو الشاشة مقفولة',
                notificationChannelName: 'موقع الكابتن',
                notificationIcon: AndroidResource(name: 'ic_notification', defType: 'drawable'),
                enableWakeLock: true,
                setOngoing: true,
              ),
            )
          : const LocationSettings(accuracy: LocationAccuracy.high, distanceFilter: 10);
      _gps = Geolocator.getPositionStream(locationSettings: settings).listen((pos) async {
        final now = DateTime.now();
        if (now.difference(_gpsSentAt) < const Duration(seconds: 8)) return;
        _gpsSentAt = now;
        try {
          await _b!.courierUpdateLocation(pos.latitude, pos.longitude);
        } catch (_) {}
      }, onError: (_) {});
    }();
  }

  @override
  Widget build(BuildContext context) {
    return Live<CourierMe>(
      load: (b) => b.courierMe(),
      builder: (context, me) {
        if (!_tracking && me.isOnline) _trackLocation(true);
        final pages = [
          _Today(me: me, muted: _muted, onMute: _toggleMute, onOnline: (v) async {
            OrderAlarm.instance.unlock();
            final ok = await runAction(context, () => context.backend.courierSetOnline(v),
                success: v ? 'أنت متاح الآن لاستقبال الطلبات' : 'أنت غير متاح');
            if (ok) _trackLocation(v);
          }),
          const HistoryTab(),
          const WalletTab(),
          AccountTab(me: me),
        ];
        return Scaffold(
          body: SafeArea(child: IndexedStack(index: _tab, children: pages)),
          bottomNavigationBar: NavigationBar(
            selectedIndex: _tab,
            onDestinationSelected: (i) => setState(() => _tab = i),
            destinations: const [
              NavigationDestination(icon: Icon(Icons.delivery_dining_outlined), selectedIcon: Icon(Icons.delivery_dining), label: 'الطلبات'),
              NavigationDestination(icon: Icon(Icons.receipt_long_outlined), selectedIcon: Icon(Icons.receipt_long), label: 'رحلاتي'),
              NavigationDestination(
                  icon: Icon(Icons.account_balance_wallet_outlined), selectedIcon: Icon(Icons.account_balance_wallet), label: 'محفظتي'),
              NavigationDestination(icon: Icon(Icons.person_outline), selectedIcon: Icon(Icons.person), label: 'حسابي'),
            ],
          ),
        );
      },
    );
  }
}

class _Today extends StatelessWidget {
  const _Today({required this.me, required this.onOnline, required this.muted, required this.onMute});
  final CourierMe me;
  final ValueChanged<bool> onOnline;
  final bool muted;
  final VoidCallback onMute;

  @override
  Widget build(BuildContext context) {
    final blocked = !me.isApproved || me.isSuspended;
    return Column(children: [
      Container(
        color: Brand.black,
        padding: const EdgeInsets.fromLTRB(18, 14, 12, 14),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('أهلًا ${me.name.split(' ').first}', style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800)),
              Text(
                  blocked
                      ? 'حسابك غير مفعّل'
                      : me.isOnline
                          ? 'متاح لاستقبال الطلبات'
                          : 'غير متاح',
                  style: TextStyle(color: me.isOnline && !blocked ? const Color(0xFF7DDC9C) : Colors.white60)),
            ]),
          ),
          const NotificationsBell(),
          IconButton(
            tooltip: muted ? 'تشغيل صوت الطلبات' : 'كتم صوت الطلبات',
            onPressed: onMute,
            icon: Icon(muted ? Icons.volume_off : Icons.volume_up, color: muted ? Brand.danger : Colors.white70),
          ),
          Transform.scale(
            scale: 1.2,
            child: Switch(
              value: me.isOnline,
              activeThumbColor: Colors.white,
              activeTrackColor: Brand.success,
              onChanged: blocked ? null : onOnline,
            ),
          ),
        ]),
      ),
      if (blocked)
        Container(
          width: double.infinity,
          color: context.tint(const Color(0xFFFFE3E0)),
          padding: const EdgeInsets.all(12),
          child: Text(me.isSuspended
              ? 'حسابك موقوف${me.suspensionReason != null ? ': ${me.suspensionReason}' : ''}. تواصل مع الإدارة.'
              : 'حسابك بانتظار اعتماد الإدارة.'),
        ),
      Expanded(
        child: Live<List<CourierTask>>(
          load: (b) => b.courierTasks(),
          builder: (context, tasks) {
            final offer = tasks.where((t) => t.isOffer).firstOrNull;
            final active = tasks.where((t) => t.assigned).firstOrNull;
            if (active != null) return TaskView(task: active);
            if (offer != null) return OfferCard(task: offer);
            return ListView(padding: const EdgeInsets.all(14), children: [
              const TodayCard(),
              const IdleMap(),
              _Idle(online: me.isOnline),
            ]);
          },
        ),
      ),
    ]);
  }
}

class _Idle extends StatelessWidget {
  const _Idle({required this.online});
  final bool online;
  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(
              width: 84,
              height: 84,
              decoration: BoxDecoration(color: online ? context.soft : context.page, shape: BoxShape.circle),
              child: Icon(online ? Icons.radar : Icons.bedtime_outlined, size: 46, color: online ? Brand.orange : Brand.grey),
            ),
            const SizedBox(height: 16),
            Text(online ? 'بانتظار طلب قريب منك...' : 'أنت غير متاح حاليًا',
                style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            Text(online ? 'أول ما يجهز طلب قريب بيوصلك عرض، ومعك 20 ثانية لتقبله' : 'فعّل الزر فوق لتبدأ تستقبل طلبات',
                textAlign: TextAlign.center, style: const TextStyle(color: Brand.grey)),
          ]),
        ),
      );
}
