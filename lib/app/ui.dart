import 'package:flutter/material.dart';

/// Shared look for every screen: the same spacing, the same cards, and one
/// meaning per colour (green = good, orange = careful, red = a problem,
/// grey = everything else).

const kPage = EdgeInsets.fromLTRB(16, 8, 16, 24);
const kGap = SizedBox(height: 16);
const kGapSm = SizedBox(height: 8);

class AppColors {
  static const good = Color(0xFF2E7D32);
  static const warn = Color(0xFFEF6C00);
  static const bad = Color(0xFFC62828);
}

/// A heading above a block, with an optional widget on the right.
class SectionTitle extends StatelessWidget {
  final String text;
  final Widget? trailing;
  const SectionTitle(this.text, {super.key, this.trailing});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8, top: 4),
      child: Row(children: [
        Expanded(
          child: Text(text,
              style: Theme.of(context)
                  .textTheme
                  .titleMedium
                  ?.copyWith(fontWeight: FontWeight.w600)),
        ),
        if (trailing != null) trailing!,
      ]),
    );
  }
}

/// The one card style: flat, rounded, with a thin border.
class AppCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? color;
  const AppCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      elevation: 0,
      margin: EdgeInsets.zero,
      color: color ?? scheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: scheme.outlineVariant),
      ),
      child: Padding(padding: padding, child: child),
    );
  }
}

/// A label on the left and a value on the right.
class InfoRow extends StatelessWidget {
  final String label;
  final String value;
  final bool bold;
  final bool muted;
  const InfoRow(this.label, this.value, {super.key, this.bold = false, this.muted = false});

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(
      fontWeight: bold ? FontWeight.w700 : null,
      color: muted ? Theme.of(context).colorScheme.onSurfaceVariant : null,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(children: [
        Expanded(child: Text(label, style: style)),
        const SizedBox(width: 12),
        Text(value, style: style),
      ]),
    );
  }
}

/// A small rounded label such as "Yes" or "Not now".
class StatusPill extends StatelessWidget {
  final String text;
  final Color color;
  final IconData icon;
  const StatusPill(this.text, {super.key, required this.color, required this.icon});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: color.withAlpha(36),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 18, color: color),
        const SizedBox(width: 6),
        Text(text, style: TextStyle(color: color, fontWeight: FontWeight.w700)),
      ]),
    );
  }
}

/// A notice with an icon, tinted in one of the meaning colours.
class Callout extends StatelessWidget {
  final IconData icon;
  final String text;
  final Color color;
  const Callout({super.key, required this.icon, required this.text, this.color = AppColors.warn});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withAlpha(26),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withAlpha(90)),
      ),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icon, size: 20, color: color),
        const SizedBox(width: 10),
        Expanded(child: Text(text)),
      ]),
    );
  }
}

/// Details tucked away until the user asks for them.
class Collapsible extends StatelessWidget {
  final String title;
  final List<Widget> children;
  final bool initiallyExpanded;
  const Collapsible({
    super.key,
    required this.title,
    required this.children,
    this.initiallyExpanded = false,
  });

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
      child: ExpansionTile(
        tilePadding: EdgeInsets.zero,
        childrenPadding: EdgeInsets.zero,
        initiallyExpanded: initiallyExpanded,
        title: Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500)),
        children: children,
      ),
    );
  }
}

/// One horizontal bar split into coloured shares, with a legend underneath.
class ShareBar extends StatelessWidget {
  final List<({String label, int value, Color color})> parts;
  const ShareBar({super.key, required this.parts});

  @override
  Widget build(BuildContext context) {
    final total = parts.fold<int>(0, (s, p) => s + p.value);
    if (total <= 0) return const SizedBox.shrink();
    final shown = parts.where((p) => p.value > 0).toList();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      ClipRRect(
        borderRadius: BorderRadius.circular(6),
        child: SizedBox(
          height: 10,
          child: Row(children: [
            for (final p in shown)
              Expanded(
                flex: (p.value * 1000 / total).round().clamp(1, 1000),
                child: ColoredBox(color: p.color),
              ),
          ]),
        ),
      ),
      const SizedBox(height: 8),
      Wrap(spacing: 16, runSpacing: 4, children: [
        for (final p in shown)
          Row(mainAxisSize: MainAxisSize.min, children: [
            Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(color: p.color, shape: BoxShape.circle),
            ),
            const SizedBox(width: 6),
            Text('${p.label} ${(p.value * 100 / total).round()}%',
                style: const TextStyle(fontSize: 12)),
          ]),
      ]),
    ]);
  }
}