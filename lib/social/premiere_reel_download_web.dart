import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

/// Web / iOS Safari PWA PNG download helper using strictly `package:web` +
/// `dart:js_interop` (zero `dart:html`).
Future<bool> triggerWebPremiereReelDownload(
  Uint8List pngBytes, {
  String fileName = 'act_like_it_premiere_reel.png',
}) async {
  try {
    final JSUint8Array jsBytes = pngBytes.toJS;
    final web.Blob blob = web.Blob(
      <JSAny>[jsBytes].toJS,
      web.BlobPropertyBag(type: 'image/png'),
    );
    final String url = web.URL.createObjectURL(blob);
    final web.HTMLAnchorElement anchor =
        web.document.createElement('a') as web.HTMLAnchorElement;
    anchor.href = url;
    anchor.download = fileName;
    anchor.style.display = 'none';
    web.document.body?.append(anchor);
    anchor.click();
    anchor.remove();
    Future<void>.delayed(const Duration(seconds: 2), () {
      try {
        web.URL.revokeObjectURL(url);
      } catch (_) {}
    });
    return true;
  } catch (_) {
    return false;
  }
}
