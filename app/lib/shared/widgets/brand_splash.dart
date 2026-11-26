import 'package:flutter/material.dart';

import '../../core/constants/app_constants.dart';
import '../../core/theme/app_spacing.dart';

class BrandSplash extends StatelessWidget {
  const BrandSplash({super.key, required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Image.asset(
                'assets/branding/writool_logo.png',
                width: 108,
                height: 108,
                fit: BoxFit.contain,
              ),
              const SizedBox(height: AppSpacing.lg),
              Text(AppConstants.appName, style: theme.textTheme.headlineSmall),
              const SizedBox(height: AppSpacing.sm),
              const CircularProgressIndicator(),
              const SizedBox(height: AppSpacing.md),
              Text(message, style: theme.textTheme.bodyMedium),
            ],
          ),
        ),
      ),
    );
  }
}
