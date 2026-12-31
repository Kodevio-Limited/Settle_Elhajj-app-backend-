import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Returns the nearest ProviderContainer, or null when a screen is rendered
/// standalone in a test without a ProviderScope.
ProviderContainer? tryReadContainer(BuildContext context) {
  try {
    return ProviderScope.containerOf(context, listen: false);
  } catch (_) {
    return null;
  }
}
