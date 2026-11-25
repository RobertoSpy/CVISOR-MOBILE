import 'dart:convert';

import 'package:dio/dio.dart';

import 'api/api.dart';
import 'files.dart';
import 'i18n.dart';

/// VIDEO_LIMITS of the backend (media.assets.js).
const maxVideoSeconds = 20;
const maxVideoMb = 100;
const _videoExtensions = ['mp4', 'mov', 'm4v', 'webm'];

/// A video the limits reject before any byte is sent.
class VideoLimitError implements Exception {
  VideoLimitError(this.code, [this.mb = 0]);
  final String code;
  final int mb;
}

/// videoErrorMessage: one message for every video field.
String videoErrorMessage(Dict d, Object error) {
  if (error is VideoLimitError) {
    if (error.code == 'format') return d.t('common.videoErrorFormat');
    return d.t('common.videoErrorTooLarge', {
      'size': error.mb,
      'max': maxVideoMb,
    });
  }
  if (error is ApiError && error.data is Map) {
    final m = asMap(error.data);
    final msg = str(m['message']).isNotEmpty
        ? str(m['message'])
        : str(m['error']);
    if (msg.isNotEmpty) return msg;
  }
  return d.t('common.videoErrorUpload');
}

/// Opens the picker for a video (MP4, MOV, M4V, WEBM) and checks the format and size limits.
Future<PickedFile?> pickVideo() async {
  final f = await pickFile(extensions: _videoExtensions);
  if (f == null) return null;
  checkVideoFile(f);
  return f;
}

void checkVideoFile(PickedFile f) {
  final ext = f.name.contains('.') ? f.name.split('.').last.toLowerCase() : '';
  if (!_videoExtensions.contains(ext)) throw VideoLimitError('format');
  if (f.size > maxVideoMb * 1024 * 1024) {
    throw VideoLimitError('too_large', (f.size / (1024 * 1024)).ceil());
  }
}

String _videoMime(String name) => switch (name.split('.').last.toLowerCase()) {
  'mov' => 'video/quicktime',
  'webm' => 'video/webm',
  'm4v' => 'video/x-m4v',
  _ => 'video/mp4',
};

/// uploadBunnyDirect: a ticket from the backend, then the TUS upload straight to Bunny Stream;
/// resolves with `bunny://{library}/{guid}` as soon as the bytes are sent.
Future<String> uploadBunny(
  PickedFile file, {
  void Function(int percent)? onProgress,
}) async {
  checkVideoFile(file);
  final ticket = asMap(
    asMap(
      await api.post('/api/upload/bunny-ticket', {'title': file.name}),
    )['ticket'],
  );
  final auth = {
    'AuthorizationSignature': str(ticket['signature']),
    'AuthorizationExpire': str(ticket['expirationTime']),
    'VideoId': str(ticket['guid']),
    'LibraryId': str(ticket['libraryId']),
  };
  final dio = Dio(
    BaseOptions(
      validateStatus: (_) => true,
      connectTimeout: const Duration(seconds: 30),
    ),
  );
  String b64(String s) => base64.encode(utf8.encode(s));
  const endpoint = 'https://video.bunnycdn.com/tusupload';
  final create = await dio.post(
    endpoint,
    options: Options(
      headers: {
        ...auth,
        'Tus-Resumable': '1.0.0',
        'Upload-Length': '${file.size}',
        'Upload-Metadata':
            'filename ${b64(file.name)},filetype ${b64(_videoMime(file.name))}',
      },
    ),
  );
  final location = create.headers.value('location');
  if ((create.statusCode ?? 0) >= 300 || location == null) {
    throw ApiError('Video upload failed', status: create.statusCode);
  }
  final url = Uri.parse(endpoint).resolve(location).toString();
  final patch = await dio.patch(
    url,
    data: Stream.fromIterable([file.bytes]),
    options: Options(
      headers: {
        ...auth,
        'Tus-Resumable': '1.0.0',
        'Upload-Offset': '0',
        'Content-Type': 'application/offset+octet-stream',
        Headers.contentLengthHeader: file.size,
      },
      receiveTimeout: const Duration(minutes: 10),
      sendTimeout: const Duration(minutes: 30),
    ),
    onSendProgress: (sent, total) {
      if (total > 0) {
        onProgress?.call((sent * 100 / total).round().clamp(0, 100));
      }
    },
  );
  if ((patch.statusCode ?? 0) >= 300) {
    throw ApiError('Video upload failed', status: patch.statusCode);
  }
  return 'bunny://${ticket['libraryId']}/${ticket['guid']}';
}

/// POST /api/upload with the category (banner, avatar); returns the stored URL.
Future<String> uploadImage(
  PickedFile file,
  String category, {
  void Function(int percent)? onProgress,
}) async {
  final form = FormData.fromMap({
    'category': category,
    'file': multipartFile(file),
  });
  final r = asMap(await api.post('/api/upload', form, onProgress));
  return str(r['url']);
}

bool isAcceptedImage(String name) =>
    RegExp(r'\.(jpe?g|png|webp)$', caseSensitive: false).hasMatch(name);
