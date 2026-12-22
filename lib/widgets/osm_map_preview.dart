import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Aperçu de carte OpenStreetMap sans clé API (tuiles officielles).
class OsmMapPreview extends StatefulWidget {
  const OsmMapPreview({
    Key? key,
    required this.lat,
    required this.lon,
    this.title = '',
    this.subtitle = '',
    this.height = 240,
    this.initialZoom = 14,
  }) : super(key: key);

  final double lat;
  final double lon;
  final String title;
  final String subtitle;
  final double height;
  final int initialZoom;

  @override
  State<OsmMapPreview> createState() => _OsmMapPreviewState();
}

class _OsmMapPreviewState extends State<OsmMapPreview> {
  late int _zoom;
  int _retry = 0;

  static const double _tileSize = 256.0;
  static const Map<String, String> _headers = {
    'User-Agent': 'EPST-Windows-App/1.0',
  };

  @override
  void initState() {
    super.initState();
    _zoom = widget.initialZoom;
  }

  @override
  void didUpdateWidget(covariant OsmMapPreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.lat != widget.lat || oldWidget.lon != widget.lon) {
      _retry++;
    }
  }

  String _tileUrl(int z, int x, int y) {
    const subs = ['a', 'b', 'c'];
    final s = subs[(x + y).abs() % subs.length];
    return 'https://$s.tile.openstreetmap.org/$z/$x/$y.png';
  }

  @override
  Widget build(BuildContext context) {
    final gridSize = widget.height >= 360 ? 4 : 3;
    final lat = widget.lat.clamp(-85.05112878, 85.05112878);
    final lon = widget.lon;
    final n = math.pow(2, _zoom).toDouble();
    final latRad = lat * math.pi / 180.0;
    final xFloat = (lon + 180.0) / 360.0 * n;
    final yFloat =
        (1.0 - math.log(math.tan(latRad) + 1.0 / math.cos(latRad)) / math.pi) /
            2.0 *
            n;
    final xCenter = xFloat.floor();
    final yCenter = yFloat.floor();
    final dxPixels = (xFloat - xCenter - 0.5) * _tileSize;
    final dyPixels = (yFloat - yCenter - 0.5) * _tileSize;
    final half = gridSize ~/ 2;

    Widget tile(int x, int y) {
      final wrappedX = ((x % n.toInt()) + n.toInt()) % n.toInt();
      if (y < 0 || y >= n.toInt()) {
        return Container(
          width: _tileSize,
          height: _tileSize,
          color: const Color(0xFFE2E8F0),
        );
      }
      return SizedBox(
        width: _tileSize,
        height: _tileSize,
        child: Image.network(
          _tileUrl(_zoom, wrappedX, y),
          key: ValueKey('osm-${_zoom}-${wrappedX}-$y-$_retry'),
          headers: _headers,
          fit: BoxFit.fill,
          gaplessPlayback: true,
          loadingBuilder: (context, child, progress) {
            if (progress == null) return child;
            return Container(
              width: _tileSize,
              height: _tileSize,
              color: const Color(0xFFE2E8F0),
              child: const Center(
                child: SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            );
          },
          errorBuilder: (context, error, stackTrace) {
            return Container(
              width: _tileSize,
              height: _tileSize,
              color: const Color(0xFFE2E8F0),
              child: Icon(
                Icons.cloud_off_outlined,
                color: Colors.grey.shade500,
                size: 28,
              ),
            );
          },
        ),
      );
    }

    final coordsLabel =
        '${widget.lat.toStringAsFixed(6)}, ${widget.lon.toStringAsFixed(6)}';

    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: Container(
        decoration: BoxDecoration(
          border: Border.all(color: Colors.grey.shade300),
          borderRadius: BorderRadius.circular(10),
        ),
        child: SizedBox(
          height: widget.height,
          width: double.infinity,
          child: Stack(
            children: [
              Positioned.fill(
                child: Container(
                  color: const Color(0xFFE2E8F0),
                  child: Center(
                    child: OverflowBox(
                      maxWidth: gridSize * _tileSize,
                      maxHeight: gridSize * _tileSize,
                      child: Transform.translate(
                        offset: Offset(-dxPixels, -dyPixels),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: List.generate(gridSize, (row) {
                            return Row(
                              mainAxisSize: MainAxisSize.min,
                              children: List.generate(gridSize, (col) {
                                return tile(
                                  xCenter - half + col,
                                  yCenter - half + row,
                                );
                              }),
                            );
                          }),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Tooltip(
                      message: coordsLabel,
                      child: const Icon(
                        Icons.location_on,
                        color: Colors.red,
                        size: 44,
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: Colors.red.shade200),
                      ),
                      child: Text(
                        coordsLabel,
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Positioned(
                right: 8,
                top: 8,
                child: Column(
                  children: [
                    _MapButton(
                      icon: Icons.add,
                      tooltip: 'Zoom +',
                      onTap: _zoom >= 18 ? null : () => setState(() => _zoom++),
                    ),
                    const SizedBox(height: 6),
                    _MapButton(
                      icon: Icons.remove,
                      tooltip: 'Zoom -',
                      onTap: _zoom <= 3 ? null : () => setState(() => _zoom--),
                    ),
                    const SizedBox(height: 6),
                    _MapButton(
                      icon: Icons.refresh,
                      tooltip: 'Recharger la carte',
                      onTap: () => setState(() => _retry++),
                    ),
                  ],
                ),
              ),
              Positioned(
                left: 8,
                top: 8,
                right: 52,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                  decoration: BoxDecoration(
                    color: Colors.white.withAlpha(240),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.grey.shade300),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (widget.title.isNotEmpty)
                        Text(
                          widget.title,
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 12,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      if (widget.subtitle.isNotEmpty)
                        Text(
                          widget.subtitle,
                          style: TextStyle(
                            color: Colors.grey.shade700,
                            fontSize: 11,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      Text(
                        'Puce : $coordsLabel • z$_zoom',
                        style: const TextStyle(
                          color: Colors.green,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: Container(
                  color: Colors.white.withAlpha(220),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          '© OpenStreetMap contributeurs',
                          style: TextStyle(
                            color: Colors.grey.shade700,
                            fontSize: 11,
                          ),
                        ),
                      ),
                      const Text(
                        'Connexion requise • ↻ pour recharger',
                        style: TextStyle(color: Colors.grey, fontSize: 11),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MapButton extends StatelessWidget {
  const _MapButton({required this.icon, this.onTap, this.tooltip});

  final IconData icon;
  final VoidCallback? onTap;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip ?? '',
      child: Material(
        color: Colors.white,
        elevation: 2,
        borderRadius: BorderRadius.circular(6),
        child: InkWell(
          borderRadius: BorderRadius.circular(6),
          onTap: onTap,
          child: SizedBox(
            width: 32,
            height: 32,
            child: Icon(
              icon,
              size: 18,
              color: onTap == null ? Colors.grey : Colors.black87,
            ),
          ),
        ),
      ),
    );
  }
}
