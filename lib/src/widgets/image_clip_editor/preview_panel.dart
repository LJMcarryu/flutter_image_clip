part of '../image_clip_editor.dart';

class _PreviewPanel extends StatefulWidget {
  const _PreviewPanel({
    super.key,
    required this.image,
    required this.isBusy,
    required this.status,
    required this.cropAspectRatio,
    required this.scaleMode,
    required this.transform,
    required this.initialCropRegion,
    required this.initialCropRegionRevision,
    required this.labels,
    required this.theme,
    required this.onChanged,
  });

  final EditedImage? image;
  final bool isBusy;
  final String status;
  final double cropAspectRatio;
  final ImageClipScaleMode scaleMode;
  final ImageClipCropTransform transform;
  final CropRegion? initialCropRegion;
  final int initialCropRegionRevision;
  final ImageClipEditorLabels labels;
  final ImageClipEditorTheme theme;
  final VoidCallback onChanged;

  @override
  State<_PreviewPanel> createState() => _PreviewPanelState();
}

class _PreviewPanelState extends State<_PreviewPanel> {
  static const _maxScale = 6.0;
  static const _shadeRestoreDelay = Duration(milliseconds: 500);
  static const _shadeFadeDuration = Duration(milliseconds: 150);

  _CropPreviewLayout? _layout;
  String? _lastImageKey;
  double _scale = 1;
  Offset _offset = Offset.zero;
  double _startScale = 1;
  Offset _startOffset = Offset.zero;
  Offset _startLocalFocalPoint = Offset.zero;
  bool _resetOnNextLayout = false;
  bool _restoreInitialCropRegionOnNextLayout = true;
  Timer? _shadeRestoreTimer;
  bool _shadeVisible = true;

  @override
  void didUpdateWidget(covariant _PreviewPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialCropRegionRevision !=
        widget.initialCropRegionRevision) {
      _resetOnNextLayout = true;
      _restoreInitialCropRegionOnNextLayout = true;
      return;
    }
    if (oldWidget.scaleMode != widget.scaleMode ||
        oldWidget.transform != widget.transform ||
        oldWidget.cropAspectRatio != widget.cropAspectRatio) {
      _resetOnNextLayout = true;
    }
  }

  void _hideShade() {
    _shadeRestoreTimer?.cancel();
    if (_shadeVisible) setState(() => _shadeVisible = false);
  }

  void _scheduleShadeRestore() {
    _shadeRestoreTimer?.cancel();
    _shadeRestoreTimer = Timer(_shadeRestoreDelay, () {
      if (!mounted) return;
      setState(() => _shadeVisible = true);
    });
  }

  @override
  void dispose() {
    _shadeRestoreTimer?.cancel();
    super.dispose();
  }

  CropRegion? currentCropRegion({required double cornerRadius}) {
    final image = widget.image;
    final layout = _layout;
    if (image == null || layout == null) {
      return null;
    }

    final visualSize = widget.transform.visualSize(
      sourceWidth: image.width,
      sourceHeight: image.height,
    );
    final imageLeft = layout.baseRect.left + _offset.dx;
    final imageTop = layout.baseRect.top + _offset.dy;
    final pixelsPerLogicalPixel =
        visualSize.width / (layout.baseRect.width * _scale);
    final cropLeft =
        ((layout.cropRect.left - imageLeft) * pixelsPerLogicalPixel).round();
    final cropTop = ((layout.cropRect.top - imageTop) * pixelsPerLogicalPixel)
        .round();
    final cropRight = math.max(
      cropLeft + 1,
      ((layout.cropRect.right - imageLeft) * pixelsPerLogicalPixel).round(),
    );
    final cropBottom = math.max(
      cropTop + 1,
      ((layout.cropRect.bottom - imageTop) * pixelsPerLogicalPixel).round(),
    );

    return CropRegion(
      x: cropLeft,
      y: cropTop,
      width: cropRight - cropLeft,
      height: cropBottom - cropTop,
      cornerRadius: cornerRadius,
    );
  }

  @override
  Widget build(BuildContext context) {
    final image = widget.image;
    if (image == null) {
      return _EmptyPreview(
        isBusy: widget.isBusy,
        status: widget.status,
        theme: widget.theme,
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final layout = _layoutFor(constraints.biggest, image);
        _rememberLayout(layout, image);

        return ColoredBox(
          color: widget.theme.previewBackgroundColor,
          child: Semantics(
            label: widget.labels.previewSemanticsLabel,
            value: '${image.label}, ${image.dimensionsLabel}, ${widget.status}',
            image: true,
            child: Listener(
              onPointerSignal: _handlePointerSignal,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onScaleStart: (details) {
                  _hideShade();
                  _startScale = _scale;
                  _startOffset = _offset;
                  _startLocalFocalPoint = details.localFocalPoint;
                },
                onScaleUpdate: (details) {
                  final focalImagePoint =
                      (_startLocalFocalPoint -
                          layout.baseRect.topLeft -
                          _startOffset) /
                      _startScale;
                  final nextScale = (_startScale * details.scale)
                      .clamp(layout.minScaleFor(widget.scaleMode), _maxScale)
                      .toDouble();
                  final nextOffset =
                      details.localFocalPoint -
                      layout.baseRect.topLeft -
                      focalImagePoint * nextScale;

                  final clampedOffset = _clampOffset(
                    nextOffset,
                    layout,
                    nextScale,
                    widget.scaleMode,
                  );
                  if (nextScale == _scale && clampedOffset == _offset) {
                    return;
                  }
                  setState(() {
                    _scale = nextScale;
                    _offset = clampedOffset;
                  });
                  widget.onChanged();
                },
                onScaleEnd: (details) {
                  _scheduleShadeRestore();
                },
                onDoubleTap: () {
                  _hideShade();
                  _resetGestureCrop(notify: true);
                  _scheduleShadeRestore();
                },
                child: ClipRect(
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Positioned(
                        left: layout.baseRect.left + _offset.dx,
                        top: layout.baseRect.top + _offset.dy,
                        width: layout.baseRect.width * _scale,
                        height: layout.baseRect.height * _scale,
                        child: ColoredBox(
                          color: widget.theme.imageBackgroundColor,
                          child: Transform.scale(
                            scaleX: widget.transform.flipHorizontal ? -1 : 1,
                            scaleY: widget.transform.flipVertical ? -1 : 1,
                            child: RotatedBox(
                              quarterTurns: widget.transform.quarterTurns,
                              child: Image.memory(
                                image.bytes,
                                fit: BoxFit.fill,
                                gaplessPlayback: true,
                                filterQuality: FilterQuality.high,
                              ),
                            ),
                          ),
                        ),
                      ),
                      AnimatedOpacity(
                        key: const ValueKey(
                          'image_clip_editor_crop_shade_opacity',
                        ),
                        opacity: _shadeVisible ? 1.0 : 0.0,
                        duration: _shadeFadeDuration,
                        child: _CropShadeOverlay(
                          rect: layout.cropRect,
                          theme: widget.theme,
                        ),
                      ),
                      Positioned.fill(
                        child: CustomPaint(
                          painter: _CropGridPainter(
                            layout.cropRect,
                            widget.theme,
                          ),
                        ),
                      ),
                      Positioned.fill(
                        child: CustomPaint(
                          painter: _CropFramePainter(
                            layout.cropRect,
                            widget.theme,
                          ),
                        ),
                      ),
                      Positioned.fromRect(
                        rect: layout.cropRect,
                        child: IgnorePointer(
                          child: Semantics(
                            label: widget.labels.cropFrameSemanticsLabel,
                            value:
                                '${layout.cropRect.width.round()} x '
                                '${layout.cropRect.height.round()}',
                            child: const SizedBox.expand(
                              key: ValueKey('image_clip_editor_crop_frame'),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  _CropPreviewLayout _layoutFor(Size size, EditedImage image) {
    final safeSize = Size(
      size.width.isFinite ? size.width : 1,
      size.height.isFinite ? size.height : 1,
    );
    final visualSize = widget.transform.visualSize(
      sourceWidth: image.width,
      sourceHeight: image.height,
    );
    final imageWidthScale = (safeSize.width / visualSize.width)
        .clamp(0, double.infinity)
        .toDouble();
    final imageHeightScale = (safeSize.height / visualSize.height)
        .clamp(0, double.infinity)
        .toDouble();
    final baseScale = imageWidthScale < imageHeightScale
        ? imageWidthScale
        : imageHeightScale;
    final baseSize = Size(
      visualSize.width * baseScale,
      visualSize.height * baseScale,
    );
    final baseRect =
        Offset(
          (safeSize.width - baseSize.width) / 2,
          (safeSize.height - baseSize.height) / 2,
        ) &
        baseSize;
    final cropSize = _cropSizeFor(safeSize, widget.cropAspectRatio);
    final cropRect =
        Offset(
          (safeSize.width - cropSize.width) / 2,
          (safeSize.height - cropSize.height) / 2,
        ) &
        cropSize;
    final cropWidthScale = cropRect.width / baseRect.width;
    final cropHeightScale = cropRect.height / baseRect.height;
    final fitScale = cropWidthScale < cropHeightScale
        ? cropWidthScale
        : cropHeightScale;
    final fillScale = cropWidthScale > cropHeightScale
        ? cropWidthScale
        : cropHeightScale;

    return _CropPreviewLayout(
      size: safeSize,
      baseRect: baseRect,
      cropRect: cropRect,
      fitScale: fitScale,
      fillScale: fillScale,
    );
  }

  void _rememberLayout(_CropPreviewLayout layout, EditedImage image) {
    _layout = layout;
    final imageKey =
        '${image.label}:${image.width}x${image.height}:'
        '${image.sourceWidth}x${image.sourceHeight}:${image.bytes.length}';
    final hasNewImage = _lastImageKey != imageKey;
    if (hasNewImage) {
      _lastImageKey = imageKey;
      _restoreInitialCropRegionOnNextLayout = true;
    }
    if (hasNewImage || _resetOnNextLayout) {
      final restoreInitialCropRegion = _restoreInitialCropRegionOnNextLayout;
      _resetOnNextLayout = false;
      _restoreInitialCropRegionOnNextLayout = false;
      _resetToLayout(
        layout,
        restoreInitialCropRegion: restoreInitialCropRegion,
      );
      return;
    }

    final clampedScale = _scale
        .clamp(layout.minScaleFor(widget.scaleMode), _maxScale)
        .toDouble();
    final clampedOffset = _clampOffset(
      _offset,
      layout,
      clampedScale,
      widget.scaleMode,
    );
    if (clampedScale != _scale || clampedOffset != _offset) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) {
          return;
        }
        setState(() {
          _scale = clampedScale;
          _offset = clampedOffset;
        });
      });
    }
  }

  Offset _clampOffset(
    Offset candidate,
    _CropPreviewLayout layout,
    double scale,
    ImageClipScaleMode scaleMode,
  ) {
    final scaledWidth = layout.baseRect.width * scale;
    final scaledHeight = layout.baseRect.height * scale;

    return Offset(
      _clampAxisOffset(
        candidate.dx,
        cropStart: layout.cropRect.left,
        cropEnd: layout.cropRect.right,
        imageStart: layout.baseRect.left,
        scaledExtent: scaledWidth,
        scaleMode: scaleMode,
      ),
      _clampAxisOffset(
        candidate.dy,
        cropStart: layout.cropRect.top,
        cropEnd: layout.cropRect.bottom,
        imageStart: layout.baseRect.top,
        scaledExtent: scaledHeight,
        scaleMode: scaleMode,
      ),
    );
  }

  double _clampAxisOffset(
    double value, {
    required double cropStart,
    required double cropEnd,
    required double imageStart,
    required double scaledExtent,
    required ImageClipScaleMode scaleMode,
  }) {
    final cropExtent = cropEnd - cropStart;
    if (scaleMode == ImageClipScaleMode.fit && scaledExtent <= cropExtent) {
      return cropStart + (cropExtent - scaledExtent) / 2 - imageStart;
    }

    final coverMin = cropEnd - imageStart - scaledExtent;
    final coverMax = cropStart - imageStart;
    final lower = coverMin <= coverMax ? coverMin : coverMax;
    final upper = coverMin <= coverMax ? coverMax : coverMin;
    return value.clamp(lower, upper).toDouble();
  }

  void _resetToLayout(
    _CropPreviewLayout layout, {
    bool restoreInitialCropRegion = false,
  }) {
    final initialCropRegion = widget.initialCropRegion;
    if (restoreInitialCropRegion &&
        initialCropRegion != null &&
        _resetToCropRegion(initialCropRegion, layout)) {
      return;
    }
    _scale = layout.minScaleFor(widget.scaleMode);
    _offset = _clampOffset(Offset.zero, layout, _scale, widget.scaleMode);
  }

  bool _resetToCropRegion(CropRegion region, _CropPreviewLayout layout) {
    final image = widget.image;
    if (image == null) {
      return false;
    }
    final visualSize = widget.transform.visualSize(
      sourceWidth: image.width,
      sourceHeight: image.height,
    );
    final bounded = region;
    final scaleForWidth =
        layout.cropRect.width *
        visualSize.width /
        (layout.baseRect.width * bounded.width);
    final scaleForHeight =
        layout.cropRect.height *
        visualSize.height /
        (layout.baseRect.height * bounded.height);
    final targetScaleBasis =
        _shouldFitInitialRegionInsideCrop(bounded, visualSize)
        ? math.min(scaleForWidth, scaleForHeight)
        : math.max(scaleForWidth, scaleForHeight);
    final targetScale = targetScaleBasis
        .clamp(layout.minScaleFor(widget.scaleMode), _maxScale)
        .toDouble();
    final pixelsPerLogicalPixel =
        visualSize.width / (layout.baseRect.width * targetScale);
    final imageLeft = layout.cropRect.left - bounded.x / pixelsPerLogicalPixel;
    final imageTop = layout.cropRect.top - bounded.y / pixelsPerLogicalPixel;

    _scale = targetScale;
    _offset = _clampOffset(
      Offset(imageLeft - layout.baseRect.left, imageTop - layout.baseRect.top),
      layout,
      targetScale,
      widget.scaleMode,
    );
    return true;
  }

  bool _shouldFitInitialRegionInsideCrop(
    CropRegion region,
    ImageClipDimensions visualSize,
  ) {
    if (widget.scaleMode != ImageClipScaleMode.fit) {
      return false;
    }
    final regionRatio = region.width / region.height;
    if ((regionRatio - widget.cropAspectRatio).abs() <= _aspectRatioTolerance) {
      return false;
    }

    final spansFullWidth = region.x <= 0 && region.width >= visualSize.width;
    final spansFullHeight = region.y <= 0 && region.height >= visualSize.height;
    return spansFullWidth || spansFullHeight;
  }

  void _resetGestureCrop({required bool notify}) {
    final layout = _layout;
    if (layout == null) {
      return;
    }
    final previousScale = _scale;
    final previousOffset = _offset;
    setState(() {
      _resetToLayout(layout);
    });
    if (notify && (previousScale != _scale || previousOffset != _offset)) {
      widget.onChanged();
    }
  }

  void resetCropView({bool notify = false}) {
    _resetGestureCrop(notify: notify);
  }

  void _handlePointerSignal(PointerSignalEvent event) {
    if (event is! PointerScrollEvent || event.scrollDelta.dy == 0) {
      return;
    }

    GestureBinding.instance.pointerSignalResolver.register(event, (
      PointerSignalEvent resolvedEvent,
    ) {
      if (!mounted || resolvedEvent is! PointerScrollEvent) {
        return;
      }
      _zoomBy(
        resolvedEvent.scrollDelta.dy < 0 ? 1.08 : 1 / 1.08,
        focalPoint: resolvedEvent.localPosition,
      );
    });
  }

  void _zoomBy(double factor, {Offset? focalPoint}) {
    final layout = _layout;
    if (layout == null) {
      return;
    }

    final currentScale = _scale
        .clamp(layout.minScaleFor(widget.scaleMode), _maxScale)
        .toDouble();
    final nextScale = (currentScale * factor)
        .clamp(layout.minScaleFor(widget.scaleMode), _maxScale)
        .toDouble();
    if ((nextScale - currentScale).abs() < 0.001) {
      return;
    }
    _hideShade();

    final anchor = focalPoint ?? layout.cropRect.center;
    final focalImagePoint =
        (anchor - layout.baseRect.topLeft - _offset) / currentScale;
    final nextOffset =
        anchor - layout.baseRect.topLeft - focalImagePoint * nextScale;

    setState(() {
      _scale = nextScale;
      _offset = _clampOffset(nextOffset, layout, nextScale, widget.scaleMode);
    });
    widget.onChanged();
    _scheduleShadeRestore();
  }
}

Size _cropSizeFor(Size size, double aspectRatio) {
  final maxWidth = (size.width - 28).clamp(1, double.infinity).toDouble();
  final maxHeight = (size.height - 36).clamp(1, double.infinity).toDouble();
  if (maxWidth / maxHeight > aspectRatio) {
    return Size(maxHeight * aspectRatio, maxHeight);
  }
  return Size(maxWidth, maxWidth / aspectRatio);
}

class _CropPreviewLayout {
  const _CropPreviewLayout({
    required this.size,
    required this.baseRect,
    required this.cropRect,
    required this.fitScale,
    required this.fillScale,
  });

  final Size size;
  final Rect baseRect;
  final Rect cropRect;
  final double fitScale;
  final double fillScale;

  double minScaleFor(ImageClipScaleMode scaleMode) {
    return switch (scaleMode) {
      ImageClipScaleMode.fit => fitScale,
      ImageClipScaleMode.fill => fillScale,
    };
  }
}

class _EmptyPreview extends StatelessWidget {
  const _EmptyPreview({
    required this.isBusy,
    required this.status,
    required this.theme,
  });

  final bool isBusy;
  final String status;
  final ImageClipEditorTheme theme;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: theme.previewBackgroundColor,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: isBusy
              ? Semantics(
                  label: status,
                  child: SizedBox.square(
                    dimension: 32,
                    child: CircularProgressIndicator(
                      color: theme.progressColor,
                      strokeWidth: 3,
                    ),
                  ),
                )
              : Text(
                  status,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: theme.primaryTextColor,
                    fontWeight: FontWeight.w500,
                  ),
                ),
        ),
      ),
    );
  }
}
