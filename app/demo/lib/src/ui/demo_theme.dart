import 'package:cupertino_ui/cupertino_ui.dart';

abstract final class DemoColors {
  static const Color canvas = Color(0xFFF6F7F9);
  static const Color surface = Color(0xFFFFFFFF);
  static const Color subtleSurface = Color(0xFFF1F3F6);
  static const Color border = Color(0xFFE5E7EB);
  static const Color ink = Color(0xFF111827);
  static const Color secondary = Color(0xFF6B7280);
  static const Color muted = Color(0xFF9CA3AF);

  static const Color accent = Color(0xFF2563EB);
  static const Color accentSoft = Color(0xFFEFF6FF);

  static const Color pass = Color(0xFF059669);
  static const Color passSoft = Color(0xFFECFDF5);

  static const Color fail = Color(0xFFDC2626);
  static const Color failSoft = Color(0xFFFEF2F2);

  static const Color warn = Color(0xFFD97706);
  static const Color warnSoft = Color(0xFFFFFBEB);

  static const Color codeBg = Color(0xFF0F172A);
  static const Color codeFg = Color(0xFFE2E8F0);
}

const List<FontFeature> kTabularFigures = <FontFeature>[
  FontFeature.tabularFigures(),
];

class DemoPanel extends StatelessWidget {
  const DemoPanel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(14),
    this.color = DemoColors.surface,
    this.borderColor = DemoColors.border,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color color;
  final Color borderColor;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor),
      ),
      child: Padding(padding: padding, child: child),
    );
  }
}

class DemoPill extends StatelessWidget {
  const DemoPill({
    super.key,
    required this.label,
    required this.foreground,
    required this.background,
    this.fontSize = 11,
  });

  final String label;
  final Color foreground;
  final Color background;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: fontSize,
            fontWeight: FontWeight.w600,
            color: foreground,
            fontFeatures: kTabularFigures,
          ),
        ),
      ),
    );
  }
}

String formatBytesCompact(int bytes) {
  if (bytes < 1024) {
    return '$bytes B';
  }
  final kb = bytes / 1024;
  if (kb < 1024) {
    return '${kb.toStringAsFixed(1)} KB';
  }
  return '${(kb / 1024).toStringAsFixed(2)} MB';
}
