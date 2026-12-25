import 'dart:async';
import 'package:material_ui/material_ui.dart';
import '../controllers/app_controller.dart';
import '../models/channel.dart';
import '../utils/app_helpers.dart';
import 'home_screen.dart';

class SplashScreen extends StatefulWidget {
  final AppController controller;

  const SplashScreen({super.key, required this.controller});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _anim;
  late final Animation<double> _scale;
  late final Animation<double> _opacity;
  bool _navigated = false;

  @override
  void initState() {
    super.initState();
    _anim = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 700),
    );
    _scale = Tween<double>(begin: 0.84, end: 1.0).animate(
      CurvedAnimation(parent: _anim, curve: Curves.easeOutBack),
    );
    _opacity = CurvedAnimation(parent: _anim, curve: Curves.easeOut);
    _anim.forward();
    _bootAndOpen();
  }

  Future<void> _bootAndOpen() async {
    await Future.wait([
      widget.controller.bootstrapReady,
      Future<void>.delayed(const Duration(milliseconds: 1600)),
    ]);
    if (!mounted || _navigated) return;
    _navigated = true;

    final Channel? startup = widget.controller.defaultStartupChannel;
    Navigator.of(context).pushReplacement(
      PageRouteBuilder<void>(
        transitionDuration: const Duration(milliseconds: 350),
        pageBuilder: (_, __, ___) => HomeScreen(
          controller: widget.controller,
          initialAutoPlayChannel: startup,
        ),
        transitionsBuilder: (_, animation, __, child) =>
            FadeTransition(opacity: animation, child: child),
      ),
    );
  }

  @override
  void dispose() {
    _anim.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.canvas,
      body: Center(
        child: FadeTransition(
          opacity: _opacity,
          child: ScaleTransition(
            scale: _scale,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const WatchTvBrandMark(size: 92),
                const SizedBox(height: 20),
                const Text(
                  'WatchTV',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 30,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.6,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'LIVE TELEVISION',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.48),
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 3.0,
                  ),
                ),
                const SizedBox(height: 36),
                const SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.2,
                    color: AppColors.accent,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class WatchTvBrandMark extends StatelessWidget {
  final double size;

  const WatchTvBrandMark({super.key, this.size = 40});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFFF8A9B), AppColors.accent, Color(0xFFD9264A)],
          stops: [0.0, 0.5, 1.0],
        ),
        borderRadius: BorderRadius.circular(size * 0.28),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.35),
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.accent.withValues(alpha: 0.55),
            blurRadius: size * 0.55,
            offset: Offset(0, size * 0.12),
          ),
        ],
      ),
      child: CustomPaint(
        painter: _WatchTvGlyphPainter(),
      ),
    );
  }
}

class _WatchTvGlyphPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final sx = size.width / 64.0;
    final sy = size.height / 64.0;

    final stroke = Paint()
      ..color = Colors.white.withValues(alpha: 0.96)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.2 * sx
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final fill = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.fill;

    // Antenna
    final antenna = Path()
      ..moveTo(25.5 * sx, 11.5 * sy)
      ..lineTo(32 * sx, 16 * sy)
      ..lineTo(38.5 * sx, 11.5 * sy);
    canvas.drawPath(antenna, stroke..strokeWidth = 2.8 * sx);

    // Screen frame
    final frame = RRect.fromRectAndRadius(
      Rect.fromLTWH(11 * sx, 16 * sy, 42 * sx, 30 * sy),
      Radius.circular(7 * sx),
    );
    canvas.drawRRect(frame, stroke..strokeWidth = 3.2 * sx);

    // Play glyph
    final play = Path()
      ..moveTo(27.5 * sx, 24.5 * sy)
      ..lineTo(39.5 * sx, 31 * sy)
      ..lineTo(27.5 * sx, 37.5 * sy)
      ..close();
    canvas.drawPath(play, fill);

    // Stand
    canvas.drawLine(
      Offset(23 * sx, 51 * sy),
      Offset(41 * sx, 51 * sy),
      stroke..strokeWidth = 3.2 * sx,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
