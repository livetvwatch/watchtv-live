import 'package:material_ui/material_ui.dart';

extension EpgProgressExtension on String {
  int? toDayMinutes() {
    final parts = split(':');
    if (parts.length != 2) return null;
    final h = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    if (h == null || m == null || h > 23 || m > 59) return null;
    return h * 60 + m;
  }
}

class EpgProgressHelper {
  /// Returns 0.0..1.0 representing how far through the active program we are.
  static double progress({
    required String startTime,
    required String endTime,
    required String country,
  }) {
    final start = startTime.toDayMinutes();
    final rawEnd = endTime.toDayMinutes();
    if (start == null || rawEnd == null) return 0;

    final offset = country.toUpperCase() == 'IN'
        ? const Duration(hours: 5, minutes: 30)
        : const Duration(hours: 6);
    final local = DateTime.now().toUtc().add(offset);
    final nowMins = local.hour * 60 + local.minute;

    final end = rawEnd <= start ? rawEnd + 1440 : rawEnd;
    final total = end - start;
    if (total <= 0) return 0;

    final elapsed =
        (nowMins < start && end > 1440 ? nowMins + 1440 : nowMins) - start;
    return (elapsed / total).clamp(0.0, 1.0);
  }

  static String formatSyncTime(DateTime? dt, bool isBangla) {
    if (dt == null) return isBangla ? 'কখনো নয়' : 'Not synced yet';
    final diff = DateTime.now().difference(dt);
    if (diff.inSeconds < 60) return isBangla ? 'এইমাত্র' : 'Just now';
    if (diff.inMinutes < 60) {
      return isBangla
          ? '${diff.inMinutes} মিনিট আগে'
          : '${diff.inMinutes}m ago';
    }
    return isBangla ? '${diff.inHours} ঘণ্টা আগে' : '${diff.inHours}h ago';
  }
}

class AppBreakpoints {
  static const double desktop = 900;
  static const double wideDesktop = 1360;
  static const double maxContentWidth = 1400;
  static const double desktopGutter = 24;
}

class AppColors {
  /// Transparent so the ambient [AppBackground] shows through every scaffold.
  static const Color canvas = Color(0x00070B14);

  /// Translucent glass fills for surfaces, cards, chips and inputs.
  static const Color surface = Color(0x1AFFFFFF);
  static const Color surfaceElevated = Color(0x2BFFFFFF);

  /// Nearly-opaque fill for menus/popups that render without a backdrop blur.
  static const Color menu = Color(0xF2141D30);

  static const Color border = Color(0x26FFFFFF);
  static const Color accent = Color(0xFFF43F5E);
  static const Color emerald = Color(0xFF10B981);
}

class BrandLogoFallback extends StatelessWidget {
  final String name;
  final Color accent;
  final double size;

  const BrandLogoFallback({
    super.key,
    required this.name,
    required this.accent,
    this.size = 44,
  });

  @override
  Widget build(BuildContext context) {
    final words =
        name.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    final initials = words.isEmpty
        ? 'TV'
        : words.length == 1
            ? words.first
                .substring(0, words.first.length.clamp(1, 2))
                .toUpperCase()
            : '${words[0][0]}${words[1][0]}'.toUpperCase();

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            accent.withValues(alpha: 0.42),
            accent.withValues(alpha: 0.14),
          ],
        ),
        borderRadius: BorderRadius.circular(size * 0.28),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.18),
        ),
      ),
      alignment: Alignment.center,
      child: Text(
        initials,
        style: TextStyle(
          color: Colors.white,
          fontSize: size * 0.34,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
