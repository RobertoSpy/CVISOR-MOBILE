import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/session.dart';

/// The volunteer registry is open to every organization account (React's useOrganizationRegistry always
/// answers available: true), so this no longer waits on GET /api/volunteer-contracts/status: on a cold
/// start or a failed request the tab, the redirects and the back links already point at the registry.
final organizationRegistryAvailable = Provider<bool>((ref) => ref.watch(sessionProvider).user?.role == Role.organization);
