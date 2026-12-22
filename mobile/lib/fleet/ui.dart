import 'dart:io';

import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import '../app/theme.dart';
import 'fleet_data.dart';

/// The driver-portal look from the prototype: large type, big black buttons,
/// white cards on sand, OK/Defect toggles.
abstract final class Fx {
  static const ink = Brand.ink;
  static const muted = Brand.muted;
  static const line = Brand.line;
  static const bg = Brand.sand;
  static const brand = Brand.black;
  static const ok = Brand.ok;
  static const bad = Brand.bad;
  static const okBg = Color(0xFFE6F4EA);
  static const badBg = Color(0xFFFBE9E7);
  static const amberText = Color(0xFF8A5A00);
  static const amberBg = Color(0xFFFFF4E0);
}

/// Page with the dark header, scrolling body and the Home | My entries tabs.
class PortalScaffold extends StatelessWidget {
  const PortalScaffold({
    super.key,
    required this.title,
    required this.children,
    this.onSignOut,
    this.tabs,
  });

  final String title;
  final List<Widget> children;
  final VoidCallback? onSignOut;
  final Widget? tabs;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Fx.bg,
      appBar: AppBar(
        backgroundColor: Fx.brand,
        foregroundColor: Colors.white,
        automaticallyImplyLeading: false,
        title: Text(
          title,
          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
        ),
        actions: [
          if (onSignOut != null)
            TextButton(
              onPressed: onSignOut,
              style: TextButton.styleFrom(foregroundColor: Colors.white),
              child: const Text(
                'Sign out',
                style: TextStyle(
                  fontSize: 15,
                  decoration: TextDecoration.underline,
                  decorationColor: Colors.white,
                ),
              ),
            ),
        ],
      ),
      body: SafeArea(
        bottom: tabs == null,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
          children: children,
        ),
      ),
      bottomNavigationBar: tabs,
    );
  }
}

/// The bar at the foot of the driver portal.
class PortalTabs extends StatelessWidget {
  const PortalTabs({
    super.key,
    required this.current,
    required this.onHome,
    required this.onEntries,
  });

  final String current; // home | mine
  final VoidCallback onHome;
  final VoidCallback onEntries;

  @override
  Widget build(BuildContext context) {
    Widget tab(String key, String label, VoidCallback onTap) => Expanded(
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 14),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w600,
              color: current == key ? Fx.brand : Fx.muted,
            ),
          ),
        ),
      ),
    );
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: Fx.line)),
      ),
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            tab('home', 'Home', onHome),
            tab('mine', 'My entries', onEntries),
            const PoweredBy(),
            const SizedBox(width: 12),
          ],
        ),
      ),
    );
  }
}

class PoweredBy extends StatelessWidget {
  const PoweredBy({super.key});

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      const Text('Powered by', style: TextStyle(fontSize: 11, color: Fx.muted)),
      const SizedBox(width: 6),
      Image.asset('assets/images/qalibrated_systems.png', height: 26),
    ],
  );
}

class H2 extends StatelessWidget {
  const H2(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 4, bottom: 10),
    child: Text(
      text,
      style: const TextStyle(
        fontSize: 24,
        fontWeight: FontWeight.w700,
        color: Fx.ink,
      ),
    ),
  );
}

class H3 extends StatelessWidget {
  const H3(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 20, bottom: 8),
    child: Text(
      text,
      style: const TextStyle(
        fontSize: 21,
        fontWeight: FontWeight.w700,
        color: Fx.ink,
      ),
    ),
  );
}

class Muted extends StatelessWidget {
  const Muted(this.text, {super.key, this.size = 16});
  final String text;
  final double size;
  @override
  Widget build(BuildContext context) => Text(
    text,
    style: TextStyle(color: Fx.muted, fontSize: size),
  );
}

class VehicleCard extends StatelessWidget {
  const VehicleCard(this.v, {super.key});
  final Vehicle v;
  @override
  Widget build(BuildContext context) => FxCard(
    margin: const EdgeInsets.only(bottom: 14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Muted('Your ${v.isTruck ? 'truck' : 'machine'}'),
        Text(
          v.name,
          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
        ),
        Muted('Last reading: ${FleetData.fmt(v.meter)}'),
      ],
    ),
  );
}

class FxCard extends StatelessWidget {
  const FxCard({
    super.key,
    required this.child,
    this.leftColor,
    this.margin = const EdgeInsets.symmetric(vertical: 10),
  });
  final Widget child;
  final Color? leftColor;
  final EdgeInsets margin;
  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    margin: margin,
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: Fx.line),
    ),
    clipBehavior: Clip.antiAlias,
    child: Container(
      decoration: leftColor == null
          ? null
          : BoxDecoration(
              border: Border(left: BorderSide(color: leftColor!, width: 6)),
            ),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: child,
    ),
  );
}

class ErrBox extends StatelessWidget {
  const ErrBox(this.text, {super.key, this.bold});
  final String text;
  final String? bold;
  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    margin: const EdgeInsets.only(top: 14),
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: Fx.badBg,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Text.rich(
      TextSpan(
        children: [
          if (bold != null)
            TextSpan(
              text: '$bold ',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          TextSpan(text: text),
        ],
      ),
      style: const TextStyle(color: Fx.bad, fontSize: 18),
    ),
  );
}

class DoneBox extends StatelessWidget {
  const DoneBox(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    margin: const EdgeInsets.symmetric(vertical: 8),
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    decoration: BoxDecoration(
      color: const Color(0xFFE6F4EC),
      borderRadius: BorderRadius.circular(8),
    ),
    child: Text(
      text,
      style: const TextStyle(
        color: Fx.ok,
        fontWeight: FontWeight.w600,
        fontSize: 18,
      ),
    ),
  );
}

class Pill extends StatelessWidget {
  const Pill(this.text, {super.key, this.c = 'ok'});
  final String text;
  final String c; // ok | soon | due
  @override
  Widget build(BuildContext context) {
    final (bg, fg) = switch (c) {
      'due' => (Fx.badBg, Fx.bad),
      'soon' => (Fx.amberBg, Fx.amberText),
      _ => (Fx.okBg, Fx.ok),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        text,
        style: TextStyle(color: fg, fontSize: 15, fontWeight: FontWeight.w700),
      ),
    );
  }
}

/// The large black buttons on the driver home page.
class BigButton extends StatelessWidget {
  const BigButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
  });
  final String icon;
  final String label;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Material(
      color: Fx.brand,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Row(
            children: [
              SizedBox(
                width: 40,
                child: Text(
                  icon,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 28),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  label,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// "Save", "Send report": full width, black.
class MainButton extends StatelessWidget {
  const MainButton(
    this.label, {
    super.key,
    required this.onPressed,
    this.light = false,
    this.busy = false,
  });
  final String label;
  final VoidCallback? onPressed;
  final bool light;
  final bool busy;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 12, bottom: 6),
    child: SizedBox(
      width: double.infinity,
      child: light
          ? OutlinedButton(
              onPressed: busy ? null : onPressed,
              style: OutlinedButton.styleFrom(
                foregroundColor: Fx.brand,
                side: const BorderSide(color: Fx.brand, width: 2),
                padding: const EdgeInsets.all(16),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                textStyle: const TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w700,
                ),
              ),
              child: Text(label),
            )
          : FilledButton(
              onPressed: busy ? null : onPressed,
              style: FilledButton.styleFrom(
                backgroundColor: Fx.brand,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.all(18),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                textStyle: const TextStyle(
                  fontSize: 21,
                  fontWeight: FontWeight.w700,
                ),
              ),
              child: busy
                  ? const SizedBox(
                      width: 24,
                      height: 24,
                      child: CircularProgressIndicator(
                        color: Colors.white,
                        strokeWidth: 2.5,
                      ),
                    )
                  : Text(label),
            ),
    ),
  );
}

class LinkButton extends StatelessWidget {
  const LinkButton(this.label, {super.key, required this.onPressed});
  final String label;
  final VoidCallback onPressed;
  @override
  Widget build(BuildContext context) => SizedBox(
    width: double.infinity,
    child: TextButton(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        foregroundColor: Fx.brand,
        textStyle: const TextStyle(fontSize: 18),
      ),
      child: Text(label),
    ),
  );
}

/// A bold label above a field, with an optional grey "(optional)".
class FieldLabel extends StatelessWidget {
  const FieldLabel(this.text, {super.key, this.note});
  final String text;
  final String? note;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 18, bottom: 8),
    child: Text.rich(
      TextSpan(
        children: [
          TextSpan(text: text),
          if (note != null)
            TextSpan(
              text: ' ($note)',
              style: const TextStyle(
                color: Fx.muted,
                fontSize: 16,
                fontWeight: FontWeight.w600,
              ),
            ),
        ],
      ),
      style: const TextStyle(
        fontSize: 19,
        fontWeight: FontWeight.w700,
        color: Fx.ink,
      ),
    ),
  );
}

InputDecoration fieldDecoration({String? hint}) => InputDecoration(
  hintText: hint,
  filled: true,
  fillColor: Colors.white,
  contentPadding: const EdgeInsets.all(15),
  enabledBorder: OutlineInputBorder(
    borderRadius: BorderRadius.circular(12),
    borderSide: const BorderSide(color: Fx.line, width: 2),
  ),
  focusedBorder: OutlineInputBorder(
    borderRadius: BorderRadius.circular(12),
    borderSide: const BorderSide(color: Fx.brand, width: 2),
  ),
  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
);

class FxText extends StatelessWidget {
  const FxText({
    super.key,
    required this.controller,
    this.hint,
    this.number = false,
    this.lines = 1,
    this.onChanged,
  });
  final TextEditingController controller;
  final String? hint;
  final bool number;
  final int lines;
  final ValueChanged<String>? onChanged;
  @override
  Widget build(BuildContext context) => TextField(
    controller: controller,
    minLines: lines,
    maxLines: lines == 1 ? 1 : lines + 2,
    keyboardType: number
        ? const TextInputType.numberWithOptions(decimal: true)
        : TextInputType.text,
    inputFormatters: number
        ? [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))]
        : null,
    style: const TextStyle(fontSize: 21),
    decoration: fieldDecoration(hint: hint),
    onChanged: onChanged,
  );
}

class FxSelect extends StatelessWidget {
  const FxSelect({
    super.key,
    required this.value,
    required this.options,
    required this.onChanged,
    this.hint = 'Choose...',
  });
  final String? value;

  /// (value, label) pairs.
  final List<(String, String)> options;
  final ValueChanged<String?> onChanged;
  final String? hint;
  @override
  Widget build(BuildContext context) => DropdownButtonFormField<String>(
    initialValue: value,
    isExpanded: true,
    decoration: fieldDecoration(),
    hint: hint == null
        ? null
        : Text(hint!, style: const TextStyle(fontSize: 21, color: Fx.muted)),
    style: const TextStyle(fontSize: 21, color: Fx.ink),
    items: [
      for (final (v, l) in options)
        DropdownMenuItem(
          value: v,
          child: Text(l, overflow: TextOverflow.ellipsis),
        ),
    ],
    onChanged: onChanged,
  );
}

/// Two large choices side by side: OK / Defect, Yes / No.
class YesNo extends StatelessWidget {
  const YesNo({
    super.key,
    required this.value,
    required this.onChanged,
    this.yes = 'Yes',
    this.no = 'No',
    this.yesValue,
    this.noValue,
  });
  final String? value;
  final ValueChanged<String> onChanged;
  final String yes;
  final String no;
  final String? yesValue;
  final String? noValue;
  @override
  Widget build(BuildContext context) {
    final yv = yesValue ?? yes;
    final nv = noValue ?? no;
    Widget btn(String label, String v, bool isYes) {
      final on = value == v;
      final colour = isYes ? Fx.ok : Fx.bad;
      return Expanded(
        child: Material(
          color: on ? (isYes ? Fx.okBg : Fx.badBg) : Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: on ? colour : Fx.line, width: 2),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () {
              HapticFeedback.selectionClick();
              onChanged(v);
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Text(
                label,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                  color: on ? colour : Fx.ink,
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Row(
      children: [
        btn(yes, yv, true),
        const SizedBox(width: 12),
        btn(no, nv, false),
      ],
    );
  }
}

/// A date field that opens the calendar.
class FxDate extends StatelessWidget {
  const FxDate({super.key, required this.value, required this.onChanged});
  final String? value;
  final ValueChanged<String> onChanged;
  @override
  Widget build(BuildContext context) => InkWell(
    borderRadius: BorderRadius.circular(12),
    onTap: () async {
      final now = DateTime.now();
      final picked = await showDatePicker(
        context: context,
        initialDate: DateTime.tryParse(value ?? '') ?? now,
        firstDate: DateTime(now.year - 5),
        lastDate: DateTime(now.year + 10),
      );
      if (picked != null) onChanged(FleetData.isoDate(picked));
    },
    child: InputDecorator(
      decoration: fieldDecoration(),
      child: Row(
        children: [
          Expanded(
            child: Text(
              value == null ? 'Choose a date' : FleetData.fmtDate(value),
              style: TextStyle(
                fontSize: 21,
                color: value == null ? Fx.muted : Fx.ink,
              ),
            ),
          ),
          const Icon(Icons.calendar_today_outlined, color: Fx.muted),
        ],
      ),
    ),
  );
}

/// A photo from the camera or the gallery, copied into the app's own folder.
class PhotoField extends StatelessWidget {
  const PhotoField({super.key, required this.path, required this.onChanged});
  final String? path;
  final ValueChanged<String?> onChanged;

  Future<void> _pick(BuildContext context) async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Take a photo'),
              onTap: () => Navigator.pop(context, ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Choose from gallery'),
              onTap: () => Navigator.pop(context, ImageSource.gallery),
            ),
          ],
        ),
      ),
    );
    if (source == null) return;
    try {
      final picked = await ImagePicker().pickImage(
        source: source,
        imageQuality: 60,
        maxWidth: 1600,
      );
      if (picked == null) return;
      final dir = Directory(
        '${(await getApplicationSupportDirectory()).path}/photos',
      );
      await dir.create(recursive: true);
      final name = 'photo-${DateTime.now().millisecondsSinceEpoch}.jpg';
      final saved = await File(picked.path).copy('${dir.path}/$name');
      onChanged(saved.path);
    } on Object {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not take the photo. Try again.')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = path;
    if (p == null) {
      return OutlinedButton.icon(
        onPressed: () => _pick(context),
        icon: const Icon(Icons.photo_camera_outlined),
        label: const Text('Add photo'),
        style: OutlinedButton.styleFrom(
          minimumSize: const Size.fromHeight(56),
          foregroundColor: Fx.brand,
          side: const BorderSide(color: Fx.line, width: 2),
          textStyle: const TextStyle(fontSize: 19),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      );
    }
    return Row(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: Image.file(File(p), width: 84, height: 84, fit: BoxFit.cover),
        ),
        const SizedBox(width: 12),
        TextButton(
          onPressed: () => _pick(context),
          child: const Text('Change'),
        ),
        TextButton(
          onPressed: () => onChanged(null),
          child: const Text('Remove'),
        ),
      ],
    );
  }
}

void toast(BuildContext context, String text) {
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(
        text,
        style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700),
      ),
      backgroundColor: Fx.ok,
      behavior: SnackBarBehavior.floating,
      duration: const Duration(milliseconds: 1800),
    ),
  );
}
