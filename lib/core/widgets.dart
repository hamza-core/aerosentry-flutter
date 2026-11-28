import 'package:flutter/material.dart';

import 'theme.dart';

// PRESENTATION - the small building blocks every screen uses (same names as the iOS app's components).

class SectionHeader extends StatelessWidget {
  const SectionHeader(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.centerLeft,
        child: Padding(
          padding: const EdgeInsets.only(left: 4, top: 4),
          child: Text(text, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: context.colors.secondaryText)),
        ),
      );
}

class FootnoteText extends StatelessWidget {
  const FootnoteText(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.centerLeft,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Text(text, style: TextStyle(fontSize: 12.5, height: 1.35, color: context.colors.secondaryText)),
        ),
      );
}

class ErrorText extends StatelessWidget {
  const ErrorText(this.message, {super.key});
  final String? message;

  @override
  Widget build(BuildContext context) {
    final m = message;
    if (m == null || m.isEmpty) return const SizedBox.shrink();
    return Align(
      alignment: Alignment.centerLeft,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Text(m, style: TextStyle(fontSize: 13.5, color: context.colors.danger)),
      ),
    );
  }
}

class FormCard extends StatelessWidget {
  const FormCard({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final items = <Widget>[];
    for (var i = 0; i < children.length; i++) {
      if (i > 0) items.add(const FormDivider());
      items.add(children[i]);
    }
    return Container(
      decoration: BoxDecoration(color: context.colors.card, borderRadius: BorderRadius.circular(AppTheme.radius)),
      clipBehavior: Clip.antiAlias,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: items),
    );
  }
}

class FormDivider extends StatelessWidget {
  const FormDivider({super.key});

  @override
  Widget build(BuildContext context) => Divider(height: 0.5, thickness: 0.5, indent: 16, color: context.colors.border);
}

class LabeledFieldRow extends StatelessWidget {
  const LabeledFieldRow({
    super.key,
    required this.label,
    required this.controller,
    this.hint = '',
    this.keyboard,
    this.obscure = false,
    this.maxLines = 1,
    this.onChanged,
    this.fieldKey,
  });

  final String label;
  final TextEditingController controller;
  final String hint;
  final TextInputType? keyboard;
  final bool obscure;
  final int maxLines;
  final ValueChanged<String>? onChanged;
  final Key? fieldKey;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        child: Row(
          children: [
            SizedBox(width: 110, child: Text(label, style: const TextStyle(fontSize: 16))),
            Expanded(
              child: TextField(
                key: fieldKey,
                controller: controller,
                keyboardType: keyboard,
                obscureText: obscure,
                maxLines: obscure ? 1 : maxLines,
                minLines: 1,
                autocorrect: false,
                onChanged: onChanged,
                textAlign: TextAlign.right,
                style: const TextStyle(fontSize: 16),
                decoration: InputDecoration(hintText: hint, hintStyle: TextStyle(color: context.colors.secondaryText.withValues(alpha: 0.6))),
              ),
            ),
          ],
        ),
      );
}

// A row with a title on the left and a value on the right, like iOS settings rows.
class ValueRow extends StatelessWidget {
  const ValueRow({
    super.key,
    required this.title,
    this.value = '',
    this.valueColor,
    this.showDot = false,
    this.chevron = true,
    this.onTap,
    this.icon,
  });

  final String title;
  final String value;
  final Color? valueColor;
  final bool showDot;
  final bool chevron;
  final VoidCallback? onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final color = valueColor ?? context.colors.secondaryText;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            if (icon != null) ...[Icon(icon, size: 20, color: context.accent), const SizedBox(width: 12)],
            Expanded(child: Text(title, style: const TextStyle(fontSize: 16))),
            if (showDot) Container(width: 8, height: 8, margin: const EdgeInsets.only(right: 6), decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
            if (value.isNotEmpty) Flexible(child: Text(value, textAlign: TextAlign.right, style: TextStyle(fontSize: 15, color: color))),
            if (chevron && onTap != null) Padding(padding: const EdgeInsets.only(left: 6), child: Icon(Icons.chevron_right, size: 20, color: context.colors.secondaryText)),
          ],
        ),
      ),
    );
  }
}

class PrimaryButton extends StatelessWidget {
  const PrimaryButton({super.key, required this.title, required this.onPressed, this.loading = false});
  final String title;
  final VoidCallback? onPressed;
  final bool loading;

  @override
  Widget build(BuildContext context) => SizedBox(
        height: 50,
        child: FilledButton(
          onPressed: loading ? null : onPressed,
          style: FilledButton.styleFrom(
            backgroundColor: context.accent,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppTheme.radius)),
          ),
          child: loading
              ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
              : Text(title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
        ),
      );
}

class SecondaryButton extends StatelessWidget {
  const SecondaryButton({super.key, required this.title, required this.onPressed, this.destructive = false});
  final String title;
  final VoidCallback? onPressed;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final color = destructive ? context.colors.danger : context.accent;
    return SizedBox(
      height: 50,
      child: OutlinedButton(
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          foregroundColor: color,
          backgroundColor: context.colors.card,
          side: BorderSide.none,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppTheme.radius)),
        ),
        child: Text(title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
      ),
    );
  }
}

class EmptyCard extends StatelessWidget {
  const EmptyCard({super.key, required this.title, required this.message});
  final String title;
  final String message;

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: context.colors.card, borderRadius: BorderRadius.circular(AppTheme.radius)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w500)),
            const SizedBox(height: 4),
            Text(message, style: TextStyle(fontSize: 14, color: context.colors.secondaryText)),
          ],
        ),
      );
}

// The page layout used by every screen: grey background, 16 pt padding, scrolls, dismisses the keyboard on drag.
class ScreenBody extends StatelessWidget {
  const ScreenBody({super.key, required this.children, this.onRefresh});
  final List<Widget> children;
  final Future<void> Function()? onRefresh;

  @override
  Widget build(BuildContext context) {
    final list = ListView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.all(AppTheme.screenPadding),
      physics: onRefresh != null ? const AlwaysScrollableScrollPhysics() : null,
      children: [for (final c in children) Padding(padding: const EdgeInsets.only(bottom: 16), child: c)],
    );
    return onRefresh == null ? list : RefreshIndicator(onRefresh: onRefresh!, child: list);
  }
}

Future<bool> confirm(BuildContext context, {required String title, required String message, required String action, bool destructive = false}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (_) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
        TextButton(
          onPressed: () => Navigator.pop(context, true),
          child: Text(action, style: destructive ? TextStyle(color: context.colors.danger) : null),
        ),
      ],
    ),
  );
  return result ?? false;
}
