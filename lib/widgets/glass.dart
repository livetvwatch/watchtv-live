import 'dart:ui' as ui;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';
import '../utils/app_helpers.dart';

/// Full-screen ambient "liquid" background with soft glowing colour orbs.
/// Placed behind the whole app (see `MaterialApp.builder`) so translucent
/// glass surfaces can refract it.
///
/// Deliberately static (no continuously running animation) and isolated in a
/// [RepaintBoundary] so it is rasterised once and never forces the rest of the
/// app to repaint every frame.
class AppBackground extends StatelessWidget {
  final Widget? child;

  const AppBackground({super.key, this.child});

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        RepaintBoundary(
          child: IgnorePointer(
            child: Stack(
              fit: StackFit.expand,
              children: const [
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        Color(0xFF070B15),
                        Color(0xFF0B1224),
                        Color(0xFF130B24),
                      ],
                    ),
                  ),
                ),
                Positioned(
                  top: -185,
                  left: -120,
                  child: _GlowOrb(
                    color: Color(0xFFF43F5E),
                    size: 560,
                    opacity: 0.50,
                  ),
                ),
                Positioned(
                  top: 150,
                  right: -175,
                  child: _GlowOrb(
                    color: Color(0xFF8B5CF6),
                    size: 620,
                    opacity: 0.46,
                  ),
                ),
                Positioned(
                  bottom: -190,
                  left: 45,
                  child: _GlowOrb(
                    color: Color(0xFF22D3EE),
                    size: 520,
                    opacity: 0.30,
                  ),
                ),
                Positioned(
                  bottom: 55,
                  right: 10,
                  child: _GlowOrb(
                    color: Color(0xFF6366F1),
                    size: 460,
                    opacity: 0.34,
                  ),
                ),
                Positioned(
                  top: -300,
                  left: 0,
                  right: 0,
                  child: Center(
                    child: _GlowOrb(
                      color: Color(0xFFBFDBFE),
                      size: 760,
                      opacity: 0.12,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (child != null) child!,
      ],
    );
  }
}

class _GlowOrb extends StatelessWidget {
  final Color color;
  final double size;
  final double opacity;

  const _GlowOrb({
    required this.color,
    required this.size,
    required this.opacity,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(
          colors: [
            color.withValues(alpha: opacity),
            color.withValues(alpha: opacity * 0.38),
            color.withValues(alpha: 0),
          ],
          stops: const [0.0, 0.45, 1.0],
        ),
      ),
    );
  }
}

/// A frosted, translucent glass panel with backdrop blur, soft gradient fill
/// and a thin specular rim. Use sparingly (a handful of large surfaces) since
/// backdrop blur is relatively expensive.
class GlassPanel extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final double borderRadius;
  final double blur;
  final Color? tint;
  final Gradient? gradient;
  final Border? border;
  final List<BoxShadow>? boxShadow;
  final double? width;
  final double? height;

  const GlassPanel({
    super.key,
    required this.child,
    this.padding,
    this.margin,
    this.borderRadius = 24,
    this.blur = 14,
    this.tint,
    this.gradient,
    this.border,
    this.boxShadow,
    this.width,
    this.height,
  });

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(borderRadius);
    final fill = gradient ??
        LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Colors.white.withValues(alpha: 0.16),
            Colors.white.withValues(alpha: 0.07),
            Colors.white.withValues(alpha: 0.035),
          ],
          stops: const [0.0, 0.45, 1.0],
        );

    final body = Container(
      padding: padding,
      decoration: BoxDecoration(
        color: tint,
        gradient: tint == null ? fill : null,
        borderRadius: radius,
        border: border ??
            Border.all(
              color: Colors.white.withValues(alpha: 0.18),
              width: 1,
            ),
      ),
      child: child,
    );

    return Container(
      width: width,
      height: height,
      margin: margin,
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: boxShadow ?? _glassShadow,
      ),
      child: ClipRRect(
        borderRadius: radius,
        // Backdrop blur is very expensive in Flutter web's CanvasKit
        // renderer while content scrolls underneath. Fall back to the
        // translucent glass fill on web; native builds keep the blur.
        child: kIsWeb
            ? body
            : BackdropFilter(
                filter: ui.ImageFilter.blur(sigmaX: blur, sigmaY: blur),
                child: body,
              ),
      ),
    );
  }
}

List<BoxShadow> get _glassShadow => [
      BoxShadow(
        color: Colors.black.withValues(alpha: 0.38),
        blurRadius: 24,
        offset: const Offset(0, 12),
      ),
    ];

/// Translucent glass chrome for bars (app bars, bottom navigation, nav rail)
/// and pinned headers. Wraps a blurred, tinted background behind [child].
class GlassBarBackground extends StatelessWidget {
  final double blur;
  final Color? tint;
  final Border? border;
  final Widget? child;

  const GlassBarBackground({
    super.key,
    this.blur = 12,
    this.tint,
    this.border,
    this.child,
  });

  @override
  Widget build(BuildContext context) {
    final decorated = DecoratedBox(
      decoration: BoxDecoration(
        color: tint ?? const Color(0x80070B14),
        gradient: tint == null
            ? LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Colors.white.withValues(alpha: 0.10),
                  Colors.white.withValues(alpha: 0.025),
                ],
              )
            : null,
        border: border ??
            Border(
              bottom: BorderSide(
                color: Colors.white.withValues(alpha: 0.10),
              ),
            ),
      ),
      child: child ?? const SizedBox.expand(),
    );
    // blur <= 0 skips the BackdropFilter layer entirely (cheap translucent bar
    // for large pinned headers that move over scrolling content). Web also
    // skips backdrop blur because it tanks scroll FPS in the browser.
    if (blur <= 0 || kIsWeb) {
      return ClipRect(child: decorated);
    }
    return ClipRect(
      child: BackdropFilter(
        filter: ui.ImageFilter.blur(sigmaX: blur, sigmaY: blur),
        child: decorated,
      ),
    );
  }
}

/// Frosted bottom-sheet surface: blur + rounded top corners + glass gradient.
class GlassSheet extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;
  final double blur;
  final double? height;
  final double? maxHeight;

  const GlassSheet({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.fromLTRB(20, 12, 20, 20),
    this.radius = 28,
    this.blur = 16,
    this.height,
    this.maxHeight,
  });

  @override
  Widget build(BuildContext context) {
    final borderRadius = BorderRadius.vertical(top: Radius.circular(radius));
    final sheetBody = Container(
      height: height,
      constraints:
          maxHeight != null ? BoxConstraints(maxHeight: maxHeight!) : null,
      padding: padding,
      decoration: BoxDecoration(
        borderRadius: borderRadius,
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.white.withValues(alpha: 0.16),
            const Color(0xCC0E1628),
            const Color(0xE60A1020),
          ],
          stops: const [0.0, 0.28, 1.0],
        ),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.18),
          width: 1,
        ),
      ),
      child: child,
    );
    return ClipRRect(
      borderRadius: borderRadius,
      child: kIsWeb
          ? sheetBody
          : BackdropFilter(
              filter: ui.ImageFilter.blur(sigmaX: blur, sigmaY: blur),
              child: sheetBody,
            ),
    );
  }
}

/// Non-blurred translucent glass container (gradient fill + specular rim +
/// soft shadow). Cheap enough for repeated cards and scrolling lists.
class GlassSurface extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry? padding;
  final double radius;
  final double fillAlpha;
  final Color? glowColor;
  final bool selected;
  final Color? accent;

  const GlassSurface({
    super.key,
    required this.child,
    this.padding,
    this.radius = 18,
    this.fillAlpha = 0.06,
    this.glowColor,
    this.selected = false,
    this.accent,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: GlassStyles.card(
        radius: radius,
        fillAlpha: fillAlpha,
        glowColor: glowColor,
        selected: selected,
        accent: accent,
      ),
      clipBehavior: Clip.antiAlias,
      child: child,
    );
  }
}

/// Translucent gradient glass card with tap support, used for repeated
/// list/grid items where a per-item backdrop blur would be too expensive.
class GlassCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry? padding;
  final double radius;
  final double fillAlpha;
  final Color? glowColor;
  final bool selected;
  final Color? accent;
  final VoidCallback? onTap;

  const GlassCard({
    super.key,
    required this.child,
    this.padding,
    this.radius = 18,
    this.fillAlpha = 0.06,
    this.glowColor,
    this.selected = false,
    this.accent,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final radiusValue = BorderRadius.circular(radius);
    final content = padding != null ? Padding(padding: padding!, child: child) : child;
    final surface = Container(
      decoration: GlassStyles.card(
        radius: radius,
        fillAlpha: fillAlpha,
        glowColor: glowColor,
        selected: selected,
        accent: accent,
      ),
      clipBehavior: Clip.antiAlias,
      child: kIsWeb
          // Material ink/hover effects repaint card layers on mouse movement
          // and are a known scroll-cost on web. Use a plain tap target there.
          ? (onTap == null
              ? content
              : MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: onTap,
                    child: content,
                  ),
                ))
          : Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: onTap,
                borderRadius: radiusValue,
                child: content,
              ),
            ),
    );
    return surface;
  }
}

/// Non-blurred glass surface decorations for repeated list/grid cards.
class GlassStyles {
  static BoxDecoration card({
    double radius = 18,
    double fillAlpha = 0.06,
    Color? glowColor,
    bool selected = false,
    Color? accent,
  }) {
    final glow = glowColor ?? accent;
    return BoxDecoration(
      borderRadius: BorderRadius.circular(radius),
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: selected && accent != null
            ? [
                accent.withValues(alpha: 0.46),
                accent.withValues(alpha: 0.20),
                Colors.white.withValues(alpha: 0.08),
              ]
            : [
                Colors.white.withValues(alpha: fillAlpha + 0.10),
                Colors.white.withValues(alpha: fillAlpha + 0.02),
                Colors.white.withValues(alpha: fillAlpha),
              ],
        stops: const [0.0, 0.5, 1.0],
      ),
      border: Border.all(
        color: selected && accent != null
            ? Colors.white.withValues(alpha: 0.42)
            : Colors.white.withValues(alpha: 0.16),
        width: 1,
      ),
      // A single, moderate shadow keeps scrolling lists smooth. On web the
      // blurred shadows are dropped entirely to avoid costly offscreen
      // rasterisation for every repeated card.
      boxShadow: kIsWeb
          ? const []
          : [
              BoxShadow(
                color: glow != null
                    ? glow.withValues(alpha: 0.14)
                    : Colors.black.withValues(alpha: 0.24),
                blurRadius: glow != null ? 12 : 8,
                offset: const Offset(0, 6),
              ),
            ],
    );
  }

  static BoxDecoration rim({double radius = 20, Color? tint}) {
    return BoxDecoration(
      borderRadius: BorderRadius.circular(radius),
      color: tint ?? AppColors.surface,
      border: Border.all(color: Colors.white.withValues(alpha: 0.16)),
    );
  }
}
