import 'package:cached_network_image/cached_network_image.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_svg/flutter_svg.dart';
import '../models/channel.dart';
import '../utils/app_helpers.dart';
import 'glass.dart';

class ChannelCard extends StatelessWidget {
  final Channel channel;
  final bool isBangla;
  final bool isFavorite;
  final VoidCallback onTap;
  final VoidCallback onToggleFavorite;
  final bool? compact;

  const ChannelCard({
    super.key,
    required this.channel,
    required this.isBangla,
    required this.isFavorite,
    required this.onTap,
    required this.onToggleFavorite,
    this.compact,
  });

  Widget _buildCard(bool isCompact) {
    final accent = channel.parsedColor;
    final radius = isCompact ? 16.0 : 20.0;
    final favSize = isCompact ? 26.0 : 32.0;
    return GlassCard(
      radius: radius,
      fillAlpha: 0.04,
      glowColor: accent,
      onTap: onTap,
      child: Stack(
        fit: StackFit.expand,
        children: [
          // Soft ambient accent glow and specular glass sheen.
          Positioned(
            right: -38,
            bottom: -42,
            child: DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    accent.withValues(alpha: 0.26),
                    accent.withValues(alpha: 0),
                  ],
                ),
              ),
              child: const SizedBox(width: 148, height: 148),
            ),
          ),
          const Positioned.fill(
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      Color(0x14FFFFFF),
                      Colors.transparent,
                      Color(0x1A000000),
                    ],
                    stops: [0.0, 0.38, 1.0],
                  ),
                ),
              ),
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    _ChannelTileLogo(
                      channel: channel,
                      padding: isCompact ? 8 : 14,
                      fallbackFontSize: isCompact ? 24 : 32,
                      decodeSize: isCompact ? 88 : 120,
                    ),
                    Positioned(
                      top: isCompact ? 4 : 8,
                      right: isCompact ? 4 : 8,
                      child: Container(
                        decoration: BoxDecoration(
                          color: const Color(0x800B1020),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.16),
                          ),
                        ),
                        child: IconButton(
                          visualDensity: VisualDensity.compact,
                          padding: EdgeInsets.zero,
                          constraints: BoxConstraints(
                            minWidth: favSize,
                            minHeight: favSize,
                          ),
                          onPressed: onToggleFavorite,
                          icon: Icon(
                            isFavorite
                                ? Icons.favorite_rounded
                                : Icons.favorite_border_rounded,
                            size: isCompact ? 15 : 18,
                            color: isFavorite ? AppColors.accent : Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: EdgeInsets.fromLTRB(
                  isCompact ? 6 : 11,
                  isCompact ? 5 : 7,
                  isCompact ? 6 : 11,
                  isCompact ? 6 : 9,
                ),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Color(0xD1070B14),
                      Color(0xF2070B14),
                    ],
                  ),
                  border: Border(
                    top: BorderSide(
                      color: Colors.white.withValues(alpha: 0.08),
                    ),
                  ),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      channel.displayName(isBangla),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: isCompact ? 10.5 : 13.5,
                        fontWeight: FontWeight.w700,
                        height: 1.2,
                        letterSpacing: -0.15,
                      ),
                    ),
                    if (!isCompact) ...[
                      const SizedBox(height: 2),
                      Text(
                        '${channel.country} · ${channel.category.label(isBangla)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.55),
                          fontSize: 10.5,
                          fontWeight: FontWeight.w500,
                          height: 1.2,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (compact != null) return _buildCard(compact!);
    return LayoutBuilder(
      builder: (context, constraints) =>
          _buildCard(constraints.maxWidth < 118),
    );
  }
}

/// Compact horizontal-rail tile: smaller logo plate with a channel name
/// caption and a low-profile favorite button.
class ChannelRailCard extends StatelessWidget {
  final Channel channel;
  final bool isBangla;
  final bool isFavorite;
  final VoidCallback onTap;
  final VoidCallback onToggleFavorite;

  const ChannelRailCard({
    super.key,
    required this.channel,
    required this.isBangla,
    required this.isFavorite,
    required this.onTap,
    required this.onToggleFavorite,
  });

  @override
  Widget build(BuildContext context) {
    final accent = channel.parsedColor;
    return GlassCard(
      radius: 16,
      fillAlpha: 0.04,
      glowColor: accent,
      onTap: onTap,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Positioned(
            right: -28,
            bottom: -30,
            child: Container(
              width: 104,
              height: 104,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    accent.withValues(alpha: 0.22),
                    accent.withValues(alpha: 0),
                  ],
                ),
              ),
            ),
          ),
          Column(
            children: [
              Expanded(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    _ChannelTileLogo(
                      channel: channel,
                      padding: 10,
                      fallbackFontSize: 25,
                      decodeSize: 92,
                    ),
                    Positioned(
                      top: 4,
                      right: 4,
                      child: Container(
                        decoration: BoxDecoration(
                          color: const Color(0x730B1020),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.14),
                          ),
                        ),
                        child: IconButton(
                          visualDensity: VisualDensity.compact,
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(
                            minWidth: 28,
                            minHeight: 28,
                          ),
                          onPressed: onToggleFavorite,
                          icon: Icon(
                            isFavorite
                                ? Icons.favorite_rounded
                                : Icons.favorite_border_rounded,
                            size: 16,
                            color: isFavorite
                                ? AppColors.accent
                                : Colors.white70,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.fromLTRB(8, 4, 8, 7),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.transparent,
                      Colors.black.withValues(alpha: 0.28),
                    ],
                  ),
                  border: Border(
                    top: BorderSide(
                      color: Colors.white.withValues(alpha: 0.07),
                    ),
                  ),
                ),
                child: Text(
                  channel.displayName(isBangla),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.92),
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    height: 1.2,
                    letterSpacing: -0.1,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ChannelTileLogo extends StatelessWidget {
  final Channel channel;
  final double padding;
  final double fallbackFontSize;
  final double decodeSize;

  const _ChannelTileLogo({
    required this.channel,
    this.padding = 12,
    this.fallbackFontSize = 34,
    this.decodeSize = 112,
  });

  @override
  Widget build(BuildContext context) {
    final cachePx = (decodeSize * MediaQuery.devicePixelRatioOf(context))
        .round()
        .clamp(64, 384);
    final accent = channel.parsedColor;
    final fallback = Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            accent.withValues(alpha: 0.40),
            accent.withValues(alpha: 0.12),
          ],
        ),
      ),
      alignment: Alignment.center,
      child: Text(
        channel.name
            .trim()
            .split(RegExp(r'\s+'))
            .take(2)
            .map((word) => word.isNotEmpty ? word[0] : '')
            .join()
            .toUpperCase(),
        style: TextStyle(
          color: Colors.white,
          fontSize: fallbackFontSize,
          fontWeight: FontWeight.w800,
          shadows: [
            Shadow(
              color: accent.withValues(alpha: 0.6),
              blurRadius: 14,
            ),
          ],
        ),
      ),
    );

    final logo = channel.logo.trim();
    final isAsset = logo.startsWith('assets/');
    if (logo.isEmpty || (!isAsset && !logo.startsWith('http'))) {
      return fallback;
    }

    final isSvg = logo.toLowerCase().contains('.svg');
    final Widget image;
    if (isSvg) {
      image = isAsset
          ? SvgPicture.asset(
              logo,
              fit: BoxFit.contain,
              placeholderBuilder: (_) => fallback,
              errorBuilder: (_, __, ___) => fallback,
            )
          : SvgPicture.network(
              logo,
              fit: BoxFit.contain,
              placeholderBuilder: (_) => fallback,
              errorBuilder: (_, __, ___) => fallback,
            );
    } else if (isAsset) {
      image = Image.asset(
        logo,
        fit: BoxFit.contain,
        cacheWidth: cachePx,
        gaplessPlayback: true,
        filterQuality: FilterQuality.low,
        errorBuilder: (_, __, ___) => fallback,
      );
    } else {
      image = CachedNetworkImage(
        imageUrl: logo,
        fit: BoxFit.contain,
        memCacheWidth: cachePx,
        fadeInDuration: Duration.zero,
        fadeOutDuration: Duration.zero,
        placeholder: (_, __) => fallback,
        errorWidget: (_, __, ___) => fallback,
      );
    }
    return Padding(
      padding: EdgeInsets.all(padding),
      child: image,
    );
  }
}

class ChannelListTile extends StatelessWidget {
  final Channel channel;
  final bool isBangla;
  final bool isFavorite;
  final VoidCallback onTap;
  final VoidCallback onToggleFavorite;

  const ChannelListTile({
    super.key,
    required this.channel,
    required this.isBangla,
    required this.isFavorite,
    required this.onTap,
    required this.onToggleFavorite,
  });

  @override
  Widget build(BuildContext context) {
    final show = channel.currentProgram;
    return GlassCard(
      radius: 16,
      fillAlpha: 0.05,
      glowColor: channel.parsedColor,
      onTap: onTap,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Row(
        children: [
          ChannelLogo(
            logoUrl: channel.logo,
            name: channel.name,
            accentColor: channel.parsedColor,
            size: 46,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  channel.displayName(isBangla),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 14.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  show != null
                      ? '${show.startTime} · ${show.displayTitle(isBangla)}'
                      : '${channel.country} · ${channel.category.label(isBangla)} · ${channel.sources.length} streams',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.56),
                    fontSize: 12,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            onPressed: onToggleFavorite,
            icon: Icon(
              isFavorite
                  ? Icons.favorite_rounded
                  : Icons.favorite_border_rounded,
              size: 20,
              color: isFavorite ? AppColors.accent : Colors.white54,
            ),
          ),
          const Icon(Icons.chevron_right_rounded, color: Colors.white38),
        ],
      ),
    );
  }
}

class ChannelLogo extends StatelessWidget {
  final String logoUrl;
  final String name;
  final Color accentColor;
  final double size;

  const ChannelLogo({
    super.key,
    required this.logoUrl,
    required this.name,
    required this.accentColor,
    this.size = 44,
  });

  @override
  Widget build(BuildContext context) {
    final fallback =
        BrandLogoFallback(name: name, accent: accentColor, size: size);
    final logo = logoUrl.trim();
    final isAsset = logo.startsWith('assets/');
    if (logo.isEmpty || (!isAsset && !logo.startsWith('http'))) {
      return fallback;
    }

    final cachePx =
        (size * MediaQuery.devicePixelRatioOf(context)).round().clamp(48, 256);
    final isSvg = logo.toLowerCase().contains('.svg');
    final Widget image;
    if (isSvg) {
      image = isAsset
          ? SvgPicture.asset(
              logo,
              fit: BoxFit.contain,
              placeholderBuilder: (_) => fallback,
              errorBuilder: (_, __, ___) => fallback,
            )
          : SvgPicture.network(
              logo,
              fit: BoxFit.contain,
              placeholderBuilder: (_) => fallback,
              errorBuilder: (_, __, ___) => fallback,
            );
    } else if (isAsset) {
      image = Image.asset(
        logo,
        fit: BoxFit.contain,
        cacheWidth: cachePx,
        gaplessPlayback: true,
        filterQuality: FilterQuality.low,
        errorBuilder: (_, __, ___) => fallback,
      );
    } else {
      image = CachedNetworkImage(
        imageUrl: logo,
        fit: BoxFit.contain,
        memCacheWidth: cachePx,
        fadeInDuration: Duration.zero,
        fadeOutDuration: Duration.zero,
        placeholder: (_, __) => fallback,
        errorWidget: (_, __, ___) => fallback,
      );
    }
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(size * 0.28),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Colors.white.withValues(alpha: 0.16),
            Colors.white.withValues(alpha: 0.05),
          ],
        ),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.16),
        ),
      ),
      clipBehavior: Clip.hardEdge,
      padding: EdgeInsets.all(size * 0.14),
      child: image,
    );
  }
}
