import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'i18n.dart';
import 'package:image_picker/image_picker.dart';

import 'backend.dart';
import 'labels.dart';
import 'theme.dart';

/// Gives every screen access to the backend.
class BackendScope extends InheritedNotifier<Backend> {
  const BackendScope({super.key, required Backend backend, required super.child}) : super(notifier: backend);
  static Backend of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<BackendScope>()!.notifier!;
  static Backend read(BuildContext context) =>
      (context.getElementForInheritedWidgetOfExactType<BackendScope>()!.widget as BackendScope).notifier!;
}

extension BackendX on BuildContext {
  Backend get backend => BackendScope.read(this);
}

/// Loads data and reloads it whenever the backend reports a change.
class Live<T> extends StatefulWidget {
  const Live({super.key, required this.load, required this.builder, this.empty});
  final Future<T> Function(Backend b) load;
  final Widget Function(BuildContext context, T data) builder;
  final Widget? empty;
  @override
  State<Live<T>> createState() => _LiveState<T>();
}

class _LiveState<T> extends State<Live<T>> {
  T? _data;
  Object? _error;
  Backend? _b;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final b = BackendScope.read(context);
    if (b != _b) {
      _b?.removeListener(_reload);
      _b = b..addListener(_reload);
      _reload();
    }
  }

  @override
  void didUpdateWidget(covariant Live<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    _reload();
  }

  Future<void> _reload() async {
    try {
      final d = await widget.load(_b!);
      if (mounted) {
        setState(() {
          _data = d;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  @override
  void dispose() {
    _b?.removeListener(_reload);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null && _data == null) {
      return Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.wifi_off, size: 40, color: Brand.grey),
            SizedBox(height: 8),
            Text(tr('$_error'), textAlign: TextAlign.center),
            SizedBox(height: 8),
            OutlinedButton(onPressed: _reload, child: Text(tr('إعادة المحاولة'))),
          ]),
        ),
      );
    }
    if (_data == null) return Center(child: CircularProgressIndicator());
    return widget.builder(context, _data as T);
  }
}

/// Runs an action, shows a spinner-free snackbar with the Arabic error if it fails.
Future<bool> runAction(BuildContext context, Future<void> Function() action, {String? success}) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    await action();
    if (success != null) messenger.showSnackBar(SnackBar(content: Text(success)));
    return true;
  } catch (e) {
    messenger.showSnackBar(SnackBar(content: Text(e is AppException ? tr(e.message) : '$e'), backgroundColor: Brand.danger));
    return false;
  }
}

class StatusChip extends StatelessWidget {
  const StatusChip(this.status, {super.key, this.kind = 'store_order', this.fulfillment = 'delivery'});
  final String status;
  final String kind;
  final String fulfillment;
  @override
  Widget build(BuildContext context) {
    final c = L.statusColor(status);
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(color: c.withValues(alpha: .1), borderRadius: BorderRadius.circular(20)),
      child: Text(L.orderStatus(status, kind: kind, fulfillment: fulfillment),
          style: TextStyle(color: c, fontWeight: FontWeight.w700, fontSize: 12)),
    );
  }
}

class Pill extends StatelessWidget {
  const Pill(this.text, {super.key, this.color = Brand.grey, this.icon});
  final String text;
  final Color color;
  final IconData? icon;
  @override
  Widget build(BuildContext context) => Container(
        padding: EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(color: color.withValues(alpha: .12), borderRadius: BorderRadius.circular(20)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (icon != null) ...[Icon(icon, size: 13, color: color), SizedBox(width: 3)],
          Text(text, style: TextStyle(color: color, fontWeight: FontWeight.w700, fontSize: 12)),
        ]),
      );
}

/// The وصّللي wordmark.
class Logo extends StatelessWidget {
  const Logo({super.key, this.size = 28, this.light = false});
  final double size;
  final bool light;
  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        Container(
          width: size * 1.25,
          height: size * 1.25,
          decoration: BoxDecoration(color: Brand.orange, borderRadius: BorderRadius.circular(size * .35)),
          child: Icon(Icons.delivery_dining, color: Colors.white, size: size * .85),
        ),
        SizedBox(width: size * .35),
        Text(Brand.name,
            style: TextStyle(
                fontFamily: Brand.font, fontFamilyFallback: Brand.fontFallback,
                fontSize: size,
                fontWeight: FontWeight.w800,
                color: light ? Colors.white : context.ink,
                height: 1.1)),
      ]);
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.title, {super.key, this.subtitle, this.trailing});
  final String title;
  final String? subtitle;
  final Widget? trailing;
  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.fromLTRB(16, 20, 16, 8),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
              if (subtitle != null) Text(subtitle!, style: TextStyle(color: Brand.grey, fontSize: 12.5)),
            ]),
          ),
          if (trailing != null) trailing!,
        ]),
      );
}

class KeyValue extends StatelessWidget {
  const KeyValue(this.k, this.v, {super.key, this.bold = false, this.color});
  final String k;
  final String v;
  final bool bold;
  final Color? color;
  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.symmetric(vertical: 3),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: Text(k, style: TextStyle(color: Brand.grey))),
          SizedBox(width: 12),
          Flexible(
            child: Text(v,
                textAlign: TextAlign.end,
                textDirection: RegExp(r'^[+\d\s-]+$').hasMatch(v) ? TextDirection.ltr : null,
                style: TextStyle(fontWeight: bold ? FontWeight.w800 : FontWeight.w600, color: color, fontSize: bold ? 16 : null)),
          ),
        ]),
      );
}

/// A small banner shown on every screen in demo mode.
class DemoBanner extends StatelessWidget {
  const DemoBanner({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) {
    if (!BackendScope.of(context).isDemo) return child;
    return Banner(
      message: tr('تجريبي'),
      location: BannerLocation.topStart,
      color: Brand.black,
      textStyle: TextStyle(fontFamily: Brand.font, fontFamilyFallback: Brand.fontFallback, fontSize: 10, fontWeight: FontWeight.w700, color: Colors.white),
      child: child,
    );
  }
}

Future<String?> askText(BuildContext context,
    {required String title, String? hint, String? initial, String? ok, bool required = true, int lines = 1}) {
  final c = TextEditingController(text: initial);
  return showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: TextField(
          controller: c, autofocus: true, maxLines: lines, decoration: InputDecoration(hintText: hint)),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('إلغاء'))),
        FilledButton(
          onPressed: () {
            if (required && c.text.trim().isEmpty) return;
            Navigator.pop(ctx, c.text.trim());
          },
          child: Text(ok ?? tr('حفظ')),
        ),
      ],
    ),
  );
}

Future<bool> confirm(BuildContext context, String title, {String? body, String? ok, bool danger = false}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: body == null ? null : Text(body),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('رجوع'))),
        FilledButton(
            style: danger ? FilledButton.styleFrom(backgroundColor: Brand.danger) : null,
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(ok ?? tr('تأكيد'))),
      ],
    ),
  );
  return r ?? false;
}

/// A product's photo, rounded, with a plain placeholder when it has none.
/// Handles both web addresses and the demo's in-memory `data:` addresses.
class ProductThumb extends StatelessWidget {
  const ProductThumb(this.url,
      {super.key, this.size = 56, this.radius = 12, this.icon = Icons.fastfood_outlined, this.background});
  final String? url;
  final double size;
  final double radius;
  final IconData icon;
  final Color? background;

  @override
  Widget build(BuildContext context) {
    final u = url;
    Widget placeholder() => Container(
          color: background ?? context.soft,
          alignment: Alignment.center,
          child: Icon(icon, color: Brand.orange, size: size * .45),
        );
    Widget img;
    if (u == null || u.isEmpty) {
      img = placeholder();
    } else if (u.startsWith('data:')) {
      img = Image.memory(UriData.parse(u).contentAsBytes(),
          fit: BoxFit.cover, gaplessPlayback: true, errorBuilder: (_, __, ___) => placeholder());
    } else {
      img = Image.network(u, fit: BoxFit.cover, errorBuilder: (_, __, ___) => placeholder());
    }
    return ClipRRect(borderRadius: BorderRadius.circular(radius), child: SizedBox(width: size, height: size, child: img));
  }
}


/// Opens [url] full screen in its own shape (nothing cut off). Pinch to zoom, tap to close.
void showFullPhoto(BuildContext context, String url, {String? caption}) {
  Widget fallback(BuildContext c, Object _, StackTrace? __) =>
      const Padding(padding: EdgeInsets.all(40), child: Icon(Icons.broken_image_outlined, color: Colors.white70, size: 48));
  final img = url.startsWith('data:')
      ? Image.memory(UriData.parse(url).contentAsBytes(), fit: BoxFit.contain, errorBuilder: fallback)
      : Image.network(url, fit: BoxFit.contain, errorBuilder: fallback);
  showDialog(
    context: context,
    barrierColor: Colors.black87,
    builder: (ctx) => GestureDetector(
      onTap: () => Navigator.pop(ctx),
      child: Material(
        color: Colors.transparent,
        child: SafeArea(
          child: Column(children: [
            Align(
              alignment: AlignmentDirectional.topEnd,
              child: IconButton(
                  icon: const Icon(Icons.close, color: Colors.white), onPressed: () => Navigator.pop(ctx)),
            ),
            Expanded(child: InteractiveViewer(minScale: 1, maxScale: 4, child: Center(child: img))),
            if (caption != null)
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text(caption,
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 17)),
              ),
          ]),
        ),
      ),
    ),
  );
}

/// A round photo (profile or store logo) with a fallback icon, from a web or `data:` address.
class PhotoCircle extends StatelessWidget {
  const PhotoCircle(this.url, {super.key, this.radius = 28, this.icon = Icons.person, this.onTap});
  final String? url;
  final double radius;
  final IconData icon;
  final VoidCallback? onTap; // shows a small camera badge when set

  @override
  Widget build(BuildContext context) {
    final u = url;
    ImageProvider? img;
    if (u != null && u.isNotEmpty) {
      img = u.startsWith('data:') ? MemoryImage(UriData.parse(u).contentAsBytes()) : NetworkImage(u);
    }
    final circle = CircleAvatar(
      radius: radius,
      backgroundColor: Brand.orange,
      foregroundImage: img,
      child: Icon(icon, color: Colors.white, size: radius),
    );
    if (onTap == null) return circle;
    return GestureDetector(
      onTap: onTap,
      child: Stack(clipBehavior: Clip.none, children: [
        circle,
        PositionedDirectional(
          bottom: -2,
          end: -2,
          child: Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(color: context.card, shape: BoxShape.circle, border: Border.all(color: context.line)),
            child: const Icon(Icons.photo_camera, size: 14, color: Brand.orange),
          ),
        ),
      ]),
    );
  }
}

/// Lets the person pick a photo from the phone, shrinks it, uploads it to their own folder
/// and saves it with [save]. Offers «إزالة الصورة» when there is one.
Future<void> changePhoto(BuildContext context, {required String? current, required Future<void> Function(String? url) save}) async {
  final choice = await showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        ListTile(
          leading: const Icon(Icons.photo_library_outlined),
          title: Text(tr('اختيار صورة من الجهاز')),
          onTap: () => Navigator.pop(ctx, 'gallery'),
        ),
        ListTile(
          leading: const Icon(Icons.photo_camera_outlined),
          title: Text(tr('تصوير بالكاميرا')),
          onTap: () => Navigator.pop(ctx, 'camera'),
        ),
        if (current != null)
          ListTile(
            leading: const Icon(Icons.delete_outline, color: Brand.danger),
            title: Text(tr('إزالة الصورة'), style: TextStyle(color: Brand.danger)),
            onTap: () => Navigator.pop(ctx, 'remove'),
          ),
      ]),
    ),
  );
  if (choice == null || !context.mounted) return;
  if (choice == 'remove') {
    await runAction(context, () => save(null), success: tr('تمت إزالة الصورة'));
    return;
  }
  final x = await ImagePicker().pickImage(
      source: choice == 'camera' ? ImageSource.camera : ImageSource.gallery, maxWidth: 600, maxHeight: 600, imageQuality: 80);
  if (x == null || !context.mounted) return;
  final b = context.backend;
  await runAction(context, () async {
    final bytes = await x.readAsBytes();
    final type = switch (x.mimeType) { 'image/png' => 'image/png', 'image/webp' => 'image/webp', _ => 'image/jpeg' };
    await save(await b.uploadMyPhoto(bytes, contentType: type));
  }, success: tr('تم تحديث الصورة'));
}

/// Picks a photo from the device and uploads it with [upload]. Returns its address, or null.
/// A photo from the camera or the gallery, made smaller; null if cancelled.
Future<({Uint8List bytes, String type})?> pickPhoto({bool camera = false, double maxWidth = 1600}) async {
  final x = await ImagePicker()
      .pickImage(source: camera ? ImageSource.camera : ImageSource.gallery, maxWidth: maxWidth, imageQuality: 85);
  if (x == null) return null;
  final type = switch (x.mimeType) { 'image/png' => 'image/png', 'image/webp' => 'image/webp', _ => 'image/jpeg' };
  return (bytes: await x.readAsBytes(), type: type);
}

Future<String?> pickAndUpload(BuildContext context,
    {required Future<String> Function(Uint8List bytes, String contentType) upload, double maxWidth = 1200}) async {
  final x = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: maxWidth, imageQuality: 82);
  if (x == null || !context.mounted) return null;
  String? url;
  await runAction(context, () async {
    final type = switch (x.mimeType) { 'image/png' => 'image/png', 'image/webp' => 'image/webp', _ => 'image/jpeg' };
    url = await upload(await x.readAsBytes(), type);
  });
  return url;
}
