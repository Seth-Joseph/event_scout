import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

class MarkerGenerator {
  static final Map<String, BitmapDescriptor> _iconCache = {};

  static Future<BitmapDescriptor> createCustomMarker({
    required IconData iconData,
    required Color backgroundColor,
    required bool isSelected,
  }) async {
    final String cacheKey = "${iconData.codePoint}_${backgroundColor.toARGB32()}_$isSelected";
    if (_iconCache.containsKey(cacheKey)) return _iconCache[cacheKey]!;
   
    const double logicalSize = 50.0;
    const double devicePixelRatio = 2.5;
    const double size = logicalSize * devicePixelRatio; // Total canvas size
    
    final ui.PictureRecorder pictureRecorder = ui.PictureRecorder();
    final Canvas canvas = Canvas(pictureRecorder);
  final center = Offset(size / 2, size / 2);

    if (isSelected){
      // Static White Ring for focus
      final Paint ringPaint = Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0 * devicePixelRatio;
      canvas.drawCircle(center, (size / 2.8), ringPaint);
    }

    final Paint paint = Paint()..color = backgroundColor;
    canvas.drawCircle(center, (size / 3.5), paint);

    // 3. Draw the Icon
    TextPainter textPainter = TextPainter(textDirection: TextDirection.ltr);
    textPainter.text = TextSpan(
      text: String.fromCharCode(iconData.codePoint),
      style: TextStyle(
        fontSize: 20 * devicePixelRatio,
        fontFamily: iconData.fontFamily,
        package: iconData.fontPackage,
        color: const Color(0xFF021024), 
      ),
    );
    textPainter.layout();
    textPainter.paint(
      canvas,
      Offset(center.dx - (textPainter.width / 2), center.dy - (textPainter.height / 2)),    
    );

    final ui.Image image = await pictureRecorder.endRecording().toImage(size.toInt(), size.toInt());
    final data = await image.toByteData(format: ui.ImageByteFormat.png);

    final icon = BitmapDescriptor.bytes(data!.buffer.asUint8List(), imagePixelRatio: devicePixelRatio);
    
    _iconCache[cacheKey] = icon; // Store in cache
    return icon;
  }

  static IconData getIconForGenre(String genre) {
    switch (genre) {
      case 'Music': return Icons.music_note;
      case 'Sports': return Icons.sports_soccer;
      case 'Festivals': return Icons.festival;
      case 'Arts & Theatre': return Icons.theater_comedy;
      case 'Workshops': return Icons.build;
      case 'Community': return Icons.groups;
      default: return Icons.event;
    }
  }
}