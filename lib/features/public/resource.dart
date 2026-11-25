import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api.dart';
import '../../core/i18n.dart';
import '../../core/session.dart';
import '../../core/ui/widgets.dart';
import '../student/student_common.dart' show LoadError;
import 'site_page.dart';

/// Public resources share fetch/retry/not-found states; account-specific APIs stay out of these views.
class PublicResource extends ConsumerWidget {
  const PublicResource({
    super.key,
    required this.path,
    required this.builder,
    this.onMissing,
    this.anyErrorIsMissing = false,
    this.inAdminShell = false,
  });
  /// The page sits in the admin shell: while it loads, fails or is missing it must not draw the site header and footer either.
  final bool inAdminShell;
  /// Pages that read every failed response as "not found" (the volunteer certificate does: `res.ok` or nothing).
  final bool anyErrorIsMissing;
  final String path;
  final Widget Function(Map<String, dynamic> data) builder;
  final Widget Function()? onMissing;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final requestKey = key(path);
    final result = ref.watch(swr(requestKey));
    final d = ref.watch(dictProvider);
    PublicPage frame(List<Widget> children) => inAdminShell
        ? PublicPage(maxWidth: 1024, top: 40, side: 32, tail: 104, glows: false, showSiteHeader: false, showSiteFooter: false, children: children)
        : PublicPage(children: children);
    if (result.hasError && !result.hasValue) {
      final error = result.error;
      if (anyErrorIsMissing || (error is ApiError && error.status == 404)) {
        return onMissing?.call() ??
            frame([Text(d.t('common.profileNotFound'))]);
      }
      return frame([
        LoadError(
          message: d.t('common.loadFailed'),
          onRetry: () => revalidate(ref, requestKey),
        ),
      ]);
    }
    if (!result.hasValue) {
      return frame(const [
        PaSkeleton(height: 140),
        SizedBox(height: 24),
        PaSkeleton(height: 300),
      ]);
    }
    return builder(asMap(result.value));
  }
}
