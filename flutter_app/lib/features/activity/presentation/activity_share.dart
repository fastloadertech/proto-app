import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/theme/proto_theme.dart';
import '../domain/activity_models.dart';
import 'activity_sticker.dart';
import 'instagram_stories_config.dart';

enum ShareMode { card, sticker }

enum ShareFormat { story, portrait, square }

enum ShareDesign { routeFocus, performance }

extension ShareFormatSize on ShareFormat {
  Size get pixels => switch (this) {
    ShareFormat.story => const Size(1080, 1920),
    ShareFormat.portrait => const Size(1080, 1350),
    ShareFormat.square => const Size(1080, 1080),
  };
  String get label => switch (this) {
    ShareFormat.story => 'Story 9:16',
    ShareFormat.portrait => 'Portrait 4:5',
    ShareFormat.square => 'Square 1:1',
  };
}

class ShareOptions {
  const ShareOptions({
    this.format = ShareFormat.story,
    this.design = ShareDesign.routeFocus,
    this.showRoute = true,
    this.hideEnds = false,
    this.showCalories = true,
    this.showElevation = true,
    this.title,
  });
  final ShareFormat format;
  final ShareDesign design;
  final bool showRoute;
  final bool hideEnds;
  final bool showCalories;
  final bool showElevation;
  final String? title;

  ShareOptions copyWith({
    ShareFormat? format,
    ShareDesign? design,
    bool? showRoute,
    bool? hideEnds,
    bool? showCalories,
    bool? showElevation,
    String? title,
  }) => ShareOptions(
    format: format ?? this.format,
    design: design ?? this.design,
    showRoute: showRoute ?? this.showRoute,
    hideEnds: hideEnds ?? this.hideEnds,
    showCalories: showCalories ?? this.showCalories,
    showElevation: showElevation ?? this.showElevation,
    title: title ?? this.title,
  );
}

/// Trims by travelled distance. The private session and its route stay intact.
List<RoutePoint> routeForSharing(
  ActivitySession session,
  ShareOptions options,
) {
  if (!options.showRoute || session.points.length < 2) return const [];
  final points = session.points;
  if (!options.hideEnds) return List.unmodifiable(points);
  final cumulative = <double>[0];
  for (var i = 1; i < points.length; i++) {
    cumulative.add(
      cumulative.last +
          (points[i].segment == points[i - 1].segment
              ? ActivityMath.distanceMeters(points[i - 1], points[i])
              : 0),
    );
  }
  final total = cumulative.last;
  if (total <= 0) return const [];
  final trim = math.min(150.0, total * .1);
  final visible = <RoutePoint>[
    for (var i = 0; i < points.length; i++)
      if (cumulative[i] >= trim && cumulative[i] <= total - trim) points[i],
  ];
  return visible.length >= 2 ? List.unmodifiable(visible) : const [];
}

String _formatDuration(Duration duration) {
  final hours = duration.inHours;
  final minutes = duration.inMinutes.remainder(60).toString().padLeft(2, '0');
  final seconds = duration.inSeconds.remainder(60).toString().padLeft(2, '0');
  return hours > 0 ? '$hours:$minutes:$seconds' : '$minutes:$seconds';
}

String _activityName(ActivityKind kind) => switch (kind) {
  ActivityKind.walking => 'WALK',
  ActivityKind.running => 'RUN',
  ActivityKind.cycling => 'RIDE',
};

class ActivitySharePainter extends CustomPainter {
  const ActivitySharePainter(this.session, this.options);
  final ActivitySession session;
  final ShareOptions options;

  double _text(
    Canvas canvas,
    String value,
    double x,
    double y,
    double size,
    Color color, {
    FontWeight weight = FontWeight.w500,
    double? width,
  }) {
    final painter = TextPainter(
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
    )..layout(maxWidth: width ?? 920);
    painter.paint(canvas, Offset(x, y));
    return painter.computeLineMetrics().first.width;
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 1080, size.height / options.format.pixels.height);
    final height = options.format.pixels.height;
    canvas.drawRect(
      Rect.fromLTWH(0, 0, 1080, height),
      Paint()..color = ProtoColors.background,
    );
    canvas.drawRect(
      const Rect.fromLTWH(0, 0, 18, 360),
      Paint()..color = ProtoColors.lime,
    );
    final bolt = Path()
      ..moveTo(87, 55)
      ..lineTo(62, 101)
      ..lineTo(79, 101)
      ..lineTo(73, 134)
      ..lineTo(113, 77)
      ..lineTo(92, 77)
      ..close();
    canvas.drawPath(bolt, Paint()..color = ProtoColors.lime);
    _text(
      canvas,
      'proto.',
      128,
      58,
      56,
      ProtoColors.text,
      weight: FontWeight.w900,
    );
    _text(
      canvas,
      _activityName(session.kind),
      72,
      148,
      27,
      ProtoColors.lime,
      weight: FontWeight.w800,
    );
    final date = session.startedAt.toLocal();
    _text(
      canvas,
      '${date.day.toString().padLeft(2, '0')}.${date.month.toString().padLeft(2, '0')}.${date.year}',
      770,
      157,
      25,
      ProtoColors.muted,
    );
    final title = options.title != null ? options.title!.trim() : session.title;
    if (title != null && title.isNotEmpty) {
      _text(
        canvas,
        title,
        72,
        204,
        34,
        ProtoColors.text,
        weight: FontWeight.w700,
        width: 930,
      );
    }

    final routeTop = options.design == ShareDesign.routeFocus
        ? height * .27
        : height * .43;
    final routeBottom = options.design == ShareDesign.routeFocus
        ? height * .72
        : height * .76;
    final routeRect = Rect.fromLTRB(56, routeTop, 1024, routeBottom);
    _drawRoute(canvas, routeRect);

    final distanceY = options.design == ShareDesign.routeFocus
        ? height * .78
        : height * .25;
    final distanceWidth = _text(
      canvas,
      (session.distanceMeters / 1000).toStringAsFixed(2),
      72,
      distanceY,
      134,
      ProtoColors.text,
      weight: FontWeight.w900,
    );
    _text(
      canvas,
      'KM',
      math.min(72 + distanceWidth + 20, 880),
      distanceY + 74,
      34,
      ProtoColors.lime,
      weight: FontWeight.w800,
    );
    final statsY = height * .87;
    _text(
      canvas,
      'MOVING TIME',
      72,
      statsY,
      21,
      ProtoColors.muted,
      weight: FontWeight.w800,
    );
    _text(
      canvas,
      _formatDuration(session.movingDuration),
      72,
      statsY + 29,
      39,
      ProtoColors.text,
      weight: FontWeight.w800,
    );
    final average = session.kind == ActivityKind.cycling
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
      420,
      statsY,
      21,
      ProtoColors.muted,
      weight: FontWeight.w800,
    );
    _text(
      canvas,
      average == null ? '—' : average.toStringAsFixed(1),
      420,
      statsY + 29,
      39,
      ProtoColors.text,
      weight: FontWeight.w800,
    );
    _text(
      canvas,
      session.kind == ActivityKind.cycling ? 'km/h' : 'min/km',
      530,
      statsY + 48,
      19,
      ProtoColors.muted,
    );
    if (options.showCalories) {
      _text(
        canvas,
        'EST. KCAL',
        770,
        statsY,
        21,
        ProtoColors.muted,
        weight: FontWeight.w800,
      );
      _text(
        canvas,
        '${session.estimatedKcal.round()}',
        770,
        statsY + 29,
        39,
        ProtoColors.text,
        weight: FontWeight.w800,
      );
    }
    canvas.drawLine(
      Offset(72, height - 62),
      Offset(1008, height - 62),
      Paint()
        ..color = ProtoColors.border
        ..strokeWidth = 2,
    );
    _text(
      canvas,
      'MOVE WITH PURPOSE  •  PROTO',
      72,
      height - 48,
      20,
      ProtoColors.muted,
      weight: FontWeight.w700,
    );
    canvas.restore();
  }

  void _drawRoute(Canvas canvas, Rect rect) {
    final background = RRect.fromRectAndRadius(rect, const Radius.circular(36));
    canvas.drawRRect(background, Paint()..color = ProtoColors.surface);
    canvas.save();
    canvas.clipRRect(background);
    if (options.showElevation && session.elevationGainMeters != null) {
      _text(
        canvas,
        'ELEVATION +${session.elevationGainMeters!.round()} M',
        rect.left + 38,
        rect.top + 25,
        20,
        ProtoColors.muted,
      );
    }
    final grid = Paint()
      ..color = ProtoColors.border.withValues(alpha: .6)
      ..strokeWidth = 2;
    for (var x = rect.left; x < rect.right; x += 95) {
      canvas.drawLine(Offset(x, rect.top), Offset(x, rect.bottom), grid);
    }
    for (var y = rect.top; y < rect.bottom; y += 95) {
      canvas.drawLine(Offset(rect.left, y), Offset(rect.right, y), grid);
    }
    final points = routeForSharing(session, options);
    if (points.length < 2) {
      _text(
        canvas,
        options.showRoute ? 'ROUTE HIDDEN FOR PRIVACY' : 'ROUTE HIDDEN',
        rect.left + 42,
        rect.center.dy - 16,
        30,
        ProtoColors.muted,
      );
      canvas.restore();
      return;
    }
    final meanLat =
        points.map((p) => p.latitude).reduce((a, b) => a + b) / points.length;
    final longitudeScale = math
        .cos(meanLat * math.pi / 180)
        .abs()
        .clamp(.01, 1.0);
    final xs = points.map((p) => p.longitude * longitudeScale).toList();
    final ys = points.map((p) => p.latitude).toList();
    final minX = xs.reduce(math.min), maxX = xs.reduce(math.max);
    final minY = ys.reduce(math.min), maxY = ys.reduce(math.max);
    final spanX = math.max(maxX - minX, .00000001);
    final spanY = math.max(maxY - minY, .00000001);
    final available = rect.deflate(72);
    final scale = math.min(available.width / spanX, available.height / spanY);
    final left = available.center.dx - spanX * scale / 2;
    final top = available.center.dy - spanY * scale / 2;
    Offset at(int i) =>
        Offset(left + (xs[i] - minX) * scale, top + (maxY - ys[i]) * scale);
    final routePaint = Paint()
      ..color = ProtoColors.lime
      ..strokeWidth = 10
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    var path = Path()..moveTo(at(0).dx, at(0).dy);
    for (var i = 1; i < points.length; i++) {
      if (points[i].segment != points[i - 1].segment) {
        canvas.drawPath(path, routePaint);
        path = Path()..moveTo(at(i).dx, at(i).dy);
      } else {
        path.lineTo(at(i).dx, at(i).dy);
      }
    }
    canvas.drawPath(path, routePaint);
    canvas.drawCircle(at(0), 17, Paint()..color = ProtoColors.text);
    canvas.drawCircle(
      at(points.length - 1),
      19,
      Paint()..color = ProtoColors.lime,
    );
    canvas.drawCircle(
      at(points.length - 1),
      8,
      Paint()..color = ProtoColors.background,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant ActivitySharePainter oldDelegate) =>
      oldDelegate.session != session || oldDelegate.options != options;
}

Future<Uint8List> renderShareImage(
  ActivitySession session,
  ShareOptions options,
) async {
  final size = options.format.pixels;
  final recorder = ui.PictureRecorder();
  ActivitySharePainter(session, options).paint(Canvas(recorder), size);
  final image = await recorder.endRecording().toImage(
    size.width.toInt(),
    size.height.toInt(),
  );
  try {
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    if (data == null)
      throw StateError('Could not encode the activity graphic.');
    return data.buffer.asUint8List();
  } finally {
    image.dispose();
  }
}

class ActivityShareScreen extends StatefulWidget {
  const ActivityShareScreen({
    super.key,
    required this.session,
    this.instagramConfig = const InstagramStoriesConfig(),
  });
  final ActivitySession session;
  final InstagramStoriesConfig instagramConfig;
  @override
  State<ActivityShareScreen> createState() => _ActivityShareScreenState();
}

class _ActivityShareScreenState extends State<ActivityShareScreen> {
  static const _channel = MethodChannel('com.proto.proto/activity_share');
  ShareOptions options = const ShareOptions();
  ShareMode mode = ShareMode.card;
  StickerVariant stickerVariant = StickerVariant.neon;
  Uint8List? storyPhoto;
  bool busy = false;
  late final TextEditingController title = TextEditingController(
    text: widget.session.title ?? '',
  );

  @override
  void dispose() {
    title.dispose();
    super.dispose();
  }

  Future<void> _shareFallback(Uint8List bytes, String name) async {
    await _channel.invokeMethod<String>('share', {
      'bytes': bytes,
      'name': name,
    });
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Direct Instagram Stories is unavailable. Opened the native share sheet.',
          ),
        ),
      );
    }
  }

  Future<void> _export(String method) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      final bytes = mode == ShareMode.card
          ? await renderShareImage(widget.session, options)
          : await renderStickerImage(widget.session, stickerVariant, options);
      if (kIsWeb ||
          (defaultTargetPlatform != TargetPlatform.android &&
              defaultTargetPlatform != TargetPlatform.iOS)) {
        throw UnsupportedError('Saving and sharing require Android or iOS.');
      }
      final name = mode == ShareMode.card
          ? 'Proto_${widget.session.id}_${options.format.name}.png'
          : 'Proto_${widget.session.id}_sticker_${stickerVariant.name}.png';
      if (method == 'instagramStory' && !widget.instagramConfig.isValid) {
        await _shareFallback(bytes, name);
        return;
      }
      final arguments = <String, Object>{
        'bytes': bytes,
        'name': name,
        if (method == 'instagramStory') 'appId': widget.instagramConfig.appId,
        if (method == 'instagramStory' && storyPhoto != null)
          'backgroundBytes': await renderStoryBackground(storyPhoto!),
      };
      try {
        await _channel.invokeMethod<String>(method, arguments);
      } on PlatformException catch (error) {
        if (method != 'instagramStory' ||
            (error.code != 'CONFIG_REQUIRED' &&
                error.code != 'INSTAGRAM_UNAVAILABLE' &&
                error.code != 'INSTAGRAM_HANDOFF_FAILED'))
          rethrow;
        await _shareFallback(bytes, name);
      }
      if (mounted && method == 'save') {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Image saved to your photo library.')),
        );
      } else if (mounted && method == 'copy') {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Transparent sticker copied to the clipboard.'),
          ),
        );
      }
    } catch (error) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Could not ${method == 'save' ? 'save' : 'share'} graphic: $error',
            ),
          ),
        );
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _choosePhoto() async {
    try {
      final picked = await ImagePicker().pickImage(source: ImageSource.gallery);
      if (picked == null) return;
      final bytes = await picked.readAsBytes();
      if (mounted) setState(() => storyPhoto = bytes);
    } catch (_) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not open this photo. Choose another image.'),
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Share Activity')),
    body: ListView(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 32),
      children: [
        const Text(
          'PREVIEW BEFORE SHARING',
          style: TextStyle(
            color: ProtoColors.lime,
            fontSize: 11,
            fontWeight: FontWeight.w800,
            letterSpacing: 1.4,
          ),
        ),
        const SizedBox(height: 12),
        SegmentedButton<ShareMode>(
          segments: const [
            ButtonSegment(
              value: ShareMode.card,
              label: Text('Activity Card'),
              icon: Icon(Icons.crop_portrait_rounded),
            ),
            ButtonSegment(
              value: ShareMode.sticker,
              label: Text('Activity Sticker'),
              icon: Icon(Icons.layers_outlined),
            ),
          ],
          selected: {mode},
          onSelectionChanged: (selection) =>
              setState(() => mode = selection.first),
        ),
        const SizedBox(height: 14),
        if (mode == ShareMode.card)
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 360),
              child: AspectRatio(
                aspectRatio: options.format.pixels.aspectRatio,
                child: CustomPaint(
                  painter: ActivitySharePainter(widget.session, options),
                ),
              ),
            ),
          )
        else
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 360),
              child: AspectRatio(
                aspectRatio: 9 / 16,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (storyPhoto == null)
                      const CustomPaint(painter: StickerPreviewBackground())
                    else
                      Image.memory(storyPhoto!, fit: BoxFit.cover),
                    Center(
                      child: FractionallySizedBox(
                        widthFactor: .88,
                        child: AspectRatio(
                          aspectRatio:
                              ActivityStickerPainter.canvasSize.aspectRatio,
                          child: CustomPaint(
                            painter: ActivityStickerPainter(
                              widget.session,
                              stickerVariant,
                              options,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        if (mode == ShareMode.card) ...[
          const SizedBox(height: 18),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final format in ShareFormat.values)
                ChoiceChip(
                  label: Text(format.label),
                  selected: options.format == format,
                  onSelected: (_) => setState(
                    () => options = options.copyWith(format: format),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              for (final design in ShareDesign.values)
                ChoiceChip(
                  label: Text(
                    design == ShareDesign.routeFocus
                        ? 'Route Focus'
                        : 'Performance Focus',
                  ),
                  selected: options.design == design,
                  onSelected: (_) => setState(
                    () => options = options.copyWith(design: design),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            controller: title,
            maxLength: 48,
            decoration: const InputDecoration(
              labelText: 'Optional activity title',
            ),
            onChanged: (value) =>
                setState(() => options = options.copyWith(title: value)),
          ),
        ] else ...[
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final variant in StickerVariant.values)
                ChoiceChip(
                  label: Text(variant.label),
                  selected: stickerVariant == variant,
                  onSelected: (_) => setState(() => stickerVariant = variant),
                ),
            ],
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: _choosePhoto,
            icon: const Icon(Icons.photo_library_outlined),
            label: Text(
              storyPhoto == null
                  ? 'Choose Story photo (optional)'
                  : 'Change Story photo',
            ),
          ),
          if (storyPhoto != null)
            TextButton(
              onPressed: () => setState(() => storyPhoto = null),
              child: const Text('Remove Story photo'),
            ),
          if (widget.session.points.length < 2)
            const Text(
              'No GPS route was recorded. The sticker will show statistics only.',
              style: TextStyle(color: ProtoColors.muted, fontSize: 12),
            ),
        ],
        SwitchListTile(
          key: const ValueKey('activity-share-show-route'),
          title: const Text('Show route'),
          value: options.showRoute,
          onChanged: (value) =>
              setState(() => options = options.copyWith(showRoute: value)),
        ),
        SwitchListTile(
          title: const Text('Hide start and finish'),
          subtitle: const Text(
            'Trims up to 150 m from each end on the graphic.',
          ),
          value: options.hideEnds,
          onChanged: (value) =>
              setState(() => options = options.copyWith(hideEnds: value)),
        ),
        if (mode == ShareMode.card)
          SwitchListTile(
            title: const Text('Show estimated calories'),
            value: options.showCalories,
            onChanged: (value) =>
                setState(() => options = options.copyWith(showCalories: value)),
          ),
        if (mode == ShareMode.card &&
            widget.session.elevationGainMeters != null)
          SwitchListTile(
            title: const Text('Show elevation'),
            value: options.showElevation,
            onChanged: (value) => setState(
              () => options = options.copyWith(showElevation: value),
            ),
          ),
        const SizedBox(height: 8),
        if (mode == ShareMode.card)
          FilledButton.icon(
            onPressed: busy ? null : () => _export('share'),
            icon: const Icon(Icons.ios_share_rounded),
            label: Text(
              busy
                  ? 'Preparing graphic…'
                  : defaultTargetPlatform == TargetPlatform.iOS
                  ? 'Share image'
                  : 'Share via Android',
            ),
          )
        else ...[
          FilledButton.icon(
            onPressed: busy ? null : () => _export('instagramStory'),
            icon: const Icon(Icons.auto_awesome_rounded),
            label: Text(busy ? 'Preparing sticker…' : 'Add to Instagram Story'),
          ),
          OutlinedButton.icon(
            onPressed: busy ? null : () => _export('share'),
            icon: const Icon(Icons.ios_share_rounded),
            label: const Text('Share sticker'),
          ),
          OutlinedButton.icon(
            onPressed: busy ? null : () => _export('copy'),
            icon: const Icon(Icons.copy_rounded),
            label: const Text('Copy sticker'),
          ),
        ],
        OutlinedButton.icon(
          onPressed: busy ? null : () => _export('save'),
          icon: const Icon(Icons.download_rounded),
          label: Text(
            mode == ShareMode.card ? 'Save image' : 'Save transparent PNG',
          ),
        ),
        Text(
          mode == ShareMode.card
              ? 'Sharing opens the system share sheet. You choose the destination and complete the post there.'
              : 'The checkerboard or chosen photo is preview only. The PNG is transparent. You finish your Story in Instagram.',
          style: const TextStyle(color: ProtoColors.muted, fontSize: 11),
        ),
      ],
    ),
  );
}
