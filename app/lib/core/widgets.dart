import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show listEquals, mapEquals;
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../services/webcam.dart';
import 'config.dart';
import 'format.dart';
import 'rows.dart';
import 'store.dart';
import 'theme.dart';

const TextStyle mutedStyle = TextStyle(color: AppColors.muted, fontSize: 13);
const TextStyle boldStyle = TextStyle(fontWeight: FontWeight.w600);

// ---------- live data ----------

/// Shows a live list and keeps the same connection while the screen rebuilds.
class LiveList extends StatefulWidget {
  const LiveList({super.key, required this.collection, this.where = const {}, this.latest, required this.builder});
  final String collection;
  final Map<String, Object> where;
  final int? latest;
  final Widget Function(BuildContext context, List<Rec> rows) builder;

  @override
  State<LiveList> createState() => _LiveListState();
}

class _LiveListState extends State<LiveList> {
  late Stream<List<Rec>> _stream = _open();

  Stream<List<Rec>> _open() => store.watch(widget.collection, where: widget.where, latest: widget.latest);

  @override
  void didUpdateWidget(LiveList old) {
    super.didUpdateWidget(old);
    if (old.collection != widget.collection || !mapEquals(old.where, widget.where) || old.latest != widget.latest) {
      _stream = _open();
    }
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<Rec>>(
      stream: _stream,
      builder: (context, snap) {
        if (snap.hasError) return const Notice('This information could not be loaded. Check your internet connection and try again.', isError: true);
        final data = snap.data;
        if (data == null) return const Loading();
        return widget.builder(context, newestFirst(data));
      },
    );
  }
}

/// Shows one live record.
class LiveDoc extends StatefulWidget {
  const LiveDoc({super.key, required this.collection, required this.id, required this.builder});
  final String collection;
  final String id;
  final Widget Function(BuildContext context, Rec? row) builder;

  @override
  State<LiveDoc> createState() => _LiveDocState();
}

class _LiveDocState extends State<LiveDoc> {
  late Stream<Rec?> _stream = store.watchDoc(widget.collection, widget.id);

  @override
  void didUpdateWidget(LiveDoc old) {
    super.didUpdateWidget(old);
    if (old.collection != widget.collection || old.id != widget.id) {
      _stream = store.watchDoc(widget.collection, widget.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<Rec?>(
      stream: _stream,
      builder: (context, snap) {
        if (snap.hasError) return const Notice('This information could not be loaded.', isError: true);
        if (snap.connectionState == ConnectionState.waiting) return const Loading();
        return widget.builder(context, snap.data);
      },
    );
  }
}

class Loading extends StatelessWidget {
  const Loading({super.key});
  @override
  Widget build(BuildContext context) => const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator()));
}

// ---------- layout ----------

/// A scrolling page with comfortable margins and a readable width on large screens.
class PageBody extends StatelessWidget {
  const PageBody({super.key, required this.children, this.maxWidth = 760});
  final List<Widget> children;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        child: Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: maxWidth),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
          ),
        ),
      ),
    );
  }
}

class AppCard extends StatelessWidget {
  const AppCard({super.key, required this.child, this.onTap, this.color = Colors.white, this.padding = const EdgeInsets.all(16)});
  final Widget child;
  final VoidCallback? onTap;
  final Color color;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 0,
      color: color,
      margin: const EdgeInsets.only(bottom: 12),
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: const BorderSide(color: AppColors.line)),
      child: InkWell(onTap: onTap, child: Padding(padding: padding, child: child)),
    );
  }
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 24, bottom: 12),
      child: Text(text, style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w700)),
    );
  }
}

class InfoRow extends StatelessWidget {
  const InfoRow(this.label, this.value, {super.key, this.color});
  final String label;
  final String value;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(flex: 2, child: Text(label, style: const TextStyle(color: AppColors.muted))),
          const SizedBox(width: 12),
          Expanded(
            flex: 3,
            child: Text(value, textAlign: TextAlign.right, style: TextStyle(fontWeight: FontWeight.w600, color: color)),
          ),
        ],
      ),
    );
  }
}

class Notice extends StatelessWidget {
  const Notice(this.text, {super.key, this.isError = false, this.icon = Icons.info_outline});
  final String text;
  final bool isError;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: isError ? AppColors.redSoft : AppColors.soft, borderRadius: BorderRadius.circular(12)),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: isError ? AppColors.red : AppColors.darkGreen),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: TextStyle(color: isError ? AppColors.red : AppColors.darkGreen))),
        ],
      ),
    );
  }
}

class EmptyState extends StatelessWidget {
  const EmptyState(this.text, {super.key, this.icon = Icons.inbox_outlined});
  final String text;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 20),
      child: Column(
        children: [
          Icon(icon, size: 44, color: AppColors.green),
          const SizedBox(height: 12),
          Text(text, textAlign: TextAlign.center, style: const TextStyle(color: AppColors.muted)),
        ],
      ),
    );
  }
}

class StatusChip extends StatelessWidget {
  const StatusChip(this.status, {super.key});
  final String status;

  static const Map<String, String> _labels = {
    'pending': 'Pending',
    'verified': 'Verified',
    'approved': 'Approved',
    'rejected': 'Rejected',
    'suspended': 'Suspended',
    'correction': 'Needs correction',
    'active': 'Active',
    'closed': 'Closed',
    'completed': 'Completed',
    'hidden': 'Hidden',
    'successful': 'Successful',
    'processing': 'Payment not finished',
    'failed': 'Failed',
    'open': 'Open',
    'resolved': 'Resolved',
    'draft': 'Draft',
    'published': 'Published',
  };

  @override
  Widget build(BuildContext context) {
    final bad = ['rejected', 'suspended', 'failed', 'High'].contains(status);
    final wait = ['pending', 'processing', 'correction', 'open', 'draft', 'hidden', 'Medium'].contains(status);
    final fore = bad ? AppColors.red : (wait ? AppColors.amber : AppColors.darkGreen);
    final back = bad ? AppColors.redSoft : (wait ? AppColors.amberSoft : AppColors.soft);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: back, borderRadius: BorderRadius.circular(20)),
      child: Text(_labels[status] ?? status, style: TextStyle(color: fore, fontSize: 12.5, fontWeight: FontWeight.w600)),
    );
  }
}

class ProgressLine extends StatelessWidget {
  const ProgressLine(this.value, {super.key});
  final double value;
  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(6),
      child: LinearProgressIndicator(value: value, minHeight: 8, color: AppColors.green, backgroundColor: AppColors.soft),
    );
  }
}

/// Number tiles that wrap to fit any screen.
class StatGrid extends StatelessWidget {
  const StatGrid(this.items, {super.key});
  final Map<String, String> items;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        final columns = box.maxWidth > 700 ? 4 : 2;
        final width = ((box.maxWidth - (columns - 1) * 10) / columns).floorToDouble();
        return Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            for (final e in items.entries)
              Container(
                width: width,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(color: AppColors.soft, borderRadius: BorderRadius.circular(16)),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(e.value, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700, color: AppColors.darkGreen)),
                    ),
                    const SizedBox(height: 4),
                    Text(e.key, style: mutedStyle),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }
}

/// A simple horizontal bar chart.
class BarList extends StatelessWidget {
  const BarList(this.values, {super.key});
  final Map<String, int> values;

  @override
  Widget build(BuildContext context) {
    final top = values.values.fold<int>(0, (a, b) => b > a ? b : a);
    return Column(
      children: [
        for (final e in values.entries)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(child: Text(e.key)),
                    const SizedBox(width: 8),
                    Text(money(e.value), style: boldStyle),
                  ],
                ),
                const SizedBox(height: 5),
                ProgressLine(top == 0 ? 0 : e.value / top),
              ],
            ),
          ),
      ],
    );
  }
}

// ---------- actions and forms ----------

void showMessage(BuildContext context, String text, {bool isError = false}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text), backgroundColor: isError ? AppColors.red : AppColors.darkGreen));
}

/// Runs an action and always tells the user whether it worked.
Future<bool> runAction(BuildContext context, Future<void> Function() action, {String? success}) async {
  try {
    await action();
    if (success != null && context.mounted) showMessage(context, success);
    return true;
  } catch (e) {
    if (context.mounted) showMessage(context, e is AppException ? e.message : 'Something went wrong. Please try again.', isError: true);
    return false;
  }
}

/// A button that cannot be pressed twice while it is working.
class BusyButton extends StatefulWidget {
  const BusyButton({super.key, required this.label, required this.onPressed, this.outlined = false, this.icon});
  final String label;
  final Future<void> Function()? onPressed;
  final bool outlined;
  final IconData? icon;

  @override
  State<BusyButton> createState() => _BusyButtonState();
}

class _BusyButtonState extends State<BusyButton> {
  bool _busy = false;

  Future<void> _run() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await widget.onPressed!();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final press = _busy || widget.onPressed == null ? null : _run;
    final child = _busy
        ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.4))
        : Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (widget.icon != null) ...[Icon(widget.icon, size: 20), const SizedBox(width: 8)],
              Flexible(child: Text(widget.label, textAlign: TextAlign.center)),
            ],
          );
    return widget.outlined ? OutlinedButton(onPressed: press, child: child) : FilledButton(onPressed: press, child: child);
  }
}

InputDecoration fieldStyle(String label, {String? hint, IconData? icon}) {
  return InputDecoration(
    labelText: label,
    hintText: hint,
    prefixIcon: icon == null ? null : Icon(icon),
    filled: true,
    fillColor: Colors.white,
    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
    enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: AppColors.line)),
  );
}

class TextInput extends StatefulWidget {
  const TextInput(this.label, this.controller, {super.key, this.optional = false, this.lines = 1, this.keyboard, this.hidden = false, this.check, this.hint, this.help, this.live = false, this.onChanged, this.onSubmit});
  final String label;
  final TextEditingController controller;
  final bool optional;
  final int lines;
  final TextInputType? keyboard;

  /// For passwords. Adds a button that shows or hides the text.
  final bool hidden;
  final String? Function(String value)? check;
  final String? hint;
  final String? help;

  /// Shows mistakes while the person is typing, not only after the button is pressed.
  final bool live;
  final ValueChanged<String>? onChanged;
  final VoidCallback? onSubmit;

  @override
  State<TextInput> createState() => _TextInputState();
}

class _TextInputState extends State<TextInput> {
  late bool _covered = widget.hidden;

  @override
  Widget build(BuildContext context) {
    final label = widget.label;
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: TextFormField(
        controller: widget.controller,
        maxLines: widget.lines,
        obscureText: _covered,
        keyboardType: widget.keyboard,
        onChanged: widget.onChanged,
        onFieldSubmitted: widget.onSubmit == null ? null : (_) => widget.onSubmit!(),
        autovalidateMode: widget.live ? AutovalidateMode.onUserInteraction : AutovalidateMode.disabled,
        decoration: fieldStyle(widget.optional ? '$label (optional)' : label, hint: widget.hint).copyWith(
          helperText: widget.help,
          helperMaxLines: 2,
          errorMaxLines: 2,
          suffixIcon: widget.hidden
              ? IconButton(
                  tooltip: _covered ? 'Show password' : 'Hide password',
                  icon: Icon(_covered ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                  onPressed: () => setState(() => _covered = !_covered),
                )
              : null,
        ),
        validator: (v) {
          // A password is checked exactly as typed, spaces included.
          final value = widget.hidden ? (v ?? '') : (v ?? '').trim();
          if (value.isEmpty) return widget.optional ? null : '$label is required';
          return widget.check == null ? null : widget.check!(value);
        },
      ),
    );
  }
}

String? checkAmount(String value) {
  final n = int.tryParse(value.replaceAll(',', ''));
  return n == null || n <= 0 ? 'Enter a whole amount, for example 1000' : null;
}

int amountOf(TextEditingController c) => int.tryParse(c.text.replaceAll(',', '').trim()) ?? 0;

class ChoiceInput extends StatelessWidget {
  const ChoiceInput({super.key, required this.label, required this.value, required this.options, required this.onChanged});
  final String label;
  final String? value;

  /// Value to visible label.
  final Map<String, String> options;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: InputDecorator(
        decoration: fieldStyle(label),
        isEmpty: !options.containsKey(value),
        child: DropdownButtonHideUnderline(
          child: DropdownButton<String>(
            isExpanded: true,
            isDense: true,
            value: options.containsKey(value) ? value : null,
            items: [
              for (final e in options.entries)
                DropdownMenuItem<String>(value: e.key, child: Text(e.value, overflow: TextOverflow.ellipsis)),
            ],
            onChanged: (v) {
              if (v != null) onChanged(v);
            },
          ),
        ),
      ),
    );
  }
}

Map<String, String> get categoryOptions => {for (final c in categories) c: c};

class DateInput extends StatelessWidget {
  const DateInput({super.key, required this.label, required this.value, required this.onChanged, this.first, this.last});
  final String label;
  final DateTime value;
  final ValueChanged<DateTime> onChanged;
  final DateTime? first;
  final DateTime? last;

  Future<void> _pick(BuildContext context) async {
    final from = first ?? DateTime(2020);
    final to = last ?? DateTime.now().add(const Duration(days: 730));
    final start = value.isBefore(from) ? from : (value.isAfter(to) ? to : value);
    final picked = await showDatePicker(context: context, initialDate: start, firstDate: from, lastDate: to);
    if (picked != null) onChanged(picked);
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: InkWell(
        onTap: () => _pick(context),
        child: InputDecorator(
          decoration: fieldStyle(label, icon: Icons.calendar_today_outlined),
          child: Text(dateText(value.millisecondsSinceEpoch)),
        ),
      ),
    );
  }
}

/// Asks for a short text, for example a rejection reason. Returns null if cancelled.
Future<String?> askText(BuildContext context, {required String title, required String label, String action = 'Submit'}) {
  return showDialog<String>(context: context, builder: (_) => _TextDialog(title: title, label: label, action: action));
}

class _TextDialog extends StatefulWidget {
  const _TextDialog({required this.title, required this.label, required this.action});
  final String title;
  final String label;
  final String action;
  @override
  State<_TextDialog> createState() => _TextDialogState();
}

class _TextDialogState extends State<_TextDialog> {
  final _form = GlobalKey<FormState>();
  final _text = TextEditingController();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: SizedBox(width: 400, child: Form(key: _form, child: TextInput(widget.label, _text, lines: 3))),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(
          onPressed: () {
            if (_form.currentState!.validate()) Navigator.pop(context, _text.text.trim());
          },
          child: Text(widget.action),
        ),
      ],
    );
  }
}

Future<bool> confirm(BuildContext context, String title, String message, {String action = 'Confirm'}) async {
  final answer = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(action)),
      ],
    ),
  );
  return answer == true;
}

// ---------- images ----------

class PickedImage {
  const PickedImage(this.file, this.bytes);
  final XFile file;
  final Uint8List bytes;
  Rec toData() => {'base64': base64Encode(bytes)};
}

class ImageInput extends StatelessWidget {
  const ImageInput({super.key, required this.label, required this.image, required this.onPicked, this.help, this.camera = true});
  final String label;
  final PickedImage? image;
  final ValueChanged<PickedImage> onPicked;
  final String? help;
  final bool camera;

  Future<void> _pick(BuildContext context, ImageSource source) async {
    try {
      if (source == ImageSource.camera && webcamAvailable) {
        final photo = await takeWebcamPhoto();
        if (photo != null) onPicked(PickedImage(XFile.fromData(photo, name: 'camera.jpg', mimeType: 'image/jpeg'), photo));
        return;
      }
      final file = await ImagePicker().pickImage(source: source, maxWidth: 1600, maxHeight: 2200, imageQuality: 82);
      if (file == null) return;
      final bytes = await file.readAsBytes();
      onPicked(PickedImage(file, bytes));
    } on AppException catch (e) {
      if (context.mounted) showMessage(context, e.message, isError: true);
    } catch (_) {
      if (context.mounted) showMessage(context, 'The image could not be opened. Please try another one.', isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: boldStyle),
          if (help != null) Text(help!, style: mutedStyle),
          const SizedBox(height: 10),
          if (image != null) ...[
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: Image.memory(image!.bytes, height: 180, width: double.infinity, fit: BoxFit.contain),
            ),
            const SizedBox(height: 10),
          ],
          Wrap(
            spacing: 10,
            runSpacing: 8,
            children: [
              if (camera)
                OutlinedButton.icon(onPressed: () => _pick(context, ImageSource.camera), icon: const Icon(Icons.photo_camera_outlined), label: const Text('Camera')),
              OutlinedButton.icon(onPressed: () => _pick(context, ImageSource.gallery), icon: const Icon(Icons.image_outlined), label: Text(image == null ? 'Choose image' : 'Change image')),
            ],
          ),
        ],
      ),
    );
  }
}

/// Shows a stored image. The backend checks that the user may see it.
class StoredImage extends StatefulWidget {
  const StoredImage(this.fileId, {super.key, this.height = 260, this.fit = BoxFit.contain, this.radius = 12});
  final String fileId;
  final double height;
  final BoxFit fit;
  final double radius;

  static final Map<String, Uint8List> _cache = {};
  static void clearCache() => _cache.clear();

  @override
  State<StoredImage> createState() => _StoredImageState();
}

class _StoredImageState extends State<StoredImage> {
  late Future<Uint8List> _future = _load();

  Future<Uint8List> _load() async {
    final saved = StoredImage._cache[widget.fileId];
    if (saved != null) return saved;
    final r = await store.call('getFile', {'fileId': widget.fileId});
    final bytes = base64Decode(r.s('base64'));
    StoredImage._cache[widget.fileId] = bytes;
    return bytes;
  }

  @override
  void didUpdateWidget(StoredImage old) {
    super.didUpdateWidget(old);
    if (old.fileId != widget.fileId) _future = _load();
  }

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(widget.radius),
      child: FutureBuilder<Uint8List>(
        future: _future,
        builder: (context, snap) {
          if (snap.hasError) return const Notice('The image could not be loaded.', isError: true);
          final bytes = snap.data;
          if (bytes == null) return SizedBox(height: widget.height, child: const Loading());
          return Image.memory(bytes, height: widget.height, width: double.infinity, fit: widget.fit);
        },
      ),
    );
  }
}

IconData categoryIcon(String category) {
  switch (category) {
    case 'Food & Grocery':
      return Icons.shopping_basket_outlined;
    case 'Medical Assistance':
      return Icons.medical_services_outlined;
    case 'Education':
      return Icons.school_outlined;
    case 'Orphan Support':
      return Icons.child_care;
    case 'Emergency Relief':
      return Icons.volunteer_activism_outlined;
    case 'Clean Water':
      return Icons.water_drop_outlined;
    default:
      return Icons.favorite_border;
  }
}

/// Illustration of a category. To use your own photo, replace the file in assets/images.
String categoryImage(String category) {
  const names = {
    'Food & Grocery': 'food',
    'Medical Assistance': 'medical',
    'Education': 'education',
    'Orphan Support': 'orphan',
    'Emergency Relief': 'relief',
    'Clean Water': 'water',
  };
  return 'assets/images/${names[category] ?? 'other'}.png';
}

/// The photo uploaded by the organization, or the category illustration when there is none.
class CoverImage extends StatelessWidget {
  const CoverImage({super.key, required this.fileId, required this.category, this.height = 180, this.radius = 0});
  final String fileId;
  final String category;
  final double height;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: fileId.isNotEmpty
          ? StoredImage(fileId, height: height, fit: BoxFit.cover, radius: 0)
          : Image.asset(categoryImage(category), height: height, width: double.infinity, fit: BoxFit.cover, excludeFromSemantics: true),
    );
  }
}

/// Cards in one, two or three equal columns, depending on the screen.
class CardGrid extends StatelessWidget {
  const CardGrid({super.key, required this.children, this.columns = 3});
  final List<Widget> children;
  final int columns;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        final fit = box.maxWidth >= 900 ? 3 : (box.maxWidth >= 600 ? 2 : 1);
        final n = fit < columns ? fit : columns;
        const gap = 18.0;
        final width = ((box.maxWidth - (n - 1) * gap) / n).floorToDouble();
        return Wrap(spacing: gap, runSpacing: 6, children: [for (final c in children) SizedBox(width: width, child: c)]);
      },
    );
  }
}

/// Two parts side by side on a wide screen, one below the other on a phone.
class TwoColumns extends StatelessWidget {
  const TwoColumns({super.key, required this.left, required this.right, this.leftFlex = 1, this.rightFlex = 1});
  final Widget left;
  final Widget right;
  final int leftFlex;
  final int rightFlex;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        if (box.maxWidth < 820) return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [left, right]);
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [Expanded(flex: leftFlex, child: left), const SizedBox(width: 24), Expanded(flex: rightFlex, child: right)],
        );
      },
    );
  }
}

/// A ring chart. The colors follow the order of the values.
class RingChart extends StatelessWidget {
  const RingChart({super.key, required this.values, required this.colors, required this.title, required this.subtitle});
  final List<int> values;
  final List<Color> colors;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 190,
      height: 190,
      child: CustomPaint(
        painter: _RingPainter(values, colors),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(title, style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w700, color: AppColors.darkGreen)),
              Text(subtitle, style: mutedStyle),
            ],
          ),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  const _RingPainter(this.values, this.colors);
  final List<int> values;
  final List<Color> colors;

  @override
  void paint(Canvas canvas, Size size) {
    final area = Rect.fromLTWH(13, 13, size.width - 26, size.height - 26);
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 24;
    canvas.drawArc(area, 0, 6.2832, false, pen..color = AppColors.line);
    final total = values.fold<int>(0, (a, b) => a + (b > 0 ? b : 0));
    if (total == 0) return;
    var start = -1.5708;
    for (var i = 0; i < values.length; i++) {
      if (values[i] <= 0) continue;
      final sweep = 6.2832 * values[i] / total;
      canvas.drawArc(area, start, sweep, false, pen..color = colors[i % colors.length]);
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(_RingPainter old) => !listEquals(old.values, values);
}

class ColorKey extends StatelessWidget {
  const ColorKey({super.key, required this.color, required this.label, required this.value});
  final Color color;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Container(width: 12, height: 12, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3))),
          const SizedBox(width: 10),
          Expanded(child: Text(label)),
          Text(value, style: boldStyle),
        ],
      ),
    );
  }
}

Future<T?> openPage<T>(BuildContext context, Widget page) => Navigator.push<T>(context, MaterialPageRoute<T>(builder: (_) => page));

// ---------- dashboard frame ----------

/// The HaqDar mark and name, used in the top bar and the side menu.
class AppLogo extends StatelessWidget {
  const AppLogo({super.key});
  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Image.asset('assets/images/logo.png', height: 40, excludeFromSemantics: true),
        const SizedBox(width: 10),
        const Text.rich(
          TextSpan(
            text: 'Haq',
            children: [TextSpan(text: 'Dar', style: TextStyle(color: Color(0xFF4C962F)))],
          ),
          style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: AppColors.darkGreen),
        ),
      ],
    );
  }
}

class NavItem {
  const NavItem(this.label, this.icon, this.builder);
  final String label;
  final IconData icon;
  final Widget Function(void Function(String label) goTo) builder;
}

/// Side menu on wide screens, drawer on phones. Used by organizations and admins.
class DashboardShell extends StatefulWidget {
  const DashboardShell({super.key, required this.title, required this.items});
  final String title;
  final List<NavItem> items;

  @override
  State<DashboardShell> createState() => _DashboardShellState();
}

class _DashboardShellState extends State<DashboardShell> {
  int _index = 0;

  void _goTo(String label) {
    final i = widget.items.indexWhere((e) => e.label == label);
    if (i >= 0) setState(() => _index = i);
  }

  Widget _menu({required bool inDrawer}) {
    return Material(
      color: Colors.white,
      child: SafeArea(
        child: ListView(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
          children: [
            const Padding(padding: EdgeInsets.fromLTRB(12, 4, 12, 8), child: AppLogo()),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
              child: Text(widget.title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: AppColors.darkGreen)),
            ),
            for (var i = 0; i < widget.items.length; i++)
              ListTile(
                dense: true,
                selected: i == _index,
                selectedTileColor: AppColors.green,
                selectedColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                leading: Icon(widget.items[i].icon),
                title: Text(widget.items[i].label, style: const TextStyle(fontSize: 15)),
                onTap: () {
                  setState(() => _index = i);
                  if (inDrawer) Navigator.pop(context);
                },
              ),
            const Divider(height: 24),
            ListTile(
              dense: true,
              leading: const Icon(Icons.logout),
              title: const Text('Logout', style: TextStyle(fontSize: 15)),
              onTap: () => logout(context),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 900;
    // The menu gets shorter when an organization is suspended.
    if (_index >= widget.items.length) _index = 0;
    final item = widget.items[_index];
    final page = KeyedSubtree(key: ValueKey<String>(item.label), child: item.builder(_goTo));
    return Scaffold(
      appBar: AppBar(title: Text(item.label), automaticallyImplyLeading: !wide, actions: const [DemoTag()]),
      drawer: wide ? null : Drawer(child: _menu(inDrawer: true)),
      body: wide
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [SizedBox(width: 248, child: _menu(inDrawer: false)), Expanded(child: page)],
            )
          : page,
    );
  }
}

Future<void> logout(BuildContext context) async {
  if (!await confirm(context, 'Logout', 'Do you want to log out?', action: 'Logout')) return;
  if (!context.mounted) return;
  Navigator.popUntil(context, (r) => r.isFirst);
  StoredImage.clearCache();
  await store.signOut();
}

class DemoTag extends StatelessWidget {
  const DemoTag({super.key});
  @override
  Widget build(BuildContext context) {
    if (!store.isDemo) return const SizedBox.shrink();
    return const Padding(padding: EdgeInsets.only(right: 12), child: Center(child: StatusChip('Demo data')));
  }
}

/// Filter chips shared by the list pages.
class FilterRow extends StatelessWidget {
  const FilterRow({super.key, required this.options, required this.value, required this.onChanged});
  final Map<String, String> options;
  final String value;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Wrap(
        spacing: 8,
        runSpacing: 4,
        children: [
          for (final e in options.entries) ChoiceChip(label: Text(e.value), selected: e.key == value, onSelected: (_) => onChanged(e.key)),
        ],
      ),
    );
  }
}
