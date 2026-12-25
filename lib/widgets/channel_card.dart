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

  const ChannelCard({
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
      radius: 18,
      fillAlpha: 0.05,
      glowColor: accent,
      onTap: onTap,
      child: Stack(
        fit: StackFit.expand,
        children: [
          // Soft liquid accent bloom in the lower corner.
          Positioned(
            right: -36,
            bottom: -40,
            child: Container(
              width: 140,
              height: 140,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    accent.withValues(alpha: 0.28),
                    accent.withValues(alpha: 0),
                  ],
                ),
              ),
            ),
          ),
          _ChannelTileLogo(channel: channel),
          Positioned(
            top: 6,
            right: 6,
            child: Container(
              decoration: BoxDecoration(
                color: const Color(0x8C0B1020),
                shape: BoxShape.circle,
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.16),
                ),
              ),
              child: IconButton(
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
                onPressed: onToggleFavorite,
                icon: Icon(
                  isFavorite
                      ? Icons.favorite_rounded
                      : Icons.favorite_border_rounded,
                  size: 20,
                  color: isFavorite ? AppColors.accent : Colors.white,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ChannelTileLogo extends StatelessWidget {
  final Channel channel;

  const _ChannelTileLogo({required this.channel});

  @override
  Widget build(BuildContext context) {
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
          fontSize: 34,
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

    if (channel.logo.isEmpty || !channel.logo.startsWith('http')) {
      return fallback;
    }

    final isSvg = channel.logo.toLowerCase().contains('.svg');
    return Padding(
      padding: const EdgeInsets.all(12),
      child: isSvg
          ? SvgPicture.network(
              channel.logo,
              fit: BoxFit.contain,
              placeholderBuilder: (_) => fallback,
            )
          : CachedNetworkImage(
              imageUrl: channel.logo,
              fit: BoxFit.contain,
              placeholder: (_, __) => fallback,
              errorWidget: (_, __, ___) => fallback,
            ),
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
    if (logoUrl.isEmpty || !logoUrl.startsWith('http')) {
      return fallback;
    }

    final isSvg = logoUrl.toLowerCase().contains('.svg');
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
      clipBehavior: Clip.antiAlias,
      padding: EdgeInsets.all(size * 0.14),
      child: isSvg
          ? SvgPicture.network(
              logoUrl,
              fit: BoxFit.contain,
              placeholderBuilder: (_) => fallback,
            )
          : CachedNetworkImage(
              imageUrl: logoUrl,
              fit: BoxFit.contain,
              placeholder: (_, __) => fallback,
              errorWidget: (_, __, ___) => fallback,
            ),
    );
  }
}
