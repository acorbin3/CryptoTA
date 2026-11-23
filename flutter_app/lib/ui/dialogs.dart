import 'package:flutter/material.dart';

/// Closes the dialog that [context] belongs to, once.
///
/// A plain `Navigator.pop` removes whatever route is on top. If a button is
/// tapped twice, or after the system back button already closed the dialog,
/// the second pop removes the home screen and leaves a black window. Pass the
/// dialog builder's own context, not the page's.
bool closeDialog(BuildContext context) {
  final route = ModalRoute.of(context);
  if (route == null || !route.isCurrent || route.isFirst) return false;
  Navigator.of(context).pop();
  return true;
}
