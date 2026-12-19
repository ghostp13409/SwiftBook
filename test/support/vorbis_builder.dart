import 'dart:convert';
import 'dart:typed_data';

List<int> _le32(int v) => [v & 0xFF, (v >> 8) & 0xFF, (v >> 16) & 0xFF, (v >> 24) & 0xFF];
List<int> _be32(int v) => [(v >> 24) & 0xFF, (v >> 16) & 0xFF, (v >> 8) & 0xFF, v & 0xFF];

/// The body of a Vorbis comment block (no framing bit).
List<int> vorbisComments(List<String> entries) => [
      ..._le32(6),
      ...ascii.encode('vendor'),
      ..._le32(entries.length),
      for (final e in entries) ...[..._le32(utf8.encode(e).length), ...utf8.encode(e)],
    ];

/// A FLAC PICTURE block body.
List<int> flacPicture(List<int> image, {String mime = 'image/jpeg', int type = 3}) => [
      ..._be32(type),
      ..._be32(mime.length),
      ...ascii.encode(mime),
      ..._be32(0),
      ..._be32(0), ..._be32(0), ..._be32(0), ..._be32(0),
      ..._be32(image.length),
      ...image,
    ];

/// A FLAC file: STREAMINFO, then the given (type, body) blocks, then fake frames.
Uint8List flacFile({required int sampleRate, required int totalSamples, List<(int, List<int>)> blocks = const []}) {
  final info = List<int>.filled(34, 0);
  // bytes 10..17: sample rate (20 bits), channels-1 (3), bps-1 (5), total samples (36)
  final channels = 1, bps = 15;
  info[10] = (sampleRate >> 12) & 0xFF;
  info[11] = (sampleRate >> 4) & 0xFF;
  info[12] = ((sampleRate & 0x0F) << 4) | ((channels & 0x07) << 1) | ((bps >> 4) & 0x01);
  info[13] = ((bps & 0x0F) << 4) | ((totalSamples >> 32) & 0x0F);
  info[14] = (totalSamples >> 24) & 0xFF;
  info[15] = (totalSamples >> 16) & 0xFF;
  info[16] = (totalSamples >> 8) & 0xFF;
  info[17] = totalSamples & 0xFF;
  final all = [(0, info), ...blocks];
  final out = <int>[...ascii.encode('fLaC')];
  for (var i = 0; i < all.length; i++) {
    final (type, body) = all[i];
    final last = i == all.length - 1 ? 0x80 : 0;
    out
      ..add(last | type)
      ..addAll([(body.length >> 16) & 0xFF, (body.length >> 8) & 0xFF, body.length & 0xFF])
      ..addAll(body);
  }
  out.addAll([0xFF, 0xF8, 0, 0]);
  return Uint8List.fromList(out);
}

/// An Ogg stream made of [packets], split into pages of at most [pageMax]
/// bytes of payload so packets can span pages. The last page gets [lastGranule].
Uint8List oggFile(List<List<int>> packets, {required int lastGranule, int pageMax = 200}) {
  // Lace every packet into segments, then cut segments into pages.
  final segs = <(List<int> data, bool endsPacket)>[];
  for (final p in packets) {
    var i = 0;
    while (p.length - i >= 255) {
      segs.add((p.sublist(i, i + 255), false));
      i += 255;
    }
    segs.add((p.sublist(i), true)); // final segment < 255 (may be empty)
  }
  final out = <int>[];
  var seq = 0;
  var s = 0;
  var continued = false;
  while (s < segs.length) {
    final table = <int>[];
    final body = <int>[];
    var lastEndsPacket = false;
    while (s < segs.length && table.length < 255 && body.length + segs[s].$1.length <= pageMax.clamp(255, 1 << 20)) {
      table.add(segs[s].$1.length);
      body.addAll(segs[s].$1);
      lastEndsPacket = segs[s].$2;
      s++;
    }
    final isLast = s >= segs.length;
    final granule = isLast ? lastGranule : (lastEndsPacket ? 0 : -1);
    out
      ..addAll(ascii.encode('OggS'))
      ..add(0)
      ..add((continued ? 1 : 0) | (seq == 0 ? 2 : 0) | (isLast ? 4 : 0))
      ..addAll(_le64(granule))
      ..addAll(_le32(1))
      ..addAll(_le32(seq))
      ..addAll(_le32(0))
      ..add(table.length)
      ..addAll(table)
      ..addAll(body);
    continued = !lastEndsPacket;
    seq++;
  }
  return Uint8List.fromList(out);
}

List<int> _le64(int v) {
  if (v < 0) return List.filled(8, 0xFF);
  return [for (var i = 0; i < 8; i++) (v >> (8 * i)) & 0xFF];
}

List<int> opusHead({int preSkip = 312}) =>
    [...ascii.encode('OpusHead'), 1, 2, preSkip & 0xFF, preSkip >> 8, ..._le32(48000), 0, 0, 0];

List<int> opusTags(List<String> entries) => [...ascii.encode('OpusTags'), ...vorbisComments(entries)];

List<int> vorbisIdHeader(int sampleRate) =>
    [1, ...ascii.encode('vorbis'), ..._le32(0), 2, ..._le32(sampleRate), ...List.filled(13, 0), 1];

List<int> vorbisCommentHeader(List<String> entries) => [3, ...ascii.encode('vorbis'), ...vorbisComments(entries), 1];

String pictureBlockBase64(List<int> image, {String mime = 'image/jpeg'}) =>
    base64.encode(flacPicture(image, mime: mime));
