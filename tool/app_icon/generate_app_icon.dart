// Draws the app icon (a turquoise folder with a fir tree and the
// assistant's spark) and writes every platform's icon files.
//
//   flutter test tool/app_icon/generate_app_icon.dart
//
// The drawing is the one source; change it here and run this again rather
// than editing the PNG files by hand.
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';

/// The design is drawn in a 340 × 340 square.
const _design = 340.0;

const _paperTop = Color(0xFFF7F4EC);
const _paperBottom = Color(0xFFE6E0CF);
const _folderTop = Color(0xFF00A5B8);
const _folderBottom = Color(0xFF00838F);
const _tree = Color(0xFFF4F1E6);
const _spark = Color(0xFFE0A21F);

/// How the tile around the design is drawn.
enum _Tile {
  /// macOS: a rounded tile inside a transparent margin, with a shadow.
  macos,

  /// Windows, Linux, the in-app files: a rounded tile, a thin margin.
  rounded,

  /// iOS and Android: the whole square; the system cuts its own shape.
  square,
}

void _paintDesign(Canvas canvas, {required bool tile}) {
  if (tile) {
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(0, 0, _design, _design),
        const Radius.circular(76),
      ),
      Paint()
        ..shader = ui.Gradient.linear(Offset.zero, const Offset(0, _design), [
          _paperTop,
          _paperBottom,
        ]),
    );
  }

  final folder = Path()
    ..moveTo(60, 110)
    ..arcToPoint(const Offset(74, 96), radius: const Radius.circular(14))
    ..lineTo(136, 96)
    ..lineTo(156, 118)
    ..lineTo(266, 118)
    ..arcToPoint(const Offset(280, 132), radius: const Radius.circular(14))
    ..lineTo(280, 268)
    ..arcToPoint(const Offset(266, 282), radius: const Radius.circular(14))
    ..lineTo(74, 282)
    ..arcToPoint(const Offset(60, 268), radius: const Radius.circular(14))
    ..close();
  canvas.drawPath(
    folder,
    Paint()
      ..shader = ui.Gradient.linear(const Offset(0, 96), const Offset(0, 282), [
        _folderTop,
        _folderBottom,
      ]),
  );

  final tree = Path()
    ..addPolygon(const [
      Offset(170, 132),
      Offset(204, 176),
      Offset(190, 176),
      Offset(216, 214),
      Offset(198, 214),
      Offset(222, 248),
      Offset(118, 248),
      Offset(142, 214),
      Offset(124, 214),
      Offset(150, 176),
      Offset(136, 176),
    ], true)
    ..addRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(163, 246, 14, 18),
        const Radius.circular(3),
      ),
    );
  canvas.drawPath(tree, Paint()..color = _tree);

  final spark = Path()
    ..addPolygon(const [
      Offset(262, 60),
      Offset(270, 79),
      Offset(289, 87),
      Offset(270, 95),
      Offset(262, 114),
      Offset(254, 95),
      Offset(235, 87),
      Offset(254, 79),
    ], true);
  canvas.drawPath(spark, Paint()..color = _spark);
}

Future<Uint8List> _render(int size, _Tile tile) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  final s = size.toDouble();
  switch (tile) {
    case _Tile.macos:
      // Apple's grid: an 824 tile on a 1024 canvas, 100 from each side.
      final inset = s * 100 / 1024;
      final scale = (s - 2 * inset) / _design;
      final shadowRect = Rect.fromLTWH(
        inset,
        inset + s * 12 / 1024,
        s - 2 * inset,
        s - 2 * inset,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(shadowRect, Radius.circular(76 * scale)),
        Paint()
          ..color = const Color(0x40000000)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, s * 10 / 1024),
      );
      canvas
        ..translate(inset, inset)
        ..scale(scale);
      _paintDesign(canvas, tile: true);
    case _Tile.rounded:
      final inset = s * 0.03;
      canvas
        ..translate(inset, inset)
        ..scale((s - 2 * inset) / _design);
      _paintDesign(canvas, tile: true);
    case _Tile.square:
      canvas.drawRect(
        Rect.fromLTWH(0, 0, s, s),
        Paint()
          ..shader = ui.Gradient.linear(Offset.zero, Offset(0, s), [
            _paperTop,
            _paperBottom,
          ]),
      );
      canvas.scale(s / _design);
      _paintDesign(canvas, tile: false);
  }
  final image = await recorder.endRecording().toImage(size, size);
  if (tile == _Tile.square) {
    // iOS refuses app icons with an alpha channel; the square is opaque.
    final rgba = await image.toByteData();
    return _opaquePng(size, rgba!.buffer.asUint8List());
  }
  final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
  return bytes!.buffer.asUint8List();
}

/// A PNG without an alpha channel from straight RGBA pixels.
Uint8List _opaquePng(int size, Uint8List rgba) {
  final raw = BytesBuilder();
  for (var y = 0; y < size; y++) {
    raw.addByte(0); // no filter
    for (var x = 0; x < size; x++) {
      final i = (y * size + x) * 4;
      raw.add([rgba[i], rgba[i + 1], rgba[i + 2]]);
    }
  }
  final png = BytesBuilder()
    ..add([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]);
  void chunk(String type, List<int> data) {
    final body = [...type.codeUnits, ...data];
    png
      ..add(_u32be(data.length))
      ..add(body)
      ..add(_u32be(_crc32(body)));
  }

  chunk('IHDR', [..._u32be(size), ..._u32be(size), 8, 2, 0, 0, 0]);
  chunk('IDAT', ZLibEncoder().convert(raw.takeBytes()));
  chunk('IEND', const []);
  return png.takeBytes();
}

List<int> _u32be(int v) => [
  v >> 24 & 0xFF,
  v >> 16 & 0xFF,
  v >> 8 & 0xFF,
  v & 0xFF,
];

int _crc32(List<int> bytes) {
  var crc = 0xFFFFFFFF;
  for (final byte in bytes) {
    crc ^= byte;
    for (var k = 0; k < 8; k++) {
      crc = crc & 1 != 0 ? 0xEDB88320 ^ (crc >> 1) : crc >> 1;
    }
  }
  return crc ^ 0xFFFFFFFF;
}

/// An .ico file that holds PNG images (Windows Vista and later read it).
Uint8List _ico(List<(int, Uint8List)> images) {
  final header = BytesBuilder();
  final data = BytesBuilder();
  var offset = 6 + 16 * images.length;
  void u16(BytesBuilder b, int v) => b.add([v & 0xFF, v >> 8 & 0xFF]);
  void u32(BytesBuilder b, int v) =>
      b.add([v & 0xFF, v >> 8 & 0xFF, v >> 16 & 0xFF, v >> 24 & 0xFF]);
  u16(header, 0);
  u16(header, 1);
  u16(header, images.length);
  for (final (size, png) in images) {
    header.add([size >= 256 ? 0 : size, size >= 256 ? 0 : size, 0, 0]);
    u16(header, 1);
    u16(header, 32);
    u32(header, png.length);
    u32(header, offset);
    offset += png.length;
    data.add(png);
  }
  return (header..add(data.takeBytes())).takeBytes();
}

Future<void> _write(String path, Uint8List bytes) async {
  await File(path).writeAsBytes(bytes, flush: true);
}

void main() {
  test('generate the app icon files', () async {
    const macos = 'macos/Runner/Assets.xcassets/AppIcon.appiconset';
    for (final size in [16, 32, 64, 128, 256, 512, 1024]) {
      await _write(
        '$macos/app_icon_$size.png',
        await _render(size, _Tile.macos),
      );
    }

    const ios = 'ios/Runner/Assets.xcassets/AppIcon.appiconset';
    for (final (name, size) in [
      ('1024x1024@1x', 1024),
      ('20x20@1x', 20),
      ('20x20@2x', 40),
      ('20x20@3x', 60),
      ('29x29@1x', 29),
      ('29x29@2x', 58),
      ('29x29@3x', 87),
      ('40x40@1x', 40),
      ('40x40@2x', 80),
      ('40x40@3x', 120),
      ('60x60@2x', 120),
      ('60x60@3x', 180),
      ('76x76@1x', 76),
      ('76x76@2x', 152),
      ('83.5x83.5@2x', 167),
    ]) {
      await _write(
        '$ios/Icon-App-$name.png',
        await _render(size, _Tile.square),
      );
    }

    for (final (folder, size) in [
      ('mdpi', 48),
      ('hdpi', 72),
      ('xhdpi', 96),
      ('xxhdpi', 144),
      ('xxxhdpi', 192),
    ]) {
      await _write(
        'android/app/src/main/res/mipmap-$folder/ic_launcher.png',
        await _render(size, _Tile.square),
      );
    }

    final ico = _ico([
      for (final size in [16, 24, 32, 48, 64, 128, 256])
        (size, await _render(size, _Tile.rounded)),
    ]);
    await _write('windows/runner/resources/app_icon.ico', ico);

    for (final folder in ['assets/icons']) {
      await _write('$folder/firfilemanager-icon.ico', ico);
      await _write(
        '$folder/firfilemanager-icon.png',
        await _render(1024, _Tile.rounded),
      );
      for (final size in [16, 32, 75, 128, 256]) {
        await _write(
          '$folder/firfilemanager-icon_$size.png',
          await _render(size, _Tile.rounded),
        );
      }
    }
  });
}
