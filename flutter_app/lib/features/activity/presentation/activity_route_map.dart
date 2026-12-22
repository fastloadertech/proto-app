import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/theme/proto_theme.dart';
import '../domain/activity_models.dart';

/// Local route plot. Coordinates never leave the device to fetch map tiles.
class ActivityRouteMap extends StatelessWidget {
  const ActivityRouteMap({super.key, required this.points, this.height = 240});
  final List<RoutePoint> points;
  final double height;

  @override
  Widget build(BuildContext context) => Container(
    height: height,
    decoration: BoxDecoration(
      color: ProtoColors.elevated,
      border: Border.all(color: ProtoColors.border),
      borderRadius: BorderRadius.circular(16),
    ),
    clipBehavior: Clip.antiAlias,
    child: Stack(
      children: [
        Positioned.fill(child: CustomPaint(painter: _RoutePainter(points))),
        const Positioned(
          left: 12,
          top: 10,
          child: Text(
            'ROUTE • OFFLINE',
            style: TextStyle(
              fontSize: 10,
              color: ProtoColors.text,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.1,
            ),
          ),
        ),
        const Positioned(
          right: 12,
          top: 10,
          child: Text(
            'N ↑',
            style: TextStyle(
              fontSize: 12,
              color: ProtoColors.lime,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        if (points.isEmpty)
          const Center(
            child: Text(
              'Waiting for accurate GPS points',
              style: TextStyle(color: ProtoColors.muted),
            ),
          ),
        if (points.isNotEmpty)
          Positioned(
            left: 12,
            bottom: 9,
            child: Text(
              '${points.length} points • local route trace',
              style: const TextStyle(fontSize: 10, color: ProtoColors.muted),
            ),
          ),
      ],
    ),
  );
}

class _RoutePainter extends CustomPainter {
  const _RoutePainter(this.points);
  final List<RoutePoint> points;

  @override
  void paint(Canvas canvas, Size size) {
    final grid = Paint()
      ..color = ProtoColors.border
      ..strokeWidth = 1;
    for (var index = 1; index < 5; index++) {
      final x = size.width * index / 5;
      final y = size.height * index / 5;
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), grid);
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }
    if (points.isEmpty) return;
    final meanLat =
        points.map((point) => point.latitude).reduce((a, b) => a + b) /
        points.length;
    final lonScale = math.cos(meanLat * math.pi / 180).abs().clamp(.01, 1.0);
    final xs = points.map((point) => point.longitude * lonScale).toList();
    final ys = points.map((point) => point.latitude).toList();
    var minX = xs.reduce(math.min);
    var maxX = xs.reduce(math.max);
    var minY = ys.reduce(math.min);
    var maxY = ys.reduce(math.max);
    if (maxX - minX < .00000001) {
      minX -= .000000005;
      maxX += .000000005;
    }
    if (maxY - minY < .00000001) {
      minY -= .000000005;
      maxY += .000000005;
    }
    const inset = 26.0;
    final availableWidth = math.max(1.0, size.width - inset * 2);
    final availableHeight = math.max(1.0, size.height - inset * 2);
    final scale = math.min(
      availableWidth / (maxX - minX),
      availableHeight / (maxY - minY),
    );
    final routeWidth = (maxX - minX) * scale;
    final routeHeight = (maxY - minY) * scale;
    final left = (size.width - routeWidth) / 2;
    final top = (size.height - routeHeight) / 2;
    Offset project(int index) => Offset(
      left + (xs[index] - minX) * scale,
      top + routeHeight - (ys[index] - minY) * scale,
    );
    final line = Paint()
      ..color = ProtoColors.lime
      ..strokeWidth = 4
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    for (var index = 1; index < points.length; index++) {
      if (points[index].segment == points[index - 1].segment) {
        canvas.drawLine(project(index - 1), project(index), line);
      }
    }
    canvas.drawCircle(project(0), 6, Paint()..color = ProtoColors.text);
    canvas.drawCircle(
      project(points.length - 1),
      7,
      Paint()..color = ProtoColors.lime,
    );
    final barMeters = 50 / scale * 111320;
    final scalePaint = Paint()
      ..color = ProtoColors.text
      ..strokeWidth = 2;
    final right = size.width - 16;
    final bottom = size.height - 17;
    canvas.drawLine(
      Offset(right - 50, bottom),
      Offset(right, bottom),
      scalePaint,
    );
    canvas.drawLine(
      Offset(right - 50, bottom - 4),
      Offset(right - 50, bottom + 4),
      scalePaint,
    );
    canvas.drawLine(
      Offset(right, bottom - 4),
      Offset(right, bottom + 4),
      scalePaint,
    );
    final label = TextPainter(
      text: TextSpan(
        text: '≈ ${barMeters.round()} m',
        style: const TextStyle(color: ProtoColors.text, fontSize: 10),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    label.paint(canvas, Offset(right - label.width, bottom - 18));
  }

  @override
  bool shouldRepaint(covariant _RoutePainter oldDelegate) => true;
}
