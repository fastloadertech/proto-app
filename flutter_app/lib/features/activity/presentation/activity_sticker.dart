import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../core/theme/proto_theme.dart';
import '../domain/activity_models.dart';
import 'activity_share.dart';

enum StickerVariant { neon, white, black }

extension StickerVariantLabel on StickerVariant {
  String get label => switch (this) {
    StickerVariant.neon => 'White + neon route',
    StickerVariant.white => 'All white',
    StickerVariant.black => 'All black',
  };
  Color get routeColor => switch (this) {
    StickerVariant.neon => ProtoColors.lime,
    StickerVariant.white => Colors.white,
    StickerVariant.black => Colors.black,
  };
  Color get textColor => switch (this) {
    StickerVariant.black => Colors.black,
    _ => Colors.white,
  };
}

/// Paints only route, statistics and branding. It never paints a background.
class ActivityStickerPainter extends CustomPainter {
  const ActivityStickerPainter(this.session, this.variant, this.privacy);
  final ActivitySession session;
  final StickerVariant variant;
  final ShareOptions privacy;

  static const canvasSize = Size(1080, 1320);

  void _text(
    Canvas canvas,
    String value,
    double x,
    double y,
    double size,
    Color color, {
    FontWeight weight = FontWeight.w700,
    double width = 880,
  }) {
    final text = TextPainter(
      text: TextSpan(
        text: value,
        style: TextStyle(
          fontFamily: 'Inter',
          fontSize: size,
          fontWeight: weight,
          color: color,
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: width);
    text.paint(canvas, Offset(x, y));
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(
      size.width / canvasSize.width,
      size.height / canvasSize.height,
    );
    final route = routeForSharing(session, privacy);
    if (route.length >= 2) _drawRoute(canvas, route);
    final top = route.length >= 2 ? 820.0 : 250.0;
    final ink = variant.textColor;
    _text(
      canvas,
      '${(session.distanceMeters / 1000).toStringAsFixed(2)} km',
      100,
      top,
      112,
      ink,
      weight: FontWeight.w900,
    );
    final pace = session.kind == ActivityKind.cycling
        ? ActivityMath.speedKmPerHour(
            session.distanceMeters,
            session.movingDuration,
          )
        : ActivityMath.paceMinutesPerKm(
            session.distanceMeters,
            session.movingDuration,
          );
    _text(
      canvas,
      session.kind == ActivityKind.cycling ? 'AVG SPEED' : 'AVG PACE',
      102,
      top + 176,
      29,
      ink,
      weight: FontWeight.w800,
    );
    _text(canvas, 'DURATION', 585, top + 176, 29, ink, weight: FontWeight.w800);
    _text(
      canvas,
      pace == null
          ? '—'
          : '${pace.toStringAsFixed(1)} ${session.kind == ActivityKind.cycling ? 'km/h' : 'min/km'}',
      102,
      top + 221,
      52,
      ink,
      width: 450,
    );
    final duration = session.accumulated;
    final hours = duration.inHours;
    final minutes = duration.inMinutes.remainder(60).toString().padLeft(2, '0');
    final seconds = duration.inSeconds.remainder(60).toString().padLeft(2, '0');
    _text(
      canvas,
      hours > 0 ? '$hours:$minutes:$seconds' : '$minutes:$seconds',
      585,
      top + 221,
      52,
      ink,
      width: 370,
    );
    _text(
      canvas,
      'PROTO  /  ${session.kind.name.toUpperCase()}',
      102,
      top + 340,
      29,
      ink,
      weight: FontWeight.w800,
    );
    canvas.restore();
  }

  void _drawRoute(Canvas canvas, List<RoutePoint> points) {
    final meanLat =
        points.map((p) => p.latitude).reduce((a, b) => a + b) / points.length;
    final lonScale = math.cos(meanLat * math.pi / 180).abs().clamp(.01, 1.0);
    final xs = points.map((p) => p.longitude * lonScale).toList();
    final ys = points.map((p) => p.latitude).toList();
    final minX = xs.reduce(math.min), maxX = xs.reduce(math.max);
    final minY = ys.reduce(math.min), maxY = ys.reduce(math.max);
    final spanX = math.max(maxX - minX, .00000001);
    final spanY = math.max(maxY - minY, .00000001);
    const area = Rect.fromLTWH(100, 75, 880, 650);
    final scale = math.min(area.width / spanX, area.height / spanY);
    final left = area.center.dx - spanX * scale / 2;
    final top = area.center.dy - spanY * scale / 2;
    Offset at(int i) =>
        Offset(left + (xs[i] - minX) * scale, top + (maxY - ys[i]) * scale);
    final paint = Paint()
      ..color = variant.routeColor
      ..strokeWidth = 14
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..isAntiAlias = true;
    var path = Path()..moveTo(at(0).dx, at(0).dy);
    for (var i = 1; i < points.length; i++) {
      if (points[i].segment != points[i - 1].segment) {
        canvas.drawPath(path, paint);
        path = Path()..moveTo(at(i).dx, at(i).dy);
      } else {
        path.lineTo(at(i).dx, at(i).dy);
      }
    }
    canvas.drawPath(path, paint);
    canvas.drawCircle(at(0), 20, Paint()..color = variant.routeColor);
    canvas.drawCircle(
      at(0),
      9,
      Paint()
        ..color = Colors.transparent
        ..blendMode = BlendMode.clear,
    );
    canvas.drawCircle(
      at(points.length - 1),
      23,
      Paint()..color = variant.routeColor,
    );
    canvas.drawCircle(
      at(points.length - 1),
      10,
      Paint()..blendMode = BlendMode.clear,
    );
  }

  @override
  bool shouldRepaint(covariant ActivityStickerPainter oldDelegate) =>
      oldDelegate.session != session ||
      oldDelegate.variant != variant ||
      oldDelegate.privacy != privacy;
}

/// Produces a genuine transparent PNG, cropped to visible pixels with a margin.
Future<Uint8List> renderStickerImage(
  ActivitySession session,
  StickerVariant variant,
  ShareOptions privacy,
) async {
  const size = ActivityStickerPainter.canvasSize;
  final recorder = ui.PictureRecorder();
  ActivityStickerPainter(
    session,
    variant,
    privacy,
  ).paint(Canvas(recorder), size);
  final image = await recorder.endRecording().toImage(
    size.width.toInt(),
    size.height.toInt(),
  );
  try {
    final rgba = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    if (rgba == null) throw StateError('Sticker pixels were unavailable.');
    final bytes = rgba.buffer.asUint8List();
    var left = image.width, top = image.height, right = -1, bottom = -1;
    for (var y = 0; y < image.height; y++) {
      for (var x = 0; x < image.width; x++) {
        if (bytes[(y * image.width + x) * 4 + 3] == 0) continue;
        left = math.min(left, x);
        top = math.min(top, y);
        right = math.max(right, x);
        bottom = math.max(bottom, y);
      }
    }
    if (right < left) throw StateError('Sticker rendered no visible pixels.');
    const margin = 24;
    left = math.max(0, left - margin);
    top = math.max(0, top - margin);
    right = math.min(image.width - 1, right + margin);
    bottom = math.min(image.height - 1, bottom + margin);
    final cropWidth = right - left + 1;
    final cropHeight = bottom - top + 1;
    final cropped = ui.PictureRecorder();
    Canvas(cropped).drawImageRect(
      image,
      Rect.fromLTWH(
        left.toDouble(),
        top.toDouble(),
        cropWidth.toDouble(),
        cropHeight.toDouble(),
      ),
      Rect.fromLTWH(0, 0, cropWidth.toDouble(), cropHeight.toDouble()),
      Paint()..filterQuality = FilterQuality.high,
    );
    final output = await cropped.endRecording().toImage(cropWidth, cropHeight);
    try {
      final png = await output.toByteData(format: ui.ImageByteFormat.png);
      if (png == null) throw StateError('Sticker PNG encoding failed.');
      return png.buffer.asUint8List();
    } finally {
      output.dispose();
    }
  } finally {
    image.dispose();
  }
}

/// Fits a user-selected photograph behind the Instagram sticker in Stories.
/// This background is sent only to Instagram; it is never part of the sticker PNG.
Future<Uint8List> renderStoryBackground(Uint8List photo) async {
  final codec = await ui.instantiateImageCodec(photo);
  final frame = await codec.getNextFrame();
  final source = frame.image;
  try {
    const target = Size(1080, 1920);
    final sourceAspect = source.width / source.height;
    final targetAspect = target.width / target.height;
    final Rect crop;
    if (sourceAspect > targetAspect) {
      final width = source.height * targetAspect;
      crop = Rect.fromLTWH(
        (source.width - width) / 2,
        0,
        width,
        source.height.toDouble(),
      );
    } else {
      final height = source.width / targetAspect;
      crop = Rect.fromLTWH(
        0,
        (source.height - height) / 2,
        source.width.toDouble(),
        height,
      );
    }
    final recorder = ui.PictureRecorder();
    Canvas(recorder).drawImageRect(
      source,
      crop,
      const Rect.fromLTWH(0, 0, 1080, 1920),
      Paint()..filterQuality = FilterQuality.high,
    );
    final image = await recorder.endRecording().toImage(1080, 1920);
    try {
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      if (png == null) throw StateError('Story photo encoding failed.');
      return png.buffer.asUint8List();
    } finally {
      image.dispose();
    }
  } finally {
    source.dispose();
    codec.dispose();
  }
}

/// Checkerboard belongs only to preview; it is not passed to image export.
class StickerPreviewBackground extends CustomPainter {
  const StickerPreviewBackground();
  @override
  void paint(Canvas canvas, Size size) {
    const cell = 24.0;
    for (var y = 0.0; y < size.height; y += cell) {
      for (var x = 0.0; x < size.width; x += cell) {
        final dark = ((x / cell).floor() + (y / cell).floor()).isEven;
        canvas.drawRect(
          Rect.fromLTWH(x, y, cell, cell),
          Paint()
            ..color = dark ? const Color(0xFF747873) : const Color(0xFFC5C8C2),
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant StickerPreviewBackground oldDelegate) => false;
}
