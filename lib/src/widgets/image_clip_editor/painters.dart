part of '../image_clip_editor.dart';

class _CropShadeOverlay extends StatelessWidget {
  const _CropShadeOverlay({required this.rect, required this.theme});

  final Rect rect;
  final ImageClipEditorTheme theme;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: ClipPath(
        clipper: _CropShadeClipper(rect),
        child: ColoredBox(color: theme.cropShadeColor),
      ),
    );
  }
}

class _CropShadeClipper extends CustomClipper<Path> {
  const _CropShadeClipper(this.rect);

  final Rect rect;

  @override
  Path getClip(Size size) {
    return Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(Offset.zero & size)
      ..addRect(rect);
  }

  @override
  bool shouldReclip(covariant _CropShadeClipper oldClipper) {
    return oldClipper.rect != rect;
  }
}

class _CropGridPainter extends CustomPainter {
  const _CropGridPainter(this.rect, this.theme);

  final Rect rect;
  final ImageClipEditorTheme theme;

  @override
  void paint(Canvas canvas, Size size) {
    final grid = Paint()
      ..color = theme.cropGridColor
      ..strokeWidth = 1;
    for (var i = 1; i < 3; i++) {
      final dx = rect.left + rect.width * i / 3;
      final dy = rect.top + rect.height * i / 3;
      canvas.drawLine(Offset(dx, rect.top), Offset(dx, rect.bottom), grid);
      canvas.drawLine(Offset(rect.left, dy), Offset(rect.right, dy), grid);
    }
  }

  @override
  bool shouldRepaint(covariant _CropGridPainter oldDelegate) {
    return oldDelegate.rect != rect || oldDelegate.theme != theme;
  }
}

class _CropFramePainter extends CustomPainter {
  const _CropFramePainter(this.rect, this.theme);

  final Rect rect;
  final ImageClipEditorTheme theme;

  @override
  void paint(Canvas canvas, Size size) {
    final b = theme.cropBorderWidth;
    final t = theme.cropCornerThickness;

    // ---- 几何：折角/中点块贴在裁剪框「外侧」----
    // 折角中心线相对裁剪框外缘再外推，使折角内缘正好贴住边框外缘。
    final o = b / 2 + t / 2;
    final cornerLen = theme.cropCornerLength
        .clamp(0.0, rect.shortestSide / 2)
        .toDouble();

    final left = rect.left;
    final top = rect.top;
    final right = rect.right;
    final bottom = rect.bottom;

    // 折角四个角的中心线坐标（外推 o）。
    final cl = left - o, ct = top - o, cr = right + o, cb = bottom + o;

    // ---- Paints ----
    final borderPaint = Paint()
      ..color = theme.cropBorderColor
      ..strokeWidth = b
      ..style = PaintingStyle.stroke;

    final cornerPaint = Paint()
      ..color = theme.cropCornerColor
      ..strokeWidth = t
      ..strokeCap = StrokeCap.butt
      ..strokeJoin = StrokeJoin.miter
      ..style = PaintingStyle.stroke;

    final handlePaint = Paint()..color = theme.cropCornerColor;

    // 中点矩形块（外侧贴合，宽度=折角厚度 t，长度=cropEdgeHandleLength）。
    final h = theme.cropEdgeHandleLength;
    final outerTop = top - b / 2, outerBottom = bottom + b / 2;
    final outerLeft = left - b / 2, outerRight = right + b / 2;
    final topHandle = Rect.fromCenter(
      center: Offset(rect.center.dx, outerTop - t / 2),
      width: h,
      height: t,
    );
    final bottomHandle = Rect.fromCenter(
      center: Offset(rect.center.dx, outerBottom + t / 2),
      width: h,
      height: t,
    );
    final leftHandle = Rect.fromCenter(
      center: Offset(outerLeft - t / 2, rect.center.dy),
      width: t,
      height: h,
    );
    final rightHandle = Rect.fromCenter(
      center: Offset(outerRight + t / 2, rect.center.dy),
      width: t,
      height: h,
    );

    // ---- 1) 阴影 pass：整组几何往下偏移 1px、半透明、轻微高斯 ----
    final shadowColor = const Color(0x66000000);
    final shadowBorder = Paint()
      ..color = shadowColor
      ..strokeWidth = b
      ..style = PaintingStyle.stroke
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.0);
    final shadowCorner = Paint()
      ..color = shadowColor
      ..strokeWidth = t
      ..strokeCap = StrokeCap.butt
      ..strokeJoin = StrokeJoin.miter
      ..style = PaintingStyle.stroke
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.0);
    final shadowHandle = Paint()
      ..color = shadowColor
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.0);

    canvas.save();
    canvas.translate(0, 1);
    canvas.drawRect(rect, shadowBorder);
    _drawCorners(canvas, cl, ct, cr, cb, cornerLen, shadowCorner);
    canvas.drawRect(topHandle, shadowHandle);
    canvas.drawRect(bottomHandle, shadowHandle);
    canvas.drawRect(leftHandle, shadowHandle);
    canvas.drawRect(rightHandle, shadowHandle);
    canvas.restore();

    // ---- 2) 真实 frame ----
    canvas.drawRect(rect, borderPaint);
    _drawCorners(canvas, cl, ct, cr, cb, cornerLen, cornerPaint);
    canvas.drawRect(topHandle, handlePaint);
    canvas.drawRect(bottomHandle, handlePaint);
    canvas.drawRect(leftHandle, handlePaint);
    canvas.drawRect(rightHandle, handlePaint);
  }

  void _drawCorners(
    Canvas canvas,
    double cl,
    double ct,
    double cr,
    double cb,
    double len,
    Paint paint,
  ) {
    // 每个角画成一条连续路径（一条腿端点 → 角点 → 另一条腿端点），
    // 直角处用 miter 拼接，避免两条独立 butt 线段在外缘留下缺口。
    final topLeft = Path()
      ..moveTo(cl + len, ct)
      ..lineTo(cl, ct)
      ..lineTo(cl, ct + len);
    final topRight = Path()
      ..moveTo(cr - len, ct)
      ..lineTo(cr, ct)
      ..lineTo(cr, ct + len);
    final bottomLeft = Path()
      ..moveTo(cl + len, cb)
      ..lineTo(cl, cb)
      ..lineTo(cl, cb - len);
    final bottomRight = Path()
      ..moveTo(cr - len, cb)
      ..lineTo(cr, cb)
      ..lineTo(cr, cb - len);
    canvas.drawPath(topLeft, paint);
    canvas.drawPath(topRight, paint);
    canvas.drawPath(bottomLeft, paint);
    canvas.drawPath(bottomRight, paint);
  }

  @override
  bool shouldRepaint(covariant _CropFramePainter old) =>
      old.rect != rect || old.theme != theme;
}
