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
          child: Text(text.toUpperCase(), style: TextStyle(fontSize: 13, color: context.colors.secondaryText)),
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
    // A Material (not a coloured box), so list rows can show their tap effect on it.
    return Material(
      color: context.colors.card,
      borderRadius: BorderRadius.circular(AppTheme.radius),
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
        // The title takes the width it needs (at most 62%); the value gets ALL the rest and sits at the right edge.
        child: LayoutBuilder(
          builder: (context, box) => Row(
            children: [
              if (icon != null) ...[Icon(icon, size: 20, color: context.accent), const SizedBox(width: 12)],
              ConstrainedBox(constraints: BoxConstraints(maxWidth: box.maxWidth * 0.62), child: Text(title, style: const TextStyle(fontSize: 16))),
              const SizedBox(width: 8),
              Expanded(
                child: Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                  if (showDot) Container(width: 8, height: 8, margin: const EdgeInsets.only(right: 6), decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
                  if (value.isNotEmpty) Flexible(child: Text(value, textAlign: TextAlign.right, style: TextStyle(fontSize: 15, color: color))),
                ]),
              ),
              if (chevron && onTap != null) Padding(padding: const EdgeInsets.only(left: 6), child: Icon(Icons.chevron_right, size: 20, color: context.colors.secondaryText)),
            ],
          ),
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

// The Aerosentry logo (the same picture as in the iOS app).
class AppLogo extends StatelessWidget {
  const AppLogo({super.key, this.size = 100});
  final double size; // the width

  @override
  Widget build(BuildContext context) => Center(child: Image.asset('assets/logo.png', width: size, fit: BoxFit.contain, semanticLabel: 'Aerosentry'));
}

// Logo, app name and a line under it, at the top of the Overview.
class PropertyHeader extends StatelessWidget {
  const PropertyHeader({super.key, required this.subtitle});
  final String subtitle;

  @override
  Widget build(BuildContext context) => Row(children: [
        const SizedBox(width: 56, height: 56, child: AppLogo(size: 44)),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Aerosentry', style: TextStyle(fontSize: 27, fontWeight: FontWeight.bold)),
            Text(subtitle, key: const Key('property-name'), style: TextStyle(fontSize: 13, color: context.colors.secondaryText)),
          ]),
        ),
      ]);
}

// A card with a coloured title and a message, for example "System not configured".
class NoticeCard extends StatelessWidget {
  const NoticeCard({super.key, required this.title, required this.message, this.color});
  final String title;
  final String message;
  final Color? color;

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: context.colors.card, borderRadius: BorderRadius.circular(AppTheme.radius)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: color ?? context.colors.warning)),
          const SizedBox(height: 8),
          Text(message, style: TextStyle(fontSize: 14, color: context.colors.secondaryText)),
        ]),
      );
}

// A big tick with a title and a message (the success screens).
class ResultMessage extends StatelessWidget {
  const ResultMessage({super.key, required this.title, required this.message});
  final String title;
  final String message;

  @override
  Widget build(BuildContext context) => Column(children: [
        Icon(Icons.check_circle, size: 72, color: context.colors.success),
        const SizedBox(height: 14),
        Text(title, textAlign: TextAlign.center, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        Text(message, textAlign: TextAlign.center, style: TextStyle(fontSize: 15, color: context.colors.secondaryText)),
      ]);
}

// A row inside a card with a name and a line under it, and anything at the end.
class TwoLineRow extends StatelessWidget {
  const TwoLineRow({super.key, required this.title, required this.subtitle, this.trailing, this.leading, this.onTap, this.chevron = false});
  final String title;
  final String subtitle;
  final Widget? trailing;
  final Widget? leading;
  final VoidCallback? onTap;
  final bool chevron;

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(children: [
            if (leading != null) ...[leading!, const SizedBox(width: 12)],
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: const TextStyle(fontSize: 16)),
                if (subtitle.isNotEmpty) Text(subtitle, style: TextStyle(fontSize: 13, color: context.colors.secondaryText)),
              ]),
            ),
            if (trailing != null) ...[const SizedBox(width: 8), trailing!],
            if (chevron) ...[const SizedBox(width: 4), Icon(Icons.chevron_right, size: 20, color: context.colors.secondaryText)],
          ]),
        ),
      );
}

// A coloured dot with a word, for example a green "Active".
class StatusDot extends StatelessWidget {
  const StatusDot({super.key, required this.text, required this.color});
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 8, height: 8, margin: const EdgeInsets.only(right: 6), decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
        Text(text, style: TextStyle(color: color)),
      ]);
}

// The solid red button (delete).
class DangerButton extends StatelessWidget {
  const DangerButton({super.key, required this.title, required this.onPressed});
  final String title;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => SizedBox(
        height: 50,
        child: FilledButton(
          onPressed: onPressed,
          style: FilledButton.styleFrom(backgroundColor: context.colors.danger, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppTheme.radius))),
          child: Text(title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
        ),
      );
}
