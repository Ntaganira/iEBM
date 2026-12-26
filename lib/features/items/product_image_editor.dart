import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../services/image_optimizer.dart';
import '../../shared/widgets/skeleton.dart';
import '../../shared/widgets/ui.dart';

/// Rotate/crop editor for one product photo. The source is processed again
/// through [ImageOptimizer] so the saved 800px and 200px copies both reflect
/// the edit.
class ProductImageEditorDialog extends StatefulWidget {
  const ProductImageEditorDialog({
    super.key,
    required this.sourceBytes,
    required this.fileName,
  });

  final Uint8List sourceBytes;
  final String fileName;

  @override
  State<ProductImageEditorDialog> createState() =>
      _ProductImageEditorDialogState();
}

class _ProductImageEditorDialogState extends State<ProductImageEditorDialog> {
  static const _fullCrop = Rect.fromLTRB(0, 0, 1, 1);

  int _quarterTurns = 0;
  Size? _sourceSize;
  Rect _crop = _fullCrop;
  bool _decoding = true;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadSize();
  }

  Future<void> _loadSize() async {
    ui.Codec? codec;
    ui.Image? image;
    try {
      codec = await ui.instantiateImageCodec(widget.sourceBytes);
      final frame = await codec.getNextFrame();
      image = frame.image;
      final size = Size(image.width.toDouble(), image.height.toDouble());
      if (!mounted) return;
      setState(() {
        _sourceSize = size;
        _decoding = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _decoding = false;
        _error =
            'The selected image could not be read. Choose a JPG, PNG or WebP photo.';
      });
    } finally {
      image?.dispose();
      codec?.dispose();
    }
  }

  Size? get _rotatedSize {
    final source = _sourceSize;
    if (source == null) return null;
    return _quarterTurns.isOdd ? Size(source.height, source.width) : source;
  }

  void _rotate(int delta) {
    if (_saving) return;
    setState(() {
      _quarterTurns = (_quarterTurns + delta) % 4;
      if (_quarterTurns < 0) _quarterTurns += 4;
      _crop = _fullCrop;
      _error = null;
    });
  }

  void _resetCrop() {
    if (_saving) return;
    setState(() {
      _crop = _fullCrop;
      _error = null;
    });
  }

  void _setCrop(Rect crop) {
    if (_saving) return;
    setState(() {
      _crop = crop;
      _error = null;
    });
  }

  Future<void> _apply() async {
    final size = _rotatedSize;
    if (_saving || size == null) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    final ui.Rect? cropPixels = _crop == _fullCrop
        ? null
        : ui.Rect.fromLTRB(
            _crop.left * size.width,
            _crop.top * size.height,
            _crop.right * size.width,
            _crop.bottom * size.height,
          );
    try {
      final result = await ImageOptimizer.process(
        widget.sourceBytes,
        fileName: widget.fileName,
        quarterTurns: _quarterTurns,
        crop: cropPixels,
      );
      if (!mounted) return;
      Navigator.of(context).pop(result);
    } on ImageOptimizerException catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = error.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = 'The selected image could not be processed.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width < 600;
    final maxHeight = MediaQuery.sizeOf(context).height * 0.9;
    final rotatedSize = _rotatedSize;
    return Dialog(
      insetPadding: EdgeInsets.symmetric(
        horizontal: compact ? 10 : 24,
        vertical: 18,
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: 680, maxHeight: maxHeight),
        child: Padding(
          padding: EdgeInsets.all(compact ? 16 : 22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DialogHeader(
                icon: Icons.crop_rotate_rounded,
                title: 'Edit Product Photo',
                subtitle:
                    'Rotate the photo or drag the crop frame. The saved 800px and 200px copies are updated together.',
                onClose: () => Navigator.of(context).pop(),
              ),
              const SizedBox(height: 14),
              if (_error != null) ...[
                InlineMessage(message: _error!),
                const SizedBox(height: 12),
              ],
              if (_decoding)
                SizedBox(
                  height: 280,
                  child: Semantics(
                    label: 'Loading photo',
                    child: const Shimmer(
                      child: SkeletonBox(height: 280, radius: 14),
                    ),
                  ),
                )
              else if (rotatedSize != null)
                Flexible(
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final maxWidth = constraints.maxWidth;
                      final maxHeight = constraints.maxHeight;
                      final ratio =
                          rotatedSize.width / rotatedSize.height;
                      var width = maxWidth;
                      var height = width / ratio;
                      if (height > maxHeight) {
                        height = maxHeight;
                        width = height * ratio;
                      }
                      return Center(
                        child: SizedBox(
                          width: width,
                          height: height,
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                ColoredBox(
                                  color: const Color(0xFF0B1E38),
                                  child: RotatedBox(
                                    quarterTurns: _quarterTurns,
                                    child: Image.memory(
                                      widget.sourceBytes,
                                      fit: BoxFit.contain,
                                      gaplessPlayback: true,
                                      errorBuilder: (_, _, _) => const Center(
                                        child: Icon(
                                          Icons.broken_image_outlined,
                                          color: Colors.white70,
                                          size: 36,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                _CropOverlay(
                                  crop: _crop,
                                  onChanged: _setCrop,
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                )
              else
                const SizedBox(
                  height: 240,
                  child: Center(
                    child: Text(
                      'No preview is available for this image.',
                      style: TextStyle(fontSize: 13, color: AppColors.muted),
                    ),
                  ),
                ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  OutlinedButton.icon(
                    onPressed:
                        rotatedSize == null || _saving ? null : () => _rotate(-1),
                    icon: const Icon(Icons.rotate_left_rounded, size: 18),
                    label: const Text('Rotate Left'),
                  ),
                  OutlinedButton.icon(
                    onPressed:
                        rotatedSize == null || _saving ? null : () => _rotate(1),
                    icon: const Icon(Icons.rotate_right_rounded, size: 18),
                    label: const Text('Rotate Right'),
                  ),
                  TextButton.icon(
                    onPressed: rotatedSize == null || _saving ? null : _resetCrop,
                    icon: const Icon(Icons.crop_free_rounded, size: 17),
                    label: const Text('Reset Crop'),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Wrap(
                alignment: WrapAlignment.end,
                spacing: 8,
                runSpacing: 8,
                children: [
                  TextButton(
                    onPressed:
                        _saving ? null : () => Navigator.of(context).pop(),
                    child: const Text('Cancel'),
                  ),
                  FilledButton.icon(
                    onPressed: rotatedSize == null || _saving ? null : _apply,
                    icon: _saving
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.check_rounded, size: 18),
                    label: Text(_saving ? 'Processing...' : 'Apply Changes'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CropOverlay extends StatelessWidget {
  const _CropOverlay({required this.crop, required this.onChanged});

  static const double _minSize = 0.1;
  static const double _handleSize = 20;

  final Rect crop;
  final ValueChanged<Rect> onChanged;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = Size(constraints.maxWidth, constraints.maxHeight);
        if (size.width <= 0 || size.height <= 0) return const SizedBox.shrink();
        final rect = Rect.fromLTRB(
          crop.left * size.width,
          crop.top * size.height,
          crop.right * size.width,
          crop.bottom * size.height,
        );
        return Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(
              child: IgnorePointer(
                child: CustomPaint(painter: _CropScrimPainter(rect)),
              ),
            ),
            Positioned.fromRect(
              rect: rect,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onPanUpdate: (details) => _move(details.delta, size),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    border: Border.all(color: Colors.white, width: 2),
                  ),
                ),
              ),
            ),
            for (final corner in _CropCorner.values)
              _handle(corner, rect, size),
          ],
        );
      },
    );
  }

  Widget _handle(_CropCorner corner, Rect rect, Size size) {
    final maxX = (size.width - _handleSize).clamp(0.0, double.infinity).toDouble();
    final maxY = (size.height - _handleSize).clamp(0.0, double.infinity).toDouble();
    final originX = switch (corner) {
      _CropCorner.topLeft || _CropCorner.bottomLeft => rect.left,
      _CropCorner.topRight || _CropCorner.bottomRight => rect.right,
    };
    final originY = switch (corner) {
      _CropCorner.topLeft || _CropCorner.topRight => rect.top,
      _CropCorner.bottomLeft || _CropCorner.bottomRight => rect.bottom,
    };
    final left = (originX - _handleSize / 2).clamp(0.0, maxX).toDouble();
    final top = (originY - _handleSize / 2).clamp(0.0, maxY).toDouble();
    final isCorner = corner == _CropCorner.topLeft ||
        corner == _CropCorner.bottomRight;
    return Positioned(
      left: left,
      top: top,
      width: _handleSize,
      height: _handleSize,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onPanUpdate: (details) =>
            _resize(corner, details.delta, size),
        child: Container(
          alignment: Alignment.center,
          child: Container(
            width: 12,
            height: 12,
            decoration: BoxDecoration(
              color: isCorner ? Colors.white : AppColors.goldBright,
              borderRadius: BorderRadius.circular(3),
              border: Border.all(color: AppColors.navy, width: 1.5),
              boxShadow: const [
                BoxShadow(
                  color: Colors.black26,
                  blurRadius: 3,
                  offset: Offset(0, 1),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _move(Offset delta, Size size) {
    final dx = delta.dx / size.width;
    final dy = delta.dy / size.height;
    final width = crop.width;
    final height = crop.height;
    final left = (crop.left + dx).clamp(0.0, 1.0 - width).toDouble();
    final top = (crop.top + dy).clamp(0.0, 1.0 - height).toDouble();
    onChanged(Rect.fromLTWH(left, top, width, height));
  }

  void _resize(_CropCorner corner, Offset delta, Size size) {
    final dx = delta.dx / size.width;
    final dy = delta.dy / size.height;
    var left = crop.left;
    var top = crop.top;
    var right = crop.right;
    var bottom = crop.bottom;
    switch (corner) {
      case _CropCorner.topLeft:
        left = (left + dx).clamp(0.0, right - _minSize).toDouble();
        top = (top + dy).clamp(0.0, bottom - _minSize).toDouble();
      case _CropCorner.topRight:
        right = (right + dx).clamp(left + _minSize, 1.0).toDouble();
        top = (top + dy).clamp(0.0, bottom - _minSize).toDouble();
      case _CropCorner.bottomLeft:
        left = (left + dx).clamp(0.0, right - _minSize).toDouble();
        bottom = (bottom + dy).clamp(top + _minSize, 1.0).toDouble();
      case _CropCorner.bottomRight:
        right = (right + dx).clamp(left + _minSize, 1.0).toDouble();
        bottom = (bottom + dy).clamp(top + _minSize, 1.0).toDouble();
    }
    onChanged(Rect.fromLTRB(left, top, right, bottom));
  }
}

enum _CropCorner { topLeft, topRight, bottomLeft, bottomRight }

class _CropScrimPainter extends CustomPainter {
  const _CropScrimPainter(this.crop);

  final Rect crop;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = Colors.black.withValues(alpha: 0.48);
    canvas.drawRect(Rect.fromLTRB(0, 0, size.width, crop.top), paint);
    canvas.drawRect(
      Rect.fromLTRB(0, crop.bottom, size.width, size.height),
      paint,
    );
    canvas.drawRect(
      Rect.fromLTRB(0, crop.top, crop.left, crop.bottom),
      paint,
    );
    canvas.drawRect(
      Rect.fromLTRB(crop.right, crop.top, size.width, crop.bottom),
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant _CropScrimPainter oldDelegate) =>
      oldDelegate.crop != crop;
}
