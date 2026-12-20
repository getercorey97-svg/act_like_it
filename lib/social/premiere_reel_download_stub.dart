import 'dart:typed_data';

/// Native stub for Web PNG download fallback. On Android/iOS native, `SharePlus`
/// handles PNG file sharing directly.
Future<bool> triggerWebPremiereReelDownload(
  Uint8List pngBytes, {
  String fileName = 'act_like_it_premiere_reel.png',
}) async {
  return false;
}
