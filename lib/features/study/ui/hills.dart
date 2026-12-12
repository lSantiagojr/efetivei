import 'package:material_ui/material_ui.dart';

class Hills extends CustomPainter {
  const Hills(this.scheme);
  final ColorScheme scheme;
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    canvas.translate(0, size.height);
    final brush = Paint();
    final moon = scheme.brightness == Brightness.dark;
    canvas.drawCircle(
      Offset(w * .79, -69),
      24,
      brush..color = moon ? scheme.primary : scheme.surface,
    );
    if (moon) {
      canvas.drawCircle(
        Offset(w * .76, -77),
        21,
        brush..color = scheme.primaryContainer,
      );
      for (final point in [
        Offset(w * .68, -65),
        Offset(w * .92, -92),
        Offset(w * .88, -115),
      ]) {
        canvas.drawCircle(point, 1.6, brush..color = scheme.primary);
      }
    }
    for (final (index, color) in [
      scheme.primary,
      scheme.secondary,
      scheme.primary,
    ].indexed) {
      final base = -45.0 + index * 16;
      final hill = Path()
        ..moveTo(0, base)
        ..cubicTo(
          w * .30,
          base - 62 + index * 37,
          w * .57,
          base + 72 - index * 40,
          w,
          base - 42,
        )
        ..lineTo(w, 0)
        ..lineTo(0, 0)
        ..close();
      canvas.drawPath(
        hill,
        brush..color = color.withValues(alpha: [.25, .56, 1.0][index]),
      );
    }
    final trail = Path()
      ..moveTo(w * .5, 0)
      ..quadraticBezierTo(w * .64, -18, w * .81, -43)
      ..quadraticBezierTo(w * .68, -16, w * .61, 0)
      ..close();
    canvas.drawPath(trail, brush..color = scheme.surface);
  }

  @override
  bool shouldRepaint(Hills oldDelegate) => scheme != oldDelegate.scheme;
}
