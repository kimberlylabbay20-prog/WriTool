import 'package:flutter/material.dart';

enum ScreenSize { compact, medium, expanded }

class ResponsiveLayout extends StatelessWidget {
  const ResponsiveLayout({
    super.key,
    required this.compact,
    this.medium,
    required this.expanded,
  });

  final Widget compact;
  final Widget? medium;
  final Widget expanded;

  static ScreenSize of(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    if (width < 600) return ScreenSize.compact;
    if (width < 1024) return ScreenSize.medium;
    return ScreenSize.expanded;
  }

  @override
  Widget build(BuildContext context) {
    return switch (of(context)) {
      ScreenSize.compact => compact,
      ScreenSize.medium => medium ?? expanded,
      ScreenSize.expanded => expanded,
    };
  }
}
