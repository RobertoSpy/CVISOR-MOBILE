import '../../core/i18n.dart';
import '../../core/media_upload.dart' as media;
export '../../core/media_upload.dart' hide videoErrorMessage;

// Preserve the admin call signature while all upload behavior lives in core.
String videoErrorMessage(Object error, Dict d) => media.videoErrorMessage(d, error);
