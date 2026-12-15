import 'dart:typed_data';

/// Cheap truncation check for JPEG/PNG. A cut-off file can crash the engine's native decoder,
/// so incomplete ones are shown as broken instead of being decoded. Other formats are not checked.
bool looksComplete(Uint8List b) {
  if (b.length < 16) return false;
  if (b[0] == 0xFF && b[1] == 0xD8) {
    // JPEG: the end-of-image marker FFD9 near the end (some writers pad with zeros)
    for (var i = b.length - 2; i >= 0 && i >= b.length - 64; i--) {
      if (b[i] == 0xFF && b[i + 1] == 0xD9) return true;
    }
    return _hasMp4(b); // Pixel/Samsung motion photos append a video after the JPEG
  }
  if (b[0] == 0x89 && b[1] == 0x50 && b[2] == 0x4E && b[3] == 0x47) {
    // PNG: the IEND chunk closes the file
    for (var i = b.length - 8; i >= 0 && i >= b.length - 16; i--) {
      if (b[i] == 0x49 && b[i + 1] == 0x45 && b[i + 2] == 0x4E && b[i + 3] == 0x44) return true;
    }
    return false;
  }
  return true;
}

bool _hasMp4(Uint8List b) {
  for (var i = 4; i + 4 <= b.length; i++) {
    if (b[i] == 0x66 && b[i + 1] == 0x74 && b[i + 2] == 0x79 && b[i + 3] == 0x70) return true; // "ftyp"
  }
  return false;
}
