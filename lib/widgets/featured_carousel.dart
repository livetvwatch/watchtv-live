import 'dart:async';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';
import '../models/channel.dart';
import '../utils/app_helpers.dart';
import 'channel_card.dart';

class FeaturedCarousel extends StatefulWidget {
  final List<Channel> channels;
  final bool isBangla;
  final bool Function(String id) isFavorite;
  final ValueChanged<Channel> onPlay;
  final ValueChanged<String> onToggleFavorite;
  final bool desktop;

  const FeaturedCarousel({
    super.key,
    required this.channels,
    required this.isBangla,
    required this.isFavorite,
    required this.onPlay,
    required this.onToggleFavorite,
    this.desktop = false,
  });

  @override
  State<FeaturedCarousel> createState() => _FeaturedCarouselState();
}

class _FeaturedCarouselState extends State<FeaturedCarousel> {
  late PageController _pageController;
  int _activeIndex = 0;
  Timer? _autoTimer;

  double get _viewportFraction => widget.desktop ? 1.0 : 0.93;

  @override
  void initState() {
    super.initState();
    _pageController = PageController(viewportFraction: _viewportFraction);
    _startAutoSlide();
  }

  @override
  void didUpdateWidget(covariant FeaturedCarousel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.desktop != widget.desktop) {
      final old = _pageController;
      _pageController = PageController(
        viewportFraction: _viewportFraction,
        initialPage: _activeIndex,
      );
      WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
    }
    if (oldWidget.channels.length != widget.channels.length) {
      _startAutoSlide();
    }
  }

  void _startAutoSlide() {
    _autoTimer?.cancel();
    if (widget.channels.length < 2) return;
    _autoTimer = Timer.periodic(const Duration(seconds: 7), (_) {
      if (!mounted || !_pageController.hasClients) return;
      final next = (_activeIndex + 1) % widget.channels.length;
      _pageController.animateToPage(
        next,
        duration: const Duration(milliseconds: 450),
        curve: Curves.easeOutCubic,
      );
    });
  }

  @override
  void dispose() {
    _autoTimer?.cancel();
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.channels.isEmpty) return const SizedBox.shrink();

    final cardHeight = widget.desktop ? 240.0 : 204.0;

    return Column(
      children: [
        SizedBox(
          height: cardHeight,
          child: PageView.builder(
            controller: _pageController,
            itemCount: widget.channels.length,
            onPageChanged: (idx) => setState(() => _activeIndex = idx),
            itemBuilder: (context, index) {
              final ch = widget.channels[index];
              final show = ch.currentProgram;
              final fav = widget.isFavorite(ch.id);
              final accent = ch.parsedColor;
              final progress = show != null
                  ? EpgProgressHelper.progress(
                      startTime: show.startTime,
                      endTime: show.endTime,
                      country: ch.country,
                    )
                  : 0.0;

              return Padding(
                padding: widget.desktop
                    ? EdgeInsets.zero
                    : const EdgeInsets.only(right: 10),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(24),
                    boxShadow: kIsWeb
                        ? const []
                        : [
                            BoxShadow(
                              color: accent.withValues(alpha: 0.28),
                              blurRadius: 22,
                              offset: const Offset(0, 10),
                            ),
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.40),
                              blurRadius: 16,
                              offset: const Offset(0, 8),
                            ),
                          ],
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(24),
                    child: Material(
                      color: Colors.transparent,
                      child: Ink(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(24),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.20),
                          ),
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [
                              accent.withValues(alpha: 0.46),
                              const Color(0xCC101A30),
                              const Color(0xE60A0F1C),
                            ],
                            stops: const [0.0, 0.45, 1.0],
                          ),
                        ),
                        child: InkWell(
                          onTap: () => widget.onPlay(ch),
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              Positioned(
                                top: 0,
                                left: 0,
                                right: 0,
                                height: 88,
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      begin: Alignment.topCenter,
                                      end: Alignment.bottomCenter,
                                      colors: [
                                        Colors.white.withValues(alpha: 0.16),
                                        Colors.white.withValues(alpha: 0),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                              Padding(
                                padding:
                                    EdgeInsets.all(widget.desktop ? 22 : 20),
                                child: widget.desktop
                                    ? LayoutBuilder(
                                        builder: (context, constraints) {
                                          final showArtwork =
                                              constraints.maxWidth >= 620;
                                          return Row(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.stretch,
                                            children: [
                                              Expanded(
                                                child: _buildSlideInfo(
                                                  ch: ch,
                                                  show: show,
                                                  fav: fav,
                                                  accent: accent,
                                                  progress: progress,
                                                ),
                                              ),
                                              if (showArtwork) ...[
                                                const SizedBox(width: 24),
                                                _HeroArtwork(
                                                    ch: ch, accent: accent),
                                              ],
                                            ],
                                          );
                                        },
                                      )
                                    : _buildSlideInfo(
                                        ch: ch,
                                        show: show,
                                        fav: fav,
                                        accent: accent,
                                        progress: progress,
                                      ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 10),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: List.generate(widget.channels.length, (i) {
            final active = i == _activeIndex;
            return AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              margin: const EdgeInsets.symmetric(horizontal: 3),
              width: active ? 20 : 6,
              height: 5,
              decoration: BoxDecoration(
                color: active ? AppColors.accent : Colors.white24,
                borderRadius: BorderRadius.circular(4),
                boxShadow: active
                    ? [
                        BoxShadow(
                          color: AppColors.accent.withValues(alpha: 0.55),
                          blurRadius: 8,
                        ),
                      ]
                    : null,
              ),
            );
          }),
        ),
      ],
    );
  }

  Widget _buildSlideInfo({
    required Channel ch,
    required EpgProgram? show,
    required bool fav,
    required Color accent,
    required double progress,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ChannelLogo(
              logoUrl: ch.logo,
              name: ch.name,
              accentColor: accent,
              size: widget.desktop ? 58 : 54,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'ON AIR · ${ch.country} · ${ch.category.label(widget.isBangla)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Color(0xFFFDA4AF),
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.45,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    ch.displayName(widget.isBangla),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: widget.desktop ? 23 : 21,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.3,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        SizedBox(height: widget.desktop ? 12 : 14),
        Text(
          show != null
              ? show.displayTitle(widget.isBangla)
              : ch.displayDescription(widget.isBangla),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 14,
            fontWeight: FontWeight.w500,
          ),
        ),
        if (show != null) ...[
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(3),
                  child: LinearProgressIndicator(
                    value: progress,
                    minHeight: 3,
                    backgroundColor: Colors.white12,
                    color: AppColors.accent,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Text(
                '${show.startTime}–${show.endTime}',
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.6),
                  fontSize: 11,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ],
        const Spacer(),
        Row(
          children: [
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.accent,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 10,
                ),
                minimumSize: const Size(0, 42),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              onPressed: () => widget.onPlay(ch),
              icon: const Icon(Icons.play_arrow_rounded, size: 20),
              label: Text(
                widget.isBangla ? 'এখনই দেখুন' : 'Watch Now',
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(width: 10),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: fav ? const Color(0xFFFDA4AF) : Colors.white,
                side: BorderSide(
                  color: fav
                      ? AppColors.accent.withValues(alpha: 0.7)
                      : Colors.white24,
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                minimumSize: const Size(0, 42),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              onPressed: () => widget.onToggleFavorite(ch.id),
              icon: Icon(
                fav ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                size: 18,
              ),
              label: Text(
                fav
                    ? (widget.isBangla ? 'প্রিয়' : 'Saved')
                    : (widget.isBangla ? 'সেভ' : 'Save'),
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _HeroArtwork extends StatelessWidget {
  final Channel ch;
  final Color accent;

  const _HeroArtwork({required this.ch, required this.accent});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 210,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Colors.white.withValues(alpha: 0.16),
            Colors.white.withValues(alpha: 0.04),
          ],
        ),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.20),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          Positioned(
            right: -34,
            bottom: -34,
            child: Container(
              width: 150,
              height: 150,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: accent.withValues(alpha: 0.22),
              ),
            ),
          ),
          Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ChannelLogo(
                  logoUrl: ch.logo,
                  name: ch.name,
                  accentColor: accent,
                  size: 92,
                ),
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.45),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: Colors.redAccent.withValues(alpha: 0.65),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 7,
                        height: 7,
                        decoration: const BoxDecoration(
                          color: Colors.redAccent,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 6),
                      const Text(
                        'LIVE',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1.2,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
