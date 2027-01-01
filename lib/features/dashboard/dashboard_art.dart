import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/branding/app_branding.dart';
import '../../core/domain/document_entity.dart';
import '../../core/widgets/app_motion.dart';

/// The hero floats into place once. Mouse movement then controls the tilt.
class DashboardEmblem extends StatefulWidget {
  const DashboardEmblem({super.key, required this.size});
  final double size;
  @override
  State<DashboardEmblem> createState() => _DashboardEmblemState();
}

class _DashboardEmblemState extends State<DashboardEmblem> {
  Offset _pointer = Offset.zero;

  @override
  Widget build(BuildContext context) {
    final reduced = AppMotion.reduced(context);
    final size = widget.size;
    return ExcludeSemantics(
      child: MouseRegion(
        onHover: reduced
            ? null
            : (event) {
                setState(
                  () => _pointer =
                      event.localPosition / size - const Offset(.5, .5),
                );
              },
        onExit: (_) => setState(() => _pointer = Offset.zero),
        child: SizedBox.square(
          dimension: size,
          child: CustomPaint(
            painter: const _Orbits(),
            child: Center(
              child: TweenAnimationBuilder<double>(
                duration: reduced ? Duration.zero : AppMotion.lighting,
                curve: Curves.easeOutCubic,
                tween: Tween(begin: reduced ? 1 : 0, end: 1),
                builder: (context, t, child) => Transform.translate(
                  offset: Offset(0, (1 - t) * 22),
                  child: Transform.scale(scale: .82 + .18 * t, child: child),
                ),
                child: AnimatedContainer(
                  duration: reduced ? Duration.zero : AppMotion.quick,
                  curve: AppMotion.curve,
                  transformAlignment: Alignment.center,
                  transform: Matrix4.identity()
                    ..setEntry(3, 2, .0018)
                    ..rotateX(reduced ? 0 : -_pointer.dy * .45)
                    ..rotateY(reduced ? 0 : _pointer.dx * .55)
                    ..rotateZ(-.13),
                  width: size * .61,
                  height: size * .61,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(size * .136),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF092F6C),
                        offset: Offset(0, size * .029),
                      ),
                      BoxShadow(
                        color: const Color(0x60012469),
                        offset: Offset(0, size * .09),
                        blurRadius: size * .12,
                      ),
                    ],
                  ),
                  child: Image.asset(
                    kAppLogoAsset,
                    filterQuality: FilterQuality.medium,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Orbits extends CustomPainter {
  const _Orbits();
  @override
  void paint(Canvas canvas, Size size) {
    canvas.translate(size.width / 2, size.height / 2);
    canvas.scale(size.width / 200);
    final ring = Paint()
      ..color = const Color(0x80FFFFFF)
      ..style = PaintingStyle.stroke;
    for (final angle in [-.54, .43]) {
      canvas.save();
      canvas.rotate(angle);
      canvas.drawOval(
        Rect.fromCenter(center: Offset.zero, width: 222, height: 128),
        ring,
      );
      canvas.restore();
    }
    for (final (center, radius) in [
      (const Offset(-82, -47), 10.0),
      (const Offset(87, 36), 14.0),
      (const Offset(58, -72), 5.0),
      (const Offset(-62, 78), 4.0),
    ]) {
      canvas.drawCircle(
        center,
        radius,
        Paint()
          ..shader = const RadialGradient(
            center: Alignment(-.4, -.5),
            radius: .84,
            colors: [Colors.white, Color(0xFF73F1FF), Color(0xFF0675D6)],
          ).createShader(Rect.fromCircle(center: center, radius: radius)),
      );
    }
  }

  @override
  bool shouldRepaint(_Orbits oldDelegate) => false;
}

/// A lightweight cover uses the saved document snapshot, never another CV's data.
class CvCover extends StatelessWidget {
  const CvCover({
    super.key,
    required this.document,
    required this.active,
    required this.reverse,
  });
  final CvDocument document;
  final bool active;
  final bool reverse;

  @override
  Widget build(BuildContext context) {
    final reduced = AppMotion.reduced(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final design = document.design;
    final details = document.profileSnapshot?.details;
    final name = details?.fullName?.trim() ?? '';
    final title = details?.professionalTitle?.trim() ?? '';
    final ink = Color(design.colors.headingText);
    final body = Color(design.colors.bodyText);
    final duration = reduced ? Duration.zero : AppMotion.standard;
    return ExcludeSemantics(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(13),
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: dark
                  ? [
                      const Color(0xFF254B7D),
                      reverse
                          ? const Color(0xFF16666B)
                          : const Color(0xFF276187),
                    ]
                  : [
                      const Color(0xFFE6F2FF),
                      reverse
                          ? const Color(0xFFB3F1EB)
                          : const Color(0xFFAFD8FF),
                    ],
            ),
          ),
          child: SizedBox(
            height: 156,
            width: double.infinity,
            child: Center(
              child: AnimatedSlide(
                duration: duration,
                curve: AppMotion.curve,
                offset: Offset(0, !reduced && active ? .04 : .1),
                child: AnimatedRotation(
                  duration: duration,
                  curve: AppMotion.curve,
                  turns: reduced || active
                      ? 0
                      : (reverse ? 1 : -1) * .085 / (2 * math.pi),
                  child: AnimatedScale(
                    duration: duration,
                    curve: AppMotion.curve,
                    scale: !reduced && active ? 1.035 : 1,
                    child: SizedBox(
                      width: 205,
                      height: 156,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: Color(design.colors.paper),
                          border: Border(
                            top: BorderSide(
                              color: Color(design.colors.accent),
                              width: 4,
                            ),
                          ),
                          boxShadow: const [
                            BoxShadow(color: Color(0x33103B73), blurRadius: 18),
                          ],
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 14,
                          ),
                          child: MediaQuery.withNoTextScaling(
                            child: Directionality(
                              textDirection: design.isRtl
                                  ? TextDirection.rtl
                                  : TextDirection.ltr,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    name.isEmpty ? document.title : name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 16,
                                      height: 1.35,
                                      fontWeight: FontWeight.bold,
                                      color: ink,
                                    ),
                                  ),
                                  if (title.isNotEmpty)
                                    Text(
                                      title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 11,
                                        height: 1.4,
                                        color: body,
                                      ),
                                    ),
                                  const SizedBox(height: 10),
                                  Divider(
                                    color: Color(design.colors.accent),
                                    height: 1,
                                  ),
                                  for (final width in [
                                    .42,
                                    .96,
                                    .88,
                                    .63,
                                    .38,
                                    .89,
                                  ])
                                    FractionallySizedBox(
                                      widthFactor: width,
                                      child: Container(
                                        margin: const EdgeInsets.only(top: 7),
                                        height: width < .5 ? 5 : 3,
                                        color: width < .5
                                            ? ink.withValues(alpha: .6)
                                            : body.withValues(alpha: .22),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
