import 'package:material_ui/material_ui.dart';

import '../localization/app_strings.dart';
import '../theme/app_theme.dart';

/// Building blocks of the HiSHAB AI Figma screens (390-wide phone frames):
/// white r16 cards, r14 tinted actions, gradient hero card, r12 avatars,
/// rows with 15/500 title, 12 muted subtitle and 15/700 coloured amount.
abstract final class Hx {
  static const page = EdgeInsets.fromLTRB(16, 8, 16, 24);
  static const gap = SizedBox(height: 12);

  static const title = TextStyle(
    fontSize: 15,
    fontWeight: FontWeight.w500,
    color: AppColors.text,
  );
  static const subtitle = TextStyle(fontSize: 12, color: AppColors.textMuted);
  static const body = TextStyle(fontSize: 13, color: AppColors.textMuted);
  static const section = TextStyle(
    fontSize: 15,
    fontWeight: FontWeight.w600,
    color: AppColors.text,
  );
  static const amount = TextStyle(
    fontSize: 15,
    fontWeight: FontWeight.w700,
    fontFeatures: AppTypography.tabular,
  );

  /// Soft tints behind alert boxes and chips.
  static const dueTint = Color(0xFFFDECEF);
  static const warnTint = Color(0xFFFFF4E0);
  static const warnText = Color(0xFF8A5A0B);
  static const successTint = Color(0xFFE3F6EE);
}

/// Scrollable phone-width page body with the design's 16 px gutters.
class HxPage extends StatelessWidget {
  const HxPage({
    super.key,
    required this.children,
    this.padding = Hx.page,
    this.spacing = 0,
  });

  final List<Widget> children;
  final EdgeInsets padding;

  /// Gap between children (forms use 14, like the design's field rhythm).
  final double spacing;

  @override
  Widget build(BuildContext context) => ListView(
    padding: padding,
    children: [
      Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: spacing,
            children: children,
          ),
        ),
      ),
    ],
  );
}

/// Section label (15/600) above a group.
class HxSection extends StatelessWidget {
  const HxSection(this.text, {super.key, this.trailing});

  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 12, bottom: 10),
    child: Row(
      children: [
        Expanded(child: Text(text, style: Hx.section)),
        ?trailing,
      ],
    ),
  );
}

/// White rounded card; [children] are separated by hairline dividers.
class HxCard extends StatelessWidget {
  const HxCard({
    super.key,
    required this.children,
    this.padding = const EdgeInsets.symmetric(horizontal: 15, vertical: 5),
    this.color = AppColors.surface,
    this.divided = true,
  });

  final List<Widget> children;
  final EdgeInsets padding;
  final Color color;
  final bool divided;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(18),
      boxShadow: AppShadows.card,
    ),
    child: Material(
      color: color,
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: padding,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (i, child) in children.indexed) ...[
              if (divided && i > 0) const Divider(height: 1),
              child,
            ],
          ],
        ),
      ),
    ),
  );
}

/// Bold-text card: title (15/600) and muted body (13), e.g. the AI tip and "উদাহরণ" cards.
class HxInfoCard extends StatelessWidget {
  const HxInfoCard({
    super.key,
    required this.title,
    this.titleStyle,
    this.body,
    this.color = AppColors.surface,
    this.onTap,
    this.leading,
    this.trailing,
  });

  final String title;
  final TextStyle? titleStyle;
  final String? body;
  final Color color;
  final VoidCallback? onTap;
  final Widget? leading;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Material(
    color: color,
    borderRadius: BorderRadius.circular(16),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(15),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (leading != null) ...[leading!, const SizedBox(width: 10)],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: titleStyle ?? Hx.section),
                  if (body != null) ...[
                    const SizedBox(height: 4),
                    Text(body!, style: Hx.body),
                  ],
                ],
              ),
            ),
            ?trailing,
          ],
        ),
      ),
    ),
  );
}

/// Gradient panel with the design's fine waves; [art] is an illustration on the right.
class HxHero extends StatelessWidget {
  const HxHero({super.key, required this.child, this.art, this.onTap});

  final Widget child;

  /// File name in assets/images without extension.
  final String? art;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Material(
    borderRadius: BorderRadius.circular(20),
    clipBehavior: Clip.antiAlias,
    child: Ink(
      decoration: const BoxDecoration(gradient: AppColors.heroGradient),
      child: InkWell(
        onTap: onTap,
        child: CustomPaint(
          painter: const _Waves(),
          child: Stack(
            children: [
              if (art != null)
                Positioned(
                  right: 14,
                  top: 12,
                  bottom: 12,
                  width: 130,
                  child: ExcludeSemantics(
                    child: Image.asset(
                      'assets/images/$art.webp',
                      alignment: Alignment.centerRight,
                    ),
                  ),
                ),
              Padding(padding: const EdgeInsets.all(18), child: child),
            ],
          ),
        ),
      ),
    ),
  );
}

class _Waves extends CustomPainter {
  const _Waves();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.6
      ..color = const Color(0x2EFFFFFF);
    final Size(width: w, height: h) = size;
    for (var i = 0; i < 14; i++) {
      final d = i * 7.0;
      canvas.drawPath(
        Path()
          ..moveTo(w * 0.62 + d, h)
          ..cubicTo(
            w * 0.72 + d,
            h * 0.45,
            w * 0.86,
            h * 0.95 - d,
            w,
            h * 0.35 - d,
          ),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_Waves oldDelegate) => false;
}

/// Text styles on a [HxHero].
const hxHeroLabel = TextStyle(fontSize: 15, color: Color(0xFFF1EAFF));
const hxHeroValue = TextStyle(
  fontSize: 34,
  height: 1.25,
  fontWeight: FontWeight.w700,
  color: Colors.white,
  fontFeatures: AppTypography.tabular,
);

/// [HxHero] with a small label, a large figure and two footer facts.
class HxHeroCard extends StatelessWidget {
  const HxHeroCard({
    super.key,
    required this.label,
    required this.value,
    this.left,
    this.right,
    this.onTap,
    this.art,
  });

  final String label;
  final String value;
  final String? left;
  final String? right;
  final VoidCallback? onTap;
  final String? art;

  @override
  Widget build(BuildContext context) => HxHero(
    onTap: onTap,
    art: art,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(label, style: hxHeroLabel),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(value, style: hxHeroValue),
        ),
        if (left != null || right != null)
          Row(
            children: [
              Expanded(child: Text(left ?? '', style: hxHeroLabel)),
              if (right != null) Text(right!, style: hxHeroLabel),
            ],
          ),
      ],
    ),
  );
}

/// White figure tile: 12 muted label over a 19/700 coloured amount.
class HxStatTile extends StatelessWidget {
  const HxStatTile({
    super.key,
    required this.label,
    required this.value,
    this.color = AppColors.text,
    this.onTap,
  });

  final String label;
  final String value;
  final Color color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: AppColors.surface,
    borderRadius: BorderRadius.circular(16),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(15, 13, 15, 13),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: Hx.subtitle, maxLines: 1),
            const SizedBox(height: 2),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                value,
                style: Hx.amount.copyWith(fontSize: 19, color: color),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Two widgets side by side with the design's 10 px gap.
class HxPair extends StatelessWidget {
  const HxPair(this.left, this.right, {super.key});

  final Widget left;
  final Widget? right;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(child: left),
      const SizedBox(width: 10),
      Expanded(child: right ?? const SizedBox()),
    ],
  );
}

enum HxButtonKind { filled, tinted, white, danger, accent, plain }

/// 48 px r14 action: filled brand, tinted brand, white, danger or accent.
class HxButton extends StatelessWidget {
  const HxButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.kind = HxButtonKind.tinted,
    this.icon,
    this.height = 48,
    this.busy = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final HxButtonKind kind;
  final IconData? icon;
  final double height;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = switch (kind) {
      HxButtonKind.filled => (Colors.transparent, Colors.white),
      HxButtonKind.tinted => (AppColors.primaryLight, AppColors.primary),
      HxButtonKind.white => (AppColors.surface, AppColors.text),
      HxButtonKind.danger => (AppColors.due, Colors.white),
      HxButtonKind.accent => (AppColors.accent, Colors.white),
      HxButtonKind.plain => (Colors.transparent, AppColors.primary),
    };
    final enabled = onPressed != null && !busy;
    return Semantics(
      button: true,
      enabled: enabled,
      child: HxSurface(
        gradient: kind == HxButtonKind.filled,
        radius: 14,
        opacity: enabled ? 1 : 0.5,
        color: bg,
        child: InkWell(
          onTap: enabled ? onPressed : null,
          child: SizedBox(
            height: height,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (busy)
                    SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: fg,
                      ),
                    )
                  else if (icon != null)
                    Icon(icon, size: 20, color: fg),
                  if (busy || icon != null) const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: height >= 52 ? 16 : 15,
                        fontWeight: FontWeight.w600,
                        color: fg,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Initial letter in a tinted circle (customer, supplier, shop avatar).
class HxAvatar extends StatelessWidget {
  const HxAvatar(this.name, {super.key, this.size = 40, this.emoji});

  final String name;
  final double size;

  /// Shown instead of the initial (product thumbnails).
  final String? emoji;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: AppColors.primaryLight,
      borderRadius: BorderRadius.circular(size * (emoji == null ? 0.5 : 0.22)),
    ),
    child: Text(
      emoji ?? (name.trim().isEmpty ? '?' : name.trim().characters.first),
      style: TextStyle(
        fontSize: size * (emoji == null ? 0.4 : 0.5),
        fontWeight: FontWeight.w700,
        color: AppColors.primary,
      ),
    ),
  );
}

/// List row: optional avatar, 15/500 title, 12 muted subtitle, coloured trailing amount.
class HxRow extends StatelessWidget {
  const HxRow({
    super.key,
    required this.title,
    this.subtitle,
    this.leading,
    this.trailing,
    this.trailingText,
    this.trailingColor = AppColors.text,
    this.onTap,
  });

  final String title;
  final String? subtitle;
  final Widget? leading;
  final Widget? trailing;
  final String? trailingText;
  final Color trailingColor;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 11),
        child: Row(
          children: [
            if (leading != null) ...[leading!, const SizedBox(width: 12)],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    style: Hx.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (subtitle != null && subtitle!.isNotEmpty)
                    Text(
                      subtitle!,
                      style: Hx.subtitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                ],
              ),
            ),
            if (trailingText != null) ...[
              const SizedBox(width: 12),
              Text(
                trailingText!,
                style: Hx.amount.copyWith(color: trailingColor),
              ),
            ],
            if (trailing != null) ...[const SizedBox(width: 8), trailing!],
          ],
        ),
      ),
    ),
  );
}

enum HxTone { danger, warning, success, info }

/// Tinted alert box: emoji/icon, bold title, muted body.
class HxNotice extends StatelessWidget {
  const HxNotice({
    super.key,
    required this.title,
    this.body,
    this.tone = HxTone.warning,
    this.icon,
    this.onTap,
  });

  final String title;
  final String? body;
  final HxTone tone;
  final IconData? icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final (bg, fg, fallback) = switch (tone) {
      HxTone.danger => (Hx.dueTint, AppColors.due, Icons.error_outline),
      HxTone.warning => (Hx.warnTint, AppColors.warning, Icons.schedule),
      HxTone.success => (
        Hx.successTint,
        AppColors.success,
        Icons.check_circle_outline,
      ),
      HxTone.info => (
        AppColors.primaryLight,
        AppColors.primary,
        Icons.info_outline,
      ),
    };
    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(13),
          child: Row(
            children: [
              Icon(icon ?? fallback, size: 26, color: fg),
              HxRule(color: fg.withValues(alpha: 0.35)),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: AppColors.text,
                      ),
                    ),
                    if (body != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        body!,
                        style: const TextStyle(
                          fontSize: 14,
                          color: AppColors.textMuted,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Rounded filter chip (r20): brand-filled when selected, else white or toned.
class HxChip extends StatelessWidget {
  const HxChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.tone,
    this.color = AppColors.surface,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final HxTone? tone;

  /// Background of an unselected chip without a [tone].
  final Color color;

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = selected
        ? (AppColors.primary, Colors.white)
        : switch (tone) {
            HxTone.danger => (Hx.dueTint, AppColors.due),
            HxTone.warning => (Hx.warnTint, Hx.warnText),
            _ => (color, AppColors.text),
          };
    return Semantics(
      selected: selected,
      button: true,
      child: HxSurface(
        gradient: selected,
        radius: 20,
        color: bg,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 9),
            child: Text(
              label,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: fg,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Horizontal chip strip.
class HxChipBar extends StatelessWidget {
  const HxChipBar({super.key, required this.chips});

  final List<Widget> chips;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    child: Row(
      children: [
        for (final (i, chip) in chips.indexed) ...[
          if (i > 0) const SizedBox(width: 8),
          chip,
        ],
      ],
    ),
  );
}

/// Numbered rule row (voice entry rules).
class HxNumbered extends StatelessWidget {
  const HxNumbered(this.number, this.text, {super.key});

  final int number;
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: Row(
      children: [
        Container(
          width: 34,
          height: 26,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: AppColors.primaryLight,
            borderRadius: BorderRadius.circular(13),
          ),
          child: Text(
            '$number',
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: AppColors.primary,
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            text,
            style: Hx.body.copyWith(fontSize: 14, color: AppColors.text),
          ),
        ),
      ],
    ),
  );
}

/// Label: value line inside detail cards.
class HxKeyValue extends StatelessWidget {
  const HxKeyValue(this.label, this.value, {super.key, this.valueColor});

  final String label;
  final String value;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 10),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: Text(label, style: Hx.body.copyWith(fontSize: 14))),
        const SizedBox(width: 12),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: valueColor ?? AppColors.text,
            ),
          ),
        ),
      ],
    ),
  );
}

/// Form header: 84 px tinted circle with an icon and a short caption under it.
class HxFormHeader extends StatelessWidget {
  const HxFormHeader({super.key, required this.icon, this.caption});

  final IconData icon;
  final String? caption;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: Column(
      children: [
        Container(
          width: 84,
          height: 84,
          decoration: const BoxDecoration(
            color: AppColors.primaryLight,
            shape: BoxShape.circle,
          ),
          child: Icon(icon, size: 36, color: AppColors.primary),
        ),
        if (caption != null) ...[
          const SizedBox(height: 8),
          Text(
            caption!,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: AppColors.primary,
            ),
          ),
        ],
      ],
    ),
  );
}

/// Gap below each form field (design: 14 px between 59 px boxes).
class HxField extends StatelessWidget {
  const HxField({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) =>
      Padding(padding: const EdgeInsets.only(bottom: 14), child: child);
}

/// Primary save button over a cancel button, as at the foot of every Figma form.
class HxFormActions extends StatelessWidget {
  const HxFormActions({
    super.key,
    required this.saveLabel,
    required this.onSave,
    this.busy = false,
    this.cancelLabel,
  });

  final String saveLabel;
  final VoidCallback? onSave;
  final bool busy;
  final String? cancelLabel;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        HxButton(
          kind: HxButtonKind.filled,
          label: saveLabel,
          busy: busy,
          onPressed: onSave,
        ),
        if (cancelLabel != null) ...[
          const SizedBox(height: 12),
          HxButton(
            label: cancelLabel!,
            onPressed: busy ? null : () => Navigator.maybePop(context),
          ),
        ],
      ],
    ),
  );
}

/// HiSHAB AI mark from the Figma auth screens: gradient tile, ledger page with voice bars, ৳.
class HxLogo extends StatelessWidget {
  const HxLogo({super.key, this.size = 96});

  final double size;

  @override
  Widget build(BuildContext context) {
    final k = size / 96;
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(28 * k),
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [AppColors.primary, AppColors.primaryDeep],
          ),
          boxShadow: [
            BoxShadow(
              color: AppColors.primary.withValues(alpha: 0.35),
              blurRadius: 22,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: Stack(
          children: [
            Positioned(
              left: 24 * k,
              top: 20 * k,
              child: Container(
                width: 48 * k,
                height: 60 * k,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(10 * k),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (final h in [14.0, 26.0, 38.0, 22.0, 12.0])
                      Container(
                        width: 5 * k,
                        height: h * k,
                        margin: EdgeInsets.symmetric(horizontal: 2 * k),
                        decoration: BoxDecoration(
                          color: AppColors.accent,
                          borderRadius: BorderRadius.circular(3 * k),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            Positioned(
              right: 12 * k,
              top: 4 * k,
              child: Text(
                '৳',
                style: TextStyle(
                  fontSize: 19 * k,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Logo, 26/700 title and muted tagline stacked at the top of auth screens.
class HxBrandHeader extends StatelessWidget {
  const HxBrandHeader({super.key, required this.title, required this.subtitle});

  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 28, bottom: 12),
    child: Column(
      children: [
        const HxLogo(),
        const SizedBox(height: 12),
        Text(
          title,
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 26,
            fontWeight: FontWeight.w700,
            color: AppColors.text,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          subtitle,
          textAlign: TextAlign.center,
          style: Hx.body.copyWith(fontSize: 14),
        ),
      ],
    ),
  );
}

/// Rounded tappable surface: the brand gradient when [gradient], else [color].
class HxSurface extends StatelessWidget {
  const HxSurface({
    super.key,
    required this.child,
    this.gradient = false,
    this.color = AppColors.surface,
    this.radius = 14,
    this.opacity = 1,
  });

  final Widget child;
  final bool gradient;
  final Color color;
  final double radius;
  final double opacity;

  @override
  Widget build(BuildContext context) => Opacity(
    opacity: opacity,
    child: DecoratedBox(
      decoration: BoxDecoration(
        gradient: gradient ? AppColors.brandGradient : null,
        color: gradient ? null : color,
        borderRadius: BorderRadius.circular(radius),
      ),
      child: Material(
        type: MaterialType.transparency,
        borderRadius: BorderRadius.circular(radius),
        clipBehavior: Clip.antiAlias,
        child: child,
      ),
    ),
  );
}

/// Thin vertical line between an icon and its text.
class HxRule extends StatelessWidget {
  const HxRule({super.key, this.height = 34, this.color = AppColors.outline});

  final double height;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    width: 1,
    height: height,
    margin: const EdgeInsets.symmetric(horizontal: 12),
    color: color,
  );
}

/// Segmented tabs (white track, gradient pill); [icons] puts an icon above each label.
class HxSegments<T> extends StatelessWidget {
  const HxSegments({
    super.key,
    required this.options,
    required this.selected,
    required this.onSelected,
    this.icons,
  });

  final List<(T, String)> options;
  final T selected;
  final ValueChanged<T> onSelected;
  final Map<T, IconData>? icons;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(4),
    decoration: BoxDecoration(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(16),
      boxShadow: AppShadows.card,
    ),
    child: Row(
      spacing: 4,
      children: [
        for (final (value, label) in options)
          Expanded(
            child: Semantics(
              selected: value == selected,
              button: true,
              child: HxSurface(
                gradient: value == selected,
                radius: 13,
                color: icons == null
                    ? Colors.transparent
                    : AppColors.primaryLight,
                child: InkWell(
                  onTap: () => onSelected(value),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Column(
                      children: [
                        if (icons?[value] case final icon?)
                          Icon(
                            icon,
                            size: 28,
                            color: value == selected
                                ? Colors.white
                                : AppColors.text,
                          ),
                        Text(
                          label,
                          textAlign: TextAlign.center,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: value == selected
                                ? Colors.white
                                : AppColors.text,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  );
}

/// Floating confirmation: green (rose for errors) with a close button.
void showHxToast(BuildContext context, String message, {bool error = false}) {
  if (error) message = AppStrings.of(context).localMessage(message);
  final color = error ? AppColors.due : const Color(0xFF05603A);
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        backgroundColor: error ? Hx.dueTint : const Color(0xFFDDF8E8),
        showCloseIcon: true,
        closeIconColor: color,
        content: Row(
          children: [
            Icon(
              error ? Icons.error : Icons.check_circle,
              color: color,
              size: 22,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                message,
                style: TextStyle(
                  color: color,
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
}

/// Field decoration of the design: icon, thin rule, then the text.
InputDecoration hxInput({
  IconData? icon,
  Color iconColor = AppColors.textMuted,
  String? hint,
  String? label,
  String? error,
  bool money = false,
  Widget? suffix,
}) => InputDecoration(
  hintText: money && hint != null ? '৳ $hint' : hint,
  labelText: label,
  errorText: error,
  errorMaxLines: 2,
  // Inside the box while empty, above the text once filled.
  floatingLabelBehavior: FloatingLabelBehavior.auto,
  prefixIcon: icon == null
      ? null
      : Padding(
          padding: const EdgeInsets.only(left: 14),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 24, color: iconColor),
              const HxRule(height: 24, color: Color(0xFFC9BDEB)),
            ],
          ),
        ),
  prefixIconConstraints: const BoxConstraints(minHeight: 48),
  prefixText: money ? '৳ ' : null,
  prefixStyle: const TextStyle(
    fontSize: 16,
    fontWeight: FontWeight.w700,
    color: AppColors.text,
  ),
  suffixIcon: suffix,
);

/// Bold label above a field. The label is read out together with the field.
class HxLabeled extends StatelessWidget {
  const HxLabeled(
    this.label, {
    super.key,
    required this.child,
    this.required = false,
    this.merge = true,
  });

  final String label;
  final Widget child;
  final bool required;

  /// Off when [child] has buttons of its own (e.g. a stepper).
  final bool merge;

  @override
  Widget build(BuildContext context) {
    final column = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text.rich(
          TextSpan(
            text: label,
            children: [
              if (required)
                const TextSpan(
                  text: ' *',
                  style: TextStyle(color: AppColors.due),
                ),
            ],
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Hx.section,
        ),
        const SizedBox(height: 6),
        child,
      ],
    );
    return merge ? MergeSemantics(child: column) : column;
  }
}

/// Card heading: icon in a tinted circle beside a bold title.
class HxCardTitle extends StatelessWidget {
  const HxCardTitle(this.icon, this.title, {super.key});

  final IconData icon;
  final String title;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: Row(
      children: [
        Container(
          width: 42,
          height: 42,
          decoration: const BoxDecoration(
            color: AppColors.primaryLight,
            shape: BoxShape.circle,
          ),
          child: Icon(icon, size: 24, color: AppColors.primary),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            title,
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: AppColors.text,
            ),
          ),
        ),
      ],
    ),
  );
}

/// Two figures side by side on a tinted panel (মোট | বাকি).
class HxTotals extends StatelessWidget {
  const HxTotals(this.left, this.right, {super.key});

  final (String, String) left;
  final (String, String) right;

  @override
  Widget build(BuildContext context) {
    Widget figure((String, String) item, Color color) => Expanded(
      child: Column(
        children: [
          Text(item.$1, style: Hx.section),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              item.$2,
              style: Hx.amount.copyWith(fontSize: 26, color: color),
            ),
          ),
        ],
      ),
    );
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.primaryLight,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          figure(left, AppColors.primary),
          const HxRule(height: 40, color: Color(0xFFC9BDEB)),
          figure(right, AppColors.due),
        ],
      ),
    );
  }
}

/// Illustration, title, line and one action for a page with nothing on it yet.
class HxEmpty extends StatelessWidget {
  const HxEmpty({
    super.key,
    required this.art,
    required this.title,
    this.body,
    this.actionLabel,
    this.onAction,
  });

  /// File name in assets/images without extension.
  final String art;
  final String title;
  final String? body;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 24),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ExcludeSemantics(
          child: Image.asset('assets/images/$art.webp', height: 220),
        ),
        const SizedBox(height: 20),
        Text(
          title,
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.w700,
            color: AppColors.text,
          ),
        ),
        if (body != null) ...[
          const SizedBox(height: 6),
          Text(
            body!,
            textAlign: TextAlign.center,
            style: Hx.body.copyWith(fontSize: 15),
          ),
        ],
        if (onAction != null) ...[
          const SizedBox(height: 22),
          HxButton(
            kind: HxButtonKind.filled,
            height: 54,
            icon: Icons.person_add_alt,
            label: actionLabel!,
            onPressed: onAction,
          ),
        ],
      ],
    ),
  );
}

/// Icon on a soft square of its own colour (figures, list rows, quick actions).
class HxTile extends StatelessWidget {
  const HxTile(this.icon, {super.key, required this.color, this.size = 48});

  final IconData icon;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.11),
      borderRadius: BorderRadius.circular(size * 0.27),
    ),
    child: Icon(icon, size: size * 0.55, color: color),
  );
}
