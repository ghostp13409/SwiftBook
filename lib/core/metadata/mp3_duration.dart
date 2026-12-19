import 'byte_source.dart';
import 'id3.dart';
import 'text_decode.dart';

// Bitrates in kbps: [MPEG-1 Layer III, MPEG-2/2.5 Layer III]
const _bitrates = [
  [0, 32, 40, 48, 56, 64, 80, 96, 112, 128, 160, 192, 224, 256, 320, 0],
  [0, 8, 16, 24, 32, 40, 48, 56, 64, 80, 96, 112, 128, 144, 160, 0],
];
const _rates = {
  3: [44100, 48000, 32000], // MPEG-1
  2: [22050, 24000, 16000], // MPEG-2
  0: [11025, 12000, 8000], // MPEG-2.5
};

/// Duration of an MP3 file: from the Xing/Info or VBRI header when there is
/// one, otherwise estimated from the first frame's bitrate. Null if no frame.
Future<Duration?> mp3Duration(ByteSource src) async {
  try {
    return await _duration(src);
  } catch (_) {
    return null;
  }
}

Future<Duration?> _duration(ByteSource src) async {
  final audioStart = id3TagLength(await src.read(0, 10));
  final buf = await src.read(audioStart, 64 * 1024);

  for (var i = 0; i + 4 <= buf.length; i++) {
    if (buf[i] != 0xFF || (buf[i + 1] & 0xE0) != 0xE0) continue;
    final version = (buf[i + 1] >> 3) & 0x03; // 3 = MPEG-1, 2 = MPEG-2, 0 = MPEG-2.5
    final layer = (buf[i + 1] >> 1) & 0x03; // 1 = Layer III
    final brIdx = buf[i + 2] >> 4;
    final srIdx = (buf[i + 2] >> 2) & 0x03;
    if (version == 1 || layer != 1 || brIdx == 0 || brIdx == 15 || srIdx == 3) continue;

    final mpeg1 = version == 3;
    final sampleRate = _rates[version]![srIdx];
    final bitrate = _bitrates[mpeg1 ? 0 : 1][brIdx] * 1000;
    final mono = (buf[i + 3] >> 6) == 3;
    final samplesPerFrame = mpeg1 ? 1152 : 576;
    final sideInfo = mpeg1 ? (mono ? 17 : 32) : (mono ? 9 : 17);

    final xing = i + 4 + sideInfo;
    if (xing + 12 <= buf.length) {
      final tag = String.fromCharCodes(buf.sublist(xing, xing + 4));
      if ((tag == 'Xing' || tag == 'Info') && (u32(buf, xing + 4) & 0x01) != 0) {
        final frames = u32(buf, xing + 8);
        if (frames > 0) return _fromFrames(frames, samplesPerFrame, sampleRate);
      }
    }
    final vbri = i + 4 + 32;
    if (vbri + 18 <= buf.length && String.fromCharCodes(buf.sublist(vbri, vbri + 4)) == 'VBRI') {
      final frames = u32(buf, vbri + 14);
      if (frames > 0) return _fromFrames(frames, samplesPerFrame, sampleRate);
    }

    final audioBytes = src.length - audioStart - i - await _id3v1Length(src);
    if (bitrate <= 0 || audioBytes <= 0) return null;
    return Duration(microseconds: audioBytes * 8 * 1000000 ~/ bitrate);
  }
  return null;
}

Duration _fromFrames(int frames, int samplesPerFrame, int sampleRate) =>
    Duration(microseconds: frames * samplesPerFrame * 1000000 ~/ sampleRate);

/// 128 when the file ends with an ID3v1 tag ("TAG" + 125 bytes), else 0.
Future<int> _id3v1Length(ByteSource src) async {
  if (src.length < 128) return 0;
  final t = await src.read(src.length - 128, 3);
  return (t.length == 3 && t[0] == 0x54 && t[1] == 0x41 && t[2] == 0x47) ? 128 : 0;
}
